"""py65: fsread/fswrite directory-entry support against a v2 image.

Checks the check-variant libraries directly on the built kernel:
* fsxDirEntry returns live directories (DIR flag, size/offset zero, parent) and
  child files with their parent slot, and still rejects empty/deleted slots;
* fsxSave/fsxCreate refuse a directory's name as a duplicate and never use the
  directory slot as a free slot; a new name still saves and keeps a zero parent;
* fsxFormat writes the v2 version byte.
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
ORIGIN = 0x5200
NAMEBUF = 0x7100
SRC = 0x7100
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def enc(text):
    return bytes(ord(c) - 96 if 97 <= ord(c) <= 122 else ord(c) for c in text)


def padded(text):
    b = enc(text)
    assert len(b) <= 16
    return b + b" " * (16 - len(b))


def slot_base(slot):
    return DIR + slot * 32


def make_entry(img, slot, name, flags=0, size=0, offset=0, parent=0):
    b = slot_base(slot)
    img[b:b + 32] = bytes(32)
    img[b] = flags
    img[b + 1:b + 17] = padded(name)
    img[b + 17] = offset & 0xFF
    img[b + 18] = (offset >> 8) & 0xFF
    img[b + 19] = (offset >> 16) & 0xFF
    img[b + 20] = size & 0xFF
    img[b + 21] = (size >> 8) & 0xFF
    img[b + 22] = parent & 0xFF
    img[b + 23] = (parent >> 8) & 0xFF


def free_slots(img, start=1):
    out = []
    for slot in range(start, 512):
        b = slot_base(slot)
        if img[b:b + 32] == bytes(32):
            out.append(slot)
    return out


base_img = bytearray(open(os.path.join(ROOT, "reu", "REU.bin"), "rb").read())
free = free_slots(base_img)
assert len(free) >= 4, "image needs free directory slots for this test"
DIR_SLOT, FILE_SLOT, EMPTY_SLOT = free[0], free[1], free[2]
make_entry(base_img, DIR_SLOT, "music", flags=0x10, size=0, offset=0, parent=0)
make_entry(base_img, FILE_SLOT, "song", flags=0, size=16, offset=0x100, parent=DIR_SLOT)


def machine(lib_file, img):
    m = pk.Machine(prg, bytearray(img), ksym)
    lib = open(os.path.join(ROOT, "tasks-out", "temp", lib_file), "rb").read()
    assert TS["fsreadBinStart"] == ORIGIN and TS["fswriteBinStart"] == ORIGIN
    for i, b in enumerate(lib):
        m.mem[ORIGIN + i] = b
    m.run(ksym["reuFsInitBoot"])
    return m


# --- fsread: DirEntry returns directories and their children ---------------
m = machine("fsreadlib.check.bin", base_img)
m.poke(ksym["kPtr"], NAMEBUF & 0xFF, NAMEBUF >> 8)
m.run(TS["fsxDirEntry"], a=DIR_SLOT & 0xFF, x=DIR_SLOT >> 8)
c = (m.mpu.p & 1) != 0
name = bytes(m.mem[NAMEBUF:NAMEBUF + 12]).split(b"\x00")[0]
check("fsxDirEntry returns a live directory", not c and name == enc("music"),
      "C=%d name=%r" % (c, name))
check("...with DIR flag, zero size/offset and parent 0",
      m.mem[ksym["kArg"] + 2] == 0x10 and m.mem[ksym["kArg"]] == 0 and m.mem[ksym["kArg"] + 1] == 0
      and m.mem[ksym["kArg"] + 3] == 0 and m.mem[ksym["kArg"] + 5] == 0
      and m.mem[ksym["kArg"] + 6] == 0 and m.mem[ksym["kArg"] + 7] == 0)

m.poke(ksym["kPtr"], NAMEBUF & 0xFF, NAMEBUF >> 8)
m.run(TS["fsxDirEntry"], a=FILE_SLOT & 0xFF, x=FILE_SLOT >> 8)
c = (m.mpu.p & 1) != 0
name = bytes(m.mem[NAMEBUF:NAMEBUF + 12]).split(b"\x00")[0]
check("fsxDirEntry returns a child file with its parent slot",
      not c and name == enc("song") and m.mem[ksym["kArg"] + 2] == 0
      and m.mem[ksym["kArg"]] == 16 and m.mem[ksym["kArg"] + 3] == 0
      and m.mem[ksym["kArg"] + 4] == 1 and m.mem[ksym["kArg"] + 5] == 0
      and m.mem[ksym["kArg"] + 6] == (DIR_SLOT & 0xFF)
      and m.mem[ksym["kArg"] + 7] == (DIR_SLOT >> 8),
      "C=%d name=%r flags=%02X size=%d parent=%d" % (
          c, name, m.mem[ksym["kArg"] + 2], m.mem[ksym["kArg"]],
          m.mem[ksym["kArg"] + 6]))

m.poke(ksym["kPtr"], NAMEBUF & 0xFF, NAMEBUF >> 8)
m.run(TS["fsxDirEntry"], a=EMPTY_SLOT & 0xFF, x=EMPTY_SLOT >> 8)
check("fsxDirEntry still rejects an empty slot", (m.mpu.p & 1) != 0)

# --- resident flat lookup and kReuOpen find a nested bare name -------------
m = machine("fsreadlib.check.bin", base_img)
for i, ch in enumerate(enc("song") + b"\x00"):
    m.mem[NAMEBUF + i] = ch
m.poke(ksym["kArg"], NAMEBUF & 0xFF, NAMEBUF >> 8)
m.run(ksym["kReuFindFile"])
c = (m.mpu.p & 1) != 0
check("resident kReuFindFile finds a nested file by bare name",
      not c and m.mem[ksym["reuFsPtr"]] == 0 and m.mem[ksym["reuFsPtr"] + 1] == 1
      and m.mem[ksym["reuFsRemain"]] == 16,
      "C=%d ptr=%d rem=%d" % (c, m.mem[ksym["reuFsPtr"] + 1], m.mem[ksym["reuFsRemain"]]))
m.poke(ksym["kPtr"], 0x7200, 0x00)
m.run(TS["fsxOpen"])
c = (m.mpu.p & 1) != 0
check("fsxOpen resolves the nested bare name to its record",
      not c and bytes(m.mem[0x7200:0x7205]) == bytes([16, 0, 0, 1, 0]),
      "C=%d rec=%r" % (c, bytes(m.mem[0x7200:0x7205])))

# --- fswrite: save/create never treat a directory slot as free ------------
m = machine("fswritelib.check.bin", base_img)
m.poke(ksym["kArg"], SRC & 0xFF, SRC >> 8)
for i, ch in enumerate(enc("music") + b"\x00"):
    m.mem[SRC + i] = ch
m.poke(ksym["kArg"] + 2, 8, 0)
before = bytes(m.reu[slot_base(DIR_SLOT):slot_base(DIR_SLOT) + 32])
m.run(TS["fsxCreate"])
c = (m.mpu.p & 1) != 0
check("fsxCreate refuses a directory name as duplicate", c and m.mem[ksym["kArg"] + 6] == 0,
      "C=%d code=%d" % (c, m.mem[ksym["kArg"] + 6]))
check("...and the directory entry is untouched",
      bytes(m.reu[slot_base(DIR_SLOT):slot_base(DIR_SLOT) + 32]) == before)

# save "music" as duplicate too
m.poke(ksym["kArg"], SRC & 0xFF, SRC >> 8)
m.poke(ksym["kPtr"], (SRC + 0x40) & 0xFF, (SRC + 0x40) >> 8)
m.poke(ksym["kArg"] + 2, (SRC + 0x44) & 0xFF, (SRC + 0x44) >> 8)
m.run(TS["fsxSave"])
c = (m.mpu.p & 1) != 0
check("fsxSave refuses a directory name as duplicate", c and m.mem[ksym["kArg"] + 6] == 0,
      "C=%d code=%d" % (c, m.mem[ksym["kArg"] + 6]))

# save an existing nested name by bare name is a duplicate too
for i, ch in enumerate(enc("song") + b"\x00"):
    m.mem[SRC + i] = ch
m.poke(ksym["kArg"], SRC & 0xFF, SRC >> 8)
m.poke(ksym["kPtr"], (SRC + 0x40) & 0xFF, (SRC + 0x40) >> 8)
m.poke(ksym["kArg"] + 2, (SRC + 0x44) & 0xFF, (SRC + 0x44) >> 8)
m.run(TS["fsxSave"])
c = (m.mpu.p & 1) != 0
check("fsxSave refuses an existing nested name as duplicate", c and m.mem[ksym["kArg"] + 6] == 0,
      "C=%d code=%d" % (c, m.mem[ksym["kArg"] + 6]))

# save a fresh name: succeeds and uses a different free slot
for i, ch in enumerate(enc("newfile") + b"\x00"):
    m.mem[SRC + i] = ch
m.poke(ksym["kArg"], SRC & 0xFF, SRC >> 8)
m.poke(ksym["kPtr"], (SRC + 0x40) & 0xFF, (SRC + 0x40) >> 8)
m.poke(ksym["kArg"] + 2, (SRC + 0x44) & 0xFF, (SRC + 0x44) >> 8)
m.run(TS["fsxSave"])
c = (m.mpu.p & 1) != 0
check("fsxSave still saves a fresh name", not c, "C=%d code=%d" % (c, m.mem[ksym["kArg"] + 6]))
check("...without disturbing the directory", bytes(m.reu[slot_base(DIR_SLOT):slot_base(DIR_SLOT) + 32]) == before)

# --- fsxFormat writes version 2 --------------------------------------------
m = machine("fswritelib.check.bin", base_img)
m.run(TS["fsxFormat"])
check("fsxFormat writes version 2 and the signature",
      m.reu[DIR] == 2 and m.reu[DIR + 1] == 0xA5,
      "ver=%d sig=%02X" % (m.reu[DIR], m.reu[DIR + 1]))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
