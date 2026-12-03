import sys
from pathlib import Path
sys.path.insert(0, "/data/namcv10/auto_draw_arch_drawio_3")
from genrtl_lib import *

def build():
    d = Diagram()

    # Cột tọa độ các tầng (khoảng cách rộng rãi chuẩn ASIC)
    X_IN_GATE  = 130
    X_S1_REG   = 300
    X_CTRL_MUX = 520
    X_CORE     = 740
    X_RESP_MUX = 950
    X_OUT_GEN  = 1060

    # 1. CỔNG LOGIC DECODE VÀ GATING (S0 STAGE)
    cmp_addr = d.block("cmp_addr", X_IN_GATE - 20, 130, 90, 50, label="PMA DECODE", sub=["paddr[31:0]", "is_cached"])

    inv_s1 = d.gate("inv_s1", "not", X_IN_GATE - 10, 220)
    or_rdy = d.gate("or_rdy", "or", X_IN_GATE + 45, 220)
    and_rdy = d.gate("and_rdy", "and", X_IN_GATE + 105, 240, n=4)

    # 2. CỘT THANH GHI S1 FLIP-FLOP (CÓ CHÂN CLOCK "L")
    w_reg = 110
    r_vld  = d.block("r_vld",  X_S1_REG, 130, w_reg, 36, label="s1_valid_q", sub=["valid bit"], clk="L")
    r_addr = d.block("r_addr", X_S1_REG, 180, w_reg, 36, label="s1_addr_q",  sub=["paddr[31:0]"], clk="L")
    r_tag  = d.block("r_tag",  X_S1_REG, 230, w_reg, 36, label="s1_tag_q",   sub=["tag[6:0]"], clk="L")
    r_cmd  = d.block("r_cmd",  X_S1_REG, 280, w_reg, 36, label="s1_cmd_q",   sub=["cmd[4:0]"], clk="L")
    r_data = d.block("r_data", X_S1_REG, 330, w_reg, 36, label="wdata_hold_q", sub=["wdata[63:0]"], clk="L")
    r_mask = d.block("r_mask", X_S1_REG, 380, w_reg, 36, label="wmask_hold_q", sub=["wmask[7:0]"], clk="L")

    # MUX chọn Store Data: s1_wdata = s1_data_latched_q ? s1_wdata_hold_q : cpu_s1_data
    mux_wdata = d.mux(X_S1_REG + 130, 330, 20, 60, bid="mux_wdata")

    # 3. CONTROL BLOCKS & MUX
    mmio_fsm = d.block("mmio_fsm", X_CTRL_MUX, 70, 120, 50, label="MMIO FSM", sub=["source = 4'd8", "Uncached TileLink"])
    mux_core_a = d.mux(X_CTRL_MUX, 230, 24, 90, bid="mux_core_a")

    # Autonomous AMO Engine: FSM + ALU (khoảng cách rộng rãi)
    amo_fsm = d.block("amo_fsm", X_CTRL_MUX - 40, 420, 110, 55, label="AMO FSM", sub=["Read-Modify-Write", "State Sequencer"])
    amo_alu = d.alu("amo_alu", X_CTRL_MUX + 120, 410, 60, 70, label="AMO ALU")

    # 4. LÕI CACHE 32KB
    core = d.block("core", X_CORE, 210, 140, 130, label="CACHE CORE", sub=["u_cache_impl", "32KB 8-Way BRAM", "Non-blocking MSHR"])

    # 5. RESPONSE MULTIPLEXING & FORMATTING
    or_resp_vld = d.gate("or_resp_vld", "or", X_RESP_MUX, 130, n=5)
    resp_mux = d.mux(X_RESP_MUX, 210, 24, 150, bid="resp_mux")
    loadgen = d.block("loadgen", X_OUT_GEN, 240, 130, 75, label="LOADGEN", sub=["Byte Realignment", "LB/LH/LW/LD Sign-Ext"])

    # KHUNG NHÓM BAO BỌC NỘI BỘ
    d.group("s1_pipeline_hold", [r_vld, r_addr, r_tag, r_cmd, r_data, r_mask, mux_wdata], pad=14)
    d.group("amo_rmw_engine", [amo_fsm, amo_alu], pad=14)
    d.group("l1_dcache_wrapper", [cmp_addr, inv_s1, or_rdy, and_rdy, r_vld, r_mask, mmio_fsm, mux_core_a, amo_fsm, amo_alu, core, or_resp_vld, resp_mux, loadgen], pad=25)

    # CỔNG VÀO (INPUT) BÊN TRÁI THẲNG 1 HÀNG DỌC (NGOÀI KHUNG)
    d.ext_in("io_cpu_req_bits_addr[39:0]", cmp_addr.pt("L"), 50, "bus")
    d.ext_in("io_cpu_req_valid",           and_rdy.pin("in1"), 50)
    d.ext_in("cache_fast_can_s0",          and_rdy.pin("in2"), 50)
    d.ext_in("io_cpu_s1_data_data[63:0]",  mux_wdata.pt("L", at=340), 50, "bus")
    d.ext_in("io_cpu_s1_data_mask[7:0]",   r_mask.pt("L"), 50, "bus")

    # CỔNG RA (OUTPUT) BÊN PHẢI THẲNG 1 HÀNG DỌC (NGOÀI KHUNG)
    d.ext_out(loadgen.pt("R", at=250), "io_cpu_resp_bits_data[63:0]", 50, "bus")
    d.ext_out(loadgen.pt("R", at=275), "io_cpu_resp_bits_tag[6:0]", 50, "bus")
    d.ext_out(or_resp_vld.pin("out"),  "io_cpu_resp_valid", 50)
    d.ext_out(loadgen.pt("R", at=300), "io_cpu_s2_nack = 0", 50)
    d.ext_out(and_rdy.pin("out"),       "io_cpu_req_ready", 50)

    # KẾT NỐI DÂY & BUS
    d.connect(r_vld.pt("L"), inv_s1.pin("in0"), via=[(X_IN_GATE - 35, r_vld.cy), (X_IN_GATE - 35, inv_s1.pin("in0")[1])])
    d.connect(inv_s1.pin("out"), or_rdy.pin("in0"))
    d.connect(or_rdy.pin("out"), and_rdy.pin("in0"))

    d.connect(cmp_addr.pt("R"), r_addr.pt("L"), "bus", label="paddr")
    d.connect(cmp_addr.pt("R"), r_tag.pt("L"), "bus")
    d.connect(cmp_addr.pt("R"), r_cmd.pt("L"), "bus")
    d.connect(and_rdy.pin("out"), r_vld.pt("L"), label="s0_fire")

    d.connect(r_addr.pt("R"), mux_core_a.pt("L", at=245), "bus")
    d.connect(mux_wdata.pt("R"), mux_core_a.pt("L", at=275), "bus")
    d.connect(mux_core_a, core, "bus", label="cache_a_req")

    d.connect(r_addr.pt("T"), mmio_fsm.pt("L"), "bus", via=[(r_addr.cx, mmio_fsm.cy)])
    d.ext_out(mmio_fsm.pt("T"), "auto_out_a_mmio (src=8)", 35, "bus")

    # Dây mux_wdata -> amo_fsm
    d.connect(mux_wdata.pt("R"), amo_fsm.pt("L"), "bus", via=[(460, mux_wdata.cy), (460, amo_fsm.cy)])
    d.connect(amo_fsm.pt("R"), amo_alu.pt("L", .25), "bus", via=[(amo_fsm.r + 25, amo_fsm.cy), (amo_fsm.r + 25, amo_alu.pt("L", .25)[1])])
    d.connect(amo_alu.pt("T"), mux_core_a.pt("B"), "bus", label="amo_req")

    d.ext_out(core.pt("T"), "tl_a_refill", 35, "bus")
    d.ext_out(core.pt("B"), "tl_c_release", 35, "bus")

    d.connect(mmio_fsm.pt("R"), resp_mux.pt("L", at=225), "bus", via=[(resp_mux.x - 20, mmio_fsm.cy), (resp_mux.x - 20, 225)])
    d.connect(core.pt("R", at=240), resp_mux.pt("L", at=245), "bus")
    d.connect(core.pt("R", at=280), resp_mux.pt("L", at=285), "bus")
    d.connect(amo_fsm.pt("B"), resp_mux.pt("L", at=325), "bus", via=[(amo_fsm.cx, 490), (resp_mux.x - 25, 490), (resp_mux.x - 25, 325)])

    d.connect(resp_mux, loadgen, "bus", label="raw_data")

    return d

if __name__ == "__main__":
    out = Path("/data/namcv10/Cache/docs")
    d = build()
    d.save(str(out / "l1_dcache_wrapper_detailed.svg"))
    print("SAVED SVG SUCCESSFULLY")
