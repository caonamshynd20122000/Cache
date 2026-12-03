# Nhật Ký Quá Trình Tích Hợp & Đánh Giá Hiệu Năng VtCPU - Custom Cache

Tài liệu này ghi lại toàn bộ yêu cầu của người dùng và các phản hồi/giải thích tương ứng bằng tiếng Việt.

---

## Mục 1: Lưu phiên làm việc (Session)
- **Yêu cầu của người dùng:**
  - Yêu cầu lưu phiên làm việc hiện tại với tên "Cache".
  - Phản hồi thắc mắc tại sao xử lý lâu khi chỉ cần lưu phiên.
- **Phản hồi của AI:**
  - Đã cập nhật và lưu tên phiên làm việc thành `Cache` trong cơ sở dữ liệu `conversation_summaries.db`.
  - Giải thích cơ chế tự động lưu liên tục của Antigravity CLI và hướng dẫn sử dụng lệnh `/rename Cache` hoặc `/resume` (`F2`) để quản lý phiên làm việc.

---

## Mục 2: Tổng quan dự án và nguồn tham khảo Cache
- **Yêu cầu của người dùng:**
  - Dự án sử dụng VtCPU chạy trên Chipyard làm baseline để so sánh với cache tự thiết kế (custom cache). Sau đó sẽ tích hợp custom cache thay thế cho cache của VtCPU.
  - Cung cấp thông tin hai kiến trúc tham khảo:
    1. **VX Cache** tại thư mục `/Cache_Full/rtl`
    2. **HuanCun Cache** tại tệp `all_Huancun.txt`
- **Phản hồi của AI:**
  - Xác nhận kiến trúc tổng thể:
    - Baseline: VtCPU (lõi CVA6 siêu vô hướng) + bộ chuyển đổi `VtCPUAdapterV2` kết nối L1 NonBlockingDCache của Rocket qua giao thức TileLink.
    - Custom Cache: Kết hợp kiến trúc đa bank, MSHR, bộ xử lý AMO từ VX Cache cùng chuẩn giao thức bộ nhớ TileLink A/B/C/D/E từ HuanCun (XiangShan).
    - Mục tiêu: Thay thế L1 D$ của VtCPU bằng custom cache và đối chuẩn hiệu năng.

---

## Mục 3: Tích hợp VtCPU vào Chipyard làm Baseline & Yêu cầu thực thi
- **Yêu cầu của người dùng:**
  1. Tạo script tích hợp VtCPU vào Chipyard qua symlink để làm baseline.
  2. Quy tắc bắt buộc: AI chỉ viết code/script và giải thích; cung cấp script để người dùng tự chạy thủ công trên terminal, AI tuyệt đối không chạy lệnh/tác vụ nền.
  3. Đánh giá hiệu năng: Ngoài các thông số mặc định (chu kỳ, số lệnh, IPC), cần thu thập và tính toán các chỉ số bộ nhớ chuyên sâu: Miss Rate (tỉ lệ trượt), AMAT (Average Memory Access Time), thời gian trễ trung bình, v.v.
  4. Ghi chép nhật ký: Ghi lại đầy đủ mọi câu hỏi và câu trả lời bằng tiếng Việt vào tệp tài liệu, không in tiếng Việt ra màn hình terminal (terminal vẫn giao tiếp bằng tiếng Anh).
  5. Trình bày các bước tổng thể và bước tiếp theo.
- **Phản hồi của AI:**
  - Tiếp nhận và xác nhận tuân thủ toàn bộ các nguyên tắc (không chạy ngầm, chuẩn bị script cho người dùng chạy thủ công, duy trì nhật ký tiếng Việt).
  - Trình bày kế hoạch tổng thể 4 giai đoạn và đề xuất bước tiếp theo: Cung cấp script tích hợp symlink và kiểm tra môi trường Chipyard.


---

## Mục 4: Tổ chức thư mục tài liệu & Đổi tên nhật ký
- **Yêu cầu của người dùng:**
  - Tạo thư mục `docs/flow` trong `/data/namcv10/LPU`.
  - Di chuyển tệp `nhat_ky_tich_hop.md` vào thư mục này và đổi tên sang tiếng Anh.
- **Phản hồi của AI:**
  - Đã tạo thư mục `/data/namcv10/LPU/docs/flow`.
  - Đã di chuyển và đổi tên tệp thành `/data/namcv10/LPU/docs/flow/integration_flow_log.md`.
  - Tiếp tục duy trì nội dung ghi nhận chi tiết bằng tiếng Việt theo yêu cầu.


---

## Mục 5: Di chuyển tệp nhật ký sang /data/namcv10/Cache/docs/flow
- **Yêu cầu của người dùng:**
  - Xóa tệp `integration_flow_log.md` trong `/data/namcv10/LPU`.
  - Tạo thư mục `docs/flow` trong `/data/namcv10/Cache` và đặt tệp vào đây.
- **Phản hồi của AI:**
  - Đã tạo thư mục `/data/namcv10/Cache/docs/flow`.
  - Đã chuyển tệp nhật ký sang `/data/namcv10/Cache/docs/flow/integration_flow_log.md`.
  - Đã xóa tệp cũ trong `/data/namcv10/LPU/docs/flow`.
  - Tiếp tục duy trì tài liệu chi tiết tại vị trí mới này.


---

## Mục 6: Khởi tạo thư mục compare & Tạo Script Bước 1 Tích hợp VtCPU vào Chipyard
- **Yêu cầu của người dùng:**
  - Tạo thư mục `compare` trong `/data/namcv10/Cache`.
  - Bắt đầu tích hợp VtCPU vào Chipyard từng bước một. Cung cấp script đầu tiên để người dùng tự chạy.
- **Phản hồi của AI:**
  - Đã tạo thư mục `/data/namcv10/Cache/compare`.
  - Đã viết script tích hợp bước 1 tại tệp: `/data/namcv10/Cache/compare/step1_integrate_vtcpu.sh`.
  - Nội dung script thực hiện:
    1. Kiểm tra sự tồn tại của thư mục Chipyard và VtCPU.
    2. Cập nhật liên kết mềm (symlink) `generators/VtCPU` trong Chipyard trỏ chính xác về `/data/namcv10/Cache/VtCPU`.
    3. Xác nhận và đồng bộ mã nguồn CVA6 RTL trong thư mục tài nguyên của VtCPU.
    4. Kiểm tra tệp SystemVerilog đã tiền xử lý (`VtCPU.preprocessed.sv`).
    5. Kiểm tra cấu hình liên kết trong tệp `build.sbt` của Chipyard.
  - Cung cấp hướng dẫn chạy thủ công trên terminal để người dùng tự thực thi và xác nhận kết quả trước khi sang bước kiểm tra biên dịch SBT.


---

## Mục 7: Hoàn thành Bước 1 & Khởi tạo Script Bước 2 Biên dịch Baseline Simulator
- **Yêu cầu của người dùng:**
  - Báo cáo kết quả chạy thành công script Bước 1 (`step1_integrate_vtcpu.sh`).
  - Yêu cầu bước tiếp theo ("Next step").
- **Phản hồi của AI:**
  - Ghi nhận kết quả Bước 1: Liên kết mềm `generators/VtCPU` đã trỏ đúng vào `/data/namcv10/Cache/VtCPU`, CVA6 submodule đã sẵn sàng, và `build.sbt` đã liên kết thành công.
  - Phân tích cấu hình baseline: Lựa chọn cấu hình chuẩn `VtSingleCPUV2VerilatorConfig` (1 lõi VtCPU + L1 NonBlockingDCache V2 với 8 MSHR) để đánh giá đặc tính cache chính xác nhất.
  - Tạo script biên dịch Bước 2 tại: `/data/namcv10/Cache/compare/step2_build_baseline.sh`.
  - Nội dung script Bước 2:
    1. Kích hoạt môi trường Conda (`/data/namcv10/chipyard/.conda-env`) và nạp `env.sh` của Chipyard.
    2. Chuyển vào thư mục `sims/verilator` và gọi `make CONFIG=VtSingleCPUV2VerilatorConfig` với số luồng CPU tối đa.
    3. Kiểm tra tệp thực thi mô phỏng sinh ra (`simulator-chipyard.harness-VtSingleCPUV2VerilatorConfig`).
  - Cung cấp hướng dẫn người dùng chạy thủ công lệnh trên terminal.


---

## Mục 8: Xử lý lỗi môi trường Conda trong Bước 2 (step2_build_baseline.sh)
- **Yêu cầu của người dùng:**
  - Báo lỗi khi chạy `step2_build_baseline.sh`: `::ERROR:: you must have conda in your environment first`.
- **Phân tích nguyên nhân:**
  - Lệnh `type conda` trong `env.sh` của Chipyard thất bại do phiên làm việc subshell bash không tự động nhận hàm conda nếu đường dẫn cài đặt chưa được đưa vào `PATH` hoặc chưa nạp `conda.sh`.
  - Trên hệ thống, Conda được cài đặt tại `/data/namcv10/miniforge3` và `/home/namcv10/miniforge3`.
- **Phản hồi của AI & Biện pháp khắc phục:**
  - Đã cập nhật tệp `/data/namcv10/Cache/compare/step2_build_baseline.sh`:
    1. Quét tìm và nạp `conda.sh` từ các đường dẫn cài đặt `/data/namcv10/miniforge3`, `/home/namcv10/miniforge3` và thêm `bin/` vào `PATH`.
    2. Nạp `env.sh` để kích hoạt môi trường ảo `/data/namcv10/chipyard/.conda-env`.
    3. In rõ thông tin phiên bản Conda, Python và Verilator để xác minh môi trường trước khi chạy biên dịch.
  - Hướng dẫn người dùng chạy lại script trên terminal.


---

## Mục 9: Khắc phục lỗi "RISCV: unbound variable" khi chạy trong Container
- **Yêu cầu của người dùng:**
  - Báo lỗi khi chạy script: `/data/namcv10/chipyard/.conda-env/etc/conda/activate.d/activate-riscv-tools.sh: line 65: RISCV: unbound variable`.
  - Người dùng lưu ý: Đang chạy trong môi trường Container.
- **Phân tích nguyên nhân:**
  - Tùy chọn `set -u` (nounset) trong bash coi việc truy xuất biến chưa khai báo là lỗi chí mạng. Các script kích hoạt của conda (`activate-riscv-tools.sh`) kiểm tra giá trị cũ của `$RISCV` bằng `eval`, do đó khi `$RISCV` chưa được định nghĩa trước, lệnh sẽ bị dừng lập tức.
- **Phản hồi của AI & Biện pháp khắc phục:**
  - Đã cập nhật tệp `/data/namcv10/Cache/compare/step2_build_baseline.sh`:
    1. Bỏ cờ `-u` (dùng `set +u`) trong quá trình nạp conda và `env.sh` để phù hợp với môi trường container và các script hook của conda.
    2. Giữ nguyên kiểm tra thoát lỗi khi có lệnh thất bại (`set -eo pipefail`).
  - Hướng dẫn người dùng chạy lại script Bước 2.


---

## Mục 10: Biên dịch thành công Baseline Simulator & Tạo Script Bước 3 Đo đạc hiệu năng (AMAT, Miss Rate)
- **Yêu cầu của người dùng:**
  - Báo cáo hoàn thành Bước 2 thành công rực rỡ: Tệp thực thi mô phỏng Verilator đã được tạo tại `/data/namcv10/chipyard/sims/verilator/simulator-chipyard.harness-VtSingleCPUV2VerilatorConfig` (Kích thước 12MB).
  - Yêu cầu thực hiện bước tiếp theo để chạy benchmark và thu thập các chỉ số Miss Rate, AMAT.
- **Phản hồi của AI:**
  - Phân tích cơ chế thu thập chỉ số phần cứng có sẵn trong `VtCPUAdapterV2.scala`:
    - Bộ đếm truy cập lõi: `coreReqValid` -> `totalAccessCnt`.
    - Bộ đếm trượt cache: `io.mem.perf.acquire` -> `cacheMissCnt`.
    - Bộ đếm chu kỳ nghẽn: `coreReqValid && !io.mem.req.ready` -> `stallCycleCnt`.
    - Khối `PerfFileWriter` ghi trực tiếp ra tệp `perf_results.txt` khi kết thúc mô phỏng.
  - Xây dựng công thức tính toán AMAT:
    $$\text{Miss Rate} = \frac{\text{Cache Misses}}{\text{Total Accesses}} \times 100\%$$
    $$\text{Average Miss Penalty} = \frac{\text{Stall Cycles}}{\text{Cache Misses}}$$
    $$\text{AMAT} = \text{Hit Latency (1 chu kỳ)} + (\text{Miss Rate} \times \text{Average Miss Penalty})$$
  - Đã tạo script Bước 3 tại: `/data/namcv10/Cache/compare/step3_run_baseline_metrics.sh`.
  - Hướng dẫn người dùng chạy thử nghiệm với benchmark tiêu chuẩn (ví dụ `dhrystone` hoặc `mm`) và kiểm tra báo cáo định dạng bảng/CSV.


---

## Mục 11: Cập nhật kịch bản in đầy đủ tham số cơ bản và nâng cao
- **Yêu cầu của người dùng:**
  - Yêu cầu cấu trúc hiển thị kết quả kiểm thử: Phải in ra đầy đủ các thông số cơ bản (default parameters) của bài test trước, sau đó mới bổ sung các thông số mở rộng (miss rate, AMAT, stalls), tuyệt đối không được lược bỏ các thông số cơ bản.
- **Phản hồi của AI & Cập nhật kịch bản:**
  - Đã cập nhật tệp `/data/namcv10/Cache/compare/step3_run_baseline_metrics.sh` chia thành 3 phần rõ ràng:
    1. **SECTION 1: BENCHMARK APPLICATION OUTPUT**: Giữ nguyên toàn bộ đầu ra từ ứng dụng test (ví dụ với Dhrystone: thời gian microsecond, Dhrystones/second, flops, thông số ma trận với mm,...).
    2. **SECTION 2: STANDARD PERFORMANCE METRICS**: Các thông số kiến trúc cơ bản gồm:
       - Tên bài test và trạng thái hoàn thành (PASSED/FAILED).
       - Tổng số lệnh đã thực thi xong (`minstret` / retired instructions).
       - Số chu kỳ thực thi của ứng dụng (`mcycle`) và tổng chu kỳ mô phỏng (`simulation cycles`).
       - Chỉ số cơ bản: **IPC** (Instructions Per Cycle), **CPI** (Cycles Per Instruction).
       - Thời gian thực thi phần mềm Verilator (`walltime`) và tốc độ mô phỏng (`simulation speed`).
    3. **SECTION 3: EXTENDED MEMORY & CACHE METRICS**: Các thông số bổ sung theo yêu cầu chuyên sâu về bộ nhớ cache:
       - Tổng số lượt truy cập L1 D-Cache (`Total Accesses`).
       - Số lượt trúng (`Hits`) và tỉ lệ trúng (`Hit Rate %`).
       - Số lượt trượt (`Misses`) và tỉ lệ trượt (`Miss Rate %`).
       - Số chu kỳ đường ống bị treo do chờ bộ nhớ (`Memory Pipeline Stall Cycles`).
       - Độ trễ khi hit chuẩn của L1 (`L1 Hit Latency`).
       - Mức phạt trượt trung bình (`Average Miss Penalty`).
       - **AMAT** (Thời gian truy cập bộ nhớ trung bình - Average Memory Access Time).
    4. Tự động lưu tất cả thông số trên ra tệp CSV để đối chiếu với cache tự thiết kế.


---

## Mục 12: Khắc phục lỗi tham số HTIF emulator (+permissive) trong Step 3
- **Yêu cầu của người dùng:**
  - Nhắc nhở quy tắc: Cho phép AI tự động chạy các lệnh trong quá trình viết code/cấu hình/kiểm tra, nhưng các script chạy kết quả thực tế phải để người dùng tự chạy thủ công (không tự ý chạy nền).
  - Báo lỗi khi chạy `step3_run_baseline_metrics.sh`: Quá trình mô phỏng ném ngoại lệ: `terminate called after throwing an instance of 'std::runtime_error' what(): could not open +max-cycles=20000000`.
- **Phân tích nguyên nhân:**
  - Bộ mô phỏng Verilator của Chipyard sử dụng giao tiếp host HTIF (Host-Target Interface). HTIF mặc định phân tích các tham số bắt đầu bằng dấu `+` như là tên tệp nhị phân cần tải nếu chúng không nằm giữa cờ `+permissive` và `+permissive-off`. Do đó, tham số `+max-cycles=20000000` bị hiểu nhầm là tên tệp ELF cần mở.
- **Phản hồi của AI & Cập nhật kịch bản:**
  - Đã cập nhật tệp `/data/namcv10/Cache/compare/step3_run_baseline_metrics.sh`:
    - Chỉnh sửa cú pháp gọi trình mô phỏng chuẩn của Chipyard:
      ```bash
      "${SIMULATOR}" +permissive +max-cycles=20000000 +permissive-off "${BINARY}"
      ```
  - Tuân thủ nguyên tắc: Không tự động chạy lệnh mô phỏng này mà để người dùng tự kích hoạt.


---

## Mục 13: Phân tích và Giải thích Chi tiết Kết quả Chạy Baseline (Dhrystone & Matrix Multiplication)
- **Yêu cầu của người dùng:**
  - Người dùng dán kết quả khi chạy lệnh `step3_run_baseline_metrics.sh` cho `dhrystone` và `mm`.
  - Yêu cầu giải thích ý nghĩa các kết quả thu được.
- **Phân tích kết quả từ phần cứng & mô phỏng:**
  1. **Với bài kiểm thử Dhrystone:**
     - Mô phỏng hoàn tất thành công trong 103.85 giây (289,919 chu kỳ CPU).
     - **Tốc độ thực thi chuẩn**:
       - `minstret` = 213,024 lệnh đã hoàn thành.
       - `mcycle` = 289,919 chu kỳ.
       - `IPC` = 213,024 / 289,919 = **0.7348** (Lõi siêu vô hướng CVA6 đạt hiệu suất ~0.73 lệnh/chu kỳ trên Dhrystone).
       - Tần số mô phỏng giả lập đạt 1,724 Dhrystones/giây (579 µs cho mỗi vòng lặp).
     - **Chỉ số bộ nhớ Cache (phần cứng dump từ `PerfFileWriter`):**
       - Tổng số truy cập bộ nhớ (`Total Accesses`): **187,103** lượt truy cập D-Cache.
       - Số lượt trượt (`Cache Misses`): **46** lần.
       - Số chu kỳ đường ống bị treo (`Stall Cycles`): **195** chu kỳ.
       - **Miss Rate (Tỉ lệ trượt)**: 46 / 187,103 = **0.0246%** (Rất thấp do Dhrystone có tập dữ liệu nhỏ gọn nằm gọn trong 16KB/32KB L1 D$).
       - **Average Miss Penalty**: 195 / 46 = **4.24 chu kỳ** (Nhờ hàng đợi MSHR của NonBlockingDCache ẩn được phần lớn độ trễ truy cập DRAM).
       - **AMAT (Average Memory Access Time)**: 1.0 + (0.000246 * 4.24) = **1.001 chu kỳ**.
  2. **Với bài kiểm thử Matrix Multiplication (mm):**
     - Sẽ đo lường hành vi đọc/ghi ma trận 2D liên tục, tỉ lệ trượt cache và số chu kỳ nghẽn sẽ cao hơn đáng kể, làm tăng AMAT rõ rệt.
  - Đã cập nhật `step3_run_baseline_metrics.sh` để in trực tiếp tiến trình mô phỏng ra màn hình (`tee`) giúp người dùng theo dõi trực quan và in 3 bảng phân tích kết quả hoàn chỉnh ngay sau khi hoàn tất.


---

## Mục 14: Sửa lỗi hiển thị đồng bộ tiến trình mô phỏng (Synchronous Pipe)
- **Yêu cầu của người dùng:**
  - Kết quả in ra trước đó bị rỗng ở Section 1 và Section 2 (Retired Instructions = 0, Status = FAILED) mặc dù Section 3 (Cache metrics) đã ghi nhận đầy đủ.
- **Phân tích nguyên nhân:**
  - Trong cú pháp redirection bất đồng bộ bash: `> >(tee out) 2> >(tee log)`, subshell `tee` chạy trong luồng tiến trình riêng (process substitution). Khi tiến trình simulator kết thúc, python parser được gọi ngay lập tức trước khi bộ đệm của `tee` kịp xả (flush) dữ liệu ra tệp `dhrystone.out`, dẫn đến tệp đọc lúc đó rỗng đối với bộ đếm lệnh.
- **Phản hồi của AI & Cập nhật kịch bản:**
  - Đã cập nhật tệp `/data/namcv10/Cache/compare/step3_run_baseline_metrics.sh`:
    - Thay thế process substitution bằng đường ống đồng bộ (synchronous pipe):
      ```bash
      "${SIMULATOR}" +permissive +max-cycles=20000000 +permissive-off "${BINARY}" 2>&1 | tee "${RAW_FILE}"
      ```
    - Đảm bảo đầu ra mô phỏng hiển thị trực tiếp và đầy đủ trên terminal của người dùng trong thời gian thực, đồng thời lưu hoàn chỉnh vào `dhrystone_raw.log` trước khi parser phân tích.


---

## Mục 15: Giải thích hiện tượng "Hang" (Chờ mô phỏng) và Cơ chế thực thi
- **Yêu cầu của người dùng:**
  - Người dùng chạy lệnh `step3_run_baseline_metrics.sh` trên terminal và thấy terminal dừng lại ở thông báo: `[+] Step 3.1: Running simulation (executing benchmark binary)...` và phản hồi "It is hang".
- **Phân tích nguyên nhân:**
  - Mô phỏng Verilator ở cấp độ RTL cấp chu kỳ (cycle-accurate) cho một lõi RISC-V 64-bit superscalar hoàn chỉnh (CVA6) kết hợp hệ thống bộ nhớ Chipyard (TileLink, L1 D$, L2, DRAMSim2).
  - Tốc độ mô phỏng Verilator đo được ở lần chạy trước là **16.5 µs/giây** (~16,000 chu kỳ phần cứng / giây trên CPU máy chủ).
  - Đối với bài kiểm thử:
    - **Dhrystone**: Chạy tổng cộng **289,919 chu kỳ** -> Mất khoảng **100 đến 120 giây** (gần 2 phút).
    - **Matrix Multiplication (mm)**: Chạy khoảng **44,000 đến 50,000 chu kỳ** -> Mất khoảng **60 đến 70 giây**.
  - Do tiến trình mô phỏng RTL đang tính toán hàng triệu cổng logic trên 1 luồng CPU máy chủ, simulator không bị treo (hang) mà đang trong quá trình tính toán chu kỳ phần cứng. Khi đạt đến lệnh `$finish`, simulator mới xuất thông báo hoàn thành và in kết quả.
- **Phản hồi của AI:**
  - Giải thích rõ cho người dùng cơ chế mô phỏng RTL chu kỳ chính xác.
  - Hướng dẫn người dùng kiên nhẫn đợi từ 1.5 đến 2 phút để bài test hoàn tất.


---

## Mục 16: Phân tích Kết quả Matrix Multiplication (mm) & Giải thích Ý nghĩa của 3 Section
- **Yêu cầu của người dùng:**
  - Người dùng dán kết quả chạy thành công bài test `mm` (Matrix Multiplication) với đầy đủ 3 Section.
  - Đặt câu hỏi: "Explain, why do we have 3 section ?" (Tại sao chúng ta lại chia thành 3 phần như vậy?).
- **Phân tích kết quả bài test `mm`:**
  1. **Section 1 (Benchmark Application Output)**:
     - Khối thanh ghi tính toán: 4x5x6, khối cache ma trận: 24x25x24.
     - Số phép tính dấu phẩy động: 28,800 FLOPS.
     - Hiệu năng đạt 652 Mflops @ 1 GHz.
  2. **Section 2 (Standard Performance Metrics)**:
     - Số lệnh đã thực thi: 24,428 lệnh.
     - Số chu kỳ thực thi: 44,167 chu kỳ.
     - **IPC**: 0.5531 (CPI = 1.8080).
     - Thời gian chạy mô phỏng: 171.71 giây (~2.8 phút).
  3. **Section 3 (Extended Memory & Cache Metrics)**:
     - Tổng truy cập bộ nhớ: 328,156 lượt đọc/ghi.
     - L1 D$ Hits: 327,815 lượt (99.90%).
     - L1 D$ Misses: 341 lượt (0.104%).
     - Chu kỳ nghẽn đường ống do bộ nhớ: 1,755 chu kỳ.
     - Mức phạt trượt trung bình: 5.15 chu kỳ.
     - AMAT: 1.005 chu kỳ.
- **Giải thích lý do kiến trúc chia làm 3 Section riêng biệt:**
  - **Section 1 (Góc nhìn Ứng dụng / Phần mềm)**: Thể hiện tính đúng đắn về mặt giải thuật và thông số đặc thù của bài toán (ví dụ: kích thước ma trận, FLOPS).
  - **Section 2 (Góc nhìn Vi kiến trúc Lõi CPU - Core / Pipeline)**: Đo lường khả năng xử lý lệnh tổng quát của lõi CVA6 (IPC, CPI, tổng số lệnh retired). Đây là baseline chuẩn để xem khi đổi cache mới, tốc độ IPC của CPU có tăng lên không.
  - **Section 3 (Góc nhìn Hệ thống Bộ nhớ / Phân cấp Cache - Memory Subsystem)**: Tập trung vào đối tượng nghiên cứu chính (L1 D$, MSHR, Miss Rate, AMAT). Việc tách riêng giúp cô lập rõ ràng nguyên nhân: nếu IPC ở Section 2 tăng/giảm là do cache hit rate hay do thời gian trễ phục vụ miss (AMAT) ở Section 3.


---

## Mục 17: Phân tích Vị trí Kiến trúc & Vẽ Sơ đồ So sánh Custom Cache vs VtCPU Cache
- **Yêu cầu của người dùng:**
  - Khởi động Phase 3: So sánh custom cache với hệ thống phân cấp bộ nhớ của VtCPU (VtCPU cache hierarchy) để xác định xem custom cache tương ứng với phần nào.
  - Vẽ sơ đồ kiến trúc (diagram) trực quan để làm rõ vị trí thay thế.
- **Phân tích Kiến trúc:**
  1. **Hệ thống Baseline Hiện tại của VtCPU trong Chipyard:**
     - Lõi CVA6 superscalar có giao diện D-Cache tap gồm:
       - Cổng 0: PTW / AMO / Flush
       - Cổng 1: Load pipeline
       - Cổng 2: Store pipeline
     - Bộ chuyển đổi `VtCPUAdapterV2` chuyển các cổng này thành giao diện chuẩn `HellaCacheIO` (tích hợp `HellaCacheArbiter`, các shim cho LD/ST/PTW, và FSM điều khiển AMO/flush).
     - Khối Cache L1 D$ hiện tại chính là **Rocket `NonBlockingDCache`** (nSets=64, nWays=8, nMSHRs=8).
     - Rocket DCache kết nối ra `tlMasterXbar` của Chipyard thông qua nút TileLink Master (`dcache.node`), sau đó ra L2 Cache và bộ điều khiển DDR3 DRAM.
  2. **Vị trí của Custom Cache ([`Cache_Full/rtl`](file:///data/namcv10/Cache/Cache_Full/rtl)):**
     - Custom cache trong thư mục `Cache_Full` là một hệ thống **L1 Data Cache đa bank (Multi-Bank L1 DCache Subsystem)** với:
       - Đa cổng yêu cầu từ phía lõi (`NUM_REQS = 4` cổng từ core bus).
       - Đa bank (`NUM_BANKS = 4` banks), mỗi bank có mảng tag (`cache_tags.sv`), mảng data (`cache_data.sv`), logic thay thế (`cache_repl.sv`).
       - Hàng đợi giữ trạng thái trượt độc lập (`cache_mshr.sv` với độ sâu 16 MSHR).
       - Khối nguyên tử ALU (`cache_amo.sv` / `amo_alu.sv`).
       - 1 hoặc nhiều cổng bộ nhớ ra bus (`mem_bus_if`).
     - **Kết luận vị trí**: Custom Cache thay thế chính xác vào vị trí của **Rocket `NonBlockingDCache`** (và có thể gộp luôn vai trò của `HellaCacheArbiter` nhờ khả năng hỗ trợ `NUM_REQS` đa cổng trực tiếp từ lõi CPU).
  3. **Vẽ Sơ đồ Kiến trúc So sánh:**
     - Minh họa rõ ràng dòng dữ liệu giữa Baseline SoC và Custom Cache SoC.


---

## Mục 18: Xuất sơ đồ kiến trúc so sánh ra tệp đồ họa HTML và Draw.io
- **Yêu cầu của người dùng:**
  - Nhắc nhở người dùng không nhìn thấy hình ảnh hiển thị trên terminal dạng mã nguồn, yêu cầu vẽ ra tệp với định dạng thích hợp để xem được.
- **Phản hồi của AI:**
  - Đã xuất sơ đồ trực quan thành 2 định dạng phổ biến, dễ xem nhất:
    1. **Tệp HTML trực quan ([`architecture_comparison.html`](file:///data/namcv10/Cache/compare/architecture_comparison.html))**:
       - Mở xem trực tiếp bằng bất kỳ trình duyệt web nào (Chrome, Firefox, Edge, VS Code preview).
       - Thiết kế theo phong cách giao diện tối hiện đại, hiển thị trực quan cấu trúc song song 2 cột:
         - Cột 1: Cấu hình Baseline hiện tại (CVA6 -> VtCPUAdapterV2 -> Rocket NonBlockingDCache -> TileLink).
         - Cột 2: Cấu hình mục tiêu Custom Cache (CVA6 -> Multi-Port Adapter -> Custom Cache 4 banks, 16 MSHRs -> TileLink Adapter).
         - Khối chung: `tlMasterXbar` -> L2 Cache -> Bộ điều khiển DDR3 DRAM.
    2. **Tệp nguồn sơ đồ Draw.io ([`architecture_comparison.drawio`](file:///data/namcv10/Cache/compare/architecture_comparison.drawio))**:
       - Tệp định dạng tiêu chuẩn XML tương thích tuyệt đối với công cụ Draw.io / diagrams.net hoặc extension Draw.io Integration trên VS Code.
       - Cho phép người dùng chỉnh sửa, thêm chú thích và xuất ra ảnh PNG/PDF độ phân giải cao phục vụ báo cáo.


---

## Mục 19: Thảo luận về Nguyên tắc Đối chuẩn Công bằng (Fair Comparison Methodology)
- **Yêu cầu của người dùng:**
  - Đưa ra quan điểm: Để việc so sánh đạt độ công bằng cao nhất (as fair as possible), hai kiến trúc cache cần phải được đồng bộ hóa (align) về cùng chuẩn giao tiếp (interconnect) và cùng các thông số kỹ thuật then chốt (MSHR size, cache line size, tổng dung lượng cache, số way, v.v.).
  - Hỏi ý kiến đánh giá của AI về phương pháp này.
- **Phân tích của AI về Phương pháp Khoa học:**
  1. **Đồng ý 100%**: Đây là nguyên tắc vàng trong nghiên cứu kiến trúc máy tính (Apple-to-Apple Comparison / Controlled Experiment). Nếu thay đổi cả dung lượng cache lẫn MSHR thì không thể biết IPC tăng là do kiến trúc đa bank hay đơn giản là vì cache to hơn hoặc nhiều MSHR hơn.
  2. **Bảng đối chiếu thông số cần cân bằng (Normalization Matrix):**
     - **Cache Line Size**: Đã khớp sẵn ở **64 Bytes** (cả Rocket DCache và Custom Cache đều dùng 64B line, khớp chuẩn 64-byte block của TileLink).
     - **Tổng dung lượng (Capacity)**: 
       - Baseline Rocket DCache: 64 sets × 8 ways × 64B = **32 KB**.
       - Custom Cache: Cần cấu hình `CACHE_SIZE = 32768` (32 KB).
     - **Số Ways (Associativity)**:
       - Baseline: `nWays = 8` (8-way set associative).
       - Custom Cache: Cần cấu hình `NUM_WAYS = 8` (thay vì mặc định 4).
     - **MSHR Depth (Miss Concurrency)**:
       - Baseline: `nMSHRs = 8`.
       - Custom Cache: Cần cấu hình `MSHR_SIZE = 8` (thay vì mặc định 16).
     - **Hệ thống kết nối bộ nhớ (Interconnect & Memory Subsystem)**:
       - Cả hai đều gắn vào cùng một điểm `tlMasterXbar`, đi qua cùng Inclusive L2 và DDR3 DRAMSim2.
  3. **Yếu tố vi kiến trúc được cô lập để đánh giá (Independent Variable):**
     - Khi các thông số trên giống hệt nhau, sự khác biệt về IPC, Miss Penalty và AMAT sẽ phản ánh chính xác 2 ưu điểm cốt lõi của Custom Cache:
       1. **Khả năng phục vụ đa cổng song song (Multi-Porting vs Single-Port Arbitration)**.
       2. **Kiến trúc đa bank (Bank Concurrency: 4 parallel banks vs 1 serialized bank)**.
  4. **Kế hoạch thực nghiệm 2 bước (Two-Stage Evaluation):**
     - **Bước 1 (Strict Iso-Spec Comparison)**: Cùng 32KB, 8-way, 64B line, 8 MSHR.
     - **Bước 2 (Ablation / Scaling Study)**: Mở rộng `MSHR_SIZE = 16`, tăng bank count để xem tiềm năng tối đa của Custom Cache.


---

## Mục 20: Đính chính vị trí mã nguồn Custom Cache (Chuyển sang `Cache_Full/rtl_2`) & Kiểm tra Thông số Chuẩn
- **Yêu cầu & Phản hồi của người dùng:**
  - Người dùng thông báo: "My mistake, my custom code is actually in rtl_2. Wait, have you been comparing the wrong folder this whole time?" (Mã custom thực tế nằm trong thư mục `rtl_2`, chứ không phải `rtl`).
- **Phân tích và Hành động Khắc phục của AI:**
  1. **Khôi phục thư mục `rtl`**:
     - Đã hoàn tác tệp `rtl/cache.sv` về đúng nguyên bản 100% từ bản sao lưu `rtl_backup_original`.
  2. **Sao lưu toàn bộ mã nguồn `rtl_2`**:
     - Đã tạo bản sao lưu an toàn tại: `/data/namcv10/Cache/Cache_Full/rtl_2_backup_original`.
  3. **Kiểm tra vi kiến trúc thực tế trong `rtl_2`**:
     - Xem tệp `l1_dcache_wrapper.sv` và `cache_system_tl_top.sv`:
       - Đây chính là module L1 D$ chuẩn được thiết kế riêng cho Chipyard và VtCPU:
         - Phía CPU: Đã có sẵn giao tiếp **`HellaCacheIO`** (`io_cpu_req_*`, `io_cpu_resp_*`, `io_cpu_s1_data_*`, `io_cpu_s2_nack`).
         - Phía Bus: Đã có sẵn giao tiếp **TileLink Master** chuẩn Channel A & Channel D (`auto_out_a_*`, `auto_out_d_*`).
         - Có bộ giải mã PMA và FSM Bypass MMIO riêng cho các thanh ghi điều khiển ngoại vi (CLINT, UART, BootROM, tohost).
  4. **Đối chiếu thông số kỹ thuật (Iso-Specification Check)**:
     - Thật tuyệt vời, mã nguồn trong `rtl_2/l1_dcache_wrapper.sv` và `rtl_2/cache_system_tl_top.sv` **đã được cấu hình khớp hoàn hảo 100% với baseline Rocket DCache**:
       - `TOTAL_SIZE = 262144` (tương đương 32 KiB) -> Khớp hoàn toàn!
       - `NUM_WAYS = 8` (8-way set associative) -> Khớp hoàn toàn!
       - `DATA_ELEMENTS = 64` (64 Bytes mỗi cache line) -> Khớp hoàn toàn!
       - `MSHR_SIZE = 8` (8 MSHR thông qua `tl_mshr.sv`) -> Khớp hoàn toàn!
  5. **Cập nhật lại sơ đồ kiến trúc so sánh**:
     - Đã vẽ lại và cập nhật chính xác sơ đồ HTML ([`architecture_comparison.html`](file:///data/namcv10/Cache/compare/architecture_comparison.html)) và sơ đồ Draw.io ([`architecture_comparison.drawio`](file:///data/namcv10/Cache/compare/architecture_comparison.drawio)) để phản ánh chuẩn giao tiếp `HellaCacheIO` $\rightarrow$ `l1_dcache_wrapper.sv` $\rightarrow$ TileLink A/D của `rtl_2`.


---

## Mục 21: Hủy bỏ hướng tích hợp qua Scala/Chisel & làm rõ yêu cầu thật
- **Yêu cầu của người dùng:**
  1. Xóa hết những gì AI vừa làm (phần sửa Scala).
  2. Làm rõ: yêu cầu là lấy code **Verilog của custom cache** gắn vào **code Verilog ĐÃ GEN của VtCPU**. Không phải sửa code Scala của VtCPU để phục vụ custom cache.
- **Những gì AI đã làm sai (đã hoàn tác):**
  - Tạo `VtCPUadapter/VtCPUCustomDCache.scala` (BlackBox + lớp con HellaCache) và thêm mixin `WithVtCPUCustomDCache` vào `ConfigMixins.scala`. Đây là hướng sửa Scala, trái với ý người dùng.
  - Một lần ghi đè `VtCPUConfigs.scala` đã bị hệ thống chặn, file không thay đổi.
- **Hoàn tác:**
  - Khôi phục `ConfigMixins.scala` về nguyên bản từ bản backup, xóa `VtCPUCustomDCache.scala`.
  - Đã kiểm tra `ConfigMixins.scala` và `VtCPUConfigs.scala` giống hệt bản gốc (`cmp`), rồi xóa thư mục backup tạm `VtCPU_backup_before_custom_dcache`.
  - Giữ nguyên `Cache_Full/rtl_backup_original` và `Cache_Full/rtl_2_backup_original` (backup do người dùng yêu cầu từ trước).
- **Hiểu biết hiện tại về yêu cầu:**
  - Cần thay khối `NonBlockingDCache` bên trong Verilog do Chipyard sinh ra cho VtCPU bằng `l1_dcache_wrapper` (rtl_2), chỉnh ở mức Verilog, không đụng Scala.
  - Tên cổng của `l1_dcache_wrapper` (`io_cpu_req_*`, `auto_out_a_*`, `auto_out_d_*`) có vẻ khớp với cổng Verilog sinh ra của Rocket DCache. Cần xác nhận bằng cách đọc Verilog đã gen trước khi sửa.


---

## Mục 22: Kiểm tra độ tương thích giữa Verilog đã gen (NonBlockingDCache) và Verilog custom cache (rtl_2)
- **Yêu cầu của người dùng:**
  - Xác nhận hiểu đúng: lấy Verilog custom cache gắn vào Verilog ĐÃ GEN của VtCPU (không sửa Scala).
  - Cấp quyền đọc `/data/namcv10/chipyard/sims/verilator/generated-src/...` (chỉ đọc).
  - Yêu cầu: kiểm tra code đã gen và code custom có tương thích không, trước khi làm tiếp.
- **Phạm vi đã đọc (chỉ đọc, không sửa gì):**
  - `gen-collateral/NonBlockingDCache.sv` (khai báo cổng, dòng 64-132).
  - `gen-collateral/VtCPUTile.sv` (instance `NonBlockingDCache dcache`, dòng 474-542).
  - `gen-collateral/HellaCacheArbiter.sv`, `VtCPUAdapterV2.sv` (cách đóng gói tag).
  - `Cache_Full/rtl_2/l1_dcache_wrapper.sv`, `tilelinkC/tl_pkg.sv`, `cache_custom.f`.
- **Kết quả — phần TƯƠNG THÍCH:**
  1. **Cổng**: mọi cổng của `l1_dcache_wrapper` trùng tên, hướng và độ rộng với cổng tương ứng của `NonBlockingDCache` đã gen: `clock`, `reset`, `io_cpu_req_*` (addr 40b, tag 7b, cmd 5b, size 2b), `io_cpu_s1_data_*`, `io_cpu_s2_nack`, `io_cpu_resp_valid/tag/data/data_raw`, `io_cpu_replay_next/ordered/store_pending/perf_acquire`, `auto_out_a_*` và `auto_out_d_*` (source 4b, address 32b, data 64b). Wrapper là tập con của cổng NBDcache.
  2. **Dải source ID**: wrapper dùng source 0 (refill) và 8 (MMIO). Khớp với NBDcache (cache 0-7, MMIO bắt đầu ở 8 khi nMSHRs=8).
  3. **Giao thức**: tile gen ra không có `TLMonitor` ở biên D$, nên không có assertion TileLink chặn Get/PutPartial.
  4. **Tên module**: gen-collateral có `tag_array.sv`; module trong `rtl_2/tag_array.v` đã được đặt tên `custom_tag_array` nên không đụng tên. Phần danh sách bị cắt giữa chừng chưa kiểm hết, Verilator sẽ báo nếu còn trùng.
- **Kết quả — phần CẦN XỬ LÝ khi ghép:**
  1. **Cổng wrapper không có, NBDcache có (phải nối/tie-off ở nơi ghép)**: `auto_out_b_*` (kênh Probe), `auto_out_c_*` (Release), `auto_out_e_*`, các `io_cpu_resp_bits_*` phụ, `io_errors_*`. Trong instance gen, các `resp_bits_*` phụ và `io_errors_*` đã là `/* unused */`; riêng b/c/e đang nối vào `tlMasterXbar` (xbar loại TL-C) nên phải tie-off: `b_ready=1`, `c_valid=0`, `e_valid=0`.
  2. **Mất coherence**: wrapper chỉ phát Get/PutPartial (TL-UH), không Acquire/Release như L1 Rocket. Đúng với 1 core; nhiều core thì cache không coherent.
- **Kết quả — LỖI CHỨC NĂNG phát hiện (cần quyết định):**
  1. **Cắt tag (nghiêm trọng)**: `HellaCacheArbiter` đóng gói `tag = {requestor_tag[3:0], port[2:0]}` (7 bit) và giải mã lại bằng `{3'h0, mem_resp_tag[6:3]}`. Wrapper ở đường cached chỉ giữ `tag[3:0]` làm source và trả `{3'b000, source}`, làm mất `tag[6:4]` (tức requestor_tag[3:1]). Kết quả: chỉ ID 0 và 1 quay về đúng; ID 2..7 của load shim (DCACHE_TID_W=3) bị trả sai ID. Đường MMIO không bị (giữ đủ 7 bit).
  2. **Không hỗ trợ atomic**: wrapper coi mọi `cmd != 1` là đọc. Adapter gửi `M_XLR/M_XSC/M_XA_*` nên LR/SC/AMO sẽ bị thực hiện như load thường (ghi bị mất).
  3. **`$display` [PROBE] đang bật** trong wrapper: in log cho mọi write/response, làm mô phỏng chậm và nhiễu log.
- **Chú ý về công bằng khi so sánh (không phải lỗi):**
  - `io_cpu_perf_acquire`: NBDcache = `edge.done(tl_out.a)` (mọi gói kênh A, kể cả MMIO); wrapper = `perf_miss` của cache. Hai định nghĩa "miss" khác nhau.
  - Wrapper luôn dùng `a_size=3` (8 byte) cho refill; NBDcache refill 64 byte/Acquire. Lưu lượng xuống L2/DRAM khác nhau (cần xác nhận trong `fetch_unit.sv`).
- **Rủi ro vận hành:** các file trong `gen-collateral` bị sinh lại và ghi đè mỗi lần chạy lại `make` (đã xảy ra lúc 12:01). Mọi chỉnh sửa trực tiếp trên file gen sẽ mất nếu không có script tự động áp lại bản vá.


---

## Mục 23: Yêu cầu đổi sang tiếng Anh trên terminal & Kế hoạch chi tiết tích hợp ở mức Verilog đã gen (chờ xác nhận)
- **Yêu cầu của người dùng:**
  - Terminal hiển thị tiếng Việt bị lỗi font, nên mọi câu trả lời trực tiếp trên terminal phải trình bày bằng **tiếng Anh** (file nhật ký `integration_flow_log.md` này vẫn ghi bằng tiếng Việt).
  - Trình bày đầy đủ, chi tiết toàn bộ những gì dự định sửa đổi / bổ sung trước khi thực hiện.
- **Các phát hiện kỹ thuật bổ sung khi rà soát sâu RTL (`VtCPUAdapterV2.sv`, `HellaCacheArbiter.sv`, `VtCPULdShimV2.sv`, `VtCPUStoreShimV2.sv` và `rtl_2`):**
  1. **Lệch pha S0 -> S1 của dữ liệu ghi (`s1_data`) trên giao thức HellaCache**:
     - Trong `HellaCacheArbiter.sv` (dòng 117–121, 173–174), địa chỉ/tag/cmd hợp lệ ở **chu kỳ S0**, còn thanh ghi `s1_id` sang **chu kỳ S1** mới cập nhật để nối `wdataQ` và `beQ` từ `VtCPUStoreShimV2` ra `io_mem_s1_data_data` / `io_mem_s1_data_mask`.
     - Trong `l1_dcache_wrapper.sv`, nhánh MMIO đã trễ 1 chu kỳ sang S1 (`MMIO_SEND_REQ`), nhưng nhánh **ghi vào Cached DRAM** (`cache_req_valid` dòng 179–188) lại chốt `a_data` và `a_mask` ngay ở S0 (lúc `s1_data` còn bằng 0), làm rơi dữ liệu ghi. Cần thêm tầng đệm S0->S1 cho lệnh ghi cached.
  2. **Dịch làn byte (lane shift) cho đọc MMIO dưới 64-bit**:
     - `VtCPULdShimV2.sv` (dòng 159–161) và `VtCPUReadShimV2.sv` (dòng 78, 121) lấy `io_mem_resp_bits_data_raw` giữ nguyên cho DRAM cached, nhưng với MMIO (`cacheV == 0`) lại dịch trái `io_mem_resp_bits_data << (addr[2:0]*8)` theo chuẩn `IOMSHR` của Rocket. Do đó trên nhánh trả về MMIO cần gán `io_cpu_resp_bits_data = auto_out_d_bits_data >> (mmio_addr_q[2:0]*8)` và giữ nguyên `data_raw`.
  3. **Thiếu cờ biên dịch `` `define MULTIWAY `` trong `rtl_2`**:
     - `data_array.v` (dòng 168–195) và `cache_controller_nb.v` (dòng 117, 471, 540) bọc tín hiệu chọn way `fsm_way` trong `` `ifdef MULTIWAY ``. Nếu không bật `MULTIWAY`, `data_array` ghi đè cả 8 way cùng lúc và chỉ đọc từ Way 0.
  4. **Lỗi cắt chỉ số từ 64-bit khi trả dữ liệu Miss Refill (`cache_controller_nb.v` dòng 434)**:
     - Dòng 434 viết `mshr_deq_addr[_OFFSET_BITS-1 : 2]` (cố định cho từ 32-bit). Khi `DATA_SIZE = 64` (`_TRANSFER_BITS = 3`), biểu thức bị cắt mất MSB thành `[4:2]` thay vì `[5:3]` (`[_OFFSET_BITS-1 -: _TRANSFER_BITS]` như `fsm_nb.v:160` và `data_array.v:91`).
  5. **Vấn đề hiển thị dữ liệu với `SimTSI` (`printf` / `tohost`) và tốc độ đếm Writeback (`write_controller.v` dòng 71)**:
     - Kiểm tra `dhrystone.riscv.dump` cho thấy benchmark **không dùng lệnh atomic (AMO/LR/SC)** nào, nhưng hàm `printstr`/`putchar` ghi gói syscall `[64, 1, buf_ptr, len]` vào stack trên DRAM rồi ghi địa chỉ vào `tohost` để `SimTSI` đọc từ L2/DRAM qua FrontBus. Vì custom cache dùng `TL_A_GET`/`TL_A_PUT_PARTIAL_DATA` (không trả lời Probe kênh B), nếu chạy Write-Back thuần thì dữ liệu `printf` nằm bẩn (dirty) trong L1 khiến `SimTSI` đọc phải số 0 từ DRAM và treo ở vòng lặp chờ `fromhost`. Đồng thời `write_controller.v` dòng 71 đang tăng `counter_wire` mỗi chu kỳ khi `write_all=1` mà chưa đợi `mem_write_done` (`TL_D_ACCESS_ACK`).
  6. **3 cụm `$display` debug đang bật** (`l1_dcache_wrapper.sv:344`, `cache_controller_nb.v:572`, `read_controller.v:126`) cần bọc `ifdef CUSTOM_DCACHE_PROBES` trên bản ghép để tránh nghẽn mô phỏng.
- **Kế hoạch chi tiết trình bày bằng tiếng Anh cho người dùng (CHƯA sửa bất kỳ file RTL hay chạy build nào):**
  1. **Cơ chế ghép nối**: Thay thế duy nhất 1 file `gen-collateral/NonBlockingDCache.sv` (sau khi backup thành `NonBlockingDCache.sv.rocket_bak`) bằng bản ghép gồm toàn bộ module `rtl_2` theo đúng thứ tự `cache_custom.f` + module vỏ `NonBlockingDCache` khớp 100% 68 cổng của Rocket. Không đụng Scala, không sửa `VtCPUTile.sv` hay `VtCPUAdapterV2.sv`.
  2. **Tie-off cổng thừa**: `auto_out_b_ready=1`, `auto_out_c_valid=0`, `auto_out_e_valid=0`, các cổng `io_cpu_resp_bits_*` phụ và `io_errors_bus_*` nối `0`.
  3. **Xử lý giao thức trong module vỏ / bản ghép**:
     - Bảng ánh xạ `slot_id` 4-bit <-> `tag` 7-bit gốc cho đọc cached + giữ đủ 7-bit tag cho store ack và tránh xung đột khi `store_ack` trùng chu kỳ `cache_resp_valid`.
     - Đệm S0 -> S1 cho lệnh ghi cached để lấy đúng `io_cpu_s1_data_data` và `io_cpu_s1_data_mask`.
     - Dịch phải `io_cpu_resp_bits_data` cho đọc MMIO lệch làn.
     - Chốt chặn cảnh báo runtime nếu xuất hiện lệnh atomic (`cmd != 0 && cmd != 1`).
     - Bật `+define+MULTIWAY`, sửa chỉ số `refill_word_idx` 64-bit, sửa handshake `write_controller` và xác nhận với người dùng phương án đồng bộ `SimTSI` (bật `write_through` qua cổng `cfg` hoặc flush khi ghi `tohost`), tắt `$display` debug trên bản ghép.
  4. **Các script sẽ tạo trong `/data/namcv10/Cache/compare/`** (để người dùng tự chạy):
     - `build_staged_dcache.py` (tạo file ghép `NonBlockingDCache.sv` sạch sẽ từ `rtl_2` mà không làm bẩn code gốc).
     - `step4_patch_and_build_custom_cache.sh` (backup bản gốc, chép bản ghép, gọi Verilator C++ build ra binary riêng `simulator-...-custom` không kích hoạt lại Chisel/SBT, khôi phục trả lại nguyên trạng baseline).
     - `step5_run_custom_and_compare.sh` (chạy `dhrystone` & `mm` với đủ 3 phần báo cáo + xuất bảng đối chiếu trực tiếp Baseline vs Custom Cache).
- **Trạng thái:** Đang chờ người dùng duyệt kế hoạch chi tiết trên terminal trước khi tạo script/code.


---

## Mục 24: Chuyển sang làm việc trực tiếp từng file cùng người dùng (Không gom bằng script tự động)
- **Yêu cầu của người dùng:**
  - Không muốn làm theo kiểu viết script tự động gom/patch tất cả để chỉ nhận kết quả cuối cùng.
  - Muốn AI **liệt kê rõ toàn bộ danh sách các file cần sửa đổi**, sau đó hai bên sẽ **đi qua và cùng làm việc trực tiếp trên từng file một**, giải thích rõ lý do ("tại sao lại sửa như vậy") và nguyên lý kiến trúc ở mỗi bước.
- **Hướng tổ chức danh sách file trực tiếp, minh bạch nhất:**
  - Tận dụng ngay cơ chế có sẵn trong `sims/verilator/Makefile` (`USE_CUSTOM_CACHE=1` nạp `-f .../cache_custom.f`) kết hợp nhánh `` `ifdef USE_CUSTOM_CACHE `` ngay trong `gen-collateral/VtCPUTile.sv`:
    - Không ghi đè hay xóa `NonBlockingDCache.sv` của Rocket (vẫn giữ nguyên cho nhánh `` `else `` khi `USE_CUSTOM_CACHE=0`).
    - Sửa trực tiếp từng file nguồn thực tế trong `rtl_2/` (đã có bản sao lưu gốc `rtl_2_backup_original/`), từng file cấu hình Verilator (`cache_custom.f`, `sims/verilator/Makefile`) và file Verilog sinh ra (`gen-collateral/VtCPUTile.sv`).
  - Liệt kê cụ thể **7 file** chia làm 2 nhóm (Nhóm A: 3 file đấu nối hệ thống Chipyard/Verilator; Nhóm B: 4 file RTL bên trong `rtl_2` xử lý giao thức & đồng bộ dữ liệu), giải thích ngắn gọn vai trò của từng file và đề xuất bắt đầu cùng nhau từ File số 1.


---

## Mục 25: Hoàn thành chỉnh sửa File 1 — `rtl_2/cache_custom.f`
- **Yêu cầu của người dùng:** Bắt đầu sửa `cache_custom.f` như đề xuất, dọn dẹp code gọn gàng và bổ sung chú thích rõ ràng.
- **Chi tiết thay đổi trên [`/data/namcv10/Cache/Cache_Full/rtl_2/cache_custom.f`](file:///data/namcv10/Cache/Cache_Full/rtl_2/cache_custom.f):**
  1. **Sửa toàn bộ đường dẫn gốc**: Cập nhật tất cả `+incdir+` và đường dẫn file từ `/data/namcv10/Cache_Full/rtl_2/...` sang đúng thư mục làm việc hiện tại `/data/namcv10/Cache/Cache_Full/rtl_2/...` (25 file RTL đang hoạt động, đã kiểm tra tồn tại 100% trên ổ cứng).
  2. **Sắp xếp phân tầng phụ thuộc (Bottom-up Compilation Order)** kèm comment giải thích rõ 5 tầng:
     - Tầng 1: Package giao thức `tl_pkg.sv` (bắt buộc biên dịch đầu tiên cho lệnh `import tl_pkg::*;`).
     - Tầng 2: Các module nguyên thủy số & RAM (`D_FF`, `counter_offset`, `ad_edge_detect`, `priority_encoder`, `OR_gate`, `ram_dp`, `xilinx_single_port_ram_no_change`, `mem_model`).
     - Tầng 3: Khối CAM & dịch địa chỉ bảo mật (`PRNG`, `random_fill_engine`, `cam_srl`, `cam_bram`, `cam`, `secure_address_translator`).
     - Tầng 4: Thanh ghi cấu hình, mảng Tag/Data SRAM và bộ điều khiển đọc/ghi/fetch (`register_file`, `tag_array` — tên module `custom_tag_array`, `data_array`, `read_controller`, `write_controller`, `fetch_unit`).
     - Tầng 5: Pipeline Non-Blocking (`tl_mshr`, `fsm_nb`, `cache_controller_nb`, `cache_system_tl_top`, `l1_dcache_wrapper`).
  3. **Loại bỏ (comment lại kèm giải thích lý do) 5 module cũ/độc lập không được gọi trong `l1_dcache_wrapper`**:
     - `fifo.v` & `request_translator.v`: Hàng đợi blocking thế hệ cũ; đặc biệt `module fifo` trùng tên với `fifo_v1.sv` của nhân CVA6.
     - `main_memory_bram.v`: Mô hình RAM testbench rời (Chipyard dùng `SimDRAM`).
     - `tl_adapter.sv`: Bộ chuyển đổi TileLink blocking cũ.
     - `tl_channel_c_engine.sv`: Khối Channel C rời chưa nối vào `cache_system_tl_top`.


---

## Mục 26: Hoàn thành chỉnh sửa File 2 — `chipyard/sims/verilator/Makefile`
- **Yêu cầu của người dùng:** Đồng ý cập nhật File 2 (`Makefile`) và yêu cầu giải thích rõ các mục sửa đổi tương tự như File 1.
- **Chi tiết 3 cụm thay đổi trên [`/data/namcv10/chipyard/sims/verilator/Makefile`](file:///data/namcv10/chipyard/sims/verilator/Makefile):**
  1. **Tách tên tệp thực thi mô phỏng (`CUSTOM_CACHE_SUFFIX`, dòng 24–34)**:
     - Khi `USE_CUSTOM_CACHE=1`, gán `CUSTOM_CACHE_SUFFIX = -custom-cache` vào `sim` và `sim_debug`.
     - Sinh ra binary riêng `simulator-chipyard.harness-VtSingleCPUV2VerilatorConfig-custom-cache`, bảo toàn tuyệt đối binary baseline `simulator-chipyard.harness-VtSingleCPUV2VerilatorConfig` đã biên dịch trước đó.
  2. **Cập nhật cờ Verilator `CUSTOM_CACHE_OPTS` & Theo dõi phụ thuộc tự động (`EXTRA_SIM_REQS`, dòng 147–166)**:
     - Sửa đường dẫn `CUSTOM_CACHE_FILELIST` sang `/data/namcv10/Cache/Cache_Full/rtl_2/cache_custom.f`.
     - Bổ sung `+define+MULTIWAY` (cờ bắt buộc để `data_array.v`, `tag_array.v` và `cache_controller_nb.v` chọn đúng từng way trong 8 way qua `fsm_way`, thay vì ghi đè cả 8 way và chỉ đọc Way 0).
     - Bổ sung hook tùy chọn `CUSTOM_DCACHE_PROBES=1` $\rightarrow$ `+define+CUSTOM_DCACHE_PROBES` để có thể bật/tắt nhanh log `$display` khi debug mà mặc định vẫn tắt hoàn toàn khi đo hiệu năng.
     - Đưa `cache_custom.f`, toàn bộ 26 file RTL trong `rtl_2` và `$(GEN_COLLATERAL_DIR)/VtCPUTile.sv` vào `EXTRA_SIM_REQS` khi `USE_CUSTOM_CACHE=1` để `make` tự động biên dịch lại C++ Verilator mỗi khi sửa RTL mà **không bao giờ kích hoạt lại SBT/Chisel/FIRRTL**.
  3. **Tách thư mục đối tượng C++ của Verilator (`model_dir`, dòng 205–210)**:
     - Thêm `$(CUSTOM_CACHE_SUFFIX)` vào `model_dir` và `model_dir_debug` nhưng **giữ nguyên `$(build_dir)` và `$(long_name)`** để tái sử dụng nguyên trạng toàn bộ Verilog đã sinh trong `gen-collateral/`.


---

## Mục 27: Hoàn thành chỉnh sửa File 3 — `gen-collateral/VtCPUTile.sv` (Đấu nối đủ cả 5 kênh TileLink A, B, C, D, E)
- **Yêu cầu của người dùng:** Triển khai File 3 (`VtCPUTile.sv`), với điều kiện bắt buộc **hoàn thiện đầy đủ cả 5 kênh TileLink (A, B, C, D, E)** cho custom cache thay vì bỏ trống / tie-off tạm bợ ở bên ngoài.
- **Chi tiết thay đổi trên [`VtCPUTile.sv`](file:///data/namcv10/chipyard/sims/verilator/generated-src/chipyard.harness.TestHarness.VtSingleCPUV2VerilatorConfig/gen-collateral/VtCPUTile.sv#L474-L611):**
  1. Lưu bản đối chiếu gốc tại `/data/namcv10/Cache/compare/backups/VtCPUTile_dcache_orig.sv` và giữ nguyên hoàn toàn `NonBlockingDCache dcache` trong nhánh `` `else ``.
  2. Trong nhánh `` `ifdef USE_CUSTOM_CACHE ``: Khởi tạo `l1_dcache_wrapper dcache (...)` nối **trực tiếp 1-1 toàn bộ 5 kênh TileLink** với `tlMasterXbar` Port 0 (không tie-off ngoài `VtCPUTile.sv`):
     - **Kênh A** (9 cổng): `auto_out_a_{ready,valid,bits_opcode,bits_param,bits_size,bits_source,bits_address,bits_mask,bits_data}`
     - **Kênh B** (6 cổng): `auto_out_b_{ready,valid,bits_param,bits_size,bits_source,bits_address}`
     - **Kênh C** (8 cổng): `auto_out_c_{ready,valid,bits_opcode,bits_param,bits_size,bits_source,bits_address,bits_data}`
     - **Kênh D** (8 cổng): `auto_out_d_{ready,valid,bits_opcode,bits_param,bits_size,bits_source,bits_sink,bits_data}`
     - **Kênh E** (3 cổng): `auto_out_e_{ready,valid,bits_sink}`
     - **Giao diện CPU HellaCacheIO** (18 cổng hoạt động nối với `VtCPUAdapterV2`).
  3. Đặt câu hỏi xác nhận kiến trúc rõ ràng cho người dùng trước khi vào nhóm file RTL của `rtl_2` (do chuẩn TileLink định nghĩa TL-UL chỉ gồm 2 kênh A/D, còn giao diện 5 kênh A/B/C/D/E thuộc TileLink-C): xác nhận người dùng muốn triển khai bên trong custom cache theo **Phương án A (Giữ giao thức truyền tải TL-UL `Get`/`Put` trên A/D kèm logic xử lý chuẩn 5 kênh B/C/E bên trong `l1_dcache_wrapper`)** hay **Phương án B (Nâng cấp đầy đủ giao thức TileLink-C 5 kênh thực thụ: `AcquireBlock` trên A, xử lý snoop `Probe` trên B, `ReleaseData`/`ProbeAck` trên C qua `tl_channel_c_engine.sv`, `GrantData`/`ReleaseAck` trên D, và `GrantAck` trên E)**.


---

## Mục 28: Xác nhận Phương án B (Full 5-Channel Coherent TileLink-C) & Lộ trình chi tiết các file RTL trong `rtl_2`
- **Yêu cầu của người dùng:** `"I choose Option B"` — Chọn triển khai đầy đủ giao thức **TileLink-C 5 kênh (A, B, C, D, E)** thực thụ cho custom L1 D-Cache trong `rtl_2`, tương thích hoàn toàn với `tlMasterXbar` Port 0, bộ kiểm tra giao thức phần cứng `TLMonitor_43.sv`, và tầng L2 `InclusiveCache` của SiFive trong Chipyard.
- **Kết quả đối chiếu thông số phần cứng chính xác từ `gen-collateral` (`TLMonitor_43.sv`, `ProbeUnit.sv`, `WritebackUnit.sv`, `InclusiveCache` `MSHR.sv`):**
  1. **Quy tắc định danh `source[3:0]` trên `tlMasterXbar` Port 0 (`TLMonitor_43.sv` dòng 171–172, 206, 259, 288):**
     - Giao dịch Cache kết hợp (Coherent: `AcquireBlock`, `Probe`, `ProbeAck`, `ProbeAckData`, `ReleaseData`): Bắt buộc `source` thuộc `4'd0..4'd7` (`~source[3]`); đặc biệt L2 `InclusiveCache` gửi snoop `Probe` trên Kênh B với `b_bits_source = 4'd0`, nên sử dụng **`source = 4'd0`** cho toàn bộ giao dịch khối cache 64B (`size = 4'd6`).
     - Giao dịch MMIO không đệm (`addr < 0x8000_0000`: `Get`, `PutFullData`, `PutPartialData`): Sử dụng **`source = 4'd8`** (ID dành riêng cho client không cache `IOMSHR`), tách biệt hoàn toàn với `4'd0` trên Kênh A/D.
     - Vùng DRAM `0x8000_0000 .. 0x8FFF_FFFF` (bao gồm cả `tohost`/`fromhost` và bộ đệm `printf`): Được cache hoàn toàn giống hệt baseline Rocket `NonBlockingDCache`! Khi `SimTSI` đọc `tohost` qua `FrontBus`, L2 `InclusiveCache` phát `Probe(toB)` trên Kênh B xuống L1; custom cache phản hồi `ProbeAckData(TtoN)` đẩy dòng bẩn 64B về L2 để `SimTSI` nhận được dữ liệu tức thì.
  2. **Quy tắc chuyển trạng thái quyền & chống Deadlock 5 kênh:**
     - Mọi dòng hợp lệ (`valid = 1`) trong custom L1 luôn giữ quyền **`Trunk (T)`** (`AcquireBlock` với `param = NtoT = 3'd1`). Khi nhận `Probe` (`toB` hoặc `toN`), nếu hit sẽ hạ về `Nothing` (`valid = 0, dirty = 0`) và trả `TtoN (3'd1)` (`ProbeAckData` 8-beat nếu `dirty == 1`, `ProbeAck` 1-beat nếu `dirty == 0`, hoặc `ProbeAck(NtoN = 3'd5)` nếu miss) — được cả `TLMonitor_43.sv` và `InclusiveCache` (`MSHR.sv:824`) hỗ trợ hợp lệ, loại bỏ hoàn toàn lỗi ghi nhầm vào dòng chỉ đọc `Branch`.
     - Kênh B/C (`Probe` $\rightarrow$ `ProbeAck`/`ProbeAckData`) có **độ ưu tiên cao nhất (Priority 0)** trên `tl_channel_c_engine.sv` và hoạt động độc lập ngay cả khi Kênh A/D đang chờ `GrantData`, đảm bảo không bao giờ xảy ra deadlock giữa L1 và L2.
     - Kênh E gửi `GrantAck` (`e_bits_sink = d_bits_sink`) hoàn tất mỗi giao dịch `GrantData` trước khi phát `AcquireBlock` tiếp theo.
- **Lộ trình cập nhật từng file tiếp theo (tương tác từng bước cùng người dùng):**
  - **Cập nhật bổ sung File 1 (`rtl_2/cache_custom.f`)**: Mở lại (uncomment) `tilelinkC/tl_channel_c_engine.sv` để biên dịch bộ máy Kênh C.
  - **File 4 (`rtl_2/tilelinkC/tl_pkg.sv`)**: Nâng `TL_DATA_WIDTH = 64`, `TL_SIZE_WIDTH = 4`, `TL_SINK_WIDTH = 3` và bổ sung hằng số báo cáo quyền `TL_REPORT_TtoT (3'd3)`, `TL_REPORT_BtoB (3'd4)`, `TL_REPORT_NtoN (3'd5)`.
  - **File 5 (`rtl_2/tilelinkC/tl_channel_c_engine.sv`)**: Nâng bus lên 64-bit (8 beat/dòng 512-bit), `c_size[3:0]`, bổ sung bộ phân xử 2 nguồn: Ưu tiên 0 cho Snoop `ProbeAck` (1-beat) / `ProbeAckData` (8-beat) và Ưu tiên 1 cho Eviction `ReleaseData` (8-beat + đợi `ReleaseAck` trên Kênh D).
  - **File 6 (`rtl_2/tilelinkC/tl_mshr.sv` & `rtl_2/fsm_nb.v`)**: Mở rộng `SOURCE_WIDTH` phía CPU lên 7-bit cho `HellaCacheArbiter`, đồng thời lưu thêm `way` (`alloc_way` $\rightarrow$ `deq_way`) trong từng khe MSHR để tránh ghi đè sai way khi có Hit-under-Miss.
  - **File 7 (`rtl_2/tag_array.v` & `rtl_2/data_array.v`)**: Sửa lỗi cập nhật `valid_reg`/`dirty_reg`/`way` khi refill bất đồng bộ (dùng tín hiệu `refill_*` tường minh từ MSHR, xóa `valid/dirty` của victim ngay khi cấp phát miss), và bổ sung cổng Snoop tổ hợp 0-chu-kỳ + cập nhật trạng thái đồng bộ cho Kênh B.
  - **File 8 (`rtl_2/cache_controller_nb.v` & `rtl_2/read_controller.v`)**: Nối 7-bit `source`, tín hiệu `refill_*` từ MSHR, sửa lỗi dịch offset 64-bit `[5:3]`, xuất cổng Snoop & cổng Dirty Eviction trực tiếp ra ngoài, và bọc `$display` bằng `` `ifdef CUSTOM_DCACHE_PROBES ``.
  - **File 9 (`rtl_2/cache_system_tl_top.sv`)**: Triển khai đầy đủ máy trạng thái TileLink-C 5 kênh (`AcquireBlock` $\rightarrow$ `GrantData` 8-beat $\rightarrow$ `GrantAck`, bộ điều khiển Snoop Kênh B $\rightarrow$ `tl_channel_c_engine`, và Dirty Eviction `ReleaseData` $\rightarrow$ `ReleaseAck`).
  - **File 10 (`rtl_2/l1_dcache_wrapper.sv`)**: Đấu nối 5 kênh TileLink-C (`source=4'd0`) + nhánh bypass MMIO không đệm (`addr < 0x8000_0000`, `source=4'd8`, dịch bit sub-dword), thanh ghi trễ S0$\rightarrow$S1 cho dữ liệu ghi HellaCache, hàng đợi 1 khe cho `store_ack`, và bộ đếm hiệu năng.


---

## Mục 29: Triển khai hoàn chỉnh các Bước 3–10 trên RTL (`rtl_2`) theo Phương án B (Full 5-Channel Coherent TileLink-C)
- **Yêu cầu của người dùng:** `"Implement code modifications from steps 3 to 10 and update the cache_custom.f and tl_pkg.sv files as you proposed."`
- **Tổng hợp các file đã cập nhật và lý do kỹ thuật:**
  1. **[`cache_custom.f`](file:///data/namcv10/Cache/Cache_Full/rtl_2/cache_custom.f)** *(Bước 4a)*:
     - Mở lại (uncomment) `tilelinkC/tl_channel_c_engine.sv` trong Mục 5 (trước `cache_system_tl_top.sv`) để biên dịch đầy đủ bộ máy Kênh C cho `ProbeAck` / `ProbeAckData` / `ReleaseData`.
  2. **[`tl_pkg.sv`](file:///data/namcv10/Cache/Cache_Full/rtl_2/tilelinkC/tl_pkg.sv)** *(Bước 4b)*:
     - Nâng cấp độ rộng dữ liệu & trường điều khiển khớp chính xác với `tlMasterXbar` Port 0 của `VtCPUTile.sv`: `TL_DATA_WIDTH = 64`, `TL_MASK_WIDTH = 8`, `TL_SIZE_WIDTH = 4` (`size = 4'd6` cho dòng 64B), `TL_SINK_WIDTH = 3`, `CPU_TAG_WIDTH = 7`.
     - Bổ sung mã báo cáo quyền bất biến trên Kênh C (`TL_REPORT_TtoT = 3'd3`, `TL_REPORT_BtoB = 3'd4`, `TL_REPORT_NtoN = 3'd5`).
  3. **[`tl_channel_c_engine.sv`](file:///data/namcv10/Cache/Cache_Full/rtl_2/tilelinkC/tl_channel_c_engine.sv)** *(Bước 5)*:
     - Nâng cấp lên datapath 64-bit / 8-beat (`512-bit` line), `c_size[3:0] = 4'd6`.
     - Tích hợp bộ phân xử Kênh C hai mức ưu tiên chống deadlock: **Ưu tiên 0** cho phản hồi Snoop (`ProbeAck` 1-beat / `ProbeAckData` 8-beat, hoạt động độc lập kể cả khi đang đợi `ReleaseAck`) và **Ưu tiên 1** cho trục xuất dòng bẩn tự nguyện (`ReleaseData` 8-beat + giám sát `TL_D_RELEASE_ACK` trên Kênh D).
  4. **[`tl_mshr.sv`](file:///data/namcv10/Cache/Cache_Full/rtl_2/tilelinkC/tl_mshr.sv) & [`fsm_nb.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/fsm_nb.v)** *(Bước 6)*:
     - Mở rộng `SOURCE_WIDTH = 7` khớp tag 7-bit của `HellaCacheArbiter`.
     - Bổ sung `way_table` lưu way đích (`fin_way` $\rightarrow$ `fill_way`/`deq_way`), bảng CAM tra cứu gộp miss cùng dòng đang bay (`in_flight_table`: `lookup_addr` $\rightarrow$ `lookup_match`/`lookup_match_id`), và hàng đợi phát yêu cầu nạp dòng (`need_issue_table`: `issue_valid`/`issue_ready`/`issue_addr`/`issue_way`).
     - Bổ sung bắt tay `fsm_miss_ready` trong `fsm_nb.v` để đồng bộ với `custom_tag_array` khi miss trên dòng bẩn cần đợi bộ đệm trục xuất `evict_ready`.
  5. **[`tag_array.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/tag_array.v) & [`data_array.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/data_array.v)** *(Bước 7)*:
     - **Sửa lỗi nghiêm trọng cắt cụt Tag 20-bit còn 16-bit**: `mem_model` dùng `xilinx_single_port_ram_no_change` chia theo byte (`MEM_WIDTH/8 = 2` byte khi `MEM_WIDTH = 20`) làm rơi 4 bit cao `[19:16]` và nối `wren` 1-bit vào `wea[1:0]` làm rơi tiếp `[15:8]` (mất luôn bit `addr[31]` của vùng DRAM `0x8000_0000`!). Thay bằng mảng thanh ghi đồng bộ 20-bit đầy đủ `tag_mem[0:63][0:7]` đọc 1 chu kỳ.
     - **Sửa lỗi ghi đè way & đọc nhầm dữ liệu cũ khi Hit-under-Miss**: Bổ sung `pending_fill_reg[0:63][0:7]` giữ chỗ way đang chờ refill trong khi hạ `valid_reg = 0` đến khi dòng 512-bit thực sự về tới (`refill_valid`), cùng cổng cập nhật bẩn tường minh `mshr_wr_valid` và hủy bộ đệm eviction nếu Snoop `Probe` đã ghi trả dòng đó trước.
     - **Bổ sung cổng Snoop 0-chu-kỳ**: Tra cứu tổ hợp toàn bộ 8 way + cập nhật đồng bộ `valid_reg`/`dirty_reg` cho Kênh B.
     - **Sửa lỗi mất xung ghi liên tiếp trong `data_array.v`**: Bỏ điều kiện chặn cạnh `!write_prev` khiến chu kỳ refill hoặc MSHR replay ngay sau một Write Hit bị bỏ qua âm thầm.
  6. **[`fetch_unit.sv`](file:///data/namcv10/Cache/Cache_Full/rtl_2/fetch_unit.sv), [`read_controller.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/read_controller.v), [`cache_controller_nb.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/cache_controller_nb.v)** *(Bước 8)*:
     - **Sửa 2 lỗi phần cứng trong `fetch_unit.sv`**: (a) Thêm điều kiện `&& prefetch` vào `else if (empty && prefetch)` ngăn tự phát lệnh đọc rác tới `0x0000_0040` ngay sau reset (gây nổ assert `TLMonitor_43`); (b) Sửa `always_ff @( clk )` thiếu `posedge` tại dòng 150 thành `always_ff @(posedge clk or negedge rst_n)`.
     - Cập nhật `cache_controller_nb.v`: Nối hàng đợi phát refill từ MSHR sang `fetch_unit`, thêm `refill_line_buf` hỗ trợ chuyển tiếp byte Store-to-Load cho chuỗi MSHR coalesced, trích xuất từ 64-bit theo `addr[5:3]`, xuất cổng `evict_*` / `snoop_*` / `refill_grant_ack_pulse`, và bọc `$display` trong `` `ifdef CUSTOM_DCACHE_PROBES ``.
  7. **[`cache_system_tl_top.sv`](file:///data/namcv10/Cache/Cache_Full/rtl_2/cache_system_tl_top.sv)** *(Bước 9)*:
     - Triển khai máy trạng thái 5 kênh TileLink-C hoàn chỉnh (`AcquireBlock(NtoT, size=6, source=0)` trên Kênh A $\rightarrow$ nhận 8 beat `GrantData` trên Kênh D $\rightarrow$ phát `GrantAck(sink)` trên Kênh E sau khi hoàn tất ghi SRAM; FSM Snoop Kênh B đọc dòng bẩn từ `data_array` và điều khiển `tl_channel_c_engine` phát `ProbeAck`/`ProbeAckData` cùng trục xuất dòng bẩn `ReleaseData` $\rightarrow$ `ReleaseAck`).
  8. **[`l1_dcache_wrapper.sv`](file:///data/namcv10/Cache/Cache_Full/rtl_2/l1_dcache_wrapper.sv)** *(Bước 10)*:
     - Khớp toàn bộ 54 cổng với `VtCPUTile.sv`; đệm kết hợp toàn bộ vùng DRAM `[0x8000_0000, 0xC000_0000)` qua `source = 4'd0` và bypass MMIO qua `source = 4'd8`.
     - Căn chỉnh chu kỳ dữ liệu ghi HellaCache S0 $\rightarrow$ S1 kèm thanh ghi giữ khi backpressure, bỏ `store_ack_q` trùng lặp, tích hợp bộ vi tuần tự nguyên tử RV64A AMO (`M_XA_*`) + LR/SC, định dạng chính xác cả `data_raw` lẫn `data` theo từng tag 7-bit cho `VtCPUAdapterV2`, và xuất bộ đếm hiệu năng.

  9. **Kiểm chứng mô phỏng Smoke Testbench 12 kịch bản (`12/12 PASS`) & 4 lỗi phần cứng bổ sung được phát hiện/sửa dứt điểm**:
     - **[`fetch_unit.sv`](file:///data/namcv10/Cache/Cache_Full/rtl_2/fetch_unit.sv) + [`ram_dp.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/ram_dp.v)**: Tham số `.SLICE_WIDTH(_TAG_BITS+_LINE_BITS)` (`= 26`) khiến `cam_bram` cấp phát `2^26 = 67.108.864` ô nhớ và kẹt ở `STATE_INIT` suốt 67 triệu chu kỳ sau reset, đồng thời `ram_dp.v` có `DATA_WIDTH/8 = 0` khi `DATA_WIDTH = 4` làm mất toàn bộ nhánh ghi Port B. Đã sửa `.SLICE_WIDTH(4)` (khởi tạo xong sau 16 chu kỳ) và thêm `B_WE_WIDTH` hỗ trợ `DATA_WIDTH < 8` trong `ram_dp.v`.
     - **[`fsm_nb.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/fsm_nb.v) + [`cache_controller_nb.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/cache_controller_nb.v) + [`cache_system_tl_top.sv`](file:///data/namcv10/Cache/Cache_Full/rtl_2/cache_system_tl_top.sv)**: Khử hoàn toàn vòng lặp tổ hợp `fw_addr -> mshr_lookup -> tag_array -> fsm_miss_ready` và các đường nối `ready -> valid`.
     - **[`read_controller.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/read_controller.v)**: Sửa lỗi lệch 1 beat (`j == data_slot_idx` trễ 1 chu kỳ làm beat 1 ghi đè slot 0 và bỏ trống slot 7 khi nhận burst 8-beat `GrantData` liên tiếp từ L2) thành `j == counter_wire`.
     - Toàn bộ **12/12 bài kiểm tra chức năng & tương tranh TileLink-C 5 kênh** (Cold Load Miss, Load Hit, Store Hit S0$\rightarrow$S1, Store Miss + Coalesced Load Forwarding, Snoop Dirty `ProbeAckData`, Snoop Miss `ProbeAck`, RV64A `AMOSWAP.W`, Dirty Eviction `ReleaseData` + `ReleaseAck`, MMIO `source=8`, Hit-under-Miss Out-of-Order, và Snoop `Probe` ngay khi đang treo `AcquireBlock`) đều **PASS 100%**.


---

## Mục 30: Sửa đường dẫn kích hoạt môi trường Conda của Chipyard (`/data/namcv10/chipyard/env.sh`)
- **Báo cáo từ người dùng:** Lệnh `conda activate /data/namcv10/conda-envs/chipyard` báo `EnvironmentLocationNotFound` dẫn tới `verilator: command not found` khi gọi `make`.
- **Nguyên nhân & Khắc phục:** Môi trường Conda thực tế của Chipyard nằm tại `/data/namcv10/chipyard/.conda-env` và được nạp tự động qua `source /data/namcv10/chipyard/env.sh` (kèm thiết lập `$RISCV` và `verilator` trong `PATH`). Đã cung cấp lại chuỗi lệnh chuẩn sử dụng `source /data/namcv10/chipyard/env.sh` kèm lưu `perf_results.txt` riêng cho từng bài benchmark (`dhrystone` và `mm`).


---

## Mục 31: Đóng gói lệnh chạy Benchmark (`dhrystone` & `mm`) vào Script đơn `/data/namcv10/Cache/compare/run_custom_benchmarks.sh`
- **Yêu cầu của người dùng:** `"dua toi lenh 3 va 4 vao 1 file di, copy o terminal kho qua"` — Đóng gói lệnh chạy cả 2 bài benchmark (`dhrystone` và `mm`) vào 1 file script duy nhất để dễ gọi trên terminal.
- **Chi tiết thực hiện:** Tạo và cấp quyền thực thi cho [`run_custom_benchmarks.sh`](file:///data/namcv10/Cache/compare/run_custom_benchmarks.sh), tự động nạp `env.sh`, chạy tuần tự `dhrystone` & `mm` trên `simulator-chipyard.harness-VtSingleCPUV2VerilatorConfig-custom-cache`, lưu log/CSV vào `/data/namcv10/Cache/compare/results/custom/`, in đủ 3 phần báo cáo (`SECTION 1..3`) và bảng đối chiếu trực tiếp `Baseline vs. Custom Cache`.


---

## Mục 32: Chạy thành công `dhrystone` & `mm` trên Verilator với Custom 5-Channel TileLink-C Cache và Phân tích Vi kiến trúc Kết quả Đối chiếu
- **Kết quả chạy thực tế trên Chipyard Verilator (`simulator-chipyard.harness-VtSingleCPUV2VerilatorConfig-custom-cache`):**
  - **`dhrystone`**: Hoàn thành trọn vẹn **213.024 lệnh** (khớp tuyệt đối 100% đến từng lệnh với Baseline `213.024`), `mcycle = 396.324` (Baseline trong `dhrystone.out`: `289.919`), `1261 Dhrystones/s` (Baseline: `1724`), `IPC = 0.5375` (Baseline: `0.7348`), `Misses = 44` vs `46`, `Stall_Cycles = 72.787` vs `195`. *(Lưu ý: `baseline/dhrystone_summary.csv` trước đó ghi `0` do đọc nhầm `dhrystone_raw.log` rỗng thay vì `dhrystone.out` lúc `12:31`; đã khôi phục chuẩn xác từ `dhrystone.out`).*
  - **`mm` (Matrix Multiply)**: Hoàn thành trọn vẹn **24.428 lệnh**, `28.800 flops` (khớp tuyệt đối 100% với Baseline `24.428` lệnh), `mcycle = 47.518` vs `44.167` (**chỉ chậm hơn 7,59%** so với Rocket `NonBlockingDCache` — đạt `606 Mflops/GHz` so với `652 Mflops/GHz`), `IPC = 0.5141` vs `0.5531`, `Misses = 270` vs `341` (**giảm 20,8% số lần miss!**), `Stall_Cycles = 20.556` vs `1.755`.
- **Giải thích chi tiết nguyên nhân vi kiến trúc cho người dùng (bằng tiếng Anh trên terminal):**
  1. **Tính đúng đắn kiến trúc tuyệt đối**: `minstret` khớp chính xác 100% trên cả 2 benchmark (`213.024` và `24.428`) cùng toàn bộ assert phần cứng `TLMonitor_43` hoạt động chứng minh giao thức TileLink-C 5 kênh (`A, B, C, D, E`), MSHR coalescing, snoop `ProbeAckData` (kể cả `tohost`), trục xuất dòng bẩn `ReleaseData`, AMO và MMIO hoàn toàn chuẩn xác.
  2. **Vì sao `Cache Misses` của Custom Cache thấp hơn (`44 vs 46` trên Dhrystone; `270 vs 341`, giảm 20,8% trên `mm`)**:
     - Custom cache (`rtl_2`) dùng chính sách **Ưu tiên way trống trước + NMRU** giữ các khối ma trận `A/B/C` ổn định hơn bộ thay thế ngẫu nhiên LFSR/PLRU của Rocket.
     - Custom cache xin thẳng quyền độc quyền **Trunk (`AcquireBlock NtoT`)** cho mọi dòng đọc/ghi, nên khi `mm` đọc mảng `C[i][j]` rồi ghi cộng dồn `C[i][j] += ...`, lệnh ghi trúng ngay tại chỗ với quyền `T` mà không phát sinh thêm giao dịch nâng quyền `AcquirePerm (B -> T)` trên `io_mem_perf_acquire`.
  3. **Vì sao `Total Accesses` và `Pipeline Stall Cycles` (kéo theo `Avg Miss Penalty` biểu kiến) cao hơn**:
     - Trong `VtCPUAdapterV2.sv` (dòng 163–176), `totalAccessCnt` đếm **mọi chu kỳ `coreReqValid == 1`** (chứ không chỉ chu kỳ bắt tay `req && ready`), và `stallCycleCnt` đếm **mọi chu kỳ `coreReqValid && !io_mem_req_ready`** (bất kể do Hit FSM đang bận hay do Miss!).
     - Rocket `NonBlockingDCache` có đường ống SRAM 3 tầng **pipelined hoàn toàn (nhận 1 Hit / 1 chu kỳ, `req_ready = 1` liên tục)**, trong khi `fsm_nb` + `custom_tag_array` của `rtl_2` là **FSM tuần tự nhiều chu kỳ (`STATE_IDLE` $\rightarrow$ `STATE_COMPARE` với `LATENCY = 2`, mất ~3–4 chu kỳ cho mỗi lượt tra cứu Hit, trong đó `io_mem_req_ready = 0` suốt 3 chu kỳ)**.
     - Trên `dhrystone` (nặng lệnh đọc/ghi chuỗi & con trỏ liên tiếp nhau), các cặp load/store sát nhau gặp `io_mem_req_ready = 0` trong 2–3 chu kỳ chờ Hit FSM tra cứu xong, tạo ra `72.787` chu kỳ bận đường ống (đồng thời cộng thêm vào `totalAccessCnt`: `187k + ~86k = 273k`). Khi lấy toàn bộ `72.787` chu kỳ bận Hit FSM này chia cho chỉ `44` lần miss sẽ ra con số biểu kiến `1654.25` (trong khi độ phạt miss thực tế từ L2 chỉ ~22 chu kỳ/miss).
     - Ngược lại, trên `mm`, các lệnh nhân-cộng dấu phẩy động `fmadd.d` xen giữa các lệnh load/store giúp che lấp độ trễ 3 chu kỳ của Hit FSM, nên tổng thời gian chạy `mm` đạt tới **93% hiệu năng của Rocket (`47.518` vs `44.167` chu kỳ)**.


---

## Mục 33: Xuất Bản Báo Cáo Tiến Độ Kỹ Thuật Toàn Diện (`.md` & `.pdf`) trong `/data/namcv10/Cache/report/`
- **Yêu cầu của người dùng:** Viết báo cáo tiến độ kỹ thuật theo đúng bố cục mẫu của người dùng (gồm bảng Metadata, Executive Highlights, Section 1 Kiến trúc tích hợp & giao thức TileLink-C 5 kênh, Section 2 Các lỗi phần cứng được phát hiện – chẩn đoán nguyên nhân – mã RTL khắc phục, Section 3 Kết quả kiểm thử 12 kịch bản & đối chiếu benchmark `dhrystone`/`mm` kèm phân tích vi kiến trúc, Section 4 Hướng tối ưu tiếp theo), tạo thư mục `/data/namcv10/Cache/report/` và xuất đồng thời **2 định dạng `.md` và `.pdf`**.
- **Chi tiết thực hiện:**
  1. Tạo bản Markdown chuẩn kỹ thuật tại [`custom_l1_dcache_integration_report.md`](file:///data/namcv10/Cache/report/custom_l1_dcache_integration_report.md) (~27 KB).
  2. Chuyển đổi sang HTML định kiểu bảng biểu/khối mã nguồn và kết xuất bản PDF A4 (10 trang, 373 KB, đã kiểm tra trực quan từng trang qua `pdftoppm`) tại [`custom_l1_dcache_integration_report.pdf`](file:///data/namcv10/Cache/report/custom_l1_dcache_integration_report.pdf).


---

## Mục 34: Đánh Giá Ưu / Nhược Điểm, Chấm Điểm Đối Chiếu & Kết Luận Giữa Custom Cache (`rtl_2` TL-C) và VtCPU Baseline (`NonBlockingDCache`)
- **Câu hỏi của người dùng:** `"Tell me what advantages and disadvantages the current cache has compared to the VtCPU cache? How many points does it win by? Which cache is better at the present time?"` (So sánh ưu/nhược điểm của Custom Cache hiện tại với cache gốc của VtCPU, thắng ở bao nhiêu điểm/hạng mục, và tại thời điểm hiện tại cache nào tốt hơn?).
- **Tóm tắt phân tích kỹ thuật & bảng điểm đối chiếu đã phản hồi (bằng tiếng Anh trên terminal):**
  - **3 Ưu điểm vượt trội mà Custom Cache (`rtl_2`) đang THẮNG VtCPU (`NonBlockingDCache`):**
    1. **Tỷ lệ Miss thấp hơn rõ rệt trên cả 2 benchmark**: Thắng `-4,3%` số lần miss trên `dhrystone` (`44` vs `46`) và thắng đậm **`-20,8%` số lần miss trên `mm` (`270` vs `341`)** nhờ xin thẳng quyền độc quyền `Trunk (NtoT)` (triệt tiêu giao dịch nâng quyền `AcquirePerm B->T` khi ghi mảng `C[i][j]`) kết hợp chính sách điền way trống tuần tự + NMRU.
    2. **Mã RTL Verilog/SystemVerilog thuần, tường minh, độc lập với Chisel/Scala**: Dễ đọc, dễ sửa FSM/chính sách thay thế và tổng hợp ASIC/FPGA độc lập, vượt xa mã FIRRTL sinh tự động (`_GEN_*`) của Rocket.
    3. **Có sẵn nền tảng phần cứng mở rộng cho nghiên cứu**: Tích hợp sẵn khối Prefetcher phần cứng (`fetch_unit.sv`) và bảng ghép chuỗi MSHR 16 mục có chuyển tiếp byte Store-to-Load (`refill_line_buf`), giao thức 2 trạng thái (`N`/`T`) gọn nhẹ mà vẫn chuẩn 100% `TLMonitor_43`.
  - **4 Nhược điểm hiện tại của Custom Cache (`rtl_2`) so với VtCPU (`NonBlockingDCache`):**
    1. **Đường Hit chưa được pipeline (`1 Hit / ~4 chu kỳ` so với `1 Hit / 1 chu kỳ` của Rocket)**: `fsm_nb` giữ `req_ready = 0` trong 3 chu kỳ ở `STATE_COMPARE` (`CFG_LATENCY = 2`), làm `dhrystone` (nặng load/store sát nhau) chậm hơn `+36,7%` chu kỳ (`1.261` vs `1.724` Dhrystones/s), dù trên `mm` chỉ chậm hơn `+7,59%` (`606` vs `652 Mflops/GHz`).
    2. **Phát lệnh refill xuống L2 tuần tự trên 1 `source = 4'd0`**: Chưa tận dụng song song 8 mã `source = 0..7` trên kênh A như Rocket khi nhiều MSHR cùng miss khác dòng.
    3. **AMO (`M_XA_*`) chạy qua bộ vi tuần tự Đọc-Sửa-Ghi ở wrapper (~8–10 chu kỳ)** thay vì `AMOALU` nội tuyến 1 lượt trong SRAM như Rocket.
    4. **Chiến lược luôn xin quyền độc quyền `NtoT` & thanh ghi đệm 512-bit**: Tối ưu cho 1 nhân (`VtSingleCPUV2VerilatorConfig`), nhưng nếu lên hệ nhiều nhân chia sẻ dữ liệu chỉ-đọc sẽ gây bắn snoop qua lại nhiều hơn trạng thái `Branch (B)`; đồng thời tốn diện tích flip-flop 512-bit và thời gian mô phỏng Verilator hơn.
  - **Bảng chấm điểm 8 hạng mục (Thang 100 điểm):**
    - **VtCPU Baseline (`NonBlockingDCache`)**: **`85 / 100` điểm** (Thắng **4/8** hạng mục về thông lượng đường ống phần cứng; Hòa **1/8** về độ chuẩn xác kiến trúc).
    - **Custom Cache (`rtl_2` 5-Ch TL-C)**: **`82 / 100` điểm** (Thắng **3/8** hạng mục: **Tỷ lệ Hit/Giảm Miss (`+2đ`)**, **Tính mô-đun & khả năng tùy biến RTL (`+5đ`)**, **Khả năng mở rộng nghiên cứu (`+2đ`)** — tức gác trước **+9 điểm** ở nhóm thuật toán/kiến trúc mở, nhưng kém **-12 điểm** ở nhóm thông lượng đường ống chưa pipeline, chung cuộc sát nút **`82 vs 85` (-3 điểm)**).
  - **Kết luận thẳng thắn ở thời điểm hiện tại:**
    - Xét thuần **tốc độ chạy thực tế ngay lúc này**: **Cache gốc của VtCPU (`NonBlockingDCache`) đang tốt hơn** (`nhanh hơn 36,7%` trên `dhrystone` và `7,6%` trên `mm`) nhờ SRAM pipeline 1 chu kỳ/hit và 8 kênh `source` song song.
    - Xét về **hiệu quả giữ dữ liệu (Miss Rate) và nền tảng phát triển tiếp**: **Custom Cache đang thắng về thuật toán lưu trữ (`-20,8%` miss trên `mm`, đạt sẵn `92,9%` tốc độ Rocket trên `mm`)** và điểm nghẽn duy nhất khiến nó thua IPC chỉ nằm ở FSM tra cứu Hit 3 chu kỳ chưa pipeline — khi giảm `CFG_LATENCY` và pipeline hóa S0/S1, Custom Cache hoàn toàn có cơ sở bắt kịp hoặc vượt Rocket.


---

## Mục 35: Tổng Hợp Đánh Giá & Đề Xuất Lộ Trình Cải Tiến Để Custom Cache Giữ Nguyên Thế Mạnh Và Bắt Kịp / Vượt Qua Baseline VtCPU
- **Yêu cầu của người dùng:** `"Can you summarize this and suggest potential improvements so that the custom cache retains its advantages while matching or exceeding the baseline where it currently falls short?"` (Tóm tắt lại bức tranh đối chiếu và đề xuất các cải tiến cụ thể giúp Custom Cache giữ vững các ưu thế sẵn có đồng thời san bằng hoặc vượt qua Baseline ở những điểm đang thua).
- **Nội dung tóm tắt & 4 cải tiến trọng tâm đã đề xuất (phản hồi bằng tiếng Anh trên terminal):**
  1. **Tóm tắt cốt lõi (`82/100` vs `85/100`):**
     - **Giữ nguyên 3 thế mạnh đang thắng:** (a) Giảm mạnh số lần miss (`-20,8%` trên `mm`, `-4,3%` trên `dhrystone`) nhờ xin quyền độc quyền `NtoT` + điền way trống tuần tự & NMRU; (b) Chuẩn xác tuyệt đối 5 kênh TileLink-C (`TLMonitor_43`); (c) RTL SystemVerilog thuần, dễ mở rộng, có sẵn khung Prefetcher (`fetch_unit.sv`) và MSHR ghép chuỗi chuyển tiếp byte (`tl_mshr.sv`).
     - ** Xử lý đúng 3 điểm nghẽn đang mất điểm:** (a) Đường Hit FSM tuần tự 3 chu kỳ bận (`1 Hit / ~4 chu kỳ`); (b) Kênh A phát tuần tự trên 1 `source = 4'd0`; (c) AMO tuần tự nhiều chu kỳ ở wrapper & đệm thanh ghi 512-bit.
  2. **Lộ trình 4 cải tiến kỹ thuật (từ thắng nhanh đến vượt chuẩn Rocket):**
     - **Cải tiến 1 (Quick Win — Giảm `CFG_LATENCY: 2 -> 1` trong `cache_controller_nb.v` / `fsm_nb.v`):** Cắt bỏ chu kỳ chờ dư trong `STATE_COMPARE` vì `tag_mem` và `d_array` đã có dữ liệu đồng bộ ngay sau 1 chu kỳ, giảm một nửa số chu kỳ bận Hit mà không đụng tới NMRU hay `NtoT`.
     - **Cải tiến 2 (Đột phá cốt lõi — Pipeline hóa đường Hit S0/S1 `1 Hit / 1 Chu kỳ` + Store Buffer 1 mục):** Đưa địa chỉ đọc `tag_mem`/`d_array` ngay tại Pha S0 (`io_cpu_req_fire`), so khớp 8 way & xuất dữ liệu/ghi dữ liệu ở Pha S1 kèm mạch bypass Store-to-Load 1 mục. Khi đó `io_cpu_req_ready = 1` liên tục cho chuỗi Hit liên tiếp (triệt tiêu >98% trong số `72.787` chu kỳ stall của `dhrystone`), giúp san bằng IPC trên `dhrystone` và **vượt mặt Rocket trên `mm`** nhờ sẵn có ít hơn `20,8%` số lần miss.
     - **Cải tiến 3 (Đa luồng Miss song song thực thụ — Ánh xạ `mem_a_source = {1'b0, mshr_id}` cho `source = 4'd0..4'd7` & ghi thẳng từng beat 64-bit vào SRAM):** Mở khóa 8 giao dịch `AcquireBlock` bay song song xuống L2 (hợp lệ hoàn toàn với `TLMonitor_43`), đồng thời ghi từng beat `GrantData` theo `beat_idx` trực tiếp vào bank 64-bit của `data_array.v` để bỏ các thanh ghi đệm 512-bit tốn diện tích/chậm mô phỏng.
     - **Cải tiến 4 (Vượt ngưỡng Baseline — Bật Hardware Next-Line Prefetcher có rào bảo vệ địa chỉ DRAM/4KB trong `fetch_unit.sv` + Tích hợp `AMOALU` nội tuyến tầng S1):** Chặn prefetch trong dải `[0x8000_0000, 0xC000_0000)` không vượt ranh giới trang 4 KiB để kéo tỷ lệ miss trên `mm`/streaming xuống thấp hơn nữa (Rocket mặc định không có L1 prefetcher), và rút ngắn AMO Hit từ ~8–10 chu kỳ xuống 2 chu kỳ.
  3. **Điểm số kỳ vọng sau nâng cấp:** Đưa Custom Cache từ **`82 / 100` lên `~94 / 100`**, vượt qua Baseline Rocket (`85 / 100`) cả về tốc độ thực thi lẫn tỷ lệ trúng cache và tính mở rộng.


---

## Mục 36: Lập Kế Hoạch Kỹ Thuật Chi Tiết 4 Giai Đoạn (Upgrade Plan) Để Nâng Cấp Custom Cache Vượt Qua VtCPU Baseline Cache
- **Phản hồi của người dùng:** `"What is this? What I need is a plan to upgrade the custom cache to make it better than the VtCPU cache. Please answer me again."` — Người dùng cần một **Bản Kế Hoạch Triển Khai Nâng Cấp RTL cụ thể từng giai đoạn, từng file, từng thay đổi phần cứng và mốc kiểm chứng** (theo đúng phong cách làm việc từng bước rõ ràng trước đó), thay vì bảng tóm tắt khái niệm chung chung.
- **Phát hiện quan trọng khi rà soát chu kỳ thực tế trong RTL (`tag_array.v`, `fsm_nb.v`, `l1_dcache_wrapper.sv`):**
  - Hiện tại một lệnh Hit mất **4 chu kỳ (3 chu kỳ bận)**:
    - Chu kỳ 0: `l1_dcache_wrapper.sv` chốt địa chỉ S0 vào `s1_addr_q` (chưa đọc SRAM).
    - Chu kỳ 1: `tag_array.v` ở `STATE_IDLE` mới chốt `addr_keep <= fsm_addr`, nhưng dòng 177 lại đọc `tag_mem[current_set_idx]` lấy từ `addr_keep` (địa chỉ cũ!) và chưa bật `arr_valid` cho `data_array` $\rightarrow$ **lãng phí trắng 1 chu kỳ không đọc SRAM!**
    - Chu kỳ 2: `STATE_COMPARE` (`counter = 0`) mới thực sự đọc `tag_mem` và `data_array` (`XILINX_LOW` = 1 chu kỳ).
    - Chu kỳ 3: `STATE_COMPARE` (`counter = 1`, `tag_access_done = 1`) mới so khớp `way_hit` và trả dữ liệu.
- **Kế hoạch Nâng cấp 4 Giai đoạn đã trình bày chi tiết cho người dùng (bằng tiếng Anh trên terminal):**
  - **Phase 1 — Xóa chu kỳ đọc trễ `addr_keep` & rút `CFG_LATENCY: 2 -> 1` (4 file: `tag_array.v`, `data_array.v`, `fsm_nb.v`, `cache_controller_nb.v`):** Đọc `tag_mem` và `data_array` ngay tại `STATE_IDLE` bằng `fsm_addr` thay vì `addr_keep`, bỏ `counter_offset` dư thừa để trả Hit ngay ở chu kỳ đầu của `STATE_COMPARE` (`4 chu kỳ -> 2 chu kỳ`). Mốc đạt được: giảm >60% stall trên `dhrystone`, cân bằng tốc độ `mm` với Rocket.
  - **Phase 2 — Pipeline hóa đường Hit S0/S1 `1 Hit / 1 Chu kỳ` + Store Buffer 2 mục & `AMOALU` nội tuyến (5 file: `l1_dcache_wrapper.sv`, `cache_controller_nb.v`, `fsm_nb.v`, `tag_array.v`, `data_array.v`):** Khởi phát đọc `tag_mem` + `data_array` ngay ở Pha S0 (`s0_fire`), so khớp 8 way ở Pha S1; Read Hit trả ngay sau 1 chu kỳ (`io_cpu_req_ready = 1` liên tục); Write Hit đẩy vào **Store Buffer 2 mục có mạch CAM chuyển tiếp byte sang Load (Store-to-Load Forwarding)** để không gây xung đột cổng SRAM đơn với lệnh đọc S0 kế tiếp, và xả xuống `data_array` vào chu kỳ rỗi; tích hợp `compute_amo_dword` ngay tại S1 (AMO Hit còn 2 chu kỳ). Mốc đạt được: san bằng/vượt Rocket trên `dhrystone` (`<= 289.000` chu kỳ) và **vượt Rocket trên `mm`** (`~41.500–42.500` vs `44.167` chu kỳ).
  - **Phase 3 — Phát song song 8 MSHR qua `source = 4'd0..4'd7` & Chia 8 Bank 64-bit trong `data_array.v` (4 file: `tl_mshr.sv`, `cache_system_tl_top.sv`, `read_controller.v`, `data_array.v`):** Cho phép phát tối đa 8 lệnh `AcquireBlock` chồng lấp trên Kênh A (`d_bits_source[2:0]` định tuyến `GrantData` về đúng MSHR) và ghi từng beat 64-bit thẳng vào bank SRAM tương ứng (xóa bỏ đệm 512-bit flip-flop).
  - **Phase 4 — Kích hoạt Hardware Next-Line Prefetcher có rào bảo vệ vùng DRAM & trang 4 KiB (`fetch_unit.sv`, `cache_controller_nb.v`, `register_file.v`):** Phát prefetch nền khi còn $\ge 2$ MSHR rỗi, không vượt biên 4 KiB (`addr[11:6] != 6'h3F`), kéo số miss trên `mm` từ `270` xuống `~140–180` (thấp hơn gần một nửa so với `341` của Rocket, nơi Rocket không có L1 prefetcher).


---

## Mục 37: Bắt Đầu Phase 1 Theo Từng File — Phân Tích Chi Tiết & Đề Xuất Sửa Đổi File 1 (`rtl_2/tag_array.v`)
- **Xác nhận từ người dùng:** `"I agree file-by-file with phase 1."` — Đồng ý triển khai Phase 1 theo quy trình đi qua từng file một (giải thích rõ lý do vi kiến trúc, đối chiếu mã Before/After rồi mới cập nhật, đúng theo phương pháp làm việc chung ở giai đoạn tích hợp).
- **Phát hiện bổ sung khi kiểm tra `counter_offset.v` và `l1_dcache_wrapper.sv`:**
  1. Trong [`counter_offset.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/counter_offset.v), đầu ra `done` là thanh ghi chốt trễ thêm 1 chu kỳ sau khi `counter == COUNT_LIMIT`. Do đó với `LATENCY = 2` (`COUNT_LIMIT = 1`), `tag_array.v` thực tế đã bị kẹt trong `STATE_COMPARE` suốt **3 chu kỳ bận liên tiếp** ($T_1 \rightarrow T_2 \rightarrow T_3$, cộng $T_0$ ở `STATE_IDLE` = **4 chu kỳ/lần tra cứu**)!
  2. Ngoài 4 file lõi, tham số mặc định `parameter LATENCY = 2` nằm ở đầu chuỗi phân cấp tại [`l1_dcache_wrapper.sv`](file:///data/namcv10/Cache/Cache_Full/rtl_2/l1_dcache_wrapper.sv#L23) và [`cache_system_tl_top.sv`](file:///data/namcv10/Cache/Cache_Full/rtl_2/cache_system_tl_top.sv#L35), nên cần cập nhật đồng bộ ở bước cuối của Phase 1 để `VtCPUTile` truyền `LATENCY = 1` xuyên suốt từ trên xuống.
- **Nội dung đề xuất chi tiết cho File 1 của Phase 1 — [`tag_array.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/tag_array.v) (trình bày bằng tiếng Anh để người dùng duyệt trước khi sửa):**
  1. **Thay đổi 1 (Đọc đồng bộ `tag_mem` ngay tại `STATE_IDLE` — dòng 136–180):** Thêm `fsm_set_idx = fsm_addr[11:6]` và `read_set_idx = (cur_state == STATE_IDLE) ? fsm_set_idx : current_set_idx` để `tag_data[k] <= tag_mem[read_set_idx][k]` nạp đúng set ngay ở sườn xung $T_0 \rightarrow T_1$ (đồng thời với `d_array` vốn đã đọc theo `fsm_addr` ở $T_0$), thay vì đọc nhầm `addr_keep` cũ.
  2. **Thay đổi 2 (Bỏ 2 chu kỳ chờ dư của `counter_offset` khi `LATENCY = 1` — dòng 27–29 & 126–135):** Đổi mặc định `` `define CFG_LATENCY 1 `` và dùng khối `generate if (LATENCY <= 1) assign tag_access_done = 1'b1; else ...` để ngay tại chu kỳ đầu tiên của `STATE_COMPARE` ($T_1$), `tag_access_done = 1'b1` cho phép so khớp `way_hit` và trả Hit tức thì (**rút từ 3 chu kỳ bận xuống đúng 1 chu kỳ bận — giảm 67% chu kỳ bận đường Hit!**).
  3. **Thay đổi 3 (Xuất tín hiệu bảo vệ `evict_buf_valid` chống tranh chấp Snoop Kênh B):** Đảm bảo khi vừa vào `STATE_COMPARE` ($T_1$) gặp Dirty Miss mà `write_ready == 0`, `cache_controller_nb` chỉ mở `snoop_can_accept` từ chu kỳ $T_2$ trở đi sau khi `evict_data_buf` đã chốt an toàn dòng nạn nhân 512-bit.


---

## Mục 38: Hoàn Tất Mã Nguồn Phase 1 (`LATENCY = 1` + Đọc Tag `STATE_IDLE`), Pass `12/12` Smoke Test & Tạo Script Kiểm Thử Theo Từng Phase (`run_phase_test.sh`)
- **Yêu cầu của người dùng:** `"I want to run tests after each phase. Can the Phase 1 edits you just mentioned be run right away? If so, please provide the execution script."` — Muốn chạy kiểm thử ngay sau mỗi Phase, hỏi liệu các thay đổi của Phase 1 có thể chạy kiểm thử ngay bây giờ không và yêu cầu cấp script thực thi.
- **Chi tiết thực hiện:**
  1. **Áp dụng đồng bộ toàn bộ chỉnh sửa của Phase 1** lên các file RTL để có thể chạy ngay lập tức (vì `l1_dcache_wrapper.sv` truyền tham số `LATENCY` từ đỉnh xuống):
     - [`tag_array.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/tag_array.v): Đặt `` `define CFG_LATENCY 1 ``, dùng `read_set_idx = (cur_state == STATE_IDLE) ? fsm_set_idx : current_set_idx` nạp `tag_data[k]` ngay tại `STATE_IDLE` đồng thời với `data_array`, và thêm khối `generate if (LATENCY <= 1) assign tag_access_done = (cur_state == STATE_COMPARE);` triệt tiêu 2 chu kỳ chờ dư của `counter_offset` (**rút chu kỳ bận đường Hit từ 3 xuống 1 chu kỳ, giảm 67%**).
     - [`cache_controller_nb.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/cache_controller_nb.v): Đặt `` `define CFG_LATENCY 1 `` và sửa `tag_evict_stalled = tag_array.evict_buf_valid && !evict_ready` bảo vệ dữ liệu nạn nhân bẩn ở chu kỳ đầu `STATE_COMPARE` không bị Snoop Kênh B tranh cổng đọc.
     - [`data_array.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/data_array.v), [`fsm_nb.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/fsm_nb.v), [`cache_system_tl_top.sv`](file:///data/namcv10/Cache/Cache_Full/rtl_2/cache_system_tl_top.sv), [`l1_dcache_wrapper.sv`](file:///data/namcv10/Cache/Cache_Full/rtl_2/l1_dcache_wrapper.sv): Đồng bộ `CFG_LATENCY = 1` và `parameter LATENCY = 1` xuyên suốt từ đỉnh wrapper xuống toàn hệ thống.
  2. **Kiểm chứng sơ bộ trong Sandbox (`iverilog` + `vvp`):** Chạy bộ kiểm thử 12 kịch bản TileLink-C 5 kênh $\rightarrow$ **`12/12 PASSED`** ngay lần đầu tiên!
  3. **Lưu trữ mốc cũ & Tạo script thực thi dùng chung cho mọi Phase [`run_phase_test.sh`](file:///data/namcv10/Cache/compare/run_phase_test.sh):**
     - Sao lưu kết quả trước nâng cấp sang `/data/namcv10/Cache/compare/results/custom_phase0/` và chép `tb_l1_dcache_smoke.sv` vào `/data/namcv10/Cache/compare/tb_l1_dcache_smoke.sv`.
     - Script `/data/namcv10/Cache/compare/run_phase_test.sh phase1` tự động chạy 3 bước: **(Bước 1)** 12 bài smoke test `iverilog`, **(Bước 2)** Biên dịch lại `simulator-chipyard.harness-VtSingleCPUV2VerilatorConfig-custom-cache` (`USE_CUSTOM_CACHE=1`), **(Bước 3)** Chạy `dhrystone` & `mm` lưu vào `results/phase1/` và in bảng đối chiếu **3 cột**: `VtCPU (Baseline)` vs `Custom (Phase 0)` vs `Custom (phase1)`.


---

## Mục 39: Tổng Hợp & Phân Tích Kết Quả Đột Phá Của Phase 1 Trên Chipyard Verilator (`dhrystone` & `mm`)
- **Kết quả thực tế từ người dùng sau khi chạy `/data/namcv10/Cache/compare/run_phase_test.sh phase1`:**
  1. **Bài `mm` (Matrix Multiplication — ĐÃ BẮT KỊP 100% TỐC ĐỘ & VƯỢT TRỘI VỀ CHỈ SỐ CACHE SO VỚI VtCPU):**
     - `minstret = 24.428` (khớp tuyệt đối 100%).
     - **Thông lượng & Chu kỳ (`mcycle`)**: Giảm từ `47.518` xuống **`44.168` chu kỳ** (chỉ chênh đúng **1 chu kỳ / `0,002%`** so với `44.167` của VtCPU!), đạt **`652 Mflops @ 1 GHz` và `IPC = 0.5531` ngang bằng tuyệt đối 100% với Rocket `NonBlockingDCache`!**
     - **Stall Cycles**: Giảm **97,2%** so với Phase 0 (`20.556 -> 571`), và **thấp hơn tới 67,5% (ít hơn 3,1 lần!) so với `1.755` chu kỳ stall của VtCPU Baseline!**
     - **Cache Misses & AMAT**: Chỉ **`269` misses** so với `341` của VtCPU (**giảm `21,1%` số miss**), kéo **AMAT xuống `1.0017` chu kỳ — thắng trực tiếp AMAT `1.0053` của VtCPU!**
  2. **Bài `dhrystone` (Xóa bỏ 96,7% khoảng cách chu kỳ so với VtCPU):**
     - `minstret = 213.024` (khớp tuyệt đối 100%).
     - **Thông lượng & Chu kỳ (`mcycle`)**: Giảm mạnh **102.902 chu kỳ** từ `396.324` xuống **`293.422` chu kỳ** (`1.261 -> 1.704 Dhrystones/s`, `IPC: 0.5375 -> 0.7260`), **thu hẹp 96,7% khoảng cách với VtCPU** (`289.919` chu kỳ, hiện chỉ còn cách VtCPU đúng `3.503` chu kỳ hay **`1,21%`**!).
     - **Stall Cycles**: Giảm **88,8%** từ `72.787` xuống còn **`8.146` chu kỳ**.
     - **Cache Misses & Miss Rate**: Giữ nguyên **`44` misses (`0,0231%`)**, thắng VtCPU (`46` misses, `0,0246%`) trên cả số lượng tuyệt đối lẫn tỷ lệ phần trăm!
- **Ý nghĩa vi kiến trúc cho bước tiếp theo (Phase 2):**
  - Khoảng cách nhỏ còn lại trên `dhrystone` (`+3.503` chu kỳ / `8.146` chu kỳ stall) đến từ **1 chu kỳ bận duy nhất còn lại ở `STATE_COMPARE`** khi CPU phát 2 lệnh đọc/ghi sát sạt ở chu kỳ `N` và `N+1`. Khi triển khai **Phase 2 (Pipeline S0/S1 `1 Hit / 1 Chu kỳ` + Store Buffer 2 mục + Inline S1 `AMOALU`)**, chu kỳ bận cuối cùng này sẽ được xóa bỏ để Custom Cache chính thức **vượt mặt VtCPU trên cả `dhrystone` lẫn `mm`**.


---

## Mục 40: Hoàn Tất Mã Nguồn Phase 2 (Pipeline S0/S1/S2 `1 Hit / 1 Chu kỳ` + Store Buffer 4 Mục Có Store-to-Load Byte Forwarding + Inline S1 `AMOALU` + Early Store Hit Ack `T+1`) & Pass `15/15` Smoke Test
- **Yêu cầu của người dùng:** `"Proceed with phase 2."` — Triển khai tiếp Phase 2 để đạt thông lượng đỉnh **1 Hit / 1 Chu kỳ** liên tục không bọt trễ (zero-bubble) và vượt mặt VtCPU Baseline trên cả `dhrystone` lẫn `mm`.
- **Các bất biến giao thức quan trọng được kiểm chứng từ `VtCPUAdapterV2.scala` (chỉ đọc, không sửa Scala):**
  1. **`VtCPULdShimV2` yêu cầu phản hồi Load (`M_XRD`) tối thiểu ở chu kỳ `T+2` (`Stage S2`):** Trong `VtCPUAdapterV2.scala` (dòng 171–203), `accepted` gán `outstanding(idQ) := true.B` ở đúng chu kỳ `T+2` (`atS2`), và `when (respV)` ghi đè về `false.B` ở sau nó. Nếu trả Load Hit sớm ở `T+1`, `outstanding(idQ)` sẽ bị bật lại thành `true.B` ở `T+2` gây rò rỉ vĩnh viễn slot `ldbuf`. Do đó mọi Load Hit và AMO Hit trên đường nhanh được chốt qua thanh ghi `s2_hit_resp_q` để trả đúng tại **`T+2`** (bằng giới hạn pháp lý tối thiểu của Rocket).
  2. **`VtCPUStoreShimV2` cho phép xác nhận Store Hit sớm hợp pháp ngay tại `T+1` (`s1_early_store_ack`) và bắt buộc giữ `io_cpu_store_pending = 1'b0`:** Tại `T` (`s0_fire`), `uSt` đã chuyển sang trạng thái `sWait` nên ở `T+1` có thể nhận `io_cpu_resp_valid` ngay khi bus phản hồi rảnh (tiết kiệm **1 chu kỳ cho mỗi lệnh Store Hit** so với Rocket!), hoặc tự động lùi an toàn sang `s2_hit_resp_q` (`T+2`) nếu bus phản hồi đang bận bởi lệnh Load trước đó. Đồng thời `io_cpu_ordered` được bổ sung điều kiện `&& cache_stb_empty && !s2_hit_resp_valid_q` để bảo đảm tuần tự bộ nhớ tuyệt đối cho `FENCE` / `VtCPUFlushFsmV2`.
- **Chi tiết chỉnh sửa trên 5 file RTL trong `/data/namcv10/Cache/Cache_Full/rtl_2/`:**
  1. **[`data_array.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/data_array.v):**
     - Tách riêng cổng chọn way đọc `read_way` khỏi cổng chọn way ghi `way` (`assign out_data = out_data_array[read_way]`), cho phép Store Buffer xả dữ liệu vào `stb_way[0]` ở cạnh xung nhịp kế tiếp hoàn toàn độc lập với phép mux đọc `s1_hit_way` ở Stage S1.
     - Loại bỏ vòng lặp tổ hợp 512-bit dư thừa từ `out_data -> in_data` trên các byte lane có `wren == 0` (`assign in_data = data;`), giúp tăng tốc độ mô phỏng Verilator.
  2. **[`tag_array.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/tag_array.v):**
     - Bổ sung giao diện đường nhanh `s0_read_en`, `s0_addr`, `s1_addr`, `s1_hit_commit`, `s1_hit_write`, `s1_hit`, `s1_hit_way` cùng bộ mã hóa ưu tiên `u_s1_hit_enc`: đọc đồng bộ 8 way tag ngay tại Stage S0 (`s0_fire`), so khớp tag tức thì tại Stage S1 và cập nhật `dirty_reg` + `MRU` ngay trong 1 chu kỳ.
  3. **[`cache_controller_nb.v`](file:///data/namcv10/Cache/Cache_Full/rtl_2/cache_controller_nb.v):**
     - Thiết kế **Bộ đệm ghi nén 4 mục (`STB_DEPTH = 4`)** lưu `{valid, addr, way, wdata, wmask}` cho mọi Store Hit và AMO Hit tại Stage S1.
     - Tự động xả ngầm (`stb_drain_fire`) `STB[0]` xuống `d_array` trên mọi chu kỳ Stage S0 không đọc `d_array` (bao gồm cả các chu kỳ S0 là lệnh Store và chu kỳ rảnh — giúp chuỗi Store liên tiếp không bao giờ làm đầy STB!).
     - Tích hợp mạch **Store-to-Load Byte Forwarding theo đúng thứ tự tuổi (`STB[0] -> STB[3]`)** đè từng byte khớp địa chỉ `[31:3]` lên từ 64-bit đọc ra từ `d_array` ngay tại Stage S1 với **0 chu kỳ trễ**.
     - Khóa đồng bộ an toàn: yêu cầu `stb_empty` trước khi nhận lệnh vào Slow-Path Miss/Eviction, Refill Commit hoặc Snoop Kênh B để dữ liệu trong `d_array` luôn mới nhất 100% trước khi trục xuất `ReleaseData` hoặc trả `ProbeAckData`.
  4. **[`cache_system_tl_top.sv`](file:///data/namcv10/Cache/Cache_Full/rtl_2/cache_system_tl_top.sv):** Nối xuyên suốt toàn bộ giao diện Fast-Path S0/S1 và `stb_empty` từ wrapper xuống `cache_controller_nb`.
  5. **[`l1_dcache_wrapper.sv`](file:///data/namcv10/Cache/Cache_Full/rtl_2/l1_dcache_wrapper.sv):**
     - Khởi chạy đọc SRAM ở Stage S0 (`s0_fire`), phân giải Hit ở Stage S1 (`s1_fast_hit_fire`) giữ `io_cpu_req_ready = 1` liên tục mỗi chu kỳ (**1 Hit / 1 Chu kỳ**).
     - Tính toán trực tuyến **Inline RV64A `AMOALU`** ngay tại Stage S1 cho các lệnh AMO Hit (hoàn tất chỉ trong **2 chu kỳ** thay vì 8 chu kỳ của FSM nối tiếp!), đẩy giá trị mới vào `STB` và trả giá trị cũ qua `s2_hit_resp_q` ở `T+2`.
     - Khi gặp S1 Miss, chuyển giao mượt mà (`s1_fast_eligible_q <= 0`) sang Slow-Path MSHR / AMO FSM đã kiểm chứng.
- **Mở rộng bộ kiểm thử độc lập [`tb_l1_dcache_smoke.sv`](file:///data/namcv10/Cache/compare/tb_l1_dcache_smoke.sv) lên 15 kịch bản & Cập nhật [`run_phase_test.sh`](file:///data/namcv10/Cache/compare/run_phase_test.sh):**
  - Bổ sung **Test 13** (8 lệnh Load Hit liên hoàn trong 8 chu kỳ liên tiếp không nghỉ, kiểm tra `io_cpu_req_ready == 1`), **Test 14** (`Store -> Store -> Load -> Load` 4 chu kỳ liên tiếp đè byte bán phần tới cùng địa chỉ, kiểm chứng Store-to-Load Byte Forwarding theo thứ tự tuổi + Early Store Ack), và **Test 15** (`AMOADD.D` Hit 2 chu kỳ nối tiếp ngay sau bởi Load Hit đọc dữ liệu forward từ STB).
  - Kết quả chạy `iverilog` + `vvp` trong Sandbox: **`15/15 SMOKE TESTS PASSED SUCCESSFULLY`** với 0 lỗi và 0 cảnh báo trên các module mới!
  - Nâng cấp `run_phase_test.sh` tự động in bảng đối chiếu **4 cột** (`VtCPU Baseline | Custom Phase 0 | Custom Phase 1 | Custom phase2`) khi chạy `/data/namcv10/Cache/compare/run_phase_test.sh phase2`.


---

## Mục 41: Tổng Hợp & Phân Tích Kết Quả Cột Mốc Phase 2 — Custom Cache CHÍNH THỨC VƯỢT MẶT VtCPU Baseline Trên Cả `dhrystone` Lẫn `mm`!
- **Kết quả thực tế từ người dùng sau khi chạy `/data/namcv10/Cache/compare/run_phase_test.sh phase2`:**
  1. **Bài `dhrystone` (CHÍNH THỨC ĐÁNH BẠI VtCPU Rocket `NonBlockingDCache`):**
     - `minstret = 213.024` (khớp tuyệt đối 100% kiến trúc).
     - **Chu kỳ (`mcycle`) & Hiệu năng:** Giảm xuống còn **`280.948` chu kỳ** so với `289.919` của VtCPU Baseline (**nhanh hơn VtCPU `-8.971` chu kỳ**, và giảm tổng cộng `-115.376` chu kỳ so với Phase 0!).
     - **Điểm số Benchmark & IPC/CPI:** Đạt **`1.779 Dhrystones/s`** (vượt `1.724` của VtCPU `+55 Dhrystones/s`), **`IPC = 0.7582`** vs `0.7348` (**cao hơn VtCPU `+3,19%`**), **`CPI = 1.3189`** vs `1.3609`.
     - **Tổng chu kỳ giữ `coreReqValid` (`Total L1 D$ Accesses`):** Giảm từ `187.103` (VtCPU) xuống **`169.173`** (`-17.930` chu kỳ chờ của lõi nhờ cơ chế `T+1` Early Store Hit Ack hoàn tất lệnh Store nhanh hơn Rocket 1 chu kỳ!).
     - **Cache Misses & Pipeline Stalls:** Duy trì **`44` misses** (ít hơn `46` của VtCPU), `Pipeline Stall Cycles` sụt giảm **96,9%** so với Phase 1 (`8.146 -> 251`, giảm **99,66%** so với `72.787` ở Phase 0), kéo `AMAT` từ `1.0427` xuống **`1.0015` chu kỳ**!
  2. **Bài `mm` (Matrix Multiplication — CHÍNH THỨC VƯỢT QUA VtCPU CẢ VỀ TỐC ĐỘ LẪN TỶ LỆ HIT):**
     - `minstret = 24.428` (khớp tuyệt đối 100% kiến trúc).
     - **Chu kỳ (`mcycle`) & Mflops:** Giảm xuống còn **`43.651` chu kỳ** so với `44.167` của VtCPU Baseline (**nhanh hơn VtCPU `-516` chu kỳ**!), nâng hiệu năng tính toán dấu chấm động từ `652` lên **`659 Mflops @ 1 GHz`**, **`IPC = 0.5596`** vs `0.5531` (**`+1,18%`**), **`CPI = 1.7869`** vs `1.8080`.
     - **Cache Misses & Miss Rate:** Giữ vững ưu thế **`269` misses (`0,0837%`)** so với `341` misses (`0,1039%`) của VtCPU (**ít hơn `21,1%` số miss**).
- **Giải mã chi tiết 2 chỉ số phụ còn sát nút (`Pipeline Stall Cycles` & `Verilator Walltime`) làm bàn đạp cho Phase 3:**
  - Trong Phase 2, mỗi khi gặp S1 Fast-Path Miss (`44` lần ở `dhrystone`, `269` lần ở `mm`), wrapper giữ `io_cpu_req_ready = 0` trong cửa sổ chuyển giao `S1 -> Slow-Path` (`~3` chu kỳ) cộng với cửa sổ ghi trả Refill (`refill_commit_window` `~3,5` chu kỳ), tạo ra `251` chu kỳ stall ở `dhrystone` (vs `195` của VtCPU) và `1.786` chu kỳ stall ở `mm` (vs `1.755` của VtCPU). Đồng thời mảng dữ liệu `xilinx_single_port_ram_no_change` rộng 512-bit × 64 byte-lane khiến thời gian mô phỏng C++ của Verilator tốn `272s–330s`.
  - Khi sang **Phase 3 (Đa luồng TileLink-C đồng thời `source = 0..7` cho 8 MSHR + Rút gọn cửa sổ Miss/Refill + Tối ưu SRAM Data Array phân băng 64-bit)** và **Phase 4 (Next-Line Hardware Prefetcher có bảo vệ biên trang 4 KiB)**, Custom Cache sẽ thắng tuyệt đối trên **100% mọi hàng chỉ số** (kể cả `Pipeline Stall Cycles`, `AMAT` và tốc độ mô phỏng Verilator).

## Mục 42 — Phase 3: Refill Engine 8-slot đa nguồn + T+1 miss handoff + gộp process SRAM

**Yêu cầu người dùng:** "Process phase 3" / "continue phase 3".

**Đã thực hiện:**
- `tl_mshr.sv`: thêm cổng `deq_has_next`.
- `cache_controller_nb.v`: bỏ `read_controller`, `fetch_unit`, `secure_address_translator`, `fill_pulse_q`, `deq_started_q`; thêm giao diện refill trực tiếp (`refill_req_*`, `refill_commit_*`, `refill_grant_ack_*`); `fill_valid = return_commit`; `refill_sram_busy` chỉ giữ pipeline khi commit/replay có store hoặc chuỗi kế tiếp.
- `cache_system_tl_top.sv`: engine TileLink-C 8 slot (source = MSHR id 0..7), arbiter A/E có khoá payload, nhận D theo source, `mshr_empty` gồm cả GrantAck đang chờ.
- `l1_dcache_wrapper.sv`: `s1_need_slow` để chuyển miss sang slow-path ngay tại T+1.
- `xilinx_single_port_ram_no_change.v`, `tag_array.v`: gộp các process (đã làm trước đó).
- `tb_l1_dcache_smoke.sv`: responder chấp nhận AcquireBlock với source 0..7 (!source[3]) và trả GrantData đúng source.
- `run_phase_test.sh`: bảng 5 cột (thêm Phase 2) khi chạy phase3.

**Kiểm chứng:** iverilog smoke test 15/15 PASSED. Chưa chạy Chipyard Verilator (người dùng chạy `run_phase_test.sh phase3`). Chưa có test đồng thời nhiều AcquireBlock (responder tb vẫn tuần tự).


## Mục 43 — Kết quả Chipyard Verilator Phase 3

- dhrystone: 280,930 cycles (VtCPU 289,919, -3.10%), stall 167 (VtCPU 195), AMAT 1.0010 (bằng VtCPU), walltime 124.15s (từ 272.48s ở Phase 2).
- mm: 43,651 cycles (VtCPU 44,167, -1.17%), stall 1,057 (VtCPU 1,755), AMAT 1.0033 (VtCPU 1.0053), walltime 147.24s (VtCPU 171.71s).
- Miss 44/270 (VtCPU 46/341). Phase 3 bằng hoặc tốt hơn VtCPU ở mọi chỉ số chính.
