#!/usr/bin/env bash
set -e

TS="$(date +%Y%m%d_%H%M)"
OUT_TGZ="/data/namcv10/Cache/fpga/vtcpu_custom_zcu102_${TS}.tar.gz"

tar -czvf "$OUT_TGZ" -C /data/namcv10 \
    Cache/fpga/CUSTOM_RELEASE_2026-11-16_1915.txt \
    Cache/fpga/PERF_COUNTERS_GUIDE.md \
    Cache/fpga/UPDATE_LOG_2026-11-17.md \
    Cache/fpga/vtcpu_custom_cache_zcu102_directboot.bit \
    Cache/fpga/vtcpu_custom_cache_zcu102.bit \
    Cache/fpga/psu_init.tcl \
    Cache/fpga/benchmarks \
    Cache/fpga/vivado_vtcpu_custom/vtcpu_custom_cache_zcu102.runs/impl_1/chip_top_zcu102_wrapper_routed.dcp

echo "Saved archive: $OUT_TGZ"
