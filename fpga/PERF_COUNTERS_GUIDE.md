# Hướng dẫn & Ghi chú: Đo Performance L1 D-Cache trên FPGA ZCU102

Ngày tạo: 2026-11-16

---

## 1. Luồng dữ liệu tổng thể (Chung cho cả Baseline và Custom Cache)

Cả **Baseline (`DCache`)** và **Custom Cache (`l1_dcache_wrapper`)** đều dùng chung khối chuyển đổi **`VtCPUAdapterV2.sv`**. Do đó, đặt bộ đếm tại `VtCPUAdapterV2.sv` đảm bảo đo công bằng 1-1:

```
  syscalls_fpga.c
    ├─ setStats(1)  ──▶ Store vào 0x80001038 = 1 (bắt đầu đếm & reset 3 thanh ghi)
    ├─ [Benchmark]
    ├─ setStats(0)  ──▶ Store vào 0x80001038 = 0 (đóng băng 3 thanh ghi)
    └─ tohost_exit()──▶ Ghi mbox[0..6] & flush dòng 0x80001000..0x8000103F ra DDR4
                               │
                               ▼
  VtCPUAdapterV2.sv (3 thanh ghi 64-bit: totalAccessCnt, cacheMissCnt, stallCycleCnt)
        │
        ▼ (nối dây 64-bit qua 4 tầng: VtCPUTile -> TilePRCIDomain -> DigitalTop -> ChipTop)
        │
  chip_top_zcu102_wrapper.sv (axi_wdata_mux)
        └─ Khi thấy AXI4 Write vào 0x80001020 / 0x80001028 / 0x80001030,
           tự động thay axi_wdata bằng giá trị 3 thanh ghi để ghi vào DDR4!
```

---

## 2. Chi tiết các file đã sửa

1. **`/data/namcv10/chipyard/sims/verilator/generated-src/chipyard.harness.TestHarness.VtSingleCPUV2VerilatorConfig/gen-collateral/VtCPUAdapterV2.sv`**
   - Tận dụng 3 thanh ghi 64-bit đã có sẵn:
     - `totalAccessCnt`: tăng +1 mỗi chu kỳ có `coreReqValid` (Load/Store/PTW từ CVA6).
     - `cacheMissCnt`: tăng +1 mỗi chu kỳ có xung `io_mem_perf_acquire` từ D-Cache.
     - `stallCycleCnt`: tăng +1 mỗi chu kỳ `coreReqValid && !io_mem_req_ready` (CPU bị stall chờ D-Cache).
   - Thêm `stats_enable` và `stats_ctrl_s1`:
     - Bắt Store tại cổng `uSt` (nằm **trước** D-Cache nên nhận lệnh ngay lập tức, không bị trễ do cache write-back).
     - Khi địa chỉ Store (S0) là `40'h0080001038`, chu kỳ tiếp theo (S1) đọc `_uSt_io_mem_s1_data_data[0]`:
       - `= 1`: bật `stats_enable <= 1` và reset 3 bộ đếm về `0`.
       - `= 0`: tắt `stats_enable <= 0` (đóng băng số liệu trước khi `tohost_exit()` flush cache).
   - Xuất ra 3 output mới: `io_perf_access[63:0]`, `io_perf_miss[63:0]`, `io_perf_stall[63:0]`.

2. **Nối dây qua các tầng trung gian (chỉ thêm 3 output `[63:0]`):**
   - `VtCPUTile.sv` (`perf_l1d_access`, `perf_l1d_miss`, `perf_l1d_stall`)
   - `TilePRCIDomain.sv`
   - `DigitalTop.sv`
   - `ChipTop.sv`

3. **`/data/namcv10/chipyard/fpga/chip_top_zcu102_wrapper.sv`**
   - Nối `perf_l1d_access`, `perf_l1d_miss`, `perf_l1d_stall` từ `chiptop_inst`.
   - Thêm mạch `wr_beat_addr` / `cur_w_addr` theo dõi địa chỉ từng beat ghi trên bus AXI4.
   - `axi_wdata_mux` thay thế dữ liệu ghi ra `zynq_ps_inst.mem_axi4_0_wdata` tại đúng 3 địa chỉ:
     - `0x80001020` -> `perf_l1d_access`
     - `0x80001028` -> `perf_l1d_miss`
     - `0x80001030` -> `perf_l1d_stall`

4. **`/data/namcv10/Cache/fpga/benchmarks/syscalls_fpga.c`**
   - Trong `setStats(int enable)`: ghi `*(volatile uint64_t *)0x80001038UL = enable;` kèm `fence`.
   - Trong `tohost_exit()`: ghi `mbox[4] = 0; mbox[5] = 0; mbox[6] = 0;` để đánh dấu dirty và flush toàn bộ cache line `0x80001000..0x8000103F` ra DDR4.

5. **`/data/namcv10/Cache/fpga/sim_xsim/tb_chip_top_zcu102_wrapper.sv`**
   - In thêm `l1d_access[0x80001020]`, `l1d_miss[0x80001028]`, `l1d_stall[0x80001030]` khi mô phỏng `xsim` kết thúc.

---

## 3. Bảng địa chỉ Mailbox DDR4 để đọc trên `xsdb`

| Địa chỉ vật lý | Chỉ số `mbox[]` | Ý nghĩa |
| :--- | :--- | :--- |
| `0x80001000` | `mbox[0]` | `tohost` (`0x1` = PASS) |
| `0x80001010` | `mbox[2]` | `mcycle` (số chu kỳ chạy trong `setStats`) |
| `0x80001018` | `mbox[3]` | `minstret` (số lệnh thực thi trong `setStats`) |
| `0x80001020` | `mbox[4]` | `Total L1 D$ Accesses` (`perf_l1d_access`) |
| `0x80001028` | `mbox[5]` | `Cache Misses` (`perf_l1d_miss`) |
| `0x80001030` | `mbox[6]` | `Pipeline Stall Cycles` (`perf_l1d_stall`) |

*(Ghi chú: `0x80001038` là địa chỉ điều khiển `setStats` bắt ở `VtCPUAdapterV2.sv`).*

---

## 4. Các bước kiểm tra & build lại Bitstream

1. **Biên dịch lại các file benchmark `.bin`** (để nạp thay đổi trong `syscalls_fpga.c`).
2. **Test nhanh trên `xsim` (không cần board) cho Baseline:**
   ```bash
   /tools/Xilinx/Vivado/2024.2/bin/vivado -mode batch -source /data/namcv10/Cache/fpga/synth_only_baseline.tcl
   bash /data/namcv10/Cache/fpga/run_xsim_trace.sh baseline /data/namcv10/Cache/fpga/benchmarks/vvadd_fpga.bin
   ```
3. **Build lại Bitstream khi `xsim` đã pass:**
   - Baseline: `/tools/Xilinx/Vivado/2024.2/bin/vivado -mode batch -source /data/namcv10/Cache/fpga/rebuild_baseline_fast.tcl`
   - Custom Cache: `/tools/Xilinx/Vivado/2024.2/bin/vivado -mode batch -source /data/namcv10/Cache/fpga/rebuild_custom_fast.tcl`
