/* csid.c -- sid.lib from C: load a tune and play it once. */

#include <stdio.h>
#include <gos.h>
#include <gordonos.h>

static unsigned char tune[256];

int main (void)
{
    gos_sid_play cfg;
    gos_file_info info;
    unsigned size;

    printf ("csid: playing ringmod.mus via sid.lib\n");
    if (kReuFindFile ("ringmod.mus", &info)) {
        printf ("csid: no ringmod.mus\n");
        return 1;
    }
    if (info.size > sizeof tune) {
        printf ("csid: tune too big (%u bytes)\n", info.size);
        return 1;
    }
    if (kReuLoad (tune, "ringmod.mus", &size)) {
        printf ("csid: load failed err=%u\n", (unsigned)gos_err);
        return 1;
    }
    cfg.ptr = tune;
    cfg.delay = 1;
    cfg.repeats = 1;
    cfg.transpose_oct = 0;
    cfg.transpose_semi = 0;
    cfg.skip = 0;
    cfg.chip = 0;
    cfg.mode = 0;
    if (kSidPlay (&cfg)) {
        printf ("csid: SID refused (another player)\n");
        return 1;
    }
    printf ("csid: done\n");
    return 0;
}
