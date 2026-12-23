/* grep.c -- search text-file lines: grep <pattern> <file>. */
#include "textutil.h"

static int contains (const char *line, const char *pat)
{
    unsigned i, j;
    for (i = 0; line[i]; ++i) {
        for (j = 0; pat[j] && line[i + j] == pat[j]; ++j)
            ;
        if (!pat[j])
            return 1;
    }
    return 0;
}

int main (int argc, char **argv)
{
    gos_file_record rec;
    unsigned pos = 0, actual, i, lineno = 1;
    unsigned char line[128];
    unsigned len = 0;
    unsigned matches = 0;
    unsigned char c;
    const char *pat, *name;

    if (argc != 3) {
        printf ("usage: grep <pattern> <file>\n");
        return 1;
    }
    pat = argv[1];
    name = argv[2];
    if (!pat[0]) {
        printf ("? empty pattern\n");
        return 1;
    }
    if (!tu_open (name, &rec)) {
        printf ("? not found %s\n", name);
        return 1;
    }
    while ((actual = tu_read (&rec, pos, tu_buf, TU_CHUNK)) != 0) {
        for (i = 0; i < actual; ++i) {
            c = tu_buf[i];
            ++pos;
            if (c == '\r' || c == 0)
                continue;
            if (c == '\n' || len == sizeof (line) - 1) {
                line[len] = 0;
                if (len > 0 && contains ((char *)line, pat)) {
                    printf ("%s:%u: %s\n", name, lineno, (char *)line);
                    ++matches;
                }
                len = 0;
                if (c == '\n')
                    ++lineno;
            } else if (c >= 32 && c < 127) {
                line[len++] = c;
            } else if (c == '\t') {
                line[len++] = ' ';
            }
        }
    }
    if (len) {
        line[len] = 0;
        if (contains ((char *)line, pat)) {
            printf ("%s:%u: %s\n", name, lineno, (char *)line);
            ++matches;
        }
    }
    if (!matches)
        printf ("? no match\n");
    return matches ? 0 : 1;
}
