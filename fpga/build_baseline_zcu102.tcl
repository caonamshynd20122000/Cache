# ==============================================================================
# build_baseline_zcu102.tcl
# Build Bitstream for VtCPU BASELINE (Default Rocket NonBlockingDCache) on ZCU102
# ==============================================================================

catch { config_webtalk -user off }

set project_name "vtcpu_baseline_zcu102"
set project_dir  "./vivado_vtcpu_baseline"
set part         "xczu9eg-ffvb1156-2-e"

set CHIPYARD_DIR "/data/namcv10/chipyard"
set GEN_DIR      "${CHIPYARD_DIR}/sims/verilator/generated-src/chipyard.harness.TestHarness.VtSingleCPUV2VerilatorConfig/gen-collateral"
set VTC_VSRC     "/data/namcv10/VtCPU/src/main/resources/VtCPU/vsrc"
set PINS_XDC     "/data/namcv10/Cache/fpga/zcu102_custom_cache_pins.xdc"

file delete -force $project_dir
create_project $project_name $project_dir -part $part
set_property board_part xilinx.com:zcu102:part0:3.4 [current_project]

# 1. PS Block Design & Dual-Master DDR4 Subsystem (Exact Golden ZCU102 Flow)
puts "INFO: Generating Block Design (Zynq PS with HPM0_LPD & Dual-Master DDR4)..."
create_bd_design "zynq_ps_subsystem"
set ps [create_bd_cell -type ip -vlnv xilinx.com:ip:zynq_ultra_ps_e zynq_ultra_ps_e_0]
apply_bd_automation -rule xilinx.com:bd_rule:zynq_ultra_ps_e -config {apply_board_preset "1"} $ps

set_property -dict [list \
    CONFIG.PSU__FPGA_PL0_ENABLE                {1}  \
    CONFIG.PSU__CRL_APB__PL0_REF_CTRL__FREQMHZ {50} \
    CONFIG.PSU__USE__M_AXI_GP0                 {0}  \
    CONFIG.PSU__USE__M_AXI_GP1                 {0}  \
    CONFIG.PSU__USE__M_AXI_GP2                 {1}  \
    CONFIG.PSU__MAXIGP2__DATA_WIDTH            {32} \
] $ps

create_bd_port -dir O -type clk fclk_clk0
connect_bd_net [get_bd_pins zynq_ultra_ps_e_0/pl_clk0] [get_bd_ports fclk_clk0]
create_bd_port -dir O -type rst pl_resetn0
connect_bd_net [get_bd_pins zynq_ultra_ps_e_0/pl_resetn0] [get_bd_ports pl_resetn0]
connect_bd_net [get_bd_pins zynq_ultra_ps_e_0/maxihpm0_lpd_aclk] [get_bd_pins zynq_ultra_ps_e_0/pl_clk0]

set rst_0 [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset rst_0]
connect_bd_net [get_bd_pins zynq_ultra_ps_e_0/pl_clk0]    [get_bd_pins rst_0/slowest_sync_clk]
connect_bd_net [get_bd_pins zynq_ultra_ps_e_0/pl_resetn0]  [get_bd_pins rst_0/ext_reset_in]

set ddr4_smc [create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect ddr4_smc]
set_property -dict [list CONFIG.NUM_SI {2} CONFIG.NUM_MI {1} CONFIG.NUM_CLKS {2}] $ddr4_smc

set mem_axi4_0 [create_bd_intf_port -mode Slave -vlnv xilinx.com:interface:aximm_rtl:1.0 mem_axi4_0]
set_property -dict [list CONFIG.PROTOCOL {AXI4} CONFIG.DATA_WIDTH {64} CONFIG.ADDR_WIDTH {32}] $mem_axi4_0

connect_bd_intf_net [get_bd_intf_ports mem_axi4_0] [get_bd_intf_pins ddr4_smc/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins zynq_ultra_ps_e_0/M_AXI_HPM0_LPD] [get_bd_intf_pins ddr4_smc/S01_AXI]
connect_bd_net [get_bd_pins zynq_ultra_ps_e_0/pl_clk0]   [get_bd_pins ddr4_smc/aclk]
connect_bd_net [get_bd_pins rst_0/interconnect_aresetn] [get_bd_pins ddr4_smc/aresetn]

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
connect_bd_net [get_bd_pins mig_ddr4_0/c0_ddr4_ui_clk]  [get_bd_pins ddr4_smc/aclk1]

set rst_mig [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset rst_mig]
connect_bd_net [get_bd_pins mig_ddr4_0/c0_ddr4_ui_clk]      [get_bd_pins rst_mig/slowest_sync_clk]
connect_bd_net [get_bd_pins rst_0/peripheral_reset]         [get_bd_pins rst_mig/ext_reset_in]
connect_bd_net [get_bd_pins rst_mig/peripheral_aresetn]     [get_bd_pins mig_ddr4_0/c0_ddr4_aresetn]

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

assign_bd_address
set_property range  256M       [get_bd_addr_segs {mem_axi4_0/SEG_mig_ddr4_0_C0_DDR4_ADDRESS_BLOCK}]
set_property offset 0x80000000 [get_bd_addr_segs {mem_axi4_0/SEG_mig_ddr4_0_C0_DDR4_ADDRESS_BLOCK}]

set_property range  256M       [get_bd_addr_segs {zynq_ultra_ps_e_0/Data/SEG_mig_ddr4_0_C0_DDR4_ADDRESS_BLOCK}]
set_property offset 0x80000000 [get_bd_addr_segs {zynq_ultra_ps_e_0/Data/SEG_mig_ddr4_0_C0_DDR4_ADDRESS_BLOCK}]

set_property CONFIG.ASSOCIATED_BUSIF {mem_axi4_0} [get_bd_ports fclk_clk0]

validate_bd_design
save_bd_design
generate_target all [get_files zynq_ps_subsystem.bd]
make_wrapper -files [get_files ${project_dir}/${project_name}.srcs/sources_1/bd/zynq_ps_subsystem/zynq_ps_subsystem.bd] -top
add_files -norecurse [glob ${project_dir}/${project_name}.gen/sources_1/bd/zynq_ps_subsystem/hdl/*.v]
close_bd_design [get_bd_designs zynq_ps_subsystem]

# 2. Add Baseline RTL Sources
puts "INFO: Adding Baseline RTL source files..."
read_verilog -sv ${VTC_VSRC}/VtCPU.fpga.preprocessed.sv
read_verilog -sv ${CHIPYARD_DIR}/fpga/chip_top_zcu102_wrapper.sv

set all_files [concat [glob -nocomplain "${GEN_DIR}/*.sv"] [glob -nocomplain "${GEN_DIR}/*.v"]]
set count 0

foreach f $all_files {
    set fname [file tail $f]
    # Chi bo file sim testbench va ban CPU sim
    if {$fname eq "TestDriver.v" || $fname eq "TestHarness.sv" || \
        $fname eq "SimDRAM.sv"   || $fname eq "SimUART.sv"    || \
        $fname eq "VtCPU.preprocessed.sv"} {
        continue
    }
    # Giu lai NonBlockingDCache.sv mac dinh!
    read_verilog -sv $f
    incr count
}
puts "INFO: Loaded $count synthesizable collateral files (including NonBlockingDCache.sv)."

# 3. Add Constraints
add_files -fileset constrs_1 $PINS_XDC
set_property top chip_top_zcu102_wrapper [get_filesets sources_1]

# KHONG SET CO USE_CUSTOM_CACHE!
set_property verilog_define [list SYNTHESIS=1 FPGA=1] [get_filesets sources_1]
update_compile_order -fileset sources_1
puts "INFO: Hierarchy and compile order updated for BASELINE."

# 4. Synthesis & Implementation
launch_runs impl_1 -to_step write_bitstream -jobs 8
wait_on_run impl_1

set bit_file [get_property DIRECTORY [get_runs impl_1]]/chip_top_zcu102_wrapper.bit
set target_bit "/data/namcv10/Cache/fpga/vtcpu_baseline_zcu102.bit"

if {[file exists $bit_file]} {
    file copy -force $bit_file $target_bit
    puts "=================================================================="
    puts "SUCCESS: Baseline Bitstream generated at $target_bit"
    puts "=================================================================="
} else {
    puts "ERROR: Baseline Bitstream generation failed."
}

close_project
exit
