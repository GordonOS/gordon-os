/* file_chdir.c -- int chdir(const char *name): dir.lib kDirSetCwd. */
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

int __fastcall__ chdir(const char *name)
{
    if (!gos_path_ok(name)) {
        _seterrno(EINVAL);
        return -1;
    }
    if (kDirSetCwd(name) != 0) {
        gos_path_errno();
        return -1;
    }
    return 0;
}
