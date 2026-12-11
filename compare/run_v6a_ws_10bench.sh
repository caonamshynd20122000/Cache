#!/usr/bin/env bash
# ==============================================================================
# File: compare/run_v6a_ws_10bench.sh
# Description: Run all 10 FPGA benchmarks (*_fpga.riscv) on Full-SoC Verilator
#              with Custom L1 D-Cache (v6a_ws) and check RTL hardware assertions.
# Usage:
#   ./compare/run_v6a_ws_10bench.sh [LOGDIR]
# ==============================================================================

set -u

SIM_DIR="/data/namcv10/chipyard/sims/verilator"
SIM="${SIM_DIR}/simulator-chipyard.harness-VtSingleCPUV2VerilatorConfig-custom-cache"
BDIR="/data/namcv10/Cache/fpga/benchmarks"
LOGDIR="${1:-/tmp/v6a_ws_verilator_logs}"
MAX_CYCLES="${MAX_CYCLES:-25000000}"

if [ ! -x "$SIM" ]; then
  echo "ERROR: Simulator binary not found or not executable: $SIM"
  echo "Run Step 2.1 first:"
  echo "  source /data/namcv10/chipyard/env.sh"
  echo "  cd $SIM_DIR && make CONFIG=VtSingleCPUV2VerilatorConfig USE_CUSTOM_CACHE=1 -j4"
  exit 1
fi

mkdir -p "$LOGDIR"

BENCHES=(
  vvadd_fpga
  multiply_fpga
  towers_fpga
  median_fpga
  qsort_fpga
  dhrystone_fpga
  mm_fpga
  vvadd_large_fpga
  mm_large_fpga
  qsort_large_fpga
)

echo "=================================================================="
echo " Full-SoC Verilator 10-Benchmark Regression (v6a_ws)"
echo " Simulator  : $SIM"
echo " Benchmarks : $BDIR"
echo " Max Cycles : $MAX_CYCLES"
echo " Log Dir    : $LOGDIR"
echo "=================================================================="

PASS_CNT=0
FAIL_LIST=()

for b in "${BENCHES[@]}"; do
  elf="${BDIR}/${b}.riscv"
  log="${LOGDIR}/${b}.log"

  if [ ! -f "$elf" ]; then
    echo "  [FAIL] ${b} — missing ELF: ${elf}"
    FAIL_LIST+=("$b")
    continue
  fi

  t0=$(date +%s)
  printf ">>> Running %-18s ... " "$b"
  "$SIM" +permissive +loadmem="$elf" +max-cycles="$MAX_CYCLES" +permissive-off "$elf" > "$log" 2>&1
  rc=$?
  t1=$(date +%s)
  dt=$((t1 - t0))

  if [ $rc -eq 0 ] && ! grep -qE "FATAL|SLEEP VIOLATION|DIRTY CNT MISMATCH" "$log"; then
    cyc_info=$(grep -oE "Completed after [0-9]+ cycles|cycles=[0-9]+" "$log" | tail -n 1 || true)
    printf "[PASS] (%3ds) %s\n" "$dt" "$cyc_info"
    PASS_CNT=$((PASS_CNT + 1))
  else
    printf "[FAIL] (rc=%d, %3ds) -> %s\n" "$rc" "$dt" "$log"
    FAIL_LIST+=("$b")
    tail -n 15 "$log" | sed 's/^/    | /'
  fi
done

echo "=================================================================="
echo " SUMMARY: ${PASS_CNT}/${#BENCHES[@]} PASS (logs: ${LOGDIR})"
if [ ${#FAIL_LIST[@]} -gt 0 ]; then
  echo " FAILED : ${FAIL_LIST[*]}"
  echo "=================================================================="
  exit 1
fi
echo "=================================================================="
exit 0
