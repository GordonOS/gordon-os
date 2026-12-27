"""py65: path-aware C stdio and directory/mutation functions over dir.lib.

Compiles and runs tests/py65/c_stdio_path_probe.c with the dir.lib and
fsread/fswrite kernel entries served by Python traps over a small virtual
directory tree. Covers fopen_path/open_path, the *_path sized wrappers,
remove/rename (flat and path), mkdir/rmdir/chdir/getcwd and the derived
LIB_DIR/FSREAD/FSWRITE mask.

Usage: python tests/py65/c_stdio_path.py [root]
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


def norm(path, cwd):
    if path.startswith("/"):
        parts = []
    else:
        parts = [] if cwd == "/" else cwd.strip("/").split("/")
    for comp in path.split("/"):
        if comp in ("", "."):
            continue
        if comp == "..":
            if parts:
                parts.pop()
            continue
        parts.append(comp)
    return "/" + "/".join(parts)


def parent_of(path):
    if path == "/":
        return "/"
    head = path.rsplit("/", 1)[0]
    return head or "/"


def base_of(path):
    return path.rsplit("/", 1)[-1]


probe_name = "c_stdio_path_probe"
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
           (1 << ids["LIB_FSREAD"]) | (1 << ids["LIB_FSWRITE"]) | \
           (1 << ids["LIB_DIR"])
    check("path probe libMask has SCREEN+STDIO+FSREAD+FSWRITE+DIR", mask == want,
          "got %04X want %04X" % (mask, want))

    t = CTask(ROOT, probe_name, page=0x60, is_com=True)
    cwd = ["/"]
    dirs = {0: "/"}
    path_dir = {"/": 0}
    next_slot = [1]
    files = {}
    next_fid = [0]

    def add_dir(path):
        slot = next_slot[0]
        next_slot[0] += 1
        dirs[slot] = path
        path_dir[path] = slot
        return slot

    def add_file(path, data, ro=False):
        next_fid[0] += 1
        files[path] = {"id": next_fid[0], "data": bytearray(data), "ro": ro}

    def sname(ptr):
        raw = bytes(t._cstr(ptr))
        return "".join(from_screen(b) for b in raw)

    def fail(code):
        t.mem[KARG + 6] = code
        t._cflag(1)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def ok():
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def write_rec(ptr, f):
        data = f["data"]
        t._put_bytes(ptr, [len(data) & 0xFF, len(data) >> 8, f["id"], 0, 0])

    add_dir("/sub")                 # slot 1
    add_file("/sub/file", b"hello\n")
    add_file("/sub/ro", b"readonly", ro=True)
    add_file("/flat", b"flat")
    add_file("/flat2", b"two")
    add_file("/ro2", b"ro", ro=True)

    def kDirOpenPath():
        path = norm(sname(t._rd(KARG)), cwd[0])
        rec = t._rd(KPTR)
        if path in dirs.values():
            fs_fail(8)
            return
        f = files.get(path)
        if f is None:
            fs_fail(1)
            return
        write_rec(rec, f)
        t.mem[KARG + 6] = 0
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def fs_fail(code):
        t.mem[KARG + 6] = code
        t._cflag(1)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def kDirCreatePath():
        path = norm(sname(t._rd(KARG)), cwd[0])
        size = t._rd(KARG + 2)
        rec = t._rd(KPTR)
        if len(path) > 31:
            fs_fail(0)
            return
        if path in dirs.values() or path in files:
            fs_fail(2)
            return
        if parent_of(path) not in dirs.values():
            fs_fail(1)
            return
        add_file(path, bytes(size))
        write_rec(rec, files[path])
        t.mem[KARG + 6] = 0
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def kDirMkdir():
        path = norm(sname(t._rd(KARG)), cwd[0])
        if not path or len(path) > 31 or path in dirs.values() or path in files:
            if path in dirs.values() or path in files:
                fs_fail(2)
            else:
                fs_fail(0)
            return
        if parent_of(path) not in dirs.values():
            fs_fail(1)
            return
        slot = add_dir(path)
        t.mem[KARG + 2], t.mem[KARG + 3] = slot & 0xFF, slot >> 8
        t.mem[KARG + 6] = 0
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def kDirRmdir():
        path = norm(sname(t._rd(KARG)), cwd[0])
        if path not in path_dir:
            fs_fail(1)
            return
        if path == "/" or path == cwd[0]:
            fs_fail(4)
            return
        pref = path + "/"
        if any(p.startswith(pref) for p in list(dirs.values()) + list(files)):
            fs_fail(3)
            return
        slot = path_dir.pop(path)
        dirs.pop(slot, None)
        t.mem[KARG + 6] = 0
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def kDirGetCwd():
        slot = path_dir[cwd[0]]
        t.mem[KARG + 2], t.mem[KARG + 3] = slot & 0xFF, slot >> 8
        t.mem[KARG + 6] = 0
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def kDirSetCwd():
        path = norm(sname(t._rd(KARG)), cwd[0])
        if path not in path_dir:
            fs_fail(1)
            return
        cwd[0] = path
        t.mem[KARG + 6] = 0
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def kDirSplit():
        path = norm(sname(t._rd(KARG)), cwd[0])
        leaf = base_of(path)
        par = parent_of(path)
        if path == "/" or par not in path_dir or not leaf:
            fs_fail(1 if par not in path_dir else 0)
            return
        slot = path_dir[par]
        t.mem[KARG + 2], t.mem[KARG + 3] = slot & 0xFF, slot >> 8
        t._put_bytes(0x0C00, to_screen(leaf) + b"\0")
        t.mem[KARG + 4], t.mem[KARG + 5] = 0x00, 0x0C
        t.mem[KARG + 6] = 0
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def kDirRenamePath():
        old = norm(sname(t._rd(KARG)), cwd[0])
        new = norm(sname(t._rd(KARG + 2)), cwd[0])
        if old not in files and old not in path_dir:
            fs_fail(1)
            return
        if new in files or new in path_dir:
            fs_fail(2)
            return
        if old in files:
            if files[old]["ro"]:
                fs_fail(7)
                return
            files[new] = files.pop(old)
        else:
            if new.startswith(old + "/"):
                fs_fail(10)
                return
            old_slot = path_dir.pop(old)
            dirs[old_slot] = new
            path_dir[new] = old_slot
            for p, s in list(path_dir.items()):
                if p.startswith(old + "/"):
                    np = new + p[len(old):]
                    del path_dir[p]
                    path_dir[np] = s
                    dirs[s] = np
            for p in list(files):
                if p.startswith(old + "/"):
                    files[new + p[len(old):]] = files.pop(p)
        t.mem[KARG + 6] = 0
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def find_by_base(name):
        for path, f in files.items():
            if base_of(path) == name:
                return path, f
        return None, None

    def kReuDelete():
        name = sname(t._rd(KARG))
        path, f = find_by_base(name)
        if f is None:
            fs_fail(0)
            return
        if f["ro"]:
            fs_fail(8)
            return
        del files[path]
        t.mem[KARG + 6] = 0
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def kReuRename():
        old = sname(t._rd(KARG))
        new = sname(t._rd(KARG + 2))
        path, f = find_by_base(old)
        if f is None:
            fs_fail(0)
            return
        if find_by_base(new)[1] is not None:
            fs_fail(1)
            return
        if f["ro"]:
            fs_fail(8)
            return
        dirp = parent_of(path)
        files[(dirp if dirp != "/" else "") + "/" + new] = files.pop(path)
        t.mem[KARG + 6] = 0
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def by_fid(fid):
        for f in files.values():
            if f["id"] == fid:
                return f
        return None

    def kReuReadAt():
        rec = t._rd(KARG)
        pos = t._rd(KARG + 2)
        count = t._rd(KARG + 6)
        dest = t._rd(KPTR)
        fid = t.mem[rec + 2]
        f = by_fid(fid)
        if f is None:
            fs_fail(6)
            return
        data = f["data"]
        actual = max(0, min(count, len(data) - pos)) if pos < len(data) else 0
        for i in range(actual):
            t.mem[dest + i] = data[pos + i]
        t.mem[KARG + 6], t.mem[KARG + 7] = actual & 0xFF, actual >> 8
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, srcptr=True)
        t._rts()

    def kReuWriteAt():
        rec = t._rd(KARG)
        pos = t._rd(KARG + 2)
        count = t._rd(KARG + 6)
        src = t._rd(KPTR)
        fid = t.mem[rec + 2]
        f = by_fid(fid)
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

    def kReuDirEntry():
        index = t.mpu.a | (t.mpu.x << 8)
        if index not in dirs or dirs[index] == "/":
            t._cflag(1)
            t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
            t._rts()
            return
        path = dirs[index]
        name = base_of(path)
        buf = t._rd(KPTR)
        t._put_bytes(buf, to_screen(name) + b"\0")
        par = path_dir[parent_of(path)]
        t.mem[KARG], t.mem[KARG + 1] = 0, 0
        t.mem[KARG + 2] = 0x10
        t.mem[KARG + 3], t.mem[KARG + 4], t.mem[KARG + 5] = 0, 0, 0
        t.mem[KARG + 6], t.mem[KARG + 7] = par & 0xFF, par >> 8
        t._cflag(0)
        t._clobber(a=True, x=True, y=True)
        t._rts()

    t.traps[t.jt["kDirOpenPath"]] = kDirOpenPath
    t.traps[t.jt["kDirCreatePath"]] = kDirCreatePath
    t.traps[t.jt["kDirMkdir"]] = kDirMkdir
    t.traps[t.jt["kDirRmdir"]] = kDirRmdir
    t.traps[t.jt["kDirGetCwd"]] = kDirGetCwd
    t.traps[t.jt["kDirSetCwd"]] = kDirSetCwd
    t.traps[t.jt["kDirSplit"]] = kDirSplit
    t.traps[t.jt["kDirRenamePath"]] = kDirRenamePath
    t.traps[t.jt["kReuDelete"]] = kReuDelete
    t.traps[t.jt["kReuRename"]] = kReuRename
    t.traps[t.jt["kReuReadAt"]] = kReuReadAt
    t.traps[t.jt["kReuWriteAt"]] = kReuWriteAt
    t.traps[t.jt["kReuDirEntry"]] = kReuDirEntry
    t.run()
    out = "".join(t.out)
finally:
    if os.path.exists(probe_bin):
        os.remove(probe_bin)

lines = [l for l in out.splitlines() if l.strip()]
expected = [
    "path_fopen_r", "path_fopen_read", "path_fopen_rplus",
    "path_fopen_write", "path_fopen_reread", "path_fopen_missing",
    "path_fopen_w_einval", "path_fopen_long", "path_open_rdonly",
    "path_open_read", "path_open_close", "path_open_create_reject",
    "path_open_wronly", "path_open_seek", "path_open_write",
    "path_sized_create", "path_sized_write", "path_sized_dup",
    "path_sized_rw", "path_sized_rw_write", "path_sized_rw_read",
    "path_append_create", "path_append_write", "path_append_reopen",
    "path_append_content", "mkdir_path", "mkdir_exists", "mkdir_bad_path",
    "chdir_path", "getcwd_path", "getcwd_small", "chdir_root",
    "getcwd_root", "remove_file_path", "remove_missing_path",
    "remove_file_bare", "remove_file_bare_missing", "remove_readonly",
    "remove_nonempty_dir", "remove_empty_dir", "rename_path",
    "rename_path_reread", "rename_path_content", "rename_missing",
    "rename_exists", "rename_flat", "rename_flat_missing",
    "rename_flat_ro", "rmdir_nonempty", "rmdir_root", "mkdir_tmp",
    "rmdir_tmp", "rmdir_missing", "chdir_missing",
]
fail_lines = [l for l in lines if l.startswith("FAIL ")]
ok_lines = [l[3:] for l in lines if l.startswith("ok ")]
check("path probe printed every expected ok check", ok_lines == expected,
      "ok=%r lines=%r" % (ok_lines, lines))
check("path probe printed no FAIL line", not fail_lines, fail_lines)
check("directory tree reflects mkdir/rmdir/chdir",
      "/sub/dir" not in path_dir and "/tmpdir" not in path_dir and
      "/sub" in path_dir and cwd[0] == "/", (path_dir, cwd))
check("path file operations updated virtual files",
      "/sub/new" not in files and "/sub/dir" not in files and
      "/sub/moved" in files and bytes(files["/sub/moved"]["data"])[:5] ==
      b"HELLO", (sorted(files), bytes(files.get("/sub/moved", {}).get("data", b""))))
check("flat remove renamed files correctly",
      "/flat" not in files and "/sub/rw" in files and "/sub/app" in files and
      "/flat3" in files, sorted(files))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
