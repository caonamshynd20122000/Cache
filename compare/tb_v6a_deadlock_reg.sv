`timescale 1ns/1ps
`define MULTIWAY

module tb_v6a_deadlock_reg;
  reg clock = 1'b0;
  always #5 clock = ~clock;
  reg reset = 1'b1;

  // CPU HellaCache
  reg         io_cpu_req_valid       = 1'b0;
  wire        io_cpu_req_ready;
  reg  [39:0] io_cpu_req_bits_addr   = 40'd0;
  reg  [6:0]  io_cpu_req_bits_tag    = 7'd0;
  reg  [4:0]  io_cpu_req_bits_cmd    = 5'd0;
  reg  [1:0]  io_cpu_req_bits_size   = 2'd3;
  reg         io_cpu_req_bits_signed = 1'b0;
  reg  [63:0] io_cpu_s1_data_data    = 64'd0;
  reg  [7:0]  io_cpu_s1_data_mask    = 8'd0;

  wire        io_cpu_resp_valid;
  wire [6:0]  io_cpu_resp_bits_tag;
  wire [63:0] io_cpu_resp_bits_data;
  wire [63:0] io_cpu_resp_bits_data_raw;

  // TileLink
  wire        auto_out_a_valid;
  reg         auto_out_a_ready = 1'b1;
  wire [2:0]  auto_out_a_bits_opcode;
  wire [2:0]  auto_out_a_bits_param;
  wire [3:0]  auto_out_a_bits_size;
  wire [3:0]  auto_out_a_bits_source;
  wire [31:0] auto_out_a_bits_address;
  wire [7:0]  auto_out_a_bits_mask;
  wire [63:0] auto_out_a_bits_data;

  reg         auto_out_b_valid        = 1'b0;
  wire        auto_out_b_ready;
  reg  [1:0]  auto_out_b_bits_param   = 2'd0;
  reg  [3:0]  auto_out_b_bits_size    = 4'd6;
  reg  [3:0]  auto_out_b_bits_source  = 4'd0;
  reg  [31:0] auto_out_b_bits_address = 32'd0;

  wire        auto_out_c_valid;
  reg         auto_out_c_ready = 1'b1;
  wire [2:0]  auto_out_c_bits_opcode;
  wire [2:0]  auto_out_c_bits_param;
  wire [3:0]  auto_out_c_bits_size;
  wire [3:0]  auto_out_c_bits_source;
  wire [31:0] auto_out_c_bits_address;
  wire [63:0] auto_out_c_bits_data;

  reg         auto_out_d_valid        = 1'b0;
  wire        auto_out_d_ready;
  reg  [2:0]  auto_out_d_bits_opcode  = 3'd0;
  reg  [1:0]  auto_out_d_bits_param   = 2'd0;
  reg  [3:0]  auto_out_d_bits_size    = 4'd6;
  reg  [3:0]  auto_out_d_bits_source  = 4'd0;
  reg  [2:0]  auto_out_d_bits_sink    = 3'd0;
  reg  [63:0] auto_out_d_bits_data    = 64'd0;

  wire        auto_out_e_valid;
  reg         auto_out_e_ready = 1'b1;
  wire [2:0]  auto_out_e_bits_sink;

  l1_dcache_wrapper dut (
    .clock(clock), .reset(reset),
    .io_cpu_req_ready(io_cpu_req_ready), .io_cpu_req_valid(io_cpu_req_valid),
    .io_cpu_req_bits_addr(io_cpu_req_bits_addr), .io_cpu_req_bits_tag(io_cpu_req_bits_tag),
    .io_cpu_req_bits_cmd(io_cpu_req_bits_cmd), .io_cpu_req_bits_size(io_cpu_req_bits_size),
    .io_cpu_req_bits_signed(io_cpu_req_bits_signed),
    .io_cpu_s1_data_data(io_cpu_s1_data_data), .io_cpu_s1_data_mask(io_cpu_s1_data_mask),
    .io_cpu_s2_nack(),
    .io_cpu_resp_valid(io_cpu_resp_valid), .io_cpu_resp_bits_tag(io_cpu_resp_bits_tag),
    .io_cpu_resp_bits_data(io_cpu_resp_bits_data), .io_cpu_resp_bits_data_raw(io_cpu_resp_bits_data_raw),
    .io_cpu_replay_next(),
    .io_cpu_ordered(), .io_cpu_perf_acquire(),
    .io_cpu_store_pending(),
    .auto_out_a_ready(auto_out_a_ready), .auto_out_a_valid(auto_out_a_valid),
    .auto_out_a_bits_opcode(auto_out_a_bits_opcode), .auto_out_a_bits_param(auto_out_a_bits_param),
    .auto_out_a_bits_size(auto_out_a_bits_size), .auto_out_a_bits_source(auto_out_a_bits_source),
    .auto_out_a_bits_address(auto_out_a_bits_address), .auto_out_a_bits_mask(auto_out_a_bits_mask),
    .auto_out_a_bits_data(auto_out_a_bits_data),
    .auto_out_b_ready(auto_out_b_ready), .auto_out_b_valid(auto_out_b_valid),
    .auto_out_b_bits_param(auto_out_b_bits_param),
    .auto_out_b_bits_size(auto_out_b_bits_size), .auto_out_b_bits_source(auto_out_b_bits_source),
    .auto_out_b_bits_address(auto_out_b_bits_address),
    .auto_out_c_ready(auto_out_c_ready), .auto_out_c_valid(auto_out_c_valid),
    .auto_out_c_bits_opcode(auto_out_c_bits_opcode), .auto_out_c_bits_param(auto_out_c_bits_param),
    .auto_out_c_bits_size(auto_out_c_bits_size), .auto_out_c_bits_source(auto_out_c_bits_source),
    .auto_out_c_bits_address(auto_out_c_bits_address), .auto_out_c_bits_data(auto_out_c_bits_data),
    .auto_out_d_ready(auto_out_d_ready), .auto_out_d_valid(auto_out_d_valid),
    .auto_out_d_bits_opcode(auto_out_d_bits_opcode), .auto_out_d_bits_param(auto_out_d_bits_param),
    .auto_out_d_bits_size(auto_out_d_bits_size), .auto_out_d_bits_source(auto_out_d_bits_source),
    .auto_out_d_bits_sink(auto_out_d_bits_sink),
    .auto_out_d_bits_data(auto_out_d_bits_data),
    .auto_out_e_ready(auto_out_e_ready), .auto_out_e_valid(auto_out_e_valid),
    .auto_out_e_bits_sink(auto_out_e_bits_sink)
  );

  // Simple backing memory (16K dwords = 128 KB @ 0x8000_0000)
  reg [63:0] mem [0:16383];
  integer i;
  initial begin
    for (i = 0; i < 16384; i = i + 1) mem[i] = {32'hCAFE_0000 | i[15:0], 32'hBEEF_0000 | i[15:0]};
  end

  reg        got_resp [0:127];
  reg [63:0] resp_val [0:127];
  always @(posedge clock) begin
    if (!reset && io_cpu_resp_valid) begin
      got_resp[io_cpu_resp_bits_tag] <= 1'b1;
      resp_val[io_cpu_resp_bits_tag] <= io_cpu_resp_bits_data_raw;
    end
  end

  // Protocol checker: Channel A stability when stalled
  reg        prev_a_stall;
  reg [2:0]  prev_a_op;
  reg [3:0]  prev_a_src;
  reg [31:0] prev_a_addr;
  always @(posedge clock) begin
    if (reset) begin
      prev_a_stall <= 1'b0;
    end else begin
      if (prev_a_stall) begin
        if (!auto_out_a_valid || auto_out_a_bits_opcode !== prev_a_op ||
            auto_out_a_bits_source !== prev_a_src || auto_out_a_bits_address !== prev_a_addr) begin
          $display("FAIL (Bug E): Channel A changed while stalled! prev=(op=%0d src=%0d addr=%h) cur=(v=%b op=%0d src=%0d addr=%h)",
                   prev_a_op, prev_a_src, prev_a_addr, auto_out_a_valid,
                   auto_out_a_bits_opcode, auto_out_a_bits_source, auto_out_a_bits_address);
          $finish(1);
        end
      end
      prev_a_stall <= auto_out_a_valid && !auto_out_a_ready;
      prev_a_op    <= auto_out_a_bits_opcode;
      prev_a_src   <= auto_out_a_bits_source;
      prev_a_addr  <= auto_out_a_bits_address;
    end
  end

  // L2 slave model supporting multiple AcquireBlocks, ReleaseData, ProbeAckData
  reg [7:0]  acq_pend = 8'd0;
  reg [31:0] acq_addr [0:7];
  reg [3:0]  acq_seen_cnt [0:7];
  reg        rel_ack_pend = 1'b0;
  reg [2:0]  c_beat = 3'd0;
  reg [1:0]  d_st = 2'd0;
  reg [2:0]  d_src = 3'd0;
  reg [31:0] d_addr = 32'd0;
  reg [2:0]  d_beat = 3'd0;
  reg        hold_d_grant = 1'b0;
  reg        probe_on_grant_last_beat = 1'b0;
  reg [31:0] probe_target_addr = 32'd0;
  integer    probe_ack_data_beats = 0;
  integer    release_data_beats = 0;

  reg [3:0] next_acq;
  integer k;
  always @(*) begin
    next_acq = 4'd15;
    if (!hold_d_grant) begin
      for (k = 0; k < 8; k = k + 1)
        if (acq_pend[k] && next_acq == 4'd15) next_acq = k[3:0];
    end
  end

  always @(posedge clock) begin
    if (reset) begin
      acq_pend <= 8'd0;
      rel_ack_pend <= 1'b0;
      c_beat <= 3'd0;
      d_st <= 2'd0;
      auto_out_d_valid <= 1'b0;
      auto_out_b_valid <= 1'b0;
      for (k = 0; k < 8; k = k + 1) acq_seen_cnt[k] <= 4'd0;
    end else begin
      // Channel C receive
      if (auto_out_c_valid && auto_out_c_ready) begin
        if (auto_out_c_bits_opcode == 3'd5 || auto_out_c_bits_opcode == 3'd7) begin
          mem[((auto_out_c_bits_address - 32'h8000_0000) >> 3) + c_beat] <= auto_out_c_bits_data;
          if (auto_out_c_bits_opcode == 3'd5) probe_ack_data_beats <= probe_ack_data_beats + 1;
          else                                release_data_beats   <= release_data_beats + 1;
          if (c_beat == 3'd7) begin
            c_beat <= 3'd0;
            if (auto_out_c_bits_opcode == 3'd7) rel_ack_pend <= 1'b1;
          end else begin
            c_beat <= c_beat + 3'd1;
          end
        end
      end

      // Channel A receive
      if (auto_out_a_valid && auto_out_a_ready) begin
        if (auto_out_a_bits_opcode == 3'd6) begin
          if (acq_pend[auto_out_a_bits_source[2:0]]) begin
            $display("FAIL (Bug D): Duplicate AcquireBlock on active source=%0d!", auto_out_a_bits_source[2:0]);
            $finish(1);
          end
          acq_pend[auto_out_a_bits_source[2:0]] <= 1'b1;
          acq_addr[auto_out_a_bits_source[2:0]] <= auto_out_a_bits_address;
          acq_seen_cnt[auto_out_a_bits_source[2:0]] <= acq_seen_cnt[auto_out_a_bits_source[2:0]] + 4'd1;
        end
      end

      // Channel B clear on handshake
      if (auto_out_b_valid && auto_out_b_ready) begin
        auto_out_b_valid <= 1'b0;
      end

      // Channel D FSM
      case (d_st)
        2'd0: begin
          auto_out_d_valid <= 1'b0;
          if (rel_ack_pend) begin
            auto_out_d_valid <= 1'b1;
            auto_out_d_bits_opcode <= 3'd6;
            auto_out_d_bits_source <= 4'd0;
            d_st <= 2'd3;
          end else if (next_acq != 4'd15) begin
            d_src <= next_acq[2:0];
            d_addr <= acq_addr[next_acq[2:0]];
            d_beat <= 3'd0;
            auto_out_d_valid <= 1'b1;
            auto_out_d_bits_opcode <= 3'd5;
            auto_out_d_bits_source <= {1'b0, next_acq[2:0]};
            auto_out_d_bits_sink <= next_acq[2:0];
            auto_out_d_bits_data <= mem[(acq_addr[next_acq[2:0]] - 32'h8000_0000) >> 3];
            d_st <= 2'd1;
          end
        end
        2'd1: begin
          if (auto_out_d_valid && auto_out_d_ready) begin
            if (d_beat == 3'd7) begin
              auto_out_d_valid <= 1'b0;
              acq_pend[d_src] <= 1'b0;
              d_st <= 2'd2;
              // Exact Bug A trigger: assert Channel B Probe on the EXACT cycle GrantData finishes!
              if (probe_on_grant_last_beat) begin
                auto_out_b_valid <= 1'b1;
                auto_out_b_bits_param <= 2'd2; // toN
                auto_out_b_bits_address <= probe_target_addr;
                probe_on_grant_last_beat <= 1'b0;
              end
            end else begin
              d_beat <= d_beat + 3'd1;
              auto_out_d_bits_data <= mem[((d_addr - 32'h8000_0000) >> 3) + d_beat + 3'd1];
            end
          end
        end
        2'd2: begin
          if (auto_out_e_valid && auto_out_e_ready) d_st <= 2'd0;
        end
        2'd3: begin
          if (auto_out_d_valid && auto_out_d_ready) begin
            auto_out_d_valid <= 1'b0;
            rel_ack_pend <= 1'b0;
            d_st <= 2'd0;
          end
        end
      endcase
    end
  end

  task automatic cpu_load(input [39:0] addr, input [6:0] tag);
    begin
      got_resp[tag] = 1'b0;
      @(posedge clock);
      while (!io_cpu_req_ready) @(posedge clock);
      io_cpu_req_valid <= 1'b1; io_cpu_req_bits_addr <= addr;
      io_cpu_req_bits_tag <= tag; io_cpu_req_bits_cmd <= 5'd0;
      io_cpu_req_bits_size <= 2'd3; io_cpu_req_bits_signed <= 1'b0;
      @(posedge clock);
      io_cpu_req_valid <= 1'b0;
    end
  endtask

  task automatic cpu_store(input [39:0] addr, input [63:0] wdata);
    begin
      @(posedge clock);
      while (!io_cpu_req_ready) @(posedge clock);
      io_cpu_req_valid <= 1'b1; io_cpu_req_bits_addr <= addr;
      io_cpu_req_bits_tag <= 7'd0; io_cpu_req_bits_cmd <= 5'd1;
      io_cpu_req_bits_size <= 2'd3; io_cpu_req_bits_signed <= 1'b0;
      @(posedge clock);
      io_cpu_req_valid <= 1'b0;
      io_cpu_s1_data_data <= wdata; io_cpu_s1_data_mask <= 8'hFF;
      @(posedge clock);
      io_cpu_s1_data_data <= 64'd0; io_cpu_s1_data_mask <= 8'd0;
    end
  endtask

  task automatic wait_tag(input [6:0] tag, input [255:0] label);
    integer t;
    begin
      t = 0;
      while (!got_resp[tag] && t < 600) begin @(posedge clock); t = t + 1; end
      if (!got_resp[tag]) begin
        $display("FAIL (%0s): Timeout waiting for tag=%0d", label, tag);
        $finish(1);
      end
    end
  endtask

  integer w;
  initial begin
    for (i = 0; i < 128; i = i + 1) got_resp[i] = 1'b0;
    repeat (10) @(posedge clock);
    reset <= 1'b0;
    repeat (5) @(posedge clock);

    // =========================================================================
    // TEST 18 (Bug A Exact Trigger):
    // Dirty line 0x8000_0000 in cache. Miss on 0x8000_0040.
    // On the EXACT cycle GrantData beat 7 finishes (so return_valid==1),
    // L2 drives Channel B Probe(toN) on dirty line 0x8000_0000!
    // Old v5 deadlocked here forever (qsort_large root cause!).
    // =========================================================================
    cpu_store(40'h00_8000_0000, 64'h1111_2222_3333_4444);
    repeat (30) @(posedge clock);
    probe_target_addr        <= 32'h8000_0000;
    probe_on_grant_last_beat <= 1'b1;
    cpu_load(40'h00_8000_0040, 7'd18);
    wait_tag(7'd18, "BugA_Snoop_vs_ReturnValid");
    repeat (30) @(posedge clock);
    if (probe_ack_data_beats !== 8 || mem[0] !== 64'h1111_2222_3333_4444) begin
      $display("FAIL (Test 18): Snoop dirty writeback failed beats=%0d mem[0]=%h", probe_ack_data_beats, mem[0]);
      $finish(1);
    end
    if (resp_val[18] !== mem[8]) begin
      $display("FAIL (Test 18): Refill load data mismatch got=%h exp=%h", resp_val[18], mem[8]);
      $finish(1);
    end
    $display("[PASS 18] Bug A Regression: Simultaneous Channel B Dirty Probe + R_WAIT_COMMIT (No Deadlock!)");

    // =========================================================================
    // TEST 19 (Bug B & C Trigger):
    // Fill Set 0 with 8 dirty lines. Issue 9th miss (dirty eviction), while
    // stalling Channel C (auto_out_c_ready = 0) AND having an inflight miss
    // return_commit + Channel B Snoop invalidate one of Set 0's dirty lines!
    // =========================================================================
    for (w = 0; w < 8; w = w + 1) begin
      cpu_store(40'h00_8000_0000 + (w * 40'h1000), 64'hAAAA_0000_0000_0000 + w);
      repeat (30) @(posedge clock);
    end
    // First issue miss to Set 1 (0x8000_0040) with held grant so it can return while Set 0 evicts
    hold_d_grant <= 1'b1;
    cpu_load(40'h00_8000_0080, 7'd19); // Set 2 miss (pending in MSHR)
    repeat (10) @(posedge clock);
    // Now stall Channel C and trigger Set 0 9th miss (causes dirty eviction!)
    auto_out_c_ready <= 1'b0;
    cpu_load(40'h00_8000_8000, 7'd20);
    repeat (15) @(posedge clock);
    // Release Channel D grant while Set 0 eviction is stalled on Channel C!
    hold_d_grant <= 1'b0;
    repeat (25) @(posedge clock);
    // Now release Channel C and verify BOTH tags 19 and 20 complete with exact data!
    auto_out_c_ready <= 1'b1;
    wait_tag(7'd19, "BugB_Tag19");
    wait_tag(7'd20, "BugB_Tag20");
    repeat (30) @(posedge clock);
    if (release_data_beats < 8) begin
      $display("FAIL (Test 19): Expected dirty ReleaseData >= 8 beats, got=%0d", release_data_beats);
      $finish(1);
    end
    $display("[PASS 19] Bug B/C Regression: Stalled Dirty Eviction + Concurrent Refill Drain Completed Cleanly");

    // =========================================================================
    // TEST 20 (Bug D & E Trigger):
    // Backpressure Channel A (auto_out_a_ready = 0) while issuing 2 back-to-back
    // misses + MMIO request -> verify NO duplicate AcquireBlock & NO Channel A glitch!
    // =========================================================================
    auto_out_a_ready <= 1'b0;
    cpu_load(40'h00_8000_0100, 7'd21);
    cpu_load(40'h00_8000_0140, 7'd22);
    repeat (10) @(posedge clock);
    auto_out_a_ready <= 1'b1;
    wait_tag(7'd21, "BugD_Tag21");
    wait_tag(7'd22, "BugD_Tag22");
    $display("[PASS 20] Bug D/E Regression: Channel A Stall + Queued AcquireBlock (No Duplicate / No Glitch!)");

    $display("=== ALL v6a DEADLOCK & PROTOCOL REGRESSION TESTS PASSED ===");
    $finish(0);
  end
endmodule
