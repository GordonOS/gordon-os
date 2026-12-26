/* Compiler/codegen benchmark: text conversion, strings and small buffers. */
#include <stdio.h>
#include <string.h>

static char buf[64];

static unsigned int hash_text (const char *s)
{
    unsigned int h = 5381u;
    while (*s) {
        h = (h << 5) + h + (unsigned char)*s;
        ++s;
    }
    return h;
}

static char *put_uint (unsigned int v, char *p)
{
    char tmp[12];
    unsigned int n = 0;
    do {
        tmp[n++] = (char)('0' + v % 10u);
        v /= 10u;
    } while (v != 0u);
    while (n != 0u) {
        *p++ = tmp[--n];
    }
    *p = 0;
    return p;
}

int main (void)
{
    unsigned int acc = 0;
    unsigned int i;

    for (i = 0; i < 50u; ++i) {
        char *p = buf;
        p = put_uint (i * 37u + 11u, p);
        *p++ = ':';
        put_uint (i * 101u + 7u, p);
        if (strlen (buf) == 0u) return 1;
        if (strcmp (buf, buf) != 0) return 2;
        acc = (acc << 1) ^ hash_text (buf);
    }
    printf ("bench_text %u\n", acc);
    return 0;
}
