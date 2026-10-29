//******************************************************************************
// VTCVA6 (route δ) — VtCPUAdapter: CVA6 D$-tap <-> Rocket HellaCacheIO bridge (D2.1, Step A in Chisel).
//
// This is the Chisel implementation of the adapter whose behavior was FORMALLY PROVEN as SV proof-models
// in `project-vt/adapter/` (A1a-A6, k-induction). Each FSM here is a faithful translation of its
// proven SV counterpart; the SV `verdict_*.txt` are the behavioral spec this must match (and SHOULD be
// re-proven via Chisel->Verilog->sv2v->sby per VTCVA6-D2.1-PLAN.md). Spec: VTCVA6-ADAPTER-SPEC.md v1.1 (FROZEN).
//
// STATUS (honest): this is a structural translation written without iterative sbt elaboration. It is the
// D3 starting point — elaboration-validate it on the build machine (see VTCVA6-D3-READINESS.md / build/).
// Any mismatch vs frozen spec v1.1 found while validating => raise an SCR (change-control §0a).
//
// Map to proven SV: VtCPUReadShim<=VtCPU_port_shim (PTW/LD, P-1/2/3/4/5/8); VtCPUStoreShim<=VtCPU_st_shim
// (P-9/F-2/F-2c); VtCPUAmoFsm<=VtCPU_amo_fsm (P-6/V-9); VtCPUFlushFsm<=VtCPU_flush_fsm (P-7/V-7);
// VtCPUAdapter quiesce <= VtCPU_adapter_compose (MC-5).
//******************************************************************************

package VtCPUadapter

import chisel3._
import chisel3.util._
import org.chipsalliance.cde.config.Parameters
import freechips.rocketchip.rocket.{HellaCacheIO, HellaCacheArbiter}
import freechips.rocketchip.rocket.constants.MemoryOpConstants
import VtCPUDcacheTapParams._

/** One read-port shim (PTW or LD): two-phase (R-1), single-outstanding (R-5), read-only, latency-
  * tolerant. LD adds the kill envelope (R-3/E-1/F-3/F-4/MC-6). Proven: VtCPU_port_shim. */
class VtCPUReadShim(val isLd: Boolean)(implicit p: Parameters) extends Module with MemoryOpConstants {
  val io = IO(new Bundle {
    val req      = Flipped(new Cva6DcacheReq)   // core->adapter req fields (valid via data_req)
    val req_valid= Input(Bool())                // data_req
    val resp     = new Cva6DcacheResp           // adapter->core (gnt/rvalid/rdata)
    val mem      = new HellaCacheIO             // to the arbiter client port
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
  val killedNow = killedQ || kill                                   // F-3 combinational killed

  // captures
  when (state === sIdle && io.req_valid) { indexQ := io.req.address_index; sizeQ := io.req.data_size; idQ := io.req.data_id }
  when (state === sTag  && io.req.tag_valid) { tagQ := io.req.address_tag }

  // killed tracker (LD): cleared on transition to IDLE
  val stateNext = WireDefault(state)
  if (isLd) {
    when (stateNext === sIdle) { killedQ := false.B }
    .elsewhen (kill && ((state === sIssue && fire) || (state === sWait))) { killedQ := true.B }
  }

  switch (state) {
    is (sIdle)  { when (io.req_valid)            { stateNext := sTag } }
    is (sTag)   { when (kill)                    { stateNext := sIdle }       // R-3 case-a (no issue)
                  .elsewhen (io.req.tag_valid)   { stateNext := sIssue } }
    is (sIssue) { when (fire)                    { stateNext := sWait }
                  .elsewhen (kill)               { stateNext := sIdle } }
    is (sWait)  { when (killedNow)               { when (io.mem.resp.valid || io.mem.s2_nack) { stateNext := sIdle } } // F-3/F-4 drain
                  .otherwise { when (io.mem.resp.valid) { stateNext := sIdle }
                               .elsewhen (io.mem.s2_nack) { stateNext := sIssue } } }                                 // replay
  }
  state := stateNext

  // CVA6-face
  io.resp.data_gnt    := (state === sIdle) && io.req_valid                                   // R-2 comb gnt
  // Native CVA6 cache pulses data_rvalid on kill_req (wt_dcache_ctrl.sv:144/170) — the kill-ACK the
  // load_unit needs to retire a killed/excepted load. The misaligned-exception path (load_unit.sv:288-298,
  // SEND_TAG) is GATED on data_rvalid; without the ack the load_unit never delivers LD_ADDR_MISALIGNED and
  // the core wedges. SCR vs E-1/P-3 ("suppress rvalid under kill" was too strong): the load_unit still
  // ignores the DATA under kill_req (load_unit.sv:290), so only the rvalid PULSE matters.
  val killAck = (state =/= sIdle) && kill && !killedQ                                         // 1-cycle kill-ack
  io.resp.data_rvalid := ((state === sWait) && io.mem.resp.valid && !killedQ && !kill) || killAck
  io.resp.data_rdata  := io.mem.resp.bits.data_raw                                            // V-1/P-5 unshifted lane word
  io.resp.data_rid    := idQ
  io.resp.data_ruser  := 0.U                                                                  // R-11/G-1 tie
  io.idle := (state === sIdle)

  // Rocket-face (read)
  io.mem.req.valid     := (state === sIssue)
  io.mem.req.bits      := DontCare
  io.mem.req.bits.addr := Cat(tagQ, indexQ)
  io.mem.req.bits.tag  := idQ
  io.mem.req.bits.cmd  := M_XRD
  io.mem.req.bits.size := sizeQ
  io.mem.req.bits.signed := false.B
  io.mem.req.bits.phys := true.B
  io.mem.req.bits.dprv := 3.U                  // PRV.M
  io.mem.req.bits.dv   := false.B
  io.mem.req.bits.no_resp := false.B
  io.mem.req.bits.no_alloc:= false.B
  io.mem.req.bits.no_xcpt := true.B
  io.mem.s1_kill := false.B                    // MVP drops s1_kill fast path (G-2)
  io.mem.s1_data := DontCare
  io.mem.s2_kill := false.B
  io.mem.keep_clock_enabled := true.B          // AD-11: no clock gating
}

/** Store-port shim: single-phase (V-10), gnt-on-completion (V-5/F-2: resp.valid OR store_pending fall),
  * NO store rvalid (F-2c). Proven: VtCPU_st_shim (P-9). */
class VtCPUStoreShim(implicit p: Parameters) extends Module with MemoryOpConstants {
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
  val storeDone = io.mem.resp.valid || (spQ && !io.mem.store_pending)        // F-2 completion (cached OR sp-fall)
  val fire   = io.mem.req.valid && io.mem.req.ready

  when (state === sIdle && io.req_valid) {
    indexQ := io.req.address_index; tagQ := io.req.address_tag
    wdataQ := io.req.data_wdata;    beQ := io.req.data_be; sizeQ := io.req.data_size
  }
  switch (state) {
    is (sIdle)  { when (io.req_valid) { state := sIssue } }       // NO gnt yet
    is (sIssue) { when (fire)         { state := sWait } }
    is (sWait)  { when (storeDone)    { state := sIdle }          // completion -> gnt this cycle
                  .elsewhen (io.mem.s2_nack) { state := sIssue } }
  }
  io.resp.data_gnt    := (state === sWait) && storeDone           // GNT-ON-COMPLETION (V-5/F-2)
  io.resp.data_rvalid := false.B                                  // F-2c
  io.resp.data_rdata  := io.mem.resp.bits.data_raw
  io.resp.data_rid    := 0.U
  io.resp.data_ruser  := 0.U
  io.idle := (state === sIdle)

  io.mem.req.valid     := (state === sIssue)
  io.mem.req.bits      := DontCare
  io.mem.req.bits.addr := Cat(tagQ, indexQ)
  io.mem.req.bits.cmd  := M_XWR
  io.mem.req.bits.size := sizeQ
  io.mem.req.bits.phys := true.B
  io.mem.req.bits.dprv := 3.U; io.mem.req.bits.dv := false.B
  io.mem.req.bits.no_resp := false.B; io.mem.req.bits.no_alloc := false.B; io.mem.req.bits.no_xcpt := true.B
  io.mem.req.bits.signed := false.B
  io.mem.s1_kill := false.B; io.mem.s2_kill := false.B
  io.mem.s1_data.data := wdataQ                                   // V-3 lane-positioned at source
  io.mem.s1_data.mask := beQ
  io.mem.keep_clock_enabled := true.B
}

/** Flush FSM (P-7/V-7): on CVA6 dcache_flush (held, R-7) -> quiesce (shims idle, MC-5) -> issue
  * M_FLUSH_ALL with size(0)=0 (NORMATIVE V-7: flush-ALL, not flush-LINE) -> on an un-nacked (H-6),
  * ordered (H-7) attempt, pulse flush_ack 1 cycle. Faithful Chisel of VtCPU_flush_fsm.sv (proven A3).
  * Load-bearing: CVA6's controller HOLDS flush_dcache_o and HALTS the core until flush_ack — a missing
  * ack deadlocks boot at the first fence.i. */
class VtCPUFlushFsm(implicit p: Parameters) extends Module with MemoryOpConstants {
  val io = IO(new Bundle {
    val flush      = Input(Bool())      // dcache_flush_i (held until ack)
    val flush_ack  = Output(Bool())     // 1-cycle pulse
    val idle       = Output(Bool())
    val shims_idle = Input(Bool())      // quiesce: ld/st/ptw (+amo) idle (MC-5)
    val mem        = new HellaCacheIO   // arbiter client port (issues the flush to Rocket)
  })
  val sIdle :: sIssue :: sWait :: Nil = Enum(3)
  val state   = RegInit(sIdle)
  val fire    = io.mem.req.valid && io.mem.req.ready
  val ordered = io.mem.ordered                                  // H-7 (in-flight uncached stores drained)
  val nack    = io.mem.s2_nack
  switch (state) {
    is (sIdle)  { when (io.flush && io.shims_idle) { state := sIssue } }   // quiesce gate
    is (sIssue) { when (fire)                      { state := sWait } }
    is (sWait)  { when (nack)         { state := sIssue }                  // nacked-while-flushing -> retry (H-6)
                  .elsewhen (ordered){ state := sIdle } }                  // un-nacked AND ordered -> ack
  }
  io.flush_ack := (state === sWait) && !nack && ordered          // P-7: 1-cycle pulse on completion
  io.idle      := (state === sIdle)

  io.mem.req.valid     := (state === sIssue)
  io.mem.req.bits      := DontCare
  io.mem.req.bits.cmd  := M_FLUSH_ALL
  io.mem.req.bits.size := 0.U                                    // V-7: size(0)=0 = flush ALL
  io.mem.req.bits.addr := 0.U
  io.mem.req.bits.phys := true.B
  io.mem.req.bits.dprv := 3.U; io.mem.req.bits.dv := false.B
  io.mem.req.bits.signed := false.B
  io.mem.req.bits.no_resp := false.B; io.mem.req.bits.no_alloc := false.B; io.mem.req.bits.no_xcpt := true.B
  io.mem.s1_kill := false.B; io.mem.s2_kill := false.B
  io.mem.s1_data := DontCare
  io.mem.keep_clock_enabled := true.B
}

/** AMO-channel FSM (P-6/V-9): CVA6 amo_req/amo_resp <-> Rocket HellaCacheIO AMO. Single-phase, single-
  * outstanding, quiesce-gated (MC-5: issues only when ld/st/ptw shims idle), replay on s2_nack, 1-cycle ack
  * on resp.valid (V-9). Faithful Chisel of VtCPU_amo_fsm.sv (proven A2). Maps CVA6 amo_op_t -> Rocket M_XA_*.
  * operand_b is lane-positioned for the Rocket amoalu via StoreGen (V-3; M-3 data-identity monitor, D3+). */
class VtCPUAmoFsm(implicit p: Parameters) extends Module with MemoryOpConstants {
  val io = IO(new Bundle {
    val req        = Flipped(new Cva6AmoReq)   // amo_req from core (req/op/size/operand_a(=phys addr)/operand_b)
    val resp       = new Cva6AmoResp           // amo_resp to core (ack pulse / result)
    val shims_idle = Input(Bool())             // quiesce: ld/st/ptw idle (MC-5)
    val mem        = new HellaCacheIO           // arbiter client port
    val idle       = Output(Bool())
  })
  // CVA6 amo_op_t encoding (ariane_pkg.sv): NONE=0,LR=1,SC=2,SWAP=3,ADD=4,AND=5,OR=6,XOR=7,MAX=8,MAXU=9,MIN=10,MINU=11
  val sIdle :: sIssue :: sWait :: Nil = Enum(3)
  val state = RegInit(sIdle)
  val opQ   = Reg(UInt(AMO_OP_W.W))
  val sizeQ = Reg(UInt(DATA_SIZE_W.W))
  val addrQ = Reg(chiselTypeOf(io.mem.req.bits.addr))
  val opbQ  = Reg(UInt(XLEN.W))
  val fire  = io.mem.req.valid && io.mem.req.ready

  when (state === sIdle && io.req.req && io.shims_idle) {
    opQ := io.req.amo_op; sizeQ := io.req.size
    addrQ := io.req.operand_a(addrQ.getWidth - 1, 0); opbQ := io.req.operand_b
  }
  switch (state) {
    is (sIdle)  { when (io.req.req && io.shims_idle) { state := sIssue } }      // MC-5 quiesce gate, NO ack yet
    is (sIssue) { when (fire)                        { state := sWait } }
    is (sWait)  { when (io.mem.resp.valid)           { state := sIdle }         // V-9: ack this cycle
                  .elsewhen (io.mem.s2_nack)         { state := sIssue } }      // replay
  }
  io.resp.ack    := (state === sWait) && io.mem.resp.valid                       // 1-cycle pulse (V-9)
  io.resp.result := io.mem.resp.bits.data
  io.idle := (state === sIdle)

  // amo_op_t -> Rocket MemoryOpConstants AMO command
  val cmd = MuxLookup(opQ, M_XRD)(Seq(
    1.U  -> M_XLR,   2.U  -> M_XSC,     3.U -> M_XA_SWAP, 4.U -> M_XA_ADD,
    5.U  -> M_XA_AND, 6.U -> M_XA_OR,   7.U -> M_XA_XOR,  8.U -> M_XA_MAX,
    9.U  -> M_XA_MAXU, 10.U -> M_XA_MIN, 11.U -> M_XA_MINU))
  // lane-position operand_b for the Rocket amoalu (matches Rocket's own store/AMO data path)
  val sg = new freechips.rocketchip.rocket.StoreGen(sizeQ, addrQ, opbQ, 8)

  io.mem.req.valid     := (state === sIssue)
  io.mem.req.bits      := DontCare
  io.mem.req.bits.addr := addrQ
  io.mem.req.bits.cmd  := cmd
  io.mem.req.bits.size := sizeQ
  // CVA6 writes amo_resp.result straight to the regfile (commit_stage.sv:106, no sext); RISC-V AMO*.W
  // sign-extends the returned value -> request signed so Rocket sext's resp.bits.data (no-op for size=3).
  io.mem.req.bits.signed := true.B
  io.mem.req.bits.phys := true.B
  io.mem.req.bits.dprv := 3.U; io.mem.req.bits.dv := false.B
  io.mem.req.bits.no_resp := false.B; io.mem.req.bits.no_alloc := false.B; io.mem.req.bits.no_xcpt := true.B
  io.mem.s1_kill := false.B; io.mem.s2_kill := false.B
  io.mem.s1_data.data := sg.data                                                // V-3 lane-positioned
  io.mem.s1_data.mask := sg.mask
  io.mem.keep_clock_enabled := true.B
}

/** Top adapter: 3 read/store shims + flush + amo onto a HellaCacheArbiter(n=5) -> one DCache port.
  * Arbiter indices: {0:ST, 1:LD, 2:PTW, 3:FLUSH, 4:AMO} (A-6). AMO/flush quiesce-gated on shim idle (MC-5). */
class VtCPUAdapter(implicit p: Parameters) extends Module with MemoryOpConstants {
  val io = IO(new Bundle {
    val cva6 = Flipped(new Cva6DcacheTapIO)        // CVA6 D$-tap (req out, resp in, from the core's view)
    val mem  = new HellaCacheIO                     // to the Rocket DCache
  })
  val uPtw = Module(new VtCPUReadShim(isLd = false))
  val uLd  = Module(new VtCPUReadShim(isLd = true))
  val uSt  = Module(new VtCPUStoreShim)

  // CVA6 D$-tap wiring (ports [0]=PTW,[1]=LD,[2]=ST)
  uPtw.io.req := io.cva6.req(0); uPtw.io.req_valid := io.cva6.req(0).data_req; io.cva6.resp(0) := uPtw.io.resp
  uLd.io.req  := io.cva6.req(1); uLd.io.req_valid  := io.cva6.req(1).data_req; io.cva6.resp(1) := uLd.io.resp
  uSt.io.req  := io.cva6.req(2); uSt.io.req_valid  := io.cva6.req(2).data_req; io.cva6.resp(2) := uSt.io.resp

  // quiesce fabric (MC-5): amo/flush issue only when read/store shims idle (compose proof).
  val rsIdle = uPtw.io.idle && uLd.io.idle && uSt.io.idle

  // AMO client (P-6/V-9): 5th arbiter client; quiesce-gated on ld/st/ptw idle (MC-5).
  val uAmo = Module(new VtCPUAmoFsm)
  uAmo.io.req        := io.cva6.amo_req
  uAmo.io.shims_idle := rsIdle
  io.cva6.amo_resp   := uAmo.io.resp

  // Flush client (P-7/V-7): issues M_FLUSH_ALL, acks CVA6's held flush. Also waits for the AMO to drain.
  val uFlush = Module(new VtCPUFlushFsm)
  uFlush.io.flush      := io.cva6.flush
  uFlush.io.shims_idle := rsIdle && uAmo.io.idle   // quiesce (MC-5): ld/st/ptw (+amo) idle

  // HellaCacheArbiter combines the client ports; index order {0:ST,1:LD,2:PTW,3:FLUSH,4:AMO} per A-6.
  val arb = Module(new HellaCacheArbiter(n = 5))
  arb.io.requestor(0) <> uSt.io.mem
  arb.io.requestor(1) <> uLd.io.mem
  arb.io.requestor(2) <> uPtw.io.mem
  arb.io.requestor(3) <> uFlush.io.mem
  arb.io.requestor(4) <> uAmo.io.mem
  io.mem <> arb.io.mem

  // status ties (A-5 / R-11): the core-side status inputs the adapter drives back.
  io.cva6.flush_ack       := uFlush.io.flush_ack  // P-7 real ack (was hardwired false -> boot deadlock)
  io.cva6.wbuffer_empty   := true.B    // R-8 tie
  io.cva6.ongoing_write   := false.B   // A-5
  io.cva6.busy            := !(rsIdle && uFlush.io.idle && uAmo.io.idle)
  io.cva6.miss            := io.mem.perf.acquire    // amo_resp driven from uAmo above (P-6/V-9)
  dontTouch(rsIdle)
}
