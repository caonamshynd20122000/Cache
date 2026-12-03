#!/usr/bin/env bash
# ==============================================================================
# run_build_bitstream.sh
# Automated Vivado Bitstream Build for VtCPU with Custom L1 D-Cache on ZCU102
# ==============================================================================
set -eo pipefail

SCRIPT_DIR="/data/namcv10/Cache/fpga"
TCL_SCRIPT="${SCRIPT_DIR}/build_custom_cache_zcu102.tcl"
LOG_FILE="${SCRIPT_DIR}/vivado_build_bitstream.log"

echo "=================================================================="
echo " Starting ZCU102 Bitstream Build: VtCPU + Custom L1 D-Cache"
echo " Target Board: Xilinx ZCU102 (xczu9eg-ffvb1156-2-e)"
echo " Log file:     ${LOG_FILE}"
echo "=================================================================="

# 1. Kích hoạt môi trường Chipyard Conda
if [ -f "/data/namcv10/chipyard/env.sh" ]; then
    echo "[1/3] Sourcing Chipyard environment..."
    source /data/namcv10/chipyard/env.sh
fi

# 2. Kiểm tra công cụ Vivado
if ! command -v vivado &> /dev/null; then
    echo "Vivado CLI not in PATH. Searching for Xilinx installation..."
    VIVADO_SETTINGS=$(find /tools/Xilinx/Vivado /opt/Xilinx/Vivado -maxdepth 3 -name "settings64.sh" 2>/dev/null | head -n 1 || true)
    if [ -n "${VIVADO_SETTINGS}" ] && [ -f "${VIVADO_SETTINGS}" ]; then
        echo "Found Vivado settings at ${VIVADO_SETTINGS}, sourcing..."
        source "${VIVADO_SETTINGS}"
    else
        echo "ERROR: Vivado not found in PATH or standard directories!"
        echo "Please run: source <path_to_vivado>/settings64.sh first."
        exit 1
    fi
fi

echo "[2/3] Using Vivado: $(which vivado)"

# 3. Chạy tổng hợp và tạo Bitstream trong thư mục làm việc của Cache
cd "${SCRIPT_DIR}"
MODE="${1:-all}"

case "${MODE}" in
  validate)
    echo "[3/3] Running Vivado in VALIDATE_ONLY mode..."
    vivado -mode batch -nojournal -nolog -source "${TCL_SCRIPT}" -tclargs validate_only > "${LOG_FILE}" 2>&1
    ;;
  --bg|bg)
    echo "[3/3] Launching full Synthesis, Implementation & Bitstream in background..."
    rm -f "${LOG_FILE}"
    nohup vivado -mode batch -nojournal -nolog -source "${TCL_SCRIPT}" > "${LOG_FILE}" 2>&1 < /dev/null &
    PID=$!
    echo "=================================================================="
    echo " Vivado Build started in background (PID: ${PID})"
    echo " Monitor with: tail -f ${LOG_FILE}"
    echo " Stop with:    kill ${PID}"
    echo "=================================================================="
    exit 0
    ;;
  *)
    echo "[3/3] Running full Synthesis, Implementation & Bitstream generation..."
    vivado -mode batch -nojournal -nolog -source "${TCL_SCRIPT}" 2>&1 | tee "${LOG_FILE}"
    ;;
esac

if [ -f "${SCRIPT_DIR}/vtcpu_custom_cache_zcu102.bit" ]; then
    echo "=================================================================="
    echo " SUCCESS! Bitstream generated:"
    ls -lh "${SCRIPT_DIR}/vtcpu_custom_cache_zcu102.bit"
    echo "=================================================================="
else
    echo "Build finished. Check log at: ${LOG_FILE}"
fi
