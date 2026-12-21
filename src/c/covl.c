/* covl.c -- overlay.lib from C.
 *
 * Builds a two-overlay .ovl file in the REU filesystem (bodies that return 42
 * and 77), points a control block at it and lets overlay.lib load and switch
 * them. The bodies are position independent, so they need no fixups.
 */

#include <stdio.h>
#include <gos.h>

typedef struct {
    unsigned char res;        /* OVB_RES */
    unsigned char depth;      /* OVB_DEPTH */
    unsigned char ok;         /* OVB_OK */
    unsigned char delta;      /* OVB_DELTA */
    unsigned char want;       /* OVB_WANT */
    unsigned char win[2];     /* OVB_WIN */
    unsigned char names[2];   /* OVB_NAMES */
    unsigned char head[8];    /* OVB_HEAD */
    unsigned char file[5];    /* OVB_FILE */
} ov_block;

static ov_block blk;
static unsigned char window[8];
static unsigned char ovfile[40];
static char fname_sc[12];

int main (void)
{
    const char *fname = "covl.ovl";
    unsigned p;
    int i;
    unsigned char (*fn) (void);

    printf ("covl: overlay.lib from C\n");
    kReuDelete (fname);
    for (i = 0; fname[i]; ++i) {
        fname_sc[i] = (char)gos_to_screen ((unsigned char)fname[i]);
    }
    fname_sc[i] = 0;

    ovfile[0] = 0x4F;                 /* 'O' */
    ovfile[1] = 0x56;                 /* 'V' */
    ovfile[2] = 0x34;                 /* stamp lo */
    ovfile[3] = 0x12;                 /* stamp hi */
    ovfile[4] = 2;                    /* overlay count */
    ovfile[5] = (unsigned char)((unsigned)sizeof window & 0xFF);
    ovfile[6] = (unsigned char)(((unsigned)sizeof window >> 8) & 0xFF);
    ovfile[7] = 1;                    /* file count */
    ovfile[8] = 0;                    /* entry 0: file 0 */
    ovfile[9] = 26;                   /* body offset lo */
    ovfile[10] = 0;                   /* body offset hi */
    ovfile[11] = 5;                   /* body length lo */
    ovfile[12] = 0;                   /* body length hi */
    ovfile[13] = 31;                  /* fixup table offset lo */
    ovfile[14] = 0;
    ovfile[15] = 0;                   /* fixup count lo */
    ovfile[16] = 0;                   /* fixup count hi */
    ovfile[17] = 0;                   /* entry 1: file 0 */
    ovfile[18] = 33;                  /* body offset lo */
    ovfile[19] = 0;
    ovfile[20] = 5;                   /* body length lo */
    ovfile[21] = 0;
    ovfile[22] = 38;                  /* fixup table offset lo */
    ovfile[23] = 0;
    ovfile[24] = 0;                   /* fixup count lo */
    ovfile[25] = 0;
    ovfile[26] = 0xA9;                /* lda #42 */
    ovfile[27] = 42;
    ovfile[28] = 0xA2;                /* ldx #0 */
    ovfile[29] = 0;
    ovfile[30] = 0x60;                /* rts */
    ovfile[31] = 0xFF;                /* fixup sentinel */
    ovfile[32] = 0xFF;
    ovfile[33] = 0xA9;                /* lda #77 */
    ovfile[34] = 77;
    ovfile[35] = 0xA2;                /* ldx #0 */
    ovfile[36] = 0;
    ovfile[37] = 0x60;                /* rts */
    ovfile[38] = 0xFF;                /* fixup sentinel */
    ovfile[39] = 0xFF;

    if (kReuSave (fname, ovfile, (const void *)(ovfile + 40))) {
        printf ("covl: save failed err=%u\n", (unsigned)gos_err);
        return 1;
    }

    blk.res = 0xFF;
    blk.depth = 0;
    blk.ok = 0;
    blk.delta = 0;
    blk.want = 0;
    p = (unsigned)window;
    blk.win[0] = (unsigned char)p;
    blk.win[1] = (unsigned char)(p >> 8);
    p = (unsigned)fname_sc;
    blk.names[0] = (unsigned char)p;
    blk.names[1] = (unsigned char)(p >> 8);
    for (i = 0; i < 8; ++i) {
        blk.head[i] = ovfile[i];
    }
    for (i = 0; i < 5; ++i) {
        blk.file[i] = 0;
    }

    if (kOvInit (&blk)) {
        printf ("covl: kOvInit failed\n");
        return 1;
    }
    printf ("covl: init ok delta=%u\n", (unsigned)blk.delta);
    fn = (unsigned char (*)(void))window;
    if (kOvChange (0, &blk)) {
        printf ("covl: kOvChange(0) failed err=%u\n", (unsigned)gos_err);
        return 1;
    }
    printf ("covl: overlay 0 returns %u (expect 42)\n", (unsigned)fn ());
    if (kOvChange (1, &blk)) {
        printf ("covl: kOvChange(1) failed err=%u\n", (unsigned)gos_err);
        return 1;
    }
    printf ("covl: overlay 1 returns %u (expect 77)\n", (unsigned)fn ());
    if (kOvChange (0, &blk)) {
        printf ("covl: kOvChange(0) failed err=%u\n", (unsigned)gos_err);
        return 1;
    }
    printf ("covl: overlay 0 again returns %u (expect 42)\n", (unsigned)fn ());
    if (kOvChange (2, &blk)) {
        printf ("covl: change(2) refused err=%u (expect %u)\n",
                (unsigned)gos_err, (unsigned)OV_ERR_RANGE);
    }
    kReuDelete (fname);
    printf ("covl: done\n");
    return 0;
}
