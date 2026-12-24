/* hex.c -- hexadecimal dump: hex <file> [start [length]]. */
#include "textutil.h"

#define HEX_ROW 8

static void row (const unsigned char *buf, unsigned n, unsigned base)
{
    unsigned i;
    printf ("%04x: ", base);
    for (i = 0; i < HEX_ROW; ++i) {
        if (i < n)
            printf ("%02x ", (unsigned)buf[i]);
        else
            printf ("   ");
    }
    kPrintChar (' ');
    for (i = 0; i < n; ++i) {
        unsigned char c = buf[i];
        if (c >= 32 && c < 127)
            kPrintChar (gos_to_screen (c));
        else
            kPrintChar (gos_to_screen ('.'));
    }
    kNewline ();
}

int main (int argc, char **argv)
{
    gos_file_record rec;
    unsigned start = 0, length = 0, pos, actual, lines = 0;
    unsigned char buf[HEX_ROW];

    if (argc < 2 || argc > 4) {
        printf ("usage: hex <file> [start [len]]\n");
        return 1;
    }
    if (!tu_open (argv[1], &rec)) {
        printf ("? not found %s\n", argv[1]);
        return 1;
    }
    if (argc >= 3 && !tu_parse_u16 (argv[2], &start)) {
        printf ("? bad number %s\n", argv[2]);
        return 1;
    }
    if (argc == 4 && !tu_parse_u16 (argv[3], &length)) {
        printf ("? bad number %s\n", argv[3]);
        return 1;
    }
    if (start >= rec.size)
        return 0;
    if (argc < 4 || length > rec.size - start)
        length = rec.size - start;
    pos = start;
    while (length) {
        unsigned n = length > HEX_ROW ? HEX_ROW : length;
        if (gos_poll_break ())
            break;
        actual = tu_read (&rec, pos, buf, n);
        if (!actual)
            break;
        row (buf, actual, pos);
        pos += actual;
        length -= actual;
        if (++lines >= 22) {
            lines = 0;
            printf ("-- more --");
            if (tu_wait_key ()) {
                kNewline ();
                break;
            }
            kNewline ();
        }
    }
    return 0;
}
