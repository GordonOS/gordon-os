"""py65: dir.lib path resolution, mkdir/rmdir and global cwd helpers.

Loads the check-variant dir.lib on the built kernel with a synthetic v2 image
containing /music and /music/sub, then exercises resolve, mkdir, rmdir,
getCwd and setCwd, including error codes and the header slot 0 cwd bytes.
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
KARG = 0x4000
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
assert len(free) >= 8, "need free directory slots"
MUSIC, SUB = free[0], free[1]
make_entry(base_img, MUSIC, "music", flags=0x10, parent=0)
make_entry(base_img, SUB, "sub", flags=0x10, parent=MUSIC)

lib = open(os.path.join(ROOT, "tasks-out", "temp", "dirlib.check.bin"), "rb").read()
m = pk.Machine(prg, bytearray(base_img), ksym)
for i, b in enumerate(lib):
    m.mem[ORIGIN + i] = b
m.run(ksym["reuFsInitBoot"])


def put_path(text):
    for i, ch in enumerate(enc(text) + b"\x00"):
        m.mem[NAMEBUF + i] = ch
    m.poke(KARG, NAMEBUF & 0xFF, NAMEBUF >> 8)


def call(routine):
    m.run(TS[routine])
    return (m.mpu.p & 1) != 0, m.mem[KARG + 2] + (m.mem[KARG + 3] << 8), m.mem[KARG + 6]


def entry(slot):
    b = slot_base(slot)
    return bytes(m.reu[b:b + 32])


# --- resolve ---------------------------------------------------------------
put_path("music")
c, slot, _ = call("dirResolveEntry")
check("resolve relative 'music' from root cwd", not c and slot == MUSIC, "C=%d slot=%d" % (c, slot))
put_path("/music/sub")
c, slot, _ = call("dirResolveEntry")
check("resolve rooted '/music/sub'", not c and slot == SUB, "C=%d slot=%d" % (c, slot))
put_path("/")
c, slot, _ = call("dirResolveEntry")
check("resolve '/' returns root", not c and slot == 0, "C=%d slot=%d" % (c, slot))
put_path("nope")
c, slot, err = call("dirResolveEntry")
check("resolve missing reports code 1", c and err == 1, "C=%d err=%d" % (c, err))
put_path("music/song")
c, slot, err = call("dirResolveEntry")
check("resolve non-directory component reports not found", c and err == 1, "C=%d err=%d" % (c, err))
put_path(".")
c, slot, err = call("dirResolveEntry")
check("resolve '.' stays at the root", not c and slot == 0, "C=%d slot=%d" % (c, slot))

# --- get/set cwd -----------------------------------------------------------
c, slot, _ = call("dirGetCwdEntry")
check("initial cwd is root", not c and slot == 0, "C=%d slot=%d" % (c, slot))
put_path("/music")
c, slot, _ = call("dirSetCwdEntry")
cur = m.mem[0xFD]
check("setCwd('/music') stores and returns the slot",
      not c and slot == MUSIC and m.mem[ksym["taskCwdLo"] + cur] == (MUSIC & 0xFF)
      and m.mem[ksym["taskCwdHi"] + cur] == (MUSIC >> 8),
      "C=%d slot=%d task=%d" % (c, slot, cur))
c, slot, _ = call("dirGetCwdEntry")
check("getCwd returns the stored slot", not c and slot == MUSIC, "C=%d slot=%d" % (c, slot))
put_path("sub")
c, slot, _ = call("dirResolveEntry")
check("relative resolve uses the cwd", not c and slot == SUB, "C=%d slot=%d" % (c, slot))
put_path(".")
c, slot, _ = call("dirResolveEntry")
check("resolve '.' stays in the cwd", not c and slot == MUSIC, "C=%d slot=%d" % (c, slot))
put_path("..")
c, slot, _ = call("dirResolveEntry")
check("resolve '..' steps to the parent (root from /music)",
      not c and slot == 0, "C=%d slot=%d" % (c, slot))
put_path("./sub")
c, slot, _ = call("dirResolveEntry")
check("resolve './sub' from the cwd", not c and slot == SUB, "C=%d slot=%d" % (c, slot))
put_path("sub/..")
c, slot, _ = call("dirResolveEntry")
check("resolve 'sub/..' returns to the cwd", not c and slot == MUSIC, "C=%d slot=%d" % (c, slot))

# --- rmdir rules while cwd is /music --------------------------------------
put_path("/music")
c, _, err = call("dirRmdirEntry")
check("rmdir refuses the current directory (code 4)", c and err == 4, "C=%d err=%d" % (c, err))
put_path("/music")
c, _, err = call("dirRmdirEntry")
# /music has sub child, but cwd check wins; clear cwd and test non-empty
put_path("/")
call("dirSetCwdEntry")
c, _, err = call("dirRmdirEntry")
check("rmdir refuses '/' (code 0)", c and err == 0, "C=%d err=%d" % (c, err))
put_path("/music")
c, _, err = call("dirRmdirEntry")
check("rmdir refuses a non-empty directory (code 3)", c and err == 3, "C=%d err=%d" % (c, err))

# --- mkdir -----------------------------------------------------------------
put_path("newdir")
c, slot, err = call("dirMkdirEntry")
check("mkdir creates a root directory", not c and slot >= 1 and m.reu[slot_base(slot)] == 0x10
      and bytes(m.reu[slot_base(slot) + 1:slot_base(slot) + 17]).startswith(enc("newdir")),
      "C=%d slot=%d err=%d" % (c, slot, err))
check("...with zero extent and parent 0",
      m.reu[slot_base(slot) + 17:slot_base(slot) + 22] == bytes(5)
      and m.reu[slot_base(slot) + 22:slot_base(slot) + 24] == b"\x00\x00"
      and m.reu[slot_base(slot) + 24:slot_base(slot) + 32] == bytes(8))
put_path("newdir")
c, _, err = call("dirMkdirEntry")
check("mkdir duplicate reports code 2", c and err == 2, "C=%d err=%d" % (c, err))
put_path("missing/x")
c, _, err = call("dirMkdirEntry")
check("mkdir under missing parent reports code 1", c and err == 1, "C=%d err=%d" % (c, err))
put_path("/music/newsub")
c, slot2, err = call("dirMkdirEntry")
check("mkdir nested under /music",
      not c and slot2 >= 1 and m.reu[slot_base(slot2) + 22:slot_base(slot2) + 24] == bytes([MUSIC & 0xFF, MUSIC >> 8]),
      "C=%d slot=%d err=%d" % (c, slot2, err))

# --- rmdir empty -----------------------------------------------------------
put_path("/music/newsub")
c, _, err = call("dirRmdirEntry")
check("rmdir removes an empty directory", not c, "C=%d err=%d" % (c, err))
check("...leaving a tombstoned DIR entry with a blank name",
      (m.reu[slot_base(slot2)] & 0x80) != 0 and m.reu[slot_base(slot2) + 1:slot_base(slot2) + 17] == b" " * 16)
# remove the empty newdir too
put_path("newdir")
c, _, err = call("dirRmdirEntry")
check("rmdir removes the root test directory", not c, "C=%d err=%d" % (c, err))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
