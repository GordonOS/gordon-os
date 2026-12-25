/* c_float_probe.c -- self-checking native C float / math / %f regression probe. */

#include <stdio.h>
#include <math.h>
#include <string.h>

static int fails;

static void check (const char *name, int ok)
{
    if (ok) {
        printf ("ok %s\n", name);
    } else {
        printf ("FAIL %s\n", name);
        ++fails;
    }
}

float ga = -1.5;
static float garr[4] = { 1.5, -2.5, 3, -4 };
static float gzero;

float addf (float a, float b)
{
    return a + b;
}

float scale (float *p, float k)
{
    return *p * k;
}

struct P { int id; float v; };
static struct P gp = { 7, -3.5 };

int main (void)
{
    float x = 2.0;
    float y = 1.9;
    int i = 3;
    int n = -2;
    float f = (float)n;
    float z = 5;
    float a[3];
    float *p;
    struct P s;
    double d;
    char buf[64];

    check ("arith", (int)(x + i) == 5 && (int)(i + x) == 5 &&
           (int)(x * 3) == 6 && (int)(3 * x) == 6 &&
           (int)(x - 1) == 1 && (int)(3 - x) == 1 &&
           (int)(x / 2) == 1 && (int)(i / x) == 1);
    check ("neg_casts", (int)f == -2 && (int)z == 5 &&
           (int)-2.0 == -2 && (int)-1.9 == -1 &&
           (int)(0.0 - 2.0) == -2 && (int)(-1.0 * 2.0) == -2);
    check ("compare_sign",
           (f < 0.0) && (f < -1.0) && !(f > -1.0) && (f < -1.9) &&
           (f == -2.0) && !(f == -1.9) &&
           (x > i ? 0 : 1) && (x < i) && !(x == i) &&
           (y < x) && (x > y) && !(x == y));
    a[0] = 1.5; a[1] = -2.0; a[2] = 3.25;
    p = a;
    s.id = 5; s.v = -4.75;
    check ("aggregates",
           (int)a[0] == 1 && (int)*(p + 1) == -2 && (int)a[2] == 3 &&
           (int)garr[2] == 3 && (int)garr[3] == -4 &&
           s.id == 5 && (int)s.v == -4 && gp.id == 7 && (int)gp.v == -3 &&
           (int)ga == -1 && (int)gzero == 0);
    check ("functions",
           (int)addf (1.5, 2.25) == 3 && (int)scale (&a[0], 2.0) == 3 &&
           (int)addf (-1.0, 0.5) == 0);
    a[0] += 2.5; a[1] *= 3.0; a[2] /= 2.0;
    d = 1.5; d++;
    check ("assign_inc",
           (int)a[0] == 4 && (int)a[1] == -6 && (int)a[2] == 1 &&
           (int)d == 2);
    d--;
    check ("logic_ternary",
           !a[0] == 0 && !a[1] == 0 && (a[0] && a[2]) && (a[0] || 0.0) &&
           (a[1] && a[2]) && !(0.0 && a[0]) && (d ? 1 : 0) &&
           (int)(a[0] > 0.0 ? a[0] : a[1]) == 4 &&
           (int)(a[1] < 0.0 ? 7 : 8) == 7);
    check ("math_basic",
           (int)sqrt (9.0) == 3 && (int)fabs (-4.0) == 4 &&
           (int)floor (-2.5) == -3 && (int)ceil (-2.5) == -2 &&
           (int)ceil (2.5) == 3 && (int)trunc (-2.5) == -2 &&
           (int)round (2.6) == 3 && (int)fmod (5.5, 2.0) == 1);
    check ("math_trans",
           (int)(sin (1.570796) * 100.0) == 100 &&
           (int)(cos (3.141592) * 100.0) == -100 &&
           (int)(atan (1.0) * 100.0) == 78 &&
           (int)(atan2 (1.0, 1.0) * 100.0) == 78 &&
           (int)exp (0.0) == 1 && (int)log (1.0) == 0 &&
           (int)log10 (100.0) == 2 && (int)pow (2.0, 3.0) == 8);
    {
        unsigned int u = 40000;
        float v = (float)u;
        check ("unsigned_casts",
               (unsigned)v == 40000 && (unsigned)(float)65535u == 65535 &&
               (unsigned)(float)32767u == 32767 &&
               (unsigned)32768.0 == 32768 && (unsigned)(float)0u == 0);
    }
    sprintf (buf, "%f|%.2f|%+08.2f|%-8.2f", 1.5, -2.25, 3.14159, 3.14159);
    check ("sprintf_f",
           strcmp (buf, "1.500000|-2.25|+0003.14|3.14    ") == 0);
    snprintf (buf, 8, "%f", 12.75);
    check ("snprintf_f", strcmp (buf, "12.7500") == 0);
    sprintf (buf, "%f", 0.0);
    check ("f_zero", strcmp (buf, "0.000000") == 0);
    sprintf (buf, "%.0f", -2.5);
    check ("f_prec0", strcmp (buf, "-2") == 0);
    sprintf (buf, "%.2f", 2.999);
    check ("f_trunc", strcmp (buf, "2.99") == 0);
    sprintf (buf, "%.1f", 40000.0);
    check ("f_clamp", strcmp (buf, "32767.0") == 0);
    sprintf (buf, "[% 5.1f]", 3.5);
    check ("f_space", strcmp (buf, "[  3.5]") == 0);
    sprintf (buf, "%05.1f", -2.5);
    check ("f_zero_flag", strcmp (buf, "-02.5") == 0);
    sprintf (buf, "%.25f", 0.5);
    check ("f_prec_cap", strlen (buf) == 22 && buf[0] == '0' &&
           buf[1] == '.' && buf[2] == '5' && buf[21] == '0' && buf[22] == 0);
    {
        float fv = 2.5;
        sprintf (buf, "%f", fv);
        check ("f_vararg", strcmp (buf, "2.500000") == 0);
    }
    printf ("f=%f %.2f %+08.2f\n", 1.5, 2.25, 3.5);
    printf ("FAILS %d\n", fails);
    return fails != 0;
}
