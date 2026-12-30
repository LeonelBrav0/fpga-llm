/*
 * ddr_test -- bring-up test for the PS DDR3 of the PZ7020-StarLite.
 *
 * Runs bare-metal (standalone BSP) on CPU0 from DDR and reports on UART0
 * (MIO 10/11 -> CH340E USB-UART, 115200 8N1).
 *
 * The board has one MT41K256M16 (512 MB, 16-bit bus). The CPU sees it as
 * ps7_ddr_0 at 0x0010_0000 .. 0x1FFF_FFFF (the lowest 1 MB is OCM), taken from
 * xparameters.h. The application, its stack and its heap live at the bottom
 * of DDR (see the generated lscript.ld), so the test covers 0x0100_0000 up to
 * the end of DDR. Each pass runs:
 *   1. walking ones/zeros on the data bus at one address,
 *   2. walking ones on the address bus (power-of-two offsets),
 *   3. address-in-address over the whole region, then its complement.
 * The D-cache stays on for speed and is flushed between writing and reading,
 * so every read-back comes from the DRAM.
 */
#include <stdint.h>

#include "xil_cache.h"
#include "xil_printf.h"
#include "xil_types.h"
#include "xparameters.h"

#define DDR_BASE        ((uint32_t)XPAR_PS7_DDR_0_BASEADDRESS)
#define DDR_END         ((uint32_t)XPAR_PS7_DDR_0_HIGHADDRESS + 1u)
#define TEST_BASE       0x01000000u /* above the application */
#define TEST_END        DDR_END
#define TEST_WORDS      ((TEST_END - TEST_BASE) / sizeof(uint32_t))
#define PROGRESS_STEP   (64u * 1024u * 1024u / sizeof(uint32_t))
#define MAX_REPORTED    8u

static volatile uint32_t *const mem = (volatile uint32_t *)TEST_BASE;

static uint32_t report(uint32_t errors, uintptr_t addr, uint32_t expect,
                       uint32_t got)
{
    if (errors < MAX_REPORTED) {
        xil_printf("    FAIL @0x%08x: wrote 0x%08x read 0x%08x\r\n",
                   (unsigned int)addr, (unsigned int)expect, (unsigned int)got);
    }
    return errors + 1u;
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
    }
    Xil_DCacheFlush();

    for (uint32_t i = 0; i < TEST_WORDS; i++) {
        uint32_t expect = ((uint32_t)(uintptr_t)&mem[i]) ^ invert;
        uint32_t got = mem[i];
        if (got != expect) {
            errors = report(errors, (uintptr_t)&mem[i], expect, got);
        }
        if ((i + 1u) % PROGRESS_STEP == 0u) {
            xil_printf(".");
        }
    }
    xil_printf("\r\n");
    return errors;
}

int main(void)
{
    xil_printf("\r\n\r\nPZ7020-StarLite PS DDR3 test\r\n");
    xil_printf("DDR 0x%08x..0x%08x, testing 0x%08x..0x%08x (%d MB)\r\n",
               (unsigned int)DDR_BASE, (unsigned int)(DDR_END - 1u),
               (unsigned int)TEST_BASE, (unsigned int)(TEST_END - 1u),
               (int)((TEST_END - TEST_BASE) >> 20));

    for (uint32_t pass = 1u;; pass++) {
        uint32_t e_data, e_addr, e_aia, e_naia;

        xil_printf("pass %d\r\n", (int)pass);
        xil_printf("  data bus ...\r\n");
        e_data = test_data_bus();
        xil_printf("  address bus ...\r\n");
        e_addr = test_address_bus();
        xil_printf("  address-in-address ");
        e_aia = test_address_in_address(0u);
        xil_printf("  ~address-in-address ");
        e_naia = test_address_in_address(0xFFFFFFFFu);

        uint32_t total = e_data + e_addr + e_aia + e_naia;
        xil_printf("pass %d: %s (data %d, addr %d, aia %d, ~aia %d errors)\r\n",
                   (int)pass, total ? "FAIL" : "OK", (int)e_data, (int)e_addr,
                   (int)e_aia, (int)e_naia);
    }

    return 0;
}
