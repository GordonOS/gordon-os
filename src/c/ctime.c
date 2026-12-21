/* ctime.c -- time.lib from C: read the CIA #1 TOD clock. */

#include <stdio.h>
#include <gordonos.h>

static void prbcd (const char *label, unsigned char b)
{
    printf (" %s=%u%u", label, (unsigned)((b >> 4) & 15), (unsigned)(b & 15));
}

int main (void)
{
    unsigned char t[4];

    kGetTime (t);
    printf ("ctime: TOD");
    prbcd ("h", (unsigned char)(t[3] & 0x7F));
    prbcd ("m", t[2]);
    prbcd ("s", t[1]);
    prbcd (".", t[0]);
    if (t[3] & 0x80) {
        printf (" PM");
    } else {
        printf (" AM");
    }
    kNewline ();
    return 0;
}
