/* c_stdio_path_probe.c -- C task probe for path-aware stdio and mutations
 * over dir.lib/fswrite.lib. Built and run by tests/py65/c_stdio_path.py.
 */
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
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

    /* path-aware existing file streams */
    f = fopen_path("/sub/file", "r");
    check("path_fopen_r", f != 0);
    if (f != 0) {
        n = (int)fread(buf, 1, 5, f);
        check("path_fopen_read", n == 5 && memcmp(buf, "hello", 5) == 0);
        fclose(f);
    }
    f = fopen_path("sub/file", "r+");
    check("path_fopen_rplus", f != 0);
    if (f != 0) {
        n = (int)fwrite("HELLO", 1, 5, f);
        check("path_fopen_write", n == 5);
        fseek(f, 0L, SEEK_SET);
        n = (int)fread(buf, 1, 5, f);
        check("path_fopen_reread", n == 5 && memcmp(buf, "HELLO", 5) == 0);
        fclose(f);
    }
    errno = 0;
    f = fopen_path("sub/missing", "r");
    check("path_fopen_missing", f == 0 && errno == ENOENT);
    errno = 0;
    f = fopen_path("/sub/file", "w");
    check("path_fopen_w_einval", f == 0 && errno == EINVAL);
    errno = 0;
    f = fopen_path("12345678901234567890123456789012", "r");
    check("path_fopen_long", f == 0 && errno == EINVAL);

    fd = open_path("/sub/file", O_RDONLY);
    check("path_open_rdonly", fd >= 3);
    if (fd >= 3) {
        n = (int)read(fd, buf, 5);
        check("path_open_read", n == 5 && memcmp(buf, "HELLO", 5) == 0);
        check("path_open_close", close(fd) == 0);
    }
    errno = 0;
    fd = open_path("/sub/file", O_WRONLY | O_CREAT);
    check("path_open_create_reject", fd == -1 && errno == EINVAL);
    fd = open_path("/sub/file", O_WRONLY);
    check("path_open_wronly", fd >= 3);
    if (fd >= 3) {
        check("path_open_seek", lseek(fd, 1L, SEEK_SET) == 1L);
        n = (int)write(fd, "E", 1);
        check("path_open_write", n == 1);
        close(fd);
    }

    /* path-aware sized creation / append */
    errno = 0;
    f = fopen_sized_path("/sub/new", 8);
    check("path_sized_create", f != 0);
    if (f != 0) {
        n = (int)fwrite("abc", 1, 3, f);
        check("path_sized_write", n == 3);
        fclose(f);
    }
    errno = 0;
    f = fopen_sized_path("/sub/new", 8);
    check("path_sized_dup", f == 0 && errno == EEXIST);
    f = fopen_sized_rw_path("/sub/rw", 8);
    check("path_sized_rw", f != 0);
    if (f != 0) {
        n = (int)fwrite("xyz", 1, 3, f);
        check("path_sized_rw_write", n == 3);
        fseek(f, 0L, SEEK_SET);
        n = (int)fread(buf, 1, 3, f);
        check("path_sized_rw_read", n == 3 && memcmp(buf, "xyz", 3) == 0);
        fclose(f);
    }
    f = fopen_sized_append_path("/sub/app", 10, 4);
    check("path_append_create", f != 0);
    if (f != 0) {
        n = (int)fwrite("zz", 1, 2, f);
        check("path_append_write", n == 2 && ftell(f) == 6L);
        fclose(f);
    }
    f = fopen_path("/sub/app", "r");
    check("path_append_reopen", f != 0);
    if (f != 0) {
        n = (int)fread(buf, 1, 6, f);
        check("path_append_content", n == 6 && buf[3] == 0 &&
                                    buf[4] == 'z' && buf[5] == 'z');
        fclose(f);
    }

    /* mutation functions and directories */
    check("mkdir_path", mkdir("/sub/dir") == 0);
    errno = 0;
    check("mkdir_exists", mkdir("/sub/dir") == -1 && errno == EEXIST);
    errno = 0;
    check("mkdir_bad_path", mkdir("") == -1 && errno == EINVAL);
    check("chdir_path", chdir("/sub/dir") == 0);
    check("getcwd_path", getcwd(buf, sizeof buf) != 0 &&
                         strcmp(buf, "/sub/dir") == 0);
    errno = 0;
    check("getcwd_small", getcwd(buf, 2) == 0 && errno == ERANGE);
    check("chdir_root", chdir("/") == 0);
    check("getcwd_root", getcwd(buf, sizeof buf) != 0 &&
                         strcmp(buf, "/") == 0);

    check("remove_file_path", remove("/sub/new") == 0);
    errno = 0;
    check("remove_missing_path", remove("/sub/new") == -1 &&
                                 errno == ENOENT);
    check("remove_file_bare", remove("flat") == 0);
    errno = 0;
    check("remove_file_bare_missing", remove("flat") == -1 &&
                                      errno == ENOENT);
    errno = 0;
    check("remove_readonly", remove("/sub/ro") == -1 && errno == EACCES);
    errno = 0;
    check("remove_nonempty_dir", remove("/sub") == -1 && errno == EBUSY);
    check("remove_empty_dir", remove("/sub/dir") == 0);

    check("rename_path", rename("/sub/file", "/sub/moved") == 0);
    f = fopen_path("/sub/moved", "r");
    check("rename_path_reread", f != 0);
    if (f != 0) {
        n = (int)fread(buf, 1, 5, f);
        check("rename_path_content", n == 5 && memcmp(buf, "HELLO", 5) == 0);
        fclose(f);
    }
    errno = 0;
    check("rename_missing", rename("/sub/missing", "/sub/x") == -1 &&
                            errno == ENOENT);
    errno = 0;
    check("rename_exists", rename("/sub/rw", "/sub/app") == -1 &&
                           errno == EEXIST);
    check("rename_flat", rename("flat2", "flat3") == 0);
    errno = 0;
    check("rename_flat_missing", rename("flat2", "flat3") == -1 &&
                                 errno == ENOENT);
    errno = 0;
    check("rename_flat_ro", rename("ro2", "ro3") == -1 && errno == EACCES);

    errno = 0;
    check("rmdir_nonempty", rmdir("/sub") == -1 && errno == EBUSY);
    errno = 0;
    check("rmdir_root", rmdir("/") == -1 && errno == EBUSY);
    check("mkdir_tmp", mkdir("/tmpdir") == 0);
    check("rmdir_tmp", rmdir("/tmpdir") == 0);
    errno = 0;
    check("rmdir_missing", rmdir("/tmpdir") == -1 && errno == ENOENT);
    errno = 0;
    check("chdir_missing", chdir("/tmpdir") == -1 && errno == ENOENT);

    printf("FAILS %u\n", (unsigned)fails);
    return 0;
}
