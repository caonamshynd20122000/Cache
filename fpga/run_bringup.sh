#!/usr/bin/env bash
# ==============================================================================
# run_bringup.sh
# Convenience script to execute XSDB Bring-up for VtCPU on ZCU102
# ==============================================================================
set -eo pipefail

SCRIPT_DIR="/data/namcv10/Cache/fpga"
TCL_SCRIPT="${SCRIPT_DIR}/bringup_custom_cache_zcu102.tcl"
ELF_FILE="${1:-}"

# Check xsdb tool
if ! command -v xsdb &> /dev/null; then
    XSDB_SETTINGS=$(find /tools/Xilinx/Vitis /opt/Xilinx/Vitis /tools/Xilinx/Vivado /opt/Xilinx/Vivado -maxdepth 3 -name "settings64.sh" 2>/dev/null | head -n 1 || true)
    if [ -n "${XSDB_SETTINGS}" ] && [ -f "${XSDB_SETTINGS}" ]; then
        source "${XSDB_SETTINGS}"
    fi
fi

if ! command -v xsdb &> /dev/null; then
    echo "ERROR: 'xsdb' tool not found on PATH. Please source Vitis/Vivado settings64.sh."
    exit 1
fi

echo "Using XSDB: $(which xsdb)"
xsdb "${TCL_SCRIPT}" ${ELF_FILE}
