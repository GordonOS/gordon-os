"""py65: the filesystem shim result tails and name conversion.

The probe is compiled with tools/cc-build.py and run with the filesystem kernel
entries served from Python, once succeeding and once failing. It checks that
every shim whose result tail was changed (plus kReuLoad and kReuFindFile)
returns 0/1, sets gos_err to 0 or the kernel's error code, converts names to
screen codes at the kernel boundary and copies the outputs (actual byte count,
dir entry, file info, name back to ASCII) as before.

Usage: python tests/py65/c_fsres.py [root]
"""
import contextlib
import importlib.util
import io
import os
import sys
import tempfile

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65c import CTask, KARG, KPTR  # noqa: E402
from py65prolog import to_screen  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


probe_src = r"""
#include <stdio.h>
#include <gos.h>

static unsigned char buf[16];
static gos_file_record rec;
static gos_dir_entry ent;
static gos_file_info info;
static char name[16];

int main (void)
{
    unsigned char rc;
    unsigned actual;
    unsigned size;
    unsigned char i;
    unsigned dslot, dp;
    char leaf[12];
    gos_file_record drec;

    for (i = 0; i < 16; ++i) {
        buf[i] = (unsigned char)(0x10 + i);
    }
    rc = kReuSave ("sv", buf, (const void *)(buf + 4));
    printf ("save ok %u %u\n", (unsigned)rc, (unsigned)gos_err);
    rc = kReuSave ("sv", buf, (const void *)(buf + 4));
    printf ("save fail %u %u\n", (unsigned)rc, (unsigned)gos_err);

    rc = kReuDelete ("de");
    printf ("del ok %u %u\n", (unsigned)rc, (unsigned)gos_err);
    rc = kReuDelete ("de");
    printf ("del fail %u %u\n", (unsigned)rc, (unsigned)gos_err);

    rc = kReuRename ("old", "new");
    printf ("ren ok %u %u\n", (unsigned)rc, (unsigned)gos_err);
    rc = kReuRename ("old", "new");
    printf ("ren fail %u %u\n", (unsigned)rc, (unsigned)gos_err);

    rc = kReuCreate ("cr", 16);
    printf ("cre ok %u %u\n", (unsigned)rc, (unsigned)gos_err);
    rc = kReuCreate ("cr", 16);
    printf ("cre fail %u %u\n", (unsigned)rc, (unsigned)gos_err);

    rc = kReuOpen ("op", &rec);
    printf ("open ok %u %u\n", (unsigned)rc, (unsigned)gos_err);
    rc = kReuOpen ("op", &rec);
    printf ("open fail %u %u\n", (unsigned)rc, (unsigned)gos_err);

    rc = kReuWriteAt (&rec, 4, 8, buf);
    printf ("wr ok %u %u\n", (unsigned)rc, (unsigned)gos_err);
    rc = kReuWriteAt (&rec, 4, 8, buf);
    printf ("wr fail %u %u\n", (unsigned)rc, (unsigned)gos_err);

    actual = 0;
    rc = kReuReadAt (&rec, 4, 8, buf, &actual);
    printf ("rd ok %u %u %u\n", (unsigned)rc, (unsigned)gos_err, actual);
    actual = 0;
    rc = kReuReadAt (&rec, 4, 8, buf, &actual);
    printf ("rd fail %u %u %u\n", (unsigned)rc, (unsigned)gos_err, actual);

    name[0] = 0;
    rc = kReuDirEntry (1, name, &ent);
    printf ("dir ok %u %u [%s] %u %u %u\n", (unsigned)rc, (unsigned)gos_err,
            name, ent.size, (unsigned)ent.flags, (unsigned)ent.base[2]);
    rc = kReuDirEntry (1, name, &ent);
    printf ("dir fail %u %u\n", (unsigned)rc, (unsigned)gos_err);

    size = 0;
    rc = kReuLoad (buf, "lo", &size);
    printf ("load ok %u %u %u\n", (unsigned)rc, (unsigned)gos_err, size);
    rc = kReuLoad (buf, "lo", &size);
    printf ("load fail %u %u %u\n", (unsigned)rc, (unsigned)gos_err, size);

    info.offset = 0;
    info.size = 0;
    info.page = 0;
    info.index = 0;
    info.eoffset = 0;
    rc = kReuFindFile ("ff", &info);
    printf ("find ok %u %u %lu %u %u %u %u\n", (unsigned)rc, (unsigned)gos_err,
            info.offset, info.size, (unsigned)info.page,
            (unsigned)info.index, (unsigned)info.eoffset);
    rc = kReuFindFile ("ff", &info);
    printf ("find fail %u %u\n", (unsigned)rc, (unsigned)gos_err);

    dslot = 0;
    rc = kDirResolve ("a/b", &dslot);
    printf ("dres ok %u %u %u\n", (unsigned)rc, (unsigned)gos_err, dslot);
    dslot = 0;
    rc = kDirResolve ("a/b", &dslot);
    printf ("dres fail %u %u %u\n", (unsigned)rc, (unsigned)gos_err, dslot);
    dslot = 0;
    rc = kDirResolve ("12345678901234567890123456789012", &dslot);
    printf ("dres long %u %u %u\n", (unsigned)rc, (unsigned)gos_err, dslot);
    rc = kDirMkdir ("newdir", &dslot);
    printf ("d mk ok %u %u %u\n", (unsigned)rc, (unsigned)gos_err, dslot);
    dslot = 0;
    rc = kDirMkdir ("newdir", &dslot);
    printf ("d mk fail %u %u %u\n", (unsigned)rc, (unsigned)gos_err, dslot);
    rc = kDirRmdir ("newdir");
    printf ("d rm ok %u %u\n", (unsigned)rc, (unsigned)gos_err);
    rc = kDirRmdir ("newdir");
    printf ("d rm fail %u %u\n", (unsigned)rc, (unsigned)gos_err);
    rc = kDirGetCwd (&dslot);
    printf ("d gw ok %u %u %u\n", (unsigned)rc, (unsigned)gos_err, dslot);
    dslot = 0;
    rc = kDirGetCwd (&dslot);
    printf ("d gw fail %u %u %u\n", (unsigned)rc, (unsigned)gos_err, dslot);
    rc = kDirSetCwd ("/x");
    printf ("d cd ok %u %u\n", (unsigned)rc, (unsigned)gos_err);
    rc = kDirSetCwd ("/x");
    printf ("d cd fail %u %u\n", (unsigned)rc, (unsigned)gos_err);
    dp = 0;
    leaf[0] = 0;
    rc = kDirSplit ("/a/leaf", &dp, leaf);
    printf ("d sp ok %u %u %u [%s]\n", (unsigned)rc, (unsigned)gos_err, dp, leaf);
    dp = 0;
    rc = kDirSplit ("/a/leaf", &dp, leaf);
    printf ("d sp fail %u %u %u\n", (unsigned)rc, (unsigned)gos_err, dp);
    rc = kDirOpenPath ("/a/leaf", &drec);
    printf ("d op ok %u %u %u %u\n", (unsigned)rc, (unsigned)gos_err,
            drec.size, (unsigned)drec.base[2]);
    rc = kDirOpenPath ("/a/leaf", &drec);
    printf ("d op fail %u %u\n", (unsigned)rc, (unsigned)gos_err);
    rc = kDirCreatePath ("/a/n", 16, &drec);
    printf ("d cr ok %u %u %u %u\n", (unsigned)rc, (unsigned)gos_err,
            drec.size, (unsigned)drec.base[2]);
    rc = kDirCreatePath ("/a/n", 16, &drec);
    printf ("d cr fail %u %u\n", (unsigned)rc, (unsigned)gos_err);
    rc = kDirRenamePath ("/a/old", "/a/new");
    printf ("d rn ok %u %u\n", (unsigned)rc, (unsigned)gos_err);
    rc = kDirRenamePath ("/a/old", "/a/new");
    printf ("d rn fail %u %u\n", (unsigned)rc, (unsigned)gos_err);
    return 0;
}
"""

probe_name = "c_fsres_probe"
probe_bin = os.path.join(ROOT, "tasks-out", probe_name + ".bin")
probe_lbl = os.path.join(ROOT, "tasks-out", probe_name + ".lbl")
tmpdir = tempfile.TemporaryDirectory(prefix="c_fsres_")
try:
    spec = importlib.util.spec_from_file_location(
        "ccbuild", os.path.join(ROOT, "tools", "cc-build.py"))
    ccbuild = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ccbuild)
    task = {
        "name": probe_name,
        "source": os.path.join(ROOT, "tests", "py65", probe_name + ".c"),
        "origin": "$5000",
        "kind": "com",
        "dataSize": 192,
        "zpBase": "$02",
        "zpLen": "$50",
    }
    src_path = os.path.join(tmpdir.name, probe_name + ".c")
    with open(src_path, "w", encoding="ascii", newline="\n") as fh:
        fh.write(probe_src)
    task["source"] = src_path
    with contextlib.redirect_stdout(io.StringIO()):
        ccbuild.build_one(task, ccbuild.find_cc65(None), keep=False, verbose=False)

    t = CTask(ROOT, probe_name, page=0x60, is_com=True)
    calls = {}
    names = {}

    def cstr(addr):
        return t._cstr(addr)

    def scr(s):
        return to_screen(s)

    def bump(op):
        calls[op] = calls.get(op, 0) + 1
        return calls[op]

    def simple(op, err):
        def trap():
            n = bump(op)
            if op == "save":
                names[op + str(n)] = (cstr(t._rd(KARG)), t._rd(KPTR), t._rd(KARG + 2))
            elif op == "delete":
                names[op + str(n)] = cstr(t._rd(KARG))
            elif op == "rename":
                names[op + str(n)] = (cstr(t._rd(KARG)), cstr(t._rd(KARG + 2)))
            elif op == "create":
                names[op + str(n)] = (cstr(t._rd(KARG)), t._rd(KARG + 2))
            elif op == "open":
                names[op + str(n)] = (cstr(t._rd(KARG)), t._rd(KPTR))
            elif op == "write":
                names[op + str(n)] = (t._rd(KARG), t._rd(KARG + 2), t._rd(KARG + 6), t._rd(KPTR))
            if n % 2 == 0:
                t.mem[KARG + 6] = err
                t._cflag(1)
            else:
                t._cflag(0)
            t._clobber(a=True, x=True, y=True)
            t._rts()
        return trap

    def readat():
        n = bump("read")
        names["read" + str(n)] = (t._rd(KARG), t._rd(KARG + 2), t._rd(KARG + 6), t._rd(KPTR))
        if n % 2 == 0:
            t.mem[KARG + 6] = 0x2A
            t._cflag(1)
        else:
            t.mem[KARG + 6] = 7
            t.mem[KARG + 7] = 0
            t._cflag(0)
        t._clobber(a=True, x=True, y=True)
        t._rts()

    def direntry():
        n = bump("dir")
        names["dir" + str(n)] = (cstr(t._rd(KPTR)), t._rd(KARG + 6))
        if n % 2 == 0:
            t.mem[KARG + 6] = 0x2B
            t._cflag(1)
        else:
            ptr = t._rd(KPTR)
            t._put_bytes(ptr, to_screen("ent") + b"\0")
            t.mem[KARG], t.mem[KARG + 1] = 0x34, 0x12      # size 0x1234
            t.mem[KARG + 2] = 0x40                          # flags
            t.mem[KARG + 3], t.mem[KARG + 4], t.mem[KARG + 5] = 1, 2, 3
            t._cflag(0)
        t._clobber(a=True, x=True, y=True)
        t._rts()

    def load():
        n = bump("load")
        names["load" + str(n)] = (t._rd(KPTR), cstr(t._rd(KARG)))
        if n % 2 == 0:
            t.mem[KARG + 6] = 0x2C
            t._cflag(1)
        else:
            t.mem[KARG + 2] = 0x56
            t.mem[KARG + 3] = 0x04                          # size 0x0456
            t._cflag(0)
        t._clobber(a=True, x=True, y=True)
        t._rts()

    def findfile():
        n = bump("find")
        names["find" + str(n)] = (cstr(t._rd(KARG)), t._rd(KPTR))
        if n % 2 == 0:
            t.mem[KARG + 6] = 0x2D
            t._cflag(1)
            t._clobber(a=True, x=True, y=True)
        else:
            t.mem[0x426A], t.mem[0x426B], t.mem[0x426C] = 0x56, 0x34, 0x12
            t.mem[0x426D], t.mem[0x426E] = 0x45, 0x23
            t._cflag(0)
            t._clobber(a=False, x=False, y=False, kptr=True, srcptr=True)
            t.mpu.a, t.mpu.x, t.mpu.y = 7, 5, 12
        t._rts()

    def dir_slot_trap(op, slotval, err):
        def trap():
            n = bump(op)
            names[op + str(n)] = cstr(t._rd(KARG))
            if n % 2 == 0:
                t.mem[KARG + 6] = err
                t._cflag(1)
            else:
                t.mem[KARG + 2] = slotval & 0xFF
                t.mem[KARG + 3] = slotval >> 8
                t._cflag(0)
            t._clobber(a=True, x=True, y=True)
            t._rts()
        return trap

    def dir_plain_trap(op, err, out=False):
        def trap():
            n = bump(op)
            names[op + str(n)] = cstr(t._rd(KARG))
            if n % 2 == 0:
                t.mem[KARG + 6] = err
                t._cflag(1)
            elif out:
                t.mem[KARG + 2] = 0x56
                t.mem[KARG + 3] = 0x04
                t._cflag(0)
            else:
                t._cflag(0)
            t._clobber(a=True, x=True, y=True)
            t._rts()
        return trap

    def dir_getcwd():
        n = bump("d_gw")
        if n % 2 == 0:
            t.mem[KARG + 6] = 0x5D
            t._cflag(1)
        else:
            t.mem[KARG + 2] = 0x56
            t.mem[KARG + 3] = 0x04
            t._cflag(0)
        t._clobber(a=True, x=True, y=True)
        t._rts()

    def dir_split():
        n = bump("d_sp")
        names["d_sp" + str(n)] = cstr(t._rd(KARG))
        if n % 2 == 0:
            t.mem[KARG + 6] = 0x5E
            t._cflag(1)
        else:
            t.mem[KARG + 2], t.mem[KARG + 3] = 0x89, 0x07
            t._put_bytes(0x6100, to_screen("leaf") + b"\0")
            t.mem[KARG + 4], t.mem[KARG + 5] = 0x00, 0x61
            t._cflag(0)
        t._clobber(a=True, x=True, y=True)
        t._rts()

    def dir_rec_trap(op, err, rec_off):
        def trap():
            n = bump(op)
            names[op + str(n)] = (cstr(t._rd(KARG)), t._rd(KARG + 2))
            if n % 2 == 0:
                t.mem[KARG + 6] = err
                t._cflag(1)
            else:
                ptr = t._rd(KPTR)
                t.mem[ptr] = 0x11
                t.mem[ptr + 1] = 0x22
                t.mem[ptr + 2] = 1
                t.mem[ptr + 3] = 2
                t.mem[ptr + 4] = 3
                t._cflag(0)
            t._clobber(a=True, x=True, y=True)
            t._rts()
        return trap

    jt = t.jt
    t.traps[jt["kDirResolve"]] = dir_slot_trap("d_res", 0x1234, 0x51)
    t.traps[jt["kDirMkdir"]] = dir_slot_trap("d_mk", 0x0234, 0x52)
    t.traps[jt["kDirRmdir"]] = dir_plain_trap("d_rm", 0x53)
    t.traps[jt["kDirGetCwd"]] = dir_getcwd
    t.traps[jt["kDirSetCwd"]] = dir_plain_trap("d_cd", 0x54)
    t.traps[jt["kDirSplit"]] = dir_split
    t.traps[jt["kDirOpenPath"]] = dir_rec_trap("d_op", 0x55, 0)
    t.traps[jt["kDirCreatePath"]] = dir_rec_trap("d_cr", 0x56, 0)
    t.traps[jt["kDirRenamePath"]] = dir_plain_trap("d_rn", 0x57)
    t.traps[jt["kReuSave"]] = simple("save", 0x21)
    t.traps[jt["kReuDelete"]] = simple("delete", 0x22)
    t.traps[jt["kReuRename"]] = simple("rename", 0x23)
    t.traps[jt["kReuCreate"]] = simple("create", 0x24)
    t.traps[jt["kReuOpen"]] = simple("open", 0x25)
    t.traps[jt["kReuWriteAt"]] = simple("write", 0x26)
    t.traps[jt["kReuReadAt"]] = readat
    t.traps[jt["kReuDirEntry"]] = direntry
    t.traps[jt["kReuLoad"]] = load
    t.traps[jt["kReuFindFile"]] = findfile
    out = t.run()
    out = "".join(t.out)
finally:
    tmpdir.cleanup()
    for path in (probe_bin, probe_lbl):
        if os.path.exists(path):
            os.remove(path)

lines = out.splitlines()
want = [
    "save ok 0 0", "save fail 1 33",
    "del ok 0 0", "del fail 1 34",
    "ren ok 0 0", "ren fail 1 35",
    "cre ok 0 0", "cre fail 1 36",
    "open ok 0 0", "open fail 1 37",
    "wr ok 0 0", "wr fail 1 38",
    "rd ok 0 0 7", "rd fail 1 42 0",
    "dir ok 0 0 [ent] 4660 64 3", "dir fail 1 43",
    "load ok 0 0 1110", "load fail 1 44 1110",
    "find ok 0 0 1193046 9029 7 5 12", "find fail 1 255",
    "dres ok 0 0 4660", "dres fail 1 81 0", "dres long 1 0 0",
    "d mk ok 0 0 564", "d mk fail 1 82 0",
    "d rm ok 0 0", "d rm fail 1 83",
    "d gw ok 0 0 1110", "d gw fail 1 93 0",
    "d cd ok 0 0", "d cd fail 1 84",
    "d sp ok 0 0 1929 [leaf]", "d sp fail 1 94 0",
    "d op ok 0 0 8721 3", "d op fail 1 85",
    "d cr ok 0 0 8721 3", "d cr fail 1 86",
    "d rn ok 0 0", "d rn fail 1 87",
]
check("every filesystem shim returns 0/1 and sets gos_err on success and failure",
      lines == want, "\n".join(lines))
check("names reach the kernel as screen codes: save/delete/rename/create/open/load/find",
      names.get("save1", (None, None, None))[0] == scr("sv") and
      names.get("delete1") == scr("de") and
      names.get("rename1") == (scr("old"), scr("new")) and
      names.get("create1") == (scr("cr"), 16) and
      names.get("open1", (None, None))[0] == scr("op") and
      names.get("load1", (None, None))[1] == scr("lo") and
      names.get("find1", (None, None))[0] == scr("ff"),
      repr(names))
check("directory names reach the kernel as screen codes and kDirSplit returns ASCII leaf",
      names.get("d_res1") == scr("a/b") and names.get("d_mk1") == scr("newdir") and
      names.get("d_rm1") == scr("newdir") and names.get("d_cd1") == scr("/x") and
      names.get("d_sp1") == scr("/a/leaf") and names.get("d_op1", (None,))[0] == scr("/a/leaf") and
      names.get("d_cr1") == (scr("/a/n"), 16) and
      names.get("d_rn1") == scr("/a/old") and
      "leaf" in out,
      repr(names))
check("kReuReadAt copies its actual count and kReuDirEntry copies the entry and ASCII name back",
      names.get("read1", (None, None, None, None))[:3] == (names.get("open1", (None,))[1], 4, 8)
      and "dir1" in names,
      repr(names))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
