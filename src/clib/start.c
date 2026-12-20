/* start.c -- what a C task does before and after main.
 *
 * A .com shares the shell's screen (the parent slot, as every command task
 * does) and locks it for the run; a .tsk allocates its own surface and
 * displays it. GOS_COM is the build's choice from the manifest's `kind`.
 *
 * The command line becomes argv (none.lib's callmain pushes _argc/_argv for
 * main): argv[0] is the task's own name, argv[1..] the arguments.
 */

#include <gos.h>

#define taskParent  ((volatile unsigned char *)0x4119)  /* src/tasks/kernel-data.inc */
#define cmdArgsBuf  ((volatile unsigned char *)0x4276)  /* the shell's argument text */

#define ARGBUF 80

static char argbuf[ARGBUF];
static char *argv_table[16];
static unsigned char locked;

/* none.lib's callmain.o defines them and pushes them for main. The asm symbols
 * are __argc/__argv, which in C are _argc/_argv: cc65 adds one leading
 * underscore, so a C name with two would look for ___argc instead. */
extern int _argc;
extern char **_argv;

unsigned char *gos_data (void)
{
    return *(unsigned char * volatile *)0xF1;           /* dataPtr */
}

void gos_args (void)
{
    const unsigned char *src;
    unsigned char *dst = (unsigned char *)argbuf;
    unsigned char n = 0;
    unsigned char i;
    const char *name;

#ifdef GOS_COM
    src = (const unsigned char *)cmdArgsBuf;            /* .com: the shell's copy */
#else
    src = gos_data();                                   /* .tsk: the loader's copy */
#endif

    /* the task's own name first: the header's, in screen codes */
    name = kGetTaskName (gos_sys (SYS_GETTID));
    while (name && *name && n < 12) {
        argbuf[n++] = (char)gos_to_ascii ((unsigned char)*name++);
    }
    argbuf[n++] = ' ';
    while (*src && n < ARGBUF - 1) {
        unsigned char c = *src++;
        if (c != 0x20) {
            c = gos_to_ascii (c);
        }
        argbuf[n++] = (char)c;
    }
    argbuf[n] = 0;

    /* split on spaces */
    _argc = 0;
    for (i = 0; i < 15 && *dst; ++i) {
        while (*dst == ' ') {
            ++dst;
        }
        if (*dst == 0) {
            break;
        }
        argv_table[_argc++] = (char *)dst;
        while (*dst && *dst != ' ') {
            ++dst;
        }
        if (*dst) {
            *dst++ = 0;
        }
    }
    argv_table[_argc] = 0;
    _argv = argv_table;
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
        kSwitchView (slot);
    }
#endif
    gos_args ();
}

void gos_finish (void)
{
    if (locked) {
        kUnlockScreen ();
        locked = 0;
    }
}
