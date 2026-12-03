# ==============================================================================
# export_netlist.tcl
# Opens post-synthesis .dcp, replaces zynq_ps_inst with a black box so the
# testbench's behavioral PS+DDR4 mock is used, and exports functional Verilog
# netlist (netlist_raw.v) for Vivado xsim.
#
# Usage:
#   vivado -mode batch -source /data/namcv10/Cache/fpga/export_netlist.tcl -tclargs <dcp_path> <out_verilog>
# ==============================================================================

catch { config_webtalk -user off }

if { $argc < 2 } {
    puts "ERROR: Usage: vivado -mode batch -source export_netlist.tcl -tclargs <dcp_path> <out_verilog>"
    exit 1
}

set dcp_path [lindex $argv 0]
set out_verilog [lindex $argv 1]

if { ![file exists $dcp_path] } {
    puts "ERROR: Checkpoint not found: $dcp_path"
    exit 1
}

puts "INFO: Opening synthesized checkpoint $dcp_path ..."
open_checkpoint $dcp_path

puts "INFO: Converting zynq_ps_inst to black box for behavioral PS/DDR4 simulation..."
update_design -cells [get_cells zynq_ps_inst] -black_box

puts "INFO: Writing post-synthesis functional simulation netlist to $out_verilog ..."
write_verilog -mode funcsim -force $out_verilog

close_design
puts "INFO: Export netlist complete."
exit 0
