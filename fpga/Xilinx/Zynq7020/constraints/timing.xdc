# Timing constraints for the PZ7020-StarLite PL design.

# 50 MHz PL oscillator Y2 (net PL_CLK_50M) on U18, schematic sheet 4
create_clock -period 20.000 -name clk_50m -waveform {0.000 10.000} [get_ports clk_50m]

# Keys are asynchronous and go through a two-flop synchroniser.
set_false_path -from [get_ports {key_n[*]}]

# LEDs are slow, human-visible outputs with no timing relationship.
set_false_path -to [get_ports {led[*]}]
