"""py65: fixed-size C stdio writes over fswrite.lib and fopen_sized.

Compiles and runs tests/py65/c_stdio_write_probe.c with kReuCreate/kReuOpen/
kReuReadAt/kReuWriteAt served by Python traps over mutable virtual files.
Covers fopen("r+"), direct O_WRONLY/O_RDWR, fopen_sized create/capacity/
duplicate/errors, and the derived LIB_FSREAD+LIB_FSWRITE mask.

Usage: python tests/py65/c_stdio_write.py [root]
"""
import contextlib
import importlib.util
import io
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65c import CTask, KARG, KPTR  # noqa: E402
from py65prolog import from_screen, to_screen  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


probe_name = "c_stdio_write_probe"
probe_bin = os.path.join(ROOT, "tasks-out", probe_name + ".bin")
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
        "ccOpt": ["whole-program", "gos-stack-opt", "gos-peephole"],
    }
    with contextlib.redirect_stdout(io.StringIO()):
        ccbuild.build_one(task, ccbuild.find_cc65(None), keep=False, verbose=False)

    with open(probe_bin, "rb") as fh:
        hdr = fh.read(256)
    mask = int.from_bytes(hdr[10:13], "little")
    import gordon_facts as gf
    ids = gf.lib_ids(root=ROOT)
    want = (1 << ids["LIB_SCREEN"]) | (1 << ids["LIB_STDIO"]) | \
           (1 << ids["LIB_FSREAD"]) | (1 << ids["LIB_FSWRITE"])
    check("write probe libMask has SCREEN+STDIO+FSREAD+FSWRITE", mask == want,
          "got %04X want %04X" % (mask, want))

    t = CTask(ROOT, probe_name, page=0x60, is_com=True)
    files = {}
    next_id = [0]

    def screen_name(ptr):
        raw = bytes(t._cstr(ptr))
        return "".join(from_screen(b) for b in raw), raw == to_screen(
            "".join(from_screen(b) for b in raw))

    def add_file(name, data):
        next_id[0] += 1
        files[name] = {"id": next_id[0], "data": bytearray(data)}
        return files[name]

    def by_id(fid):
        for f in files.values():
            if f["id"] == fid:
                return f
        return None

    add_file("data", b"hello\nworld\n")
    add_file("long", b"0123456789abcdefghijklmnopqrstuvwxyz")
    calls = []

    def fs_fail(code):
        t.mem[KARG + 6] = code
        t._cflag(1)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def kReuOpen():
        name, good = screen_name(t._rd(KARG))
        calls.append(("open", name, good))
        rec_ptr = t._rd(KPTR)
        f = files.get(name)
        if f is None:
            fs_fail(6)
            return
        data = f["data"]
        t._put_bytes(rec_ptr, [len(data) & 0xFF, len(data) >> 8,
                               f["id"], 0, 0])
        t.mem[KARG + 6] = 0xFF
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def kReuCreate():
        name, good = screen_name(t._rd(KARG))
        size = t._rd(KARG + 2)
        calls.append(("create", name, size, good))
        if not name or len(name) > 11 or "/" in name:
            fs_fail(3)
            return
        if size == 0:
            fs_fail(5)
            return
        if name in files:
            fs_fail(0)
            return
        add_file(name, bytes(size))
        t.mem[KARG + 6] = 0
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def kReuFindFile():
        name, good = screen_name(t._rd(KARG))
        calls.append(("find", name, good))
        f = files.get(name)
        if f is None:
            t._cflag(1)
            t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
            t._rts()
            return
        off = f["id"]
        size = len(f["data"])
        t.mem[0x426A], t.mem[0x426B], t.mem[0x426C] = off & 0xFF, (off >> 8) & 0xFF, (off >> 16) & 0xFF
        t.mem[0x426D], t.mem[0x426E] = size & 0xFF, size >> 8
        t._clobber(a=False, x=False, y=False, kptr=True, srcptr=True)
        t.mpu.a, t.mpu.x, t.mpu.y = 1, 0, 0
        t._cflag(0)
        t._rts()

    def kReuReadAt():
        rec_ptr = t._rd(KARG)
        pos = t._rd(KARG + 2)
        count = t._rd(KARG + 6)
        dest = t._rd(KPTR)
        fid = t.mem[rec_ptr + 2]
        f = by_id(fid)
        if f is None:
            fs_fail(6)
            return
        data = f["data"]
        actual = max(0, min(count, len(data) - pos)) if pos < len(data) else 0
        for i in range(actual):
            t.mem[dest + i] = data[pos + i]
        t.mem[KARG + 6] = actual & 0xFF
        t.mem[KARG + 7] = actual >> 8
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, srcptr=True)
        t._rts()

    def kReuWriteAt():
        rec_ptr = t._rd(KARG)
        pos = t._rd(KARG + 2)
        count = t._rd(KARG + 6)
        src = t._rd(KPTR)
        fid = t.mem[rec_ptr + 2]
        f = by_id(fid)
        calls.append(("write", fid, pos, count))
        if f is None:
            fs_fail(6)
            return
        data = f["data"]
        if pos + count > len(data):
            fs_fail(7)
            return
        for i in range(count):
            data[pos + i] = t.mem[src + i]
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, srcptr=True)
        t._rts()

    t.traps[t.jt["kReuOpen"]] = kReuOpen
    t.traps[t.jt["kReuFindFile"]] = kReuFindFile
    t.traps[t.jt["kReuCreate"]] = kReuCreate
    t.traps[t.jt["kReuReadAt"]] = kReuReadAt
    t.traps[t.jt["kReuWriteAt"]] = kReuWriteAt
    t.run()
    out = "".join(t.out)
finally:
    if os.path.exists(probe_bin):
        os.remove(probe_bin)

lines = [l for l in out.splitlines() if l.strip()]
expected = [
    "rplus_open", "rplus_read_head", "rplus_seek_set", "rplus_write",
    "rplus_seek_read", "rplus_reread", "rplus_seek_end", "rplus_capacity",
    "rplus_close", "rplus_persist", "ro_fwrite_ebadf", "w_einval",
    "wplus_einval", "a_einval", "aplus_einval", "direct_wronly_open",
    "direct_wronly_seek", "direct_wronly_write", "direct_wronly_read",
    "direct_wronly_close", "direct_rdwr_open", "direct_rdwr_seek",
    "direct_rdwr_write", "direct_rdwr_seek2", "direct_rdwr_read",
    "direct_rdwr_close", "sized_create", "sized_write", "sized_capacity",
    "sized_write_more", "sized_close", "sized_reopen", "sized_content",
    "sized_duplicate", "sized_zero", "sized_long_name", "sized_empty_name",
    "sized_path",
    "sized_rw_create", "sized_rw_size8", "sized_rw_seek0",
    "sized_rw_zero_tail", "sized_rw_seek0b", "sized_rw_write",
    "sized_rw_seek0c", "sized_rw_reread", "sized_rw_close",
    "sized_rw_persist", "sized_rw_duplicate",
    "append_create", "append_write_at_used", "append_write_more",
    "append_close", "append_content", "append_reopen", "append_continue",
    "append_capacity", "append_close2", "append_persist",
    "append_used_too_big", "append_size_mismatch",
    "append_rw_create", "append_rw_write", "append_rw_seek0",
    "append_rw_read_zero", "append_rw_seek2", "append_rw_read_a",
    "append_rw_append_anywhere", "append_rw_seek2b", "append_rw_reread",
    "append_rw_eof", "append_rw_seek_end", "append_rw_close",
    "append_rw_persist",
    "rplus_missing", "direct_create_rejected", "direct_trunc_rejected",
]
fail_lines = [l for l in lines if l.startswith("FAIL ")]
ok_lines = [l[3:] for l in lines if l.startswith("ok ")]
check("write probe printed every expected ok check", ok_lines == expected,
      "ok=%r lines=%r" % (ok_lines, lines))
check("write probe printed no FAIL line", not fail_lines, fail_lines)
check("kReuOpen/kReuCreate saw screen-coded names",
      all(good for name, good in [(c[1], c[2]) for c in calls if c[0] == "open"] +
          [(c[1], c[3]) for c in calls if c[0] == "create"]), calls)
check("kReuCreate created the fresh file", any(
    c[0] == "create" and c[1] == "fresh" and c[2] == 8 for c in calls), calls)
data = files["data"]["data"]
check("written contents persisted in the virtual file",
      bytes(data[:12]) == b"hello\nWORLD\n", bytes(data[:12]))
fresh = files.get("fresh", {}).get("data", b"")
check("fresh file has the written prefix and zero tail",
      bytes(fresh) == b"abcde\x00\x00\x00", bytes(fresh))
check("sized_rw persisted abc and zero tail",
      bytes(files["rwfresh"]["data"]) == b"abc\x00\x00\x00\x00\x00",
      bytes(files["rwfresh"]["data"]))
check("append persisted logical content after two opens",
      bytes(files["app"]["data"]) ==
      b"\x00\x00\x00defghi\x00\x00\x00", bytes(files["app"]["data"]))
check("append_rw persisted ABC at the logical offsets",
      bytes(files["apprw"]["data"]) ==
      b"\x00\x00ABC\x00\x00\x00\x00\x00", bytes(files["apprw"]["data"]))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
