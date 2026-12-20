/* hello.c -- the first C task: the toolchain's end-to-end proof.
 *
 * A .com on the shell's screen: it prints with cc65's printf (converted to
 * screen codes by the runtime's _write) and returns.
 */

#include <stdio.h>
#include <gordonos.h>

static const char *const names[3] = { "one", "two", "three" };

static unsigned char fib (unsigned char n)
{
    return n < 2 ? n : (unsigned char)(fib (n - 1) + fib (n - 2));
}

int main (void)
{
    unsigned char i;

    printf ("hello from C (%d bytes of %s)\n", 1 + 1, names[2]);
    for (i = 0; i < 10; ++i) {
        printf ("fib(%d) = %d\n", i, fib (i));
    }
    return 0;
}
