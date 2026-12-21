/* errno.c -- portable access to cc65's errno setter for the assembly formatter. */
#include <errno.h>

int gos_directerrno (unsigned char code)
{
    return _directerrno (code);
}
