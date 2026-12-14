"""py65 test of the filesystem's read-only rule (fswrite.lib: fsxDelete, fsxRename,
fsxCreate, fsxSave) against the shipped image.

The read-only bit is directory entry flags bit 6 (REU_FS_F_READONLY); tools/build-reu.ps1
sets it on the files an image is built with -- the binaries, the fonts, the art, the
message files -- and the tunes stay writable (musedit saves over them). The kernel's
kReuDelete and kReuRename refuse a flagged entry and say why in kArg+6 (8); a duplicate
name is refused with 0 by kReuCreate/kReuSave as before, so nothing can be overwritten
either.

Runs fswrite.lib's own routines from the build's "check" variant (origin $5200, what
tools/assemble-tasks.sym names), on the kernel build and a copy of reu/REU.bin, and
looks at the REU image's directory bytes afterwards:

* fsxDelete of a read-only file (basic.msg, gordon.fnt) -> C=1, kArg+6 = 8, entry
  still live with its flag intact;
* fsxDelete of a writable file (a tune) -> C=0 and the entry is tombstoned (bit 7);
* fsxRename of a read-only file -> C=1, kArg+6 = 8, name unchanged; a rename of a
  writable file still works;
* fsxCreate / fsxSave over a read-only name -> refused as a duplicate (0);
* a missing name still reports not-found (0) -- never 8 -- and FS off reports 6.

Usage: python tests/py65/fs_readonly.py [root]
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
image = open(os.path.join(ROOT, "tasks-out", "temp", "fswritelib.check.bin"), "rb").read()
ORIGIN = 0x5200
assert TS["fswriteBinStart"] == ORIGIN, "assemble-tasks.sym is not the check variant"

DIR = 5 * 65536 + 0x9000           # directory base, bank 5 $9000
KARG6 = 0x4006                     # the error code
NAME1 = 0x7000                     # scratch for a name string
NAME2 = 0x7020
src = 0x7100                       # a source byte for fsxCreate/fsxSave
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def enc(text):
    return bytes(ord(c) - 96 if 97 <= ord(c) <= 122 else ord(c) for c in text)


def poke_name(m, addr, text):
    b = enc(text) + b"\x00"
    for i, v in enumerate(b):
        m.mem[addr + i] = v


def slot_of(m, text):
    e = enc(text)
    for slot in range(1, 512):
        base = DIR + slot * 32
        nm = bytes(m.reu[base + 1:base + 17])
        if nm[:len(e)] == e and nm[len(e):].strip(b" ") == b"":
            return slot
    return None


def flags(m, slot):
    return m.reu[DIR + slot * 32]


def machine():
    m = pk.Machine(prg, bytearray(open(os.path.join(ROOT, "reu", "REU.bin"), "rb").read()), ksym)
    for i, b in enumerate(image):
        m.mem[ORIGIN + i] = b
    m.run(ksym["reuFsInitBoot"])
    return m


def call(m, routine, karg=None, karg2=None):
    """Run one routine with kArg / kArg+2 set, return (carry, kArg+6)."""
    if karg is not None:
        m.poke(0x4000, karg & 0xFF, karg >> 8)
    if karg2 is not None:
        m.poke(0x4002, karg2 & 0xFF, karg2 >> 8)
    m.run(TS[routine])
    return (m.mpu.p & 1) != 0, m.mem[KARG6]


# --- a read-only file cannot be deleted -------------------------------------
m = machine()
slot = slot_of(m, "basic.msg")
check("the image has basic.msg read-only",
      slot is not None and (flags(m, slot) & 0x40) != 0 and (flags(m, slot) & 0x80) == 0,
      "slot=%s flags=$%02X" % (slot, flags(m, slot) if slot else 0))
poke_name(m, NAME1, "basic.msg")
carry, code = call(m, "fsxDelete", NAME1)
check("fsxDelete refuses a read-only file", carry and code == 8, "C=%d code=%d" % (carry, code))
check("...and the entry is untouched (live, still flagged)",
      flags(m, slot) == 0x40 and slot_of(m, "basic.msg") == slot, "flags=$%02X" % flags(m, slot))

slot_f = slot_of(m, "gordon.fnt")
poke_name(m, NAME1, "gordon.fnt")
carry, code = call(m, "fsxDelete", NAME1)
check("fsxDelete refuses the font too", carry and code == 8 and flags(m, slot_f) == 0x40,
      "C=%d code=%d" % (carry, code))

# --- a writable (music) file still deletes, and the tombstone keeps bit 7 ---
slot_m = slot_of(m, "commodo.mus")
check("a tune is not read-only", slot_m is not None and (flags(m, slot_m) & 0x40) == 0,
      "flags=$%02X" % (flags(m, slot_m) if slot_m else 0))
poke_name(m, NAME1, "commodo.mus")
carry, code = call(m, "fsxDelete", NAME1)
check("fsxDelete deletes a writable file", (not carry) and slot_of(m, "commodo.mus") is None,
      "C=%d code=%d" % (carry, code))
check("...and its entry is a tombstone (bit 7)",
      flags(m, slot_m) == 0x80, "flags=$%02X" % flags(m, slot_m))

# --- rename: refused on a read-only file, still works otherwise ------------
poke_name(m, NAME1, "basic.msg")
poke_name(m, NAME2, "bmsg.bak")
carry, code = call(m, "fsxRename", NAME1, NAME2)
check("fsxRename refuses a read-only file", carry and code == 8, "C=%d code=%d" % (carry, code))
check("...the name is unchanged and the new name is still free",
      slot_of(m, "basic.msg") == slot and slot_of(m, "bmsg.bak") is None)

poke_name(m, NAME1, "axelf.mus")
poke_name(m, NAME2, "axelf2.mus")
carry, code = call(m, "fsxRename", NAME1, NAME2)
check("fsxRename still renames a writable file",
      (not carry) and slot_of(m, "axelf.mus") is None and slot_of(m, "axelf2.mus") is not None,
      "C=%d code=%d" % (carry, code))

# --- create/save over a read-only name: a duplicate, nothing written --------
poke_name(m, NAME1, "basic.msg")
m.poke(0x4002, 1, 0)                 # size 1 (fsxCreate, kArg+2/+3)
carry, code = call(m, "fsxCreate", NAME1)
check("fsxCreate refuses a read-only name as a duplicate", carry and code == 0,
      "C=%d code=%d" % (carry, code))
m.poke(0x4002, src & 0xFF, (src + 1) & 0xFF)   # end address: 1 byte from kPtr
m.poke(ksym["kPtr"], src & 0xFF, src >> 8)
carry, code = call(m, "fsxSave", NAME1)
check("fsxSave refuses a read-only name as a duplicate", carry and code == 0,
      "C=%d code=%d" % (carry, code))
check("...and basic.msg is still the same entry",
      slot_of(m, "basic.msg") == slot and flags(m, slot) == 0x40)

# --- the other refusals say what they are: not-found 0, FS off 6 -----------
poke_name(m, NAME1, "nosuch.x")
carry, code = call(m, "fsxDelete", NAME1)
check("a missing name reports not-found (0), never 8", carry and code == 0,
      "C=%d code=%d" % (carry, code))
m.poke(ksym["reuFsEnabled"], 0)
poke_name(m, NAME1, "commodo.mus")
carry, code = call(m, "fsxDelete", NAME1)
check("FS disabled reports 6", carry and code == 6, "C=%d code=%d" % (carry, code))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
