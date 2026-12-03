#!/usr/bin/env bash
# ==============================================================================
# Run Custom 5-Channel TileLink-C L1 D-Cache Benchmarks (dhrystone & mm)
# Prints all 3 required sections per benchmark + side-by-side comparison vs. Baseline
# Usage:
#   /data/namcv10/Cache/compare/run_custom_benchmarks.sh          # runs both dhrystone & mm
#   /data/namcv10/Cache/compare/run_custom_benchmarks.sh dhrystone # runs a single benchmark
# ==============================================================================
set -eo pipefail

CHIPYARD_DIR="/data/namcv10/chipyard"
CONFIG="VtSingleCPUV2VerilatorConfig"
BMARK_DIR="${CHIPYARD_DIR}/.conda-env/riscv-tools/riscv64-unknown-elf/share/riscv-tests/benchmarks"
SIM_DIR="${CHIPYARD_DIR}/sims/verilator"
SIMULATOR="${SIM_DIR}/simulator-chipyard.harness-${CONFIG}-custom-cache"
OUT_DIR="/data/namcv10/Cache/compare/results/custom"
BASE_DIR="/data/namcv10/Cache/compare/results/baseline"

mkdir -p "${OUT_DIR}"

if [ ! -f "${SIMULATOR}" ]; then
    echo "[-] Error: Custom-cache simulator binary not found at:" >&2
    echo "    ${SIMULATOR}" >&2
    exit 1
fi

# 1. Activate Chipyard environment safely
set +u
for p in "/data/namcv10/miniforge3" "/home/namcv10/miniforge3" "${HOME}/miniforge3"; do
    if [ -f "${p}/etc/profile.d/conda.sh" ]; then
        export PATH="${p}/bin:${PATH}"
        source "${p}/etc/profile.d/conda.sh"
        break
    fi
done
source "${CHIPYARD_DIR}/env.sh"

if [ $# -ge 1 ]; then
    BMARKS=("$@")
else
    BMARKS=("dhrystone" "mm")
fi

run_one_benchmark() {
    local BMARK="$1"
    local BINARY="${BMARK_DIR}/${BMARK}.riscv"
    local RAW_FILE="${OUT_DIR}/${BMARK}_raw.log"

    if [ ! -f "${BINARY}" ]; then
        echo "[-] Error: Benchmark binary not found at ${BINARY}" >&2
        exit 1
    fi

    echo ""
    echo "===================================================================="
    echo " [Custom L1 D-Cache] Running Benchmark: ${BMARK}"
    echo " Simulator: ${SIMULATOR}"
    echo " Binary:    ${BINARY}"
    echo " Output:    ${OUT_DIR}"
    echo "===================================================================="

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
hit_rate = 100.0 - miss_rate if total_accesses > 0 else 0.0

L1_HIT_LATENCY = 1.0
avg_miss_penalty = (stall_cycles / cache_misses) if cache_misses > 0 else 0.0
amat = L1_HIT_LATENCY + ((miss_rate / 100.0) * avg_miss_penalty)

print("=" * 68)
print("              SECTION 1: BENCHMARK APPLICATION OUTPUT")
print("=" * 68)
if bench_custom_lines:
    for l in dict.fromkeys(bench_custom_lines):
        print(f"  {l}")
else:
    print("  (No direct benchmark console output)")

print("")
print("=" * 68)
print("              SECTION 2: STANDARD PERFORMANCE METRICS")
print("=" * 68)
print(f"  Benchmark Name:              {bmark}")
print(f"  Execution Status:            {status}")
print(f"  Retired Instructions (inst): {instret:,}")
print(f"  Execution Cycles (mcycle):   {effective_cycles:,}")
print(f"  Instructions Per Cycle (IPC):{ipc:.4f}")
print(f"  Cycles Per Instruction (CPI):{cpi:.4f}")
print(f"  Verilator Walltime:          {walltime_sec:.2f} s")
print(f"  Simulation Speed:            {sim_speed}")

print("")
print("=" * 68)
print("              SECTION 3: EXTENDED MEMORY & CACHE METRICS")
print("=" * 68)
print(f"  L1 D$ Total Memory Accesses: {total_accesses:,}")
print(f"  L1 D$ Cache Hits:            {cache_hits:,}  ({hit_rate:.4f}%)")
print(f"  L1 D$ Cache Misses:          {cache_misses:,}  ({miss_rate:.4f}%)")
print(f"  Memory Pipeline Stall Cycles:{stall_cycles:,}")
print(f"  L1 Hit Latency (base):       {L1_HIT_LATENCY:.1f} cycle")
print(f"  Average Miss Penalty:        {avg_miss_penalty:.2f} cycles")
print(f"  --> AMAT (Avg Memory Access):{amat:.4f} cycles")
print("=" * 68)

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
print(f"[OK] Saved metrics CSV: {summary_file}\n")
EOF
}

for b in "${BMARKS[@]}"; do
    run_one_benchmark "${b}"
done

# Print side-by-side comparison vs. Baseline if baseline CSVs exist
OUT_DIR="${OUT_DIR}" BASE_DIR="${BASE_DIR}" python3 - << 'EOF'
import os, csv

out_dir = os.environ["OUT_DIR"]
base_dir = os.environ["BASE_DIR"]

def load_csv(path):
    if not os.path.exists(path):
        return None
    d = {}
    with open(path, "r") as f:
        for row in csv.DictReader(f):
            d[row["metric"]] = row["value"]
    return d

for bmark in ["dhrystone", "mm"]:
    b = load_csv(f"{base_dir}/{bmark}_summary.csv")
    c = load_csv(f"{out_dir}/{bmark}_summary.csv")
    if not b or not c:
        continue
    print("=" * 78)
    print(f" SIDE-BY-SIDE ISO-SPEC COMPARISON: {bmark.upper()} (32KiB, 8-Way, 64B, 8 MSHRs)")
    print("=" * 78)
    print(f"  {'Metric':<30} | {'Baseline (Rocket NB)':>18} | {'Custom (rtl_2 TL-C)':>18}")
    print("-" * 78)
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
    for label, key in rows:
        print(f"  {label:<30} | {b.get(key, 'N/A'):>18} | {c.get(key, 'N/A'):>18}")
    print("=" * 78)
    print("")
EOF
