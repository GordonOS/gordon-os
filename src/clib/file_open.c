/* file_open.c -- int open(const char *name, int flags, ...)
 *
 * Phase 1: read-only flat names over fsread.lib. Write/create flags are
 * rejected until the fixed-size write API exists.
 */
#include <fcntl.h>
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

static unsigned char gos_name_ok(const char *name)
{
    unsigned char n = 0;
    if (name == 0) {
        return 0;
    }
    while (*name) {
        if (*name == '/') {
            return 0;               /* path support is a later phase */
        }
        ++n;
        if (n > 11) {
            return 0;
        }
        ++name;
    }
    return n != 0;
}

static unsigned char gos_fd_alloc(void)
{
    unsigned char i;
    for (i = 0; i < GOS_FILE_SLOTS; ++i) {
        if ((gos_file_slots[i].flags & GOS_FD_OPEN) == 0) {
            return (unsigned char)(GOS_FILE_FD_MIN + i);
        }
    }
    return 0;
}

int open(const char *name, int flags, ...)
{
    unsigned char fd;
    struct gos_file_slot *slot;

    if (flags != O_RDONLY) {
        _seterrno(EINVAL);          /* writable modes are Phase 2 */
        return -1;
    }
    if (!gos_name_ok(name)) {
        _seterrno(EINVAL);
        return -1;
    }

    fd = gos_fd_alloc();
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
    slot->flags = GOS_FD_OPEN | GOS_FD_READ;
    gos_file_read_vec = gos_file_read;
    return (int)fd;
}
