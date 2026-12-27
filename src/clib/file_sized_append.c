/* file_sized_append.c -- FILE *fopen_sized_append(name, size, used).
 *
 * Fixed-capacity append (write-only): creates a zero-filled file of `size`
 * bytes when absent, or opens an existing one whose size matches; appends
 * start at the explicit logical end `used` and never exceed `size`.
 */
#include <stdio.h>
#include <gosstdio.h>
#include "gosfile.h"

FILE * __fastcall__ fopen_sized_append(const char *name, unsigned size,
                                       unsigned used)
{
    return gos_sized_open(name, size, used,
                          GOS_FD_OPEN | GOS_FD_WRITE | GOS_FD_APPEND, 1);
}
