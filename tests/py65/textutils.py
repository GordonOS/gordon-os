"""py65: C text utilities (more, manual, hex, grep, wc, sum) over a virtual FS."""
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


def crc16(data):
    crc = 0xFFFF
    for c in data:
        crc ^= c << 8
        for _ in range(8):
            crc = ((crc << 1) ^ 0x1021) & 0xFFFF if crc & 0x8000 else (crc << 1) & 0xFFFF
    return crc


def run(name, args, files, keys=()):
    t = CTask(ROOT, name, page=0x60, slot=1, is_com=True, args=args, keys=keys)
    filemap = {k: v for k, v in files.items()}

    def name_at(ptr):
        return "".join(from_screen(b) for b in bytes(t._cstr(ptr)))

    def fail_fs(code):
        t.mem[KARG + 6] = code
        t._cflag(1)
        t._clobber()
        t._rts()

    def fs_ok():
        t._cflag(0)
        t._clobber()
        t._rts()

    def fs_open():
        name, rec = name_at(t._rd(KARG)), t._rd(KPTR)
        data = filemap.get(name)
        if data is None:
            key = name[1:] if name.startswith("/") else name
            data = filemap.get(key)
        if data is None and "/" not in name:
            hits = [v for k, v in filemap.items() if k.rsplit("/", 1)[-1] == name]
            if len(hits) == 1:
                data = hits[0]
        if data is None:
            return fail_fs(6)
        t.mem[rec] = len(data) & 0xFF
        t.mem[rec + 1] = len(data) >> 8
        t.mem[rec + 2], t.mem[rec + 3], t.mem[rec + 4] = 0x10, 0, 0
        fs_ok()

    def fs_read_at():
        rec, pos = t._rd(KARG), t._rd(KARG + 2)
        ln, dest = t._rd(KARG + 6), t._rd(KPTR)
        base = t.mem[rec + 2] | (t.mem[rec + 3] << 8) | (t.mem[rec + 4] << 16)
        data = filemap.get("current") if base != 0x10 else None
        # the record base is the same magic for every fixture: recover file by size
        if data is None:
            for v in filemap.values():
                if len(v) == (t.mem[rec] | (t.mem[rec + 1] << 8)):
                    data = v
                    break
        if data is None:
            return fail_fs(6)
        n = max(0, min(ln, len(data) - pos))
        for i in range(n):
            t.mem[dest + i] = data[pos + i]
        t.mem[KARG + 6] = n & 0xFF
        t.mem[KARG + 7] = n >> 8
        fs_ok()

    t.traps[t.jt["kDirOpenPath"]] = fs_open
    t.traps[t.jt["kReuReadAt"]] = fs_read_at
    return t.run()


text = b"one two\nthree alpha\nfour\n"
binary = bytes(range(0x20, 0x44))
files = {"test.txt": text, "test.bin": binary, "manual.txt": b"manual short\n"}

out = run("wc", "test.txt", files)
check("wc counts lines, words and bytes", out == "3 5 25 test.txt", repr(out))

out = run("grep", "alpha test.txt", files)
check("grep reports file, line number and matching line",
      out == "test.txt:2: three alpha", repr(out))
out = run("grep", "zzz test.txt", files)
check("grep reports no match", out == "? no match", repr(out))

out = run("hex", "test.bin 0 4", files)
check("hex dumps an explicit range with hex and ASCII columns",
      out.startswith("0000: 20 21 22 23") and out.endswith('!"#'), repr(out))
out = run("hex", "test.bin 0 40", files)
hex_lines = out.splitlines()
check("hex rows are 8 bytes and fit 40 columns",
      all(len(l) <= 40 for l in hex_lines)
      and hex_lines[0].startswith("0000: 20 21 22 23 24 25 26 27")
      and hex_lines[1].startswith("0008: 28 29 2a 2b 2c 2d 2e 2f"),
      repr(out))

out = run("sum", "test.txt", files)
want = "%04x %d test.txt" % (crc16(text), len(text))
check("sum uses deterministic CRC-16/CCITT and byte count", out == want, "%r want %r" % (out, want))

out = run("more", "test.txt", files)
check("more prints a short text file", out == "one two\nthree alpha\nfour", repr(out))

long_text = ("".join("line %02d\n" % i for i in range(30))).encode()
out = run("manual", "", {"manual.txt": long_text}, keys=[to_screen("q")[0]])
check("manual pages manual.txt and q stops at the pause",
      "-- more --" in out and "line 20" in out and "line 29" not in out, repr(out[-120:]))

out = run("more", "missing.txt", files)
check("more reports a missing file", out == "? not found missing.txt", repr(out))

nested = dict(files)
nested["sub/nested.txt"] = text
out = run("wc", "sub/nested.txt", nested)
check("wc accepts an explicit path", out == "3 5 25 sub/nested.txt", repr(out))
out = run("grep", "alpha sub/nested.txt", nested)
check("grep accepts an explicit path",
      out == "sub/nested.txt:2: three alpha", repr(out))
out = run("wc", "/sub/nested.txt", nested)
check("wc accepts a rooted path", out == "3 5 25 /sub/nested.txt", repr(out))
out = run("wc", "nested.txt", nested)
check("bare name falls back to the unique basename", out == "3 5 25 nested.txt", repr(out))
out = run("sum", "sub/nested.txt", nested)
want = "%04x %d sub/nested.txt" % (crc16(text), len(text))
check("sum accepts an explicit path", out == want, "%r want %r" % (out, want))
out = run("more", "sub/nested.txt", nested)
check("more accepts an explicit path", out == "one two\nthree alpha\nfour", repr(out))
out = run("hex", "sub/nested.txt 0 4", nested)
check("hex accepts an explicit path", out.startswith("0000: 6f 6e 65 20"), repr(out))

def screencode_text(data):
    out = bytearray()
    for line in data.decode("ascii").splitlines():
        for ch in line.encode("ascii"):
            out.append(ch - 0x60 if 0x61 <= ch <= 0x7A else ch)
        out += b"\r\x00"
    return bytes(out)


sctext = screencode_text(text)
scfiles = dict(files)
scfiles["screen.txt"] = sctext
out = run("more", "screen.txt", scfiles)
check("more decodes screen-coded text", out == "one two\nthree alpha\nfour", repr(out))
out = run("grep", "alpha screen.txt", scfiles)
check("grep decodes screen-coded text",
      out == "screen.txt:2: three alpha", repr(out))
out = run("wc", "screen.txt", scfiles)
check("wc counts decoded screen-coded text and raw file bytes",
      out == "3 5 %d screen.txt" % len(sctext), repr(out))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
