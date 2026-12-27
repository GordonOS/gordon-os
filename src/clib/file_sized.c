/* file_sized.c -- FILE *fopen_sized(const char *name, unsigned size)
 *
 * Create a new zero-filled fixed-size file (1..65535 bytes) and return a
 * write-only FILE. Existing names fail with EEXIST. Use fopen_sized_rw for
 * read/write, fopen(name, "r+") for in-place updates, or the append wrappers
 * for fixed-capacity append with an explicit logical length.
 */
#include <stdio.h>
#include <gosstdio.h>
#include "gosfile.h"

FILE * __fastcall__ fopen_sized(const char *name, unsigned size)
{
    return gos_sized_open(name, size, 0, GOS_FD_OPEN | GOS_FD_WRITE, 0);
}
