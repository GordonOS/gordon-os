/* more.c -- paged text file viewer: more <file>. */
#include "textutil.h"

int main (int argc, char **argv)
{
    if (argc < 2) {
        printf ("usage: more <file>\n");
        return 1;
    }
    return tu_page_file (argv[1]);
}
