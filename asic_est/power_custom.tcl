read_liberty /data/namcv10/vortex/hw/syn/libs/NangateOpenCellLibrary_typical.lib
read_verilog /data/namcv10/Cache/asic_est/custom_synth_flat.v
link_design l1_dcache_wrapper
create_clock -name clock -period 5.0 [get_ports clock]
set_power_activity -input -activity 0.1
report_power
exit
