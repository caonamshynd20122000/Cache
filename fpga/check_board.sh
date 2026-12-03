#!/usr/bin/env bash
set -eo pipefail

XSDB_BIN="/tools/Xilinx/Vitis/2024.2/bin/xsdb"
if [ ! -x "${XSDB_BIN}" ]; then
    XSDB_BIN="$(which xsdb)"
fi

"${XSDB_BIN}" -eval '
connect -url tcp:172.19.25.2:3121
puts "=================================================================="
puts " 1. JTAG TARGETS ON 172.19.25.2:3121"
puts "=================================================================="
puts [jtag targets]

puts "=================================================================="
puts " 2. DEBUG TARGETS ON 172.19.25.2:3121"
puts "=================================================================="
puts [targets]

puts "=================================================================="
puts " 3. ZCU102 (210308ABA281) PSU STATUS REGISTERS"
puts "=================================================================="
configparams force-mem-access 1
if {[catch {targets -set -nocase -filter {jtag_cable_serial == "210308ABA281" && name =~ "PSU"}} err]} {
    puts "ERROR selecting PSU on 210308ABA281: $err"
} else {
    foreach {name addr} {
        BOOT_MODE_USER 0xFF5E0200
        RESET_REASON   0xFF5E0220
        IOPLL_CTRL     0xFF5E0020
        PLL_STATUS     0xFF5E0040
        PL0_REF_CTRL   0xFF5E00C0
        RST_LPD_TOP    0xFF5E023C
    } {
        if {[catch {mrd -value -force $addr} val]} {
            puts [format "  %-16s (0x%08X) : ERROR (%s)" $name $addr $val]
        } else {
            puts [format "  %-16s (0x%08X) = 0x%08X" $name $addr $val]
        }
    }
}
disconnect
'
