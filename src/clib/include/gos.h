/* gos.h -- the C runtime's own declarations (not generated).
 *
 * gordonos.h holds the kernel bindings the generator writes from
 * src/clib/gos.spec. This header holds what the runtime adds on top of them:
 * the syscall dispatcher, the charset converters, and the instance buffer.
 */

#ifndef GOS_H
#define GOS_H

#include <gordonos.h>

/* A = the syscall number (SYS_*), X = the syscall's own argument.
 * Returns A (and X where the call has a 16-bit result). */
unsigned char __fastcall__ gos_sys (unsigned char n);

/* ASCII <-> screen code, the C64 keyboard's own table (hook.c). The
 * characters with no screen code (space..'?' and the rest of the 96) map to
 * '?'; gos_to_ascii returns 0 for a code it cannot name. */
unsigned char __fastcall__ gos_to_screen (unsigned char c);
unsigned char __fastcall__ gos_to_ascii (unsigned char sc);

/* Pop the keyboard ring for any key, whether or not this task owns kbFocus
 * (command tasks do not). Yields when empty; returns a screen code. */
unsigned char __fastcall__ gos_wait_any_key (void);

/* Non-blocking RUN/STOP check: 1 and drain the ring on $83, else 0. */
unsigned char __fastcall__ gos_poll_break (void);

/* The task's instance buffer (the kernel's dataPtr). */
unsigned char *gos_data (void);

/* Split the command line into argv: gos_argc is the word count and gos_argv
 * points at the array (argv[0] is the task's own name). The same words are
 * also published as __argc/__argv for cc65's runtime symbols. */
extern unsigned int gos_argc;
extern char **gos_argv;
void gos_args (void);

/* Thread children: up to GOS_THREAD_MAX live at once, each with its own
 * 128-byte C software stack. Threads share the task's code pages and globals
 * (no private data/TLS); fn returns normally and the runtime exits the child
 * with SYS_EXIT. Returns a 0..3 handle or -1; join waits and reaps the child,
 * kill stops it early. Join or kill every child before main returns. */
#define GOS_THREAD_MAX 4
int __fastcall__ gos_thread_spawn (void (*fn)(void));
void __fastcall__ gos_thread_join (unsigned char handle);
void __fastcall__ gos_thread_kill (unsigned char handle);

#endif /* GOS_H */
