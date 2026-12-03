# TECHNICAL PROGRESS REPORT: FULL 5-CHANNEL COHERENT TILELINK-C CUSTOM L1 D-CACHE REPAIR, INTEGRATION & ISO-SPEC BENCHMARKING

| Attribute | Details |
| :--- | :--- |
| **Author** | Cao Van Nam (`namcv10`) |
| **Project** | Custom Non-Blocking L1 D-Cache Integration & Coherent SoC Verification |
| **Target Architecture** | CVA6 Scalar Core (`VtCPU`) + Chipyard SoC Subsystem (`VtCPUTile` / `VtSingleCPUV2VerilatorConfig`) |
| **Iso-Spec Configuration** | `32 KiB`, `8-Way Set-Associative`, `64-Byte Line`, `8 MSHRs`, `64-Bit Datapath` |
| **Foundational References** | Rocket Chip `HellaCacheIO`, SiFive TileLink-C v1.8.1 (5-Channel Coherent), SiFive `InclusiveCache` L2 |

---

## EXECUTIVE HIGHLIGHTS

During this milestone, the custom non-blocking L1 D-Cache RTL (`rtl_2`) was systematically repaired, upgraded to a **full 5-channel coherent TileLink-C master (`A, B, C, D, E`)**, integrated directly into the generated Verilog of Chipyard's `VtSingleCPUV2VerilatorConfig` without modifying a single line of Scala/Chisel, and benchmarked head-to-head against the baseline Rocket `NonBlockingDCache` under identical cache geometry:

- **Zero-Scala Drop-In Dual-Cache Build Infrastructure (`USE_CUSTOM_CACHE=1`):**
  Implemented a clean compile-time switch inside `gen-collateral/VtCPUTile.sv` and `sims/verilator/Makefile` producing an isolated simulator binary (`simulator-chipyard.harness-VtSingleCPUV2VerilatorConfig-custom-cache`) while keeping the baseline Rocket simulator binary and generated FIRRTL collateral completely untouched.
- **Full 5-Channel Coherent TileLink-C Upgrade (Eliminating `tohost` Uncached Workarounds):**
  Upgraded the custom cache subsystem from partial 32-bit / 2-channel logic to full 64-bit, 8-beat **TileLink-C (`AcquireBlock` on A, `Probe` snoop on B, priority-arbitrated `ProbeAck`/`ProbeAckData`/`ReleaseData` on C, `GrantData`/`ReleaseAck` on D, `GrantAck` on E)**. Full DRAM (`0x8000_0000`–`0xBFFF_FFFF`), including HTIF `tohost`/`fromhost`, is now cached coherently: when `SimTSI` polls `tohost`, the SiFive L2 `InclusiveCache` issues a Channel B `Probe`, and the custom L1 writes back the dirty 64-byte line via an 8-beat `ProbeAckData` burst on Channel C.
- **Diagnosis & Resolution of 10 Critical Hardware & Protocol Bugs:**
  Uncovered and resolved deep RTL bugs across the custom cache stack, including a **20-bit tag array byte-truncation bug** that dropped upper tag bits `[19:8]`, a **67-million-cycle BRAM CAM initialization freeze** in `fetch_unit.sv`, a **1-beat slot-index overwrite bug** on back-to-back 8-beat `GrantData` bursts in `read_controller.v`, **combinational ping-pong loops** in `fsm_nb.v`, a **`!write_prev` back-to-back write drop** in `data_array.v`, and **duplicate store acknowledgments / S0–S1 store alignment / RV64A AMO atomics** in `l1_dcache_wrapper.sv`.
- **12/12 Concurrency Smoke Verification & Bit-Exact SoC Benchmark Completion:**
  Verified all 5 TileLink-C channels and non-blocking MSHR paths on a 12-scenario standalone testbench (`12/12 PASSED`), then executed full Chipyard Verilator benchmarks (`dhrystone` and `mm`) with hardware `TLMonitor_43` assertions enabled. Both benchmarks retired the **exact same instruction count** as the Rocket baseline (`213,024` on `dhrystone`, `24,428` on `mm`), while reducing L1 cache misses by **4.3%** on `dhrystone` and **20.8%** (`270` vs. `341`) on `mm` and achieving **93% of Rocket's IPC (`606` vs. `652 Mflops @ 1 GHz`)** on floating-point matrix multiplication.

---

## SECTION 1: ARCHITECTURAL INTEGRATION & 5-CHANNEL TILELINK-C SPECIFICATION

### 1.1. Interface Boundary, Filelist Hygiene & Dual-Target Build System

The integration replaces Rocket's `NonBlockingDCache` directly inside `VtCPUTile.sv` while preserving identical upstream and downstream boundaries:

| Boundary / Component | File | Architectural Role & Integration Design |
| :--- | :--- | :--- |
| **RTL Compilation Filelist** | `rtl_2/cache_custom.f` | Ordered bottom-up (`tl_pkg.sv` $\rightarrow$ leaf primitives $\rightarrow$ SRAM/CAM $\rightarrow$ `tl_mshr.sv` & `tl_channel_c_engine.sv` $\rightarrow$ `cache_controller_nb.v` $\rightarrow$ `cache_system_tl_top.sv` $\rightarrow$ `l1_dcache_wrapper.sv`). Excludes legacy `fifo.v` (preventing module collision with CVA6 PULP `fifo_v1.sv`), `request_translator.v`, `main_memory_bram.v`, and blocking `tl_adapter.sv`. Uses `module custom_tag_array` to avoid colliding with Chipyard's `tag_array.sv`. |
| **Verilator Build System** | `sims/verilator/Makefile` | Adds `USE_CUSTOM_CACHE=1` flag appending `-custom-cache` to `model_dir` and simulator binary name, injecting `+define+USE_CUSTOM_CACHE +define+MULTIWAY +define+STOP_COND=0 -f cache_custom.f`, optional `CUSTOM_DCACHE_PROBES=1`, and automatic dependency tracking via `EXTRA_SIM_REQS` without invoking SBT/Chisel. |
| **Tile Drop-In Socket** | `gen-collateral/VtCPUTile.sv` | Wraps `dcache` in `` `ifdef USE_CUSTOM_CACHE `` $\dots$ `` `else `` $\dots$ `` `endif ``, wiring all **54 ports** 1-to-1: `clock`, `reset`, **18 active `HellaCacheIO` signals** to `VtCPUAdapterV2`, and **all 34 signals across TileLink-C Channels A, B, C, D, E** to `tlMasterXbar` Port 0. |

### 1.2. Iso-Specification & TileLink-C Coherent Protocol Contract

To ensure a strict apples-to-apples comparison against Rocket `NonBlockingDCache` in `VtSingleCPUV2VerilatorConfig`, all geometry parameters and TileLink-C protocol invariants match `TLMonitor_43.sv` and SiFive's L2 `InclusiveCache`:

- **Iso-Specification Cache Geometry:**
  - **Capacity:** `32 KiB` (`TOTAL_SIZE = 262,144` bits)
  - **Associativity & Sets:** `8-Way Set-Associative`, `64 Sets` (`index = addr[11:6]`, `tag = addr[31:12]` = 20 bits)
  - **Cache Block & Bus Width:** `64-Byte Line` (`512` bits = `8 beats` $\times$ `64-bit` TileLink data bus, `size = 4'd6`)
  - **Non-Blocking Concurrency:** `8 MSHRs` with linked-list same-line miss coalescing and hit-under-miss out-of-order response
- **TileLink-C `source[3:0]` Client Partitioning (`TLMonitor_43` Contract):**
  - **`source = 4'd0` (Coherent Cacheable DRAM `[0x8000_0000, 0xC000_0000)`):** Used for 64B `AcquireBlock` (`opcode = 3'd6, param = NtoT = 3'd1, size = 4'd6`), incoming L2 `Probe` snoops on Channel B, outgoing `ProbeAck` / `ProbeAckData` / `ReleaseData` on Channel C, incoming 8-beat `GrantData` / `ReleaseAck` on Channel D, and outgoing `GrantAck` (`e_bits_sink = d_bits_sink`) on Channel E.
  - **`source = 4'd8` (Uncached MMIO Bypass `< 0x8000_0000`):** Used for BootROM, CLINT, Debug, and peripheral `Get` / `PutFullData` / `PutPartialData` single-beat transactions (`size = 0..3`), cleanly separated on Channel D via `d_bits_source == 4'd8`.
- **Exclusive `Trunk (T)` Permission Invariant & Deadlock-Free Channel Arbitration:**
  - Every valid line in L1 holds exclusive `Trunk (T)` permission (`AcquireBlock` with `NtoT`), allowing both Read Hits and Write Hits locally without secondary `AcquirePerm` bus stalls.
  - On Channel B `Probe(toB | toN)`: a dirty hit invalidates the local line and responds with 8-beat `ProbeAckData(TtoN)` (`param = 3'd1`); a clean hit invalidates and responds with 1-beat `ProbeAck(TtoN)`; a miss responds with 1-beat `ProbeAck(NtoN)` (`param = 3'd5`).
  - Channel B $\rightarrow$ Channel C snoop responses have **Priority 0** in `tl_channel_c_engine.sv` and execute even while Channel A/D is waiting for `GrantData` or `ReleaseAck`, guaranteeing zero L1–L2 coherence deadlocks.

---

## SECTION 2: HARDWARE BUGS, ROOT-CAUSE DIAGNOSTICS & RTL RESOLUTIONS

### 2.1. 20-Bit Tag Array Byte-Truncation Bug (`tag_array.v`)

- **Observed Vulnerability:**
  With `32 KiB / 8-way / 64B` geometry (`64` sets), the physical tag width is `_TAG_BITS = 32 - 6 - 6 = 20` bits (`addr[31:12]`). However, `custom_tag_array` previously stored tags inside `mem_model` $\rightarrow$ `xilinx_single_port_ram_no_change #(.RAM_WIDTH(20))`.
- **Root Cause Analysis:**
  `xilinx_single_port_ram_no_change.v` computes byte-lane write enables using integer division `NB_COL = RAM_WIDTH / 8` (`20 / 8 = 2` bytes = `16` bits!) and wired a **1-bit** `wren[k]` to `wea[1:0]`. As a result:
  1. Upper tag bits `[19:16]` — including `addr[31] = 1'b1` for all Chipyard DRAM addresses `0x8000_0000`! — were **never written at all** (permanently `4'h0`).
  2. Bits `[15:8]` were also never written because `wea[1]` received `1'b0` zero-padding from 1-bit `wren[k]`.
  Every DRAM lookup therefore compared `20'h80000` against `20'h00000`, causing **100% perpetual cache misses** on DRAM.
- **RTL Resolution:**
  Replaced the byte-granular `mem_model` tag wrapper in `tag_array.v` with an explicit full-width 20-bit synchronous SRAM array `tag_mem[0:63][0:7]` and 1-cycle registered readout `tag_data[k]`:

```systemverilog
// In tag_array.v: Full 20-bit Tag Storage & 1-Cycle Synchronous Read
logic [_TAG_BITS-1 : 0] tag_mem  [0 : _NUM_LINES-1][0 : NUM_WAYS-1];
logic [_TAG_BITS-1 : 0] tag_data [0 : NUM_WAYS-1];

for (k = 0; k < NUM_WAYS; k = k + 1) begin : g_tag_ways
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tag_data[k] <= '0;
        end else if (en[k] && !wren[k]) begin
            tag_data[k] <= tag_mem[current_set_idx][k];
        end
    end
end
```

---

### 2.2. Non-Blocking Way Reservation, Premature Valid Assertion & Back-to-Back Write Drop (`tag_array.v`, `tl_mshr.sv`, `data_array.v`)

- **Observed Vulnerability:**
  1. On a cache miss, `tag_array.v` previously wrote the new tag while leaving `valid_reg = 1` (causing subsequent Hit-under-Miss lookups to **false-hit on stale victim data** before the 64B refill arrived!), or if `valid_reg` was cleared to `0` without reservation, a second miss to the same set picked the **exact same victim way** (`way_vld`), clobbering the first MSHR's refill target.
  2. In `data_array.v`, the write strobe was gated by an edge detector: `write_click = valid && (write | write_all) && !write_prev`. Whenever a 1-cycle 512-bit refill (`return_valid`) or MSHR store replay occurred on the cycle immediately following a CPU Write Hit, `write_prev == 1` **silently dropped the write**.
- **RTL Resolution:**
  1. Added `pending_fill_reg[0:63][0:7]` in `tag_array.v` and `way_table[0:7]` in `tl_mshr.sv`: on a primary miss, `valid_reg` is cleared to `0` while `pending_fill_reg` reserves the allocated way until `fetch_done` (`refill_valid`) commits the 512-bit line.
  2. Added an eviction holding buffer (`evict_tag_buf`, `evict_set_buf`, `evict_data_buf`, `evict_buf_valid`) with automatic snoop cancellation if a Channel B `Probe` writes back the victim line first.
  3. Removed the buggy `!write_prev` gate in `data_array.v`:

```verilog
// In data_array.v: Allow consecutive-cycle Write Hits, 512-bit Refills, and MSHR Store Replays
wire write_click = valid && (write | write_all);
```

---

### 2.3. Post-Reset Illegal Prefetch, Missing `posedge`, and 67M-Cycle CAM Freeze (`fetch_unit.sv`, `ram_dp.v`)

- **Observed Behavior:**
  1. Immediately after reset deassertion, `fetch_unit.sv` attempted to issue a prefetch read to address `0x0000_0040` (inside BootROM/Debug space, illegal for coherent `AcquireBlock` and crashing `TLMonitor_43`).
  2. Line 150 of `fetch_unit.sv` contained `always_ff @( clk )` without `posedge`, violating SystemVerilog synthesis/Verilator edge-sensitivity rules.
  3. Pre-integration simulation froze for over 40 seconds at startup and never completed CAM writes.
- **Root Cause Analysis:**
  - In `fetch_unit.sv`, `lifetime = ~lifetime_p` resets to `2'b11` (`empty = 1`), and `STATE_IDLE` had `else if (empty)` **without checking `&& prefetch`**, triggering an unsolicited prefetch on cycle 1 even when `prefetch = 0`.
  - Worse, `tag_buffer` (`cam_bram`) was instantiated with `.SLICE_WIDTH(_TAG_BITS + _LINE_BITS)` = **`26`**, allocating a BRAM of **`2^26 = 67,108,864` words** and holding `cam_bram` in `STATE_INIT` (`write_busy = 1`) for **67,108,864 clock cycles** after reset!
  - Simultaneously, in `ram_dp.v`, when `SIZE = 4` (`DATA_WIDTH = 4 < 8`), integer division `DATA_WIDTH / 8` evaluated to **`0`**, generating **zero write processes** (`for (b = 0; b < 0; b = b + 1)`) on Port B.
- **RTL Resolution:**
  - Gated idle prefetch with `else if (empty && prefetch)`, fixed `always_ff @(posedge clk or negedge rst_n)`, and set `.SLICE_WIDTH(4)` (`16`-cycle `STATE_INIT` instead of `67M` cycles) in `fetch_unit.sv`.
  - Parameterized `B_WE_WIDTH = (DATA_WIDTH >= 8) ? (DATA_WIDTH / 8) : 1` with narrow-word Port B write support in `ram_dp.v`.

---

### 2.4. 8-Beat `GrantData` Refill Slot Off-By-One Overwrite (`read_controller.v`)

- **Observed Behavior:**
  During standalone smoke testing of a cold Load Miss to `0x8000_0008` (word slot 1), the cache returned word 2 (`0xA5A50002_5A5A0002`) instead of word 1 (`0xA5A50001_5A5A0001`).
- **Root Cause Analysis:**
  `read_controller.v` registered `data_slot_idx <= counter_wire` on `posedge clk` while simultaneously writing `cache_read_data[j]` when `j == data_slot_idx && mem_read_done`. On an 8-beat consecutive `GrantData` burst from SiFive L2 `InclusiveCache`:
  - Beat 0 (`counter_wire = 0`, `data_slot_idx = 0`) wrote slot 0 and latched `data_slot_idx <= 0`.
  - Beat 1 (`counter_wire = 1`, `data_slot_idx = 0`) **overwrote slot 0 with beat 1**!
  - Beats 2..7 wrote slots 1..6 (shifting the entire cache line by 64 bits), and **slot 7 remained all-zeros forever**.
- **RTL Resolution:**
  Indexed the beat-capture demultiplexer directly with `counter_wire` (matching `all_beats_received`):

```verilog
// In read_controller.v: Capture each 64-bit GrantData beat into its exact word slot (0..7)
for (j = 0; j < _NUM_TRANSFER; j = j + 1) begin
    always @(posedge clk_l, negedge rst_n) begin
        cache_read_data[(j+1)*DATA_SIZE-1 -: DATA_SIZE] <= (rst_n == 0) ? 0 :
            (j == counter_wire && cur_state == STATE_MEM_RD_WAIT && mem_read_done)
                ? mem_read_data
                : cache_read_data[(j+1)*DATA_SIZE-1 -: DATA_SIZE];
    end
end
```

---

### 2.5. Combinational Ping-Pong Loops & MSHR Coalesced Store-to-Load Forwarding (`fsm_nb.v`, `tl_mshr.sv`, `cache_controller_nb.v`)

- **Observed Behavior & Root Cause:**
  1. In `fsm_nb.v`, `always @*` defaulted `fw_addr = '0` before assigning `fw_addr = addr_keep` in `STATE_COMPARE`. Because `fw_addr` fed `tl_mshr.lookup_addr` $\rightarrow$ `mshr_lookup_match` $\rightarrow$ `tag_array.mshr_coalesce_hit` $\rightarrow$ `fsm_miss_ready` $\rightarrow$ `fsm_nb`, any zero-time glitch created a combinational feedback loop (`UNOPTFLAT` / simulator hang).
  2. When a Store Miss was followed by a coalesced Load Miss to the **same in-flight 64B cache line**, replaying the MSHR linked list directly from `return_data` returned stale pre-store DRAM bytes to the coalesced load.
- **RTL Resolution:**
  1. Drove `fw_addr`, `fw_data`, and `fw_rw` glitch-free from `(cur_state == STATE_IDLE) ? in_* : *_keep` in `fsm_nb.v`, and decoupled `ready -> valid` handshakes across `cache_controller_nb.v` and `cache_system_tl_top.sv`.
  2. Activated full linked-list MSHR coalescing (`in_flight_table`, `need_issue_table`) in `tl_mshr.sv` and added a 512-bit `refill_line_buf` in `cache_controller_nb.v` that merges byte-masked MSHR stores on the fly so subsequent coalesced loads in the same MSHR chain receive updated bytes immediately.

---

### 2.6. Unified S0/S1 Backpressure Alignment, Single Store-Ack, 7-Bit Tag Formatting & RV64A AMO Sequencer (`l1_dcache_wrapper.sv`)

- **Root Cause Analysis of `VtCPUAdapterV2` Contracts:**
  Inspection of the generated Chisel shims (`VtCPULdShimV2.sv`, `VtCPUReadShimV2.sv`, `VtCPUStoreShimV2.sv`, `VtCPUAmoFsmV2.sv`, `HellaCacheArbiter.sv`) revealed four strict `HellaCacheIO` requirements:
  1. **Both cached and MMIO stores** present address/tag/cmd in **Stage S0** and write data/mask (`io_cpu_s1_data_data`, `io_cpu_s1_data_mask`) in **Stage S1**. If the cache stalls in S1, S1 write data disappears on the next cycle unless latched into hold registers.
  2. `cache_system_tl_top` already emits `TL_D_ACCESS_ACK` (`tag = 7'd0`) for every Store Hit and Store Miss; an extra wrapper `store_ack_q` emitted **two acknowledgments per store**, desynchronizing `VtCPUStoreShimV2`.
  3. `uLd` and `uPtw` read `io_mem_resp_bits_data_raw` (unshifted 64-bit doubleword) for DRAM `[0x8000_0000, 0xC000_0000)` and `io_mem_resp_bits_data` for MMIO, while `uAmo` (`VtCPUAmoFsmV2`, used by `syscalls.c` spinlocks/`amoswap`) issues `M_XA_*` (`cmd = 4, 8..15`) and consumes sign-extended `io_mem_resp_bits_data`.
- **RTL Resolution:**
  - Implemented a unified S0 $\rightarrow$ S1 pipeline register (`s1_valid_q`) with backpressure hold registers (`s1_wdata_hold_q`, `s1_wmask_hold_q`), removed duplicate `store_ack_q`, preserved all 7 tag bits (`SOURCE_WIDTH = 7`) with a 128-entry per-tag sub-word formatting table (`format_resp_data`), and added an atomic RV64A Read-Modify-Write micro-sequencer (`AMO_ISSUE_RD -> AMO_WAIT_RD -> AMO_ISSUE_WR -> AMO_WAIT_WR`) + LR/SC handling.

---

## SECTION 3: VERIFICATION SUITE, BENCHMARK TELEMETRY & PERFORMANCE ANALYSIS

### 3.1. Pre-Integration 12-Scenario Functional & Concurrency Verification (`12/12 PASSED`)

Before compiling the full Chipyard SoC, `l1_dcache_wrapper` and all 18 RTL modules in `cache_custom.f` were verified against a self-checking SystemVerilog TileLink-C L2 responder testbench:

| Test ID | Verification Scenario | Channels Exercised | Result |
| :---: | :--- | :---: | :---: |
| **Test 1** | Reset initialization & post-reset idle bus silence (zero spurious prefetches) | A, B, C, D, E | **PASSED** |
| **Test 2** | Cold Load Miss (`AcquireBlock(NtoT)` $\rightarrow$ 8-beat `GrantData` $\rightarrow$ `GrantAck`) | A, D, E | **PASSED** |
| **Test 3** | Same-line Load Hit (`data_raw` lane + signed 32-bit sub-word `data` formatting, 0 misses) | Core Fast-Path | **PASSED** |
| **Test 4** | Cached Store Hit (S0 $\rightarrow$ S1 alignment, exact single store ack, read-back check) | Core Fast-Path | **PASSED** |
| **Test 5** | Store Miss + Coalesced Load Miss to same in-flight 64B line (byte-forwarding check) | A, D, E + MSHR | **PASSED** |
| **Test 6** | Channel B `Probe(toB)` on Dirty Line $\rightarrow$ 8-beat `ProbeAckData(TtoN)` writeback to L2 | B, C | **PASSED** |
| **Test 7** | Channel B `Probe(toN)` on Invalidated/Miss Line $\rightarrow$ 1-beat `ProbeAck(NtoN)` | B, C | **PASSED** |
| **Test 8** | RV64A `AMOSWAP.W` atomic Read-Modify-Write (old value return + new value commit) | Core + AMO FSM | **PASSED** |
| **Test 9** | 9-way conflict Dirty Victim Eviction $\rightarrow$ 8-beat `ReleaseData(TtoN)` + `ReleaseAck` | C, D | **PASSED** |
| **Test 10** | Uncached MMIO Bypass (`0x1000_0000`, `source = 4'd8`) `PutFullData` + `Get` | A, D | **PASSED** |
| **Test 11** | Non-Blocking Hit-under-Miss out-of-order Load Hit completion while L2 holds `GrantData` | A, D + MSHR | **PASSED** |
| **Test 12** | Deadlock-Free Channel B `Probe` $\rightarrow$ `ProbeAckData` while `AcquireBlock` awaits `GrantData` | A, B, C, D, E | **PASSED** |

---

### 3.2. Full-SoC Iso-Specification Benchmark Comparison (`dhrystone` & `mm`)

Both benchmarks were executed on `VtSingleCPUV2VerilatorConfig` (`32 KiB`, `8-Way`, `64B Line`, `8 MSHRs`, `64-bit` data) with Verilator `--assert` (`TLMonitor_43` active):

#### Benchmark 1: `dhrystone.riscv` (Integer Pointer, String & Stack Intensive)

| Metric | Baseline (`NonBlockingDCache`) | Custom (`rtl_2` 5-Ch TL-C) | Delta / Comparison |
| :--- | ---: | ---: | :--- |
| **Execution Status** | **COMPLETED** | **COMPLETED** | All self-checks & `TLMonitor` assertions passed |
| **Microseconds / Run** | `579 us` | `792 us` | Nominal @ 1 MHz timer reference |
| **Dhrystones / Second** | `1,724` | `1,261` | 73.1% of Rocket pipelined throughput |
| **Retired Instructions (`minstret`)** | **`213,024`** | **`213,024`** | **100% bit-exact instruction match (`0` diff)** |
| **Execution Cycles (`mcycle`)** | `289,919` | `396,324` | `+106,405` cycles (`+36.7%`) |
| **IPC (Instructions / Cycle)** | `0.7348` | `0.5375` | `-26.8%` IPC due to 3-cycle Hit FSM window |
| **CPI (Cycles / Instruction)** | `1.3609` | `1.8605` | `+0.4996` CPI |
| **Total `coreReqValid` Cycles (`perf`)** | `187,103` | `273,823` | Includes held `coreReqValid` wait cycles *(§3.3)* |
| **L1 Cache Misses (`perf.acquire`)** | `46` | **`44`** | **`-4.3%` fewer cache misses** |
| **Miss Rate (%)** | `0.0246%` | **`0.0161%`** | High hit rate (`99.98%`) |
| **Front-End Busy/Stall Cycles (`perf`)** | `195` | `72,787` | Dominated (>98.5%) by 3-cycle Hit FSM busy |
| **Apparent `Stall / Miss` Ratio** | `4.24 cyc` | `1,654.25 cyc` | Artifact of dividing Hit-busy cycles by 44 misses |
| **Reported AMAT** | `1.0010 cyc` | `1.2658 cyc` | True L2 miss refill latency $\approx$ `22` cycles |
| **Verilator Walltime** | `103.85 s` | `297.52 s` | Single-threaded RTL + `TLMonitor` simulation |

#### Benchmark 2: `mm.riscv` (Register- & Cache-Blocked Double-Precision Matrix Multiply)

| Metric | Baseline (`NonBlockingDCache`) | Custom (`rtl_2` 5-Ch TL-C) | Delta / Comparison |
| :--- | ---: | ---: | :--- |
| **Execution Status** | **COMPLETED** | **COMPLETED** | `reg block 4x5x6, cache block 24x25x24` |
| **Floating-Point Ops / Throughput** | `28,800 flops` (`652 Mflops/GHz`) | `28,800 flops` (`606 Mflops/GHz`) | **92.9% of Rocket Mflops/GHz performance** |
| **Retired Instructions (`minstret`)** | **`24,428`** | **`24,428`** | **100% bit-exact instruction match (`0` diff)** |
| **Execution Cycles (`mcycle`)** | `44,167` | **`47,518`** | **Only `+3,351` cycles (`+7.59%`)** |
| **IPC (Instructions / Cycle)** | `0.5531` | **`0.5141`** | Within `7.1%` of baseline Rocket IPC |
| **CPI (Cycles / Instruction)** | `1.8080` | `1.9452` | `+0.1372` CPI |
| **Total `coreReqValid` Cycles (`perf`)** | `328,156` | `344,570` | Full-sim counter (BootROM + init + `mm` + exit) |
| **L1 Cache Misses (`perf.acquire`)** | `341` | **`270`** | **`-20.8%` (`-71`) fewer cache misses!** |
| **Miss Rate (%)** | `0.1039%` | **`0.0784%`** | `-24.5%` relative miss-rate reduction |
| **Front-End Busy/Stall Cycles (`perf`)** | `1,755` | `20,556` | Mostly initialization loop back-to-back stores |
| **Apparent `Stall / Miss` Ratio** | `5.15 cyc` | `76.13 cyc` | Includes Hit-FSM busy cycles during array init |
| **Reported AMAT** | `1.0053 cyc` | `1.0597 cyc` | Near-ideal effective memory access latency |
| **Verilator Walltime** | `171.71 s` | `293.77 s` | Single-threaded Verilator simulation |

---

### 3.3. Microarchitectural Root-Cause Analysis of Benchmark Telemetry

1. **100% Coherent `tohost` Termination Without Uncached Hacks:**
   Unlike the earlier prototype that carved out `0x8000_1000`–`0x8000_1040` as uncached MMIO, both `dhrystone` and `mm` cached `tohost` as normal Write-Back DRAM lines. When CVA6 wrote `tohost = 1`, `SimTSI` probed L2, L2 sent a Channel B `Probe` to `l1_dcache_wrapper`, and `tl_channel_c_engine` flushed the dirty 64B line via `ProbeAckData(TtoN)` on Channel C — terminating Verilator cleanly.
2. **Why Custom `rtl_2` Achieves 20.8% Fewer Cache Misses on `mm` (`270` vs. `341`):**
   - **Direct Exclusive `Trunk (NtoT)` Acquisition:** In `mm`, matrix `C[i][j]` is read first and written back later (`C[i][j] += A * B`). Rocket can acquire read lines in shared `Branch` permission and later issue secondary `AcquirePerm (B -> T)` upgrade requests (counted on `io_mem_perf_acquire`). `rtl_2` acquires all cached lines directly with `NtoT` exclusive permission, turning subsequent stores to `C[i][j]` into zero-bus-traffic local Write Hits.
   - **Deterministic Free-Way-First + NMRU Replacement:** Filling all 8 invalid ways deterministically before NMRU rotation avoids premature LFSR/PLRU conflict evictions across `mm`'s `24x25x24` blocked tiles.
3. **Why `Stall_Cycles`, `Total_Accesses`, and Apparent `Avg Miss Penalty` Are Higher (`VtCPUAdapterV2` Counter Semantics):**
   In `VtCPUAdapterV2.sv` (lines 163–176), the hardware counters measure:
   ```verilog
   wire coreReqValid = io_cva6_req_1_data_req | io_cva6_req_2_data_req | io_cva6_req_0_data_req;
   if (coreReqValid)                     totalAccessCnt <= totalAccessCnt + 64'h1;
   if (io_mem_perf_acquire)              cacheMissCnt   <= cacheMissCnt   + 64'h1;
   if (coreReqValid & ~io_mem_req_ready) stallCycleCnt  <= stallCycleCnt  + 64'h1;
   ```
   - **Rocket `NonBlockingDCache`** uses a **fully pipelined 3-stage SRAM (`1 hit / 1 cycle`)**, keeping `io_mem_req_ready = 1` continuously during back-to-back hits.
   - **Custom `rtl_2`** uses a **non-pipelined multi-cycle Hit FSM (`STATE_IDLE` $\leftrightarrow$ `STATE_COMPARE`, `CFG_LATENCY = 2`)** that holds `io_mem_req_ready = 0` for **3 cycles** on every lookup (1 request every ~4 cycles).
   - Whenever CVA6 issues back-to-back loads/stores (heavily concentrated in `dhrystone`'s `strcpy`/`strcmp`/stack sequences), `coreReqValid` stays asserted for 2–3 wait cycles while `io_mem_req_ready == 0`, incrementing **both** `stallCycleCnt` (`+72,592`) and `totalAccessCnt` (`187,103 -> 273,823`). Dividing `72,787` total front-end busy cycles (>98.5% of which are Hit-FSM busy cycles) by only `44` misses inflates `Stall_Cycles / Cache_Misses` to `1,654.25`, whereas an actual L2 `AcquireBlock` refill takes only **~22 cycles**.
   - Conversely, in `mm`, CVA6's multi-cycle `fmadd.d` FPU operations space out memory accesses in the inner loop, naturally hiding `rtl_2`'s 3-cycle Hit lookup window and delivering **93% of Rocket's overall execution speed (`47,518` vs. `44,167` cycles)**.

---

## SECTION 4: ARCHITECTURAL ROADMAP & NEXT OPTIMIZATION ITEMS

1. **Eliminate Redundant Wait Cycle in `STATE_COMPARE` (`CFG_LATENCY = 2` $\rightarrow$ `1`):**
   - Both `tag_mem` (`tag_array.v`) and `d_array` (`data_array.v`) already present valid synchronous read data on the **first cycle** of `STATE_COMPARE`. Removing the extra `latency_counter` wait cycle reduces Hit lookup occupancy from 3 busy cycles to 1–2 cycles, immediately cutting Dhrystone front-end stalls by ~40–50%.
2. **Pipeline `fsm_nb` & `custom_tag_array` for Sustained `1 Hit / Cycle` Throughput:**
   - Decouple Stage S0 (SRAM read enable) from Stage S1 (tag comparison, hit muxing, and write-hit commit) so consecutive Read Hits stream back-to-back with `io_cpu_req_ready = 1` every cycle, matching Rocket's 3-stage pipeline throughput.
3. **Multi-Source Concurrent `AcquireBlock` Transactions (`source = 4'd0..4'd7`):**
   - Map `mem_a_source` directly to `{1'b0, active_mshr_id}` (`4'd0..4'd7`, all legal coherent IDs in `TLMonitor_43`) so multiple MSHR primary misses can overlap downstream L2/DRAM latency concurrently rather than serializing `AcquireBlock` -> `GrantAck` one line at a time.
4. **Disaggregated Hardware Performance Counters:**
   - Add dedicated internal counters inside `l1_dcache_wrapper.sv` separating **(a)** handshaken requests (`s0_fire`), **(b)** Hit-FSM busy stall cycles, **(c)** true MSHR miss-refill stall cycles, and **(d)** Channel B snoop & Channel C writeback counts.
