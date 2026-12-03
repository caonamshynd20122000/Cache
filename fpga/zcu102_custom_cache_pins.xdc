# ==============================================================================
# zcu102_custom_cache_pins.xdc
# Pin and Timing Constraints for VtCPU + Custom L1 D-Cache on Xilinx ZCU102
# Target Device: xczu9eg-ffvb1156-2-e
# Top Module:    chip_top_zcu102_wrapper
# ==============================================================================

# DRC severity overrides
set_property SEVERITY {WARNING} [get_drc_checks BIVC-1]
set_property SEVERITY {WARNING} [get_drc_checks NSTD-1]
set_property SEVERITY {WARNING} [get_drc_checks UCIO-1]

# ------------------------------------------------------------------------------
# 1. 300 MHz Differential System Clock (Si570 on Bank 64)
# ------------------------------------------------------------------------------
create_clock -period 3.333 -name c0_sys_clk_p -waveform {0 1.666} [get_ports c0_sys_clk_p]
set_property -dict {PACKAGE_PIN AL8 IOSTANDARD DIFF_SSTL12_DCI} [get_ports c0_sys_clk_p]
set_property -dict {PACKAGE_PIN AL7 IOSTANDARD DIFF_SSTL12_DCI} [get_ports c0_sys_clk_n]

# ------------------------------------------------------------------------------
# 2. System Reset (CPU_RESET Pushbutton SW10, active-high inside wrapper)
# ------------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN AM13 IOSTANDARD LVCMOS33} [get_ports sys_rst]

# ------------------------------------------------------------------------------
# 3. USB-UART Interface (CP2108 Quad Port, Port 0)
# ------------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN F13 IOSTANDARD LVCMOS33} [get_ports uart_tx]
set_property -dict {PACKAGE_PIN E13 IOSTANDARD LVCMOS33} [get_ports uart_rx]

# ------------------------------------------------------------------------------
# 4. Calibration Complete Status LED (DS38 / LED0)
# ------------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN AJ15 IOSTANDARD LVCMOS33} [get_ports c0_init_calib_complete]

# ------------------------------------------------------------------------------
# 5. DDR4 SDRAM Physical Interface (MT40A256M16GE-075E on PL Bank 64)
# ------------------------------------------------------------------------------
# Command and Control
set_property -dict {PACKAGE_PIN AK8  IOSTANDARD SSTL12_DCI} [get_ports c0_ddr4_act_n]
set_property -dict {PACKAGE_PIN AM8  IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[0]}]
set_property -dict {PACKAGE_PIN AM9  IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[1]}]
set_property -dict {PACKAGE_PIN AP8  IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[2]}]
set_property -dict {PACKAGE_PIN AN8  IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[3]}]
set_property -dict {PACKAGE_PIN AK10 IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[4]}]
set_property -dict {PACKAGE_PIN AJ10 IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[5]}]
set_property -dict {PACKAGE_PIN AP9  IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[6]}]
set_property -dict {PACKAGE_PIN AN9  IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[7]}]
set_property -dict {PACKAGE_PIN AP10 IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[8]}]
set_property -dict {PACKAGE_PIN AP11 IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[9]}]
set_property -dict {PACKAGE_PIN AM10 IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[10]}]
set_property -dict {PACKAGE_PIN AL10 IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[11]}]
set_property -dict {PACKAGE_PIN AM11 IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[12]}]
set_property -dict {PACKAGE_PIN AL11 IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[13]}]
set_property -dict {PACKAGE_PIN AJ7  IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[14]}]
set_property -dict {PACKAGE_PIN AL5  IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[15]}]
set_property -dict {PACKAGE_PIN AJ9  IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_adr[16]}]

set_property -dict {PACKAGE_PIN AK12 IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_ba[0]}]
set_property -dict {PACKAGE_PIN AJ12 IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_ba[1]}]
set_property -dict {PACKAGE_PIN AK7  IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_bg[0]}]

set_property -dict {PACKAGE_PIN AM3  IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_cke[0]}]
set_property -dict {PACKAGE_PIN AK9  IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_odt[0]}]
set_property -dict {PACKAGE_PIN AP2  IOSTANDARD SSTL12_DCI} [get_ports {c0_ddr4_cs_n[0]}]

set_property -dict {PACKAGE_PIN AN7  IOSTANDARD DIFF_SSTL12_DCI} [get_ports {c0_ddr4_ck_t[0]}]
set_property -dict {PACKAGE_PIN AP7  IOSTANDARD DIFF_SSTL12_DCI} [get_ports {c0_ddr4_ck_c[0]}]
set_property -dict {PACKAGE_PIN AH9  IOSTANDARD LVCMOS12}        [get_ports c0_ddr4_reset_n]

# Data Bytes & Strobes
set_property -dict {PACKAGE_PIN AL6 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dm_dbi_n[0]}]
set_property -dict {PACKAGE_PIN AN2 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dm_dbi_n[1]}]

set_property -dict {PACKAGE_PIN AK4 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[0]}]
set_property -dict {PACKAGE_PIN AK5 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[1]}]
set_property -dict {PACKAGE_PIN AN4 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[2]}]
set_property -dict {PACKAGE_PIN AM4 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[3]}]
set_property -dict {PACKAGE_PIN AP4 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[4]}]
set_property -dict {PACKAGE_PIN AP5 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[5]}]
set_property -dict {PACKAGE_PIN AM5 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[6]}]
set_property -dict {PACKAGE_PIN AM6 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[7]}]
set_property -dict {PACKAGE_PIN AK2 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[8]}]
set_property -dict {PACKAGE_PIN AK3 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[9]}]
set_property -dict {PACKAGE_PIN AL1 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[10]}]
set_property -dict {PACKAGE_PIN AK1 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[11]}]
set_property -dict {PACKAGE_PIN AN1 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[12]}]
set_property -dict {PACKAGE_PIN AM1 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[13]}]
set_property -dict {PACKAGE_PIN AP3 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[14]}]
set_property -dict {PACKAGE_PIN AN3 IOSTANDARD POD12_DCI} [get_ports {c0_ddr4_dq[15]}]

set_property -dict {PACKAGE_PIN AP6 IOSTANDARD DIFF_POD12_DCI} [get_ports {c0_ddr4_dqs_c[0]}]
set_property -dict {PACKAGE_PIN AL2 IOSTANDARD DIFF_POD12_DCI} [get_ports {c0_ddr4_dqs_c[1]}]
set_property -dict {PACKAGE_PIN AN6 IOSTANDARD DIFF_POD12_DCI} [get_ports {c0_ddr4_dqs_t[0]}]
set_property -dict {PACKAGE_PIN AL3 IOSTANDARD DIFF_POD12_DCI} [get_ports {c0_ddr4_dqs_t[1]}]

# ------------------------------------------------------------------------------
# 6. Timing Exceptions & Clock Groups
# ------------------------------------------------------------------------------
# Asynchronous Clock Groups: PS FCLK (50MHz) vs DDR4 MIG System Clock (300MHz)
set_clock_groups -asynchronous \
    -group [get_clocks -include_generated_clocks -quiet clk_pl_0] \
    -group [get_clocks -include_generated_clocks -quiet c0_sys_clk_p]
