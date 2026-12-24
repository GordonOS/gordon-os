"""py65 failure-path tests for the loader, library loader and lazy failure path.

Exercises the built kernel on malformed headers/fixups, pool exhaustion, missing
and corrupt library files, clean rollback (no pool-page leaks), jump-entry
restoration after libFree, libLazy preserving the C ABI state around a load, and
the documented lazy-load failure path terminating through libFailExit.

Usage: python tests/py65/loader_failure.py [root]
"""
import importlib.util
import os
import struct
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

import gordon_facts as gf  # noqa: E402
import py65kernel as pk  # noqa: E402
from reufs import DIR_BASE, DATA_BASE, ReuImage  # noqa: E402

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = pk.load_symbols(os.path.join(ROOT, "build", "main.sym"))
reu_image = bytearray(open(os.path.join(ROOT, "reu", "REU.bin"), "rb").read())
jumps = gf.jumptable_addresses(root=ROOT)
tables = gf.lib_tables(root=ROOT)
lib_ids = gf.lib_ids(root=ROOT)
NBYTES = sym["mallocOwner"] - sym["poolBitmap"]
FIXTURE_FS = 0xE00000 - 0x05D000
LOAD_ORIGIN_HI = 0x50
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def pool_bytes(m):
    S = m.S
    return bytes(m.mem[S("poolBitmap") + i] for i in range(NBYTES))


def pool_nonzero(m):
    return any(pool_bytes(m))


# --- dynParseHeader: malformed header fields refuse cleanly, SP balanced ----------
def parse_header(header):
    m = pk.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    S = m.S
    for i in range(512):
        m.mem[S("scratchBuf") + i] = 0
    for i, b in enumerate(header[:256]):
        m.mem[S("scratchBuf") + i] = b
    m.poke(S("kPtr"), S("scratchBuf") & 0xFF, S("scratchBuf") >> 8)
    m.poke(S("dataPtr"), 0x00, 0x60)
    m.poke(S("kArg") + 1, 0xAA)
    m.run(S("dynParseHeader"), sp=0xF0, cap=50000)
    return m, m.mpu


def header_ok(label, data, want_carry):
    m, p = parse_header(data)
    S = m.S
    err = m.mem[S("kArg")]
    check("%s: %s, kArg=%d, SP balanced" % (label, "C=1" if want_carry else "C=0",
                                             err),
          bool(p.p & 1) == want_carry and p.sp == 0xF0 and
          (not want_carry or err in (1, 14)),
          "C=%d kArg=%d sp=$%02X" % (p.p & 1, err, p.sp))


base_hdr = bytearray(open(os.path.join(ROOT, "tasks-out", "ps.bin"), "rb").read()[:256])
header_ok("valid header parses", base_hdr, False)
for label, off, val, want in (
        ("bad magic low", 0, base_hdr[0] ^ 1, True),
        ("bad magic high", 1, base_hdr[1] ^ 1, True),
        ("bad TASK_ABI", 255, 0, True),
        ("bad fixup_offset low", 13 + base_hdr[12] + 2, base_hdr[13 + base_hdr[12] + 2] ^ 1, True),
        ("bad fixup_offset high", 13 + base_hdr[12] + 3, base_hdr[13 + base_hdr[12] + 3] ^ 1, True)):
    bad = bytearray(base_hdr)
    bad[off] = val
    header_ok(label, bad, want)
for label, nlen in (("name_len 0", 0), ("name_len 13", 13), ("name_len 255", 255)):
    bad = bytearray(base_hdr)
    bad[12] = nlen
    header_ok(label, bad, True)
bad = bytearray(base_hdr)
bad[5:7] = b"\x00\x00"                   # code_size = 0, trailer now mismatched
header_ok("code_size 0", bad, True)
header_ok("truncated header page", base_hdr[:120], True)

# --- dlLoadCore: corrupt fixups, pool full, RAM-region refusals and rollback ----
def fixture(code_bytes, fixups, offsets=None):
    code = bytes((i * 7 + 3) & 0xFF for i in range(code_bytes))
    if offsets is None:
        step = code_bytes // fixups
        offsets = [i * step + 1 for i in range(fixups)]
    table = b"".join(struct.pack("<H", o) for o in offsets)
    return bytes(256) + code + table, code, offsets


def load_machine(code_bytes=1024, fixups=4, offsets=None, flags=0x01,
                 ram=0, size=None):
    m = pk.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    S = m.S
    data, code, offs = fixture(code_bytes, fixups, offsets)
    base = 0x05D000 + FIXTURE_FS
    m.reu[base:base + len(data)] = data
    for i in range(NBYTES):
        m.mem[S("poolBitmap") + i] = 0
    m.poke(S("kArg") + 1, LOAD_ORIGIN_HI)
    sz = code_bytes if size is None else size
    m.poke(S("kArg") + 2, sz & 0xFF, sz >> 8)
    m.poke(S("kArg") + 5, 0, 0)
    m.poke(S("dlFlags"), flags)
    m.poke(S("dlRamPages"), ram)
    m.poke(S("dlAllocHi"), 0)
    m.poke(S("dlFsSave"), FIXTURE_FS & 0xFF, FIXTURE_FS >> 8 & 0xFF,
           FIXTURE_FS >> 16 & 0xFF)
    m.poke(S("dlFixCountLo"), fixups & 0xFF, fixups >> 8)
    for slot in range(8):
        m.poke(S("dynTaskId") + slot, 0xFF)
    m.poke(S("dynTaskCount"), 0)
    return m, S, code, offs


def run_load(m, S, cap=300000):
    m.run(S("dlLoadCore"), cap=cap)
    return bool(m.mpu.p & 1), m.mem[S("kArg")]


m, S, code, offs = load_machine()
ok, err = run_load(m, S)
delta = (0x53 << 0) - (LOAD_ORIGIN_HI + 1)
want = bytearray(code)
for o in offs:
    want[o] = (want[o] + delta) & 0xFF
got = bytes(m.mem[0x5300 + i] for i in range(len(code)))
check("dlLoadCore fixture: valid load succeeds and relocates every fixup",
      not ok and m.mem[S("kPtr")] == 0 and m.mem[S("kPtr") + 1] == 0x53 and
      got == bytes(want), "C=%d kArg=%d" % (ok, err))

m, S, _, _ = load_machine(offsets=[1, 5, 1024])
ok, err = run_load(m, S)
check("dlLoadCore corrupt fixup (offset == code size): error 1 and no pool leak",
      ok and err == 1 and not pool_nonzero(m), "C=%d kArg=%d pool=%r" % (ok, err, pool_bytes(m)))

m, S, _, _ = load_machine(offsets=[1, 5, 2000], flags=0x11, ram=2)
ok, err = run_load(m, S)
check("dlLoadCore corrupt fixup with program-RAM region: error 1, frees code and RAM",
      ok and err == 1 and not pool_nonzero(m), "C=%d kArg=%d pool=%r" % (ok, err, pool_bytes(m)))

m, S, _, _ = load_machine(code_bytes=4096)
m.poke(S("poolBitmap"), *([0xFF] * NBYTES))
ok, err = run_load(m, S)
check("dlLoadCore with a full pool and no victim: error 4, bitmap untouched",
      ok and err == 4 and pool_bytes(m) == b"\xff" * NBYTES,
      "C=%d kArg=%d" % (ok, err))

m, S, _, _ = load_machine(flags=0x11, ram=0)
ok, err = run_load(m, S)
check("KF_MALLOC_RAM with zero pages: error 9, pool untouched",
      ok and err == 9 and not pool_nonzero(m), "C=%d kArg=%d" % (ok, err))

m, S, _, _ = load_machine(flags=0x11, ram=65)
ok, err = run_load(m, S)
check("KF_MALLOC_RAM over the cap: error 4, pool untouched",
      ok and err == 4 and not pool_nonzero(m), "C=%d kArg=%d" % (ok, err))

# --- dlReloc early refusals (origin alignment, RAM pages required) ---------------
def run_reloc(karg0, flags, ram):
    m = pk.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    S = m.S
    for i in range(NBYTES):
        m.mem[S("poolBitmap") + i] = 0
    m.poke(S("kArg"), karg0)
    m.poke(S("kArg") + 1, LOAD_ORIGIN_HI)
    m.poke(S("dlFlags"), flags)
    m.poke(S("dlRamPages"), ram)
    m.run(S("dlReloc"), cap=100000)
    return bool(m.mpu.p & 1), m.mem[S("kArg")], m, S


ok, err, m, S = run_reloc(1, 0x01, 0)
check("dlReloc: unaligned origin refused with error 8", ok and err == 8, "C=%d kArg=%d" % (ok, err))
ok, err, m, S = run_reloc(0, 0x11, 0)
check("dlReloc: KF_MALLOC_RAM with zero pages refused with error 9 before any eviction",
      ok and err == 9, "C=%d kArg=%d" % (ok, err))

# --- libLoad: missing, corrupt, pool-full refuse with no state/pool/entry leak -----
time_rows = [r for r in tables.call_rows if r.library == "LIB_TIME"]
time_id = lib_ids["LIB_TIME"]


def lib_images():
    img = bytearray(reu_image)
    e = ReuImage(os.path.join(ROOT, "reu", "REU.bin")).find("/gordonos/time.lib")
    if e is None:
        raise SystemExit("loader_failure: time.lib is not in reu/REU.bin")
    return img, e


def machine_with(img):
    m = pk.Machine(prg, bytearray(img), sym)
    m.run(sym["reuFsInitBoot"])
    return m


def lib_snapshot(m):
    S = m.S
    entries = {r.entry: bytes(m.mem[jumps[r.entry]:jumps[r.entry] + 3])
               for r in time_rows}
    return {
        "start": m.mem[S("libStartPage") + time_id],
        "pages": m.mem[S("libPages") + time_id],
        "pool": pool_bytes(m),
        "entries": entries,
    }


def lib_case(label, mutate, prepare=None, want_err=1):
    img, e = lib_images()
    mutate(img, e)
    m = machine_with(img)
    S = m.S
    if prepare:
        prepare(m, S)
    before = lib_snapshot(m)
    m.run(S("libLoad"), a=time_id, cap=300000)
    carry = bool(m.mpu.p & 1)
    err = m.mem[S("kArg")]
    after = lib_snapshot(m)
    check("%s: C=1 error %d, pool/library state and jump entries unchanged"
          % (label, want_err),
          carry and err == want_err and after["start"] == 0xFF and after["pages"] == 0
          and after["pool"] == before["pool"] and after["entries"] == before["entries"],
          "C=%d kArg=%d start=%02X pool_changed=%s entries_changed=%s"
          % (carry, err, after["start"], after["pool"] != before["pool"],
             after["entries"] != before["entries"]))


def tombstone(img, e):
    img[DIR_BASE + e.slot * 32] |= 0x80


def corrupt(img, e):
    img[DATA_BASE + e.offset] ^= 0xFF


def fill_pool(m, S):
    for i in range(NBYTES):
        m.mem[S("poolBitmap") + i] = 0xFF
    for slot in range(8):
        m.poke(S("dynTaskId") + slot, 0xFF)
    m.poke(S("dynTaskCount"), 0)


lib_case("libLoad missing library file", tombstone, want_err=5)
lib_case("libLoad corrupt library header", corrupt, want_err=1)
lib_case("libLoad with a full pool", lambda img, e: None, fill_pool, want_err=4)

# --- valid libLoad then libFree restores cold entries and releases pool pages -----
img, e = lib_images()
m = machine_with(img)
S = m.S
before = lib_snapshot(m)
m.run(S("libLoad"), a=time_id, cap=300000)
loaded = lib_snapshot(m)
check("libLoad valid time.lib: C=0, loaded pages, entries patched to jmp",
      not (m.mpu.p & 1) and loaded["start"] != 0xFF and loaded["pages"] > 0
      and pool_nonzero(m) and all(v[0] == 0x4C for v in loaded["entries"].values()),
      "start=%02X pages=%d" % (loaded["start"], loaded["pages"]))
m.run(S("libFree"), x=time_id, cap=100000)
freed = lib_snapshot(m)
check("libFree restores cold entries, libStartPage=$FF, libPages=0 and frees its pages",
      freed["start"] == 0xFF and freed["pages"] == 0 and not pool_nonzero(m)
      and freed["entries"] == before["entries"],
      "start=%02X pages=%d entries_restored=%s"
      % (freed["start"], freed["pages"], freed["entries"] == before["entries"]))

# --- libLazy success preserves the C ABI state around the load -------------------
m = machine_with(reu_image)
pk.task_state(m, alive=1, total=2)
for i, b in enumerate(b"hello\0"):
    m.mem[0x6000 + i] = b
m.poke(0xF5, 0x00, 0x60)                 # kPtr -> "hello"
m.poke(0xF9, 0x34, 0x12)                 # srcPtr marker
m.poke(0xF1, 0x78, 0x56)                 # dataPtr marker
markers = [0x9A, 0xBC, 0xDE, 0x00, 0x11, 0x22, 0x33, 0x44]
m.poke(0x4000, *markers)
strlen_addr = jumps["kStrlen"]
cold = bytes(m.mem[strlen_addr:strlen_addr + 3])
m.run(strlen_addr, sp=0xF7, cap=500000)
S = m.S
check("libLazy success: kStrlen returns length 5, entry patched, no pool leak",
      m.mpu.p & 1 == 0 and m.mpu.a == 5 and m.mem[strlen_addr] == 0x4C
      and pool_nonzero(m), "A=%d p=%02X entry=%r" % (m.mpu.a, m.mpu.p,
                                                     bytes(m.mem[strlen_addr:strlen_addr + 3])))
check("libLazy success preserves kPtr, srcPtr, dataPtr and the kArg block",
      m.mem[0xF5] == 0x00 and m.mem[0xF6] == 0x60 and
      m.mem[0xF9] == 0x34 and m.mem[0xFA] == 0x12 and
      m.mem[0xF1] == 0x78 and m.mem[0xF2] == 0x56 and
      [m.mem[0x4000 + i] for i in range(8)] == markers,
      "kPtr=%02X%02X src=%02X%02X data=%02X%02X kArg=%r"
      % (m.mem[0xF6], m.mem[0xF5], m.mem[0xFA], m.mem[0xF9],
         m.mem[0xF2], m.mem[0xF1],
         [m.mem[0x4000 + i] for i in range(8)]))
check("libLazy success left the old cold stub bytes replaced by jmp", cold[0] == 0x20)

# --- C runtime entry lazy-load failures terminate cleanly through libFailExit -----
stdio_entry = jumps["kCrtPrintf"]
stdio_id = lib_ids["LIB_STDIO"]
stdio_slot = ReuImage(os.path.join(ROOT, "reu", "REU.bin")).find("/gordonos/stdio.lib")
if stdio_slot is None:
    raise SystemExit("loader_failure: stdio.lib is not in reu/REU.bin")
MESSAGE = "could not load stdio.lib"


def lazy_fail_case(label, mutate, prepare=None):
    img = bytearray(reu_image)
    mutate(img)
    m = pk.Machine(prg, img, sym)
    pk.font_state(m, pk.font_offset(os.path.join(ROOT, "reu", "REU.bin")))
    S = m.S
    if prepare:
        prepare(m, S)
    col0, row0 = m.mem[S("cursorState")], m.mem[S("cursorState") + 1]
    pool_before = pool_bytes(m)
    cold = bytes(m.mem[stdio_entry:stdio_entry + 3])
    try:
        m.run(stdio_entry, until=S("libFailExit"), cap=400000)
        reached = m.mpu.pc == S("libFailExit")
    except SystemExit:
        reached = False
    col1, row1 = m.mem[S("cursorState")], m.mem[S("cursorState") + 1]
    check("%s: reaches libFailExit, prints %r (%d chars), entry and pool unchanged"
          % (label, MESSAGE, len(MESSAGE)),
          reached and col1 == col0 + len(MESSAGE) and row1 == row0
          and bytes(m.mem[stdio_entry:stdio_entry + 3]) == cold
          and pool_bytes(m) == pool_before and m.mem[S("libStartPage") + stdio_id] == 0xFF,
          "reached=%s cursor=(%d,%d)->(%d,%d) entry=%r pool=%r"
          % (reached, col0, row0, col1, row1,
             bytes(m.mem[stdio_entry:stdio_entry + 3]), pool_bytes(m)))


lazy_fail_case("missing stdio.lib", lambda img: img.__setitem__(
    DIR_BASE + stdio_slot.slot * 32, img[DIR_BASE + stdio_slot.slot * 32] | 0x80))
lazy_fail_case("corrupt stdio.lib header", lambda img: img.__setitem__(
    DATA_BASE + stdio_slot.offset, img[DATA_BASE + stdio_slot.offset] ^ 0xFF))
lazy_fail_case("full pool on first stdio call", lambda img: None, fill_pool)

print("FAILS:", fails)
sys.exit(1 if fails else 0)
