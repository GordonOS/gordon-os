/* c_malloc_probe.c -- C task exercising the slab suballocator.
 *
 * Compiled and run by tests/py65/c_malloc.py with the kernel served from
 * Python: the script checks the printed pointers, the number of kMalloc calls
 * (one page only when a request no longer fits), and which frees reach kFree.
 */
#include <stdio.h>
#include <stdlib.h>

static unsigned char all_bytes(const unsigned char *p, unsigned char n, unsigned char v)
{
    unsigned char i;
    for (i = 0; i < n; ++i)
        if (p[i] != v)
            return 0;
    return 1;
}

static void fill(unsigned char *p, unsigned char n, unsigned char v)
{
    unsigned char i;
    for (i = 0; i < n; ++i)
        p[i] = v;
}

int main(void)
{
    unsigned char *a, *b, *c, *e, *d, *f, *g, *h, *big, *z, *t1, *t2;
    unsigned char data = 1;

    z = malloc(0);
    printf("z=%04X\n", (unsigned)z);

    t1 = malloc(1);
    t2 = malloc(1);
    if (t1 == 0 || t2 == 0) {
        printf("tiny failed\n");
        return 1;
    }
    *t1 = 0xA1;
    *t2 = 0xB2;
    data &= (*t1 == 0xA1 && *t2 == 0xB2);
    printf("tiny t1=%04X t2=%04X\n", (unsigned)t1, (unsigned)t2);
    free(t2);
    free(t1);

    a = malloc(10);
    b = malloc(20);
    c = malloc(50);
    e = malloc(150);
    if (a == 0 || b == 0 || c == 0 || e == 0) {
        printf("alloc failed\n");
        return 1;
    }
    fill(a, 10, 0x11);
    fill(b, 20, 0x22);
    fill(c, 50, 0x33);
    fill(e, 150, 0x44);
    data &= all_bytes(a, 10, 0x11);
    data &= all_bytes(b, 20, 0x22);
    data &= all_bytes(c, 50, 0x33);
    data &= all_bytes(e, 150, 0x44);
    printf("small a=%04X b=%04X c=%04X e=%04X same=%u\n",
           (unsigned)a, (unsigned)b, (unsigned)c, (unsigned)e,
           (unsigned)(((unsigned)a & 0xFF00) == ((unsigned)b & 0xFF00) &&
                      ((unsigned)a & 0xFF00) == ((unsigned)c & 0xFF00) &&
                      ((unsigned)a & 0xFF00) == ((unsigned)e & 0xFF00)));

    free(b);
    d = malloc(8);
    if (d == 0) {
        printf("reuse failed\n");
        return 1;
    }
    fill(d, 8, 0x55);
    data &= all_bytes(d, 8, 0x55);
    printf("reuse b=%04X d=%04X r=%u\n", (unsigned)b, (unsigned)d,
           (unsigned)(b == d));

    free(a);
    free(c);
    free(d);
    free(e);

    f = malloc(250);
    g = malloc(253);
    h = malloc(254);
    big = malloc(600);
    if (f == 0 || g == 0 || h == 0 || big == 0) {
        printf("large failed\n");
        return 1;
    }
    fill(f, 250, 0x66);
    fill(g, 253, 0x77);
    fill(h, 254, 0x88);
    fill(big, 200, 0x99);
    data &= all_bytes(f, 250, 0x66);
    data &= all_bytes(g, 253, 0x77);
    data &= all_bytes(h, 254, 0x88);
    data &= all_bytes(big, 200, 0x99);
    printf("large f=%04X g=%04X h=%04X big=%04X\n",
           (unsigned)f, (unsigned)g, (unsigned)h, (unsigned)big);

    free(f);
    free(g);
    free(h);
    free(big);
    free(0);
    printf("data=%u\n", (unsigned)data);
    return 0;
}
