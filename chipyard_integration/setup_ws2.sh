#!/usr/bin/env bash
# ==============================================================================
# setup_ws2.sh — Portable Setup Script for VtCPU + Custom L1 D-Cache (v6a)
#
# Usage:
#   ./chipyard_integration/setup_ws2.sh [PATH_TO_CHIPYARD]
#
# What it does:
#   1. Rewrites Cache_Full/rtl_2/cache_custom.f using the local repo path
#      (so Verilator, iverilog, and Vivado work regardless of username/path).
#   2. If PATH_TO_CHIPYARD is provided:
#      - Links $CHIPYARD/generators/VtCPU -> <repo>/VtCPU
#      - Copies fpga/chip_top_zcu102_wrapper.sv into $CHIPYARD/fpga/
#      - Applies build.sbt & sims/verilator/Makefile patches (if not applied)
#      - Prints exact command to install gen-collateral overrides after Chisel gen
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
RTL_DIR="${REPO_ROOT}/Cache_Full/rtl_2"
CHIPYARD_DIR="${1:-}"

echo "[1/3] Updating ${RTL_DIR}/cache_custom.f for local path: ${RTL_DIR}"
sed "s|__RTL_DIR__|${RTL_DIR}|g" "${RTL_DIR}/cache_custom_rel.f" > "${RTL_DIR}/cache_custom.f"
echo "      Done."

echo "[2/3] Quick standalone verification command (iverilog, ~2s):"
echo "      iverilog -g2012 -DMULTIWAY -f ${RTL_DIR}/cache_custom.f ${REPO_ROOT}/compare/tb_l1_dcache_smoke.sv -o /tmp/smoke.vvp && vvp /tmp/smoke.vvp"
echo "      iverilog -g2012 -DMULTIWAY -f ${RTL_DIR}/cache_custom.f ${REPO_ROOT}/compare/tb_v6a_deadlock_reg.sv -o /tmp/reg.vvp && vvp /tmp/reg.vvp"

if [ -z "$CHIPYARD_DIR" ]; then
  echo "[3/3] No CHIPYARD_DIR argument passed. Re-run with:"
  echo "      $0 /path/to/chipyard"
  exit 0
fi

CHIPYARD_DIR="$(cd "$CHIPYARD_DIR" && pwd)"
echo "[3/3] Integrating into Chipyard at: ${CHIPYARD_DIR}"

# Symlink VtCPU generator
if [ -L "${CHIPYARD_DIR}/generators/VtCPU" ] || [ ! -e "${CHIPYARD_DIR}/generators/VtCPU" ]; then
  ln -sfn "${REPO_ROOT}/VtCPU" "${CHIPYARD_DIR}/generators/VtCPU"
  echo "      Linked ${CHIPYARD_DIR}/generators/VtCPU -> ${REPO_ROOT}/VtCPU"
else
  echo "      WARNING: ${CHIPYARD_DIR}/generators/VtCPU exists and is not a symlink; skipped."
fi

# Copy ZCU102 FPGA wrapper
mkdir -p "${CHIPYARD_DIR}/fpga"
cp -p "${SCRIPT_DIR}/fpga/chip_top_zcu102_wrapper.sv" "${CHIPYARD_DIR}/fpga/"
echo "      Copied chip_top_zcu102_wrapper.sv -> ${CHIPYARD_DIR}/fpga/"

# Apply build.sbt patch (check first so it is idempotent)
if git -C "$CHIPYARD_DIR" apply --check "${SCRIPT_DIR}/patches/chipyard_build_sbt.patch" 2>/dev/null; then
  git -C "$CHIPYARD_DIR" apply "${SCRIPT_DIR}/patches/chipyard_build_sbt.patch"
  echo "      Applied chipyard_build_sbt.patch"
else
  echo "      INFO: chipyard_build_sbt.patch already applied (or build.sbt differs); please verify manually."
fi

# Apply sims/verilator/Makefile patch (check first so it is idempotent)
if git -C "$CHIPYARD_DIR" apply --check "${SCRIPT_DIR}/patches/chipyard_verilator_makefile.patch" 2>/dev/null; then
  git -C "$CHIPYARD_DIR" apply "${SCRIPT_DIR}/patches/chipyard_verilator_makefile.patch"
  echo "      Applied chipyard_verilator_makefile.patch"
else
  echo "      INFO: chipyard_verilator_makefile.patch already applied (or Makefile differs); please verify manually."
fi

# If gen-collateral already exists, offer to copy the 7 patched SV overrides
GENCOL="${CHIPYARD_DIR}/sims/verilator/generated-src/chipyard.harness.TestHarness.VtSingleCPUV2VerilatorConfig/gen-collateral"
if [ -d "$GENCOL" ]; then
  cp -p "${SCRIPT_DIR}/gen_collateral_overrides/"*.sv "$GENCOL/"
  echo "      Installed 7 patched gen-collateral SV overrides into ${GENCOL}"
else
  echo ""
  echo "NEXT STEP after Chisel generates VtSingleCPUV2VerilatorConfig collateral:"
  echo "  cp -p ${SCRIPT_DIR}/gen_collateral_overrides/*.sv \\"
  echo "        ${GENCOL}/"
fi

echo ""
echo "Build & run Full-SoC Verilator (Custom L1D v6a):"
echo "  cd ${CHIPYARD_DIR}/sims/verilator"
echo "  make CONFIG=VtSingleCPUV2VerilatorConfig USE_CUSTOM_CACHE=1 CACHE_ROOT=${REPO_ROOT} -j4"
echo "  ./simulator-chipyard.harness-VtSingleCPUV2VerilatorConfig-custom-cache \\"
echo "    +permissive +loadmem=${REPO_ROOT}/fpga/benchmarks/qsort_large_fpga.riscv +max-cycles=5000000 \\"
echo "    +permissive-off ${REPO_ROOT}/fpga/benchmarks/qsort_large_fpga.riscv"
