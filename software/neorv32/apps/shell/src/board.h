/*
 * board.h -- Tang Nano 20K / NEORV32 addresses and settings used by the shell.
 *
 * Must match fpga/Gowin/TangNano20K/ip/top/board_dependent_top.sv.
 */
#ifndef BOARD_H
#define BOARD_H

#include <stdint.h>

#define BOARD_NAME      "Sipeed Tang Nano 20K (GW2AR-LV18QN88C8/I7)"

/* UART0 -> BL616 USB-UART on the USB-C connector. */
#define CONSOLE_BAUD    115200u

/* XBUS scratch RAM (hdl/xbus_ram.sv, block RAM) used by memtest / crcbench. */
#define SCRATCH_BASE    0x90000000u
#define SCRATCH_SIZE    (16u * 1024u)
#define SCRATCH_END     (SCRATCH_BASE + SCRATCH_SIZE)

/* AXI4-Lite accelerators behind hdl/xbus_axil_bridge.sv. */
#define ACC_BASE        0xF0000000u
#define CRC32_BASE      (ACC_BASE + 0x000u)

/* GPIO: outputs 0..4 drive LED1..LED5 (LED0 is the hardware heartbeat),
 * inputs 0/1 are the two user buttons. */
#define GPIO_LED_COUNT  5u
#define GPIO_LED_MASK   ((1u << GPIO_LED_COUNT) - 1u)
#define GPIO_KEY_MASK   0x3u

#endif /* BOARD_H */
