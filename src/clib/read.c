/* read.c -- the input hook: a line at a time, echoed.
 *
 * This is a screen and not a pipe: the characters appear as they are typed and
 * DEL rubs out the last one. kWaitKey parks the task, so reading costs no task
 * switches -- but it wants the keyboard, and a .com that shares the shell's
 * surface must take kbFocus first (kSwitchView on a shared surface changes
 * nothing that is displayed).
 */

#include <stdio.h>
#include <gos.h>

#define SC_DEL    0x80
#define SC_RETURN 0x81

static unsigned char input_ready;

int __fastcall__ read (int fd, void *buf, unsigned count)
{
    unsigned char *p = (unsigned char *)buf;
    unsigned n = 0;
    (void)fd;

    if (!input_ready) {
        kSwitchView (gos_sys (SYS_GETTID));
        input_ready = 1;
    }
    while (n < count) {
        unsigned char sc = kWaitKey ();
        unsigned char c;

        if (sc == SC_RETURN) {
            kNewline ();
            break;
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
        kPrintChar (sc);
        p[n++] = c;
    }
    return (int)n;
}
