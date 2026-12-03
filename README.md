# VtCPU (CVA6 + Chipyard) & Custom Non-Blocking L1 Data Cache (`v6a`)

Iso-spec Custom 5-Channel TileLink-C Non-Blocking L1 Data Cache integrated into **VtCPU** (CVA6 RV64GC + Chipyard SoC) targeting **Xilinx ZCU102 @ 50 MHz**.

## 1. Hardware Specification (1:1 Iso-Spec Parity with Rocket `NonBlockingDCache`)
- **Capacity / Geometry:** `32 KiB` (`8 × RAMB36E2`), `64 B/line`, `8-Way × 64 Sets`, `64-bit` datapath
- **Non-Blocking / Coherence:** `8 MSHRs` (Hit-under-Miss, Miss-under-Miss, linked-list coalescing), full 5-channel **TileLink-C** (`AcquireBlock`, `Probe/ProbeAck/ProbeAckData`, `ReleaseData/ReleaseAck`, `GrantData/GrantAck`), hardware RV64A AMO ALU, 4-entry Circular Store Buffer (STB), 1-cycle fast-path S0→S1 hit pipeline
- **Replacement Policy:** `NMRU-Guard + Stride-8 2-bit SRRIP` (Distributed LUTRAM)
- **ZCU102 Clock:** `50.0 MHz` (`WNS = +0.312 ns`, `TNS = 0`, `WHS = +0.011 ns`, `0` combinational loops)

## 2. Repository Layout
```text
Cache/
├── Cache_Full/
│   ├── rtl_2/                     # Active Custom L1 D-Cache RTL (v6a) + cache_custom.f / cache_custom_rel.f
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
├── compare/                       # Smoke/regression testbenches (tb_l1_dcache_smoke.sv, tb_v6a_deadlock_reg.sv) & reports
├── fpga/
│   ├── benchmarks/                # All 10 FPGA benchmarks (*_fpga.{riscv,bin}) + src/ + syscalls_fpga.c
│   ├── v6a_reports/               # Post-Route utilization, power, timing, LUTRAM logs & V6A_RELEASE_NOTES.md
│   └── *.tcl / *.sh / *.xdc       # Vivado ZCU102 build & JTAG bringup scripts + psu_init.tcl
├── asic_est/                      # Yosys / OpenSTA estimation scripts
├── docs/                          # RTL hierarchy & architecture diagrams
└── report/                        # Technical integration & weekly reports
```

> **Note:** Heavy binary build outputs (`*.bit`, `*.dcp`, `*.tar.gz`, `vivado_vtcpu_*`, `VtCPU/target/`, `compare/obj_*/`) are excluded via `.gitignore`. Transfer the prebuilt FPGA deliverable tarball `vtcpu_custom_v6a_zcu102_<timestamp>.tar.gz` separately (e.g., via `scp`/`rsync`) to `ws2` / board host.

---

## 3. Quick Start on `ws2`

### Step 1 — Clone & Run Portable Setup
```bash
git clone git@github.com:caonamshynd20122000/Cache.git
cd Cache
./chipyard_integration/setup_ws2.sh /path/to/chipyard
```
*(Running without `/path/to/chipyard` updates `Cache_Full/rtl_2/cache_custom.f` for standalone tests only.)*

### Step 2 — Run 20 Standalone Smoke & Deadlock Regression Tests (~2s, `iverilog`)
```bash
iverilog -g2012 -DMULTIWAY -f Cache_Full/rtl_2/cache_custom.f compare/tb_l1_dcache_smoke.sv -o /tmp/smoke.vvp && vvp /tmp/smoke.vvp
iverilog -g2012 -DMULTIWAY -f Cache_Full/rtl_2/cache_custom.f compare/tb_v6a_deadlock_reg.sv -o /tmp/reg.vvp && vvp /tmp/reg.vvp
```

### Step 3 — Build & Verify Full-SoC Verilator (10/10 Benchmarks)
```bash
cd /path/to/chipyard/sims/verilator
make CONFIG=VtSingleCPUV2VerilatorConfig USE_CUSTOM_CACHE=1 CACHE_ROOT=/path/to/Cache -j4

# Note: TLROM.sv uses direct-boot to 0x80000000 -> always pass +loadmem=<elf>!
./simulator-chipyard.harness-VtSingleCPUV2VerilatorConfig-custom-cache \
  +permissive +loadmem=/path/to/Cache/fpga/benchmarks/qsort_large_fpga.riscv +max-cycles=5000000 \
  +permissive-off /path/to/Cache/fpga/benchmarks/qsort_large_fpga.riscv
```

---

## 4. `v6a` Verification & Post-Route PPA Summary (ZCU102 @ 50 MHz)

| Metric | Baseline (`NonBlockingDCache`) | Custom `v5` | **Custom `v6a`** |
| :--- | :---: | :---: | :---: |
| **Benchmarks (Full-SoC Verilator)** | 10/10 PASS | 9/10 (`qsort_large` timeout) | **10/10 PASS** (`qsort_large`: `1,586` vs Base `2,122` misses, `-25.3%`) |
| **L1D Total LUTs (`dcache`)** | `3,580` | `16,000` | **`4,623`** (`4,001 Logic + 622 LUTRAM`, `-71.1%` vs v5) |
| **L1D Total FFs (`dcache`)** | `1,802` | `7,890` | **`1,979`** (`-74.9%` vs v5) |
| **L1D RAMB36 (`dcache`)** | `8` | `8` | **`8`** (per-way EN gated: `9 mW -> 2 mW`, `-77.8%`) |
| **L1D (`dcache`) Dynamic Power** | `18 mW` | — | **`14 mW`** (`-22.2%` vs Baseline) |
| **Timing @ 50 MHz** | `WNS +0.474 ns` | `WNS +0.460 ns` | **`WNS = +0.312 ns, TNS = 0, WHS = +0.011 ns`** (`0` loops) |

See [fpga/v6a_reports/V6A_RELEASE_NOTES.md](fpga/v6a_reports/V6A_RELEASE_NOTES.md) for full bug root-cause analysis and per-benchmark tables.
