# ==============================================================================
# build_custom_cache_zcu102.tcl
# Build Bitstream for VtCPU with Custom L1 Data Cache on Xilinx ZCU102
# Target Part: xczu9eg-ffvb1156-2-e
# ==============================================================================

catch { config_webtalk -user off }

set project_name "vtcpu_custom_cache_zcu102"
set project_dir  "./vivado_vtcpu_custom"
set part         "xczu9eg-ffvb1156-2-e"
set root         [file normalize "."]

# Parse command line arguments
set validate_only 0
if {[llength $argv] > 0 && [lindex $argv 0] eq "validate_only"} {
    set validate_only 1
    puts "INFO: Running in VALIDATE_ONLY mode (stopping before synthesis/implementation)."
}

# Resolve input paths
set SCRIPT_DIR   [file normalize [file dirname [info script]]]
set CHIPYARD_DIR "/data/namcv10/chipyard"
set CACHE_DIR    "/data/namcv10/Cache/Cache_Full/rtl_2"
set GEN_DIR      "${CHIPYARD_DIR}/sims/verilator/generated-src/chipyard.harness.TestHarness.VtSingleCPUV2VerilatorConfig/gen-collateral"
set VTC_VSRC     "/data/namcv10/VtCPU/src/main/resources/VtCPU/vsrc"
set PINS_XDC     "${SCRIPT_DIR}/zcu102_custom_cache_pins.xdc"

file delete -force $project_dir
create_project $project_name $project_dir -part $part
set_property board_part xilinx.com:zcu102:part0:3.4 [current_project]

# ==============================================================================
# 1. PS Block Design & Dual-Master DDR4 Subsystem (Exact Golden ZCU102 Flow)
# ==============================================================================
puts "INFO: Generating Block Design (Zynq PS with HPM0_LPD & Dual-Master DDR4)..."
create_bd_design "zynq_ps_subsystem"
set ps [create_bd_cell -type ip -vlnv xilinx.com:ip:zynq_ultra_ps_e zynq_ultra_ps_e_0]
apply_bd_automation -rule xilinx.com:bd_rule:zynq_ultra_ps_e -config {apply_board_preset "1"} $ps

# Enable PL clock 50MHz and HPM0_LPD (GP2) for direct PS access to DDR4 at 0x80000000
set_property -dict [list \
    CONFIG.PSU__FPGA_PL0_ENABLE                {1}  \
    CONFIG.PSU__CRL_APB__PL0_REF_CTRL__FREQMHZ {50} \
    CONFIG.PSU__USE__M_AXI_GP0                 {0}  \
    CONFIG.PSU__USE__M_AXI_GP1                 {0}  \
    CONFIG.PSU__USE__M_AXI_GP2                 {1}  \
    CONFIG.PSU__MAXIGP2__DATA_WIDTH            {32} \
] $ps

# Connect PL Clock and Reset
create_bd_port -dir O -type clk fclk_clk0
connect_bd_net [get_bd_pins zynq_ultra_ps_e_0/pl_clk0] [get_bd_ports fclk_clk0]
create_bd_port -dir O -type rst pl_resetn0
connect_bd_net [get_bd_pins zynq_ultra_ps_e_0/pl_resetn0] [get_bd_ports pl_resetn0]

# Clock HPM0_LPD with 50MHz PL clock
connect_bd_net [get_bd_pins zynq_ultra_ps_e_0/maxihpm0_lpd_aclk] [get_bd_pins zynq_ultra_ps_e_0/pl_clk0]

set rst_0 [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset rst_0]
connect_bd_net [get_bd_pins zynq_ultra_ps_e_0/pl_clk0]    [get_bd_pins rst_0/slowest_sync_clk]
connect_bd_net [get_bd_pins zynq_ultra_ps_e_0/pl_resetn0]  [get_bd_pins rst_0/ext_reset_in]

# Configure DDR4 SmartConnect with 2 Slave Interfaces:
# S00_AXI: Connected to ChipTop (RISC-V master)
# S01_AXI: Connected to Zynq PS HPM0_LPD (ARM master)
set ddr4_smc [create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect ddr4_smc]
set_property -dict [list CONFIG.NUM_SI {2} CONFIG.NUM_MI {1} CONFIG.NUM_CLKS {2}] $ddr4_smc

set mem_axi4_0 [create_bd_intf_port -mode Slave -vlnv xilinx.com:interface:aximm_rtl:1.0 mem_axi4_0]
set_property -dict [list CONFIG.PROTOCOL {AXI4} CONFIG.DATA_WIDTH {64} CONFIG.ADDR_WIDTH {32}] $mem_axi4_0

# Connect Port 0: ChipTop AXI Master
connect_bd_intf_net [get_bd_intf_ports mem_axi4_0] [get_bd_intf_pins ddr4_smc/S00_AXI]

# Connect Port 1: Zynq PS HPM0_LPD Master
connect_bd_intf_net [get_bd_intf_pins zynq_ultra_ps_e_0/M_AXI_HPM0_LPD] [get_bd_intf_pins ddr4_smc/S01_AXI]

connect_bd_net [get_bd_pins zynq_ultra_ps_e_0/pl_clk0]   [get_bd_pins ddr4_smc/aclk]
connect_bd_net [get_bd_pins rst_0/interconnect_aresetn] [get_bd_pins ddr4_smc/aresetn]

# DDR4 MIG Configuration (MT40A256M16GE-075E on Bank 64) - Parameter based
set mig [create_bd_cell -type ip -vlnv xilinx.com:ip:ddr4 mig_ddr4_0]
set_property -dict [list \
    CONFIG.C0.DDR4_TimePeriod        {833} \
    CONFIG.C0.DDR4_InputClockPeriod  {3332} \
    CONFIG.C0.DDR4_MemoryPart        {MT40A256M16GE-075E} \
    CONFIG.C0.DDR4_DataWidth         {16} \
    CONFIG.C0.DDR4_AxiDataWidth      {128} \
    CONFIG.C0.DDR4_AxiAddressWidth   {29} \
    CONFIG.C0.DDR4_AxiIDWidth        {4} \
    CONFIG.C0.DDR4_AxiSelection      {true} \
] $mig

connect_bd_intf_net [get_bd_intf_pins ddr4_smc/M00_AXI] [get_bd_intf_pins mig_ddr4_0/C0_DDR4_S_AXI]
connect_bd_net [get_bd_pins mig_ddr4_0/c0_ddr4_ui_clk] [get_bd_pins ddr4_smc/aclk1]

set rst_mig [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset rst_mig]
connect_bd_net [get_bd_pins mig_ddr4_0/c0_ddr4_ui_clk]   [get_bd_pins rst_mig/slowest_sync_clk]
connect_bd_net [get_bd_pins rst_0/peripheral_reset]     [get_bd_pins rst_mig/ext_reset_in]
connect_bd_net [get_bd_pins rst_mig/peripheral_aresetn] [get_bd_pins mig_ddr4_0/c0_ddr4_aresetn]

# External Physical Pins for DDR4
foreach {port_name dir size} {
    c0_ddr4_act_n O 1   c0_ddr4_adr O 17   c0_ddr4_ba O 2    c0_ddr4_bg O 1
    c0_ddr4_cke   O 1   c0_ddr4_odt O 1    c0_ddr4_cs_n O 1  c0_ddr4_ck_t O 1
    c0_ddr4_ck_c  O 1   c0_ddr4_reset_n O 1 c0_init_calib_complete O 1
} {
    if {$size == 1} { create_bd_port -dir $dir $port_name } else { create_bd_port -dir $dir -from [expr {$size - 1}] -to 0 $port_name }
    connect_bd_net [get_bd_pins mig_ddr4_0/$port_name] [get_bd_ports $port_name]
}
foreach {port_name size} { c0_ddr4_dm_dbi_n 2 c0_ddr4_dq 16 c0_ddr4_dqs_c 2 c0_ddr4_dqs_t 2 } {
    create_bd_port -dir IO -from [expr {$size - 1}] -to 0 $port_name
    connect_bd_net [get_bd_pins mig_ddr4_0/$port_name] [get_bd_ports $port_name]
}

set c0_sys_clk [create_bd_intf_port -mode Slave -vlnv xilinx.com:interface:diff_clock_rtl:1.0 c0_sys_clk]
set_property CONFIG.FREQ_HZ {300120048} $c0_sys_clk
connect_bd_intf_net [get_bd_intf_ports c0_sys_clk] [get_bd_intf_pins mig_ddr4_0/C0_SYS_CLK]
create_bd_port -dir I sys_rst
connect_bd_net [get_bd_ports sys_rst] [get_bd_pins mig_ddr4_0/sys_rst]

# Map DDR4 at 0x80000000 (256MB) for BOTH ChipTop and Zynq PS
assign_bd_address
set_property range 256M [get_bd_addr_segs {mem_axi4_0/SEG_mig_ddr4_0_C0_DDR4_ADDRESS_BLOCK}]
set_property offset 0x80000000 [get_bd_addr_segs {mem_axi4_0/SEG_mig_ddr4_0_C0_DDR4_ADDRESS_BLOCK}]

set_property range 256M [get_bd_addr_segs {zynq_ultra_ps_e_0/Data/SEG_mig_ddr4_0_C0_DDR4_ADDRESS_BLOCK}]
set_property offset 0x80000000 [get_bd_addr_segs {zynq_ultra_ps_e_0/Data/SEG_mig_ddr4_0_C0_DDR4_ADDRESS_BLOCK}]

set_property CONFIG.ASSOCIATED_BUSIF {mem_axi4_0} [get_bd_ports fclk_clk0]

validate_bd_design
save_bd_design
generate_target all [get_files zynq_ps_subsystem.bd]
make_wrapper -files [get_files ${project_dir}/${project_name}.srcs/sources_1/bd/zynq_ps_subsystem/zynq_ps_subsystem.bd] -top
add_files -norecurse [glob ${project_dir}/${project_name}.gen/sources_1/bd/zynq_ps_subsystem/hdl/*.v]
close_bd_design [get_bd_designs zynq_ps_subsystem]

# ==============================================================================
# 2. Add RTL Sources (Custom L1 Cache + Chipyard Collateral + CVA6 Core)
# ==============================================================================
puts "INFO: Adding RTL source files for Custom L1 D-Cache..."

# 2.1 Read Custom Cache Package and RTL Modules (Dependency Order matching cache_custom.f)
set custom_cache_files [list \
    "${CACHE_DIR}/tilelinkC/tl_pkg.sv" \
    "${CACHE_DIR}/D_FF.v" \
    "${CACHE_DIR}/counter_offset.v" \
    "${CACHE_DIR}/ad_edge_detect.v" \
    "${CACHE_DIR}/priority_encoder.v" \
    "${CACHE_DIR}/OR_gate.v" \
    "${CACHE_DIR}/ram_dp.v" \
    "${CACHE_DIR}/xilinx_single_port_ram_no_change.v" \
    "${CACHE_DIR}/mem_model.v" \
    "${CACHE_DIR}/PRNG.v" \
    "${CACHE_DIR}/random_fill_engine.v" \
    "${CACHE_DIR}/cam_srl.v" \
    "${CACHE_DIR}/cam_bram.v" \
    "${CACHE_DIR}/cam.v" \
    "${CACHE_DIR}/secure_address_translator.v" \
    "${CACHE_DIR}/register_file.v" \
    "${CACHE_DIR}/tag_array.v" \
    "${CACHE_DIR}/data_array.v" \
    "${CACHE_DIR}/read_controller.v" \
    "${CACHE_DIR}/write_controller.v" \
    "${CACHE_DIR}/fetch_unit.sv" \
    "${CACHE_DIR}/tilelinkC/tl_mshr.sv" \
    "${CACHE_DIR}/tilelinkC/tl_channel_c_engine.sv" \
    "${CACHE_DIR}/fsm_nb.v" \
    "${CACHE_DIR}/way_shutdown_ctrl.sv" \
    "${CACHE_DIR}/cache_controller_nb.v" \
    "${CACHE_DIR}/cache_system_tl_top.sv" \
    "${CACHE_DIR}/l1_dcache_wrapper.sv" \
]

foreach cf $custom_cache_files {
    read_verilog -sv $cf
}
puts "INFO: Successfully loaded [llength $custom_cache_files] Custom Cache RTL modules."

# 2.2 Read FPGA-optimized CPU core and top wrapper
read_verilog -sv ${VTC_VSRC}/VtCPU.fpga.preprocessed.sv
read_verilog -sv ${CHIPYARD_DIR}/fpga/chip_top_zcu102_wrapper.sv

# 2.3 Read all collateral files from gen-collateral (filtering on exact filename)
set all_files [concat [glob -nocomplain "${GEN_DIR}/*.sv"] [glob -nocomplain "${GEN_DIR}/*.v"]]
set count 0

foreach f $all_files {
    set fname [file tail $f]

    # Exclude simulation testbench files, simulation CPU, and Rocket NonBlockingDCache
    if {$fname eq "TestDriver.v" || $fname eq "TestHarness.sv" || \
        $fname eq "SimDRAM.sv"   || $fname eq "SimUART.sv"    || \
        $fname eq "VtCPU.preprocessed.sv" || $fname eq "NonBlockingDCache.sv"} {
        continue
    }

    read_verilog -sv $f
    incr count
}
puts "=================================================================="
puts "INFO: Successfully loaded $count synthesizable collateral files!"
puts "=================================================================="

# ==============================================================================
# 3. Add Constraints & Set Top
# ==============================================================================
if {[file exists $PINS_XDC]} {
    add_files -fileset constrs_1 $PINS_XDC
    puts "INFO: Pin constraints loaded from $PINS_XDC"
} else {
    puts "WARNING: Constraint file not found at $PINS_XDC"
}

set_property top chip_top_zcu102_wrapper [get_filesets sources_1]
set_property XPM_LIBRARIES {XPM_CDC XPM_MEMORY XPM_FIFO} [current_project]
set_property verilog_define [list SYNTHESIS=1 FPGA=1 USE_CUSTOM_CACHE=1 MULTIWAY=1] [get_filesets sources_1]
update_compile_order -fileset sources_1
puts "INFO: Hierarchy and compile order updated successfully with USE_CUSTOM_CACHE=1."

# ==============================================================================
# 4. Validate-only Early Exit
# ==============================================================================
if {$validate_only} {
    puts "INFO: VALIDATE_ONLY completed successfully. Elaboration clean."
    close_project
    exit 0
}

# ==============================================================================
# 5. Synthesis, Implementation, and Bitstream Generation
# ==============================================================================
puts "INFO: Launching Synthesis, Implementation, and Bitstream (8 threads)..."
launch_runs impl_1 -to_step write_bitstream -jobs 8
wait_on_run impl_1

set status [get_property STATUS [get_runs impl_1]]
puts "INFO: impl_1 run finished with status: $status"

set bit_file [get_property DIRECTORY [get_runs impl_1]]/chip_top_zcu102_wrapper.bit
set target_bit "/data/namcv10/Cache/fpga/vtcpu_custom_cache_zcu102.bit"

if {[file exists $bit_file]} {
    file copy -force $bit_file $target_bit
    puts "=================================================================="
    puts "SUCCESS: Bitstream generated successfully at $target_bit"
    puts "=================================================================="
} else {
    puts "ERROR: Bitstream generation failed. Check impl_1 run logs for details."
}

close_project
exit
