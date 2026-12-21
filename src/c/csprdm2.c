/* csprdm2.c -- the C clone of sprdemo: eight coloured balls bouncing off the
 * walls and each other, one update per displayed frame.  q exits.
 *
 * The optimised version of csprdm1.c: the per-frame update is in main (no
 * register-bank push/pop each frame), hot locals are register variables, the
 * collision prefilter is kept compact, and the fixed-point carries are byte
 * arithmetic.  csprdm1.c is the straight layout kept for comparison.
 *
 * The physics is the same fixed-point model as sprdemo.inc: x is
 * (fraction, integer low, integer high), y is (fraction, integer), and the
 * velocities are signed two's-complement byte chains.  The ball-ball contact
 * table is the same ellipse table, and a collision reflects the deeper axis
 * for both balls only when the pair is closing on that axis.
 */

#include <gos.h>

#define BALLS      8
#define BXMIN      24
#define BXMAX      320
#define BYMIN      50
#define BYMAX      229
#define HITN       24
#define SPAWNJIT   7

static unsigned char xf[BALLS], xl[BALLS], xh[BALLS];
static unsigned char yi[BALLS], yf[BALLS];
static unsigned char vxf[BALLS], vxl[BALLS], vxh[BALLS];
static unsigned char vyf[BALLS], vyi[BALLS];

static const unsigned char hitT[HITN] = {
    21, 21, 21, 21, 21, 21, 21, 21, 20, 20, 20, 19,
    19, 18, 18, 17, 16, 15, 14, 13, 12, 11,  9,  6
};

static const unsigned char pal[BALLS] = { 7, 3, 10, 13, 1, 5, 8, 15 };

static void neg_vx (unsigned char i)
{
    /* ^ 0xFF, not ~: cc65 V2.19 leaves the promoted high byte set on ~. */
    unsigned int t = (vxf[i] ^ 0xFF) + 1;

    vxf[i] = (unsigned char)t;
    t = (vxl[i] ^ 0xFF) + (t >> 8);
    vxl[i] = (unsigned char)t;
    vxh[i] = (unsigned char)((vxh[i] ^ 0xFF) + (t >> 8));
}

static void neg_vy (unsigned char i)
{
    unsigned int t = (vyf[i] ^ 0xFF) + 1;

    vyf[i] = (unsigned char)t;
    vyi[i] = (unsigned char)((vyi[i] ^ 0xFF) + (t >> 8));
}

static void put (unsigned char i)
{
    (void)kSpritePos (i, ((unsigned)xh[i] << 8) | xl[i], yi[i]);
}


static void seed (void)
{
    volatile unsigned char *sid = (volatile unsigned char *)0xD400;
    unsigned char s0 = sid[0x0E];
    unsigned char s1 = sid[0x0F];
    unsigned char s2 = sid[0x12];
    unsigned char y, a, b;

    sid[0x0E] = 0xff;
    sid[0x0F] = 0xff;
    sid[0x12] = 0x81;
    y = *(volatile unsigned char *)0xD012;
    while (--y != 0) {
    }
    a = sid[0x1B];
    y = *(volatile unsigned char *)0xD012;
    while (--y != 0) {
    }
    b = sid[0x1B];
    sid[0x12] = 0;
    sid[0x12] = s2;
    sid[0x0F] = s1;
    sid[0x0E] = s0;
    b ^= a;
    while (b != 0) {
        (void)kRandom ();
        --b;
    }
}

static void launch (void)
{
    unsigned char i;

    for (i = 0; i < BALLS; ++i) {
        (void)kSpriteSheet (i, "ball.spr");
    }
    for (i = 0; i < BALLS; ++i) {
        (void)kSpriteFrame (i, 0);
    }
    for (i = 0; i < BALLS; ++i) {
        xl[i] = (unsigned char)(BXMIN + (i << 5));
        xl[i] = (unsigned char)(xl[i] + (kRandom () & SPAWNJIT));
        xf[i] = 0;
        xh[i] = 0;
        yi[i] = (unsigned char)((kRandom () & 0x7f) + BYMIN);
        yf[i] = 0;
        vxf[i] = (unsigned char)((kRandom () & 0x7f) + 0x50);
        vxl[i] = (unsigned char)(kRandom () & 1);
        vxh[i] = 0;
        if (kRandom () & 0x80) {
            neg_vx (i);
        }
        vyf[i] = (unsigned char)((kRandom () & 0x7f) + 0x50);
        vyi[i] = (unsigned char)(kRandom () & 1);
        if (kRandom () & 0x80) {
            neg_vy (i);
        }
        (void)kSpriteReg ((unsigned char)(SPR_SHD_COLOUR + i), pal[i]);
    }
    for (i = 0; i < BALLS; ++i) {
        put (i);
    }
    (void)kSpriteReg (SPR_SHD_PRIORITY, 0);
    (void)kSpriteReg (SPR_SHD_ENABLE, 0xff);
}

int main (void)
{
    register unsigned char last = 0;
    register unsigned char quit = gos_to_screen ('q');
    register unsigned char i, j;
    register unsigned char dx, dy, lim, t;
    register unsigned char oxl, oxh, oyi;

    seed ();
    launch ();
    for (;;) {
        if (kReadKey () == quit) {
            return 0;
        }
        if (*GOS_FRAME_COUNT != last) {
            last = *GOS_FRAME_COUNT;
            /* The per-frame update is in main rather than in a separate
             * function so the cc65 register bank is not pushed and popped
             * on every frame.
             */
            for (i = 0; i < BALLS; ++i) {
                t = xf[i];
                dx = t + vxf[i];
                if (dx < t) {
                    dy = 1;
                } else {
                    dy = 0;
                }
                xf[i] = dx;

                t = xl[i];
                dx = t + vxl[i];
                if (dx < t) {
                    lim = 1;
                } else {
                    lim = 0;
                }
                dx += dy;
                if (dx < dy) {
                    lim = 1;
                }
                oxl = dx;
                oxh = xh[i] + vxh[i] + lim;

                t = yf[i];
                dx = t + vyf[i];
                if (dx < t) {
                    dy = 1;
                } else {
                    dy = 0;
                }
                yf[i] = dx;
                oyi = yi[i] + vyi[i] + dy;

                if (oxh == 0) {
                    if (oxl < BXMIN) {
                        oxl = BXMIN;
                        xf[i] = 0;
                        neg_vx (i);
                    }
                } else if (oxh == 0xff) {
                    oxl = BXMIN;
                    xf[i] = 0;
                    oxh = 0;
                    neg_vx (i);
                } else if (oxh != 1 || oxl >= BXMAX - 0x100 + 1) {
                    oxl = BXMAX - 0x100;
                    xf[i] = 0;
                    oxh = 1;
                    neg_vx (i);
                }

                if (oyi < BYMIN) {
                    oyi = BYMIN;
                    yf[i] = 0;
                    neg_vy (i);
                } else if (oyi > BYMAX) {
                    oyi = BYMAX;
                    yf[i] = 0;
                    neg_vy (i);
                }

                xl[i] = oxl;
                xh[i] = oxh;
                yi[i] = oyi;
                (void)kSpritePos (i, ((unsigned)oxh << 8) | oxl, oyi);
            }
            for (i = 0; i < BALLS - 1; ++i) {
                oxl = xl[i];
                oxh = xh[i];
                oyi = yi[i];
                for (j = i + 1; j < BALLS; ++j) {
                    t = xl[j];
                    if (oxh == xh[j]) {
                        if (oxl >= t) {
                            dx = oxl - t;
                        } else {
                            dx = t - oxl;
                        }
                        if (dx >= HITN) {
                            continue;
                        }
                    } else if (oxh > xh[j]) {
                        if (oxl >= t) {
                            continue;
                        }
                        dx = oxl - t;
                        if (dx >= HITN) {
                            continue;
                        }
                    } else {
                        if (oxl < t) {
                            continue;
                        }
                        dx = oxl - t;
                        if (dx < 256 - HITN + 1) {
                            continue;
                        }
                        dx = (unsigned char)(0 - dx);
                    }
                    lim = hitT[dx];
                    t = yi[j];
                    if (t < oyi) {
                        dy = oyi - t;
                    } else {
                        dy = t - oyi;
                    }
                    if (dy >= lim) {
                        continue;
                    }
                    if (dy >= dx) {
                        t = vyf[i];
                        if (t < vyf[j]) {
                            lim = vyi[i] - vyi[j] - 1;
                        } else {
                            lim = vyi[i] - vyi[j];
                        }
                        if (oyi < yi[j]) {
                            if (lim & 0x80) {
                                continue;
                            }
                        } else if (!(lim & 0x80)) {
                            continue;
                        }
                        neg_vy (i);
                        neg_vy (j);
                    } else {
                        lim = vxf[i];
                        t = vxl[i];
                        if (lim < vxf[j]) {
                            if (t <= vxl[j]) {
                                dy = vxh[i] - vxh[j] - 1;
                            } else {
                                dy = vxh[i] - vxh[j];
                            }
                        } else if (t < vxl[j]) {
                            dy = vxh[i] - vxh[j] - 1;
                        } else {
                            dy = vxh[i] - vxh[j];
                        }
                        if (oxh > xh[j] ||
                            (oxh == xh[j] && oxl >= xl[j])) {
                            if (!(dy & 0x80)) {
                                continue;
                            }
                        } else if (dy & 0x80) {
                            continue;
                        }
                        neg_vx (i);
                        neg_vx (j);
                    }
                }
            }
        }
        gos_sys (SYS_YIELD);
    }
}
