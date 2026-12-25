/* ==========================================
 *  fp_ftoa.c -- float -> decimal helper for task-local %f (GordonOS)
 * ==========================================
 *  Formats the magnitude of a native C float into a static buffer:
 *  whole digits, then '.' and prec fractional digits (truncated).
 *  The sign is handled by the caller. Values are limited to 32767 and
 *  precision to 20 by the native 16-bit fixed conversion and buffer.
 *  Not reentrant, matching the fixed-ZP formatter state in fmtvars.s.
 * ========================================== */
static char fbuf[40];
static const unsigned int p10[5] = { 10000, 1000, 100, 10, 1 };

char* gosf_ftoa (double x, unsigned char prec)
{
    unsigned char n;
    unsigned char i;
    unsigned char digits;
    unsigned char started;
    unsigned int whole;
    unsigned int ip;
    double frac;

    if (x < 0.0) {
        x = -x;
    }
    if (x > 32767.0) {
        x = 32767.0;
    }
    if (prec > 20) {
        prec = 20;
    }

    whole = (unsigned int) x;
    frac = x - (double) whole;
    ip = whole;
    n = 0;
    started = 0;
    for (i = 0; i < 5; ++i) {
        digits = 0;
        while (ip >= p10[i]) {
            ip -= p10[i];
            ++digits;
        }
        if (digits != 0 || started != 0 || i == 4) {
            started = 1;
            fbuf[n++] = (char) ('0' + digits);
        }
    }
    if (prec != 0) {
        fbuf[n++] = '.';
        while (prec != 0) {
            frac = frac * 10.0;
            ip = (unsigned int) frac;
            fbuf[n++] = (char) ('0' + (unsigned char) ip);
            frac = frac - (double) ip;
            --prec;
        }
    }
    fbuf[n] = 0;
    return fbuf;
}
