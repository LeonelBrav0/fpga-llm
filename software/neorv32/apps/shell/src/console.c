/*
 * console.c -- UART0 console helpers for the shell.
 *
 * UART0 of the NEORV32 goes to the BL616 debugger's USB-UART (pins 69/70),
 * i.e. the same USB-C connector that programs the FPGA.
 */
#include "console.h"

#include <stdarg.h>
#include <stdint.h>

#include <neorv32.h>

#include "board.h"

#define KEY_BS      0x08
#define KEY_CTRL_U  0x15
#define KEY_ESC     0x1B
#define KEY_DEL     0x7F

static bool last_was_cr;

void console_init(void)
{
    neorv32_uart_setup(NEORV32_UART0, CONSOLE_BAUD, 0, 0);
}

void console_putc(char c)
{
    neorv32_uart_putc(NEORV32_UART0, c);
}

void console_puts(const char *s)
{
    while (*s != '\0') {
        console_putc(*s++);
    }
}

/* ------------------------------------------------------------------ */
/* printf                                                              */
/* ------------------------------------------------------------------ */

static void put_field(const char *s, int len, int width, bool left, char pad)
{
    int fill = width > len ? width - len : 0;

    if (!left) {
        while (fill-- > 0) {
            console_putc(pad);
        }
    }
    for (int i = 0; i < len; i++) {
        console_putc(s[i]);
    }
    if (left) {
        while (fill-- > 0) {
            console_putc(' ');
        }
    }
}

void console_printf(const char *fmt, ...)
{
    va_list ap;
    char num[12];

    va_start(ap, fmt);
    for (const char *p = fmt; *p != '\0'; p++) {
        if (*p != '%') {
            console_putc(*p);
            continue;
        }
        p++;

        bool left = false;
        char pad = ' ';
        int width = 0;

        for (;; p++) {
            if (*p == '-') {
                left = true;
            } else if (*p == '0') {
                pad = '0';
            } else {
                break;
            }
        }
        while (*p >= '0' && *p <= '9') {
            width = width * 10 + (*p++ - '0');
        }
        while (*p == 'l') {
            p++;
        }

        switch (*p) {
        case 'd':
        case 'i':
        case 'u':
        case 'x':
        case 'X': {
            uint32_t v = va_arg(ap, uint32_t);
            bool neg = false;
            unsigned base = (*p == 'x' || *p == 'X') ? 16u : 10u;
            const char *digits = (*p == 'X') ? "0123456789ABCDEF" : "0123456789abcdef";
            int n = (int)sizeof(num);

            if ((*p == 'd' || *p == 'i') && (int32_t)v < 0) {
                neg = true;
                v = (uint32_t)(-(int32_t)v);
            }
            do {
                num[--n] = digits[v % base];
                v /= base;
            } while (v != 0u);
            if (neg) {
                if (pad == '0') {            /* sign before the zeros */
                    console_putc('-');
                    width = width > 0 ? width - 1 : 0;
                } else {
                    num[--n] = '-';
                }
            }
            put_field(&num[n], (int)sizeof(num) - n, width, left, left ? ' ' : pad);
            break;
        }
        case 's': {
            const char *s = va_arg(ap, const char *);
            int len = 0;
            if (s == NULL) {
                s = "(null)";
            }
            while (s[len] != '\0') {
                len++;
            }
            put_field(s, len, width, left, ' ');
            break;
        }
        case 'c': {
            char c = (char)va_arg(ap, int);
            put_field(&c, 1, width, left, ' ');
            break;
        }
        case '%':
            console_putc('%');
            break;
        case '\0':
            p--;                             /* lone '%' at the end */
            break;
        default:                             /* unknown: print verbatim */
            console_putc('%');
            console_putc(*p);
            break;
        }
    }
    va_end(ap);
}

/* ------------------------------------------------------------------ */
/* input                                                               */
/* ------------------------------------------------------------------ */

int console_poll(void)
{
    if (!neorv32_uart_rx_avail(NEORV32_UART0)) {
        return -1;
    }
    return (int)(uint8_t)neorv32_uart_rx_get(NEORV32_UART0);
}

int console_getc(void)
{
    int c;

    while ((c = console_poll()) < 0) {
        ;
    }
    return c;
}

bool console_abort_requested(void)
{
    bool abort = false;
    int c;

    while ((c = console_poll()) >= 0) {
        if (c == KEY_CTRL_C) {
            abort = true;
        }
    }
    return abort;
}

/* Swallow the rest of an ESC sequence such as "\x1b[A" (arrow keys). */
static void skip_escape_sequence(void)
{
    int c = console_getc();

    if (c != '[' && c != 'O') {
        return;
    }
    do {
        c = console_getc();
    } while (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '~'));
}

int console_readline(const char *prompt, char *buf, size_t size)
{
    size_t len = 0;

    console_puts(prompt);
    for (;;) {
        int c = console_getc();

        if (c == '\n' && last_was_cr) {      /* LF of a CRLF pair */
            last_was_cr = false;
            continue;
        }
        last_was_cr = (c == '\r');

        if (c == '\r' || c == '\n') {
            buf[len] = '\0';
            console_puts("\r\n");
            return (int)len;
        } else if (c == KEY_CTRL_C) {
            buf[0] = '\0';
            console_puts("^C\r\n");
            return -1;
        } else if (c == KEY_BS || c == KEY_DEL) {
            if (len > 0) {
                len--;
                console_puts("\b \b");
            }
        } else if (c == KEY_CTRL_U) {
            while (len > 0) {
                len--;
                console_puts("\b \b");
            }
        } else if (c == KEY_ESC) {
            skip_escape_sequence();
        } else if (c >= 0x20 && c < 0x7F) {
            if (len + 1 < size) {
                buf[len++] = (char)c;
                console_putc((char)c);
            } else {
                console_putc('\a');          /* line full */
            }
        }
    }
}
