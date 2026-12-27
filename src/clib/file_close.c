/* file_close.c -- int __fastcall__ close(int fd). */
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

int __fastcall__ close(int fd)
{
    struct gos_file_slot *slot;

    if (fd < GOS_FILE_FD_MIN || fd > GOS_FILE_FD_MAX) {
        _seterrno(EBADF);
        return -1;
    }
    slot = &gos_file_slots[fd - GOS_FILE_FD_MIN];
    if ((slot->flags & GOS_FD_OPEN) == 0) {
        _seterrno(EBADF);
        return -1;
    }
    slot->flags = 0;
    slot->pos = 0;
    return 0;
}
