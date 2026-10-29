// VT v2 (route δ, pulp-v2 core) — thin type-binding wrapper around the (D$-tapped) cva6.
//
// Models corev_apu/src/ariane.sv: binds CVA6Cfg-derived concrete types (CVXIF via cvxif_types.svh
// macros, AXI/noc via ariane_axi) onto the cva6 core, and additionally surfaces the VT D$-tap
// bundle (`dc_tap_*`) so the external Rocket DCache (behind the Chisel adapter) can own the D-cache.
//
// Differences vs ariane.sv: (1) CVXIF is surfaced (not internally instantiated) — the Chipyard
// tile / adapter owns it, matching the v1 contract; (2) the dc_tap_* group is added; (3) CLIC is
// tied off (the cv64a6_imafdc_sv39_wb config has RVSCLIC=0).

`include "cvxif_types.svh"
`include "rvfi_types.svh"

module cva6_top import ariane_pkg::*; #(
    // Baked to the cv64a6_imafdc_sv39_wb config (the Chipyard tile overrides CVA6Cfg).
    parameter config_pkg::cva6_cfg_t CVA6Cfg = build_config_pkg::build_config(cva6_config_pkg::cva6_cfg),
    parameter type rvfi_probes_instr_t = `RVFI_PROBES_INSTR_T(CVA6Cfg),
    parameter type rvfi_probes_csr_t = `RVFI_PROBES_CSR_T(CVA6Cfg),
    parameter type rvfi_probes_t = struct packed {
      rvfi_probes_csr_t   csr;
      rvfi_probes_instr_t instr;
    },
    // CVXIF Types (config-derived, via cvxif_types.svh)
    localparam type readregflags_t      = `READREGFLAGS_T(CVA6Cfg),
    localparam type writeregflags_t     = `WRITEREGFLAGS_T(CVA6Cfg),
    localparam type id_t                = `ID_T(CVA6Cfg),
    localparam type hartid_t            = `HARTID_T(CVA6Cfg),
    localparam type x_compressed_req_t  = `X_COMPRESSED_REQ_T(CVA6Cfg, hartid_t),
    localparam type x_compressed_resp_t = `X_COMPRESSED_RESP_T(CVA6Cfg),
    localparam type x_issue_req_t       = `X_ISSUE_REQ_T(CVA6Cfg, hartid_t, id_t),
    localparam type x_issue_resp_t      = `X_ISSUE_RESP_T(CVA6Cfg, writeregflags_t, readregflags_t),
    localparam type x_register_t        = `X_REGISTER_T(CVA6Cfg, hartid_t, id_t, readregflags_t),
    localparam type x_commit_t          = `X_COMMIT_T(CVA6Cfg, hartid_t, id_t),
    localparam type x_result_t          = `X_RESULT_T(CVA6Cfg, hartid_t, id_t, writeregflags_t),
    // ENABLE_RVV (Ara): with EnableAccelerator=1 the acc_dispatcher drives cvxif_req_o/_i with the
    // CVA6<->Ara bundle (acc_pkg::cva6_to_acc_t / acc_to_cva6_t), NOT the X-interface types. CvxifEn
    // is forced 0 in the config so the X path is dead. (Gate-1 proved this binding elaborates.)
`ifdef ENABLE_RVV
    localparam type cvxif_req_t         = acc_pkg::cva6_to_acc_t,
    localparam type cvxif_resp_t        = acc_pkg::acc_to_cva6_t,
`else
    localparam type cvxif_req_t         = `CVXIF_REQ_T(CVA6Cfg, x_compressed_req_t, x_issue_req_t, x_register_req_t, x_commit_t),
    localparam type cvxif_resp_t        = `CVXIF_RESP_T(CVA6Cfg, x_compressed_resp_t, x_issue_resp_t, x_result_t),
`endif
    // AXI Types (inline structs mirroring cva6s cva6.sv :215-278; cva6s dropped core/include/ariane_axi_pkg)
    parameter type axi_ar_chan_t = struct packed {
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
    parameter type axi_aw_chan_t = struct packed {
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
    parameter type axi_w_chan_t = struct packed {
      logic [CVA6Cfg.AxiDataWidth-1:0]     data;
      logic [(CVA6Cfg.AxiDataWidth/8)-1:0] strb;
      logic                                last;
      logic [CVA6Cfg.AxiUserWidth-1:0]     user;
    },
    parameter type b_chan_t = struct packed {
      logic [CVA6Cfg.AxiIdWidth-1:0]   id;
      axi_pkg::resp_t                  resp;
      logic [CVA6Cfg.AxiUserWidth-1:0] user;
    },
    parameter type r_chan_t = struct packed {
      logic [CVA6Cfg.AxiIdWidth-1:0]   id;
      logic [CVA6Cfg.AxiDataWidth-1:0] data;
      axi_pkg::resp_t                  resp;
      logic                            last;
      logic [CVA6Cfg.AxiUserWidth-1:0] user;
    },
    parameter type noc_req_t = struct packed {
      axi_aw_chan_t aw;
      logic         aw_valid;
      axi_w_chan_t  w;
      logic         w_valid;
      logic         b_ready;
      axi_ar_chan_t ar;
      logic         ar_valid;
      logic         r_ready;
    },
    parameter type noc_resp_t = struct packed {
      logic    aw_ready;
      logic    ar_ready;
      logic    w_ready;
      logic    b_valid;
      b_chan_t b;
      logic    r_valid;
      r_chan_t r;
    },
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
    }
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    input  logic [CVA6Cfg.VLEN-1:0] boot_addr_i,
    input  logic [CVA6Cfg.XLEN-1:0] hart_id_i,
    input  logic [1:0]              irq_i,
    input  logic                    ipi_i,
    input  logic                    time_irq_i,
    input  logic                    debug_req_i,
    // RVFI probes
    output rvfi_probes_t            rvfi_probes_o,
    // CVXIF (surfaced — owned by the Chipyard tile / adapter)
    output cvxif_req_t              cvxif_req_o,
    input  cvxif_resp_t             cvxif_resp_i,
    // memory side — I$/uncached AXI master
    output noc_req_t                noc_req_o,
    input  noc_resp_t               noc_resp_i,
    // -------- VT D$ tap-out (3-port PTW/LD/ST → Chisel adapter → Rocket DCache) --------
    output dcache_req_i_t [2:0]     dc_tap_req_o,
    input  dcache_req_o_t [2:0]     dc_tap_resp_i,
    output amo_req_t                dc_tap_amo_req_o,
    input  amo_resp_t               dc_tap_amo_resp_i,
    output logic                    dc_tap_flush_o,
    input  logic                    dc_tap_flush_ack_i,
    output logic                    dc_tap_enable_o,
    input  logic                    dc_tap_wbuffer_empty_i,
    input  logic                    dc_tap_ongoing_write_i,
    input  logic                    dc_tap_busy_i,
    input  logic                    dc_tap_miss_i
);

  cva6 #(
    .CVA6Cfg ( CVA6Cfg ),
    .rvfi_probes_instr_t ( rvfi_probes_instr_t ),
    .rvfi_probes_csr_t ( rvfi_probes_csr_t ),
    .rvfi_probes_t ( rvfi_probes_t ),
    .axi_ar_chan_t (axi_ar_chan_t),
    .axi_aw_chan_t (axi_aw_chan_t),
    .axi_w_chan_t (axi_w_chan_t),
    .noc_req_t (noc_req_t),
    .noc_resp_t (noc_resp_t),
    .readregflags_t (readregflags_t),
    .writeregflags_t (writeregflags_t),
    .id_t (id_t),
    .hartid_t (hartid_t),
    .x_compressed_req_t (x_compressed_req_t),
    .x_compressed_resp_t (x_compressed_resp_t),
    .x_issue_req_t (x_issue_req_t),
    .x_issue_resp_t (x_issue_resp_t),
    .x_register_t (x_register_t),
    .x_commit_t (x_commit_t),
    .x_result_t (x_result_t),
    .cvxif_req_t (cvxif_req_t),
    .cvxif_resp_t (cvxif_resp_t)
`ifdef ENABLE_RVV
    // accelerator dispatch/MMU bundle types — needed once EnableAccelerator=1 (default 'logic' otherwise)
    , .accelerator_req_t  (acc_pkg::accelerator_req_t)
    , .accelerator_resp_t (acc_pkg::accelerator_resp_t)
    , .acc_mmu_req_t      (acc_pkg::acc_mmu_req_t)
    , .acc_mmu_resp_t     (acc_pkg::acc_mmu_resp_t)
`endif
  ) i_cva6 (
    .clk_i                ( clk_i             ),
    .rst_ni               ( rst_ni            ),
    .boot_addr_i          ( boot_addr_i       ),
    .hart_id_i            ( hart_id_i         ),
    .irq_i                ( irq_i             ),
    .ipi_i                ( ipi_i             ),
    .time_irq_i           ( time_irq_i        ),
    .debug_req_i          ( debug_req_i       ),
    // CLIC tied off (RVSCLIC=0 in the cv64a6_imafdc_sv39_wb config)
    .clic_irq_valid_i     ( 1'b0              ),
    .clic_irq_id_i        ( '0                ),
    .clic_irq_level_i     ( '0                ),
    .clic_irq_priv_i      ( riscv::PRIV_LVL_M ),
    .clic_irq_shv_i       ( 1'b0              ),
    .clic_irq_ready_o     (                   ),
    .clic_kill_req_i      ( 1'b0              ),
    .clic_kill_ack_o      (                   ),
    .rvfi_probes_o        ( rvfi_probes_o     ),
    .cvxif_req_o          ( cvxif_req_o       ),
    .cvxif_resp_i         ( cvxif_resp_i      ),
    .noc_req_o            ( noc_req_o         ),
    .noc_resp_i           ( noc_resp_i        ),
    // -------- D$ tap-out --------
    .dc_tap_req_o          ( dc_tap_req_o           ),
    .dc_tap_resp_i         ( dc_tap_resp_i          ),
    .dc_tap_amo_req_o      ( dc_tap_amo_req_o       ),
    .dc_tap_amo_resp_i     ( dc_tap_amo_resp_i      ),
    .dc_tap_flush_o        ( dc_tap_flush_o         ),
    .dc_tap_flush_ack_i    ( dc_tap_flush_ack_i     ),
    .dc_tap_enable_o       ( dc_tap_enable_o        ),
    .dc_tap_wbuffer_empty_i( dc_tap_wbuffer_empty_i ),
    .dc_tap_ongoing_write_i( dc_tap_ongoing_write_i ),
    .dc_tap_busy_i         ( dc_tap_busy_i          ),
    .dc_tap_miss_i         ( dc_tap_miss_i          )
  );

endmodule // cva6_top
