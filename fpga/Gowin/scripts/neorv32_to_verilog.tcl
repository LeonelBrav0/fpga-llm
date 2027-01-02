# neorv32_to_verilog.tcl -- convert the board's NEORV32 wrapper to Verilog
# for simulation (`make sim`), through the same GHDL plugin and file list as
# synth.tcl.
#
# Environment: NEORV32_HOME, NEORV32_IMEM_IMAGE, NEORV32_WRAPPER,
# RTL_FILELIST, REPO_ROOT, COMMON_SCRIPTS (see synth.tcl), plus
#   SIM_NEORV32_V   output Verilog file
#   SIM_SV_LIST     output list of the board's SystemVerilog files (verilator -f)

foreach var {REPO_ROOT COMMON_SCRIPTS RTL_FILELIST NEORV32_HOME NEORV32_IMEM_IMAGE
             NEORV32_WRAPPER SIM_NEORV32_V SIM_SV_LIST} {
    if {![info exists ::env($var)]} {
        error "neorv32_to_verilog.tcl: environment variable $var is not set (run through make)"
    }
}

source $::env(COMMON_SCRIPTS)/filelist.tcl
source [file join [file dirname [info script]] neorv32_files.tcl]

set vhdl_files [concat [neorv32_core_files] [board_files vhdl]]

yosys plugin -i ghdl
yosys ghdl --std=08 --work=neorv32 {*}$vhdl_files -e $::env(NEORV32_WRAPPER)
yosys write_verilog -noattr $::env(SIM_NEORV32_V)

set fh [open $::env(SIM_SV_LIST) w]
puts $fh [join [board_files sv] \n]
close $fh
