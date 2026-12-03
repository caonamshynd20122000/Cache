// ============================================================================
// File: tl_channel_c_engine.sv
// Module: tl_channel_c_engine
// Description: Full 64-bit TileLink-C Channel C Snoop & Eviction Engine (v6a)
// Architecture:
//   - Priority 0 (Snoop Probe Response): ProbeAck / ProbeAckData (8-beat stream)
//   - Priority 1 (Voluntary Dirty Eviction): ReleaseData (8-beat stream)
//   - Zero-copy streaming from upstream 8x64b LUTRAMs (eliminates 512-FF data_q!)
// ============================================================================

`timescale 1ns / 100ps

`ifndef CFG_DATA_ELEMENTS
    `define CFG_DATA_ELEMENTS 64         // Default: 64 Bytes per line (512 bits)
`endif

module tl_channel_c_engine
  import tl_pkg::*;
#(
  parameter ADDR_SIZE        = 32,
  parameter DATA_SIZE        = 64,       // 64-bit TileLink beat width
  parameter DATA_ELEMENTS    = `CFG_DATA_ELEMENTS,

  localparam BLOCK_SIZE      = DATA_ELEMENTS * 8,              // 512 bits
  localparam NUM_BEATS       = BLOCK_SIZE / DATA_SIZE,         // 8 beats
  localparam BEAT_CNT_WIDTH  = (NUM_BEATS > 1) ? $clog2(NUM_BEATS) : 1
) (
  input  wire                           clk,
  input  wire                           rst_n,

  // Streaming Beat Index & Eviction Burst Status (for upstream LUTRAM reads)
  output wire [BEAT_CNT_WIDTH-1 : 0]    c_beat_idx,
  output wire                           evict_burst_active,

  // Priority 0: Channel B Snoop Response Interface (ProbeAck / ProbeAckData)
  input  wire                           snoop_start,
  input  wire                           snoop_has_data,
  input  wire [2 : 0]                   snoop_param,
  input  wire [TL_SIZE_WIDTH-1 : 0]     snoop_size,
  input  wire [TL_SOURCE_WIDTH-1 : 0]   snoop_source,
  input  wire [ADDR_SIZE-1 : 0]         snoop_addr,
  input  wire [DATA_SIZE-1 : 0]         snoop_data_word,
  output wire                           snoop_ready,
  output wire                           snoop_done,

  // Priority 1: Voluntary Dirty Eviction Interface (ReleaseData -> ReleaseAck)
  input  wire                           evict_start,
  input  wire [ADDR_SIZE-1 : 0]         evict_addr,
  input  wire [DATA_SIZE-1 : 0]         evict_data_word,
  output wire                           evict_ready,
  output wire                           evict_busy,
  output wire                           evict_done,

  // TileLink Channel C Master Interface (Client -> tlMasterXbar / InclusiveCache)
  output reg                            c_valid,
  input  wire                           c_ready,
  output wire [2 : 0]                   c_opcode,
  output wire [2 : 0]                   c_param,
  output wire [TL_SIZE_WIDTH-1 : 0]     c_size,
  output wire [TL_SOURCE_WIDTH-1 : 0]   c_source,
  output wire [ADDR_SIZE-1 : 0]         c_address,
  output wire [DATA_SIZE-1 : 0]         c_data,
  output wire                           c_corrupt,

  // TileLink Channel D ReleaseAck Monitor Interface
  input  wire                           d_valid,
  input  wire                           d_ready,
  input  wire [2 : 0]                   d_opcode,
  input  wire [TL_SOURCE_WIDTH-1 : 0]   d_source
);

  typedef enum logic [1:0] {
    C_IDLE        = 2'd0,
    C_SNOOP_RESP  = 2'd1,
    C_EVICT_BURST = 2'd2
  } c_state_t;

  c_state_t state_q, state_d;

  reg [BEAT_CNT_WIDTH-1 : 0]   beat_cnt_q, beat_cnt_d;
  reg [2 : 0]                  opcode_q,   opcode_d;
  reg [2 : 0]                  param_q,    param_d;
  reg [TL_SIZE_WIDTH-1 : 0]    size_q,     size_d;
  reg [TL_SOURCE_WIDTH-1 : 0]  source_q,   source_d;
  reg [ADDR_SIZE-7 : 0]        addr_hi_q,  addr_hi_d;
  reg                          has_data_q, has_data_d;
  reg                          rel_ack_wait_q, rel_ack_wait_d;

  wire rel_ack_fire = rel_ack_wait_q && d_valid && d_ready &&
                      (d_opcode == TL_D_RELEASE_ACK) && (d_source == 4'd0);

  assign c_beat_idx         = beat_cnt_q;
  assign evict_burst_active = (state_q == C_EVICT_BURST);
  assign snoop_ready        = (state_q == C_IDLE);
  assign evict_ready        = (state_q == C_IDLE) && !rel_ack_wait_q && !snoop_start;
  assign evict_busy         = rel_ack_wait_q || (state_q == C_EVICT_BURST);
  assign evict_done         = rel_ack_fire;

  wire last_snoop_beat = !has_data_q || (beat_cnt_q == BEAT_CNT_WIDTH'(NUM_BEATS - 1));
  wire last_evict_beat = (beat_cnt_q == BEAT_CNT_WIDTH'(NUM_BEATS - 1));

  assign snoop_done = (state_q == C_SNOOP_RESP) && c_valid && c_ready && last_snoop_beat;

  assign c_opcode   = opcode_q;
  assign c_param    = param_q;
  assign c_size     = size_q;
  assign c_source   = source_q;
  assign c_address  = {addr_hi_q, 6'b0};
  assign c_data     = !has_data_q                 ? {DATA_SIZE{1'b0}} :
                      (state_q == C_SNOOP_RESP)   ? snoop_data_word   :
                                                    evict_data_word;
  assign c_corrupt  = 1'b0;

  always_comb begin
    state_d        = state_q;
    beat_cnt_d     = beat_cnt_q;
    opcode_d       = opcode_q;
    param_d        = param_q;
    size_d         = size_q;
    source_d       = source_q;
    addr_hi_d      = addr_hi_q;
    has_data_d     = has_data_q;
    rel_ack_wait_d = rel_ack_wait_q;
    c_valid        = 1'b0;

    if (rel_ack_fire) begin
      rel_ack_wait_d = 1'b0;
    end

    case (state_q)
      C_IDLE: begin
        beat_cnt_d = '0;
        if (snoop_start) begin
          opcode_d   = snoop_has_data ? TL_C_PROBE_ACK_DATA : TL_C_PROBE_ACK;
          param_d    = snoop_param;
          size_d     = snoop_size;
          source_d   = snoop_source;
          addr_hi_d  = snoop_addr[ADDR_SIZE-1 : 6];
          has_data_d = snoop_has_data;
          state_d    = C_SNOOP_RESP;
        end else if (evict_start && !rel_ack_wait_q) begin
          opcode_d       = TL_C_RELEASE_DATA;
          param_d        = TL_SHRINK_TtoN;
          size_d         = TL_SIZE_WIDTH'(4'd6);
          source_d       = 4'd0;
          addr_hi_d      = evict_addr[ADDR_SIZE-1 : 6];
          has_data_d     = 1'b1;
          rel_ack_wait_d = 1'b1;
          state_d        = C_EVICT_BURST;
        end
      end

      C_SNOOP_RESP: begin
        c_valid = 1'b1;
        if (c_ready) begin
          if (last_snoop_beat) begin
            beat_cnt_d = '0;
            state_d    = C_IDLE;
          end else begin
            beat_cnt_d = beat_cnt_q + 1'b1;
          end
        end
      end

      C_EVICT_BURST: begin
        c_valid = 1'b1;
        if (c_ready) begin
          if (last_evict_beat) begin
            beat_cnt_d = '0;
            state_d    = C_IDLE;
          end else begin
            beat_cnt_d = beat_cnt_q + 1'b1;
          end
        end
      end

      default: state_d = C_IDLE;
    endcase
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q        <= C_IDLE;
      beat_cnt_q     <= '0;
      has_data_q     <= 1'b0;
      rel_ack_wait_q <= 1'b0;
    end else begin
      state_q        <= state_d;
      beat_cnt_q     <= beat_cnt_d;
      has_data_q     <= has_data_d;
      rel_ack_wait_q <= rel_ack_wait_d;
    end
  end

  // Payload metadata registers (no async reset needed; gated by state_q != C_IDLE)
  always_ff @(posedge clk) begin
    opcode_q <= opcode_d;
    param_q  <= param_d;
    size_q   <= size_d;
    source_q <= source_d;
    addr_hi_q <= addr_hi_d;
  end

endmodule: tl_channel_c_engine
