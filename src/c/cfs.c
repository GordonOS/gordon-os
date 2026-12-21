/* cfs.c -- the REU filesystem and REU DMA from C (fsread.lib + fswrite.lib). */

#include <stdio.h>
#include <gos.h>

static unsigned char buf[64];
static unsigned char buf2[64];

int main (void)
{
    unsigned char slot = gos_sys (SYS_GETTID);
    unsigned char bank = (unsigned char)(0xF8 + (slot >> 4));
    unsigned reu = ((unsigned)(slot & 15)) << 12;
    gos_file_record rec;
    gos_file_info info;
    gos_dir_entry ent;
    char name[16];
    unsigned size, actual;
    int i;

    printf ("cfs: REU DMA and filesystem from C\n");

    kReuFillReu (reu, bank, 0x55, 256);
    kReuFillC64 (buf, 0x00, 16);
    kReuToC64 (buf, reu, bank, 16);
    printf ("fillReu->toC64: %02x %02x (expect 55 55)\n",
            (unsigned)buf[0], (unsigned)buf[1]);
    for (i = 0; i < 16; ++i) {
        buf2[i] = (unsigned char)(0xA0 + i);
    }
    kReuFromC64 (buf2, (unsigned)(reu + 256), bank, 16);
    kReuFillC64 (buf, 0x00, 16);
    kReuToC64 (buf, (unsigned)(reu + 256), bank, 16);
    printf ("fromC64->toC64: %02x %02x (expect a0 a1)\n",
            (unsigned)buf[0], (unsigned)buf[1]);

    kReuDelete ("cdemo1");
    kReuDelete ("cdemo2");

    for (i = 0; i < 32; ++i) {
        buf2[i] = (unsigned char)('A' + i);
    }
    if (kReuSave ("cdemo1", buf2, (const void *)(buf2 + 32))) {
        printf ("save failed err=%u\n", (unsigned)gos_err);
    } else {
        kReuFillC64 (buf, 0, 32);
        if (kReuLoad (buf, "cdemo1", &size)) {
            printf ("load failed err=%u\n", (unsigned)gos_err);
        } else {
            printf ("save/load ok size=%u first=%02x last=%02x\n",
                    size, (unsigned)buf[0], (unsigned)buf[31]);
        }
    }

    if (kReuFindFile ("cdemo1", &info)) {
        printf ("find failed\n");
    } else {
        kReuFillC64 (buf, 0, 16);
        kReuDmaRange (buf, info.offset, 8);
        printf ("find size=%u page=%u range0=%02x\n",
                info.size, (unsigned)info.page, (unsigned)buf[0]);
    }

    if (kReuRename ("cdemo1", "cdemo2")) {
        printf ("rename failed err=%u\n", (unsigned)gos_err);
    } else {
        printf ("rename ok\n");
    }

    kReuDelete ("cdemo1");
    if (kReuCreate ("cdemo1", 16)) {
        printf ("create failed err=%u\n", (unsigned)gos_err);
    } else if (kReuOpen ("cdemo1", &rec)) {
        printf ("open failed err=%u\n", (unsigned)gos_err);
    } else {
        unsigned char data[8];
        for (i = 0; i < 8; ++i) {
            data[i] = (unsigned char)(0x10 + i);
        }
        if (kReuWriteAt (&rec, 4, 8, data)) {
            printf ("write failed err=%u\n", (unsigned)gos_err);
        } else if (kReuReadAt (&rec, 4, 8, buf, &actual)) {
            printf ("read failed err=%u\n", (unsigned)gos_err);
        } else {
            printf ("inplace ok size=%u actual=%u d0=%02x d7=%02x\n",
                    rec.size, actual, (unsigned)buf[0], (unsigned)buf[7]);
        }
    }

    {
        int count = 0;
        for (i = 1; i < 64; ++i) {
            if (kReuDirEntry ((unsigned)i, name, &ent) == 0) {
                ++count;
                if (count <= 3) {
                    printf ("dir[%d] %s size=%u %s\n", i, name, ent.size,
                            (ent.flags & REU_FS_F_READONLY) ? "ro" : "rw");
                }
            }
        }
        printf ("dir entries=%d\n", count);
    }

    if (kReuFindFile ("cdemo1", &info) == 0) {
        kReuDirPageDma (info.page, 0);
        printf ("dirpage=%u match=%u\n", (unsigned)info.page,
                (unsigned)kReuCmpName ((unsigned char)(info.eoffset + 1),
                                       "cdemo1"));
    }

    kReuDelete ("cdemo1");
    kReuDelete ("cdemo2");
    printf ("cfs: done\n");
    return 0;
}
