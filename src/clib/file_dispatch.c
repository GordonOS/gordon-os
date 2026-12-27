/* file_dispatch.c -- zero-initialised vectors for the file hooks. */
#include "gosfile.h"

void (*gos_file_read_vec)(void);
void (*gos_file_write_vec)(void);
