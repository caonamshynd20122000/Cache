// ============================================================================
// File: tl_mshr.sv
// Module: tl_mshr
// Description: Non-Blocking Miss Status Holding Register (MSHR) Array (v6a)
// Architecture:
//   - 8-entry associative MSHR table supporting Hit-under-Miss & Miss-under-Miss
//   - Linked-list same-line Miss Coalescing against finalized in-flight misses
//   - Payload/data tables mapped to Distributed LUTRAM (no async reset)
//   - Exposes pend_ways_mask[NUM_WAYS-1:0] for current set (replaces 512-FF
//     pending_fill_reg in tag_array)
// ============================================================================

`timescale 1ns / 100ps

`ifndef CFG_MSHR_SIZE
    `define CFG_MSHR_SIZE 8
`endif

`ifndef CFG_LINE_OFFSET_BITS
    `define CFG_LINE_OFFSET_BITS 6
`endif

`ifndef CFG_NUM_WAYS
    `define CFG_NUM_WAYS 8
`endif

module tl_mshr
  import tl_pkg::*;
#(
  parameter MSHR_SIZE        = `CFG_MSHR_SIZE,
  parameter ADDR_SIZE        = tl_pkg::TL_ADDR_WIDTH,
  parameter DATA_SIZE        = tl_pkg::TL_DATA_WIDTH,
  parameter SOURCE_WIDTH     = tl_pkg::CPU_TAG_WIDTH,      // 7-bit CPU tag width
  parameter LINE_OFFSET_BITS = `CFG_LINE_OFFSET_BITS,
  parameter NUM_WAYS         = `CFG_NUM_WAYS,

  localparam LINE_ADDR_WIDTH = ADDR_SIZE - LINE_OFFSET_BITS,
  localparam MSHR_ADDR_WIDTH = $clog2(MSHR_SIZE),
  localparam WAY_WIDTH       = (NUM_WAYS > 1) ? $clog2(NUM_WAYS) : 1
) (
  input  wire                           clk,
  input  wire                           rst_n,

  // ==========================================================================
  // 1. ALLOCATION INTERFACE (Front-End Pipeline Entry)
  // ==========================================================================
  input  wire                           alloc_valid,
  input  wire                           alloc_rw,
  input  wire [ADDR_SIZE-1:0]           alloc_addr,
  input  wire [SOURCE_WIDTH-1:0]        alloc_source,
  input  wire [2:0]                     alloc_opcode,
  input  wire [(DATA_SIZE/8)-1:0]       alloc_byteen,
  input  wire [DATA_SIZE-1:0]           alloc_data,

  output wire                           alloc_ready,
  output wire [MSHR_ADDR_WIDTH-1:0]     alloc_id,
  output wire                           alloc_match,
  output wire [MSHR_ADDR_WIDTH-1:0]     alloc_match_id,

  // ==========================================================================
  // 2. IN-FLIGHT CAM LOOKUP & FINALIZE INTERFACE (Tag Compare Stage)
  // ==========================================================================
  input  wire [ADDR_SIZE-1:0]           lookup_addr,     // Address currently in STATE_COMPARE
  output wire                           lookup_match,    // 1: Matches an already finalized in-flight miss
  output wire [MSHR_ADDR_WIDTH-1:0]     lookup_match_id, // Tail MSHR index to link behind

  input  wire [5:0]                     pend_check_set,     // Set index for tag_array pending way mask
  output reg  [NUM_WAYS-1:0]            pend_ways_mask,     // Per-set ways reserved by in-flight primary MSHRs
  output reg  [NUM_WAYS-1:0]            all_pend_ways_mask, // Global ways reserved across all 64 sets (Way-Shutdown guard)

  input  wire                           fin_valid,
  input  wire [MSHR_ADDR_WIDTH-1:0]     fin_id,
  input  wire                           fin_is_hit,
  input  wire                           fin_is_coalesced,
  input  wire [MSHR_ADDR_WIDTH-1:0]     fin_prev_id,
  input  wire [WAY_WIDTH-1:0]           fin_way,         // Allocated victim way for primary miss

  // ==========================================================================
  // 3. REFILL ISSUE QUEUE INTERFACE (Drives L2 AcquireBlock)
  // ==========================================================================
  output wire                           issue_valid,
  input  wire                           issue_ready,
  output wire [MSHR_ADDR_WIDTH-1:0]     issue_id,
  output wire [ADDR_SIZE-1:0]           issue_addr,
  output wire [WAY_WIDTH-1:0]           issue_way,

  // ==========================================================================
  // 4. MEMORY FILL COMPLETION INTERFACE
  // ==========================================================================
  input  wire                           fill_valid,
  input  wire [MSHR_ADDR_WIDTH-1:0]     fill_id,
  output wire [ADDR_SIZE-1:0]           fill_addr,
  output wire [WAY_WIDTH-1:0]           fill_way,

  // ==========================================================================
  // 5. DEQUEUE / REPLAY INTERFACE (Drains Head + Coalesced Chain)
  // ==========================================================================
  output reg                            deq_valid,
  output reg                            deq_rw,
  input  wire                           deq_ready,
  output reg  [SOURCE_WIDTH-1:0]        deq_source,
  output reg  [2:0]                     deq_opcode,
  output reg  [ADDR_SIZE-1:0]           deq_addr,
  output reg  [(DATA_SIZE/8)-1:0]       deq_byteen,
  output reg  [DATA_SIZE-1:0]           deq_data,
  output reg  [WAY_WIDTH-1:0]           deq_way,
  output reg  [MSHR_ADDR_WIDTH-1:0]     deq_id,
  output wire                           deq_has_next,

  // ==========================================================================
  // Status Outputs
  // ==========================================================================
  output wire                           empty,
  output wire                           full
);

  // ==========================================================================
  // Internal MSHR Control FFs (Resettable: 48 FFs total)
  // ==========================================================================
  reg [MSHR_SIZE-1:0]         valid_table;
  reg [MSHR_SIZE-1:0]         in_flight_table;
  reg [MSHR_SIZE-1:0]         need_issue_table;
  reg [MSHR_SIZE-1:0]         next_table;
  reg [MSHR_SIZE-1:0]         is_primary_table;

  reg [MSHR_ADDR_WIDTH-1:0]   deq_ptr_q, deq_ptr_d;
  reg [WAY_WIDTH-1:0]         deq_way_q, deq_way_d;
  reg                         deq_active_q, deq_active_d;
  reg                         just_allocated_q;

  // ==========================================================================
  // CAM & Pointer FFs (No Async Reset -> minimal LUT overhead)
  // ==========================================================================
  reg [LINE_ADDR_WIDTH-1:0]   line_addr_table [0:MSHR_SIZE-1]; // 8 x 26 = 208 FFs
  reg [WAY_WIDTH-1:0]         way_table       [0:MSHR_SIZE-1]; // 8 x 3  =  24 FFs
  reg [MSHR_ADDR_WIDTH-1:0]   next_index      [0:MSHR_SIZE-1]; // 8 x 3  =  24 FFs

  // ==========================================================================
  // Payload & Data Tables -> Distributed LUTRAM (No Async Reset, 1W + 1R)
  // Packed payload: {rw(1), source(7), opcode(3), byteen(8), addr_lo(6)} = 25 bits
  // ==========================================================================
  localparam PAYLOAD_W = 1 + SOURCE_WIDTH + 3 + (DATA_SIZE/8) + LINE_OFFSET_BITS;

  (* ram_style = "distributed" *) reg [DATA_SIZE-1:0] data_ram    [0:MSHR_SIZE-1];
  (* ram_style = "distributed" *) reg [PAYLOAD_W-1:0] payload_ram [0:MSHR_SIZE-1];

  integer init_k;
  initial begin
    for (init_k = 0; init_k < MSHR_SIZE; init_k = init_k + 1) begin
      line_addr_table[init_k] = '0;
      way_table[init_k]       = '0;
      next_index[init_k]      = '0;
      data_ram[init_k]        = '0;
      payload_ram[init_k]     = '0;
    end
  end

  // Unused legacy alloc_match outputs tied cleanly (saves 8x26b dead CAM comparators)
  assign alloc_match    = 1'b0;
  assign alloc_match_id = '0;

  // ==========================================================================
  // Logic 1: Associative CAM Matching Against Finalized In-Flight Misses
  // ==========================================================================
  wire [LINE_ADDR_WIDTH-1:0] compare_line_addr = lookup_addr[ADDR_SIZE-1 : LINE_OFFSET_BITS];
  wire [MSHR_SIZE-1:0]       lookup_matches;

  genvar i;
  generate
    for (i = 0; i < MSHR_SIZE; i = i + 1) begin : g_cam_matches
      assign lookup_matches[i] = valid_table[i] && in_flight_table[i] &&
                                 (line_addr_table[i] == compare_line_addr);
    end
  endgenerate

  wire [MSHR_SIZE-1:0] lookup_tail_cand = lookup_matches & ~next_table;

  priority_encoder #(
    .WIDTH        (MSHR_SIZE),
    .LSB_PRIORITY ("HIGH")
  ) u_lookup_tail_enc (
    .input_unencoded  (lookup_tail_cand),
    .output_valid     (lookup_match),
    .output_encoded   (lookup_match_id),
    .output_unencoded ()
  );

  // Pending-fill way masks (per-set for tag_array + global across all 64 sets for way_shutdown_ctrl)
  integer pm;
  always_comb begin
    pend_ways_mask     = {NUM_WAYS{1'b0}};
    all_pend_ways_mask = {NUM_WAYS{1'b0}};
    for (pm = 0; pm < MSHR_SIZE; pm = pm + 1) begin
      if (valid_table[pm] && in_flight_table[pm] && is_primary_table[pm]) begin
        all_pend_ways_mask[way_table[pm]] = 1'b1;
        if (line_addr_table[pm][5:0] == pend_check_set) begin
          pend_ways_mask[way_table[pm]] = 1'b1;
        end
      end
    end
  end

  // ==========================================================================
  // Logic 2: Free Slot Encoder
  // ==========================================================================
  wire [MSHR_SIZE-1:0]       free_slots = ~valid_table;
  wire                       free_slot_exists;
  wire [MSHR_ADDR_WIDTH-1:0] next_free_id;

  priority_encoder #(
    .WIDTH        (MSHR_SIZE),
    .LSB_PRIORITY ("HIGH")
  ) free_slot_encoder (
    .input_unencoded  (free_slots),
    .output_valid     (free_slot_exists),
    .output_encoded   (next_free_id),
    .output_unencoded ()
  );

  assign alloc_ready = free_slot_exists;
  assign alloc_id    = next_free_id;
  assign full        = &valid_table;
  assign empty       = ~(|valid_table);

  // ==========================================================================
  // Logic 3: Primary Miss Refill Issue Encoder (0-Cycle Clean Bypass)
  // ==========================================================================
  wire                       raw_issue_valid;
  wire [MSHR_ADDR_WIDTH-1:0] raw_issue_id;

  priority_encoder #(
    .WIDTH        (MSHR_SIZE),
    .LSB_PRIORITY ("HIGH")
  ) issue_encoder (
    .input_unencoded  (need_issue_table),
    .output_valid     (raw_issue_valid),
    .output_encoded   (raw_issue_id),
    .output_unencoded ()
  );

  wire fin_clean_primary = fin_valid && !fin_is_hit && !fin_is_coalesced && just_allocated_q;
  wire issue_bypass_en   = !raw_issue_valid && fin_clean_primary;

  assign issue_valid = raw_issue_valid || fin_clean_primary;
  assign issue_id    = raw_issue_valid ? raw_issue_id            : fin_id;
  assign issue_addr  = {line_addr_table[issue_id], {LINE_OFFSET_BITS{1'b0}}};
  assign issue_way   = raw_issue_valid ? way_table[raw_issue_id] : fin_way;

  assign fill_addr   = {line_addr_table[fill_id], {LINE_OFFSET_BITS{1'b0}}};
  assign fill_way    = way_table[fill_id];

  // ==========================================================================
  // Logic 4: Sequential Dequeue Engine (Drains Head + Linked-List Chain)
  // ==========================================================================
  wire alloc_fire = alloc_valid && alloc_ready;
  wire deq_fire   = deq_valid   && deq_ready;

  wire [PAYLOAD_W-1:0] deq_payload_rd = payload_ram[deq_ptr_q];
  wire [DATA_SIZE-1:0] deq_data_rd    = data_ram[deq_ptr_q];

  always_comb begin
    deq_ptr_d    = deq_ptr_q;
    deq_way_d    = deq_way_q;
    deq_active_d = deq_active_q;
    deq_valid    = deq_active_q;

    deq_id       = deq_ptr_q;
    {deq_rw, deq_source, deq_opcode, deq_byteen} = deq_payload_rd[PAYLOAD_W-1 : LINE_OFFSET_BITS];
    deq_addr     = {line_addr_table[deq_ptr_q], deq_payload_rd[LINE_OFFSET_BITS-1 : 0]};
    deq_data     = deq_data_rd;
    deq_way      = deq_way_q;

    if (fill_valid) begin
      deq_active_d = 1'b1;
      deq_ptr_d    = fill_id;
      deq_way_d    = way_table[fill_id];
    end else if (deq_fire) begin
      if (next_table[deq_ptr_q]) begin
        deq_ptr_d    = next_index[deq_ptr_q];
        deq_active_d = 1'b1;
      end else begin
        deq_active_d = 1'b0;
      end
    end
  end

  assign deq_has_next = deq_valid && next_table[deq_ptr_q];

  // ==========================================================================
  // Synchronous LUTRAM Writes (No Async Reset -> RAM32M / RAM16X1D Inference)
  // ==========================================================================
  wire [PAYLOAD_W-1:0] alloc_payload_in = {
    alloc_rw, alloc_source, alloc_opcode, alloc_byteen, alloc_addr[LINE_OFFSET_BITS-1:0]
  };

  always_ff @(posedge clk) begin
    if (alloc_fire) begin
      data_ram[alloc_id]        <= alloc_data;
      payload_ram[alloc_id]     <= alloc_payload_in;
      line_addr_table[alloc_id] <= alloc_addr[ADDR_SIZE-1 : LINE_OFFSET_BITS];
    end
    if (fin_valid) begin
      if (fin_is_coalesced) begin
        next_index[fin_prev_id] <= fin_id;
      end else if (!fin_is_hit) begin
        way_table[fin_id] <= fin_way;
      end
    end
  end

  // ==========================================================================
  // Control & State FFs (Async Reset Only on Minimal State Bits)
  // ==========================================================================
  integer k;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      valid_table      <= '0;
      in_flight_table  <= '0;
      need_issue_table <= '0;
      next_table       <= '0;
      is_primary_table <= '0;
      deq_ptr_q        <= '0;
      deq_way_q        <= '0;
      deq_active_q     <= 1'b0;
      just_allocated_q <= 1'b0;
    end else begin
      deq_ptr_q        <= deq_ptr_d;
      deq_way_q        <= deq_way_d;
      deq_active_q     <= deq_active_d;
      just_allocated_q <= alloc_fire;

      // 1. ALLOCATION
      if (alloc_fire) begin
        valid_table[alloc_id]      <= 1'b1;
        in_flight_table[alloc_id]  <= 1'b0;
        need_issue_table[alloc_id] <= 1'b0;
        next_table[alloc_id]       <= 1'b0;
        is_primary_table[alloc_id] <= 1'b0;
      end

      // 2. ISSUE TO L2 CHANNEL A ENGINE
      if (raw_issue_valid && issue_ready) begin
        need_issue_table[raw_issue_id] <= 1'b0;
      end

      // 3. FINALIZE FROM TAG COMPARE
      if (fin_valid) begin
        if (fin_is_hit) begin
          valid_table[fin_id]      <= 1'b0;
          in_flight_table[fin_id]  <= 1'b0;
          need_issue_table[fin_id] <= 1'b0;
          is_primary_table[fin_id] <= 1'b0;
        end else if (fin_is_coalesced) begin
          in_flight_table[fin_id]  <= 1'b1;
          need_issue_table[fin_id] <= 1'b0;
          is_primary_table[fin_id] <= 1'b0;
          next_table[fin_prev_id]  <= 1'b1;
        end else begin
          in_flight_table[fin_id]  <= 1'b1;
          need_issue_table[fin_id] <= !(issue_bypass_en && issue_ready);
          is_primary_table[fin_id] <= 1'b1;
        end
      end

      // 4. FILL COMMIT: Stop coalescing new misses onto a chain now draining
      if (fill_valid) begin
        is_primary_table[fill_id] <= 1'b0;
        for (k = 0; k < MSHR_SIZE; k = k + 1) begin
          if (valid_table[k] && in_flight_table[k] &&
              (line_addr_table[k] == line_addr_table[fill_id])) begin
            in_flight_table[k] <= 1'b0;
          end
        end
      end

      // 5. DEQUEUE COMPLETE
      if (deq_fire) begin
        valid_table[deq_id]      <= 1'b0;
        in_flight_table[deq_id]  <= 1'b0;
        next_table[deq_id]       <= 1'b0;
        is_primary_table[deq_id] <= 1'b0;
      end
    end
  end

endmodule: tl_mshr
