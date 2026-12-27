/* file_rename.c -- int rename(const char *oldname, const char *newname).
 *
 * Flat bare names use fswrite.lib kReuRename; any path form uses dir.lib
 * kDirRenamePath (cwd/rooted paths, move across directories, duplicate and
 * read-only checks).
 */
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

int __fastcall__ rename(const char *oldname, const char *newname)
{
    if (!gos_path_ok(oldname) || !gos_path_ok(newname)) {
        _seterrno(EINVAL);
        return -1;
    }
    if (gos_path_has_slash(oldname) || gos_path_has_slash(newname)) {
        if (kDirRenamePath(oldname, newname) != 0) {
            gos_path_errno();
            return -1;
        }
        return 0;
    }
    if (!gos_file_name_ok(oldname) || !gos_file_name_ok(newname)) {
        _seterrno(EINVAL);
        return -1;
    }
    if (kReuRename(oldname, newname) != 0) {
        gos_rename_errno();
        return -1;
    }
    return 0;
}
