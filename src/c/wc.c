/* wc.c -- count lines, words and bytes: wc <file>. */
#include "textutil.h"

static int space (unsigned char c)
{
    return c == ' ' || c == '\t' || c == '\r' || c == '\n' || c == 0;
}

int main (int argc, char **argv)
{
    gos_file_record rec;
    unsigned pos = 0, actual, i;
    unsigned lines = 0, words = 0, bytes = 0;
    unsigned char inword = 0, c;

    if (argc < 2) {
        printf ("usage: wc <file>\n");
        return 1;
    }
    if (!tu_open (argv[1], &rec)) {
        printf ("? not found %s\n", argv[1]);
        return 1;
    }
    while ((actual = tu_read (&rec, pos, tu_buf, TU_CHUNK)) != 0) {
        for (i = 0; i < actual; ++i) {
            c = tu_buf[i];
            ++pos;
            ++bytes;
            if (c == '\n')
                ++lines;
            if (space (c)) {
                inword = 0;
            } else if (!inword) {
                inword = 1;
                ++words;
            }
        }
    }
    printf ("%u %u %u %s\n", lines, words, bytes, argv[1]);
    return 0;
}
