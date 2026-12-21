/* csprm.c -- sprmult.lib from C: 16 virtual sprites on 8 hardware slots. */

#include <stdio.h>
#include <gos.h>
#include <gordonos.h>

#define FRAME (*(volatile unsigned char *)0xCFFF)

static unsigned vx[16], vy[16];
static signed char dx[16], dy[16];

int main (void)
{
    unsigned char last;
    int i, k;

    if (kSpriteSheet (0, "ball.spr")) {
        printf ("csprm: no ball.spr\n");
        return 1;
    }
    if (kSpriteFrame (0, 0)) {
        printf ("csprm: frame failed\n");
        return 1;
    }
    for (k = 0; k < 16; ++k) {
        vx[k] = (unsigned)(24 + (k & 3) * 60 + (k >> 2) * 6);
        vy[k] = (unsigned)(60 + (k >> 2) * 30 + (k & 3) * 2);
        dx[k] = (k & 1) ? 1 : -1;
        dy[k] = (k & 2) ? 1 : -1;
        kSpriteVPos ((unsigned char)k, vx[k], (unsigned char)vy[k]);
        kSpriteVLook ((unsigned char)k, (unsigned char)(1 + (k & 7)), 0);
    }
    last = FRAME;
    for (i = 0; i < 360; ++i) {
        while (FRAME == last) {
            gos_sys (SYS_YIELD);
        }
        last = FRAME;
        for (k = 0; k < 16; ++k) {
            vx[k] += (unsigned)dx[k];
            if (vx[k] < 24) { vx[k] = 24; dx[k] = 1; }
            if (vx[k] > 280) { vx[k] = 280; dx[k] = -1; }
            vy[k] += (unsigned)dy[k];
            if (vy[k] < 60) { vy[k] = 60; dy[k] = 1; }
            if (vy[k] > 190) { vy[k] = 190; dy[k] = -1; }
            kSpriteVPos ((unsigned char)k, vx[k], (unsigned char)vy[k]);
        }
        kSpriteVUpdate (0);
    }
    kSpriteVOff ();
    printf ("csprm: 16 virtual sprites done - press a key\n");
    kWaitKey ();
    return 0;
}
