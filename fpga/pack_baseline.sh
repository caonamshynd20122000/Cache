#!/usr/bin/env bash
set -e

TS="$(date +%Y%m%d_%H%M)"
OUT_TGZ="/data/namcv10/Cache/fpga/vtcpu_baseline_zcu102_${TS}.tar.gz"

tar -czvf "$OUT_TGZ" -C /data/namcv10 \
    Cache/fpga/BASELINE_RELEASE_2026-11-16_1427.txt \
    Cache/fpga/PERF_COUNTERS_GUIDE.md \
    Cache/fpga/UPDATE_LOG_2026-11-17.md \
    Cache/fpga/vtcpu_baseline_zcu102.bit \
    Cache/fpga/psu_init.tcl \
    Cache/fpga/benchmarks \
    Cache/fpga/remove_unread_pre_opt.tcl \
    Cache/fpga/resume_impl_baseline.tcl \
    Cache/fpga/rebuild_baseline_fast.tcl \
    Cache/fpga/run_xsim_trace.sh \
    Cache/fpga/sim_xsim/tb_chip_top_zcu102_wrapper.sv \
    Cache/fpga/sim_xsim/work_baseline/xsim_trace.log \
    Cache/fpga/vivado_vtcpu_baseline/vtcpu_baseline_zcu102.runs/impl_1/chip_top_zcu102_wrapper_routed.dcp \
    chipyard/fpga/chip_top_zcu102_wrapper.sv \
    chipyard/sims/verilator/generated-src/chipyard.harness.TestHarness.VtSingleCPUV2VerilatorConfig/gen-collateral/TLROM.sv \
    chipyard/sims/verilator/generated-src/chipyard.harness.TestHarness.VtSingleCPUV2VerilatorConfig/gen-collateral/TLToAXI4.sv

echo "Saved archive: $OUT_TGZ"
