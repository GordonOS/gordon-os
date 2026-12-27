/* file_sized_path_util.c -- path-aware sized file creation core for the
 * fopen_sized*_path wrappers, using dir.lib kDirCreatePath/kDirOpenPath.
 */
#include <stdio.h>
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

FILE *gos_sized_open_path(const char *path, unsigned size, unsigned used,
                          unsigned char flags, unsigned char allow_existing)
{
    unsigned char fd;
    unsigned char rc;
    struct gos_file_slot *slot;
    gos_file_record rec;
    FILE *f;

    if (size == 0 || used > size || !gos_path_ok(path)) {
        _seterrno(EINVAL);
        return 0;
    }
    fd = gos_file_fd_alloc();
    if (fd == 0) {
        _seterrno(EMFILE);
        return 0;
    }
    slot = &gos_file_slots[fd - GOS_FILE_FD_MIN];
    slot->flags = 0;

    if (allow_existing) {
        rc = kDirOpenPath(path, &rec);
        if (rc == 0) {
            if (rec.size != size) {
                _seterrno(EINVAL);
                return 0;
            }
        } else if (gos_err == 1) {
            rc = kDirCreatePath(path, size, &rec);
            if (rc != 0) {
                gos_path_errno();
                return 0;
            }
        } else {
            gos_path_errno();
            return 0;
        }
    } else if (kDirCreatePath(path, size, &rec) != 0) {
        gos_path_errno();
        return 0;
    }

    f = fdopen((int)fd, "w");
    if (f == 0) {
        return 0;
    }
    slot->rec = rec;
    slot->pos = 0;
    slot->end = (flags & GOS_FD_APPEND) ? used : rec.size;
    slot->flags = flags;
    return f;
}
