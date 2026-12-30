#
# run_jtag.tcl -- load the bitstream and an application over JTAG (xsdb).
#
# Run through the top-level Makefile: `make sw-run` (or `make docker-sw-run`).
# Set the boot-mode switch J1 to JTAG (schematic sheet 5) so that the BootROM
# does not start anything from QSPI/SD first.
#
# Environment: SW_EXPORT (fsbl.elf, ps7_init.tcl, <app>.elf from `make sw`),
#              BITSTREAM, SW_APP (application name, default ddr_test).
#
set export_dir $env(SW_EXPORT)
set bitstream  $env(BITSTREAM)
set app        ddr_test
if {[info exists env(SW_APP)] && $env(SW_APP) ne ""} { set app $env(SW_APP) }
set elf        [file join $export_dir ${app}.elf]
set ps7_init   [file join $export_dir ps7_init.tcl]

foreach f [list $bitstream $elf $ps7_init] {
    if {![file exists $f]} {
        puts "ERROR: $f not found -- run `make build sw` first."
        exit 1
    }
}

connect

# System reset, then configure the PL.
targets -set -nocase -filter {name =~ "APU*"}
rst -system
after 1000
targets -set -nocase -filter {name =~ "xc7z020*"}
fpga -file $bitstream

# PS7 init (clocks, MIO, DDR controller) from the hardware handoff.
targets -set -nocase -filter {name =~ "APU*"}
source $ps7_init
ps7_init
ps7_post_config

# Download and start the application on CPU0.
targets -set -nocase -filter {name =~ "*A9*#0"}
dow $elf
con
puts "INFO: $elf running on CPU0 -- console on UART0 (115200 8N1)"
disconnect
