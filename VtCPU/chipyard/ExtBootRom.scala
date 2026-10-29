//******************************************************************************
// VtCPU — self-contained external-BootROM / TL-punch-through support.
//
// Everything the *ZebuConfig cells need to expose an off-chip BootROM lives here, in the VtCPU
// generator (physically generators/VtCPU/chipyard/, compiled by the chipyard project alongside
// VtCPUConfigs.scala), so the Zebu configs build on STOCK chipyard + STOCK rocket-chip with no
// patches:
//   - the two device keys (ExternalResetVecKey, TLPunchKey + the punch-through manager)
//   - the two ChipyardSubsystem traits that add the reset-vector drive + the punched `tl_rom` port
//   - a generator-owned DigitalTop (VtDigitalTop) that mixes those traits, injected via BuildSystem
//   - the config fragments + IO/Harness binders
//   - WithVtExtBootRom, a one-line convenience mixin composing all of the above
//
// Guarded on the keys: with TLPunchKey/ExternalResetVecKey unset (every non-Zebu config) the whole
// thing is inert, so VtDigitalTop is a safe drop-in.
//
// This file is `package chipyard` (not `VtCPU`) because it depends on chipyard types (DigitalTop,
// the binders, ChipyardSubsystem). The `vtcpu` sbt project cannot depend on chipyard (chipyard
// depends on vtcpu); the chipyard project compiles this generators/VtCPU/chipyard dir, so full
// chipyard + rocket-chip + generator classpath is available here.
//******************************************************************************

package chipyard.vtcpu

import chisel3._
import chisel3.util._
import chisel3.reflect.DataMirror

import org.chipsalliance.cde.config.{Parameters, Field, Config}
import org.chipsalliance.diplomacy.nodes.{HeterogeneousBag}

import freechips.rocketchip.subsystem._
import freechips.rocketchip.tilelink._
import freechips.rocketchip.devices.tilelink._
import freechips.rocketchip.diplomacy._  // re-exports LazyModule/InModuleBody/BundleBridge*/AddressSet/RegionType/TransferSizes/Resource/SimpleDevice
import freechips.rocketchip.util._

import chipyard.{DigitalTop, ChipyardSubsystem, BuildSystem}
import chipyard.iobinders.{OverrideIOBinder, TLMemPort}
import chipyard.harness.{HarnessBinder, HasHarnessInstantiators}

// ---------------------------------------------------------------------------------------------------
// device keys, repackaged (were freechips.rocketchip.devices.tilelink // datbt11)
// ---------------------------------------------------------------------------------------------------

case object ExternalResetVecKey extends Field[Option[BigInt]](None)

object ExternalResetVec {
  def attach(addr: BigInt, subsystem: BaseSubsystem with HasHierarchicalElements with HasTileInputConstants)
            (implicit p: Parameters): Unit = {
    val ResetVecSrc = BundleBridgeSource[UInt]()
    // Drive the subsystem reset vector to the `hang` address of the off-chip Boot ROM.
    subsystem.tileResetVectorNexusNode := ResetVecSrc
    InModuleBody {
      val reset_vector_source = ResetVecSrc.bundle
      require(reset_vector_source.getWidth >= addr.bitLength,
        s"Reset vector (${addr}) too large for physical address space (${reset_vector_source.getWidth})")
      ResetVecSrc.bundle := addr.U
    }
  }
}

case class TLPunchParams(base: BigInt, size: Int, beatBytes: Int)
case object TLPunchKey extends Field[Option[TLPunchParams]](None)

// ---------------------------------------------------------------------------------------------------
// Subsystem traits (were mixed into chipyard.ChipyardSystem // datbt11) — now mixed into VtDigitalTop
// ---------------------------------------------------------------------------------------------------

trait CanHaveExternalResetVector { this: ChipyardSubsystem =>
  implicit val p: Parameters
  p(ExternalResetVecKey).foreach { addr =>
    ExternalResetVec.attach(addr, this)
  }
}

// Punch-through is guarded on TLPunchKey. When the key is None (every non-ext-BootROM config) the
// whole body is skipped: no CBUS manager at the ROM base, no punched port, no conflict with the
// on-chip BootROM. Only a *ZebuConfig sets the key (via WithTLPunchThrough) to activate it.
trait CanHaveTLPunchThrough { this: BaseSubsystem =>
  val tl_rom_io = p(TLPunchKey).map { prm =>
    val cbus = tlBusWrapperLocationMap.lift(CBUS).getOrElse(locateTLBusWrapper(SBUS)) // select CBUS
    val beat = if (prm.beatBytes > 0) prm.beatBytes else cbus.beatBytes
    val resources: Seq[Resource] = new SimpleDevice("extrom", Seq("vendor,extrom0")).reg("mem")
    val bootROMDomainWrapper = cbus.generateSynchronousDomain("TLROM").suggestName(s"tlrom_domain")
    val tlManagerParams: TLSlaveParameters =
      TLSlaveParameters.v1(
        address            = List(AddressSet(prm.base, prm.size - 1)),
        resources          = resources,
        regionType         = RegionType.UNCACHED,
        executable         = true,
        supportsGet        = TransferSizes(1, beat),
        supportsPutFull    = TransferSizes.none,
        supportsPutPartial = TransferSizes.none,
        fifoId             = Some(0)
      )
    val tlManagerPortParams: TLSlavePortParameters =
      TLSlavePortParameters.v1(
        managers  = Seq(tlManagerParams),
        beatBytes = beat
      )

    val tl_rom = bootROMDomainWrapper { LazyModule(new TLToBundleBridge(tlManagerPortParams)) }
    tl_rom.node := cbus.coupleTo("ext_bootrom") { TLFragmenter(cbus) := _ }
    val romSink = BundleBridgeSink[TLBundle]()
    romSink := tl_rom.node
    InModuleBody { romSink.makeIOs().suggestName("tl_rom") }
  }
}

// ---------------------------------------------------------------------------------------------------
// Generator-owned DigitalTop — injected via the BuildSystem key so chipyard-core stays stock.
// ---------------------------------------------------------------------------------------------------

class VtDigitalTop(implicit p: Parameters) extends DigitalTop
  with CanHaveExternalResetVector // drive reset vector when there is no on-chip BootROM
  with CanHaveTLPunchThrough      // expose the TL interface for the off-chip BootROM

// ---------------------------------------------------------------------------------------------------
// Config fragments (were chipyard.config // datbt11)
// ---------------------------------------------------------------------------------------------------

class WithResetVectorDriven(addr: BigInt) extends Config((site, here, up) => {
  case ExternalResetVecKey => Some(addr)
})

class WithTLPunchThrough(base: BigInt, size: Int, beatBytes: Int) extends Config((site, here, up) => {
  case TLPunchKey => Some(TLPunchParams(base, size, beatBytes))
})

// ---------------------------------------------------------------------------------------------------
// IO / Harness binders (were chipyard.iobinders / chipyard.harness // datbt11)
// ---------------------------------------------------------------------------------------------------

class WithTLROMPunchthrough extends OverrideIOBinder({
  // tl_rom_io is Option (present only when TLPunchKey is set); no-op if the system has no punch-through.
  (system: CanHaveTLPunchThrough) => system.tl_rom_io.map { tl_rom_io =>
    val io_tl_mem_pins_temp =
      IO(DataMirror.internal.chiselTypeClone[HeterogeneousBag[TLBundle]](tl_rom_io)).suggestName("tl_rom")
    io_tl_mem_pins_temp <> tl_rom_io
    (Seq(TLMemPort(() => io_tl_mem_pins_temp)), Nil)
  }.getOrElse((Nil, Nil))
})

class WithTieOffTLROMInHarness extends HarnessBinder({
  case (th: HasHarnessInstantiators, port: TLMemPort, chipId: Int) =>
    val hb = port.io // the exported HeterogeneousBag
    // Safe tie-off: compiles clean, avoids "not fully initialized".
    hb.foreach { tl =>
      tl.a.ready := true.B
      tl.d.valid := false.B
      tl.d.bits  := 0.U.asTypeOf(tl.d.bits)
    }
})

// ---------------------------------------------------------------------------------------------------
// One-line convenience: activate the off-chip BootROM path (port + reset vector + binders + top).
// ---------------------------------------------------------------------------------------------------

class WithVtExtBootRom(base: BigInt = 0x10000, size: Int = 0x10000, beatBytes: Int = 8, resetVec: BigInt = 0x10000)
    extends Config(
      new WithTLPunchThrough(base, size, beatBytes) ++
      new WithTLROMPunchthrough ++
      new WithTieOffTLROMInHarness ++
      new WithResetVectorDriven(resetVec) ++
      new Config((site, here, up) => {
        case BuildSystem => (p: Parameters) => new VtDigitalTop()(p)
      })
    )
