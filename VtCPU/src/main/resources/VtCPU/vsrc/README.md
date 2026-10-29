# VtCPU vsrc — preprocessed CVA6 blob

This directory turns the nested CVA6 submodule (`cva6/`) into **one self-contained,
namespace-prefixed SystemVerilog blob** that `VtCPUBlackbox` binds via `addPath`. The `Makefile`
here is the generator; the CVA6 sources are the input (read from `cva6/Flist.core_flat`).

## Targets

| Command | Output | tc_sram implementation | Consumed by |
|---|---|---|---|
| `make` (default) | `VtCPU.preprocessed.sv` | PULP behavioral/ASIC model (`cva6/.../tech_cells_generic/src/rtl/tc_sram.sv`) | **Chipyard elaboration** — the only blob `VtCPUBlackbox.addPath` ever sees (`VtCPUBlackbox.scala`). Correct for simulation. |
| `make fpga` | `VtCPU.fpga.preprocessed.sv` | Xilinx XPM (`cva6/.../tech_cells_generic/src/fpga/tc_sram_xilinx.sv`) | **Board flows only**, read by explicit path. Never enters the Scala `addPath` graph (would double-define `VtCPU_tc_sram`). |
| `make clean` | — | — | removes the generated blobs |

Both outputs are **identical except the `tc_sram` body**. `make fpga` just re-runs `make` with
`TC_SRAM_FILE=tc_sram_xilinx.sv` and a redirected `PREPROC_VERILOG` name (see `Makefile` `fpga:`
target). The default name **must** stay `VtCPU.preprocessed.sv` — `VtCPUBlackbox.addPath` depends on
it.

## Why the FPGA variant exists

The PULP behavioral `tc_sram` baked into `VtCPU.preprocessed.sv` is **not Vivado-synthesizable**
(the 45-bit I$ tag is a non-byte-multiple width). Board builds need the Xilinx XPM variant, which
byte-aligns internally. The FPGA build flow regenerates and swaps it automatically:

- `fpga/Makefile` (`USE_FPGA_VTCPU_SRAM ?= 1`, default **on**) runs `make -C .../vsrc fpga` and
  `cp`s `VtCPU.fpga.preprocessed.sv` over the `VtCPU.preprocessed.sv` that `VtCPUBlackbox` emitted
  into `gen-collateral`, post-elaboration. Escape hatch: `make ... USE_FPGA_VTCPU_SRAM=0`.

## How the blob is built (both targets)

1. Read the source list from `cva6/Flist.core_flat` at make time (the Flist is the source of truth;
   no hand-listed paths). Substitute the `tc_sram` entry in place, keeping Flist order (packages
   before users — order is load-bearing).
2. Concatenate + inline `` `include `` directives into one file.
3. Two rename passes prefix **every identifier and every macro the blob declares** with `VtCPU_`.
   That makes the blob hermetic: two cores can elaborate in one compilation unit without colliding,
   and the blob cannot be shadowed by a stock CVA6 in the same flist.

## When to regenerate

Re-run `make` (and `make fpga` for board flows) **after any change to the CVA6 RTL** under `cva6/`.
Both blobs are **checked in** as generated artifacts, byte-reproducible from the cva6 submodule via
the targets above — do **not** hand-edit them; regenerate instead. The AXI master is fixed at
`CVA6ConfigAxiDataWidth = 64`; width matching to a wider system bus is handled in `VtCPUTile`
(`coreAxiBeatBytes` + `TLWidthWidget`), not in the blob.
