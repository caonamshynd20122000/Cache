# VtCPU

CVA6-derived superscalar RISC-V core generator for Chipyard: the VtCPU tile plus its D$-seam
adapters (V1 blocking / V2 nonblocking). Carried as a Chipyard generator submodule
(`generators/VtCPU`), with the CVA6 RTL nested as a further submodule at
`src/main/resources/VtCPU/vsrc/cva6`.

## System overview

![L1 D$ in the VtCPU tile](System_Overview.png)

The V2-seam L1 D$ inside a tile: CVA6 SS core → `VtCPUAdapterV2` (LD/ST/PTW shims, AMO FSM, flush
FSM, `HellaCacheArbiter`) → Rocket `NonBlockingDCache` → TL-C `dcache.node` (A·B·C·D·E) →
`tlMasterXbar` → system bus → inclusive L2 → DRAM, with the L1 I$'s own native AXI4 master feeding in
beside it. Editable source: [`L1-DCACHE-BLOCK-DIAGRAM.drawio`](L1-DCACHE-BLOCK-DIAGRAM.drawio).

## Config mixins

SoC configs (`chipyard/VtCPUConfigs.scala`) are built by `++`-composing these Chipyard `Config`
fragments, defined in `src/main/scala/VtCPU/ConfigMixins.scala`. Every `cores` param restricts the
mixin to a tile subset; `None` (default) means all VtCPU tiles.

| Mixin | Category | Signature | What it does |
|---|---|---|---|
| `WithNVtCPUCore` | core | `(n: Int = 1)` | Adds `n` VtCPU superscalar tiles (binds the `VtCPU_top_flat` blob). Composes — stack for mixed systems. Must sit right of the seam mixin so the seam's `up(TilesLocated)` sees the created tiles. |
| `WithVtCPUNonBlockingAdapter` | seam (pick one) | `(cores = None)` | **V2 seam:** `VtCPUAdapterV2` + Rocket `NonBlockingDCache` (nMSHRs=8) on the selected tiles. The seam in the diagram above. |
| `WithVtCPUBlockingAdapter` | seam (pick one) | `(cores = None)` | **V1 seam (frozen):** `VtCPUAdapter` + blocking DCache (nMSHRs=0). Already the default; used to self-document a V1 config or force V1 on a subset. |
| `WithVtCPUMemPortWidth` | width | `(widthBits = 128)` | Pins the tile mem-port master interface to `widthBits`, **independent of the SBus**. Injects a `TLWidthWidget` into the tile's master coupling (`VtCPUWideMasterPortParams`) so the tile module port elaborates at `widthBits` and the widget adapts to whatever bus the tile attaches to — a **passthrough** when the bus already matches (`WidthWidget.scala:152-155`, zero logic/latency). Use to drop the tile onto a fixed-width platform bus you do **not** configure. `64` reproduces the baseline (every matched widget is a passthrough). |

### Mem-port width: tile-owned vs bus-inherited

By default a Chipyard tile's master port width **equals the bus it attaches to** — the master
coupling has no width adapter (`HasTiles.connectMasterPorts`), so the tile port width `==`
`SystemBusKey.beatBytes`. Two ways to reach a 128-bit VtCPU mem port:

- **Inherit from the bus.** Set the SBus to 128 (`chipyard.config.WithSystemBusWidth(128)`, or the
  platform's own bus config) and the tile follows. The core is 64-bit native, so the tile's D$
  (`NBDCache`) and I$ (`coreAxiBeatBytes=8`) `TLWidthWidget`s upsize 64→128 internally. No VtCPU
  mixin needed — see `VtQuadCPUV2PlatformBus128VerilatorConfig`.
- **Own it on the tile** (`WithVtCPUMemPortWidth(128)`). The tile declares 128 regardless of the
  bus; the coupling widget adapts to the platform bus. Use this when integrating into a platform
  whose bus you cannot configure but whose width you know — see
  `VtQuadCPUV2TileWidth128VerilatorConfig` / `VtQuadCPUV2TileWidth128FPGAConfig`.

The 64-bit blob AXI is fixed (`CVA6ConfigAxiDataWidth = 64`); `VtCPUTile` declares the blackbox at
`coreAxiBeatBytes = 8` decoupled from the SBus, so neither path truncates. Verified: tile master
`[127:0]`, coupling widget 128↔bus, boot (`mt-hello4` 4/4, `rv64ui-p`).

**Composition order:** the seam mixin goes first, then `WithNVtCPUCore(n)`, then
`chipyard.config.AbstractConfig` last (the seam mixin must sit left of the core mixin so its
`up(TilesLocated)` sees the created tiles). Example — the primary V2 dev config:

```scala
class VtQuadCPUV2VerilatorConfig extends Config(
  new VtCPU.WithVtCPUNonBlockingAdapter() ++   // V2: adapter_v2 + NonBlockingDCache (nMSHRs=8)
  new VtCPU.WithNVtCPUCore(4) ++
  new chipyard.config.AbstractConfig)
```

The class name is the build handle: `simulator-chipyard.harness-<ClassName>`. The `*ZebuConfig`
variants (e.g. `VtSingleCPUV2ZebuConfig`, `VtQuadCPUV2ZebuConfig`) add the external-BootROM setup for
the host-less Zebu target.
