// ============================================================================
// File: cache_controller_nb.v
// Module: cache_controller_nb
// Description: Non-Blocking Set-Associative Cache Controller (v6a)
// Architecture:
//   - Deadlock Fixes:
//       * Bug A: Channel B Snoop has strict priority over Refill Commit
//         (breaks circular wait return_ready <-> snoop_can_accept)
//       * Bug B: fsm_rd_launch replaces fsm_valid in refill_bg_step/d_arr_valid
//         (breaks deadlock when tag_evict_stalled=1 & refill_drain_busy_q=1)
//   - Area & Power Optimizations:
//       * Ping-Pong 2 x (8x64b) byte-writable Distributed LUTRAM refill/snoop
//         buffer (replaces 1,024 FFs of r_shared_data_q + refill_line_buf)
//       * Per-way BRAM EN gating (0/8 idle, 1/8 write/refill/snoop/evict,
//         valid-ways-only speculative load)
//       * Compact 4-entry Store Buffer (no async reset on payload/addr)
// ============================================================================

`timescale 1ns / 100ps

`ifndef CFG_TOTAL_SIZE
    `define CFG_TOTAL_SIZE 262144        // Default: 32 KiB (262,144 bits)
`endif

`ifndef CFG_NUM_WAYS
    `define CFG_NUM_WAYS 8               // Default: 8-Way Set-Associative
`endif

`ifndef CFG_MSHR_SIZE
    `define CFG_MSHR_SIZE 8               // Default: 8 MSHRs
`endif

`ifndef CFG_DATA_ELEMENTS
    `define CFG_DATA_ELEMENTS 64         // Default: 64 Bytes per line (512 bits)
`endif

`ifndef CFG_LATENCY
    `define CFG_LATENCY 1                // Default: 1-cycle synchronous SRAM read latency
`endif

`ifndef CFG_BOUND_SIZE
    `define CFG_BOUND_SIZE 4             // Default: 4-bit security address bounds
`endif

module cache_controller_nb #(
    parameter   TOTAL_SIZE             = `CFG_TOTAL_SIZE,
    parameter   ADDR_SIZE              = 32,
    parameter   DATA_SIZE              = 64,
    parameter   SOURCE_WIDTH           = 7,
    parameter   DATA_ELEMENTS          = `CFG_DATA_ELEMENTS,
    localparam  SIZE                   = 4,
    parameter   LATENCY                = `CFG_LATENCY,
    parameter   BOUND_SIZE             = `CFG_BOUND_SIZE,
    localparam  QUEUE_SIZE             = 0,
    parameter   NUM_WAYS               = `CFG_NUM_WAYS,
    parameter   MSHR_SIZE              = `CFG_MSHR_SIZE,
    localparam  SET_REPLACEMENT_POLICY = "NMRU",

    localparam  _BLOCK_SIZE            = DATA_ELEMENTS * 8,
    localparam  _NUM_LINES             = TOTAL_SIZE / _BLOCK_SIZE / NUM_WAYS,
    localparam  _OFFSET_BITS           = $clog2(DATA_ELEMENTS),
    localparam  _LINE_BITS             = $clog2(_NUM_LINES),
    localparam  _TAG_BITS              = ADDR_SIZE - _LINE_BITS - _OFFSET_BITS,
    localparam  _NUM_TRANSFER          = _BLOCK_SIZE / DATA_SIZE,
    localparam  _TRANSFER_BITS         = (_NUM_TRANSFER > 1) ? $clog2(_NUM_TRANSFER) : 1,
    localparam  _WAY_BITS              = (NUM_WAYS > 1) ? $clog2(NUM_WAYS) : 1
) (
    input  wire                                         clk_h,
    input  wire                                         clk_l,
    input  wire                                         rst_n,

    // Memory-Mapped Configuration Port (tied off in WB mode)
    input  wire [7 : 0]                                 cfg_addr,
    input  wire [31 : 0]                                cfg_data_in,
    output wire [31 : 0]                                cfg_data_out,
    input  wire                                         cfg_valid,
    output wire                                         cfg_ready,

    // Upstream CPU / TileLink Request Path (Slow-Path Miss & Replay Engine)
    input  wire [ADDR_SIZE-1 : 0]                       in_addr,
    input  wire [DATA_SIZE-1 : 0]                       in_data,
    input  wire [(DATA_SIZE/8)-1 : 0]                   in_byteen,
    input  wire [SOURCE_WIDTH-1 : 0]                    in_source,
    input  wire [2 : 0]                                 in_opcode,
    input  wire                                         in_valid,
    input  wire                                         in_write,
    output wire                                         in_ready,

    // Fast-Path S0 -> S1 Single-Cycle Hit Pipeline & 4-Entry Store Buffer
    output wire                                         fast_can_s0,
    input  wire                                         s0_lookup_valid,
    input  wire                                         s0_lookup_read_data,
    input  wire [ADDR_SIZE-1 : 0]                       s0_lookup_addr,
    input  wire [ADDR_SIZE-1 : 0]                       s1_lookup_addr,
    output wire                                         s1_fast_hit,
    output wire [DATA_SIZE-1 : 0]                       s1_fast_rdata,
    input  wire                                         s1_fast_commit,
    input  wire                                         s1_fast_write,
    input  wire [DATA_SIZE-1 : 0]                       s1_fast_wdata,
    input  wire [(DATA_SIZE/8)-1 : 0]                   s1_fast_wmask,
    output wire                                         stb_empty,

    // Upstream CPU / TileLink Response Path
    output wire [ADDR_SIZE-1 : 0]                       out_addr,
    output wire [DATA_SIZE-1 : 0]                       out_data,
    output wire [SOURCE_WIDTH-1 : 0]                    out_source,
    output wire [2 : 0]                                 out_opcode,
    output wire                                         out_valid,
    input  wire                                         out_ready,

    // Direct Multi-MSHR Refill Interface (Streaming 64-bit Channel D -> Ping-Pong LUTRAM)
    output wire                                         refill_req_valid,
    input  wire                                         refill_req_ready,
    output wire [$clog2(MSHR_SIZE)-1 : 0]               refill_req_id,
    output wire [ADDR_SIZE-1 : 0]                       refill_req_addr,
    input  wire                                         refill_beat_wr_en,
    input  wire [_TRANSFER_BITS-1 : 0]                  refill_beat_wr_idx,
    input  wire [DATA_SIZE-1 : 0]                       refill_beat_wr_data,
    input  wire                                         refill_commit_valid,
    output wire                                         refill_commit_ready,
    input  wire [$clog2(MSHR_SIZE)-1 : 0]               refill_commit_id,
    output wire                                         refill_grant_ack_pulse,
    output wire [$clog2(MSHR_SIZE)-1 : 0]               refill_grant_ack_id,

    // Direct Dirty Victim Eviction Interface (Streaming 64-bit LUTRAM -> Channel C)
    output wire                                         evict_valid,
    output wire [ADDR_SIZE-1 : 0]                       evict_addr,
    input  wire [_TRANSFER_BITS-1 : 0]                  c_beat_idx,
    output wire [DATA_SIZE-1 : 0]                       evict_data_word,
    input  wire                                         evict_ready,
    input  wire                                         evict_burst_active,

    // Legacy Writeback Port (Idle in WB mode)
    output wire [ADDR_SIZE-1 : 0]                       write_addr,
    output wire [DATA_SIZE-1 : 0]                       write_data,
    output wire [(DATA_SIZE/8)-1 : 0]                   write_byteen,
    output wire                                         write_valid,
    input  wire                                         write_ready,

    // Coherent TileLink-C Channel B Snoop Interface (Streaming 64-bit -> Channel C)
    input  wire                                         snoop_req_hold,
    output wire                                         snoop_can_accept,
    input  wire                                         snoop_lookup_en,
    input  wire [ADDR_SIZE-1 : 0]                       snoop_addr,
    input  wire                                         snoop_update_en,
    input  wire                                         snoop_invalidate,
    input  wire                                         snoop_clear_dirty,
    input  wire                                         snoop_read_data_en,
    output wire                                         snoop_hit,
    output wire                                         snoop_dirty,
    output wire [DATA_SIZE-1 : 0]                       snoop_data_word,

    // Status & Performance Telemetry
    output wire                                         mshr_empty,
    output wire                                         perf_miss
);

    localparam MSHR_ADDR_W = $clog2(MSHR_SIZE);

    wire [_WAY_BITS-1 : 0] fsm_way;
    wire [_WAY_BITS-1 : 0] tag_alloc_way;
    wire [_WAY_BITS-1 : 0] snoop_way;

    // Configuration port tied off cleanly in Write-Back mode (zero dead register_file FFs)
    wire write_through = 1'b0;
    assign cfg_data_out = 32'd0;
    assign cfg_ready    = 1'b1;

    assign write_addr   = {ADDR_SIZE{1'b0}};
    assign write_data   = {DATA_SIZE{1'b0}};
    assign write_byteen = {(DATA_SIZE/8){1'b0}};
    assign write_valid  = 1'b0;

    // ========================================================================
    // 1. Direct Multi-MSHR Refill & Ping-Pong 2 x (8x64b) LUTRAM Buffer
    //    Replaces 1,024 FFs (r_shared_data_q + refill_line_buf) with ~96 LUTRAMs
    // ========================================================================
    wire [DATA_SIZE-1 : 0]   arr_word;
    wire [ADDR_SIZE-1 : 0]   return_addr = {ADDR_SIZE{1'b0}};
    wire                     return_valid;
    wire                     return_ready;

    wire                     mshr_issue_valid;
    wire                     mshr_issue_ready;
    wire [MSHR_ADDR_W-1 : 0] mshr_issue_id;
    wire [ADDR_SIZE-1 : 0]   mshr_issue_addr;
    wire [_WAY_BITS-1 : 0]   mshr_issue_way;
    wire                     mshr_deq_has_next;

    reg  [MSHR_ADDR_W-1 : 0] active_deq_head_id_q;
    reg                      refill_wr_bank_q; // 0: D writes Bank0 / CPU uses Bank1; 1: swapped

    assign refill_req_valid    = mshr_issue_valid;
    assign mshr_issue_ready    = refill_req_ready;
    assign refill_req_id       = mshr_issue_id;
    assign refill_req_addr     = mshr_issue_addr;
    assign return_valid        = refill_commit_valid;
    assign refill_commit_ready = return_ready;

    // ========================================================================
    // 2. Non-Blocking Pipeline & 8-Entry MSHR Subsystem
    // ========================================================================
    wire [ADDR_SIZE-1 : 0]     fsm_addr;
    wire [DATA_SIZE-1 : 0]     fsm_data;
    wire                       fsm_valid;
    wire                       fsm_rw;
    wire                       tag_ready;
    wire                       fsm_accessed;
    wire                       fsm_hit;
    wire                       fsm_miss_ready;

    wire                       fsm_in_ready;
    wire [ADDR_SIZE-1 : 0]     fsm_out_addr;
    wire [DATA_SIZE-1 : 0]     fsm_out_data;
    wire [SOURCE_WIDTH-1 : 0]  fsm_out_source;
    wire [2 : 0]               fsm_out_opcode;
    wire                       fsm_out_valid;
    wire                       fsm_out_ready;

    wire                       mshr_fin_valid;
    wire                       mshr_fin_is_hit;
    wire [MSHR_ADDR_W-1 : 0]   mshr_fin_id;
    wire                       miss_trigger;

    wire                       mshr_alloc_ready;
    wire [MSHR_ADDR_W-1 : 0]   mshr_alloc_id;
    wire                       mshr_lookup_match;
    wire [MSHR_ADDR_W-1 : 0]   mshr_lookup_match_id;
    wire [_LINE_BITS-1 : 0]    pend_check_set;
    wire [NUM_WAYS-1 : 0]      cur_pending_ways;
    wire [NUM_WAYS-1 : 0]      all_pending_ways;

    // Dynamic Way-Shutdown (v6a_ws / v6a_atd_dirty) control wires
    wire [NUM_WAYS-1 : 0]      way_has_dirty;
    wire [NUM_WAYS-1 : 0]      active_way_mask;
    wire [NUM_WAYS-1 : 0]      way_sleep;
    wire [NUM_WAYS-1 : 0]      way_inv_pulse;
    wire                       way_waking;
    wire                       way_shut_stall;
    wire                       way_snoop_hold;
    wire                       way_ctrl_stall = way_waking || way_shut_stall;

    wire [ADDR_SIZE-1 : 0]     mshr_fill_addr;
    wire [_WAY_BITS-1 : 0]     mshr_fill_way;

    wire                       mshr_deq_valid;
    wire                       mshr_deq_rw;
    wire [SOURCE_WIDTH-1 : 0]  mshr_deq_source;
    wire [2 : 0]               mshr_deq_opcode;
    wire [ADDR_SIZE-1 : 0]     mshr_deq_addr;
    wire [(DATA_SIZE/8)-1 : 0] mshr_deq_byteen;
    wire [DATA_SIZE-1 : 0]     mshr_deq_data;
    wire [_WAY_BITS-1 : 0]     mshr_deq_way;
    wire [MSHR_ADDR_W-1 : 0]   mshr_deq_id;
    wire                       mshr_deq_ready;

    // ========================================================================
    // 3. 4-Entry Compact Store Buffer (STB) & Fast-Path S0 -> S1 Arbitration
    // ========================================================================
    localparam STB_DEPTH = 4;

    reg [STB_DEPTH-1 : 0]     stb_valid;
    reg [2 : 0]               stb_count;
    reg [1 : 0]               stb_rd_ptr;
    reg [1 : 0]               stb_wr_ptr;
    // Payload arrays without async reset (circular ring -> pure FF CE, zero shift mux LUTs!)
    reg [ADDR_SIZE-4 : 0]     stb_waddr [0 : STB_DEPTH-1];
    reg [_WAY_BITS-1 : 0]     stb_way   [0 : STB_DEPTH-1];
    reg [DATA_SIZE-1 : 0]     stb_wdata [0 : STB_DEPTH-1];
    reg [(DATA_SIZE/8)-1 : 0] stb_wmask [0 : STB_DEPTH-1];

    wire [_WAY_BITS-1 : 0]    tag_s1_hit_way;
    wire                      tag_s1_hit;
    wire [NUM_WAYS-1 : 0]     spec_rd_valid_ways;

    assign stb_empty         = (stb_count == 3'd0);
    wire   stb_almost_full   = (stb_count >= 3'd3);
    wire   slow_fsm_busy     = (c_fsm.cur_state != 1'b0) || (tag_array.cur_state != 2'd0);
    wire   s1_fast_wr_commit = s1_fast_commit && s1_fast_write;
    wire   cpu_fast_wr_busy  = !stb_empty || s1_fast_wr_commit;

    // Block new S0 intake during return_valid or mshr_deq_valid (guarantees
    // single-port LUTRAM exclusivity between mshr_deq and refill_buf_s1_hit)
    wire refill_sram_busy = return_valid || mshr_deq_valid;
    wire pipeline_hold    = snoop_req_hold || refill_sram_busy;

    assign fast_can_s0        = !pipeline_hold && !slow_fsm_busy && !stb_almost_full && !way_ctrl_stall;
    assign s1_fast_hit        = tag_s1_hit;

    wire tag_compare_stalled  = (tag_array.cur_state == 2'd1) && !fsm_hit &&
                                !mshr_lookup_match && (tag_array.evict_rd_cnt == 4'd0);
    wire cpu_sram_idle        = ((tag_array.cur_state == 2'd0) || tag_compare_stalled) &&
                                !s0_lookup_valid && !cpu_fast_wr_busy;

    reg  [2 : 0]              refill_wr_beat_q;
    reg                       refill_drain_busy_q;
    reg  [ADDR_SIZE-7 : 0]    refill_buf_line_q; // [31:6] = 26 bits (trimmed low 6 bits)
    reg  [_WAY_BITS-1 : 0]    refill_buf_way_q;

    wire                      tag_arr_valid;
    wire                      tag_arr_write;
    wire [ADDR_SIZE-1 : 0]    tag_arr_addr;
    wire                      tag_evict_rd_en = tag_arr_valid && !tag_arr_write;

    // ========================================================================
    // BUG A FIX: Strict Channel B Snoop Priority over Refill Commit!
    //   Old code deadlocked when return_valid==1 && mem_b_valid==1 because
    //   return_ready waited on !snoop_req_hold AND snoop_can_accept waited on
    //   !return_valid. Since incoming GrantData sits in wr_bank while Snoop
    //   uses rd_bank (free whenever !mshr_deq_valid && !refill_drain_busy_q),
    //   snoop_can_accept MUST NOT wait for !return_valid.
    // ========================================================================
    assign snoop_can_accept       = cpu_sram_idle && !mshr_deq_valid && !refill_drain_busy_q && !way_snoop_hold;
    assign return_ready           = cpu_sram_idle && !snoop_req_hold && !mshr_deq_valid && !refill_drain_busy_q;

    wire   return_commit          = return_valid && return_ready;
    wire   mshr_store_commit      = mshr_deq_valid && mshr_deq_ready && mshr_deq_rw;
    wire   last_mshr_deq          = mshr_deq_valid && mshr_deq_ready && !mshr_deq_has_next;

    assign refill_grant_ack_pulse = last_mshr_deq;
    assign refill_grant_ack_id    = active_deq_head_id_q;

    wire mshr_do_alloc = in_valid && in_ready;

    reg  [_WAY_BITS-1 : 0] snoop_way_q;
    reg                    snoop_read_q;
    reg  [2 : 0]           snoop_rd_word_q;

    wire [_TRANSFER_BITS-1 : 0] deq_word_idx = mshr_deq_addr[_OFFSET_BITS-1 -: _TRANSFER_BITS];
    wire [_TRANSFER_BITS-1 : 0] s1_word_idx  = s1_lookup_addr[_OFFSET_BITS-1 -: _TRANSFER_BITS];

    reg s1_lookup_valid_q;
    always @(posedge clk_h or negedge rst_n) begin
        if (!rst_n) s1_lookup_valid_q <= 1'b0;
        else        s1_lookup_valid_q <= s0_lookup_valid;
    end

    wire cpu_write_hit     = fsm_rw && fsm_hit && fsm_accessed && out_ready;
    wire s0_data_read      = s0_lookup_valid && s0_lookup_read_data;
    wire stb_push          = s1_fast_wr_commit && (|s1_fast_wmask);
    wire refill_buf_s1_hit = s1_lookup_valid_q && refill_drain_busy_q &&
                             (s1_lookup_addr[ADDR_SIZE-1 : _OFFSET_BITS] == refill_buf_line_q);

    // ========================================================================
    // BUG B FIX + BRAM EN GATING:
    //   Only assert slow-path d_array read on the 1 cycle launching into
    //   STATE_COMPARE for a read (fsm_rd_launch), NOT on stalled STATE_COMPARE
    //   cycles! Allows refill_bg_step to drain cleanly even when tag_evict_stalled=1
    //   and prevents idle BRAM reads during stalls.
    // ========================================================================
    wire fsm_rd_launch     = (c_fsm.cur_state == 1'b0) && fsm_valid && !fsm_rw;
    wire refill_bg_step    = refill_drain_busy_q && !snoop_read_data_en && !mshr_deq_valid &&
                             !cpu_write_hit && !tag_evict_rd_en && !fsm_rd_launch && !s0_data_read &&
                             !refill_buf_s1_hit;
    wire refill_wr_step    = return_commit || refill_bg_step;

    // ========================================================================
    // Ping-Pong 2 x (8x64-bit) Byte-Writable Distributed LUTRAM Banks
    //   - wr_bank = refill_wr_bank_q : Receives Channel D GrantData beats 0..7
    //   - rd_bank = ~refill_wr_bank_q: Serves Drain, MSHR Deq, S1 Fwd, Snoop
    //   - 0-cycle pointer swap on return_commit (0% perf loss, -1,024 FFs!)
    // ========================================================================
    wire stb_refill_wr_en = stb_push && refill_buf_s1_hit && (tag_s1_hit_way == refill_buf_way_q);
    wire rd_bank_wr_en    = snoop_read_q || mshr_store_commit || stb_refill_wr_en;

    wire [2 : 0] rd_bank_waddr =
        snoop_read_q      ? snoop_rd_word_q :
        mshr_store_commit ? deq_word_idx    :
                            s1_word_idx;

    wire [DATA_SIZE-1 : 0] rd_bank_wdata =
        snoop_read_q      ? arr_word       :
        mshr_store_commit ? mshr_deq_data  :
                            s1_fast_wdata;

    wire [(DATA_SIZE/8)-1 : 0] rd_bank_wmask =
        snoop_read_q      ? 8'hFF           :
        mshr_store_commit ? mshr_deq_byteen :
                            s1_fast_wmask;

    wire [2 : 0] rd_bank_raddr =
        refill_buf_s1_hit   ? s1_word_idx      :
        mshr_deq_valid      ? deq_word_idx     :
        refill_drain_busy_q ? refill_wr_beat_q :
                              c_beat_idx;

    wire [2 : 0]               b0_waddr = (!refill_wr_bank_q) ? refill_beat_wr_idx  : rd_bank_waddr;
    wire [DATA_SIZE-1 : 0]     b0_wdata = (!refill_wr_bank_q) ? refill_beat_wr_data : rd_bank_wdata;
    wire [(DATA_SIZE/8)-1 : 0] b0_wmask = (!refill_wr_bank_q) ? {8{refill_beat_wr_en}}
                                                               : (rd_bank_wr_en ? rd_bank_wmask : 8'h00);
    wire [2 : 0]               b0_raddr = (!refill_wr_bank_q) ? 3'd0 : rd_bank_raddr;

    wire [2 : 0]               b1_waddr = ( refill_wr_bank_q) ? refill_beat_wr_idx  : rd_bank_waddr;
    wire [DATA_SIZE-1 : 0]     b1_wdata = ( refill_wr_bank_q) ? refill_beat_wr_data : rd_bank_wdata;
    wire [(DATA_SIZE/8)-1 : 0] b1_wmask = ( refill_wr_bank_q) ? {8{refill_beat_wr_en}}
                                                               : (rd_bank_wr_en ? rd_bank_wmask : 8'h00);
    wire [2 : 0]               b1_raddr = ( refill_wr_bank_q) ? 3'd0 : rd_bank_raddr;

    wire [DATA_SIZE-1 : 0] b0_rdata;
    wire [DATA_SIZE-1 : 0] b1_rdata;

    genvar pb;
    generate
        for (pb = 0; pb < (DATA_SIZE/8); pb = pb + 1) begin : g_pingpong_bytes
            (* ram_style = "distributed" *) reg [7:0] bank0_mem [0 : _NUM_TRANSFER-1];
            (* ram_style = "distributed" *) reg [7:0] bank1_mem [0 : _NUM_TRANSFER-1];

            integer pi;
            initial begin
                for (pi = 0; pi < _NUM_TRANSFER; pi = pi + 1) begin
                    bank0_mem[pi] = 8'h00;
                    bank1_mem[pi] = 8'h00;
                end
            end

            always @(posedge clk_h) begin
                if (b0_wmask[pb]) begin
                    bank0_mem[b0_waddr] <= b0_wdata[pb*8 +: 8];
                end
                if (b1_wmask[pb]) begin
                    bank1_mem[b1_waddr] <= b1_wdata[pb*8 +: 8];
                end
            end

            assign b0_rdata[pb*8 +: 8] = bank0_mem[b0_raddr];
            assign b1_rdata[pb*8 +: 8] = bank1_mem[b1_raddr];
        end
    endgenerate

    wire [DATA_SIZE-1 : 0] wr_bank_word0 = (!refill_wr_bank_q) ? b0_rdata : b1_rdata;
    wire [DATA_SIZE-1 : 0] rd_bank_rdata = (!refill_wr_bank_q) ? b1_rdata : b0_rdata;

    assign snoop_data_word = rd_bank_rdata;

    // Refill drain & bank swap control FFs
    always @(posedge clk_h or negedge rst_n) begin
        if (!rst_n) begin
            active_deq_head_id_q <= {MSHR_ADDR_W{1'b0}};
            refill_wr_bank_q     <= 1'b0;
            refill_wr_beat_q     <= 3'd0;
            refill_drain_busy_q  <= 1'b0;
        end else begin
            if (return_commit) begin
                active_deq_head_id_q <= refill_commit_id;
                refill_wr_bank_q     <= ~refill_wr_bank_q;
                refill_drain_busy_q  <= 1'b1;
                refill_wr_beat_q     <= 3'd1;
            end else if (refill_bg_step) begin
                if (refill_wr_beat_q == 3'd7) begin
                    refill_drain_busy_q <= 1'b0;
                    refill_wr_beat_q    <= 3'd0;
                end else begin
                    refill_wr_beat_q    <= refill_wr_beat_q + 3'd1;
                end
            end
        end
    end

    always @(posedge clk_h) begin
        if (return_commit) begin
            refill_buf_line_q <= mshr_fill_addr[ADDR_SIZE-1 : _OFFSET_BITS];
            refill_buf_way_q  <= mshr_fill_way;
        end
    end

    // ========================================================================
    // 4. Slow-Path FSM & 8-Entry MSHR Instantiation
    // ========================================================================
    fsm_nb #(
        .ADDR_SIZE              (ADDR_SIZE),
        .DATA_SIZE              (DATA_SIZE),
        .SOURCE_WIDTH           (SOURCE_WIDTH),
        .DATA_ELEMENTS          (DATA_ELEMENTS),
        .TOTAL_SIZE             (TOTAL_SIZE),
        .LATENCY                (LATENCY),
        .NUM_WAYS               (NUM_WAYS),
        .MSHR_SIZE              (MSHR_SIZE),
        .SET_REPLACEMENT_POLICY (SET_REPLACEMENT_POLICY)
    ) c_fsm (
        .clk                    (clk_h),
        .rst_n                  (rst_n),
        .in_rw                  (in_write),
        .in_addr                (in_addr),
        .in_data                (in_data),
        .in_source              (in_source),
        .in_opcode              (in_opcode),
        .in_mshr_id             (mshr_alloc_id),
        .in_valid               (in_valid && mshr_alloc_ready && stb_empty && !refill_drain_busy_q && !way_ctrl_stall),
        .in_ready               (fsm_in_ready),
        .out_addr               (fsm_out_addr),
        .out_data               (fsm_out_data),
        .out_source             (fsm_out_source),
        .out_opcode             (fsm_out_opcode),
        .out_valid              (fsm_out_valid),
        .out_ready              (fsm_out_ready),
        .fw_rw                  (fsm_rw),
        .fw_addr                (fsm_addr),
        .fw_data                (fsm_data),
        .fw_valid               (fsm_valid),
        .fw_ready               (tag_ready),
        .ib_addr                (return_addr),
        .ib_data                ({_NUM_TRANSFER{arr_word}}),
        .ib_valid               (fsm_hit),
        .ib_ready               (),
        .fsm_accessed           (fsm_accessed),
        .fsm_hit                (fsm_hit),
        .fsm_miss_ready         (fsm_miss_ready),
        .mshr_fin_valid         (mshr_fin_valid),
        .mshr_fin_is_hit        (mshr_fin_is_hit),
        .mshr_fin_id            (mshr_fin_id),
        .miss_trigger           (miss_trigger)
    );

    tl_mshr #(
        .MSHR_SIZE              (MSHR_SIZE),
        .ADDR_SIZE              (ADDR_SIZE),
        .DATA_SIZE              (DATA_SIZE),
        .SOURCE_WIDTH           (SOURCE_WIDTH),
        .LINE_OFFSET_BITS       (_OFFSET_BITS),
        .NUM_WAYS               (NUM_WAYS)
    ) mshr_inst (
        .clk                    (clk_h),
        .rst_n                  (rst_n),
        .alloc_valid            (mshr_do_alloc),
        .alloc_rw               (in_write),
        .alloc_addr             (in_addr),
        .alloc_source           (in_source),
        .alloc_opcode           (in_opcode),
        .alloc_byteen           (in_byteen),
        .alloc_data             (in_data),
        .alloc_ready            (mshr_alloc_ready),
        .alloc_id               (mshr_alloc_id),
        .alloc_match            (),
        .alloc_match_id         (),
        .lookup_addr            (fsm_addr),
        .lookup_match           (mshr_lookup_match),
        .lookup_match_id        (mshr_lookup_match_id),
        .pend_check_set         (pend_check_set),
        .pend_ways_mask         (cur_pending_ways),
        .all_pend_ways_mask     (all_pending_ways),
        .fin_valid              (mshr_fin_valid),
        .fin_id                 (mshr_fin_id),
        .fin_is_hit             (mshr_fin_is_hit),
        .fin_is_coalesced       (!mshr_fin_is_hit && mshr_lookup_match),
        .fin_prev_id            (mshr_lookup_match_id),
        .fin_way                (tag_alloc_way),
        .issue_valid            (mshr_issue_valid),
        .issue_ready            (mshr_issue_ready),
        .issue_id               (mshr_issue_id),
        .issue_addr             (mshr_issue_addr),
        .issue_way              (mshr_issue_way),
        .fill_valid             (return_commit),
        .fill_id                (refill_commit_id),
        .fill_addr              (mshr_fill_addr),
        .fill_way               (mshr_fill_way),
        .deq_valid              (mshr_deq_valid),
        .deq_rw                 (mshr_deq_rw),
        .deq_ready              (mshr_deq_ready),
        .deq_source             (mshr_deq_source),
        .deq_opcode             (mshr_deq_opcode),
        .deq_addr               (mshr_deq_addr),
        .deq_byteen             (mshr_deq_byteen),
        .deq_data               (mshr_deq_data),
        .deq_way                (mshr_deq_way),
        .deq_id                 (mshr_deq_id),
        .deq_has_next           (mshr_deq_has_next),
        .empty                  (mshr_empty),
        .full                   ()
    );

    // ========================================================================
    // 5. Out-of-Order Response Arbiter (Slow-Path Hits > MSHR Refill Replays)
    // ========================================================================
    wire hit_out_valid    = fsm_out_valid;
    wire refill_out_valid = mshr_deq_valid;

    assign out_valid      = hit_out_valid ? 1'b1 : refill_out_valid;
    assign out_addr       = hit_out_valid ? fsm_out_addr   : mshr_deq_addr;
    assign out_data       = hit_out_valid ? fsm_out_data   : rd_bank_rdata;
    assign out_source     = hit_out_valid ? fsm_out_source : mshr_deq_source;
    assign out_opcode     = hit_out_valid ? fsm_out_opcode : mshr_deq_opcode;

    assign fsm_out_ready  = hit_out_valid ? out_ready : 1'b0;
    assign mshr_deq_ready = (!hit_out_valid && refill_out_valid) ? out_ready : 1'b0;

    assign in_ready       = fsm_in_ready && mshr_alloc_ready && stb_empty && !refill_drain_busy_q && !way_ctrl_stall;

    // ========================================================================
    // 5b. Dynamic Way-Shutdown Controller (v6a_ws / v6a_atd_dirty)
    //     Combines global MSHR pending ways, active refill/deq ways, and STB ways
    // ========================================================================
    reg [NUM_WAYS-1 : 0] stb_ways_mask;
    integer sw_i;
    always @(*) begin
        stb_ways_mask = {NUM_WAYS{1'b0}};
        for (sw_i = 0; sw_i < STB_DEPTH; sw_i = sw_i + 1) begin
            if (stb_valid[sw_i]) begin
                stb_ways_mask[stb_way[sw_i]] = 1'b1;
            end
        end
    end

    wire [NUM_WAYS-1 : 0] refill_busy_way_mask =
        (return_valid        ? ({{(NUM_WAYS-1){1'b0}}, 1'b1} << mshr_fill_way)    : {NUM_WAYS{1'b0}}) |
        (refill_drain_busy_q ? ({{(NUM_WAYS-1){1'b0}}, 1'b1} << refill_buf_way_q) : {NUM_WAYS{1'b0}}) |
        (mshr_deq_valid      ? ({{(NUM_WAYS-1){1'b0}}, 1'b1} << mshr_deq_way)     : {NUM_WAYS{1'b0}});

    wire [NUM_WAYS-1 : 0] way_busy_mask    = all_pending_ways | refill_busy_way_mask | stb_ways_mask;
    wire                  shut_safe_window = !s0_lookup_valid && !s1_lookup_valid_q && !s1_fast_commit &&
                                             !slow_fsm_busy && !snoop_req_hold;

    way_shutdown_ctrl #(
        .NUM_WAYS     (NUM_WAYS),
        .NUM_SETS     (_NUM_LINES),
        .SET_BITS     (_LINE_BITS),
        .TAG_BITS     (_TAG_BITS),
        .ATD_SETS     (_NUM_LINES / 4),
        .ATD_IDX_BITS (_LINE_BITS - 2)
    ) u_way_sd (
        .clk              (clk_h),
        .rst_n            (rst_n),
        .access_valid     (s0_lookup_valid),
        .req_set          (s0_lookup_addr[_LINE_BITS+_OFFSET_BITS-1 : _OFFSET_BITS]),
        .req_tag          (s0_lookup_addr[ADDR_SIZE-1 : _LINE_BITS+_OFFSET_BITS]),
        .way_has_dirty    (way_has_dirty),
        .pend_ways_mask   (way_busy_mask),
        .shut_safe_window (shut_safe_window),
        .active_way_mask  (active_way_mask),
        .way_sleep        (way_sleep),
        .way_inv_pulse    (way_inv_pulse),
        .way_waking       (way_waking),
        .way_shut_stall   (way_shut_stall),
        .way_snoop_hold   (way_snoop_hold)
    );

    // ========================================================================
    // 6. Tag Array Instantiation (LUTRAM Tags + LUTRAM Metadata/Evict Buffer)
    // ========================================================================
    custom_tag_array #(
        .TOTAL_SIZE             (TOTAL_SIZE),
        .ADDR_SIZE              (ADDR_SIZE),
        .DATA_SIZE              (DATA_SIZE),
        .DATA_ELEMENTS          (DATA_ELEMENTS),
        .LATENCY                (LATENCY),
        .NUM_WAYS               (NUM_WAYS),
        .SET_REPLACEMENT_POLICY (SET_REPLACEMENT_POLICY)
    ) tag_array (
        .clk                    (clk_h),
        .rst_n                  (rst_n),
        .write_through          (write_through),
        .pipeline_hold          (pipeline_hold || refill_drain_busy_q),
        .snoop_req_hold         (snoop_req_hold),
        .mshr_coalesce_hit      (mshr_lookup_match),
        .cur_pending_ways       (cur_pending_ways),
        .pend_check_set_out     (pend_check_set),
        .active_way_mask        (active_way_mask),
        .way_inv_pulse          (way_inv_pulse),
        .way_has_dirty          (way_has_dirty),
        .s0_read_en             (s0_lookup_valid),
        .s0_addr                (s0_lookup_addr),
        .s1_addr                (s1_lookup_addr),
        .s1_hit_commit          (s1_fast_commit),
        .s1_hit_write           (s1_fast_write && (|s1_fast_wmask)),
        .s1_hit                 (tag_s1_hit),
        .s1_hit_way             (tag_s1_hit_way),
        .spec_rd_valid_ways     (spec_rd_valid_ways),
        .fsm_addr               (fsm_addr),
        .fsm_write              (fsm_rw),
        .fsm_valid              (fsm_valid),
        .fsm_ready              (tag_ready),
        .fsm_hit                (fsm_hit),
        .fsm_accessed           (fsm_accessed),
        .fsm_miss_ready         (fsm_miss_ready),
        .alloc_way              (tag_alloc_way),
`ifdef MULTIWAY
        .fsm_way                (fsm_way),
`endif
        .write_valid            (evict_valid),
        .write_addr             (evict_addr),
        .evict_rd_beat          (c_beat_idx),
        .write_data_word        (evict_data_word),
        .write_ready            (evict_ready),
        .evict_burst_active     (evict_burst_active),
        .fetch_done             (return_commit),
        .refill_addr            (mshr_fill_addr),
        .refill_way             (mshr_fill_way),
        .mshr_wr_valid          (mshr_store_commit),
        .mshr_wr_addr           (mshr_deq_addr),
        .mshr_wr_way            (mshr_deq_way),
        .snoop_lookup_en        (snoop_lookup_en),
        .snoop_addr             (snoop_addr),
        .snoop_update_en        (snoop_update_en),
        .snoop_invalidate       (snoop_invalidate),
        .snoop_clear_dirty      (snoop_clear_dirty),
        .snoop_hit              (snoop_hit),
        .snoop_dirty            (snoop_dirty),
        .snoop_way              (snoop_way),
        .arr_valid              (tag_arr_valid),
        .arr_write              (tag_arr_write),
        .arr_addr               (tag_arr_addr),
        .arr_in_word            (arr_word)
    );

    reg [(DATA_SIZE/8)-1 : 0] byteen_keep;
    always @(posedge clk_h) begin
        if (in_valid && in_ready) begin
            byteen_keep <= in_byteen;
        end
    end

    always @(posedge clk_h or negedge rst_n) begin
        if (!rst_n) begin
            snoop_read_q <= 1'b0;
        end else begin
            snoop_read_q <= snoop_read_data_en;
        end
    end

    always @(posedge clk_h) begin
        if (snoop_update_en) begin
            snoop_way_q <= snoop_way;
        end
        if (snoop_read_data_en) begin
            snoop_rd_word_q <= snoop_addr[_OFFSET_BITS-1 -: _TRANSFER_BITS];
        end
    end

    // ========================================================================
    // 7. 4-Entry Circular Ring Store Buffer (STB) Drain & Age-Ordered Forwarding
    // ========================================================================
    wire stb_drain_fire = !stb_empty && !s0_data_read && !snoop_read_data_en &&
                          !refill_wr_step && !refill_drain_busy_q && !mshr_store_commit &&
                          !cpu_write_hit && !fsm_rd_launch && !tag_evict_rd_en;

    always @(posedge clk_h or negedge rst_n) begin
        if (!rst_n) begin
            stb_count  <= 3'd0;
            stb_valid  <= {STB_DEPTH{1'b0}};
            stb_rd_ptr <= 2'd0;
            stb_wr_ptr <= 2'd0;
        end else begin
            if (stb_push) begin
                stb_valid[stb_wr_ptr] <= 1'b1;
                stb_wr_ptr            <= stb_wr_ptr + 2'd1;
            end
            if (stb_drain_fire) begin
                if (!(stb_push && (stb_wr_ptr == stb_rd_ptr))) begin
                    stb_valid[stb_rd_ptr] <= 1'b0;
                end
                stb_rd_ptr <= stb_rd_ptr + 2'd1;
            end
            case ({stb_push, stb_drain_fire})
                2'b10:   stb_count <= stb_count + 3'd1;
                2'b01:   stb_count <= stb_count - 3'd1;
                default: ;
            endcase
        end
    end

    // Circular ring payload writes: pure FF Clock Enable, zero 4:1 shift-register muxes!
    always @(posedge clk_h) begin
        if (stb_push) begin
            stb_waddr[stb_wr_ptr] <= s1_lookup_addr[ADDR_SIZE-1 : 3];
            stb_way[stb_wr_ptr]   <= tag_s1_hit_way;
            stb_wdata[stb_wr_ptr] <= s1_fast_wdata;
            stb_wmask[stb_wr_ptr] <= s1_fast_wmask;
        end
    end

    wire [1 : 0] stb_age0 = stb_rd_ptr;
    wire [1 : 0] stb_age1 = stb_rd_ptr + 2'd1;
    wire [1 : 0] stb_age2 = stb_rd_ptr + 2'd2;
    wire [1 : 0] stb_age3 = stb_rd_ptr + 2'd3;

    wire [STB_DEPTH-1 : 0] stb_word_match;
    genvar sm_i;
    generate
        for (sm_i = 0; sm_i < STB_DEPTH; sm_i = sm_i + 1) begin : g_stb_match
            assign stb_word_match[sm_i] = stb_valid[sm_i] &&
                                          (stb_waddr[sm_i] == s1_lookup_addr[ADDR_SIZE-1 : 3]);
        end
    endgenerate

    wire [DATA_SIZE-1 : 0] s1_base_rdata = refill_buf_s1_hit ? rd_bank_rdata : arr_word;
    reg  [DATA_SIZE-1 : 0] s1_fast_rdata_comb;
    integer fwd_b;

    always @(*) begin
        for (fwd_b = 0; fwd_b < (DATA_SIZE/8); fwd_b = fwd_b + 1) begin
            if (stb_word_match[stb_age3] && stb_wmask[stb_age3][fwd_b]) begin
                s1_fast_rdata_comb[fwd_b*8 +: 8] = stb_wdata[stb_age3][fwd_b*8 +: 8];
            end else if (stb_word_match[stb_age2] && stb_wmask[stb_age2][fwd_b]) begin
                s1_fast_rdata_comb[fwd_b*8 +: 8] = stb_wdata[stb_age2][fwd_b*8 +: 8];
            end else if (stb_word_match[stb_age1] && stb_wmask[stb_age1][fwd_b]) begin
                s1_fast_rdata_comb[fwd_b*8 +: 8] = stb_wdata[stb_age1][fwd_b*8 +: 8];
            end else if (stb_word_match[stb_age0] && stb_wmask[stb_age0][fwd_b]) begin
                s1_fast_rdata_comb[fwd_b*8 +: 8] = stb_wdata[stb_age0][fwd_b*8 +: 8];
            end else begin
                s1_fast_rdata_comb[fwd_b*8 +: 8] = s1_base_rdata[fwd_b*8 +: 8];
            end
        end
    end

    assign s1_fast_rdata = s1_fast_rdata_comb;

    // ========================================================================
    // 8. Data Array Arbitration & Per-Way BRAM EN Gating (8 x RAMB36)
    // ========================================================================
    wire [ADDR_SIZE-7 : 0] refill_active_line = return_commit ? mshr_fill_addr[ADDR_SIZE-1 : _OFFSET_BITS] : refill_buf_line_q;
    wire [2 : 0]           refill_active_beat = return_commit ? 3'd0 : refill_wr_beat_q;
    wire [ADDR_SIZE-1 : 0] refill_beat_addr   = {refill_active_line, refill_active_beat, {(_OFFSET_BITS-_TRANSFER_BITS){1'b0}}};

    wire d_arr_single_way = snoop_read_data_en || refill_wr_step || mshr_store_commit ||
                            cpu_write_hit || tag_evict_rd_en || stb_drain_fire;
    wire d_arr_spec_read  = !d_arr_single_way && (fsm_rd_launch || s0_data_read);
    wire d_arr_valid      = d_arr_single_way || d_arr_spec_read;

    wire [ADDR_SIZE-1 : 0] d_arr_addr =
        snoop_read_data_en               ? snoop_addr          :
        refill_wr_step                   ? refill_beat_addr    :
        mshr_store_commit                ? mshr_deq_addr       :
        tag_evict_rd_en                  ? tag_arr_addr        :
        (cpu_write_hit || fsm_rd_launch) ? fsm_addr            :
        s0_data_read                     ? s0_lookup_addr      :
                                           {stb_waddr[stb_rd_ptr], 3'b000};

    wire [_WAY_BITS-1 : 0] d_arr_way =
        snoop_read_data_en               ? (snoop_update_en ? snoop_way : snoop_way_q) :
        refill_wr_step                   ? (return_commit ? mshr_fill_way : refill_buf_way_q) :
        mshr_store_commit                ? mshr_deq_way        :
        (tag_evict_rd_en || cpu_write_hit) ? fsm_way           :
                                           stb_way[stb_rd_ptr];

    wire [NUM_WAYS-1 : 0] d_arr_way_en =
        d_arr_single_way ? ({{(NUM_WAYS-1){1'b0}}, 1'b1} << d_arr_way) :
        d_arr_spec_read  ? spec_rd_valid_ways :
                           {NUM_WAYS{1'b0}};

    wire [_WAY_BITS-1 : 0] d_arr_read_way =
        snoop_read_q  ? snoop_way_q    :
        slow_fsm_busy ? fsm_way        :
                        tag_s1_hit_way;

    wire d_arr_write     = mshr_store_commit || cpu_write_hit || stb_drain_fire;
    wire d_arr_write_all = refill_wr_step;

    wire [(DATA_SIZE/8)-1 : 0] d_arr_byteen =
        mshr_store_commit ? mshr_deq_byteen :
        cpu_write_hit     ? byteen_keep     :
                            stb_wmask[stb_rd_ptr];

    wire [DATA_SIZE-1 : 0] d_arr_wdata =
        return_commit     ? wr_bank_word0 :
        refill_bg_step    ? rd_bank_rdata :
        mshr_store_commit ? mshr_deq_data :
        cpu_write_hit     ? fsm_data      :
                            stb_wdata[stb_rd_ptr];

    data_array #(
        .TOTAL_SIZE             (TOTAL_SIZE),
        .ADDR_SIZE              (ADDR_SIZE),
        .DATA_SIZE              (DATA_SIZE),
        .DATA_ELEMENTS          (DATA_ELEMENTS),
        .LATENCY                (LATENCY),
        .NUM_WAYS               (NUM_WAYS),
        .SET_REPLACEMENT_POLICY (SET_REPLACEMENT_POLICY)
    ) d_array (
        .clk                    (clk_h),
        .rst_n                  (rst_n),
        .busy                   (),
        .valid                  (d_arr_valid),
        .way_en                 (d_arr_way_en),
        .way_sleep              (way_sleep),
        .addr                   (d_arr_addr),
        .write                  (d_arr_write),
        .in_byteen              (d_arr_byteen),
`ifdef MULTIWAY
        .way                    (d_arr_way),
        .read_way               (d_arr_read_way),
`endif
        .in_word_data           (d_arr_wdata),
        .write_all              (d_arr_write_all),
        .out_word_data          (arr_word)
    );

    assign perf_miss = miss_trigger && !mshr_lookup_match;

endmodule: cache_controller_nb
