/* cfp.c -- native C float arithmetic backed by fp.lib. */

#include <stdio.h>

int main (void)
{
    float a = 2.0;
    float b = 3.0;
    float r;
    float pi;

    printf ("cfp: fp.lib from C\n");
    r = a + b;
    printf ("2+3=%.2f\n", r);
    r = a * b;
    printf ("2*3=%.2f\n", r);
    r = b / a;
    printf ("3/2=%.2f\n", r);
    r = a - b;
    printf ("2-3=%.2f\n", r);
    pi = 3.14159265;
    printf ("pi=%.5f\n", pi);
    r = -pi;
    printf ("-pi=%.5f\n", r);
    printf ("-pi trunc=%d\n", (int)r);
    if (b > a) {
        printf ("cmp(3,2) > 0\n");
    } else {
        printf ("cmp failed\n");
    }
    printf ("cfp: done\n");
    return 0;
}
