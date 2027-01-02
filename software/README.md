# software — Zynq-7000 PS software for the PZ7020-StarLite

(The NEORV32 software for the Tang Nano 20K target is in `neorv32/`, see
`neorv32/README.md`. Everything below is about the Zynq.)

Bare-metal (standalone BSP) software for the ARM Cortex-A9 processing system,
built with the Vitis 2025.2 Python API from the hardware handoff
(`build/zynq7020/export/pz7020_starlite.xsa`) written by `make build`.

```
make docker-build        # bitstream + .xsa (PS7 config, address map)
make docker-sw           # platform + FSBL + apps + BOOT.bin
make docker-sw-run       # JTAG: bitstream, ps7_init, run the shell on CPU0
```

Output goes to `build/zynq7020/sw/export/`:

| File           | What                                                        |
|----------------|-------------------------------------------------------------|
| `fsbl.elf`     | First-stage boot loader (zynq_fsbl), configured from the XSA |
| `shell.elf`    | the UART shell, linked to run from DDR                      |
| `ps7_init.tcl` | PS7 init (clocks, MIO, DDR) for JTAG runs                   |
| `boot.bif`     | bootgen input                                               |
| `BOOT.bin`     | FSBL + bitstream + `shell.elf`, for SD card or QSPI boot     |

The Vitis workspace (`build/zynq7020/sw/workspace/`) is generated and is
rebuilt from scratch on every `make sw`. Only the sources here are tracked.

## Layout

```
scripts/build_sw.py      Vitis flow: platform (standalone on ps7_cortexa9_0 +
                         zynq_fsbl), one app per apps/<name>, bootgen
scripts/run_jtag.tcl     xsdb: rst, fpga -file, ps7_init, dow, con
apps/shell/src/          interactive UART shell
  main.c                 command table and handlers
  console.c/.h           polled UART0 line input, Ctrl-C detection
  memtest.c/.h           DDR3 test
  crc32_accel.c/.h       driver for the PL CRC-32 engine + SW references
  board.h                memory map (DDR scratch area, accelerator base)
```

To add an application, create `apps/<name>/src/` and add `<name>` to `APPS`
in `scripts/build_sw.py`. The first entry of `APPS` is the one in `BOOT.bin`.
Run another app over JTAG with `make docker-sw-run SW_APP=<name>`.

## PS configuration

The PS7 IP is created by `fpga/Xilinx/scripts/create_ps7_ip.tcl` (in
block design `zynq_ps`) and instantiated in `board_dependent_top.sv`. From the board schematic
(`doc/04.硬件相关--Hardware.zip`, sheets 4–15):

| Item         | Setting                                                     |
|--------------|-------------------------------------------------------------|
| PS_CLK       | 33.333 MHz (Y1); CPU 666 MHz                                |
| DDR          | 1× MT41K256M16 (512 MB), 16-bit, DDR3 at 1.5 V, 533 MHz     |
| MIO bank 500 | 3.3 V — QSPI MIO 1–6 (+ feedback clock MIO 8), UART0 MIO 10/11 |
| MIO bank 501 | 1.8 V — ENET0 RGMII MIO 16–27, USB0 MIO 28–39, SD0 MIO 40–45, USB PHY reset MIO 46, MDIO MIO 52/53 |
| PL           | FCLK_CLK0 100 MHz; M_AXI_GP0 → AXI4-Lite at 0x43C0_0000 (accelerators) |

Console: UART0 → CH340E USB-UART, 115200 8N1.

## Boot mode (switch J1, sheet 5)

| Mode  | MIO[5] | MIO[4] |
|-------|--------|--------|
| JTAG  | 0      | 0      |
| QSPI  | 1      | 0      |
| SD    | 1      | 1      |

For SD boot, copy `BOOT.bin` to the first FAT32 partition of the card.

## shell

Connect a terminal to the CH340E port (e.g. `picocom -b 115200 /dev/ttyUSB0`)
and start the board. Prompt `pz7020> `; Backspace edits, Ctrl-U clears the
line, Ctrl-C cancels a line or stops a running command.

| Command          | What                                                         |
|------------------|--------------------------------------------------------------|
| `help`           | list commands                                                |
| `info`           | board, CPU clock, DDR range, accelerator status, build time  |
| `memtest [N]`    | DDR3 test, N passes (default 1, `0` = until Ctrl-C)          |
| `crc [text]`     | CRC-32 of `text` computed in the PL; checked against SW       |
| `crc`            | interactive: each line typed is hashed in HW; empty line or Ctrl-C exits |
| `crcbench [KB]`  | throughput of HW vs SW (bitwise, table) over KB of DDR data  |

`memtest` covers 0x0100_0000–0x1FFF_FFFF (everything above the application):
data-bus walking ones/zeros, address-bus walking ones, then address-in-address
and its complement. Each pass takes a few seconds; one line per pass.

`crc` example:

```
pz7020> crc 123456789
  9 bytes  CRC-32 0xcbf43926  (hw <t> us, sw 0xcbf43926 <t> us)  match
```

### CRC-32 accelerator

`hdl/axil_crc32.sv`, on FCLK_CLK0 at 0x43C0_0000 (register map in the
source). One 32-bit write to DATA absorbs four bytes in one PL clock; the CPU
feeds it with `Xil_Out32` through M_AXI_GP0. That makes it bus-bound: each
write is a strongly-ordered round trip to the PL, so expect it to beat the
bit-at-a-time software CRC but not the table-driven one. `crcbench` shows the
real numbers. The next step for throughput would be DMA (e.g. an AXI master or
AXI-Stream + AXI DMA on an HP port) instead of CPU writes.

The RTL has a self-checking testbench: `make docker-sim`.

To add a command, write a handler in `main.c` and add it to `commands[]`.
