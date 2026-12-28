/* ipc_owner.c -- cooperative ipc.lib owner-pair query wrapper. */
#include <gordonos.h>

unsigned char __fastcall__ ipc_owner (unsigned char code, unsigned char *owners)
{
    return kIpcPost (IPC_CTL_OWNER + code, 0, owners);
}
