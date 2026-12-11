# VtCPU Custom L1 Data Cache (`v6a_ws` / `v6a_atd_dirty`) — ZCU102 Release Notes

- **Target Platform:** Xilinx ZCU102 (`xczu9eg-ffvb1156-2-e`, `fclk_clk0 = 50.0 MHz`)
- **Base RTL:** Custom L1 D-Cache `v6a` (commit `aa0a7d5` — `32 KiB`, `8 × RAMB36`, `64 B/line`, `8-Way × 64 Sets`, `8 MSHRs`, `64-bit` bus)
- **Feature Added:** Hardware **Dynamic Way-Shutdown (`v6a_atd_dirty`)** with Sampled-Set ATD (`16×8` LUTRAM), Dirty-Flush Guard (`0` Dirty Flushes), Global Pending-Way Guard, and real `RAMB36E2/SLEEP` control via `xpm_memory_sdpram` (`2-cycle` wakeup).
- **Build Date:** December 10, 2026 (Vivado 2024.2 / Verilator 5.052)

---

## 1. Architecture Summary (`v6a_atd_dirty`)

1. **Sampled-Set Auxiliary Tag Directory (`way_shutdown_ctrl.sv`):**
   - Samples `1/4` sets (`req_set[1:0] == 2'b00`, `atd_idx = req_set[5:2]`), storing an 8-way LRU stack across `8 × (16 × 20-bit)` Distributed LUTRAM banks (`RAM16X1S × 20` per bank, `0` FFs) + `128` resettable `atd_valid` FFs.
   - 1-cycle registered input pipeline isolates ATD comparators from the S0 critical path.
2. **100% Fixed-Point Epoch Evaluator (`Epoch = 256` L1D accesses):**
   - Streaming detection: `total_atd_hits == 0` OR `(atd_sampled_cnt >= 8 && 20 * total_atd_hits < atd_sampled_cnt)` → `target_ways = 4`.
   - Marginal utility (`98.44%` retention via `total - (total >> 6)`): picks smallest even `k ∈ {2, 4, 6, 8}` covering `target_hits`.
3. **Dirty-Flush Guard & Global Pending-Way Guard (`0` Dirty Flushes):**
   - Per-way dirty counters (`way_dirty_cnt[0:7]`, `56 FFs`) in `tag_array.v` track exact valid+dirty lines per way without scanning 64 sets.
   - Global `all_pend_ways_mask[7:0]` in `tl_mshr.sv` combined with active refill drain, MSHR dequeue, and 4-entry Store Buffer ways prevents shutting down any way with in-flight traffic across all 64 sets.
   - Dirty ways are deferred to the next epoch (zero forced Channel C `ReleaseData` flushes).
4. **Real Hardware `RAMB36E2/SLEEP` via `xpm_memory_sdpram` (`xilinx_single_port_ram_no_change.v`):**
   - Under `` `ifdef SYNTHESIS ``, instantiates `xpm_memory_sdpram` (`MEMORY_PRIMITIVE("block")`, `WRITE_DATA_WIDTH_A=64`, `READ_DATA_WIDTH_B=64`, `BYTE_WRITE_WIDTH_A=8`, `WRITE_MODE_B("read_first")`, `READ_LATENCY_B(1)`, `WAKEUP_TIME("use_sleep_pin")`), packing each `512 × 64` way into **1 single `RAMB36E2`** (`8 × RAMB36` total) with `SLEEP` wired directly to `way_sleep[2:7]` (`way_sleep[1:0]` constant `0` since minimum active ways = 2).
   - Under simulation, enforces both the UG573 2-cycle `RAMB36E2 SLEEP` wakeup assertion and exact `way_dirty_cnt[w] == popcount(valid & dirty)` assertion every clock cycle.

---

## 2. Modified & Added Files

| File | Description |
| :--- | :--- |
| `Cache_Full/rtl_2/way_shutdown_ctrl.sv` | New Dynamic Way-Shutdown controller (Sampled-Set ATD `16×8`, fixed-point epoch evaluator, shutdown/2-cycle wakeup FSM). |
| `Cache_Full/rtl_2/tilelinkC/tl_mshr.sv` | Added global `all_pend_ways_mask[7:0]` across all 64 sets. |
| `Cache_Full/rtl_2/tag_array.v` | Added `way_dirty_cnt[0:7]`, `way_has_dirty`, `active_way_mask` gating (lookup, `spec_rd_valid_ways`, free way, SRRIP & NMRU victim selection), 1-cycle `way_inv_pulse` column invalidation, and popcount assertion. |
| `Cache_Full/rtl_2/data_array.v`, `mem_model.v`, `fetch_unit.sv`, `xilinx_single_port_ram_no_change.v` | Wired `way_sleep[7:0]`, locked `en[i] && !way_sleep[i]`, instantiated `xpm_memory_sdpram` (`use_sleep_pin`) for synthesis, and added 2-cycle `SLEEP` wakeup checker for simulation. |
| `Cache_Full/rtl_2/cache_controller_nb.v` | Instantiated `way_shutdown_ctrl u_way_sd`, aggregated global `way_busy_mask`, and wired `way_ctrl_stall` / `way_snoop_hold`. |
| `Cache_Full/rtl_2/cache_custom.f`, `cache_custom_rel.f` | Added `way_shutdown_ctrl.sv` to Verilator/iverilog filelists. |
| `compare/tb_v6a_ws_reg.sv`, `compare/run_v6a_ws_10bench.sh` | 5 dedicated Way-Shutdown regression tests (Tests 21–25) and 10-benchmark Full-SoC Verilator runner. |
| `fpga/build_custom_cache_zcu102.tcl`, `rebuild_custom_fast.tcl`, `synth_only_custom.tcl`, `verify_v6a_ws_routed.tcl`, `run_v6a_ws_step3.sh` | Registered `way_shutdown_ctrl.sv` + `XPM_MEMORY`, automated Post-Route `SLEEP` pin verification, report export, and release tarball packaging. |

---

## 3. Functional Verification

- **Standalone RTL (`iverilog -g2012`):** **25/25 PASS** (`17` smoke + `3` `v6a` deadlock/protocol + `5` `v6a_ws` way-shutdown tests), `0` assertion violations.
- **Full-SoC Verilator (`Verilator 5.052`, `MAX_CYCLES=25000000`):** **10/10 FPGA benchmarks PASS** (`tohost = 1`, `0` assertion violations):
  - `vvadd_fpga` (`30us`), `multiply_fpga` (`116us`), `towers_fpga` (`39us`), `median_fpga` (`54us`), `qsort_fpga` (`788us`), `dhrystone_fpga` (`567us`), `mm_fpga` (`1ms`), `vvadd_large_fpga` (`5ms`), `mm_large_fpga` (`15ms`), `qsort_large_fpga` (`3ms`).

---

## 4. Post-Route ZCU102 PPA Summary (`chip_top_zcu102_wrapper_routed.dcp`)

| Metric | Baseline (`NonBlockingDCache`) | Custom `v6a` | **Custom `v6a_ws` (`v6a_atd_dirty`)** |
| :--- | :---: | :---: | :---: |
| **Benchmarks (Full-SoC Verilator)** | 10/10 PASS | 10/10 PASS | **10/10 PASS** (`0` SLEEP/dirty assertions) |
| **L1D Total LUTs (`dcache`)** | `3,580` | `4,623` (`622` LUTRAM) | **`5,809`** (`5,099` Logic + `710` LUTRAM; `u_way_sd` = `397`) |
| **L1D Total FFs (`dcache`)** | `1,802` | `1,979` | **`2,310`** (`u_way_sd` = `276`) |
| **L1D BRAM36 (`dcache`)** | `8` | `8` | **`8`** (`1 RAMB36E2/way` via `xpm_memory_sdpram`) |
| **`RAMB36E2/SLEEP` Pin Check** | N/A | N/A | **Way 2–7 actively driven (`sleep`), Way 0–1 `<const0>`** |
| **Full Chip LUTs / FFs / BRAM** | `109,600` / `75,815` / `181+17` | `110,664` / `75,999` / `181+17` | **`112,587` / `76,335` / `181 RAMB36 + 17 RAMB18`** |
| **ChipTop Power (Vivado vectorless)** | `206 mW` | `212 mW` (`dcache 14 mW`) | **`207 mW`** (`3.635 W` total dynamic) |
| **Timing @ 50 MHz** | `WNS +0.474 ns, TNS 0` | `WNS +0.312 ns, TNS 0` | **`WNS = +0.398 ns, TNS = 0, WHS = +0.011 ns`** |
| **Post-Route DRC Errors** | `0` | `0` | **`0` Errors** (`190` standard DSP/RTL warnings) |

See [utilization_hier_l1d.rpt](utilization_hier_l1d.rpt), [utilization_hier_full.rpt](utilization_hier_full.rpt), [timing_summary_routed.rpt](timing_summary_routed.rpt), [power_routed.rpt](power_routed.rpt), [drc_routed.rpt](drc_routed.rpt), and [check_sleep_and_reports.log](check_sleep_and_reports.log) in this directory.
