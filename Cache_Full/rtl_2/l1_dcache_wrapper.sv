// ============================================================================
// File: l1_dcache_wrapper.sv
// Module: l1_dcache_wrapper
// Description: Full 5-Channel Coherent TileLink-C L1 D-Cache Wrapper (v6a)
// Architecture:
//   - Iso-Spec: 32 KiB, 8-Way Set-Associative, 64B Line, 8 MSHRs, 64-bit Data
//   - Area/FF Optimizations (Priority #3):
//       * tag_meta_tbl [0:127] packed into Distributed LUTRAM (0 FFs vs 896b FFs)
//       * Eliminated duplicate mmio_*_q (114 FFs) & amo_*_q (183 FFs) by reusing
//         frozen S1 staging registers during MMIO/slow-AMO execution
//       * Single shared RV64A AMO ALU for both Fast-Path S1 Hit and Slow-Path RMW
//   - Protocol Fix (Bug E): cache_a_stalled_q prevents MMIO from preempting a
//     stalled Channel A AcquireBlock before auto_out_a_ready
// ============================================================================

`timescale 1ns / 100ps

module l1_dcache_wrapper
  import tl_pkg::*;
#(
  parameter TOTAL_SIZE    = 262144, // 32 KiB (262,144 bits)
  parameter ADDR_SIZE     = 32,
  parameter DATA_SIZE     = 64,     // 64-bit word datapath
  parameter DATA_ELEMENTS = 64,     // 64 Bytes per line
  parameter LATENCY       = 1,      // 1-cycle synchronous SRAM read latency
  parameter BOUND_SIZE    = 4,
  parameter NUM_WAYS      = 8,      // 8-Way Set-Associative
  parameter MSHR_SIZE     = 8       // 8 MSHRs
) (
  input  wire                           clock,
  input  wire                           reset,

  // CPU Interface: HellaCacheIO (Connected to VtCPUAdapterV2)
  output wire                           io_cpu_req_ready,
  input  wire                           io_cpu_req_valid,
  input  wire [39 : 0]                  io_cpu_req_bits_addr,
  input  wire [6 : 0]                   io_cpu_req_bits_tag,
  input  wire [4 : 0]                   io_cpu_req_bits_cmd,
  input  wire [1 : 0]                   io_cpu_req_bits_size,
  input  wire                           io_cpu_req_bits_signed,

  input  wire [63 : 0]                  io_cpu_s1_data_data,
  input  wire [7 : 0]                   io_cpu_s1_data_mask,

  output wire                           io_cpu_s2_nack,
  output wire                           io_cpu_resp_valid,
  output wire [6 : 0]                   io_cpu_resp_bits_tag,
  output wire [63 : 0]                  io_cpu_resp_bits_data,
  output wire [63 : 0]                  io_cpu_resp_bits_data_raw,
  output wire                           io_cpu_replay_next,
  output wire                           io_cpu_ordered,
  output wire                           io_cpu_store_pending,
  output wire                           io_cpu_perf_acquire,

  // Downstream 5-Channel TileLink-C Master Interface (tlMasterXbar Port 0)
  input  wire                           auto_out_a_ready,
  output wire                           auto_out_a_valid,
  output wire [2 : 0]                   auto_out_a_bits_opcode,
  output wire [2 : 0]                   auto_out_a_bits_param,
  output wire [3 : 0]                   auto_out_a_bits_size,
  output wire [3 : 0]                   auto_out_a_bits_source,
  output wire [31 : 0]                  auto_out_a_bits_address,
  output wire [7 : 0]                   auto_out_a_bits_mask,
  output wire [63 : 0]                  auto_out_a_bits_data,

  output wire                           auto_out_b_ready,
  input  wire                           auto_out_b_valid,
  input  wire [1 : 0]                   auto_out_b_bits_param,
  input  wire [3 : 0]                   auto_out_b_bits_size,
  input  wire [3 : 0]                   auto_out_b_bits_source,
  input  wire [31 : 0]                  auto_out_b_bits_address,

  input  wire                           auto_out_c_ready,
  output wire                           auto_out_c_valid,
  output wire [2 : 0]                   auto_out_c_bits_opcode,
  output wire [2 : 0]                   auto_out_c_bits_param,
  output wire [3 : 0]                   auto_out_c_bits_size,
  output wire [3 : 0]                   auto_out_c_bits_source,
  output wire [31 : 0]                  auto_out_c_bits_address,
  output wire [63 : 0]                  auto_out_c_bits_data,

  output wire                           auto_out_d_ready,
  input  wire                           auto_out_d_valid,
  input  wire [2 : 0]                   auto_out_d_bits_opcode,
  input  wire [1 : 0]                   auto_out_d_bits_param,
  input  wire [3 : 0]                   auto_out_d_bits_size,
  input  wire [3 : 0]                   auto_out_d_bits_source,
  input  wire [2 : 0]                   auto_out_d_bits_sink,
  input  wire [63 : 0]                  auto_out_d_bits_data,

  input  wire                           auto_out_e_ready,
  output wire                           auto_out_e_valid,
  output wire [2 : 0]                   auto_out_e_bits_sink
);

  wire rst_n = ~reset;

  // Rocket MemoryOpConstants Encodings
  localparam [4:0] M_XRD       = 5'h00,
                   M_XWR       = 5'h01,
                   M_XA_SWAP   = 5'h04,
                   M_FLUSH_ALL = 5'h05,
                   M_XLR       = 5'h06,
                   M_XSC       = 5'h07,
                   M_XA_ADD    = 5'h08,
                   M_XA_XOR    = 5'h09,
                   M_XA_OR     = 5'h0A,
                   M_XA_AND    = 5'h0B,
                   M_XA_MIN    = 5'h0C,
                   M_XA_MAX    = 5'h0D,
                   M_XA_MINU   = 5'h0E,
                   M_XA_MAXU   = 5'h0F;

  function automatic [7:0] get_tl_mask(input [1:0] sz, input [2:0] ad);
    case (sz)
      2'd0: get_tl_mask = 8'h01 << ad[2:0];
      2'd1: get_tl_mask = 8'h03 << {ad[2:1], 1'b0};
      2'd2: get_tl_mask = 8'h0F << {ad[2], 2'b00};
      default: get_tl_mask = 8'hFF;
    endcase
  endfunction

  function automatic [63:0] format_resp_data(
    input [63:0] raw,
    input [2:0]  addr_lo,
    input [1:0]  sz,
    input        is_signed,
    input        is_sc
  );
    reg [63:0] shifted;
    begin
      shifted = raw >> {addr_lo, 3'b000};
      if (is_sc) begin
        format_resp_data = 64'd0;
      end else if (!is_signed) begin
        format_resp_data = shifted;
      end else begin
        case (sz)
          2'd0: format_resp_data = {{56{shifted[7]}},  shifted[7:0]};
          2'd1: format_resp_data = {{48{shifted[15]}}, shifted[15:0]};
          2'd2: format_resp_data = {{32{shifted[31]}}, shifted[31:0]};
          default: format_resp_data = shifted;
        endcase
      end
    end
  endfunction

  // Single Unified 64-bit RV64A Atomic ALU (Handles both 32-bit .W and 64-bit .D
  // with ONE 64-bit adder and ONE 64-bit comparator -> saves ~800 Logic LUTs)
  function automatic [63:0] compute_amo_dword(
    input [4:0]  cmd,
    input [1:0]  sz,
    input        upper32,
    input [63:0] old_dword,
    input [63:0] rhs_dword
  );
    reg        is_word, is_signed_cmp, is_max, a_lt_b;
    reg [31:0] lhs32, rhs32;
    reg [63:0] a64, b64, res64;
    begin
      is_word       = (sz == 2'd2);
      is_signed_cmp = (cmd == M_XA_MIN) || (cmd == M_XA_MAX);
      is_max        = (cmd == M_XA_MAX) || (cmd == M_XA_MAXU);

      lhs32 = upper32 ? old_dword[63:32] : old_dword[31:0];
      rhs32 = upper32 ? rhs_dword[63:32] : rhs_dword[31:0];

      a64 = is_word ? {{32{is_signed_cmp & lhs32[31]}}, lhs32} : old_dword;
      b64 = is_word ? {{32{is_signed_cmp & rhs32[31]}}, rhs32} : rhs_dword;

      a_lt_b = ({a64[63] ^ is_signed_cmp, a64[62:0]} < {b64[63] ^ is_signed_cmp, b64[62:0]});

      case (cmd)
        M_XA_SWAP: res64 = b64;
        M_XA_ADD:  res64 = a64 + b64;
        M_XA_XOR:  res64 = a64 ^ b64;
        M_XA_OR:   res64 = a64 | b64;
        M_XA_AND:  res64 = a64 & b64;
        M_XA_MIN,
        M_XA_MAX,
        M_XA_MINU,
        M_XA_MAXU: res64 = (a_lt_b ^ is_max) ? a64 : b64;
        default:   res64 = b64;
      endcase

      compute_amo_dword = is_word ? {res64[31:0], res64[31:0]} : res64;
    end
  endfunction

  // ==========================================================================
  // 1. PMA Decode & Unified S0 -> S1 Staging Pipeline (Reused by MMIO & AMO)
  // ==========================================================================
  wire [31:0] s0_paddr     = io_cpu_req_bits_addr[31:0];
  wire        s0_is_cached = (io_cpu_req_bits_addr >= 40'h8000_0000) &&
                             (io_cpu_req_bits_addr <  40'hC000_0000);

  reg         s1_valid_q;
  reg         s1_fast_eligible_q;
  reg         s1_data_latched_q;

  // Payload registers (no async reset; qualified by s1_valid_q)
  reg  [31:0] s1_addr_q;
  reg  [6:0]  s1_tag_q;
  reg  [4:0]  s1_cmd_q;
  reg  [1:0]  s1_size_q;
  reg         s1_signed_q;
  reg         s1_is_cached_q;
  reg  [63:0] s1_wdata_hold_q;
  reg  [7:0]  s1_wmask_hold_q;

  wire [63:0] s1_wdata = s1_data_latched_q ? s1_wdata_hold_q : io_cpu_s1_data_data;
  wire [7:0]  s1_wmask = s1_data_latched_q ? s1_wmask_hold_q : io_cpu_s1_data_mask;

  wire s1_is_amo_rmw = (s1_cmd_q == M_XA_SWAP) || (s1_cmd_q >= M_XA_ADD && s1_cmd_q <= M_XA_MAXU);
  wire s1_is_flush   = (s1_cmd_q == M_FLUSH_ALL);
  wire s1_is_write   = (s1_cmd_q == M_XWR) || (s1_cmd_q == M_XSC);

  // Per-tag metadata packed into Distributed LUTRAM (128 x 7b -> ~14 LUTRAMs, 0 FFs!)
  (* ram_style = "distributed" *) reg [6:0] tag_meta_tbl [0:127];
  integer tm_i;
  initial begin
    for (tm_i = 0; tm_i < 128; tm_i = tm_i + 1) begin
      tag_meta_tbl[tm_i] = 7'd0;
    end
  end

  // ==========================================================================
  // 2. Uncached MMIO Bypass FSM (source = 4'd8) & AMO RMW FSM (Minimal FFs)
  // ==========================================================================
  localparam [1:0] MMIO_IDLE     = 2'd0,
                   MMIO_SEND_REQ = 2'd1,
                   MMIO_WAIT_RSP = 2'd2;

  localparam [2:0] AMO_IDLE      = 3'd0,
                   AMO_ISSUE_RD  = 3'd1,
                   AMO_WAIT_RD   = 3'd2,
                   AMO_ISSUE_WR  = 3'd3,
                   AMO_WAIT_WR   = 3'd4;

  reg  [1:0]  mmio_state;
  reg  [2:0]  amo_state;
  reg  [63:0] amo_old_dword_q; // Only extra 64b reg needed for slow AMO RMW (no async reset)
  reg         cache_a_stalled_q;

  wire        cache_req_ready;
  wire        cache_resp_valid;
  wire [63:0] cache_resp_data;
  wire [6:0]  cache_resp_source;
  wire        cache_mshr_empty;
  wire        perf_miss;

  wire        cache_fast_can_s0;
  wire        cache_s1_fast_hit;
  wire [63:0] cache_s1_fast_rdata;
  wire        cache_stb_empty;

  reg         s2_hit_resp_valid_q;
  reg  [6:0]  s2_hit_resp_tag_q;
  reg  [63:0] s2_hit_resp_data_q;
  reg  [2:0]  s2_hit_resp_addr_lo_q;
  reg  [1:0]  s2_hit_resp_size_q;
  reg         s2_hit_resp_signed_q;
  reg         s2_hit_resp_sc_q;

  wire        s0_is_flush      = (io_cpu_req_bits_cmd == M_FLUSH_ALL);
  wire        fsm_both_idle    = (amo_state == AMO_IDLE) && (mmio_state == MMIO_IDLE);
  wire        s1_fast_hit_fire = s1_valid_q && s1_fast_eligible_q && cache_s1_fast_hit && fsm_both_idle;

  wire s1_need_slow    = !s1_fast_eligible_q || !cache_s1_fast_hit;
  wire mmio_s1_accept  = s1_valid_q && !s1_is_cached_q && !s1_is_flush && fsm_both_idle;
  wire amo_s1_accept   = s1_valid_q && s1_need_slow && s1_is_cached_q && s1_is_amo_rmw &&
                         cache_mshr_empty && fsm_both_idle;
  wire flush_s1_accept = s1_valid_q && s1_is_flush && cache_stb_empty && cache_mshr_empty && fsm_both_idle;
  wire norm_s1_valid   = s1_valid_q && s1_need_slow && s1_is_cached_q &&
                         !s1_is_amo_rmw && !s1_is_flush && fsm_both_idle;
  wire norm_s1_accept  = norm_s1_valid && cache_req_ready;

  // Bug E fix: Never let MMIO preempt a stalled Channel A AcquireBlock
  wire mmio_fire_a    = (mmio_state == MMIO_SEND_REQ) && !cache_a_stalled_q;
  wire is_mmio_d_pkt  = auto_out_d_valid && (auto_out_d_bits_source == 4'd8);

  wire cache_a_valid;
  wire cache_cpu_resp_valid;
  wire flush_resp_deliver;
  reg  flush_resp_q;
  reg  [6:0] flush_tag_q;

  wire mmio_resp_can_deliver = !s2_hit_resp_valid_q && !cache_cpu_resp_valid && !flush_resp_q;
  wire mmio_resp_fire        = is_mmio_d_pkt && mmio_resp_can_deliver;
  wire mmio_done_fire        = (mmio_state == MMIO_WAIT_RSP) && mmio_resp_fire;
  wire amo_done_fire         = (amo_state == AMO_WAIT_WR) && cache_resp_valid && !s2_hit_resp_valid_q;

  // S1 slot retires on fast hit, normal miss handoff, flush, or MMIO/AMO completion
  wire s1_retire = s1_fast_hit_fire || norm_s1_accept || flush_s1_accept ||
                   mmio_done_fire || amo_done_fire;

  // Registered-source ready gate (1 Hit / 1 Cycle sustained throughput)
  assign io_cpu_req_ready = (!s1_valid_q || s1_fast_hit_fire) &&
                            cache_fast_can_s0 && fsm_both_idle;

  wire s0_fire = io_cpu_req_valid && io_cpu_req_ready;

  wire cache_s0_lookup_valid     = s0_fire && s0_is_cached && !s0_is_flush;
  wire cache_s0_lookup_read_data = (io_cpu_req_bits_cmd != M_XWR) &&
                                   (io_cpu_req_bits_cmd != M_XSC);

  // Single Shared RV64A AMO ALU (Fast-Path S1 Hit OR Slow-Path AMO_WAIT_RD)
  wire [63:0] shared_amo_lhs = (amo_state == AMO_WAIT_RD) ? cache_resp_data : cache_s1_fast_rdata;
  wire [63:0] shared_amo_new = compute_amo_dword(
    s1_cmd_q, s1_size_q, s1_addr_q[2], shared_amo_lhs, s1_wdata
  );

  wire        cache_s1_fast_commit = s1_fast_hit_fire;
  wire        cache_s1_fast_write  = s1_is_write || s1_is_amo_rmw;
  wire [63:0] cache_s1_fast_wdata  = s1_is_amo_rmw ? shared_amo_new : s1_wdata;
  wire [7:0]  cache_s1_fast_wmask  = s1_wmask;

  wire resp_bus_busy_for_early_st = s2_hit_resp_valid_q || cache_cpu_resp_valid ||
                                    flush_resp_q || is_mmio_d_pkt;
  wire s1_early_store_ack         = s1_fast_hit_fire && (s1_cmd_q == M_XWR) &&
                                    !resp_bus_busy_for_early_st;

  // Control FFs (async reset)
  always @(posedge clock or posedge reset) begin
    if (reset) begin
      s1_valid_q          <= 1'b0;
      s1_fast_eligible_q  <= 1'b0;
      s1_data_latched_q   <= 1'b0;
      s2_hit_resp_valid_q <= 1'b0;
      mmio_state          <= MMIO_IDLE;
      amo_state           <= AMO_IDLE;
      flush_resp_q        <= 1'b0;
      cache_a_stalled_q   <= 1'b0;
    end else begin
      cache_a_stalled_q <= (!mmio_fire_a && cache_a_valid && !auto_out_a_ready);

      // Stage S2 Hit Response Valid
      s2_hit_resp_valid_q <= (s1_fast_hit_fire && !s1_early_store_ack);

      // Stage S0 -> S1 Valid & Hold State
      if (s0_fire) begin
        s1_valid_q         <= 1'b1;
        s1_fast_eligible_q <= s0_is_cached && !s0_is_flush;
        s1_data_latched_q  <= 1'b0;
      end else if (s1_retire) begin
        s1_valid_q         <= 1'b0;
        s1_fast_eligible_q <= 1'b0;
        s1_data_latched_q  <= 1'b0;
      end else if (s1_valid_q) begin
        if (s1_fast_eligible_q && !cache_s1_fast_hit) begin
          s1_fast_eligible_q <= 1'b0;
        end
        if (!s1_data_latched_q) begin
          s1_data_latched_q <= 1'b1;
        end
      end

      // MMIO Bypass FSM
      case (mmio_state)
        MMIO_IDLE:     if (mmio_s1_accept) mmio_state <= MMIO_SEND_REQ;
        MMIO_SEND_REQ: if (mmio_fire_a && auto_out_a_ready) mmio_state <= MMIO_WAIT_RSP;
        MMIO_WAIT_RSP: if (mmio_done_fire) mmio_state <= MMIO_IDLE;
        default:       mmio_state <= MMIO_IDLE;
      endcase

      // Slow-Path AMO RMW FSM
      case (amo_state)
        AMO_IDLE:     if (amo_s1_accept) amo_state <= AMO_ISSUE_RD;
        AMO_ISSUE_RD: if (cache_req_ready) amo_state <= AMO_WAIT_RD;
        AMO_WAIT_RD:  if (cache_resp_valid) amo_state <= AMO_ISSUE_WR;
        AMO_ISSUE_WR: if (cache_req_ready) amo_state <= AMO_WAIT_WR;
        AMO_WAIT_WR:  if (amo_done_fire) amo_state <= AMO_IDLE;
        default:      amo_state <= AMO_IDLE;
      endcase

      // Flush Response
      if (flush_s1_accept) begin
        flush_resp_q <= 1'b1;
      end else if (flush_resp_deliver) begin
        flush_resp_q <= 1'b0;
      end
    end
  end

  // Data/Payload FFs & LUTRAM tag_meta_tbl (No Async Reset)
  always @(posedge clock) begin
    if (s1_fast_hit_fire && !s1_early_store_ack) begin
      s2_hit_resp_tag_q     <= s1_tag_q;
      s2_hit_resp_data_q    <= (s1_cmd_q == M_XWR || s1_cmd_q == M_XSC) ? 64'd0 : cache_s1_fast_rdata;
      s2_hit_resp_addr_lo_q <= s1_addr_q[2:0];
      s2_hit_resp_size_q    <= s1_size_q;
      s2_hit_resp_signed_q  <= s1_signed_q;
      s2_hit_resp_sc_q      <= (s1_cmd_q == M_XSC);
    end

    if (s0_fire) begin
      s1_addr_q      <= s0_paddr;
      s1_tag_q       <= io_cpu_req_bits_tag;
      s1_cmd_q       <= io_cpu_req_bits_cmd;
      s1_size_q      <= io_cpu_req_bits_size;
      s1_signed_q    <= io_cpu_req_bits_signed;
      s1_is_cached_q <= s0_is_cached;

      tag_meta_tbl[io_cpu_req_bits_tag] <= {
        s0_paddr[2:0], io_cpu_req_bits_size, io_cpu_req_bits_signed, (io_cpu_req_bits_cmd == M_XSC)
      };
    end else if ((amo_state == AMO_WAIT_RD) && cache_resp_valid) begin
      // Reuse s1_wdata_hold_q to hold computed AMO new value (saves 64 FFs!)
      amo_old_dword_q <= cache_resp_data;
      s1_wdata_hold_q <= shared_amo_new;
    end else if (s1_valid_q && !s1_retire && !s1_data_latched_q) begin
      s1_wdata_hold_q <= io_cpu_s1_data_data;
      s1_wmask_hold_q <= io_cpu_s1_data_mask;
    end

    if (flush_s1_accept) begin
      flush_tag_q <= s1_tag_q;
    end
  end

  // ==========================================================================
  // 3. Custom 5-Channel Coherent Cache Subsystem Instantiation
  // ==========================================================================
  wire        cache_in_valid  = (amo_state == AMO_ISSUE_RD) || (amo_state == AMO_ISSUE_WR) || norm_s1_valid;
  wire [2:0]  cache_in_opcode = (amo_state == AMO_ISSUE_RD) ? TL_A_GET :
                                (amo_state == AMO_ISSUE_WR) ? TL_A_PUT_PARTIAL_DATA :
                                (s1_is_write ? TL_A_PUT_PARTIAL_DATA : TL_A_GET);
  wire [6:0]  cache_in_source = s1_tag_q;
  wire [31:0] cache_in_addr   = s1_addr_q;
  wire [7:0]  cache_in_mask   = (amo_state == AMO_ISSUE_RD) ? 8'hFF :
                                (amo_state == AMO_ISSUE_WR) ? s1_wmask_hold_q :
                                (s1_is_write ? s1_wmask : 8'hFF);
  wire [63:0] cache_in_data   = (amo_state == AMO_ISSUE_WR) ? s1_wdata_hold_q : s1_wdata;

  wire        cache_d_out_ready = (amo_state == AMO_WAIT_RD) ? 1'b1 : !s2_hit_resp_valid_q;

  wire        cache_a_ready;
  wire [2:0]  cache_a_opcode;
  wire [2:0]  cache_a_param;
  wire [3:0]  cache_a_size;
  wire [3:0]  cache_a_source;
  wire [31:0] cache_a_address;
  wire [7:0]  cache_a_mask;
  wire [63:0] cache_a_data;

  wire        cache_d_valid;
  wire        cache_d_ready;

  cache_system_tl_top #(
    .TOTAL_SIZE    (TOTAL_SIZE),
    .ADDR_SIZE     (ADDR_SIZE),
    .DATA_SIZE     (DATA_SIZE),
    .SOURCE_WIDTH  (7),
    .DATA_ELEMENTS (DATA_ELEMENTS),
    .LATENCY       (LATENCY),
    .BOUND_SIZE    (BOUND_SIZE),
    .NUM_WAYS      (NUM_WAYS),
    .MSHR_SIZE     (MSHR_SIZE)
  ) u_cache_impl (
    .clk_h               (clock),
    .clk_l               (clock),
    .rst_n               (rst_n),
    .cfg_addr            (8'h0),
    .cfg_data_in         (32'h0),
    .cfg_data_out        (),
    .cfg_valid           (1'b0),
    .cfg_ready           (),
    .a_valid             (cache_in_valid),
    .a_ready             (cache_req_ready),
    .a_opcode            (cache_in_opcode),
    .a_param             (3'd0),
    .a_size              (4'd3),
    .a_source            (cache_in_source),
    .a_address           (cache_in_addr),
    .a_mask              (cache_in_mask),
    .a_data              (cache_in_data),
    .fast_can_s0         (cache_fast_can_s0),
    .s0_lookup_valid     (cache_s0_lookup_valid),
    .s0_lookup_read_data (cache_s0_lookup_read_data),
    .s0_lookup_addr      (s0_paddr),
    .s1_lookup_addr      (s1_addr_q),
    .s1_fast_hit         (cache_s1_fast_hit),
    .s1_fast_rdata       (cache_s1_fast_rdata),
    .s1_fast_commit      (cache_s1_fast_commit),
    .s1_fast_write       (cache_s1_fast_write),
    .s1_fast_wdata       (cache_s1_fast_wdata),
    .s1_fast_wmask       (cache_s1_fast_wmask),
    .stb_empty           (cache_stb_empty),
    .d_valid             (cache_resp_valid),
    .d_ready             (cache_d_out_ready),
    .d_opcode            (),
    .d_param             (),
    .d_size              (),
    .d_source            (cache_resp_source),
    .d_sink              (),
    .d_denied            (),
    .d_data              (cache_resp_data),
    .d_corrupt           (),
    .mem_a_valid         (cache_a_valid),
    .mem_a_ready         (cache_a_ready),
    .mem_a_opcode        (cache_a_opcode),
    .mem_a_param         (cache_a_param),
    .mem_a_size          (cache_a_size),
    .mem_a_source        (cache_a_source),
    .mem_a_address       (cache_a_address),
    .mem_a_mask          (cache_a_mask),
    .mem_a_data          (cache_a_data),
    .mem_b_valid         (auto_out_b_valid),
    .mem_b_ready         (auto_out_b_ready),
    .mem_b_param         (auto_out_b_bits_param),
    .mem_b_size          (auto_out_b_bits_size),
    .mem_b_source        (auto_out_b_bits_source),
    .mem_b_address       (auto_out_b_bits_address),
    .mem_c_valid         (auto_out_c_valid),
    .mem_c_ready         (auto_out_c_ready),
    .mem_c_opcode        (auto_out_c_bits_opcode),
    .mem_c_param         (auto_out_c_bits_param),
    .mem_c_size          (auto_out_c_bits_size),
    .mem_c_source        (auto_out_c_bits_source),
    .mem_c_address       (auto_out_c_bits_address),
    .mem_c_data          (auto_out_c_bits_data),
    .mem_d_valid         (cache_d_valid),
    .mem_d_ready         (cache_d_ready),
    .mem_d_opcode        (auto_out_d_bits_opcode),
    .mem_d_param         (auto_out_d_bits_param),
    .mem_d_size          (auto_out_d_bits_size),
    .mem_d_source        (auto_out_d_bits_source),
    .mem_d_sink          (auto_out_d_bits_sink),
    .mem_d_data          (auto_out_d_bits_data),
    .mem_e_valid         (auto_out_e_valid),
    .mem_e_ready         (auto_out_e_ready),
    .mem_e_sink          (auto_out_e_bits_sink),
    .mshr_empty          (cache_mshr_empty),
    .perf_miss           (perf_miss)
  );

  // ==========================================================================
  // 4. Downstream Channel A & D Multiplexing (MMIO [source=8] vs Cache [0..7])
  // ==========================================================================
  wire [7:0] mmio_size_mask      = get_tl_mask(s1_size_q, s1_addr_q[2:0]);
  wire [7:0] mmio_eff_write_mask = s1_wmask_hold_q & mmio_size_mask;
  wire [2:0] mmio_put_opcode     = (mmio_eff_write_mask == mmio_size_mask)
                                   ? TL_A_PUT_FULL_DATA : TL_A_PUT_PARTIAL_DATA;

  assign auto_out_a_valid        = mmio_fire_a ? 1'b1 : cache_a_valid;
  assign auto_out_a_bits_opcode  = mmio_fire_a ? (s1_is_write ? mmio_put_opcode : TL_A_GET)
                                               : cache_a_opcode;
  assign auto_out_a_bits_param   = mmio_fire_a ? 3'd0 : cache_a_param;
  assign auto_out_a_bits_size    = mmio_fire_a ? {2'b00, s1_size_q} : cache_a_size;
  assign auto_out_a_bits_source  = mmio_fire_a ? 4'd8 : cache_a_source;
  assign auto_out_a_bits_address = mmio_fire_a ? s1_addr_q : cache_a_address;
  assign auto_out_a_bits_mask    = mmio_fire_a ? (s1_is_write ? mmio_eff_write_mask : mmio_size_mask)
                                               : cache_a_mask;
  assign auto_out_a_bits_data    = mmio_fire_a ? s1_wdata_hold_q : cache_a_data;

  assign cache_a_ready           = !mmio_fire_a && auto_out_a_ready;

  assign cache_cpu_resp_valid    = (amo_state == AMO_WAIT_RD) ? 1'b0 : cache_resp_valid;
  wire   cache_cpu_resp_deliver  = !s2_hit_resp_valid_q && cache_cpu_resp_valid;
  assign flush_resp_deliver      = !s2_hit_resp_valid_q && !cache_cpu_resp_valid && flush_resp_q;

  assign cache_d_valid    = auto_out_d_valid && (auto_out_d_bits_source != 4'd8);
  assign auto_out_d_ready = (auto_out_d_bits_source == 4'd8) ? mmio_resp_can_deliver
                                                             : cache_d_ready;

  // ==========================================================================
  // 5. CPU Response Multiplexing & Data Formatting
  // ==========================================================================
  wire [6:0] resp_tag_mux =
      s2_hit_resp_valid_q    ? s2_hit_resp_tag_q :
      cache_cpu_resp_deliver ? cache_resp_source :
      flush_resp_deliver     ? flush_tag_q       :
                               s1_tag_q;

  wire [63:0] resp_raw_mux =
      s2_hit_resp_valid_q    ? s2_hit_resp_data_q :
      cache_cpu_resp_deliver ? ((amo_state == AMO_WAIT_WR) ? amo_old_dword_q : cache_resp_data) :
      flush_resp_deliver     ? 64'd0              :
      mmio_resp_fire         ? auto_out_d_bits_data :
                               64'd0;

  wire [6:0] tag_meta_rd = tag_meta_tbl[resp_tag_mux];
  wire [2:0] resp_addr_lo_mux = s2_hit_resp_valid_q ? s2_hit_resp_addr_lo_q : tag_meta_rd[6:4];
  wire [1:0] resp_size_mux    = s2_hit_resp_valid_q ? s2_hit_resp_size_q    : tag_meta_rd[3:2];
  wire       resp_signed_mux  = s2_hit_resp_valid_q ? s2_hit_resp_signed_q  : tag_meta_rd[1];
  wire       resp_sc_mux      = s2_hit_resp_valid_q ? s2_hit_resp_sc_q      : tag_meta_rd[0];

  assign io_cpu_resp_valid         = s2_hit_resp_valid_q || cache_cpu_resp_deliver ||
                                     flush_resp_deliver  || mmio_resp_fire || s1_early_store_ack;
  assign io_cpu_resp_bits_tag      = resp_tag_mux;
  assign io_cpu_resp_bits_data_raw = resp_raw_mux;
  assign io_cpu_resp_bits_data     = format_resp_data(
      resp_raw_mux,
      resp_addr_lo_mux,
      resp_size_mux,
      resp_signed_mux,
      resp_sc_mux
  );

  assign io_cpu_s2_nack       = 1'b0;
  assign io_cpu_replay_next   = 1'b0;
  assign io_cpu_ordered       = cache_mshr_empty && cache_stb_empty &&
                                !s1_valid_q && !s2_hit_resp_valid_q && fsm_both_idle;
  assign io_cpu_store_pending = 1'b0;
  assign io_cpu_perf_acquire  = perf_miss;

endmodule: l1_dcache_wrapper
