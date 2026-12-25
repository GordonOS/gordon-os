/* Compiler/codegen benchmark: arrays, structs, pointers and strings. */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>

struct rec {
    unsigned char tag;
    unsigned int value;
    unsigned char name[12];
};

static struct rec table[8];

static unsigned int walk (struct rec *p, unsigned int n)
{
    unsigned int i;
    unsigned int r = 0;

    for (i = 0; i < n; ++i) {
        r += p[i].value;
        r ^= (unsigned int)p[i].tag << 8;
        r += (unsigned int)strlen ((char *)p[i].name);
    }
    return r;
}

int main (void)
{
    unsigned int i;
    unsigned int r = 0;
    unsigned char buf[32];
    char *p;

    for (i = 0; i < 8; ++i) {
        table[i].tag = (unsigned char)(i + 1u);
        table[i].value = i * 123u + 7u;
        strcpy ((char *)table[i].name, "item");
        table[i].name[4] = (unsigned char)('0' + (char)i);
        table[i].name[5] = 0;
    }
    for (i = 0; i < 8; ++i) {
        r += walk (&table[i], 1u);
        memset (buf, (int)(i + 1u), sizeof buf);
        memcpy (buf + 4, table[i].name, 6);
        p = (char *)buf;
        while (*p != 0) {
            r += (unsigned int)*p++;
        }
    }
    r += (unsigned int)atoi ("12345");
    printf ("bench_mem %u\n", r);
    return 0;
}
