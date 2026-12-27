"""py65: read-only C stdio over fsread.lib.

Compiles tests/py65/c_stdio_probe.c with tools/cc-build.py and runs it with
the REU filesystem kernel entries (kReuOpen/kReuReadAt) served by Python
traps. Covers fopen("r"), fread/fgets/fgetc/fseek/ftell/rewind/fclose, direct
open/read/lseek/close, EOF and error cases, and checks that kReuOpen receives
the screen-coded name from the ASCII C string.

Usage: python tests/py65/c_stdio.py [root]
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


FILES = [("data", b"hello\nworld\n"), ("long", b"0123456789abcdefghijklmnopqrstuvwxyz")]

probe_name = "c_stdio_probe"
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
    want = (1 << ids["LIB_SCREEN"]) | (1 << ids["LIB_STDIO"]) | (1 << ids["LIB_FSREAD"])
    check("probe libMask has SCREEN+STDIO+FSREAD only (no FSWRITE)", mask == want,
          "got %04X want %04X" % (mask, want))

    t = CTask(ROOT, probe_name, page=0x60, is_com=True)
    files_by_id = {}
    open_calls = []
    read_calls = []

    def fail_open(name):
        t.mem[KARG + 6] = 6
        t._cflag(1)

    def kReuOpen():
        name_ptr = t._rd(KARG)
        rec_ptr = t._rd(KPTR)
        raw = bytes(t._cstr(name_ptr))
        name = "".join(from_screen(b) for b in raw)
        open_calls.append((name, raw == to_screen(name)))
        found = None
        for i, (fname, data) in enumerate(FILES):
            if fname == name:
                found = (i + 1, data)
                break
        if found is None:
            fail_open(name)
        else:
            fid, data = found
            files_by_id[fid] = data
            t._put_bytes(rec_ptr, [len(data) & 0xFF, len(data) >> 8, fid, 0, 0])
            t.mem[KARG + 6] = 0xFF
            t._cflag(0)
        t._clobber(a=True, x=True, y=True, kptr=True, srcptr=True)
        t._rts()

    def kReuReadAt():
        rec_ptr = t._rd(KARG)
        pos = t._rd(KARG + 2)
        count = t._rd(KARG + 6)
        dest = t._rd(KPTR)
        size = t.mem[rec_ptr] | (t.mem[rec_ptr + 1] << 8)
        fid = t.mem[rec_ptr + 2]
        data = files_by_id.get(fid, b"")
        read_calls.append((fid, pos, count))
        if pos >= size or pos >= len(data):
            actual = 0
        else:
            actual = min(count, len(data) - pos)
            for i in range(actual):
                t.mem[dest + i] = data[pos + i]
        t.mem[KARG + 6] = actual & 0xFF
        t.mem[KARG + 7] = actual >> 8
        t._cflag(0)
        t._clobber(a=True, x=True, y=True, srcptr=True)
        t._rts()

    t.traps[t.jt["kReuOpen"]] = kReuOpen
    t.traps[t.jt["kReuReadAt"]] = kReuReadAt
    t.run()
    out = "".join(t.out)
finally:
    if os.path.exists(probe_bin):
        os.remove(probe_bin)

lines = [l for l in out.splitlines() if l.strip()]
expected = [
    "read_before_open_fails", "write_before_open_fails",
    "fopen_r", "fread_hello", "ftell_5", "fgetc_nl", "fgets_line",
    "fgetc_eof", "fseek_set", "fseek_end", "rewind", "fseek_6",
    "fread_eof", "fread_at_eof", "fclose", "two_open", "two_read_f",
    "two_read_g", "two_pos_f", "two_pos_g", "long_clamp", "five_open",
    "sixth_emfile", "missing_enoent", "empty_einval", "long_name_einval",
    "path_einval", "write_mode_einval", "append_mode_einval",
    "rplus_mode_einval", "direct_open", "direct_lseek", "direct_read",
    "direct_write_fails", "direct_close", "close_bad", "fwrite_ro_fails",
    "reopen_pair",
]
fail_lines = [l for l in lines if l.startswith("FAIL ")]
ok_lines = [l[3:] for l in lines if l.startswith("ok ")]
check("probe printed every expected ok check", ok_lines == expected,
      "ok=%r lines=%r" % (ok_lines, lines))
check("probe printed no FAIL line", not fail_lines, fail_lines)
check("kReuOpen received screen-coded names",
      all(ok for _, ok in open_calls), open_calls)
check("kReuOpen saw missing file too",
      [n for n, _ in open_calls].count("nope") == 1, open_calls)
check("kReuOpen was not called for rejected names/modes",
      "123456789012" not in [n for n, _ in open_calls] and
      "a/b" not in [n for n, _ in open_calls] and
      "" not in [n for n, _ in open_calls], open_calls)
check("kReuReadAt was called for file reads", len(read_calls) > 8, len(read_calls))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
