//******************************************************************************
// VTCVA6 (route δ) — tile SKELETON. D2.0 prep, asserts NO adapter behavior.
//
// The diplomatic plumbing mirrors generators/cva6 CVA6Tile verbatim (AD-0:
// reuse the closest proven pattern). The route-δ-specific surface — the CVA6
// D$-tap <-> Rocket HellaCache bridge (the VtCPUAdapter) — is the GATED D2.1
// work: here the D$-tap ports are tied off ("adapter slot empty"), and the
// tile's memory path borrows CVA6's native AXI master purely as elaboration
// scaffolding. Replacing that path with the Rocket DCache + adapter is D2.1.
//******************************************************************************

package VtCPU

import VtCPUadapter._

import chisel3._
import chisel3.util._
import chisel3.experimental.{IntParam, StringParam}

import scala.collection.mutable.{ListBuffer}

import org.chipsalliance.cde.config._
import freechips.rocketchip.subsystem._
import freechips.rocketchip.devices.tilelink._
import freechips.rocketchip.diplomacy._
import freechips.rocketchip.prci._
import freechips.rocketchip.rocket._
import freechips.rocketchip.subsystem.{RocketCrossingParams}
import freechips.rocketchip.tilelink._
import freechips.rocketchip.interrupts._
import freechips.rocketchip.util._
import freechips.rocketchip.tile._
import freechips.rocketchip.amba.axi4._

case class VtCPUCoreParams(
  xLen: Int = 64,
  bootFreqHz: BigInt = BigInt(1700000000),
  rasEntries: Int = 4,
  btbEntries: Int = 16,
  bhtEntries: Int = 16,
  pmpEntries: Int = 4,
  enableToFromHostCaching: Boolean = false,
  nonBlockingAdapter: Boolean = false,   // V2-D2.1: true => VtCPUAdapterV2 + Rocket NonBlockingDCache (nMSHRs=8, EXP-D8F2)
) extends CoreParams {
  /* DO NOT CHANGE BELOW THIS (copied from CVA6CoreParams) */
  val useVM: Boolean = true
  val useHypervisor: Boolean = false
  val useUser: Boolean = true
  val useSupervisor: Boolean = false
  val useDebug: Boolean = true
  val useAtomics: Boolean = true
  val useAtomicsOnlyForIO: Boolean = false
  val useCompressed: Boolean = true
  override val useVector: Boolean = false
  val useSCIE: Boolean = false
  val useRVE: Boolean = false
  val mulDiv: Option[MulDivParams] = Some(MulDivParams())
  val fpu: Option[FPUParams] = Some(FPUParams())
  val nLocalInterrupts: Int = 0
  val useNMI: Boolean = false
  val nPMPs: Int = 0
  val pmpGranularity: Int = 4
  val nBreakpoints: Int = 0
  val useBPWatch: Boolean = false
  val mcontextWidth: Int = 0
  val scontextWidth: Int = 0
  val nPerfCounters: Int = 29
  val haveBasicCounters: Boolean = true
  val haveFSDirty: Boolean = false
  val misaWritable: Boolean = false
  val haveCFlush: Boolean = false
  val nL2TLBEntries: Int = 512
  val nL2TLBWays: Int = 1
  val mtvecInit: Option[BigInt] = Some(BigInt(0))
  val mtvecWritable: Boolean = true
  val instBits: Int = if (useCompressed) 16 else 32
  val lrscCycles: Int = 80    // native-Rocket sizing (RocketCore.scala:72). The earlier 80->512 bump is
                              // REVERTED: its CDC/DDR rationale is not in the LR->SC path, and the real
                              // FPGA boot trace shows SC succeeding 73x across 8 sites AT 80 while the
                              // hang is 100% deterministic at one site — structural, not a window race.
                              // Boot hang is fixed in cva6_icache (fill-on-kill), not here.
                              // See d3-logs/LRSC-WINDOW-SIZING-AUDIT.md (supersedes FPGA-BOOT-HANG-LRSC-ANALYSIS.md).
                              // OPEN: §6 sizes the worst-case ISA 16-insn LR/SC sequence at ~128; 80 is
                              // mildly undersized for that pathological case (spec-conformance, not boot).
  val decodeWidth: Int = 1
  val fetchWidth: Int = 1
  val retireWidth: Int = 2
  val nPTECacheEntries: Int = 8
  val traceHasWdata: Boolean = false
  val useConditionalZero: Boolean = false
  val useZba: Boolean = false
  val useZbb: Boolean = false
  val useZbs: Boolean = false
  val pgLevels = if (xLen == 64) 3 else 2
}

case class VtCPUTileAttachParams(
  tileParams: VtCPUTileParams,
  crossingParams: RocketCrossingParams
) extends CanAttachTile {
  type TileType = VtCPUTile
  val lookup = PriorityMuxHartIdFromSeq(Seq(tileParams))
}

case class VtCPUTileParams(
  name: Option[String] = Some("VtCPU_tile"),
  tileId: Int = 0,
  trace: Boolean = false,
  val core: VtCPUCoreParams = VtCPUCoreParams()
  // Ara RVV vector unit MOVED to the VtDSP generator (vector belongs to the DSP, not the scalar CPU).
) extends InstantiableTileParams[VtCPUTile]
{
  val beuAddr: Option[BigInt] = None
  val blockerCtrlAddr: Option[BigInt] = None
  val btb: Option[BTBParams] = Some(BTBParams())
  val boundaryBuffers: Boolean = false
  // C-2 / VTCVA6-D3-BUILD.md Step 4: nMSHRs=0 selects the BLOCKING Rocket DCache (HellaCache.scala:265).
  // The adapter shims + ALL formal proof-models (A1a-A6) target the blocking DCache protocol
  // (s2_nack->replay LD path, store_pending-fall store completion, single-outstanding, uncached
  // data routed into resp.bits.data_raw via the data-SRAM staging path DCache.scala:375,969,975).
  // The default DCacheParams() has nMSHRs=1 -> NonBlockingDCache (wrong protocol) = the D3 boot hang.
  // V2-D2.1: nMSHRs=0 => BLOCKING DCache (v1, frozen default); nMSHRs>0 => NonBlockingDCache (v2, C-1).
  // vt_perf H1: L1 16KB/4-way -> 32KB/8-way = native CVA6 D$ geometry (DcacheByteSize=32768,
  // SetAssoc=8). nSets PINNED at 64: DCache.scala:1196 requires set size (nSets*64B) <= 4KiB page
  // (VIPT) — 64*64B = one page, at the ceiling; growth is via WAYS only. Shared tile => applies to
  // both seams; only the V2 config is rebuilt/gated this campaign.
  // DEPTH-8 IS THE SHIP VALUE (EXP-D8F2, 2026-07-06): nMSHRs 4->8, paired with core
  // NrLoadBufEntries=8 / DcacheIdWidth=3 and adapter DCACHE_TID_W=3. Gated GREEN — litmus RVWMO
  // 750/750, 30 former failures fixed, formal FIX-D8Q (response-queue sizing). This SUPERSEDES the
  // earlier "depth stays 2 / RVWMO ceiling=2" finding (D3.4c), which the FIX-D8Q resize retired.
  val dcache: Option[DCacheParams] = Some(DCacheParams(nSets = 64, nWays = 8, nMSHRs = if (core.nonBlockingAdapter) 8 else 0))
  val icache: Option[ICacheParams] = Some(ICacheParams())
  val clockSinkParams: ClockSinkParameters = ClockSinkParameters()
  def instantiate(crossing: HierarchicalElementCrossingParamsLike, lookup: LookupByHartIdImpl)(implicit p: Parameters): VtCPUTile = {
    new VtCPUTile(this, crossing, lookup)
  }
  val baseName = name.getOrElse("VtCPU_tile")
  val uniqueName = s"${baseName}_$tileId"
}

class VtCPUTile private(
  val VtCPUParams: VtCPUTileParams,
  crossing: ClockCrossingType,
  lookup: LookupByHartIdImpl,
  q: Parameters)
  extends BaseTile(VtCPUParams, crossing, lookup, q)
  with SinksExternalInterrupts
  with SourcesExternalNotifications
{
  def this(params: VtCPUTileParams, crossing: HierarchicalElementCrossingParamsLike, lookup: LookupByHartIdImpl)(implicit p: Parameters) =
    this(params, crossing.crossingType, lookup, p)

  val intOutwardNode = None
  val slaveNode = TLIdentityNode()
  val masterNode = visibilityNode

  tlOtherMastersNode := tlMasterXbar.node
  masterNode :=* tlOtherMastersNode
  DisableMonitors { implicit p => tlSlaveXbar.node :*= slaveNode }

  // D2.1 Step 4: Rocket DCache for the VTCVA6 D$-tap (manual — the VtCPUAdapter has the internal
  // HellaCacheArbiter, so we skip HasHellaCacheModule's Rocket-style dcacheArb wiring).
  val dcache: HellaCache = LazyModule(p(BuildHellaCache)(this)(p))
  tlMasterXbar.node := TLWidthWidget(tileParams.dcache.get.rowBits/8) := dcache.node
  dcache.hartIdSinkNodeOpt.map { _ := hartIdNexusNode }
  dcache.mmioAddressPrefixSinkNodeOpt.map { _ := mmioAddressPrefixNexusNode }
  InModuleBody {
    dcache.module.io.tlb_port := DontCare
    dcache.module.io.ptw := DontCare       // VTCVA6 uses CVA6 translation (phys=1); no Rocket PTW refill
  }

  val cpuDevice: SimpleDevice = new SimpleDevice("cpu", Seq("openhwgroup,cva6", "riscv")) {
    override def parent = Some(ResourceAnchors.cpus)
    override def describe(resources: ResourceBindings): Description = {
      val Description(name, mapping) = super.describe(resources)
      Description(name, mapping ++
                        cpuProperties ++
                        nextLevelCacheProperty ++
                        tileProperties)
    }
  }

  ResourceBinding {
    Resource(cpuDevice, "reg").bind(ResourceAddress(tileId))
  }

  override def makeMasterBoundaryBuffers(crossing: ClockCrossingType)(implicit p: Parameters) = crossing match {
    case _: RationalCrossing =>
      if (!VtCPUParams.boundaryBuffers) TLBuffer(BufferParams.none)
      else TLBuffer(BufferParams.none, BufferParams.flow, BufferParams.none, BufferParams.flow, BufferParams(1))
    case _ => TLBuffer(BufferParams.none)
  }

  override def makeSlaveBoundaryBuffers(crossing: ClockCrossingType)(implicit p: Parameters) = crossing match {
    case _: RationalCrossing =>
      if (!VtCPUParams.boundaryBuffers) TLBuffer(BufferParams.none)
      else TLBuffer(BufferParams.flow, BufferParams.none, BufferParams.none, BufferParams.none, BufferParams.none)
    case _ => TLBuffer(BufferParams.none)
  }

  override lazy val module = new VtCPUTileModuleImp(this)

  // Memory interface SCAFFOLD: borrows CVA6's native AXI master path so the tile is a legal
  // TL master and elaborates. D2.1 replaces this with the Rocket HellaCache + VtCPUAdapter.
  // Per-tile name: NoC Constellation matches nodes by substring and needs each mapping key to hit
  // exactly one client edge -- 4 tiles sharing one name make the map ambiguous (elaboration fails).
  // Convention: CVA6PulpV2Tile uses "...-axi4-${tileId}", VtDSPTile "...-mem-port-${tileId}".
  val portName = s"VtCPU-mem-port-axi4-${tileId}"
  val idBits = 4
  val beatBytes = masterPortBeatBytes   // TL/sbus-side width (may be 128); the TLWidthWidget adapts to it
  // The blob's CVA6 native AXI master is HARD-WIRED to CVA6ConfigAxiDataWidth = 64
  // (VtCPU.preprocessed.sv). Pin the AXI/blackbox side to 64 regardless of sbus width, or the blackbox
  // is declared at beatBytes*8 (128) against a 64-bit blob -> silent [127:64] truncation. The
  // TLWidthWidget below then upsizes this honest 64 up to the sbus width (64->128 when sbus is 128).
  val coreAxiBeatBytes = 8              // 64-bit; matches the blob. Do NOT tie to masterPortBeatBytes.
  val sourceBits = 1

  val memAXI4Node = AXI4MasterNode(
    Seq(AXI4MasterPortParameters(
      masters = Seq(AXI4MasterParameters(
        name = portName,
        id = IdRange(0, 1 << idBits))))))

  val memoryTap = TLIdentityNode()
  (tlMasterXbar.node
    := memoryTap
    := TLBuffer()
    := TLFIFOFixer(TLFIFOFixer.all)
    := TLWidthWidget(coreAxiBeatBytes)   // inner = 64 (AXI4ToTL side); outer adapts to sbus (upsize 64->128)
    := AXI4ToTL()
    := AXI4UserYanker(Some(2))
    := AXI4Fragmenter()
    := memAXI4Node)

  // (Ara RVV accelerator moved to VtDSP: see generators/VtDSP AraVtDSPUnit + WithAraCVA6VectorUnit.)

  def connectVtCPUInterrupts(debug: Bool, msip: Bool, mtip: Bool, m_s_eip: UInt) {
    val (interrupts, _) = intSinkNode.in(0)
    debug := interrupts(0)
    msip := interrupts(1)
    mtip := interrupts(2)
    m_s_eip := Cat(interrupts(4), interrupts(3))
  }
}

class VtCPUTileModuleImp(outer: VtCPUTile) extends BaseTileModuleImp(outer) {
  // Add 2: see CVA6 — historical clock+reset per traced instruction.
  val traceInstSz = (new freechips.rocketchip.rocket.TracedInstruction).getWidth + 2

  val core = Module(new VtCPUBlackBox(
    axiAddrWidth = 64,                  // CONSTANT: TL addr width can differ
    axiDataWidth = outer.coreAxiBeatBytes * 8,   // 64, matches the 64-bit blob (was beatBytes*8 -> truncated at 128)
    axiUserWidth = 64,                  // CVA6 AXI_USER_WIDTH = CVA6ConfigDataUserWidth = XLEN(64)
    axiIdWidth   = outer.idBits,
    traceportSz  = (outer.VtCPUParams.core.retireWidth * traceInstSz),
    useAra       = false                // Ara/RVV moved to VtDSP; the scalar CPU never binds the vector unit
  ))

  core.io.clk_i       := clock
  core.io.rst_ni      := ~reset.asBool
  core.io.boot_addr_i := outer.resetVectorSinkNode.bundle
  core.io.hart_id_i   := outer.hartIdSinkNode.bundle

  outer.connectVtCPUInterrupts(core.io.debug_req_i, core.io.ipi_i, core.io.time_irq_i, core.io.irq_i)

  // ===== D$-tap: VtCPUAdapter <-> Rocket DCache (D2.1 Step 4) ====================================
  // The proven VtCPUAdapter (A1a-A6 SV proof-models) bridges the CVA6 D$-tap to the Rocket DCache
  // (the adapter has the internal HellaCacheArbiter, A-6). Flat CVA6 ports <-> structured bundle.
  // V2-D2.1: select the blocking (v1, frozen) or non-blocking (v2) adapter by config. Both expose the same
  // io.cva6 (Cva6DcacheTapIO) + io.mem (HellaCacheIO), so tap/adapterMem are well-typed across the branch.
  val (tap, adapterMem) =
    if (outer.VtCPUParams.core.nonBlockingAdapter) { val a = Module(new VtCPUAdapterV2); (a.io.cva6, a.io.mem) }
    else                                                 { val a = Module(new VtCPUAdapter);   (a.io.cva6, a.io.mem) }

  // --- REQ (core -> adapter): pack flat per-port outputs into the structured bundle ---
  tap.req(0).address_index := core.io.dc_req_address_index_p0_o
  tap.req(0).address_tag   := core.io.dc_req_address_tag_p0_o
  tap.req(0).data_wdata    := core.io.dc_req_data_wdata_p0_o
  tap.req(0).data_wuser    := core.io.dc_req_data_wuser_p0_o
  tap.req(0).data_req      := core.io.dc_req_data_req_p0_o
  tap.req(0).data_we       := core.io.dc_req_data_we_p0_o
  tap.req(0).data_be       := core.io.dc_req_data_be_p0_o
  tap.req(0).data_size     := core.io.dc_req_data_size_p0_o
  tap.req(0).data_id       := core.io.dc_req_data_id_p0_o
  tap.req(0).kill_req      := core.io.dc_req_kill_req_p0_o
  tap.req(0).tag_valid     := core.io.dc_req_tag_valid_p0_o
  tap.req(1).address_index := core.io.dc_req_address_index_p1_o
  tap.req(1).address_tag   := core.io.dc_req_address_tag_p1_o
  tap.req(1).data_wdata    := core.io.dc_req_data_wdata_p1_o
  tap.req(1).data_wuser    := core.io.dc_req_data_wuser_p1_o
  tap.req(1).data_req      := core.io.dc_req_data_req_p1_o
  tap.req(1).data_we       := core.io.dc_req_data_we_p1_o
  tap.req(1).data_be       := core.io.dc_req_data_be_p1_o
  tap.req(1).data_size     := core.io.dc_req_data_size_p1_o
  tap.req(1).data_id       := core.io.dc_req_data_id_p1_o
  tap.req(1).kill_req      := core.io.dc_req_kill_req_p1_o
  tap.req(1).tag_valid     := core.io.dc_req_tag_valid_p1_o
  tap.req(2).address_index := core.io.dc_req_address_index_p2_o
  tap.req(2).address_tag   := core.io.dc_req_address_tag_p2_o
  tap.req(2).data_wdata    := core.io.dc_req_data_wdata_p2_o
  tap.req(2).data_wuser    := core.io.dc_req_data_wuser_p2_o
  tap.req(2).data_req      := core.io.dc_req_data_req_p2_o
  tap.req(2).data_we       := core.io.dc_req_data_we_p2_o
  tap.req(2).data_be       := core.io.dc_req_data_be_p2_o
  tap.req(2).data_size     := core.io.dc_req_data_size_p2_o
  tap.req(2).data_id       := core.io.dc_req_data_id_p2_o
  tap.req(2).kill_req      := core.io.dc_req_kill_req_p2_o
  tap.req(2).tag_valid     := core.io.dc_req_tag_valid_p2_o

  // --- RESP (adapter -> core) ---
  core.io.dc_resp_data_gnt_p0_i    := tap.resp(0).data_gnt
  core.io.dc_resp_data_rvalid_p0_i := tap.resp(0).data_rvalid
  core.io.dc_resp_data_rid_p0_i    := tap.resp(0).data_rid
  core.io.dc_resp_data_rdata_p0_i  := tap.resp(0).data_rdata
  core.io.dc_resp_data_ruser_p0_i  := tap.resp(0).data_ruser
  core.io.dc_resp_data_gnt_p1_i    := tap.resp(1).data_gnt
  core.io.dc_resp_data_rvalid_p1_i := tap.resp(1).data_rvalid
  core.io.dc_resp_data_rid_p1_i    := tap.resp(1).data_rid
  core.io.dc_resp_data_rdata_p1_i  := tap.resp(1).data_rdata
  core.io.dc_resp_data_ruser_p1_i  := tap.resp(1).data_ruser
  core.io.dc_resp_data_gnt_p2_i    := tap.resp(2).data_gnt
  core.io.dc_resp_data_rvalid_p2_i := tap.resp(2).data_rvalid
  core.io.dc_resp_data_rid_p2_i    := tap.resp(2).data_rid
  core.io.dc_resp_data_rdata_p2_i  := tap.resp(2).data_rdata
  core.io.dc_resp_data_ruser_p2_i  := tap.resp(2).data_ruser

  // --- AMO + flush + status (amo/flush FSMs are TODO A2/A3 in Chisel; wired structurally) ---
  tap.amo_req.req       := core.io.dc_amo_req_req_o
  tap.amo_req.amo_op    := core.io.dc_amo_req_amo_op_o
  tap.amo_req.size      := core.io.dc_amo_req_size_o
  tap.amo_req.operand_a := core.io.dc_amo_req_operand_a_o
  tap.amo_req.operand_b := core.io.dc_amo_req_operand_b_o
  core.io.dc_amo_resp_ack_i    := tap.amo_resp.ack
  core.io.dc_amo_resp_result_i := tap.amo_resp.result
  tap.flush  := core.io.dc_tap_flush_o
  tap.enable := core.io.dc_tap_enable_o
  core.io.dc_tap_flush_ack_i     := tap.flush_ack
  core.io.dc_tap_wbuffer_empty_i := tap.wbuffer_empty
  core.io.dc_tap_ongoing_write_i := tap.ongoing_write
  core.io.dc_tap_busy_i          := tap.busy
  core.io.dc_tap_miss_i          := tap.miss

  // --- connect the adapter's HellaCache face to the Rocket DCache ---
  outer.dcache.module.io.cpu <> adapterMem
  // Surface the DCache error face (tile-level, not the cpu HellaCacheIO) so the M-2 monitor (A-7/AD-12)
  // can bind onto it (D3+). Route-δ has no CVA6-side error sink, so io.errors is otherwise DCE'd.
  dontTouch(outer.dcache.module.io.errors)

  // trace (disabled path mirrors CVA6)
  if (outer.VtCPUParams.trace) {
    for (w <- 0 until outer.VtCPUParams.core.retireWidth) {
      outer.traceSourceNode.bundle.insns(w).valid     := core.io.trace_o(traceInstSz*w + 2)
      outer.traceSourceNode.bundle.insns(w).iaddr     := core.io.trace_o(traceInstSz*w + 42, traceInstSz*w + 3)
      outer.traceSourceNode.bundle.insns(w).insn      := core.io.trace_o(traceInstSz*w + 74, traceInstSz*w + 43)
      outer.traceSourceNode.bundle.insns(w).priv      := core.io.trace_o(traceInstSz*w + 77, traceInstSz*w + 75)
      outer.traceSourceNode.bundle.insns(w).exception := core.io.trace_o(traceInstSz*w + 78)
      outer.traceSourceNode.bundle.insns(w).interrupt := core.io.trace_o(traceInstSz*w + 79)
      outer.traceSourceNode.bundle.insns(w).cause     := core.io.trace_o(traceInstSz*w + 87, traceInstSz*w + 80)
      outer.traceSourceNode.bundle.insns(w).tval      := core.io.trace_o(traceInstSz*w + 127, traceInstSz*w + 88)
    }
  } else {
    outer.traceSourceNode.bundle := DontCare
    outer.traceSourceNode.bundle.insns map (t => t.valid := false.B)
  }

  // CVA6 native AXI master (scaffold memory path; verbatim CVA6 connect)
  outer.memAXI4Node.out foreach { case (out, edgeOut) =>
    core.io.axi_resp_i_aw_ready    := out.aw.ready
    out.aw.valid                   := core.io.axi_req_o_aw_valid
    out.aw.bits.id                 := core.io.axi_req_o_aw_bits_id
    out.aw.bits.addr               := core.io.axi_req_o_aw_bits_addr
    out.aw.bits.len                := core.io.axi_req_o_aw_bits_len
    out.aw.bits.size               := core.io.axi_req_o_aw_bits_size
    out.aw.bits.burst              := core.io.axi_req_o_aw_bits_burst
    out.aw.bits.lock               := core.io.axi_req_o_aw_bits_lock
    out.aw.bits.cache              := core.io.axi_req_o_aw_bits_cache
    out.aw.bits.prot               := core.io.axi_req_o_aw_bits_prot
    out.aw.bits.qos                := core.io.axi_req_o_aw_bits_qos
    assert(core.io.axi_req_o_aw_bits_region === 0.U)
    assert(core.io.axi_req_o_aw_bits_atop === 0.U)
    assert(core.io.axi_req_o_aw_bits_user === 0.U)

    core.io.axi_resp_i_w_ready     := out.w.ready
    out.w.valid                    := core.io.axi_req_o_w_valid
    out.w.bits.data                := core.io.axi_req_o_w_bits_data
    out.w.bits.strb                := core.io.axi_req_o_w_bits_strb
    out.w.bits.last                := core.io.axi_req_o_w_bits_last
    assert(core.io.axi_req_o_w_bits_user === 0.U)

    out.b.ready                    := core.io.axi_req_o_b_ready
    core.io.axi_resp_i_b_valid     := out.b.valid
    core.io.axi_resp_i_b_bits_id   := out.b.bits.id
    core.io.axi_resp_i_b_bits_resp := out.b.bits.resp
    core.io.axi_resp_i_b_bits_user := 0.U

    core.io.axi_resp_i_ar_ready    := out.ar.ready
    out.ar.valid                   := core.io.axi_req_o_ar_valid
    out.ar.bits.id                 := core.io.axi_req_o_ar_bits_id
    out.ar.bits.addr               := core.io.axi_req_o_ar_bits_addr
    out.ar.bits.len                := core.io.axi_req_o_ar_bits_len
    out.ar.bits.size               := core.io.axi_req_o_ar_bits_size
    out.ar.bits.burst              := core.io.axi_req_o_ar_bits_burst
    out.ar.bits.lock               := core.io.axi_req_o_ar_bits_lock
    out.ar.bits.cache              := core.io.axi_req_o_ar_bits_cache
    out.ar.bits.prot               := core.io.axi_req_o_ar_bits_prot
    out.ar.bits.qos                := core.io.axi_req_o_ar_bits_qos
    assert(core.io.axi_req_o_ar_bits_region === 0.U)
    assert(core.io.axi_req_o_ar_bits_user === 0.U)

    out.r.ready                    := core.io.axi_req_o_r_ready
    core.io.axi_resp_i_r_valid     := out.r.valid
    core.io.axi_resp_i_r_bits_id   := out.r.bits.id
    core.io.axi_resp_i_r_bits_data := out.r.bits.data
    core.io.axi_resp_i_r_bits_resp := out.r.bits.resp
    core.io.axi_resp_i_r_bits_last := out.r.bits.last
    core.io.axi_resp_i_r_bits_user := 0.U
  }

  // ===== CVA6 acc seam <-> accelerator =========================================================
  // The acc ports are ALWAYS present on the core blackbox (the seam is surfaced unconditionally so
  // the core is accelerator-ready). When an Ara is attached we wire it; otherwise we tie off the acc
  // INPUT ports (the acc OUTPUT ports are driven by the core and simply dangle).
  // Ara/RVV MOVED to VtDSP: the scalar CPU never attaches an accelerator, so tie off the acc seam
  // INPUT ports unconditionally (the acc OUTPUT ports the core drives dangle). Every _i sink must be
  // driven or firtool rejects the lowering ("acc_resp_excpt_tval2_i not fully initialized").
  core.io.acc_resp_req_ready_i        := false.B
  core.io.acc_resp_resp_valid_i       := false.B
  core.io.acc_resp_result_i           := 0.U
  core.io.acc_resp_trans_id_i         := 0.U
  core.io.acc_resp_store_pending_i    := false.B
  core.io.acc_resp_store_complete_i   := false.B
  core.io.acc_resp_load_complete_i    := false.B
  core.io.acc_resp_fflags_i           := 0.U
  core.io.acc_resp_fflags_valid_i     := false.B
  core.io.acc_resp_inval_valid_i      := false.B
  core.io.acc_resp_inval_addr_i       := 0.U
  core.io.acc_resp_excpt_cause_i      := 0.U
  core.io.acc_resp_excpt_tval_i       := 0.U
  core.io.acc_resp_excpt_tval2_i      := 0.U
  core.io.acc_resp_excpt_tinst_i      := 0.U
  core.io.acc_resp_excpt_gva_i        := false.B
  core.io.acc_resp_excpt_valid_i      := false.B
  core.io.acc_mmu_req_misaligned_ex_i := false.B
  core.io.acc_mmu_req_req_i           := false.B
  core.io.acc_mmu_req_vaddr_i         := 0.U
  core.io.acc_mmu_req_is_store_i      := false.B
}
