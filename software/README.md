# software — Zynq-7000 PS software for the PZ7020-StarLite

Bare-metal (standalone BSP) software for the ARM Cortex-A9 processing system,
built with the Vitis 2025.2 Python API from the hardware handoff
(`build/zynq7020/export/pz7020_starlite.xsa`) written by `make build`.

```
make docker-build        # bitstream + .xsa (PS7 config, address map)
make docker-sw           # platform + FSBL + apps + BOOT.bin
make docker-sw-run       # JTAG: bitstream, ps7_init, run ddr_test on CPU0
```

Output goes to `build/zynq7020/sw/export/`:

| File           | What                                                        |
|----------------|-------------------------------------------------------------|
| `fsbl.elf`     | First-stage boot loader (zynq_fsbl), configured from the XSA |
| `ddr_test.elf` | the application, linked to run from DDR                     |
| `ps7_init.tcl` | PS7 init (clocks, MIO, DDR) for JTAG runs                   |
| `boot.bif`     | bootgen input                                               |
| `BOOT.bin`     | FSBL + bitstream + `ddr_test.elf`, for SD card or QSPI boot  |

The Vitis workspace (`build/zynq7020/sw/workspace/`) is generated and is
rebuilt from scratch on every `make sw`. Only the sources here are tracked.

## Layout

```
scripts/build_sw.py      Vitis flow: platform (standalone on ps7_cortexa9_0 +
                         zynq_fsbl), one app per apps/<name>, bootgen
scripts/run_jtag.tcl     xsdb: rst, fpga -file, ps7_init, dow, con
apps/ddr_test/src/       DDR3 bring-up test (UART0 console)
```

To add an application, create `apps/<name>/src/` and add `<name>` to `APPS`
in `scripts/build_sw.py`. The first entry of `APPS` is the one in `BOOT.bin`.
Run another app over JTAG with `make docker-sw-run SW_APP=<name>`.

## PS configuration

The PS7 IP is created by `fpga/Xilinx/scripts/create_ps7_ip.tcl` (alone in
block design `zynq_ps`) and instantiated in `board_dependent_top.sv`. From the board schematic
(`doc/04.硬件相关--Hardware.zip`, sheets 4–15):

| Item         | Setting                                                     |
|--------------|-------------------------------------------------------------|
| PS_CLK       | 33.333 MHz (Y1); CPU 666 MHz                                |
| DDR          | 1× MT41K256M16 (512 MB), 16-bit, DDR3 at 1.5 V, 533 MHz     |
| MIO bank 500 | 3.3 V — QSPI MIO 1–6 (+ feedback clock MIO 8), UART0 MIO 10/11 |
| MIO bank 501 | 1.8 V — ENET0 RGMII MIO 16–27, USB0 MIO 28–39, SD0 MIO 40–45, USB PHY reset MIO 46, MDIO MIO 52/53 |
| PL           | FCLK_CLK0 100 MHz, FCLK_RESET0_N; no AXI ports yet          |

Console: UART0 → CH340E USB-UART, 115200 8N1.

## Boot mode (switch J1, sheet 5)

| Mode  | MIO[5] | MIO[4] |
|-------|--------|--------|
| JTAG  | 0      | 0      |
| QSPI  | 1      | 0      |
| SD    | 1      | 1      |

For SD boot, copy `BOOT.bin` to the first FAT32 partition of the card.

## ddr_test

Tests 0x0100_0000–0x1FFF_FFFF (everything above the application): data-bus
walking ones/zeros, address-bus walking ones, then address-in-address and its
complement, in an endless loop, printing one line per pass on UART0.
