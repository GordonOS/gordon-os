/* c_stdio_probe.c -- C task probe for read-only stdio over fsread.lib.
 *
 * Built and run by tests/py65/c_stdio.py; the REU filesystem kernel entries
 * are served by Python traps and the task prints one ok/FAIL line per check.
 */
#include <stdio.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>

static char buf[32];
static char line[32];
static unsigned char fails;

static void check(const char *name, unsigned char ok)
{
    if (!ok) {
        ++fails;
    }
    printf("%s %s\n", ok ? "ok" : "FAIL", name);
}

int main(void)
{
    static const char data[] = "hello\nworld\n";
    static const char longdata[] = "0123456789abcdefghijklmnopqrstuvwxyz";
    FILE *f;
    FILE *g;
    FILE *a;
    FILE *b;
    FILE *fs[6];
    int i;
    int n;
    int fd;

    errno = 0;
    check("read_before_open_fails", read(3, buf, 1) == -1 && errno == EBADF);
    errno = 0;
    check("write_before_open_fails", write(3, "x", 1) == -1 && errno == EBADF);

    f = fopen("data", "r");
    check("fopen_r", f != 0);
    if (f == 0) {
        printf("open errno %d\n", errno);
        return 1;
    }

    n = (int)fread(buf, 1, 5, f);
    check("fread_hello", n == 5 && memcmp(buf, "hello", 5) == 0);
    check("ftell_5", (long)ftell(f) == 5L);
    check("fgetc_nl", fgetc(f) == '\n');
    check("fgets_line", fgets(line, sizeof line, f) != 0 &&
                       strcmp(line, "world\n") == 0);
    errno = 0;
    n = fgetc(f);
    check("fgetc_eof", n == EOF && feof(f) != 0);

    check("fseek_set", fseek(f, 0L, SEEK_SET) == 0 && ftell(f) == 0L);
    check("fseek_end", fseek(f, 0L, SEEK_END) == 0 && ftell(f) == 12L);
    rewind(f);
    check("rewind", fgetc(f) == 'h');
    check("fseek_6", fseek(f, 6L, SEEK_SET) == 0 && fgetc(f) == 'w');
    n = (int)fread(buf, 1, 16, f);
    check("fread_eof", n == 5 && memcmp(buf, "orld\n", 5) == 0);
    check("fread_at_eof", fread(buf, 1, 1, f) == 0 && feof(f) != 0);
    check("fclose", fclose(f) == 0);

    f = fopen("data", "r");
    g = fopen("long", "r");
    check("two_open", f != 0 && g != 0);
    if (f != 0 && g != 0) {
        check("two_read_f", fgetc(f) == 'h');
        check("two_read_g", fgetc(g) == '0');
        check("two_pos_f", ftell(f) == 1L);
        check("two_pos_g", ftell(g) == 1L);
        n = (int)fread(buf, 1, 40, g);
        check("long_clamp", n == 35 && ftell(g) == 36L &&
                            buf[34] == 'z');
    }
    if (f != 0) fclose(f);
    if (g != 0) fclose(g);

    for (i = 0; i < 6; ++i) {
        fs[i] = 0;
    }
    for (i = 0; i < 5; ++i) {
        fs[i] = fopen("data", "r");
    }
    check("five_open", fs[0] != 0 && fs[1] != 0 && fs[2] != 0 &&
                       fs[3] != 0 && fs[4] != 0);
    errno = 0;
    fs[5] = fopen("data", "r");
    check("sixth_emfile", fs[5] == 0 && errno == EMFILE);
    for (i = 0; i < 5; ++i) {
        if (fs[i] != 0) fclose(fs[i]);
    }

    errno = 0;
    f = fopen("nope", "r");
    check("missing_enoent", f == 0 && errno == ENOENT);
    errno = 0;
    f = fopen("", "r");
    check("empty_einval", f == 0 && errno == EINVAL);
    errno = 0;
    f = fopen("123456789012", "r");
    check("long_name_einval", f == 0 && errno == EINVAL);
    errno = 0;
    f = fopen("a/b", "r");
    check("path_einval", f == 0 && errno == EINVAL);
    errno = 0;
    f = fopen("data", "w");
    check("write_mode_einval", f == 0 && errno == EINVAL);
    errno = 0;
    f = fopen("data", "a");
    check("append_mode_einval", f == 0 && errno == EINVAL);
    errno = 0;
    f = fopen("data", "r+");
    check("rplus_mode_einval", f == 0 && errno == EINVAL);

    errno = 0;
    fd = open("data", O_RDONLY);
    check("direct_open", fd >= 3);
    if (fd >= 3) {
        check("direct_lseek", lseek(fd, 6L, SEEK_SET) == 6L);
        n = (int)read(fd, buf, 4);
        check("direct_read", n == 4 && memcmp(buf, "worl", 4) == 0);
        errno = 0;
        check("direct_write_fails", write(fd, "x", 1) == -1 &&
                                    errno == EBADF);
        check("direct_close", close(fd) == 0);
        errno = 0;
        check("close_bad", close(fd) == -1 && errno == EBADF);
    }

    f = fopen("data", "r");
    if (f != 0) {
        n = (int)fwrite("x", 1, 1, f);
        check("fwrite_ro_fails", n == 0 && ferror(f) != 0);
        fclose(f);
    } else {
        check("fwrite_ro_fails", 0);
    }

    a = fopen("data", "r");
    b = fopen("long", "r");
    check("reopen_pair", a != 0 && b != 0);
    if (a != 0) fclose(a);
    if (b != 0) fclose(b);

    printf("FAILS %u\n", (unsigned)fails);
    return 0;
}
