/* cjoy.c -- joy.lib from C: read both ports. */

#include <stdio.h>
#include <gos.h>
#include <gordonos.h>

int main (void)
{
    int b;

    printf ("cjoy: joy.lib from C\n");
    kSwitchView (gos_sys (SYS_GETTID));
    b = kJoyCall (JOY_READ, 2);
    printf ("port 2 = %d bits=%02x\n", b, b < 0 ? 0 : (unsigned)b & JOY_ALL);
    b = kJoyCall (JOY_READ, 1);
    printf ("port 1 = %d bits=%02x\n", b, b < 0 ? 0 : (unsigned)b & JOY_ALL);
    printf ("cjoy: done\n");
    return 0;
}
