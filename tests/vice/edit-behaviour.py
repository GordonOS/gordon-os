"""`edit`: a scripted session whose saved files and screens are the behaviour to keep.

    python tests/vice/edit-behaviour.py --image temp/REU-test.bin [--big] [...]

The session seeds files into a copy of the image (`tools/reufs.py put`), drives `edit`
through the keyboard -- typing, a full-line cascade, DEL and the join at column 0,
RETURN, the cursor keys, HOME, INST/overtype, scrolling past the 24- and 48-line
boundaries, mark / copy / cut / paste, clear, write-as, and saving an empty document --
and saves after each part. When VICE has written the image back, every saved file is
read out of it. The log holds:

* `== <step>`: the document window (rows 0-23) after the step. Row 24, the status bar,
  is left out, because its position field is the one place the layout may change;
* `-- file <name>`: each saved file, one line per document line (CR+NUL split), with
  its byte count, or `missing`.

Run it on two builds and diff the logs: the same session must give the same log.
`--big` adds the large-file part, which only a build with REU-backed documents can
pass: a 60 KB file is loaded, edited at its top, middle and end, and saved back.
"""
import shutil
import subprocess
import sys
import time
from pathlib import Path

from vicetest import ROOT, Session, arg_parser, RETURN, DEL

HOME, STOP, DOWN, UP, RIGHT, LEFT, INST = 0x82, 0x83, 0x84, 0x85, 0x86, 0x87, 0x88

p = arg_parser(__doc__, "vice-edit-behaviour.txt")
p.add_argument("--big", action="store_true", help="add the large-file part (REU-backed builds only)")
a = p.parse_args()

work = ROOT / "temp" / "edit-behaviour"
work.mkdir(parents=True, exist_ok=True)
seeded = work / "seeded.bin"
shutil.copyfile(a.image, seeded)


def reufs(*args):
    r = subprocess.run([sys.executable, str(ROOT / "tools" / "reufs.py"), "-i", str(seeded), "--force", *args],
                       capture_output=True, text=True)
    if r.returncode:
        raise SystemExit("reufs %s: %s" % (" ".join(args), r.stderr.strip() or r.stdout.strip()))


def to_file(lines):
    """Text lines -> the editor's file format: screen codes, CR+NUL after each line."""
    out = bytearray()
    for l in lines:
        for ch in l:
            c = ord(ch)
            out.append(c - 0x60 if 0x61 <= c <= 0x7A else c)
        out += b"\r\x00"
    return bytes(out)


def seed(name, lines):
    f = work / name
    f.write_bytes(to_file(lines))
    reufs("put", str(f), "--name", name)


SEEDS = {
    "e30": ["line %02d of thirty, with some words" % i for i in range(30)],
    "e60": ["sixty %02d" % i + " abcdefghij" * (i % 4) for i in range(60)],
    "efull": ["x" * 40, "y" * 40, "z" * 40, "short"],
}
for n, ls in SEEDS.items():
    seed(n, ls)
if a.big:
    big = ["big line %05d " % i + "lorem ipsum dolor sit"[: i % 22] for i in range(2300)]
    seed("ebig", big)

a.image = str(seeded)
s = Session(a)
saved = []


def keys(seq, gap=0.12):
    s.keys(seq, gap)


def typ(text):
    keys(list(text))


def window(tag):
    """Rows 0-23 of the screen into the log."""
    time.sleep(0.5)
    rows = s.screen()[:24]
    while rows and not rows[-1].strip():
        rows.pop()
    s.log.append("== " + tag)
    s.log.extend("   |" + r for r in rows)
    s.flush()
    print("step:", tag, flush=True)


def save():
    keys([STOP, "s"]); time.sleep(1.5)


def quit_edit():
    """STOP+Q after a save: the document is unmodified, so it quits at once."""
    keys([STOP, "q"]); time.sleep(1.5)


def run_edit(name, wait=4.0):
    s.cmd("run edit " + name, wait)
    saved.append(name)


try:
    # --- 1. a new document: typing, RETURN, a full line's cascade, DEL and the join ---
    run_edit("enew")
    typ("hello world"); keys([RETURN])
    typ("a" * 40)                            # fills the line; the cursor wraps
    typ("bc")
    keys([UP, HOME]); typ("Q")               # insert at the start of a full line: cascade
    keys([DOWN, DOWN, HOME, DEL])            # DEL at column 0: join
    keys([RETURN, RETURN]); typ("third")
    keys([INST]); keys([HOME]); typ("TH"); keys([INST])
    keys([LEFT, LEFT, DEL, DEL]); typ("xy")
    window("1. new document")
    save(); quit_edit()

    # --- 2. thirty lines: insert at the top, delete, scroll past 24, edit the end ---
    run_edit("e30")
    keys([RETURN, RETURN]); typ("top"); keys([UP]); typ("first")
    keys([DOWN] * 26); typ("<26>")
    window("2. thirty lines, scrolled")
    keys([DOWN] * 10); typ(" end")
    keys([HOME, DEL, DEL])                    # join twice at the bottom
    keys([UP] * 30); keys([HOME]); keys([DEL])
    window("2. thirty lines, back at the top")
    save(); quit_edit()

    # --- 3. sixty lines: mark, copy, paste across the 24/48 boundaries, cut ---
    run_edit("e60")
    keys([DOWN] * 20, 0.08)
    keys([STOP, "m"]); keys([DOWN] * 6); keys([RIGHT] * 5); keys([STOP, "y"])
    keys([DOWN] * 25, 0.08); keys([STOP, "p"])
    window("3. sixty lines, pasted at 51")
    keys([UP] * 40, 0.08); keys([STOP, "m"]); keys([DOWN] * 3); keys([STOP, "k"])
    window("3. sixty lines, cut")
    keys([DOWN] * 30, 0.08); keys([STOP, "p"])
    save(); quit_edit()

    # --- 4. full lines: typing into a full line, overtype at col 39, joins of full lines ---
    run_edit("efull")
    keys([RIGHT] * 10); typ("123")
    keys([DOWN, HOME]); keys([INST]); keys([RIGHT] * 39); typ("!"); keys([INST])
    keys([DOWN, DOWN, HOME, DEL]); keys([DOWN, HOME, DEL])
    window("4. full lines")
    save(); quit_edit()

    # --- 5. clear, then write-as to a new name ---
    run_edit("e30")
    keys([STOP, "c"]); keys(["c"]); time.sleep(0.5)
    typ("after clear"); keys([RETURN]); typ("second")
    keys([STOP, "w"]); time.sleep(0.5); typ("ewrote"); keys([RETURN]); time.sleep(1.5)
    saved.append("ewrote")
    window("5. cleared and written as ewrote")
    quit_edit()

    # --- 6. an empty document deletes its file ---
    run_edit("efull")
    keys([STOP, "c"]); keys(["c"]); time.sleep(0.5)
    save(); quit_edit()

    # --- 8. the font fonts.map gives an extension: .pl installs prolog.fnt while the
    #        editor runs, and the font before it comes back on quit; .txt changes nothing ---
    FONT_REC = 0x19DB
    before = s.rd(FONT_REC, 3)
    s.cmd("run edit eprog.pl", 4)
    during = s.rd(FONT_REC, 3)
    quit_edit()
    after = s.rd(FONT_REC, 3)
    s.cmd("run edit eplain.txt", 4)
    plain = s.rd(FONT_REC, 3)
    quit_edit()
    s.log.append("-- font: .pl %s while open, %s after quit; .txt %s" % (
        "switched" if during != before else "UNCHANGED",
        "restored" if after == before else "NOT RESTORED",
        "unchanged" if plain == before else "CHANGED"))
    s.flush()

    # --- 7. (--big) a 60 KB file: load, edit top / middle / end, save ---
    if a.big:
        run_edit("ebig", 25.0)
        typ("TOP"); keys([RETURN])
        window("7. big file, top")
        for _ in range(12):
            keys([DOWN] * 100, 0.02)
        typ("MID"); keys([RETURN, RETURN])
        window("7. big file, middle")
        for _ in range(12):
            keys([DOWN] * 100, 0.02)
        typ("END")
        window("7. big file, end")
        keys([STOP, "s"]); time.sleep(20.0); quit_edit()
finally:
    s.close()

time.sleep(2.0)
out = work / "out"
out.mkdir(exist_ok=True)
img = str(s.image)
for name in dict.fromkeys(saved):
    target = out / name
    target.unlink(missing_ok=True)
    r = subprocess.run([sys.executable, str(ROOT / "tools" / "reufs.py"), "-i", img, "get", name, str(target)],
                       capture_output=True, text=True)
    if r.returncode or not target.exists():
        s.log.append("-- file %s: missing" % name)
        continue
    data = target.read_bytes()
    lines = data.split(b"\r\x00")
    s.log.append("-- file %s: %d bytes, %d lines" % (name, len(data), len(lines) - 1))
    if name == "ebig":
        s.log.append("   first: %r" % lines[0][:60])
        s.log.append("   tail:  %r" % lines[-2][:60] if len(lines) > 1 else "")
        continue
    s.log.extend("   |" + l.hex() for l in lines)
s.flush()
print("wrote", s.out)
