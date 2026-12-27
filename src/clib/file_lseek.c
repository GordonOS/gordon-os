/* file_lseek.c -- off_t __fastcall__ lseek(int fd, off_t offset, int whence).
 *
 * Position lives in the task-local fd table; no kernel seek exists. The
 * 16-bit REU file position range is enforced (SEEK_END uses the record size).
 */
#include <stdio.h>
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

long __fastcall__ lseek(int fd, long offset, int whence)
{
    struct gos_file_slot *slot;
    long base;
    long pos;

    if (fd < GOS_FILE_FD_MIN || fd > GOS_FILE_FD_MAX) {
        _seterrno(EBADF);
        return -1L;
    }
    slot = &gos_file_slots[fd - GOS_FILE_FD_MIN];
    if ((slot->flags & GOS_FD_OPEN) == 0) {
        _seterrno(EBADF);
        return -1L;
    }

    if (whence == SEEK_SET) {
        base = 0L;
    } else if (whence == SEEK_CUR) {
        base = (long)slot->pos;
    } else if (whence == SEEK_END) {
        if (slot->flags & GOS_FD_APPEND) {
            base = (long)slot->end;
        } else {
            base = (long)slot->rec.size;
        }
    } else {
        _seterrno(EINVAL);
        return -1L;
    }

    pos = base + offset;
    if (pos < 0L || pos > 65535L) {
        _seterrno(EINVAL);
        return -1L;
    }
    slot->pos = (unsigned)pos;
    return pos;
}
