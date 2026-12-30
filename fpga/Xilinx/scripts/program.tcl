#
# program.tcl -- load the exported bitstream into the PL over JTAG.
#
# Run through the top-level Makefile: `make program` (or `make docker-program`).
# Only the PL is configured: the bitstream is loaded straight into the Zynq
# PL through the board's JTAG cable and the PS is left as the BootROM left it.
# To also initialise the PS (ps7_init, DDR) and run software, use
# `make sw-run` (software/scripts/run_jtag.tcl).
#
set PROJECT_NAME $env(PROJECT_NAME)
set EXPORT_DIR   $env(EXPORT_DIR)
set bit_file     [file join ${EXPORT_DIR} ${PROJECT_NAME}.bit]

if {![file exists $bit_file]} {
    puts "ERROR: no bitstream at $bit_file -- run `make build` first."
    exit 1
}

open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target

set fpga [lindex [get_hw_devices xc7z020*] 0]
if {$fpga eq ""} {
    puts "ERROR: no xc7z020 on the JTAG chain (found: [get_hw_devices])"
    exit 1
}
current_hw_device $fpga
set_property PROGRAM.FILE $bit_file $fpga
program_hw_devices $fpga
puts "INFO: programmed $fpga with $bit_file"

close_hw_target
disconnect_hw_server
close_hw_manager
