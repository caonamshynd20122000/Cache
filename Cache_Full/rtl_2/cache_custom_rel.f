# ==============================================================================
# File: cache_custom.f
# Description: Verilator Compilation Filelist for Custom Non-Blocking L1 D-Cache
# Target Top:  l1_dcache_wrapper (instantiated inside Chipyard VtCPUTile.sv)
# Order:       Bottom-up dependency order (Packages -> Leaf Primitives -> Top)
# ==============================================================================

# ------------------------------------------------------------------------------
# 0. Include Directories
# ------------------------------------------------------------------------------
+incdir+__RTL_DIR__
+incdir+__RTL_DIR__/tilelinkC

# ------------------------------------------------------------------------------
# 1. TileLink Protocol Package (Must be compiled first for `import tl_pkg::*;`)
# ------------------------------------------------------------------------------
__RTL_DIR__/tilelinkC/tl_pkg.sv

# ------------------------------------------------------------------------------
# 2. Base Digital & Memory Primitives
# ------------------------------------------------------------------------------
__RTL_DIR__/D_FF.v
__RTL_DIR__/counter_offset.v
__RTL_DIR__/ad_edge_detect.v
__RTL_DIR__/priority_encoder.v
__RTL_DIR__/OR_gate.v
__RTL_DIR__/ram_dp.v
__RTL_DIR__/xilinx_single_port_ram_no_change.v
__RTL_DIR__/mem_model.v

# ------------------------------------------------------------------------------
# 3. CAM & Security Address Translation Subsystem (Used by fetch_unit & controller)
# ------------------------------------------------------------------------------
__RTL_DIR__/PRNG.v
__RTL_DIR__/random_fill_engine.v
__RTL_DIR__/cam_srl.v
__RTL_DIR__/cam_bram.v
__RTL_DIR__/cam.v
__RTL_DIR__/secure_address_translator.v

# ------------------------------------------------------------------------------
# 4. Cache Configuration, Tag/Data SRAM Arrays & Refill/Writeback Controllers
#    Note: tag_array.v defines `module custom_tag_array` (avoids Chipyard tag_array.sv collision)
# ------------------------------------------------------------------------------
__RTL_DIR__/register_file.v
__RTL_DIR__/tag_array.v
__RTL_DIR__/data_array.v
__RTL_DIR__/read_controller.v
__RTL_DIR__/write_controller.v
__RTL_DIR__/fetch_unit.sv

# ------------------------------------------------------------------------------
# 5. Non-Blocking Pipeline (MSHR, Channel C Engine, FSM, Controller & Wrapper)
# ------------------------------------------------------------------------------
__RTL_DIR__/tilelinkC/tl_mshr.sv
__RTL_DIR__/tilelinkC/tl_channel_c_engine.sv
__RTL_DIR__/fsm_nb.v
__RTL_DIR__/way_shutdown_ctrl.sv
__RTL_DIR__/cache_controller_nb.v
__RTL_DIR__/cache_system_tl_top.sv
__RTL_DIR__/l1_dcache_wrapper.sv

# ------------------------------------------------------------------------------
# Excluded Legacy / Standalone Modules (Not instantiated in l1_dcache_wrapper):
#   - fifo.v & request_translator.v : Legacy blocking queue (`module fifo` also
#     collides with CVA6 PULP common_cells `fifo_v1.sv`).
#   - main_memory_bram.v            : Standalone testbench RAM (Chipyard uses SimDRAM).
#   - tilelinkC/tl_adapter.sv       : Legacy blocking TileLink adapter.
# ------------------------------------------------------------------------------
# __RTL_DIR__/fifo.v
# __RTL_DIR__/request_translator.v
# __RTL_DIR__/main_memory_bram.v
# __RTL_DIR__/tilelinkC/tl_adapter.sv
