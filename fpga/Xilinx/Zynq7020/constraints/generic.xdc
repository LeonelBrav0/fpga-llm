# Device-wide bitstream settings for the PZ7020-StarLite.
#
# The Zynq PL is configured by the PS (FSBL from QSPI/SD) or over JTAG, so the
# 7-series CONFIG_MODE / SPI settings used on idp4-firmware's Artix-7 do not
# apply here.
#
# Configuration bank voltage (schematic sheets 3 and 4): VCCO_0 is tied to
# VDD_3V3 and CFGBVS_0 is tied to VDD_3V3 through R37 (0R).

set_property CFGBVS VCCO        [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]

set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
