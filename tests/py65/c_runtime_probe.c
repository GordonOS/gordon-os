/* c_runtime_probe.c -- self-checking probe for the hand-written C runtime. */

#include <stdio.h>
#include <stdlib.h>
#include <stdarg.h>
#include <errno.h>
#include <gos.h>

static char buf[64];
static int fails;

static int streq (const char *a, const char *b)
{
    while (*a && *a == *b) {
        ++a;
        ++b;
    }
    return *a == *b;
}

static int slen (const char *s)
{
    const char *p = s;
    while (*p) {
        ++p;
    }
    return (int)(p - s);
}

static void check (const char *name, int ok)
{
    if (ok) {
        printf ("ok %s\n", name);
    } else {
        printf ("FAIL %s\n", name);
        ++fails;
    }
}

static void checkstr (const char *name, const char *got, const char *want)
{
    if (streq (got, want)) {
        printf ("ok %s\n", name);
    } else {
        printf ("FAIL %s got=[%s] want=[%s]\n", name, got, want);
        ++fails;
    }
}

static void checkop (const char *name, unsigned char err, const char *got,
                     const char *want)
{
    if (err == 0 && streq (got, want)) {
        printf ("ok %s\n", name);
    } else {
        printf ("FAIL %s err=%u got=[%s] want=[%s]\n", name,
                (unsigned)err, got, want);
        ++fails;
    }
}

static int vfmtn (char *b, unsigned n, const char *f, ...)
{
    va_list ap;
    va_start (ap, f);
    return vsnprintf (b, n, f, ap);
}

static int vfmt2 (char *b, const char *f, ...)
{
    va_list ap;
    va_start (ap, f);
    return vsprintf (b, f, ap);
}

int main (void)
{
    int r, n1, n2, iv;
    char small[4];
    gos_float a, b, r2, zero, pi;

    puts ("puts-line");
    puts ("puts-embed\nsecond");

    r = sprintf (buf, "[%d|%u|%#x|%05d|%.2s|%ld|%c|%p]",
                 -12, 65000u, 0x2a, 7, "abcdef", 123456789L, 'Q',
                 (void *)0x1234);
    check ("sprintf_basic",
           streq (buf, "[-12|65000|0x2a|00007|ab|123456789|Q|0x1234]") &&
           r == slen (buf));

    r = sprintf (buf, "[%*.*s|%-4d|%+d|% d]", 6, 2, "abcdef", 7, 3, 4);
    check ("sprintf_star", streq (buf, "[    ab|7   |+3| 4]") &&
           r == slen (buf));

    n1 = n2 = 0;
    r = sprintf (buf, "abc%nXYZ%n", &n1, &n2);
    check ("sprintf_count", r == 6 && n1 == 3 && n2 == 6 &&
           streq (buf, "abcXYZ"));

    r = snprintf (buf, 6, "abcdef");
    check ("snprintf_trunc", r == 6 && streq (buf, "abcde") &&
           (unsigned char)buf[5] == 0);

    small[0] = 'X'; small[1] = 'Y';
    r = snprintf (small, 1, "abc");
    check ("snprintf_size1", r == 3 && (unsigned char)small[0] == 0 &&
           small[1] == 'Y');

    small[0] = 'X';
    r = snprintf (small, 0, "abc%d", 12);
    check ("snprintf_size0", r == 5 && small[0] == 'X');

    errno = 0;
    r = snprintf (0, 0, "abc");
    check ("snprintf_null0", r == 3 && errno == 0);

    errno = 0;
    r = snprintf (0, 5, "x");
    check ("snprintf_null", r == -1 && errno == EINVAL);

    errno = 0;
    r = snprintf (buf, 0x8000u, "x");
    check ("snprintf_range", r == -1 && errno == ERANGE);

    errno = 0;
    r = sprintf (0, "x");
    check ("sprintf_null", r == -1 && errno == EINVAL);

    r = vfmtn (buf, 10, "%s:%d:%n", "abcdef", 42, &n1);
    check ("vsnprintf", r == 10 && streq (buf, "abcdef:42") && n1 == 10);

    r = vfmtn (buf, 4, "abcdef");
    check ("vsnprintf_trunc", r == 6 && streq (buf, "abc"));

    r = vfmt2 (buf, "%d/%s/%n", -5, "vs", &n1);
    check ("vsprintf", r == 6 && streq (buf, "-5/vs/") && n1 == 6);

    n1 = -1;
    printf ("PN%n\n", &n1);
    check ("printf_count", n1 == 2);

    check ("atoi_basic",
           atoi ("12345") == 12345 && atoi ("  -42x") == -42 &&
           atoi ("\t+7") == 7 && atoi ("x") == 0 && atoi ("  +x") == 0);
    check ("atoi_highspace",
           atoi ("\xA0" "12") == 12 && atoi ("\x89" "3") == 3);
    check ("atoi_low",
           atoi ("65536") == 0 && atoi ("32768") == (int)0x8000 &&
           atoi ("4294967297") == 1);
    check ("atol_32",
           atol ("12345") == 12345L &&
           atol ("-2147483648") == -2147483648L &&
           atol ("4294967295") == -1L &&
           atol ("4294967296") == 0L &&
           atol ("4294967297") == 1L);

    check ("fp_from_int", gos_fp_from_int (&a, 7) == 0 &&
           gos_fp_from_int (&b, 3) == 0);

    r = gos_fp_add (&r2, &a, &b);
    checkop ("fp_add", r, gos_fp_to_str (buf, &r2, 3), "10.000");
    r = gos_fp_sub (&r2, &a, &b);
    checkop ("fp_sub", r, gos_fp_to_str (buf, &r2, 3), "4.000");
    r = gos_fp_mul (&r2, &a, &b);
    checkop ("fp_mul", r, gos_fp_to_str (buf, &r2, 3), "21.000");
    r = gos_fp_div (&r2, &a, &b);
    checkop ("fp_div", r, gos_fp_to_str (buf, &r2, 3), "2.333");
    r = gos_fp_pow (&r2, &b, &b);
    checkop ("fp_pow", r, gos_fp_to_str (buf, &r2, 2), "27.00");
    r = gos_fp_neg (&r2, &a);
    checkop ("fp_neg", r, gos_fp_to_str (buf, &r2, 2), "-7.00");
    r = gos_fp_abs (&r2, &r2);
    checkop ("fp_abs", r, gos_fp_to_str (buf, &r2, 2), "7.00");
    r = gos_fp_int (&r2, &a);
    checkop ("fp_int", r, gos_fp_to_str (buf, &r2, 2), "7.00");
    r = gos_fp_sgn (&r2, &a);
    checkop ("fp_sgn", r, gos_fp_to_str (buf, &r2, 2), "1.00");
    r = gos_fp_sqr (&r2, &a);
    checkop ("fp_sqr", r, gos_fp_to_str (buf, &r2, 3), "2.645");
    r = gos_fp_exp (&r2, &b);
    checkop ("fp_exp", r, gos_fp_to_str (buf, &r2, 3), "20.085");
    r = gos_fp_log (&r2, &a);
    checkop ("fp_log", r, gos_fp_to_str (buf, &r2, 3), "1.945");
    r = gos_fp_sin (&r2, &a);
    checkop ("fp_sin", r, gos_fp_to_str (buf, &r2, 3), "0.656");
    r = gos_fp_cos (&r2, &a);
    checkop ("fp_cos", r, gos_fp_to_str (buf, &r2, 3), "0.753");
    r = gos_fp_tan (&r2, &b);
    checkop ("fp_tan", r, gos_fp_to_str (buf, &r2, 3), "-0.142");
    r = gos_fp_atn (&r2, &b);
    checkop ("fp_atn", r, gos_fp_to_str (buf, &r2, 3), "1.249");
    r = gos_fp_mul10 (&r2, &b);
    checkop ("fp_mul10", r, gos_fp_to_str (buf, &r2, 2), "30.00");
    r = gos_fp_div10 (&r2, &b);
    checkop ("fp_div10", r, gos_fp_to_str (buf, &r2, 3), "0.299");
    r = gos_fp_from_byte (&r2, 200);
    checkop ("fp_from_byte", r, gos_fp_to_str (buf, &r2, 2), "200.00");
    r = gos_fp_from_int (&r2, 0);
    checkop ("fp_from_zero", r, gos_fp_to_str (buf, &r2, 2), "0.00");

    r = gos_fp_pi (&pi);
    checkop ("fp_pi", r, gos_fp_to_str (buf, &pi, 5), "3.14159");
    check ("fp_rnd", gos_fp_rnd (&r2, &a) == 0);

    r = gos_fp_to_int (&iv, &a);
    check ("fp_to_int", r == 0 && iv == 7);
    gos_fp_neg (&r2, &a);
    check ("fp_to_int_neg",
           gos_fp_to_int (&iv, &r2) == 0 && iv == -7);
    gos_fp_div (&r2, &a, &b);
    check ("fp_to_int_trunc",
           gos_fp_to_int (&iv, &r2) == 0 && iv == 2);
    gos_fp_neg (&r2, &r2);
    check ("fp_to_int_trunc_neg",
           gos_fp_to_int (&iv, &r2) == 0 && iv == -2);

    check ("fp_cmp",
           gos_fp_cmp (&b, &a) < 0 && gos_fp_cmp (&a, &a) == 0 &&
           gos_fp_cmp (&a, &b) > 0);

    gos_fp_from_int (&zero, 0);
    check ("fp_div0",
           gos_fp_div (&r2, &a, &zero) == 1 && gos_err == FP_ERR_DIV0);

    gos_fp_neg (&r2, &zero);
    check ("fp_str_zero",
           gos_fp_to_str (buf, &zero, 2) == buf && streq (buf, "0.00") &&
           streq (gos_fp_to_str (buf, &r2, 2), "0.00"));
    check ("fp_str_prec0",
           gos_fp_to_str (buf, &a, 0) == buf && streq (buf, "7"));

    printf ("FAILS %d\n", fails);
    return fails != 0;
}
