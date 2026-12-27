/* file_sized_append_path.c -- fopen_sized_append_path(path, size, used). */
#include <stdio.h>
#include <gosstdio.h>
#include "gosfile.h"

FILE * __fastcall__ fopen_sized_append_path(const char *path, unsigned size,
                                            unsigned used)
{
    return gos_sized_open_path(path, size, used,
                               GOS_FD_OPEN | GOS_FD_WRITE | GOS_FD_APPEND, 1);
}
