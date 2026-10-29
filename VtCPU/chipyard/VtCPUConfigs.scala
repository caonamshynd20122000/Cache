package chipyard

import org.chipsalliance.cde.config.Config

// ============================================================================================
// VtCPU SoC configs (route δ — the VtCPU superscalar core behind the VtCPUAdapter + Rocket DCache).
//
// NAMING — every config is a VtCPU config; the class-name SUFFIX encodes the target
// harness/platform, by mixin content:
//   *VerilatorConfig : TSI/HTIF host present, testchipip bootrom (no tie-off). RTL sim with a
//                      fesvr host — HTIF tests observe tohost / $finish.
//   *FPGAConfig      : host-less — WithSerialTLTiedOff ++ WithNoSerialTL (no ext-BootROM).
//   *ZebuConfig      : host-less + external BootROM — adds WithNoBootROM ++ WithTLROMPunchthrough
//                      ++ WithTieOffTLROMInHarness ++ WithResetVectorDriven(0x10000).
//
//   CORE mixin   : WithNVtCPUCore(n) = the VtCPU superscalar core. The scalar ("DSP") core was
//                  removed with its blob — the cva6 submodule carries superscalar sources only.
//   SEAM mixins  : WithVtCPUBlockingAdapter() = V1 (blocking, nMSHRs=0) ·
//                  WithVtCPUNonBlockingAdapter() = V2 (NonBlockingDCache, nMSHRs>0) · default = V1.
//
// LOAD-BEARING: within each Config the adapter/SEAM mixin MUST sit LEFT of the core mixin so its
// up(TilesLocated) sees the created tiles. Do not reshuffle a class body's ++ order.
//
// The class name IS the build handle (simulator-chipyard.harness-<ClassName>, run_sim.sh <Config>).
// ============================================================================================


// ============================================================================================
// VERILATOR — TSI/HTIF host present, testchipip bootrom (no tie-off). RTL sim with fesvr host.
// ============================================================================================

// -- base: route δ V1 (VtCPUTile: own DCache nMSHRs=0 + VtCPUAdapter), N tiles on the
//    coherent SBus + inclusive L2 (AbstractConfig); testchipip bootrom wakes harts via MSIP.

class VtCPUVerilatorConfig extends Config(
  new VtCPU.WithNVtCPUCore(1) ++      // single VtCPU (core+adapter) tile
  new chipyard.config.AbstractConfig)

// N=2. See VT-MULTICORE-LANDING.md.
class VtDualCPUVerilatorConfig extends Config(
  new VtCPU.WithNVtCPUCore(2) ++      // two VtCPU (core+adapter) tiles
  new chipyard.config.AbstractConfig)

// N=4 — PLAIN sim-verified baseline (testchipip bootrom). The config the coh4 / atomics4 runs used;
// CLINT MSIP/MTIP + PLIC scale with NumTiles. (Renamed from the old VtQuadCoreConfig.)
class VtQuadCPUVerilatorConfig extends Config(
  new VtCPU.WithNVtCPUCore(4) ++      // four VtCPU (core+adapter) tiles
  new chipyard.config.AbstractConfig)

// N=8. hartid widens to 3b; CLINT/PLIC/bootrom scale with NumTiles. Same proven adapter path.
class VtOctaCPUVerilatorConfig extends Config(
  new VtCPU.WithNVtCPUCore(8) ++      // eight VtCPU (core+adapter) tiles
  new chipyard.config.AbstractConfig)

// -- vector: MOVED to the VtDSP generator. VtCPUAraVerilatorConfig / VtCPUAraStubVerilatorConfig are
//    now VtDSPAraVerilatorConfig / VtDSPAraStubVerilatorConfig (chipyard/generators/VtDSP). The RVV/Ara
//    path belongs to the DSP core, not the scalar-superscalar CPU.

// -- V2 seam dev configs (CPU core + NonBlocking adapter, TSI present so HTIF tests run) --

// *** Primary CPU dev config — the most widely-referenced handle. *** CPU core + VtCPUAdapterV2 +
// Rocket NonBlockingDCache (nMSHRs=8); same 4-tile testchipip-bootrom setup as VtQuadCPUVerilatorConfig.
class VtQuadCPUV2VerilatorConfig extends Config(
  new VtCPU.WithVtCPUNonBlockingAdapter() ++   // adapter_v2 + NonBlockingDCache (nMSHRs=8)
  new VtCPU.WithNVtCPUCore(4) ++
  new chipyard.config.AbstractConfig)

// Case-2 proof: the PLATFORM owns the bus. WithSystemBusWidth(128) sits to the RIGHT of the VtCPU
// mixins -- mimicking a 128-bit integration bus that VtCPU does NOT configure. With WithNVtCPUCore's
// old sbus=64 pin removed, VtCPU FOLLOWS that bus and the tile interface elaborates at 128 with NO
// VtCPU-specific width mixin. If the pin were still present it would clobber this back to 64. This is
// the deliverable case-2 pattern (drop the tile onto a fixed 128 bus, zero VtCPU width config).
class VtQuadCPUV2PlatformBus128VerilatorConfig extends Config(
  new VtCPU.WithVtCPUNonBlockingAdapter() ++
  new VtCPU.WithNVtCPUCore(4) ++
  new chipyard.config.WithSystemBusWidth(128) ++   // platform bus, RIGHT of the VtCPU mixins
  new chipyard.config.AbstractConfig)

// Tile-owned width proof: WithVtCPUMemPortWidth(128) pins the tile mem port to 128 as a TILE config,
// while the SBus is left at the AbstractConfig default (64). If the tile module master port elaborates
// at 128 with a 64-bit SBus, the width is owned by the tile, NOT inherited from the bus. The coupling
// TLWidthWidget adapts 128->64 here (real, because widths differ); on a real 128-bit platform bus it
// is a passthrough. This is the case-2 deliverable: set the width on the tile, no bus config.
class VtQuadCPUV2TileWidth128VerilatorConfig extends Config(
  new VtCPU.WithVtCPUMemPortWidth(128) ++          // TILE owns 128, independent of the SBus
  new VtCPU.WithVtCPUNonBlockingAdapter() ++
  new VtCPU.WithNVtCPUCore(4) ++
  new chipyard.config.AbstractConfig)               // SBus stays 64 (default)

// Cell C — CPU core + V1 blocking seam (nMSHRs=0).
class VtQuadCPUV1FPGAConfig extends Config(
  new VtCPU.WithVtCPUBlockingAdapter() ++       // SEAM: V1 blocking (explicit)
  new VtCPU.WithNVtCPUCore(4) ++             // CORE: CPU (default)
  new chipyard.harness.WithSerialTLTiedOff ++
  new testchipip.serdes.WithNoSerialTL ++
  new chipyard.config.WithUniformBusFrequencies(100.0) ++
  new chipyard.config.AbstractConfig)

// Cell D — CPU core + V2 nonblocking seam (adapter_v2 + NonBlockingDCache nMSHRs=8).
// The single/dual Cell-D handles. The former quad Cell-D config (VtQuadSSV2FPGAConfig) was
// textually identical to VtQuadCPUV2FPGAConfig below — its distinguishing scalarCore=Some(false)
// selector was a no-op once every tile is a CPU — so it was collapsed into that one.

class VtSingleCPUV2FPGAConfig extends Config(
  new VtCPU.WithVtCPUNonBlockingAdapter() ++    // SEAM: V2 nonblocking
  new VtCPU.WithNVtCPUCore(1) ++             // CORE: CPU (default)
  new chipyard.harness.WithSerialTLTiedOff ++
  new testchipip.serdes.WithNoSerialTL ++
  new chipyard.config.WithUniformBusFrequencies(50.0) ++
  new chipyard.config.AbstractConfig)

class VtDualCPUV2FPGAConfig extends Config(
  new VtCPU.WithVtCPUNonBlockingAdapter() ++    // SEAM: V2 nonblocking
  new VtCPU.WithNVtCPUCore(2) ++             // CORE: CPU (default)
  new chipyard.harness.WithSerialTLTiedOff ++
  new testchipip.serdes.WithNoSerialTL ++
  new chipyard.config.WithUniformBusFrequencies(50.0) ++
  new chipyard.config.AbstractConfig)


// N=4 CPU + V2, host-less. (Absorbs the former Cell-D VtQuadSSV2FPGAConfig, which was textually
// identical — its distinguishing scalarCore=Some(false) selector was a no-op and went away with
// the scalar core.)
class VtQuadCPUV2FPGAConfig extends Config(
  new VtCPU.WithVtCPUNonBlockingAdapter() ++  // CPU tiles => V2 only
  new VtCPU.WithNVtCPUCore(4) ++      // 4 hart: CPU (boot)
  new chipyard.harness.WithSerialTLTiedOff ++
  new testchipip.serdes.WithNoSerialTL ++
  new chipyard.config.WithUniformBusFrequencies(100.0) ++
  new chipyard.config.AbstractConfig)

// N=4 CPU + V2, host-less, VtCPU tile mem port pinned to 128 as a TILE config (WithVtCPUMemPortWidth),
// independent of the SBus. FPGA sibling of VtQuadCPUV2TileWidth128VerilatorConfig. The coupling
// TLWidthWidget adapts the tile's 128 to the board bus (passthrough when the bus is 128). I$ CVA6-
// native-AXI is pinned to 64 in VtCPUTile.scala (coreAxiBeatBytes), upsized by the tile's widget. The
// board flow reads VtCPU.fpga.preprocessed.sv (make fpga) by explicit path; its AXI is 64-bit, matching.
class VtQuadCPUV2TileWidth128FPGAConfig extends Config(
  new VtCPU.WithVtCPUMemPortWidth(128) ++     // TILE owns 128, independent of the SBus
  new VtCPU.WithVtCPUNonBlockingAdapter() ++
  new VtCPU.WithNVtCPUCore(4) ++
  new chipyard.harness.WithSerialTLTiedOff ++
  new testchipip.serdes.WithNoSerialTL ++
  new chipyard.config.WithUniformBusFrequencies(100.0) ++
  new chipyard.config.AbstractConfig)

// N=4, TSI tied off, uniform 100 MHz (default core, V1). Plain host-less FPGA harness.
// (Was VtQuadCVA6CoreZebuConfig — renamed: it has NO external BootROM, so it is FPGA, not Zebu.)
class VtQuadCPUFPGAConfig extends Config(
  new VtCPU.WithNVtCPUCore(4) ++
  new chipyard.harness.WithSerialTLTiedOff ++
  new testchipip.serdes.WithNoSerialTL ++
  new chipyard.config.WithUniformBusFrequencies(100.0) ++        // UART pbus @100 MHz => probe div=868
  new chipyard.config.AbstractConfig)

// N=4, async CDCs + TSI tied off, 200 MHz tile / 100 MHz bus (no external BootROM).
class VtQuadCPUSim2FPGAConfig extends Config(
  new freechips.rocketchip.rocket.WithAsynchronousCDCs(8, 3) ++ // async crossings between Tile and uncore
  new VtCPU.WithNVtCPUCore(4) ++      // four VtCPU (core+adapter) tiles
  new chipyard.harness.WithSerialTLTiedOff ++
  new testchipip.serdes.WithNoSerialTL ++
  new chipyard.config.WithTileFrequency(200.0) ++
  new chipyard.config.WithUniformBusFrequencies(100.0) ++
  new chipyard.config.AbstractConfig)

// ARCHIVE — solved MSIP/CDC bring-up probe (question answered in SMP-LINUX-NOHZ-ROOTCAUSE.md: MSIP-to-
// harts-2/3 needs the serial-TL clock LIVE). A/B variant of Sim2 with a SYNCHRONOUS tile<->uncore crossing
// (tile in the bus clock domain @100 MHz) instead of WithAsynchronousCDCs. The 0-ref siblings (InternalTL /
// TieoffKeepTL / FreqOnly / TieoffOnly) were deleted; recover from git history if ever needed.
class VtQuadCPUSim2SyncFPGAConfig extends Config(
  new freechips.rocketchip.rocket.WithSynchronousCDCs ++         // synchronous tile<->uncore crossing
  new VtCPU.WithNVtCPUCore(4) ++
  new chipyard.harness.WithSerialTLTiedOff ++
  new testchipip.serdes.WithNoSerialTL ++
  new chipyard.config.WithUniformBusFrequencies(100.0) ++        // UART pbus @100 MHz => probe div=868
  new chipyard.config.AbstractConfig)


// ============================================================================================
// ZEBU — host-less + external BootROM: WithSerialTLTiedOff ++ WithNoSerialTL ++ WithNoBootROM ++
// WithTLROMPunchthrough ++ WithTieOffTLROMInHarness ++ WithResetVectorDriven(0x10000). UART @100 MHz.
// ============================================================================================


// N=1 CPU + V2, external BootROM. *** The delivered Zebu harness. ***
class VtSingleCPUV2ZebuConfig extends Config(
  new VtCPU.WithVtCPUNonBlockingAdapter() ++  // CPU tiles => V2 only
  new VtCPU.WithNVtCPUCore(1) ++      // 1 hart: CPU (boot)
  new chipyard.harness.WithSerialTLTiedOff ++
  new testchipip.serdes.WithNoSerialTL ++
      // External BootROM Config (self-contained in the VtCPU generator — no chipyard-core patch)
  new chipyard.config.WithNoBootROM ++                              // no on-chip BootROM
  new chipyard.vtcpu.WithVtExtBootRom(0x10000, 0x10000, 8, 0x10000) ++       // off-chip BootROM: punch-through port + reset vector + VtDigitalTop
  new chipyard.config.WithUniformBusFrequencies(100.0) ++
  new chipyard.config.AbstractConfig)

// N=4 CPU + V2, external BootROM. *** The delivered Zebu harness. ***
class VtQuadCPUV2ZebuConfig extends Config(
  new VtCPU.WithVtCPUNonBlockingAdapter() ++  // CPU tiles => V2 only
  new VtCPU.WithNVtCPUCore(4) ++      // 4 hart: CPU (boot)
  new chipyard.harness.WithSerialTLTiedOff ++
  new testchipip.serdes.WithNoSerialTL ++
      // External BootROM Config (self-contained in the VtCPU generator — no chipyard-core patch)
  new chipyard.config.WithNoBootROM ++                              // no on-chip BootROM
  new chipyard.vtcpu.WithVtExtBootRom(0x10000, 0x10000, 8, 0x10000) ++       // off-chip BootROM: punch-through port + reset vector + VtDigitalTop
  new chipyard.config.WithUniformBusFrequencies(100.0) ++
  new chipyard.config.AbstractConfig)

// N=4, external BootROM + async tile<->uncore CDCs, 200 MHz tile / 100 MHz bus.
// (Was VtQuadCVA6CoreSimConfig — renamed: it HAS the ext-BootROM block, so it is Zebu, not a plain sim.)
class VtQuadCPUAsyncCDCZebuConfig extends Config(
  new freechips.rocketchip.rocket.WithAsynchronousCDCs(8, 3) ++ // async crossings between Tile and uncore
  new VtCPU.WithNVtCPUCore(4) ++      // four VtCPU (core+adapter) tiles
    // Not using serial TL for simulation
  new chipyard.harness.WithSerialTLTiedOff ++
  new testchipip.serdes.WithNoSerialTL ++
    // External BootROM Config (self-contained in the VtCPU generator — no chipyard-core patch)
  new chipyard.config.WithNoBootROM ++                              // no on-chip BootROM
  new chipyard.vtcpu.WithVtExtBootRom(0x10000, 0x10000, 8, 0x10000) ++       // off-chip BootROM: punch-through port + reset vector + VtDigitalTop
    // Set freq
  new chipyard.config.WithTileFrequency(200.0) ++
  new chipyard.config.WithUniformBusFrequencies(100.0) ++
  new chipyard.config.AbstractConfig)

// 1 Core VtCPU + V2 NonBlockingDCache (nMSHRs=8) trên Verilator
class VtSingleCPUV2VerilatorConfig extends Config(
  new VtCPU.WithVtCPUNonBlockingAdapter() ++   // Seam V2: NonBlockingDCache
  new VtCPU.WithNVtCPUCore(1) ++              // 1 CORE duy nhất
  new chipyard.config.AbstractConfig)
