/* file_read.c -- file-fd handler tail-jumped from the console _read hook. */
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

int __fastcall__ gos_file_read(int fd, void *buf, unsigned count)
{
    struct gos_file_slot *slot;
    unsigned remaining;
    unsigned actual;
    unsigned char rc;

    if (fd < GOS_FILE_FD_MIN || fd > GOS_FILE_FD_MAX) {
        _seterrno(EBADF);
        return -1;
    }
    slot = &gos_file_slots[fd - GOS_FILE_FD_MIN];
    if ((slot->flags & GOS_FD_OPEN) == 0 || (slot->flags & GOS_FD_READ) == 0) {
        _seterrno(EBADF);
        return -1;
    }
    if (count == 0) {
        return 0;
    }
    if (slot->flags & GOS_FD_APPEND) {
        if (slot->pos >= slot->end) {
            return 0;               /* EOF at the logical append end */
        }
        remaining = (unsigned)slot->end - slot->pos;
    } else {
        if (slot->pos >= slot->rec.size) {
            return 0;               /* EOF */
        }
        remaining = (unsigned)slot->rec.size - slot->pos;
    }
    if (count > remaining) {
        count = remaining;
    }
    actual = 0;
    rc = kReuReadAt(&slot->rec, slot->pos, count, buf, &actual);
    if (rc != 0) {
        _seterrno(EIO);
        return -1;
    }
    slot->pos += actual;
    return (int)actual;
}
