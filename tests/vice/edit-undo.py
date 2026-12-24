"""`edit` undo / redo, and the 64 KB limits on a selection and a paste.

    python tests/vice/edit-undo.py --image temp/REU-test.bin

1. The oracle. A seeded file is saved as it loaded (`ubase`), edited -- typing,
   RETURN, a backspace run across a join, overtype, a full line's cascade, copy and
   paste, cut, and an edit after an undo -- and saved again (`uedit`). STOP+U until
   "no undo", saved (`uundo`): it must equal `ubase`. STOP+R until "no redo", saved
   (`uredo`): it must equal `uedit`. Along the way a typing run undoes in one step
   with the cursor back where it began, and an edit after an undo empties the redo
   stack.
2. The limits, on a file 13 bytes short of the 65,535-byte limit (`ubig`):
   * a paste whose clipboard alone would pass the limit is refused whole;
   * a paste into the last line, a full one, fits on paper but wraps into a new
     line (2 bytes more): it is taken back whole when the limit refuses it partway;
   * in mark mode, a cursor move that would make the selection bigger than the
     clipboard holds is refused: the cursor stays.
3. Typing into a full line at the limit (`ufull`, logical size 65,533 -- 2 bytes
   short of it, its one short line just above the last): a character typed into
   the last column of the full last line would push a character onto a new line,
   which the limit refuses, so the key is refused and nothing moves (nor adds an
   undo step); typed into the full line above the short one, it pushes that
   line's last character into the short line.

The log ends in PASS or FAIL lines; the script exits 1 on any FAIL.
"""
import shutil
import subprocess
import sys
import time

from vicetest import ROOT, Session, arg_parser, RETURN, DEL

HOME, STOP, DOWN, UP, RIGHT, LEFT, INST = 0x82, 0x83, 0x84, 0x85, 0x86, 0x87, 0x88
ED_LINES, ED_CURL, ED_CURC, ED_SIZE, ED_SELD = 12, 14, 16, 22, 63
SEL_MAX = 0xFFFF - 41

p = arg_parser(__doc__, "vice-edit-undo.txt")
a = p.parse_args()

work = ROOT / "temp" / "edit-undo"
work.mkdir(parents=True, exist_ok=True)
seeded = work / "seeded.bin"
shutil.copyfile(a.image, seeded)


def reufs(img, *args):
    return subprocess.run([sys.executable, str(ROOT / "tools" / "reufs.py"), "-i", str(img), *args],
                          capture_output=True, text=True)


def to_file(lines, last_eol=True):
    out = bytearray()
    for i, l in enumerate(lines):
        for ch in l:
            c = ord(ch)
            out.append(c - 0x60 if 0x61 <= c <= 0x7A else c)
        if last_eol or i < len(lines) - 1:
            out += b"\r\x00"
    return bytes(out)


def seed(name, lines, last_eol=True):
    f = work / name
    f.write_bytes(to_file(lines, last_eol))
    r = reufs(seeded, "--force", "put", str(f), "--name", name)
    if r.returncode:
        raise SystemExit("reufs put %s: %s" % (name, r.stderr.strip() or r.stdout.strip()))
    return f.stat().st_size


seed("uorig", ["undo line %02d " % i + "abcdefghij" * (i % 3) if i % 7 else "F%02d" % i + "f" * 37
               for i in range(40)])
# 1,560 full lines and one empty one, the last line full and unterminated (a final
# CR+NUL would load as one more, empty line): 62,400 characters + 2 x 1,561 lines =
# 65,522 bytes, 13 short of the limit
big = ["%04d" % i + "x" * 36 for i in range(1560)]
big.insert(1, "")
big_size = seed("ubig", big, last_eol=False)
# The same, with the short line just above the last and holding 11 characters:
# logical size ED_SIZE + 2 x ED_LINES = 65,533 (65,531 stored bytes without the
# last CR+NUL), 2 short of the limit
full = ["%04d" % i + "x" * 36 for i in range(1560)]
full.insert(1559, "short line.")
seed("ufull", full, last_eol=False)

a.image = str(seeded)
s = Session(a)
fails = []


def check(ok, what):
    s.log.append(("PASS " if ok else "FAIL ") + what)
    s.flush()
    print(("PASS " if ok else "FAIL ") + what, flush=True)
    if not ok:
        fails.append(what)


def keys(seq, gap=0.15):
    s.keys(seq, gap)


def typ(text):
    keys(list(text))


def status():
    time.sleep(0.6)
    return s.screen()[24]


def inst(name, lines=None):
    """The editor's instance buffer: its filename (screen codes) is at offset 0. The
    shell's command line holds the name too, so a line count, when given, decides."""
    pat = bytes(ord(c) - 0x60 if c.isalpha() else ord(c) for c in name) + b"\x00"
    heap = s.rd(0x1D40, 0x2000 - 0x1D40)
    j = -1
    while True:
        j = heap.find(pat, j + 1)
        if j < 0:
            return None
        if lines is None or heap[j + ED_LINES] | heap[j + ED_LINES + 1] << 8 == lines:
            return 0x1D40 + j


def field(base, off, n=2):
    b = s.rd(base + off, n)
    return int.from_bytes(b, "little")


def write_as(name):
    keys([STOP, "w"]); time.sleep(0.5); typ(name); keys([RETURN]); time.sleep(2.0)


try:
    # --- 1. the oracle ---
    s.cmd("run edit uorig", 4)
    write_as("ubase")
    ib = inst("ubase")
    check(ib is not None, "instance found")

    keys([DOWN] * 3); typ("hello ")                       # a typing run at (3, 0)
    keys([STOP, "u"]); time.sleep(0.8)
    check((field(ib, ED_CURL), field(ib, ED_CURC, 1)) == (3, 0), "undo of a typing run: cursor back at 3,0")
    keys([STOP, "r"]); time.sleep(0.8)
    check((field(ib, ED_CURL), field(ib, ED_CURC, 1)) == (3, 6), "redo of it: cursor at 3,6")
    keys([RETURN])                                       # split
    keys([DOWN] * 3, 0.1); keys([HOME]); typ("abc")
    keys([HOME, DEL, DEL, DEL])                          # join, then backspaces
    keys([INST]); typ("OVR"); keys([INST])               # overtype
    keys([DOWN] * 6, 0.1); keys([HOME]); typ("Q")        # into a full line: the cascade
    keys([STOP, "m"]); keys([DOWN] * 3); keys([RIGHT] * 4); keys([STOP, "y"])
    keys([DOWN] * 5, 0.1); keys([STOP, "p"]); time.sleep(1.0)
    keys([UP] * 10, 0.1); keys([STOP, "m"]); keys([DOWN] * 2); keys([STOP, "k"]); time.sleep(1.0)
    typ("x"); keys([STOP, "u"]); typ("y")                # an edit after an undo
    keys([STOP, "r"])
    check("no redo" in status(), "an edit after an undo empties the redo stack")
    typ("end")
    write_as("uedit")

    for _ in range(25):
        keys([STOP, "u"], 0.4)
    check("no undo" in status(), "undo runs out with 'no undo'")
    write_as("uundo")
    for _ in range(25):
        keys([STOP, "r"], 0.4)
    check("no redo" in status(), "redo runs out with 'no redo'")
    write_as("uredo")
    keys([STOP, "q"]); time.sleep(1.5)

    # --- 2. the limits ---
    s.cmd("run edit ubig", 25)
    for _ in range(20):
        ib = inst("ubig", len(big))
        if ib is not None:
            break
        time.sleep(3.0)
    if ib is None:
        heap = s.rd(0x1D40, 0x2000 - 0x1D40)
        j = -1
        while (j := heap.find(b"\x15\x02\x09\x07\x00", j + 1)) >= 0:
            s.log.append("-- ubig at %04x: lines %d" % (0x1D40 + j, heap[j + 12] | heap[j + 13] << 8))
        s.log.append("-- status: " + status())
    check(ib is not None, "ubig loaded: %d lines" % len(big))
    if ib is None:
        raise SystemExit(1)
    size0, lines0 = field(ib, ED_SIZE), field(ib, ED_LINES)

    keys([STOP, "m"]); keys([DOWN] * 60, 0.35); time.sleep(1.0)       # each move redraws the window
    check(field(ib, ED_CURL) == 60, "a 60-line selection (2,520 bytes)")
    keys([STOP, "y"]); time.sleep(2.0)
    keys([STOP, "p"])
    st = status()
    check("too big" in st and (field(ib, ED_SIZE), field(ib, ED_LINES)) == (size0, lines0),
          "a paste past the limit is refused whole (%s)" % st.strip())

    last = len(big) - 1                                  # to the last line, a full one
    for _ in range(40):
        cur = field(ib, ED_CURL)
        if cur >= last:
            break
        keys([DOWN] * min(100, last - cur), 0.03)
        time.sleep(1.0)
    check(field(ib, ED_CURL) == last, "at the last line")
    keys([HOME]); keys([STOP, "m"]); keys([RIGHT] * 11, 0.35); time.sleep(1.0)
    check(field(ib, ED_CURC, 1) == 11, "a 12-byte selection")
    keys([STOP, "y"]); time.sleep(1.0)
    keys([HOME]); keys([STOP, "p"]); time.sleep(3.0)
    st = status()
    check("too big" in st and (field(ib, ED_SIZE), field(ib, ED_LINES)) == (size0, lines0),
          "a paste that wraps past the limit is taken back whole (%s)" % st.strip())

    keys([UP, HOME]); time.sleep(0.5)                      # line last-1: a line below it to refuse
    keys([STOP, "m"]); time.sleep(0.5)
    s.poke(ib + ED_SELD, (SEL_MAX - 2).to_bytes(3, "little"))
    keys([RIGHT, RIGHT], 0.4); time.sleep(0.5)
    check(field(ib, ED_CURC, 1) == 2 and field(ib, ED_SELD, 3) == SEL_MAX,
          "the selection reaches the clipboard's size")
    keys([RIGHT], 0.4); keys([DOWN], 0.4); time.sleep(0.5)
    check((field(ib, ED_CURL), field(ib, ED_CURC, 1)) == (last - 1, 2) and field(ib, ED_SELD, 3) == SEL_MAX,
          "past it the cursor stops (right and down refused)")
    keys([LEFT]); time.sleep(0.5)
    check(field(ib, ED_CURC, 1) == 1, "a move back shrinks it")
    keys([STOP, "m"]); keys([STOP, "q"]); keys(["q"]); time.sleep(1.5)

    # --- 3. typing into a full line at the limit ---
    s.cmd("run edit ufull", 25)
    for _ in range(20):
        ib = inst("ufull", len(full))
        if ib is not None:
            break
        time.sleep(3.0)
    check(ib is not None, "ufull loaded: %d lines" % len(full))
    if ib is None:
        raise SystemExit(1)
    size0, lines0 = field(ib, ED_SIZE), field(ib, ED_LINES)
    last = len(full) - 1
    for _ in range(40):
        cur = field(ib, ED_CURL)
        if cur >= last:
            break
        keys([DOWN] * min(100, last - cur), 0.03)
        time.sleep(1.0)
    keys([HOME]); keys([RIGHT] * 39, 0.1); time.sleep(0.5)
    check((field(ib, ED_CURL), field(ib, ED_CURC, 1)) == (last, 39), "at the last column of the last line")
    typ("z"); time.sleep(0.8)
    check((field(ib, ED_CURL), field(ib, ED_CURC, 1)) == (last, 39)
          and (field(ib, ED_SIZE), field(ib, ED_LINES)) == (size0, lines0),
          "a key there is refused: the cursor stays and nothing changes")
    keys([STOP, "u"], 0.5); time.sleep(0.8)
    check("no undo" in status(), "a refused key adds no undo step")
    keys([UP, UP], 0.4); time.sleep(0.5)
    check((field(ib, ED_CURL), field(ib, ED_CURC, 1)) == (last - 2, 39), "two lines up, at the last column")
    typ("z"); time.sleep(0.8)
    check((field(ib, ED_CURL), field(ib, ED_CURC, 1)) == (last - 1, 0)
          and (field(ib, ED_SIZE), field(ib, ED_LINES)) == (size0 + 1, lines0),
          "a key there pushes a character into the short line below")
    keys([STOP, "q"]); keys(["q"]); time.sleep(1.5)
finally:
    s.close()

time.sleep(2.0)
out = work / "out"
out.mkdir(exist_ok=True)
files = {}
for name in ("ubase", "uedit", "uundo", "uredo"):
    target = out / name
    target.unlink(missing_ok=True)
    r = reufs(s.image, "get", name, str(target))
    files[name] = target.read_bytes() if not r.returncode and target.exists() else None
    s.log.append("-- file %s: %s" % (name, "missing" if files[name] is None else "%d bytes" % len(files[name])))
check(files["ubase"] is not None and files["ubase"] != files["uedit"], "the edit changed the file")
check(files["uundo"] is not None and files["uundo"] == files["ubase"], "undo everything gives the original back")
check(files["uredo"] is not None and files["uredo"] == files["uedit"], "redo everything gives the edit back")
s.flush()
print("wrote", s.out)
sys.exit(1 if fails else 0)
