/* file_write.c -- file-fd handler tail-jumped directly from _write.
 *
 * The REU file is fixed-size: kReuWriteAt rejects any range past EOF
 * all-or-nothing, and this hook reports a full file as ENOSPC without a
 * partial write (no truncate/append/resize).
 */
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

int __fastcall__ gos_file_write(int fd, const void *buf, unsigned count)
{
    struct gos_file_slot *slot;
    unsigned remaining;
    unsigned wpos;
    unsigned char rc;

    if (fd < GOS_FILE_FD_MIN || fd > GOS_FILE_FD_MAX) {
        _seterrno(EBADF);
        return -1;
    }
    slot = &gos_file_slots[fd - GOS_FILE_FD_MIN];
    if ((slot->flags & GOS_FD_OPEN) == 0 || (slot->flags & GOS_FD_WRITE) == 0) {
        _seterrno(EBADF);
        return -1;
    }
    if (count == 0) {
        return 0;
    }
    if (slot->flags & GOS_FD_APPEND) {
        wpos = slot->end;
    } else {
        wpos = slot->pos;
    }
    if (wpos >= slot->rec.size) {
        _seterrno(ENOSPC);
        return -1;
    }
    remaining = (unsigned)slot->rec.size - wpos;
    if (count > remaining) {
        _seterrno(ENOSPC);
        return -1;
    }
    rc = kReuWriteAt(&slot->rec, wpos, count, buf);
    if (rc != 0) {
        if (gos_err == 7) {
            _seterrno(ENOSPC);
        } else {
            _seterrno(EIO);
        }
        return -1;
    }
    if (slot->flags & GOS_FD_APPEND) {
        slot->end += count;
        slot->pos = slot->end;
    } else {
        slot->pos += count;
    }
    return (int)count;
}
