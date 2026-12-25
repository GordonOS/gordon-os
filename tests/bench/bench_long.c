/* Compiler/codegen benchmark: 32-bit signed/unsigned long arithmetic. */
#include <stdio.h>

static unsigned long mix (unsigned long a, unsigned long b)
{
    unsigned long r = 0x12345678UL;
    int i;

    for (i = 0; i < 12; ++i) {
        r += a;
        r ^= (b << 5) | (a >> 3);
        r -= a / 7UL;
        r += b % 13UL;
        if ((r & 0x100UL) != 0UL) {
            r = (r >> 2) + a;
        } else {
            r = (r << 1) ^ b;
        }
    }
    return r;
}

int main (void)
{
    unsigned long acc = 0;
    unsigned int i;

    for (i = 1; i <= 15; ++i) {
        acc += mix ((unsigned long)i * 12345UL, (unsigned long)i * 54321UL);
    }
    printf ("bench_long %u\n", (unsigned)(acc & 0xFFFFUL));
    return 0;
}
