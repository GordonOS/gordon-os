/* cmouse.c -- mouse.lib from C: enable, read twice, disable. */

#include <stdio.h>
#include <gordonos.h>

int main (void)
{
    gos_mouse m;
    int b;

    printf ("cmouse: mouse.lib from C\n");
    b = kMouseCall (MOUSE_READ, &m);
    printf ("read before enable = %d (expect -1)\n", b);
    if (kMouseCall (MOUSE_ENABLE, 0) < 0) {
        printf ("enable failed\n");
        return 1;
    }
    b = kMouseCall (MOUSE_READ, &m);
    printf ("read1 buttons=%d raw=%u,%u d=%d,%d\n", b,
            (unsigned)m.raw_x, (unsigned)m.raw_y, (int)m.dx, (int)m.dy);
    b = kMouseCall (MOUSE_READ, &m);
    printf ("read2 buttons=%d d=%d,%d\n", b, (int)m.dx, (int)m.dy);
    kMouseCall (MOUSE_DISABLE, 0);
    printf ("cmouse: done\n");
    return 0;
}
