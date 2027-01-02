# Source list for DEVICE=tangnano20k (Sipeed Tang Nano 20K, GW2AR-LV18QN88C8/I7).
#
# Used by `make synth|build` through fpga/Gowin/scripts/synth.tcl (yosys).
# Paths are relative to the repository root; order matters.
# *.vhd files go to GHDL (library neorv32), everything else to read_verilog -sv.
#
# The NEORV32 core files are NOT listed here: synth.tcl takes them from
# third_party/neorv32/rtl/file_list_core.f, with the IMEM image replaced by
# the one `make sw` generates from software/neorv32.
#
# Constraints: constraints/tangnano20k.cst (nextpnr).

-f fpga/common/common.f

# NEORV32 configuration for this board (VHDL)
fpga/Gowin/TangNano20K/ip/neorv32/neorv32_tangnano20k.vhd

# XBUS slaves (vendor independent)
hdl/xbus_ram.sv
hdl/xbus_axil_bridge.sv

# Board top level. Root module of the design.
fpga/Gowin/TangNano20K/ip/top/board_dependent_top.sv
