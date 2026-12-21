/* fpstr.c -- decimal text for a gos_float (truncates at the requested digits).
 *
 * There is no printf %f until the C float type exists (see docs/c.md), so a
 * program that wants to show a float calls this with a buffer and a precision.
 * The buffer needs room for a sign, five integer digits, a dot, the precision
 * and a terminator.
 */

#include <gordonos.h>

char *gos_fp_to_str (char *buf, const gos_float *a, unsigned char prec)
{
    gos_float f, fi, frac, t;
    char *p = buf;
    char digits[6];
    unsigned char n, d;
    int iv;
    unsigned ip;

    if ((a->b[4] & 0x80) && a->b[0]) {
        *p++ = '-';
    }
    gos_fp_abs (&f, a);
    if (gos_fp_to_int (&iv, &f)) {
        iv = 0;
    }
    ip = (unsigned)iv;
    if (ip == 0) {
        *p++ = '0';
    } else {
        n = 0;
        while (ip) {
            digits[n++] = (char)('0' + (ip % 10));
            ip /= 10;
        }
        while (n) {
            *p++ = digits[--n];
        }
    }
    if (prec) {
        *p++ = '.';
        gos_fp_from_int (&fi, (unsigned)iv);
        gos_fp_sub (&frac, &f, &fi);
        while (prec--) {
            gos_fp_mul10 (&frac, &frac);
            if (gos_fp_to_int (&iv, &frac)) {
                iv = 0;
            }
            d = (unsigned char)iv;
            *p++ = (char)('0' + d);
            gos_fp_from_int (&t, (unsigned)d);
            gos_fp_sub (&frac, &frac, &t);
        }
    }
    *p = '\0';
    return buf;
}
