# ==============================================================================
# rebuild_custom_fast.tcl
# Re-runs ONLY synth_1 and impl_1 on existing vivado_vtcpu_custom project
# (Reuses cached DDR4 MIG & SmartConnect out-of-context IP synthesis runs!)
# ==============================================================================

catch { config_webtalk -user off }
set_param general.maxThreads 2

set xpr_path   "/data/namcv10/Cache/fpga/vivado_vtcpu_custom/vtcpu_custom_cache_zcu102.xpr"
set hook_tcl   "/data/namcv10/Cache/fpga/remove_unread_pre_opt.tcl"
set target_bit "/data/namcv10/Cache/fpga/vtcpu_custom_cache_zcu102_directboot.bit"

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

# Disable Incremental Synthesis to save ~2.5 GB RAM during synth_design
set_property AUTO_INCREMENTAL_CHECKPOINT 0 [get_runs synth_1]
set_property INCREMENTAL_CHECKPOINT "" [get_runs synth_1]
set_property STEPS.OPT_DESIGN.TCL.PRE $hook_tcl [get_runs impl_1]

puts "INFO: Resetting synth_1 and launching synth_1 -> impl_1 -> write_bitstream (-jobs 2, maxThreads 2)..."
reset_run synth_1
launch_runs impl_1 -to_step write_bitstream -jobs 2
wait_on_run impl_1

set status [get_property STATUS [get_runs impl_1]]
puts "INFO: impl_1 finished with status: $status"

set bit_file [get_property DIRECTORY [get_runs impl_1]]/chip_top_zcu102_wrapper.bit
if {[file exists $bit_file]} {
    file copy -force $bit_file $target_bit
    file copy -force $bit_file "/data/namcv10/Cache/fpga/vtcpu_custom_cache_zcu102.bit"
    puts "=================================================================="
    puts "SUCCESS: Updated Custom Cache Bitstream generated at $target_bit"
    puts "=================================================================="
} else {
    puts "ERROR: Bitstream generation failed. Check impl_1 runme.log."
    close_project
    exit 1
}

close_project
exit 0
