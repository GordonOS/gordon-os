/* file_fopen_path.c -- FILE *fopen_path(const char *path, const char *mode).
 *
 * Path-aware existing-file stream open through dir.lib (modes "r" and "r+";
 * an optional 'b' is accepted). Other modes are rejected with EINVAL; use
 * fopen_sized_path to create a fixed-size file at a path.
 */
#include <stdio.h>
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

static unsigned char gos_mode_ok(const char *mode, unsigned char *rw)
{
    unsigned char plus = 0;
    unsigned char b = 0;
    if (mode == 0 || mode[0] != 'r') {
        return 0;
    }
    ++mode;
    while (*mode) {
        if (*mode == '+') {
            if (plus) return 0;
            plus = 1;
        } else if (*mode == 'b') {
            if (b) return 0;
            b = 1;
        } else {
            return 0;
        }
        ++mode;
    }
    *rw = plus;
    return 1;
}

FILE * __fastcall__ fopen_path(const char *path, const char *mode)
{
    unsigned char fd;
    unsigned char rw;
    struct gos_file_slot *slot;
    FILE *f;

    if (!gos_path_ok(path) || !gos_mode_ok(mode, &rw)) {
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
    if (kDirOpenPath(path, &slot->rec) != 0) {
        gos_path_errno();
        return 0;
    }
    f = fdopen((int)fd, "r");
    if (f == 0) {
        return 0;
    }
    slot->pos = 0;
    slot->end = slot->rec.size;
    slot->flags = GOS_FD_OPEN | GOS_FD_READ;
    if (rw) {
        slot->flags |= GOS_FD_WRITE;
    }
    gos_file_read_vec = gos_file_read;
    return f;
}
