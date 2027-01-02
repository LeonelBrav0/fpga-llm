/*
 * crc32_accel.c -- driver for the FPGA CRC-32 accelerator and software
 * reference implementations.
 *
 * Register map: see hdl/axil_crc32.sv. Base address: CRC32_BASE (board.h),
 * reached over the NEORV32 XBUS and hdl/xbus_axil_bridge.sv. A byte store
 * to DATA drives byte enable 0001, which the bridge passes on as WSTRB.
 */
#include "crc32_accel.h"

#include "board.h"

#define CRC32_REG_ID     0x00u
#define CRC32_REG_CTRL   0x04u
#define CRC32_REG_DATA   0x08u
#define CRC32_REG_CRC    0x0Cu
#define CRC32_REG_COUNT  0x10u

#define CRC32_CTRL_INIT  0x1u

#define CRC32_POLY       0xEDB88320u     /* reflected 0x04C11DB7 */

#define REG32(off)  (*(volatile uint32_t *)(CRC32_BASE + (off)))
#define REG8(off)   (*(volatile uint8_t *)(CRC32_BASE + (off)))

bool crc32_hw_present(void)
{
    return REG32(CRC32_REG_ID) == CRC32_ID_VALUE;
}

uint32_t crc32_hw(const uint8_t *buf, size_t len)
{
    size_t i = 0;

    REG32(CRC32_REG_CTRL) = CRC32_CTRL_INIT;

    /* Whole words: one bus write absorbs 4 bytes, lane 0 (first byte) first. */
    for (; i + 4u <= len; i += 4u) {
        uint32_t w = (uint32_t)buf[i]
                   | ((uint32_t)buf[i + 1u] << 8)
                   | ((uint32_t)buf[i + 2u] << 16)
                   | ((uint32_t)buf[i + 3u] << 24);
        REG32(CRC32_REG_DATA) = w;
    }
    /* Tail: byte writes to DATA land on lane 0 with WSTRB = 0001. */
    for (; i < len; i++) {
        REG8(CRC32_REG_DATA) = buf[i];
    }

    return REG32(CRC32_REG_CRC);
}

uint32_t crc32_hw_count(void)
{
    return REG32(CRC32_REG_COUNT);
}

uint32_t crc32_sw_bitwise(const uint8_t *buf, size_t len)
{
    uint32_t crc = 0xFFFFFFFFu;

    for (size_t i = 0; i < len; i++) {
        crc ^= buf[i];
        for (int b = 0; b < 8; b++) {
            crc = (crc & 1u) ? (crc >> 1) ^ CRC32_POLY : (crc >> 1);
        }
    }
    return ~crc;
}

uint32_t crc32_sw_table(const uint8_t *buf, size_t len)
{
    static uint32_t table[256];
    static bool table_ready;
    uint32_t crc = 0xFFFFFFFFu;

    if (!table_ready) {
        for (uint32_t n = 0; n < 256u; n++) {
            uint32_t c = n;
            for (int b = 0; b < 8; b++) {
                c = (c & 1u) ? (c >> 1) ^ CRC32_POLY : (c >> 1);
            }
            table[n] = c;
        }
        table_ready = true;
    }

    for (size_t i = 0; i < len; i++) {
        crc = table[(crc ^ buf[i]) & 0xFFu] ^ (crc >> 8);
    }
    return ~crc;
}
