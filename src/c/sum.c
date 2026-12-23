/* sum.c -- CRC-16/CCITT checksum: sum <file>. */
#include "textutil.h"

int main (int argc, char **argv)
{
    gos_file_record rec;
    unsigned pos = 0, actual, i, bytes = 0;
    unsigned crc = 0xFFFF;
    unsigned char c, b;

    if (argc < 2) {
        printf ("usage: sum <file>\n");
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
            crc ^= ((unsigned)c) << 8;
            for (b = 0; b < 8; ++b) {
                if (crc & 0x8000)
                    crc = (unsigned)((crc << 1) ^ 0x1021);
                else
                    crc = (unsigned)(crc << 1);
            }
        }
    }
    printf ("%04x %u %s\n", crc, bytes, argv[1]);
    return 0;
}
