/* cthread.c -- C thread children sharing the task's code image. */

#include <stdio.h>
#include <gos.h>

static unsigned char sum_a;
static unsigned char sum_b;
static unsigned char ticks;
static unsigned char arg_limit = 7;
static unsigned char arg_self;
static unsigned char sem_stage;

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

static int worker_arg (void *p)
{
    arg_self = (unsigned char)gos_thread_self ();
    return *(unsigned char *)p + 121;
}

static void worker_sem (void)
{
    sem_stage = 1;
    gos_sem_signal (1);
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
    int ha, hb, hc, hd, hr;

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
    hr = gos_thread_join ((unsigned char)ha);
    hr |= gos_thread_join ((unsigned char)hb);
    printf ("cthread: sums %u %u j%d (want 55 15 0)\n",
            (unsigned)sum_a, (unsigned)sum_b, hr);
    hc = gos_thread_spawn (worker_spin);
    if (hc >= 0) {
        gos_sys (SYS_YIELD);
        gos_thread_kill ((unsigned char)hc);
        printf ("cthread: killed after %u ticks\n", (unsigned)ticks);
    }
    hd = gos_thread_spawn_arg (worker_arg, &arg_limit);
    hr = gos_thread_join ((unsigned char)hd);
    printf ("cthread: arg %u self %u h %d r %d\n",
            (unsigned)arg_limit, (unsigned)arg_self, hd, hr);
    printf ("cthread: main self %d (want -1)\n", gos_thread_self ());
    gos_sem_init (1, 0);
    hd = gos_thread_spawn (worker_sem);
    gos_sem_wait (1);
    gos_thread_join ((unsigned char)hd);
    printf ("cthread: sem %u (want 1)\n", (unsigned)sem_stage);
    gos_sem_init (2, 2);
    gos_sem_wait (2);
    gos_sem_wait (2);
    gos_sem_signal (2);
    gos_sem_init (0, 0);
    gos_sem_wait (4);
    gos_sem_signal (9);
    printf ("cthread: done\n");
    return 0;
}
