/* file_getcwd.c -- char *getcwd(char *buf, size_t size).
 *
 * dir.lib kDirGetCwd gives the task's cwd slot; the path is built by walking
 * parent links with fsread.lib kReuDirEntry. Root is "/"; nested directories
 * are "/a/b"; the 31-character dir.lib path limit is enforced.
 */
#include <errno.h>
#include <gordonos.h>
#include "gosfile.h"

static char gos_cwd_names[16][12];

char * __fastcall__ getcwd(char *buf, unsigned size)
{
    unsigned slot;
    unsigned parent;
    gos_dir_entry ent;
    unsigned char count;
    unsigned char i;
    unsigned pos;
    char *p;

    if (buf == 0 || size == 0) {
        _seterrno(EINVAL);
        return 0;
    }
    if (kDirGetCwd(&slot) != 0) {
        gos_path_errno();
        return 0;
    }
    count = 0;
    while (slot != 0) {
        if (count >= 16) {
            _seterrno(ERANGE);
            return 0;
        }
        if (kReuDirEntry(slot, gos_cwd_names[count], &ent) != 0) {
            gos_path_errno();
            return 0;
        }
        parent = ent.parent;
        ++count;
        slot = parent;
    }
    if (size < 2) {
        _seterrno(ERANGE);
        return 0;
    }
    pos = 0;
    buf[pos++] = '/';
    for (i = count; i > 0; --i) {
        if (i != count) {
            if (pos + 1 >= size || pos >= 31) {
                _seterrno(ERANGE);
                return 0;
            }
            buf[pos++] = '/';
        }
        p = gos_cwd_names[i - 1];
        while (*p) {
            if (pos + 1 >= size || pos >= 31) {
                _seterrno(ERANGE);
                return 0;
            }
            buf[pos++] = *p++;
        }
    }
    buf[pos] = 0;
    return buf;
}
