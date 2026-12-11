// ============================================================================
// Module: xilinx_single_port_ram_no_change
// Description: Single-port BRAM primitive with Byte-Wide Write Enable and
//              Dynamic Way-Shutdown RAMB36E2 SLEEP support (v6a_ws).
//   - Under `ifdef SYNTHESIS: Instantiates Xilinx xpm_memory_sdpram (SDP mode
//     supports 512x64 in ONE single RAMB36E2 bank instead of 2 in xpm_memory_spram)
//     with MEMORY_PRIMITIVE("block"), WAKEUP_TIME("use_sleep_pin"),
//     READ_LATENCY_B(1), mutual-exclusive Port-A write / Port-B read so Vivado
//     wires way_sleep directly to 8 hardware RAMB36E2/SLEEP pins.
//   - Under simulation (`else): Behavioral RAM + strict 2-cycle wakeup checker.
// ============================================================================
module xilinx_single_port_ram_no_change #(
  parameter RAM_WIDTH = 32,
  parameter RAM_DEPTH = 32*1324,
  parameter RAM_PERFORMANCE = "HIGH_PERFORMANCE",
  parameter INIT_FILE = ""
) (
  input  [clogb2(RAM_DEPTH-1)-1:0] addra,
  input  [RAM_WIDTH-1:0]           dina,
  input                            clka,
  // Byte-wide write enable mask [(RAM_WIDTH/8)-1:0]
  input  [(RAM_WIDTH/8)-1:0]       wea,
  input                            ena,
  input                            sleep,
  input                            rsta,
  input                            regcea,
  output [RAM_WIDTH-1:0]           douta
);

localparam integer ADDR_WIDTH = clogb2(RAM_DEPTH-1);
localparam integer RD_LATENCY = (RAM_PERFORMANCE == "LOW_LATENCY") ? 1 : 2;

`ifdef SYNTHESIS

  wire sdp_wr_en = ena && !sleep && (|wea);
  wire sdp_rd_en = ena && !sleep && !(|wea);

  xpm_memory_sdpram #(
    .ADDR_WIDTH_A        (ADDR_WIDTH),
    .ADDR_WIDTH_B        (ADDR_WIDTH),
    .AUTO_SLEEP_TIME     (0),
    .BYTE_WRITE_WIDTH_A  (8),
    .CASCADE_HEIGHT      (0),
    .CLOCKING_MODE       ("common_clock"),
    .ECC_MODE            ("no_ecc"),
    .MEMORY_INIT_FILE    ("none"),
    .MEMORY_INIT_PARAM   ("0"),
    .MEMORY_OPTIMIZATION ("true"),
    .MEMORY_PRIMITIVE    ("block"),
    .MEMORY_SIZE         (RAM_WIDTH * RAM_DEPTH),
    .MESSAGE_CONTROL     (0),
    .READ_DATA_WIDTH_B   (RAM_WIDTH),
    .READ_LATENCY_B      (RD_LATENCY),
    .READ_RESET_VALUE_B  ("0"),
    .RST_MODE_A          ("SYNC"),
    .RST_MODE_B          ("SYNC"),
    .SIM_ASSERT_CHK      (0),
    .USE_MEM_INIT        (1),
    .WAKEUP_TIME         ("use_sleep_pin"),
    .WRITE_DATA_WIDTH_A  (RAM_WIDTH),
    .WRITE_MODE_B        ("read_first")
  ) u_xpm_sdpram (
    .sleep          (sleep),
    .clka           (clka),
    .ena            (sdp_wr_en),
    .wea            (wea),
    .addra          (addra),
    .dina           (dina),
    .injectsbiterra (1'b0),
    .injectdbiterra (1'b0),
    .clkb           (clka),
    .rstb           (rsta),
    .enb            (sdp_rd_en),
    .regceb         (regcea),
    .addrb          (addra),
    .doutb          (douta),
    .sbiterrb       (),
    .dbiterrb       ()
  );

`else

reg [RAM_WIDTH-1:0] BRAM [RAM_DEPTH-1:0];
reg [RAM_WIDTH-1:0] ram_data = {RAM_WIDTH{1'b0}};
reg [1:0]           sleep_wake_cnt = 2'd0;

generate
  if (INIT_FILE != "") begin: use_init_file
    initial
      $readmemh(INIT_FILE, BRAM, 0, RAM_DEPTH-1);
  end else begin: init_bram_to_zero
    integer ram_index;
    initial
      for (ram_index = 0; ram_index < RAM_DEPTH; ram_index = ram_index + 1)
        BRAM[ram_index] = {RAM_WIDTH{1'b0}};
  end
endgenerate

// RAMB36E2 SLEEP protocol checker (UG573):
//   - ena MUST be 0 whenever sleep == 1
//   - ena MUST remain 0 for 2 full clock edges after sleep falls (1 -> 0)
always @(posedge clka) begin
  if (rsta) begin
    sleep_wake_cnt <= 2'd0;
  end else begin
    if (sleep) begin
      sleep_wake_cnt <= 2'd2;
    end else if (sleep_wake_cnt != 2'd0) begin
      sleep_wake_cnt <= sleep_wake_cnt - 2'd1;
    end

    if (ena && (sleep || (sleep_wake_cnt != 2'd0))) begin
      $display("[FATAL][RAMB36E2 SLEEP VIOLATION] %m: ena=1 while sleep=%b sleep_wake_cnt=%0d at time %0t",
               sleep, sleep_wake_cnt, $time);
      $fatal(1);
    end
  end
end

// Unified single clocked process per BRAM bank (fast Verilator evaluation)
integer byte_i;
always @(posedge clka) begin
  if (ena && !sleep) begin
    if (|wea) begin
      for (byte_i = 0; byte_i < RAM_WIDTH/8; byte_i = byte_i + 1) begin
        if (wea[byte_i]) begin
          BRAM[addra][(byte_i+1)*8-1 -: 8] <= dina[(byte_i+1)*8-1 -: 8];
        end
      end
    end else begin
      ram_data <= BRAM[addra];
    end
  end
end

generate
  if (RAM_PERFORMANCE == "LOW_LATENCY") begin: no_output_register
    assign douta = ram_data;
  end else begin: output_register
    reg [RAM_WIDTH-1:0] douta_reg = {RAM_WIDTH{1'b0}};

    always @(posedge clka)
      if (rsta)
        douta_reg <= {RAM_WIDTH{1'b0}};
      else if (regcea)
        douta_reg <= ram_data;

    assign douta = douta_reg;
  end
endgenerate

`endif

function integer clogb2;
  input integer depth;
    for (clogb2=0; depth>0; clogb2=clogb2+1)
      depth = depth >> 1;
endfunction

endmodule
