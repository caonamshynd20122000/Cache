//******************************************************************************
// VTCVA6 — VtCPUAdapterV2: CVA6 D$-tap <-> Rocket *NonBlockingDCache* (nMSHRs>0) bridge.
//
// The v2 (non-blocking) adapter. v1 (VtCPUAdapter, blocking) stays FROZEN + default; v2 is a
// PARALLEL opt-in path selected by config. Ratified at V2-D1-G (2026-07-01): AD-V1->(ii), AD-V2->(a'),
// AD-V3->per-port; obligations P-9'/P-10'/P-13'; R-5 RE-PIN (N-deep rid shim). Design blueprint:
// project-vt-v3/VT-ADAPTER-V2-D2.1-DESIGN.md. Spec: VT-ADAPTER-V2-SPEC.md (FROZEN v2.0).
//
// STATUS (honest, D2.1-B): minimal NBDcache-AWARE first cut. Deltas vs v1 implemented:
//   - !replay_next issue-gate on every read/store client (H-11 / A-1' caveat: gate ISSUE, keep resp ready)
//   - uncached load-data reconstruction from resp.bits.data (AD-V1 ii; data_raw is clobbered on NBDcache :1057)
//   - AMO quiesce on Rocket store_pending==0 (P-9') + P-13' atomic-cacheability guard (assert form)
//   - no-op flush (AD-V2 a': NBDcache M_FLUSH_ALL is a nop; shared-L2 probes the dirty D$)
// The LD shim is SINGLE-OUTSTANDING here (boots on NBDcache where v1 hangs); the N-deep rid-keyed OOO
// upgrade (A-2'/P-10', F-V3) is D2.1-C. Elaborate + waveform-validate before trusting (do NOT trust blind).
//******************************************************************************

package VtCPUadapter

import chisel3._
import chisel3.util._
import org.chipsalliance.cde.config.Parameters
import freechips.rocketchip.rocket.{HellaCacheIO, HellaCacheArbiter}
import freechips.rocketchip.rocket.constants.MemoryOpConstants
import VtCPUDcacheTapParams._

/** Cacheability per C-13: the Rocket-cacheable DRAM region [0x8000_0000, 0xC000_0000). The adapter derives
  * this itself because NBDcache ties io.cpu.s2_uncached off (G-H). MUST match the Rocket node PMA (C-13). */
object VtCPUV2Pma {
  val CACHED_BASE = BigInt("80000000", 16)
  val CACHED_TOP  = BigInt("C0000000", 16)   // TODO(D2.1): pin to the GOAL config's actual ExtMem top (C-13 superset caveat)
  def cacheable(paddr: UInt): Bool = (paddr >= CACHED_BASE.U) && (paddr < CACHED_TOP.U)
}

/** Read-port shim v2 (PTW or LD): two-phase, single-outstanding (this cut), read-only, latency-tolerant.
  * Adds vs v1: (H-11) !replay_next issue-gate; (AD-V1 ii) uncached data reconstruction from resp.bits.data. */
class VtCPUReadShimV2(val isLd: Boolean)(implicit p: Parameters) extends Module with MemoryOpConstants {
  val io = IO(new Bundle {
    val req      = Flipped(new Cva6DcacheReq)
    val req_valid= Input(Bool())
    val resp     = new Cva6DcacheResp
    val mem      = new HellaCacheIO
    val idle     = Output(Bool())
  })
  val sIdle :: sTag :: sIssue :: sWait :: Nil = Enum(4)
  val state   = RegInit(sIdle)
  val indexQ  = Reg(UInt(DCACHE_INDEX_W.W))
  val tagQ    = Reg(UInt(DCACHE_TAG_W.W))
  val sizeQ   = Reg(UInt(DATA_SIZE_W.W))
  val idQ     = Reg(UInt(DCACHE_TID_W.W))
  val killedQ = RegInit(false.B)

  val kill   = if (isLd) io.req.kill_req else false.B
  val fire   = io.mem.req.valid && io.mem.req.ready
  val killedNow = killedQ || kill

  when (state === sIdle && io.req_valid) { indexQ := io.req.address_index; sizeQ := io.req.data_size; idQ := io.req.data_id }
  when (state === sTag  && io.req.tag_valid) { tagQ := io.req.address_tag }

  val stateNext = WireDefault(state)
  if (isLd) {
    when (stateNext === sIdle) { killedQ := false.B }
    .elsewhen (kill && ((state === sIssue && fire) || (state === sWait))) { killedQ := true.B }
  }
  switch (state) {
    is (sIdle)  { when (io.req_valid)            { stateNext := sTag } }
    is (sTag)   { when (kill)                    { stateNext := sIdle }
                  .elsewhen (io.req.tag_valid)   { stateNext := sIssue } }
    is (sIssue) { when (fire)                    { stateNext := sWait }
                  .elsewhen (kill)               { stateNext := sIdle } }
    is (sWait)  { when (killedNow)               { when (io.mem.resp.valid || io.mem.s2_nack) { stateNext := sIdle } }
                  .otherwise { when (io.mem.resp.valid) { stateNext := sIdle }
                               .elsewhen (io.mem.s2_nack) { stateNext := sIssue } } }
  }
  state := stateNext

  // paddr (PLEN=56 = TAG 44 + INDEX 12) for the uncached-reconstruction select (AD-V1 ii / C-13).
  val paddr     = Cat(tagQ, indexQ)
  val cacheable = VtCPUV2Pma.cacheable(paddr)
  val byteOff   = paddr(2,0)
  // AD-V1(ii): cached -> raw-lane word (data_raw, V-1). uncached -> reconstruct the raw lane by placing the
  // loadgen-shifted resp.data back at its byte offset (CVA6's load_unit re-extracts by offset downstream).
  val uncachedLane = (io.mem.resp.bits.data << (byteOff << 3))(XLEN-1, 0)
  val rdata     = Mux(cacheable, io.mem.resp.bits.data_raw, uncachedLane)

  val killAck = (state =/= sIdle) && kill && !killedQ
  io.resp.data_gnt    := (state === sIdle) && io.req_valid
  io.resp.data_rvalid := ((state === sWait) && io.mem.resp.valid && !killedQ && !kill) || killAck
  io.resp.data_rdata  := rdata
  io.resp.data_rid    := idQ
  io.resp.data_ruser  := 0.U
  io.idle := (state === sIdle)

  // Rocket-face: gate ISSUE on !replay_next (H-11); response path stays unconditionally ready.
  io.mem.req.valid     := (state === sIssue) && !io.mem.replay_next
  io.mem.req.bits      := DontCare
  io.mem.req.bits.addr := paddr
  io.mem.req.bits.tag  := idQ
  io.mem.req.bits.cmd  := M_XRD
  io.mem.req.bits.size := sizeQ
  io.mem.req.bits.signed := false.B
  io.mem.req.bits.phys := true.B
  io.mem.req.bits.dprv := 3.U
  io.mem.req.bits.dv   := false.B
  io.mem.req.bits.no_resp := false.B
  io.mem.req.bits.no_alloc:= false.B
  io.mem.req.bits.no_xcpt := true.B
  io.mem.s1_kill := false.B
  io.mem.s1_data := DontCare
  io.mem.s2_kill := false.B
  io.mem.keep_clock_enabled := true.B
}

/** LD-port shim v2 — N-deep rid-keyed OUT-OF-ORDER (A-2'/P-10', F-V3, R-5). depth = 1<<DCACHE_TID_W
  * (= NrLoadBufEntries). The CVA6 LD seam is single-ISSUE (<=1 req/cyc, two-phase) but multi-OUTSTANDING:
  * the load_unit tags each load data_id=ldbuf_windex and retires OOO by data_rid on data_rvalid, freeing
  * ldbuf[rindex]. So the ISSUE side stays a single FSM but returns to sIdle on the Rocket ACCEPT (s2, not
  * nacked) rather than on resp -> up to `depth` outstanding. The RESPONSE side demuxes by resp.bits.tag
  * (the arbiter strips the client id, so tag == our data_id) and pulses data_rvalid+rid for EVERY resp
  * (killed loads' data is dropped by the core via ldbuf_flushed -> P-10'). kill_req is for the CURRENTLY
  * issuing req (load_unit.sv:358-383); killed-pre-fire needs a synthetic kill-ack so the load_unit frees
  * its ldbuf slot. Uncached data reconstructed per-entry (AD-V1 ii). ** s2-nack timing (T+2) waveform-owed. */
class VtCPULdShimV2(implicit p: Parameters) extends Module with MemoryOpConstants {
  val io = IO(new Bundle {
    val req      = Flipped(new Cva6DcacheReq)
    val req_valid= Input(Bool())
    val resp     = new Cva6DcacheResp
    val mem      = new HellaCacheIO
    val idle     = Output(Bool())
  })
  val depth = 1 << DCACHE_TID_W

  // Outstanding tracker, indexed by data_id.
  val outstanding = RegInit(VecInit(Seq.fill(depth)(false.B)))
  val cacheV = Reg(Vec(depth, Bool()))     // cacheable? (uncached-recon select)
  val offV   = Reg(Vec(depth, UInt(3.W)))  // byte offset (uncached-recon shift)

  val sIdle :: sTag :: sIssue :: sChk :: Nil = Enum(4)
  val state  = RegInit(sIdle)
  val indexQ = Reg(UInt(DCACHE_INDEX_W.W))
  val tagQ   = Reg(UInt(DCACHE_TAG_W.W))
  val sizeQ  = Reg(UInt(DATA_SIZE_W.W))
  val idQ    = Reg(UInt(DCACHE_TID_W.W))

  val kill       = io.req.kill_req
  val fire       = io.mem.req.valid && io.mem.req.ready
  val incomingId = io.req.data_id
  val slotFree   = !outstanding(incomingId)     // load_unit issues a FREE windex by construction (P-10)

  when (state === sIdle && io.req_valid && slotFree) {
    indexQ := io.req.address_index; sizeQ := io.req.data_size; idQ := incomingId
  }
  when (state === sTag && io.req.tag_valid) { tagQ := io.req.address_tag }
  // F1 (LDSHIM-STALE-META fix): commit the resp-select metadata at tag-capture, derived from the
  // request WIRE (tagQ is only written on this same edge, so use io.req.address_tag directly). A
  // same-TID cached hit resolves at s2 (>=2 cyc later) and now reads THIS load's fresh cacheV/offV
  // instead of the previous slot occupant's. Also closes the Reg-Vec X-init hole (a slot is always
  // written before its own first resp). Serialized issue FSM => no cross-slot write/read race.
  when (state === sTag && io.req.tag_valid && !kill) {
    val paddrTag = Cat(io.req.address_tag, indexQ)
    cacheV(idQ) := VtCPUV2Pma.cacheable(paddrTag)
    offV(idQ)   := paddrTag(2,0)
  }

  val paddr     = Cat(tagQ, indexQ)
  val cacheable = VtCPUV2Pma.cacheable(paddr)
  val byteOff   = paddr(2,0)

  // s2 resolution: fire at T (s0) -> Rocket s2_nack valid at T+2. sChk spans T+1..T+2.
  // Rung A: a load may now fire in the tag cycle (sTag) OR the fallback/replay issue cycle (sIssue).
  val firedNow = ((state === sTag) || (state === sIssue)) && fire
  val atS2     = RegNext(RegNext(firedNow, false.B), false.B)   // T+2
  val nacked   = (state === sChk) && atS2 &&  io.mem.s2_nack
  val accepted = (state === sChk) && atS2 && !io.mem.s2_nack

  switch (state) {
    is (sIdle)  { when (io.req_valid && slotFree) { state := sTag } }
    is (sTag)   { when (kill)                      { state := sIdle }
                  .elsewhen (io.req.tag_valid && fire) { state := sChk }   // Rung A: fired in the tag cycle -> skip sIssue (6->5)
                  .elsewhen (io.req.tag_valid)     { state := sIssue } }   // tag valid but req not accepted -> issue cycle
    is (sIssue) { when (kill)                      { state := sIdle }   // F2: kill wins (fire is !kill-gated)
                  .elsewhen (fire)                 { state := sChk } }
    is (sChk)   { when (nacked)                   { state := sIssue }   // replay (NOT allocated)
                  .elsewhen (accepted)            { state := sIdle } }  // accept next id
  }
  when (accepted) { outstanding(idQ) := true.B }   // F1: cacheV/offV moved to sTag (see above)

  // F2 (LDSHIM-LATE-KILL-ACK fix): the load_unit kill/ack contract requires the ack data_rvalid in
  // the SAME cycle as kill_req — load_unit.sv:435 only swallows the ack while kill_req is high, and
  // a kill does NOT set ldbuf_flushed (only flush_i does), so a 1-cycle-late ack retires the killed
  // load to the scoreboard with junk data. Fatal window = ABORT_TRANSACTION dtlb-miss kill (granted,
  // no flush to mask it) => every demand-paging load fault retires instead of trapping (rv64*-v 81/108,
  // Linux userspace). Native contract per wt_dcache_ctrl.sv:144/170 and the V1 shim's killAck.
  // Kill can only land in sTag / sIssue for a never-fired load (ABORT/SEND_TAG-exception kills arrive
  // with tag_valid; sChk kills are flush-class only: their fired response is flushed-swallowed by the
  // core and still frees the ldbuf entry). Ack is combinational, same cycle, rid=idQ; no Rocket req
  // ever fires for a killed load (sTag and sIssue fires are !kill-gated).
  val killAck = kill && ((state === sTag) || (state === sIssue))

  // response: OOO demux by resp.bits.tag (arbiter-stripped == our data_id). Free the entry, deliver rvalid.
  val respV   = io.mem.resp.valid
  val respTag = io.mem.resp.bits.tag(DCACHE_TID_W-1, 0)
  when (respV) { outstanding(respTag) := false.B }

  // F2 response hold queue — SIZED TO `depth` (FIX-D8Q, 2026-07-05): a real response colliding with
  // a same-cycle kill-ack (or queued behind one) is delayed — safe, the core demuxes by rid and
  // cannot reuse an id until its rvalid is delivered (P-10) => at most ONE undelivered response per
  // outstanding id => `depth` slots suffice BY CONSTRUCTION at any depth. The old hardcoded 2-deep
  // q0/q1 was sized by the depth-2 invariant ("<=2 undelivered can exist") which does NOT generalize:
  // formal CEX at depth-8 (kill-ack every 2 cycles x response stream from 8 outstanding = 3
  // killAck∧respV collisions in 5 cycles) overflowed it => response DROPPED => ldbuf deadlock.
  // See d3-logs/d8-f2/formal/FORMAL-RESULT-D8.md. Delivery semantics UNCHANGED (priority
  // killAck > head > bypass; FIFO compaction) — at depth-2 this emits the same 2-entry structure.
  val qv = RegInit(VecInit(Seq.fill(depth)(false.B)))
  val qt = Reg(Vec(depth, UInt(DCACHE_TID_W.W)))
  val qd = Reg(Vec(depth, UInt(XLEN.W)))

  // R-5 dynamic-observation aid: max simultaneous outstanding loads reached (the exercised MLP depth).
  // Printf is gated on the +verbose plusarg (chipyard TestDriver printf_cond). Observed maxR5=1 on
  // coremark/coh4/mm/mt-hello4 + a directed MLP microbench: the tracker + OOO retire are CORRECT, but the
  // 2-deep path is not yet exercised to depth 2 (the serialized issue FSM throttles the issue rate before
  // the 1st miss drains) — a D3+ issue-pipeline PERF refinement, not a correctness issue.
  val nOut   = PopCount(outstanding)
  val maxOut = RegInit(0.U(log2Ceil(depth + 1).W))
  when (nOut > maxOut) { maxOut := nOut; printf(p"[LDSHIM-R5] max simultaneous outstanding loads = $nOut\n") }

  // ---- D3.0 throttle diagnosis (temporary, +verbose-gated) ----
  // Distinguish (1) shim serial issue FSM  (2) CVA6 dispatch gap  (3) id-reuse serialization (slotFree).
  // LIFETIME aggregate counters (never reset) + ~1M-cycle heartbeat + a capped trace of ONLY the
  // interesting (overlap/block) events, so boot's sequential id=0/nOut=0 loads don't drown the signal.
  val dbgCyc = RegInit(0.U(32.W)); dbgCyc := dbgCyc + 1.U
  val grantNow = (state === sIdle) && io.req_valid && slotFree
  val blockNow = (state === sIdle) && io.req_valid && !slotFree
  val busy     = outstanding.asUInt.orR
  val cGnt     = RegInit(0.U(32.W))   // total grants
  val cGntOv   = RegInit(0.U(32.W))   // grants while >=1 already outstanding (distinct-id overlap ACCEPTED)
  val cBlk     = RegInit(0.U(32.W))   // reqs blocked by slotFree (SAME-id while outstanding = id-reuse)
  val cReqBusy = RegInit(0.U(32.W))   // cycles CVA6 presents a req while >=1 outstanding (overlap OFFERED)
  val cReqIdleBusy = RegInit(0.U(32.W)) // req presented while shim in sIdle AND busy (a real overlap window)
  when (grantNow) { cGnt := cGnt + 1.U; when (busy) { cGntOv := cGntOv + 1.U } }
  when (blockNow) { cBlk := cBlk + 1.U }
  when (io.req_valid && busy) { cReqBusy := cReqBusy + 1.U }
  when (io.req_valid && (state === sIdle) && busy) { cReqIdleBusy := cReqIdleBusy + 1.U }
  val tN = RegInit(0.U(16.W)); val tOn = tN < 200.U
  val interesting = (grantNow && busy) || blockNow || (accepted && busy) || (respV && (nOut > 1.U))
  when (tOn && interesting) {
    printf(p"[D30-EVT] cyc=$dbgCyc gnt=$grantNow blk=$blockNow acc=$accepted rsp=$respV inId=$incomingId idQ=$idQ nOut=$nOut\n")
    tN := tN + 1.U
  }
  when (dbgCyc(18,0) === 0.U) {   // heartbeat every ~524K cycles
    printf(p"[D30-AGG] cyc=$dbgCyc gnt=$cGnt gntOverlap=$cGntOv blk=$cBlk reqWhileBusy=$cReqBusy reqIdleBusy=$cReqIdleBusy maxR5=$maxOut\n")
  }

  val recon    = (io.mem.resp.bits.data << (offV(respTag) << 3))(XLEN-1, 0)   // AD-V1(ii) uncached raw-lane
  val rdataNow = Mux(cacheV(respTag), io.mem.resp.bits.data_raw, recon)       // this-cycle response rdata

  // F2 delivery priority: same-cycle kill-ack > queue head > this-cycle response (bypass when empty).
  val deliverHead = !killAck && qv(0)
  val deliverResp = !killAck && !qv(0) && respV
  val enqResp     = respV && !deliverResp
  // queue next-state: pop = shift down by one (FIFO compaction); enqueue into first free slot after
  // the pop. Compactness invariant: qv(i+1) => qv(i) (P2 nohole) — shift preserves it, first-free
  // enqueue lands exactly one past the last valid.
  val pv = VecInit((0 until depth).map(i => Mux(deliverHead, if (i < depth-1) qv(i+1) else false.B, qv(i))))
  val pt = VecInit((0 until depth).map(i => Mux(deliverHead, if (i < depth-1) qt(i+1) else qt(i),   qt(i))))
  val pd = VecInit((0 until depth).map(i => Mux(deliverHead, if (i < depth-1) qd(i+1) else qd(i),   qd(i))))
  val qFull   = pv.asUInt.andR                       // post-pop full => cannot enqueue (unreachable, see P1)
  val enqSlot = PriorityEncoder(pv.map(!_))          // first free slot after the pop
  for (i <- 0 until depth) {
    val enqHere = enqResp && !qFull && (enqSlot === i.U)
    qv(i) := pv(i) || enqHere
    qt(i) := Mux(enqHere, respTag,  pt(i))
    qd(i) := Mux(enqHere, rdataNow, pd(i))
  }
  when (enqResp && qFull) {   // unreachable by construction (depth slots >= max undelivered); formal P1
    printf("[LDSHIM-F2] RESP QUEUE OVERFLOW - response dropped, contract bug\n")
  }

  io.resp.data_gnt    := (state === sIdle) && io.req_valid && slotFree
  io.resp.data_rvalid := killAck || qv(0) || respV
  io.resp.data_rid    := Mux(killAck, idQ, Mux(qv(0), qt(0), respTag))
  io.resp.data_rdata  := Mux(killAck, 0.U, Mux(qv(0), qd(0), rdataNow))
  io.resp.data_ruser  := 0.U
  io.idle := (state === sIdle) && !outstanding.asUInt.orR && !qv.asUInt.orR   // quiesce (MC-5): fully drained

  // Rung A: fire req combinationally in the tag cycle (state===sTag, tag wire valid, not killed) OR in the
  // fallback/replay issue cycle. H-11 issue-gate (!replay_next) applies to both; same-cycle kill gates the
  // tag-cycle fire (R-3 case-a); replay after nack re-fires from sIssue with the captured tagQ (P-4 identity).
  io.mem.req.valid     := (((state === sTag) && io.req.tag_valid && !kill) || ((state === sIssue) && !kill)) && !io.mem.replay_next   // F2: a killed load never fires
  io.mem.req.bits      := DontCare
  io.mem.req.bits.addr := Mux(state === sTag, Cat(io.req.address_tag, indexQ), paddr)  // Rung A: tag wire in sTag (tagQ captured this edge); paddr in sIssue
  io.mem.req.bits.tag  := idQ
  io.mem.req.bits.cmd  := M_XRD
  io.mem.req.bits.size := sizeQ
  io.mem.req.bits.signed := false.B
  io.mem.req.bits.phys := true.B
  io.mem.req.bits.dprv := 3.U
  io.mem.req.bits.dv   := false.B
  io.mem.req.bits.no_resp := false.B
  io.mem.req.bits.no_alloc:= false.B
  io.mem.req.bits.no_xcpt := true.B
  io.mem.s1_kill := false.B
  io.mem.s1_data := DontCare
  io.mem.s2_kill := false.B
  io.mem.keep_clock_enabled := true.B
}

/** Store-port shim v2: single-phase, gnt-on-completion (F-2: resp.valid OR store_pending fall), no rvalid.
  * Adds vs v1: !replay_next issue-gate (H-11). store_pending is already the global-sdq form (P-9'-adjacent). */
class VtCPUStoreShimV2(implicit p: Parameters) extends Module with MemoryOpConstants {
  val io = IO(new Bundle {
    val req      = Flipped(new Cva6DcacheReq)
    val req_valid= Input(Bool())
    val resp     = new Cva6DcacheResp
    val mem      = new HellaCacheIO
    val idle     = Output(Bool())
  })
  val sIdle :: sIssue :: sWait :: Nil = Enum(3)
  val state  = RegInit(sIdle)
  val indexQ = Reg(UInt(DCACHE_INDEX_W.W)); val tagQ = Reg(UInt(DCACHE_TAG_W.W))
  val wdataQ = Reg(UInt(XLEN.W));           val beQ  = Reg(UInt(DATA_BE_W.W)); val sizeQ = Reg(UInt(DATA_SIZE_W.W))
  val spQ    = RegNext(io.mem.store_pending, false.B)
  val storeDone = io.mem.resp.valid || (spQ && !io.mem.store_pending)
  val fire   = io.mem.req.valid && io.mem.req.ready

  when (state === sIdle && io.req_valid) {
    indexQ := io.req.address_index; tagQ := io.req.address_tag
    wdataQ := io.req.data_wdata;    beQ := io.req.data_be; sizeQ := io.req.data_size
  }
  switch (state) {
    is (sIdle)  { when (io.req_valid) { state := sIssue } }
    is (sIssue) { when (fire)         { state := sWait } }
    is (sWait)  { when (storeDone)    { state := sIdle }
                  .elsewhen (io.mem.s2_nack) { state := sIssue } }
  }
  io.resp.data_gnt    := (state === sWait) && storeDone
  io.resp.data_rvalid := false.B
  io.resp.data_rdata  := io.mem.resp.bits.data_raw
  io.resp.data_rid    := 0.U
  io.resp.data_ruser  := 0.U
  io.idle := (state === sIdle)

  io.mem.req.valid     := (state === sIssue) && !io.mem.replay_next   // H-11 gate
  io.mem.req.bits      := DontCare
  io.mem.req.bits.addr := Cat(tagQ, indexQ)
  io.mem.req.bits.cmd  := M_XWR
  io.mem.req.bits.size := sizeQ
  io.mem.req.bits.phys := true.B
  io.mem.req.bits.dprv := 3.U; io.mem.req.bits.dv := false.B
  io.mem.req.bits.no_resp := false.B; io.mem.req.bits.no_alloc := false.B; io.mem.req.bits.no_xcpt := true.B
  io.mem.req.bits.signed := false.B
  io.mem.s1_kill := false.B; io.mem.s2_kill := false.B
  io.mem.s1_data.data := wdataQ
  io.mem.s1_data.mask := beQ
  io.mem.keep_clock_enabled := true.B
}

/** AMO FSM v2: quiesce on shims_idle (MC-5) AND Rocket store_pending==0 (P-9'); P-13' atomic-cacheability
  * guard (assert form: never forward an atomic to a Rocket-uncached paddr -> IOMSHR :101 unreachable). */
class VtCPUAmoFsmV2(implicit p: Parameters) extends Module with MemoryOpConstants {
  val io = IO(new Bundle {
    val req        = Flipped(new Cva6AmoReq)
    val resp       = new Cva6AmoResp
    val shims_idle = Input(Bool())
    val mem        = new HellaCacheIO
    val idle       = Output(Bool())
  })
  val sIdle :: sIssue :: sWait :: Nil = Enum(3)
  val state = RegInit(sIdle)
  val opQ   = Reg(UInt(AMO_OP_W.W))
  val sizeQ = Reg(UInt(DATA_SIZE_W.W))
  val addrQ = Reg(chiselTypeOf(io.mem.req.bits.addr))
  val opbQ  = Reg(UInt(XLEN.W))
  val fire  = io.mem.req.valid && io.mem.req.ready

  // P-9': hold AMO issue until the global sdq is drained (store_pending is a Bool), not CVA6's optimistic gnt-gate.
  val quiesced = io.shims_idle && !io.mem.store_pending

  when (state === sIdle && io.req.req && quiesced) {
    opQ := io.req.amo_op; sizeQ := io.req.size
    addrQ := io.req.operand_a(addrQ.getWidth - 1, 0); opbQ := io.req.operand_b
  }
  switch (state) {
    is (sIdle)  { when (io.req.req && quiesced) { state := sIssue } }
    is (sIssue) { when (fire)                   { state := sWait } }
    is (sWait)  { when (io.mem.resp.valid)      { state := sIdle }
                  .elsewhen (io.mem.s2_nack)    { state := sIssue } }
  }
  io.resp.ack    := (state === sWait) && io.mem.resp.valid
  io.resp.result := io.mem.resp.bits.data
  io.idle := (state === sIdle)

  // P-13' guard: an atomic to a Rocket-uncached paddr must never reach the IOMSHR (:101 asserts on uncached SC).
  // Correct SW only issues atomics to cacheable DRAM. Assert-form (calibration): flag any uncached atomic.
  val atomicCacheable = VtCPUV2Pma.cacheable(addrQ)
  assert(!(state === sIssue) || atomicCacheable,
    "P-13': atomic issued to a Rocket-uncached paddr (0x%x) -> would hit IOMSHR :101 assert", addrQ)

  val cmd = MuxLookup(opQ, M_XRD)(Seq(
    1.U  -> M_XLR,   2.U  -> M_XSC,     3.U -> M_XA_SWAP, 4.U -> M_XA_ADD,
    5.U  -> M_XA_AND, 6.U -> M_XA_OR,   7.U -> M_XA_XOR,  8.U -> M_XA_MAX,
    9.U  -> M_XA_MAXU, 10.U -> M_XA_MIN, 11.U -> M_XA_MINU))
  val sg = new freechips.rocketchip.rocket.StoreGen(sizeQ, addrQ, opbQ, 8)

  io.mem.req.valid     := (state === sIssue) && !io.mem.replay_next   // H-11 gate
  io.mem.req.bits      := DontCare
  io.mem.req.bits.addr := addrQ
  io.mem.req.bits.cmd  := cmd
  io.mem.req.bits.size := sizeQ
  io.mem.req.bits.signed := true.B
  io.mem.req.bits.phys := true.B
  io.mem.req.bits.dprv := 3.U; io.mem.req.bits.dv := false.B
  io.mem.req.bits.no_resp := false.B; io.mem.req.bits.no_alloc := false.B; io.mem.req.bits.no_xcpt := true.B
  io.mem.s1_kill := false.B; io.mem.s2_kill := false.B
  io.mem.s1_data.data := sg.data
  io.mem.s1_data.mask := sg.mask
  io.mem.keep_clock_enabled := true.B
}

/** Flush FSM v2 (AD-V2 a'): NBDcache has no cpu-initiated flush (M_FLUSH_ALL is a nop, H-6). fence.i coherence
  * comes from the shared L2 probing the dirty D$ on the I$ refetch (H-16). So: on CVA6's held flush + quiesce,
  * ack as a NO-OP (do not issue M_FLUSH_ALL). Gated additionally on `ordered` to drain prior stores first.
  * ** D2.1 TRIPWIRE: the vt-system fence.i sim must confirm the L2-probe pulls the dirty line; else SCR. */
class VtCPUFlushFsmV2(implicit p: Parameters) extends Module with MemoryOpConstants {
  val io = IO(new Bundle {
    val flush      = Input(Bool())
    val flush_ack  = Output(Bool())
    val idle       = Output(Bool())
    val shims_idle = Input(Bool())
    val ordered    = Input(Bool())   // Rocket io.cpu.ordered (all prior stores globally ordered)
  })
  val sIdle :: sAck :: Nil = Enum(2)
  val state = RegInit(sIdle)
  switch (state) {
    is (sIdle) { when (io.flush && io.shims_idle && io.ordered) { state := sAck } } // quiesce + drain, no issue
    is (sAck)  { state := sIdle }                                                    // 1-cycle ack then done
  }
  io.flush_ack := (state === sAck)
  io.idle      := (state === sIdle)
}

/** Top v2 adapter: PTW/LD read shims + store shim + AMO + no-op flush -> HellaCacheArbiter(n=5) -> one
  * NonBlockingDCache port. Arbiter {0:ST,1:LD,2:PTW,3:FLUSH,4:AMO} (A-6'). AMO quiesce-gated on shims idle
  * AND Rocket store_pending (P-9'). The FLUSH client (index 3) is UNUSED on the arbiter (no-op flush) -> tie off. */
class VtCPUAdapterV2(implicit p: Parameters) extends Module with MemoryOpConstants {
  val io = IO(new Bundle {
    val cva6 = Flipped(new Cva6DcacheTapIO)
    val mem  = new HellaCacheIO
  })
  val uPtw = Module(new VtCPUReadShimV2(isLd = false))   // PTW: single-outstanding (data_id='0')
  val uLd  = Module(new VtCPULdShimV2)                    // LD: N-deep rid-keyed OOO (R-5/A-2'/P-10')
  val uSt  = Module(new VtCPUStoreShimV2)

  uPtw.io.req := io.cva6.req(0); uPtw.io.req_valid := io.cva6.req(0).data_req; io.cva6.resp(0) := uPtw.io.resp
  uLd.io.req  := io.cva6.req(1); uLd.io.req_valid  := io.cva6.req(1).data_req; io.cva6.resp(1) := uLd.io.resp
  uSt.io.req  := io.cva6.req(2); uSt.io.req_valid  := io.cva6.req(2).data_req; io.cva6.resp(2) := uSt.io.resp

  val rsIdle = uPtw.io.idle && uLd.io.idle && uSt.io.idle

  val uAmo = Module(new VtCPUAmoFsmV2)
  uAmo.io.req        := io.cva6.amo_req
  uAmo.io.shims_idle := rsIdle
  io.cva6.amo_resp   := uAmo.io.resp

  // Flush is a no-op (AD-V2 a'): no arbiter client. Ack CVA6's held flush after quiesce + ordered.
  val uFlush = Module(new VtCPUFlushFsmV2)
  uFlush.io.flush      := io.cva6.flush
  uFlush.io.shims_idle := rsIdle && uAmo.io.idle
  uFlush.io.ordered    := io.mem.ordered

  // Arbiter: {0:ST,1:LD,2:PTW,3:FLUSH(tied),4:AMO}. Flush client tied off (no-op flush issues nothing).
  val arb = Module(new HellaCacheArbiter(n = 5))
  arb.io.requestor(0) <> uSt.io.mem
  arb.io.requestor(1) <> uLd.io.mem
  arb.io.requestor(2) <> uPtw.io.mem
  arb.io.requestor(3).req.valid := false.B          // FLUSH client unused (AD-V2 a' no-op)
  arb.io.requestor(3).req.bits  := DontCare
  arb.io.requestor(3).s1_kill := false.B; arb.io.requestor(3).s2_kill := false.B
  arb.io.requestor(3).s1_data := DontCare
  arb.io.requestor(3).keep_clock_enabled := true.B
  arb.io.requestor(4) <> uAmo.io.mem
  io.mem <> arb.io.mem

  io.cva6.flush_ack       := uFlush.io.flush_ack
  io.cva6.wbuffer_empty   := io.mem.ordered   // D3.4c FIX-R: honest fence-drain (was true.B) = Rocket io.cpu.ordered
  io.cva6.ongoing_write   := false.B
  io.cva6.busy            := !(rsIdle && uFlush.io.idle && uAmo.io.idle)
  io.cva6.miss            := io.mem.perf.acquire
  dontTouch(rsIdle)

  // --- Khai báo bộ đếm phần cứng ---
  val totalAccessCnt  = RegInit(0.U(64.W))
  val cacheMissCnt    = RegInit(0.U(64.W))
  val stallCycleCnt   = RegInit(0.U(64.W))

  dontTouch(totalAccessCnt)
  dontTouch(cacheMissCnt)
  dontTouch(stallCycleCnt)

  val coreReqValid = io.cva6.req(1).data_req || io.cva6.req(2).data_req || io.cva6.req(0).data_req
  when(coreReqValid) {
    totalAccessCnt := totalAccessCnt + 1.U
  }

  when(io.mem.perf.acquire) {
    cacheMissCnt := cacheMissCnt + 1.U
  }

  val isStalled = coreReqValid && !io.mem.req.ready
  when(isStalled) {
    stallCycleCnt := stallCycleCnt + 1.U
  }

  // --- Kết nối vào PerfFileWriter để tự động xuất file khi kết thúc ---
  val fileWriter = Module(new PerfFileWriter)
  fileWriter.io.clk   := clock
  fileWriter.io.total := totalAccessCnt
  fileWriter.io.miss  := cacheMissCnt
  fileWriter.io.stall := stallCycleCnt

import chisel3.util.HasBlackBoxInline

// Khối BlackBox SystemVerilog tự động ghi file text trực tiếp khi mô phỏng kết thúc ($finish)
class PerfFileWriter extends BlackBox with HasBlackBoxInline {
  val io = IO(new Bundle {
    val clk   = Input(Clock())
    val total = Input(UInt(64.W))
    val miss  = Input(UInt(64.W))
    val stall = Input(UInt(64.W))
  })
  setInline("PerfFileWriter.sv",
    """
    module PerfFileWriter(
      input wire clk,
      input wire [63:0] total,
      input wire [63:0] miss,
      input wire [63:0] stall
    );
      integer fd;
      initial begin
        fd = $fopen("perf_results.txt", "w");
      end
      // Khối final sẽ tự động kích hoạt ngay trước khi Verilator thoát ($finish)
      final begin
        if (fd) begin
          $fwrite(fd, "Total_Accesses=%0d\nCache_Misses=%0d\nStall_Cycles=%0d\n", total, miss, stall);
          $fclose(fd);
        end
      end
    endmodule
    """
  )
}
}
