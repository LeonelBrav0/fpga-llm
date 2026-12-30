# fpga-llm — Puzhi PZ7020-StarLite blank project

FPGA project for the **Puzhi PZ7020-StarLite** (Zynq-7000
`xc7z020clg400-2`), structured after `idp4-firmware`: a Makefile that exports
its variables to Vivado Tcl scripts, `.f` filelists parsed by
`fpga/common/scripts/filelist.tcl`, and a device directory holding constraints
plus the `board_dependent_top` root module. The top level instantiates the
Zynq processing system (PS7 IP in module `zynq_ps`, with the on-board 512 MB DDR3) and
a PL LED blinky and a CRC-32 accelerator on the PS's AXI GP0 port.
`software/` builds the bare-metal PS software (FSBL, an interactive UART shell
with a DDR test and the CRC accelerator demo, BOOT.bin).

## Quick start

Vivado runs in the `xilinx-vitis-licensed:v2025.2` Docker image. Every Vivado
target has a `docker-` twin that runs it there, with this repo mounted at the
same absolute path:

```
make docker-project     # create fpga/Xilinx/Zynq7020/Vivado/pz7020_starlite.xpr
make docker-build       # synth + impl + bitstream -> build/zynq7020/export/pz7020_starlite.bit
make docker-synth       # synthesis only
make docker-program     # load the .bit over JTAG (PL only, no FSBL needed)
make docker-sw          # PS software from the .xsa: FSBL, apps, BOOT.bin
make docker-sw-run      # JTAG: bitstream + ps7_init + UART shell on CPU0
make docker-sim         # self-checking RTL testbenches (xsim)
make docker-shell       # shell in the container; plain `make build` etc. work there
make help
```

Reports go to `build/zynq7020/reports/` and logs to `build/zynq7020/log/`.
`make build` also writes the hardware handoff `build/zynq7020/export/pz7020_starlite.xsa`
used by `make sw`; software output goes to `build/zynq7020/sw/export/`
(see `software/README.md`).
`make build` exits non-zero if setup or hold timing is not met.

## Layout

```
Makefile                                  DEVICE=zynq7020 only; docker-<target> wrappers
hdl/blinky.sv                             vendor-independent blink generator
hdl/axil_crc32.sv                         CRC-32 accelerator, AXI4-Lite slave
hdl/tb/                                   self-checking testbenches (make sim)
software/                                 Zynq PS software (Vitis), see software/README.md
fpga/common/common.f                      device-independent sources
fpga/common/scripts/                      filelist.tcl, find-revision.sh (from idp4-firmware)
fpga/Xilinx/scripts/                      create_project / update_sources / build / program .tcl
fpga/Xilinx/scripts/create_ps7_ip.tcl     PS7 (block design `zynq_ps`) for this board (DDR, MIO)
fpga/Xilinx/Zynq7020/zynq7020.f           device filelist (-f common.f + board top)
fpga/Xilinx/Zynq7020/constraints/         pinout.xdc, timing.xdc, generic.xdc
fpga/Xilinx/Zynq7020/ip/top/board_dependent_top.sv
fpga/Xilinx/Zynq7020/Vivado/              generated project (git-ignored)
```

## Behaviour of the bring-up design

| LED  | normal                        | KEY1 held     | KEY2 held |
|------|-------------------------------|---------------|-----------|
| LED1 | 1 Hz heartbeat                | 1 Hz          | on        |
| LED2 | 1 Hz, antiphase to LED1       | 4 Hz          | on        |

## Board pins and where they came from

`doc/01.芯片手册--datasheet.zip` contains only component datasheets (7-series
user guides UG470/472/473/475/476/586 and the 7-series selection guide, DDR3
MT41K256M16, RTL8211FD PHY, W25Q128JV flash, CH340E UART, AT24C64D EEPROM).
It has **no board schematic and no Zynq-7000 (CLG400) pinout**. The board pins
below come from the third-party reference
<https://github.com/prestonericson7-lang/pz7020-starlite> (`docs/pinout.md`),
which compiles Puzhi's pin spreadsheet and user manual. Vivado's package data
agrees with the bank and pin function listed there for every pin used. Still,
**check them against Puzhi's schematic before connecting hardware to the headers.**

`doc/04.硬件相关--Hardware.zip` has since been added and contains the board
schematic (`Puzhi PZ-StarLite Schematic.pdf`, rev 1.0). `pinout.xdc` cites its
sheets, and the PS7 configuration (`create_ps7_ip.tcl`: PS clock, DDR3 part
and width, MIO bank voltages and peripheral map) is taken from sheets 4–15.

| Signal  | Ball | Pin function         | Notes                    |
|---------|------|----------------------|--------------------------|
| clk_50m | U18  | IO_L12P_T1_MRCC_34   | 50 MHz oscillator        |
| LED1    | R19  | IO_0_34              | active high              |
| LED2    | V13  | IO_L3N_T0_DQS_34     | active high              |
| KEY1    | G14  | IO_0_35              | active low               |
| KEY2    | J15  | IO_25_35             | active low               |
| PL rst  | U19  | IO_L12N_T1_MRCC_34   | not used; polarity unknown |

Banks 34/35 use 3.3 V VCCO by default (bank 35 can be changed to 1.8/2.5/3.3 V
with a resistor option), so every pin is LVCMOS33.

The 2x20 headers JM1 (bank 35) and JM2 (pins 5-20 bank 35, 21-40 bank 34)
are optional-fit and carry 32 GPIO each. Pin 1 = 5 V, pin 2 = 3.3 V, and pins
3, 4 and 33-36 = GND. See the reference repo for the full ball map.

## Notes

- The PS7 IP sits in a block design `zynq_ps`, created by
  `create_ps7_ip.tcl` when `make project` runs, together with only the glue
  for M_AXI_GP0 (reset synchroniser, AXI3 to AXI4-Lite converter); all PL
  logic stays RTL. The block design's generated
  Verilog module `zynq_ps` is instantiated by hand in `board_dependent_top.sv`
  (no block-design wrapper; `board_dependent_top` stays the root). The block
  design is needed only because Vivado writes the PS7 hardware handoff
  (ps7_init, address map) into the `.xsa` only for a PS7 inside a block design.
  The MIO/DDR/PS_CLK pins are top-level ports; their locations and I/O
  standards come from the PS7 IP's own XDC, not `pinout.xdc`.
  After changing `create_ps7_ip.tcl`, recreate the project
  (`make clean-project docker-project`).
- `make program` only loads the PL; the PS is left unconfigured. Use
  `make sw-run` to bring up the PS (ps7_init) as well, or boot `BOOT.bin`
  from SD/QSPI.
- The docker wrapper uses `--privileged --net=host -v /dev:/dev`, the same flags
  as the image's own `make interactive`. Without them the Xilinx license manager
  aborts at `launch_runs` (`realloc(): invalid pointer` in `libXil_lmgr11`).
- `tmp/revision.sv` (package `revision`, git hash + build time) is generated by
  `make rev` on each build. Nothing uses it yet. It reports `unknown` until
  the repo has a commit.
