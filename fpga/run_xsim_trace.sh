#!/usr/bin/env bash
# ==============================================================================
# run_xsim_trace.sh
# Post-Synthesis Functional Simulation on Vivado xsim (No FPGA Board Needed)
# Uses synthesized .dcp -> netlist.v + behavioral PS/DDR4 mock testbench
# Usage:
#   bash /data/namcv10/Cache/fpga/run_xsim_trace.sh [baseline|custom] [bin_file] [max_cycles]
# ==============================================================================
set -e

if ! command -v vivado >/dev/null 2>&1; then
    if [ -d "/tools/Xilinx/Vivado/2024.2/bin" ]; then
        export PATH="/tools/Xilinx/Vivado/2024.2/bin:$PATH"
    elif [ -f "/tools/Xilinx/Vivado/2024.2/settings64.sh" ]; then
        source /tools/Xilinx/Vivado/2024.2/settings64.sh
    fi
fi

MODE="${1:-baseline}"
BIN_FILE="${2:-/data/namcv10/Cache/fpga/benchmarks/vvadd_fpga.bin}"
MAX_CYCLES="${3:-50000}"

SIM_DIR="/data/namcv10/Cache/fpga/sim_xsim/work_${MODE}"
if [ "$MODE" = "custom" ]; then
    DCP_FILE="/data/namcv10/Cache/fpga/vivado_vtcpu_custom/vtcpu_custom_cache_zcu102.runs/synth_1/chip_top_zcu102_wrapper.dcp"
else
    DCP_FILE="/data/namcv10/Cache/fpga/vivado_vtcpu_baseline/vtcpu_baseline_zcu102.runs/synth_1/chip_top_zcu102_wrapper.dcp"
fi

mkdir -p "$SIM_DIR"
cd "$SIM_DIR"

echo "=================================================================="
echo " Vivado Post-Synthesis Functional Simulation (No-Board Trace)"
echo " Mode:       $MODE"
echo " Checkpoint: $DCP_FILE"
echo " Benchmark:  $BIN_FILE"
echo " Max Cycles: $MAX_CYCLES"
echo " Work Dir:   $SIM_DIR"
echo "=================================================================="

if [ ! -f "$DCP_FILE" ]; then
    echo "ERROR: Synthesized checkpoint not found: $DCP_FILE"
    echo "Please run Step 1 first:"
    echo "  /tools/Xilinx/Vivado/2024.2/bin/vivado -mode batch -source /data/namcv10/Cache/fpga/synth_only_${MODE}.tcl"
    exit 1
fi

# 1. Export functional simulation netlist from .dcp if needed
if [ ! -f "${SIM_DIR}/netlist_raw.v" ] || [ "$DCP_FILE" -nt "${SIM_DIR}/netlist_raw.v" ]; then
    echo "[1/4] Exporting post-synthesis functional netlist from .dcp..."
    vivado -mode batch -nojournal -nolog \
        -source /data/namcv10/Cache/fpga/export_netlist.tcl \
        -tclargs "$DCP_FILE" "${SIM_DIR}/netlist_raw.v" > export_netlist.log 2>&1 || {
        echo "ERROR: export_netlist.tcl failed! Tail of export_netlist.log:"
        tail -n 30 export_netlist.log
        exit 1
    }
else
    echo "[1/4] Reusing existing ${SIM_DIR}/netlist_raw.v (up-to-date with .dcp)..."
fi

# Strip black-box stub module zynq_ps_subsystem_wrapper(_bb) and map instance to behavioral mock
awk '
    /^module zynq_ps_subsystem_wrapper(_bb)?([ (]|$)/ { skip=1 }
    !skip {
        gsub(/zynq_ps_subsystem_wrapper_bb/, "zynq_ps_subsystem_wrapper")
        print
    }
    skip && /^endmodule/ { skip=0 }
' "${SIM_DIR}/netlist_raw.v" > "${SIM_DIR}/netlist.v"

# 2. Generate xsim Tcl scripts (batch run + GUI waveform viewer)
cat << 'EOF' > "${SIM_DIR}/xsim_run.tcl"
catch { log_wave /tb_chip_top_zcu102_wrapper/dut/* }
catch { log_wave /tb_chip_top_zcu102_wrapper/dut/zynq_ps_inst/* }
catch { log_wave /tb_chip_top_zcu102_wrapper/dut/chiptop_inst/* }
run all
quit
EOF

cat << EOF > "${SIM_DIR}/open_wave.tcl"
open_wave_database ${SIM_DIR}/fpga_wrapper_${MODE}.wdb
EOF

# 3. Compile netlist + testbench with xvlog
echo "[2/4] Compiling netlist.v + testbench with xvlog..."
rm -rf xsim.dir
xvlog /tools/Xilinx/Vivado/2024.2/data/verilog/src/glbl.v "${SIM_DIR}/netlist.v" > xvlog.log 2>&1 || {
    echo "ERROR: xvlog (netlist.v) failed! Tail of xvlog.log:"
    tail -n 30 xvlog.log
    exit 1
}
xvlog -sv /data/namcv10/Cache/fpga/sim_xsim/tb_chip_top_zcu102_wrapper.sv >> xvlog.log 2>&1 || {
    echo "ERROR: xvlog (testbench) failed! Tail of xvlog.log:"
    tail -n 30 xvlog.log
    exit 1
}

# 4. Elaborate with xelab (use work.xpm_memory_spram inside netlist.v, not -L xpm)
echo "[3/4] Elaborating post-synth netlist with xelab..."
xelab -debug typical -L work -L unisims_ver work.tb_chip_top_zcu102_wrapper work.glbl -s sim_snapshot > xelab.log 2>&1 || {
    echo "ERROR: xelab failed! Tail of xelab.log:"
    tail -n 30 xelab.log
    exit 1
}

# 5. Run simulation with xsim
echo "[4/4] Running xsim trace..."
xsim sim_snapshot \
    -tclbatch "${SIM_DIR}/xsim_run.tcl" \
    -wdb "${SIM_DIR}/fpga_wrapper_${MODE}.wdb" \
    -testplusarg "BIN=${BIN_FILE}" \
    -testplusarg "MAX_CYCLES=${MAX_CYCLES}" | tee xsim_trace.log

echo "=================================================================="
echo " Waveform saved to: ${SIM_DIR}/fpga_wrapper_${MODE}.wdb"
echo " Trace log saved:   ${SIM_DIR}/xsim_trace.log"
echo " Open Waveform GUI: /tools/Xilinx/Vivado/2024.2/bin/vivado -mode gui -source ${SIM_DIR}/open_wave.tcl"
echo "=================================================================="
