/* cfp.c -- fp.lib from C: arithmetic through the gos_fp_* wrappers. */

#include <stdio.h>
#include <gordonos.h>

int main (void)
{
    gos_float a, b, r, pi;
    unsigned iv;

    printf ("cfp: fp.lib from C\n");
    if (gos_fp_from_int (&a, 2) || gos_fp_from_int (&b, 3)) {
        printf ("from_int failed err=%u\n", (unsigned)gos_err);
        return 1;
    }
    if (gos_fp_add (&r, &a, &b)) {
        printf ("add failed err=%u\n", (unsigned)gos_err);
        return 1;
    }
    gos_fp_to_int (&iv, &r);
    printf ("2+3=%u\n", iv);
    if (gos_fp_mul (&r, &a, &b) == 0) {
        gos_fp_to_int (&iv, &r);
        printf ("2*3=%u\n", iv);
    }
    if (gos_fp_div (&r, &b, &a) == 0) {
        gos_fp_to_int (&iv, &r);
        printf ("3/2=%u\n", iv);
    }
    if (gos_fp_sub (&r, &a, &b) == 0) {
        gos_fp_to_int (&iv, &r);
        printf ("2-3=%u\n", iv);
    }
    if (gos_fp_pi (&pi) == 0) {
        gos_fp_neg (&r, &pi);
        if (gos_fp_to_int (&iv, &r)) {
            printf ("-pi trunc failed err=%u\n", (unsigned)gos_err);
        } else {
            printf ("-pi trunc=%u\n", iv);
        }
    }
    if (gos_fp_cmp (&b, &a) > 0) {
        printf ("cmp(3,2) > 0\n");
    } else {
        printf ("cmp failed\n");
    }
    printf ("cfp: done\n");
    return 0;
}
