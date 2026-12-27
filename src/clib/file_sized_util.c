/* file_sized_util.c -- shared core for the fopen_sized* extension wrappers.
 *
 * Creates a fixed-size zero-filled file (w/w+) or opens/creates a
 * fixed-capacity append file (a/a+). Append's logical length is explicit:
 * the FS stores only the fixed capacity, so the caller supplies the starting
 * logical end (used) on every open.
 */
#include <stdio.h>
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

static void gos_create_errno(void)
{
    switch (gos_err) {
    case 0:
        _seterrno(EEXIST);
        break;
    case 1:
    case 2:
        _seterrno(ENOSPC);
        break;
    case 3:
    case 4:
    case 5:
        _seterrno(EINVAL);
        break;
    default:
        _seterrno(EIO);
        break;
    }
}

static unsigned char gos_record_from(const gos_file_info *info,
                                     gos_file_record *rec)
{
    unsigned char *p;

    if (info->size == 0 || info->size > 0xFFFFU) {
        return 1;
    }
    rec->size = info->size;
    p = (unsigned char *)&info->offset;
    rec->base[0] = p[0];
    rec->base[1] = p[1];
    rec->base[2] = p[2];
    return 0;
}

FILE *gos_sized_open(const char *name, unsigned size, unsigned used,
                     unsigned char flags, unsigned char allow_existing)
{
    unsigned char fd;
    struct gos_file_slot *slot;
    gos_file_info info;
    FILE *f;
    unsigned char found;

    if (size == 0 || used > size || !gos_file_name_ok(name)) {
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

    found = (unsigned char)(kReuFindFile(name, &info) == 0);
    if (found && !allow_existing) {
        _seterrno(EEXIST);
        return 0;
    }
    if (!found) {
        if (kReuCreate(name, size) != 0) {
            gos_create_errno();
            return 0;
        }
        if (kReuFindFile(name, &info) != 0) {
            _seterrno(EIO);
            return 0;
        }
    } else if (info.size != size) {
        _seterrno(EINVAL);          /* caller's capacity must match */
        return 0;
    }

    if (gos_record_from(&info, &slot->rec) != 0) {
        _seterrno(EIO);
        return 0;
    }
    f = fdopen((int)fd, "w");
    if (f == 0) {
        return 0;                   /* fdopen set EMFILE */
    }
    slot->pos = 0;
    slot->end = (flags & GOS_FD_APPEND) ? used : slot->rec.size;
    slot->flags = flags;
    return f;
}
