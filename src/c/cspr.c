/* cspr.c -- sprite.lib from C: two bouncing sprites. */

#include <stdio.h>
#include <gos.h>
#include <gordonos.h>

#define FRAME (*(volatile unsigned char *)0xCFFF)

int main (void)
{
    unsigned char last;
    int i, x0 = 40, y0 = 60, x1 = 240, y1 = 140;
    int dx0 = 1, dy0 = 1, dx1 = -1, dy1 = 1;

    if (kSpriteSheet (0, "ball.spr") || kSpriteSheet (1, "ball.spr")) {
        printf ("cspr: no ball.spr\n");
        return 1;
    }
    if (kSpriteFrame (0, 0) || kSpriteFrame (1, 0)) {
        printf ("cspr: frame failed\n");
        return 1;
    }
    kSpriteReg (SPR_SHD_COLOUR + 0, 2);
    kSpriteReg (SPR_SHD_COLOUR + 1, 7);
    kSpriteReg (SPR_SHD_ENABLE, 0x03);
    kSpritePos (0, (unsigned)x0, (unsigned char)y0);
    kSpritePos (1, (unsigned)x1, (unsigned char)y1);

    last = FRAME;
    for (i = 0; i < 300; ++i) {
        while (FRAME == last) {
            gos_sys (SYS_YIELD);
        }
        last = FRAME;
        x0 += dx0;
        if (x0 < 24) { x0 = 24; dx0 = 1; }
        if (x0 > 280) { x0 = 280; dx0 = -1; }
        y0 += dy0;
        if (y0 < 60) { y0 = 60; dy0 = 1; }
        if (y0 > 190) { y0 = 190; dy0 = -1; }
        x1 += dx1;
        if (x1 < 24) { x1 = 24; dx1 = 1; }
        if (x1 > 280) { x1 = 280; dx1 = -1; }
        y1 += dy1;
        if (y1 < 60) { y1 = 60; dy1 = 1; }
        if (y1 > 190) { y1 = 190; dy1 = -1; }
        kSpritePos (0, (unsigned)x0, (unsigned char)y0);
        kSpritePos (1, (unsigned)x1, (unsigned char)y1);
        if ((i & 31) == 0) {
            unsigned int masks = 0;
            kSpriteCollide (&masks);
        }
    }
    kSpriteReg (SPR_SHD_ENABLE, 0x00);
    printf ("cspr: sprites done - press a key\n");
    kWaitKey ();
    return 0;
}
