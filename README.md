# VtCPU (CVA6 + Chipyard) & Custom Non-Blocking L1 Data Cache (`v6a_ws`)

Iso-spec Custom 5-Channel TileLink-C Non-Blocking L1 Data Cache with **Hardware Dynamic Way-Shutdown (`v6a_ws` / `v6a_atd_dirty`)** integrated into **VtCPU** (CVA6 RV64GC + Chipyard SoC) targeting **Xilinx ZCU102 @ 50 MHz**.

## 1. Hardware Specification (1:1 Iso-Spec Parity with Rocket `NonBlockingDCache`)
- **Capacity / Geometry:** `32 KiB` (`8 × RAMB36E2` via `xpm_memory_sdpram`), `64 B/line`, `8-Way × 64 Sets`, `64-bit` datapath
- **Non-Blocking / Coherence:** `8 MSHRs` (Hit-under-Miss, Miss-under-Miss, linked-list coalescing), full 5-channel **TileLink-C** (`AcquireBlock`, `Probe/ProbeAck/ProbeAckData`, `ReleaseData/ReleaseAck`, `GrantData/GrantAck`), hardware RV64A AMO ALU, 4-entry Circular Store Buffer (STB), 1-cycle fast-path S0→S1 hit pipeline
- **Replacement Policy:** `NMRU-Guard + Stride-8 2-bit SRRIP` (Distributed LUTRAM)
- **Dynamic Way-Shutdown (`v6a_atd_dirty`):** Sampled-Set ATD (`16×8` Distributed LUTRAM `RAM16X1S`), fixed-point 256-access epoch evaluator (`{2, 4, 6, 8}` ways), Dirty-Flush Guard (`0` Dirty Flushes), Global Pending-Way Guard, and real hardware `RAMB36E2/SLEEP` control (`2-cycle` wakeup) on Ways `2..7`
- **ZCU102 Clock:** `50.0 MHz` (`WNS = +0.398 ns`, `TNS = 0`, `WHS = +0.011 ns`, `0` DRC errors)

## 2. Repository Layout
```text
Cache/
├── Cache_Full/
│   ├── rtl_2/                     # Active Custom L1 D-Cache RTL (v6a_ws) + way_shutdown_ctrl.sv + filelists
│   │   └── tilelinkC/             # tl_pkg.sv, tl_mshr.sv, tl_channel_c_engine.sv
│   ├── rtl/                       # Legacy reference RTL
│   └── sim/                       # Standalone unit testbenches
├── VtCPU/                         # Chipyard generator for VtCPU (CVA6 + VtCPUAdapterV2 + Configs)
│   └── chipyard/                  # VtCPUConfigs.scala, ExtBootRom.scala
├── chipyard_integration/          # Everything needed to integrate into Chipyard on ws2!
│   ├── setup_ws2.sh               # Automated portable setup script
│   ├── patches/                   # chipyard_build_sbt.patch, chipyard_verilator_makefile.patch
│   ├── fpga/                      # chip_top_zcu102_wrapper.sv
│   └── gen_collateral_overrides/  # 7 patched SV files (VtCPUTile, VtCPUAdapterV2, TLROM, TLToAXI4, ...)
├── compare/                       # Smoke/deadlock/way-shutdown testbenches (25 tests) & 10-bench runner
├── fpga/
│   ├── benchmarks/                # All 10 FPGA benchmarks (*_fpga.{riscv,bin}) + src/ + syscalls_fpga.c
│   ├── v6a_reports/               # v6a Post-Route reports & V6A_RELEASE_NOTES.md
│   ├── v6a_ws_reports/            # v6a_ws Post-Route reports, SLEEP pin check & V6A_WS_RELEASE_NOTES.md
│   └── *.tcl / *.sh / *.xdc       # Vivado ZCU102 build, verify_v6a_ws_routed.tcl, run_v6a_ws_step3.sh & psu_init.tcl
├── asic_est/                      # Yosys / OpenSTA estimation scripts
├── docs/                          # RTL hierarchy & architecture diagrams
└── report/                        # Technical integration & weekly reports
```

> **Note:** Heavy binary build outputs (`*.bit`, `*.dcp`, `*.tar.gz`, `vivado_vtcpu_*`, `VtCPU/target/`, `compare/obj_*/`) are excluded via `.gitignore`. Transfer the prebuilt FPGA deliverable tarball `vtcpu_custom_v6a_ws_zcu102_<timestamp>.tar.gz` separately (e.g., via `scp`/`rsync`) to `ws2` / board host.

---

## 3. Quick Start

### Step 1 — Clone & Run Portable Setup
```bash
git clone git@github.com:caonamshynd20122000/Cache.git
cd Cache
./chipyard_integration/setup_ws2.sh /path/to/chipyard
```

### Step 2 — Run 25 Standalone RTL Regression Tests (~3s, `iverilog`)
```bash
FILES=$(grep -v '^[#+]' Cache_Full/rtl_2/cache_custom.f | grep '\S')
iverilog -g2012 -DMULTIWAY -I Cache_Full/rtl_2 -I Cache_Full/rtl_2/tilelinkC $FILES compare/tb_l1_dcache_smoke.sv -o /tmp/smoke.vvp && vvp /tmp/smoke.vvp
iverilog -g2012 -DMULTIWAY -I Cache_Full/rtl_2 -I Cache_Full/rtl_2/tilelinkC $FILES compare/tb_v6a_deadlock_reg.sv -o /tmp/reg.vvp && vvp /tmp/reg.vvp
iverilog -g2012 -DMULTIWAY -I Cache_Full/rtl_2 -I Cache_Full/rtl_2/tilelinkC $FILES compare/tb_v6a_ws_reg.sv -o /tmp/ws.vvp && vvp /tmp/ws.vvp
```

### Step 3 — Build & Verify Full-SoC Verilator (10/10 Benchmarks)
```bash
source /path/to/chipyard/env.sh
cd /path/to/chipyard/sims/verilator
make CONFIG=VtSingleCPUV2VerilatorConfig USE_CUSTOM_CACHE=1 CACHE_ROOT=/path/to/Cache -j4
/path/to/Cache/compare/run_v6a_ws_10bench.sh
```

### Step 4 — Vivado ZCU102 Post-Route Build, `SLEEP` Pin Check & Packaging
```bash
/path/to/Cache/fpga/run_v6a_ws_step3.sh
```

---

## 4. Verification & Post-Route PPA Summary (ZCU102 @ 50 MHz)

| Metric | Baseline (`NonBlockingDCache`) | Custom `v6a` | **Custom `v6a_ws` (`v6a_atd_dirty`)** |
| :--- | :---: | :---: | :---: |
| **Benchmarks (Full-SoC Verilator)** | 10/10 PASS | 10/10 PASS | **10/10 PASS** (`0` SLEEP/dirty assertions) |
| **L1D Total LUTs (`dcache`)** | `3,580` | `4,623` (`622` LUTRAM) | **`5,809`** (`5,099` Logic + `710` LUTRAM) |
| **L1D Total FFs (`dcache`)** | `1,802` | `1,979` | **`2,310`** (`u_way_sd` = `276` FFs) |
| **L1D RAMB36 (`dcache`)** | `8` | `8` | **`8`** (`6/8` ways actively driven on `RAMB36E2/SLEEP`) |
| **ChipTop Power (Vivado vectorless)** | `206 mW` | `212 mW` (`dcache 14 mW`) | **`207 mW`** *(DSE: `+34.56%` ZCU102 EDP, `-42.6%` 22nm leak)* |
| **Timing @ 50 MHz** | `WNS +0.474 ns, TNS 0` | `WNS +0.312 ns, TNS 0` | **`WNS = +0.398 ns, TNS = 0, WHS = +0.011 ns`** (`0` DRC errors) |

See [fpga/v6a_ws_reports/V6A_WS_RELEASE_NOTES.md](fpga/v6a_ws_reports/V6A_WS_RELEASE_NOTES.md) and [fpga/v6a_reports/V6A_RELEASE_NOTES.md](fpga/v6a_reports/V6A_RELEASE_NOTES.md) for full details.
