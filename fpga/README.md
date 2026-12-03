# ZCU102 Bring-up Package: VtCPU + Custom L1 D-Cache

## 1. Nội dung gói
- `vtcpu_custom_cache_zcu102.bit`: Bitstream Vivado 2024.2 cho ZCU102 (WNS = +0.431ns).
- `psu_init.tcl`: Cấu hình Zynq UltraScale+ PS (50MHz PL Clock, DDR4 controller).
- `bringup_custom_cache_zcu102.tcl`: Kịch bản nạp và bring-up XSDB.
- `run_bringup.sh`: Shell wrapper tự động kích hoạt XSDB và nạp bitstream.
- `zcu102_custom_cache_pins.xdc`: Master pin constraints cho Bank 64 và UART/Reset.

## 2. Thông số kết nối mặc định
- Target Server: `tcp:172.16.36.2:3120`
- Cáp JTAG Serial: `210308A65523`
- Tốc độ UART: `115200 8N1` (ZCU102 CP2108 USB-UART, Interface 0 / `/dev/ttyUSB0`)

## 3. Lệnh nạp phần cứng
```bash
# Nạp bitstream và khởi tạo chip:
./run_bringup.sh

# Hoặc nạp bitstream kèm phần mềm ELF vào DDR4 (0x8000_0000):
./run_bringup.sh /path/to/binary.riscv
```
