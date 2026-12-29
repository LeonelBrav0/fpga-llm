# Source list for DEVICE=zynq7020 (Puzhi PZ7020-StarLite, xc7z020clg400-2).
#
# Used by `make project|synth|build` through fpga/Xilinx/scripts/.
# Paths are relative to the repository root; order matters.
#
# Constraints are NOT listed here -- the Vivado scripts pick up every *.xdc in
# fpga/Xilinx/Zynq7020/constraints.

-f fpga/common/common.f

# Board top level: the PL pins of the PZ7020-StarLite. Root module of the design.
fpga/Xilinx/Zynq7020/ip/top/board_dependent_top.sv
