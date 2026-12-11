// ============================================================================
// File: tag_array.v
// Module: custom_tag_array
// Description: Multi-Way Tag Array with Distributed LUTRAM Metadata & Hybrid v5
//              Replacement (v6a Area/Power Optimized + Coherency Bug C Fixed)
// Architecture:
//   - Per-way 1D Distributed LUTRAM tag storage (RAM64M8, 0 FFs, 0 Synth warnings)
//   - Dirty, 2-bit SRRIP RRPV, and NMRU/Last-Alloc arrays in Distributed LUTRAM
//     (no async reset, unified single write port -> eliminates ~6,500 LUTs & 1,920 FFs)
//   - Valid bits isolated in 512-FF resettable array with unified 1W port
//   - Pending-fill ways driven directly from 8-entry tl_mshr (eliminates 512 FFs)
//   - 8x64-bit Distributed LUTRAM eviction line buffer + locked evict_way_buf
//     (eliminates 512 FFs and prevents victim-way drift / stale evict_buf_valid)
// ============================================================================

`timescale 1ns / 100ps

`ifndef CFG_TOTAL_SIZE
    `define CFG_TOTAL_SIZE 262144        // Default: 32 KiB (262,144 bits)
`endif

`ifndef CFG_NUM_WAYS
    `define CFG_NUM_WAYS 8               // Default: 8-Way Set-Associative
`endif

`ifndef CFG_DATA_ELEMENTS
    `define CFG_DATA_ELEMENTS 64         // Default: 64 Bytes per line
`endif

`ifndef CFG_LATENCY
    `define CFG_LATENCY 1                // Default: 1-cycle synchronous SRAM read latency
`endif

module custom_tag_array #(
    parameter   ADDR_SIZE              = 32,
    parameter   DATA_SIZE              = 64,
    parameter   DATA_ELEMENTS          = `CFG_DATA_ELEMENTS,
    parameter   TOTAL_SIZE             = `CFG_TOTAL_SIZE,
    parameter   LATENCY                = `CFG_LATENCY,
    parameter   NUM_WAYS               = `CFG_NUM_WAYS,
    parameter   SET_REPLACEMENT_POLICY = "NMRU",

    localparam  _BLOCK_SIZE            = DATA_ELEMENTS * 8,
    localparam  _NUM_LINES             = TOTAL_SIZE / _BLOCK_SIZE / NUM_WAYS,
    localparam  _OFFSET_BITS           = $clog2(DATA_ELEMENTS),
    localparam  _LINE_BITS             = $clog2(_NUM_LINES),
    localparam  _TAG_BITS              = ADDR_SIZE - _LINE_BITS - _OFFSET_BITS,
    localparam  _NUM_TRANSFER          = _BLOCK_SIZE / DATA_SIZE,
    localparam  _TRANSFER_BITS         = (_NUM_TRANSFER > 1) ? $clog2(_NUM_TRANSFER) : 1,
    localparam  _WAY_BITS              = (NUM_WAYS > 1) ? $clog2(NUM_WAYS) : 1
) (
    input  logic                                        clk,
    input  logic                                        rst_n,

    // Cache Configuration & Pipeline Arbitration
    input  logic                                        write_through,
    input  logic                                        pipeline_hold,
    input  logic                                        snoop_req_hold,
    input  logic                                        mshr_coalesce_hit,
    input  logic [NUM_WAYS-1 : 0]                       cur_pending_ways,   // From 8-entry tl_mshr
    output logic [_LINE_BITS-1 : 0]                     pend_check_set_out, // Set index to tl_mshr

    // Dynamic Way-Shutdown Control (v6a_ws / v6a_atd_dirty)
    input  logic [NUM_WAYS-1 : 0]                       active_way_mask,
    input  logic [NUM_WAYS-1 : 0]                       way_inv_pulse,
    output logic [NUM_WAYS-1 : 0]                       way_has_dirty,

    // Fast-Path S0 -> S1 Single-Cycle Hit Pipeline Interface
    input  logic                                        s0_read_en,
    input  logic [ADDR_SIZE-1 : 0]                      s0_addr,
    input  logic [ADDR_SIZE-1 : 0]                      s1_addr,
    input  logic                                        s1_hit_commit,
    input  logic                                        s1_hit_write,
    output logic                                        s1_hit,
    output logic [_WAY_BITS-1 : 0]                      s1_hit_way,
    output logic [NUM_WAYS-1 : 0]                       spec_rd_valid_ways, // For BRAM EN gating

    // Central FSM Pipeline Interface (Slow-Path Miss & Eviction Handler)
    input  logic [ADDR_SIZE-1 : 0]                      fsm_addr,
    input  logic                                        fsm_write,
    input  logic                                        fsm_valid,
    output logic                                        fsm_ready,
    output logic                                        fsm_hit,
    output logic                                        fsm_accessed,
    output logic                                        fsm_miss_ready,
    output logic [_WAY_BITS-1 : 0]                      alloc_way,

`ifdef MULTIWAY
    output logic [_WAY_BITS-1 : 0]                      fsm_way,
`endif

    // Dirty Victim Eviction Interface (Streaming 64-bit LUTRAM -> Channel C Engine)
    output logic                                        write_valid,
    output logic [ADDR_SIZE-1 : 0]                      write_addr,
    input  logic [_TRANSFER_BITS-1 : 0]                 evict_rd_beat,
    output logic [DATA_SIZE-1 : 0]                      write_data_word,
    input  logic                                        write_ready,
    input  logic                                        evict_burst_active,

    // Explicit Non-Blocking Refill & MSHR Replay Write Updates
    input  logic                                        fetch_done,
    input  logic [ADDR_SIZE-1 : 0]                      refill_addr,
    input  logic [_WAY_BITS-1 : 0]                      refill_way,

    input  logic                                        mshr_wr_valid,
    input  logic [ADDR_SIZE-1 : 0]                      mshr_wr_addr,
    input  logic [_WAY_BITS-1 : 0]                      mshr_wr_way,

    // TileLink-C Channel B Coherent Snoop Port
    input  logic                                        snoop_lookup_en,
    input  logic [ADDR_SIZE-1 : 0]                      snoop_addr,
    input  logic                                        snoop_update_en,
    input  logic                                        snoop_invalidate,
    input  logic                                        snoop_clear_dirty,
    output logic                                        snoop_hit,
    output logic                                        snoop_dirty,
    output logic [_WAY_BITS-1 : 0]                      snoop_way,

    // Data Array Interconnect Interface (64-bit word readout for dirty eviction)
    output logic                                        arr_valid,
    output logic                                        arr_write,
    output logic [ADDR_SIZE-1 : 0]                      arr_addr,
    input  logic [DATA_SIZE-1 : 0]                      arr_in_word
);

    // ========================================================================
    // 1. Resettable State Arrays (ONLY Valid Bits = 512 FFs + Small Control FFs)
    // ========================================================================
    logic [NUM_WAYS-1 : 0]  valid_reg       [0 : _NUM_LINES-1]; // 64 x 8 = 512 FFs
    logic [NUM_WAYS-1 : 0]  s1_valid_row_q;                     // 8 FFs (pipeline S0 -> S1 valid)
    logic [NUM_WAYS-1 : 0]  snoop_vld_row_q;                    // 8 FFs (latched on snoop_lookup_en)
    logic [NUM_WAYS-1 : 0]  snoop_dirty_row_q;                  // 8 FFs (latched on snoop_lookup_en)
    logic                   snoop_lookup_q;                     // 1 FF (active during S_LOOKUP)
    reg                     evict_buf_valid;
    logic [_TAG_BITS-1 : 0] tag_data        [0 : NUM_WAYS-1];   // 8 x 20 = 160 FFs

    // Global Stride-8 SRRIP detector FFs (26 FFs total)
    logic [_LINE_BITS-1 : 0] prev_miss_set_q;
    logic [3 : 0]            stride8_cnt_q;
    logic [3 : 0]            srrip_hold_q;
    logic [11 : 0]           hit_div_q;

    // ========================================================================
    // 2. Distributed LUTRAM Metadata Arrays (NO Async Reset -> RAM64X1S/D)
    //    - dirty_mem : 64 x 8b  (1W+1R -> 16 LUTRAMs, 0 FFs)
    //    - rrpv_mem  : 64 x 16b (1RW   -> 16 LUTRAMs, 0 FFs)
    //    - nmru_mem  : 64 x 6b  (1RW   ->  6 LUTRAMs, 0 FFs)
    //    - evict_buf_ram: 8 x 64b (1W+1R -> ~48 LUTRAMs, 0 FFs)
    // ========================================================================
    (* ram_style = "distributed" *) logic [NUM_WAYS-1 : 0]   dirty_mem     [0 : _NUM_LINES-1];
    (* ram_style = "distributed" *) logic [NUM_WAYS*2-1 : 0] rrpv_mem      [0 : _NUM_LINES-1];
    (* ram_style = "distributed" *) logic [_WAY_BITS*2-1: 0] nmru_mem      [0 : _NUM_LINES-1];
    (* ram_style = "distributed" *) logic [DATA_SIZE-1 : 0]  evict_buf_ram [0 : _NUM_TRANSFER-1];

    integer init_l;
    initial begin
        for (init_l = 0; init_l < _NUM_LINES; init_l = init_l + 1) begin
            dirty_mem[init_l] = {NUM_WAYS{1'b0}};
            rrpv_mem[init_l]  = {NUM_WAYS{2'd3}};
            nmru_mem[init_l]  = {(_WAY_BITS*2){1'b0}};
        end
        for (init_l = 0; init_l < _NUM_TRANSFER; init_l = init_l + 1) begin
            evict_buf_ram[init_l] = {DATA_SIZE{1'b0}};
        end
    end

    // ========================================================================
    // 3. FSM & Address Decoding
    // ========================================================================
    localparam [1:0] STATE_IDLE    = 2'd0;
    localparam [1:0] STATE_COMPARE = 2'd1;

    logic [1:0]             cur_state, next_state;
    logic                   write_keep;
    logic [ADDR_SIZE-1 : 0] addr_keep;
    logic [_WAY_BITS-1 : 0] way_keep;

    wire tag_access_done = (cur_state == STATE_COMPARE);

    wire [_LINE_BITS-1 : 0] s0_set_idx      = s0_addr[_LINE_BITS+_OFFSET_BITS-1 : _OFFSET_BITS];
    wire [_LINE_BITS-1 : 0] s1_set_idx      = s1_addr[_LINE_BITS+_OFFSET_BITS-1 : _OFFSET_BITS];
    wire [_TAG_BITS-1 : 0]  s1_tag          = s1_addr[ADDR_SIZE-1 : _LINE_BITS+_OFFSET_BITS];

    wire [_LINE_BITS-1 : 0] fsm_set_idx     = fsm_addr[_LINE_BITS+_OFFSET_BITS-1 : _OFFSET_BITS];
    wire [_LINE_BITS-1 : 0] current_set_idx = addr_keep[_LINE_BITS+_OFFSET_BITS-1 : _OFFSET_BITS];
    wire [_TAG_BITS-1 : 0]  current_tag     = addr_keep[ADDR_SIZE-1 : _LINE_BITS+_OFFSET_BITS];

    wire [_LINE_BITS-1 : 0] read_set_idx    = (cur_state == STATE_IDLE) ? fsm_set_idx : current_set_idx;
    wire [_LINE_BITS-1 : 0] snoop_set_idx   = snoop_addr[_LINE_BITS+_OFFSET_BITS-1 : _OFFSET_BITS];
    wire [_TAG_BITS-1 : 0]  snoop_tag       = snoop_addr[ADDR_SIZE-1 : _LINE_BITS+_OFFSET_BITS];
    wire [_LINE_BITS-1 : 0] cpu_tag_set_idx = snoop_lookup_en ? snoop_set_idx :
                                              s0_read_en      ? s0_set_idx    :
                                                                read_set_idx;

    wire [_LINE_BITS-1 : 0] refill_set_idx  = refill_addr[_LINE_BITS+_OFFSET_BITS-1 : _OFFSET_BITS];
    wire [_LINE_BITS-1 : 0] mshr_wr_set_idx = mshr_wr_addr[_LINE_BITS+_OFFSET_BITS-1 : _OFFSET_BITS];

    assign pend_check_set_out = current_set_idx;

    // Unified CPU valid_reg read (feeds S0 BRAM EN gating, S0->S1 latch, and STATE_COMPARE)
    wire [NUM_WAYS-1 : 0] cpu_vld_row = valid_reg[cpu_tag_set_idx];
    assign spec_rd_valid_ways = cpu_vld_row & active_way_mask;

    logic [NUM_WAYS-1 : 0]  en;
    logic [NUM_WAYS-1 : 0]  wren;
    logic [_WAY_BITS-1 : 0] way_vld;
    logic [_WAY_BITS-1 : 0] way_hit_idx;
    logic [NUM_WAYS-1 : 0]  cur_vld;
    logic [NUM_WAYS-1 : 0]  way_hit;
    logic [NUM_WAYS-1 : 0]  s1_way_hit;
    logic [NUM_WAYS-1 : 0]  snoop_way_vec;

    priority_encoder #(.WIDTH(NUM_WAYS), .LSB_PRIORITY("HIGH"))
    next_way (
        .input_unencoded (cur_vld),
        .output_valid    (),
        .output_encoded  (way_vld),
        .output_unencoded()
    );

    priority_encoder #(.WIDTH(NUM_WAYS), .LSB_PRIORITY("HIGH"))
    cur_hit (
        .input_unencoded (way_hit),
        .output_valid    (),
        .output_encoded  (way_hit_idx),
        .output_unencoded()
    );

    priority_encoder #(.WIDTH(NUM_WAYS), .LSB_PRIORITY("HIGH"))
    u_s1_hit_enc (
        .input_unencoded (s1_way_hit),
        .output_valid    (s1_hit),
        .output_encoded  (s1_hit_way),
        .output_unencoded()
    );

    // ========================================================================
    // 4. Per-Way 1D Single-Port Distributed LUTRAM Tags (RAM64X1S: 160 LUTRAMs)
    //    Unified 8 x 20-bit comparator bank shared across Snoop / FSM / S1 Hit
    // ========================================================================
    wire [_TAG_BITS-1 : 0] cmp_tag =
        snoop_lookup_q             ? snoop_tag   :
        (cur_state == STATE_COMPARE) ? current_tag :
                                     s1_tag;

    logic [NUM_WAYS-1 : 0] tag_eq;

    genvar k;
    generate
        for (k = 0; k < NUM_WAYS; k = k + 1) begin : g_tag_ways
            (* ram_style = "distributed" *) logic [_TAG_BITS-1 : 0] way_tag_mem [0 : _NUM_LINES-1];

            integer tw_i;
            initial begin
                for (tw_i = 0; tw_i < _NUM_LINES; tw_i = tw_i + 1) begin
                    way_tag_mem[tw_i] = '0;
                end
            end

            // Single-port address cpu_tag_set_idx (infers RAM64X1S: 1 LUT per bit!)
            always_ff @(posedge clk) begin
                if (wren[k]) begin
                    way_tag_mem[cpu_tag_set_idx] <= current_tag;
                end
            end

            // Synchronous tag read (S0 fast-path, Snoop S_IDLE->S_LOOKUP, or FSM)
            always_ff @(posedge clk) begin
                if (snoop_lookup_en || s0_read_en || (en[k] && !wren[k])) begin
                    tag_data[k] <= way_tag_mem[cpu_tag_set_idx];
                end
            end

            // Single shared 20-bit tag comparator per way
            assign tag_eq[k]        = (tag_data[k] == cmp_tag);

            // Channel B Snoop lookup (active on S_LOOKUP cycle when snoop_lookup_q==1)
            assign snoop_way_vec[k] = snoop_lookup_q && snoop_vld_row_q[k] && tag_eq[k];

            // Free way = active, neither valid nor reserved by an in-flight primary MSHR
            assign cur_vld[k]       = !cpu_vld_row[k] && !cur_pending_ways[k] && active_way_mask[k];

            // Use latched s1_valid_row_q (no combinational path from snoop_lookup_en -> cpu_vld_row -> fsm_hit!)
            assign way_hit[k]       = !snoop_lookup_q && !evict_buf_valid &&
                                      tag_access_done && (cur_state == STATE_COMPARE) &&
                                      s1_valid_row_q[k] && active_way_mask[k] && tag_eq[k];

            // Stage S1 Fast-Path synchronous tag hit evaluation (1 Hit / 1 Cycle)
            assign s1_way_hit[k]    = !snoop_lookup_q && s1_valid_row_q[k] && active_way_mask[k] && tag_eq[k];
        end
    endgenerate

    priority_encoder #(.WIDTH(NUM_WAYS), .LSB_PRIORITY("HIGH"))
    u_snoop_enc (
        .input_unencoded (snoop_way_vec),
        .output_valid    (snoop_hit),
        .output_encoded  (snoop_way),
        .output_unencoded()
    );

    // ========================================================================
    // 5. Single-Port Distributed LUTRAM Dirty Bits (8 x RAM64X1S, 0 FFs)
    // ========================================================================
    wire snoop_clear_dirty_fire = snoop_update_en && snoop_clear_dirty && snoop_hit;
    wire s1_dirty_wr_fire       = s1_hit_commit && s1_hit_write && !write_through;
    wire fsm_dirty_wr_fire      = write_keep && !write_through && (|way_hit);
    wire wren_any               = |wren;

    wire dirty_wr_en = snoop_clear_dirty_fire || fetch_done || mshr_wr_valid ||
                       s1_dirty_wr_fire || wren_any || fsm_dirty_wr_fire;

    wire [_LINE_BITS-1 : 0] dirty_rw_set =
        snoop_lookup_en        ? snoop_set_idx   :
        snoop_clear_dirty_fire ? snoop_set_idx   :
        fetch_done             ? refill_set_idx  :
        mshr_wr_valid          ? mshr_wr_set_idx :
        s1_dirty_wr_fire       ? s1_set_idx      :
                                 current_set_idx;

    wire [NUM_WAYS-1 : 0] dirty_rw_cur     = dirty_mem[dirty_rw_set];
    wire [NUM_WAYS-1 : 0] dirty_rw_vld_cur = dirty_rw_cur & valid_reg[dirty_rw_set];
    wire [NUM_WAYS-1 : 0] dirty_rw_next =
        snoop_clear_dirty_fire ? (dirty_rw_vld_cur & ~snoop_way_vec) :
        fetch_done             ? (dirty_rw_vld_cur & ~({{(NUM_WAYS-1){1'b0}}, 1'b1} << refill_way)) :
        mshr_wr_valid          ? (dirty_rw_vld_cur |  ({{(NUM_WAYS-1){1'b0}}, 1'b1} << mshr_wr_way)) :
        s1_dirty_wr_fire       ? (dirty_rw_vld_cur |  ({{(NUM_WAYS-1){1'b0}}, 1'b1} << s1_hit_way)) :
        wren_any               ? (dirty_rw_vld_cur & ~wren) :
                                 (dirty_rw_vld_cur |  way_hit);

    always_ff @(posedge clk) begin
        if (dirty_wr_en) begin
            dirty_mem[dirty_rw_set] <= dirty_rw_next;
        end
    end

    // Per-way dirty line counters (8 x 7-bit = 56 FFs, exact 1:1 with valid & dirty lines)
    reg [6 : 0] way_dirty_cnt [0 : NUM_WAYS-1];

    genvar dw;
    generate
        for (dw = 0; dw < NUM_WAYS; dw = dw + 1) begin : g_way_dirty_cnt
            assign way_has_dirty[dw] = (way_dirty_cnt[dw] != 7'd0);

            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    way_dirty_cnt[dw] <= 7'd0;
                end else if (dirty_wr_en) begin
                    if (!dirty_rw_vld_cur[dw] && dirty_rw_next[dw]) begin
                        way_dirty_cnt[dw] <= way_dirty_cnt[dw] + 7'd1;
                    end else if (dirty_rw_vld_cur[dw] && !dirty_rw_next[dw]) begin
                        way_dirty_cnt[dw] <= way_dirty_cnt[dw] - 7'd1;
                    end
                end
            end
        end
    endgenerate

`ifndef SYNTHESIS
    integer chk_s, chk_w;
    integer chk_pop;
    always @(posedge clk) begin
        if (rst_n) begin
            for (chk_w = 0; chk_w < NUM_WAYS; chk_w = chk_w + 1) begin
                chk_pop = 0;
                for (chk_s = 0; chk_s < _NUM_LINES; chk_s = chk_s + 1) begin
                    if (valid_reg[chk_s][chk_w] && dirty_mem[chk_s][chk_w]) begin
                        chk_pop = chk_pop + 1;
                    end
                end
                if (way_dirty_cnt[chk_w] !== chk_pop[6:0]) begin
                    $display("[FATAL][TAG_ARRAY DIRTY CNT MISMATCH] way=%0d cnt=%0d popcount=%0d at time %0t",
                             chk_w, way_dirty_cnt[chk_w], chk_pop, $time);
                    $fatal(1);
                end
            end
        end
    end
`endif

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s1_valid_row_q    <= {NUM_WAYS{1'b0}};
            snoop_vld_row_q   <= {NUM_WAYS{1'b0}};
            snoop_dirty_row_q <= {NUM_WAYS{1'b0}};
            snoop_lookup_q    <= 1'b0;
        end else begin
            snoop_lookup_q <= snoop_lookup_en;
            if (s0_read_en || ((cur_state == STATE_IDLE) && fsm_valid && !pipeline_hold)) begin
                s1_valid_row_q <= cpu_vld_row;
            end
            if (snoop_lookup_en) begin
                snoop_vld_row_q   <= cpu_vld_row;
                snoop_dirty_row_q <= dirty_rw_cur;
            end
        end
    end

    assign snoop_dirty = snoop_hit && snoop_dirty_row_q[snoop_way];

    // ========================================================================
    // 6. Hybrid v5 Replacement in Distributed LUTRAM (1RW -> 22 LUTRAMs, 0 FFs)
    //    NMRU-Guard + Stride-8 2-bit SRRIP
    // ========================================================================
    wire repl_snoop_inv = snoop_update_en && snoop_invalidate && snoop_hit;

    wire [_LINE_BITS-1 : 0] repl_set_idx =
        repl_snoop_inv ? snoop_set_idx :
        s1_hit_commit  ? s1_set_idx    :
                         current_set_idx;

    wire [NUM_WAYS*2-1 : 0] rrpv_row_cur = rrpv_mem[repl_set_idx];
    wire [_WAY_BITS*2-1: 0] nmru_row_cur = nmru_mem[repl_set_idx];

    wire [_WAY_BITS-1 : 0]  cur_mru_way    = nmru_row_cur[_WAY_BITS-1 : 0];
    wire [_WAY_BITS-1 : 0]  cur_last_alloc = nmru_row_cur[_WAY_BITS*2-1 : _WAY_BITS];

    logic [NUM_WAYS-1 : 0]  srrip_m3, srrip_m2, srrip_m1, srrip_m0;
    logic [1 : 0]           srrip_aged [0 : NUM_WAYS-1];
    logic                   srrip_v3, srrip_v2, srrip_v1, srrip_v0;
    logic [_WAY_BITS-1 : 0] srrip_w3, srrip_w2, srrip_w1, srrip_w0;
    logic [_WAY_BITS-1 : 0] fb_way;
    logic                   fb_valid;

    genvar rw;
    generate
        for (rw = 0; rw < NUM_WAYS; rw = rw + 1) begin : g_srrip_masks
            wire [1:0] rrpv_w       = rrpv_row_cur[rw*2 +: 2];
            wire       srrip_elig_w = !cur_pending_ways[rw] && active_way_mask[rw];
            assign srrip_m3[rw] = srrip_elig_w && (rrpv_w == 2'd3);
            assign srrip_m2[rw] = srrip_elig_w && (rrpv_w == 2'd2);
            assign srrip_m1[rw] = srrip_elig_w && (rrpv_w == 2'd1);
            assign srrip_m0[rw] = srrip_elig_w && (rrpv_w == 2'd0);
        end
    endgenerate

    priority_encoder #(.WIDTH(NUM_WAYS), .LSB_PRIORITY("HIGH"))
    u_srrip_pe3 (.input_unencoded(srrip_m3), .output_valid(srrip_v3), .output_encoded(srrip_w3), .output_unencoded());
    priority_encoder #(.WIDTH(NUM_WAYS), .LSB_PRIORITY("HIGH"))
    u_srrip_pe2 (.input_unencoded(srrip_m2), .output_valid(srrip_v2), .output_encoded(srrip_w2), .output_unencoded());
    priority_encoder #(.WIDTH(NUM_WAYS), .LSB_PRIORITY("HIGH"))
    u_srrip_pe1 (.input_unencoded(srrip_m1), .output_valid(srrip_v1), .output_encoded(srrip_w1), .output_unencoded());
    priority_encoder #(.WIDTH(NUM_WAYS), .LSB_PRIORITY("HIGH"))
    u_srrip_pe0 (.input_unencoded(srrip_m0), .output_valid(srrip_v0), .output_encoded(srrip_w0), .output_unencoded());
    priority_encoder #(.WIDTH(NUM_WAYS), .LSB_PRIORITY("HIGH"))
    u_nmru_fb   (.input_unencoded(active_way_mask & ~cur_pending_ways), .output_valid(fb_valid), .output_encoded(fb_way), .output_unencoded());

    wire [_WAY_BITS-1 : 0] nmru_c1      = cur_mru_way + 3'd1;
    wire [_WAY_BITS-1 : 0] nmru_c2      = cur_mru_way + 3'd2;
    wire [_WAY_BITS-1 : 0] nmru_pref    = (nmru_c1 == cur_last_alloc) ? nmru_c2 : nmru_c1;
    wire [_WAY_BITS-1 : 0] nmru_alt     = (nmru_c1 == cur_last_alloc) ? nmru_c1 : nmru_c2;
    wire                   nmru_pref_ok = active_way_mask[nmru_pref] && !cur_pending_ways[nmru_pref];
    wire                   nmru_alt_ok  = active_way_mask[nmru_alt]  && !cur_pending_ways[nmru_alt];
    wire [_WAY_BITS-1 : 0] nmru_cand_safe =
        nmru_pref_ok ? nmru_pref :
        nmru_alt_ok  ? nmru_alt  : fb_way;
    wire nmru_has_cand = nmru_pref_ok || nmru_alt_ok || fb_valid;

    wire [_WAY_BITS-1 : 0] srrip_cand_safe =
        srrip_v3 ? srrip_w3 :
        srrip_v2 ? srrip_w2 :
        srrip_v1 ? srrip_w1 : srrip_w0;
    wire [1 : 0] srrip_delta =
        srrip_v3 ? 2'd0 :
        srrip_v2 ? 2'd1 :
        srrip_v1 ? 2'd2 : 2'd3;
    wire srrip_has_cand = srrip_v3 | srrip_v2 | srrip_v1 | srrip_v0;

    generate
        for (rw = 0; rw < NUM_WAYS; rw = rw + 1) begin : g_srrip_age
            wire [2 : 0] srrip_sum_w = {1'b0, rrpv_row_cur[rw*2 +: 2]} + {1'b0, srrip_delta};
            assign srrip_aged[rw] = (srrip_sum_w > 3'd3) ? 2'd3 : srrip_sum_w[1:0];
        end
    endgenerate

    wire                   is_diff_miss_set  = (current_set_idx != prev_miss_set_q);
    wire                   is_stride8_miss   = is_diff_miss_set && (current_set_idx[2:0] == prev_miss_set_q[2:0]);
    wire                   use_srrip_mode    = (srrip_hold_q != 4'd0) || is_stride8_miss;
    wire [_WAY_BITS-1 : 0] evict_cand_way    = use_srrip_mode ? srrip_cand_safe : nmru_cand_safe;
    wire                   has_evictable_way = use_srrip_mode ? srrip_has_cand  : nmru_has_cand;

    logic [_WAY_BITS-1 : 0] way;

    assign fsm_accessed = tag_access_done && (cur_state == STATE_COMPARE);
    assign fsm_hit      = |way_hit;
    assign alloc_way    = way;

`ifdef MULTIWAY
    assign fsm_way      = (cur_state == STATE_COMPARE) ? way : way_keep;
`endif

    // ========================================================================
    // 7. Dirty Victim Eviction Buffer (8x64b LUTRAM + Locked evict_way_buf)
    // ========================================================================
    reg [_TAG_BITS-1 : 0]   evict_tag_buf;
    reg [_LINE_BITS-1 : 0]  evict_set_buf;
    reg [_WAY_BITS-1 : 0]   evict_way_buf;
    reg [3 : 0]             evict_rd_cnt;

    wire [_WAY_BITS-1 : 0] active_evict_way = (evict_buf_valid || (evict_rd_cnt != 4'd0))
                                              ? evict_way_buf : evict_cand_way;

    wire ctrl_busy_for_evict = pipeline_hold;

    wire victim_is_dirty = cpu_vld_row[active_evict_way] && dirty_rw_cur[active_evict_way];
    wire is_dirty_miss   = tag_access_done && (cur_state == STATE_COMPARE) &&
                           !fsm_hit && !mshr_coalesce_hit && !write_through &&
                           !(|cur_vld) && has_evictable_way && victim_is_dirty &&
                           !ctrl_busy_for_evict && !evict_burst_active;

    wire snoop_matches_evict_buf = evict_buf_valid && snoop_update_en && snoop_hit &&
                                   (snoop_set_idx == evict_set_buf) &&
                                   (snoop_tag == evict_tag_buf);

    wire [2 : 0] evict_store_beat = evict_rd_cnt[2:0] - 3'd1;
    wire evict_ram_wr_en = is_dirty_miss && !evict_buf_valid &&
                           (evict_rd_cnt >= 4'd1) && (evict_rd_cnt <= 4'd8);

    // 8 x 64-bit Distributed LUTRAM write (no async reset)
    always_ff @(posedge clk) begin
        if (evict_ram_wr_en) begin
            evict_buf_ram[evict_store_beat] <= arr_in_word;
        end
    end

    // Streaming 64-bit read port directly to tl_channel_c_engine
    assign write_data_word = evict_buf_ram[evict_rd_beat];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            evict_buf_valid <= 1'b0;
            evict_rd_cnt    <= 4'd0;
            evict_way_buf   <= '0;
        end else begin
            if (snoop_matches_evict_buf && (snoop_clear_dirty || snoop_invalidate)) begin
                // Snoop ProbeAckData already wrote back/invalidated this victim!
                evict_buf_valid <= 1'b0;
                evict_rd_cnt    <= 4'd0;
            end else if ((cur_state == STATE_COMPARE) && (next_state == STATE_IDLE)) begin
                // Bug C fix: Always clear evict_buf_valid when retiring STATE_COMPARE
                // (prevents stale evict_buf_valid if a Snoop freed a way mid-stall!)
                evict_buf_valid <= 1'b0;
                evict_rd_cnt    <= 4'd0;
            end else if (is_dirty_miss && !evict_buf_valid) begin
                if (evict_rd_cnt == 4'd0) begin
                    evict_way_buf <= evict_cand_way;
                end
                if (evict_rd_cnt == 4'd8) begin
                    evict_buf_valid <= 1'b1;
                    evict_rd_cnt    <= 4'd0;
                end else begin
                    evict_rd_cnt    <= evict_rd_cnt + 4'd1;
                end
            end else if (!evict_buf_valid) begin
                evict_rd_cnt <= 4'd0;
            end
        end
    end

    // Tag/Set eviction metadata registers (no async reset needed; gated by evict_buf_valid)
    always_ff @(posedge clk) begin
        if (is_dirty_miss && !evict_buf_valid && (evict_rd_cnt == 4'd8)) begin
            evict_tag_buf <= tag_data[evict_way_buf];
            evict_set_buf <= current_set_idx;
        end
    end

    wire [ADDR_SIZE-1 : 0] stable_evict_addr = evict_buf_valid ?
        {evict_tag_buf, evict_set_buf, {_OFFSET_BITS{1'b0}}} :
        {tag_data[active_evict_way], current_set_idx, {_OFFSET_BITS{1'b0}}};

    // ========================================================================
    // 8. Request Context & Unified Valid-Array Updates
    // ========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cur_state  <= STATE_IDLE;
            write_keep <= 1'b0;
            way_keep   <= '0;
        end else begin
            cur_state  <= next_state;
            if ((cur_state == STATE_IDLE) && fsm_valid && fsm_ready) begin
                write_keep <= fsm_write;
            end
            if (cur_state == STATE_COMPARE) begin
                way_keep   <= way;
            end
        end
    end

    always_ff @(posedge clk) begin
        if ((cur_state == STATE_IDLE) && fsm_valid && fsm_ready) begin
            addr_keep <= fsm_addr;
        end
    end

    // Unified single write port for 512-FF valid_reg (saves ~1,000 LUTs vs 3 write decoders)
    wire snoop_inv_fire = snoop_update_en && snoop_invalidate && snoop_hit;
    wire vld_wr_en      = snoop_inv_fire || fetch_done || wren_any;
    wire [_LINE_BITS-1 : 0] vld_wr_set =
        snoop_inv_fire ? snoop_set_idx  :
        fetch_done     ? refill_set_idx :
                         current_set_idx;
    wire [NUM_WAYS-1 : 0] vld_wr_mask =
        snoop_inv_fire ? snoop_way_vec :
        fetch_done     ? ({{(NUM_WAYS-1){1'b0}}, 1'b1} << refill_way) :
                         wren;
    wire vld_wr_set_val = fetch_done && !snoop_inv_fire;

    integer li;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (li = 0; li < _NUM_LINES; li = li + 1) begin
                valid_reg[li] <= {NUM_WAYS{1'b0}};
            end
        end else begin
            if (|way_inv_pulse) begin
                for (li = 0; li < _NUM_LINES; li = li + 1) begin
                    valid_reg[li] <= valid_reg[li] & ~way_inv_pulse;
                end
            end
            if (vld_wr_en) begin
                if (vld_wr_set_val) begin
                    valid_reg[vld_wr_set] <= (valid_reg[vld_wr_set] | vld_wr_mask) & ~way_inv_pulse;
                end else begin
                    valid_reg[vld_wr_set] <= (valid_reg[vld_wr_set] & ~vld_wr_mask) & ~way_inv_pulse;
                end
            end
        end
    end

    // ========================================================================
    // 9. Replacement Policy LUTRAM & Global Stride-8 State Updates
    // ========================================================================
    wire fsm_hit_upd      = (cur_state == STATE_COMPARE) && (next_state == STATE_IDLE) && fsm_hit;
    wire repl_miss_upd    = (cur_state == STATE_COMPARE) && (next_state == STATE_IDLE) &&
                            !fsm_hit && !mshr_coalesce_hit;
    wire [4 : 0] stride8_next_sum = {1'b0, stride8_cnt_q} + 5'd3;

    wire repl_wr_en = repl_snoop_inv || s1_hit_commit || repl_miss_upd || fsm_hit_upd;

    logic [NUM_WAYS*2-1 : 0] rrpv_row_next;
    logic [_WAY_BITS*2-1: 0] nmru_row_next;

    integer rw_i;
    always_comb begin
        rrpv_row_next = rrpv_row_cur;
        nmru_row_next = nmru_row_cur;

        if (repl_snoop_inv) begin
            for (rw_i = 0; rw_i < NUM_WAYS; rw_i = rw_i + 1) begin
                if (snoop_way_vec[rw_i]) begin
                    rrpv_row_next[rw_i*2 +: 2] = 2'd3;
                end
            end
        end else if (s1_hit_commit) begin
            nmru_row_next[_WAY_BITS-1 : 0] = s1_hit_way;
            rrpv_row_next[s1_hit_way*2 +: 2] = 2'd0;
        end else if (repl_miss_upd) begin
            nmru_row_next = {way, way}; // {last_alloc_way, mru_way}
            if (use_srrip_mode) begin
                if (!(|cur_vld)) begin
                    for (rw_i = 0; rw_i < NUM_WAYS; rw_i = rw_i + 1) begin
                        rrpv_row_next[rw_i*2 +: 2] = srrip_aged[rw_i];
                    end
                end
                rrpv_row_next[way*2 +: 2] = 2'd2;
            end else begin
                rrpv_row_next[way*2 +: 2] = 2'd0;
            end
        end else if (fsm_hit_upd) begin
            nmru_row_next[_WAY_BITS-1 : 0] = way;
            rrpv_row_next[way*2 +: 2]      = 2'd0;
        end
    end

    // Single-port Distributed LUTRAM updates (no async reset -> 22 RAM64X1S)
    always_ff @(posedge clk) begin
        if (repl_wr_en) begin
            rrpv_mem[repl_set_idx] <= rrpv_row_next;
            if (!repl_snoop_inv) begin
                nmru_mem[repl_set_idx] <= nmru_row_next;
            end
        end
    end

    // Tiny global Stride-8 detector registers (26 FFs)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            prev_miss_set_q <= '0;
            stride8_cnt_q   <= 4'd0;
            srrip_hold_q    <= 4'd0;
            hit_div_q       <= 12'd0;
        end else begin
            if (repl_miss_upd) begin
                prev_miss_set_q <= current_set_idx;
                if (is_stride8_miss) begin
                    stride8_cnt_q <= (stride8_next_sum > 5'd15) ? 4'd15 : stride8_next_sum[3:0];
                    if (stride8_next_sum >= 5'd9) begin
                        srrip_hold_q <= 4'd15;
                        hit_div_q    <= 12'd0;
                    end
                end else if (is_diff_miss_set && (stride8_cnt_q > 4'd0)) begin
                    stride8_cnt_q <= stride8_cnt_q - 4'd1;
                end
            end else if (fsm_hit_upd || s1_hit_commit) begin
                hit_div_q <= hit_div_q + 12'd1;
                if ((hit_div_q == 12'hFFF) && (srrip_hold_q > 4'd0)) begin
                    srrip_hold_q <= srrip_hold_q - 4'd1;
                end
            end
        end
    end

    // ========================================================================
    // 10. Combinational Control & Eviction Logic
    // ========================================================================
    always_comb begin
        next_state     = cur_state;
        fsm_ready      = (cur_state == STATE_IDLE) && !pipeline_hold;
        fsm_miss_ready = 1'b0;

        wren           = '0;
        en             = '0;

        write_valid    = 1'b0;
        write_addr     = stable_evict_addr;

        arr_valid      = 1'b0;
        arr_write      = 1'b0;
        arr_addr       = '0;
        way            = '0;

        case (cur_state)
            STATE_IDLE: begin
                if (fsm_valid && !pipeline_hold) begin
                    en         = {NUM_WAYS{1'b1}};
                    next_state = STATE_COMPARE;
                end
            end

            STATE_COMPARE: begin
                en = {NUM_WAYS{1'b1}};

                if (tag_access_done && !snoop_lookup_q) begin
                    if (|way_hit) begin
                        // CACHE HIT (READ OR WRITE)
                        way        = way_hit_idx;
                        next_state = STATE_IDLE;
                        if (write_keep) begin
                            arr_addr  = addr_keep;
                            arr_write = 1'b1;
                            arr_valid = 1'b1;
                        end
                    end else if (mshr_coalesce_hit) begin
                        // COALESCED MISS: Line already allocated by an MSHR
                        fsm_miss_ready = 1'b1;
                        next_state     = STATE_IDLE;
                    end else if (|cur_vld) begin
                        // PRIMARY MISS INTO FREE WAY (NO EVICTION NEEDED)
                        if (!ctrl_busy_for_evict) begin
                            way            = way_vld;
                            wren           = ({{(NUM_WAYS-1){1'b0}}, 1'b1} << way_vld);
                            fsm_miss_ready = 1'b1;
                            next_state     = STATE_IDLE;
                        end
                    end else if (evict_buf_valid) begin
                        // LOCKED DIRTY VICTIM READY FOR RELEASEDATA (Bug C fix!)
                        way        = evict_way_buf;
                        write_addr = stable_evict_addr;
                        if (!ctrl_busy_for_evict) begin
                            write_valid = 1'b1;
                            if (write_ready) begin
                                wren           = ({{(NUM_WAYS-1){1'b0}}, 1'b1} << evict_way_buf);
                                fsm_miss_ready = 1'b1;
                                next_state     = STATE_IDLE;
                            end
                        end
                    end else if (has_evictable_way) begin
                        // PRIMARY MISS WITH VICTIM REPLACEMENT
                        way = active_evict_way;
                        if (!ctrl_busy_for_evict) begin
                            if (!write_through && victim_is_dirty) begin
                                if (!evict_burst_active && (evict_rd_cnt < 4'd8)) begin
                                    arr_valid = 1'b1;
                                    arr_write = 1'b0;
                                    arr_addr  = {current_tag, current_set_idx, evict_rd_cnt[2:0], {(_OFFSET_BITS-_TRANSFER_BITS){1'b0}}};
                                end
                            end else begin
                                // Clean victim: silently overwrite tag
                                wren           = ({{(NUM_WAYS-1){1'b0}}, 1'b1} << active_evict_way);
                                fsm_miss_ready = 1'b1;
                                next_state     = STATE_IDLE;
                            end
                        end
                    end
                end
            end

            default: next_state = STATE_IDLE;
        endcase
    end

endmodule: custom_tag_array
