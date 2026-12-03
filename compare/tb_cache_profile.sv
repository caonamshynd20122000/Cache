`timescale 1ns / 100ps

module tb_cache_profile;
  import tl_pkg::*;

  reg clock = 1'b0;
  reg reset = 1'b1;
  always #5 clock = ~clock;

  // CPU HellaCacheIO
  wire        io_cpu_req_ready;
  wire        io_cpu_req_valid;
  wire [39:0] io_cpu_req_bits_addr;
  wire [6:0]  io_cpu_req_bits_tag;
  wire [4:0]  io_cpu_req_bits_cmd;
  wire [1:0]  io_cpu_req_bits_size = 2'd3;
  wire        io_cpu_req_bits_signed = 1'b0;
  wire [63:0] io_cpu_s1_data_data;
  wire [7:0]  io_cpu_s1_data_mask;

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

  // 1 MiB Backing Memory starting at 0x8000_0000
  reg [63:0] mem [0:131071];
  integer l2_lat = 4;
  integer l2_delay_cnt = 0;

  // TileLink-C L2 Responder
  reg        acq_pending [0:7];
  reg [31:0] acq_addr_tbl [0:7];
  reg        rel_ack_pending = 1'b0;
  reg [2:0]  c_beat_cnt = 3'd0;

  localparam [2:0] D_IDLE = 3'd0, D_WAIT_LAT = 3'd1, D_SEND_GRANT = 3'd2, D_WAIT_E = 3'd3, D_SEND_RESP = 3'd4;
  reg [2:0]  d_fsm_state = D_IDLE;
  reg [2:0]  d_beat = 3'd0;
  reg [2:0]  d_curr_src = 3'd0;
  reg [31:0] d_curr_addr = 32'd0;
  reg [2:0]  d_curr_sink = 3'd0;

  function automatic [3:0] pick_acq;
    input dummy;
    integer s;
    begin
      pick_acq = 4'd15;
      for (s = 0; s < 8; s = s + 1) begin
        if (pick_acq == 4'd15 && acq_pending[s]) pick_acq = {1'b0, s[2:0]};
      end
    end
  endfunction
  wire [3:0] next_acq = pick_acq(1'b0);

  integer idx;
  always @(posedge clock) begin
    if (reset) begin
      for (idx = 0; idx < 8; idx = idx + 1) begin
        acq_pending[idx]  <= 1'b0;
        acq_addr_tbl[idx] <= 32'd0;
      end
      rel_ack_pending  <= 1'b0;
      c_beat_cnt       <= 3'd0;
      auto_out_d_valid <= 1'b0;
      d_fsm_state      <= D_IDLE;
      d_beat           <= 3'd0;
      l2_delay_cnt     <= 0;
    end else begin
      if (auto_out_c_valid && auto_out_c_ready) begin
        if (auto_out_c_bits_opcode == TL_C_RELEASE_DATA) begin
          mem[((auto_out_c_bits_address - 32'h8000_0000) >> 3) + c_beat_cnt] <= auto_out_c_bits_data;
          if (c_beat_cnt == 3'd7) begin
            c_beat_cnt      <= 3'd0;
            rel_ack_pending <= 1'b1;
          end else begin
            c_beat_cnt <= c_beat_cnt + 3'd1;
          end
        end
      end

      if (auto_out_a_valid && auto_out_a_ready) begin
        if (auto_out_a_bits_opcode == TL_A_ACQUIRE_BLOCK) begin
          acq_pending[auto_out_a_bits_source[2:0]]  <= 1'b1;
          acq_addr_tbl[auto_out_a_bits_source[2:0]] <= auto_out_a_bits_address;
        end
      end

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
          end else if (next_acq != 4'd15) begin
            d_curr_src  <= next_acq[2:0];
            d_curr_addr <= acq_addr_tbl[next_acq[2:0]];
            d_curr_sink <= {1'b0, next_acq[1:0]};
            if (l2_lat <= 1) begin
              d_beat                 <= 3'd0;
              auto_out_d_valid       <= 1'b1;
              auto_out_d_bits_opcode <= TL_D_GRANT_DATA;
              auto_out_d_bits_param  <= 2'd0;
              auto_out_d_bits_size   <= 4'd6;
              auto_out_d_bits_source <= {1'b0, next_acq[2:0]};
              auto_out_d_bits_sink   <= {1'b0, next_acq[1:0]};
              auto_out_d_bits_data   <= mem[(acq_addr_tbl[next_acq[2:0]] - 32'h8000_0000) >> 3];
              d_fsm_state            <= D_SEND_GRANT;
            end else begin
              l2_delay_cnt <= l2_lat - 1;
              d_fsm_state  <= D_WAIT_LAT;
            end
          end
        end

        D_WAIT_LAT: begin
          if (rel_ack_pending) begin
            auto_out_d_valid       <= 1'b1;
            auto_out_d_bits_opcode <= TL_D_RELEASE_ACK;
            auto_out_d_bits_param  <= 2'd0;
            auto_out_d_bits_size   <= 4'd6;
            auto_out_d_bits_source <= 4'd0;
            auto_out_d_bits_sink   <= 3'd0;
            auto_out_d_bits_data   <= 64'd0;
            d_fsm_state            <= D_SEND_RESP;
          end else if (l2_delay_cnt > 1) begin
            l2_delay_cnt <= l2_delay_cnt - 1;
          end else begin
            d_beat                 <= 3'd0;
            auto_out_d_valid       <= 1'b1;
            auto_out_d_bits_opcode <= TL_D_GRANT_DATA;
            auto_out_d_bits_param  <= 2'd0;
            auto_out_d_bits_size   <= 4'd6;
            auto_out_d_bits_source <= {1'b0, d_curr_src};
            auto_out_d_bits_sink   <= d_curr_sink;
            auto_out_d_bits_data   <= mem[(d_curr_addr - 32'h8000_0000) >> 3];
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
            d_fsm_state <= D_IDLE;
          end
        end

        D_SEND_RESP: begin
          if (auto_out_d_valid && auto_out_d_ready) begin
            auto_out_d_valid <= 1'b0;
            if (rel_ack_pending) rel_ack_pending <= 1'b0;
            d_fsm_state <= D_IDLE;
          end
        end
      endcase
    end
  end

  // =========================================================================
  // Trace Buffer + Pure Synchronous Pipelined Driver (Zero Races)
  // op[idx] format:
  //   op_type: 0=LOAD, 1=STORE, 2=STATS_ON_AFTER_DRAIN, 3=STATS_OFF_DONE
  //   op_wait_mask: wait for load tag bits [7:1] cleared before issuing
  // =========================================================================
  localparam MAX_OPS = 600000;
  reg [1:0]  op_type [0:MAX_OPS-1];
  reg [31:0] op_addr [0:MAX_OPS-1];
  reg [6:0]  op_tag  [0:MAX_OPS-1];
  reg [7:0]  op_wdep [0:MAX_OPS-1]; // bitmask of load tags 1..7 to wait for

  reg        run_enable = 1'b0;
  integer    op_idx     = 0;
  integer    op_total   = 0;
  integer    mode_id    = 0; // 1=vvadd_large, 2=mm_large
  reg        bench_done = 1'b0;

  reg [7:0]  ld_busy = 8'd0; // bit[tag] = 1 while load tag 1..7 in flight
  reg        stats_en = 1'b0;
  reg        draining = 1'b0;
  reg [3:0]  drain_cnt = 4'd0;

  // S1 / S2 tracking registers
  reg        s1_valid_q = 1'b0;
  reg        s1_wr_q    = 1'b0;
  reg [31:0] s1_addr_q  = 32'd0;
  reg [6:0]  s1_tag_q   = 7'd0;
  reg        s2_valid_q = 1'b0;
  reg        s2_wr_q    = 1'b0;
  reg [31:0] s2_addr_q  = 32'd0;
  reg [6:0]  s2_tag_q   = 7'd0;

  // Re-issue buffer if s2_nack ever fires
  reg        nack_pend_q = 1'b0;
  reg        nack_wr_q   = 1'b0;
  reg [31:0] nack_addr_q = 32'd0;
  reg [6:0]  nack_tag_q  = 7'd0;

  // Telemetry counters
  integer cyc_hb = 0;
  integer cnt_cycles = 0;
  integer cnt_access = 0;
  integer cnt_perf_miss = 0;
  integer cnt_acquire_a = 0;
  integer cnt_release_c = 0;
  integer cnt_stall = 0;
  integer cnt_nack = 0;
  integer cnt_a_misses = 0;
  integer cnt_b_misses = 0;
  integer cnt_c_misses = 0;
  integer cnt_b_set_misses [0:63];

  wire [1:0]  cur_type = (op_idx < op_total) ? op_type[op_idx] : 2'd3;
  wire [31:0] cur_addr = (op_idx < op_total) ? op_addr[op_idx] : 32'd0;
  wire [6:0]  cur_tag  = (op_idx < op_total) ? op_tag[op_idx]  : 7'd0;
  wire [7:0]  cur_wdep = (op_idx < op_total) ? op_wdep[op_idx] : 8'd0;

  wire is_ctrl_op   = (cur_type == 2'd2) || (cur_type == 2'd3);
  wire dep_blocked  = ((ld_busy & cur_wdep) != 8'd0) ||
                      ((cur_type == 2'd0) && ld_busy[cur_tag[2:0]]);
  wire all_drained  = (ld_busy == 8'd0) && !s1_valid_q && !s2_valid_q && !nack_pend_q &&
                      !io_cpu_store_pending && (d_fsm_state == D_IDLE) &&
                      !acq_pending[0] && !acq_pending[1] && !acq_pending[2] && !acq_pending[3] &&
                      !acq_pending[4] && !acq_pending[5] && !acq_pending[6] && !acq_pending[7];

  assign io_cpu_req_valid     = run_enable && !reset && !bench_done && !draining &&
                                (nack_pend_q || (!is_ctrl_op && !dep_blocked));
  assign io_cpu_req_bits_addr = nack_pend_q ? {8'd0, nack_addr_q} : {8'd0, cur_addr};
  assign io_cpu_req_bits_tag  = nack_pend_q ? nack_tag_q :
                                (cur_type == 2'd1 ? 7'd0 : cur_tag);
  assign io_cpu_req_bits_cmd  = (nack_pend_q ? nack_wr_q : (cur_type == 2'd1)) ? 5'd1 : 5'd0;

  assign io_cpu_s1_data_data  = (s1_valid_q && s1_wr_q) ? 64'hABCD_0001 : 64'd0;
  assign io_cpu_s1_data_mask  = (s1_valid_q && s1_wr_q) ? 8'hFF : 8'd0;

  wire req_fire = io_cpu_req_valid && io_cpu_req_ready;
  wire resp_ld_fire = io_cpu_resp_valid && (io_cpu_resp_bits_tag != 7'd0);

  always @(posedge clock) begin
    if (reset || !run_enable) begin
      op_idx      <= 0;
      ld_busy     <= 8'd0;
      stats_en    <= 1'b0;
      draining    <= 1'b0;
      drain_cnt   <= 4'd0;
      bench_done  <= 1'b0;
      s1_valid_q  <= 1'b0;
      s2_valid_q  <= 1'b0;
      nack_pend_q <= 1'b0;
    end else if (!bench_done) begin
      // Update ld_busy (set at S0 fire for loads, clear on S2 nack or resp)
      begin : b_ld
        reg [7:0] next_ld;
        next_ld = ld_busy;
        if (resp_ld_fire) begin
          next_ld[io_cpu_resp_bits_tag[2:0]] = 1'b0;
        end
        if (io_cpu_s2_nack && s2_valid_q && !s2_wr_q) begin
          // Will be retried via nack_pend_q, keep or re-set when re-issued
          next_ld[s2_tag_q[2:0]] = 1'b0;
        end
        if (req_fire && (nack_pend_q ? !nack_wr_q : (cur_type == 2'd0))) begin
          next_ld[io_cpu_req_bits_tag[2:0]] = 1'b1;
        end
        ld_busy <= next_ld;
      end

      // S1 & S2 pipeline tracking
      s1_valid_q <= req_fire;
      s1_wr_q    <= nack_pend_q ? nack_wr_q   : (cur_type == 2'd1);
      s1_addr_q  <= nack_pend_q ? nack_addr_q : cur_addr;
      s1_tag_q   <= io_cpu_req_bits_tag;

      s2_valid_q <= s1_valid_q;
      s2_wr_q    <= s1_wr_q;
      s2_addr_q  <= s1_addr_q;
      s2_tag_q   <= s1_tag_q;

      if (io_cpu_s2_nack && s2_valid_q) begin
        nack_pend_q <= 1'b1;
        nack_wr_q   <= s2_wr_q;
        nack_addr_q <= s2_addr_q;
        nack_tag_q  <= s2_tag_q;
      end else if (req_fire && nack_pend_q) begin
        nack_pend_q <= 1'b0;
      end

      // Advance PC
      if (req_fire && !nack_pend_q) begin
        op_idx <= op_idx + 1;
      end else if (!nack_pend_q && is_ctrl_op) begin
        if (!draining) begin
          draining  <= 1'b1;
          drain_cnt <= 4'd0;
        end else if (all_drained) begin
          if (drain_cnt < 4'd8) begin
            drain_cnt <= drain_cnt + 4'd1;
          end else begin
            draining <= 1'b0;
            if (cur_type == 2'd2) begin
              stats_en <= 1'b1;
              op_idx   <= op_idx + 1;
            end else begin
              stats_en   <= 1'b0;
              bench_done <= 1'b1;
            end
          end
        end else begin
          drain_cnt <= 4'd0;
        end
      end

      cyc_hb <= cyc_hb + 1;
      if ((cyc_hb % 50000) == 49999) begin
        $display("  [hb cyc=%0d] op=%0d/%0d stats=%0b miss=%0d req_rdy=%0b ord=%0b sp=%0b ld_busy=%b draining=%0b d_st=%0d nack=%0d",
                 cyc_hb, op_idx, op_total, stats_en, cnt_perf_miss, io_cpu_req_ready,
                 io_cpu_ordered, io_cpu_store_pending, ld_busy, draining, d_fsm_state, cnt_nack);
        $fflush();
      end
      if (cyc_hb > 8000000) begin
        $display("WATCHDOG STOP at op=%0d/%0d", op_idx, op_total);
        $finish(1);
      end
      // Telemetry counters while stats_en == 1
      if (stats_en) begin
        cnt_cycles <= cnt_cycles + 1;
        if (req_fire) cnt_access <= cnt_access + 1;
        if (io_cpu_req_valid && !io_cpu_req_ready) cnt_stall <= cnt_stall + 1;
        if (io_cpu_s2_nack && s2_valid_q) cnt_nack <= cnt_nack + 1;
        if (io_cpu_perf_acquire) cnt_perf_miss <= cnt_perf_miss + 1;

        if (auto_out_a_valid && auto_out_a_ready && auto_out_a_bits_opcode == TL_A_ACQUIRE_BLOCK) begin
          cnt_acquire_a <= cnt_acquire_a + 1;
          if (mode_id == 1) begin
            if (auto_out_a_bits_address >= 32'h80042a80) cnt_a_misses <= cnt_a_misses + 1;
            else if (auto_out_a_bits_address >= 32'h80022a80) cnt_b_misses <= cnt_b_misses + 1;
            else cnt_c_misses <= cnt_c_misses + 1;
          end else if (mode_id == 2) begin
            if (auto_out_a_bits_address >= 32'h80012b00) begin
              cnt_a_misses <= cnt_a_misses + 1;
            end else if (auto_out_a_bits_address >= 32'h8000ab00) begin
              cnt_b_misses <= cnt_b_misses + 1;
              cnt_b_set_misses[auto_out_a_bits_address[11:6]] <= cnt_b_set_misses[auto_out_a_bits_address[11:6]] + 1;
            end else begin
              cnt_c_misses <= cnt_c_misses + 1;
            end
          end
        end

        if (auto_out_c_valid && auto_out_c_ready &&
            auto_out_c_bits_opcode == TL_C_RELEASE_DATA && c_beat_cnt == 3'd0) begin
          cnt_release_c <= cnt_release_c + 1;
        end
      end
    end
  end

  task automatic clear_stats;
    integer s;
    begin
      cnt_cycles = 0; cnt_access = 0; cnt_perf_miss = 0;
      cnt_acquire_a = 0; cnt_release_c = 0; cnt_stall = 0; cnt_nack = 0;
      cnt_a_misses = 0; cnt_b_misses = 0; cnt_c_misses = 0;
      for (s = 0; s < 64; s = s + 1) cnt_b_set_misses[s] = 0;
    end
  endtask

  task automatic build_vvadd_large;
    integer i, n;
    begin
      n = 0;
      // Init: c[i], a[i], b[i]
      for (i = 0; i < 16384; i = i + 1) begin
        op_type[n] = 2'd1; op_addr[n] = 32'h80002a80 + (i << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
        op_type[n] = 2'd1; op_addr[n] = 32'h80042a80 + (i << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
        op_type[n] = 2'd1; op_addr[n] = 32'h80022a80 + (i << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
      end
      op_type[n] = 2'd2; op_addr[n] = 0; op_tag[n] = 0; op_wdep[n] = 0; n = n + 1; // STATS_ON
      for (i = 0; i < 16384; i = i + 1) begin
        // Load a[i] (tag 1), Load b[i] (tag 2), Store c[i] (waits tag 1 & 2)
        op_type[n] = 2'd0; op_addr[n] = 32'h80042a80 + (i << 3); op_tag[n] = 7'd1; op_wdep[n] = 8'd0; n = n + 1;
        op_type[n] = 2'd0; op_addr[n] = 32'h80022a80 + (i << 3); op_tag[n] = 7'd2; op_wdep[n] = 8'd0; n = n + 1;
        op_type[n] = 2'd1; op_addr[n] = 32'h80002a80 + (i << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'b0000_0110; n = n + 1;
      end
      op_type[n] = 2'd3; op_addr[n] = 0; op_tag[n] = 0; op_wdep[n] = 0; n = n + 1; // DONE
      op_total = n;
    end
  endtask

  task automatic build_vvadd_ovl;
    integer i, n;
    begin
      n = 0;
      for (i = 0; i < 16384; i = i + 1) begin
        op_type[n] = 2'd1; op_addr[n] = 32'h80002a80 + (i << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
        op_type[n] = 2'd1; op_addr[n] = 32'h80042a80 + (i << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
        op_type[n] = 2'd1; op_addr[n] = 32'h80022a80 + (i << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
      end
      op_type[n] = 2'd2; op_addr[n] = 0; op_tag[n] = 0; op_wdep[n] = 0; n = n + 1;
      for (i = 0; i < 16384; i = i + 1) begin
        // CVA6 overlap: Load a[i] (tag 1 or 3), store delayed c[i-1] between a[i] and b[i]!
        if ((i & 1) == 0) begin
          op_type[n] = 2'd0; op_addr[n] = 32'h80042a80 + (i << 3); op_tag[n] = 7'd1; op_wdep[n] = 8'd0; n = n + 1;
          if (i > 0) begin
            op_type[n] = 2'd1; op_addr[n] = 32'h80002a80 + ((i-1) << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'b0001_1000; n = n + 1;
          end
          op_type[n] = 2'd0; op_addr[n] = 32'h80022a80 + (i << 3); op_tag[n] = 7'd2; op_wdep[n] = 8'd0; n = n + 1;
        end else begin
          op_type[n] = 2'd0; op_addr[n] = 32'h80042a80 + (i << 3); op_tag[n] = 7'd3; op_wdep[n] = 8'd0; n = n + 1;
          op_type[n] = 2'd1; op_addr[n] = 32'h80002a80 + ((i-1) << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'b0000_0110; n = n + 1;
          op_type[n] = 2'd0; op_addr[n] = 32'h80022a80 + (i << 3); op_tag[n] = 7'd4; op_wdep[n] = 8'd0; n = n + 1;
        end
      end
      op_type[n] = 2'd1; op_addr[n] = 32'h80002a80 + (16383 << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'b0001_1000; n = n + 1;
      op_type[n] = 2'd3; op_addr[n] = 0; op_tag[n] = 0; op_wdep[n] = 0; n = n + 1;
      op_total = n;
    end
  endtask

  task automatic build_mm_large;
    integer i, j, k, n;
    reg [2:0] tpair;
    begin
      n = 0;
      for (i = 0; i < 64; i = i + 1) begin
        for (j = 0; j < 64; j = j + 1) begin
          op_type[n] = 2'd1; op_addr[n] = 32'h80012b00 + ((i*64+j) << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
          op_type[n] = 2'd1; op_addr[n] = 32'h8000ab00 + ((i*64+j) << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
          op_type[n] = 2'd1; op_addr[n] = 32'h80002b00 + ((i*64+j) << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
        end
      end
      op_type[n] = 2'd2; op_addr[n] = 0; op_tag[n] = 0; op_wdep[n] = 0; n = n + 1; // STATS_ON
      for (i = 0; i < 64; i = i + 1) begin
        for (j = 0; j < 64; j = j + 1) begin
          for (k = 0; k < 64; k = k + 1) begin
            // In-order CVA6 pairs using rotating tags 1..6 (Wait previous k pair before store at k=63)
            op_type[n] = 2'd0; op_addr[n] = 32'h80012b00 + ((i*64+k) << 3); op_tag[n] = 7'd1; op_wdep[n] = 8'd0; n = n + 1;
            op_type[n] = 2'd0; op_addr[n] = 32'h8000ab00 + ((k*64+j) << 3); op_tag[n] = 7'd2; op_wdep[n] = 8'd0; n = n + 1;
          end
          op_type[n] = 2'd1; op_addr[n] = 32'h80002b00 + ((i*64+j) << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'b0000_0110; n = n + 1;
        end
      end
      op_type[n] = 2'd3; op_addr[n] = 0; op_tag[n] = 0; op_wdep[n] = 0; n = n + 1; // DONE
      op_total = n;
    end
  endtask

  longint q_arr [0:8191];
  integer q_stack [0:63];

  task automatic build_qsort_large;
    integer i, j, l, ir, mid, stackp, lo, hi, n;
    longint unsigned rng;
    longint val, value, prev, a_val, vi, vj, t0, t1;
    reg [31:0] base, stack_base;
    begin
      n = 0;
      base = 32'h80002bc0;
      stack_base = 32'h80021d00;
      rng = 64'h123456789ABCDEF0;
      for (i = 0; i < 8192; i = i + 1) begin
        rng = rng * 64'd6364136223846793005 + 64'd1442695040888963407;
        val = $signed(rng >> 16);
        if (i & 1) val = -val;
        q_arr[i] = val;
        op_type[n] = 2'd1; op_addr[n] = base + (i << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
      end
      op_type[n] = 2'd2; op_addr[n] = 0; op_tag[n] = 0; op_wdep[n] = 0; n = n + 1; // STATS_ON

      ir = 8192;
      l = 1;
      stackp = 0;
      forever begin
        if (ir - l < 10) begin
          lo = l - 1;
          hi = ir;
          for (i = lo + 1; i < hi; i = i + 1) begin
            op_type[n] = 2'd0; op_addr[n] = base + (i << 3); op_tag[n] = 7'd1; op_wdep[n] = 8'd0; n = n + 1;
            value = q_arr[i];
            j = i;
            forever begin
              op_type[n] = 2'd0; op_addr[n] = base + ((j - 1) << 3); op_tag[n] = 7'd2; op_wdep[n] = 8'd0; n = n + 1;
              prev = q_arr[j - 1];
              if (value < prev) begin
                op_type[n] = 2'd1; op_addr[n] = base + (j << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
                q_arr[j] = prev;
                j = j - 1;
                if (j == lo) break;
              end else begin
                break;
              end
            end
            op_type[n] = 2'd1; op_addr[n] = base + (j << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
            q_arr[j] = value;
          end
          if (stackp == 0) break;
          ir = q_stack[stackp]; op_type[n] = 2'd0; op_addr[n] = stack_base + (stackp << 3); op_tag[n] = 7'd1; op_wdep[n] = 8'd0; n = n + 1; stackp = stackp - 1;
          l  = q_stack[stackp]; op_type[n] = 2'd0; op_addr[n] = stack_base + (stackp << 3); op_tag[n] = 7'd2; op_wdep[n] = 8'd0; n = n + 1; stackp = stackp - 1;
        end else begin
          mid = (l + ir) / 2 - 1;
          op_type[n] = 2'd0; op_addr[n] = base + (mid << 3); op_tag[n] = 7'd1; op_wdep[n] = 8'd0; n = n + 1; t0 = q_arr[mid];
          op_type[n] = 2'd0; op_addr[n] = base + (l << 3);   op_tag[n] = 7'd2; op_wdep[n] = 8'd0; n = n + 1; t1 = q_arr[l];
          op_type[n] = 2'd1; op_addr[n] = base + (mid << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1; q_arr[mid] = t1;
          op_type[n] = 2'd1; op_addr[n] = base + (l << 3);   op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1; q_arr[l] = t0;

          op_type[n] = 2'd0; op_addr[n] = base + ((l - 1) << 3);  op_tag[n] = 7'd1; op_wdep[n] = 8'd0; n = n + 1; t0 = q_arr[l - 1];
          op_type[n] = 2'd0; op_addr[n] = base + ((ir - 1) << 3); op_tag[n] = 7'd2; op_wdep[n] = 8'd0; n = n + 1; t1 = q_arr[ir - 1];
          if (t0 > t1) begin
            op_type[n] = 2'd1; op_addr[n] = base + ((l - 1) << 3);  op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1; q_arr[l - 1] = t1;
            op_type[n] = 2'd1; op_addr[n] = base + ((ir - 1) << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1; q_arr[ir - 1] = t0;
          end

          op_type[n] = 2'd0; op_addr[n] = base + (l << 3);        op_tag[n] = 7'd1; op_wdep[n] = 8'd0; n = n + 1; t0 = q_arr[l];
          op_type[n] = 2'd0; op_addr[n] = base + ((ir - 1) << 3); op_tag[n] = 7'd2; op_wdep[n] = 8'd0; n = n + 1; t1 = q_arr[ir - 1];
          if (t0 > t1) begin
            op_type[n] = 2'd1; op_addr[n] = base + (l << 3);        op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1; q_arr[l] = t1;
            op_type[n] = 2'd1; op_addr[n] = base + ((ir - 1) << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1; q_arr[ir - 1] = t0;
          end

          op_type[n] = 2'd0; op_addr[n] = base + ((l - 1) << 3); op_tag[n] = 7'd1; op_wdep[n] = 8'd0; n = n + 1; t0 = q_arr[l - 1];
          op_type[n] = 2'd0; op_addr[n] = base + (l << 3);       op_tag[n] = 7'd2; op_wdep[n] = 8'd0; n = n + 1; t1 = q_arr[l];
          if (t0 > t1) begin
            op_type[n] = 2'd1; op_addr[n] = base + ((l - 1) << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1; q_arr[l - 1] = t1;
            op_type[n] = 2'd1; op_addr[n] = base + (l << 3);       op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1; q_arr[l] = t0;
          end

          i = l + 1;
          j = ir;
          op_type[n] = 2'd0; op_addr[n] = base + (l << 3); op_tag[n] = 7'd1; op_wdep[n] = 8'd0; n = n + 1; a_val = q_arr[l];

          forever begin
            forever begin
              op_type[n] = 2'd0; op_addr[n] = base + (i << 3); op_tag[n] = 7'd1; op_wdep[n] = 8'd0; n = n + 1; vi = q_arr[i];
              i = i + 1;
              if (!(vi < a_val)) break;
            end
            forever begin
              op_type[n] = 2'd0; op_addr[n] = base + ((j - 2) << 3); op_tag[n] = 7'd2; op_wdep[n] = 8'd0; n = n + 1; vj = q_arr[j - 2];
              j = j - 1;
              if (!(vj > a_val)) break;
            end
            if (j < i) break;
            op_type[n] = 2'd1; op_addr[n] = base + ((i - 1) << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1; q_arr[i - 1] = vj;
            op_type[n] = 2'd1; op_addr[n] = base + ((j - 1) << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1; q_arr[j - 1] = vi;
          end

          op_type[n] = 2'd0; op_addr[n] = base + ((j - 1) << 3); op_tag[n] = 7'd1; op_wdep[n] = 8'd0; n = n + 1; vj = q_arr[j - 1];
          op_type[n] = 2'd1; op_addr[n] = base + (l << 3);       op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1; q_arr[l] = vj;
          op_type[n] = 2'd1; op_addr[n] = base + ((j - 1) << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1; q_arr[j - 1] = a_val;
          stackp = stackp + 2;

          if (ir - i + 1 >= j - l) begin
            q_stack[stackp] = ir;    op_type[n] = 2'd1; op_addr[n] = stack_base + (stackp << 3);       op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
            q_stack[stackp - 1] = i; op_type[n] = 2'd1; op_addr[n] = stack_base + ((stackp - 1) << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
            ir = j - 1;
          end else begin
            q_stack[stackp] = j - 1; op_type[n] = 2'd1; op_addr[n] = stack_base + (stackp << 3);       op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
            q_stack[stackp - 1] = l; op_type[n] = 2'd1; op_addr[n] = stack_base + ((stackp - 1) << 3); op_tag[n] = 7'd0; op_wdep[n] = 8'd0; n = n + 1;
            l = i;
          end
        end
      end
      op_type[n] = 2'd3; op_addr[n] = 0; op_tag[n] = 0; op_wdep[n] = 0; n = n + 1; // DONE
      op_total = n;
    end
  endtask

  integer i;
  initial begin
    // Bench 1: vvadd_large
    for (i = 0; i < 131072; i = i + 1) mem[i] = 64'd0;
    build_vvadd_large();
    clear_stats();
    mode_id = 1;
    run_enable = 1'b0;
    reset = 1'b1;
    repeat (10) @(posedge clock);
    reset = 1'b0;
    repeat (5) @(posedge clock);
    run_enable = 1'b1;
    $display("[1] Simulating vvadd_large (%0d ops)...", op_total);
    $fflush();
    while (!bench_done) @(posedge clock);
    run_enable = 1'b0;
    $display(" [vvadd_large] Cycles=%0d Access=%0d PerfMiss=%0d AcqA=%0d RelC=%0d Stall=%0d Nack=%0d",
             cnt_cycles, cnt_access, cnt_perf_miss, cnt_acquire_a, cnt_release_c, cnt_stall, cnt_nack);
    $display("   Acq breakdown: vv_a=%0d vv_b=%0d vv_c=%0d", cnt_a_misses, cnt_b_misses, cnt_c_misses);
    $fflush();

    // Bench 1b: vvadd_ovl
    for (i = 0; i < 131072; i = i + 1) mem[i] = 64'd0;
    build_vvadd_ovl();
    clear_stats();
    mode_id = 1;
    reset = 1'b1;
    repeat (10) @(posedge clock);
    reset = 1'b0;
    repeat (5) @(posedge clock);
    run_enable = 1'b1;
    $display("[1b] Simulating vvadd_ovl (%0d ops)...", op_total);
    $fflush();
    while (!bench_done) @(posedge clock);
    run_enable = 1'b0;
    $display(" [vvadd_ovl] Cycles=%0d Access=%0d PerfMiss=%0d AcqA=%0d RelC=%0d Stall=%0d Nack=%0d",
             cnt_cycles, cnt_access, cnt_perf_miss, cnt_acquire_a, cnt_release_c, cnt_stall, cnt_nack);
    $display("   Acq breakdown: vv_a=%0d vv_b=%0d vv_c=%0d", cnt_a_misses, cnt_b_misses, cnt_c_misses);
    $fflush();

    // Bench 1c: qsort_large
    for (i = 0; i < 131072; i = i + 1) mem[i] = 64'd0;
    build_qsort_large();
    clear_stats();
    mode_id = 3;
    reset = 1'b1;
    repeat (10) @(posedge clock);
    reset = 1'b0;
    repeat (5) @(posedge clock);
    run_enable = 1'b1;
    $display("[1c] Simulating qsort_large (%0d ops)...", op_total);
    $fflush();
    while (!bench_done) @(posedge clock);
    run_enable = 1'b0;
    $display(" [qsort_large] Cycles=%0d Access=%0d PerfMiss=%0d AcqA=%0d RelC=%0d Stall=%0d Nack=%0d",
             cnt_cycles, cnt_access, cnt_perf_miss, cnt_acquire_a, cnt_release_c, cnt_stall, cnt_nack);
    $fflush();

    // Bench 2: mm_large
    for (i = 0; i < 131072; i = i + 1) mem[i] = 64'd0;
    build_mm_large();
    clear_stats();
    mode_id = 2;
    reset = 1'b1;
    repeat (10) @(posedge clock);
    reset = 1'b0;
    repeat (5) @(posedge clock);
    run_enable = 1'b1;
    $display("[2] Simulating mm_large (%0d ops)...", op_total);
    $fflush();
    while (!bench_done) @(posedge clock);
    run_enable = 1'b0;
    $display(" [mm_large] Cycles=%0d Access=%0d PerfMiss=%0d AcqA=%0d RelC=%0d Stall=%0d Nack=%0d",
             cnt_cycles, cnt_access, cnt_perf_miss, cnt_acquire_a, cnt_release_c, cnt_stall, cnt_nack);
    $display("   Acq breakdown: mat_a=%0d mat_b=%0d mat_c=%0d", cnt_a_misses, cnt_b_misses, cnt_c_misses);
    $display("   mat_b set misses: S44=%0d S52=%0d S60=%0d S4=%0d S12=%0d S20=%0d S28=%0d S36=%0d",
             cnt_b_set_misses[44], cnt_b_set_misses[52], cnt_b_set_misses[60], cnt_b_set_misses[4],
             cnt_b_set_misses[12], cnt_b_set_misses[20], cnt_b_set_misses[28], cnt_b_set_misses[36]);
    $finish;
  end

endmodule
