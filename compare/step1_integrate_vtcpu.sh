#!/usr/bin/env bash
# ==============================================================================
# Step 1: Integrate VtCPU into Chipyard as a Generator Submodule
# ==============================================================================
set -euo pipefail

CHIPYARD_DIR="/data/namcv10/chipyard"
VTCPU_DIR="/data/namcv10/Cache/VtCPU"

echo "===================================================================="
echo " [Step 1] Integrating VtCPU into Chipyard"
echo "===================================================================="

# 1. Check directories
if [ ! -d "${CHIPYARD_DIR}" ]; then
    echo "[-] Error: Chipyard directory does not exist at ${CHIPYARD_DIR}" >&2
    exit 1
fi

if [ ! -d "${VTCPU_DIR}" ]; then
    echo "[-] Error: VtCPU directory does not exist at ${VTCPU_DIR}" >&2
    exit 1
fi

# 2. Symlink VtCPU into Chipyard generators
echo "[+] Step 1.1: Updating symlink generators/VtCPU in Chipyard..."
mkdir -p "${CHIPYARD_DIR}/generators"
rm -f "${CHIPYARD_DIR}/generators/VtCPU"
ln -s "${VTCPU_DIR}" "${CHIPYARD_DIR}/generators/VtCPU"

echo "[✓] Symlink created:"
ls -ld "${CHIPYARD_DIR}/generators/VtCPU"

# 3. Check CVA6 submodule
echo ""
echo "[+] Step 1.2: Verifying CVA6 nested submodule..."
if [ -d "${VTCPU_DIR}/src/main/resources/VtCPU/vsrc/cva6" ] && [ "$(ls -A "${VTCPU_DIR}/src/main/resources/VtCPU/vsrc/cva6")" ]; then
    echo "[✓] CVA6 RTL is present."
else
    echo "[!] Warning: CVA6 directory is empty. Initializing submodule..."
    git -C "${VTCPU_DIR}" submodule update --init --recursive
    echo "[✓] CVA6 initialized."
fi

# 4. Check preprocessed verilog files
echo ""
echo "[+] Step 1.3: Verifying preprocessed SystemVerilog source..."
if [ -f "${VTCPU_DIR}/src/main/resources/VtCPU/vsrc/VtCPU.preprocessed.sv" ]; then
    echo "[✓] VtCPU.preprocessed.sv found."
else
    echo "[!] Warning: Preprocessed SV not found. Generating via Makefile..."
    make -C "${VTCPU_DIR}/src/main/resources/VtCPU/vsrc" sim
fi

# 5. Check Chipyard build.sbt wiring
echo ""
echo "[+] Step 1.4: Checking Chipyard build.sbt integration..."
if grep -q "generators/VtCPU" "${CHIPYARD_DIR}/build.sbt"; then
    echo "[✓] Chipyard build.sbt already references generators/VtCPU."
else
    echo "[-] Warning: 'generators/VtCPU' not found in ${CHIPYARD_DIR}/build.sbt."
fi

echo ""
echo "===================================================================="
echo " [Done] VtCPU is successfully linked to Chipyard!"
echo " Next step: Test SBT configuration resolution for VtCPU."
echo "===================================================================="
