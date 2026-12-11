// ============================================================================
// File: way_shutdown_ctrl.sv
// Module: way_shutdown_ctrl
// Description: Dynamic Way-Shutdown Controller (v6a_ws / v6a_atd_dirty)
// Architecture:
//   - Sampled-Set Auxiliary Tag Directory (ATD): 16 sets x 8-way LRU stack
//     (samples 1/4 sets where req_set[1:0] == 2'b00, atd_idx = req_set[5:2])
//   - 8 x (16 x 20-bit) Distributed LUTRAM banks (no async reset -> RAM32X1S)
//   - 100% Fixed-Point Epoch Evaluator (Epoch = 256 L1D accesses):
//       * Streaming detect: total_hits == 0 OR (sampled >= 8 && 20*hits < sampled)
//         -> target_ways = 4
//       * Marginal utility (98.44% retention = total - (total >> 6)):
//         find smallest even k in {2, 4, 6, 8} covering target_hits
//   - Dirty-Flush Guard + Global Pending-Way Guard (0 Dirty Flushes!)
//   - Registered Shutdown (1-cycle valid invalidation before SLEEP rises) and
//     2-cycle RAMB36E2 Wakeup (sleep=0, ena=0 for 2 full clock edges)
// ============================================================================

`timescale 1ns / 100ps

module way_shutdown_ctrl #(
    parameter NUM_WAYS     = 8,
    parameter NUM_SETS     = 64,
    parameter SET_BITS     = 6,
    parameter TAG_BITS     = 20,
    parameter ATD_SETS     = 16,
    parameter ATD_IDX_BITS = 4
) (
    input  wire                    clk,
    input  wire                    rst_n,

    // L1D CPU Access Stream (1 pulse per accepted cached L1D request)
    input  wire                    access_valid,
    input  wire [SET_BITS-1 : 0]   req_set,
    input  wire [TAG_BITS-1 : 0]   req_tag,

    // Safety Guards from Tag Array, MSHR, STB, Refill & Pipeline
    input  wire [NUM_WAYS-1 : 0]   way_has_dirty,     // Per-way dirty_cnt != 0
    input  wire [NUM_WAYS-1 : 0]   pend_ways_mask,    // Global busy/pending ways across all 64 sets
    input  wire                    shut_safe_window,  // 1 when S0/S1/slow-FSM/snoop are quiescent

    // Control Outputs to Tag Array, Data Array (RAMB36E2 SLEEP) & Controller
    output wire [NUM_WAYS-1 : 0]   active_way_mask,   // Ways eligible for lookup/alloc/victim
    output wire [NUM_WAYS-1 : 0]   way_sleep,         // Drives RAMB36E2 SLEEP pins
    output wire [NUM_WAYS-1 : 0]   way_inv_pulse,     // 1-cycle column invalidate before sleep
    output wire                    way_waking,        // High during 2-cycle BRAM wakeup (stalls CPU)
    output wire                    way_shut_stall,    // High during 1-2 cycle quiescent shutdown prep
    output wire                    way_snoop_hold     // 1-cycle hold on snoop during way_inv_pulse
);

    // ========================================================================
    // 1. 1-Cycle Input Pipeline Register (Isolates ATD from S0 Critical Path)
    // ========================================================================
    reg                    atd_vld_q;
    reg [SET_BITS-1 : 0]   atd_set_q;
    reg [TAG_BITS-1 : 0]   atd_tag_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            atd_vld_q <= 1'b0;
        end else begin
            atd_vld_q <= access_valid;
        end
    end

    always @(posedge clk) begin
        if (access_valid) begin
            atd_set_q <= req_set;
            atd_tag_q <= req_tag;
        end
    end

    wire                    atd_is_sampled = atd_vld_q && (atd_set_q[1:0] == 2'b00);
    wire [ATD_IDX_BITS-1:0] atd_idx        = atd_set_q[SET_BITS-1 : 2];

    // ========================================================================
    // 2. Sampled-Set ATD Storage (8 x 16x20b Distributed LUTRAM + 128 Valid FFs)
    // ========================================================================
    reg [NUM_WAYS-1 : 0]   atd_valid [0 : ATD_SETS-1];
    wire [NUM_WAYS-1 : 0]  atd_vld_row = atd_valid[atd_idx];

    wire [TAG_BITS-1 : 0]  atd_rd_tag [0 : NUM_WAYS-1];
    wire [TAG_BITS-1 : 0]  atd_wr_tag [0 : NUM_WAYS-1];
    wire [NUM_WAYS-1 : 0]  atd_wr_en;
    wire [NUM_WAYS-1 : 0]  atd_match;

    wire                   atd_hit;
    wire [2 : 0]           atd_hit_depth;

    genvar d;
    generate
        for (d = 0; d < NUM_WAYS; d = d + 1) begin : g_atd_banks
            (* ram_style = "distributed" *) reg [TAG_BITS-1 : 0] atd_tag_bank [0 : ATD_SETS-1];

            integer bi;
            initial begin
                for (bi = 0; bi < ATD_SETS; bi = bi + 1) begin
                    atd_tag_bank[bi] = {TAG_BITS{1'b0}};
                end
            end

            assign atd_rd_tag[d] = atd_tag_bank[atd_idx];
            assign atd_match[d]  = atd_vld_row[d] && (atd_rd_tag[d] == atd_tag_q);

            if (d == 0) begin : g_mru_slot
                assign atd_wr_tag[0] = atd_tag_q;
                assign atd_wr_en[0]  = atd_is_sampled && !(atd_hit && (atd_hit_depth == 3'd0));
            end else begin : g_shift_slot
                localparam [2:0] D_IDX = d;
                assign atd_wr_tag[d] = atd_rd_tag[d - 1];
                assign atd_wr_en[d]  = atd_is_sampled && (!atd_hit || (D_IDX <= atd_hit_depth));
            end

            always @(posedge clk) begin
                if (atd_wr_en[d]) begin
                    atd_tag_bank[atd_idx] <= atd_wr_tag[d];
                end
            end
        end
    endgenerate

    // Priority encoder: lowest depth d (MRU = 0 .. LRU = 7) has highest priority
    priority_encoder #(
        .WIDTH        (NUM_WAYS),
        .LSB_PRIORITY ("HIGH")
    ) u_atd_hit_enc (
        .input_unencoded  (atd_match),
        .output_valid     (atd_hit),
        .output_encoded   (atd_hit_depth),
        .output_unencoded ()
    );

    integer vi;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (vi = 0; vi < ATD_SETS; vi = vi + 1) begin
                atd_valid[vi] <= {NUM_WAYS{1'b0}};
            end
        end else if (atd_is_sampled && !atd_hit) begin
            // Shift in new valid bit at MRU (bit 0) on ATD miss
            atd_valid[atd_idx] <= {atd_vld_row[NUM_WAYS-2 : 0], 1'b1};
        end
    end

    // ========================================================================
    // 3. Epoch Counters (256 Accesses) & Fixed-Point Marginal Utility Evaluator
    // ========================================================================
    reg [7 : 0] epoch_access_cnt;
    reg [8 : 0] atd_sampled_cnt;
    reg [8 : 0] atd_stack_hits [0 : NUM_WAYS-1];
    reg         epoch_eval_q;

    integer hi;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            epoch_access_cnt <= 8'd0;
            atd_sampled_cnt  <= 9'd0;
            epoch_eval_q     <= 1'b0;
            for (hi = 0; hi < NUM_WAYS; hi = hi + 1) begin
                atd_stack_hits[hi] <= 9'd0;
            end
        end else begin
            // 1-cycle delayed evaluation trigger after 256th access updates counters
            epoch_eval_q <= atd_vld_q && (epoch_access_cnt == 8'd255);

            if (atd_vld_q) begin
                epoch_access_cnt <= (epoch_access_cnt == 8'd255) ? 8'd0 : (epoch_access_cnt + 8'd1);
            end

            if (epoch_eval_q) begin
                // Reset epoch counters, folding in any sampled access arriving on this cycle
                atd_sampled_cnt <= atd_is_sampled ? 9'd1 : 9'd0;
                for (hi = 0; hi < NUM_WAYS; hi = hi + 1) begin
                    if (atd_is_sampled && atd_hit && ({29'd0, atd_hit_depth} == hi)) begin
                        atd_stack_hits[hi] <= 9'd1;
                    end else begin
                        atd_stack_hits[hi] <= 9'd0;
                    end
                end
            end else if (atd_is_sampled) begin
                atd_sampled_cnt <= atd_sampled_cnt + 9'd1;
                if (atd_hit) begin
                    atd_stack_hits[atd_hit_depth] <= atd_stack_hits[atd_hit_depth] + 9'd1;
                end
            end
        end
    end

    // Purely combinational evaluation on registered epoch counters (active on epoch_eval_q)
    wire [8 : 0] cum_d0 = atd_stack_hits[0];
    wire [8 : 0] cum_d1 = cum_d0 + atd_stack_hits[1];
    wire [8 : 0] cum_d2 = cum_d1 + atd_stack_hits[2];
    wire [8 : 0] cum_d3 = cum_d2 + atd_stack_hits[3];
    wire [8 : 0] cum_d4 = cum_d3 + atd_stack_hits[4];
    wire [8 : 0] cum_d5 = cum_d4 + atd_stack_hits[5];
    wire [8 : 0] cum_d6 = cum_d5 + atd_stack_hits[6];
    wire [8 : 0] total_atd_hits = cum_d6 + atd_stack_hits[7];

    // Streaming detection: total_hits == 0 OR (sampled >= 8 && 20 * hits < sampled)
    wire [13 : 0] hits_x20     = ({5'd0, total_atd_hits} << 4) + ({5'd0, total_atd_hits} << 2);
    wire          is_streaming = (total_atd_hits == 9'd0) ||
                                 ((atd_sampled_cnt >= 9'd8) && (hits_x20 < {5'd0, atd_sampled_cnt}));

    // Marginal utility threshold: 98.44% = total - (total >> 6), rounded up to even ways {2,4,6,8}
    wire [8 : 0] target_hits = total_atd_hits - {6'd0, total_atd_hits[8:6]};

    reg [NUM_WAYS-1 : 0] eval_target_mask;
    always @(*) begin
        if (is_streaming) begin
            eval_target_mask = 8'h0F; // 4 ways for streaming workloads (e.g. vvadd_large)
        end else if (cum_d1 >= target_hits) begin
            eval_target_mask = 8'h03; // 2 ways
        end else if (cum_d3 >= target_hits) begin
            eval_target_mask = 8'h0F; // 4 ways
        end else if (cum_d5 >= target_hits) begin
            eval_target_mask = 8'h3F; // 6 ways
        end else begin
            eval_target_mask = 8'hFF; // 8 ways
        end
    end

    // ========================================================================
    // 4. Registered Shutdown / Wakeup FSM (Dirty Guard + Global Pending Guard)
    // ========================================================================
    reg [NUM_WAYS-1 : 0] target_mask_q;
    reg [NUM_WAYS-1 : 0] active_way_mask_q;
    reg [NUM_WAYS-1 : 0] way_sleep_q;
    reg [NUM_WAYS-1 : 0] shut_sleep_pend_q; // 1-cycle way_inv_pulse before raising way_sleep
    reg [NUM_WAYS-1 : 0] waking_ways_q;
    reg [1 : 0]          wakeup_cnt_q;      // 2 -> 1 -> 0 (2 full clock edges with sleep=0, ena=0)
    reg                  shut_arm_q;        // Armed once per epoch when target < active

    wire [NUM_WAYS-1 : 0] eval_wake_cand = eval_target_mask & way_sleep_q;
    wire [NUM_WAYS-1 : 0] eval_shut_want = (~eval_target_mask) & active_way_mask_q;

    // Clean ways outside target_mask still active (dirty ways are deferred to next epoch)
    wire [NUM_WAYS-1 : 0] clean_shut_want = (~target_mask_q) & active_way_mask_q & ~way_has_dirty;
    // Eligible ways ready to shut down right now (clean AND not pending/busy)
    wire [NUM_WAYS-1 : 0] shut_cand       = clean_shut_want & ~pend_ways_mask;
    wire [NUM_WAYS-1 : 0] shut_pend_wait  = clean_shut_want &  pend_ways_mask;
    wire                  shut_try_ready  = shut_arm_q && (wakeup_cnt_q == 2'd0) &&
                                            (shut_sleep_pend_q == {NUM_WAYS{1'b0}});
    wire                  shut_has_cand   = shut_try_ready && (|shut_cand);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            target_mask_q     <= {NUM_WAYS{1'b1}}; // Default: all 8 ways active
            active_way_mask_q <= {NUM_WAYS{1'b1}};
            way_sleep_q       <= {NUM_WAYS{1'b0}};
            shut_sleep_pend_q <= {NUM_WAYS{1'b0}};
            waking_ways_q     <= {NUM_WAYS{1'b0}};
            wakeup_cnt_q      <= 2'd0;
            shut_arm_q        <= 1'b0;
        end else begin
            // Step A: Complete 1-cycle invalidation -> assert RAMB36E2 SLEEP
            if (|shut_sleep_pend_q) begin
                way_sleep_q       <= way_sleep_q | shut_sleep_pend_q;
                shut_sleep_pend_q <= {NUM_WAYS{1'b0}};
            end

            // Step B: Count down 2-cycle RAMB36E2 wakeup timer unconditionally
            if (wakeup_cnt_q != 2'd0) begin
                if (wakeup_cnt_q == 2'd1) begin
                    active_way_mask_q <= active_way_mask_q | waking_ways_q;
                    waking_ways_q     <= {NUM_WAYS{1'b0}};
                    wakeup_cnt_q      <= 2'd0;
                end else begin
                    wakeup_cnt_q      <= wakeup_cnt_q - 2'd1;
                end
            end

            // Step C: Epoch decision (at most once every 256 accesses)
            if (epoch_eval_q) begin
                target_mask_q <= eval_target_mask;

                // Wake up any sleeping ways included in the new target_mask
                if (|eval_wake_cand) begin
                    way_sleep_q   <= way_sleep_q & ~eval_wake_cand;
                    waking_ways_q <= eval_wake_cand;
                    wakeup_cnt_q  <= 2'd2;
                end

                // Arm single shutdown check for this epoch if target < currently active ways
                shut_arm_q <= (|eval_shut_want);
            end else if (shut_try_ready) begin
                if (!(|clean_shut_want)) begin
                    // All remaining candidate ways are dirty -> defer to next epoch (0 flushes!)
                    shut_arm_q <= 1'b0;
                end else if ((|shut_cand) && shut_safe_window) begin
                    // Quiescent window reached: deactivate clean idle ways now; stay armed ONLY
                    // if another clean way is waiting on a transient in-flight MSHR/refill
                    active_way_mask_q <= active_way_mask_q & ~shut_cand;
                    shut_sleep_pend_q <= shut_cand;
                    shut_arm_q        <= (|shut_pend_wait);
                end
            end
        end
    end

    assign active_way_mask = active_way_mask_q;
    assign way_sleep       = way_sleep_q;
    assign way_inv_pulse   = shut_sleep_pend_q;
    assign way_waking      = (wakeup_cnt_q != 2'd0);
    assign way_shut_stall  = shut_has_cand || (|shut_sleep_pend_q);
    assign way_snoop_hold  = (|shut_sleep_pend_q);

endmodule: way_shutdown_ctrl
