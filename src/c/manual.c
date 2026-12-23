/* manual.c -- paged manual viewer backed by manual.txt in the REU FS. */
#include "textutil.h"

int main (int argc, char **argv)
{
    (void)argc;
    (void)argv;
    return tu_page_file ("manual.txt");
}
