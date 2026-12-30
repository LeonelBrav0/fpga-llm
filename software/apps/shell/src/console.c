/*
 * console.c -- UART0 console helpers for the shell.
 *
 * stdin/stdout of the standalone BSP are UART0 (STDIN_BASEADDRESS, set from
 * the PS7 configuration: MIO 10/11 -> CH340E, 115200 8N1).
 */
#include "console.h"

#include "bspconfig.h"
#include "xil_printf.h"
#include "xuartps_hw.h"

#define KEY_BS      0x08
#define KEY_CTRL_U  0x15
#define KEY_ESC     0x1B
#define KEY_DEL     0x7F

static bool last_was_cr;

int console_poll(void)
{
    if (!XUartPs_IsReceiveData(STDIN_BASEADDRESS)) {
        return -1;
    }
    return (int)(XUartPs_ReadReg(STDIN_BASEADDRESS, XUARTPS_FIFO_OFFSET) & 0xFFu);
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

    xil_printf("%s", prompt);
    for (;;) {
        int c = console_getc();

        if (c == '\n' && last_was_cr) {      /* LF of a CRLF pair */
            last_was_cr = false;
            continue;
        }
        last_was_cr = (c == '\r');

        if (c == '\r' || c == '\n') {
            buf[len] = '\0';
            xil_printf("\r\n");
            return (int)len;
        } else if (c == KEY_CTRL_C) {
            buf[0] = '\0';
            xil_printf("^C\r\n");
            return -1;
        } else if (c == KEY_BS || c == KEY_DEL) {
            if (len > 0) {
                len--;
                xil_printf("\b \b");
            }
        } else if (c == KEY_CTRL_U) {
            while (len > 0) {
                len--;
                xil_printf("\b \b");
            }
        } else if (c == KEY_ESC) {
            skip_escape_sequence();
        } else if (c >= 0x20 && c < 0x7F) {
            if (len + 1 < size) {
                buf[len++] = (char)c;
                outbyte((char)c);
            } else {
                outbyte('\a');               /* line full */
            }
        }
    }
}
