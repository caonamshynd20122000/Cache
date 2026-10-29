//******************************************************************************
// VTCVA6 (route δ) — tile config mixins. D2.0 prep (mirror of cva6 WithNCVA6Cores).
//******************************************************************************

package VtCPU

import chisel3._
import chisel3.util.{log2Up}

import org.chipsalliance.cde.config.{Parameters, Config, Field}
import freechips.rocketchip.subsystem._
import freechips.rocketchip.devices.tilelink.{BootROMParams}
import freechips.rocketchip.prci.{SynchronousCrossing, AsynchronousCrossing, RationalCrossing}
import freechips.rocketchip.rocket._
import freechips.rocketchip.tile._
import freechips.rocketchip.tilelink.{TLWidthWidget, TLBuffer, TLCacheCork, TLTempNode, TLNode}

/**
 * CORE-CREATING mixin — adds n SS/superscalar VtCPU tiles (the BlackBox binds the VtCPU_top_flat blob).
 *
 * Because it ADDS tiles rather than flipping existing ones, it composes: tileIds come from
 * up(NumTiles), so stacked mixins get unique, contiguous harts (rightmost mixin = lowest harts,
 * e.g. the boot hart). Mirrors WithNCVA6Cores; must sit LEFT of any tile-MAPPING mixin
 * (adapter/Ara) so their up(TilesLocated) sees these tiles.
 *
 * The SEAM axis (V1 blocking / V2 nonblocking) is the orthogonal WithVtCPU*Adapter mixin below.
 *
 * The scalar (DSP) core axis was removed along with its blob: the cva6 submodule carries the
 * superscalar sources only, so a scalar tile has no RTL to bind. Restoring it means restoring
 * both the source tree and the VtDSP blob.
 *
 * @param n number of tiles to create
 */
class WithNVtCPUCore(n: Int = 1) extends Config((site, here, up) => {
  case TilesLocated(InSubsystem) => {
    val prev = up(TilesLocated(InSubsystem), site)
    val idOffset = up(NumTiles)
    (0 until n).map { i =>
      VtCPUTileAttachParams(
        tileParams = VtCPUTileParams(tileId = i + idOffset, core = VtCPUCoreParams()),
        crossingParams = RocketCrossingParams()
      )
    } ++ prev
  }
  // NO SystemBusKey pin. The old `copy(beatBytes = 8)` force-pinned the whole SBus to 64 to match the
  // 64-bit blob and dodge truncation. That is OBSOLETE: VtCPUTile now declares the blackbox AXI at
  // coreAxiBeatBytes=8 (64) decoupled from the SBus, and the tile's TLWidthWidget upsizes 64 -> SBus.
  // So the tile can safely FOLLOW whatever bus it attaches to. Dropping the pin lets VtCPU inherit a
  // 128-bit integration bus (case 2: a platform whose bus we do not configure) with zero extra config;
  // for this repo's sim, tile width is set by WithVtCPUMemPortWidth (tile-owned) / the base config.
  case NumTiles => up(NumTiles) + n
})

/**
 * Master-port params that make the VtCPU tile mem port a FIXED beatBytes owned BY THE TILE, not
 * inherited from the SBus. Injects a TLWidthWidget into the tile<->bus coupling
 * (HasTiles.connectMasterPorts: `bus :=* master.injectNode :=* crossMasterPort`): the widget's INNER
 * (tile side) edge is pinned to `beatBytes`, so the tile module master port elaborates at `beatBytes`
 * regardless of the bus; the widget's OUTER adapts to the actual bus. When the bus already matches
 * (e.g. a 128-bit integration bus), the widget is a pure passthrough -- WidthWidget.scala:152-155
 * (`out.bits := in.bits`) -- zero logic, zero latency. Mirrors the default injectNode (buffers + cork).
 */
case class VtCPUWideMasterPortParams(
  beatBytes: Int,
  buffers: Int = 0,
  cork: Option[Boolean] = None,
  where: TLBusWrapperLocation = SBUS
) extends HierarchicalElementPortParamsLike {
  def injectNode(context: Attachable)(implicit p: Parameters): TLNode = {
    (TLWidthWidget(beatBytes)
      :=* TLBuffer.chainNode(buffers)
      :=* cork.map { u => TLCacheCork(unsafe = u) }.getOrElse { TLTempNode() })
  }
}

/**
 * Pin the VtCPU tile mem-port interface to `widthBits` as a TILE config, INDEPENDENT of the SBus.
 * Sets each VtCPU tile's crossing master port to VtCPUWideMasterPortParams(widthBits/8): the tile
 * module master port elaborates at widthBits, and the coupling TLWidthWidget adapts to whatever bus
 * the tile is dropped onto (passthrough when the bus already matches). Use for case 2 -- a platform
 * whose bus you do not configure but whose width you know: apply this on the tile, no SBus config.
 * Contrast widening the shared SBus (chipyard WithSystemBusWidth), where the tile inherits the bus.
 */
class WithVtCPUMemPortWidth(widthBits: Int = 128) extends Config((site, here, up) => {
  case TilesLocated(InSubsystem) => up(TilesLocated(InSubsystem), site) map {
    case tp: VtCPUTileAttachParams =>
      tp.copy(crossingParams = tp.crossingParams.copy(
        master = VtCPUWideMasterPortParams(beatBytes = widthBits / 8)))
    case other => other
  }
})

// WithAraCVA6VectorUnit (the pulp Ara RVV vector mixin) MOVED to the VtDSP generator — vector belongs
// to the DSP, not the scalar-superscalar CPU. See generators/VtDSP: VtDSP.WithAraCVA6VectorUnit.

/**
 * V2 nonblocking SEAM mixin — sets VtCPUAdapterV2 + Rocket NonBlockingDCache (nMSHRs=8) on the
 * SELECTED VtCPU tiles. v1 (blocking, frozen) stays the default; this is the opt-in v2 path
 * (ratified V2-D1-G 2026-07-01: AD-V1(ii)/AD-V2(a')/AD-V3 + P-9'/P-10'/P-13').
 *
 * The cores selector targets a SUBSET, so a system can run one seam on some harts and the other
 * seam elsewhere:
 *   @param cores restrict to these tileIds — None = any hart
 * Default (None) = ALL VtCPU tiles. Must sit LEFT of the core-creating mixins so up(TilesLocated)
 * sees the tiles. (The scalarCore selector went with the DSP core.)
 */
class WithVtCPUNonBlockingAdapter(cores: Option[Seq[Int]] = None) extends Config((site, here, up) => {
  case TilesLocated(InSubsystem) => up(TilesLocated(InSubsystem), site) map {
    case tp: VtCPUTileAttachParams
      if cores.forall(_.contains(tp.tileParams.tileId)) =>
      tp.copy(tileParams = tp.tileParams.copy(core = tp.tileParams.core.copy(nonBlockingAdapter = true)))
    case other => other
  }
})

/**
 * V1 blocking SEAM mixin — symmetric partner to WithVtCPUNonBlockingAdapter: pins the FROZEN V1
 * blocking seam (VtCPUAdapter + Rocket blocking DCache, nMSHRs=0) on the SELECTED tiles. This is
 * already the default (nonBlockingAdapter=false), so with no selectors it's a clarity no-op that makes
 * blocking-seam configs self-documenting. The same cores selector lets it force V1 on a subset.
 *   @param cores restrict to these tileIds — None = any hart
 * Must sit LEFT of the core-creating mixins so up(TilesLocated) sees the tiles.
 */
class WithVtCPUBlockingAdapter(cores: Option[Seq[Int]] = None) extends Config((site, here, up) => {
  case TilesLocated(InSubsystem) => up(TilesLocated(InSubsystem), site) map {
    case tp: VtCPUTileAttachParams
      if cores.forall(_.contains(tp.tileParams.tileId)) =>
      tp.copy(tileParams = tp.tileParams.copy(core = tp.tileParams.core.copy(nonBlockingAdapter = false)))
    case other => other
  }
})

// The scalar-core mixins (WithPulpV2ScalarCore, then WithNVtDSPCore) are gone: the cva6 submodule
// carries the superscalar sources only, so there is no scalar RTL to bind. WithNVtCPUCore is the
// one core-creating mixin.
