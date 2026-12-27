/* gosfile.h -- internal state for the task-local stdio file hooks.
 *
 * Not a public header: C tasks use the standard <stdio.h>/<fcntl.h> API.
 * The hooks map cc65's POSIX-style fd calls (fds 3..7) onto the GordonOS REU
 * filesystem record calls in fsread.lib/fswrite.lib.
 */
#ifndef GOSFILE_H
#define GOSFILE_H

#include <stdio.h>
#include <gordonos.h>

#define GOS_FILE_SLOTS   5      /* FOPEN_MAX - 3 (fds 3..7) */
#define GOS_FILE_FD_MIN  3
#define GOS_FILE_FD_MAX  7

#define GOS_FD_OPEN      0x01
#define GOS_FD_READ      0x02
#define GOS_FD_WRITE     0x04
#define GOS_FD_APPEND    0x08

struct gos_file_slot {
    gos_file_record rec;       /* 5-byte FS record */
    unsigned pos;              /* current 16-bit file position */
    unsigned end;              /* logical end for GOS_FD_APPEND files */
    unsigned char flags;       /* GOS_FD_* */
};

extern struct gos_file_slot gos_file_slots[GOS_FILE_SLOTS];

/* The console read hook dispatches fds >= 3 through this vector. It stays
 * zero until _open installs the file read handler, so a task that only uses
 * the console (or only printf/puts) does not link the file code. */
typedef int __fastcall__ (*gos_file_read_fn)(int, void *, unsigned);
extern gos_file_read_fn gos_file_read_vec;

/* File handlers: gos_file_read is tail-jumped from _read through the vector;
 * gos_file_write is tail-jumped directly from _write (only a task using the
 * write family links it). */
int __fastcall__ gos_file_read(int fd, void *buf, unsigned count);
int __fastcall__ gos_file_write(int fd, const void *buf, unsigned count);

/* Shared helpers (file_util.c). */
unsigned char gos_file_name_ok(const char *name);
unsigned char gos_file_fd_alloc(void);

/* Path/mutation helpers (file_path_util.c). */
unsigned char gos_path_ok(const char *path);
unsigned char gos_path_has_slash(const char *path);
void gos_path_errno(void);
void gos_delete_errno(void);
void gos_rename_errno(void);

/* Path-aware sized core (file_sized_path_util.c). */
FILE *gos_sized_open_path(const char *path, unsigned size, unsigned used,
                          unsigned char flags, unsigned char allow_existing);

/* Shared sizing core for the fopen_sized* extension wrappers
 * (file_sized_util.c). allow_existing is set for append modes. */
FILE *gos_sized_open(const char *name, unsigned size, unsigned used,
                     unsigned char flags, unsigned char allow_existing);

#endif
