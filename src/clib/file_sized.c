/* file_sized.c -- FILE *fopen_sized(const char *name, unsigned size)
 *
 * GordonOS extension for the fixed-size REU filesystem: create a new file
 * of exactly `size` bytes (1..65535), zero-filled by kReuCreate, and return a
 * write-only FILE. It refuses an existing name (EEXIST); use fopen(name, "r+")
 * to overwrite bytes of an existing file within its size. There is no append,
 * truncate or resize.
 */
#include <stdio.h>
#include <errno.h>
#include <gordonos.h>
#include <gosstdio.h>
#include "gosfile.h"

static unsigned char gos_record_for(const char *name, gos_file_record *rec)
{
    gos_file_info info;
    unsigned char *p;

    if (kReuFindFile(name, &info) != 0) {
        return 1;
    }
    rec->size = info.size;
    p = (unsigned char *)&info.offset;
    rec->base[0] = p[0];
    rec->base[1] = p[1];
    rec->base[2] = p[2];
    return 0;
}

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

FILE * __fastcall__ fopen_sized(const char *name, unsigned size)
{
    unsigned char fd;
    struct gos_file_slot *slot;
    FILE *f;

    if (size == 0 || !gos_file_name_ok(name)) {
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

    if (kReuCreate(name, size) != 0) {
        gos_create_errno();
        return 0;
    }
    if (gos_record_for(name, &slot->rec) != 0) {
        _seterrno(EIO);
        return 0;
    }
    f = fdopen((int)fd, "w");
    if (f == 0) {
        return 0;                   /* fdopen set EMFILE */
    }
    slot->pos = 0;
    slot->flags = GOS_FD_OPEN | GOS_FD_WRITE;
    return f;
}
