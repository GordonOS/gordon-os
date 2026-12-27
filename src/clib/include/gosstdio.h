/* gosstdio.h -- GordonOS fixed-size file extension for <stdio.h>. */
#ifndef GOSSTDIO_H
#define GOSSTDIO_H

#include <stdio.h>

/* Create a new REU file of exactly `size` bytes (1..65535, zero-filled) and
 * return a write-only FILE*. The REU filesystem has no truncate, append or
 * resize, so this is the explicit sized-create operation: an existing name
 * fails with EEXIST (errno), zero size with EINVAL, no space with ENOSPC.
 * Writes past the fixed size fail with ENOSPC. Use fopen(name, "r+") to
 * update an existing file within its size.
 */
FILE * __fastcall__ fopen_sized(const char *name, unsigned size);

#endif
