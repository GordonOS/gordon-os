/* csprdm1.c -- the C clone of sprdemo: eight coloured balls bouncing off the
 * walls and each other, one update per displayed frame.  q exits.
 *
 * This is the straight C layout, with a separate tick() calling the arrays
 * directly and no register variables; csprdm2.c is the optimised version
 * kept beside it for speed and size comparison.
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

static unsigned char borrow8 (unsigned char a, unsigned char b, unsigned char c)
{
    return (unsigned int)a < (unsigned int)b + c;
}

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

static void bounce (unsigned char i)
{
    if (xh[i] == 0) {
        if (xl[i] < BXMIN) {
            xl[i] = BXMIN;
            xf[i] = 0;
            neg_vx (i);
        }
    } else if (xh[i] == 0xff) {
        xl[i] = BXMIN;
        xf[i] = 0;
        xh[i] = 0;
        neg_vx (i);
    } else if (xh[i] != 1 || xl[i] >= BXMAX - 0x100 + 1) {
        xl[i] = BXMAX - 0x100;
        xf[i] = 0;
        xh[i] = 1;
        neg_vx (i);
    }

    if (yi[i] < BYMIN) {
        yi[i] = BYMIN;
        yf[i] = 0;
        neg_vy (i);
    } else if (yi[i] > BYMAX) {
        yi[i] = BYMAX;
        yf[i] = 0;
        neg_vy (i);
    }
}

static unsigned char vx_less (unsigned char i, unsigned char j)
{
    unsigned char b = borrow8 (vxf[i], vxf[j], 0);
    unsigned char b2 = borrow8 (vxl[i], vxl[j], b);
    unsigned char hi = (unsigned char)(vxh[i] - vxh[j] - b2);

    return (hi & 0x80) != 0;
}

static unsigned char vy_less (unsigned char i, unsigned char j)
{
    unsigned char b = borrow8 (vyf[i], vyf[j], 0);
    unsigned char hi = (unsigned char)(vyi[i] - vyi[j] - b);

    return (hi & 0x80) != 0;
}

static unsigned char closing_x (unsigned char i, unsigned char j)
{
    if (xh[i] != xh[j]) {
        return xh[i] > xh[j] ? vx_less (i, j) : !vx_less (i, j);
    }
    if (xl[i] < xl[j]) {
        return !vx_less (i, j);
    }
    return vx_less (i, j);
}

static unsigned char closing_y (unsigned char i, unsigned char j)
{
    if (yi[i] < yi[j]) {
        return !vy_less (i, j);
    }
    return vy_less (i, j);
}

static void hit (unsigned char i, unsigned char j)
{
    unsigned char lo = xl[i];
    unsigned char b = borrow8 (lo, xl[j], 0);
    unsigned char hi = (unsigned char)(xh[i] - xh[j] - b);
    unsigned char dx, limit, dy;

    lo = (unsigned char)(lo - xl[j]);
    if (hi == 0) {
        dx = lo;
        if (dx >= HITN) {
            return;
        }
    } else if (hi == 0xff) {
        if (lo < 256 - HITN + 1) {
            return;
        }
        dx = (unsigned char)(256 - lo);
    } else {
        return;
    }

    limit = hitT[dx];
    dy = (yi[i] < yi[j]) ? (unsigned char)(yi[j] - yi[i]) : (unsigned char)(yi[i] - yi[j]);
    if (dy >= limit) {
        return;
    }

    if (dy >= dx) {
        if (closing_y (i, j)) {
            neg_vy (i);
            neg_vy (j);
        }
    } else if (closing_x (i, j)) {
        neg_vx (i);
        neg_vx (j);
    }
}

static void tick (void)
{
    unsigned char i, j;

    for (i = 0; i < BALLS; ++i) {
        unsigned int t = (unsigned int)xf[i] + vxf[i];

        xf[i] = (unsigned char)t;
        t = (unsigned int)xl[i] + vxl[i] + (t >> 8);
        xl[i] = (unsigned char)t;
        xh[i] = (unsigned char)(xh[i] + vxh[i] + (t >> 8));
        t = (unsigned int)yf[i] + vyf[i];
        yf[i] = (unsigned char)t;
        yi[i] = (unsigned char)(yi[i] + vyi[i] + (t >> 8));
        bounce (i);
        put (i);
    }
    for (i = 0; i < BALLS - 1; ++i) {
        for (j = i + 1; j < BALLS; ++j) {
            hit (i, j);
        }
    }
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
    unsigned char last = 0;
    unsigned char quit = gos_to_screen ('q');

    seed ();
    launch ();
    for (;;) {
        if (kReadKey () == quit) {
            return 0;
        }
        if (*GOS_FRAME_COUNT != last) {
            last = *GOS_FRAME_COUNT;
            tick ();
        }
        gos_sys (SYS_YIELD);
    }
}
