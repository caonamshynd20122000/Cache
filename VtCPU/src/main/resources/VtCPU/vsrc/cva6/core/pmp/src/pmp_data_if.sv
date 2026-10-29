//-----------------------------------------------------------------------------
// Copyright 2024 Robert Bosch GmbH
//
// SPDX-License-Identifier: SHL-0.51
//
// Original Author: Coralie Allioux - Robert Bosch France SAS
//-----------------------------------------------------------------------------

module pmp_data_if
  import ariane_pkg::*;
#(
    parameter config_pkg::cva6_cfg_t CVA6Cfg       = config_pkg::cva6_cfg_empty,
    parameter type                   icache_areq_t = logic,
    parameter type                   exception_t   = logic
) (
    input logic clk_i,
    input logic rst_ni,
    // IF interface
    input icache_areq_t icache_areq_i,
    output icache_areq_t icache_areq_o,
    input [CVA6Cfg.VLEN-1:0] icache_fetch_vaddr_i,  // virtual address for tval only
    // LSU interface
    // this is a more minimalistic interface because the actual addressing logic is handled
    // in the LSU as we distinguish load and stores, what we do here is simple address translation
    input logic lsu_valid_i,  // request lsu access
    input logic [CVA6Cfg.PLEN-1:0] lsu_paddr_i,  // physical address in
    input logic [CVA6Cfg.VLEN-1:0] lsu_vaddr_i,  // virtual address in, for tval only
    input exception_t lsu_exception_i,  // lsu exception coming from MMU, or misaligned exception
    input logic lsu_is_store_i,  // the translation is requested by a store
    // PMA strategy Layer 1: op class of the access being checked, for the atomicity /
    // reservability PMAs and for op-correct cause selection. MUST arrive in the same timing
    // domain as lsu_valid_i / lsu_paddr_i / lsu_is_store_i -- see the registration comment at
    // load_store_unit.sv where this is driven. Defaults to ADD (non-atomic) so the port is
    // optional for instantiations that do not drive it.
    input fu_op lsu_operation_i,
    // Hart is in debug mode, in TWO timing domains, and they are NOT interchangeable.
    //
    // The I-side and D-side of this module live in different domains: icache_areq_i.fetch_paddr
    // is passed through COMBINATIONALLY, while lsu_valid_i / lsu_paddr_i / lsu_is_store_i /
    // lsu_operation_i all arrive REGISTERED. Qualifying a combinational address with a registered
    // mode bit is the same class of defect as P-16 and case 35, just in the opposite direction --
    // so each side gets the copy that matches it. Both are driven from load_store_unit.sv.
    input logic debug_mode_i,      // LIVE      -> qualifies the I-side (combinational fetch_paddr)
    input logic debug_mode_lsu_i,  // REGISTERED-> qualifies the D-side (registered lsu_paddr_i)
    // Translation-enable, in the SAME two domains and for the same reason as debug_mode above.
    // Needed for the P-15 case-26 family: an UNTRANSLATED access carrying address bits above
    // PLEN is truncated (cva6_mmu.sv:364 I-side, :538 D-side) and then behaves as an access to
    // the truncated address. The predicate must be qualified on translation being OFF -- with
    // translation ON, all-ones upper bits are legitimate sign extension (kernel pointers) and
    // the canonical check already handles them. Measured: case 51 (all of 63:56 set) aliases on
    // the DUT and spike traps, so in Bare mode all-ones is a VACANT physical address, not sign
    // extension -- hence a plain reduction-OR here, not a canonical test.
    input logic en_translation_i,          // LIVE      -> I-side
    input logic en_ld_st_translation_lsu_i,// REGISTERED-> D-side
    output logic lsu_valid_o,  // translation is valid
    output logic [CVA6Cfg.PLEN-1:0] lsu_paddr_o,  // translated address
    output exception_t lsu_exception_o,  // address translation threw an exception
    // General control signals
    input riscv::priv_lvl_t priv_lvl_i,
    input logic v_i,
    input riscv::priv_lvl_t ld_st_priv_lvl_i,
    input logic ld_st_v_i,
    // PMP
    input riscv::pmpcfg_t [(CVA6Cfg.NrPMPEntries > 0 ? CVA6Cfg.NrPMPEntries-1 : 0):0] pmpcfg_i,
    input logic [(CVA6Cfg.NrPMPEntries > 0 ? CVA6Cfg.NrPMPEntries-1 : 0):0][CVA6Cfg.PLEN-3:0] pmpaddr_i
);
  // virtual address causing the exception
  logic [CVA6Cfg.XLEN-1:0] fetch_vaddr_xlen, lsu_vaddr_xlen;

  logic pmp_if_allow;
  logic match_any_execute_region;
  logic deny_fetch_access_to_debug;  // debug region, I-side (Rocket TLB.scala:434 prot_x)
  logic deny_data_access_to_debug;   // debug region, D-side (Rocket TLB.scala:429/:430 prot_r/w)
  // P-15 case 26/48/49/50/51. RV32 has PLEN(34) > VLEN(32) -- the physical width is WIDER than
  // the address, nothing is discarded, and the defect cannot occur. A bare [VLEN-1:PLEN] slice
  // would also be an illegal descending range there, so both terms are guarded and must compile
  // away entirely on RV32, not merely evaluate false.
  localparam bit AddrWiderThanPlen = (CVA6Cfg.VLEN > CVA6Cfg.PLEN);
  logic addr_beyond_plen_i;  // fetch address carries bits above PLEN, translation off
  logic addr_beyond_plen_d;  // data  address carries bits above PLEN, translation off
  logic match_any_data_region;  // P-15: data-side counterpart of match_any_execute_region
  logic data_write_permitted;  // P-15 case 4: per-region W attribute, meaningful on a store only
  logic data_allow_o;

  // Wires to PMP checks
  riscv::pmp_access_t pmp_access_type;

  logic no_locked_data, no_locked_if;

  // For exception tval reporting, use the virtual address and resize it
  if (CVA6Cfg.VLEN >= CVA6Cfg.XLEN) begin
    assign lsu_vaddr_xlen   = lsu_vaddr_i[CVA6Cfg.XLEN-1:0];
    assign fetch_vaddr_xlen = icache_fetch_vaddr_i[CVA6Cfg.XLEN-1:0];
  end else begin
    assign lsu_vaddr_xlen   = CVA6Cfg.XLEN'(lsu_vaddr_i);
    assign fetch_vaddr_xlen = CVA6Cfg.XLEN'(icache_fetch_vaddr_i);
  end

  //-----------------------
  // Instruction Interface
  //-----------------------

  // check for execute flag on memory
  assign match_any_execute_region = config_pkg::is_inside_execute_regions(
      CVA6Cfg, {{64 - CVA6Cfg.PLEN{1'b0}}, icache_areq_i.fetch_paddr}
  );

  // Deny FETCH from the debug region unless the hart is halted. Mirrors Rocket's
  // `prot_x = pma.io.resp.x && !deny_access_to_debug && pmp.io.x` (TLB.scala:434) -- Rocket
  // applies the same term to read, write AND execute, so doing only the data side here would be
  // the odd choice, not the safe one. This is what stops a jump to NULL landing in the debug ROM
  // and executing silently.
  // P-15 case 48: the I-side truncates identically to the D-side (cva6_mmu.sv:364 vs :538), and
  // the execute-region check downstream runs on the ALREADY-TRUNCATED address, so it sees a
  // legal executable one. Measured EXECUTED-VIA-ALIAS before this term existed.
  // icache_fetch_vaddr_i is the UNTRUNCATED fetch vaddr -- already piped in for tval.
  if (AddrWiderThanPlen) begin : gen_addr_beyond_plen_i
    assign addr_beyond_plen_i = icache_areq_i.fetch_valid && !en_translation_i &&
                                |icache_fetch_vaddr_i[CVA6Cfg.VLEN-1:CVA6Cfg.PLEN];
  end else begin : gen_no_addr_beyond_plen_i
    assign addr_beyond_plen_i = 1'b0;
  end

  // P-15 case 26/49/50/51, data side. lsu_vaddr_i is the UNTRUNCATED, REGISTERED vaddr -- the
  // same copy tval uses -- so it is already in the right timing domain to pair with lsu_valid_i.
  if (AddrWiderThanPlen) begin : gen_addr_beyond_plen_d
    assign addr_beyond_plen_d = !en_ld_st_translation_lsu_i &&
                                |lsu_vaddr_i[CVA6Cfg.VLEN-1:CVA6Cfg.PLEN];
  end else begin : gen_no_addr_beyond_plen_d
    assign addr_beyond_plen_d = 1'b0;
  end

  assign deny_fetch_access_to_debug = config_pkg::is_debug_only_region(
      CVA6Cfg, {{64 - CVA6Cfg.PLEN{1'b0}}, icache_areq_i.fetch_paddr}
  ) && !debug_mode_i;   // LIVE: fetch_paddr is combinational

  // As the PMP check is combinatorial, pass the icache_areq directly if no
  // exception
  always_comb begin : instr_interface
    icache_areq_o.fetch_valid     = icache_areq_i.fetch_valid;
    icache_areq_o.fetch_paddr     = icache_areq_i.fetch_paddr;
    icache_areq_o.fetch_exception = icache_areq_i.fetch_exception;

    // if it didn't match any execute region throw an `Instruction Access Fault` (PMA)
    // or if PMP reject the access
    // H2 FIX (2026-08-06), I-side: same priority rule as the D-side below. Do NOT overwrite an
    // instruction exception the MMU already raised (a demand-paging INSTR_PAGE_FAULT) with an
    // access fault. cva6_mmu leaves icache fetch_paddr STALE on the itlb-walk-fault path; that
    // stale address lands in the debug region (rule 0 is executable, X=1), so without this guard
    // deny_fetch_access_to_debug rewrites every demand-paged code fault into an INSTR_ACCESS_FAULT
    // the -v handler cannot demand-page -> the whole -v suite livelocks. This is why Hypothesis 1's
    // fetch_valid guard did nothing: an instruction page fault carries fetch_valid=1.
    if (!icache_areq_i.fetch_exception.valid && (!match_any_execute_region ||
        deny_fetch_access_to_debug || addr_beyond_plen_i || !pmp_if_allow)) begin
      icache_areq_o.fetch_exception.cause = riscv::INSTR_ACCESS_FAULT;
      icache_areq_o.fetch_exception.valid = 1'b1;
      // For exception, the virtual address is required for tval, if no MMU is
      // instantiated then it will be equal to physical address
      if (CVA6Cfg.TvalEn) begin
        icache_areq_o.fetch_exception.tval = fetch_vaddr_xlen;
      end
      if (CVA6Cfg.RVH) begin
        icache_areq_o.fetch_exception.tval2 = '0;
        icache_areq_o.fetch_exception.tinst = '0;
        icache_areq_o.fetch_exception.gva   = v_i;
      end
    end
  end

  // Instruction fetch
  pmp #(
      .CVA6Cfg(CVA6Cfg)
  ) i_pmp_if (
      .addr_i       (icache_areq_i.fetch_paddr),
      .priv_lvl_i   (priv_lvl_i),
      // we will always execute on the instruction fetch port
      .access_type_i(riscv::ACCESS_EXEC),
      // Configuration
      .conf_addr_i  (pmpaddr_i),
      .conf_i       (pmpcfg_i),
      .allow_o      (pmp_if_allow)
  );

  //-----------------------
  // Data Interface
  //-----------------------

  // P-15: data-side PMA region check -- the counterpart of match_any_execute_region above.
  //
  // Before this existed, data_allow_o (from i_pmp_data) was the ONLY thing that could fault a
  // data access, i.e. PMP and nothing else. A load or store to an unmapped address, to the TL
  // error device, or above the top of the address map was allowed by the core, issued to the
  // fabric, and completed silently returning zero -- the fabric's `denied` response reaches the
  // tile boundary and is dropped, so no mechanism existed for it to fault.
  //
  // Note the address expression is deliberately identical to the instruction side's: the FULL
  // PLEN-wide physical address, zero-extended to 64 bits. It must NOT be narrowed first. An
  // access above the bus width would otherwise be compared against its own truncated value,
  // found legal, and let through -- which is the case that silently corrupts memory today, and
  // is caught here for free because the truncated-away address is outside every rule.
  //
  // Fail-open: is_inside_data_regions returns 1 when NrDataRegionRules == 0, so this is inert in
  // every configuration that has not opted in.
  assign match_any_data_region = config_pkg::is_inside_data_regions(
      CVA6Cfg, {{64 - CVA6Cfg.PLEN{1'b0}}, lsu_paddr_i}
  );

  // P-15 case 4: per-region write-permission attribute (e.g. the boot ROM is legal to READ but
  // must fault on a STORE). Same untruncated-address argument as match_any_data_region above,
  // and same fail-open default. Only consulted below when lsu_is_store_i is set -- a load never
  // needs this bit, and gating it here would let an unmapped/zero rule 0 silently deny loads.
  assign data_write_permitted = config_pkg::is_write_permitted_data_regions(
      CVA6Cfg, {{64 - CVA6Cfg.PLEN{1'b0}}, lsu_paddr_i}
  );

  // ---------------------------------------------------------------------------------------------
  // PMA strategy Layer 1: op-class decode and the atomicity / reservability attribute lookups.
  //
  // These are LIVE as of step 4 -- data_reservable / data_amo_*_permitted feed the fault
  // condition below, and is_lr selects the cause. (They were plumbed one step earlier, unused, so
  // that the one-cycle registration of lsu_operation_i could be verified on its own before any
  // behaviour depended on it.)
  //
  // Class membership follows Rocket's isAMOLogical / isAMOArithmetic (TLB.scala:571-572) so the
  // two implementations can be diffed. Note AMO_SWAP is grouped with LOGICAL there, and priv-spec
  // sec 3.6.3.1's separate AMOSwap tier is deliberately NOT modelled -- the diplomacy graph carries
  // only supportsLogical/supportsArithmetic, so a finer split would have to be invented rather
  // than derived, which is exactly what the generated table exists to avoid.
  // ---------------------------------------------------------------------------------------------
  logic is_lr, is_sc, is_amo_logical, is_amo_arithmetic;
  logic data_reservable, data_amo_logical_permitted, data_amo_arith_permitted;

  assign is_lr = CVA6Cfg.RVA && (lsu_operation_i inside {AMO_LRW, AMO_LRD});
  assign is_sc = CVA6Cfg.RVA && (lsu_operation_i inside {AMO_SCW, AMO_SCD});
  assign is_amo_logical = CVA6Cfg.RVA && (lsu_operation_i inside {
      AMO_SWAPW, AMO_SWAPD, AMO_ANDW, AMO_ANDD, AMO_ORW, AMO_ORD, AMO_XORW, AMO_XORD});
  assign is_amo_arithmetic = CVA6Cfg.RVA && (lsu_operation_i inside {
      AMO_ADDW, AMO_ADDD, AMO_MAXW, AMO_MAXD, AMO_MAXWU, AMO_MAXDU,
      AMO_MINW, AMO_MIND, AMO_MINWU, AMO_MINDU});

  assign data_reservable = config_pkg::is_reservable_data_regions(
      CVA6Cfg, {{64 - CVA6Cfg.PLEN{1'b0}}, lsu_paddr_i}
  );
  assign data_amo_logical_permitted = config_pkg::is_amo_logical_permitted_data_regions(
      CVA6Cfg, {{64 - CVA6Cfg.PLEN{1'b0}}, lsu_paddr_i}
  );
  assign data_amo_arith_permitted = config_pkg::is_amo_arith_permitted_data_regions(
      CVA6Cfg, {{64 - CVA6Cfg.PLEN{1'b0}}, lsu_paddr_i}
  );

  // The debug module's region has to be MAPPED -- DmBaseAddress, HaltAddress (0x800) and
  // ExceptionAddress (0x808) all live inside it, and a halted hart reads, writes and executes
  // there. Mapping it unconditionally is what left a NULL-pointer dereference SILENT.
  //
  // Its whole register map (HALTED/GOING/RESUMING/EXCEPTION at 0x100-0x10C, WHERETO 0x300,
  // ABSTRACT/PROGBUF, DATA 0x380, FLAGS 0x400, ROM 0x800 -- rocket-chip
  // devices/debug/Debug.scala:33-66) is touched only by the debug ROM the hart runs WHILE
  // HALTED, so an access from normal execution is never legitimate. Note the lowest USED address
  // is 0x100, which is why gating on availability beats narrowing the range by hand: a
  // 0x100..0x1000 rule would still let NULL+0..255 through, and that is most of the
  // null-dereferences anyone actually hits.
  //
  // Named after Rocket's equivalent (TLB.scala:428 deny_access_to_debug) so the two read alike.
  assign deny_data_access_to_debug = config_pkg::is_debug_only_region(
      CVA6Cfg, {{64 - CVA6Cfg.PLEN{1'b0}}, lsu_paddr_i}
  ) && !debug_mode_lsu_i;   // REGISTERED: matches lsu_valid_i / lsu_paddr_i

  always_comb begin : data_interface
    // save request and DTLB response
    lsu_valid_o     = lsu_valid_i;
    lsu_paddr_o     = lsu_paddr_i;
    lsu_exception_o = lsu_exception_i;
    // datbt11 (N3): an LR is a load -- it needs only READ permission. It rides the store unit so
    // lsu_is_store_i is set, but PMP must not check it against WRITE. SC/AMOs really write, so they
    // stay ACCESS_WRITE.
    pmp_access_type = (lsu_is_store_i && !is_lr) ? riscv::ACCESS_WRITE : riscv::ACCESS_READ;

    // If translation is not enabled, check the paddr immediately against PMPs (and, since P-15,
    // against the data-region map). PMP is evaluated first so its precedence is unchanged: when
    // both a PMP denial and a PMA region miss apply, the reported cause and tval are the ones
    // PMP would have produced on its own.
    //
    // REPORTING HALF -- this is the part that depends on Design's precise-vs-imprecise answer.
    // As written the PMA miss raises the same PRECISE LD/ST_ACCESS_FAULT that PMP does, which is
    // priv-spec sec 3.6's first sanctioned outcome. If Design chooses the second (an imprecise
    // bus-error interrupt) then `!match_any_data_region` should instead latch into an
    // asynchronous error register and NOT contribute to lsu_exception_o -- a change confined to
    // this condition and the block below, leaving the detection logic above untouched.
    // P-15 case 4: a store/AMO additionally faults if it lands inside a mapped region whose W
    // attribute is 0 (the ROM). A load ignores data_write_permitted entirely -- match_any_data_region
    // already governs read legality on its own.
    // STEP 4 (2026-07-31): the atomicity / reservability fault terms, PRECISE arm.
    //
    // Q1 (priv-spec sec 3.6's precise-vs-imprecise choice) was answered PRECISE by the campaign
    // owner; Design signature still pending, see results/P15-STEP4-PREDICTION-preregistered.txt.
    // Precise is achievable for every access class INCLUDING stores only because this check sits
    // pre-commit (steps 1-3); downstream of the store buffer it would not be.
    //
    // If that decision is ever reversed, the change is confined to THIS block: the three new
    // terms would latch into an asynchronous error register instead of contributing to
    // lsu_exception_o. The detection logic above, and the whole generated region table, are
    // unaffected either way -- which is why they were built first.
    // H2 FIX (2026-08-06): do NOT manufacture an access fault when the MMU has already raised a
    // translation exception. RISC-V synchronous-exception priority puts page-fault and misaligned
    // above access-fault; cva6_mmu leaves lsu_paddr_o STALE on the ptw_error path, so without this
    // guard a demand-paging fault whose stale paddr lands in the debug region (0x0..0xFFF) is
    // rewritten by deny_data_access_to_debug into an access fault the -v handler cannot demand-page.
    if (lsu_valid_i && !lsu_exception_i.valid && (!data_allow_o || !match_any_data_region ||
        (lsu_is_store_i && !data_write_permitted) ||
        ((is_lr || is_sc)   && !data_reservable) ||
        (is_amo_logical     && !data_amo_logical_permitted) ||
        (is_amo_arithmetic  && !data_amo_arith_permitted) ||
        addr_beyond_plen_d ||
        deny_data_access_to_debug)) begin
      lsu_exception_o.valid = 1'b1;

      if (CVA6Cfg.TvalEn) begin
        lsu_exception_o.tval = lsu_vaddr_xlen;
      end

      // Cause selection follows the ARCHITECTURAL op class, not the pipeline path the access
      // happened to take. is_lr MUST be tested first: LR rides the STORE unit in CVA6
      // (store_unit.sv:260 routes AMO_LRW/AMO_LRD into the AMO path; load_unit.sv has no AMO
      // references at all), so lsu_is_store_i is SET for an LR and the old two-way mux reported
      // ST_ACCESS_FAULT (7) where the ISA and spike both require the load-class
      // LD_ACCESS_FAULT (5). That is the case-22 defect, and case 37 showed the same
      // misattribution reached through PMP rather than through the region check -- one mux term
      // fixes both, which is also why both must move together or the term is wrong.
      if (is_lr) begin
        lsu_exception_o.cause = riscv::LD_ACCESS_FAULT;
      end else if (lsu_is_store_i) begin
        lsu_exception_o.cause = riscv::ST_ACCESS_FAULT;
      end else begin
        lsu_exception_o.cause = riscv::LD_ACCESS_FAULT;
      end
      if (CVA6Cfg.RVH) begin
        lsu_exception_o.tval2 = '0;
        lsu_exception_o.tinst = '0;
        lsu_exception_o.gva   = ld_st_v_i;
      end
    end
  end

  // Load/store PMP check
  pmp #(
      .CVA6Cfg(CVA6Cfg)
  ) i_pmp_data (
      .addr_i       (lsu_paddr_i),
      .priv_lvl_i   (ld_st_priv_lvl_i),
      .access_type_i(pmp_access_type),
      // Configuration
      .conf_addr_i  (pmpaddr_i),
      .conf_i       (pmpcfg_i),
      .allow_o      (data_allow_o)
  );

  // ----------------
  // Assert for PMPs
  // ----------------

  // synthesis translate_off

  // PMA strategy Layer 1, step 3. Two jobs.
  //
  // (1) A real check: the four op classes must be mutually exclusive. If a future fu_op lands in
  //     two class lists, the step-4 fault terms would OR together and the cause mux would pick by
  //     accident of ordering rather than by decode.
  // (2) A keeper: until step 4 consumes them, nothing else reads these wires, and without a
  //     reference the tools are free to optimise the whole decode away -- which would make the
  //     step-3 skew gate vacuous (it would be measuring a signal that no longer exists). Referencing
  //     them here guarantees they are computed and traceable.
  always_comb begin : pma_op_class_onehot
    assert (($countones({is_lr, is_sc, is_amo_logical, is_amo_arithmetic}) <= 1))
    else $error("pmp_data_if: op classes not mutually exclusive for fu_op %0d", lsu_operation_i);
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (~rst_ni) begin
      no_locked_data <= 1'b0;
    end else begin
      if (ld_st_priv_lvl_i == riscv::PRIV_LVL_M) begin
        no_locked_data <= 1'b1;
        for (int i = 0; i < CVA6Cfg.NrPMPEntries; i++) begin
          if (pmpcfg_i[i].locked && pmpcfg_i[i].addr_mode != riscv::OFF) begin
            no_locked_data <= no_locked_data & 1'b0;
          end else no_locked_data <= no_locked_data & 1'b1;
        end
        if (no_locked_data == 1'b1) assert (data_allow_o == 1'b1);
      end
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (~rst_ni) begin
      no_locked_if <= 1'b0;
    end else begin
      if (priv_lvl_i == riscv::PRIV_LVL_M) begin
        no_locked_if <= 1'b1;
        for (int i = 0; i < CVA6Cfg.NrPMPEntries; i++) begin
          if (pmpcfg_i[i].locked && pmpcfg_i[i].addr_mode != riscv::OFF) begin
            no_locked_if <= no_locked_if & 1'b0;
          end else no_locked_if <= no_locked_if & 1'b1;
        end
        if (no_locked_if == 1'b1) assert (pmp_if_allow == 1'b1);
      end
    end
  end
  // synthesis translate_on
endmodule
