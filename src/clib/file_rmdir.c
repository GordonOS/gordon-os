/* file_rmdir.c -- int rmdir(const char *name): dir.lib kDirRmdir. */
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

int __fastcall__ rmdir(const char *name)
{
    if (!gos_path_ok(name)) {
        _seterrno(EINVAL);
        return -1;
    }
    if (kDirRmdir(name) != 0) {
        gos_path_errno();
        return -1;
    }
    return 0;
}
