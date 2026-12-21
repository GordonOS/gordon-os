/* cgets.c -- the input side of the C runtime: cc65's stdio reading the keyboard.
 *
 * fgets() over stdin reaches the runtime's `_read` hook, which takes the
 * keyboard, echoes what is typed (DEL rubs out the last character) and hands
 * back a line of ASCII.
 */

#include <stdio.h>
#include <gordonos.h>

int main (void)
{
    char line[40];

    printf ("command name: %s\n", "cgets");
    printf ("type something: ");
    if (fgets (line, sizeof line, stdin) != 0) {
        printf ("read: %s", line);
    } else {
        printf ("no input\n");
    }
    return 0;
}
