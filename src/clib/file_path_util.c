/* file_path_util.c -- shared path validation and errno mapping for the
 * dir.lib-backed file/mutation extensions. Paths are ASCII, 1..31 chars,
 * with '/' separators and 1..11 char components (dir.lib checks components).
 */
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

unsigned char gos_path_ok(const char *path)
{
    unsigned char n = 0;
    if (path == 0) {
        return 0;
    }
    while (*path) {
        if (++n > 31) {
            return 0;
        }
        ++path;
    }
    return n != 0;
}

unsigned char gos_path_has_slash(const char *path)
{
    while (*path) {
        if (*path == '/') {
            return 1;
        }
        ++path;
    }
    return 0;
}

/* dir.lib detail codes (kArg+6) to errno. */
void gos_path_errno(void)
{
    switch (gos_err) {
    case 0:
        _seterrno(EINVAL);
        break;
    case 1:
        _seterrno(ENOENT);
        break;
    case 2:
        _seterrno(EEXIST);
        break;
    case 3:
    case 4:
        _seterrno(EBUSY);
        break;
    case 5:
    case 9:
        _seterrno(ENOSPC);
        break;
    case 6:
        _seterrno(EIO);
        break;
    case 7:
        _seterrno(EACCES);
        break;
    case 8:
        _seterrno(EINVAL);
        break;
    case 10:
        _seterrno(EINVAL);
        break;
    default:
        _seterrno(EIO);
        break;
    }
}

/* fswrite.lib kReuDelete / kReuRename detail codes differ from dir.lib. */
void gos_delete_errno(void)
{
    switch (gos_err) {
    case 0:
        _seterrno(ENOENT);
        break;
    case 6:
        _seterrno(EIO);
        break;
    case 8:
        _seterrno(EACCES);
        break;
    default:
        _seterrno(EIO);
        break;
    }
}

void gos_rename_errno(void)
{
    switch (gos_err) {
    case 0:
        _seterrno(ENOENT);
        break;
    case 1:
        _seterrno(EEXIST);
        break;
    case 2:
        _seterrno(EINVAL);
        break;
    case 8:
        _seterrno(EACCES);
        break;
    default:
        _seterrno(EIO);
        break;
    }
}
