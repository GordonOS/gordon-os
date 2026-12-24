/* Compiler/codegen benchmark: calls, recursion, locals and arguments. */
#include <stdio.h>

static unsigned int leaf (unsigned int x, unsigned int y, unsigned int z)
{
    unsigned int t = x + y;
    t ^= z;
    return (t << 1) | (t >> 15);
}

static unsigned int level (unsigned int n, unsigned int a, unsigned int b)
{
    unsigned int i;
    unsigned int r = a;

    for (i = 0; i < 8; ++i) {
        r += leaf (r, a + i, b ^ i);
        if ((i & 1u) != 0u) {
            r -= leaf (b, r, a);
        }
    }
    return r;
}

static unsigned int fib (unsigned int n)
{
    if (n < 2u) {
        return n;
    }
    return fib (n - 1u) + fib (n - 2u);
}

int main (void)
{
    unsigned int acc = 0;
    unsigned int i;

    for (i = 1; i <= 20; ++i) {
        acc += level (i, i * 3u, i * 5u);
    }
    acc += fib (10u);
    printf ("bench_calls %u\n", acc);
    return 0;
}
