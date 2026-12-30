#
# create_ps7_ip.tcl -- create the Zynq-7000 processing system (PS7) for the
# Puzhi PZ7020-StarLite.
#
# Sourced by create_project.tcl with a project open. The processing_system7 IP
# is placed alone in a block design named `zynq_ps`, whose generated Verilog
# module `zynq_ps` is instantiated by hand in board_dependent_top.sv (there is
# no block-design wrapper; board_dependent_top stays the root).
#
# Why a block design around a single IP: Vivado only writes the hardware
# handoff (PS7 configuration, ps7_init, address map) into the .xsa for a PS7
# that lives in a block design. A stand-alone `create_ip` PS7 synthesises,
# but its .xsa is unusable by Vitis (software/).
#
# Every setting below comes from the board schematic,
# doc/04.硬件相关--Hardware.zip -> 01.原理图--Schematic/Puzhi PZ-StarLite Schematic.pdf
#   sheet  4  ZYNQ_CONFIG  Y1 33.333 MHz PS_CLK
#   sheet  5  ZYNQ_PS      MIO map and boot straps
#   sheet  7  DDR_INTERFACE  PS DDR bank 502, VTT/VREF (TPS51200)
#   sheet  8  PS_DDR3      one MT41K256M16TW-107 on VDD_1V5
#   sheet  9-15            UART, USB, SD, Ethernet PHYs on MIO
#

set PS7_BD_NAME zynq_ps

if {[llength [get_files -quiet ${PS7_BD_NAME}.bd]] != 0} {
    puts "ERROR: block design ${PS7_BD_NAME} already exists in this project."
    exit 1
}

create_bd_design ${PS7_BD_NAME}
set ps7 [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7 processing_system7_0]

# DDR and FIXED_IO (MIO, PS_CLK, PS_PORB, PS_SRSTB, DDR_VRN/VRP) become ports
# of the block design. The board preset is not applied: there is no Vivado
# board file for this board, the settings below are the board definition.
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 \
    -config {make_external "FIXED_IO, DDR" apply_board_preset "0" Master "Disable" Slave "Disable"} \
    ${ps7}

set_property -dict [list \
    \
    CONFIG.PCW_PRESET_BANK0_VOLTAGE      {LVCMOS 3.3V} \
    CONFIG.PCW_PRESET_BANK1_VOLTAGE      {LVCMOS 1.8V} \
    \
    CONFIG.PCW_CRYSTAL_PERIPHERAL_FREQMHZ {33.333333} \
    CONFIG.PCW_APU_PERIPHERAL_FREQMHZ     {666.666666} \
    \
    CONFIG.PCW_UIPARAM_DDR_MEMORY_TYPE   {DDR 3} \
    CONFIG.PCW_UIPARAM_DDR_PARTNO        {MT41K256M16 RE-125} \
    CONFIG.PCW_UIPARAM_DDR_BUS_WIDTH     {16 Bit} \
    CONFIG.PCW_UIPARAM_DDR_FREQ_MHZ      {533.333333} \
    CONFIG.PCW_UIPARAM_DDR_ECC           {Disabled} \
    CONFIG.PCW_UIPARAM_DDR_TRAIN_WRITE_LEVEL {1} \
    CONFIG.PCW_UIPARAM_DDR_TRAIN_READ_GATE   {1} \
    CONFIG.PCW_UIPARAM_DDR_TRAIN_DATA_EYE    {1} \
    \
    CONFIG.PCW_QSPI_PERIPHERAL_ENABLE    {1} \
    CONFIG.PCW_QSPI_GRP_SINGLE_SS_ENABLE {1} \
    CONFIG.PCW_QSPI_GRP_SINGLE_SS_IO     {MIO 1 .. 6} \
    CONFIG.PCW_QSPI_GRP_FBCLK_ENABLE     {1} \
    CONFIG.PCW_QSPI_GRP_FBCLK_IO         {MIO 8} \
    CONFIG.PCW_QSPI_PERIPHERAL_FREQMHZ   {200} \
    \
    CONFIG.PCW_UART0_PERIPHERAL_ENABLE   {1} \
    CONFIG.PCW_UART0_UART0_IO            {MIO 10 .. 11} \
    CONFIG.PCW_UART0_BAUD_RATE           {115200} \
    \
    CONFIG.PCW_ENET0_PERIPHERAL_ENABLE   {1} \
    CONFIG.PCW_ENET0_ENET0_IO            {MIO 16 .. 27} \
    CONFIG.PCW_ENET0_GRP_MDIO_ENABLE     {1} \
    CONFIG.PCW_ENET0_GRP_MDIO_IO         {MIO 52 .. 53} \
    CONFIG.PCW_ENET0_PERIPHERAL_FREQMHZ  {1000 Mbps} \
    \
    CONFIG.PCW_USB0_PERIPHERAL_ENABLE    {1} \
    CONFIG.PCW_USB0_USB0_IO              {MIO 28 .. 39} \
    CONFIG.PCW_USB0_RESET_ENABLE         {1} \
    CONFIG.PCW_USB0_RESET_IO             {MIO 46} \
    \
    CONFIG.PCW_SD0_PERIPHERAL_ENABLE     {1} \
    CONFIG.PCW_SD0_SD0_IO                {MIO 40 .. 45} \
    CONFIG.PCW_SD0_GRP_CD_ENABLE         {0} \
    CONFIG.PCW_SD0_GRP_WP_ENABLE         {0} \
    \
    CONFIG.PCW_GPIO_MIO_GPIO_ENABLE      {1} \
    CONFIG.PCW_GPIO_MIO_GPIO_IO          {MIO} \
    \
    CONFIG.PCW_USE_M_AXI_GP0             {0} \
    CONFIG.PCW_EN_CLK0_PORT              {1} \
    CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ  {100} \
    CONFIG.PCW_EN_RST0_PORT              {1} \
]  [get_bd_cells ${ps7}]

# Notes on the choices above (sheet numbers refer to the schematic):
#
# Banks (sheet 5, BOOT_OPTION): MIO[7]=0 -> bank 500 at 3.3 V, MIO[8]=1 ->
#   bank 501 at 1.8 V. The Ethernet/USB PHYs and the SD level shifter (TXS02612,
#   A side on VDD_1V8, sheet 11) sit on bank 501.
#
# Clock (sheet 4): Y1 is a 33.333 MHz oscillator on PS_CLK.
#
# DDR (sheets 7, 8): a single MT41K256M16TW-107 (4 Gbit, x16 -> 512 MB) on
#   DQ[15:0], DQS0/1, DM0/1; DQ[31:16] are unconnected. A[14:0], BA[2:0].
#   The memory is powered from VDD_1V5 with VTT/VREF from a TPS51200, so it
#   runs as standard 1.5 V DDR3 (SSTL15), not DDR3L, even though the part is
#   DDR3L-capable. The -107 part is DDR3-1866; the PS DDR controller of a -2
#   device tops out at 533 MHz (DDR3-1066), so the closest Vivado preset
#   (MT41K256M16 RE-125) is used at 533.333 MHz. Its timing parameters are
#   at least as slow as the -107 die.
#   The trace-length spreadsheet in doc/ only covers the JM1/JM2 headers, so
#   the board-delay fields keep their defaults and the controller relies on
#   write levelling, read-gate and data-eye training (all enabled).
#
# QSPI (sheet 5): W25Q128JV, single SS, 4-bit on MIO 1..6. MIO 8 is a boot
#   strap with only a pull-up; it is used as the QSPI feedback clock after
#   boot, so the flash can run above 40 MHz.
#
# UART0 (sheets 5, 9): MIO 10 = RX, MIO 11 = TX -> CH340E USB-UART.
#
# ENET0 (sheets 5, 15): RGMII on MIO 16..27, MDIO on MIO 52/53 -> RTL8211F.
#   The PHY reset comes from an RC on the board, not from MIO.
#
# USB0 (sheets 5, 10): ULPI on MIO 28..39, PHY reset (USBPHY_nRSET) on MIO 46.
#
# SD0 (sheets 5, 11): MIO 40..45. The card-detect switch of J3 only has a
#   pull-up and does not reach the Zynq, so CD/WP are disabled.
#
# PL side: no AXI masters/slaves yet. FCLK_CLK0 (100 MHz) and FCLK_RESET0_N
#   are exported for future PL logic.

# PL clock and reset out of the block design.
create_bd_port -dir O -type clk FCLK_CLK0
create_bd_port -dir O -type rst FCLK_RESET0_N
connect_bd_net [get_bd_pins ${ps7}/FCLK_CLK0]     [get_bd_ports FCLK_CLK0]
connect_bd_net [get_bd_pins ${ps7}/FCLK_RESET0_N] [get_bd_ports FCLK_RESET0_N]

validate_bd_design
save_bd_design

set bd_file [get_files ${PS7_BD_NAME}.bd]
generate_target all ${bd_file}
close_bd_design [current_bd_design]
puts "INFO: created PS7 block design ${PS7_BD_NAME}"
