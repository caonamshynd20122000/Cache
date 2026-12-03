#!/usr/bin/env bash
set -e

MODE="${1:-baseline}"
TS="$(date +%Y%m%d_%H%M)"

if [ "$MODE" = "custom" ]; then
    SRC_DIR="/data/namcv10/Cache/fpga/vivado_vtcpu_custom/vtcpu_custom_cache_zcu102.runs/impl_1"
    OUT_TGZ="/data/namcv10/Cache/fpga/custom_routed_dcp_${TS}.tar.gz"
else
    SRC_DIR="/data/namcv10/Cache/fpga/vivado_vtcpu_baseline/vtcpu_baseline_zcu102.runs/impl_1"
    OUT_TGZ="/data/namcv10/Cache/fpga/baseline_routed_dcp_${TS}.tar.gz"
fi

if [ ! -f "${SRC_DIR}/chip_top_zcu102_wrapper_routed.dcp" ]; then
    echo "ERROR: Not found: ${SRC_DIR}/chip_top_zcu102_wrapper_routed.dcp"
    exit 1
fi

tar -czvf "$OUT_TGZ" -C "$SRC_DIR" chip_top_zcu102_wrapper_routed.dcp
echo "Saved: $OUT_TGZ"
