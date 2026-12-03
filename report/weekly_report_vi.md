# BÁO CÁO TIẾN ĐỘ KỸ THUẬT: ĐÁNH GIÁ CUSTOM L1 D-CACHE (BASELINE VS. HIỆN TẠI) & CHUẨN BỊ FPGA ZCU102

| Hạng mục | Chi tiết |
| --- | --- |
| **Tác giả** | Cao Văn Nam (`namcv10`) |
| **Dự án** | Custom Non-Blocking L1 D-Cache (`phase6_step3`) |
| **Kiến trúc mục tiêu** | Lõi CVA6 Scalar + Hệ thống Chipyard SoC (`VtCPUTile`) |
| **Cấu hình Iso-Spec** | 32 KiB, 8-Way Set-Associative, 64B Cache Line, 8 MSHRs |
| **Nền tảng kiểm thử** | Mô phỏng Verilator (ISO-Spec) & Chuẩn bị Bitstream Xilinx ZCU102 (`xczu9eg-ffvb1156-2-e`) |

---

## TÓM TẮT ĐIỂM NHẤN

- **Hiệu năng tổng thể vượt Baseline trên cả 2 benchmark lõi:**
  Ở chế độ mô phỏng Verilator đồng cấu hình (iso-spec), Custom L1 D-Cache hiện tại (`phase6_step3`) đạt tổng số cycle thấp hơn và IPC cao hơn `NonBlockingDCache` gốc của Chipyard trên cả `dhrystone` (**giảm 3.10% cycles**, **tăng 3.20% IPC**) và `mm` (**giảm 1.17% cycles**, **tăng 1.18% IPC**).
- **Giảm mạnh Miss và Stall trên tác vụ nặng bộ nhớ (`mm`):**
  Trên bài toán nhân ma trận (`mm`), Custom Cache giảm **20.23%** số lần cache miss (`341` -> `272`), cắt giảm **37.38%** số chu kỳ pipeline stall (`1,755` -> `1,099`) và giảm **21.49%** miss penalty trung bình (`5.1466` -> `4.0404` cycles).
- **Điểm còn hạn chế trên tác vụ nặng điều khiển (`dhrystone`):**
  Dù tổng cycles và IPC thắng Baseline, hiệu quả xử lý từng miss trên `dhrystone` vẫn còn thua nhẹ ở chỉ số miss penalty trung bình (`4.4773` vs `4.2391` cycles), pipeline stall (`197` vs `195`), AMAT (`1.0012` vs `1.0010` cycles) và thời gian mô phỏng Verilator (`118.45s` vs `103.85s`).
- **Sẵn sàng 2 Bitstream cho thử nghiệm thực tế trên ZCU102:**
  Đã build hoàn chỉnh cả `vtcpu_baseline_zcu102.bit` và `vtcpu_custom_cache_zcu102_directboot.bit` (đã vá BootROM ECO nhảy thẳng `0x80000000`), đóng gói cùng 7 benchmark RISC-V vào `ws2_bringup_bundle.tar.gz` (9.7 MB) để mang sang WS2 chạy trên board thật.

---

## MỤC 1: ĐỐI CHIẾU SỐ LIỆU ISO-SPEC (BẰNG CHỨNG TỪ FILE CSV)

Toàn bộ số liệu dưới đây được trích xuất trực tiếp từ các file CSV kết quả mô phỏng Verilator (`baseline` vs `phase6_step3`) với cùng số lượng lệnh thực thi (`minstret`).

### 1.1. Benchmark Dhrystone (`dhrystone_summary.csv`)

| Chỉ số | Baseline (`NonBlockingDCache`) | Hiện tại (`phase6_step3`) | Chênh lệch | Đánh giá |
| --- | :---: | :---: | :---: | :--- |
| **Trạng thái** | `COMPLETED` | `COMPLETED` | — | Đạt |
| **Số lệnh (`minstret`)** | `213,024` | `213,024` | `0` | Đồng nhất |
| **Số chu kỳ (`mcycle`)** | `289,919` | **`280,928`** | `-8,991` (**-3.10%**) | **Tốt hơn** |
| **IPC** | `0.7348` | **`0.7583`** | `+0.0235` (**+3.20%**) | **Tốt hơn** |
| **CPI** | `1.3609` | **`1.3188`** | `-0.0421` | **Tốt hơn** |
| **Tổng truy cập L1 D$** | `187,103` | **`169,064`** | `-18,039` (-9.64%) | Ít truy cập thừa hơn |
| **Cache Hits** | `187,057` | `169,020` | `-18,037` | — |
| **Cache Misses** | `46` | **`44`** | `-2` (-4.35%) | **Tốt hơn** |
| **Miss Rate (%)** | `0.0246%` | `0.0260%` | `+0.0014%` | Cao hơn nhẹ (do mẫu số giảm) |
| **Pipeline Stall Cycles** | `195` | `197` | `+2` (+1.03%) | **Thua Baseline** |
| **Avg Miss Penalty (cyc)** | `4.2391` | `4.4773` | `+0.2382` (+5.62%) | **Thua Baseline** |
| **AMAT (cycles)** | `1.0010` | `1.0012` | `+0.0002` | **Thua Baseline** |
| **Verilator Walltime (s)** | `103.85` | `118.45` | `+14.60` (+14.06%) | **Mô phỏng chậm hơn** |

### 1.2. Benchmark Matrix Multiply — `mm` (`mm_summary.csv`)

| Chỉ số | Baseline (`NonBlockingDCache`) | Hiện tại (`phase6_step3`) | Chênh lệch | Đánh giá |
| --- | :---: | :---: | :---: | :--- |
| **Trạng thái** | `COMPLETED` | `COMPLETED` | — | Đạt |
| **Số lệnh (`minstret`)** | `24,428` | `24,428` | `0` | Đồng nhất |
| **Số chu kỳ (`mcycle`)** | `44,167` | **`43,651`** | `-516` (**-1.17%**) | **Tốt hơn** |
| **IPC** | `0.5531` | **`0.5596`** | `+0.0065` (**+1.18%**) | **Tốt hơn** |
| **CPI** | `1.8080` | **`1.7869`** | `-0.0211` | **Tốt hơn** |
| **Tổng truy cập L1 D$** | `328,156` | **`319,814`** | `-8,342` (-2.54%) | Ít truy cập thừa hơn |
| **Cache Hits** | `327,815` | `319,542` | `-8,273` | — |
| **Cache Misses** | `341` | **`272`** | `-69` (**-20.23%**) | **Tốt hơn rõ rệt** |
| **Miss Rate (%)** | `0.1039%` | **`0.0850%`** | `-0.0189%` | **Tốt hơn** |
| **Pipeline Stall Cycles** | `1,755` | **`1,099`** | `-656` (**-37.38%**) | **Tốt hơn rõ rệt** |
| **Avg Miss Penalty (cyc)** | `5.1466` | **`4.0404`** | `-1.1062` (-21.49%) | **Tốt hơn rõ rệt** |
| **AMAT (cycles)** | `1.0053` | **`1.0034`** | `-0.0019` | **Tốt hơn** |
| **Verilator Walltime (s)** | `171.71` | **`128.29`** | `-43.42` (-25.29%) | **Mô phỏng nhanh hơn** |

---

## MỤC 2: TRẠNG THÁI CHUẨN BỊ PHẦN CỨNG FPGA ZCU102

| Hạng mục | File / Artifact | Trạng thái | Chi tiết |
| --- | --- | :---: | --- |
| **Bitstream Custom Cache** | `vtcpu_custom_cache_zcu102_directboot.bit` | **SẴN SÀNG** | 26 MB; đã vá BootROM ECO (67 LUT6) để nhảy thẳng vào DDR4 `0x80000000`. |
| **Bitstream Baseline** | `vtcpu_baseline_zcu102.bit` | **SẴN SÀNG** | 26 MB; build từ `NonBlockingDCache.sv` gốc (tắt `USE_CUSTOM_CACHE`). *(Cần vá thêm BootROM ECO nếu bản Baseline cũng bị kẹt `wfi` trên board).* |
| **Gói Bring-up WS2** | `ws2_bringup_bundle.tar.gz` | **SẴN SÀNG** | 9.7 MB; gồm 2 bitstream, `psu_init.tcl`, `bringup_custom_cache_zcu102.tcl`, `run_bringup.sh` và 7 benchmark (`dhrystone`, `mm`, `median`, `multiply`, `qsort`, `towers`, `vvadd`). |
| **Đo đạc trên Board thật** | ZCU102 Hardware Run | **CHỜ CHẠY** | Chờ chạy thực nghiệm trên WS2 để thu số liệu cycle/IPC thật với DDR4 MIG. |

---

## MỤC 3: KẾT LUẬN & VIỆC CẦN LÀM TIẾP

1. **Kết luận tổng quan (trên mô phỏng):**
   Custom L1 D-Cache (`phase6_step3`) đã **vượt qua Rocket `NonBlockingDCache` baseline về tổng chu kỳ chạy và IPC** trên cả `dhrystone` (+3.20% IPC) và `mm` (+1.18% IPC). Điểm mạnh nhất thể hiện ở tác vụ nhiều truy cập bộ nhớ (`mm`), nơi số lần miss giảm **20.23%** và stall giảm **37.38%**. Tuy nhiên, trên tác vụ ít miss như `dhrystone`, chi phí xử lý mỗi miss (`4.4773` vs `4.2391` cycles) và tổng stall (`197` vs `195`) vẫn nhỉnh hơn Baseline một chút.
2. **Kế hoạch tiếp theo:**
   - **Bring-up trên ZCU102 (WS2):** Chạy thực nghiệm `dhrystone`, `mm` và 5 bài benchmark còn lại trên cả 2 bitstream để xác thực hiệu năng với DDR4 thật.
   - **Vá DirectBoot cho Baseline (nếu cần):** Nếu bitstream Baseline bị kẹt tại BootROM `0x10034` (`wfi`) khi test trên WS2, chạy thêm script ECO từ `routed.dcp` (~30 giây) để xuất `vtcpu_baseline_zcu102_directboot.bit`.
   - **Hoàn thiện bộ 7 benchmark trên Verilator:** Chạy bổ sung `phase6_step3` cho `median`, `multiply`, `qsort`, `towers`, `vvadd` để có bảng so sánh đầy đủ trên toàn bộ suite.
