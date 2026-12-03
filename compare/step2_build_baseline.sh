#!/usr/bin/env bash
# ==============================================================================
# Step 2: Build VtCPU Baseline Simulator in Chipyard (Verilator)
# ==============================================================================
set -eo pipefail

CHIPYARD_DIR="/data/namcv10/chipyard"
CONFIG="${1:-VtSingleCPUV2VerilatorConfig}"
JOBS="${2:-$(nproc)}"

echo "===================================================================="
echo " [Step 2] Building Baseline Simulator for: ${CONFIG}"
echo "===================================================================="

# 1. Environment Activation
echo "[+] Step 2.1: Sourcing Conda and Chipyard environment..."
cd "${CHIPYARD_DIR}"

# Temporarily disable nounset (+u) because Conda activate scripts check unset vars
set +u

CONDA_INITIALIZED=0
for p in "/data/namcv10/miniforge3" "/home/namcv10/miniforge3" "${HOME}/miniforge3"; do
    if [ -f "${p}/etc/profile.d/conda.sh" ]; then
        export PATH="${p}/bin:${PATH}"
        source "${p}/etc/profile.d/conda.sh"
        CONDA_INITIALIZED=1
        echo "[✓] Sourced conda profile from: ${p}"
        break
    fi
done

if [ "${CONDA_INITIALIZED}" -eq 0 ]; then
    if type conda >/dev/null 2>&1; then
        source "$(conda info --base)/etc/profile.d/conda.sh"
    else
        echo "[-] Error: Conda not found in standard paths (/data/namcv10/miniforge3, /home/namcv10/miniforge3)." >&2
        exit 1
    fi
fi

# Source Chipyard env.sh (activates /data/namcv10/chipyard/.conda-env)
source "${CHIPYARD_DIR}/env.sh"

echo "[✓] Environment active:"
echo "    - Conda prefix: ${CONDA_PREFIX:-unknown}"
echo "    - Python:       $(python3 --version 2>&1)"
echo "    - Verilator:    $(verilator --version 2>&1 | head -n 1)"
echo "    - Target Config:${CONFIG}"

# 2. Build Verilator Simulator
echo ""
echo "[+] Step 2.2: Building Verilator simulator (parallel jobs: ${JOBS})..."
cd "${CHIPYARD_DIR}/sims/verilator"

make CONFIG="${CONFIG}" -j"${JOBS}"

# 3. Verify simulator binary
BIN_PATH="${CHIPYARD_DIR}/sims/verilator/simulator-chipyard.harness-${CONFIG}"
echo ""
echo "[+] Step 2.3: Checking generated simulator binary..."
if [ -f "${BIN_PATH}" ]; then
    echo "===================================================================="
    echo " [✓] Build SUCCEEDED!"
    echo " Binary: ${BIN_PATH}"
    echo " Size:   $(du -h "${BIN_PATH}" | cut -f1)"
    echo " Next: Step 3 will run a benchmark and compute Miss Rate & AMAT."
    echo "===================================================================="
else
    echo "[-] Error: Simulator binary ${BIN_PATH} was not found." >&2
    exit 1
fi
