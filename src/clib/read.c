/* read.c -- the input hook: a line at a time, echoed.
 *
 * cc65's stdio calls `_read` for a BYTE at a time (`fgets` asks for 1), so the
 * line editor cannot live inside one call: the keystrokes are gathered into a
 * line here and handed out from a buffer across calls. That is also what makes
 * DEL work -- it rubs out the last character of the line being gathered.
 *
 * This is a screen and not a pipe: the characters appear as they are typed.
 * kWaitKey parks the task, so reading costs no task switches -- but it wants the
 * keyboard, and a .com that shares the shell's surface must take kbFocus first
 * (kSwitchView on a shared surface changes nothing that is displayed).
 */

#include <stdio.h>
#include <gos.h>

#define SC_DEL    0x80
#define SC_RETURN 0x81
#define LINE_MAX  64

static unsigned char line[LINE_MAX];
static unsigned char line_len, line_pos;
static unsigned char input_ready;

/* gather one line into line[], with echo; returns its length (with the '\n') */
static unsigned char read_line (void)
{
    unsigned char n = 0;

    for (;;) {
        unsigned char sc = kWaitKey ();
        unsigned char c;

        if (sc == SC_RETURN) {
            if (n < LINE_MAX) {
                line[n++] = '\n';       /* fgets and its friends expect it */
            }
            kNewline ();
            return n;
        }
        if (sc == SC_DEL) {
            if (n != 0) {
                unsigned cur = kGetCursor ();
                unsigned char col = (unsigned char)cur;
                --n;
                if (col != 0) {
                    kSetCursor (col - 1, (unsigned char)(cur >> 8));
                    kPrintChar (0x20);
                    kSetCursor (col - 1, (unsigned char)(cur >> 8));
                }
            }
            continue;
        }
        c = gos_to_ascii (sc);
        if (c == 0) {
            continue;                   /* a key with no ASCII meaning */
        }
        if (n == LINE_MAX) {
            continue;                   /* the line is full: ignore the rest */
        }
        kPrintChar (sc);
        line[n++] = c;
    }
}

int __fastcall__ read (int fd, void *buf, unsigned count)
{
    unsigned char *p = (unsigned char *)buf;
    unsigned n = 0;
    (void)fd;

    if (!input_ready) {
        kSwitchView (gos_sys (SYS_GETTID));     /* kbFocus: kWaitKey needs it */
        kEnableCursor ();                       /* and a cursor while it waits */
        input_ready = 1;
    }
    while (n < count) {
        if (line_pos >= line_len) {
            line_len = read_line ();
            line_pos = 0;
            if (line_len == 0) {
                break;
            }
        }
        p[n++] = line[line_pos++];
    }
    return (int)n;
}
