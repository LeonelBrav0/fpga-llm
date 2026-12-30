/*
 * crc32_accel.h -- driver for the PL CRC-32 accelerator (hdl/axil_crc32.sv)
 * and software reference implementations.
 *
 * CRC-32 as used by Ethernet/zip/PNG: CRC("123456789") = 0xCBF43926.
 */
#ifndef CRC32_ACCEL_H
#define CRC32_ACCEL_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#define CRC32_ID_VALUE  0x43523332u     /* ASCII "CR32" */

/* True if the accelerator answers with the expected ID register. */
bool crc32_hw_present(void);

/* CRC of buf[0..len) computed by the PL accelerator. */
uint32_t crc32_hw(const uint8_t *buf, size_t len);

/* Bytes the accelerator absorbed since its last INIT (COUNT register). */
uint32_t crc32_hw_count(void);

/* Software references: bit-at-a-time, and 256-entry table. */
uint32_t crc32_sw_bitwise(const uint8_t *buf, size_t len);
uint32_t crc32_sw_table(const uint8_t *buf, size_t len);

#endif /* CRC32_ACCEL_H */
