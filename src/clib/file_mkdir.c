/* file_mkdir.c -- int mkdir(const char *name, ...): dir.lib kDirMkdir. */
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

int mkdir(const char *name, ...)
{
    unsigned slot;

    if (!gos_path_ok(name)) {
        _seterrno(EINVAL);
        return -1;
    }
    if (kDirMkdir(name, &slot) != 0) {
        gos_path_errno();
        return -1;
    }
    return 0;
}
