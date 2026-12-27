/* file_sized_rw_path.c -- fopen_sized_rw_path(path, size): sized w+ at path. */
#include <stdio.h>
#include <gosstdio.h>
#include "gosfile.h"

FILE * __fastcall__ fopen_sized_rw_path(const char *path, unsigned size)
{
    FILE *f = gos_sized_open_path(path, size, 0,
                                  GOS_FD_OPEN | GOS_FD_READ | GOS_FD_WRITE, 0);
    if (f != 0) {
        gos_file_read_vec = gos_file_read;
    }
    return f;
}
