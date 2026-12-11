# ==============================================================================
# File: verify_v6a_ws_routed.tcl
# Description: Open routed ZCU102 DCP, verify RAMB36E2/SLEEP pin connections
#              inside L1 D-Cache (dcache), check utilization/timing/power/DRC,
#              and export v6a_ws_reports/*.
# ==============================================================================

set script_dir [file normalize [file dirname [info script]]]
set default_dcp "${script_dir}/vivado_vtcpu_custom/vtcpu_custom_cache_zcu102.runs/impl_1/chip_top_zcu102_wrapper_routed.dcp"
set default_out "${script_dir}/v6a_ws_reports"

set dcp_path [expr {[llength $argv] >= 1 ? [lindex $argv 0] : $default_dcp}]
set out_dir  [expr {[llength $argv] >= 2 ? [lindex $argv 1] : $default_out}]

if {![file exists $dcp_path]} {
    puts "ERROR: Routed DCP not found: $dcp_path"
    exit 1
}

file mkdir $out_dir
puts "INFO: Opening routed checkpoint: $dcp_path"
open_checkpoint $dcp_path

puts "=================================================================="
puts " 1. CHECK RAMB36E2 PRIMITIVES & SLEEP PINS IN L1D (dcache)"
puts "=================================================================="
set bram_cells [lsort [get_cells -quiet -hier -filter {NAME =~ *tile/dcache/* && IS_PRIMITIVE && REF_NAME =~ RAMB36*}]]
puts "Found [llength $bram_cells] RAMB36* primitive(s) in *tile/dcache/*:"

set active_sleep_cnt 0
set tied_sleep_cnt 0
foreach c $bram_cells {
    set ref [get_property REF_NAME $c]
    set sp [get_pins -quiet -of_objects $c -filter {REF_PIN_NAME == SLEEP}]
    set sn "<NONE>"
    if {[llength $sp] > 0} {
        set sn [get_nets -quiet -of_objects $sp]
        if {$sn eq "" || [string match "*const0*" $sn] || [string match "*const1*" $sn] || [string match "*GND*" $sn] || [string match "*VCC*" $sn]} {
            incr tied_sleep_cnt
        } else {
            incr active_sleep_cnt
        }
    } else {
        incr tied_sleep_cnt
    }
    puts [format {  [%s] %-75s SLEEP <= %s} $ref $c $sn]
}
puts "SLEEP Summary: active_driven=${active_sleep_cnt}, tied_or_missing=${tied_sleep_cnt}"

puts "=================================================================="
puts " 2. EXPORTING POST-ROUTE REPORTS -> ${out_dir}"
puts "=================================================================="
set l1d_cell [get_cells -quiet -hier -filter {NAME =~ *tile/dcache}]
if {[llength $l1d_cell] > 0} {
    report_utilization -hierarchical -hierarchical_depth 10 -cells $l1d_cell \
        -file "${out_dir}/utilization_hier_l1d.rpt"
} else {
    puts "WARNING: *tile/dcache cell not found!"
}

report_utilization -hierarchical -hierarchical_depth 6 \
    -file "${out_dir}/utilization_hier_full.rpt"

report_timing_summary -delay_type min_max -report_unconstrained -check_timing_verbose -max_paths 10 \
    -file "${out_dir}/timing_summary_routed.rpt"

report_power \
    -file "${out_dir}/power_routed.rpt"

report_drc \
    -file "${out_dir}/drc_routed.rpt"

puts "INFO: Reports written cleanly to ${out_dir}"
puts "=================================================================="

close_design
exit 0
