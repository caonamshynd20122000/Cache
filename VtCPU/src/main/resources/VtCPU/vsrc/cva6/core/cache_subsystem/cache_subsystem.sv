// VT v2 (route δ, pulp-v2 core) — I$-only cache subsystem with the D$ core-side bundle tapped out.
//
// Derived from std_cache_subsystem.sv (pulp-v2 WB path) by DELETING the D-cache datapath
// (std_nbdcache + miss_handler + cache_ctrl + AXI arbiter) and routing the D$ core-facing port
// group straight to new `dc_tap_*` ports. The external Rocket L1 DCache (behind the Chisel
// adapter) now owns the D-cache; this module keeps ONLY the read-only instruction cache, whose
// AXI master becomes the sole memory port.
//
// Core-facing port signature mirrors std_cache_subsystem (pulp-v2) so cva6.sv's internal 4-port
// wiring (PTW/LD/ACC/ST) is unchanged; the `dc_tap_*` group is additive (surfaced to cva6_top).
//
// pulp-v2 deltas vs the v1 (Culsans) extraction — keeps the adapter ABI bit-identical:
//  - cache types are now `parameter type` (config_pkg refactor), not ariane_pkg typedefs.
//  - NumPorts = 4 (PTW=0, LD=1, ACC=2, ST=3). The 3-port adapter tap = ports {0,1,3}; port 2
//    (accelerator) is unused in non-accelerator configs and its response is held 0.
//  - pulp-v2 has no `ongoing_write` in commit ordering (no_st_pending_commit gates on
//    wbuffer_empty alone). `dc_tap_ongoing_write_i` is accepted for adapter-ABI compatibility but
//    intentionally NOT consumed. NB: the adapter must therefore fold store-global-visibility into
//    `wbuffer_empty` (verification item — fence/commit ordering).
//
// Ground rules: CVA6 RTL unmodified except port plumbing; single clock; no D-cache RTL here.

module cache_subsystem
  import ariane_pkg::*;
#(
    parameter config_pkg::cva6_cfg_t CVA6Cfg = config_pkg::cva6_cfg_empty,
    parameter type         icache_areq_t = logic,
    parameter type         icache_arsp_t = logic,
    parameter type         icache_dreq_t = logic,
    parameter type         icache_drsp_t = logic,
    parameter type         icache_req_t  = logic,
    parameter type         icache_rtrn_t = logic,
    parameter type         dcache_req_i_t = logic,
    parameter type         dcache_req_o_t = logic,
    parameter int unsigned NumPorts      = 4,
    parameter type         axi_req_t     = logic,
    parameter type         axi_rsp_t     = logic
) (
    input  logic                           clk_i,
    input  logic                           rst_ni,
    input  riscv::priv_lvl_t               priv_lvl_i,
    output logic                           busy_o,
    input  logic                           stall_i,
    input  logic                           init_ni,
    // I$
    input  logic                           icache_en_i,
    input  logic                           icache_flush_i,
    output logic                           icache_miss_o,
    input  icache_areq_t                   icache_areq_i,
    output icache_arsp_t                   icache_areq_o,
    input  icache_dreq_t                   icache_dreq_i,
    output icache_drsp_t                   icache_dreq_o,
    // AMOs (core side; tapped out to the adapter)
    input  amo_req_t                       amo_req_i,
    output amo_resp_t                      amo_resp_o,
    // D$ management (core side)
    input  logic                           dcache_enable_i,
    input  logic                           dcache_flush_i,
    output logic                           dcache_flush_ack_o,
    output logic                           dcache_miss_o,
    output logic                           wbuffer_empty_o,
    // D$ request ports (core side; 4-port: [0]=PTW [1]=LD [2]=ACC [3]=ST)
    input  dcache_req_i_t [NumPorts-1:0]   dcache_req_ports_i,
    output dcache_req_o_t [NumPorts-1:0]   dcache_req_ports_o,
    // -------- VT D$ tap-out (3-port PTW/LD/ST → Chisel adapter → Rocket DCache) --------
    output dcache_req_i_t [2:0]            dc_tap_req_o,           // core requests -> adapter
    input  dcache_req_o_t [2:0]            dc_tap_resp_i,          // adapter resp  -> core
    output amo_req_t                       dc_tap_amo_req_o,
    input  amo_resp_t                      dc_tap_amo_resp_i,
    output logic                           dc_tap_flush_o,
    input  logic                           dc_tap_flush_ack_i,
    output logic                           dc_tap_enable_o,
    input  logic                           dc_tap_wbuffer_empty_i, // store-buffer drained (ext D$)
    input  logic                           dc_tap_ongoing_write_i, // adapter ABI only; not consumed
    input  logic                           dc_tap_busy_i,          // ext D$ busy
    input  logic                           dc_tap_miss_i,          // ext D$ miss (perf)
    // memory side — I$ AXI master only (D$ memory edge is the adapter's TL node, elsewhere)
    output axi_req_t                       axi_req_o,
    input  axi_rsp_t                       axi_resp_i
);

  // ---------------------------------------------------------------------------
  // D$ tap: 4-port core side <-> 3-port adapter. PTW=0, LD=1, ST=3 (port 2 = accelerator,
  // unused in non-accelerator configs; its response is held 0). Combinational pass-through.
  // ---------------------------------------------------------------------------
  assign dc_tap_req_o[0] = dcache_req_ports_i[0];  // PTW
  assign dc_tap_req_o[1] = dcache_req_ports_i[1];  // LD
  assign dc_tap_req_o[2] = dcache_req_ports_i[3];  // ST

  assign dcache_req_ports_o[0] = dc_tap_resp_i[0]; // PTW
  assign dcache_req_ports_o[1] = dc_tap_resp_i[1]; // LD
  assign dcache_req_ports_o[2] = '0;               // ACC (unused)
  assign dcache_req_ports_o[3] = dc_tap_resp_i[2]; // ST

  assign dc_tap_amo_req_o   = amo_req_i;
  assign amo_resp_o         = dc_tap_amo_resp_i;
  assign dc_tap_flush_o     = dcache_flush_i;
  assign dcache_flush_ack_o = dc_tap_flush_ack_i;
  assign dc_tap_enable_o    = dcache_enable_i;

  // Status fed back into the core. fence/commit ordering (cva6.sv `no_st_pending_commit`) reads
  // wbuffer_empty — must be honest from the external cache, NOT tied. (See header note on
  // ongoing_write: pulp-v2 dropped it, so dc_tap_ongoing_write_i is left unconsumed.)
  assign wbuffer_empty_o = dc_tap_wbuffer_empty_i;
  assign dcache_miss_o   = dc_tap_miss_i;

  // ---------------------------------------------------------------------------
  // Instruction cache — the only resident cache. Read-only => non-coherent.
  // Its AXI master is the sole memory port (no D$/bypass masters to arbitrate).
  // ---------------------------------------------------------------------------
  logic     icache_busy;
  axi_req_t axi_req_icache;

  assign busy_o    = icache_busy | dc_tap_busy_i;
  assign axi_req_o = axi_req_icache;

  cva6_icache_axi_wrapper #(
      .CVA6Cfg      ( CVA6Cfg       ),
      .icache_areq_t( icache_areq_t ),
      .icache_arsp_t( icache_arsp_t ),
      .icache_dreq_t( icache_dreq_t ),
      .icache_drsp_t( icache_drsp_t ),
      .icache_req_t ( icache_req_t  ),
      .icache_rtrn_t( icache_rtrn_t ),
      .axi_req_t    ( axi_req_t     ),
      .axi_rsp_t    ( axi_rsp_t     )
  ) i_cva6_icache_axi_wrapper (
      .clk_i     ( clk_i          ),
      .rst_ni    ( rst_ni         ),
      .priv_lvl_i( priv_lvl_i     ),
      .flush_i   ( icache_flush_i ),
      .en_i      ( icache_en_i    ),
      .miss_o    ( icache_miss_o  ),
      .busy_o    ( icache_busy    ),
      .stall_i   ( stall_i        ),
      .init_ni   ( init_ni        ),
      .areq_i    ( icache_areq_i  ),
      .areq_o    ( icache_areq_o  ),
      .dreq_i    ( icache_dreq_i  ),
      .dreq_o    ( icache_dreq_o  ),
      .axi_req_o ( axi_req_icache ),
      .axi_resp_i( axi_resp_i     )
  );

endmodule
