# software/neorv32 — NEORV32 software for the Tang Nano 20K

Bare-metal software for the NEORV32 RISC-V SoC of the Tang Nano 20K target
(`DEVICE=tangnano20k`), built with the NEORV32 software framework
(`third_party/neorv32/sw`, git submodule) and the xPack GNU RISC-V Embedded
GCC (`riscv-none-elf-`, downloaded by `make toolchain` into `tools/`).

```
make DEVICE=tangnano20k docker-sw       # only the software
make DEVICE=tangnano20k docker-build    # software + bitstream (the app is baked into IMEM)
make DEVICE=tangnano20k docker-program
make DEVICE=tangnano20k term            # host: picocom/tio/screen on UART_TTY at 115200
```

Output goes to `build/tangnano20k/sw/<app>/`:

| File                       | What                                                         |
|----------------------------|--------------------------------------------------------------|
| `shell.elf`, `shell.asm`   | the application and its disassembly                          |
| `neorv32_imem_image.vhd`   | IMEM ROM image, read by synthesis (replaces the upstream one) |
| `neorv32_exe.bin`          | image for the NEORV32 UART bootloader (not used by this design) |

`SW_APP=<name>` selects another application in `apps/<name>/` (default
`shell`); its Makefile has to include `common.mk` the way
`apps/shell/Makefile` does. The IMEM is a ROM in this design, so an app is
loaded by rebuilding the bitstream.

## Layout

```
apps/shell/Makefile       wraps third_party/neorv32/sw/common/common.mk: ISA
                          (rv32imc_zicsr_zifencei), IMEM/DMEM sizes, output in build/
apps/shell/src/
  main.c                  command table and handlers
  console.c/.h            polled UART0 console: line editing, Ctrl-C, small printf
  memtest.c/.h            test of the XBUS scratch RAM
  crc32_accel.c/.h        driver for the FPGA CRC-32 engine + SW references
  timer.h                 elapsed time from the cycle counter
  board.h                 memory map (scratch RAM, accelerator base), LEDs, keys
```

## shell

Connect a terminal to the BL616's second serial port at 115200 8N1 (see the
top-level README about closing it before programming). Prompt `tn20k> `;
Backspace edits, Ctrl-U clears the line, Ctrl-C cancels a line or stops a
running command. Same commands as the Zynq shell, plus the board I/O:

| Command          | What                                                         |
|------------------|--------------------------------------------------------------|
| `help`           | list commands                                                |
| `info`           | board, CPU clock, memory map, accelerator status, build time |
| `memtest [N]`    | scratch RAM test, N passes (default 1, `0` = until Ctrl-C)    |
| `crc [text]`     | CRC-32 of `text` computed in the FPGA; checked against SW    |
| `crc`            | interactive: each line typed is hashed in HW; empty line or Ctrl-C exits |
| `crcbench [KB]`  | throughput of HW vs SW (bitwise, table) over 1..16 KB        |
| `led [mask]`     | set LED1..LED5 (bit 0 = LED1); without mask, show            |
| `keys`           | raw state of the two buttons (pins 88/87)                    |

`memtest` covers the 16 KB XBUS scratch RAM at 0x9000_0000 (block RAM, outside
the program's memory): data-bus walking ones/zeros, address-bus walking ones,
address-in-address and its complement, then byte-lane writes. One line per
pass.

Transcript from `make DEVICE=tangnano20k sim` (simulated, 27 MHz):

```
tn20k> crc 123456789
  9 bytes  CRC-32 0xcbf43926  (hw 9 us, sw 0xcbf43926 69 us)  match
tn20k> crcbench 2
crcbench: 2 KB at 0x90000000
  hw (FPGA, XBUS writes)   0x2c426faf  1198 us  1.7 MB/s
  sw bitwise               0x2c426faf  15097 us  0.1 MB/s
  sw table                 0x2c426faf  4782 us  0.4 MB/s
```

(The `sw table` time includes building the table on first use.)

### CRC-32 accelerator

The same `hdl/axil_crc32.sv` as on the Zynq, at 0xF000_0000 behind
`hdl/xbus_axil_bridge.sv`. One 32-bit store to DATA absorbs four bytes in one
clock, but the CPU loop around it (four byte loads, assembling the word, the
store and its XBUS + AXI4-Lite round trip) takes about 60 clocks per word at
the measured 1.7 MB/s. So it beats the software CRC by 4-10x and no more; a
DMA feeding the engine would be the next step.

Faults: the shell installs the NEORV32 runtime environment, so an access to an
unmapped XBUS address (answered with a bus error by the decoder) prints an
`<RTE>` message and execution continues after the faulting instruction.

To add a command, write a handler in `main.c` and add it to `commands[]`.
