/* file_remove.c -- int remove(const char *name): remove a file or empty dir.
 *
 * Resolves the path through dir.lib (kDirOpenPath/kDirSplit), deletes a file
 * through fswrite.lib kReuDelete (by its leaf basename; v1 basenames are
 * globally unique) and removes an empty directory through kDirRmdir.
 */
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

int __fastcall__ remove(const char *name)
{
    gos_file_record rec;
    unsigned parent;
    char leaf[12];

    if (!gos_path_ok(name)) {
        _seterrno(EINVAL);
        return -1;
    }
    if (kDirOpenPath(name, &rec) != 0) {
        if (gos_err == 8) {         /* is a directory: remove if empty */
            if (kDirRmdir(name) == 0) {
                return 0;
            }
            gos_path_errno();
            return -1;
        }
        gos_path_errno();
        return -1;
    }
    if (kDirSplit(name, &parent, leaf) != 0) {
        gos_path_errno();
        return -1;
    }
    if (kReuDelete(leaf) != 0) {
        gos_delete_errno();
        return -1;
    }
    return 0;
}
