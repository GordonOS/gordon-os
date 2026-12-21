/* covl.c -- overlay.lib from C.
 *
 * The two overlays are ordinary C sources compiled by tools/cc-build.py into
 * covl.ovl and covl.ov1. The generated glue owns the window and control block;
 * gos_ov_enter loads an overlay and marks it on the stack, and the window's
 * first byte is the overlay's entry function.
 */

#include <stdio.h>
#include <gos.h>

unsigned char covl_bias = 40;

unsigned char covl_bump (unsigned char v)
{
    return v;
}

unsigned char covl_nested (void)
{
    return gos_ov_change (1);
}

int main (void)
{
    unsigned char (*fn) (void) = (unsigned char (*)(void))gos_ov_window;
    unsigned char r;

    printf ("covl: C overlays from overlay.lib\n");
    if (gos_ov_init ()) {
        printf ("covl: init failed\n");
        return 1;
    }
    printf ("covl: init ok\n");
    r = gos_ov_enter (0);
    if (r) {
        printf ("covl: enter(0) failed err=%u\n", (unsigned)r);
        return 1;
    }
    printf ("covl: busy returns %u (want %u)\n",
            (unsigned)covl_nested (), (unsigned)OV_ERR_BUSY);
    printf ("covl: overlay 0 = %u (want 42)\n", (unsigned)fn ());
    gos_ov_leave ();
    r = gos_ov_enter (1);
    if (r) {
        printf ("covl: enter(1) failed err=%u\n", (unsigned)r);
        return 1;
    }
    printf ("covl: overlay 1 = %u (want 77)\n", (unsigned)fn ());
    gos_ov_leave ();
    r = gos_ov_enter (0);
    if (r) {
        printf ("covl: enter(0) failed err=%u\n", (unsigned)r);
        return 1;
    }
    printf ("covl: overlay 0 again = %u (want 42)\n", (unsigned)fn ());
    gos_ov_leave ();
    r = gos_ov_enter (2);
    if (r) {
        printf ("covl: enter(2) refused err=%u (want %u)\n",
                (unsigned)r, (unsigned)OV_ERR_RANGE);
    } else {
        printf ("covl: enter(2) unexpectedly succeeded\n");
    }
    printf ("covl: done\n");
    return 0;
}
