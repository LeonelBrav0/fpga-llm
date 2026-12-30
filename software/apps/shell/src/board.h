/*
 * board.h -- PZ7020-StarLite addresses used by the shell.
 */
#ifndef BOARD_H
#define BOARD_H

#include <stdint.h>

#include "xparameters.h"

/* PS DDR as seen by CPU0 (lowest 1 MB is OCM), from the hardware handoff. */
#define DDR_BASE        ((uint32_t)XPAR_PS7_DDR_0_BASEADDRESS)
#define DDR_END         ((uint32_t)XPAR_PS7_DDR_0_HIGHADDRESS + 1u)

/*
 * Scratch DDR for memtest / crcbench. The application, its stack and heap sit
 * at the bottom of DDR (lscript.ld), well below 16 MB.
 */
#define SCRATCH_BASE    0x01000000u
#define SCRATCH_END     DDR_END

/*
 * PL accelerators behind M_AXI_GP0 -> M_AXI_ACC. Must match ACC_BASE in
 * fpga/Xilinx/scripts/create_ps7_ip.tcl. The register port is outside the
 * block design (RTL in board_dependent_top), so xparameters.h has no entry.
 */
#define ACC_BASE        0x43C00000u
#define CRC32_BASE      (ACC_BASE + 0x000u)

#endif /* BOARD_H */
