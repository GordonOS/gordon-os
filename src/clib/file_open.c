/* file_open.c -- int open(const char *name, int flags, ...)
 *
 * Flat bare names over the REU filesystem. O_RDONLY, O_WRONLY and O_RDWR
 * operate on an existing fixed-size file (the record from kReuOpen); create/
 * truncate/append flags are rejected because the fixed-size FS has no resize.
 */
#include <fcntl.h>
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

int open(const char *name, int flags, ...)
{
    unsigned char fd;
    unsigned char mode;
    struct gos_file_slot *slot;

    if (flags & (O_CREAT | O_TRUNC | O_APPEND | O_EXCL)) {
        _seterrno(EINVAL);          /* use fopen_sized for a new file */
        return -1;
    }
    mode = (unsigned char)(flags & 3);
    if (mode != O_RDONLY && mode != O_WRONLY && mode != O_RDWR) {
        _seterrno(EINVAL);
        return -1;
    }
    if (!gos_file_name_ok(name)) {
        _seterrno(EINVAL);
        return -1;
    }

    fd = gos_file_fd_alloc();
    if (fd == 0) {
        _seterrno(EMFILE);
        return -1;
    }
    slot = &gos_file_slots[fd - GOS_FILE_FD_MIN];
    slot->flags = 0;

    if (kReuOpen(name, &slot->rec) != 0) {
        _seterrno(ENOENT);
        return -1;
    }

    slot->pos = 0;
    slot->end = slot->rec.size;
    slot->flags = GOS_FD_OPEN;
    if (mode != O_WRONLY) {
        slot->flags |= GOS_FD_READ;
        gos_file_read_vec = gos_file_read;
    }
    if (mode != O_RDONLY) {
        slot->flags |= GOS_FD_WRITE;
    }
    return (int)fd;
}
