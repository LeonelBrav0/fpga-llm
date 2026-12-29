# PL pinout of the Puzhi PZ7020-StarLite (xc7z020clg400-2).
#
# Source: doc/04.硬件相关--Hardware.zip ->
#   01.原理图--Schematic/Puzhi PZ-StarLite Schematic.pdf (rev 1.0)
#     sheet  3  FPGA_POWER  bank VCCO straps
#     sheet  4  ZYNQ_CONFIG 50 MHz PL oscillator (Y2), PL reset (K1)
#     sheet  6  ZYNQ_PL     PL ball assignments
#     sheet 17  LED & KEY   LED / key circuits
#     sheet 18  40P CON     JM1 / JM2 headers
#
# Bank VCCO (sheet 3): VDD_BANK13/34/35 are each selectable 3.3/2.5/1.8 V by
# 0R straps; as built, only the 3.3 V straps are fitted (R23, R24, R28; the
# 2.5/1.8 V ones are NC). Hence LVCMOS33 throughout.

# ---------------------------------------------------------------------------
# Clock: Y2 50 MHz 3.3 V oscillator, net PL_CLK_50M, IO_L12P_T1_MRCC_34
# ---------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN U18 IOSTANDARD LVCMOS33} [get_ports clk_50m]

# ---------------------------------------------------------------------------
# User LEDs, bank 34 (sheet 17): pin -> blue LED -> 330R -> GND,
# so active high (high = lit).
#   LED1 / D6  R19  IO_0_34
#   LED2 / D7  V13  IO_L3N_T0_DQS_34
# ---------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN R19 IOSTANDARD LVCMOS33 DRIVE 8 SLEW SLOW} [get_ports {led[0]}]
set_property -dict {PACKAGE_PIN V13 IOSTANDARD LVCMOS33 DRIVE 8 SLEW SLOW} [get_ports {led[1]}]

# ---------------------------------------------------------------------------
# User keys, bank 35 (sheet 17): 4.7K pull-up to VDD_BANK35, 0.1 uF to GND,
# switch to GND -> active low (low = pressed). The external pull-up/RC is
# fitted on the board, so no internal pull is enabled.
#   KEY1 / K2  G14  IO_0_35
#   KEY2 / K3  J15  IO_25_35
# ---------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN G14 IOSTANDARD LVCMOS33} [get_ports {key_n[0]}]
set_property -dict {PACKAGE_PIN J15 IOSTANDARD LVCMOS33} [get_ports {key_n[1]}]

# ---------------------------------------------------------------------------
# Not used yet (documented for the next design):
#   PL reset   U19  IO_L12N_T1_MRCC_34, net PL_nGRST, active low. 4.7K
#                   pull-up to VDD_BANK34; pulled low through diode D3 when
#                   the board reset key K1 (shared with the PS nGRST) is
#                   pressed, so the low level is one diode drop above GND.
#   JM1 / JM2  2x20 headers, 32 GPIO each (JM1 all bank 35, JM2 banks
#              34/35), plus 5 V / 3.3 V / GND -- see sheet 18 for the
#              ball-to-pin map.
# ---------------------------------------------------------------------------
