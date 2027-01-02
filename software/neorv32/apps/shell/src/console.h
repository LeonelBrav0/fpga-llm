/*
 * console.h -- UART0 console helpers for the shell (polled, no interrupts).
 */
#ifndef CONSOLE_H
#define CONSOLE_H

#include <stdbool.h>
#include <stddef.h>

#define KEY_CTRL_C  0x03

/* Set up UART0 (CONSOLE_BAUD, 8N1). */
void console_init(void);

void console_putc(char c);
void console_puts(const char *s);

/*
 * Small printf: %d %i %u %x %X %s %c %%, with optional '-' (left align),
 * '0' (zero pad) and field width, e.g. "%08x", "%-26s". 'l' is accepted and
 * ignored (int and long are both 32 bits here).
 */
void console_printf(const char *fmt, ...) __attribute__((format(printf, 1, 2)));

/* Next received character, or -1 if none is waiting (does not block). */
int console_poll(void);

/* Next received character (blocks). */
int console_getc(void);

/*
 * True if Ctrl-C arrived since the last call. Drains everything received so
 * far; meant to be called from long-running commands.
 */
bool console_abort_requested(void);

/*
 * Read one line with echo and basic editing (Backspace/Delete, Ctrl-U clears
 * the line, arrow-key escape sequences are ignored). Accepts CR, LF or CRLF.
 * Returns the line length, or -1 if Ctrl-C cancelled the line.
 */
int console_readline(const char *prompt, char *buf, size_t size);

#endif /* CONSOLE_H */
