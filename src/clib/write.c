/* write.c -- the output hook cc65's stdio leaves to the platform.
 *
 * `common/fwrite.s` and `none/puts.s` import `_write` and nothing else, so
 * implementing it is all it takes for printf, puts and fputs to work: ASCII in
 * the program, screen codes at this edge.
 */

#include <stdio.h>
#include <gos.h>

int __fastcall__ write (int fd, const void *buf, unsigned count)
{
    const unsigned char *p = (const unsigned char *)buf;
    unsigned n = 0;
    (void)fd;
    while (count--) {
        unsigned char c = *p++;
        if (c == '\n') {
            kNewline ();
        } else {
            kPrintChar (gos_to_screen (c));
        }
        ++n;
    }
    return (int)n;
}
