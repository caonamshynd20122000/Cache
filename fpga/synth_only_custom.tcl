# ==============================================================================
# synth_only_custom.tcl
# Runs ONLY Synthesis (synth_1) on existing vivado_vtcpu_custom project
# (Reuses cached DDR4 MIG & SmartConnect out-of-context IP synthesis runs!)
# Produces:
#   /data/namcv10/Cache/fpga/vivado_vtcpu_custom/vtcpu_custom_cache_zcu102.runs/synth_1/chip_top_zcu102_wrapper.dcp
# ==============================================================================

catch { config_webtalk -user off }

set xpr_path "/data/namcv10/Cache/fpga/vivado_vtcpu_custom/vtcpu_custom_cache_zcu102.xpr"
set dcp_path "/data/namcv10/Cache/fpga/vivado_vtcpu_custom/vtcpu_custom_cache_zcu102.runs/synth_1/chip_top_zcu102_wrapper.dcp"

puts "INFO: Opening existing project $xpr_path (preserving BD IP synthesis cache)..."
open_project $xpr_path

# Ensure way_shutdown_ctrl.sv (v6a_ws) and XPM_MEMORY library are registered
set way_sd_file "/data/namcv10/Cache/Cache_Full/rtl_2/way_shutdown_ctrl.sv"
if {[llength [get_files -quiet $way_sd_file]] == 0} {
    add_files -fileset sources_1 -norecurse $way_sd_file
    set_property file_type SystemVerilog [get_files $way_sd_file]
    update_compile_order -fileset sources_1
    puts "INFO: Added $way_sd_file to sources_1."
}
set_property XPM_LIBRARIES {XPM_CDC XPM_MEMORY XPM_FIFO} [current_project]

puts "INFO: Resetting synth_1 and launching synth_1 only (no implementation)..."
reset_run synth_1
launch_runs synth_1 -jobs 8
wait_on_run synth_1

set status [get_property STATUS [get_runs synth_1]]
puts "INFO: synth_1 finished with status: $status"

if {[file exists $dcp_path]} {
    puts "=================================================================="
    puts "SUCCESS: Post-Synthesis Checkpoint ready at:"
    puts "  $dcp_path"
    puts "=================================================================="
} else {
    puts "ERROR: synth_1 failed to produce $dcp_path. Check synth_1/runme.log."
    close_project
    exit 1
}

close_project
exit 0
