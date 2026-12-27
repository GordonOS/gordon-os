/* file_open_path.c -- int open_path(const char *path, int flags).
 *
 * Path-aware existing-file open through dir.lib kDirOpenPath (cwd / path.cfg
 * / flat fallback). Supports O_RDONLY, O_WRONLY and O_RDWR; create/truncate/
 * append flags are rejected (use fopen_sized_path for creation).
 */
#include <fcntl.h>
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

int __fastcall__ open_path(const char *path, int flags)
{
    unsigned char fd;
    unsigned char mode;
    struct gos_file_slot *slot;

    if (flags & (O_CREAT | O_TRUNC | O_APPEND | O_EXCL)) {
        _seterrno(EINVAL);
        return -1;
    }
    mode = (unsigned char)(flags & 3);
    if (mode != O_RDONLY && mode != O_WRONLY && mode != O_RDWR) {
        _seterrno(EINVAL);
        return -1;
    }
    if (!gos_path_ok(path)) {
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
    if (kDirOpenPath(path, &slot->rec) != 0) {
        gos_path_errno();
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
