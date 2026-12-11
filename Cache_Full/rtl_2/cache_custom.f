# ==============================================================================
# File: cache_custom.f
# Description: Verilator Compilation Filelist for Custom Non-Blocking L1 D-Cache
# Target Top:  l1_dcache_wrapper (instantiated inside Chipyard VtCPUTile.sv)
# Order:       Bottom-up dependency order (Packages -> Leaf Primitives -> Top)
# ==============================================================================

# ------------------------------------------------------------------------------
# 0. Include Directories
# ------------------------------------------------------------------------------
+incdir+/data/namcv10/Cache/Cache_Full/rtl_2
+incdir+/data/namcv10/Cache/Cache_Full/rtl_2/tilelinkC

# ------------------------------------------------------------------------------
# 1. TileLink Protocol Package (Must be compiled first for `import tl_pkg::*;`)
# ------------------------------------------------------------------------------
/data/namcv10/Cache/Cache_Full/rtl_2/tilelinkC/tl_pkg.sv

# ------------------------------------------------------------------------------
# 2. Base Digital & Memory Primitives
# ------------------------------------------------------------------------------
/data/namcv10/Cache/Cache_Full/rtl_2/D_FF.v
/data/namcv10/Cache/Cache_Full/rtl_2/counter_offset.v
/data/namcv10/Cache/Cache_Full/rtl_2/ad_edge_detect.v
/data/namcv10/Cache/Cache_Full/rtl_2/priority_encoder.v
/data/namcv10/Cache/Cache_Full/rtl_2/OR_gate.v
/data/namcv10/Cache/Cache_Full/rtl_2/ram_dp.v
/data/namcv10/Cache/Cache_Full/rtl_2/xilinx_single_port_ram_no_change.v
/data/namcv10/Cache/Cache_Full/rtl_2/mem_model.v

# ------------------------------------------------------------------------------
# 3. CAM & Security Address Translation Subsystem (Used by fetch_unit & controller)
# ------------------------------------------------------------------------------
/data/namcv10/Cache/Cache_Full/rtl_2/PRNG.v
/data/namcv10/Cache/Cache_Full/rtl_2/random_fill_engine.v
/data/namcv10/Cache/Cache_Full/rtl_2/cam_srl.v
/data/namcv10/Cache/Cache_Full/rtl_2/cam_bram.v
/data/namcv10/Cache/Cache_Full/rtl_2/cam.v
/data/namcv10/Cache/Cache_Full/rtl_2/secure_address_translator.v

# ------------------------------------------------------------------------------
# 4. Cache Configuration, Tag/Data SRAM Arrays & Refill/Writeback Controllers
#    Note: tag_array.v defines `module custom_tag_array` (avoids Chipyard tag_array.sv collision)
# ------------------------------------------------------------------------------
/data/namcv10/Cache/Cache_Full/rtl_2/register_file.v
/data/namcv10/Cache/Cache_Full/rtl_2/tag_array.v
/data/namcv10/Cache/Cache_Full/rtl_2/data_array.v
/data/namcv10/Cache/Cache_Full/rtl_2/read_controller.v
/data/namcv10/Cache/Cache_Full/rtl_2/write_controller.v
/data/namcv10/Cache/Cache_Full/rtl_2/fetch_unit.sv

# ------------------------------------------------------------------------------
# 5. Non-Blocking Pipeline (MSHR, Channel C Engine, FSM, Controller & Wrapper)
# ------------------------------------------------------------------------------
/data/namcv10/Cache/Cache_Full/rtl_2/tilelinkC/tl_mshr.sv
/data/namcv10/Cache/Cache_Full/rtl_2/tilelinkC/tl_channel_c_engine.sv
/data/namcv10/Cache/Cache_Full/rtl_2/fsm_nb.v
/data/namcv10/Cache/Cache_Full/rtl_2/way_shutdown_ctrl.sv
/data/namcv10/Cache/Cache_Full/rtl_2/cache_controller_nb.v
/data/namcv10/Cache/Cache_Full/rtl_2/cache_system_tl_top.sv
/data/namcv10/Cache/Cache_Full/rtl_2/l1_dcache_wrapper.sv

# ------------------------------------------------------------------------------
# Excluded Legacy / Standalone Modules (Not instantiated in l1_dcache_wrapper):
#   - fifo.v & request_translator.v : Legacy blocking queue (`module fifo` also
#     collides with CVA6 PULP common_cells `fifo_v1.sv`).
#   - main_memory_bram.v            : Standalone testbench RAM (Chipyard uses SimDRAM).
#   - tilelinkC/tl_adapter.sv       : Legacy blocking TileLink adapter.
# ------------------------------------------------------------------------------
# /data/namcv10/Cache/Cache_Full/rtl_2/fifo.v
# /data/namcv10/Cache/Cache_Full/rtl_2/request_translator.v
# /data/namcv10/Cache/Cache_Full/rtl_2/main_memory_bram.v
# /data/namcv10/Cache/Cache_Full/rtl_2/tilelinkC/tl_adapter.sv
