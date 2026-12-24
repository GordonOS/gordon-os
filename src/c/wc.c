/* wc.c -- count lines, words and bytes: wc <file>. */
#include "textutil.h"

static int space (unsigned char c)
{
    return c == ' ' || c == '\t' || c == '\r' || c == '\n' || c == 0;
}

int main (int argc, char **argv)
{
    tu_text ts;
    unsigned lines = 0, words = 0, bytes;
    unsigned char inword = 0, c;
    int ci;

    if (argc < 2) {
        printf ("usage: wc <file>\n");
        return 1;
    }
    if (!tu_text_open (argv[1], &ts)) {
        printf ("? not found %s\n", argv[1]);
        return 1;
    }
    bytes = ts.rec.size;
    while ((ci = tu_text_getc (&ts)) >= 0) {
        c = (unsigned char)ci;
        if (c == '\n')
            ++lines;
        if (space (c)) {
            inword = 0;
        } else if (!inword) {
            inword = 1;
            ++words;
        }
    }
    printf ("%u %u %u %s\n", lines, words, bytes, argv[1]);
    return 0;
}
