/* Compiler/codegen benchmark: scalar int arithmetic, branches and loops. */
#include <stdio.h>

static unsigned int step (unsigned int a, unsigned int b)
{
    unsigned int r = 0x1234u;
    int i;

    for (i = 0; i < 24; ++i) {
        r += a;
        r ^= (b << 3) | (a >> 2);
        r -= a / 3u;
        r += b % 7u;
        r ^= (unsigned int)((int)a * (int)b + (int)r);
        if ((r & 1u) != 0u) {
            r = (r >> 1) ^ 0x5A5Au;
        } else {
            r = (r << 1) + b;
        }
    }
    return r;
}

int main (void)
{
    unsigned int acc = 0;
    unsigned int i;

    for (i = 1; i <= 40; ++i) {
        acc += step (i * 17u, i * 23u);
    }
    printf ("bench_int %u\n", acc);
    return 0;
}
