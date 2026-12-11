#!/usr/bin/env bash
# ==============================================================================
# File: run_v6a_ws_step3.sh
# Description: Step 3 (WS3) — Vivado ZCU102 Build, Post-Route Verification
#              (RAMB36E2 SLEEP pins, LUT/FF/Timing/Power/DRC), & Release Tarball.
# Usage:
#   /data/namcv10/Cache/fpga/run_v6a_ws_step3.sh
#   /data/namcv10/Cache/fpga/run_v6a_ws_step3.sh --reports-only
# ==============================================================================

set -euo pipefail

FPGA_DIR="/data/namcv10/Cache/fpga"
RPT_DIR="${FPGA_DIR}/v6a_ws_reports"
BUILD_LOG="${FPGA_DIR}/vivado_v6a_ws_build.log"
CHECK_LOG="${RPT_DIR}/check_sleep_and_reports.log"
DCP_PATH="${FPGA_DIR}/vivado_vtcpu_custom/vtcpu_custom_cache_zcu102.runs/impl_1/chip_top_zcu102_wrapper_routed.dcp"
VIVADO_SETTINGS="/tools/Xilinx/Vivado/2024.2/settings64.sh"

mkdir -p /data/namcv10/tmp
export TMPDIR=/data/namcv10/tmp
export TEMP=/data/namcv10/tmp
export TMP=/data/namcv10/tmp

if ! command -v vivado >/dev/null 2>&1; then
  if [ -f "$VIVADO_SETTINGS" ]; then
    set +u
    # shellcheck disable=SC1090
    source "$VIVADO_SETTINGS"
    set -u
  else
    echo "ERROR: Vivado 2024.2 settings64.sh not found at $VIVADO_SETTINGS"
    exit 1
  fi
fi

mkdir -p "$RPT_DIR"
cd "$FPGA_DIR"

MODE="${1:-all}"

if [ "$MODE" != "--reports-only" ]; then
  echo "=================================================================="
  echo " [Step 3.1] Vivado Synth -> Impl -> Bitstream (rebuild_custom_fast.tcl)"
  echo " Log: ${BUILD_LOG}"
  echo "=================================================================="
  vivado -mode batch -nojournal -nolog \
    -source "${FPGA_DIR}/rebuild_custom_fast.tcl" 2>&1 | tee "$BUILD_LOG"
fi

echo "=================================================================="
echo " [Step 3.2] Verify RAMB36E2/SLEEP & Export Post-Route Reports"
echo " Log: ${CHECK_LOG}"
echo "=================================================================="
vivado -mode batch -nojournal -nolog \
  -source "${FPGA_DIR}/verify_v6a_ws_routed.tcl" \
  -tclargs "$DCP_PATH" "$RPT_DIR" 2>&1 | tee "$CHECK_LOG"

echo "=================================================================="
echo " [Step 3.3] Acceptance Summary (v6a_ws)"
echo "=================================================================="
echo "--- RAMB36E2 SLEEP Pins ---"
grep -E "Found .* RAMB36|SLEEP <=|SLEEP Summary" "$CHECK_LOG" || true

echo ""
echo "--- L1D Utilization (Target: LUT<=5500, FF<=2500, RAMB36=8) ---"
grep -E "Instance|Module|dcache|way_sd|u_way_sd|tag_array|mshr_inst|d_array" "${RPT_DIR}/utilization_hier_l1d.rpt" | head -n 25 || true

echo ""
echo "--- Timing Summary @ 50 MHz (Target: WNS>0, TNS=0, WHS>0) ---"
grep -A 4 "WNS(ns)" "${RPT_DIR}/timing_summary_routed.rpt" | head -n 8 || true

echo ""
echo "--- Power Summary ---"
grep -E "Total On-Chip Power|Dynamic|Device Static|chiptop_inst|dcache" "${RPT_DIR}/power_routed.rpt" | head -n 15 || true

echo ""
echo "--- DRC Errors ---"
grep -E "Total DRC Violations|Errors:|ERROR:" "${RPT_DIR}/drc_routed.rpt" | head -n 10 || true

echo "=================================================================="
echo " [Step 3.4] Packaging Release Tarball"
echo "=================================================================="
TS="$(date +%Y%m%d_%H%M)"
OUT_TGZ="${FPGA_DIR}/vtcpu_custom_v6a_ws_zcu102_${TS}.tar.gz"
STAGING="/data/namcv10/tmp/pkg_v6a_ws_${TS}"
rm -rf "$STAGING"
mkdir -p "${STAGING}/benchmarks" "${STAGING}/reports"

cp -f "${FPGA_DIR}/vtcpu_custom_cache_zcu102.bit" "$STAGING/"
cp -f "${FPGA_DIR}/psu_init.tcl" "$STAGING/"
cp -f "${FPGA_DIR}/benchmarks/"*_fpga.bin "${STAGING}/benchmarks/"
cp -f "$DCP_PATH" "$STAGING/"
cp -f "${RPT_DIR}/"*.rpt "${RPT_DIR}/check_sleep_and_reports.log" "${STAGING}/reports/"

cat > "${STAGING}/V6A_WS_RELEASE_NOTES.md" << EOF
# VtCPU Custom L1 D-Cache (v6a_ws / v6a_atd_dirty) — ZCU102 Release

- Build Timestamp: ${TS}
- RTL Baseline: v6a (commit aa0a7d5) + Dynamic Way-Shutdown (Sampled-Set ATD 16x8 + Dirty-Flush Guard + 2-Cycle RAMB36E2 SLEEP via xpm_memory_spram)
- Verification:
  - Standalone RTL: 25/25 PASS (17 smoke + 3 deadlock + 5 way-shutdown regression)
  - Full-SoC Verilator: 10/10 FPGA benchmarks PASS (0 assertion errors)
  - Vivado ZCU102 Post-Route reports & SLEEP check attached in reports/
EOF

tar -czvf "$OUT_TGZ" -C "$STAGING" .
rm -rf "$STAGING"

echo "=================================================================="
echo " DONE! Release tarball created:"
ls -lh "$OUT_TGZ"
echo "=================================================================="
