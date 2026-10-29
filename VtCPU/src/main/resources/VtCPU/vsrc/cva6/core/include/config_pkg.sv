// Copyright 2023 Thales DIS France SAS
//
// Licensed under the Solderpad Hardware Licence, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.0
// You may obtain a copy of the License at https://solderpad.org/licenses/
//
// Original Author: Jean-Roch COULON - Thales

package config_pkg;

  // ---------------
  // Global Config
  // ---------------
  localparam int unsigned ILEN = 32;
  localparam int unsigned NRET = 1;

  /// The NoC type is a top-level parameter, hence we need a bit more
  /// information on what protocol those type parameters are supporting.
  /// Currently two values are supported"
  typedef enum {
    /// The "classic" AXI4 protocol.
    NOC_TYPE_AXI4_ATOP,
    /// In the OpenPiton setting the WT cache is connected to the L15.
    NOC_TYPE_L15_BIG_ENDIAN,
    NOC_TYPE_L15_LITTLE_ENDIAN
  } noc_type_e;

  /// Cache type parameter
  typedef enum logic [2:0] {
    WB = 0,
    WT = 1,
    HPDCACHE_WT = 2,
    HPDCACHE_WB = 3,
    HPDCACHE_WT_WB = 4
  } cache_type_t;

  /// Data and Address length
  typedef enum logic [3:0] {
    ModeOff  = 0,
    ModeSv32 = 1,
    ModeSv39 = 8,
    ModeSv48 = 9,
    ModeSv57 = 10,
    ModeSv64 = 11
  } vm_mode_t;

  localparam NrMaxRules = 16;

  typedef struct packed {
    // General Purpose Register Size (in bits)
    int unsigned                 XLEN;
    // Virtual address Size (in bits)
    int unsigned                 VLEN;
    // Atomic RISC-V extension
    bit                          RVA;
    // Bit manipulation RISC-V extension
    bit                          RVB;
    // Scalar Cryptography RISC-V entension
    bit                          ZKN;
    // Vector RISC-V extension
    bit                          RVV;
    // Compress RISC-V extension
    bit                          RVC;
    // Hypervisor RISC-V extension
    bit                          RVH;
    // Zcb RISC-V extension
    bit                          RVZCB;
    // Zcmp RISC-V extension
    bit                          RVZCMP;
    // CLIC extension
    bit                          RVSCLIC;
    // Zicond RISC-V extension
    bit                          RVZiCond;
    // Zicntr RISC-V extension
    bit                          RVZicntr;
    // Zihpm RISC-V extension
    bit                          RVZihpm;
    // Floating Point
    bit                          RVF;
    // Floating Point
    bit                          RVD;
    // Non standard 16bits Floating Point extension
    bit                          XF16;
    // Non standard 16bits Floating Point Alt extension
    bit                          XF16ALT;
    // Non standard 8bits Floating Point extension
    bit                          XF8;
    // TO_BE_COMPLETED
    bit                          XF8ALT;
    // Non standard Vector Floating Point extension
    bit                          XFVec;
    // ALU -> ALU Fusion
    bit                          FUSE;
    // Perf counters
    bit                          PerfCounterEn;
    // MMU
    bit                          MmuPresent;
    // Supervisor mode
    bit                          RVS;
    // User mode
    bit                          RVU;
    // Debug support
    bit                          DebugEn;
    // Base address of the debug module
    logic [63:0]                 DmBaseAddress;
    // Address to jump when halt request
    logic [63:0]                 HaltAddress;
    // Address to jump when exception
    logic [63:0]                 ExceptionAddress;
    // Tval Support Enable
    bit                          TvalEn;
    // Report in mtval/stval only what the privileged spec defines for each trap,
    // instead of the decoder's raw instruction encoding:
    //   interrupt, ENV_CALL_*  -> 0        (no value is architecturally defined)
    //   BREAKPOINT             -> the pc   (spec permits 0 or the pc, not the encoding)
    //   ILLEGAL_INSTR          -> encoding (explicitly sanctioned)
    //   faults, misaligned     -> faulting virtual address (unchanged)
    // Off by default, preserving the historical behaviour of writing ex.tval
    // for every trap.
    bit                          ConformantTval;
    // MTVEC CSR supports only direct mode
    bit                          DirectVecOnly;
    // PMP entries number
    int unsigned                 NrPMPEntries;
    // PMP CSR configuration reset values
    logic [63:0][63:0]           PMPCfgRstVal;
    // PMP CSR address reset values
    logic [63:0][63:0]           PMPAddrRstVal;
    // PMP CSR read-only bits
    bit [63:0]                   PMPEntryReadOnly;
    // PMP NA4 and NAPOT mode enable
    bit                          PMPNapotEn;
    // PMA non idempotent rules number
    int unsigned                 NrNonIdempotentRules;
    // PMA NonIdempotent region base address
    logic [NrMaxRules-1:0][63:0] NonIdempotentAddrBase;
    // PMA NonIdempotent region length
    logic [NrMaxRules-1:0][63:0] NonIdempotentLength;
    // PMA regions with execute rules number
    int unsigned                 NrExecuteRegionRules;
    // PMA Execute region base address
    logic [NrMaxRules-1:0][63:0] ExecuteRegionAddrBase;
    // PMA Execute region address base
    logic [NrMaxRules-1:0][63:0] ExecuteRegionLength;
    // PMA regions with cache rules number
    int unsigned                 NrCachedRegionRules;
    // PMA cache region base address
    logic [NrMaxRules-1:0][63:0] CachedRegionAddrBase;
    // PMA cache region rules
    logic [NrMaxRules-1:0][63:0] CachedRegionLength;
    // PMA regions with DATA rules number. 0 => the check is disabled and every data address is
    // permitted, which is the required default: without it, adding this field would make every
    // existing configuration fault on its first load. See is_inside_data_regions below.
    int unsigned                 NrDataRegionRules;
    // PMA Data region base address
    logic [NrMaxRules-1:0][63:0] DataRegionAddrBase;
    // PMA Data region length
    logic [NrMaxRules-1:0][63:0] DataRegionLength;
    // PMA Data region write-permission attribute, one bit per rule (1 = stores/AMOs permitted,
    // 0 = read-only, e.g. the boot ROM). Meaningless when NrDataRegionRules==0: the bounds
    // check's own fail-open already permits every access before this is consulted. See
    // is_write_permitted_data_regions below.
    logic [NrMaxRules-1:0]       DataRegionW;
    // PMA Data region ATOMICITY attributes, one bit per rule, priv-spec v20211203 sec 3.6.3.1
    // (AMO PMA). AL = the region supports AMOLogical-class ops (amoswap/and/or/xor),
    // AA = it supports AMOArithmetic-class ops (amoadd/max/maxu/min/minu). Derived from the
    // TileLink managers' supportsLogical / supportsArithmetic, so they follow the SoC: on this
    // config the fabric's TLAtomicAutomata implements atomics on behalf of the I/O devices, and
    // these bits say so. Same fail-open rule as DataRegionW -- meaningless, and never consulted,
    // when NrDataRegionRules==0. See is_amo_logical_permitted_data_regions below.
    logic [NrMaxRules-1:0]       DataRegionAL;
    logic [NrMaxRules-1:0]       DataRegionAA;
    // PMA Data region RESERVABILITY attribute, one bit per rule, priv-spec sec 3.6.3.2. 1 = LR/SC
    // are supported on the region. Derived from supportsAcquireB, mirroring Rocket's
    // lrscAllowed = c_array (TLB.scala:580): the reservation lives in a coherent cache, so a
    // region that cannot be acquired coherently cannot host one. Same fail-open rule.
    // See is_reservable_data_regions below.
    logic [NrMaxRules-1:0]       DataRegionRsrv;
    // PMA Data region DEBUG-ONLY attribute, one bit per rule. 1 = the rule matches ONLY while
    // the hart is in debug mode. The debug module is the only such region: its whole register
    // map is touched solely by the debug ROM a HALTED hart executes, so a data access there
    // from normal execution is never legitimate. The region has to be MAPPED (DmBaseAddress,
    // HaltAddress and ExceptionAddress all live inside it), and the price of mapping it
    // unconditionally was that a NULL-pointer dereference completed SILENTLY. Same fail-open
    // rule as the other attributes. See is_debug_only_region below.
    logic [NrMaxRules-1:0]       DataRegionDbg;
    // CV-X-IF coprocessor interface enable
    bit                          CvxifEn;
    // NOC bus type
    noc_type_e                   NOCType;
    // Number of interrupt signals from the CLIC.
    int unsigned                 CLICNumInterruptSrc;
    // AXI address width
    int unsigned                 AxiAddrWidth;
    // AXI data width
    int unsigned                 AxiDataWidth;
    // AXI ID width
    int unsigned                 AxiIdWidth;
    // AXI User width
    int unsigned                 AxiUserWidth;
    // AXI burst in write
    bit                          AxiBurstWriteEn;
    // TODO
    int unsigned                 MemTidWidth;
    // Instruction cache size (in bytes)
    int unsigned                 IcacheByteSize;
    // Instruction cache associativity (number of ways)
    int unsigned                 IcacheSetAssoc;
    // Instruction cache line width
    int unsigned                 IcacheLineWidth;
    // Cache Type
    cache_type_t                 DCacheType;
    // Data cache ID
    int unsigned                 DcacheIdWidth;
    // Data cache size (in bytes)
    int unsigned                 DcacheByteSize;
    // Data cache associativity (number of ways)
    int unsigned                 DcacheSetAssoc;
    // Data cache line width
    int unsigned                 DcacheLineWidth;
    // Data cache flush on fence
    bit                          DcacheFlushOnFence;
    // Data cache invalidate on flush
    bit                          DcacheInvalidateOnFlush;
    // User field on data bus enable
    int unsigned                 DataUserEn;
    // Write-through data cache write buffer depth
    int unsigned                 WtDcacheWbufDepth;
    // User field on fetch bus enable
    int unsigned                 FetchUserEn;
    // Width of fetch user field
    int unsigned                 FetchUserWidth;
    // Is FPGA optimization of CV32A6 for Xilinx and Altera
    bit                          FpgaEn;
    // Is FPGA optimization for Altera FPGA
    bit                          FpgaAlteraEn;
    // Is Techno Cut instanciated
    bit                          TechnoCut;
    // Enable superscalar* with 2 issue ports and 2 commit ports.
    bit                          SuperscalarEn;
    // Number of commit ports. Forced to 2 if SuperscalarEn.
    int unsigned                 NrCommitPorts;
    // Load cycle latency number
    int unsigned                 NrLoadPipeRegs;
    // Store cycle latency number
    int unsigned                 NrStorePipeRegs;
    // Scoreboard length
    int unsigned                 NrScoreboardEntries;
    // Load buffer entry buffer
    int unsigned                 NrLoadBufEntries;
    // Maximum number of outstanding stores
    int unsigned                 MaxOutstandingStores;
    // Return address stack depth
    int unsigned                 RASDepth;
    // Branch target buffer entries
    int unsigned                 BTBEntries;
    // Branch history entries
    int unsigned                 BHTEntries;
    // MMU instruction TLB entries
    int unsigned                 InstrTlbEntries;
    // MMU data TLB entries
    int unsigned                 DataTlbEntries;
    // MMU option to use shared TLB
    bit unsigned                 UseSharedTlb;
    // MMU depth of shared TLB
    int unsigned                 SharedTlbDepth;
  } cva6_user_cfg_t;

  typedef struct packed {
    int unsigned XLEN;
    int unsigned VLEN;
    int unsigned PLEN;
    int unsigned GPLEN;
    bit IS_XLEN32;
    bit IS_XLEN64;
    int unsigned XLEN_ALIGN_BYTES;
    int unsigned ASID_WIDTH;
    int unsigned VMID_WIDTH;

    bit FpgaEn;
    bit FpgaAlteraEn;
    bit TechnoCut;

    bit          SuperscalarEn;
    int unsigned NrCommitPorts;
    int unsigned NrIssuePorts;
    bit          SpeculativeSb;

    int unsigned NrLoadPipeRegs;
    int unsigned NrStorePipeRegs;
    /// AXI parameters.
    int unsigned AxiAddrWidth;
    int unsigned AxiDataWidth;
    int unsigned AxiIdWidth;
    int unsigned AxiUserWidth;
    int unsigned MEM_TID_WIDTH;
    int unsigned NrLoadBufEntries;
    bit          RVF;
    bit          RVD;
    bit          XF16;
    bit          XF16ALT;
    bit          XF8;
    bit          XF8ALT;
    bit          RVA;
    bit          RVB;
    bit          ZKN;
    bit          RVV;
    bit          RVC;
    bit          RVH;
    bit          RVZCB;
    bit          RVZCMP;
    bit          RVSCLIC;
    bit          XFVec;
    bit          CvxifEn;
    bit          RVZiCond;
    bit          RVZicntr;
    bit          RVZihpm;

    int unsigned NR_SB_ENTRIES;
    int unsigned TRANS_ID_BITS;

    bit          FpPresent;
    bit          NSX;
    int unsigned FLen;
    bit          RVFVec;
    bit          XF16Vec;
    bit          XF16ALTVec;
    bit          XF8Vec;
    bit          XF8ALTVec;
    bit          FUSE;
    int unsigned NrRgprPorts;
    int unsigned NrWbPorts;
    bit          EnableAccelerator;
    bit          PerfCounterEn;
    bit          MmuPresent;
    bit          RVS;                //Supervisor mode
    bit          RVU;                //User mode

    logic [63:0] HaltAddress;
    logic [63:0] ExceptionAddress;
    int unsigned RASDepth;
    int unsigned BTBEntries;
    int unsigned BHTEntries;
    int unsigned InstrTlbEntries;
    int unsigned DataTlbEntries;
    bit unsigned UseSharedTlb;
    int unsigned SharedTlbDepth;
    int unsigned VpnLen;
    int unsigned PtLevels;

    logic [63:0]                 DmBaseAddress;
    bit                          TvalEn;
    bit                          ConformantTval;
    bit                          DirectVecOnly;
    int unsigned                 NrPMPEntries;
    logic [63:0][63:0]           PMPCfgRstVal;
    logic [63:0][63:0]           PMPAddrRstVal;
    bit [63:0]                   PMPEntryReadOnly;
    bit                          PMPNapotEn;
    noc_type_e                   NOCType;
    int unsigned                 CLICNumInterruptSrc;
    int unsigned                 NrNonIdempotentRules;
    logic [NrMaxRules-1:0][63:0] NonIdempotentAddrBase;
    logic [NrMaxRules-1:0][63:0] NonIdempotentLength;
    int unsigned                 NrExecuteRegionRules;
    logic [NrMaxRules-1:0][63:0] ExecuteRegionAddrBase;
    logic [NrMaxRules-1:0][63:0] ExecuteRegionLength;
    int unsigned                 NrCachedRegionRules;
    logic [NrMaxRules-1:0][63:0] CachedRegionAddrBase;
    logic [NrMaxRules-1:0][63:0] CachedRegionLength;
    int unsigned                 NrDataRegionRules;
    logic [NrMaxRules-1:0][63:0] DataRegionAddrBase;
    logic [NrMaxRules-1:0][63:0] DataRegionLength;
    logic [NrMaxRules-1:0]       DataRegionW;
    logic [NrMaxRules-1:0]       DataRegionAL;
    logic [NrMaxRules-1:0]       DataRegionAA;
    logic [NrMaxRules-1:0]       DataRegionRsrv;
    logic [NrMaxRules-1:0]       DataRegionDbg;
    int unsigned                 MaxOutstandingStores;
    bit                          DebugEn;
    bit                          NonIdemPotenceEn;       // Currently only used by V extension (Ara)
    bit                          AxiBurstWriteEn;

    int unsigned ICACHE_SET_ASSOC;
    int unsigned ICACHE_SET_ASSOC_WIDTH;
    int unsigned ICACHE_INDEX_WIDTH;
    int unsigned ICACHE_TAG_WIDTH;
    int unsigned ICACHE_LINE_WIDTH;
    int unsigned ICACHE_USER_LINE_WIDTH;
    cache_type_t DCacheType;
    int unsigned DcacheIdWidth;
    int unsigned DCACHE_SET_ASSOC;
    int unsigned DCACHE_SET_ASSOC_WIDTH;
    int unsigned DCACHE_INDEX_WIDTH;
    int unsigned DCACHE_TAG_WIDTH;
    int unsigned DCACHE_LINE_WIDTH;
    int unsigned DCACHE_USER_LINE_WIDTH;
    int unsigned DCACHE_USER_WIDTH;
    int unsigned DCACHE_OFFSET_WIDTH;
    int unsigned DCACHE_NUM_WORDS;

    int unsigned DCACHE_MAX_TX;

    bit DcacheFlushOnFence;
    bit DcacheInvalidateOnFlush;

    int unsigned DATA_USER_EN;
    int unsigned WtDcacheWbufDepth;
    int unsigned FETCH_USER_WIDTH;
    int unsigned FETCH_USER_EN;
    bit          AXI_USER_EN;

    int unsigned FETCH_WIDTH;
    int unsigned FETCH_ALIGN_BITS;
    int unsigned INSTR_PER_FETCH;
    int unsigned LOG2_INSTR_PER_FETCH;

    int unsigned ModeW;
    int unsigned ASIDW;
    int unsigned VMIDW;
    int unsigned PPNW;
    int unsigned GPPNW;
    vm_mode_t MODE_SV;
    int unsigned SV;
    int unsigned SVX;

    int unsigned X_NUM_RS;
    int unsigned X_ID_WIDTH;
    int unsigned X_RFR_WIDTH;
    int unsigned X_RFW_WIDTH;
    int unsigned X_NUM_HARTS;
    int unsigned X_HARTID_WIDTH;
    int unsigned X_DUALREAD;
    int unsigned X_DUALWRITE;
    int unsigned X_ISSUE_REGISTER_SPLIT;

  } cva6_cfg_t;

  /// Empty configuration to sanity check proper parameter passing. Whenever
  /// you develop a module that resides within the core, assign this constant.
  localparam cva6_cfg_t cva6_cfg_empty = cva6_cfg_t'(0);

  /// Utility function being called to check parameters. Not all values make
  /// sense for all parameters, here is the place to sanity check them.
  function automatic void check_cfg(cva6_cfg_t Cfg);
    // pragma translate_off
    assert (Cfg.RASDepth > 0);
    assert (Cfg.BTBEntries == 0 || (2 ** $clog2(Cfg.BTBEntries) == Cfg.BTBEntries));
    assert (Cfg.BHTEntries == 0 || (2 ** $clog2(Cfg.BHTEntries) == Cfg.BHTEntries));
    assert (Cfg.NrNonIdempotentRules <= NrMaxRules);
    assert (Cfg.NrExecuteRegionRules <= NrMaxRules);
    assert (Cfg.NrCachedRegionRules <= NrMaxRules);
    assert (Cfg.NrPMPEntries <= 64);
    assert (!(Cfg.SuperscalarEn && Cfg.RVZCMP));
    assert (Cfg.FETCH_WIDTH == 32 || Cfg.FETCH_WIDTH == 64)
    else $fatal(1, "[frontend] fetch width != not supported");
    // pragma translate_on
  endfunction

  function automatic logic range_check(logic [63:0] base, logic [63:0] len, logic [63:0] address);
    // if len is a power of two, and base is properly aligned, this check could be simplified
    // Extend base by one bit to prevent an overflow.
    return (address >= base) && (({1'b0, address}) < (65'(base) + len));
  endfunction : range_check


  function automatic logic is_inside_nonidempotent_regions(cva6_cfg_t Cfg, logic [63:0] address);
    logic [NrMaxRules-1:0] pass;
    pass = '0;
    for (int unsigned k = 0; k < Cfg.NrNonIdempotentRules; k++) begin
      pass[k] = range_check(Cfg.NonIdempotentAddrBase[k], Cfg.NonIdempotentLength[k], address);
    end
    return |pass;
  endfunction : is_inside_nonidempotent_regions

  function automatic logic is_inside_execute_regions(cva6_cfg_t Cfg, logic [63:0] address);
    // if we don't specify any region we assume everything is accessible
    logic [NrMaxRules-1:0] pass;
    if (Cfg.NrExecuteRegionRules != 0) begin
      pass = '0;
      for (int unsigned k = 0; k < Cfg.NrExecuteRegionRules; k++) begin
        pass[k] = range_check(Cfg.ExecuteRegionAddrBase[k], Cfg.ExecuteRegionLength[k], address);
      end
      return |pass;
    end else begin
      return 1;
    end
  endfunction : is_inside_execute_regions

  // P-15: the data-side counterpart of is_inside_execute_regions.
  //
  // Until this existed the core had THREE region predicates -- nonidempotent, execute, cacheable
  // -- and none of them governed data accesses: the only data-side fault source was PMP, so a
  // load or store to an unmapped address, to an error device, or above the top of the address
  // map completed silently and returned zero. RISC-V Privileged sec 3.6 sanctions exactly two
  // outcomes for an access that fails a PMA check (a precise access-fault exception, or an
  // imprecise bus-error interrupt); the core delivered neither.
  //
  // Deliberately identical in shape to is_inside_execute_regions, including the fail-open
  // default: NrDataRegionRules == 0 means "no data map configured" and permits everything. That
  // default is LOAD-BEARING. Every existing configuration leaves the field at 0, so adding this
  // predicate changes no behaviour anywhere until a config opts in by populating the rules.
  //
  // IMPORTANT -- the caller must pass the FULL PLEN-wide physical address, zero-extended to 64
  // bits, exactly as the instruction path does at pmp_data_if's fetch side. If a narrowed
  // address is passed instead, an access above the bus width is compared against its own
  // truncated value, found legal, and allowed through -- which is precisely the aliasing case
  // that silently corrupts memory today.
  function automatic logic is_inside_data_regions(cva6_cfg_t Cfg, logic [63:0] address);
    // if we don't specify any region we assume everything is accessible
    logic [NrMaxRules-1:0] pass;
    if (Cfg.NrDataRegionRules != 0) begin
      pass = '0;
      for (int unsigned k = 0; k < Cfg.NrDataRegionRules; k++) begin
        pass[k] = range_check(Cfg.DataRegionAddrBase[k], Cfg.DataRegionLength[k], address);
      end
      return |pass;
    end else begin
      return 1;
    end
  endfunction : is_inside_data_regions

  // P-15 case 4: is a STORE/AMO to `address` permitted by the per-region write attribute?
  //
  // Only meaningful once an address has already passed is_inside_data_regions -- an address
  // outside every rule is caught there and never reaches a W verdict. Deliberately reuses the
  // SAME rule indices and the SAME range_check as is_inside_data_regions, so the two predicates
  // can never disagree about which rule an address belongs to.
  //
  // Fail-open default, mirroring is_inside_data_regions: NrDataRegionRules == 0 means "no data
  // map configured" and permits every store, so this predicate is inert in every configuration
  // that has not opted into the map (DataRegionW is simply never consulted).
  function automatic logic is_write_permitted_data_regions(cva6_cfg_t Cfg, logic [63:0] address);
    logic [NrMaxRules-1:0] pass;
    if (Cfg.NrDataRegionRules != 0) begin
      pass = '0;
      for (int unsigned k = 0; k < Cfg.NrDataRegionRules; k++) begin
        pass[k] = range_check(Cfg.DataRegionAddrBase[k], Cfg.DataRegionLength[k], address) &
                  Cfg.DataRegionW[k];
      end
      return |pass;
    end else begin
      return 1;
    end
  endfunction : is_write_permitted_data_regions

  // ---------------------------------------------------------------------------------------------
  // PMA strategy Layer 1: the ATOMICITY and RESERVABILITY predicates, priv-spec v20211203 sec 3.6.3.
  //
  // CVA6 documents Atomicity and Reservability as "delegated to the underlying system"
  // (docs/01_cva6_user/PMA.rst). These three predicates are that delegation being fulfilled.
  //
  // All three are deliberately IDENTICAL IN SHAPE to is_write_permitted_data_regions above --
  // same rule indices, same range_check, same fail-open on NrDataRegionRules == 0 -- so the five
  // data-region predicates can be diffed against each other in review and can never disagree
  // about which rule an address belongs to. Resist any urge to "optimise" one of them differently.
  //
  // Each is only meaningful once an address has already passed is_inside_data_regions; an address
  // outside every rule is caught there and never reaches an attribute verdict.
  // ---------------------------------------------------------------------------------------------

  // Is an AMOLogical-class op (amoswap/amoand/amoor/amoxor) permitted at `address`?
  function automatic logic is_amo_logical_permitted_data_regions(cva6_cfg_t Cfg,
                                                                 logic [63:0] address);
    logic [NrMaxRules-1:0] pass;
    if (Cfg.NrDataRegionRules != 0) begin
      pass = '0;
      for (int unsigned k = 0; k < Cfg.NrDataRegionRules; k++) begin
        pass[k] = range_check(Cfg.DataRegionAddrBase[k], Cfg.DataRegionLength[k], address) &
                  Cfg.DataRegionAL[k];
      end
      return |pass;
    end else begin
      return 1;
    end
  endfunction : is_amo_logical_permitted_data_regions

  // Is an AMOArithmetic-class op (amoadd/amomax[u]/amomin[u]) permitted at `address`?
  function automatic logic is_amo_arith_permitted_data_regions(cva6_cfg_t Cfg,
                                                               logic [63:0] address);
    logic [NrMaxRules-1:0] pass;
    if (Cfg.NrDataRegionRules != 0) begin
      pass = '0;
      for (int unsigned k = 0; k < Cfg.NrDataRegionRules; k++) begin
        pass[k] = range_check(Cfg.DataRegionAddrBase[k], Cfg.DataRegionLength[k], address) &
                  Cfg.DataRegionAA[k];
      end
      return |pass;
    end else begin
      return 1;
    end
  endfunction : is_amo_arith_permitted_data_regions

  // Is `address` reservable, i.e. may an LR/SC pair target it? (priv-spec sec 3.6.3.2)
  //
  // NOTE this is NOT folded into is_inside_cacheable_regions below, even though on this SoC the
  // two happen to agree (both derive from supportsAcquireB). Two reasons: (1) that function has
  // NO fail-open branch -- it returns 0 when NrCachedRegionRules == 0 -- so using it as a fault
  // term would fault every LR/SC in any configuration that has not declared cached regions, which
  // is the opposite of the required default; (2) keeping a separate column lets Design declare a
  // RsrvNonEventual region that is not cacheable without disturbing the cache logic.
  function automatic logic is_reservable_data_regions(cva6_cfg_t Cfg, logic [63:0] address);
    logic [NrMaxRules-1:0] pass;
    if (Cfg.NrDataRegionRules != 0) begin
      pass = '0;
      for (int unsigned k = 0; k < Cfg.NrDataRegionRules; k++) begin
        pass[k] = range_check(Cfg.DataRegionAddrBase[k], Cfg.DataRegionLength[k], address) &
                  Cfg.DataRegionRsrv[k];
      end
      return |pass;
    end else begin
      return 1;
    end
  endfunction : is_reservable_data_regions

  // Does `address` fall in a region that is only addressable while the hart is in DEBUG MODE?
  //
  // MIRRORS ROCKET. rocket/TLB.scala:428 computes the same thing as
  //     deny_access_to_debug = mpu_priv <= PRV.M.U && DebugModuleKey.address.contains(paddr)
  // and ANDs !deny_access_to_debug into prot_r / prot_w / prot_x (:429/:430/:434) -- read, write
  // AND execute. Rocket encodes "in debug mode" by prepending the debug bit above the 2-bit
  // privilege field (mpu_priv = Cat(status.debug, priv), :415), so `<= PRV.M` means exactly
  // "not in debug mode". CVA6 has no debug bit in its priv field, so the debug_mode signal is
  // used directly -- equivalent, and simpler.
  //
  // Used by the INSTRUCTION side as well as the data side. The bounds come from the data-region
  // arrays because that is where the table lives, but the region is one physical range and the
  // I-side consults the same one -- exactly as Rocket uses a single address test for r/w/x.
  //
  // NOT A PMA, despite sharing this table. priv-spec sec 3.6: "PMAs are inherent properties of
  // the underlying hardware ... Unlike physical memory protection values described in Section
  // 3.7, PMAs do NOT VARY BY EXECUTION CONTEXT." This term does vary by context, so it belongs
  // to the sec 3.7 protection class. Two consequences worth knowing: sec 3.7's "Certain regions'
  // privileges can be hardwired -- for example, some regions might only ever be visible in
  // machine mode" is what sanctions it; and sec 3.7's "PMP violations are ALWAYS trapped
  // precisely" makes precise trapping MANDATORY for this term, not merely recommended as sec 3.6
  // has it for PMAs. It is therefore unaffected by the precise-vs-imprecise decision (Q1).
  //
  // NOT spec-mandated: neither Debug spec sec 2 (Debug Module) nor sec 3 (Sdext) says whether a
  // hart outside Debug Mode may access the DM region. This is a design decision, permitted but
  // not required. Do not write it up as a conformance fix.
  //
  // Deliberately a SEPARATE predicate rather than a debug_mode argument threaded through
  // is_inside_data_regions: that function is already landed, regressed and depended on, and
  // widening its signature would touch every caller for one region's sake. The caller ANDs this
  // with its own debug_mode and raises the same access fault it would for an unmapped address.
  //
  // Fail-open like the rest: NrDataRegionRules == 0 => 0 => nothing is debug-only => no new
  // fault in any configuration that has not opted into the map.
  function automatic logic is_debug_only_region(cva6_cfg_t Cfg, logic [63:0] address);
    logic [NrMaxRules-1:0] pass;
    pass = '0;
    if (Cfg.NrDataRegionRules != 0) begin
      for (int unsigned k = 0; k < Cfg.NrDataRegionRules; k++) begin
        pass[k] = range_check(Cfg.DataRegionAddrBase[k], Cfg.DataRegionLength[k], address) &
                  Cfg.DataRegionDbg[k];
      end
    end
    return |pass;
  endfunction : is_debug_only_region

  function automatic logic is_inside_cacheable_regions(cva6_cfg_t Cfg, logic [63:0] address);
    automatic logic [NrMaxRules-1:0] pass;
    pass = '0;
    for (int unsigned k = 0; k < Cfg.NrCachedRegionRules; k++) begin
      pass[k] = range_check(Cfg.CachedRegionAddrBase[k], Cfg.CachedRegionLength[k], address);
    end
    return |pass;
  endfunction : is_inside_cacheable_regions

endpackage
