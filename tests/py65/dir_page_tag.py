"""py65 test of the directory page tag (reuDirPage, $404F) and fsread.lib's use of it.

The kernel's reuDirPageDma writes the page it moves into reuDirPage; fsread.lib's
kReuDirEntry skips its page DMA when reuDirPage already names the page it needs. Run on
the built kernel and fsread.lib against a real filesystem image:

* A walk of all 512 slots returns, for every slot, what the image's directory holds
  (empty/deleted -> C=1; otherwise the name, size, flags and data offset; slot 0 the
  allocator's nextFreeOffset) and makes 64 page DMAs, one per page.
* Re-reading a slot on the page already held makes no DMA.
* Another reader moving a different page in (reuDirPageDma) sends the next read back to
  the REU, and it returns the right entry.
* reuDirPageDma writes reuDirPage in both directions.
* dlPeekLibPages, which DMAs a library header through reuDirBuf, leaves reuDirPage naming
  no page; the next read DMAs its page again and returns the right entry.

The directory and fsread.lib's header come from reu/REU.bin.

Usage: python tests/py65/dir_page_tag.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import py65kernel as pk  # noqa: E402
import gordon_facts as gf  # noqa: E402

IMAGE = os.path.join(ROOT, "reu", "REU.bin")
prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = pk.load_symbols(os.path.join(ROOT, "build", "main.sym"))
reu = bytearray(open(IMAGE, "rb").read())
lib = open(os.path.join(ROOT, "tasks-out", "fsreadlib.bin"), "rb").read()

DIR_BASE = 0x059000                   # reuFsDirBase: 512 entries x 32 B
DATA_BASE = 0x05D000                  # reuFsDataBase: FS offset 0
LIB_ORIGIN = 0x5000                   # libraries are assembled here; the entry table is at +256
NAMEBUF = 0x6000
LIB_FSREAD = gf.lib_ids(root=ROOT)["LIB_FSREAD"]
NO_PAGE = 0xD4                        # what dlPeekLibPages leaves (#<reuDirBuf)
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def sc(text):
    """Screen codes, as names are stored on the filesystem and .text assembles them: a-z -> 1-26."""
    return "".join(chr(ord(c) - 96) if "a" <= c <= "z" else c for c in text)


def model(slot):
    """What kReuDirEntry must return for `slot`, from the image's own directory bytes."""
    e = reu[DIR_BASE + slot * 32: DIR_BASE + slot * 32 + 32]
    off = e[17] | e[18] << 8 | e[19] << 16
    if slot == 0:                     # fsread.lib's own .text "(free)"
        return (True, sc("(free)"), None, 0, off)
    size = e[20] | e[21] << 8
    if e[0] & 0x80:
        return (False,)
    if size == 0 and not (e[0] & 0x10):
        return (False,)
    name = bytes(e[1:12]).split(b" ")[0].decode("latin-1")
    return (True, name, size, e[0], off)


m = pk.Machine(prg, reu, sym)
S = m.S
for i, b in enumerate(lib):
    m.mem[LIB_ORIGIN + i] = b
DIRENTRY = m.mem[LIB_ORIGIN + 256 + 4] | m.mem[LIB_ORIGIN + 256 + 5] << 8
m.poke(S("reuFsDirBaseLo"), DIR_BASE & 0xFF, DIR_BASE >> 8 & 0xFF, DIR_BASE >> 16)
m.poke(S("reuFsDataBaseLo"), DATA_BASE & 0xFF, DATA_BASE >> 8 & 0xFF, DATA_BASE >> 16)
m.poke(S("reuFsEnabled"), 0xA5)
TAG = S("reuDirPage")
check("reuDirPage is $404F and starts as $FF (no page)", TAG == 0x404F and m.mem[TAG] == 0xFF,
      "$%04X = $%02X" % (TAG, m.mem[TAG]))


def read(slot):
    """kReuDirEntry(slot). Returns (result, DMAs it made)."""
    kptr = S("kPtr")
    m.poke(kptr, NAMEBUF & 0xFF, NAMEBUF >> 8)
    m.run(DIRENTRY, a=slot & 0xFF, x=slot >> 8)
    dmas = m.dmas
    mpu = m.mpu
    if mpu.p & 1:
        return (False,), dmas
    name = bytes(m.mem[NAMEBUF + i] for i in range(12)).split(b"\0")[0].decode("latin-1")
    ka = S("kArg")
    off = m.mem[ka + 3] | m.mem[ka + 4] << 8 | m.mem[ka + 5] << 16
    if slot == 0:
        return (True, name, None, 0, off), dmas
    return (True, name, m.mem[ka] | m.mem[ka + 1] << 8, m.mem[ka + 2], off), dmas


# --- a full walk ------------------------------------------------------------------------
total, wrong, files = 0, [], 0
for slot in range(512):
    got, dmas = read(slot)
    total += dmas
    want = model(slot)
    if got != want:
        wrong.append((slot, got, want))
    if slot and want[0]:
        files += 1
check("walk: all 512 slots return what the image's directory holds (%d files)" % files,
      not wrong and files > 0, wrong[:3])
check("walk: 64 page DMAs for 512 slots (one per page)", total == 64, total)
got, dmas = read(504)                                     # page 63, which the walk ended on
check("re-reading a slot on the page held: no DMA, the same entry", dmas == 0 and got == model(504),
      (dmas, got))
got = read(512)
check("past the end (512) is refused without a DMA", got == ((False,), 0), got)

# --- another reader moves a different page in --------------------------------------------
read(10)                                                  # page 1 held
m.run(S("reuDirPageDma"), a=5)                            # someone reads page 5 (C = 0 from run)
check("reuDirPageDma (read) writes reuDirPage = 5", m.mem[TAG] == 5, m.mem[TAG])
got, dmas = read(11)
check("after another page moved in, a read on page 1 DMAs it again and is right",
      dmas == 1 and got == model(11), (dmas, got))
STUB = 0x0200                                             # sec / jmp reuDirPageDma: the write path
m.poke(STUB, 0x38, 0x4C, S("reuDirPageDma") & 0xFF, S("reuDirPageDma") >> 8)
m.run(STUB, a=1)                                          # page 1 is what the buffer holds
check("reuDirPageDma writes reuDirPage on the write path as well (page 1)", m.mem[TAG] == 1, m.mem[TAG])

# --- dlPeekLibPages puts a library header through reuDirBuf -------------------------------
read(12)                                                  # page 1 held, tag 1
m.run(S("dlPeekLibPages"), x=LIB_FSREAD)
pages = m.mpu.a
check("dlPeekLibPages: fsread.lib's header was read (%d pages)" % pages, pages in (1, 2, 3), pages)
check("dlPeekLibPages leaves reuDirPage naming no page ($%02X)" % NO_PAGE, m.mem[TAG] == NO_PAGE,
      "$%02X" % m.mem[TAG])
LIBSLOT = next(s for s in range(1, 512) if model(s)[0] and model(s)[1] == sc("fsread.lib"))
got, dmas = read(LIBSLOT)          # the page reuFindFile left in the buffer before the header
check("the next read of a slot on the page reuFindFile ended on (%d, page %d) DMAs it again "
      "and returns fsread.lib's entry, not header bytes" % (LIBSLOT, LIBSLOT >> 3),
      dmas == 1 and got == model(LIBSLOT), (dmas, got))

# --- crafted entries: the name copy's bounds and the empty/deleted tests ---------------------
#  Written into the machine's REU copy and the model's image alike, on a page in each half
#  (slots 248-255, page 31, and 504-511, page 63), so both page computations are used.
CRAFTED = [
    (0x00, b"abcdefghijk", 0x0123),   # 11 characters, no space: the bound ends the copy
    (0x00, b"a          ", 0x0001),   # one character
    (0x01, b"ab cdefghij", 0x0100),   # space inside: the name ends there; size in the hi byte only
    (0x80, b"deleted    ", 0x0040),   # deleted (b7), size set: empty
    (0x00, b"zerosize   ", 0x0000),   # size 0: empty
    (0x7F, b"flags7f    ", 0xFFFF),   # every flag bit but b7
    (0x00, b" lead      ", 0x0002),   # leading space: an empty name
    (0x02, b"xyz0123456z", 0x8000),
]


def craft(slot, flags, name, size):
    e = bytearray(32)
    e[0] = flags
    e[1:12] = bytes(sc(name.decode("latin-1")), "latin-1")
    off = 0x012345 + slot
    e[17], e[18], e[19] = off & 0xFF, off >> 8 & 0xFF, off >> 16
    e[20], e[21] = size & 0xFF, size >> 8
    for i, b in enumerate(e):
        reu[DIR_BASE + slot * 32 + i] = b
        m.reu[DIR_BASE + slot * 32 + i] = b


for base in (248, 504):
    for i, (flags, name, size) in enumerate(CRAFTED):
        craft(base + i, flags, name, size)
m.poke(TAG, 0xFF)                                          # the buffer holds none of them
wrong = []
for base in (248, 504):
    for i in range(len(CRAFTED)):
        got, _ = read(base + i)
        if got != model(base + i):
            wrong.append((base + i, got, model(base + i)))
check("crafted entries on pages 31 and 63: 11-character, 1-character and spaced names, "
      "deleted, size 0, flag bits, a leading space", not wrong, wrong[:3])

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
