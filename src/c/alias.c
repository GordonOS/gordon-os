/* alias.c -- edit shell.cfg aliases: alias | alias name=value */
#include <stdio.h>
#include <gordonos.h>
#include <gos.h>

#define FLEN 79
static char buf[FLEN + 1];
static char out[FLEN + 1];
static char lines[4][16];
static char argbuf[48];

static int sp (char c) { return c == ' ' || c == '\t' || c == '\r' || c == '\n'; }

static int read_cfg (gos_file_record *rec)
{
    unsigned actual = 0;
    unsigned i;
    if (kReuOpen ("shell.cfg", rec))
        return 0;
    if (kReuReadAt (rec, 0, FLEN, buf, &actual))
        return 0;
    for (i = actual; i < FLEN; ++i)
        buf[i] = '\n';
    buf[FLEN] = 0;
    return 1;
}

static int collect (void)
{
    unsigned i = 0;
    int n = 0;
    while (i < FLEN && n < 4) {
        unsigned start, len, j;
        while (i < FLEN && (buf[i] == '\n' || buf[i] == '\r'))
            ++i;
        start = i;
        while (i < FLEN && buf[i] != '\n' && buf[i] != '\r')
            ++i;
        len = i - start;
        while (len && sp (buf[start + len - 1]))
            --len;
        while (len && sp (buf[start]))
            ++start, --len;
        if (len && buf[start] != '#' && len < 16) {
            for (j = 0; j < len; ++j)
                lines[n][j] = buf[start + j];
            lines[n][len] = 0;
            ++n;
        }
    }
    return n;
}

static int match (const char *line, const char *name, unsigned nlen)
{
    unsigned i;
    for (i = 0; i < nlen; ++i)
        if (line[i] != name[i])
            return 0;
    return line[nlen] == '=';
}

static void print_line (const char *s)
{
    printf ("%s\n", s);
}

int main (int argc, char **argv)
{
    gos_file_record rec;
    int n, i, k;

    if (!read_cfg (&rec)) {
        printf ("? no shell.cfg\n");
        return 1;
    }
    n = collect ();
    if (argc < 2) {
        for (i = 0; i < n; ++i)
            print_line (lines[i]);
        return 0;
    }
    k = 0;
    for (i = 1; i < argc; ++i) {
        if (i > 1 && k < (int)sizeof (argbuf) - 1)
            argbuf[k++] = ' ';
        for (; argv[i][0] && k < (int)sizeof (argbuf) - 1; ++argv[i])
            argbuf[k++] = argv[i][0];
    }
    argbuf[k] = 0;
    {
        char *s = argbuf;
        unsigned nlen = 0, vlen, j;
        char name[4], value[12], newline[16];
        while (sp (*s)) ++s;
        while (s[nlen] && s[nlen] != '=' && !sp (s[nlen])) ++nlen;
        if (!nlen || nlen > 3) {
            printf ("? alias name=value\n");
            return 1;
        }
        for (j = 0; j < nlen; ++j) name[j] = s[j];
        name[nlen] = 0;
        s += nlen;
        if (*s == '=') ++s;
        while (sp (*s)) ++s;
        vlen = 0;
        while (s[vlen] && s[vlen] != '\n') ++vlen;
        while (vlen && sp (s[vlen - 1])) --vlen;
        if (!vlen || vlen > 11) {
            printf ("? alias name=value\n");
            return 1;
        }
        for (j = 0; j < vlen; ++j) value[j] = s[j];
        value[vlen] = 0;
        k = 0;
        for (j = 0; j < nlen; ++j) newline[k++] = name[j];
        newline[k++] = '=';
        for (j = 0; j < vlen; ++j) newline[k++] = value[j];
        newline[k] = 0;
        for (i = 0; i < n && !match (lines[i], name, nlen); ++i)
            ;
        if (i < n) {
            for (j = 0; j <= (unsigned)k; ++j) lines[i][j] = newline[j];
        } else if (n < 4) {
            for (j = 0; j <= (unsigned)k; ++j) lines[n][j] = newline[j];
            ++n;
        } else {
            printf ("? alias full\n");
            return 1;
        }
        k = 0;
        for (i = 0; i < n; ++i) {
            for (j = 0; lines[i][j]; ++j) {
                if (k >= FLEN - 1) { printf ("? alias full\n"); return 1; }
                out[k++] = lines[i][j];
            }
            if (k >= FLEN) { printf ("? alias full\n"); return 1; }
            out[k++] = '\n';
        }
        while (k < FLEN) out[k++] = '\n';
        if (kReuWriteAt (&rec, 0, FLEN, out)) {
            printf ("? alias write\n");
            return 1;
        }
    }
    return 0;
}
