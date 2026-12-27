/* c_stdio_write_probe.c -- C task probe for fixed-size writes over fswrite.lib
 * and the fopen_sized extension. Built/run by tests/py65/c_stdio_write.py.
 */
#include <stdio.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <gosstdio.h>

static char buf[64];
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
    FILE *f;
    int fd;
    int n;

    /* r+ updates an existing fixed-size file in place */
    f = fopen("data", "r+");
    check("rplus_open", f != 0);
    if (f != 0) {
        check("rplus_read_head", fgetc(f) == 'h');
        check("rplus_seek_set", fseek(f, 0L, SEEK_SET) == 0);
        n = (int)fwrite("HELLO", 1, 5, f);
        check("rplus_write", n == 5 && ftell(f) == 5L);
        check("rplus_seek_read", fseek(f, 0L, SEEK_SET) == 0);
        n = (int)fread(buf, 1, 5, f);
        check("rplus_reread", n == 5 && memcmp(buf, "HELLO", 5) == 0);
        check("rplus_seek_end", fseek(f, 0L, SEEK_END) == 0 &&
                                 ftell(f) == 12L);
        errno = 0;
        n = (int)fwrite("x", 1, 1, f);
        check("rplus_capacity", n == 0 && ferror(f) != 0 &&
                                errno == ENOSPC);
        check("rplus_close", fclose(f) == 0);
    }
    f = fopen("data", "r");
    n = (int)fread(buf, 1, 12, f);
    check("rplus_persist", n == 12 && memcmp(buf, "HELLO\nworld\n", 12) == 0);
    fclose(f);

    /* a read-only file rejects writes with EBADF */
    f = fopen("data", "r");
    errno = 0;
    n = (int)fwrite("x", 1, 1, f);
    check("ro_fwrite_ebadf", n == 0 && ferror(f) != 0 &&
                             errno == EBADF);
    fclose(f);

    /* POSIX create/truncate/append modes stay rejected */
    errno = 0;
    f = fopen("data", "w");
    check("w_einval", f == 0 && errno == EINVAL);
    errno = 0;
    f = fopen("data", "w+");
    check("wplus_einval", f == 0 && errno == EINVAL);
    errno = 0;
    f = fopen("data", "a");
    check("a_einval", f == 0 && errno == EINVAL);
    errno = 0;
    f = fopen("data", "a+");
    check("aplus_einval", f == 0 && errno == EINVAL);

    /* direct O_WRONLY and O_RDWR on an existing file */
    fd = open("data", O_WRONLY);
    check("direct_wronly_open", fd >= 3);
    if (fd >= 3) {
        check("direct_wronly_seek", lseek(fd, 6L, SEEK_SET) == 6L);
        n = (int)write(fd, "WORLD", 5);
        check("direct_wronly_write", n == 5);
        errno = 0;
        check("direct_wronly_read", read(fd, buf, 1) == -1 &&
                                    errno == EBADF);
        check("direct_wronly_close", close(fd) == 0);
    }
    fd = open("data", O_RDWR);
    check("direct_rdwr_open", fd >= 3);
    if (fd >= 3) {
        check("direct_rdwr_seek", lseek(fd, 0L, SEEK_SET) == 0);
        n = (int)write(fd, "hello", 5);
        check("direct_rdwr_write", n == 5);
        check("direct_rdwr_seek2", lseek(fd, 0L, SEEK_SET) == 0);
        n = (int)read(fd, buf, 5);
        check("direct_rdwr_read", n == 5 && memcmp(buf, "hello", 5) == 0);
        check("direct_rdwr_close", close(fd) == 0);
    }

    /* fopen_sized creates a new fixed-size zero-filled file */
    errno = 0;
    f = fopen_sized("fresh", 8);
    check("sized_create", f != 0);
    if (f != 0) {
        n = (int)fwrite("abc", 1, 3, f);
        check("sized_write", n == 3 && ftell(f) == 3L);
        errno = 0;
        n = (int)fwrite("123456", 1, 6, f);
        check("sized_capacity", n == 0 && ferror(f) != 0 &&
                                errno == ENOSPC && ftell(f) == 3L);
        clearerr(f);
        n = (int)fwrite("de", 1, 2, f);
        check("sized_write_more", n == 2 && ftell(f) == 5L);
        check("sized_close", fclose(f) == 0);
    }
    f = fopen("fresh", "r");
    check("sized_reopen", f != 0);
    if (f != 0) {
        n = (int)fread(buf, 1, 8, f);
        check("sized_content", n == 8 && memcmp(buf, "abcde", 5) == 0 &&
                               buf[5] == 0 && buf[7] == 0);
        fclose(f);
    }
    errno = 0;
    f = fopen_sized("fresh", 8);
    check("sized_duplicate", f == 0 && errno == EEXIST);
    errno = 0;
    f = fopen_sized("fresh2", 0);
    check("sized_zero", f == 0 && errno == EINVAL);
    errno = 0;
    f = fopen_sized("123456789012", 8);
    check("sized_long_name", f == 0 && errno == EINVAL);
    errno = 0;
    f = fopen_sized("", 8);
    check("sized_empty_name", f == 0 && errno == EINVAL);
    errno = 0;
    f = fopen_sized("a/b", 8);
    check("sized_path", f == 0 && errno == EINVAL);

    /* read/write mode on a missing file, and create flags through open */
    errno = 0;
    f = fopen("missing", "r+");
    check("rplus_missing", f == 0 && errno == ENOENT);
    errno = 0;
    fd = open("data", O_WRONLY | O_CREAT);
    check("direct_create_rejected", fd == -1 && errno == EINVAL);
    errno = 0;
    fd = open("data", O_WRONLY | O_TRUNC);
    check("direct_trunc_rejected", fd == -1 && errno == EINVAL);

    printf("FAILS %u\n", (unsigned)fails);
    return 0;
}
