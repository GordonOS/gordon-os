/* start.c -- what a C task does before and after main.
 *
 * A .com shares the shell's screen (the parent slot, as every command task
 * does) and locks it for the run; a .tsk allocates its own surface and
 * displays it. GOS_COM is the build's choice from the manifest's `kind`.
 *
 * The runtime calls main itself. Without GOS_ARGS main is called as
 * main(void) and the argv splitter is not linked. With GOS_ARGS (the
 * manifest's "args": true) gos_args builds argv: argv[0] is the task's own
 * name, argv[1..] the space-split arguments.
 */

#include <gos.h>

#define taskParent  ((volatile unsigned char *)0x4119)  /* src/tasks/kernel-data.inc */

#ifdef GOS_ARGS
extern unsigned int gos_argc;
extern char **gos_argv;
extern int __cdecl__ main (int argc, char **argv);
#else
extern int main (void);
#endif

static unsigned char locked;

unsigned char *gos_data (void)
{
    return *(unsigned char * volatile *)0xF1;           /* dataPtr */
}

void gos_start (void)
{
    unsigned char slot = gos_sys (SYS_GETTID);

#ifdef GOS_COM
    if (kShareScreen (taskParent[slot]) == 0) {
        kLockScreen ();
        locked = 1;
    }
#else
    if (kAllocScreen (0, 0x0b, 0, 0, 0) == 0) {
        kDisableCursor ();
        kSwitchView (slot);
    }
#endif
#ifdef GOS_ARGS
    gos_args ();
    main ((int)gos_argc, gos_argv);
#else
    main ();
#endif
}

void gos_finish (void)
{
    if (locked) {
        kUnlockScreen ();
        locked = 0;
    }
}
