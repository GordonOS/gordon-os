/* cgfx.c -- gfx.lib from C: draw on a bitmap surface of its own. */

#include <stdio.h>
#include <gos.h>

int main (void)
{
    unsigned char slot = gos_sys (SYS_GETTID);
    int px;

    kClearBitmap (0);
    kSetGfxMode (0);
    kSetGfxColor (0, 0);
    kSetGfxColor (1, 0);
    kFillMatrix (0x1E);
    kFillColorRam (3);
    kGfxString (16, 8, "C GFX DEMO", 7);
    kBox (20, 40, 100, 50, 2);
    kFillBox (30, 60, 30, 20, 5);
    kLine (140, 40, 280, 170, 3);
    kCircle (240, 100, 40, 6);
    kEllipse (100, 150, 50, 25, 7);
    kPlot (300, 20, 1);
    kFloodFill (35, 65, 4);
    px = kGetPixel (100, 150);
    if (px < 0) {
        kGfxString (16, 190, "NO SURFACE", 2);
    } else if (px != 0) {
        kGfxString (16, 190, "PIXEL SET", 2);
    } else {
        kGfxString (16, 190, "PIXEL CLEAR", 2);
    }
    kSwitchView (slot);
    kWaitKey ();
    return 0;
}
