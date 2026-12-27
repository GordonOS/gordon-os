/* file_sized_append_rw_path.c -- fopen_sized_append_rw_path(path, size, used). */
#include <stdio.h>
#include <gosstdio.h>
#include "gosfile.h"

FILE * __fastcall__ fopen_sized_append_rw_path(const char *path,
                                               unsigned size, unsigned used)
{
    FILE *f = gos_sized_open_path(path, size, used,
                                  GOS_FD_OPEN | GOS_FD_READ | GOS_FD_WRITE |
                                  GOS_FD_APPEND, 1);
    if (f != 0) {
        gos_file_read_vec = gos_file_read;
    }
    return f;
}
