# fpga-llm — PZ7020-StarLite and Tang Nano 20K

FPGA project for two boards, structured after `idp4-firmware`: a Makefile that
exports its variables to the tool scripts, `.f` filelists parsed by
`fpga/common/scripts/filelist.tcl`, and a device directory per board holding
constraints plus the `board_dependent_top` root module. Shared RTL lives in
`hdl/`.

| `DEVICE`              | Board                                   | Flow                                   |
|-----------------------|-----------------------------------------|----------------------------------------|
| `zynq7020` (default)  | Puzhi PZ7020-StarLite, `xc7z020clg400-2` | Vivado + Vitis (Docker)                |
| `tangnano20k`         | Sipeed Tang Nano 20K, `GW2AR-LV18QN88C8/I7` | GHDL/yosys, nextpnr-himbaechel, gowin_pack, openFPGALoader (OSS CAD Suite, Docker) |

Pick the board with `make DEVICE=... <target>` or a `DEVICE=` line in `.env`
(the command line wins). `make help` lists the targets of the selected board.

- **PZ7020-StarLite**: the top level instantiates the Zynq processing system
  (PS7 IP in module `zynq_ps`, with the on-board 512 MB DDR3), a PL LED blinky
  and a CRC-32 accelerator on the PS's AXI GP0 port. `software/` builds the
  bare-metal PS software (FSBL, an interactive UART shell with a DDR test and
  the CRC accelerator demo, BOOT.bin).
- **Tang Nano 20K**: a [NEORV32](https://github.com/stnolting/neorv32) RISC-V
  SoC (git submodule `third_party/neorv32`) with the same CRC-32 accelerator
  RTL on its external bus, and the same UART shell ported to NEORV32
  (`software/neorv32/`), baked into the bitstream. The console is the BL616
  USB-UART, i.e. the same USB-C cable that programs the board. See
  [Tang Nano 20K](#tang-nano-20k) below.

## Quick start (PZ7020-StarLite, `DEVICE=zynq7020`)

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

(With `DEVICE=tangnano20k` in `.env`, add `DEVICE=zynq7020` to these commands.)

Reports go to `build/zynq7020/reports/` and logs to `build/zynq7020/log/`.
`make build` also writes the hardware handoff `build/zynq7020/export/pz7020_starlite.xsa`
used by `make sw`; software output goes to `build/zynq7020/sw/export/`
(see `software/README.md`).
`make build` exits non-zero if setup or hold timing is not met.

## Layout

```
Makefile                                  DEVICE selection, rev, docker-<target> wrappers, clean
hdl/blinky.sv                             vendor-independent blink generator
hdl/axil_crc32.sv                         CRC-32 accelerator, AXI4-Lite slave (both boards)
hdl/xbus_axil_bridge.sv                   NEORV32 XBUS (Wishbone) -> AXI4-Lite master
hdl/xbus_ram.sv                           block RAM as an XBUS slave
hdl/tb/                                   self-checking testbenches (make sim, zynq7020)
software/                                 Zynq PS software (Vitis), see software/README.md
software/neorv32/                         NEORV32 software (Tang Nano 20K), see software/neorv32/README.md
third_party/neorv32/                      NEORV32 processor + software framework (git submodule, v1.14.0)
tools/                                    downloaded RISC-V GCC (git-ignored, `make toolchain`)
fpga/common/common.f                      device-independent sources
fpga/common/scripts/                      filelist.tcl, find-revision.sh (from idp4-firmware)

fpga/Xilinx/xilinx.mk                     DEVICE=zynq7020 targets (Vivado, xsim, Vitis)
fpga/Xilinx/scripts/                      create_project / update_sources / build / program .tcl
fpga/Xilinx/scripts/create_ps7_ip.tcl     PS7 (block design `zynq_ps`) for this board (DDR, MIO)
fpga/Xilinx/Zynq7020/zynq7020.f           device filelist (-f common.f + board top)
fpga/Xilinx/Zynq7020/constraints/         pinout.xdc, timing.xdc, generic.xdc
fpga/Xilinx/Zynq7020/ip/top/board_dependent_top.sv
fpga/Xilinx/Zynq7020/Vivado/              generated project (git-ignored)

fpga/Gowin/gowin.mk                       DEVICE=tangnano20k targets (toolchain, sw, synth, build, program, sim)
fpga/Gowin/scripts/                       synth.tcl (yosys + GHDL), neorv32_to_verilog.tcl, neorv32_files.tcl
fpga/Gowin/TangNano20K/tangnano20k.f      device filelist (-f common.f + wrapper + XBUS slaves + board top)
fpga/Gowin/TangNano20K/constraints/       tangnano20k.cst
fpga/Gowin/TangNano20K/ip/neorv32/        neorv32_tangnano20k.vhd (SoC configuration)
fpga/Gowin/TangNano20K/ip/top/board_dependent_top.sv
fpga/Gowin/TangNano20K/sim/               system testbench, Gowin BSRAM/DSP sim models
```

## PZ7020-StarLite

### Behaviour of the bring-up design

| LED  | normal                        | KEY1 held     | KEY2 held |
|------|-------------------------------|---------------|-----------|
| LED1 | 1 Hz heartbeat                | 1 Hz          | on        |
| LED2 | 1 Hz, antiphase to LED1       | 4 Hz          | on        |

### Board pins and where they came from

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

### Notes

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

## Tang Nano 20K

Open-source flow, everything inside the OSS CAD Suite image
(`oss-cad-suite-ubuntu-24.04.2:2026-12-31`, override with `OSS_DOCKER_IMAGE`).
The image has no RISC-V compiler, so the first step downloads the xPack GNU
RISC-V Embedded GCC (checksum-verified) into `tools/`.

```
git submodule update --init third_party/neorv32     # after a fresh clone
make DEVICE=tangnano20k docker-toolchain            # once: xPack riscv-none-elf-gcc 15.2.0-1 -> tools/
make DEVICE=tangnano20k docker-build                # sw + synth + P&R + pack -> build/tangnano20k/export/tangnano20k.fs
make DEVICE=tangnano20k docker-program              # load into SRAM over USB-JTAG (lost at power-off)
make DEVICE=tangnano20k docker-flash                # write the on-board SPI flash (persistent)
make DEVICE=tangnano20k term                        # serial console on the host (UART_TTY, default /dev/ttyUSB1)
make DEVICE=tangnano20k docker-sim                  # RTL system sim: boots the shell, types commands, checks answers
make DEVICE=tangnano20k docker-sim-netlist          # the same on the post-synthesis netlist
```

`make build` runs `sw` first, because the application is part of the
bitstream: the NEORV32 boots straight from IMEM, which is a ROM initialized
with `build/tangnano20k/sw/shell/neorv32_imem_image.vhd`. Changing the
software therefore means `make build` + `make program` again (about a
minute). `make build` fails if nextpnr does not meet the 27 MHz timing target.
Reports: `build/tangnano20k/reports/` (`synth_utilization.rpt`,
`pnr_utilization.rpt`, `pnr_timing.rpt`), logs: `build/tangnano20k/log/`.

### One USB-C cable

The on-board BL616 is both the JTAG programmer and a USB-UART bridge, so the
console uses the same USB-C connector as programming. The host sees two serial
ports; the FPGA UART is the second one (`/dev/ttyUSB1` if nothing else is
plugged in). Two known quirks, from Sipeed's documentation:

- The FPGA cannot be programmed while the UART port is open: quit the
  terminal (`Ctrl-A Ctrl-X` in picocom, `Ctrl-A k` in screen) before
  `make program`, then reopen it. The shell's banner prints once after
  reset, so press Enter for a fresh prompt.
- If the baud rate comes out at 4x or the output is garbled, update the BL616
  firmware (Sipeed wiki, "update debugger").

### Design

```
 clk 27 MHz ──> NEORV32 rv32imc (Zicsr, Zicntr, DSP multiplier)
                 ├─ IMEM 0x0000_0000  32 KB window, ROM = application image
                 ├─ DMEM 0x8000_0000  16 KB
                 ├─ UART0 ───────────── pins 69/70 ── BL616 ── USB-C
                 ├─ GPIO out 0..4 ───── LED1..LED5;  GPIO in 0/1 ── buttons (pins 88/87)
                 ├─ CLINT (timer)
                 └─ XBUS ── decoder (board_dependent_top)
                             ├─ 0x9000_0000  xbus_ram, 16 KB scratch (memtest, crcbench)
                             ├─ 0xF000_0000  xbus_axil_bridge ── axil_crc32 (same RTL as the Zynq)
                             └─ other        bus error
 LED0 = 1 Hz hardware heartbeat (proves clock + configuration)
```

The SoC configuration is in
`fpga/Gowin/TangNano20K/ip/neorv32/neorv32_tangnano20k.vhd` (GHDL
elaborates it with its default generics); the memory sizes and ISA also
appear in `software/neorv32/apps/shell/Makefile` and must match.

Build results (as built during bring-up): 5209/20736 LUT4 (25 %), 2111 DFF, 24/46 BSRAM,
1 DSP (MULT36X36); Fmax 62 MHz against the 27 MHz clock.

The shell is described in `software/neorv32/README.md`.

### Pins

From Sipeed's TangNano-20K-example (`uart/src/top.cst`,
`led/blink_led/src/blink_led.cst`) and apicula's `examples/tangnano20k.cst`,
which agree:

| Signal      | Pin    | Notes                                   |
|-------------|--------|-----------------------------------------|
| clk_27m     | 4      | 27 MHz oscillator                       |
| uart_tx     | 69     | FPGA -> BL616                           |
| uart_rx     | 70     | BL616 -> FPGA (pull-up)                 |
| led_n[5:0]  | 15..20 | active low                              |
| key[0]      | 88     | button; polarity not documented         |
| key[1]      | 87     | button; polarity not documented         |

The buttons only feed GPIO inputs (the shell's `keys` command shows them raw);
there is no reset button, reprogramming restarts the design.

### Notes

- Shared RTL in `hdl/` has to get through yosys' SystemVerilog front end as
  well as Vivado: no `return` (assign to the function name), no `i++` (use
  `i = i + 1`), and no `assert ... else` (guarded with `` `ifndef YOSYS ``
  in `blinky.sv`).
- `sim` converts the NEORV32 wrapper to Verilog through the GHDL plugin and
  runs the board top in Verilator; `tb_tangnano20k.sv` is the serial terminal.
  `sim-netlist` runs the JSON netlist that goes to nextpnr, with yosys' Gowin
  cell models plus `sim/gowin_prims_sim.v` (yosys ships only empty stubs for
  the `SP` block RAM and `MULT36X36`), so it also checks the technology
  mapping, e.g. the program image in the BSRAM `INIT_RAM` parameters. Neither
  covers place & route or the bitstream packer.
- Next steps if more is needed: the GW2AR-18 has 64 Mbit SDRAM in the
  package (a controller on the XBUS would give memtest something bigger to
  chew on), and a PLL (rPLL) could raise the clock; timing already allows
  about 60 MHz.
