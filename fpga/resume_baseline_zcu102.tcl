# ==============================================================================
# resume_baseline_zcu102.tcl
# Resume synth_1 -> impl_1 -> write_bitstream for VtCPU Baseline (low-RAM mode)
# ==============================================================================

open_project /data/namcv10/Cache/fpga/vivado_vtcpu_baseline/vtcpu_baseline_zcu102.xpr

# Reset và chạy lại synth_1 với 2 jobs để tiết kiệm RAM
reset_run synth_1
launch_runs synth_1 -jobs 2
wait_on_run synth_1

set synth_status [get_property STATUS [get_runs synth_1]]
puts "INFO: synth_1 finished with status: $synth_status"
if {$synth_status ne "synth_design Complete!"} {
    puts "ERROR: synth_1 failed!"
    close_project
    exit 1
}

# Chạy Implementation + Bitstream
reset_run impl_1
launch_runs impl_1 -to_step write_bitstream -jobs 2
wait_on_run impl_1

set impl_status [get_property STATUS [get_runs impl_1]]
puts "INFO: impl_1 finished with status: $impl_status"

set bit_file [get_property DIRECTORY [get_runs impl_1]]/chip_top_zcu102_wrapper.bit
set target_bit "/data/namcv10/Cache/fpga/vtcpu_baseline_zcu102.bit"

if {[file exists $bit_file]} {
    file copy -force $bit_file $target_bit
    puts "=================================================================="
    puts "SUCCESS: Baseline Bitstream generated at $target_bit"
    puts "=================================================================="
} else {
    puts "ERROR: Baseline Bitstream generation failed."
    close_project
    exit 1
}

close_project
exit 0
