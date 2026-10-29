//******************************************************************************
// VtCPU D$-tap wire contract — the CVA6 LSU↔adapter interface.
//
// Moved out of the chipyard generator into the standalone `VtCPUadapter`
// sub-project (A2): the adapter + its tap interface are self-contained and the
// chipyard generator depends on THIS project (generator → adapter), so these
// bundles/params live here and are imported back by the generator's Blackbox/Tile.
//
// Port names/widths/directions are transcribed VERBATIM from core/FLAT-PORTMAP.md
// (the lint-green A-1 flatten of `top_flat`, cv64a6_imafdc_sv39_wb).
//******************************************************************************

package VtCPUadapter

import chisel3._
import chisel3.util._

/** Resolved D$-tap widths for cv64a6_imafdc_sv39_wb (FLAT-PORTMAP §"Resolved config"). */
object VtCPUDcacheTapParams {
  val XLEN              = 64
  val PLEN              = 56
  val DCACHE_INDEX_W    = 12   // $clog2(32768/8)
  val DCACHE_TAG_W      = 44   // PLEN - INDEX
  val DCACHE_USER_W     = 64   // DATA_USER_WIDTH = XLEN (NOT the degenerate 1/4-bit path)
  val DCACHE_TID_W      = 3    // EXP-D8F2: depth-8 seam on F2 (ship=1; tracks CVA6ConfigDcacheIdWidth) — exp/d8-f2 branch only
  val DATA_BE_W         = XLEN / 8 // 8
  val DATA_SIZE_W       = 2
  val AMO_OP_W          = 4    // ariane_pkg::amo_t packed enum
  val AMO_OPERAND_W     = 64   // hard 64-bit in the struct def (NOT xlen_t)
  val NUM_PORTS         = 3    // [0]=PTW, [1]=LD, [2]=ST
}

import VtCPUDcacheTapParams._

// --- Structured wire contract (the ergonomic view the adapter binds against) ----------------
// Defined from the CORE's perspective (req = core->adapter Output, resp = adapter->core Input).
// The adapter uses Flipped(new Cva6DcacheTapIO). Payload bundles carry no direction.

class Cva6DcacheReq extends Bundle {            // dcache_req_i_t (per port), FLAT-PORTMAP §1
  val address_index = UInt(DCACHE_INDEX_W.W)
  val address_tag   = UInt(DCACHE_TAG_W.W)
  val data_wdata    = UInt(XLEN.W)
  val data_wuser    = UInt(DCACHE_USER_W.W)
  val data_req      = Bool()
  val data_we       = Bool()
  val data_be       = UInt(DATA_BE_W.W)
  val data_size     = UInt(DATA_SIZE_W.W)
  val data_id       = UInt(DCACHE_TID_W.W)
  val kill_req      = Bool()
  val tag_valid     = Bool()
}

class Cva6DcacheResp extends Bundle {           // dcache_req_o_t (per port), FLAT-PORTMAP §2
  val data_gnt    = Bool()
  val data_rvalid = Bool()
  val data_rid    = UInt(DCACHE_TID_W.W)
  val data_rdata  = UInt(XLEN.W)
  val data_ruser  = UInt(DCACHE_USER_W.W)
}

class Cva6AmoReq extends Bundle {               // amo_req_t, FLAT-PORTMAP §3
  val req       = Bool()
  val amo_op    = UInt(AMO_OP_W.W)
  val size      = UInt(DATA_SIZE_W.W)
  val operand_a = UInt(AMO_OPERAND_W.W)
  val operand_b = UInt(AMO_OPERAND_W.W)
}

class Cva6AmoResp extends Bundle {              // amo_resp_t, FLAT-PORTMAP §4
  val ack    = Bool()
  val result = UInt(AMO_OPERAND_W.W)
}

/** Full CVA6 D$-tap as seen by the core (FLAT-PORTMAP §1-5). Adapter side = Flipped. */
class Cva6DcacheTapIO extends Bundle {
  val req          = Vec(NUM_PORTS, Output(new Cva6DcacheReq))   // [0]=PTW,[1]=LD,[2]=ST
  val resp         = Vec(NUM_PORTS, Input(new Cva6DcacheResp))
  val amo_req      = Output(new Cva6AmoReq)
  val amo_resp     = Input(new Cva6AmoResp)
  val flush        = Output(Bool())                              // §5 already-flat tap logic
  val flush_ack    = Input(Bool())
  val enable       = Output(Bool())
  val wbuffer_empty = Input(Bool())
  val ongoing_write = Input(Bool())
  val busy         = Input(Bool())
  val miss         = Input(Bool())
}
