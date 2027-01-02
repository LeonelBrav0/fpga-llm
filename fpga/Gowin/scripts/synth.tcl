# synth.tcl -- yosys synthesis for the Gowin (open source) flow.
#
# Run by `make synth|build` as `yosys -c synth.tcl`. Everything comes from
# environment variables exported by the Makefile:
#
#   REPO_ROOT           repository root (filelist paths are relative to it)
#   COMMON_SCRIPTS      fpga/common/scripts (filelist.tcl)
#   RTL_FILELIST        device filelist, e.g. fpga/Gowin/TangNano20K/tangnano20k.f
#   NEORV32_HOME        third_party/neorv32
#   NEORV32_IMEM_IMAGE  generated neorv32_imem_image.vhd (from `make sw`)
#   NEORV32_WRAPPER     VHDL entity that wraps neorv32_top for this board
#   TOP_MODULE          root module
#   GOWIN_FAMILY        synth_gowin -family (gw2a for GW2A/GW2AR)
#   SYNTH_JSON          output netlist
#   REPORT_DIR          reports
#
# VHDL (NEORV32 + board wrapper) is elaborated by the GHDL plugin into library
# neorv32; SystemVerilog goes through read_verilog -sv. The SV top then
# instantiates the elaborated wrapper entity like any other module.

foreach var {REPO_ROOT COMMON_SCRIPTS RTL_FILELIST NEORV32_HOME NEORV32_IMEM_IMAGE
             NEORV32_WRAPPER TOP_MODULE GOWIN_FAMILY SYNTH_JSON REPORT_DIR} {
    if {![info exists ::env($var)]} {
        error "synth.tcl: environment variable $var is not set (run through make)"
    }
}

source $::env(COMMON_SCRIPTS)/filelist.tcl
source [file join [file dirname [info script]] neorv32_files.tcl]

set core_files [neorv32_core_files]
set vhdl_files [board_files vhdl]
set sv_files   [board_files sv]

puts "synth.tcl: [llength $core_files] NEORV32 core files, image $::env(NEORV32_IMEM_IMAGE)"
puts "synth.tcl: board VHDL: $vhdl_files"
puts "synth.tcl: board SV:   $sv_files"

yosys plugin -i ghdl
yosys ghdl --std=08 --work=neorv32 {*}$core_files {*}$vhdl_files -e $::env(NEORV32_WRAPPER)

yosys read_verilog -sv {*}$sv_files

yosys hierarchy -check -top $::env(TOP_MODULE)
yosys synth_gowin -top $::env(TOP_MODULE) -family $::env(GOWIN_FAMILY) -json $::env(SYNTH_JSON)

file mkdir $::env(REPORT_DIR)
yosys tee -q -o $::env(REPORT_DIR)/synth_utilization.rpt stat
