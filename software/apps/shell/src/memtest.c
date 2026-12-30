/*
 * memtest.c -- PS DDR3 test for the PZ7020-StarLite.
 *
 * The board has one MT41K256M16 (512 MB, 16-bit bus). The CPU sees it as
 * ps7_ddr_0 at 0x0010_0000 .. 0x1FFF_FFFF (the lowest 1 MB is OCM). The test
 * covers SCRATCH_BASE .. SCRATCH_END (everything above the application).
 * Each pass runs:
 *   1. walking ones/zeros on the data bus at one address,
 *   2. walking ones on the address bus (power-of-two offsets),
 *   3. address-in-address over the whole region, then its complement.
 * The D-cache stays on for speed and is flushed between writing and reading,
 * so every read-back comes from the DRAM.
 */
#include "memtest.h"

#include <stdbool.h>

#include "board.h"
#include "console.h"
#include "xil_cache.h"
#include "xil_printf.h"
#include "xiltimer.h"

#define TEST_WORDS      ((SCRATCH_END - SCRATCH_BASE) / sizeof(uint32_t))
#define PROGRESS_STEP   (64u * 1024u * 1024u / sizeof(uint32_t))
#define MAX_REPORTED    8u

static volatile uint32_t *const mem = (volatile uint32_t *)SCRATCH_BASE;
static bool aborted;

static uint32_t report(uint32_t errors, uintptr_t addr, uint32_t exp_val,
                       uint32_t got)
{
    if (errors < MAX_REPORTED) {
        xil_printf("    FAIL @0x%08x: wrote 0x%08x read 0x%08x\r\n",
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
            Xil_DCacheFlushRange((INTPTR)&mem[0], sizeof(uint32_t));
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
    Xil_DCacheFlush();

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
        if ((i + 1u) % PROGRESS_STEP == 0u && !keep_going()) {
            return errors;
        }
    }
    Xil_DCacheFlush();

    for (uint32_t i = 0; i < TEST_WORDS; i++) {
        uint32_t exp_val = ((uint32_t)(uintptr_t)&mem[i]) ^ invert;
        uint32_t got = mem[i];
        if (got != exp_val) {
            errors = report(errors, (uintptr_t)&mem[i], exp_val, got);
        }
        if ((i + 1u) % PROGRESS_STEP == 0u) {
            xil_printf(".");
            if (!keep_going()) {
                break;
            }
        }
    }
    xil_printf("\r\n");
    return errors;
}

uint32_t memtest_run(uint32_t passes)
{
    uint32_t total = 0;
    uint32_t pass;

    aborted = false;
    (void)console_abort_requested();    /* drop stale input */

    xil_printf("memtest: 0x%08x..0x%08x (%d MB), ",
               (unsigned int)SCRATCH_BASE, (unsigned int)(SCRATCH_END - 1u),
               (int)((SCRATCH_END - SCRATCH_BASE) >> 20));
    if (passes == 0u) {
        xil_printf("until Ctrl-C\r\n");
    } else {
        xil_printf("%d pass(es), Ctrl-C to stop\r\n", (int)passes);
    }

    for (pass = 1u; passes == 0u || pass <= passes; pass++) {
        uint32_t e_data, e_addr, e_aia = 0, e_naia = 0;
        XTime t0, t1;

        XTime_GetTime(&t0);
        xil_printf("pass %d\r\n", (int)pass);
        xil_printf("  data bus ...\r\n");
        e_data = test_data_bus();
        xil_printf("  address bus ...\r\n");
        e_addr = test_address_bus();
        if (keep_going()) {
            xil_printf("  address-in-address  ");
            e_aia = test_address_in_address(0u);
        }
        if (keep_going()) {
            xil_printf("  ~address-in-address ");
            e_naia = test_address_in_address(0xFFFFFFFFu);
        }
        XTime_GetTime(&t1);

        uint32_t errs = e_data + e_addr + e_aia + e_naia;
        total += errs;
        if (aborted) {
            xil_printf("pass %d: stopped by Ctrl-C (%d errors so far)\r\n",
                       (int)pass, (int)errs);
            break;
        }
        xil_printf("pass %d: %s in %d ms (data %d, addr %d, aia %d, ~aia %d errors)\r\n",
                   (int)pass, errs ? "FAIL" : "OK",
                   (int)((t1 - t0) / (COUNTS_PER_SECOND / 1000u)),
                   (int)e_data, (int)e_addr, (int)e_aia, (int)e_naia);
    }

    xil_printf("memtest: %s, %d error(s) in %d completed pass(es)\r\n",
               total ? "FAIL" : (aborted ? "stopped" : "PASS"), (int)total,
               (int)(pass - 1u));
    return total;
}
