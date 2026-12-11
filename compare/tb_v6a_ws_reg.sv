`timescale 1ns/1ps
`define MULTIWAY

// ============================================================================
// Standalone Regression Testbench for v6a_ws (Dynamic Way-Shutdown / atd_dirty)
//   Test 21: Small Working Set (2 lines) -> Shutdown 8 -> 2 Ways (way_sleep=8'hFC)
//   Test 22: Dirty-Flush Guard -> 0 ReleaseData Flushes, Defer Dirty, Snoop Clean -> Sleep
//   Test 23: Wakeup 2 -> 8 Ways + Exact 2-Cycle RAMB36E2 Wakeup Verification
//   Test 24: Streaming Detection -> Target 4 Ways (way_sleep=8'hF0)
//   Test 25: 8 MSHRs Full Across Epoch Boundary + Global Pending-Way Guard + Snoop
// ============================================================================
module tb_v6a_ws_reg;
  reg clock = 1'b0;
  always #5 clock = ~clock;
  reg reset = 1'b1;

  // CPU HellaCache interface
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
  wire        io_cpu_perf_acquire;

  // TileLink-C interface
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
  reg  [1:0]  auto_out_b_bits_param   = 2'd2; // toN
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
    .io_cpu_ordered(), .io_cpu_perf_acquire(io_cpu_perf_acquire),
    .io_cpu_store_pending(),
    .auto_out_a_ready(auto_out_a_ready), .auto_out_a_valid(auto_out_a_valid),
    .auto_out_a_bits_opcode(auto_out_a_bits_opcode), .auto_out_a_bits_param(auto_out_a_bits_param),
    .auto_out_a_bits_size(auto_out_a_bits_size), .auto_out_a_bits_source(auto_out_a_bits_source),
    .auto_out_a_bits_address(auto_out_a_bits_address), .auto_out_a_bits_mask(auto_out_a_bits_mask),
    .auto_out_a_bits_data(auto_out_a_bits_data),
    .auto_out_b_ready(auto_out_b_ready), .auto_out_b_valid(auto_out_b_valid),
    .auto_out_b_bits_param(auto_out_b_bits_param), .auto_out_b_bits_size(auto_out_b_bits_size),
    .auto_out_b_bits_source(auto_out_b_bits_source), .auto_out_b_bits_address(auto_out_b_bits_address),
    .auto_out_c_ready(auto_out_c_ready), .auto_out_c_valid(auto_out_c_valid),
    .auto_out_c_bits_opcode(auto_out_c_bits_opcode), .auto_out_c_bits_param(auto_out_c_bits_param),
    .auto_out_c_bits_size(auto_out_c_bits_size), .auto_out_c_bits_source(auto_out_c_bits_source),
    .auto_out_c_bits_address(auto_out_c_bits_address), .auto_out_c_bits_data(auto_out_c_bits_data),
    .auto_out_d_ready(auto_out_d_ready), .auto_out_d_valid(auto_out_d_valid),
    .auto_out_d_bits_opcode(auto_out_d_bits_opcode), .auto_out_d_bits_param(auto_out_d_bits_param),
    .auto_out_d_bits_size(auto_out_d_bits_size), .auto_out_d_bits_source(auto_out_d_bits_source),
    .auto_out_d_bits_sink(auto_out_d_bits_sink), .auto_out_d_bits_data(auto_out_d_bits_data),
    .auto_out_e_ready(auto_out_e_ready), .auto_out_e_valid(auto_out_e_valid),
    .auto_out_e_bits_sink(auto_out_e_bits_sink)
  );

  // Hierarchical probes into way_shutdown_ctrl & tag_array
  wire [7:0] mon_active_mask  = dut.u_cache_impl.cache_inst.active_way_mask;
  wire [7:0] mon_way_sleep    = dut.u_cache_impl.cache_inst.way_sleep;
  wire [7:0] mon_way_dirty    = dut.u_cache_impl.cache_inst.way_has_dirty;
  wire [7:0] mon_way_busy     = dut.u_cache_impl.cache_inst.way_busy_mask;
  wire       mon_way_waking   = dut.u_cache_impl.cache_inst.way_waking;
  wire [7:0] mon_bram_en      = dut.u_cache_impl.cache_inst.d_array.en;

  // Backing memory (256K dwords = 2 MiB @ 0x8000_0000 for streaming test)
  localparam MEM_DWORDS = 262144;
  reg [63:0] mem [0:MEM_DWORDS-1];

  task init_mem;
    integer mi;
    begin
      for (mi = 0; mi < MEM_DWORDS; mi = mi + 1) begin
        mem[mi] = {32'hA500_0000 | mi[23:0], 32'h5A00_0000 | mi[23:0]};
      end
    end
  endtask

  reg        got_resp [0:127];
  reg [63:0] resp_val [0:127];
  always @(posedge clock) begin
    if (!reset && io_cpu_resp_valid) begin
      got_resp[io_cpu_resp_bits_tag] <= 1'b1;
      resp_val[io_cpu_resp_bits_tag] <= io_cpu_resp_bits_data_raw;
    end
  end

  // Monitor wakeup transition duration
  reg [7:0] prev_sleep_q;
  integer   waking_cycles_seen;
  integer   wakeup_events_seen;
  always @(posedge clock) begin
    if (reset) begin
      prev_sleep_q       <= 8'h00;
      waking_cycles_seen <= 0;
      wakeup_events_seen <= 0;
    end else begin
      prev_sleep_q <= mon_way_sleep;
      if (|(prev_sleep_q & ~mon_way_sleep)) begin
        wakeup_events_seen <= wakeup_events_seen + 1;
      end
      if (mon_way_waking) begin
        waking_cycles_seen <= waking_cycles_seen + 1;
      end
    end
  end

  // TileLink-C L2 Slave Model
  reg [7:0]  acq_pend = 8'd0;
  reg [31:0] acq_addr [0:7];
  reg        rel_ack_pend = 1'b0;
  reg [2:0]  c_beat = 3'd0;
  reg [1:0]  d_st = 2'd0;
  reg [2:0]  d_src = 3'd0;
  reg [31:0] d_addr = 32'd0;
  reg [2:0]  d_beat = 3'd0;
  reg        hold_d_grant = 1'b0;
  integer    release_data_cnt = 0;
  integer    probe_ack_cnt = 0;
  integer    probe_ack_data_cnt = 0;
  integer    acq_count = 0;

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
      acq_pend           <= 8'd0;
      rel_ack_pend       <= 1'b0;
      c_beat             <= 3'd0;
      d_st               <= 2'd0;
      auto_out_d_valid   <= 1'b0;
      auto_out_b_valid   <= 1'b0;
      release_data_cnt   <= 0;
      probe_ack_cnt      <= 0;
      probe_ack_data_cnt <= 0;
      acq_count          <= 0;
    end else begin
      // Channel C receive
      if (auto_out_c_valid && auto_out_c_ready) begin
        if (auto_out_c_bits_opcode == 3'd5 || auto_out_c_bits_opcode == 3'd7) begin
          mem[((auto_out_c_bits_address - 32'h8000_0000) >> 3) + c_beat] <= auto_out_c_bits_data;
          if (c_beat == 3'd7) begin
            c_beat <= 3'd0;
            if (auto_out_c_bits_opcode == 3'd7) begin
              rel_ack_pend     <= 1'b1;
              release_data_cnt <= release_data_cnt + 1;
            end else begin
              probe_ack_data_cnt <= probe_ack_data_cnt + 1;
            end
          end else begin
            c_beat <= c_beat + 3'd1;
          end
        end else if (auto_out_c_bits_opcode == 3'd4) begin
          probe_ack_cnt <= probe_ack_cnt + 1;
        end
      end

      // Channel A receive
      if (auto_out_a_valid && auto_out_a_ready) begin
        if (auto_out_a_bits_opcode == 3'd6) begin
          acq_pend[auto_out_a_bits_source[2:0]] <= 1'b1;
          acq_addr[auto_out_a_bits_source[2:0]] <= auto_out_a_bits_address;
          acq_count <= acq_count + 1;
        end
      end

      // Channel B handshake
      if (auto_out_b_valid && auto_out_b_ready) begin
        auto_out_b_valid <= 1'b0;
      end

      // Channel D driver
      if (d_st == 2'd0) begin
        if (rel_ack_pend) begin
          rel_ack_pend           <= 1'b0;
          auto_out_d_valid       <= 1'b1;
          auto_out_d_bits_opcode <= 3'd6; // ReleaseAck
          auto_out_d_bits_source <= 4'd0;
          auto_out_d_bits_sink   <= 3'd0;
          auto_out_d_bits_data   <= 64'd0;
          d_st                   <= 2'd2;
        end else if (next_acq != 4'd15) begin
          acq_pend[next_acq[2:0]] <= 1'b0;
          d_src                   <= next_acq[2:0];
          d_addr                  <= acq_addr[next_acq[2:0]];
          d_beat                  <= 3'd0;
          auto_out_d_valid        <= 1'b1;
          auto_out_d_bits_opcode  <= 3'd5; // GrantData
          auto_out_d_bits_source  <= {1'b0, next_acq[2:0]};
          auto_out_d_bits_sink    <= next_acq[2:0];
          auto_out_d_bits_data    <= mem[(acq_addr[next_acq[2:0]] - 32'h8000_0000) >> 3];
          d_st                    <= 2'd1;
        end
      end else if (d_st == 2'd1) begin
        if (auto_out_d_valid && auto_out_d_ready) begin
          if (d_beat == 3'd7) begin
            auto_out_d_valid <= 1'b0;
            d_st             <= 2'd0;
          end else begin
            d_beat               <= d_beat + 3'd1;
            auto_out_d_bits_data <= mem[((d_addr - 32'h8000_0000) >> 3) + d_beat + 1];
          end
        end
      end else if (d_st == 2'd2) begin
        if (auto_out_d_valid && auto_out_d_ready) begin
          auto_out_d_valid <= 1'b0;
          d_st             <= 2'd0;
        end
      end
    end
  end

  task do_reset;
    integer t;
    begin
      reset = 1'b1;
      io_cpu_req_valid = 1'b0;
      auto_out_b_valid = 1'b0;
      hold_d_grant     = 1'b0;
      init_mem();
      for (t = 0; t < 128; t = t + 1) got_resp[t] = 1'b0;
      repeat (6) @(posedge clock);
      #1;
      reset = 1'b0;
      repeat (2) @(posedge clock);
    end
  endtask

  task cpu_load(input [31:0] addr, input [6:0] tag, output [63:0] data_out);
    integer cyc;
    begin
      got_resp[tag] = 1'b0;
      @(negedge clock);
      io_cpu_req_valid       = 1'b1;
      io_cpu_req_bits_addr   = {8'd0, addr};
      io_cpu_req_bits_tag    = tag;
      io_cpu_req_bits_cmd    = 5'h00; // M_XRD
      io_cpu_req_bits_size   = 2'd3;
      io_cpu_req_bits_signed = 1'b0;
      io_cpu_s1_data_mask    = 8'h00;
      cyc = 0;
      @(posedge clock);
      while (!io_cpu_req_ready) begin
        cyc = cyc + 1;
        if (cyc > 2000) begin
          $display("FAIL: Timeout waiting io_cpu_req_ready on LOAD addr=%h", addr);
          $fatal(1);
        end
        @(posedge clock);
      end
      @(negedge clock);
      io_cpu_req_valid = 1'b0;
      cyc = 0;
      while (!got_resp[tag]) begin
        @(posedge clock);
        cyc = cyc + 1;
        if (cyc > 2000) begin
          $display("FAIL: Timeout waiting resp on LOAD addr=%h tag=%0d", addr, tag);
          $fatal(1);
        end
      end
      data_out = resp_val[tag];
    end
  endtask

  task cpu_store(input [31:0] addr, input [6:0] tag, input [63:0] wdata);
    integer cyc;
    begin
      got_resp[tag] = 1'b0;
      @(negedge clock);
      io_cpu_req_valid       = 1'b1;
      io_cpu_req_bits_addr   = {8'd0, addr};
      io_cpu_req_bits_tag    = tag;
      io_cpu_req_bits_cmd    = 5'h01; // M_XWR
      io_cpu_req_bits_size   = 2'd3;
      io_cpu_req_bits_signed = 1'b0;
      cyc = 0;
      @(posedge clock);
      while (!io_cpu_req_ready) begin
        cyc = cyc + 1;
        if (cyc > 2000) begin
          $display("FAIL: Timeout waiting io_cpu_req_ready on STORE addr=%h", addr);
          $fatal(1);
        end
        @(posedge clock);
      end
      @(negedge clock);
      io_cpu_req_valid    = 1'b0;
      io_cpu_s1_data_data = wdata;
      io_cpu_s1_data_mask = 8'hFF;
      cyc = 0;
      while (!got_resp[tag]) begin
        @(posedge clock);
        cyc = cyc + 1;
        if (cyc > 2000) begin
          $display("FAIL: Timeout waiting resp on STORE addr=%h tag=%0d", addr, tag);
          $fatal(1);
        end
      end
      @(negedge clock);
      io_cpu_s1_data_mask = 8'h00;
    end
  endtask

  task cpu_launch_load_async(input [31:0] addr, input [6:0] tag);
    integer cyc;
    begin
      got_resp[tag] = 1'b0;
      @(negedge clock);
      io_cpu_req_valid       = 1'b1;
      io_cpu_req_bits_addr   = {8'd0, addr};
      io_cpu_req_bits_tag    = tag;
      io_cpu_req_bits_cmd    = 5'h00;
      io_cpu_req_bits_size   = 2'd3;
      io_cpu_req_bits_signed = 1'b0;
      io_cpu_s1_data_mask    = 8'h00;
      cyc = 0;
      @(posedge clock);
      while (!io_cpu_req_ready) begin
        cyc = cyc + 1;
        if (cyc > 2000) begin
          $display("FAIL: Timeout launching async LOAD addr=%h", addr);
          $fatal(1);
        end
        @(posedge clock);
      end
      @(negedge clock);
      io_cpu_req_valid = 1'b0;
    end
  endtask

  task send_probe(input [31:0] addr);
    integer cyc, prev_p, prev_pd;
    begin
      prev_p  = probe_ack_cnt;
      prev_pd = probe_ack_data_cnt;
      @(negedge clock);
      auto_out_b_bits_address = addr;
      auto_out_b_bits_param   = 2'd2; // toN (invalidate)
      auto_out_b_bits_size    = 4'd6;
      auto_out_b_bits_source  = 4'd0;
      auto_out_b_valid        = 1'b1;
      cyc = 0;
      while ((probe_ack_cnt == prev_p) && (probe_ack_data_cnt == prev_pd)) begin
        @(posedge clock);
        cyc = cyc + 1;
        if (cyc > 2000) begin
          $display("FAIL: Timeout waiting ProbeAck/ProbeAckData for addr=%h", addr);
          $fatal(1);
        end
      end
    end
  endtask

  integer iter, acq_before, m, wait_c;
  reg [63:0] rdata, exp_data;
  reg [7:0]  sleep_during_mshr;

  initial begin
    // ========================================================================
    // TEST 21: Small Working Set (2 lines in sampled set 0) -> Shutdown 8 -> 2
    // ========================================================================
    do_reset();
    for (iter = 0; iter < 270; iter = iter + 1) begin
      cpu_load((iter[0] ? 32'h8000_1000 : 32'h8000_0000), iter[6:0], rdata);
      exp_data = mem[((iter[0] ? 32'h8000_1000 : 32'h8000_0000) - 32'h8000_0000) >> 3];
      if (rdata !== exp_data) begin
        $display("FAIL 21: Data mismatch iter=%0d got=%h exp=%h", iter, rdata, exp_data);
        $fatal(1);
      end
    end
    repeat (10) @(posedge clock);
    if (mon_active_mask !== 8'h03 || mon_way_sleep !== 8'hFC) begin
      $display("FAIL 21: Expected active=8'h03 sleep=8'hFC, got active=%h sleep=%h",
               mon_active_mask, mon_way_sleep);
      $fatal(1);
    end
    // Verify zero misses on subsequent hits in Ways 0..1 + store/readback
    acq_before = acq_count;
    cpu_store(32'h8000_0000, 7'd1, 64'hDEAD_BEEF_1122_3344);
    cpu_load(32'h8000_0000, 7'd2, rdata);
    if (rdata !== 64'hDEAD_BEEF_1122_3344 || acq_count !== acq_before) begin
      $display("FAIL 21: Post-shutdown store/load mismatch got=%h acq_delta=%0d",
               rdata, acq_count - acq_before);
      $fatal(1);
    end
    $display("[PASS 21] Small Working Set -> Shutdown 8 -> 2 Ways (active=%h sleep=%h)",
             mon_active_mask, mon_way_sleep);

    // ========================================================================
    // TEST 22: Dirty-Flush Guard (0 ReleaseData) + Snoop Clean -> Deferred Sleep
    // ========================================================================
    do_reset();
    // Make all 8 ways in set 0 dirty (tags 0..7)
    for (iter = 0; iter < 8; iter = iter + 1) begin
      cpu_store(32'h8000_0000 + (iter * 32'h1000), iter[6:0], 64'h1111_0000_0000_0000 + iter);
    end
    repeat (10) @(posedge clock);
    if (mon_way_dirty !== 8'hFF) begin
      $display("FAIL 22: Expected all 8 ways dirty (8'hFF), got %h", mon_way_dirty);
      $fatal(1);
    end
    // Now hammer ONLY tags 0 & 1 for an entire epoch -> ATD wants 2 ways (8'h03)
    for (iter = 0; iter < 260; iter = iter + 1) begin
      cpu_load((iter[0] ? 32'h8000_1000 : 32'h8000_0000), iter[6:0], rdata);
    end
    repeat (10) @(posedge clock);
    if (release_data_cnt !== 0) begin
      $display("FAIL 22: Dirty-Flush Guard violated! release_data_cnt=%0d (expected 0)", release_data_cnt);
      $fatal(1);
    end
    if (mon_way_sleep !== 8'h00) begin
      $display("FAIL 22: Dirty ways went to sleep! way_sleep=%h (expected 8'h00)", mon_way_sleep);
      $fatal(1);
    end
    // Snoop-invalidate tag 7 (cleans Way 7 via ProbeAckData without ReleaseData)
    send_probe(32'h8000_7000);
    repeat (5) @(posedge clock);
    if (mon_way_dirty[7] !== 1'b0) begin
      $display("FAIL 22: Expected way 7 clean after ProbeAckData, mon_way_dirty=%h", mon_way_dirty);
      $fatal(1);
    end
    // Run another epoch hammering tags 0 & 1 -> ONLY Way 7 should now sleep!
    for (iter = 0; iter < 260; iter = iter + 1) begin
      cpu_load((iter[0] ? 32'h8000_1000 : 32'h8000_0000), iter[6:0], rdata);
    end
    repeat (10) @(posedge clock);
    if (release_data_cnt !== 0 || mon_way_sleep !== 8'h80 || mon_active_mask !== 8'h7F) begin
      $display("FAIL 22: Expected sleep=8'h80 active=8'h7F rel=0, got sleep=%h active=%h rel=%0d",
               mon_way_sleep, mon_active_mask, release_data_cnt);
      $fatal(1);
    end
    // Verify remaining dirty lines (tags 2..6) are intact!
    for (iter = 2; iter < 7; iter = iter + 1) begin
      cpu_load(32'h8000_0000 + (iter * 32'h1000), iter[6:0], rdata);
      if (rdata !== (64'h1111_0000_0000_0000 + iter)) begin
        $display("FAIL 22: Dirty line tag=%0d corrupted got=%h", iter, rdata);
        $fatal(1);
      end
    end
    $display("[PASS 22] Dirty-Flush Guard (0 ReleaseData) & Deferred Per-Way Sleep Verified (sleep=%h)",
             mon_way_sleep);

    // ========================================================================
    // TEST 23: Wakeup 2 -> 8 Ways + Exact 2-Cycle RAMB36E2 Wakeup Check
    // ========================================================================
    do_reset();
    // Phase A: Drop to 2 ways (way_sleep = 8'hFC)
    for (iter = 0; iter < 270; iter = iter + 1) begin
      cpu_load((iter[0] ? 32'h8000_1000 : 32'h8000_0000), iter[6:0], rdata);
    end
    repeat (10) @(posedge clock);
    if (mon_way_sleep !== 8'hFC) begin
      $display("FAIL 23: Setup failed, expected way_sleep=8'hFC got %h", mon_way_sleep);
      $fatal(1);
    end
    waking_cycles_seen = 0;
    wakeup_events_seen = 0;
    // Phase B: Round-robin 8 tags in sampled set 0 -> ATD hits at depth 7 -> wakeup to 8 ways!
    for (iter = 0; iter < 270; iter = iter + 1) begin
      cpu_load(32'h8000_0000 + ((iter % 8) * 32'h1000), iter[6:0], rdata);
      exp_data = mem[((32'h8000_0000 + ((iter % 8) * 32'h1000)) - 32'h8000_0000) >> 3];
      if (rdata !== exp_data) begin
        $display("FAIL 23: Data mismatch during wakeup iter=%0d got=%h exp=%h", iter, rdata, exp_data);
        $fatal(1);
      end
    end
    repeat (10) @(posedge clock);
    if (mon_active_mask !== 8'hFF || mon_way_sleep !== 8'h00) begin
      $display("FAIL 23: Expected full wakeup active=8'hFF sleep=8'h00, got active=%h sleep=%h",
               mon_active_mask, mon_way_sleep);
      $fatal(1);
    end
    if (wakeup_events_seen < 1 || waking_cycles_seen !== 2 * wakeup_events_seen) begin
      $display("FAIL 23: Expected exact 2 waking cycles per wakeup event, events=%0d cycles=%0d",
               wakeup_events_seen, waking_cycles_seen);
      $fatal(1);
    end
    // Phase C: Confirm all 8 tags now fit & hit in 8 ways with 0 extra misses
    for (iter = 0; iter < 8; iter = iter + 1) begin
      cpu_load(32'h8000_0000 + (iter * 32'h1000), iter[6:0], rdata);
    end
    acq_before = acq_count;
    for (iter = 0; iter < 8; iter = iter + 1) begin
      cpu_load(32'h8000_0000 + (iter * 32'h1000), iter[6:0], rdata);
    end
    if (acq_count !== acq_before) begin
      $display("FAIL 23: Expected 0 misses after 8-way wakeup, got %0d misses", acq_count - acq_before);
      $fatal(1);
    end
    $display("[PASS 23] Wakeup 2 -> 8 Ways + Exact 2-Cycle RAMB36E2 Wakeup Verified (events=%0d cycles=%0d)",
             wakeup_events_seen, waking_cycles_seen);

    // ========================================================================
    // TEST 24: Streaming Detection -> Target 4 Ways (active=8'h0F, sleep=8'hF0)
    // ========================================================================
    do_reset();
    // Stream 270 unique non-reused lines across sampled sets (0 ATD hits!)
    for (iter = 0; iter < 270; iter = iter + 1) begin
      cpu_load(32'h8000_0000 + (iter * 32'h1000), iter[6:0], rdata);
    end
    repeat (10) @(posedge clock);
    if (mon_active_mask !== 8'h0F || mon_way_sleep !== 8'hF0) begin
      $display("FAIL 24: Expected streaming active=8'h0F sleep=8'hF0, got active=%h sleep=%h",
               mon_active_mask, mon_way_sleep);
      $fatal(1);
    end
    $display("[PASS 24] Streaming Detection -> Target 4 Ways Verified (active=%h sleep=%h)",
             mon_active_mask, mon_way_sleep);

    // ========================================================================
    // TEST 25: 8 MSHRs Full Across Epoch Boundary + Global Pending Guard + Snoop
    // ========================================================================
    do_reset();
    // 248 accesses hitting 2 lines in set 0 -> 8 accesses left until epoch boundary
    for (iter = 0; iter < 248; iter = iter + 1) begin
      cpu_load((iter[0] ? 32'h8000_1000 : 32'h8000_0000), iter[6:0], rdata);
    end
    // Hold Channel D GrantData and launch 8 simultaneous misses into SET 1 (Ways 0..7)
    hold_d_grant = 1'b1;
    for (m = 0; m < 8; m = m + 1) begin
      cpu_launch_load_async(32'h8000_0040 + (m * 32'h1000), 7'd20 + m[6:0]);
      // Give slow-path FSM a couple cycles to enter MSHR before next launch
      repeat (3) @(posedge clock);
    end
    // Epoch boundary just fired while all 8 MSHRs occupy Ways 0..7 of set 1!
    repeat (10) @(posedge clock);
    sleep_during_mshr = mon_way_sleep;
    if (sleep_during_mshr !== 8'h00) begin
      $display("FAIL 25: Global pending-way guard failed! way_sleep=%h while 8 MSHRs in flight (busy=%h)",
               sleep_during_mshr, mon_way_busy);
      $fatal(1);
    end
    // Inject a Channel B ProbeBlock to set 0 tag 0 AND release GrantData concurrently!
    hold_d_grant = 1'b0;
    send_probe(32'h8000_0000);
    // Wait for all 8 MSHR responses and verify exact data
    for (m = 0; m < 8; m = m + 1) begin
      wait_c = 0;
      while (!got_resp[20 + m]) begin
        @(posedge clock);
        wait_c = wait_c + 1;
        if (wait_c > 2000) begin
          $display("FAIL 25: Deadlock! MSHR response tag=%0d never returned", 20 + m);
          $fatal(1);
        end
      end
      exp_data = mem[((32'h8000_0040 + (m * 32'h1000)) - 32'h8000_0000) >> 3];
      if (resp_val[20 + m] !== exp_data) begin
        $display("FAIL 25: MSHR data mismatch m=%0d got=%h exp=%h", m, resp_val[20 + m], exp_data);
        $fatal(1);
      end
    end
    // Now run 1 clean epoch of 2 lines in set 0 -> Ways 2..7 should now shut down cleanly!
    for (iter = 0; iter < 260; iter = iter + 1) begin
      cpu_load((iter[0] ? 32'h8000_1000 : 32'h8000_0000), iter[6:0], rdata);
    end
    repeat (10) @(posedge clock);
    if (mon_active_mask !== 8'h03 || mon_way_sleep !== 8'hFC) begin
      $display("FAIL 25: Post-MSHR epoch shutdown failed! active=%h sleep=%h",
               mon_active_mask, mon_way_sleep);
      $fatal(1);
    end
    $display("[PASS 25] 8 MSHRs Full Across Epoch + Global Pending Guard + Concurrent Snoop Verified");
    $display("=== ALL 5 v6a_ws DYNAMIC WAY-SHUTDOWN REGRESSION TESTS PASSED ===");
    $finish;
  end

endmodule
