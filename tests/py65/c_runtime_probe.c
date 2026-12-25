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
    int r, n1, n2;
    char small[4];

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

    printf ("FAILS %d\n", fails);
    return fails != 0;
}
