/* file_util.c -- shared name/fd helpers for the stdio file hooks. */
#include "gosfile.h"

unsigned char gos_file_name_ok(const char *name)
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

unsigned char gos_file_fd_alloc(void)
{
    unsigned char i;
    for (i = 0; i < GOS_FILE_SLOTS; ++i) {
        if ((gos_file_slots[i].flags & GOS_FD_OPEN) == 0) {
            return (unsigned char)(GOS_FILE_FD_MIN + i);
        }
    }
    return 0;
}
