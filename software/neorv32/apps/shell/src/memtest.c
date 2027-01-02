/*
 * memtest.c -- test of the XBUS scratch RAM on the Tang Nano 20K.
 *
 * The scratch RAM (hdl/xbus_ram.sv, FPGA block RAM) sits at SCRATCH_BASE on
 * the NEORV32's external bus. It is outside the program's memory, so the
 * whole of it can be overwritten. Same structure as the Zynq DDR test:
 *   1. walking ones/zeros on the data bus at one address,
 *   2. walking ones on the address bus (power-of-two offsets),
 *   3. address-in-address over the whole region, then its complement,
 *   4. byte lanes: byte writes, read back as words.
 * The NEORV32 here has no caches, so every access goes to the RAM.
 */
#include "memtest.h"

#include <stdbool.h>

#include "board.h"
#include "console.h"
#include "timer.h"

#define TEST_WORDS      (SCRATCH_SIZE / sizeof(uint32_t))
#define PROGRESS_STEP   (TEST_WORDS / 16u)
#define MAX_REPORTED    8u

static volatile uint32_t *const mem = (volatile uint32_t *)SCRATCH_BASE;
static bool aborted;

static uint32_t report(uint32_t errors, uintptr_t addr, uint32_t exp_val,
                       uint32_t got)
{
    if (errors < MAX_REPORTED) {
        console_printf("    FAIL @0x%08x: wrote 0x%08x read 0x%08x\r\n",
                       (unsigned int)addr, (unsigned int)exp_val, (unsigned int)got);
    }
    return errors + 1u;
}

/* Called at progress points: notices Ctrl-C. */
static bool keep_going(void)
{
    if (console_abort_requested()) {
        aborted = true;
    }
    return !aborted;
}

static uint32_t test_data_bus(void)
{
    uint32_t errors = 0;

    for (uint32_t bit = 1u; bit != 0u; bit <<= 1) {
        uint32_t patterns[2] = { bit, ~bit };
        for (int i = 0; i < 2; i++) {
            mem[0] = patterns[i];
            uint32_t got = mem[0];
            if (got != patterns[i]) {
                errors = report(errors, (uintptr_t)&mem[0], patterns[i], got);
            }
        }
    }
    return errors;
}

static uint32_t test_address_bus(void)
{
    const uint32_t pattern = 0xAAAAAAAAu;
    const uint32_t anti = 0x55555555u;
    uint32_t errors = 0;

    for (uint32_t off = 1u; off < TEST_WORDS; off <<= 1) {
        mem[off] = pattern;
    }
    mem[0] = anti;

    for (uint32_t off = 1u; off < TEST_WORDS; off <<= 1) {
        uint32_t got = mem[off];
        if (got != pattern) {
            errors = report(errors, (uintptr_t)&mem[off], pattern, got);
        }
    }
    return errors;
}

static uint32_t test_address_in_address(uint32_t invert)
{
    uint32_t errors = 0;

    for (uint32_t i = 0; i < TEST_WORDS; i++) {
        mem[i] = ((uint32_t)(uintptr_t)&mem[i]) ^ invert;
    }

    for (uint32_t i = 0; i < TEST_WORDS; i++) {
        uint32_t exp_val = ((uint32_t)(uintptr_t)&mem[i]) ^ invert;
        uint32_t got = mem[i];
        if (got != exp_val) {
            errors = report(errors, (uintptr_t)&mem[i], exp_val, got);
        }
        if ((i + 1u) % PROGRESS_STEP == 0u) {
            console_putc('.');
            if (!keep_going()) {
                break;
            }
        }
    }
    console_puts("\r\n");
    return errors;
}

/* Byte stores must only touch their own lane (checks the byte enables). */
static uint32_t test_byte_lanes(void)
{
    volatile uint8_t *const mem8 = (volatile uint8_t *)SCRATCH_BASE;
    uint32_t errors = 0;

    for (uint32_t i = 0; i < TEST_WORDS; i++) {
        mem[i] = 0u;
    }
    for (uint32_t i = 0; i < TEST_WORDS * 4u; i++) {
        mem8[i] = (uint8_t)(i * 7u + 1u);
    }
    for (uint32_t i = 0; i < TEST_WORDS; i++) {
        uint32_t b = i * 4u;
        uint32_t exp_val = (uint32_t)(uint8_t)(b * 7u + 1u)
                         | ((uint32_t)(uint8_t)((b + 1u) * 7u + 1u) << 8)
                         | ((uint32_t)(uint8_t)((b + 2u) * 7u + 1u) << 16)
                         | ((uint32_t)(uint8_t)((b + 3u) * 7u + 1u) << 24);
        uint32_t got = mem[i];
        if (got != exp_val) {
            errors = report(errors, (uintptr_t)&mem[i], exp_val, got);
        }
    }
    return errors;
}

uint32_t memtest_run(uint32_t passes)
{
    uint32_t total = 0;
    uint32_t pass;

    aborted = false;
    (void)console_abort_requested();    /* drop stale input */

    console_printf("memtest: 0x%08x..0x%08x (%u KB), ",
                   (unsigned int)SCRATCH_BASE, (unsigned int)(SCRATCH_END - 1u),
                   (unsigned int)(SCRATCH_SIZE >> 10));
    if (passes == 0u) {
        console_puts("until Ctrl-C\r\n");
    } else {
        console_printf("%u pass(es), Ctrl-C to stop\r\n", (unsigned int)passes);
    }

    for (pass = 1u; passes == 0u || pass <= passes; pass++) {
        uint32_t e_data, e_addr, e_aia = 0, e_naia = 0, e_byte = 0;
        uint64_t t0 = timer_now();

        console_printf("pass %u\r\n", (unsigned int)pass);
        console_puts("  data bus ...\r\n");
        e_data = test_data_bus();
        console_puts("  address bus ...\r\n");
        e_addr = test_address_bus();
        if (keep_going()) {
            console_puts("  address-in-address  ");
            e_aia = test_address_in_address(0u);
        }
        if (keep_going()) {
            console_puts("  ~address-in-address ");
            e_naia = test_address_in_address(0xFFFFFFFFu);
        }
        if (keep_going()) {
            console_puts("  byte lanes ...\r\n");
            e_byte = test_byte_lanes();
        }
        uint32_t ms = timer_cycles_to_us(timer_now() - t0) / 1000u;

        uint32_t errs = e_data + e_addr + e_aia + e_naia + e_byte;
        total += errs;
        if (aborted) {
            console_printf("pass %u: stopped by Ctrl-C (%u errors so far)\r\n",
                           (unsigned int)pass, (unsigned int)errs);
            break;
        }
        console_printf("pass %u: %s in %u ms (data %u, addr %u, aia %u, ~aia %u, byte %u errors)\r\n",
                       (unsigned int)pass, errs ? "FAIL" : "OK", (unsigned int)ms,
                       (unsigned int)e_data, (unsigned int)e_addr, (unsigned int)e_aia,
                       (unsigned int)e_naia, (unsigned int)e_byte);
    }

    console_printf("memtest: %s, %u error(s) in %u completed pass(es)\r\n",
                   total ? "FAIL" : (aborted ? "stopped" : "PASS"), (unsigned int)total,
                   (unsigned int)(pass - 1u));
    return total;
}
