#!/usr/bin/env bash
set -euo pipefail

BIN_FILE="${1:-/data/namcv10/Cache/fpga/benchmarks/dhrystone_fpga.bin}"
XSDB_BIN="/tools/Xilinx/Vitis/2024.2/bin/xsdb"
if [ ! -x "$XSDB_BIN" ]; then
    XSDB_BIN="/tools/Xilinx/Vivado/2024.2/bin/xsdb"
fi

"$XSDB_BIN" << EOF
connect -url tcp:172.19.25.2:3121
targets -set -nocase -filter {name =~ "*PSU*" && jtag_cable_name =~ "*210308ABA281*"}
configparams force-mem-accesses 1

set pl0_chk [mrd -value -force 0xFF5E00C0]
set rst_chk [mrd -value -force 0xFF5E023C]
puts [format "Pre-check: PL0_REF_CTRL=0x%08X, RST_LPD_TOP=0x%08X" \$pl0_chk \$rst_chk]
if {[expr {\$pl0_chk & 0x01000000}] == 0 || [expr {\$rst_chk & 0x00080000}] != 0} {
    puts "ERROR: PL0 clock is OFF or AFI_FM6 is in reset! Run run_bringup.sh first."
    disconnect
    exit 1
}

puts "Clearing tohost/mcycle/minstret and loading $BIN_FILE to 0x80000000..."
mwr -force 0x80001000 0x00000000
mwr -force 0x80001004 0x00000000
mwr -force 0x80001010 0x00000000
mwr -force 0x80001014 0x00000000
mwr -force 0x80001018 0x00000000
mwr -force 0x8000101C 0x00000000
dow -data -force $BIN_FILE 0x80000000

puts "Enabling EMIO GPIO Bank 5 bit 31 (DIRM_5/OEN_5) and pulsing pl_resetn0..."
mwr -force 0xFF0A002C 0x80008000
mwr -force 0xFF0A0344 0x80000000
mwr -force 0xFF0A0348 0x80000000
mwr -force 0xFF0A0054 0x00000000
after 50
mwr -force 0xFF0A0054 0x80000000
after 1000

set dirm5  [mrd -value -force 0xFF0A0344]
set oen5   [mrd -value -force 0xFF0A0348]
set data5  [mrd -value -force 0xFF0A0054]
set w0     [mrd -value -force 0x80000000]
set th_lo  [mrd -value -force 0x80001000]
set th_hi  [mrd -value -force 0x80001004]
set cyc_lo [mrd -value -force 0x80001010]
set cyc_hi [mrd -value -force 0x80001014]
set ins_lo [mrd -value -force 0x80001018]
set ins_hi [mrd -value -force 0x8000101C]

puts "=================================================================="
puts [format "  Benchmark            = %s" "$BIN_FILE"]
puts [format "  GPIO_BANK5           = DIRM_5:0x%08X OEN_5:0x%08X DATA_5:0x%08X" \$dirm5 \$oen5 \$data5]
puts [format "  DDR4\[0x80000000\]     = 0x%08X" \$w0]
puts [format "  tohost\[0x80001000\]   = 0x%08X_%08X" \$th_hi \$th_lo]
puts [format "  mcycle\[0x80001010\]   = 0x%08X_%08X (%u cycles)" \$cyc_hi \$cyc_lo \$cyc_lo]
puts [format "  minstret\[0x80001018\] = 0x%08X_%08X (%u instrs)" \$ins_hi \$ins_lo \$ins_lo]
puts "=================================================================="

disconnect
exit 0
EOF
