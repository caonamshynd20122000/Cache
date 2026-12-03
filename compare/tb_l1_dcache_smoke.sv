`timescale 1ns / 100ps

module tb_l1_dcache_smoke;
  import tl_pkg::*;

  reg         clock = 1'b0;
  reg         reset = 1'b1;
  always #5 clock = ~clock;

  // CPU HellaCacheIO
  wire        io_cpu_req_ready;
  reg         io_cpu_req_valid = 1'b0;
  reg  [39:0] io_cpu_req_bits_addr = 40'd0;
  reg  [6:0]  io_cpu_req_bits_tag = 7'd0;
  reg  [4:0]  io_cpu_req_bits_cmd = 5'd0;
  reg  [1:0]  io_cpu_req_bits_size = 2'd3;
  reg         io_cpu_req_bits_signed = 1'b0;
  reg  [63:0] io_cpu_s1_data_data = 64'd0;
  reg  [7:0]  io_cpu_s1_data_mask = 8'd0;

  wire        io_cpu_s2_nack;
  wire        io_cpu_resp_valid;
  wire [6:0]  io_cpu_resp_bits_tag;
  wire [63:0] io_cpu_resp_bits_data;
  wire [63:0] io_cpu_resp_bits_data_raw;
  wire        io_cpu_replay_next;
  wire        io_cpu_ordered;
  wire        io_cpu_store_pending;
  wire        io_cpu_perf_acquire;

  // TileLink-C 5 Channels
  reg         auto_out_a_ready = 1'b1;
  wire        auto_out_a_valid;
  wire [2:0]  auto_out_a_bits_opcode;
  wire [2:0]  auto_out_a_bits_param;
  wire [3:0]  auto_out_a_bits_size;
  wire [3:0]  auto_out_a_bits_source;
  wire [31:0] auto_out_a_bits_address;
  wire [7:0]  auto_out_a_bits_mask;
  wire [63:0] auto_out_a_bits_data;

  wire        auto_out_b_ready;
  reg         auto_out_b_valid = 1'b0;
  reg  [1:0]  auto_out_b_bits_param = 2'd0;
  reg  [3:0]  auto_out_b_bits_size = 4'd6;
  reg  [3:0]  auto_out_b_bits_source = 4'd0;
  reg  [31:0] auto_out_b_bits_address = 32'd0;

  reg         auto_out_c_ready = 1'b1;
  wire        auto_out_c_valid;
  wire [2:0]  auto_out_c_bits_opcode;
  wire [2:0]  auto_out_c_bits_param;
  wire [3:0]  auto_out_c_bits_size;
  wire [3:0]  auto_out_c_bits_source;
  wire [31:0] auto_out_c_bits_address;
  wire [63:0] auto_out_c_bits_data;

  wire        auto_out_d_ready;
  reg         auto_out_d_valid = 1'b0;
  reg  [2:0]  auto_out_d_bits_opcode = 3'd0;
  reg  [1:0]  auto_out_d_bits_param = 2'd0;
  reg  [3:0]  auto_out_d_bits_size = 4'd0;
  reg  [3:0]  auto_out_d_bits_source = 4'd0;
  reg  [2:0]  auto_out_d_bits_sink = 3'd0;
  reg  [63:0] auto_out_d_bits_data = 64'd0;

  reg         auto_out_e_ready = 1'b1;
  wire        auto_out_e_valid;
  wire [2:0]  auto_out_e_bits_sink;

  l1_dcache_wrapper dut (
    .clock                    (clock),
    .reset                    (reset),
    .io_cpu_req_ready         (io_cpu_req_ready),
    .io_cpu_req_valid         (io_cpu_req_valid),
    .io_cpu_req_bits_addr     (io_cpu_req_bits_addr),
    .io_cpu_req_bits_tag      (io_cpu_req_bits_tag),
    .io_cpu_req_bits_cmd      (io_cpu_req_bits_cmd),
    .io_cpu_req_bits_size     (io_cpu_req_bits_size),
    .io_cpu_req_bits_signed   (io_cpu_req_bits_signed),
    .io_cpu_s1_data_data      (io_cpu_s1_data_data),
    .io_cpu_s1_data_mask      (io_cpu_s1_data_mask),
    .io_cpu_s2_nack           (io_cpu_s2_nack),
    .io_cpu_resp_valid        (io_cpu_resp_valid),
    .io_cpu_resp_bits_tag     (io_cpu_resp_bits_tag),
    .io_cpu_resp_bits_data    (io_cpu_resp_bits_data),
    .io_cpu_resp_bits_data_raw(io_cpu_resp_bits_data_raw),
    .io_cpu_replay_next       (io_cpu_replay_next),
    .io_cpu_ordered           (io_cpu_ordered),
    .io_cpu_store_pending     (io_cpu_store_pending),
    .io_cpu_perf_acquire      (io_cpu_perf_acquire),
    .auto_out_a_ready         (auto_out_a_ready),
    .auto_out_a_valid         (auto_out_a_valid),
    .auto_out_a_bits_opcode   (auto_out_a_bits_opcode),
    .auto_out_a_bits_param    (auto_out_a_bits_param),
    .auto_out_a_bits_size     (auto_out_a_bits_size),
    .auto_out_a_bits_source   (auto_out_a_bits_source),
    .auto_out_a_bits_address  (auto_out_a_bits_address),
    .auto_out_a_bits_mask     (auto_out_a_bits_mask),
    .auto_out_a_bits_data     (auto_out_a_bits_data),
    .auto_out_b_ready         (auto_out_b_ready),
    .auto_out_b_valid         (auto_out_b_valid),
    .auto_out_b_bits_param    (auto_out_b_bits_param),
    .auto_out_b_bits_size     (auto_out_b_bits_size),
    .auto_out_b_bits_source   (auto_out_b_bits_source),
    .auto_out_b_bits_address  (auto_out_b_bits_address),
    .auto_out_c_ready         (auto_out_c_ready),
    .auto_out_c_valid         (auto_out_c_valid),
    .auto_out_c_bits_opcode   (auto_out_c_bits_opcode),
    .auto_out_c_bits_param    (auto_out_c_bits_param),
    .auto_out_c_bits_size     (auto_out_c_bits_size),
    .auto_out_c_bits_source   (auto_out_c_bits_source),
    .auto_out_c_bits_address  (auto_out_c_bits_address),
    .auto_out_c_bits_data     (auto_out_c_bits_data),
    .auto_out_d_ready         (auto_out_d_ready),
    .auto_out_d_valid         (auto_out_d_valid),
    .auto_out_d_bits_opcode   (auto_out_d_bits_opcode),
    .auto_out_d_bits_param    (auto_out_d_bits_param),
    .auto_out_d_bits_size     (auto_out_d_bits_size),
    .auto_out_d_bits_source   (auto_out_d_bits_source),
    .auto_out_d_bits_sink     (auto_out_d_bits_sink),
    .auto_out_d_bits_data     (auto_out_d_bits_data),
    .auto_out_e_ready         (auto_out_e_ready),
    .auto_out_e_valid         (auto_out_e_valid),
    .auto_out_e_bits_sink     (auto_out_e_bits_sink)
  );

  // Simple backing L2/DRAM model (64 KiB mapped at 0x8000_0000, indexed by word)
  reg [63:0] mem [0:8191];
  reg [63:0] mmio_reg = 64'hCAFE_BABE_1234_5678;

  integer idx;
  initial begin
    for (idx = 0; idx < 8192; idx = idx + 1) begin
      mem[idx] = {32'hA5A5_0000 + idx[31:0], 32'h5A5A_0000 + idx[31:0]};
    end
  end

  // Track responses received by CPU
  reg        got_resp [0:127];
  reg [63:0] resp_data_arr [0:127];
  reg [63:0] resp_raw_arr  [0:127];
  integer    store_ack_cnt = 0;
  integer    grant_ack_cnt = 0;
  integer    probe_ack_cnt = 0;
  integer    probe_ack_data_beats = 0;
  integer    release_data_beats = 0;


  always @(posedge clock) begin
    if (!reset && io_cpu_resp_valid) begin
      if (io_cpu_resp_bits_tag == 7'd0) begin
        store_ack_cnt <= store_ack_cnt + 1;
      end else begin
        got_resp[io_cpu_resp_bits_tag]      <= 1'b1;
        resp_data_arr[io_cpu_resp_bits_tag] <= io_cpu_resp_bits_data;
        resp_raw_arr[io_cpu_resp_bits_tag]  <= io_cpu_resp_bits_data_raw;
      end
    end
    if (!reset && auto_out_e_valid && auto_out_e_ready) begin
      grant_ack_cnt <= grant_ack_cnt + 1;
    end
  end

  // ==========================================================================
  // Multi-Source TileLink-C L2 Responder (Channels A, C, D, E)
  // Supports up to 8 concurrent MSHR transactions (source 0..7) + MMIO (source 8)
  // ==========================================================================
  reg        acq_pending [0:7];
  reg [31:0] acq_addr_tbl [0:7];
  reg [3:0]  acq_size_tbl [0:7];

  reg        mmio_pending    = 1'b0;
  reg [3:0]  l2_mmio_src     = 4'd8;
  reg [3:0]  l2_mmio_sz      = 4'd3;
  reg        l2_mmio_wr      = 1'b0;

  reg        rel_ack_pending = 1'b0;
  reg [31:0] rel_ack_addr    = 32'd0;

  reg [2:0]  c_beat_cnt      = 3'd0;
  reg        l2_hold_grant   = 1'b0;
  reg [7:0]  l2_hold_mask    = 8'h00;
  reg        l2_force_src_en = 1'b0;
  reg [2:0]  l2_force_src    = 3'd0;

  localparam [1:0] D_IDLE       = 2'd0,
                   D_SEND_GRANT = 2'd1,
                   D_WAIT_E     = 2'd2,
                   D_SEND_RESP  = 2'd3;

  reg [1:0]  d_fsm_state = D_IDLE;
  reg [2:0]  d_beat      = 3'd0;
  reg [2:0]  d_curr_src  = 3'd0;
  reg [31:0] d_curr_addr = 32'd0;
  reg [2:0]  d_curr_sink = 3'd2;

  function automatic logic [3:0] find_grant_cand(
    input logic        hold_all,
    input logic [7:0]  hold_mask,
    input logic        force_en,
    input logic [2:0]  force_s,
    input logic [7:0]  pend_vec
  );
    integer s;
    begin
      find_grant_cand = 4'd15; // none
      if (!hold_all) begin
        if (force_en && pend_vec[force_s] && !hold_mask[force_s]) begin
          find_grant_cand = {1'b0, force_s};
        end else begin
          for (s = 0; s < 8; s = s + 1) begin
            if (find_grant_cand == 4'd15 && pend_vec[s] && !hold_mask[s]) begin
              find_grant_cand = {1'b0, s[2:0]};
            end
          end
        end
      end
    end
  endfunction

  wire [7:0] acq_pend_vec = {
    acq_pending[7], acq_pending[6], acq_pending[5], acq_pending[4],
    acq_pending[3], acq_pending[2], acq_pending[1], acq_pending[0]
  };

  wire [3:0] next_grant_cand = find_grant_cand(
    l2_hold_grant, l2_hold_mask, l2_force_src_en, l2_force_src, acq_pend_vec
  );

  always @(posedge clock) begin
    if (reset) begin
      for (idx = 0; idx < 8; idx = idx + 1) begin
        acq_pending[idx]  <= 1'b0;
        acq_addr_tbl[idx] <= 32'd0;
        acq_size_tbl[idx] <= 4'd0;
      end
      mmio_pending         <= 1'b0;
      rel_ack_pending      <= 1'b0;
      c_beat_cnt           <= 3'd0;
      auto_out_d_valid     <= 1'b0;
      d_fsm_state          <= D_IDLE;
      d_beat               <= 3'd0;
      d_curr_src           <= 3'd0;
      d_curr_addr          <= 32'd0;
      d_curr_sink          <= 3'd2;
      probe_ack_cnt        <= 0;
      probe_ack_data_beats <= 0;
      release_data_beats   <= 0;
    end else begin
      // 1. Channel C Monitor
      if (auto_out_c_valid && auto_out_c_ready) begin
        if (auto_out_c_bits_opcode == TL_C_PROBE_ACK) begin
          probe_ack_cnt <= probe_ack_cnt + 1;
        end else if (auto_out_c_bits_opcode == TL_C_PROBE_ACK_DATA) begin
          mem[((auto_out_c_bits_address - 32'h8000_0000) >> 3) + c_beat_cnt] <= auto_out_c_bits_data;
          probe_ack_data_beats <= probe_ack_data_beats + 1;
          c_beat_cnt <= c_beat_cnt + 3'd1;
        end else if (auto_out_c_bits_opcode == TL_C_RELEASE_DATA) begin
          mem[((auto_out_c_bits_address - 32'h8000_0000) >> 3) + c_beat_cnt] <= auto_out_c_bits_data;
          release_data_beats <= release_data_beats + 1;
          if (c_beat_cnt == 3'd7) begin
            c_beat_cnt      <= 3'd0;
            rel_ack_pending <= 1'b1;
            rel_ack_addr    <= auto_out_c_bits_address;
          end else begin
            c_beat_cnt <= c_beat_cnt + 3'd1;
          end
        end
      end

      // 2. Channel A Intake (Concurrent intake for up to 8 MSHRs + MMIO)
      if (auto_out_a_valid && auto_out_a_ready) begin
        if (auto_out_a_bits_opcode == TL_A_ACQUIRE_BLOCK) begin
          if (auto_out_a_bits_source[3] !== 1'b0 || auto_out_a_bits_size !== 4'd6) begin
            $display("FAIL: Invalid AcquireBlock source=%0d size=%0d", auto_out_a_bits_source, auto_out_a_bits_size);
            $finish(1);
          end
          acq_pending[auto_out_a_bits_source[2:0]]  <= 1'b1;
          acq_addr_tbl[auto_out_a_bits_source[2:0]] <= auto_out_a_bits_address;
          acq_size_tbl[auto_out_a_bits_source[2:0]] <= auto_out_a_bits_size;
        end else if (auto_out_a_bits_opcode == TL_A_GET) begin
          l2_mmio_src  <= auto_out_a_bits_source;
          l2_mmio_sz   <= auto_out_a_bits_size;
          l2_mmio_wr   <= 1'b0;
          mmio_pending <= 1'b1;
        end else if (auto_out_a_bits_opcode == TL_A_PUT_FULL_DATA ||
                     auto_out_a_bits_opcode == TL_A_PUT_PARTIAL_DATA) begin
          mmio_reg     <= auto_out_a_bits_data;
          l2_mmio_src  <= auto_out_a_bits_source;
          l2_mmio_sz   <= auto_out_a_bits_size;
          l2_mmio_wr   <= 1'b1;
          mmio_pending <= 1'b1;
        end
      end

      // 3. Channel D Transmitter FSM
      case (d_fsm_state)
        D_IDLE: begin
          auto_out_d_valid <= 1'b0;
          if (rel_ack_pending) begin
            auto_out_d_valid       <= 1'b1;
            auto_out_d_bits_opcode <= TL_D_RELEASE_ACK;
            auto_out_d_bits_param  <= 2'd0;
            auto_out_d_bits_size   <= 4'd6;
            auto_out_d_bits_source <= 4'd0;
            auto_out_d_bits_sink   <= 3'd0;
            auto_out_d_bits_data   <= 64'd0;
            d_fsm_state            <= D_SEND_RESP;
          end else if (mmio_pending) begin
            auto_out_d_valid       <= 1'b1;
            auto_out_d_bits_opcode <= l2_mmio_wr ? TL_D_ACCESS_ACK : TL_D_ACCESS_ACK_DATA;
            auto_out_d_bits_param  <= 2'd0;
            auto_out_d_bits_size   <= l2_mmio_sz;
            auto_out_d_bits_source <= l2_mmio_src;
            auto_out_d_bits_sink   <= 3'd0;
            auto_out_d_bits_data   <= mmio_reg;
            d_fsm_state            <= D_SEND_RESP;
          end else if (next_grant_cand != 4'd15) begin
            d_curr_src             <= next_grant_cand[2:0];
            d_curr_addr            <= acq_addr_tbl[next_grant_cand[2:0]];
            d_curr_sink            <= {1'b0, next_grant_cand[1:0]};
            d_beat                 <= 3'd0;
            auto_out_d_valid       <= 1'b1;
            auto_out_d_bits_opcode <= TL_D_GRANT_DATA;
            auto_out_d_bits_param  <= 2'd0; // toT
            auto_out_d_bits_size   <= 4'd6;
            auto_out_d_bits_source <= {1'b0, next_grant_cand[2:0]};
            auto_out_d_bits_sink   <= {1'b0, next_grant_cand[1:0]};
            auto_out_d_bits_data   <= mem[((acq_addr_tbl[next_grant_cand[2:0]] - 32'h8000_0000) >> 3)];
            d_fsm_state            <= D_SEND_GRANT;
          end
        end

        D_SEND_GRANT: begin
          auto_out_d_valid <= 1'b1;
          if (auto_out_d_valid && auto_out_d_ready) begin
            if (d_beat == 3'd7) begin
              auto_out_d_valid        <= 1'b0;
              acq_pending[d_curr_src] <= 1'b0;
              d_fsm_state             <= D_WAIT_E;
            end else begin
              d_beat <= d_beat + 3'd1;
              auto_out_d_bits_data <= mem[((d_curr_addr - 32'h8000_0000) >> 3) + d_beat + 3'd1];
            end
          end
        end

        D_WAIT_E: begin
          auto_out_d_valid <= 1'b0;
          if (auto_out_e_valid && auto_out_e_ready) begin
            if (auto_out_e_bits_sink !== d_curr_sink) begin
              $display("FAIL: GrantAck sink mismatch got=%0d exp=%0d", auto_out_e_bits_sink, d_curr_sink);
              $finish(1);
            end
            d_fsm_state <= D_IDLE;
          end
        end

        D_SEND_RESP: begin
          if (auto_out_d_valid && auto_out_d_ready) begin
            auto_out_d_valid <= 1'b0;
            if (rel_ack_pending) rel_ack_pending <= 1'b0;
            else if (mmio_pending) mmio_pending <= 1'b0;
            d_fsm_state <= D_IDLE;
          end
        end
      endcase
    end
  end

  // Helper tasks
  task automatic cpu_load(
    input [39:0] addr,
    input [6:0]  tag,
    input [1:0]  sz,
    input        is_signed
  );
    begin
      got_resp[tag] = 1'b0;
      @(posedge clock);
      while (!io_cpu_req_ready) @(posedge clock);
      io_cpu_req_valid       <= 1'b1;
      io_cpu_req_bits_addr   <= addr;
      io_cpu_req_bits_tag    <= tag;
      io_cpu_req_bits_cmd    <= 5'd0; // M_XRD
      io_cpu_req_bits_size   <= sz;
      io_cpu_req_bits_signed <= is_signed;
      @(posedge clock);
      io_cpu_req_valid       <= 1'b0;
      io_cpu_s1_data_data    <= 64'd0;
      io_cpu_s1_data_mask    <= 8'd0;
    end
  endtask

  task automatic cpu_store(
    input [39:0] addr,
    input [1:0]  sz,
    input [63:0] wdata,
    input [7:0]  wmask
  );
    begin
      @(posedge clock);
      while (!io_cpu_req_ready) @(posedge clock);
      io_cpu_req_valid       <= 1'b1;
      io_cpu_req_bits_addr   <= addr;
      io_cpu_req_bits_tag    <= 7'd0; // StoreShim uses tag=0
      io_cpu_req_bits_cmd    <= 5'd1; // M_XWR
      io_cpu_req_bits_size   <= sz;
      io_cpu_req_bits_signed <= 1'b0;
      @(posedge clock);
      io_cpu_req_valid       <= 1'b0;
      // S1 store data & mask arrive 1 cycle after S0 req fire!
      io_cpu_s1_data_data    <= wdata;
      io_cpu_s1_data_mask    <= wmask;
      @(posedge clock);
      io_cpu_s1_data_data    <= 64'd0;
      io_cpu_s1_data_mask    <= 8'd0;
    end
  endtask

  task automatic cpu_amo(
    input [39:0] addr,
    input [6:0]  tag,
    input [4:0]  cmd,
    input [1:0]  sz,
    input [63:0] wdata
  );
    begin
      got_resp[tag] = 1'b0;
      @(posedge clock);
      while (!io_cpu_req_ready) @(posedge clock);
      io_cpu_req_valid       <= 1'b1;
      io_cpu_req_bits_addr   <= addr;
      io_cpu_req_bits_tag    <= tag;
      io_cpu_req_bits_cmd    <= cmd;
      io_cpu_req_bits_size   <= sz;
      io_cpu_req_bits_signed <= 1'b1;
      @(posedge clock);
      io_cpu_req_valid       <= 1'b0;
      io_cpu_s1_data_data    <= wdata;
      io_cpu_s1_data_mask    <= 8'hFF;
      @(posedge clock);
      io_cpu_s1_data_data    <= 64'd0;
      io_cpu_s1_data_mask    <= 8'd0;
    end
  endtask

  task automatic wait_tag(input [6:0] tag);
    integer timeout;
    begin
      timeout = 0;
      while (!got_resp[tag] && timeout < 500) begin
        @(posedge clock);
        timeout = timeout + 1;
      end
      if (!got_resp[tag]) begin
        $display("FAIL: Timeout waiting for CPU resp tag=%0d", tag);
        $finish(1);
      end
    end
  endtask

  integer w;
  integer prev_acks;



  initial begin
    for (idx = 0; idx < 128; idx = idx + 1) got_resp[idx] = 1'b0;

    // 1. Reset & check zero spurious TileLink traffic
    repeat (10) @(posedge clock);
    reset <= 1'b0;
    repeat (20) begin
      @(posedge clock);
      if (auto_out_a_valid || auto_out_c_valid || auto_out_e_valid) begin
        $display("FAIL: Spurious TileLink traffic during post-reset idle!");
        $finish(1);
      end
    end
    $display("[PASS 1] Reset & Post-Reset Idle Clean");
    $fflush();

    // 2. Cold Load Miss at 0x8000_0008 (word index 1)
    $display("Starting Test 2 at t=%0t...", $time);
    $fflush();
    cpu_load(40'h00_8000_0008, 7'd2, 2'd3, 1'b0);
    $display("cpu_load issued at t=%0t", $time);
    $fflush();
    wait_tag(7'd2);
    if (resp_raw_arr[2] !== {32'hA5A5_0001, 32'h5A5A_0001}) begin
      $display("FAIL: Cold Load Miss data mismatch got=%h", resp_raw_arr[2]);
      $finish(1);
    end
    repeat (5) @(posedge clock);
    if (grant_ack_cnt !== 1) begin
      $display("FAIL: Expected GrantAck count=1, got=%0d", grant_ack_cnt);
      $finish(1);
    end
    $display("[PASS 2] Cold Load Miss + 8-beat GrantData + GrantAck");

    // 3. Load Hit on same 64B line (0x8000_0018, word index 3) + sub-word signed load
    cpu_load(40'h00_8000_001C, 7'd3, 2'd2, 1'b1); // Upper 32b of word 3: 0xA5A5_0003 -> sign-extended!
    wait_tag(7'd3);
    if (resp_raw_arr[3] !== {32'hA5A5_0003, 32'h5A5A_0003} ||
        resp_data_arr[3] !== 64'hFFFF_FFFF_A5A5_0003 || grant_ack_cnt !== 1) begin
      $display("FAIL: Load Hit mismatch raw=%h data=%h grants=%0d", resp_raw_arr[3], resp_data_arr[3], grant_ack_cnt);
      $finish(1);
    end
    $display("[PASS 3] Load Hit (raw + signed sub-word) with 0 extra misses");

    // 4. Store Hit (S0 -> S1) + Load Hit read-back
    prev_acks = store_ack_cnt;
    cpu_store(40'h00_8000_0008, 2'd3, 64'hDEAD_BEEF_CAFE_F00D, 8'hFF);
    repeat (10) @(posedge clock);
    if (store_ack_cnt !== prev_acks + 1) begin
      $display("FAIL: Store Hit ack count mismatch got=%0d exp=%0d", store_ack_cnt, prev_acks + 1);
      $finish(1);
    end
    cpu_load(40'h00_8000_0008, 7'd4, 2'd3, 1'b0);
    wait_tag(7'd4);
    if (resp_raw_arr[4] !== 64'hDEAD_BEEF_CAFE_F00D) begin
      $display("FAIL: Store Hit read-back mismatch got=%h", resp_raw_arr[4]);
      $finish(1);
    end
    $display("[PASS 4] Store Hit (S0->S1) + Single Ack + Read-Back Verified");

    // 5. Store Miss + Coalesced Load Miss to same uncached line 0x8000_0040
    prev_acks = store_ack_cnt;
    cpu_store(40'h00_8000_0048, 2'd2, 64'h1122_3344_0000_0000, 8'hF0); // Write upper 32b of word 9
    cpu_load(40'h00_8000_0048, 7'd5, 2'd3, 1'b0); // Coalesced load on same word!
    wait_tag(7'd5);
    repeat (10) @(posedge clock);
    if (resp_raw_arr[5] !== {32'h1122_3344, 32'h5A5A_0009}) begin
      $display("FAIL: Store-Miss -> Coalesced-Load forwarding mismatch got=%h", resp_raw_arr[5]);
      $finish(1);
    end
    if (store_ack_cnt !== prev_acks + 1) begin
      $display("FAIL: Store Miss ack count mismatch got=%0d exp=%0d", store_ack_cnt, prev_acks + 1);
      $finish(1);
    end
    $display("[PASS 5] Store Miss + Coalesced Load Miss Byte-Forwarding Verified");

    // 6. Channel B Probe(toB) on Dirty Line 0x8000_0000 -> Expect 8-beat ProbeAckData(TtoN)
    @(posedge clock);
    auto_out_b_valid        <= 1'b1;
    auto_out_b_bits_param   <= 2'd1; // toB
    auto_out_b_bits_size    <= 4'd6;
    auto_out_b_bits_source  <= 4'd0;
    auto_out_b_bits_address <= 32'h8000_0000;
    while (!auto_out_b_ready) @(posedge clock);
    @(posedge clock);
    auto_out_b_valid <= 1'b0;
    repeat (30) @(posedge clock);
    if (probe_ack_data_beats !== 8 || mem[1] !== 64'hDEAD_BEEF_CAFE_F00D) begin
      $display("FAIL: Snoop Dirty ProbeAckData beats=%0d mem[1]=%h", probe_ack_data_beats, mem[1]);
      $finish(1);
    end
    $display("[PASS 6] Channel B Snoop Probe on Dirty Line -> 8-beat ProbeAckData Writeback to L2");

    // 7. Channel B Probe(toN) on now-invalidated line 0x8000_0000 -> Expect 1-beat ProbeAck(NtoN)
    @(posedge clock);
    auto_out_b_valid        <= 1'b1;
    auto_out_b_bits_param   <= 2'd2; // toN
    auto_out_b_bits_size    <= 4'd6;
    auto_out_b_bits_source  <= 4'd0;
    auto_out_b_bits_address <= 32'h8000_0000;
    while (!auto_out_b_ready) @(posedge clock);
    @(posedge clock);
    auto_out_b_valid <= 1'b0;
    repeat (15) @(posedge clock);
    if (probe_ack_cnt !== 1) begin
      $display("FAIL: Snoop Miss ProbeAck count=%0d", probe_ack_cnt);
      $finish(1);
    end
    $display("[PASS 7] Channel B Snoop Probe on Miss Line -> 1-beat ProbeAck(NtoN)");

    // 8. RV64A AMO (M_XA_SWAP 32-bit at 0x8000_0048 upper 32b)
    cpu_amo(40'h00_8000_004C, 7'd6, 5'b00100, 2'd2, 64'h7788_99AA_7788_99AA);
    wait_tag(7'd6);
    if (resp_data_arr[6] !== 64'h0000_0000_1122_3344) begin
      $display("FAIL: AMOSWAP.W old value mismatch got=%h", resp_data_arr[6]);
      $finish(1);
    end
    cpu_load(40'h00_8000_004C, 7'd7, 2'd2, 1'b0);
    wait_tag(7'd7);
    if (resp_data_arr[7][31:0] !== 32'h7788_99AA) begin
      $display("FAIL: AMOSWAP.W stored value mismatch got=%h", resp_data_arr[7]);
      $finish(1);
    end
    $display("[PASS 8] RV64A AMOSWAP.W Atomic Read-Modify-Write Verified");

    // 9. Dirty Victim Eviction (9 dirty lines mapped to Set 0: stride = 64 sets * 64B = 0x1000)
    for (w = 0; w < 9; w = w + 1) begin
      cpu_store(40'h00_8000_0000 + (w * 40'h1000), 2'd3, 64'hF000_0000_0000_0000 + w, 8'hFF);
      repeat (35) @(posedge clock);
    end
    if (release_data_beats < 8) begin
      $display("FAIL: Expected Dirty Eviction ReleaseData (8 beats), got=%0d", release_data_beats);
      $finish(1);
    end
    $display("[PASS 9] Dirty Victim Eviction -> 8-beat ReleaseData + ReleaseAck Verified");

    // 10. Uncached MMIO Put + Get at 0x1000_0000 (source=8)
    prev_acks = store_ack_cnt;
    cpu_store(40'h00_1000_0000, 2'd3, 64'h0123_4567_89AB_CDEF, 8'hFF);
    repeat (15) @(posedge clock);
    cpu_load(40'h00_1000_0000, 7'd9, 2'd3, 1'b0);
    wait_tag(7'd9);
    if (resp_data_arr[9] !== 64'h0123_4567_89AB_CDEF) begin
      $display("FAIL: MMIO Get mismatch got=%h", resp_data_arr[9]);
      $finish(1);
    end
    $display("[PASS 10] Uncached MMIO Bypass (source=8) Put + Get Verified");

    // 11 & 12. Hit-under-Miss Out-of-Order + Snoop Probe WHILE AcquireBlock is waiting for GrantData!
    l2_hold_grant <= 1'b1;
    // Issue cold miss to 0x8000_0200 (tag=10); L2 accepts AcquireBlock then holds GrantData
    cpu_load(40'h00_8000_0200, 7'd10, 2'd3, 1'b0);
    repeat (12) @(posedge clock);
    if (got_resp[10]) begin
      $display("FAIL: Tag 10 should still be waiting on held GrantData");
      $finish(1);
    end
    // Issue Hit-under-Miss load to cached dirty line 0x8000_1000 (written in Test 9 with F000...0001)
    cpu_load(40'h00_8000_1000, 7'd11, 2'd3, 1'b0);
    wait_tag(7'd11);
    if (resp_raw_arr[11] !== 64'hF000_0000_0000_0001 || got_resp[10]) begin
      $display("FAIL: Hit-under-Miss out-of-order response failed got=%h tag10=%b", resp_raw_arr[11], got_resp[10]);
      $finish(1);
    end
    $display("[PASS 11] Non-Blocking Hit-under-Miss Out-of-Order Response Verified");

    // While AcquireBlock for 0x8000_0200 is STILL waiting on GrantData, L2 sends Probe(toB) on 0x8000_1000!
    prev_acks = probe_ack_data_beats;
    @(posedge clock);
    auto_out_b_valid        <= 1'b1;
    auto_out_b_bits_param   <= 2'd1; // toB
    auto_out_b_bits_size    <= 4'd6;
    auto_out_b_bits_source  <= 4'd0;
    auto_out_b_bits_address <= 32'h8000_1000;
    while (!auto_out_b_ready) @(posedge clock);
    @(posedge clock);
    auto_out_b_valid <= 1'b0;
    repeat (25) @(posedge clock);
    if (probe_ack_data_beats !== prev_acks + 8) begin
      $display("FAIL: Deadlock-free Snoop under pending AcquireBlock failed beats=%0d", probe_ack_data_beats);
      $finish(1);
    end
    // Now release L2 GrantData and verify original miss (tag=10) completes + sends GrantAck!
    l2_hold_grant <= 1'b0;
    wait_tag(7'd10);
    if (resp_raw_arr[10] !== mem[(32'h0200 >> 3)]) begin
      $display("FAIL: Tag 10 data mismatch after Snoop-under-Acquire got=%h", resp_raw_arr[10]);
      $finish(1);
    end
    $display("[PASS 12] Deadlock-Free Snoop ProbeAckData While AcquireBlock Awaits GrantData Verified");

    // 13. Phase 2: Sustained 1 Hit / 1 Cycle Streaming Read Hits (8 loads in 8 consecutive cycles!)
    @(posedge clock);
    while (!io_cpu_req_ready) @(posedge clock);
    for (w = 0; w < 8; w = w + 1) begin
      if (io_cpu_req_ready !== 1'b1) begin
        $display("FAIL: Expected io_cpu_req_ready=1 during 1-Hit/1-Cycle stream at beat %0d!", w);
        $finish(1);
      end
      got_resp[20 + w]       = 1'b0;
      io_cpu_req_valid       <= 1'b1;
      io_cpu_req_bits_addr   <= 40'h00_8000_0040 + (w * 40'd8);
      io_cpu_req_bits_tag    <= 7'd20 + w[6:0];
      io_cpu_req_bits_cmd    <= 5'd0; // M_XRD
      io_cpu_req_bits_size   <= 2'd3;
      io_cpu_req_bits_signed <= 1'b0;
      @(posedge clock);
    end
    io_cpu_req_valid <= 1'b0;
    repeat (4) @(posedge clock);
    for (w = 0; w < 8; w = w + 1) begin
      if (!got_resp[20 + w]) begin
        $display("FAIL: Missing streamed hit response for tag=%0d", 20 + w);
        $finish(1);
      end
    end
    if (resp_raw_arr[20] !== {32'hA5A5_0008, 32'h5A5A_0008} ||
        resp_raw_arr[27] !== {32'hA5A5_000F, 32'h5A5A_000F}) begin
      $display("FAIL: Streamed Read Hit data mismatch w0=%h w7=%h", resp_raw_arr[20], resp_raw_arr[27]);
      $finish(1);
    end
    $display("[PASS 13] Sustained 1 Hit / 1 Cycle Streaming Read Hits (8/8 Zero-Bubble Cycles) Verified");

    // 14. Phase 2: Zero-Bubble Store->Store->Load->Load Age-Ordered STB Byte Forwarding + Early Store Ack
    prev_acks = store_ack_cnt;
    got_resp[30] = 1'b0;
    got_resp[31] = 1'b0;
    @(posedge clock);
    while (!io_cpu_req_ready) @(posedge clock);
    // Cycle T: Store #1 S0 (full 64-bit write to 0x8000_0040)
    io_cpu_req_valid       <= 1'b1;
    io_cpu_req_bits_addr   <= 40'h00_8000_0040;
    io_cpu_req_bits_tag    <= 7'd0;
    io_cpu_req_bits_cmd    <= 5'd1; // M_XWR
    io_cpu_req_bits_size   <= 2'd3;
    io_cpu_req_bits_signed <= 1'b0;
    @(posedge clock);
    if (!io_cpu_req_ready) begin $display("FAIL: Stall on Store->Store!"); $finish(1); end
    // Cycle T+1: Store #1 S1 data + Store #2 S0 (partial lower-32b overwrite to 0x8000_0040)
    io_cpu_s1_data_data    <= 64'h1111_2222_3333_4444;
    io_cpu_s1_data_mask    <= 8'hFF;
    io_cpu_req_valid       <= 1'b1;
    io_cpu_req_bits_addr   <= 40'h00_8000_0040;
    io_cpu_req_bits_tag    <= 7'd0;
    io_cpu_req_bits_cmd    <= 5'd1; // M_XWR
    io_cpu_req_bits_size   <= 2'd2;
    @(posedge clock);
    if (!io_cpu_req_ready) begin $display("FAIL: Stall on Store->Load!"); $finish(1); end
    // Cycle T+2: Store #2 S1 data + Load #1 S0 (full 64b read of 0x8000_0040)
    io_cpu_s1_data_data    <= 64'h0000_0000_AABB_CCDD;
    io_cpu_s1_data_mask    <= 8'h0F;
    io_cpu_req_valid       <= 1'b1;
    io_cpu_req_bits_addr   <= 40'h00_8000_0040;
    io_cpu_req_bits_tag    <= 7'd30;
    io_cpu_req_bits_cmd    <= 5'd0; // M_XRD
    io_cpu_req_bits_size   <= 2'd3;
    io_cpu_req_bits_signed <= 1'b0;
    @(posedge clock);
    if (!io_cpu_req_ready) begin $display("FAIL: Stall on Load->Load after Store!"); $finish(1); end
    // Cycle T+3: Load #2 S0 (signed 16b read of 0x8000_0042 -> 0xAABB -> 0xFFFF_FFFF_FFFF_AABB)
    io_cpu_s1_data_data    <= 64'd0;
    io_cpu_s1_data_mask    <= 8'h00;
    io_cpu_req_valid       <= 1'b1;
    io_cpu_req_bits_addr   <= 40'h00_8000_0042;
    io_cpu_req_bits_tag    <= 7'd31;
    io_cpu_req_bits_cmd    <= 5'd0; // M_XRD
    io_cpu_req_bits_size   <= 2'd1;
    io_cpu_req_bits_signed <= 1'b1;
    @(posedge clock);
    io_cpu_req_valid       <= 1'b0;

    wait_tag(7'd30);
    wait_tag(7'd31);
    repeat (3) @(posedge clock);
    if (store_ack_cnt !== prev_acks + 2) begin
      $display("FAIL: Back-to-back Store Hit ack count got=%0d exp=%0d", store_ack_cnt, prev_acks + 2);
      $finish(1);
    end
    if (resp_raw_arr[30] !== 64'h1111_2222_AABB_CCDD ||
        resp_data_arr[31] !== 64'hFFFF_FFFF_FFFF_AABB) begin
      $display("FAIL: STB age-ordered byte forwarding mismatch raw30=%h data31=%h",
               resp_raw_arr[30], resp_data_arr[31]);
      $finish(1);
    end
    $display("[PASS 14] Zero-Bubble Store->Store->Load->Load Age-Ordered STB Byte Forwarding Verified");

    // 15. Phase 2: Fast-Path Inline S1 AMOADD.D Hit + Next-Cycle Load Hit Forwarding
    got_resp[32] = 1'b0;
    got_resp[33] = 1'b0;
    @(posedge clock);
    while (!io_cpu_req_ready) @(posedge clock);
    // Cycle T: AMOADD.D (+0x22) at 0x8000_0040
    io_cpu_req_valid       <= 1'b1;
    io_cpu_req_bits_addr   <= 40'h00_8000_0040;
    io_cpu_req_bits_tag    <= 7'd32;
    io_cpu_req_bits_cmd    <= 5'h08; // M_XA_ADD
    io_cpu_req_bits_size   <= 2'd3;
    io_cpu_req_bits_signed <= 1'b1;
    @(posedge clock);
    if (!io_cpu_req_ready) begin $display("FAIL: Stall after S0 AMO Hit!"); $finish(1); end
    // Cycle T+1: AMO S1 rhs + immediate Load S0 to 0x8000_0040
    io_cpu_s1_data_data    <= 64'h0000_0000_0000_0022;
    io_cpu_s1_data_mask    <= 8'hFF;
    io_cpu_req_valid       <= 1'b1;
    io_cpu_req_bits_addr   <= 40'h00_8000_0040;
    io_cpu_req_bits_tag    <= 7'd33;
    io_cpu_req_bits_cmd    <= 5'd0; // M_XRD
    io_cpu_req_bits_size   <= 2'd3;
    io_cpu_req_bits_signed <= 1'b0;
    @(posedge clock);
    io_cpu_req_valid       <= 1'b0;
    io_cpu_s1_data_data    <= 64'd0;
    io_cpu_s1_data_mask    <= 8'h00;

    wait_tag(7'd32);
    wait_tag(7'd33);
    if (resp_data_arr[32] !== 64'h1111_2222_AABB_CCDD ||
        resp_raw_arr[33] !== 64'h1111_2222_AABB_CCFF) begin
      $display("FAIL: Fast-Path AMOADD.D Hit mismatch old=%h new=%h", resp_data_arr[32], resp_raw_arr[33]);
      $finish(1);
    end
    $display("[PASS 15] 2-Cycle Fast-Path AMOADD.D Hit + Back-to-Back Load Forwarding Verified");

    // -------------------------------------------------------------------------
    // 16. Multi-Source MSHR: Concurrently In-Flight Miss-under-Miss on Channel A
    // -------------------------------------------------------------------------
    l2_hold_grant <= 1'b1;
    got_resp[40] = 1'b0;
    got_resp[41] = 1'b0;

    // Issue Miss 1 (tag=40) to line 0x8000_0300
    cpu_load(40'h00_8000_0300, 7'd40, 2'd3, 1'b0);
    while (!acq_pending[0]) @(posedge clock);

    // Issue Miss 2 (tag=41) to line 0x8000_0400 while Miss 1 is still in-flight at L2
    cpu_load(40'h00_8000_0400, 7'd41, 2'd3, 1'b0);
    while (!acq_pending[1]) @(posedge clock);

    // Verify both misses are concurrently in flight at L2
    if (!acq_pending[0] || !acq_pending[1]) begin
      $display("FAIL: Expected both Miss 0 and Miss 1 concurrently in-flight! pend0=%b pend1=%b",
               acq_pending[0], acq_pending[1]);
      $finish(1);
    end
    if (got_resp[40] || got_resp[41]) begin
      $display("FAIL: CPU should not have received response yet while held at L2!");
      $finish(1);
    end

    // Release L2 grants: L2 will respond to Miss 0 then Miss 1
    l2_hold_grant <= 1'b0;
    wait_tag(7'd40);
    wait_tag(7'd41);

    if (resp_raw_arr[40] !== mem[(32'h0300 >> 3)] ||
        resp_raw_arr[41] !== mem[(32'h0400 >> 3)]) begin
      $display("FAIL: Multi-miss concurrent in-flight data mismatch! m40=%h exp=%h, m41=%h exp=%h",
               resp_raw_arr[40], mem[(32'h0300 >> 3)], resp_raw_arr[41], mem[(32'h0400 >> 3)]);
      $finish(1);
    end
    $display("[PASS 16] Multi-Source MSHR: Concurrently In-Flight Miss-under-Miss (source 0 & 1) Verified");

    // -------------------------------------------------------------------------
    // 17. Multi-Source MSHR: Out-of-Order Multi-Source Completion (source 1 before source 0)
    // -------------------------------------------------------------------------
    // Hold source 0 at L2 so only source 1 can be granted first
    l2_hold_mask <= 8'b0000_0001;
    got_resp[42] = 1'b0;
    got_resp[43] = 1'b0;

    // Issue Miss 1 (tag=42) to line 0x8000_0500 (will get source=0)
    cpu_load(40'h00_8000_0500, 7'd42, 2'd3, 1'b0);
    while (!acq_pending[0]) @(posedge clock);

    // Issue Miss 2 (tag=43) to line 0x8000_0600 (will get source=1)
    cpu_load(40'h00_8000_0600, 7'd43, 2'd3, 1'b0);
    while (!acq_pending[1]) @(posedge clock);

    // Miss 2 (tag=43) should complete FIRST out-of-order while Miss 1 (tag=42) is held!
    wait_tag(7'd43);
    if (got_resp[42]) begin
      $display("FAIL: Tag 42 (source 0) should NOT have completed before Tag 43 (source 1)!");
      $finish(1);
    end
    if (resp_raw_arr[43] !== mem[(32'h0600 >> 3)]) begin
      $display("FAIL: Out-of-order Tag 43 data mismatch got=%h exp=%h",
               resp_raw_arr[43], mem[(32'h0600 >> 3)]);
      $finish(1);
    end

    // Now release source 0 and verify Miss 1 (tag=42) completes second
    l2_hold_mask <= 8'b0000_0000;
    wait_tag(7'd42);
    if (resp_raw_arr[42] !== mem[(32'h0500 >> 3)]) begin
      $display("FAIL: Out-of-order Tag 42 data mismatch got=%h exp=%h",
               resp_raw_arr[42], mem[(32'h0500 >> 3)]);
      $finish(1);
    end
    $display("[PASS 17] Multi-Source MSHR: Out-of-Order Channel D Response & Dequeue Verified");

    $display("=== ALL 17 SMOKE TESTS PASSED SUCCESSFULLY ===");
    $finish(0);
  end
endmodule
