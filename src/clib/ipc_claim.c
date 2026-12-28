/* ipc_claim.c -- cooperative ipc.lib channel claim wrapper (control sub-op). */
#include <gordonos.h>

unsigned char __fastcall__ ipc_claim (unsigned char code, unsigned char role)
{
    return kIpcPost (IPC_CTL_CLAIM + code, role, 0);
}
