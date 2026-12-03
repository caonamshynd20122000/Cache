# Pre-opt_design hook: remove dummy CVA6 VtCPU_unread black-box cells (input-only lint sinks)
set unread_cells [get_cells -quiet -hierarchical -filter {REF_NAME == "VtCPU_unread"}]
if {[llength $unread_cells] > 0} {
    puts "INFO: Removing [llength $unread_cells] dummy VtCPU_unread black-box cell(s) before opt_design..."
    remove_cell $unread_cells
}
