/* file_sized_path.c -- fopen_sized_path(path, size): write-only create at path. */
#include <stdio.h>
#include <gosstdio.h>
#include "gosfile.h"

FILE * __fastcall__ fopen_sized_path(const char *path, unsigned size)
{
    return gos_sized_open_path(path, size, 0,
                               GOS_FD_OPEN | GOS_FD_WRITE, 0);
}
