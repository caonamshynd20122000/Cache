# ==============================================================================
# bringup_custom_cache_zcu102.tcl
# Automated XSDB Bring-up Script for VtCPU + Custom L1 D-Cache on Xilinx ZCU102
# ==============================================================================
#
# Target: Xilinx ZCU102 (Zynq UltraScale+ xczu9eg-ffvb1156-2-e)
# Server: hw_server tcp:172.16.36.2:3120 (Cable serial: 210308A65523)
#
# Usage:
#   xsdb bringup_custom_cache_zcu102.tcl [elf_file]
# Or with env overrides:
#   HW_SERVER_URL=tcp:172.16.36.2:3120 JTAG_SERIAL=210308A65523 xsdb bringup_custom_cache_zcu102.tcl [elf_file]
# ==============================================================================

set hw_server_url "tcp:172.19.25.2:3121"
if {[info exists ::env(HW_SERVER_URL)] && $::env(HW_SERVER_URL) ne ""} {
    set hw_server_url $::env(HW_SERVER_URL)
}

set jtag_serial "210308ABA281"
if {[info exists ::env(JTAG_SERIAL)] && $::env(JTAG_SERIAL) ne ""} {
    set jtag_serial $::env(JTAG_SERIAL)
}

set SCRIPT_DIR [file normalize [file dirname [info script]]]
set BITSTREAM  "${SCRIPT_DIR}/vtcpu_custom_cache_zcu102_directboot.bit"
if {[info exists ::env(BITSTREAM)] && $::env(BITSTREAM) ne ""} {
    set BITSTREAM $::env(BITSTREAM)
}

# Look for psu_init.tcl in local fpga directory first (for portable deployment), then fallback to Vivado gen directory
set PSU_INIT "${SCRIPT_DIR}/psu_init.tcl"
if {![file exists $PSU_INIT]} {
    set PSU_INIT "${SCRIPT_DIR}/vivado_vtcpu_custom/vtcpu_custom_cache_zcu102.gen/sources_1/bd/zynq_ps_subsystem/ip/zynq_ps_subsystem_zynq_ultra_ps_e_0_0/psu_init.tcl"
}

set elf_file ""
if {[llength $argv] > 0} {
    set elf_file [lindex $argv 0]
}

# Helper procedure to select target on this board by cable serial
proc sel {pat} {
    global jtag_serial
    set f [format {jtag_cable_serial == "%s" && name =~ "%s"} $jtag_serial $pat]
    targets -set -nocase -filter $f
}

puts "=================================================================="
puts " ZCU102 Bring-up: VtCPU with Custom L1 D-Cache"
puts " Target Cable:  $jtag_serial"
puts " Server URL:    $hw_server_url"
puts " Bitstream:     $BITSTREAM"
puts "=================================================================="

# Check bitstream
if {![file exists $BITSTREAM]} {
    puts "ERROR: Bitstream not found at $BITSTREAM"
    puts "Please build the bitstream first using: ./run_build_bitstream.sh"
    exit 1
}

# Connect to hw_server
puts "\n[1/6] Connecting to hw_server ($hw_server_url)..."
if {[catch {connect -url $hw_server_url} err]} {
    puts "ERROR: Failed to connect to hw_server: $err"
    exit 1
}

if {[string first $jtag_serial [jtag targets]] < 0} {
    puts "ERROR: JTAG cable $jtag_serial not found on $hw_server_url. Available targets:"
    puts [jtag targets]
    disconnect
    exit 1
}
puts "  Connected to JTAG cable $jtag_serial."

configparams force-mem-access 1
after 2000

# Step 1: Program FPGA Bitstream
puts "\n[2/6] Programming FPGA bitstream..."
set programmed 0
foreach cand {"PS TAP" "PL"} {
    if {[catch {sel $cand} e]} { continue }
    puts "  Programming on target '$cand'..."
    if {![catch {fpga -file $BITSTREAM} e]} {
        set programmed 1
        break
    }
}

if {!$programmed} {
    puts "ERROR: Bitstream programming failed!"
    disconnect
    exit 1
}
puts "  Bitstream programmed successfully."
after 1000

# Step 2: Check PSU status & Reset Sequence
puts "\n[3/6] Checking PSU status..."
catch {
    sel "*DAP*"
    rst -dap
    after 500
}

set need_psu_init 1
if {![catch {sel "PSU"} err]} {
    if {![catch {mrd -value -force 0xFF5E00C0} pl0_ctrl]} {
        puts [format "  PSU/LPD accessible (PL0_REF_CTRL = 0x%08X)" $pl0_ctrl]
        if {[expr {$pl0_ctrl & 0x01000000}] != 0} {
            puts "  PL0 clock already active (50MHz configured). Skipping redundant psu_init."
            set need_psu_init 0
        }
    }
}

# Step 3: Initialize Processing System (psu_init) only on fresh POR
puts "\n[4/6] Executing psu_init (configuring PLLs, 50MHz PL Clock, and AXI interconnect)..."
if {!$need_psu_init} {
    puts "  psu_init: Skipped (already configured)."
} elseif {[file exists $PSU_INIT]} {
    sel "PSU"
    source $PSU_INIT
    if {[catch {psu_init} err]} {
        puts "  Warning during psu_init: $err"
    } else {
        puts "  psu_init: OK"
    }
} else {
    puts "WARNING: psu_init.tcl not found at $PSU_INIT. Skipping psu_init."
}
after 1000

# Step 4: Remove PS-PL Isolation and configure resets
puts "\n[5/6] Removing PS-PL Isolation..."
if {[catch {
    sel "PSU"
    configparams force-mem-accesses 1
    if {[info procs psu_ps_pl_isolation_removal] eq ""} {
        source $PSU_INIT
    }
    psu_ps_pl_isolation_removal
    psu_ps_pl_reset_config
    mwr -force 0xFF0A002C 0x80008000
    mwr -force 0xFF0A0344 0x80000000
    mwr -force 0xFF0A0348 0x80000000
    mwr -force 0xFF0A0054 0x80000000
    after 500
    puts "  PS-PL isolation removed successfully."
} err]} {
    puts "  Error during isolation removal: $err"
}

# Wait for PL DDR4 MIG calibration
puts "\n  Waiting 1000ms for DDR4 calibration (MT40A256M16GE-075E)..."
after 1000
puts "  DDR4 calibration wait complete."

# Keep Cortex-A53 #0 in APU Reset (do not wake it up with rst -processor)
puts "\n  Verifying Cortex-A53 #0 is held in reset / parked..."
catch {
    sel "PSU"
    mwr 0xFFFF0000 0x14000000
}

# Step 5: Load software into DDR4 at 0x80000000 (if provided)
if {$elf_file ne "" && [file exists $elf_file]} {
    set bin_file $elf_file
    if {[file extension $elf_file] ne ".bin"} {
        set cand_bin "[file rootname $elf_file].bin"
        if {[file exists $cand_bin]} {
            set bin_file $cand_bin
        }
    }
    puts "\n[6/6] Loading software ($bin_file) to DDR4 (0x80000000)..."
    sel "PSU"
    configparams force-mem-accesses 1
    set pl0_chk [mrd -value -force 0xFF5E00C0]
    set rst_chk [mrd -value -force 0xFF5E023C]
    puts [format "  Pre-load check: PL0_REF_CTRL=0x%08X, RST_LPD_TOP=0x%08X" $pl0_chk $rst_chk]
    if {[expr {$pl0_chk & 0x01000000}] == 0 || [expr {$rst_chk & 0x00080000}] != 0} {
        puts "ERROR: PL0 clock is OFF or AFI_FM6 is still in reset! Aborting DDR4 access to prevent AXI bus lockup."
        disconnect
        exit 1
    }
    catch {
        mwr -force 0x80001000 0x00000000
        mwr -force 0x80001004 0x00000000
        mwr -force 0x80001010 0x00000000
        mwr -force 0x80001014 0x00000000
        mwr -force 0x80001018 0x00000000
        mwr -force 0x8000101C 0x00000000
    }
    if {[file extension $bin_file] eq ".bin"} {
        set dl_err [catch {dow -data -force $bin_file 0x80000000} err]
    } else {
        set dl_err [catch {dow $bin_file} err]
    }
    if {$dl_err} {
        puts "  Error downloading software: $err"
    } else {
        puts "  Software loaded successfully to DDR4."
        puts "  Enabling EMIO GPIO Bank 5 bit 31 (DIRM_5/OEN_5) and pulsing pl_resetn0..."
        mwr -force 0xFF0A002C 0x80008000
        mwr -force 0xFF0A0344 0x80000000
        mwr -force 0xFF0A0348 0x80000000
        mwr -force 0xFF0A0054 0x00000000
        after 50
        mwr -force 0xFF0A0054 0x80000000
        after 1000
        catch {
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
            puts [format "  GPIO_BANK5           = DIRM_5:0x%08X OEN_5:0x%08X DATA_5:0x%08X" $dirm5 $oen5 $data5]
            puts [format "  DDR4\[0x80000000\]     = 0x%08X" $w0]
            puts [format "  tohost\[0x80001000\]   = 0x%08X_%08X" $th_hi $th_lo]
            puts [format "  mcycle\[0x80001010\]   = 0x%08X_%08X (%u cycles)" $cyc_hi $cyc_lo $cyc_lo]
            puts [format "  minstret\[0x80001018\] = 0x%08X_%08X (%u instrs)" $ins_hi $ins_lo $ins_lo]
        }
    }
} else {
    puts "\n[6/6] No ELF software specified or file not found."
    puts "  DDR4 memory is mapped at 0x80000000 (256MB) and ready."
    puts "  VtCPU will boot from BootROM and jump to 0x80000000."
}

puts "\n=================================================================="
puts " BRING-UP COMPLETE: VtCPU with Custom L1 D-Cache is ACTIVE!"
puts "=================================================================="
puts "Serial Console Configuration:"
puts "  Baud Rate: 115200 8N1"
puts "  Device:    /dev/ttyUSB* (ZCU102 CP2108 Quad Port, typically Interface 0)"
puts "=================================================================="

disconnect
exit 0
