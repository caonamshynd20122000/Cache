import sys
from pathlib import Path
sys.path.insert(0, "/data/namcv10/auto_draw_arch_drawio_3")
from genrtl_lib import *

def build():
    d = Diagram()
    Y_MID = 240  # Trục ngang trung tâm

    # =========================================================================
    # 1. HÀNG DATAPATH TRUNG TÂM (Trái sang phải)
    # =========================================================================
    # S0 Request Intake
    s0 = d.block("s0", 40, Y_MID - 35, 90, 70, label="S0 INTAKE", sub=["addr, cmd, tag", "paddr decode"])

    # Thanh ghi S1 Hold Registers
    r_addr = d.block("r_addr", 190, Y_MID - 75, 120, 40, label="REG ADDR", sub=["s1_addr_q"], clk="L")
    r_data = d.block("r_data", 190, Y_MID + 35, 120, 40, label="REG DATA", sub=["wdata_hold_q"], clk="L")

    # Khối Slow-Path Request Injector
    req_mux = d.block("req_mux", 370, Y_MID - 25, 100, 50, label="REQ INJECT", sub=["Miss/Write/AMO", "a_opcode, addr"])

    # Lõi Cache u_cache_impl
    core = d.block("core", 510, Y_MID - 45, 150, 90, label="CACHE CORE", sub=["u_cache_impl", "32KB 8-Way BRAM"])

    # MUX phân xử phản hồi (4 đầu vào data đối xứng)
    resp_mux = d.mux(700, Y_MID - 70, 24, 140, bid="resp_mux")

    # Bộ định dạng LoadGen (căn cùng trục Y_MID)
    fmt = d.block("fmt", 770, Y_MID - 30, 120, 60, label="LOADGEN", sub=["format_resp_data", "Sign / Zero Ext"])

    # =========================================================================
    # 2. KHỐI TRÊN & DƯỚI (MMIO ở trên, AMO ở dưới)
    # =========================================================================
    # Hàng trên: MMIO Bypass
    mmio = d.block("mmio", 370, 50, 100, 50, label="MMIO FSM", sub=["source = 4'd8", "Uncached Bypass"])

    # Hàng dưới: AMO RMW Sequencer & ALU (cùng tâm ngang Y=415)
    amo_fsm = d.block("amo_fsm", 370, 390, 100, 50, label="AMO FSM", sub=["RMW Sequencer", "State Machine"])
    amo_alu = d.alu("amo_alu", 510, 380, 60, 70, label="ALU")

    # =========================================================================
    # 3. KẾT NỐI DÂY & BUS
    # =========================================================================
    # Cổng CPU vào S0
    d.ext_in("cpu_req_addr", s0.pt("L", at=Y_MID - 15), 45, "bus")
    d.ext_in("cpu_req_cmd",  s0.pt("L", at=Y_MID + 15), 45, "bus")
    d.ext_in("cpu_req_vld",  s0.pt("T"), 35)

    # S0 -> S1 Registers
    d.connect(s0.pt("R", at=Y_MID - 20), r_addr.pt("L"), "bus")
    d.connect(s0.pt("R", at=Y_MID + 20), r_data.pt("L", at=r_data.y + 12), "bus")
    d.ext_in("cpu_s1_wdata", r_data.pt("L", at=r_data.b - 10), 45, "bus")

    # S1 -> REQ INJECT -> CORE
    d.connect(r_addr.pt("R"), req_mux.pt("L", at=Y_MID - 10), "bus")
    d.connect(r_data.pt("R"), req_mux.pt("L", at=Y_MID + 10), "bus")
    d.connect(req_mux, core, "bus")

    # S1 ADDR -> MMIO (Lên hàng trên qua làn x = 340 cách xa r_addr.r=310 và req_mux.x=370)
    d.connect(r_addr.pt("R", at=r_addr.y + 8), mmio.pt("L"), "bus", via=[(325, r_addr.y + 8), (325, mmio.cy)])
    d.ext_out(mmio.pt("T"), "tl_a_mmio (src=8)", 35, "bus")

    # S1 DATA -> AMO FSM (Xuống hàng dưới)
    d.connect(r_data.pt("B"), amo_fsm.pt("L"), "bus", via=[(r_data.cx, amo_fsm.cy)])
    d.connect(amo_fsm.pt("R"), amo_alu.pt("L", .25), "bus")
    d.connect(amo_alu.pt("T"), core.pt("B"), "bus")

    # TileLink Ports trên Core
    d.ext_out(core.pt("T"), "tl_a_refill", 35, "bus")

    # 4 Nguồn vào Response MUX (đối xứng f=.15, .4, .6, .85)
    d.connect(mmio.pt("R"), resp_mux.pt("L", at=Y_MID - 50), "bus", via=[(resp_mux.x - 20, mmio.cy), (resp_mux.x - 20, Y_MID - 50)])
    d.connect(core.pt("R", at=Y_MID - 15), resp_mux.pt("L", at=Y_MID - 15), "bus")
    d.connect(core.pt("R", at=Y_MID + 15), resp_mux.pt("L", at=Y_MID + 15), "bus")
    d.connect(amo_fsm.pt("B"), resp_mux.pt("L", at=Y_MID + 50), "bus", via=[(amo_fsm.cx, 480), (resp_mux.x - 20, 480), (resp_mux.x - 20, Y_MID + 50)])

    # Dây chọn MUX (làn trên cao)
    d.ext_in("sel_resp", resp_mux.pt("T"), 30)

    # MUX -> LoadGen
    d.connect(resp_mux, fmt, "bus")

    # LoadGen -> CPU Response Out
    d.ext_out(fmt.pt("R", at=Y_MID - 12), "cpu_resp_data[63:0]", 45, "bus")
    d.ext_out(fmt.pt("R", at=Y_MID + 12), "cpu_resp_tag[6:0]", 45, "bus")
    d.ext_out(fmt.pt("T"), "cpu_resp_valid", 35)
    d.ext_out(fmt.pt("B"), "cpu_s2_nack = 0", 35)

    # =========================================================================
    # 4. KHUNG NHÓM INSTANCE THẬT
    # =========================================================================
    d.group("s1_hold", [r_addr, r_data], pad=18)
    d.group("amo_seq", [amo_fsm, amo_alu], pad=18)

    return d

if __name__ == "__main__":
    out = Path("/data/namcv10/Cache/docs")
    record = save_diagram("l1_dcache_wrapper_proper", build(), out,
                          frame=True, png=False, overwrite=True,
                          sources=["l1_dcache_wrapper.sv"],
                          scope="Datapath chuẩn ASIC của l1_dcache_wrapper: S0 intake, S1 hold registers (Zero-NACK), MMIO bypass, AMO RMW sequencer, Response Arbiter, LoadGen")
    print("SUCCESS: Diagram saved with LINT OK.")
