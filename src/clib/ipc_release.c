/* ipc_release.c -- cooperative ipc.lib channel release wrapper (control sub-op). */
#include <gordonos.h>

unsigned char __fastcall__ ipc_release (unsigned char code, unsigned char role)
{
    return kIpcPost (IPC_CTL_RELEASE + code, role, 0);
}
