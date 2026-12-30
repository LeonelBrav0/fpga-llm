/*
 * shell -- interactive UART shell for the PZ7020-StarLite.
 *
 * Runs bare-metal (standalone BSP) on CPU0 from DDR. Console on UART0
 * (MIO 10/11 -> CH340E USB-UART, 115200 8N1). Type `help` for commands.
 *
 * Adding a command: write a handler `static int cmd_x(int argc, char **argv,
 * const char *rest)` and add a line to `commands[]`.
 */
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "board.h"
#include "console.h"
#include "crc32_accel.h"
#include "memtest.h"
#include "xil_printf.h"
#include "xiltimer.h"

#define LINE_MAX    512
#define ARGS_MAX    8
#define PROMPT      "pz7020> "

typedef int (*cmd_fn)(int argc, char **argv, const char *rest);

struct command {
    const char *name;
    const char *args;
    const char *help;
    cmd_fn      fn;
};

static int cmd_help(int argc, char **argv, const char *rest);
static int cmd_info(int argc, char **argv, const char *rest);
static int cmd_memtest(int argc, char **argv, const char *rest);
static int cmd_crc(int argc, char **argv, const char *rest);
static int cmd_crcbench(int argc, char **argv, const char *rest);

static const struct command commands[] = {
    { "help",     "",           "list commands",                                cmd_help },
    { "info",     "",           "board, clocks, memory map, accelerator status", cmd_info },
    { "memtest",  "[passes]",   "DDR3 test, default 1 pass, 0 = until Ctrl-C",   cmd_memtest },
    { "crc",      "[text]",     "CRC-32 of text in PL hardware (no text: interactive)", cmd_crc },
    { "crcbench", "[KB]",       "CRC-32 throughput, HW vs SW, default 1024 KB",  cmd_crcbench },
};
#define N_COMMANDS  (sizeof(commands) / sizeof(commands[0]))

/* ------------------------------------------------------------------ */
/* helpers                                                             */
/* ------------------------------------------------------------------ */

static uint32_t ticks_to_us(XTime ticks)
{
    return (uint32_t)((ticks * 1000000ull) / COUNTS_PER_SECOND);
}

/* Parse a decimal or 0x-prefixed number. Returns 0 on success. */
static int parse_u32(const char *s, uint32_t *out)
{
    char *end;
    unsigned long v = strtoul(s, &end, 0);

    if (*s == '\0' || *end != '\0') {
        return -1;
    }
    *out = (uint32_t)v;
    return 0;
}

/* Print "<n>.<d>" for n/10 (one decimal). */
static void print_tenths(uint32_t tenths)
{
    xil_printf("%d.%d", (int)(tenths / 10u), (int)(tenths % 10u));
}

/* ------------------------------------------------------------------ */
/* commands                                                            */
/* ------------------------------------------------------------------ */

static int cmd_help(int argc, char **argv, const char *rest)
{
    (void)argc; (void)argv; (void)rest;

    xil_printf("commands:\r\n");
    for (size_t i = 0; i < N_COMMANDS; i++) {
        char left[24];
        size_t n = strlen(commands[i].name);
        memcpy(left, commands[i].name, n);
        if (commands[i].args[0] != '\0') {
            left[n++] = ' ';
            size_t a = strlen(commands[i].args);
            memcpy(left + n, commands[i].args, a);
            n += a;
        }
        while (n < sizeof(left) - 1u) {
            left[n++] = ' ';
        }
        left[n] = '\0';
        xil_printf("  %s%s\r\n", left, commands[i].help);
    }
    xil_printf("keys: Backspace, Ctrl-U clears the line, Ctrl-C cancels/stops\r\n");
    return 0;
}

static int cmd_info(int argc, char **argv, const char *rest)
{
    (void)argc; (void)argv; (void)rest;

    xil_printf("board   Puzhi PZ7020-StarLite (xc7z020clg400-2)\r\n");
    xil_printf("cpu     Cortex-A9 CPU0, %d MHz\r\n",
               (int)(XPAR_CPU_CORE_CLOCK_FREQ_HZ / 1000000u));
    xil_printf("ddr     0x%08x..0x%08x (%d MB usable), 1x MT41K256M16, 16-bit\r\n",
               (unsigned int)DDR_BASE, (unsigned int)(DDR_END - 1u),
               (int)((DDR_END - DDR_BASE) >> 20));
    xil_printf("scratch 0x%08x..0x%08x (memtest, crcbench)\r\n",
               (unsigned int)SCRATCH_BASE, (unsigned int)(SCRATCH_END - 1u));
    xil_printf("crc32   0x%08x: %s\r\n", (unsigned int)CRC32_BASE,
               crc32_hw_present() ? "present" : "NOT FOUND (bitstream loaded?)");
    xil_printf("built   %s %s\r\n", __DATE__, __TIME__);
    return 0;
}

static int cmd_memtest(int argc, char **argv, const char *rest)
{
    uint32_t passes = 1u;

    (void)rest;
    if (argc > 2 || (argc == 2 && parse_u32(argv[1], &passes) != 0)) {
        xil_printf("usage: memtest [passes]   (0 = until Ctrl-C)\r\n");
        return -1;
    }
    return memtest_run(passes) == 0u ? 0 : -1;
}

/* One CRC over a buffer, in HW and SW, with timings. */
static int crc_report(const uint8_t *buf, size_t len)
{
    XTime t0, t1, t2;

    XTime_GetTime(&t0);
    uint32_t hw = crc32_hw(buf, len);
    XTime_GetTime(&t1);
    uint32_t sw = crc32_sw_bitwise(buf, len);
    XTime_GetTime(&t2);

    xil_printf("  %d bytes  CRC-32 0x%08x  (hw %d us, sw 0x%08x %d us)  %s\r\n",
               (int)len, (unsigned int)hw, (int)ticks_to_us(t1 - t0),
               (unsigned int)sw, (int)ticks_to_us(t2 - t1),
               hw == sw ? "match" : "MISMATCH");
    return hw == sw ? 0 : -1;
}

static int cmd_crc(int argc, char **argv, const char *rest)
{
    static char line[LINE_MAX];

    (void)argv;
    if (!crc32_hw_present()) {
        xil_printf("crc: accelerator not found at 0x%08x\r\n", (unsigned int)CRC32_BASE);
        return -1;
    }

    if (argc > 1) {
        /* Everything after "crc ", spaces included. */
        return crc_report((const uint8_t *)rest, strlen(rest));
    }

    xil_printf("CRC-32 in PL hardware. Type a line and press Enter;\r\n"
               "empty line or Ctrl-C returns to the shell.\r\n");
    for (;;) {
        int n = console_readline("crc> ", line, sizeof(line));
        if (n <= 0) {
            return 0;
        }
        crc_report((const uint8_t *)line, (size_t)n);
    }
}

static int cmd_crcbench(int argc, char **argv, const char *rest)
{
    const uint32_t max_kb = (SCRATCH_END - SCRATCH_BASE) / 1024u;
    uint32_t kb = 1024u;
    uint8_t *buf = (uint8_t *)SCRATCH_BASE;

    (void)rest;
    if (argc > 2 || (argc == 2 && (parse_u32(argv[1], &kb) != 0 || kb == 0u || kb > max_kb))) {
        xil_printf("usage: crcbench [KB]   (1..%d)\r\n", (int)max_kb);
        return -1;
    }
    if (!crc32_hw_present()) {
        xil_printf("crcbench: accelerator not found at 0x%08x\r\n", (unsigned int)CRC32_BASE);
        return -1;
    }

    const uint32_t len = kb * 1024u;
    uint32_t x = 0x12345678u;                 /* xorshift32 test data */
    for (uint32_t i = 0; i < len; i++) {
        x ^= x << 13; x ^= x >> 17; x ^= x << 5;
        buf[i] = (uint8_t)x;
    }

    struct { const char *name; uint32_t (*fn)(const uint8_t *, size_t); } impl[] = {
        { "hw (PL, AXI-Lite writes)", crc32_hw },
        { "sw bitwise",               crc32_sw_bitwise },
        { "sw table",                 crc32_sw_table },
    };
    uint32_t ref = 0;
    int status = 0;

    xil_printf("crcbench: %d KB at 0x%08x\r\n", (int)kb, (unsigned int)SCRATCH_BASE);
    for (size_t k = 0; k < sizeof(impl) / sizeof(impl[0]); k++) {
        XTime t0, t1;
        XTime_GetTime(&t0);
        uint32_t crc = impl[k].fn(buf, len);
        XTime_GetTime(&t1);

        uint32_t us = ticks_to_us(t1 - t0);
        if (us == 0u) {
            us = 1u;
        }
        if (k == 0u) {
            ref = crc;
            if (crc32_hw_count() != len) {
                xil_printf("  hw COUNT register says %d bytes, expected %d\r\n",
                           (int)crc32_hw_count(), (int)len);
                status = -1;
            }
        }
        xil_printf("  %-26s 0x%08x  %d us  ", impl[k].name, (unsigned int)crc, (int)us);
        print_tenths((uint32_t)((uint64_t)len * 10u / us));   /* bytes/us = MB/s */
        xil_printf(" MB/s%s\r\n", crc == ref ? "" : "  MISMATCH");
        if (crc != ref) {
            status = -1;
        }
    }
    return status;
}

/* ------------------------------------------------------------------ */
/* shell loop                                                          */
/* ------------------------------------------------------------------ */

/* Text after the command word, spaces inside it kept (for `crc some text`). */
static const char *text_after_command(const char *line)
{
    const char *p = line;

    while (*p == ' ') {
        p++;
    }
    while (*p != '\0' && *p != ' ') {
        p++;
    }
    while (*p == ' ') {
        p++;
    }
    return p;
}

int main(void)
{
    static char line[LINE_MAX];
    static char raw[LINE_MAX];
    char *argv[ARGS_MAX];

    xil_printf("\r\n\r\nPZ7020-StarLite shell -- type 'help'\r\n");
    xil_printf("PL CRC-32 accelerator: %s\r\n",
               crc32_hw_present() ? "present" : "NOT FOUND (bitstream loaded?)");

    for (;;) {
        int n = console_readline(PROMPT, line, sizeof(line));
        if (n <= 0) {
            continue;
        }

        /* `raw` keeps the line verbatim; `line` is cut into argv. */
        memcpy(raw, line, (size_t)n + 1u);
        const char *rest = text_after_command(raw);

        int argc = 0;
        for (char *p = strtok(line, " "); p != NULL && argc < ARGS_MAX;
             p = strtok(NULL, " ")) {
            argv[argc++] = p;
        }
        if (argc == 0) {
            continue;
        }

        const struct command *cmd = NULL;
        for (size_t i = 0; i < N_COMMANDS; i++) {
            if (strcmp(argv[0], commands[i].name) == 0) {
                cmd = &commands[i];
                break;
            }
        }
        if (cmd == NULL) {
            xil_printf("unknown command '%s' -- type 'help'\r\n", argv[0]);
            continue;
        }
        cmd->fn(argc, argv, rest);
    }

    return 0;
}
