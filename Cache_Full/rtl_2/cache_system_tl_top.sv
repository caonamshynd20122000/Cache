// ============================================================================
// File: cache_system_tl_top.sv
// Module: cache_system_tl_top
// Description: Full 5-Channel Coherent TileLink-C Non-Blocking Cache Subsystem (v6a)
// Architecture:
//   - 8-Slot Multi-Source TileLink-C Refill Engine (A/D/E)
//   - Bug D Fixed: Independent mem_a handshake update alongside refill_req_valid
//     (prevents duplicate AcquireBlock on same source ID)
//   - Area Optimized:
//       * Zero-copy 64-bit streaming into Ping-Pong LUTRAM inside controller
//         (eliminates 512-FF r_shared_data_q and 512-bit cross-module bus)
//       * Trimmed 26-bit line addresses in r_addr_q and b_addr_q (no async reset)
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

module cache_system_tl_top
  import tl_pkg::*;
#(
  parameter TOTAL_SIZE    = `CFG_TOTAL_SIZE,
  parameter ADDR_SIZE     = 32,
  parameter DATA_SIZE     = 64,
  parameter SOURCE_WIDTH  = tl_pkg::CPU_TAG_WIDTH, // 7-bit CPU tag
  parameter DATA_ELEMENTS = `CFG_DATA_ELEMENTS,
  parameter LATENCY       = `CFG_LATENCY,
  parameter BOUND_SIZE    = `CFG_BOUND_SIZE,
  parameter NUM_WAYS      = `CFG_NUM_WAYS,
  parameter MSHR_SIZE     = `CFG_MSHR_SIZE,

  localparam BLOCK_SIZE   = DATA_ELEMENTS * 8,     // 512 bits
  localparam NUM_BEATS    = BLOCK_SIZE / DATA_SIZE // 8 beats
) (
  input  wire                           clk_h,
  input  wire                           clk_l,
  input  wire                           rst_n,

  // Memory-Mapped Configuration Port
  input  wire [7 : 0]                   cfg_addr,
  input  wire [31 : 0]                  cfg_data_in,
  output wire [31 : 0]                  cfg_data_out,
  input  wire                           cfg_valid,
  output wire                           cfg_ready,

  // Upstream Core Request Interface (Slow-Path Cached Misses & MSHR Replays)
  input  wire                           a_valid,
  output wire                           a_ready,
  input  wire [2 : 0]                   a_opcode,
  input  wire [2 : 0]                   a_param,
  input  wire [TL_SIZE_WIDTH-1 : 0]     a_size,
  input  wire [SOURCE_WIDTH-1 : 0]      a_source,
  input  wire [ADDR_SIZE-1 : 0]         a_address,
  input  wire [(DATA_SIZE/8)-1 : 0]     a_mask,
  input  wire [DATA_SIZE-1 : 0]         a_data,

  // Fast-Path S0 -> S1 Hit Pipeline & 4-Entry Store Buffer Interface
  output wire                           fast_can_s0,
  input  wire                           s0_lookup_valid,
  input  wire                           s0_lookup_read_data,
  input  wire [ADDR_SIZE-1 : 0]         s0_lookup_addr,
  input  wire [ADDR_SIZE-1 : 0]         s1_lookup_addr,
  output wire                           s1_fast_hit,
  output wire [DATA_SIZE-1 : 0]         s1_fast_rdata,
  input  wire                           s1_fast_commit,
  input  wire                           s1_fast_write,
  input  wire [DATA_SIZE-1 : 0]         s1_fast_wdata,
  input  wire [(DATA_SIZE/8)-1 : 0]     s1_fast_wmask,
  output wire                           stb_empty,

  // Upstream Core Response Interface (Out-of-Order Hits & MSHR Replays)
  output wire                           d_valid,
  input  wire                           d_ready,
  output wire [2 : 0]                   d_opcode,
  output wire [1 : 0]                   d_param,
  output wire [TL_SIZE_WIDTH-1 : 0]     d_size,
  output wire [SOURCE_WIDTH-1 : 0]      d_source,
  output wire [TL_SINK_WIDTH-1 : 0]     d_sink,
  output wire                           d_denied,
  output wire [DATA_SIZE-1 : 0]         d_data,
  output wire                           d_corrupt,

  // Downstream Coherent TileLink-C Master Interface (Channels A, B, C, D, E)
  output wire                           mem_a_valid,
  input  wire                           mem_a_ready,
  output wire [2 : 0]                   mem_a_opcode,
  output wire [2 : 0]                   mem_a_param,
  output wire [TL_SIZE_WIDTH-1 : 0]     mem_a_size,
  output wire [TL_SOURCE_WIDTH-1 : 0]   mem_a_source,
  output wire [ADDR_SIZE-1 : 0]         mem_a_address,
  output wire [(DATA_SIZE/8)-1 : 0]     mem_a_mask,
  output wire [DATA_SIZE-1 : 0]         mem_a_data,

  input  wire                           mem_b_valid,
  output wire                           mem_b_ready,
  input  wire [1 : 0]                   mem_b_param,
  input  wire [TL_SIZE_WIDTH-1 : 0]     mem_b_size,
  input  wire [TL_SOURCE_WIDTH-1 : 0]   mem_b_source,
  input  wire [ADDR_SIZE-1 : 0]         mem_b_address,

  output wire                           mem_c_valid,
  input  wire                           mem_c_ready,
  output wire [2 : 0]                   mem_c_opcode,
  output wire [2 : 0]                   mem_c_param,
  output wire [TL_SIZE_WIDTH-1 : 0]     mem_c_size,
  output wire [TL_SOURCE_WIDTH-1 : 0]   mem_c_source,
  output wire [ADDR_SIZE-1 : 0]         mem_c_address,
  output wire [DATA_SIZE-1 : 0]         mem_c_data,

  input  wire                           mem_d_valid,
  output wire                           mem_d_ready,
  input  wire [2 : 0]                   mem_d_opcode,
  input  wire [1 : 0]                   mem_d_param,
  input  wire [TL_SIZE_WIDTH-1 : 0]     mem_d_size,
  input  wire [TL_SOURCE_WIDTH-1 : 0]   mem_d_source,
  input  wire [TL_SINK_WIDTH-1 : 0]     mem_d_sink,
  input  wire [DATA_SIZE-1 : 0]         mem_d_data,

  output wire                           mem_e_valid,
  input  wire                           mem_e_ready,
  output wire [TL_SINK_WIDTH-1 : 0]     mem_e_sink,

  // Status & Performance Outputs
  output wire                           mshr_empty,
  output wire                           perf_miss
);

  // ==========================================================================
  // 1. Upstream Request / Response Mapping
  // ==========================================================================
  wire is_write_req = (a_opcode == TL_A_PUT_FULL_DATA) || (a_opcode == TL_A_PUT_PARTIAL_DATA);

  wire [ADDR_SIZE-1 : 0]    core_out_addr;
  wire [DATA_SIZE-1 : 0]    core_out_data;
  wire [SOURCE_WIDTH-1 : 0] core_out_source;
  wire [2 : 0]              core_out_opcode;
  wire                      core_out_valid;

  assign d_valid   = core_out_valid;
  assign d_data    = core_out_data;
  assign d_source  = core_out_source;
  assign d_param   = 2'b00;
  assign d_size    = TL_SIZE_WIDTH'(4'd3);
  assign d_sink    = {TL_SINK_WIDTH{1'b0}};
  assign d_denied  = 1'b0;
  assign d_corrupt = 1'b0;
  assign d_opcode  = (core_out_opcode == TL_A_GET) ? TL_D_ACCESS_ACK_DATA : TL_D_ACCESS_ACK;

  // ==========================================================================
  // 2. Internal Interconnect Signals (64-bit Streaming)
  // ==========================================================================
  wire                   evict_valid;
  wire [ADDR_SIZE-1 : 0] evict_addr;
  wire [DATA_SIZE-1 : 0] evict_data_word;
  wire                   evict_ready;
  wire                   c_evict_busy;
  wire                   c_evict_burst_active;
  wire [2 : 0]           c_beat_idx;

  wire                   snoop_req_hold;
  wire                   snoop_can_accept;
  wire [ADDR_SIZE-1 : 0] snoop_addr;
  reg                    snoop_update_en;
  reg                    snoop_invalidate;
  reg                    snoop_clear_dirty;
  reg                    snoop_read_data_en;
  wire                   snoop_hit;
  wire                   snoop_dirty;
  wire [DATA_SIZE-1 : 0] snoop_data_word;

  // ==========================================================================
  // 3. 8-Slot Multi-Source TileLink-C Refill Engine (No 512-bit r_shared_data_q)
  // ==========================================================================
  localparam MSHR_IDW = $clog2(MSHR_SIZE);
  localparam [2:0] R_IDLE        = 3'd0,
                   R_SEND_ACQ    = 3'd1,
                   R_RECV_GRANT  = 3'd2,
                   R_WAIT_COMMIT = 3'd3,
                   R_WAIT_DEQ    = 3'd4,
                   R_SEND_E      = 3'd5;

  reg [2:0]                 r_state_q [0:MSHR_SIZE-1];
  reg [ADDR_SIZE-7 : 0]     r_addr_q  [0:MSHR_SIZE-1]; // 8 x 26 = 208 FFs (no async reset)
  reg [2:0]                 r_beat_q  [0:MSHR_SIZE-1];
  reg [TL_SINK_WIDTH-1 : 0] r_sink_q  [0:MSHR_SIZE-1]; // 8 x 3 = 24 FFs (no async reset)

  reg                       r_buf_busy_q;
  reg [MSHR_IDW-1 : 0]      r_buf_owner_q;

  wire                      ctrl_mshr_empty;
  wire                      refill_req_valid;
  wire                      refill_req_ready;
  wire [MSHR_IDW-1 : 0]     refill_req_id;
  wire [ADDR_SIZE-1 : 0]    refill_req_addr;
  wire                      refill_commit_valid;
  wire                      refill_commit_ready;
  wire [MSHR_IDW-1 : 0]     refill_commit_id;
  wire                      refill_grant_ack_pulse;
  wire [MSHR_IDW-1 : 0]     refill_grant_ack_id;

  logic                     addr_conflict;
  logic                     refill_all_idle;
  logic                     acq_arb_valid, commit_arb_valid, e_arb_valid;
  logic [MSHR_IDW-1 : 0]    acq_arb_id, commit_arb_id, e_arb_id;

  always_comb begin
    addr_conflict    = 1'b0;
    refill_all_idle  = 1'b1;
    acq_arb_valid    = 1'b0;  acq_arb_id    = '0;
    commit_arb_valid = 1'b0;  commit_arb_id = '0;
    e_arb_valid      = 1'b0;  e_arb_id      = '0;
    for (int j = MSHR_SIZE - 1; j >= 0; j = j - 1) begin
      if (r_state_q[j] != R_IDLE) begin
        refill_all_idle = 1'b0;
        if (r_addr_q[j] == refill_req_addr[ADDR_SIZE-1 : 6])
          addr_conflict = 1'b1;
      end
      if (r_state_q[j] == R_SEND_ACQ)    begin acq_arb_valid    = 1'b1; acq_arb_id    = j[MSHR_IDW-1:0]; end
      if (r_state_q[j] == R_WAIT_COMMIT) begin commit_arb_valid = 1'b1; commit_arb_id = j[MSHR_IDW-1:0]; end
      if (r_state_q[j] == R_SEND_E)      begin e_arb_valid      = 1'b1; e_arb_id      = j[MSHR_IDW-1:0]; end
    end
  end

  assign mshr_empty       = ctrl_mshr_empty && refill_all_idle;
  assign refill_req_ready = !c_evict_busy && (r_state_q[refill_req_id] == R_IDLE) && !addr_conflict;

  reg                  a_lock_q, e_lock_q;
  reg [MSHR_IDW-1 : 0] a_lock_id_q, e_lock_id_q;
  wire direct_acq_fire = refill_req_valid && refill_req_ready && !a_lock_q && !acq_arb_valid;
  wire [MSHR_IDW-1 : 0] a_sel_id = a_lock_q ? a_lock_id_q : (acq_arb_valid ? acq_arb_id : refill_req_id);
  wire [MSHR_IDW-1 : 0] e_sel_id = e_lock_q ? e_lock_id_q : e_arb_id;

  assign mem_a_valid   = a_lock_q || acq_arb_valid || direct_acq_fire;
  assign mem_a_opcode  = TL_A_ACQUIRE_BLOCK;
  assign mem_a_param   = TL_GROW_NtoT;
  assign mem_a_size    = TL_SIZE_WIDTH'(4'd6);
  assign mem_a_source  = {1'b0, {(3-MSHR_IDW){1'b0}}, a_sel_id};
  assign mem_a_address = (direct_acq_fire && !a_lock_q && !acq_arb_valid) ?
                         {refill_req_addr[ADDR_SIZE-1 : 6], 6'b0} : {r_addr_q[a_sel_id], 6'b0};
  assign mem_a_mask    = {(DATA_SIZE/8){1'b1}};
  assign mem_a_data    = {DATA_SIZE{1'b0}};

  // Channel D -> Direct 64-bit Streaming into Ping-Pong LUTRAM
  wire is_grant_d     = (mem_d_opcode == TL_D_GRANT_DATA) || (mem_d_opcode == TL_D_GRANT);
  wire [MSHR_IDW-1:0] d_id = mem_d_source[MSHR_IDW-1 : 0];
  wire d_buf_avail    = !r_buf_busy_q || (r_buf_owner_q == d_id);
  wire d_slot_waiting = !mem_d_source[3] && (r_state_q[d_id] == R_RECV_GRANT) && d_buf_avail;
  assign mem_d_ready  = (mem_d_opcode == TL_D_RELEASE_ACK) || (is_grant_d && d_slot_waiting);
  wire d_grant_fire   = mem_d_valid && mem_d_ready && is_grant_d;
  wire d_last_beat    = (mem_d_opcode == TL_D_GRANT) || (r_beat_q[d_id] == 3'd7);

  assign refill_commit_valid = commit_arb_valid;
  assign refill_commit_id    = commit_arb_id;

  // Channel E
  assign mem_e_valid = e_lock_q || e_arb_valid;
  assign mem_e_sink  = r_sink_q[e_sel_id];

  always_ff @(posedge clk_h or negedge rst_n) begin
    if (!rst_n) begin
      a_lock_q      <= 1'b0; a_lock_id_q <= '0;
      e_lock_q      <= 1'b0; e_lock_id_q <= '0;
      r_buf_busy_q  <= 1'b0;
      r_buf_owner_q <= '0;
      for (int j = 0; j < MSHR_SIZE; j = j + 1) begin
        r_state_q[j] <= R_IDLE;
        r_beat_q[j]  <= 3'd0;
      end
    end else begin
      if (mem_a_valid && !mem_a_ready) begin a_lock_q <= 1'b1; a_lock_id_q <= a_sel_id; end
      else if (mem_a_valid && mem_a_ready) a_lock_q <= 1'b0;
      if (mem_e_valid && !mem_e_ready) begin e_lock_q <= 1'b1; e_lock_id_q <= e_sel_id; end
      else if (mem_e_valid && mem_e_ready) e_lock_q <= 1'b0;

      // BUG D FIX: Separate refill_req acceptance and queued mem_a handshake so an
      // already-queued R_SEND_ACQ firing on Channel A is NEVER dropped!
      if (refill_req_valid && refill_req_ready) begin
        r_beat_q[refill_req_id] <= 3'd0;
        if (direct_acq_fire && mem_a_ready) begin
          r_state_q[refill_req_id] <= R_RECV_GRANT;
        end else begin
          r_state_q[refill_req_id] <= R_SEND_ACQ;
        end
      end
      if (!direct_acq_fire && mem_a_valid && mem_a_ready) begin
        r_state_q[a_sel_id] <= R_RECV_GRANT;
      end

      if (d_grant_fire) begin
        r_buf_busy_q  <= 1'b1;
        r_buf_owner_q <= d_id;
        if (d_last_beat) begin
          r_beat_q[d_id]  <= 3'd0;
          r_state_q[d_id] <= R_WAIT_COMMIT;
        end else begin
          r_beat_q[d_id]  <= r_beat_q[d_id] + 3'd1;
        end
      end

      if (refill_commit_valid && refill_commit_ready) begin
        r_state_q[commit_arb_id] <= R_WAIT_DEQ;
        r_buf_busy_q             <= 1'b0;
      end
      if (refill_grant_ack_pulse) r_state_q[refill_grant_ack_id] <= R_SEND_E;
      if (mem_e_valid && mem_e_ready) r_state_q[e_sel_id] <= R_IDLE;
    end
  end

  // Refill payload metadata without async reset
  always_ff @(posedge clk_h) begin
    if (refill_req_valid && refill_req_ready) begin
      r_addr_q[refill_req_id] <= refill_req_addr[ADDR_SIZE-1 : 6];
    end
    if (d_grant_fire) begin
      r_sink_q[d_id] <= mem_d_sink;
    end
  end

  // ==========================================================================
  // 4. TileLink-C Channel B Snoop FSM -> Channel C ProbeAck / ProbeAckData
  // ==========================================================================
  typedef enum logic [1:0] {
    S_IDLE        = 2'd0,
    S_LOOKUP      = 2'd1,
    S_SEND_DIRTY  = 2'd2,
    S_WAIT_C_DONE = 2'd3
  } snoop_state_t;

  snoop_state_t               s_state_q, s_state_d;
  reg [ADDR_SIZE-7 : 0]       b_addr_hi_q,     b_addr_hi_d;
  reg [1 : 0]                 b_param_q,       b_param_d;
  reg [TL_SIZE_WIDTH-1 : 0]   b_size_q,        b_size_d;
  reg [TL_SOURCE_WIDTH-1 : 0] b_source_q,      b_source_d;
  reg [2 : 0]                 snoop_c_param_q, snoop_c_param_d;
  reg [3 : 0]                 s_rd_beat_q,     s_rd_beat_d;
  reg [2 : 0]                 snoop_word_idx;

  reg                         c_snoop_start;
  reg                         c_snoop_has_data;
  reg [2 : 0]                 c_snoop_param;
  wire                        c_snoop_ready;
  wire                        c_snoop_done;

  assign snoop_req_hold = (s_state_q != S_IDLE) || mem_b_valid;
  assign snoop_addr     = (s_state_q == S_IDLE) ? mem_b_address : {b_addr_hi_q, snoop_word_idx, 3'b000};
  assign mem_b_ready    = (s_state_q == S_IDLE) && mem_b_valid && snoop_can_accept && c_snoop_ready;
  wire   snoop_lookup_en = mem_b_ready;

  wire [2 : 0] lookup_c_param = !snoop_hit          ? TL_REPORT_NtoN :
                                (b_param_q == 2'd0) ? TL_REPORT_TtoT :
                                                      TL_SHRINK_TtoN;

  always_comb begin
    s_state_d          = s_state_q;
    b_addr_hi_d        = b_addr_hi_q;
    b_param_d          = b_param_q;
    b_size_d           = b_size_q;
    b_source_d         = b_source_q;
    snoop_c_param_d    = snoop_c_param_q;
    s_rd_beat_d        = s_rd_beat_q;
    snoop_word_idx     = 3'd0;

    snoop_update_en    = 1'b0;
    snoop_invalidate   = 1'b0;
    snoop_clear_dirty  = 1'b0;
    snoop_read_data_en = 1'b0;

    c_snoop_start      = 1'b0;
    c_snoop_has_data   = 1'b0;
    c_snoop_param      = snoop_c_param_q;

    case (s_state_q)
      S_IDLE: begin
        s_rd_beat_d = 4'd0;
        if (mem_b_valid && snoop_can_accept && c_snoop_ready) begin
          b_addr_hi_d = mem_b_address[ADDR_SIZE-1 : 6];
          b_param_d   = mem_b_param;
          b_size_d    = mem_b_size;
          b_source_d  = mem_b_source;
          s_state_d   = S_LOOKUP;
        end
      end

      S_LOOKUP: begin
        snoop_c_param_d = lookup_c_param;
        if (snoop_hit) begin
          snoop_update_en   = 1'b1;
          snoop_clear_dirty = 1'b1;
          snoop_invalidate  = (b_param_q != 2'd0);
        end

        if (snoop_hit && snoop_dirty) begin
          snoop_word_idx     = 3'd0;
          snoop_read_data_en = 1'b1;
          s_rd_beat_d        = 4'd1;
          s_state_d          = S_SEND_DIRTY;
        end else begin
          c_snoop_start    = 1'b1;
          c_snoop_has_data = 1'b0;
          c_snoop_param    = lookup_c_param;
          s_state_d        = S_WAIT_C_DONE;
        end
      end

      S_SEND_DIRTY: begin
        if (s_rd_beat_q < 4'd8) begin
          snoop_word_idx     = s_rd_beat_q[2:0];
          snoop_read_data_en = 1'b1;
          s_rd_beat_d        = s_rd_beat_q + 4'd1;
        end else if (s_rd_beat_q == 4'd8) begin
          s_rd_beat_d        = 4'd9;
        end else begin
          c_snoop_start    = 1'b1;
          c_snoop_has_data = 1'b1;
          c_snoop_param    = snoop_c_param_q;
          s_rd_beat_d      = 4'd0;
          s_state_d        = S_WAIT_C_DONE;
        end
      end

      S_WAIT_C_DONE: begin
        if (c_snoop_done) begin
          s_state_d = S_IDLE;
        end
      end

      default: s_state_d = S_IDLE;
    endcase
  end

  always_ff @(posedge clk_h or negedge rst_n) begin
    if (!rst_n) begin
      s_state_q   <= S_IDLE;
      s_rd_beat_q <= 4'd0;
    end else begin
      s_state_q   <= s_state_d;
      s_rd_beat_q <= s_rd_beat_d;
    end
  end

  always_ff @(posedge clk_h) begin
    b_addr_hi_q     <= b_addr_hi_d;
    b_param_q       <= b_param_d;
    b_size_q        <= b_size_d;
    b_source_q      <= b_source_d;
    snoop_c_param_q <= snoop_c_param_d;
  end

  // ==========================================================================
  // 5. Instance: TileLink-C Channel C Engine (Zero-Copy 64-bit Streaming)
  // ==========================================================================
  tl_channel_c_engine #(
    .ADDR_SIZE      (ADDR_SIZE),
    .DATA_SIZE      (DATA_SIZE),
    .DATA_ELEMENTS  (DATA_ELEMENTS)
  ) u_chan_c_engine (
    .clk                (clk_h),
    .rst_n              (rst_n),
    .c_beat_idx         (c_beat_idx),
    .evict_burst_active (c_evict_burst_active),
    .snoop_start        (c_snoop_start),
    .snoop_has_data     (c_snoop_has_data),
    .snoop_param        (c_snoop_param),
    .snoop_size         (b_size_q),
    .snoop_source       (b_source_q),
    .snoop_addr         ({b_addr_hi_q, 6'b0}),
    .snoop_data_word    (snoop_data_word),
    .snoop_ready        (c_snoop_ready),
    .snoop_done         (c_snoop_done),
    .evict_start        (evict_valid),
    .evict_addr         (evict_addr),
    .evict_data_word    (evict_data_word),
    .evict_ready        (evict_ready),
    .evict_busy         (c_evict_busy),
    .evict_done         (),
    .c_valid            (mem_c_valid),
    .c_ready            (mem_c_ready),
    .c_opcode           (mem_c_opcode),
    .c_param            (mem_c_param),
    .c_size             (mem_c_size),
    .c_source           (mem_c_source),
    .c_address          (mem_c_address),
    .c_data             (mem_c_data),
    .c_corrupt          (),
    .d_valid            (mem_d_valid),
    .d_ready            (mem_d_ready),
    .d_opcode           (mem_d_opcode),
    .d_source           (mem_d_source)
  );

  // ==========================================================================
  // 6. Instance: Non-Blocking Cache Controller with Integrated 8-Entry MSHR
  // ==========================================================================
  cache_controller_nb #(
    .TOTAL_SIZE     (TOTAL_SIZE),
    .ADDR_SIZE      (ADDR_SIZE),
    .DATA_SIZE      (DATA_SIZE),
    .SOURCE_WIDTH   (SOURCE_WIDTH),
    .DATA_ELEMENTS  (DATA_ELEMENTS),
    .LATENCY        (LATENCY),
    .BOUND_SIZE     (BOUND_SIZE),
    .NUM_WAYS       (NUM_WAYS),
    .MSHR_SIZE      (MSHR_SIZE)
  ) cache_inst (
    .clk_h                  (clk_h),
    .clk_l                  (clk_l),
    .rst_n                  (rst_n),
    .cfg_addr               (cfg_addr),
    .cfg_data_in            (cfg_data_in),
    .cfg_data_out           (cfg_data_out),
    .cfg_valid              (cfg_valid),
    .cfg_ready              (cfg_ready),
    .in_addr                (a_address),
    .in_data                (a_data),
    .in_byteen              (a_mask),
    .in_source              (a_source),
    .in_opcode              (a_opcode),
    .in_valid               (a_valid),
    .in_write               (is_write_req),
    .in_ready               (a_ready),
    .fast_can_s0            (fast_can_s0),
    .s0_lookup_valid        (s0_lookup_valid),
    .s0_lookup_read_data    (s0_lookup_read_data),
    .s0_lookup_addr         (s0_lookup_addr),
    .s1_lookup_addr         (s1_lookup_addr),
    .s1_fast_hit            (s1_fast_hit),
    .s1_fast_rdata          (s1_fast_rdata),
    .s1_fast_commit         (s1_fast_commit),
    .s1_fast_write          (s1_fast_write),
    .s1_fast_wdata          (s1_fast_wdata),
    .s1_fast_wmask          (s1_fast_wmask),
    .stb_empty              (stb_empty),
    .out_addr               (core_out_addr),
    .out_data               (core_out_data),
    .out_source             (core_out_source),
    .out_opcode             (core_out_opcode),
    .out_valid              (core_out_valid),
    .out_ready              (d_ready),
    .refill_req_valid       (refill_req_valid),
    .refill_req_ready       (refill_req_ready),
    .refill_req_id          (refill_req_id),
    .refill_req_addr        (refill_req_addr),
    .refill_beat_wr_en      (d_grant_fire),
    .refill_beat_wr_idx     (r_beat_q[d_id]),
    .refill_beat_wr_data    (mem_d_data),
    .refill_commit_valid    (refill_commit_valid),
    .refill_commit_ready    (refill_commit_ready),
    .refill_commit_id       (refill_commit_id),
    .refill_grant_ack_pulse (refill_grant_ack_pulse),
    .refill_grant_ack_id    (refill_grant_ack_id),
    .evict_valid            (evict_valid),
    .evict_addr             (evict_addr),
    .c_beat_idx             (c_beat_idx),
    .evict_data_word        (evict_data_word),
    .evict_ready            (evict_ready),
    .evict_burst_active     (c_evict_burst_active),
    .write_addr             (),
    .write_data             (),
    .write_byteen           (),
    .write_valid            (),
    .write_ready            (1'b1),
    .snoop_req_hold         (snoop_req_hold),
    .snoop_can_accept       (snoop_can_accept),
    .snoop_lookup_en        (snoop_lookup_en),
    .snoop_addr             (snoop_addr),
    .snoop_update_en        (snoop_update_en),
    .snoop_invalidate       (snoop_invalidate),
    .snoop_clear_dirty      (snoop_clear_dirty),
    .snoop_read_data_en     (snoop_read_data_en),
    .snoop_hit              (snoop_hit),
    .snoop_dirty            (snoop_dirty),
    .snoop_data_word        (snoop_data_word),
    .mshr_empty             (ctrl_mshr_empty),
    .perf_miss              (perf_miss)
  );

endmodule: cache_system_tl_top
