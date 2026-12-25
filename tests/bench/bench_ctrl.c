/* Compiler/codegen benchmark: switch, comparisons, loops and branches. */
#include <stdio.h>

static unsigned int classify (unsigned int v)
{
    unsigned int r = 0;
    unsigned int i;

    for (i = 0; i < 16; ++i) {
        switch ((v + i) & 7u) {
        case 0: r += 3; break;
        case 1: r ^= 0x11; break;
        case 2: r -= 5; break;
        case 3: r += r >> 2; break;
        case 4: r ^= v; break;
        case 5: r += i * 7; break;
        case 6: r -= i; break;
        default: r = (r << 1) + 1; break;
        }
        if (r == 0) {
            r = v | 1u;
        } else if (r < 16u) {
            r += 7u;
        } else if (r > 60000u) {
            r -= 5u;
        }
    }
    return r;
}

int main (void)
{
    unsigned int acc = 0;
    unsigned int i = 0;

    while (i < 60u) {
        acc += classify (i * 37u + 11u);
        if ((i % 9u) == 0u) {
            acc ^= classify (acc);
        } else {
            acc += 1u;
        }
        ++i;
    }
    printf ("bench_ctrl %u\n", acc);
    return 0;
}
