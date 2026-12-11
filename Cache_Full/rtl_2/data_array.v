// ============================================================================
// File: data_array.v
// Module: data_array
// Description: Multi-Way SRAM Cache Data Storage Array (v6a BRAM EN Gated)
// Architecture:
//   - 8 x RAMB36E2 (each 64-bit wide x 512 deep = 32 KiB total, 1:1 Iso-Spec)
//   - Per-way EN gating: en[i] = valid && way_en[i]
//       * Idle / Stall            -> 0/8 BRAMs enabled
//       * Write/Refill/Snoop/Evict-> 1/8 BRAMs enabled (87.5% dynamic power cut)
//       * Speculative S0 Read     -> Only valid ways enabled
//   - Direct 64-bit word datapath (eliminates 512-bit dummy replication buses)
// ============================================================================

`timescale 1ns / 100ps

`ifndef CFG_TOTAL_SIZE
    `define CFG_TOTAL_SIZE 262144        // Default: 32 KiB (262,144 bits)
`endif

`ifndef CFG_NUM_WAYS
    `define CFG_NUM_WAYS 8               // Default: 8-Way Set-Associative
`endif

`ifndef CFG_DATA_ELEMENTS
    `define CFG_DATA_ELEMENTS 64         // Default: 64 Bytes per line (512 bits)
`endif

`ifndef CFG_LATENCY
    `define CFG_LATENCY 1                // Default: 1-cycle synchronous SRAM read latency
`endif

module data_array #(
    parameter   ADDR_SIZE              = 32,
    parameter   DATA_SIZE              = 64,
    parameter   DATA_ELEMENTS          = `CFG_DATA_ELEMENTS,
    parameter   TOTAL_SIZE             = `CFG_TOTAL_SIZE,
    parameter   LATENCY                = `CFG_LATENCY,
    parameter   NUM_WAYS               = `CFG_NUM_WAYS,
    parameter   SET_REPLACEMENT_POLICY = "NMRU",

    localparam  _BLOCK_SIZE            = DATA_ELEMENTS * 8,
    localparam  _NUM_LINES             = TOTAL_SIZE / _BLOCK_SIZE / NUM_WAYS,
    localparam  _OFFSET_BITS           = $clog2(DATA_ELEMENTS),
    localparam  _LINE_BITS             = $clog2(_NUM_LINES),
    localparam  _NUM_TRANSFER          = _BLOCK_SIZE / DATA_SIZE,
    localparam  _TRANSFER_BITS         = (_NUM_TRANSFER > 1) ? $clog2(_NUM_TRANSFER) : 1,
    localparam  _WORD_DEPTH            = _NUM_LINES * _NUM_TRANSFER,
    localparam  _WORD_ADDR_BITS        = $clog2(_WORD_DEPTH),
    localparam  _BYTES_PER_WORD        = DATA_SIZE / 8
) (
    input  wire                                         clk,
    input  wire                                         rst_n,

    output wire                                         busy,
    input  wire                                         valid,
    input  wire [NUM_WAYS-1 : 0]                        way_en,
    input  wire [NUM_WAYS-1 : 0]                        way_sleep,
    input  wire [ADDR_SIZE-1 : 0]                       addr,
    input  wire                                         write,
    input  wire [_BYTES_PER_WORD-1 : 0]                 in_byteen,

`ifdef MULTIWAY
    input  wire [$clog2(NUM_WAYS)-1 : 0]                way,
    input  wire [$clog2(NUM_WAYS)-1 : 0]                read_way,
`endif

    input  wire [DATA_SIZE-1 : 0]                       in_word_data,
    input  wire                                         write_all,

    output wire [DATA_SIZE-1 : 0]                       out_word_data
);

    assign busy = 1'b0;

    wire [_WORD_ADDR_BITS-1 : 0] word_ram_addr;
    generate
        if (_NUM_TRANSFER > 1) begin : g_word_addr_multi
            assign word_ram_addr = addr[_LINE_BITS+_OFFSET_BITS-1 : _OFFSET_BITS-_TRANSFER_BITS];
        end else begin : g_word_addr_single
            assign word_ram_addr = addr[_LINE_BITS+_OFFSET_BITS-1 : _OFFSET_BITS];
        end
    endgenerate

    wire write_click = valid && (write | write_all);

    wire [_BYTES_PER_WORD-1 : 0] word_byte_mask =
        write_all   ? {_BYTES_PER_WORD{1'b1}} :
        write_click ? in_byteen               : {_BYTES_PER_WORD{1'b0}};

    wire [NUM_WAYS-1 : 0]        en;
    wire [_BYTES_PER_WORD-1 : 0] word_wren      [0 : NUM_WAYS-1];
    wire [DATA_SIZE-1 : 0]       out_word_array [0 : NUM_WAYS-1];

    genvar i;
    generate
        for (i = 0; i < NUM_WAYS; i = i + 1) begin : g_data_ways
            // Per-way BRAM EN gating + Way-Shutdown SLEEP lock:
            // disable unused/idle/sleeping banks to cut RAMB36E2 power
            assign en[i] = valid && way_en[i] && !way_sleep[i];

`ifdef MULTIWAY
            assign word_wren[i] = (write_click && (way == i)) ? word_byte_mask : {_BYTES_PER_WORD{1'b0}};
`else
            assign word_wren[i] = write_click ? word_byte_mask : {_BYTES_PER_WORD{1'b0}};
`endif

            mem_model #(
                .MEM_WIDTH (DATA_SIZE),
                .MEM_DEPTH (_WORD_DEPTH),
                .MEM_TYPE  ("XILINX_LOW")
            ) data_array_inst (
                .clk      (clk),
                .rst_n    (rst_n),
                .sleep    (way_sleep[i]),
                .wren     (word_wren[i]),
                .en       (en[i]),
                .in_addr  (word_ram_addr),
                .in_data  (in_word_data),
                .out_data (out_word_array[i])
            );
        end
    endgenerate

`ifdef MULTIWAY
    assign out_word_data = out_word_array[read_way];
`else
    assign out_word_data = out_word_array[0];
`endif

endmodule: data_array
