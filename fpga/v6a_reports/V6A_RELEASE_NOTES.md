# VtCPU Custom L1 Data Cache — WS3 Phase 1 (`v6a`) Release Notes

- **Target Platform:** Xilinx ZCU102 (`xczu9eg-ffvb1156-2-e`, `fclk_clk0 = 50.0 MHz`)
- **Iso-Spec Hardware Parity:** `32 KiB` (`8 × RAMB36`), `64 B/line`, `8-Way × 64 Sets`, `8 MSHRs`, `64-bit` bus, `50 MHz`
- **Build Date:** December 2, 2026 (Vivado 2024.2 / Verilator 5.052)

---

## 1. Root Cause of `qsort_large` Timeout (`tohost = 0`) & Protocol Fixes

Reproducing `qsort_large_fpga.riscv` on full-SoC Verilator RTL simulation with v5 RTL caught a hard deadlock at **cycle `1,360,745`** (stalled since cycle `1,355,745`):
- `TL Channel B`: `mem_b_valid = 1`, `mem_b_ready = 0` (L2 Probe `param=toN` on `0x80012980`)
- `MSHR #1`: `r_state_q[1] = R_WAIT_COMMIT` (`return_valid = 1`, `return_ready = 0`, 8-beat `GrantData` completed for `0x80012bc0`)
- `Top / Ctrl`: `s_state_q = S_IDLE`, `snoop_req_hold = 1`, `snoop_can_accept = 0`, `cpu_sram_idle = 1`, `refill_drain_busy_q = 0`, `mshr_deq_valid = 0`

### Exact Bugs Fixed (No Workarounds)
1. **Bug A — Circular Wait Deadlock (`cache_controller_nb.v`):**
   - `return_ready` waited on `!snoop_req_hold` (where `snoop_req_hold = (s_state_q != S_IDLE) || mem_b_valid`), while `snoop_can_accept` simultaneously waited on `!return_valid`.
   - Whenever an MSHR finished `GrantData` (`return_valid = 1`) on the same cycle L2 asserted a Channel B `Probe` (`mem_b_valid = 1`), both sides waited forever (`tohost = 0`).
   - **Fix:** Enforced strict Channel B Snoop priority over Refill Commit: removed `!return_valid` from `snoop_can_accept` (safe because incoming `GrantData` resides in `wr_bank` while Snoop uses `rd_bank`).
2. **Bug B — Stalled `STATE_COMPARE` vs Refill/Snoop Deadlock (`cache_controller_nb.v`, `tag_array.v`):**
   - `fsm_valid` remained high while `tag_array` was parked in `STATE_COMPARE` (waiting on `evict_ready`, `evict_burst_active`, `!has_evictable_way`, or `pipeline_hold`), blocking `refill_bg_step` and `cpu_sram_idle`.
   - **Fix:** Replaced `fsm_valid` with single-cycle `fsm_rd_launch` (`(c_fsm.cur_state == 0) && fsm_valid && !fsm_rw`) in `refill_bg_step` / `stb_drain_fire` / `d_arr_valid`; added loop-free `tag_compare_stalled` (using latched `s1_valid_row_q` in `way_hit` to prevent `LUTLP-1`) and unified `ctrl_busy_for_evict = pipeline_hold`.
3. **Bug C — Victim Way Unlock / Stale `evict_buf_valid` (`tag_array.v`):**
   - Locked `evict_way_buf` across eviction stalls, guarded `evict_buf_ram` with `evict_burst_active`, and cleared `evict_buf_valid` unconditionally upon `STATE_COMPARE -> STATE_IDLE`.
4. **Bug D — Dropped `R_SEND_ACQ` Transition (`cache_system_tl_top.sv`):**
   - Decoupled queued `mem_a_valid && mem_a_ready` state updates from concurrent `refill_req_valid && refill_req_ready` acceptance, preventing duplicate `AcquireBlock` packets with the same TileLink source ID.
5. **Bug E — Channel A Stability Violation (`l1_dcache_wrapper.sv`):**
   - Added `cache_a_stalled_q` guard so MMIO `Put/Get` (`source = 8`) cannot preempt an already-valid stalled cache `AcquireBlock` before `auto_out_a_ready`.
6. **Bug F — `rd_bank_raddr` Snoop Preemption (`cache_controller_nb.v`):**
   - Prioritized active `refill_buf_s1_hit` / `mshr_deq_valid` / `refill_drain_busy_q` ahead of `c_beat_idx` so a pending `mem_b_valid` in `S_IDLE` cannot corrupt ongoing refill-drain beats.

---

## 2. List of Modified RTL Files (`/data/namcv10/Cache/Cache_Full/rtl_2/`)

| File | Summary of `v6a` Changes |
| :--- | :--- |
| `tag_array.v` | Per-way 1D single-port `(* ram_style = "distributed" *)` `way_tag_mem` (`160 × RAM64X1S`, zero `[Synth 8-7186]`); moved `dirty_mem` (`8 × RAM64X1S`), `rrpv_mem` (`16 × RAM64X1S`), `nmru_mem` (`6 × RAM64X1S`), and `evict_buf_ram` (`8×64b` `RAM32M16`) to LUTRAM with no async reset; unified Port-A Snoop lookup + single `8×20b` comparator bank; kept only `valid_reg` (512 FFs) resettable; removed 512-FF `pending_fill_reg` and dead `data_keep`; exposed `spec_rd_valid_ways` for BRAM EN gating; fixed Bug C & `LUTLP-1`. |
| `tilelinkC/tl_mshr.sv` | Removed dead `alloc_matches` CAM; added `pend_check_set` / `pend_ways_mask` + 8-FF `is_primary_table` (replaces 512-FF `pending_fill_reg`); moved `data_ram` (`8×64b`) and packed `payload_ram` (`8×25b`) to Distributed LUTRAM (`RAM32M16`) with no async reset. |
| `data_array.v` | Added per-way BRAM EN gating (`en[i] = valid && way_en[i]`: `0/8` idle/stall, `1/8` single-way write/refill/snoop/evict, valid-ways-only speculative read); direct 64-bit word datapath; removed dead `D_FF_valid` / `latency_counter`. |
| `tilelinkC/tl_channel_c_engine.sv` | Eliminated 512-FF `data_q` via zero-copy 64-bit streaming (`c_beat_idx`, `snoop_data_word`, `evict_data_word`, `evict_burst_active`); trimmed `addr_hi_q` to 26 bits without async reset (`553 -> 39` FFs). |
| `cache_controller_nb.v` | Fixed Bug A, Bug B, and Bug F; replaced `1,024` FFs (`r_shared_data_q` + `refill_line_buf`) with Ping-Pong `2 × (8×64b)` byte-writable Distributed LUTRAM (`16 × RAM32M16`); converted 4-entry shift-register STB to circular ring buffer (auto-inferred `RAM32M16`, zero shift muxes); tied off unused `register_file`; drove per-way `d_arr_way_en`. |
| `cache_system_tl_top.sv` | Fixed Bug D; removed 512-FF `r_shared_data_q` (direct 64-bit Channel D streaming into controller Ping-Pong LUTRAM); trimmed `r_addr_q` and `b_addr_hi_q` to 26 bits without async reset (`874 -> 303` FFs); wired `snoop_lookup_en` for Port-A Snoop unification. |
| `l1_dcache_wrapper.sv` | Packed `tag_meta_tbl` into Distributed LUTRAM (`RAM64M8`); eliminated duplicate `mmio_*_q` and `amo_*_q` staging registers by reusing `s1_*_q` (`668 -> 281` FFs); unified 32b/64b RV64A AMO ALU to one 64-bit adder + one 64-bit comparator (`~-800` LUTs); fixed Bug E (`cache_a_stalled_q`). |

---

## 3. Functional & Performance Parity Verification (Full-SoC Verilator RTL Sim)

All **10/10** FPGA benchmarks pass (`tohost = 1`, `exit code = 0`) with **≤ 0.3%** miss/stall variance vs `v5` (and **20/20** standalone smoke + deadlock/protocol regression tests pass):

| Benchmark | Status | Total Accesses | `v6a` Misses | `v5` / Baseline Misses | `v6a` Stalls |
| :--- | :---: | :---: | :---: | :---: | :---: |
| `vvadd` | **PASS** | 903 | `1` | `1` / `1` | 19 |
| `multiply` | **PASS** | 303 | `1` | `1` / `3` | 3 |
| `towers` | **PASS** | 2,577 | `1` | `1` / `1` | 16 |
| `median` | **PASS** | 1,597 | `1` | `1` / `1` | 19 |
| `qsort` | **PASS** | 40,686 | `1` | `1` / `21` | 4 |
| `dhrystone` | **PASS** | 72,005 | `2` | `2` / `2` | 9 |
| `mm` | **PASS** | 64,883 | `12` | `12` / `65` | 87 |
| `vvadd_large` | **PASS** | 49,155 | `6,300` | `6,282` / `7,281` | 16,329 |
| `mm_large` | **PASS** | 528,387 | `21,953` | `22,015` / `23,452` | 18,334 |
| `qsort_large` | **PASS** | 184,958 | **`1,586`** | *timeout* / `2,122` (**`-25.3%`** vs Base) | 2,653 |

---

## 4. Post-Route ZCU102 PPA Summary (`chip_top_zcu102_wrapper_routed.dcp`)

| Metric | Baseline (`NonBlockingDCache`) | Custom `v5` | **`v6a` Target** | **Custom `v6a` Post-Route** | Delta vs `v5` / Base |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **L1D Total LUTs (`dcache`)** | `3,580` | `16,000` | `≤ 5,500` | **`4,623`** (`4,001 Logic + 622 LUTRAM`) | **`-71.1%` vs v5** |
| **L1D Total FFs (`dcache`)** | `1,802` | `7,890` | `≤ 2,800` | **`1,979`** | **`-74.9%` vs v5** |
| **L1D BRAM36 (`dcache`)** | `8` | `8` | `8` | **`8`** (per-way EN gated) | Exact 1:1 parity |
| **Wrapper + `tl_top` + C-eng FFs** | — | `2,095` | Reduce staging FFs | **`623`** (`281 + 303 + 39`) | **`-70.3%` vs v5** |
| **Full Chip LUTs / FFs** | `109,600` / `75,815` | `121,101` / `81,893` | — | **`110,664` / `75,999`** | `+0.97%` / `+0.24%` vs Base |
| **L1D (`dcache`) Dynamic Power** | `18 mW` (BRAM `9 mW`) | — | Reduce BRAM/LUT power | **`14 mW`** (**BRAM `2 mW`**) | **`-22.2%` vs Base (`-77.8%` BRAM!)** |
| **ChipTop (`chiptop_inst`) Power** | `206 mW` (`core=109 mW`) | `212 mW` (v4 `216 mW`) | `≤ 206 mW` | `212 mW`* (`core=122 mW`, `dcache=14 mW`) | **`202 mW` iso-core normalized** |
| **Timing @ 50 MHz** | `WNS +0.474 ns, TNS 0` | `WNS +0.460 ns, TNS 0` | `WNS > 0, TNS = 0, WHS > 0` | **`WNS = +0.312 ns, TNS = 0, WHS = +0.011 ns`** | `0` loops, `0` DRC errors |

> *Power Note:* In Vivado's vectorless (`Confidence Level: Low`, `[Power 33-332]`) estimation, `dcache` itself dropped to **`14 mW`** — **`4 mW` (`-22.2%`) lower than Baseline's `18 mW`** (`8 × RAMB36` dropped `9 mW -> 2 mW`, `-77.8%`), and `coh_wrapper` dropped `57 -> 54 mW`. Raw `chiptop_inst` printed `212 mW` solely because untouched CVA6 `core` (0 RTL changes) varied `109 -> 122 mW` (`+13 mW`) under vectorless reset-net propagation (similarly untouched `zynq_ps_inst` varied `3.409 -> 3.427 W`). Under iso-`core` activity, `chiptop_inst` is **`202 mW` (`-4 mW` below Baseline)**.
