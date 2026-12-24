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

/* --- text-format stream: ASCII (LF) or screen-coded (CR+NUL) ---
 *  The first chunk decides the format: a NUL or a screen-code control byte
 *  (lowercase $01-$1A other than 'j'/'m') means screen-coded; otherwise
 *  ASCII. tu_text_getc() returns decoded ASCII bytes, or -1 at EOF. */
typedef struct {
    gos_file_record rec;
    unsigned file_pos;
    unsigned char raw[TU_CHUNK];
    unsigned raw_len;
    unsigned raw_idx;
    unsigned char screen;
    unsigned char pend_cr;
} tu_text;

static int tu_text_open (const char *name, tu_text *s)
{
    unsigned i, n;
    if (!tu_open (name, &s->rec))
        return 0;
    s->file_pos = 0;
    s->raw_len = 0;
    s->raw_idx = 0;
    s->screen = 0;
    s->pend_cr = 0;
    n = tu_read (&s->rec, 0, s->raw, TU_CHUNK);
    s->file_pos = n;
    s->raw_len = n;
    for (i = 0; i < n; ++i) {
        unsigned char c = s->raw[i];
        if (c == 0 || (c >= 1 && c <= 26 && c != 0x0A && c != 0x0D)) {
            s->screen = 1;
            break;
        }
    }
    return 1;
}

static int tu_text_getc (tu_text *s)
{
    for (;;) {
        unsigned char b;
        if (s->raw_idx >= s->raw_len) {
            unsigned n = tu_read (&s->rec, s->file_pos, s->raw, TU_CHUNK);
            s->raw_idx = 0;
            s->raw_len = n;
            s->file_pos += n;
            if (!n) {
                if (s->pend_cr) {
                    s->pend_cr = 0;
                    return 'm';
                }
                return -1;
            }
        }
        b = s->raw[s->raw_idx++];
        if (!s->screen)
            return b;
        if (s->pend_cr) {
            s->pend_cr = 0;
            if (b == 0)
                return '\n';
            s->raw_idx--;
            return 'm';
        }
        if (b == 0x0D) {
            s->pend_cr = 1;
            continue;
        }
        if (b == 0) {
            continue;
        }
        if (b >= 1 && b <= 26)
            return b + 0x60;
        {
            unsigned char a = gos_to_ascii (b);
            return a ? a : '?';
        }
    }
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
    unsigned char k = gos_wait_any_key ();
    unsigned char a = gos_to_ascii (k);
    return a == 'q' || a == 'Q' || k == 0x83 || k == 27 || k == 0x03;
}

static int tu_page_file (const char *name)
{
    tu_text ts;
    unsigned lines = 0;
    unsigned char c;
    int ci;

    if (!tu_text_open (name, &ts)) {
        printf ("? not found %s\n", name);
        return 1;
    }
    while ((ci = tu_text_getc (&ts)) >= 0) {
        c = (unsigned char)ci;
        if (c == '\r' || c == 0)
            continue;
        if (c == '\n') {
            kNewline ();
            if (gos_poll_break ())
                return 0;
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
    kNewline ();
    return 0;
}

#endif /* TEXTUTIL_H */
