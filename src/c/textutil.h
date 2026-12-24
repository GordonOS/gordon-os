/* textutil.h -- shared helpers for the small C text utilities.
 *
 * These are static per task: kDirOpenPath resolves the path (explicit or bare
 * cwd/PATH lookup) and kReuReadAt streams bytes from the REU filesystem;
 * stdout formatting comes from stdio.lib. */
#ifndef TEXTUTIL_H
#define TEXTUTIL_H

#include <stdio.h>
#include <gordonos.h>
#include <gos.h>

#define TU_CHUNK 64

static unsigned char tu_buf[TU_CHUNK];

static int tu_open (const char *name, gos_file_record *rec)
{
    return kDirOpenPath (name, rec) == 0;
}

static unsigned tu_read (gos_file_record *rec, unsigned pos,
                         unsigned char *buf, unsigned len)
{
    unsigned actual = 0;
    if (kReuReadAt (rec, pos, len, buf, &actual))
        return 0;
    return actual;
}

static int tu_parse_u16 (const char *s, unsigned *out)
{
    unsigned v = 0;
    int digits = 0;
    unsigned base = 10;

    while (*s == ' ')
        ++s;
    if (*s == '$') {
        base = 16;
        ++s;
    } else if (s[0] == '0' && (s[1] == 'x' || s[1] == 'X')) {
        base = 16;
        s += 2;
    }
    while (*s) {
        unsigned char c = (unsigned char)*s;
        unsigned d;
        if (c >= '0' && c <= '9')
            d = (unsigned)(c - '0');
        else if (c >= 'a' && c <= 'f')
            d = (unsigned)(c - 'a' + 10);
        else if (c >= 'A' && c <= 'F')
            d = (unsigned)(c - 'A' + 10);
        else
            return 0;
        if (d >= base)
            return 0;
        v = (unsigned)(v * base + d);
        ++digits;
        ++s;
    }
    if (!digits)
        return 0;
    *out = v;
    return 1;
}

static int tu_wait_key (void)
{
    unsigned char k;
    for (;;) {
        k = kScanKeyboard ();
        if (k != 0xFF) {
            unsigned char a = gos_to_ascii (k);
            return a == 'q' || a == 'Q' || k == 27 || k == 0x03;
        }
        gos_sys (SYS_YIELD);
    }
}

static int tu_page_file (const char *name)
{
    gos_file_record rec;
    unsigned pos = 0;
    unsigned lines = 0;
    unsigned actual, i;
    unsigned char c;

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
            if (c == '\n') {
                kNewline ();
                ++lines;
                if (lines >= 22) {
                    printf ("-- more --");
                    if (tu_wait_key ()) {
                        kNewline ();
                        return 0;
                    }
                    kNewline ();
                    lines = 0;
                }
            } else if (c == '\t') {
                unsigned char j;
                for (j = 0; j < 8; ++j)
                    kPrintChar (' ');
            } else if (c >= 32 && c < 127) {
                kPrintChar (gos_to_screen (c));
            } else {
                kPrintChar (gos_to_screen ('.'));
            }
        }
    }
    kNewline ();
    return 0;
}

#endif /* TEXTUTIL_H */
