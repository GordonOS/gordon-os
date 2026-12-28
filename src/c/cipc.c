/* cipc.c -- ipc.lib from C: byte channel and block channel round trips. */

#include <stdio.h>
#include <gos.h>
#include <gordonos.h>

static unsigned char frame[64];

int main (void)
{
    unsigned char i;
    int v;
    unsigned char owners[2];

    printf ("cipc: ipc.lib byte and block channels from C\n");
    if (ipc_claim (IPC_CH_BYTE (0), IPC_ROLE_PRODUCER) ||
        ipc_claim (IPC_CH_BYTE (0), IPC_ROLE_CONSUMER)) {
        printf ("claim failed\n");
        return 1;
    }
    if (ipc_owner (IPC_CH_BYTE (0), owners) || owners[0] == 0xFF ||
        owners[1] == 0xFF) {
        printf ("owner query failed\n");
        return 1;
    }
    printf ("claim ok\n");
    for (i = 0; i < 8; ++i) {
        if (kIpcPost (0, (unsigned char)(0x40 + i), 0)) {
            printf ("post failed at %u\n", (unsigned)i);
            return 1;
        }
    }
    for (i = 0; i < 8; ++i) {
        v = kIpcPick (0, 0);
        printf ("ch0 pick %d = %02x\n", (int)i, (unsigned)(v & 0xFF));
        if (v < 0) {
            return 1;
        }
    }
    v = kIpcPick (0, 0);
    printf ("empty pick = %d\n", v);

    for (i = 0; i < 64; ++i) {
        frame[i] = (unsigned char)(i + 1);
    }
    if (kIpcPost (IPC_BLOCK + 1, 64, frame)) {
        printf ("block post failed\n");
        return 1;
    }
    {
        unsigned char rx[64];
        v = kIpcPick (IPC_BLOCK + 1, rx);
        if (v != 64) {
            printf ("block pick len=%d\n", v);
            return 1;
        }
        printf ("block frame len=%d rx0=%u rx63=%u\n", v,
                (unsigned)rx[0], (unsigned)rx[63]);
    }
    if (ipc_release (IPC_CH_BYTE (0), IPC_ROLE_ALL)) {
        printf ("release failed\n");
        return 1;
    }
    if (ipc_owner (IPC_CH_BYTE (0), owners) ||
        owners[0] != 0xFF || owners[1] != 0xFF) {
        printf ("owner clear failed\n");
        return 1;
    }
    printf ("cipc: done\n");
    return 0;
}
