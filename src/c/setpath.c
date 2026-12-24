/* setpath.c -- inspect or edit the root path.cfg search path. */
#include <stdio.h>
#include <gordonos.h>
#include <gos.h>

#define CFGMAX   128
#define PATHMAX  31

static char cfg[CFGMAX + 1];
static char out[CFGMAX + 1];
static char canon[PATHMAX + 2];
static char line[PATHMAX + 3];
static char namebuf[12];
static int dropped;

static int slen (const char *s)
{
    int n = 0;
    while (s[n]) ++n;
    return n;
}

static int same (const char *a, const char *b)
{
    int i = 0;
    while (a[i] && b[i] && a[i] == b[i]) ++i;
    return a[i] == b[i];
}

static void read_cfg (void)
{
    gos_file_record rec;
    unsigned actual = 0;
    unsigned i;
    for (i = 0; i < CFGMAX; ++i)
        cfg[i] = ' ';
    cfg[CFGMAX] = 0;
    if (kReuOpen ("path.cfg", &rec))
        return;
    if (kReuReadAt (&rec, 0, CFGMAX, cfg, &actual))
        return;
    for (i = actual; i < CFGMAX; ++i)
        cfg[i] = ' ';
}

static void list_cfg (void)
{
    int i = 0;
    while (i < CFGMAX) {
        int start, len, j;
        while (i < CFGMAX && (cfg[i] == ' ' || cfg[i] == '\t' ||
                              cfg[i] == '\r' || cfg[i] == '\n'))
            ++i;
        if (i >= CFGMAX)
            break;
        start = i;
        while (i < CFGMAX && cfg[i] != '\n' && cfg[i] != '\r')
            ++i;
        len = i - start;
        while (len > 0 && (cfg[start + len - 1] == ' ' ||
                           cfg[start + len - 1] == '\t'))
            --len;
        if (len <= 0 || cfg[start] == '#')
            continue;
        if (len > PATHMAX)
            len = PATHMAX;
        for (j = 0; j < len; ++j)
            line[j] = cfg[start + j];
        line[len] = 0;
        printf ("%s\n", line);
    }
}

static int out_has (int olen, const char *p)
{
    int i = 0;
    int plen = slen (p);
    while (i < olen) {
        int start = i, len;
        while (i < olen && out[i] != '\n')
            ++i;
        len = i - start;
        if (len == plen) {
            int j;
            for (j = 0; j < len; ++j)
                if (out[start + j] != p[j])
                    break;
            if (j == len)
                return 1;
        }
        ++i;
    }
    return 0;
}

static int append_entry (int olen, const char *p)
{
    int len = slen (p);
    int j;
    if (out_has (olen, p))
        return olen;
    if (olen + len + 1 > CFGMAX)
        return -1;
    for (j = 0; j < len; ++j)
        out[olen++] = p[j];
    out[olen++] = '\n';
    return olen;
}

static int copy_existing (int olen, const char *drop)
{
    int i = 0;
    while (i < CFGMAX) {
        int start, len, j;
        while (i < CFGMAX && (cfg[i] == ' ' || cfg[i] == '\t' ||
                              cfg[i] == '\r' || cfg[i] == '\n'))
            ++i;
        if (i >= CFGMAX)
            break;
        start = i;
        while (i < CFGMAX && cfg[i] != '\n' && cfg[i] != '\r')
            ++i;
        len = i - start;
        while (len > 0 && (cfg[start + len - 1] == ' ' ||
                           cfg[start + len - 1] == '\t'))
            --len;
        if (len <= 0 || cfg[start] == '#')
            continue;
        if (drop && len == slen (drop)) {
            for (j = 0; j < len; ++j)
                if (cfg[start + j] != drop[j])
                    break;
            if (j == len) {
                dropped = 1;
                continue;
            }
        }
        if (olen + len + 1 > CFGMAX)
            return -1;
        for (j = 0; j < len; ++j)
            out[olen++] = cfg[start + j];
        out[olen++] = '\n';
    }
    return olen;
}

/* canonicalize an existing directory path to a rooted ASCII path */
static int canon_path (const char *arg, char *dst)
{
    unsigned slot;
    gos_dir_entry ent;
    char tmp[PATHMAX + 3];
    int pos = PATHMAX + 2;
    int len = slen (arg);
    int i;

    if (len == 0 || len > PATHMAX)
        return 0;
    for (i = 0; i < len; ++i)
        if (arg[i] == '*' || arg[i] == '?')
            return 0;
    if (kDirResolve (arg, &slot)) {
        if (gos_err == 1)
            return -1;
        return 0;
    }
    if (slot == 0) {
        dst[0] = '/';
        dst[1] = 0;
        return 1;
    }
    tmp[PATHMAX + 2] = 0;
    while (slot != 0) {
        int l;
        if (kReuDirEntry (slot, namebuf, &ent))
            return 0;
        l = slen (namebuf);
        if (l == 0)
            return 0;
        pos -= l;
        if (pos < 0)
            return 0;
        for (i = 0; i < l; ++i)
            tmp[pos + i] = namebuf[i];
        --pos;
        if (pos < 0)
            return 0;
        tmp[pos] = '/';
        slot = ent.parent;
    }
    if ((PATHMAX + 2) - pos > PATHMAX)
        return 0;
    for (i = 0; tmp[pos + i]; ++i)
        dst[i] = tmp[pos + i];
    dst[i] = 0;
    return 1;
}

static int report_canon (const char *arg, int r)
{
    if (r < 0) {
        printf ("? not found %s\n", arg);
        return 0;
    }
    if (r == 0) {
        printf ("? bad path %s\n", arg);
        return 0;
    }
    return 1;
}

static int write_cfg (int olen)
{
    gos_file_record rec;
    int i;
    if (olen < 0 || olen > CFGMAX)
        return 0;
    for (i = olen; i < CFGMAX; ++i)
        out[i] = ' ';
    out[CFGMAX] = 0;
    if (!kReuOpen ("path.cfg", &rec)) {
        if (rec.size == CFGMAX)
            return kReuWriteAt (&rec, 0, CFGMAX, out) == 0;
        kReuDelete ("path.cfg");
    }
    return kReuSave ("path.cfg", out, out + CFGMAX) == 0;
}

int main (int argc, char **argv)
{
    int olen, i, r;

    if (*GOS_REU_FS_ENABLED != 0xA5) {
        printf ("no fs\n");
        return 1;
    }
    read_cfg ();

    if (argc == 1) {
        list_cfg ();
        return 0;
    }
    if (argc == 2 && same (argv[1], "clear")) {
        out[0] = '#'; out[1] = ' '; out[2] = 'p'; out[3] = 'a';
        out[4] = 't'; out[5] = 'h'; out[6] = '.'; out[7] = 'c';
        out[8] = 'f'; out[9] = 'g'; out[10] = '\n';
        olen = 11;
        if (!write_cfg (olen)) {
            printf ("? path write\n");
            return 1;
        }
        printf ("path cleared\n");
        return 0;
    }
    if (argc == 3 && same (argv[1], "+")) {
        r = canon_path (argv[2], canon);
        if (!report_canon (argv[2], r))
            return 1;
        olen = copy_existing (0, 0);
        if (olen < 0) {
            printf ("? path full\n");
            return 1;
        }
        olen = append_entry (olen, canon);
        if (olen < 0) {
            printf ("? path full\n");
            return 1;
        }
        if (!write_cfg (olen)) {
            printf ("? path write\n");
            return 1;
        }
        printf ("path added\n");
        return 0;
    }
    if (argc == 3 && same (argv[1], "-")) {
        r = canon_path (argv[2], canon);
        if (!report_canon (argv[2], r))
            return 1;
        dropped = 0;
        olen = copy_existing (0, canon);
        if (!dropped) {
            printf ("? not found %s\n", argv[2]);
            return 1;
        }
        if (olen < 0 || !write_cfg (olen)) {
            printf ("? path write\n");
            return 1;
        }
        printf ("path removed\n");
        return 0;
    }
    if ((same (argv[1], "+") || same (argv[1], "-")) && argc != 3) {
        printf ("? usage\n");
        return 1;
    }
    /* replace with the listed directories */
    olen = 0;
    for (i = 1; i < argc; ++i) {
        r = canon_path (argv[i], canon);
        if (!report_canon (argv[i], r))
            return 1;
        olen = append_entry (olen, canon);
        if (olen < 0) {
            printf ("? path full\n");
            return 1;
        }
    }
    if (!write_cfg (olen)) {
        printf ("? path write\n");
        return 1;
    }
    printf ("path set\n");
    return 0;
}
