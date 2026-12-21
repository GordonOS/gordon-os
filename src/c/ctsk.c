/* ctsk.c -- the C .tsk path: its own surface and the loader's argv. */

#include <stdio.h>
#include <gordonos.h>

int main (int argc, char **argv)
{
    int i;

    printf ("ctsk: a C .tsk on its own screen\n");
    printf ("argc=%d\n", argc);
    for (i = 0; i < argc; ++i) {
        printf ("argv[%d]=%s\n", i, argv[i]);
    }
    printf ("ctsk: done - press a key\n");
    kWaitKey ();
    return 0;
}
