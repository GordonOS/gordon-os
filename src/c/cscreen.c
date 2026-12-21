/* cscreen.c -- screen.lib and the surface helpers from C. */

#include <stdio.h>
#include <gos.h>

int main (void)
{
    unsigned char slot = gos_sys (SYS_GETTID);
    unsigned int r = kGetScrollRegion ();

    printf ("cscreen: slot=%u displayed=%u scroll=%u..%u\n",
            (unsigned)slot, (unsigned)kSurfDisplayed (slot),
            (unsigned)(r & 0xFF), (unsigned)(r >> 8));
    kSetCursorColor (3);
    if (kSetScrollRegion (2, 8) == 0) {
        printf ("cscreen: sets a scroll region (rows 2..8)\n");
        kSetScrollRegion (0, 24);
        printf ("cscreen: region restored\n");
    } else {
        printf ("cscreen: setScrollRegion rejected\n");
    }
    kViewScreen (slot);
    printf ("cscreen: done\n");
    return 0;
}
