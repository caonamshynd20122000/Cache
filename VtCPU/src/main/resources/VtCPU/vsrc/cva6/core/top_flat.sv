// VT v2 (route δ, pulp-v2 core) — FLATTEN + §6 AXI FLATTEN step.
//
// Flattened, plain-logic variant of the v2 blackbox top (`cva6_top`). This wrapper exists
// so a Chisel `BlackBox` (vt.VtCva6BlackBox) can bind by NAMED SCALAR ports instead of
// SystemVerilog packed structs (which Chisel cannot name-bind across the seam).
//
// What it does (and ONLY this):
//   - INSTANTIATES `cva6_top` (CVA6Cfg baked to the wb config; rest default), and
//   - packs/unpacks the `dc_tap_*` D$-tap STRUCT ports AND the native AXI master
//     (`noc_req_o`/`noc_resp_i`, = ariane_axi::{req_t,resp_t}, §6 flatten) to/from flat plain-
//     `logic` ports via EXPLICIT, per-field combinational `assign`s (no opaque bitcast).
//   - The `[2:0]` D$ request/response arrays are DE-ARRAYED into per-port leaf ports, suffix
//     `_p0` (=PTW), `_p1` (=LD), `_p2` (=ST).
//   - RVFI / CVXIF are NOT surfaced at the seam (route-δ SoC does not use them): cvxif_resp_i is
//     tied 0, rvfi_probes_o / cvxif_req_o left dangling. `trace_o` is tied 0.
//
// pulp-v2 deltas vs the v1 flat wrapper:
//   - widths come from CVA6Cfg.* (config_pkg refactor), not ariane_pkg globals.
//   - NO L15 port (pulp-v2 has no OpenPiton WT path); CLIC is tied inside cva6_top.
//   - rvfi is `rvfi_probes_o` (dangled), not the v1 `rvfi_o`.
//   - The flat port NAME/field/width contract is otherwise IDENTICAL to v1 (FLAT-PORTMAP.md) —
//     the Chisel BlackBox binds unchanged.
//
// No other logic. Pure combinational glue. Single synchronous clock (the wrapped core's clk_i).
//
// Lint: verilator --lint-only -f Flist.core_flat --top-module top_flat

`include "cvxif_types.svh"
`include "rvfi_types.svh"

module top_flat
  import ariane_pkg::*;
#(
    parameter config_pkg::cva6_cfg_t CVA6Cfg = build_config_pkg::build_config(cva6_config_pkg::cva6_cfg),
    parameter int unsigned TracePortSz = 128,   // sized by the tile; trace_o tied 0
    // D$-tap bundle types (config-derived; identical layout to cva6's internal localparam types)
    localparam type dcache_req_i_t = struct packed {
      logic [CVA6Cfg.DCACHE_INDEX_WIDTH-1:0] address_index;
      logic [CVA6Cfg.DCACHE_TAG_WIDTH-1:0]   address_tag;
      logic [CVA6Cfg.XLEN-1:0]               data_wdata;
      logic [CVA6Cfg.DCACHE_USER_WIDTH-1:0]  data_wuser;
      logic                                  data_req;
      logic                                  data_we;
      logic [(CVA6Cfg.XLEN/8)-1:0]           data_be;
      logic [1:0]                            data_size;
      logic [CVA6Cfg.DcacheIdWidth-1:0]      data_id;
      logic                                  kill_req;
      logic                                  tag_valid;
    },
    localparam type dcache_req_o_t = struct packed {
      logic                                 data_gnt;
      logic                                 data_rvalid;
      logic [CVA6Cfg.DcacheIdWidth-1:0]     data_rid;
      logic [CVA6Cfg.XLEN-1:0]              data_rdata;
      logic [CVA6Cfg.DCACHE_USER_WIDTH-1:0] data_ruser;
    },
    // AXI types (inline structs mirroring cva6s cva6.sv; cva6s dropped core/include/ariane_axi_pkg)
    localparam type axi_ar_chan_t = struct packed {
      logic [CVA6Cfg.AxiIdWidth-1:0]   id;
      logic [CVA6Cfg.AxiAddrWidth-1:0] addr;
      axi_pkg::len_t                   len;
      axi_pkg::size_t                  size;
      axi_pkg::burst_t                 burst;
      logic                            lock;
      axi_pkg::cache_t                 cache;
      axi_pkg::prot_t                  prot;
      axi_pkg::qos_t                   qos;
      axi_pkg::region_t                region;
      logic [CVA6Cfg.AxiUserWidth-1:0] user;
    },
    localparam type axi_aw_chan_t = struct packed {
      logic [CVA6Cfg.AxiIdWidth-1:0]   id;
      logic [CVA6Cfg.AxiAddrWidth-1:0] addr;
      axi_pkg::len_t                   len;
      axi_pkg::size_t                  size;
      axi_pkg::burst_t                 burst;
      logic                            lock;
      axi_pkg::cache_t                 cache;
      axi_pkg::prot_t                  prot;
      axi_pkg::qos_t                   qos;
      axi_pkg::region_t                region;
      axi_pkg::atop_t                  atop;
      logic [CVA6Cfg.AxiUserWidth-1:0] user;
    },
    localparam type axi_w_chan_t = struct packed {
      logic [CVA6Cfg.AxiDataWidth-1:0]     data;
      logic [(CVA6Cfg.AxiDataWidth/8)-1:0] strb;
      logic                                last;
      logic [CVA6Cfg.AxiUserWidth-1:0]     user;
    },
    localparam type b_chan_t = struct packed {
      logic [CVA6Cfg.AxiIdWidth-1:0]   id;
      axi_pkg::resp_t                  resp;
      logic [CVA6Cfg.AxiUserWidth-1:0] user;
    },
    localparam type r_chan_t = struct packed {
      logic [CVA6Cfg.AxiIdWidth-1:0]   id;
      logic [CVA6Cfg.AxiDataWidth-1:0] data;
      axi_pkg::resp_t                  resp;
      logic                            last;
      logic [CVA6Cfg.AxiUserWidth-1:0] user;
    },
    localparam type noc_req_t = struct packed {
      axi_aw_chan_t aw;
      logic         aw_valid;
      axi_w_chan_t  w;
      logic         w_valid;
      logic         b_ready;
      axi_ar_chan_t ar;
      logic         ar_valid;
      logic         r_ready;
    },
    localparam type noc_resp_t = struct packed {
      logic    aw_ready;
      logic    ar_ready;
      logic    w_ready;
      logic    b_valid;
      b_chan_t b;
      logic    r_valid;
      r_chan_t r;
    }
) (
    input  logic                            clk_i,
    input  logic                            rst_ni,
    // static config
    input  logic [CVA6Cfg.VLEN-1:0]         boot_addr_i,
    input  logic [CVA6Cfg.XLEN-1:0]         hart_id_i,
    // interrupts / timer / debug
    input  logic [1:0]                      irq_i,
    input  logic                            ipi_i,
    input  logic                            time_irq_i,
    input  logic                            debug_req_i,
    // trace (tied 0; CVA6 emits RVFI internally — not surfaced to the BlackBox seam)
    output logic [TracePortSz-1:0]          trace_o,

    // ==================================================================================
    // ACCELERATOR SEAM (CVA6<->vector accelerator), ALWAYS PRESENT at the BlackBox boundary.
    // This is the upstream CVA6 CV-X-IF / acc-dispatch interface, flattened. It is surfaced
    // UNCONDITIONALLY so the core is accelerator-READY for a future integration team without
    // re-extracting the blackbox: the ports are a fixed contract here.
    //   - WITHOUT `ENABLE_RVV` (default scalar core): RVV/acc is OFF; these outputs are TIED 0
    //     and the inputs are ignored (see the tie-off below). The core is a normal scalar core.
    //   - WITH `ENABLE_RVV` (accelerator build): the ports carry acc_pkg::cva6_to_acc_t (OUTPUT) /
    //     acc_to_cva6_t (INPUT); AraVtUnit binds them to the vector unit (Gate 3/4b).
    // Widths are pinned to cv64a6_imafdcv_sv39 (XLEN=64, sv39: PLEN=56/PPNW=44, GPLEN=41,
    // VLEN=64, TRANS_ID=3) so the seam is config-stable and acc_pkg-independent in the scalar build.
    // ==================================================================================
    // ---- cva6_to_acc_t.acc_req (accelerator_req_t) : OUTPUT ----
    output logic                                  acc_req_req_valid_o,
    output logic                                  acc_req_resp_ready_o,
    output riscv::instruction_t                   acc_req_insn_o,
    output logic [riscv::XLEN-1:0]                acc_req_rs1_o,
    output logic [riscv::XLEN-1:0]                acc_req_rs2_o,
    output fpnew_pkg::roundmode_e                 acc_req_frm_o,
    output logic [2:0]                            acc_req_trans_id_o,      // ACC_TRANS_ID_BITS=3
    output logic                                  acc_req_store_pending_o,
    output logic                                  acc_req_acc_cons_en_o,
    output logic                                  acc_req_inval_ready_o,
    // ---- cva6_to_acc_t.acc_mmu_en + acc_mmu_resp (acc_mmu_resp_t) : OUTPUT ----
    output logic                                  acc_mmu_en_o,
    output logic                                  acc_mmu_resp_dtlb_hit_o,
    output logic [43:0]                           acc_mmu_resp_dtlb_ppn_o, // ACC_PPNW=PLEN-12=44
    output logic                                  acc_mmu_resp_valid_o,
    output logic [riscv::PLEN-1:0]                acc_mmu_resp_paddr_o,
    output logic [riscv::XLEN-1:0]                acc_mmu_resp_excpt_cause_o,
    output logic [riscv::XLEN-1:0]                acc_mmu_resp_excpt_tval_o,
    output logic [40:0]                           acc_mmu_resp_excpt_tval2_o, // ACC_GPLEN=41
    output logic [31:0]                           acc_mmu_resp_excpt_tinst_o,
    output logic                                  acc_mmu_resp_excpt_gva_o,
    output logic                                  acc_mmu_resp_excpt_valid_o,

    // ---- acc_to_cva6_t.acc_resp (accelerator_resp_t) : INPUT ----
    input  logic                                  acc_resp_req_ready_i,
    input  logic                                  acc_resp_resp_valid_i,
    input  logic [riscv::XLEN-1:0]                acc_resp_result_i,
    input  logic [2:0]                            acc_resp_trans_id_i,     // ACC_TRANS_ID_BITS=3
    input  logic [riscv::XLEN-1:0]                acc_resp_excpt_cause_i,
    input  logic [riscv::XLEN-1:0]                acc_resp_excpt_tval_i,
    input  logic [40:0]                           acc_resp_excpt_tval2_i,  // ACC_GPLEN=41
    input  logic [31:0]                           acc_resp_excpt_tinst_i,
    input  logic                                  acc_resp_excpt_gva_i,
    input  logic                                  acc_resp_excpt_valid_i,
    input  logic                                  acc_resp_store_pending_i,
    input  logic                                  acc_resp_store_complete_i,
    input  logic                                  acc_resp_load_complete_i,
    input  logic [4:0]                            acc_resp_fflags_i,
    input  logic                                  acc_resp_fflags_valid_i,
    input  logic                                  acc_resp_inval_valid_i,
    input  logic [63:0]                           acc_resp_inval_addr_i,
    // ---- acc_to_cva6_t.acc_mmu_req (acc_mmu_req_t) : INPUT ----
    input  logic                                  acc_mmu_req_misaligned_ex_i,
    input  logic                                  acc_mmu_req_req_i,
    input  logic [63:0]                           acc_mmu_req_vaddr_i,     // ACC_VLEN=64
    input  logic                                  acc_mmu_req_is_store_i,

    // ==================================================================================
    // §6 FLATTEN: CVA6 native AXI master — flat plain-logic ports (was noc_req_t/noc_resp_t,
    // = ariane_axi::{req_t,resp_t}). Field/width 1:1 with vt.VtCva6BlackBox §"AXI master".
    // ==================================================================================
    // ---- AW (req) ----
    output logic                            axi_req_o_aw_valid,
    output logic [CVA6Cfg.AxiIdWidth-1:0]                 axi_req_o_aw_bits_id,
    output logic [CVA6Cfg.AxiAddrWidth-1:0]               axi_req_o_aw_bits_addr,
    output axi_pkg::len_t                   axi_req_o_aw_bits_len,
    output axi_pkg::size_t                  axi_req_o_aw_bits_size,
    output axi_pkg::burst_t                 axi_req_o_aw_bits_burst,
    output logic                            axi_req_o_aw_bits_lock,
    output axi_pkg::cache_t                 axi_req_o_aw_bits_cache,
    output axi_pkg::prot_t                  axi_req_o_aw_bits_prot,
    output axi_pkg::qos_t                   axi_req_o_aw_bits_qos,
    output axi_pkg::region_t                axi_req_o_aw_bits_region,
    output axi_pkg::atop_t                  axi_req_o_aw_bits_atop,
    output logic [CVA6Cfg.AxiUserWidth-1:0]               axi_req_o_aw_bits_user,
    // ---- W (req) ----
    output logic                            axi_req_o_w_valid,
    output logic [CVA6Cfg.AxiDataWidth-1:0]               axi_req_o_w_bits_data,
    output logic [(CVA6Cfg.AxiDataWidth/8)-1:0]               axi_req_o_w_bits_strb,
    output logic                            axi_req_o_w_bits_last,
    output logic [CVA6Cfg.AxiUserWidth-1:0]               axi_req_o_w_bits_user,
    // ---- B (req side: ready) ----
    output logic                            axi_req_o_b_ready,
    // ---- AR (req) ----
    output logic                            axi_req_o_ar_valid,
    output logic [CVA6Cfg.AxiIdWidth-1:0]                 axi_req_o_ar_bits_id,
    output logic [CVA6Cfg.AxiAddrWidth-1:0]               axi_req_o_ar_bits_addr,
    output axi_pkg::len_t                   axi_req_o_ar_bits_len,
    output axi_pkg::size_t                  axi_req_o_ar_bits_size,
    output axi_pkg::burst_t                 axi_req_o_ar_bits_burst,
    output logic                            axi_req_o_ar_bits_lock,
    output axi_pkg::cache_t                 axi_req_o_ar_bits_cache,
    output axi_pkg::prot_t                  axi_req_o_ar_bits_prot,
    output axi_pkg::qos_t                   axi_req_o_ar_bits_qos,
    output axi_pkg::region_t                axi_req_o_ar_bits_region,
    output logic [CVA6Cfg.AxiUserWidth-1:0]               axi_req_o_ar_bits_user,
    // ---- R (req side: ready) ----
    output logic                            axi_req_o_r_ready,
    // ---- AW/W/AR ready (resp) ----
    input  logic                            axi_resp_i_aw_ready,
    input  logic                            axi_resp_i_w_ready,
    input  logic                            axi_resp_i_ar_ready,
    // ---- B (resp) ----
    input  logic                            axi_resp_i_b_valid,
    input  logic [CVA6Cfg.AxiIdWidth-1:0]                 axi_resp_i_b_bits_id,
    input  axi_pkg::resp_t                  axi_resp_i_b_bits_resp,
    input  logic [CVA6Cfg.AxiUserWidth-1:0]               axi_resp_i_b_bits_user,
    // ---- R (resp) ----
    input  logic                            axi_resp_i_r_valid,
    input  logic [CVA6Cfg.AxiIdWidth-1:0]                 axi_resp_i_r_bits_id,
    input  logic [CVA6Cfg.AxiDataWidth-1:0]               axi_resp_i_r_bits_data,
    input  axi_pkg::resp_t                  axi_resp_i_r_bits_resp,
    input  logic                            axi_resp_i_r_bits_last,
    input  logic [CVA6Cfg.AxiUserWidth-1:0]               axi_resp_i_r_bits_user,

    // ==================================================================================
    // VT D$ tap bundle — FLATTENED plain-logic ports (the reason this wrapper exists)
    // ==================================================================================
    // ---- dc_tap_req_o : dcache_req_i_t [2:0]  (core→adapter, OUTPUT) — de-arrayed ----
    // p0 = PTW
    output logic [CVA6Cfg.DCACHE_INDEX_WIDTH-1:0] dc_req_address_index_p0_o,
    output logic [CVA6Cfg.DCACHE_TAG_WIDTH-1:0]   dc_req_address_tag_p0_o,
    output logic [CVA6Cfg.XLEN-1:0]               dc_req_data_wdata_p0_o,
    output logic [CVA6Cfg.DCACHE_USER_WIDTH-1:0]  dc_req_data_wuser_p0_o,
    output logic                                  dc_req_data_req_p0_o,
    output logic                                  dc_req_data_we_p0_o,
    output logic [(CVA6Cfg.XLEN/8)-1:0]           dc_req_data_be_p0_o,
    output logic [1:0]                            dc_req_data_size_p0_o,
    output logic [CVA6Cfg.DcacheIdWidth-1:0]      dc_req_data_id_p0_o,
    output logic                                  dc_req_kill_req_p0_o,
    output logic                                  dc_req_tag_valid_p0_o,
    // p1 = LD
    output logic [CVA6Cfg.DCACHE_INDEX_WIDTH-1:0] dc_req_address_index_p1_o,
    output logic [CVA6Cfg.DCACHE_TAG_WIDTH-1:0]   dc_req_address_tag_p1_o,
    output logic [CVA6Cfg.XLEN-1:0]               dc_req_data_wdata_p1_o,
    output logic [CVA6Cfg.DCACHE_USER_WIDTH-1:0]  dc_req_data_wuser_p1_o,
    output logic                                  dc_req_data_req_p1_o,
    output logic                                  dc_req_data_we_p1_o,
    output logic [(CVA6Cfg.XLEN/8)-1:0]           dc_req_data_be_p1_o,
    output logic [1:0]                            dc_req_data_size_p1_o,
    output logic [CVA6Cfg.DcacheIdWidth-1:0]      dc_req_data_id_p1_o,
    output logic                                  dc_req_kill_req_p1_o,
    output logic                                  dc_req_tag_valid_p1_o,
    // p2 = ST
    output logic [CVA6Cfg.DCACHE_INDEX_WIDTH-1:0] dc_req_address_index_p2_o,
    output logic [CVA6Cfg.DCACHE_TAG_WIDTH-1:0]   dc_req_address_tag_p2_o,
    output logic [CVA6Cfg.XLEN-1:0]               dc_req_data_wdata_p2_o,
    output logic [CVA6Cfg.DCACHE_USER_WIDTH-1:0]  dc_req_data_wuser_p2_o,
    output logic                                  dc_req_data_req_p2_o,
    output logic                                  dc_req_data_we_p2_o,
    output logic [(CVA6Cfg.XLEN/8)-1:0]           dc_req_data_be_p2_o,
    output logic [1:0]                            dc_req_data_size_p2_o,
    output logic [CVA6Cfg.DcacheIdWidth-1:0]      dc_req_data_id_p2_o,
    output logic                                  dc_req_kill_req_p2_o,
    output logic                                  dc_req_tag_valid_p2_o,

    // ---- dc_tap_resp_i : dcache_req_o_t [2:0]  (adapter→core, INPUT) — de-arrayed ----
    // p0 = PTW
    input  logic                                  dc_resp_data_gnt_p0_i,
    input  logic                                  dc_resp_data_rvalid_p0_i,
    input  logic [CVA6Cfg.DcacheIdWidth-1:0]      dc_resp_data_rid_p0_i,
    input  logic [CVA6Cfg.XLEN-1:0]               dc_resp_data_rdata_p0_i,
    input  logic [CVA6Cfg.DCACHE_USER_WIDTH-1:0]  dc_resp_data_ruser_p0_i,
    // p1 = LD
    input  logic                                  dc_resp_data_gnt_p1_i,
    input  logic                                  dc_resp_data_rvalid_p1_i,
    input  logic [CVA6Cfg.DcacheIdWidth-1:0]      dc_resp_data_rid_p1_i,
    input  logic [CVA6Cfg.XLEN-1:0]               dc_resp_data_rdata_p1_i,
    input  logic [CVA6Cfg.DCACHE_USER_WIDTH-1:0]  dc_resp_data_ruser_p1_i,
    // p2 = ST
    input  logic                                  dc_resp_data_gnt_p2_i,
    input  logic                                  dc_resp_data_rvalid_p2_i,
    input  logic [CVA6Cfg.DcacheIdWidth-1:0]      dc_resp_data_rid_p2_i,
    input  logic [CVA6Cfg.XLEN-1:0]               dc_resp_data_rdata_p2_i,
    input  logic [CVA6Cfg.DCACHE_USER_WIDTH-1:0]  dc_resp_data_ruser_p2_i,

    // ---- dc_tap_amo_req_o : amo_req_t  (core→adapter, OUTPUT) ----
    output logic                                  dc_amo_req_req_o,
    output ariane_pkg::amo_t                      dc_amo_req_amo_op_o,
    output logic [1:0]                            dc_amo_req_size_o,
    output logic [63:0]                           dc_amo_req_operand_a_o,
    output logic [63:0]                           dc_amo_req_operand_b_o,

    // ---- dc_tap_amo_resp_i : amo_resp_t  (adapter→core, INPUT) ----
    input  logic                                  dc_amo_resp_ack_i,
    input  logic [63:0]                           dc_amo_resp_result_i,

    // ---- already-flat tap logic ports — pass through 1:1, names preserved ----
    output logic                                  dc_tap_flush_o,
    input  logic                                  dc_tap_flush_ack_i,
    output logic                                  dc_tap_enable_o,
    input  logic                                  dc_tap_wbuffer_empty_i,
    input  logic                                  dc_tap_ongoing_write_i,
    input  logic                                  dc_tap_busy_i,
    input  logic                                  dc_tap_miss_i
);

  // ----------------------------------------------------------------------------------
  // Internal struct nets that bind to the wrapped struct-typed top, then fan out to the
  // flat leaf ports via explicit per-field assigns below.
  // ----------------------------------------------------------------------------------
  dcache_req_i_t [2:0] dc_tap_req;        // core→adapter (driven by core)
  dcache_req_o_t [2:0] dc_tap_resp;       // adapter→core (driven by flat inputs)
  amo_req_t            dc_tap_amo_req;     // core→adapter (driven by core)
  amo_resp_t           dc_tap_amo_resp;    // adapter→core (driven by flat inputs)

  // §6: AXI master struct nets (packed to / unpacked from the flat leaf ports below).
  noc_req_t  axi_req;             // core→AXI (driven by core)
  noc_resp_t axi_resp;            // AXI→core (driven by flat inputs)

  assign trace_o = '0;                    // no trace at the seam (MVP)

  // ==================================================================================
  // PACK / UNPACK — explicit, bit-exact, one flat port per struct leaf field.
  // ==================================================================================

  // ---- dc_tap_req (dcache_req_i_t[2:0]) : struct field -> flat OUTPUT (core→adapter) ----
  // p0 = PTW
  assign dc_req_address_index_p0_o = dc_tap_req[0].address_index;
  assign dc_req_address_tag_p0_o   = dc_tap_req[0].address_tag;
  assign dc_req_data_wdata_p0_o    = dc_tap_req[0].data_wdata;
  assign dc_req_data_wuser_p0_o    = dc_tap_req[0].data_wuser;
  assign dc_req_data_req_p0_o      = dc_tap_req[0].data_req;
  assign dc_req_data_we_p0_o       = dc_tap_req[0].data_we;
  assign dc_req_data_be_p0_o       = dc_tap_req[0].data_be;
  assign dc_req_data_size_p0_o     = dc_tap_req[0].data_size;
  assign dc_req_data_id_p0_o       = dc_tap_req[0].data_id;
  assign dc_req_kill_req_p0_o      = dc_tap_req[0].kill_req;
  assign dc_req_tag_valid_p0_o     = dc_tap_req[0].tag_valid;
  // p1 = LD
  assign dc_req_address_index_p1_o = dc_tap_req[1].address_index;
  assign dc_req_address_tag_p1_o   = dc_tap_req[1].address_tag;
  assign dc_req_data_wdata_p1_o    = dc_tap_req[1].data_wdata;
  assign dc_req_data_wuser_p1_o    = dc_tap_req[1].data_wuser;
  assign dc_req_data_req_p1_o      = dc_tap_req[1].data_req;
  assign dc_req_data_we_p1_o       = dc_tap_req[1].data_we;
  assign dc_req_data_be_p1_o       = dc_tap_req[1].data_be;
  assign dc_req_data_size_p1_o     = dc_tap_req[1].data_size;
  assign dc_req_data_id_p1_o       = dc_tap_req[1].data_id;
  assign dc_req_kill_req_p1_o      = dc_tap_req[1].kill_req;
  assign dc_req_tag_valid_p1_o     = dc_tap_req[1].tag_valid;
  // p2 = ST
  assign dc_req_address_index_p2_o = dc_tap_req[2].address_index;
  assign dc_req_address_tag_p2_o   = dc_tap_req[2].address_tag;
  assign dc_req_data_wdata_p2_o    = dc_tap_req[2].data_wdata;
  assign dc_req_data_wuser_p2_o    = dc_tap_req[2].data_wuser;
  assign dc_req_data_req_p2_o      = dc_tap_req[2].data_req;
  assign dc_req_data_we_p2_o       = dc_tap_req[2].data_we;
  assign dc_req_data_be_p2_o       = dc_tap_req[2].data_be;
  assign dc_req_data_size_p2_o     = dc_tap_req[2].data_size;
  assign dc_req_data_id_p2_o       = dc_tap_req[2].data_id;
  assign dc_req_kill_req_p2_o      = dc_tap_req[2].kill_req;
  assign dc_req_tag_valid_p2_o     = dc_tap_req[2].tag_valid;

  // ---- dc_tap_resp (dcache_req_o_t[2:0]) : flat INPUT -> struct field (adapter→core) ----
  // p0 = PTW
  assign dc_tap_resp[0].data_gnt    = dc_resp_data_gnt_p0_i;
  assign dc_tap_resp[0].data_rvalid = dc_resp_data_rvalid_p0_i;
  assign dc_tap_resp[0].data_rid    = dc_resp_data_rid_p0_i;
  assign dc_tap_resp[0].data_rdata  = dc_resp_data_rdata_p0_i;
  assign dc_tap_resp[0].data_ruser  = dc_resp_data_ruser_p0_i;
  // p1 = LD
  assign dc_tap_resp[1].data_gnt    = dc_resp_data_gnt_p1_i;
  assign dc_tap_resp[1].data_rvalid = dc_resp_data_rvalid_p1_i;
  assign dc_tap_resp[1].data_rid    = dc_resp_data_rid_p1_i;
  assign dc_tap_resp[1].data_rdata  = dc_resp_data_rdata_p1_i;
  assign dc_tap_resp[1].data_ruser  = dc_resp_data_ruser_p1_i;
  // p2 = ST
  assign dc_tap_resp[2].data_gnt    = dc_resp_data_gnt_p2_i;
  assign dc_tap_resp[2].data_rvalid = dc_resp_data_rvalid_p2_i;
  assign dc_tap_resp[2].data_rid    = dc_resp_data_rid_p2_i;
  assign dc_tap_resp[2].data_rdata  = dc_resp_data_rdata_p2_i;
  assign dc_tap_resp[2].data_ruser  = dc_resp_data_ruser_p2_i;

  // ---- dc_tap_amo_req (amo_req_t) : struct field -> flat OUTPUT (core→adapter) ----
  assign dc_amo_req_req_o       = dc_tap_amo_req.req;
  assign dc_amo_req_amo_op_o    = dc_tap_amo_req.amo_op;
  assign dc_amo_req_size_o      = dc_tap_amo_req.size;
  assign dc_amo_req_operand_a_o = dc_tap_amo_req.operand_a;
  assign dc_amo_req_operand_b_o = dc_tap_amo_req.operand_b;

  // ---- dc_tap_amo_resp (amo_resp_t) : flat INPUT -> struct field (adapter→core) ----
  assign dc_tap_amo_resp.ack    = dc_amo_resp_ack_i;
  assign dc_tap_amo_resp.result = dc_amo_resp_result_i;

  // ---- §6 AXI req (noc_req_t) : struct field -> flat OUTPUT (core→AXI) ----
  assign axi_req_o_aw_valid       = axi_req.aw_valid;
  assign axi_req_o_aw_bits_id     = axi_req.aw.id;
  assign axi_req_o_aw_bits_addr   = axi_req.aw.addr;
  assign axi_req_o_aw_bits_len    = axi_req.aw.len;
  assign axi_req_o_aw_bits_size   = axi_req.aw.size;
  assign axi_req_o_aw_bits_burst  = axi_req.aw.burst;
  assign axi_req_o_aw_bits_lock   = axi_req.aw.lock;
  assign axi_req_o_aw_bits_cache  = axi_req.aw.cache;
  assign axi_req_o_aw_bits_prot   = axi_req.aw.prot;
  assign axi_req_o_aw_bits_qos    = axi_req.aw.qos;
  assign axi_req_o_aw_bits_region = axi_req.aw.region;
  assign axi_req_o_aw_bits_atop   = axi_req.aw.atop;
  assign axi_req_o_aw_bits_user   = axi_req.aw.user;
  assign axi_req_o_w_valid     = axi_req.w_valid;
  assign axi_req_o_w_bits_data = axi_req.w.data;
  assign axi_req_o_w_bits_strb = axi_req.w.strb;
  assign axi_req_o_w_bits_last = axi_req.w.last;
  assign axi_req_o_w_bits_user = axi_req.w.user;
  assign axi_req_o_b_ready     = axi_req.b_ready;
  assign axi_req_o_ar_valid       = axi_req.ar_valid;
  assign axi_req_o_ar_bits_id     = axi_req.ar.id;
  assign axi_req_o_ar_bits_addr   = axi_req.ar.addr;
  assign axi_req_o_ar_bits_len    = axi_req.ar.len;
  assign axi_req_o_ar_bits_size   = axi_req.ar.size;
  assign axi_req_o_ar_bits_burst  = axi_req.ar.burst;
  assign axi_req_o_ar_bits_lock   = axi_req.ar.lock;
  assign axi_req_o_ar_bits_cache  = axi_req.ar.cache;
  assign axi_req_o_ar_bits_prot   = axi_req.ar.prot;
  assign axi_req_o_ar_bits_qos    = axi_req.ar.qos;
  assign axi_req_o_ar_bits_region = axi_req.ar.region;
  assign axi_req_o_ar_bits_user   = axi_req.ar.user;
  assign axi_req_o_r_ready     = axi_req.r_ready;

  // ---- §6 AXI resp (noc_resp_t) : flat INPUT -> struct field (AXI→core) ----
  assign axi_resp.aw_ready = axi_resp_i_aw_ready;
  assign axi_resp.w_ready  = axi_resp_i_w_ready;
  assign axi_resp.ar_ready = axi_resp_i_ar_ready;
  assign axi_resp.b_valid  = axi_resp_i_b_valid;
  assign axi_resp.b.id     = axi_resp_i_b_bits_id;
  assign axi_resp.b.resp   = axi_resp_i_b_bits_resp;
  assign axi_resp.b.user   = axi_resp_i_b_bits_user;
  assign axi_resp.r_valid  = axi_resp_i_r_valid;
  assign axi_resp.r.id     = axi_resp_i_r_bits_id;
  assign axi_resp.r.data   = axi_resp_i_r_bits_data;
  assign axi_resp.r.resp   = axi_resp_i_r_bits_resp;
  assign axi_resp.r.last   = axi_resp_i_r_bits_last;
  assign axi_resp.r.user   = axi_resp_i_r_bits_user;

`ifdef ENABLE_RVV
  // ----------------------------------------------------------------------------------
  // ENABLE_RVV: acc bundle struct nets bound to the wrapped top's cvxif ports, fanned to
  // the flat leaf ports above. acc_req_bundle = cva6_to_acc_t (core->acc, driven by core);
  // acc_resp_bundle = acc_to_cva6_t (acc->core, driven by flat inputs).
  // ----------------------------------------------------------------------------------
  acc_pkg::cva6_to_acc_t acc_req_bundle;   // core->acc (driven by core)
  acc_pkg::acc_to_cva6_t acc_resp_bundle;  // acc->core (driven by flat inputs)

  // ---- cva6_to_acc_t : struct field -> flat OUTPUT (core->acc) ----
  assign acc_req_req_valid_o        = acc_req_bundle.acc_req.req_valid;
  assign acc_req_resp_ready_o       = acc_req_bundle.acc_req.resp_ready;
  assign acc_req_insn_o             = acc_req_bundle.acc_req.insn;
  assign acc_req_rs1_o              = acc_req_bundle.acc_req.rs1;
  assign acc_req_rs2_o              = acc_req_bundle.acc_req.rs2;
  assign acc_req_frm_o              = acc_req_bundle.acc_req.frm;
  assign acc_req_trans_id_o         = acc_req_bundle.acc_req.trans_id;
  assign acc_req_store_pending_o    = acc_req_bundle.acc_req.store_pending;
  assign acc_req_acc_cons_en_o      = acc_req_bundle.acc_req.acc_cons_en;
  assign acc_req_inval_ready_o      = acc_req_bundle.acc_req.inval_ready;
  assign acc_mmu_en_o               = acc_req_bundle.acc_mmu_en;
  assign acc_mmu_resp_dtlb_hit_o    = acc_req_bundle.acc_mmu_resp.acc_mmu_dtlb_hit;
  assign acc_mmu_resp_dtlb_ppn_o    = acc_req_bundle.acc_mmu_resp.acc_mmu_dtlb_ppn;
  assign acc_mmu_resp_valid_o       = acc_req_bundle.acc_mmu_resp.acc_mmu_valid;
  assign acc_mmu_resp_paddr_o       = acc_req_bundle.acc_mmu_resp.acc_mmu_paddr;
  assign acc_mmu_resp_excpt_cause_o = acc_req_bundle.acc_mmu_resp.acc_mmu_exception.cause;
  assign acc_mmu_resp_excpt_tval_o  = acc_req_bundle.acc_mmu_resp.acc_mmu_exception.tval;
  assign acc_mmu_resp_excpt_tval2_o = acc_req_bundle.acc_mmu_resp.acc_mmu_exception.tval2;
  assign acc_mmu_resp_excpt_tinst_o = acc_req_bundle.acc_mmu_resp.acc_mmu_exception.tinst;
  assign acc_mmu_resp_excpt_gva_o   = acc_req_bundle.acc_mmu_resp.acc_mmu_exception.gva;
  assign acc_mmu_resp_excpt_valid_o = acc_req_bundle.acc_mmu_resp.acc_mmu_exception.valid;

  // ---- flat INPUT -> acc_to_cva6_t struct field (acc->core) ----
  assign acc_resp_bundle.acc_resp.req_ready       = acc_resp_req_ready_i;
  assign acc_resp_bundle.acc_resp.resp_valid      = acc_resp_resp_valid_i;
  assign acc_resp_bundle.acc_resp.result          = acc_resp_result_i;
  assign acc_resp_bundle.acc_resp.trans_id        = acc_resp_trans_id_i;
  assign acc_resp_bundle.acc_resp.exception.cause = acc_resp_excpt_cause_i;
  assign acc_resp_bundle.acc_resp.exception.tval  = acc_resp_excpt_tval_i;
  assign acc_resp_bundle.acc_resp.exception.tval2 = acc_resp_excpt_tval2_i;
  assign acc_resp_bundle.acc_resp.exception.tinst = acc_resp_excpt_tinst_i;
  assign acc_resp_bundle.acc_resp.exception.gva   = acc_resp_excpt_gva_i;
  assign acc_resp_bundle.acc_resp.exception.valid = acc_resp_excpt_valid_i;
  assign acc_resp_bundle.acc_resp.store_pending   = acc_resp_store_pending_i;
  assign acc_resp_bundle.acc_resp.store_complete  = acc_resp_store_complete_i;
  assign acc_resp_bundle.acc_resp.load_complete   = acc_resp_load_complete_i;
  assign acc_resp_bundle.acc_resp.fflags          = acc_resp_fflags_i;
  assign acc_resp_bundle.acc_resp.fflags_valid    = acc_resp_fflags_valid_i;
  assign acc_resp_bundle.acc_resp.inval_valid     = acc_resp_inval_valid_i;
  assign acc_resp_bundle.acc_resp.inval_addr      = acc_resp_inval_addr_i;
  assign acc_resp_bundle.acc_mmu_req.acc_mmu_misaligned_ex = acc_mmu_req_misaligned_ex_i;
  assign acc_resp_bundle.acc_mmu_req.acc_mmu_req           = acc_mmu_req_req_i;
  assign acc_resp_bundle.acc_mmu_req.acc_mmu_vaddr         = acc_mmu_req_vaddr_i;
  assign acc_resp_bundle.acc_mmu_req.acc_mmu_is_store      = acc_mmu_req_is_store_i;
`else
  // ---- scalar core (no accelerator): the acc seam ports exist but are TIED OFF. Outputs driven 0;
  // ---- inputs are ignored. The core's internal cvxif stays as-is (RVFI/CVXIF un-surfaced, below).
  assign acc_req_req_valid_o        = 1'b0;
  assign acc_req_resp_ready_o       = 1'b0;
  assign acc_req_insn_o             = '0;
  assign acc_req_rs1_o              = '0;
  assign acc_req_rs2_o              = '0;
  assign acc_req_frm_o              = fpnew_pkg::roundmode_e'('0);
  assign acc_req_trans_id_o         = '0;
  assign acc_req_store_pending_o    = 1'b0;
  assign acc_req_acc_cons_en_o      = 1'b0;
  assign acc_req_inval_ready_o      = 1'b0;
  assign acc_mmu_en_o               = 1'b0;
  assign acc_mmu_resp_dtlb_hit_o    = 1'b0;
  assign acc_mmu_resp_dtlb_ppn_o    = '0;
  assign acc_mmu_resp_valid_o       = 1'b0;
  assign acc_mmu_resp_paddr_o       = '0;
  assign acc_mmu_resp_excpt_cause_o = '0;
  assign acc_mmu_resp_excpt_tval_o  = '0;
  assign acc_mmu_resp_excpt_tval2_o = '0;
  assign acc_mmu_resp_excpt_tinst_o = '0;
  assign acc_mmu_resp_excpt_gva_o   = 1'b0;
  assign acc_mmu_resp_excpt_valid_o = 1'b0;
`endif

  // ==================================================================================
  // Wrapped struct-typed top — CVA6Cfg baked; rvfi/cvxif un-surfaced; AXI/dc_tap bound.
  // ==================================================================================
  cva6_top #(
      .CVA6Cfg ( CVA6Cfg )
  ) i_cva6_top (
      .clk_i              ( clk_i       ),
      .rst_ni             ( rst_ni      ),
      .boot_addr_i        ( boot_addr_i ),
      .hart_id_i          ( hart_id_i   ),
      .irq_i              ( irq_i       ),
      .ipi_i              ( ipi_i       ),
      .time_irq_i         ( time_irq_i  ),
      .debug_req_i        ( debug_req_i ),
      // RVFI — un-surfaced (dangling output)
      .rvfi_probes_o      (             ),
`ifdef ENABLE_RVV
      // CVXIF ports carry the CVA6<->Ara acc bundle (RVV/EnableAccelerator on) — surfaced flattened
      .cvxif_req_o        ( acc_req_bundle  ),
      .cvxif_resp_i       ( acc_resp_bundle ),
`else
      // CVXIF — un-surfaced (dangling output / tied input); route-δ SoC does not use it
      .cvxif_req_o        (             ),
      .cvxif_resp_i       ( '0          ),
`endif
      // AXI master — bound to internal struct nets, packed/unpacked to flat ports above
      .noc_req_o          ( axi_req     ),
      .noc_resp_i         ( axi_resp    ),
      // D$ tap bundle — bound to internal struct nets, fanned to flat ports above
      .dc_tap_req_o           ( dc_tap_req             ),
      .dc_tap_resp_i          ( dc_tap_resp            ),
      .dc_tap_amo_req_o       ( dc_tap_amo_req         ),
      .dc_tap_amo_resp_i      ( dc_tap_amo_resp        ),
      .dc_tap_flush_o         ( dc_tap_flush_o         ),
      .dc_tap_flush_ack_i     ( dc_tap_flush_ack_i     ),
      .dc_tap_enable_o        ( dc_tap_enable_o        ),
      .dc_tap_wbuffer_empty_i ( dc_tap_wbuffer_empty_i ),
      .dc_tap_ongoing_write_i ( dc_tap_ongoing_write_i ),
      .dc_tap_busy_i          ( dc_tap_busy_i          ),
      .dc_tap_miss_i          ( dc_tap_miss_i          )
  );

endmodule
