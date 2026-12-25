/* ==========================================
 *  math.c -- higher-level native float math (GordonOS)
 * ========================================== */
#include <math.h>

double ceil (double x)
{
    double f = floor (x);
    if (f == x) {
        return f;
    }
    return f + 1.0;
}

double trunc (double x)
{
    if (x < 0.0) {
        return -floor (-x);
    }
    return floor (x);
}

double round (double x)
{
    if (x >= 0.0) {
        return floor (x + 0.5);
    }
    return -floor (-x + 0.5);
}

double fmod (double x, double y)
{
    return x - trunc (x / y) * y;
}

double log10 (double x)
{
    return log (x) / 2.30258509299404568402;
}

double asin (double x)
{
    return atan (x / sqrt (1.0 - x * x));
}

double acos (double x)
{
    return 1.57079632679489661923 - asin (x);
}

double atan2 (double y, double x)
{
    if (x > 0.0) {
        return atan (y / x);
    }
    if (x < 0.0) {
        if (y >= 0.0) {
            return atan (y / x) + 3.14159265358979323846;
        }
        return atan (y / x) - 3.14159265358979323846;
    }
    if (y > 0.0) {
        return 1.57079632679489661923;
    }
    if (y < 0.0) {
        return -1.57079632679489661923;
    }
    return 0.0;
}

double sinh (double x)
{
    double e = exp (x);
    return (e - 1.0 / e) * 0.5;
}

double cosh (double x)
{
    double e = exp (x);
    return (e + 1.0 / e) * 0.5;
}

double tanh (double x)
{
    double e = exp (2.0 * x);
    return (e - 1.0) / (e + 1.0);
}
