// ============================================================================
// File: fsm_nb.v
// Module: fsm_nb
// Description: Fully Pipelined Non-Blocking Cache Controller Hit/Miss FSM
// Architecture:
//   - Synchronous Hit-under-Miss pipeline supporting concurrent transactions
//   - Direct tag_array.fsm_accessed handshake eliminating counter phase lag
//   - Parameterized SOURCE_WIDTH (7-bit HellaCacheArbiter tag support)
//   - Early MSHR release upon cache hit / Background MSHR persistence upon miss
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
    `define CFG_DATA_ELEMENTS 64         // Default: 64 Bytes per line
`endif

`ifndef CFG_LATENCY
    `define CFG_LATENCY 1                // Default: 1-cycle synchronous SRAM read latency
`endif

module fsm_nb #(
    parameter   ADDR_SIZE              = 32,
    parameter   DATA_SIZE              = 64,
    parameter   SOURCE_WIDTH           = 7,
    parameter   DATA_ELEMENTS          = `CFG_DATA_ELEMENTS,
    parameter   TOTAL_SIZE             = `CFG_TOTAL_SIZE,
    parameter   LATENCY                = `CFG_LATENCY,
    parameter   NUM_WAYS               = `CFG_NUM_WAYS,
    parameter   MSHR_SIZE              = `CFG_MSHR_SIZE,
    parameter   MSHR_ADDR_W            = $clog2(MSHR_SIZE),
    parameter   SET_REPLACEMENT_POLICY = "NMRU",

    localparam  _BLOCK_SIZE            = DATA_ELEMENTS * 8,
    localparam  _NUM_LINES             = TOTAL_SIZE / _BLOCK_SIZE / NUM_WAYS,
    localparam  _OFFSET_BITS           = $clog2(DATA_ELEMENTS),
    localparam  _LINE_BITS             = $clog2(_NUM_LINES),
    localparam  _TAG_BITS              = ADDR_SIZE - _LINE_BITS - _OFFSET_BITS,
    localparam  _NUM_TRANSFER          = _BLOCK_SIZE / DATA_SIZE,
    localparam  _TRANSFER_BITS         = (_NUM_TRANSFER > 1) ? $clog2(_NUM_TRANSFER) : 1
) (
    input  wire                                     clk,
    input  wire                                     rst_n,

    // Upstream Request Interface
    input  wire                                     in_rw,
    input  wire [ADDR_SIZE-1 : 0]                   in_addr,
    input  wire [DATA_SIZE-1 : 0]                   in_data,
    input  wire [SOURCE_WIDTH-1 : 0]                in_source,
    input  wire [2 : 0]                             in_opcode,
    input  wire [MSHR_ADDR_W-1 : 0]                 in_mshr_id,
    input  wire                                     in_valid,
    output wire                                     in_ready,

    // Upstream Fast-Path Response Interface (Cache Hit Path)
    output reg  [ADDR_SIZE-1 : 0]                   out_addr,
    output reg  [DATA_SIZE-1 : 0]                   out_data,
    output reg  [SOURCE_WIDTH-1 : 0]                out_source,
    output reg  [2 : 0]                             out_opcode,
    output reg                                      out_valid,
    input  wire                                     out_ready,

    // SRAM Tag & Data Arrays Forwarding Interface
    output reg                                      fw_rw,
    output reg  [ADDR_SIZE-1 : 0]                   fw_addr,
    output reg  [DATA_SIZE-1 : 0]                   fw_data,
    output reg                                      fw_valid,
    input  wire                                     fw_ready,

    // SRAM Data Array Readout Interface
    input  wire [ADDR_SIZE-1 : 0]                   ib_addr,
    input  wire [_BLOCK_SIZE-1 : 0]                 ib_data,
    input  wire                                     ib_valid,
    output reg                                      ib_ready,

    // Direct Synchronous Status from tag_array
    input  wire                                     fsm_accessed,
    input  wire                                     fsm_hit,
    input  wire                                     fsm_miss_ready,   // 1 when victim eviction (if any) accepted

    // MSHR Pipeline Tracking Interface
    output reg                                      mshr_fin_valid,
    output reg                                      mshr_fin_is_hit,
    output reg  [MSHR_ADDR_W-1 : 0]                 mshr_fin_id,
    output reg                                      miss_trigger
);

    localparam STATE_IDLE    = 1'b0;
    localparam STATE_COMPARE = 1'b1;

    reg cur_state, next_state;

    reg [ADDR_SIZE-1 : 0]       addr_keep;
    reg [DATA_SIZE-1 : 0]       data_keep;
    reg [SOURCE_WIDTH-1 : 0]    source_keep;
    reg [2 : 0]                 opcode_keep;
    reg [MSHR_ADDR_W-1 : 0]     mshr_id_keep;
    reg                         write_keep;

    assign in_ready = fw_ready && (cur_state == STATE_IDLE);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cur_state    <= STATE_IDLE;
            addr_keep    <= '0;
            data_keep    <= '0;
            source_keep  <= '0;
            opcode_keep  <= '0;
            mshr_id_keep <= '0;
            write_keep   <= 1'b0;
        end else begin
            cur_state <= next_state;
            if (in_valid && in_ready) begin
                addr_keep    <= in_addr;
                data_keep    <= in_data;
                source_keep  <= in_source;
                opcode_keep  <= in_opcode;
                mshr_id_keep <= in_mshr_id;
                write_keep   <= in_rw;
            end
        end
    end

    wire [_TRANSFER_BITS-1 : 0] word_idx = addr_keep[_OFFSET_BITS-1 -: _TRANSFER_BITS];

    // Drive forward lookup buses glitch-free from state/input registers
    // (Prevents combinational ping-pong loop: fw_addr -> mshr_lookup -> tag_array -> fsm_miss_ready)
    always @* begin
        out_addr        = addr_keep;
        out_data        = ib_data[(word_idx + 1) * DATA_SIZE - 1 -: DATA_SIZE];
        out_source      = source_keep;
        out_opcode      = opcode_keep;
        out_valid       = 1'b0;

        fw_rw           = (cur_state == STATE_IDLE) ? in_rw   : write_keep;
        fw_addr         = (cur_state == STATE_IDLE) ? in_addr : addr_keep;
        fw_data         = (cur_state == STATE_IDLE) ? in_data : data_keep;
        fw_valid        = (cur_state == STATE_IDLE) ? (in_valid && fw_ready) : 1'b1;

        ib_ready        = 1'b0;

        mshr_fin_valid  = 1'b0;
        mshr_fin_is_hit = 1'b0;
        mshr_fin_id     = mshr_id_keep;
        miss_trigger    = 1'b0;

        next_state      = cur_state;

        case (cur_state)
            STATE_IDLE: begin
                if (in_valid && fw_ready) begin
                    next_state = STATE_COMPARE;
                end
            end

            STATE_COMPARE: begin
                if (fsm_accessed) begin
                    if (fsm_hit) begin
                        // CACHE HIT: Immediate response & early MSHR slot release
                        mshr_fin_valid  = out_ready;
                        mshr_fin_is_hit = 1'b1;
                        mshr_fin_id     = mshr_id_keep;
                        ib_ready        = out_ready;
                        out_valid       = 1'b1;

                        if (out_ready) begin
                            next_state = STATE_IDLE;
                        end
                    end else if (fsm_miss_ready) begin
                        // CACHE MISS: Finalize MSHR once tag_array accepts miss/eviction
                        mshr_fin_valid  = 1'b1;
                        mshr_fin_is_hit = 1'b0;
                        mshr_fin_id     = mshr_id_keep;
                        miss_trigger    = 1'b1;
                        next_state      = STATE_IDLE;
                    end
                end
            end

            default: next_state = STATE_IDLE;
        endcase
    end

endmodule: fsm_nb
