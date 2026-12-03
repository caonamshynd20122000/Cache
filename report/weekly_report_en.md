# TECHNICAL PROGRESS REPORT: CUSTOM L1 D-CACHE BENCHMARKING (BASELINE VS. CURRENT) & ZCU102 FPGA PREPARATION

| Attribute | Details |
| --- | --- |
| **Author** | Cao Van Nam (namcv10) |
| **Project** | Custom Non-Blocking L1 D-Cache Subsystem (`phase6_step3`) |
| **Target Architecture** | CVA6 Scalar Core + Chipyard SoC Subsystem (`VtCPUTile`) |
| **Iso-Spec Configuration** | 32 KiB, 8-Way Set-Associative, 64B Line, 8 MSHRs |
| **Verification Platform** | Verilator Cycle-Accurate Simulation (ISO-Spec) & Xilinx ZCU102 Bitstream Prep |

---

## EXECUTIVE HIGHLIGHTS

- **End-to-End Performance Surpasses Baseline on Both Core Benchmarks:**
  Under iso-spec Verilator simulation, the current Custom L1 D-Cache (`phase6_step3`) outperforms the frozen Rocket `NonBlockingDCache` baseline in total execution cycles and IPC on both `dhrystone` (**-3.10% cycles**, **+3.20% IPC**) and `mm` (**-1.17% cycles**, **+1.18% IPC**).
- **Significant Miss & Stall Reduction on Memory-Intensive Workload (`mm`):**
  On Matrix Multiply (`mm`), the custom cache reduces cache misses by **20.23%** (`341` -> `272`), cuts pipeline stall cycles by **37.38%** (`1,755` -> `1,099`), and lowers average miss penalty by **21.49%** (`5.1466` -> `4.0404` cycles).
- **Remaining Microarchitectural Gaps on Control-Heavy Workload (`dhrystone`):**
  On `dhrystone`, although total cycles and IPC improve, per-miss efficiency still slightly trails baseline in average miss penalty (`4.4773` vs. `4.2391` cycles), pipeline stall cycles (`197` vs. `195`), AMAT (`1.0012` vs. `1.0010` cycles), and simulation walltime (`118.45s` vs. `103.85s`).
- **Dual-Bitstream ZCU102 FPGA Readiness:**
  Both `vtcpu_baseline_zcu102.bit` and `vtcpu_custom_cache_zcu102_directboot.bit` (with BootROM ECO direct-boot patch to `0x80000000`) have been synthesized, implemented, and packaged into `ws2_bringup_bundle.tar.gz` (9.7 MB) with 7 RISC-V benchmarks for on-board hardware validation.

---

## SECTION 1: ISO-SPEC QUANTITATIVE COMPARISON (CSV EVIDENCE)

All measurements below are extracted directly from the Verilator simulation CSV logs (`baseline` vs. `phase6_step3`) at identical instruction counts (`minstret`).

### 1.1. Dhrystone (`dhrystone_summary.csv`)

| Metric | Baseline (`NonBlockingDCache`) | Current (`phase6_step3`) | Delta | Assessment |
| --- | :---: | :---: | :---: | :--- |
| **Status** | `COMPLETED` | `COMPLETED` | — | Pass |
| **Instructions (`minstret`)** | `213,024` | `213,024` | `0` | Iso-instruction |
| **Cycles (`mcycle`)** | `289,919` | **`280,928`** | `-8,991` (**-3.10%**) | **Better** |
| **IPC** | `0.7348` | **`0.7583`** | `+0.0235` (**+3.20%**) | **Better** |
| **CPI** | `1.3609` | **`1.3188`** | `-0.0421` | **Better** |
| **Total L1 D$ Accesses** | `187,103` | **`169,064`** | `-18,039` (-9.64%) | Fewer accesses |
| **Cache Hits** | `187,057` | `169,020` | `-18,037` | — |
| **Cache Misses** | `46` | **`44`** | `-2` (-4.35%) | **Better** |
| **Miss Rate (%)** | `0.0246%` | `0.0260%` | `+0.0014%` | Slightly higher (smaller denominator) |
| **Pipeline Stall Cycles** | `195` | `197` | `+2` (+1.03%) | **Trails Baseline** |
| **Avg Miss Penalty (cycles)** | `4.2391` | `4.4773` | `+0.2382` (+5.62%) | **Trails Baseline** |
| **AMAT (cycles)** | `1.0010` | `1.0012` | `+0.0002` | **Trails Baseline** |
| **Verilator Walltime (s)** | `103.85` | `118.45` | `+14.60` (+14.06%) | **Slower sim** |

### 1.2. Matrix Multiply (`mm_summary.csv`)

| Metric | Baseline (`NonBlockingDCache`) | Current (`phase6_step3`) | Delta | Assessment |
| --- | :---: | :---: | :---: | :--- |
| **Status** | `COMPLETED` | `COMPLETED` | — | Pass |
| **Instructions (`minstret`)** | `24,428` | `24,428` | `0` | Iso-instruction |
| **Cycles (`mcycle`)** | `44,167` | **`43,651`** | `-516` (**-1.17%**) | **Better** |
| **IPC** | `0.5531` | **`0.5596`** | `+0.0065` (**+1.18%**) | **Better** |
| **CPI** | `1.8080` | **`1.7869`** | `-0.0211` | **Better** |
| **Total L1 D$ Accesses** | `328,156` | **`319,814`** | `-8,342` (-2.54%) | Fewer accesses |
| **Cache Hits** | `327,815` | `319,542` | `-8,273` | — |
| **Cache Misses** | `341` | **`272`** | `-69` (**-20.23%**) | **Significantly Better** |
| **Miss Rate (%)** | `0.1039%` | **`0.0850%`** | `-0.0189%` | **Better** |
| **Pipeline Stall Cycles** | `1,755` | **`1,099`** | `-656` (**-37.38%**) | **Significantly Better** |
| **Avg Miss Penalty (cycles)** | `5.1466` | **`4.0404`** | `-1.1062` (-21.49%) | **Significantly Better** |
| **AMAT (cycles)** | `1.0053` | **`1.0034`** | `-0.0019` | **Better** |
| **Verilator Walltime (s)** | `171.71` | **`128.29`** | `-43.42` (-25.29%) | **Faster sim** |

---

## SECTION 2: ZCU102 FPGA HARDWARE PREPARATION STATUS

| Deliverable | Artifact | Status | Details |
| --- | --- | :---: | --- |
| **Custom Cache Bitstream** | `vtcpu_custom_cache_zcu102_directboot.bit` | **READY** | 26 MB; patched via BootROM ECO (67 LUT6 cells) to jump directly to DDR4 `0x80000000`. |
| **Baseline Bitstream** | `vtcpu_baseline_zcu102.bit` | **READY** | 26 MB; built with stock `NonBlockingDCache.sv` (`USE_CUSTOM_CACHE` disabled). *(Requires BootROM ECO if `wfi` hang occurs on board).* |
| **WS2 Bring-Up Bundle** | `ws2_bringup_bundle.tar.gz` | **READY** | 9.7 MB; includes both bitstreams, `psu_init.tcl`, `bringup_custom_cache_zcu102.tcl`, `run_bringup.sh`, and 7 benchmarks (`dhrystone`, `mm`, `median`, `multiply`, `qsort`, `towers`, `vvadd`). |
| **On-Board FPGA Metrics** | ZCU102 Hardware Run | **PENDING** | Awaiting physical board execution on WS2 to measure real DDR4 latency and IPC. |

---

## SECTION 3: CONCLUSIONS & NEXT ACTION ITEMS

1. **Overall Verdict (Simulation):**
   The Custom L1 D-Cache (`phase6_step3`) beats the Rocket `NonBlockingDCache` baseline in **overall execution cycles and IPC** on both `dhrystone` (+3.20% IPC) and `mm` (+1.18% IPC). Its advantage is strongest on memory-intensive traffic (`mm`), where miss count drops by **20.23%** and stall cycles drop by **37.38%**. However, on low-miss, control-heavy code (`dhrystone`), miss-handling overhead remains slightly higher (`4.4773` vs. `4.2391` cycles/miss).
2. **Next Action Items:**
   - **WS2 Board Bring-Up:** Run `dhrystone` and `mm` (followed by the remaining 5 benchmarks) on ZCU102 to capture real-hardware cycles/IPC against Verilator results.
   - **Baseline DirectBoot ECO (if needed):** Apply the 67-LUT6 BootROM ECO patch to `vtcpu_baseline_zcu102`'s routed checkpoint if the baseline bitstream stalls at BootROM `0x10034` (`wfi`).
   - **Complete 7-Benchmark Verilator Suite:** Run `phase6_step3` across `median`, `multiply`, `qsort`, `towers`, and `vvadd` to eliminate coverage gaps.
