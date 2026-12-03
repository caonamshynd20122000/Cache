#!/usr/bin/env bash
# ==============================================================================
# Build & Verify Custom L1 D-Cache After Any Upgrade Phase
# Steps:
#   1. Standalone 12-Scenario TileLink-C Smoke Testbench (iverilog + vvp)
#   2. Rebuild Chipyard Verilator Simulator (USE_CUSTOM_CACHE=1)
#   3. Run Benchmarks (dhrystone & mm)
#   4. Print 3-Way Comparison: VtCPU Baseline vs. Custom Phase 0 vs. Current Phase
#
# Usage:
#   /data/namcv10/Cache/compare/run_phase_test.sh phase1
#   /data/namcv10/Cache/compare/run_phase_test.sh phase2
#   /data/namcv10/Cache/compare/run_phase_test.sh phase1 mm   # single benchmark
# ==============================================================================
set -eo pipefail

PHASE_NAME="${1:-phase1}"
if [ $# -ge 1 ]; then
    shift
fi

CHIPYARD_DIR="/data/namcv10/chipyard"
CONFIG="VtSingleCPUV2VerilatorConfig"
SIM_DIR="${CHIPYARD_DIR}/sims/verilator"
SIMULATOR="${SIM_DIR}/simulator-chipyard.harness-${CONFIG}-custom-cache"
BMARK_DIR="${CHIPYARD_DIR}/.conda-env/riscv-tools/riscv64-unknown-elf/share/riscv-tests/benchmarks"

RTL_FILELIST="/data/namcv10/Cache/Cache_Full/rtl_2/cache_custom.f"
SMOKE_TB="/data/namcv10/Cache/compare/tb_l1_dcache_smoke.sv"

BASE_DIR="/data/namcv10/Cache/compare/results/baseline"
PHASE0_DIR="/data/namcv10/Cache/compare/results/custom_phase0"
OUT_DIR="/data/namcv10/Cache/compare/results/${PHASE_NAME}"

mkdir -p "${OUT_DIR}"

if [ $# -ge 1 ]; then
    BMARKS=("$@")
else
    BMARKS=("dhrystone" "mm")
fi

# ------------------------------------------------------------------------------
# STEP 1: Standalone 17-Scenario Functional & Concurrency Smoke Test
# ------------------------------------------------------------------------------
echo "=============================================================================="
echo " [STEP 1/3] Running Standalone 17-Scenario TileLink-C Smoke Test (${PHASE_NAME})"
echo "=============================================================================="
if command -v iverilog >/dev/null 2>&1 && [ -f "${SMOKE_TB}" ]; then
    SMOKE_BIN="/tmp/tb_l1_dcache_${PHASE_NAME}.vvp"
    iverilog -g2012 -DMULTIWAY -f "${RTL_FILELIST}" "${SMOKE_TB}" -o "${SMOKE_BIN}"
    vvp "${SMOKE_BIN}"
    rm -f "${SMOKE_BIN}"
else
    echo "[INFO] iverilog or smoke testbench not found; skipping Step 1."
fi

# ------------------------------------------------------------------------------
# STEP 2: Activate Chipyard Environment & Rebuild Custom-Cache Verilator Binary
# ------------------------------------------------------------------------------
echo ""
echo "=============================================================================="
echo " [STEP 2/3] Rebuilding Chipyard Verilator Simulator (USE_CUSTOM_CACHE=1)"
echo "=============================================================================="
set +u
for p in "/data/namcv10/miniforge3" "/home/namcv10/miniforge3" "${HOME}/miniforge3"; do
    if [ -f "${p}/etc/profile.d/conda.sh" ]; then
        export PATH="${p}/bin:${PATH}"
        source "${p}/etc/profile.d/conda.sh"
        break
    fi
done
source "${CHIPYARD_DIR}/env.sh"

cd "${SIM_DIR}"
# Force Verilator re-elaboration of updated custom cache RTL without touching Scala/Chisel
rm -rf "${SIM_DIR}/generated-src/chipyard.harness.TestHarness.${CONFIG}/chipyard.harness.TestHarness.${CONFIG}-custom-cache"
rm -f "${SIMULATOR}"
make CONFIG="${CONFIG}" USE_CUSTOM_CACHE=1 -j"$(nproc)"

if [ ! -f "${SIMULATOR}" ]; then
    echo "[-] Error: Failed to build ${SIMULATOR}" >&2
    exit 1
fi

# ------------------------------------------------------------------------------
# STEP 3: Execute SoC Benchmarks & Compare Against VtCPU Baseline + Phase 0
# ------------------------------------------------------------------------------
echo ""
echo "=============================================================================="
echo " [STEP 3/3] Running SoC Benchmarks (${BMARKS[*]}) -> ${OUT_DIR}"
echo "=============================================================================="

run_one_benchmark() {
    local BMARK="$1"
    local BINARY="${BMARK_DIR}/${BMARK}.riscv"
    local RAW_FILE="${OUT_DIR}/${BMARK}_raw.log"

    if [ ! -f "${BINARY}" ]; then
        echo "[-] Error: Benchmark binary not found at ${BINARY}" >&2
        exit 1
    fi

    echo ""
    echo "--------------------------------------------------------------------"
    echo " [${PHASE_NAME}] Running Benchmark: ${BMARK}"
    echo "--------------------------------------------------------------------"

    cd "${SIM_DIR}"
    rm -f perf_results.txt

    "${SIMULATOR}" +permissive +max-cycles=20000000 +permissive-off "${BINARY}" 2>&1 | tee "${RAW_FILE}"

    if [ -f "${SIM_DIR}/perf_results.txt" ]; then
        cp "${SIM_DIR}/perf_results.txt" "${OUT_DIR}/${BMARK}_perf_results.txt"
    fi

    echo ""
    BMARK="${BMARK}" OUT_DIR="${OUT_DIR}" python3 - << 'EOF'
import os, re

bmark = os.environ["BMARK"]
out_dir = os.environ["OUT_DIR"]
raw_file = f"{out_dir}/{bmark}_raw.log"
perf_file = f"{out_dir}/{bmark}_perf_results.txt"

all_lines = []
if os.path.exists(raw_file):
    with open(raw_file, "r", errors="replace") as f:
        all_lines = f.readlines()

status = "COMPLETED"
total_sim_cycles = 0
walltime_sec = 0.0
sim_speed = "N/A"
instret = 0
cycles_app = 0
bench_custom_lines = []

for line in all_lines:
    s = line.strip()
    if any(k in s for k in ["Microseconds", "Dhrystones per Second", "flops", "instructions", "cycles", "reg block"]):
        if not s.startswith("-"):
            bench_custom_lines.append(s)
    if "PASSED" in s:
        status = "PASSED"
    elif "FAILED" in s or "Assertion" in s or "assertion" in s:
        status = "FAILED"
    m_sim = re.search(r"Completed after\s+(\d+)\s+simulation cycles", s)
    if m_sim:
        total_sim_cycles = int(m_sim.group(1))
    m_inst = re.search(r"minstret\s*=\s*(\d+)", s) or re.search(r"C0:\s*(\d+)\s+instructions", s)
    if m_inst:
        instret = int(m_inst.group(1))
    m_cyc = re.search(r"mcycle\s*=\s*(\d+)", s) or re.search(r"C0:\s*(\d+)\s+cycles", s)
    if m_cyc:
        cycles_app = int(m_cyc.group(1))
    m_wall = re.search(r"walltime\s+([0-9.]+)\s*s", s)
    if m_wall:
        walltime_sec = float(m_wall.group(1))
    m_speed = re.search(r"speed\s+([0-9.]+\s*\w+/s)", s)
    if m_speed:
        sim_speed = m_speed.group(1)

effective_cycles = cycles_app if cycles_app > 0 else total_sim_cycles
ipc = (instret / effective_cycles) if (instret > 0 and effective_cycles > 0) else 0.0
cpi = (effective_cycles / instret) if (instret > 0 and effective_cycles > 0) else 0.0

total_accesses = 0
cache_misses = 0
stall_cycles = 0

if os.path.exists(perf_file):
    with open(perf_file, "r") as f:
        for line in f:
            if line.startswith("Total_Accesses="):
                total_accesses = int(line.split("=")[1].strip())
            elif line.startswith("Cache_Misses="):
                cache_misses = int(line.split("=")[1].strip())
            elif line.startswith("Stall_Cycles="):
                stall_cycles = int(line.split("=")[1].strip())

cache_hits = total_accesses - cache_misses
miss_rate = (cache_misses / total_accesses * 100.0) if total_accesses > 0 else 0.0
L1_HIT_LATENCY = 1.0
avg_miss_penalty = (stall_cycles / cache_misses) if cache_misses > 0 else 0.0
amat = L1_HIT_LATENCY + ((miss_rate / 100.0) * avg_miss_penalty)

summary_file = f"{out_dir}/{bmark}_summary.csv"
with open(summary_file, "w") as f:
    f.write("metric,value\n")
    f.write(f"benchmark,{bmark}\n")
    f.write(f"status,{status}\n")
    f.write(f"instructions,{instret}\n")
    f.write(f"cycles,{effective_cycles}\n")
    f.write(f"ipc,{ipc:.4f}\n")
    f.write(f"cpi,{cpi:.4f}\n")
    f.write(f"walltime_sec,{walltime_sec:.2f}\n")
    f.write(f"total_accesses,{total_accesses}\n")
    f.write(f"cache_hits,{cache_hits}\n")
    f.write(f"cache_misses,{cache_misses}\n")
    f.write(f"miss_rate_pct,{miss_rate:.4f}\n")
    f.write(f"stall_cycles,{stall_cycles}\n")
    f.write(f"avg_miss_penalty_cycles,{avg_miss_penalty:.4f}\n")
    f.write(f"amat_cycles,{amat:.4f}\n")

print(f"[OK] {bmark}: status={status} | inst={instret:,} | cycles={effective_cycles:,} | IPC={ipc:.4f} | misses={cache_misses} | stalls={stall_cycles:,}")
EOF
}

for b in "${BMARKS[@]}"; do
    run_one_benchmark "${b}"
done

echo ""
PHASE_NAME="${PHASE_NAME}" OUT_DIR="${OUT_DIR}" PHASE0_DIR="${PHASE0_DIR}" BASE_DIR="${BASE_DIR}" python3 - << 'EOF'
import os, csv

phase_name = os.environ["PHASE_NAME"]
out_dir = os.environ["OUT_DIR"]
p0_dir = os.environ["PHASE0_DIR"]
base_dir = os.environ["BASE_DIR"]
p1_dir = "/data/namcv10/Cache/compare/results/phase1"
p2_dir = "/data/namcv10/Cache/compare/results/phase2"

def load_csv(path):
    if not os.path.exists(path):
        return {}
    d = {}
    with open(path, "r") as f:
        for row in csv.DictReader(f):
            d[row["metric"]] = row["value"]
    return d

rows = [
    ("Status",                  "status"),
    ("Instructions (minstret)", "instructions"),
    ("Cycles (mcycle)",         "cycles"),
    ("IPC",                     "ipc"),
    ("CPI",                     "cpi"),
    ("Total L1 D$ Accesses",    "total_accesses"),
    ("Cache Hits",              "cache_hits"),
    ("Cache Misses",            "cache_misses"),
    ("Miss Rate (%)",           "miss_rate_pct"),
    ("Pipeline Stall Cycles",   "stall_cycles"),
    ("Avg Miss Penalty (cyc)",  "avg_miss_penalty_cycles"),
    ("AMAT (cycles)",           "amat_cycles"),
    ("Verilator Walltime (s)",  "walltime_sec"),
]

for bmark in ["dhrystone", "mm"]:
    b = load_csv(f"{base_dir}/{bmark}_summary.csv")
    p0 = load_csv(f"{p0_dir}/{bmark}_summary.csv")
    p1 = load_csv(f"{p1_dir}/{bmark}_summary.csv") if phase_name != "phase1" else {}
    p2 = load_csv(f"{p2_dir}/{bmark}_summary.csv") if phase_name not in ("phase1", "phase2") else {}
    cur = load_csv(f"{out_dir}/{bmark}_summary.csv")
    if not cur:
        continue
    if p2:
        width = 137
        print("=" * width)
        print(f" 5-WAY ISO-SPEC COMPARISON: {bmark.upper()} (32KiB, 8-Way, 64B, 8 MSHRs)")
        print("=" * width)
        print(f"  {'Metric':<24} | {'VtCPU (Baseline)':>17} | {'Custom (Phase 0)':>17} | {'Custom (Phase 1)':>17} | {'Custom (Phase 2)':>17} | {'Custom (' + phase_name + ')':>18}")
        print("-" * width)
        for label, key in rows:
            print(f"  {label:<24} | {b.get(key,'N/A'):>17} | {p0.get(key,'N/A'):>17} | {p1.get(key,'N/A'):>17} | {p2.get(key,'N/A'):>17} | {cur.get(key,'N/A'):>18}")
        print("=" * width)
    elif p1:
        width = 117
        print("=" * width)
        print(f" 4-WAY ISO-SPEC COMPARISON: {bmark.upper()} (32KiB, 8-Way, 64B, 8 MSHRs)")
        print("=" * width)
        hdr = (
            f"  {'Metric':<24} | {'VtCPU (Baseline)':>17} | {'Custom (Phase 0)':>17}"
            f" | {'Custom (Phase 1)':>17} | {'Custom (' + phase_name + ')':>18}"
        )
        print(hdr)
        print("-" * width)
        for label, key in rows:
            print(
                f"  {label:<24} | {b.get(key, 'N/A'):>17} | {p0.get(key, 'N/A'):>17}"
                f" | {p1.get(key, 'N/A'):>17} | {cur.get(key, 'N/A'):>18}"
            )
        print("=" * width)
    else:
        width = 96
        print("=" * width)
        print(f" 3-WAY ISO-SPEC COMPARISON: {bmark.upper()} (32KiB, 8-Way, 64B, 8 MSHRs)")
        print("=" * width)
        hdr = f"  {'Metric':<26} | {'VtCPU (Baseline)':>18} | {'Custom (Phase 0)':>18} | {'Custom (' + phase_name + ')':>20}"
        print(hdr)
        print("-" * width)
        for label, key in rows:
            print(f"  {label:<26} | {b.get(key, 'N/A'):>18} | {p0.get(key, 'N/A'):>18} | {cur.get(key, 'N/A'):>20}")
        print("=" * width)
    print("")
EOF
