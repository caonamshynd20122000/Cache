`timescale 1ns / 1ps

// ==============================================================================
// chip_top_zcu102_wrapper.sv
// Top-level FPGA wrapper matching zynq_ps_subsystem_wrapper port interface
// ==============================================================================

module chip_top_zcu102_wrapper (
    // 300 MHz Differential System Clock for DDR4 MIG (Bank 64 on ZCU102)
    input  wire        c0_sys_clk_p,
    input  wire        c0_sys_clk_n,
    input  wire        sys_rst,

    // Board USB-UART Interface
    output wire        uart_tx,
    input  wire        uart_rx,

    // Physical DDR4 Component Memory Interface (MT40A256M16GE-075E on Bank 64)
    output wire        c0_ddr4_act_n,
    output wire [16:0] c0_ddr4_adr,
    output wire [1:0]  c0_ddr4_ba,
    output wire [0:0]  c0_ddr4_bg,
    output wire [0:0]  c0_ddr4_cke,
    output wire [0:0]  c0_ddr4_odt,
    output wire [0:0]  c0_ddr4_cs_n,
    output wire [0:0]  c0_ddr4_ck_t,
    output wire [0:0]  c0_ddr4_ck_c,
    output wire        c0_ddr4_reset_n,
    output wire        c0_init_calib_complete,
    inout  wire [1:0]  c0_ddr4_dm_dbi_n,
    inout  wire [15:0] c0_ddr4_dq,
    inout  wire [1:0]  c0_ddr4_dqs_c,
    inout  wire [1:0]  c0_ddr4_dqs_t
);

    // Internal interconnect signals
    (* keep = "true" *) wire        fclk_clk0;       // 50 MHz PL clock from Zynq PS
    (* keep = "true" *) wire        pl_resetn0;      // Active-low PL reset from Zynq PS
    (* keep = "true" *) wire        soc_reset;       // Active-high synchronous reset for ChipTop

    // Hold ChipTop in reset until pl_resetn0=1, DDR4 calib complete, and 64 cycles elapsed
    // (ensures SmartConnect rst_0 has completely released interconnect_aresetn)
    (* keep = "true" *) reg [6:0]   soc_rst_cnt = 7'd0;
    always @(posedge fclk_clk0) begin
        if (!pl_resetn0 || !c0_init_calib_complete) begin
            soc_rst_cnt <= 7'd0;
        end else if (!soc_rst_cnt[6]) begin
            soc_rst_cnt <= soc_rst_cnt + 7'd1;
        end
    end
    assign soc_reset = ~soc_rst_cnt[6];

    // AXI4 Memory Channel between ChipTop and DDR4 SmartConnect
    wire        axi_clk;
    (* keep = "true" *) wire        axi_awready;
    (* keep = "true" *) wire        axi_awvalid;
    (* keep = "true" *) wire [3:0]  axi_awid;
    (* keep = "true" *) wire [31:0] axi_awaddr;
    (* keep = "true" *) wire [7:0]  axi_awlen;
    wire [2:0]  axi_awsize;
    wire [1:0]  axi_awburst;
    wire [0:0]  axi_awlock;
    wire [3:0]  axi_awcache;
    wire [2:0]  axi_awprot;
    wire [3:0]  axi_awqos;

    (* keep = "true" *) wire        axi_wready;
    (* keep = "true" *) wire        axi_wvalid;
    (* keep = "true" *) wire [63:0] axi_wdata;
    (* keep = "true" *) wire [7:0]  axi_wstrb;
    (* keep = "true" *) wire        axi_wlast;

    (* keep = "true" *) wire        axi_bready;
    (* keep = "true" *) wire        axi_bvalid;
    (* keep = "true" *) wire [3:0]  axi_bid;
    wire [1:0]  axi_bresp;

    (* keep = "true" *) wire        axi_arready;
    (* keep = "true" *) wire        axi_arvalid;
    (* keep = "true" *) wire [3:0]  axi_arid;
    (* keep = "true" *) wire [31:0] axi_araddr;
    (* keep = "true" *) wire [7:0]  axi_arlen;
    wire [2:0]  axi_arsize;
    wire [1:0]  axi_arburst;
    wire [0:0]  axi_arlock;
    wire [3:0]  axi_arcache;
    wire [2:0]  axi_arprot;
    wire [3:0]  axi_arqos;

    (* keep = "true" *) wire        axi_rready;
    (* keep = "true" *) wire        axi_rvalid;
    (* keep = "true" *) wire [3:0]  axi_rid;
    (* keep = "true" *) wire [63:0] axi_rdata;
    wire [1:0]  axi_rresp;
    (* keep = "true" *) wire        axi_rlast;

    // Hardware L1 D-Cache performance counters from VtCPUAdapterV2
    (* keep = "true" *) wire [63:0] perf_l1d_access;
    (* keep = "true" *) wire [63:0] perf_l1d_miss;
    (* keep = "true" *) wire [63:0] perf_l1d_stall;

    // Track AXI4 write beat address to inject perf counters at 0x80001020..0x80001030
    reg [31:0] wr_beat_addr = 32'd0;
    reg        wr_in_burst  = 1'b0;
    always @(posedge fclk_clk0) begin
        if (soc_reset) begin
            wr_beat_addr <= 32'd0;
            wr_in_burst  <= 1'b0;
        end else begin
            if (axi_awvalid && axi_awready) begin
                if (axi_wvalid && axi_wready) begin
                    wr_beat_addr <= axi_awaddr + 32'd8;
                    wr_in_burst  <= ~axi_wlast;
                end else begin
                    wr_beat_addr <= axi_awaddr;
                    wr_in_burst  <= 1'b1;
                end
            end else if (wr_in_burst && axi_wvalid && axi_wready) begin
                wr_beat_addr <= wr_beat_addr + 32'd8;
                if (axi_wlast) begin
                    wr_in_burst <= 1'b0;
                end
            end
        end
    end

    wire [31:0] cur_w_addr = (!wr_in_burst && axi_awvalid && axi_awready) ? axi_awaddr : wr_beat_addr;
    wire [63:0] axi_wdata_mux =
        (cur_w_addr == 32'h80001020) ? perf_l1d_access :
        (cur_w_addr == 32'h80001028) ? perf_l1d_miss   :
        (cur_w_addr == 32'h80001030) ? perf_l1d_stall  :
                                       axi_wdata;

    // -------------------------------------------------------------------------
    // AXI4 ID Tracking FIFOs (SmartConnect S00_AXI is single-thread in-order)
    // Preserves ChipTop's 4-bit aw_bits_id -> b_bits_id and ar_bits_id -> r_bits_id
    // -------------------------------------------------------------------------
    (* ram_style = "distributed" *) reg [3:0] aw_id_fifo [0:15];
    (* keep = "true" *) reg [3:0] aw_wr_ptr = 4'd0;
    (* keep = "true" *) reg [3:0] aw_rd_ptr = 4'd0;

    always @(posedge fclk_clk0) begin
        if (soc_reset) begin
            aw_wr_ptr <= 4'd0;
            aw_rd_ptr <= 4'd0;
        end else begin
            if (axi_awvalid && axi_awready) begin
                aw_id_fifo[aw_wr_ptr] <= axi_awid;
                aw_wr_ptr <= aw_wr_ptr + 4'd1;
            end
            if (axi_bvalid && axi_bready) begin
                aw_rd_ptr <= aw_rd_ptr + 4'd1;
            end
        end
    end
    assign axi_bid = aw_id_fifo[aw_rd_ptr];

    (* ram_style = "distributed" *) reg [3:0] ar_id_fifo [0:15];
    (* keep = "true" *) reg [3:0] ar_wr_ptr = 4'd0;
    (* keep = "true" *) reg [3:0] ar_rd_ptr = 4'd0;

    always @(posedge fclk_clk0) begin
        if (soc_reset) begin
            ar_wr_ptr <= 4'd0;
            ar_rd_ptr <= 4'd0;
        end else begin
            if (axi_arvalid && axi_arready) begin
                ar_id_fifo[ar_wr_ptr] <= axi_arid;
                ar_wr_ptr <= ar_wr_ptr + 4'd1;
            end
            if (axi_rvalid && axi_rready && axi_rlast) begin
                ar_rd_ptr <= ar_rd_ptr + 4'd1;
            end
        end
    end
    assign axi_rid = ar_id_fifo[ar_rd_ptr];

    // -------------------------------------------------------------------------
    // 1. Zynq PS and Memory Controller Wrapper Instantiation
    // -------------------------------------------------------------------------
    (* keep_hierarchy = "yes" *) zynq_ps_subsystem_wrapper zynq_ps_inst (
        .c0_sys_clk_clk_p        (c0_sys_clk_p),
        .c0_sys_clk_clk_n        (c0_sys_clk_n),
        .sys_rst                 (1'b0),
        .fclk_clk0               (fclk_clk0),
        .pl_resetn0              (pl_resetn0),

        // DDR4 Physical Pins
        .c0_ddr4_act_n           (c0_ddr4_act_n),
        .c0_ddr4_adr             (c0_ddr4_adr),
        .c0_ddr4_ba              (c0_ddr4_ba),
        .c0_ddr4_bg              (c0_ddr4_bg),
        .c0_ddr4_cke             (c0_ddr4_cke),
        .c0_ddr4_odt             (c0_ddr4_odt),
        .c0_ddr4_cs_n            (c0_ddr4_cs_n),
        .c0_ddr4_ck_t            (c0_ddr4_ck_t),
        .c0_ddr4_ck_c            (c0_ddr4_ck_c),
        .c0_ddr4_reset_n         (c0_ddr4_reset_n),
        .c0_init_calib_complete  (c0_init_calib_complete),
        .c0_ddr4_dm_dbi_n        (c0_ddr4_dm_dbi_n),
        .c0_ddr4_dq              (c0_ddr4_dq),
        .c0_ddr4_dqs_c           (c0_ddr4_dqs_c),
        .c0_ddr4_dqs_t           (c0_ddr4_dqs_t),

        // AXI4 Memory Slave Port (Matching exact port list from wrapper)
        .mem_axi4_0_awready      (axi_awready),
        .mem_axi4_0_awvalid      (axi_awvalid),
        .mem_axi4_0_awaddr       (axi_awaddr),
        .mem_axi4_0_awlen        (axi_awlen),
        .mem_axi4_0_awsize       (axi_awsize),
        .mem_axi4_0_awburst      (axi_awburst),
        .mem_axi4_0_awlock       (axi_awlock),
        .mem_axi4_0_awcache      (axi_awcache),
        .mem_axi4_0_awprot       (axi_awprot),
        .mem_axi4_0_awqos        (axi_awqos),
        .mem_axi4_0_wready       (axi_wready),
        .mem_axi4_0_wvalid       (axi_wvalid),
        .mem_axi4_0_wdata        (axi_wdata_mux),
        .mem_axi4_0_wstrb        (axi_wstrb),
        .mem_axi4_0_wlast        (axi_wlast),
        .mem_axi4_0_bready       (axi_bready),
        .mem_axi4_0_bvalid       (axi_bvalid),
        .mem_axi4_0_bresp        (axi_bresp),
        .mem_axi4_0_arready      (axi_arready),
        .mem_axi4_0_arvalid      (axi_arvalid),
        .mem_axi4_0_araddr       (axi_araddr),
        .mem_axi4_0_arlen        (axi_arlen),
        .mem_axi4_0_arsize       (axi_arsize),
        .mem_axi4_0_arburst      (axi_arburst),
        .mem_axi4_0_arlock       (axi_arlock),
        .mem_axi4_0_arcache      (axi_arcache),
        .mem_axi4_0_arprot       (axi_arprot),
        .mem_axi4_0_arqos        (axi_arqos),
        .mem_axi4_0_rready       (axi_rready),
        .mem_axi4_0_rvalid       (axi_rvalid),
        .mem_axi4_0_rdata        (axi_rdata),
        .mem_axi4_0_rresp        (axi_rresp),
        .mem_axi4_0_rlast        (axi_rlast)
    );

    // -------------------------------------------------------------------------
    // 2. Chipyard SoC Top-level Instantiation
    // -------------------------------------------------------------------------
    (* keep_hierarchy = "yes" *) ChipTop chiptop_inst (
        .clock_uncore            (fclk_clk0),
        .reset_io                (soc_reset),
        .clock_tap               (),

        // UART Interface
        .uart_0_txd              (uart_tx),
        .uart_0_rxd              (uart_rx),

        // AXI4 Memory Interface
        .axi4_mem_0_clock        (axi_clk),
        .axi4_mem_0_bits_aw_ready(axi_awready),
        .axi4_mem_0_bits_aw_valid(axi_awvalid),
        .axi4_mem_0_bits_aw_bits_id    (axi_awid),
        .axi4_mem_0_bits_aw_bits_addr  (axi_awaddr),
        .axi4_mem_0_bits_aw_bits_len   (axi_awlen),
        .axi4_mem_0_bits_aw_bits_size  (axi_awsize),
        .axi4_mem_0_bits_aw_bits_burst (axi_awburst),
        .axi4_mem_0_bits_aw_bits_lock  (axi_awlock[0]),
        .axi4_mem_0_bits_aw_bits_cache (axi_awcache),
        .axi4_mem_0_bits_aw_bits_prot  (axi_awprot),
        .axi4_mem_0_bits_aw_bits_qos   (axi_awqos),
        .axi4_mem_0_bits_w_ready       (axi_wready),
        .axi4_mem_0_bits_w_valid       (axi_wvalid),
        .axi4_mem_0_bits_w_bits_data   (axi_wdata),
        .axi4_mem_0_bits_w_bits_strb   (axi_wstrb),
        .axi4_mem_0_bits_w_bits_last   (axi_wlast),
        .axi4_mem_0_bits_b_ready       (axi_bready),
        .axi4_mem_0_bits_b_valid       (axi_bvalid),
        .axi4_mem_0_bits_b_bits_id     (axi_bid),
        .axi4_mem_0_bits_b_bits_resp   (axi_bresp),
        .axi4_mem_0_bits_ar_ready      (axi_arready),
        .axi4_mem_0_bits_ar_valid      (axi_arvalid),
        .axi4_mem_0_bits_ar_bits_id    (axi_arid),
        .axi4_mem_0_bits_ar_bits_addr  (axi_araddr),
        .axi4_mem_0_bits_ar_bits_len   (axi_arlen),
        .axi4_mem_0_bits_ar_bits_size  (axi_arsize),
        .axi4_mem_0_bits_ar_bits_burst (axi_arburst),
        .axi4_mem_0_bits_ar_bits_lock  (axi_arlock[0]),
        .axi4_mem_0_bits_ar_bits_cache (axi_arcache),
        .axi4_mem_0_bits_ar_bits_prot  (axi_arprot),
        .axi4_mem_0_bits_ar_bits_qos   (axi_arqos),
        .axi4_mem_0_bits_r_ready       (axi_rready),
        .axi4_mem_0_bits_r_valid       (axi_rvalid),
        .axi4_mem_0_bits_r_bits_id     (axi_rid),
        .axi4_mem_0_bits_r_bits_data   (axi_rdata),
        .axi4_mem_0_bits_r_bits_resp   (axi_rresp),
        .axi4_mem_0_bits_r_bits_last   (axi_rlast),

        // Tie-off unused interfaces
        .custom_boot             (1'b1),
        .jtag_TCK                (1'b0),
        .jtag_TMS                (1'b0),
        .jtag_TDI                (1'b0),
        .jtag_TDO                (),
        .jtag_reset              (1'b0),
        .serial_tl_0_in_ready    (),
        .serial_tl_0_in_valid    (1'b0),
        .serial_tl_0_in_bits_phit(32'd0),
        .serial_tl_0_out_ready   (1'b0),
        .serial_tl_0_out_valid   (),
        .serial_tl_0_out_bits_phit(),
        .serial_tl_0_clock_in    (1'b0),
        .perf_l1d_access         (perf_l1d_access),
        .perf_l1d_miss           (perf_l1d_miss),
        .perf_l1d_stall          (perf_l1d_stall)
    );

endmodule