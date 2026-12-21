/* cstring.c -- string.lib and the line editor from C. */

#include <stdio.h>
#include <gos.h>

static char line[40];

int main (void)
{
    char src[] = "hello";
    char buf[40];
    char hex[4];
    const char *rest;
    int n;

    printf ("cstring: string.lib from C\n");
    puts ("cstring: puts writes to the screen");
    kStrcpy (src, buf);
    printf ("strcpy=[%s] strlen=%u\n", buf, (unsigned)kStrlen (buf));
    printf ("strcmp eq=%u ne=%u\n",
            (unsigned)kStrcmp (0, buf, "hello"),
            (unsigned)kStrcmp (0, buf, "hell"));
    rest = kSkipSpaces ("   pad");
    printf ("skipSpaces=[%s]\n", rest);
    kByteToHex (0xAB, hex);
    hex[2] = 0;
    printf ("byteToHex(AB)=%s hexDigit(f)=%u nibble(10)=%c\n",
            hex, (unsigned)kHexDigit ('f'), (char)kNibbleToHex (10));
    printf ("[%05d][%-5d][%+d][% d]\n", -42, 7, 3, 4);
    printf ("[%#x][%#o][%8.3d][%.2s]\n", 0x1f, 8, 5, "abcdef");
    printf ("[%*d][%*.*s][%ld][%u][%p][%%]\n",
            -6, 8, 8, 2, "abcdef", 123456L, 65000U, (void *)0x1234);
    printf ("[%i][%X][%c]\n", -7, 0xAB, 'Z');
    printf ("[%#o][%#x]\n", 0, 0);
    kSwitchView (gos_sys (SYS_GETTID));
    printf ("type a line: ");
    n = kReadString (line, 39);
    if (n >= 0) {
        printf ("\nread %d: [%s]\n", n, line);
    } else {
        printf ("\nline-editor request %d\n", -(n + 1));
    }
    printf ("cstring: done\n");
    return 0;
}
