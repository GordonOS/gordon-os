/* start.c -- what a C task does before and after main.
 *
 * A .com shares the shell's screen (the parent slot, as every command task
 * does) and locks it for the run; a .tsk allocates its own surface and
 * displays it. GOS_COM is the build's choice from the manifest's `kind`.
 */

#include <gordonos.h>

#define taskParent ((volatile unsigned char *)0x4119)   /* src/tasks/kernel-data.inc */

unsigned char __fastcall__ gos_sys (unsigned char n);

static unsigned char locked;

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
        kSwitchView (slot);
    }
#endif
}

void gos_finish (void)
{
    if (locked) {
        kUnlockScreen ();
        locked = 0;
    }
}
