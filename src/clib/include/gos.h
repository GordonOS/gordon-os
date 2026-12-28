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
 * (no private data/TLS), and the C library is not thread-safe: lock shared
 * stdio/malloc state with a semaphore or keep it on the parent. fn returns
 * normally and the runtime exits the child with SYS_EXIT. Returns a 0..3
 * handle or -1; join waits and reaps the child, kill stops it early. Join
 * or kill every child before main returns.
 *
 * gos_thread_spawn_arg passes one pointer argument (in A/X) to an int
 * function; gos_thread_join returns that 16-bit result. gos_thread_spawn
 * children have no argument and join returns 0 for them. gos_thread_self
 * returns the calling child's handle (0..3), or -1 in the parent. */
#define GOS_THREAD_MAX 4
int __fastcall__ gos_thread_spawn (void (*fn)(void));
int __fastcall__ gos_thread_spawn_arg (int (*fn)(void *), void *arg);
int __fastcall__ gos_thread_join (unsigned char handle);
void __fastcall__ gos_thread_kill (unsigned char handle);
int __fastcall__ gos_thread_self (void);

/* Counting semaphores over syscalls 10/11. Indices 1..3 are for tasks;
 * index 0 is the kernel's screen lock and gos_sem_* ignores it. Initialise
 * a semaphore before any child that uses it can run (a plain atomic store
 * to the published semCount byte). gos_sem_wait yields inside the kernel
 * until a slot is available; there is no timeout or try-wait. */
#define GOS_SEM_MAX 4
void __fastcall__ gos_sem_init (unsigned char index, unsigned char count);
void __fastcall__ gos_sem_wait (unsigned char index);
void __fastcall__ gos_sem_signal (unsigned char index);

/* Cooperative ipc.lib channel ownership over kIpcPost control sub-ops.
 * code: 0..3 = byte channels, 4..7 = block channels (IPC_CH_BYTE/BLOCK).
 * role: IPC_ROLE_PRODUCER / IPC_ROLE_CONSUMER (or IPC_ROLE_ALL on release).
 * Return 0 on success, 1 refused; ipc_owner fills owners[0]=producer,
 * owners[1]=consumer ($FF = unclaimed). Claims are cooperative: release
 * before exit; a partner may force-release with IPC_ROLE_ALL after a peer
 * is gone. See docs/lib-ipc.md. */
unsigned char __fastcall__ ipc_claim (unsigned char code, unsigned char role);
unsigned char __fastcall__ ipc_release (unsigned char code, unsigned char role);
unsigned char __fastcall__ ipc_owner (unsigned char code, unsigned char *owners);

#endif /* GOS_H */
