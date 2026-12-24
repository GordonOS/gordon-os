"""py65: dir.lib path split/open/create/rename helpers.

Loads the check-variant dir.lib on the built kernel with a synthetic v2 image
containing /tmus, /tmus/tsub and files, then exercises kDirSplit,
kDirOpenPath, kDirCreatePath and kDirRenamePath (parent-aware create, cross
directory moves, cycle/read-only/duplicate refusals).
"""
import os
import re
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import py65kernel as pk  # noqa: E402

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
ksym = pk.load_symbols(os.path.join(ROOT, "build", "main.sym"))
TS = {}
for line in open(os.path.join(ROOT, "tools", "assemble-tasks.sym"), encoding="utf-8", errors="replace"):
    m = re.match(r"\s*\.label\s+(\w+)=\$([0-9a-fA-F]+)", line)
    if m:
        TS.setdefault(m.group(1), int(m.group(2), 16))

DIR = 5 * 65536 + 0x9000
DATA_BASE = 5 * 65536 + 0xD000
PATH_OFF = 0
PATH_SIZE = 0
ORIGIN = 0x5200
PATHBUF = 0x7100
PATHBUF2 = 0x7140
REC = 0x7200
KARG = 0x4000
KPTR = 0xF5
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def enc(text):
    return bytes(ord(c) - 96 if 97 <= ord(c) <= 122 else ord(c) for c in text)


def slot_base(slot):
    return DIR + slot * 32


def free_slots(img):
    out = []
    for slot in range(1, 512):
        b = slot_base(slot)
        if img[b:b + 32] == bytes(32):
            out.append(slot)
    return out


def make_entry(img, slot, name, flags=0, size=0, offset=0, parent=0):
    b = slot_base(slot)
    img[b:b + 32] = bytes(32)
    img[b] = flags
    n = enc(name)
    img[b + 1:b + 17] = n + b" " * (16 - len(n))
    img[b + 17] = offset & 0xFF
    img[b + 18] = (offset >> 8) & 0xFF
    img[b + 19] = (offset >> 16) & 0xFF
    img[b + 20] = size & 0xFF
    img[b + 21] = (size >> 8) & 0xFF
    img[b + 22] = parent & 0xFF
    img[b + 23] = (parent >> 8) & 0xFF


base_img = bytearray(open(os.path.join(ROOT, "reu", "REU.bin"), "rb").read())
free = free_slots(base_img)
assert len(free) >= 11, "need free directory slots"
MUSIC, SUB, SONG, ROOTF, RO, DEST = free[:6]
P1, P2, DUP1, DUP2 = free[6:10]
make_entry(base_img, MUSIC, "tmus", flags=0x10, parent=0)
make_entry(base_img, SUB, "tsub", flags=0x10, parent=MUSIC)
make_entry(base_img, SONG, "song", size=8, offset=0x222, parent=MUSIC)
make_entry(base_img, ROOTF, "rootf", size=16, offset=0x111, parent=0)
make_entry(base_img, RO, "ro", flags=0x40, size=4, offset=0x333, parent=MUSIC)
make_entry(base_img, DEST, "dest", flags=0x10, parent=0)
make_entry(base_img, P1, "p1", flags=0x10, parent=0)
make_entry(base_img, P2, "p2", flags=0x10, parent=0)
make_entry(base_img, DUP1, "dup", size=4, offset=0x1111, parent=P1)
make_entry(base_img, DUP2, "dup", size=4, offset=0x2222, parent=P2)
# point the existing root path.cfg at our own data window
for _slot in range(1, 512):
    _b = slot_base(_slot)
    if base_img[_b] & 0x80:
        continue
    if bytes(base_img[_b + 1:_b + 17]).rstrip(b" ") == enc("path.cfg"):
        PATH_OFF = (base_img[_b + 17] | (base_img[_b + 18] << 8)
                    | (base_img[_b + 19] << 16))
        PATH_SIZE = base_img[_b + 20] | (base_img[_b + 21] << 8)
        break
assert PATH_SIZE > 0, "test image needs path.cfg" 

lib = open(os.path.join(ROOT, "tasks-out", "temp", "dirlib.check.bin"), "rb").read()
m = pk.Machine(prg, bytearray(base_img), ksym)
for i, b in enumerate(lib):
    m.mem[ORIGIN + i] = b
m.run(ksym["reuFsInitBoot"])


def put_buf(text, buf):
    for i, ch in enumerate(enc(text) + b"\x00"):
        m.mem[buf + i] = ch


def put_path(text, buf=PATHBUF):
    put_buf(text, buf)
    m.poke(KARG, buf & 0xFF, buf >> 8)


def rd_arg(n):
    return m.mem[KARG + n]


def wr_arg(n, v):
    m.mem[KARG + n] = v & 0xFF


def call(routine):
    m.run(TS[routine])
    return (m.mpu.p & 1) != 0


def rd16(addr):
    return m.mem[addr] | (m.mem[addr + 1] << 8)


def cstr(addr):
    out = bytearray()
    i = 0
    while True:
        c = m.mem[addr + i]
        if c == 0:
            return bytes(out)
        out.append(c)
        i += 1


def entry(slot):
    b = slot_base(slot)
    return bytes(m.reu[b:b + 32])


def find_slot(name, parent):
    key = enc(name)
    for s in range(1, 512):
        b = slot_base(s)
        flags = m.reu[b]
        if flags & 0x80:
            continue
        if not (flags or m.reu[b + 20] or m.reu[b + 21]):
            continue
        if m.reu[b + 22] == (parent & 0xFF) and m.reu[b + 23] == (parent >> 8):
            n = bytes(m.reu[b + 1:b + 17]).rstrip(b" ")
            if n == key:
                return s
    return None


# --- path.cfg search in kDirOpenPath (cwd is still root) ---------------
def set_pcfg(text):
    data = text.encode("ascii")
    data = (data + b" " * PATH_SIZE)[:PATH_SIZE]
    for i, b in enumerate(data):
        m.reu[DATA_BASE + PATH_OFF + i] = b

def open_bare(name):
    put_path(name)
    m.poke(KPTR, REC & 0xFF, REC >> 8)
    c = call("dirOpenPathEntry")
    return c, bytes(m.mem[REC:REC + 5])

set_pcfg("/p2\n/p1\n")
c, rec = open_bare("dup")
check("path.cfg order chooses the first listed directory",
      not c and rec == bytes([4, 0, 0x22, 0x22, 0]),
      "C=%d rec=%r" % (c, rec))
set_pcfg("/p1\n/p2\n")
c, rec = open_bare("dup")
check("path.cfg order changes with the file order",
      not c and rec == bytes([4, 0, 0x11, 0x11, 0]),
      "C=%d rec=%r" % (c, rec))
set_pcfg("p2\n")
c, rec = open_bare("dup")
check("relative path.cfg entries resolve from root",
      not c and rec == bytes([4, 0, 0x22, 0x22, 0]),
      "C=%d rec=%r" % (c, rec))
set_pcfg("/missing\n/p2\n")
c, rec = open_bare("dup")
check("missing path.cfg directories are skipped",
      not c and rec == bytes([4, 0, 0x22, 0x22, 0]),
      "C=%d rec=%r" % (c, rec))
set_pcfg("# comment\n")
c, rec = open_bare("dup")
check("empty/comment path.cfg falls back to the flat lookup",
      not c and rec == bytes([4, 0, 0x11, 0x11, 0]),
      "C=%d rec=%r" % (c, rec))

# cwd = /tmus for the split tests (and the remaining tests below)
put_path("/tmus")
call("dirSetCwdEntry")

# --- split -----------------------------------------------------------------
put_path("song")
c = call("dirSplitEntry")
check("split bare name from /tmus uses cwd as parent",
      not c and rd16(KARG + 2) == MUSIC and cstr(rd16(KARG + 4)) == enc("song"),
      "C=%d parent=%d leaf=%r" % (c, rd16(KARG + 2), cstr(rd16(KARG + 4))))
put_path("/tmus/song")
c = call("dirSplitEntry")
check("split rooted /tmus/song",
      not c and rd16(KARG + 2) == MUSIC and cstr(rd16(KARG + 4)) == enc("song"),
      "C=%d parent=%d leaf=%r" % (c, rd16(KARG + 2), cstr(rd16(KARG + 4))))
check("...and the separator is restored in the caller's token",
      cstr(PATHBUF) == enc("/tmus/song"))
put_path("/song")
c = call("dirSplitEntry")
check("split /song resolves root as parent",
      not c and rd16(KARG + 2) == 0 and cstr(rd16(KARG + 4)) == enc("song"),
      "C=%d parent=%d leaf=%r" % (c, rd16(KARG + 2), cstr(rd16(KARG + 4))))
put_path("tsub/*")
c = call("dirSplitEntry")
check("split allows a wildcard in the leaf",
      not c and rd16(KARG + 2) == SUB and cstr(rd16(KARG + 4)) == enc("*"),
      "C=%d parent=%d leaf=%r" % (c, rd16(KARG + 2), cstr(rd16(KARG + 4))))
for bad, tag in (("*/song", "wildcard in parent"), ("song/", "trailing slash"),
                 ("/", "root alone"), ("", "empty"), ("a//b", "double slash"),
                 ("abcdefghijkl/song", "parent component over 11"),
                 (".", "dot"), ("..", "dotdot")):
    put_path(bad)
    c = call("dirSplitEntry")
    check("split rejects %s (code 0)" % tag, c and rd_arg(6) == 0,
          "C=%d err=%d" % (c, rd_arg(6)))
put_path("missing/song")
c = call("dirSplitEntry")
check("split missing parent reports code 1", c and rd_arg(6) == 1,
      "C=%d err=%d" % (c, rd_arg(6)))
put_path("../song")
c = call("dirSplitEntry")
check("split ../song resolves the parent one level up",
      not c and rd16(KARG + 2) == 0 and cstr(rd16(KARG + 4)) == enc("song"),
      "C=%d parent=%d leaf=%r" % (c, rd16(KARG + 2), cstr(rd16(KARG + 4))))
put_path("./song")
c = call("dirSplitEntry")
check("split ./song keeps the cwd as parent",
      not c and rd16(KARG + 2) == MUSIC and cstr(rd16(KARG + 4)) == enc("song"),
      "C=%d parent=%d leaf=%r" % (c, rd16(KARG + 2), cstr(rd16(KARG + 4))))
put_path("..")
c = call("dirSplitEntry")
check("split rejects '..' as a file leaf (code 0)", c and rd_arg(6) == 0,
      "C=%d err=%d" % (c, rd_arg(6)))

# --- open path -------------------------------------------------------------
m.poke(KPTR, REC & 0xFF, REC >> 8)
put_path("/tmus/song")
c = call("dirOpenPathEntry")
check("open explicit /tmus/song returns its record",
      not c and bytes(m.mem[REC:REC + 5]) == bytes([8, 0, 0x22, 0x02, 0]),
      "C=%d rec=%r err=%d" % (c, bytes(m.mem[REC:REC + 5]), rd_arg(6)))
put_path("song")
m.poke(KPTR, REC & 0xFF, REC >> 8)
c = call("dirOpenPathEntry")
check("open bare song in cwd", not c and bytes(m.mem[REC:REC + 2]) == bytes([8, 0]),
      "C=%d rec=%r" % (c, bytes(m.mem[REC:REC + 5])))
put_path("rootf")
m.poke(KPTR, REC & 0xFF, REC >> 8)
c = call("dirOpenPathEntry")
check("open bare name falls back to the flat unique lookup",
      not c and bytes(m.mem[REC:REC + 5]) == bytes([16, 0, 0x11, 0x01, 0]),
      "C=%d rec=%r" % (c, bytes(m.mem[REC:REC + 5])))
put_path("../rootf")
m.poke(KPTR, REC & 0xFF, REC >> 8)
c = call("dirOpenPathEntry")
check("open ../rootf resolves through the parent",
      not c and bytes(m.mem[REC:REC + 5]) == bytes([16, 0, 0x11, 0x01, 0]),
      "C=%d rec=%r" % (c, bytes(m.mem[REC:REC + 5])))
put_path("/tmus")
m.poke(KPTR, REC & 0xFF, REC >> 8)
c = call("dirOpenPathEntry")
check("open directory reports code 8", c and rd_arg(6) == 8, "C=%d err=%d" % (c, rd_arg(6)))
put_path("/tmus/missing")
c = call("dirOpenPathEntry")
check("open missing reports code 1", c and rd_arg(6) == 1, "C=%d err=%d" % (c, rd_arg(6)))
put_path("so*")
c = call("dirOpenPathEntry")
check("open rejects wildcards (code 0)", c and rd_arg(6) == 0, "C=%d err=%d" % (c, rd_arg(6)))

# --- create path -----------------------------------------------------------
old_next = bytes(m.reu[DIR + 17:DIR + 20])
newsize = 12
put_path("newf")
wr_arg(2, newsize)
wr_arg(3, 0)
m.poke(KPTR, REC & 0xFF, REC >> 8)
c = call("dirCreatePathEntry")
check("create-path creates a file under cwd", not c, "C=%d err=%d" % (c, rd_arg(6)))
newslot = find_slot("newf", MUSIC)
check("...with the right slot, size, offset, parent and reserved bytes",
      newslot is not None and m.reu[slot_base(newslot)] == 0 and m.reu[slot_base(newslot) + 20] == newsize
      and m.reu[slot_base(newslot) + 21] == 0
      and bytes(m.reu[slot_base(newslot) + 17:slot_base(newslot) + 20]) == old_next
      and m.reu[slot_base(newslot) + 22] == (MUSIC & 0xFF)
      and m.reu[slot_base(newslot) + 23] == (MUSIC >> 8)
      and bytes(m.reu[slot_base(newslot) + 24:slot_base(newslot) + 32]) == bytes(8),
      "slot=%r entry=%r" % (newslot, entry(newslot) if newslot else None))
check("...and the returned record matches",
      bytes(m.mem[REC:REC + 5]) == bytes([newsize, 0]) + old_next,
      bytes(m.mem[REC:REC + 5]))
check("...and nextFreeOffset advanced by the size",
      (m.reu[DIR + 17] | (m.reu[DIR + 18] << 8) | (m.reu[DIR + 19] << 16)) ==
      (old_next[0] | (old_next[1] << 8) | (old_next[2] << 16)) + newsize)
put_path("newf")
wr_arg(2, 4)
m.poke(KPTR, REC & 0xFF, REC >> 8)
c = call("dirCreatePathEntry")
check("create-path duplicate reports code 2", c and rd_arg(6) == 2, "C=%d err=%d" % (c, rd_arg(6)))
put_path("tsub")
m.poke(KPTR, REC & 0xFF, REC >> 8)
c = call("dirCreatePathEntry")
check("create-path refuses a directory's name (code 2)", c and rd_arg(6) == 2, "C=%d err=%d" % (c, rd_arg(6)))
put_path("tsub/child")
wr_arg(2, 6)
m.poke(KPTR, REC & 0xFF, REC >> 8)
c = call("dirCreatePathEntry")
check("create-path creates a child in a nested directory", not c, "C=%d err=%d" % (c, rd_arg(6)))
child = find_slot("child", SUB)
check("...with the nested parent slot", child is not None and m.reu[slot_base(child) + 22] == (SUB & 0xFF)
      and m.reu[slot_base(child) + 23] == (SUB >> 8))
put_path("bad*")
wr_arg(2, 4)
m.poke(KPTR, REC & 0xFF, REC >> 8)
c = call("dirCreatePathEntry")
check("create-path rejects wildcards (code 0)", c and rd_arg(6) == 0, "C=%d err=%d" % (c, rd_arg(6)))
put_path("missing/x")
wr_arg(2, 4)
m.poke(KPTR, REC & 0xFF, REC >> 8)
c = call("dirCreatePathEntry")
check("create-path missing parent reports code 1", c and rd_arg(6) == 1, "C=%d err=%d" % (c, rd_arg(6)))
put_path("zero")
wr_arg(2, 0)
wr_arg(3, 0)
m.poke(KPTR, REC & 0xFF, REC >> 8)
c = call("dirCreatePathEntry")
check("create-path rejects zero size", c and rd_arg(6) == 0, "C=%d err=%d" % (c, rd_arg(6)))

# --- rename / move ---------------------------------------------------------
put_path("newf")
put_buf("renamed", PATHBUF2)
wr_arg(2, PATHBUF2 & 0xFF)
wr_arg(3, PATHBUF2 >> 8)
c = call("dirRenamePathEntry")
check("rename same directory", not c, "C=%d err=%d" % (c, rd_arg(6)))
check("...the same slot now has the new name",
      find_slot("renamed", MUSIC) == newslot and find_slot("newf", MUSIC) is None)
put_path("renamed")
put_buf("/tmus/tsub/moved", PATHBUF2)
wr_arg(2, PATHBUF2 & 0xFF)
wr_arg(3, PATHBUF2 >> 8)
c = call("dirRenamePathEntry")
check("rename moves a file to another directory", not c, "C=%d err=%d" % (c, rd_arg(6)))
check("...with its slot kept and parent updated",
      find_slot("moved", SUB) == newslot and m.reu[slot_base(newslot) + 22] == (SUB & 0xFF)
      and m.reu[slot_base(newslot) + 23] == (SUB >> 8))
put_path("tsub")
put_buf("/tmus/tsub/inner", PATHBUF2)
wr_arg(2, PATHBUF2 & 0xFF)
wr_arg(3, PATHBUF2 >> 8)
c = call("dirRenamePathEntry")
check("moving a directory into its descendant reports code 10",
      c and rd_arg(6) == 10, "C=%d err=%d" % (c, rd_arg(6)))
check("...and the directory is unchanged", find_slot("inner", SUB) is None and entry(SUB)[0] == 0x10)
put_path("tsub")
put_buf("/tmus/tsub/tsub", PATHBUF2)
wr_arg(2, PATHBUF2 & 0xFF)
wr_arg(3, PATHBUF2 >> 8)
c = call("dirRenamePathEntry")
check("moving a directory into itself reports code 10", c and rd_arg(6) == 10, "C=%d err=%d" % (c, rd_arg(6)))
put_path("ro")
put_buf("rz", PATHBUF2)
wr_arg(2, PATHBUF2 & 0xFF)
wr_arg(3, PATHBUF2 >> 8)
c = call("dirRenamePathEntry")
check("rename refuses a read-only entry (code 7)", c and rd_arg(6) == 7, "C=%d err=%d" % (c, rd_arg(6)))
check("...and leaves its name alone", find_slot("ro", MUSIC) == RO and find_slot("rz", MUSIC) is None)
put_path("song")
put_buf("rootf", PATHBUF2)
wr_arg(2, PATHBUF2 & 0xFF)
wr_arg(3, PATHBUF2 >> 8)
c = call("dirRenamePathEntry")
check("rename duplicate name reports code 2", c and rd_arg(6) == 2, "C=%d err=%d" % (c, rd_arg(6)))
put_path("missing")
put_buf("x", PATHBUF2)
wr_arg(2, PATHBUF2 & 0xFF)
wr_arg(3, PATHBUF2 >> 8)
c = call("dirRenamePathEntry")
check("rename missing old reports code 1", c and rd_arg(6) == 1, "C=%d err=%d" % (c, rd_arg(6)))
put_path("song")
put_buf("bad*", PATHBUF2)
wr_arg(2, PATHBUF2 & 0xFF)
wr_arg(3, PATHBUF2 >> 8)
c = call("dirRenamePathEntry")
check("rename rejects wildcards (code 0)", c and rd_arg(6) == 0, "C=%d err=%d" % (c, rd_arg(6)))
put_path("tsub")
put_buf("/dest/tsub", PATHBUF2)
wr_arg(2, PATHBUF2 & 0xFF)
wr_arg(3, PATHBUF2 >> 8)
c = call("dirRenamePathEntry")
check("moving a directory to another parent works", not c, "C=%d err=%d" % (c, rd_arg(6)))
check("...and its children still point at the same slot",
      find_slot("tsub", DEST) == SUB and find_slot("moved", SUB) == newslot)
# same-path rename via the full path (tsub now lives at /dest/tsub)
put_path("/dest/tsub/moved")
wr_arg(2, PATHBUF & 0xFF)
wr_arg(3, PATHBUF >> 8)
c = call("dirRenamePathEntry")
check("rename to the same path is a no-op success", not c, "C=%d err=%d" % (c, rd_arg(6)))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
