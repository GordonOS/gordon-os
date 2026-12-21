/* hello.c -- the C toolchain's end-to-end proof.
 *
 * A .com on the shell's screen: printf (cc65's own), argv, and a malloc'd
 * block. Reading a line is cgets.c's job.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <gordonos.h>

static const char *const names[3] = { "one", "two", "three" };

static unsigned char fib (unsigned char n)
{
    return n < 2 ? n : (unsigned char)(fib (n - 1) + fib (n - 2));
}

int main (int argc, char **argv)
{
    unsigned char i;
    int k;
    char *buf;

    printf ("hello from C (%d bytes of %s)\n", 1 + 1, names[2]);
    for (i = 0; i < 10; ++i) {
        printf ("fib(%d) = %d\n", i, fib (i));
    }

    printf ("argc=%d", argc);
    for (k = 0; k < argc; ++k) {
        printf (" [%s]", argv[k]);
    }
    kNewline ();

    buf = malloc (300);                 /* two pool pages */
    if (buf != 0) {
        strcpy (buf, "malloc'd 300 bytes");
        printf ("%s\n", buf);
        free (buf);
    } else {
        printf ("malloc failed\n");
    }
    return 0;
}
