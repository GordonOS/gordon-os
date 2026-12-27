/* gosstdio.h -- GordonOS fixed-size file extensions for <stdio.h>. */
#ifndef GOSSTDIO_H
#define GOSSTDIO_H

#include <stdio.h>

/* Create a new REU file of exactly `size` bytes (1..65535, zero-filled) and
 * return a write-only FILE*. Existing names fail with EEXIST; zero size or
 * an invalid name with EINVAL; no space with ENOSPC. Writes past the fixed
 * size fail with ENOSPC. */
FILE * __fastcall__ fopen_sized(const char *name, unsigned size);

/* The same creation with read+write access (a sized "w+"). The physical file
 * is `size` bytes from creation, so reads of the unwritten tail return zero
 * bytes rather than EOF. Declares both LIB_FSREAD and LIB_FSWRITE. */
FILE * __fastcall__ fopen_sized_rw(const char *name, unsigned size);

/* Fixed-capacity append (write-only). Creates a zero-filled file of `size`
 * bytes if absent, or opens an existing file whose physical size equals
 * `size` (a mismatch fails with EINVAL). `used` is the explicit logical end
 * (0..size): append writes start there and advance it, bounded by `size`;
 * the FS stores only the fixed capacity, so a later reopen must pass the
 * logical length again. Reads/seek-end in the _rw variant use the logical
 * end. No truncate/resize. */
FILE * __fastcall__ fopen_sized_append(const char *name, unsigned size,
                                       unsigned used);

/* Fixed-capacity append with read+write access ("a+"); writes always append
 * at the logical end, reads use the current position up to that end. */
FILE * __fastcall__ fopen_sized_append_rw(const char *name, unsigned size,
                                          unsigned used);

#endif
