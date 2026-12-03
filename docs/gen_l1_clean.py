import sys
from pathlib import Path
sys.path.insert(0, "/data/namcv10/auto_draw_arch_drawio_3")
from genrtl_lib import *

def build():
    d = Diagram()

    # 4 Trục Y nằm ngang cách đều nhau 110px
    Y_TOP  = 100   # Hàng 1: Address Decode & MMIO
    Y_MID1 = 210   # Hàng 2: Request Control / Slow-path Inject
    Y_MID2 = 320   # Hàng 3: Data path & Core Cache
    Y_BOT  = 430   # Hàng 4: AMO Sequencer & ALU

    # Các cột X cách đều nhau
    X_GATES = 140   # Cột Logic Gates
    X_REGS  = 300   # Cột Flip-Flop S1
    X_INJ   = 480   # Cột Injector & FSM
    X_CORE  = 660   # Cột Cache Core 32KB
    X_MUX   = 860   # Cột Response MUX
    X_GEN   = 980   # Cột LoadGen

    # 1. CỔNG LOGIC DECODE S0
    pma = d.block("pma", X_GATES, Y_TOP - 25, 100, 50, label="PMA DECODE", sub=["0x8-0xC", "is_cached"])
    inv = d.gate("inv", "not", X_GATES - 10, Y_MID1 - 10)
    g_or = d.gate("g_or", "or", X_GATES + 45, Y_MID1 - 10)
    g_and = d.gate("g_and", "and", X_GATES + 105, Y_MID1 - 15, n=3)

    # 2. THANH GHI S1 FLIP-FLOP (Clock 'L')
    r_tag  = d.block("r_tag",  X_REGS, Y_TOP - 25,  100, 50, label="REG TAG",  sub=["s1_tag_q[6:0]"], clk="L")
    r_addr = d.block("r_addr", X_REGS, Y_MID1 - 25, 100, 50, label="REG ADDR", sub=["s1_addr_q[31:0]"], clk="L")
    r_data = d.block("r_data", X_REGS, Y_MID2 - 25, 100, 50, label="REG WDATA", sub=["wdata_hold_q"], clk="L")

    # 3. MMIO VÀ AMO
    mmio = d.block("mmio", X_INJ, Y_TOP - 25, 100, 50, label="MMIO FSM", sub=["source = 4'd8", "Uncached Bypass"])
    amo_fsm = d.block("amo_fsm", X_INJ, Y_BOT - 25, 100, 50, label="AMO FSM", sub=["RMW Sequencer", "State Machine"])
    amo_alu = d.alu("amo_alu", X_CORE + 20, Y_BOT - 35, 60, 70, label="ALU")

    # 4. REQ INJECT VÀ CACHE CORE
    req_mux = d.block("req_mux", X_INJ, Y_MID1 - 25, 100, 50, label="REQ INJECT", sub=["Miss/Write/AMO", "Slow-Path"])
    core = d.block("core", X_CORE, Y_MID1 - 25, 140, 160, label="CACHE CORE", sub=["u_cache_impl", "32KB 8-Way BRAM"])

    # 5. RESPONSE ARBITER VÀ LOADGEN
    resp_mux = d.mux(X_MUX, Y_TOP - 10, 24, 360, bid="resp_mux")
    loadgen = d.block("loadgen", X_GEN, Y_MID1 - 25, 110, 60, label="LOADGEN", sub=["format_resp_data", "Sign-Ext"])

    # KHUNG NHÓM
    d.group("s1_stage", [r_tag, r_addr, r_data], pad=15)
    d.group("amo_engine", [amo_fsm, amo_alu], pad=15)
    d.group("l1_dcache_wrapper", [pma, inv, g_or, g_and, r_tag, r_addr, r_data, mmio, req_mux, core, amo_fsm, amo_alu, resp_mux, loadgen], pad=25)

    # INPUT BÊN TRÁI THẲNG HÀNG
    d.ext_in("io_cpu_req_bits_addr[39:0]", pma.pt("L"), 55, "bus")
    d.ext_in("io_cpu_req_valid",           g_and.pin("in1"), 55)
    d.ext_in("cache_fast_can_s0",          g_and.pin("in2"), 55)
    d.ext_in("io_cpu_s1_data_data[63:0]",  r_data.pt("L"), 55, "bus")

    # OUTPUT BÊN PHẢI THẲNG HÀNG
    d.ext_out(loadgen.pt("R", at=Y_MID1 - 10), "io_cpu_resp_bits_data[63:0]", 55, "bus")
    d.ext_out(loadgen.pt("R", at=Y_MID1 + 10), "io_cpu_resp_bits_tag[6:0]", 55, "bus")
    d.ext_out(loadgen.pt("T"), "io_cpu_resp_valid", 40)
    d.ext_out(loadgen.pt("B"), "io_cpu_s2_nack = 0", 40)
    d.ext_out(g_and.pin("out"), "io_cpu_req_ready", 45)

    # KẾT NỐI CHUẨN THẲNG
    # S0 -> S1
    d.connect(pma.pt("R"), r_tag.pt("L"), "bus")
    d.connect(pma.pt("R"), r_addr.pt("L"), "bus", via=[(X_REGS - 25, pma.cy), (X_REGS - 25, r_addr.cy)])
    d.connect(r_addr.pt("L"), inv.pin("in0"), via=[(X_GATES - 25, r_addr.cy), (X_GATES - 25, inv.pin("in0")[1])])
    d.connect(inv.pin("out"), g_or.pin("in0"))
    d.connect(g_or.pin("out"), g_and.pin("in0"))

    # S1 -> REQ INJECT -> CORE
    d.connect(r_addr, req_mux, "bus")
    d.connect(r_data.pt("R"), req_mux.pt("B"), "bus", via=[(req_mux.cx, r_data.cy)])
    d.connect(req_mux, core.pt("L", at=Y_MID1), "bus")

    # S1 -> MMIO
    d.connect(r_tag.pt("R"), mmio.pt("L"), "bus")
    d.ext_out(mmio.pt("T"), "auto_out_a_mmio (src=8)", 40, "bus")

    # S1 -> AMO
    d.connect(r_data.pt("B"), amo_fsm.pt("L"), "bus", via=[(r_data.cx, amo_fsm.cy)])
    d.connect(amo_fsm, amo_alu.pt("L", .25), "bus")
    d.connect(amo_alu.pt("T"), core.pt("B"), "bus")

    d.ext_out(core.pt("T"), "tl_a_refill (src 0..7)", 40, "bus")

    # 4 Nguồn vào Response MUX (đều tăm tắp theo 4 hàng Y)
    d.connect(mmio.pt("R"), resp_mux.pt("L", at=Y_TOP), "bus")
    d.connect(core.pt("R", at=Y_MID1), resp_mux.pt("L", at=Y_MID1), "bus")
    d.connect(core.pt("R", at=Y_MID2), resp_mux.pt("L", at=Y_MID2), "bus")
    d.connect(amo_fsm.pt("R"), resp_mux.pt("L", at=Y_BOT), "bus", via=[(amo_alu.cx, amo_fsm.cy), (amo_alu.cx, Y_BOT + 25), (resp_mux.x - 20, Y_BOT + 25), (resp_mux.x - 20, Y_BOT)])

    # Response MUX -> LoadGen
    d.connect(resp_mux.pt("R", at=Y_MID1), loadgen, "bus")

    return d

if __name__ == "__main__":
    out = Path("/data/namcv10/Cache/docs")
    d = build()
    d.save(str(out / "l1_dcache_clean.svg"))
    print("SUCCESS")
