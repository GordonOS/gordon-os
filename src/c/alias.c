/* alias.c -- edit shell.cfg aliases: alias | alias name=value */
#include <stdio.h>
#include <gordonos.h>
#include <gos.h>

#define FLEN 64
static char buf[FLEN + 1];
static char out[FLEN + 1];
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

static int same_name (const char *line, unsigned len, const char *name, unsigned nlen)
{
    unsigned i;
    if (len <= nlen || line[nlen] != '=')
        return 0;
    for (i = 0; i < nlen; ++i)
        if (line[i] != name[i])
            return 0;
    return 1;
}

static int append_line (int olen, const char *s, unsigned len)
{
    unsigned j;
    if (olen + (int)len + 1 > FLEN - 1)
        return -1;
    for (j = 0; j < len; ++j)
        out[olen++] = s[j];
    out[olen++] = '\n';
    return olen;
}

int main (int argc, char **argv)
{
    gos_file_record rec;
    unsigned i, j, k;

    if (!read_cfg (&rec)) {
        printf ("? no shell.cfg\n");
        return 1;
    }
    if (argc < 2) {
        i = 0;
        while (i < FLEN) {
            unsigned start, len;
            while (i < FLEN && (buf[i] == '\n' || buf[i] == '\r'))
                ++i;
            start = i;
            while (i < FLEN && buf[i] != '\n' && buf[i] != '\r')
                ++i;
            len = i - start;
            while (len && sp (buf[start + len - 1])) --len;
            while (len && sp (buf[start])) ++start, --len;
            if (!len || buf[start] == '#')
                continue;
            for (j = 0; j < len; ++j)
                printf ("%c", buf[start + j]);
            printf ("\n");
        }
        return 0;
    }
    k = 0;
    for (i = 1; i < (unsigned)argc; ++i) {
        if (i > 1 && k < sizeof (argbuf) - 1)
            argbuf[k++] = ' ';
        for (j = 0; argv[i][j] && k < sizeof (argbuf) - 1; ++j)
            argbuf[k++] = argv[i][j];
    }
    argbuf[k] = 0;
    {
        char *s = argbuf;
        unsigned nlen = 0, vlen;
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

        {
            int olen = 0, found = 0;
            i = 0;
            while (i < FLEN) {
                unsigned start, len;
                while (i < FLEN && (buf[i] == '\n' || buf[i] == '\r'))
                    ++i;
                if (i >= FLEN) break;
                start = i;
                while (i < FLEN && buf[i] != '\n' && buf[i] != '\r')
                    ++i;
                len = i - start;
                while (len && sp (buf[start + len - 1])) --len;
                while (len && sp (buf[start])) ++start, --len;
                if (!len || buf[start] == '#')
                    continue;
                if (same_name (buf + start, len, name, nlen)) {
                    if (found)
                        continue;
                    olen = append_line (olen, newline, (unsigned)k);
                    found = 1;
                } else {
                    olen = append_line (olen, buf + start, len);
                }
                if (olen < 0) {
                    printf ("? alias full\n");
                    return 1;
                }
            }
            if (!found) {
                olen = append_line (olen, newline, (unsigned)k);
                if (olen < 0) {
                    printf ("? alias full\n");
                    return 1;
                }
            }
            while (olen < FLEN) out[olen++] = '\n';
            if (kReuWriteAt (&rec, 0, FLEN, out)) {
                printf ("? alias write\n");
                return 1;
            }
        }
    }
    return 0;
}
