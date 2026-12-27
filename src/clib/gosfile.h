/* gosfile.h -- internal state for the task-local stdio file hooks.
 *
 * Not a public header: C tasks use the standard <stdio.h>/<fcntl.h> API.
 * The hooks map cc65's POSIX-style fd calls (fds 3..7) onto the GordonOS REU
 * filesystem record calls in fsread.lib/fswrite.lib.
 */
#ifndef GOSFILE_H
#define GOSFILE_H

#include <gordonos.h>

#define GOS_FILE_SLOTS   5      /* FOPEN_MAX - 3 (fds 3..7) */
#define GOS_FILE_FD_MIN  3
#define GOS_FILE_FD_MAX  7

#define GOS_FD_OPEN      0x01
#define GOS_FD_READ      0x02
#define GOS_FD_WRITE     0x04

struct gos_file_slot {
    gos_file_record rec;       /* 5-byte FS record */
    unsigned pos;              /* current 16-bit file position */
    unsigned char flags;       /* GOS_FD_* */
};

extern struct gos_file_slot gos_file_slots[GOS_FILE_SLOTS];

/* The console read/write hooks dispatch fds >= 3 through these vectors.
 * They stay zero until _open installs the file handlers, so a task that only
 * uses the console (or only printf/puts) does not link the file code. */
extern void (*gos_file_read_vec)(void);
extern void (*gos_file_write_vec)(void);

/* File read handler installed into gos_file_read_vec by _open. */
int __fastcall__ gos_file_read(int fd, void *buf, unsigned count);

#endif
