/* cthread.c -- C thread children sharing the task's code image. */

#include <stdio.h>
#include <gos.h>

static unsigned char sum_a;
static unsigned char sum_b;
static unsigned char ticks;

static void worker_a (void)
{
    unsigned char i;
    unsigned char s = 0;

    for (i = 1; i <= 10; ++i) {
        s += i;
        gos_sys (SYS_YIELD);
    }
    sum_a = s;
}

static void worker_b (void)
{
    unsigned char i;
    unsigned char s = 0;

    for (i = 1; i <= 5; ++i) {
        s += i;
        gos_sys (SYS_YIELD);
    }
    sum_b = s;
}

static void worker_spin (void)
{
    for (;;) {
        ++ticks;
        gos_sys (SYS_YIELD);
    }
}

int main (void)
{
    int ha, hb, hc;

    printf ("cthread: two C workers\n");
    ha = gos_thread_spawn (worker_a);
    if (ha < 0) {
        printf ("cthread: spawn A failed\n");
        return 1;
    }
    hb = gos_thread_spawn (worker_b);
    if (hb < 0) {
        gos_thread_kill ((unsigned char)ha);
        printf ("cthread: spawn B failed\n");
        return 1;
    }
    gos_thread_join ((unsigned char)ha);
    gos_thread_join ((unsigned char)hb);
    printf ("cthread: sums %u %u (want 55 15)\n", (unsigned)sum_a, (unsigned)sum_b);
    hc = gos_thread_spawn (worker_spin);
    if (hc >= 0) {
        gos_sys (SYS_YIELD);
        gos_thread_kill ((unsigned char)hc);
        printf ("cthread: killed after %u ticks\n", (unsigned)ticks);
    }
    printf ("cthread: done\n");
    return 0;
}
