/*
 * shell -- interactive UART shell for the Tang Nano 20K (NEORV32 RISC-V).
 *
 * Runs bare-metal on the NEORV32 straight out of IMEM (the image is baked
 * into the bitstream). Console on UART0 -> BL616 USB-UART on the board's
 * USB-C connector, 115200 8N1. Type `help` for commands.
 *
 * Same commands as the Zynq shell in software/apps/shell, on this board's
 * resources: memtest runs over the XBUS scratch RAM, crc/crcbench use the
 * same CRC-32 RTL (hdl/axil_crc32.sv) behind an XBUS-to-AXI4-Lite bridge.
 *
 * Adding a command: write a handler `static int cmd_x(int argc, char **argv,
 * const char *rest)` and add a line to `commands[]`.
 */
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <neorv32.h>

#include "board.h"
#include "console.h"
#include "crc32_accel.h"
#include "memtest.h"
#include "timer.h"

#define LINE_MAX    256
#define ARGS_MAX    8
#define PROMPT      "tn20k> "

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
static int cmd_led(int argc, char **argv, const char *rest);
static int cmd_keys(int argc, char **argv, const char *rest);

static const struct command commands[] = {
    { "help",     "",           "list commands",                                  cmd_help },
    { "info",     "",           "board, clock, memory map, accelerator status",   cmd_info },
    { "memtest",  "[passes]",   "scratch RAM test, default 1 pass, 0 = until Ctrl-C", cmd_memtest },
    { "crc",      "[text]",     "CRC-32 of text in FPGA hardware (no text: interactive)", cmd_crc },
    { "crcbench", "[KB]",       "CRC-32 throughput, HW vs SW, default 16 KB",     cmd_crcbench },
    { "led",      "[mask]",     "set LED1..LED5 (bit 0 = LED1); no mask: show",   cmd_led },
    { "keys",     "",           "show the two user buttons (raw GPIO inputs)",    cmd_keys },
};
#define N_COMMANDS  (sizeof(commands) / sizeof(commands[0]))

/* ------------------------------------------------------------------ */
/* helpers                                                             */
/* ------------------------------------------------------------------ */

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
    console_printf("%u.%u", (unsigned int)(tenths / 10u), (unsigned int)(tenths % 10u));
}

/* ------------------------------------------------------------------ */
/* commands                                                            */
/* ------------------------------------------------------------------ */

static int cmd_help(int argc, char **argv, const char *rest)
{
    (void)argc; (void)argv; (void)rest;

    console_puts("commands:\r\n");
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
        left[n] = '\0';
        console_printf("  %-23s%s\r\n", left, commands[i].help);
    }
    console_puts("keys: Backspace, Ctrl-U clears the line, Ctrl-C cancels/stops\r\n");
    return 0;
}

static int cmd_info(int argc, char **argv, const char *rest)
{
    (void)argc; (void)argv; (void)rest;

    console_printf("board   %s\r\n", BOARD_NAME);
    console_printf("cpu     NEORV32 %s, %u Hz\r\n",
#ifdef __riscv_c
                   "rv32imc",
#else
                   "rv32im",
#endif
                   (unsigned int)neorv32_sysinfo_clockspeed());
    console_printf("imem    0x%08x, %u KB (application ROM)\r\n",
                   (unsigned int)0x00000000u, (unsigned int)(neorv32_sysinfo_imemsize() >> 10));
    console_printf("dmem    0x%08x, %u KB (data, stack)\r\n",
                   (unsigned int)0x80000000u, (unsigned int)(neorv32_sysinfo_dmemsize() >> 10));
    console_printf("scratch 0x%08x..0x%08x, %u KB XBUS RAM (memtest, crcbench)\r\n",
                   (unsigned int)SCRATCH_BASE, (unsigned int)(SCRATCH_END - 1u),
                   (unsigned int)(SCRATCH_SIZE >> 10));
    console_printf("crc32   0x%08x: %s\r\n", (unsigned int)CRC32_BASE,
                   crc32_hw_present() ? "present" : "NOT FOUND");
    console_printf("built   %s %s\r\n", __DATE__, __TIME__);
    return 0;
}

static int cmd_memtest(int argc, char **argv, const char *rest)
{
    uint32_t passes = 1u;

    (void)rest;
    if (argc > 2 || (argc == 2 && parse_u32(argv[1], &passes) != 0)) {
        console_puts("usage: memtest [passes]   (0 = until Ctrl-C)\r\n");
        return -1;
    }
    return memtest_run(passes) == 0u ? 0 : -1;
}

/* One CRC over a buffer, in HW and SW, with timings. */
static int crc_report(const uint8_t *buf, size_t len)
{
    uint64_t t0 = timer_now();
    uint32_t hw = crc32_hw(buf, len);
    uint64_t t1 = timer_now();
    uint32_t sw = crc32_sw_bitwise(buf, len);
    uint64_t t2 = timer_now();

    console_printf("  %u bytes  CRC-32 0x%08x  (hw %u us, sw 0x%08x %u us)  %s\r\n",
                   (unsigned int)len, (unsigned int)hw,
                   (unsigned int)timer_cycles_to_us(t1 - t0),
                   (unsigned int)sw, (unsigned int)timer_cycles_to_us(t2 - t1),
                   hw == sw ? "match" : "MISMATCH");
    return hw == sw ? 0 : -1;
}

static int cmd_crc(int argc, char **argv, const char *rest)
{
    static char line[LINE_MAX];

    (void)argv;
    if (!crc32_hw_present()) {
        console_printf("crc: accelerator not found at 0x%08x\r\n", (unsigned int)CRC32_BASE);
        return -1;
    }

    if (argc > 1) {
        /* Everything after "crc ", spaces included. */
        return crc_report((const uint8_t *)rest, strlen(rest));
    }

    console_puts("CRC-32 in FPGA hardware. Type a line and press Enter;\r\n"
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
    const uint32_t max_kb = SCRATCH_SIZE / 1024u;
    uint32_t kb = max_kb;
    uint8_t *buf = (uint8_t *)SCRATCH_BASE;

    (void)rest;
    if (argc > 2 || (argc == 2 && (parse_u32(argv[1], &kb) != 0 || kb == 0u || kb > max_kb))) {
        console_printf("usage: crcbench [KB]   (1..%u)\r\n", (unsigned int)max_kb);
        return -1;
    }
    if (!crc32_hw_present()) {
        console_printf("crcbench: accelerator not found at 0x%08x\r\n", (unsigned int)CRC32_BASE);
        return -1;
    }

    const uint32_t len = kb * 1024u;
    uint32_t x = 0x12345678u;                 /* xorshift32 test data */
    for (uint32_t i = 0; i < len; i++) {
        x ^= x << 13; x ^= x >> 17; x ^= x << 5;
        buf[i] = (uint8_t)x;
    }

    struct { const char *name; uint32_t (*fn)(const uint8_t *, size_t); } impl[] = {
        { "hw (FPGA, XBUS writes)", crc32_hw },
        { "sw bitwise",             crc32_sw_bitwise },
        { "sw table",               crc32_sw_table },
    };
    uint32_t ref = 0;
    int status = 0;

    console_printf("crcbench: %u KB at 0x%08x\r\n", (unsigned int)kb, (unsigned int)SCRATCH_BASE);
    for (size_t k = 0; k < sizeof(impl) / sizeof(impl[0]); k++) {
        uint64_t t0 = timer_now();
        uint32_t crc = impl[k].fn(buf, len);
        uint64_t t1 = timer_now();

        uint32_t us = timer_cycles_to_us(t1 - t0);
        if (us == 0u) {
            us = 1u;
        }
        if (k == 0u) {
            ref = crc;
            if (crc32_hw_count() != len) {
                console_printf("  hw COUNT register says %u bytes, expected %u\r\n",
                               (unsigned int)crc32_hw_count(), (unsigned int)len);
                status = -1;
            }
        }
        console_printf("  %-24s 0x%08x  %u us  ", impl[k].name, (unsigned int)crc, (unsigned int)us);
        print_tenths((uint32_t)((uint64_t)len * 10u / us));   /* bytes/us = MB/s */
        console_printf(" MB/s%s\r\n", crc == ref ? "" : "  MISMATCH");
        if (crc != ref) {
            status = -1;
        }
    }
    return status;
}

static int cmd_led(int argc, char **argv, const char *rest)
{
    uint32_t mask;

    (void)rest;
    if (argc == 1) {
        console_printf("LED1..LED5 = 0x%02x\r\n",
                       (unsigned int)(NEORV32_GPIO->PORT_OUT & GPIO_LED_MASK));
        return 0;
    }
    if (argc != 2 || parse_u32(argv[1], &mask) != 0 || mask > GPIO_LED_MASK) {
        console_printf("usage: led [mask]   (0..0x%02x, bit 0 = LED1)\r\n",
                       (unsigned int)GPIO_LED_MASK);
        return -1;
    }
    neorv32_gpio_port_set(mask);
    return 0;
}

static int cmd_keys(int argc, char **argv, const char *rest)
{
    (void)argc; (void)argv; (void)rest;

    uint32_t in = neorv32_gpio_port_get() & GPIO_KEY_MASK;
    console_printf("key0 (pin 88) = %u, key1 (pin 87) = %u\r\n",
                   (unsigned int)(in & 1u), (unsigned int)((in >> 1) & 1u));
    return 0;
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

    /* Trap handlers: a bus error (e.g. an unmapped XBUS address) prints a
     * message and the program continues after the faulting instruction. */
    neorv32_rte_setup();
    console_init();
    neorv32_gpio_port_set(0u);

    console_puts("\r\n\r\nTang Nano 20K NEORV32 shell -- type 'help'\r\n");
    console_printf("FPGA CRC-32 accelerator: %s\r\n",
                   crc32_hw_present() ? "present" : "NOT FOUND");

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
            console_printf("unknown command '%s' -- type 'help'\r\n", argv[0]);
            continue;
        }
        cmd->fn(argc, argv, rest);
    }

    return 0;
}
