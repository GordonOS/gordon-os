/* cvol.c -- the loader and task misc calls from C. */

#include <stdio.h>
#include <gos.h>
#include <gordonos.h>

int main (void)
{
    unsigned char tid = gos_sys (SYS_GETTID);
    int r;

    printf ("cvol: loader and misc from C (tid=%u)\n", (unsigned)tid);
    printf ("kSyscall(GETTID)=%u\n", (unsigned)kSyscall (SYS_GETTID));
    r = kDynLoad ("ctime.com", 0);
    printf ("kDynLoad ctime.com -> %d\n", r);
    if (r >= 0) {
        gos_sys (SYS_YIELD);
        gos_sys (SYS_YIELD);
    }
    r = kDynLoad ("nosuch.com", 0);
    printf ("kDynLoad nosuch.com -> %d (negative)\n", r);
    kLibHold (0);
    printf ("cvol: done\n");
    return 0;
}
