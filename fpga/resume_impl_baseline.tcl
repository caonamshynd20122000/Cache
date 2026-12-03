# ==============================================================================
# resume_impl_baseline.tcl
# Reuses already-completed synth_1, attaches pre-opt hook to strip dummy
# VtCPU_unread black-box cells, and runs impl_1 -> write_bitstream.
# ==============================================================================

catch { config_webtalk -user off }

set xpr_path   "/data/namcv10/Cache/fpga/vivado_vtcpu_baseline/vtcpu_baseline_zcu102.xpr"
set hook_tcl   "/data/namcv10/Cache/fpga/remove_unread_pre_opt.tcl"
set target_bit "/data/namcv10/Cache/fpga/vtcpu_baseline_zcu102.bit"

puts "INFO: Opening $xpr_path (reusing completed synth_1)..."
open_project $xpr_path

set_property STEPS.OPT_DESIGN.TCL.PRE $hook_tcl [get_runs impl_1]

puts "INFO: Resetting impl_1 only and launching impl_1 -> write_bitstream..."
reset_run impl_1
launch_runs impl_1 -to_step write_bitstream -jobs 8
wait_on_run impl_1

set status [get_property STATUS [get_runs impl_1]]
puts "INFO: impl_1 finished with status: $status"

set bit_file [get_property DIRECTORY [get_runs impl_1]]/chip_top_zcu102_wrapper.bit
if {[file exists $bit_file]} {
    file copy -force $bit_file $target_bit
    puts "=================================================================="
    puts "SUCCESS: Updated Baseline Bitstream generated at $target_bit"
    puts "=================================================================="
} else {
    puts "ERROR: Bitstream generation failed. Check impl_1 runme.log."
    close_project
    exit 1
}

close_project
exit 0
