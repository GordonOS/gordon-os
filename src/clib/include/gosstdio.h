/* gosstdio.h -- GordonOS fixed-size and path file extensions for <stdio.h>. */
#ifndef GOSSTDIO_H
#define GOSSTDIO_H

#include <stdio.h>

/* --- flat-name fixed-size create/append (no '/' in names) -------------- */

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
 * logical length again. No truncate/resize. */
FILE * __fastcall__ fopen_sized_append(const char *name, unsigned size,
                                       unsigned used);

/* Fixed-capacity append with read+write access ("a+"); writes always append
 * at the logical end, reads use the current position up to that end. */
FILE * __fastcall__ fopen_sized_append_rw(const char *name, unsigned size,
                                          unsigned used);

/* --- path-aware file streams (dir.lib; 1-31 chars, '/' separators) ---- */

/* Open an existing file by path ("r" or "r+" only; optional 'b' accepted).
 * Other modes fail with EINVAL. Uses dir.lib kDirOpenPath (cwd, path.cfg,
 * then flat fallback) and reads/writes through fsread/fswrite. */
FILE * __fastcall__ fopen_path(const char *path, const char *mode);

/* Path-aware direct open of an existing file: O_RDONLY/O_WRONLY/O_RDWR;
 * create/truncate/append flags fail with EINVAL. Returns an fd for
 * read/write/lseek/close, like open(). */
int __fastcall__ open_path(const char *path, int flags);

/* Path-aware fixed-size creates/append, mapping to dir.lib kDirCreatePath /
 * kDirOpenPath. Modes/limits match the flat versions above; paths may
 * contain up to 31 characters with components of 1-11 characters. */
FILE * __fastcall__ fopen_sized_path(const char *path, unsigned size);
FILE * __fastcall__ fopen_sized_rw_path(const char *path, unsigned size);
FILE * __fastcall__ fopen_sized_append_path(const char *path, unsigned size,
                                            unsigned used);
FILE * __fastcall__ fopen_sized_append_rw_path(const char *path,
                                               unsigned size, unsigned used);

#endif
