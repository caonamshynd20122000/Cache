# Nhật ký Cập nhật: Chuẩn hóa Bộ đếm Access & Benchmark > 32 KB (2026-11-17)

Mục tiêu: Chuẩn hóa phép đo **Hit/Miss Rate, Miss Penalty & AMAT** cho L1 D-Cache (32 KB, 8-Way, 64B/line) trên cả Baseline (`NonBlockingDCache`) và Custom Cache (`l1_dcache_wrapper`).

---

## 1. Sửa Bộ đếm `totalAccessCnt` trong RTL
- **File sửa**: `/data/namcv10/chipyard/sims/verilator/generated-src/chipyard.harness.TestHarness.VtSingleCPUV2VerilatorConfig/gen-collateral/VtCPUAdapterV2.sv` (dòng 189)
- **Thay đổi**:
  - Trước: `if (coreReqValid) totalAccessCnt <= totalAccessCnt + 64'h1;` (đếm theo chu kỳ giữ request khi stall → làm phình mẫu số).
  - Sau: `if (io_mem_req_valid & io_mem_req_ready) totalAccessCnt <= totalAccessCnt + 64'h1;` (đếm đúng số giao dịch Load/Store/PTW/AMO thực sự bắt tay đi vào D-Cache ở cổng S0 khi `stats_enable == 1`).
- Giữ nguyên: `cacheMissCnt` (`io_mem_perf_acquire`), `stallCycleCnt` (`coreReqValid & ~io_mem_req_ready`), cơ chế bật/tắt `stats_enable` tại địa chỉ `0x80001038`, và `axi_wdata_mux` tại `0x80001020..0x80001030` trong `chip_top_zcu102_wrapper.sv`.

---

## 2. Cập nhật & Bổ sung Benchmark > 32 KB
Tất cả dùng chung `Cache/fpga/benchmarks/syscalls_fpga.c` và `Cache/fpga/benchmarks/test_fpga.ld`, mảng lớn đặt ở vùng `static` (`.bss`) để tránh giới hạn stack 128 KB (`STKSHIFT 17` trong `crt.S`) và giữ file `.bin` nhỏ (~11 KB).

| Benchmark | Source mới | Tập dữ liệu (`.bss`) | Mục đích đo |
| :--- | :--- | :--- | :--- |
| `mm_fpga.bin` | `benchmarks/src/mm_fpga_main.c` | `24x25` double | Sửa lỗi ra `0` bằng cách bọc `setStats(1)`/`setStats(0)` quanh vòng nhân ma trận `mm()`. |
| `vvadd_large_fpga.bin` | `benchmarks/src/vvadd_large_main.c` | `3 x 16384 double` (**384 KB**, `.bss = 393,252B`) | Quét tuần tự tràn L1 32 KB liên tục (~12x L1). |
| `mm_large_fpga.bin` | `benchmarks/src/mm_large_main.c` | `3 x 64x64 double` (**96 KB**, `.bss = 98,340B`) | Tạo Capacity & Conflict Miss dày đặc (3x L1). |
| `qsort_large_fpga.bin` | `benchmarks/src/qsort_large_main.c` | `8192 x int64_t` (**64 KB**, `.bss = 65,572B`) | Truy cập ngẫu nhiên tràn L1 (2x L1), kiểm chứng cả thứ tự tăng dần lẫn XOR/Sum bất biến. |

- **Script build**: Đã cập nhật `/data/namcv10/Cache/fpga/build_fpga_benchmarks.sh` và chạy biên dịch xong toàn bộ **10 bài `*_fpga.{riscv,bin}`** (0 lỗi).

---

## 3. Tối ưu Script Build Bitstream chống Thrashing
- **File**: `/data/namcv10/Cache/fpga/rebuild_custom_fast.tcl` (và `/data/namcv10/Cache/fpga/rebuild_baseline_fast.tcl` trước đó).
- Chỉnh đồng bộ `set_param general.maxThreads 2` và `launch_runs impl_1 -to_step write_bitstream -jobs 2` để tránh tràn RAM/swap khi tổng hợp.

---

## 4. Các bước tiếp theo cần chạy (Chờ lệnh xác nhận)
1. **Kiểm chứng `xsim` cho Baseline** (trước khi build cả 2 bitstream):
   ```bash
   /tools/Xilinx/Vivado/2024.2/bin/vivado -mode batch -source /data/namcv10/Cache/fpga/synth_only_baseline.tcl
   bash /data/namcv10/Cache/fpga/run_xsim_trace.sh baseline /data/namcv10/Cache/fpga/benchmarks/vvadd_fpga.bin
   bash /data/namcv10/Cache/fpga/run_xsim_trace.sh baseline /data/namcv10/Cache/fpga/benchmarks/mm_fpga.bin 100000
   ```
   *(Với các bài `_large_fpga.bin`, nên kiểm tra bằng Verilator hoặc tăng `max_cycles` trên `xsim`).*
2. **Build lại cả 2 Bitstream**:
   ```bash
   /tools/Xilinx/Vivado/2024.2/bin/vivado -mode batch -source /data/namcv10/Cache/fpga/rebuild_baseline_fast.tcl
   /tools/Xilinx/Vivado/2024.2/bin/vivado -mode batch -source /data/namcv10/Cache/fpga/rebuild_custom_fast.tcl
   ```
3. **Đóng gói gửi sang WS1/`claude` (board `210308A65523`)**:
   ```bash
   bash /data/namcv10/Cache/fpga/pack_baseline.sh
   bash /data/namcv10/Cache/fpga/pack_custom.sh
   ```
   *(Lưu ý trên `claude`: cập nhật `run_test.sh` để thêm `vvadd_large_fpga.bin`, `mm_large_fpga.bin`, `qsort_large_fpga.bin` và tăng thời gian chờ `after` lên >= `3000–5000 ms` cho các bài lớn).*
