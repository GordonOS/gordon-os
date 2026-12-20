#!/usr/bin/env python3
"""Count CPU cycles of the kernel's hot paths by running the built kernel under py65.

What it runs: the committed or freshly built `build/gordon-os.prg`, with labels from
`build/main.sym`, on py65's 6502 core. Around it:

  REU      every transfer really happens, against a copy of the REU image in memory
           (types 00 C64->REU, 01 REU->C64, 10 swap; the address registers are written
           back when autoload is off, as the hardware does). The CPU is stalled while a
           real REU transfers, so each transfer is charged 1 cycle per byte (2 for a
           swap) and reported separately as "DMA stall".
  CIA #1   `$DC01` reads `$FF` (no key, no joystick), `$DC0D` reads Timer A.
  VIC      `$D019` reads 0 (no raster interrupt pending).

Kernel state is NOT booted: each path starts from state set by hand (task 1 alive,
focused and displayed, priority 1, no sleepers, no screen switch or sprite hand-over
pending). The figures therefore describe those code paths, not a whole running system.
Cycles are counted from a routine's entry to its return; for `switchTask`, to its return
into `irqResume`.

The text group also checks correctness, not only cost: `blitChar` is run for all 256
screen codes and each cell it writes is compared with the font's bytes read straight
from the REU image (and `fontGlyph`'s scratch copy likewise). A mismatch makes the
tool exit 1.

Needs py65 (`pip install py65`, already in the repo's .venv). Run it from anywhere:

    .venv/Scripts/python tools/measure-cycles.py             (Windows)
    .venv/bin/python tools/measure-cycles.py                 (Linux/macOS)

The frame group runs CIA #2's timer NMI whole, nmiHandler's entry to its rti: idle, a
colour change, eight sprites published, a frame hook, and a late frame. The load group runs
dlLoadCore on two fixture task files it writes into the REU copy (1 KB with 32 fixups, 4 KB
with 256) and checks the relocated code byte for byte, a 16-page pool search that fails,
and dlEvict of one task with and without a program-RAM block, checking the victim is
swapped and its pages freed; a wrong result exits 1. The string group runs printString on
10 and 30 characters. The overlay group runs the overlay manager on the built ovltest.com
(tools/py65overlay.py): a change of two sizes and an entry whose overlay is resident.

Options: --prg, --sym, --image to point at other files;
--only switch|irq|text|scroll|reu|dir|frame|load|string|overlay to run one group (dir runs
fsread.lib's kReuDirEntry from tasks-out/fsreadlib.bin against a full directory it writes
into the REU copy: every slot used, every name 11 characters, the worst case, so the figures
do not move when files are added to the image; load's fixtures are generated the same way);
--max FILE to check every measured path against a ceiling file (CI
runs this, see tools/cycle-ceilings.json). `--max` exits 1 on a path over its
ceiling, and also when a ceiling names no row -- renaming a case must not silently
drop its guard. Otherwise compare its output before and after a change.
"""

import argparse
import os
import sys

# This module is loaded BY PATH by tests/py65/* (importlib spec from the file), so
# tools/ is not on sys.path yet: put it there before the shared kernel module.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from py65kernel import (Machine, PAL_HZ, TICK_HZ, MEASURED_TASK, SENTINEL,  # noqa: E402
                        ROOT, font_offset, font_state, load_symbols, slots, task_state)

# --- reporting --------------------------------------------------------------------
ROWS = []


def row(label, cpu, m):
    total = cpu + m.stall
    ROWS.append((label, cpu, m.stall, total, m.dmas))
    return total


def section(title):
    ROWS.append((title, None, None, None, None))


# --- the measurements --------------------------------------------------------------
def measure_switch(new):
    section("switchTask: timer tick, entry to the return into irqResume")
    cases = [
        ("one task alive, switches to itself", dict(alive=1)),
        ("  same, 64-byte ZP window", dict(alive=1, zp_len=64)),
        ("  priority 2, slice left (svSameTask)", dict(alive=1, prio=2)),
        ("two tasks, focused -> background", dict(alive=2)),
        ("  same, 64-byte ZP window", dict(alive=2, zp_len=64)),
    ]
    results = {}
    for label, kw in cases:
        m = new()
        task_state(m, **kw)
        # the stack irqHandler leaves: PCH PCL SR A X Y, then jsr switchTask's return
        m.mpu.sp = 0xFF
        for b in (0x12, 0x34, 0x20, 0, 0, 0):
            m.push(b)
        ret = m.S("irqResume") - 1
        m.push(ret >> 8)
        m.push(ret & 0xFF)
        cpu = m.run(m.S("switchTask"), sp=m.mpu.sp, until=m.S("irqResume"))
        results[label] = row("%s (next: task %d)" % (label, m.mem[0xFD]), cpu, m)
    return results


def measure_irq(new):
    section("IRQ prologue and keyboard, no key pressed")
    for total in (2, 5, 11):
        m = new()
        task_state(m, alive=1, total=total)
        m.mpu.sp = 0xFF
        for b in (0x12, 0x34, 0x20):
            m.push(b)
        cpu = m.run(m.S("irqHandler"), sp=m.mpu.sp, until=m.S("switchTask"))
        row("irqHandler up to jsr switchTask, totalTasks=%d" % total, cpu, m)
    m = new()
    task_state(m)
    kb = row("kbPoll", m.run(m.S("kbPoll")), m)
    m = new()
    task_state(m)
    row("  of which scanKeyboardHw", m.run(m.S("scanKeyboardHw")), m)
    for alive, total in ((1, 2), (3, 4), (10, 11), (1, 11)):
        m = new()
        task_state(m, alive=alive, total=total)
        row("findNextAlive, %d alive of %d slots" % (alive, total),
            m.run(m.S("findNextAlive")), m)
    return kb


FS_DATA_BASE = 0x05D000     # the REU address of FS offset 0 (FSToReuAddr)
FONT_GLYPHS = 0x19E2        # fontGlyph's 8-byte scratch (kernel.inc)


def hidden_state(m, font_off):
    """Task 1 has a surface; task 2 holds the display and the keyboard focus, so
    task 1's output goes to its REU slot."""
    font_state(m, font_off)
    task_state(m, alive=2)
    m.poke(m.S("kbFocus"), 2)
    m.run(m.S("shadowHiOf"))    # records taskShadowHi for task 1's surface


def measure_text(new, font_off):
    section("text output: one character on the displayed screen")
    m = new()
    font_state(m, font_off)
    pc_total = row("printChar (screen code $01)", m.run(m.S("printChar"), a=0x01), m)
    m = new()
    hidden_state(m, font_off)
    row("printChar, background surface (slot blit)", m.run(m.S("printChar"), a=0x01), m)
    m = new()
    font_state(m, font_off)
    row("kCharAt (1-byte shadow read)", m.run(m.S("charAt"), a=5, y=5), m)
    m = new()
    font_state(m, font_off)
    m.poke(0xF5, 0x00, 0xC0)                                      # kPtr: any 40-byte dest
    row("kReadRow (40-byte shadow read)", m.run(m.S("readRow"), a=5), m)
    m = new()
    font_state(m, font_off)
    bc_total = row("  blitChar", m.run(m.S("blitChar"), a=0x01, x=5, y=5), m)
    m = new()
    font_state(m, font_off)
    row("    fontGlyph (to its scratch buffer)", m.run(m.S("fontGlyph"), a=0x01), m)
    m = new()
    font_state(m, font_off)
    m.poke(0xF9, 0x00, 0xC0)                                      # srcPtr: any 8 bytes
    row("    blitGlyphFb (custom glyph: address + 8-byte CPU copy)",
        m.run(m.S("blitGlyphFb"), x=5, y=5), m)

    # correctness: every screen code, against the font bytes in the image
    font = m.reu[FS_DATA_BASE + font_off:FS_DATA_BASE + font_off + 2048]
    cell = 0x2000 + 5 * 320 + 5 * 8
    bad = []
    m = new()
    font_state(m, font_off)
    for code in range(256):
        m.run(m.S("blitChar"), a=code, x=5, y=5)
        if bytes(m.mem[cell + i] for i in range(8)) != font[code * 8:code * 8 + 8]:
            bad.append("blitChar $%02X" % code)
        m.run(m.S("fontGlyph"), a=code)
        if bytes(m.mem[FONT_GLYPHS + i] for i in range(8)) != font[code * 8:code * 8 + 8]:
            bad.append("fontGlyph $%02X" % code)
    return pc_total, bc_total, bad


def measure_scroll(new, font_off):
    """printChar wrapping off the last row of the displayed screen: the region scrolls
    inside printChar's sei, so the whole total is an interrupts-off window (the raster
    IRQ's line-0 work is late by this much when it collides with one)."""
    section("text output: a character that wraps off the last row (the region scrolls)")
    for top, label in ((0, "the full screen (25 rows)"), (12, "13 rows"), (23, "2 rows")):
        m = new()
        font_state(m, font_off)
        m.poke(m.S("taskScrollTop") + MEASURED_TASK, top)
        m.poke(m.S("taskScrollBottom") + MEASURED_TASK, 24)
        m.poke(m.S("cursorState"), 39, 24)                         # col 39, last row
        row("printChar at the last cell, region = %s" % label,
            m.run(m.S("printChar"), a=0x01, cap=2000000), m)
    #  A background surface scrolls its REU slot row by row (scrollScreenSlot)
    #  with the char shadow following through pcShadowScroll.
    m = new()
    hidden_state(m, font_off)
    m.poke(m.S("taskScrollTop") + MEASURED_TASK, 0)
    m.poke(m.S("taskScrollBottom") + MEASURED_TASK, 24)
    m.poke(m.S("cursorState"), 39, 24)
    row("printChar at the last cell, background surface (slot scroll, 25 rows)",
        m.run(m.S("printChar"), a=0x01, cap=4000000), m)


def measure_reu(new):
    section("REU helpers")
    m = new()
    m.status = 0x40
    row("reuWait on a finished transfer", m.run(m.S("reuWait")), m)


# --- the directory reader (fsread.lib) ---------------------------------------------
DIR_BASE = 0x059000             # reuFsDirBase (512 entries x 32 B)
DATA_BASE = 0x05D000            # reuFsDataBase
LIB_ORIGIN = 0x5000             # libraries are assembled here; the entry table is at +256


class Sum:
    """Totals of several runs, shaped like a Machine for row()."""
    def __init__(self):
        self.cpu = self.stall = self.dmas = 0

    def add(self, m, cpu):
        self.cpu += cpu
        self.stall += m.stall
        self.dmas += m.dmas


def measure_dir(new):
    section("directory: kReuDirEntry (fsread.lib), every slot used, 11-character names")
    path = os.path.join(ROOT, "tasks-out", "fsreadlib.bin")
    if not os.path.isfile(path):
        sys.exit("measure-cycles: %s is missing -- build the tasks first" % path)
    lib = open(path, "rb").read()

    def dir_machine():
        m = new()
        S = m.S
        for i, b in enumerate(lib):
            m.mem[LIB_ORIGIN + i] = b
        m.poke(S("reuFsDirBaseLo"), DIR_BASE & 0xFF, DIR_BASE >> 8 & 0xFF, DIR_BASE >> 16)
        m.poke(S("reuFsDataBaseLo"), DATA_BASE & 0xFF, DATA_BASE >> 8 & 0xFF, DATA_BASE >> 16)
        m.poke(S("reuFsEnabled"), 0xA5)
        m.poke(S("kPtr"), 0x00, 0x60)                       # the 12-byte name buffer
        for slot in range(1, 512):                          # flags 0, an 11-char name, size, offset
            e = DIR_BASE + slot * 32
            name = [0x06, 0x09, 0x0C, 0x05, 0x30 + slot // 100, 0x30 + slot // 10 % 10,
                    0x30 + slot % 10, 0x2E, 0x14, 0x13, 0x0B]  # "file###.tsk" in screen codes
            m.reu[e:e + 32] = bytes([0] + name + [0x20] * 5 + [0, slot & 0xFF, slot >> 8, 0x00, 0x04]
                                    + [0] * 10)
        return m, m.mem[LIB_ORIGIN + 260] | m.mem[LIB_ORIGIN + 261] << 8

    m, entry = dir_machine()
    row("kReuDirEntry, a slot on a page the buffer does not hold", m.run(entry, a=9), m)
    row("kReuDirEntry, a slot on the page the buffer holds", m.run(entry, a=10), m)
    for label, clear in (("kReuDirEntry, all 512 slots", False),
                         ("  the same walk, reuDirPage cleared before each call", True)):
        m, entry = dir_machine()
        s = Sum()
        for slot in range(512):
            if clear:
                m.poke(m.S("reuDirPage"), 0xFF)
            s.add(m, m.run(entry, a=slot & 0xFF, x=slot >> 8))
        row(label, s.cpu, s)


# --- the NMI frame service ----------------------------------------------------------
FRAME_RET = 0x6000              # the interrupted PC: a task in the pool
FRAME_HOOK = 0x6100             # a frame hook that returns at once


def measure_frame(new):
    """One frame tick: CIA #2's timer A NMI from nmiHandler's entry to its rti, on time
    unless the case says otherwise. The display owner is the measured task; the hook
    case gives it a frame hook that is a bare rts, so the row is the kernel's cost of
    calling one."""
    section("frame: the timer NMI, nmiHandler entry to its rti")
    cases = [
        ("frame NMI, nothing to do (no colour, no sprites, no hook)", {}),
        ("frame NMI, a colour change pending", dict(colour=True)),
        ("frame NMI, eight sprites published", dict(sprites=True)),
        ("frame NMI, the display owner's frame hook (a bare rts)", dict(hook=True)),
        ("frame NMI, late (an REU transfer held it): nothing applied", dict(late=True)),
    ]
    for label, kw in cases:
        m = new()
        S = m.S
        task_state(m)
        m.poke(S("frmOnTimeHi"), 0x47)
        m.mem[0xDD05] = 0x40 if kw.get("late") else 0x4C       # timer A high byte
        m.mem[0xDD0D] = 0x01                                    # timer A underflowed
        m.poke(S("splitLineHi"), 0xFF)                          # no split asked for
        m.poke(S("gfxColorPending"), 1 if kw.get("colour") else 0)
        m.poke(S("sprBusy"), 0)
        m.poke(S("sprShEnable"), 0xFF if kw.get("sprites") else 0)
        m.poke(S("sprPubMask"), 0xFF if kw.get("sprites") else 0)
        if kw.get("hook"):
            m.poke(FRAME_HOOK, 0x60)                            # rts
            m.poke(S("taskHookLo") + MEASURED_TASK, FRAME_HOOK & 0xFF)
            m.poke(S("taskHookHi") + MEASURED_TASK, FRAME_HOOK >> 8)
        m.mpu.sp = 0xFF
        for b in (FRAME_RET >> 8, FRAME_RET & 0xFF, 0x20):     # PCH, PCL, P (B clear)
            m.push(b)
        row(label, m.run(m.S("nmiHandler"), sp=m.mpu.sp, until=FRAME_RET), m)


# --- the loader: dlLoadCore on a fixed fixture, the pool search, eviction -------------
FIXTURE_FS = 0xE00000 - 0x05D000    # FS offset of the fixture file: REU $E00000, past the image's files
LOAD_ORIGIN_HI = 0x50               # the nominal origin every task is assembled at


def fixture(code_bytes, fixups):
    """A task file the measurement owns, so the figures do not move with the tree:
    a header page (dlLoadCore skips it), `code_bytes` of code and a fixup table of
    `fixups` offsets spread evenly through the code. Returns (file, code, offsets)."""
    code = bytes((i * 7 + 3) & 0xFF for i in range(code_bytes))
    step = code_bytes // fixups
    offsets = [i * step + 1 for i in range(fixups)]
    table = b"".join(bytes((o & 0xFF, o >> 8)) for o in offsets)
    return bytes(256) + code + table, code, offsets


def measure_load(new):
    section("loader: dlLoadCore (allocate, code DMA, fixups) on a fixture; pool; eviction")
    POOL_BASE = 0x5300
    bad = []
    for label, size, nfix in (("dlLoadCore, a 1 KB task with 32 fixups, empty pool", 1024 - 16, 32),
                              ("dlLoadCore, a 4 KB task with 256 fixups, empty pool", 4096 - 16, 256)):
        m = new()
        S = m.S
        data, code, offsets = fixture(size, nfix)
        base = 0x05D000 + FIXTURE_FS
        m.reu[base:base + len(data)] = data
        for i in range(15):
            m.poke(S("poolBitmap") + i, 0)                      # every pool page free
        m.poke(S("kArg") + 1, LOAD_ORIGIN_HI)
        m.poke(S("kArg") + 2, size & 0xFF, size >> 8)
        m.poke(S("kArg") + 5, 0, 0)                             # no data buffer, no ZP
        m.poke(S("dlFlags"), 0x01)                              # KF_RELOCATABLE
        m.poke(S("dlRamPages"), 0)
        m.poke(S("dlAllocHi"), 0)                               # a task: lowest fit
        m.poke(S("dlFsSave"), FIXTURE_FS & 0xFF, FIXTURE_FS >> 8 & 0xFF, FIXTURE_FS >> 16)
        m.poke(S("dlFixCountLo"), nfix & 0xFF, nfix >> 8)
        row(label, m.run(S("dlLoadCore")), m)
        # correctness: page 0 holds the code, each fixup byte moved by the delta
        delta = (POOL_BASE >> 8) - (LOAD_ORIGIN_HI + 1)
        want = bytearray(code)
        for o in offsets:
            want[o] = (want[o] + delta) & 0xFF
        got = bytes(m.mem[POOL_BASE + i] for i in range(size))
        if m.mpu.p & 1 or got != bytes(want):
            bad.append(label)

    # the pool search that fails: every other page used, so no 16-page run exists
    m = new()
    S = m.S
    for i in range(15):
        m.poke(S("poolBitmap") + i, 0x55)
    m.poke(S("dlAllocHi"), 0)
    row("allocFromPool, 16 pages, every other page used (no fit)", m.run(S("allocFromPool"), x=16), m)

    # eviction: one resident task, the only candidate
    for label, ram in (("dlEvict, one 16-page task, no libraries or blocks", 0),
                       ("dlEvict, one 16-page task with an 8-page program-RAM block", 8)):
        m = new()
        S = m.S
        task_state(m, alive=2)
        for i in range(15):
            m.poke(S("poolBitmap") + i, 0)
        m.poke(S("poolBitmap"), 0xFF, 0xFF, 0xFF if ram else 0)  # pages 0-15 (+16-23)
        for slot in range(8):                                    # MAX_DYN_TASKS
            m.poke(S("dynTaskId") + slot, 0xFF)
        victim = 2
        m.poke(S("dynTaskId"), victim)
        m.poke(S("dynTaskFlags"), 0)
        m.poke(S("dynTaskResidency"), 0xFF)
        m.poke(S("dynTaskStartPage"), 0)
        m.poke(S("dynTaskPageCount"), 16)
        m.poke(S("dynTaskLibMaskLo"), 0)
        m.poke(S("dynTaskLibMaskHi"), 0)
        m.poke(S("dynTaskRamPages"), ram)
        m.poke(S("dynTaskRamStartPage"), 16 if ram else 0xFF)
        m.poke(S("dlNoSelfEvict"), 0)
        cpu = m.run(S("dlEvict"))
        row(label, cpu, m)
        if m.mpu.p & 1 or m.mem[S("taskState") + victim] != 4 or m.mem[S("poolBitmap")] != 0:
            bad.append(label)
    return bad


# --- string output --------------------------------------------------------------------
def measure_string(new, font_off):
    section("string output: kPrintString on the displayed screen, no wrap")
    for text in ("abcdefghij", "abcdefghijklmnopqrstuvwxyzabcd"):
        m = new()
        font_state(m, font_off)
        m.poke(m.S("cursorState"), 0, 5)                        # col 0, row 5
        addr = 0x6000
        for i, ch in enumerate(text):
            m.poke(addr + i, ord(ch) - 0x60)                    # a-z as screen codes 1-26
        m.poke(addr + len(text), 0)
        m.poke(m.S("kPtr"), addr & 0xFF, addr >> 8)
        row("printString, %d characters" % len(text), m.run(m.S("printString"), cap=2000000), m)


# --- task overlays (src/tasks/overlay.inc, on the built ovltest.com) -------------------
def measure_overlay():
    """The overlay manager on ovltest.com, its code at page $70 (tools/py65overlay.py).
    The manager programs the REU itself; a change is charged its CPU cycles and one stall
    cycle per byte its transfers move."""
    from py65overlay import Task, TaskFile
    section("task overlays: <manager>.ensure on ovltest.com")
    tf = TaskFile(ROOT, "ovltest", "ovltest")
    t = Task(tf, 0x70)
    t.call(tf.init)
    for k in (1, 2):
        _, body, length, fix = tf.overlay(k)
        t.call(tf.ensure, a=k)
        m = Sum()
        m.cpu, m.stall, m.dmas = t.cycles, t.stall, t.reads
        row("overlay change, %d bytes and %d fixups" % (length, len(fix)), m.cpu, m)
    t.call(tf.ensure, a=2)
    m = Sum()
    m.cpu = t.cycles
    row("overlay already in the window", m.cpu, m)


# --- ceilings -----------------------------------------------------------------------
def check_ceilings(path, partial):
    """Compare every measured row against the ceiling file; return a failure count.

    The file is JSON `{"<label>": <cycles>, ...}`. A key that ends in `*` is a label
    prefix and applies to every row whose label starts with it, so one entry can
    cover a group of cases. A key that matches no row is a failure unless the run is
    partial (`--only`), because a renamed case would otherwise lose its guard in
    silence.

    Only the total is compared (CPU + DMA stall): a path that trades CPU cycles for a
    DMA is not slower in the sense a user feels, and both halves are printed anyway.
    """
    import json
    with open(path) as fh:
        ceilings = json.load(fh)
    measured = [(lbl, tot) for lbl, cpu, _stall, tot, _dmas in ROWS if cpu is not None]
    failures = 0
    checks = 0
    for key in ceilings:
        if key.startswith("_"):
            continue                       # a "// comment" key
        ceiling = ceilings[key]
        hits = [(lbl, tot) for lbl, tot in measured
                if lbl.startswith(key[:-1])] if key.endswith("*") else \
               [(lbl, tot) for lbl, tot in measured if lbl == key]
        if not hits:
            if not partial:
                print("ceiling: no row matches %r" % key)
                failures += 1
            continue
        for lbl, tot in hits:
            checks += 1
            if tot > ceiling:
                print("ceiling: %s is %d cycles, over the %d ceiling"
                      % (lbl, tot, ceiling))
                failures += 1
    print("\nceilings: %d checked, %d over" % (checks, failures))
    return failures


# --- main ---------------------------------------------------------------------------
def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--prg", default=os.path.join(ROOT, "build", "gordon-os.prg"))
    ap.add_argument("--sym", default=os.path.join(ROOT, "build", "main.sym"))
    ap.add_argument("--image", default=os.path.join(ROOT, "reu", "REU.bin"))
    ap.add_argument("--only", choices=("switch", "irq", "text", "scroll", "reu", "dir",
                                       "frame", "load", "string", "overlay"))
    ap.add_argument("--max", dest="max_file",
                    help="JSON file of per-path cycle ceilings (see tools/cycle-ceilings.json)")
    args = ap.parse_args(argv)

    for path in (args.prg, args.sym, args.image):
        if not os.path.isfile(path):
            sys.exit("measure-cycles: %s is missing -- build the kernel and the REU "
                     "image first" % path)
    with open(args.prg, "rb") as fh:
        prg = fh.read()
    with open(args.image, "rb") as fh:
        reu = fh.read()
    sym = load_symbols(args.sym)
    font_off = font_offset(args.image)

    def new():
        return Machine(prg, reu, sym)

    solo = kb = None
    text = None
    if args.only in (None, "switch"):
        solo = measure_switch(new)["one task alive, switches to itself"]
    if args.only in (None, "irq"):
        kb = measure_irq(new)
    if args.only in (None, "text"):
        text = measure_text(new, font_off)
    if args.only in (None, "scroll"):
        measure_scroll(new, font_off)
    if args.only in (None, "reu"):
        measure_reu(new)
    if args.only in (None, "dir"):
        measure_dir(new)
    if args.only in (None, "frame"):
        measure_frame(new)
    load_bad = []
    if args.only in (None, "load"):
        load_bad = measure_load(new)
    if args.only in (None, "string"):
        measure_string(new, font_off)
    if args.only in (None, "overlay"):
        measure_overlay()

    print("%-58s %6s %6s %6s %5s" % ("path", "cpu", "stall", "total", "DMAs"))
    for label, cpu, stall, total, dmas in ROWS:
        if cpu is None:
            print("\n== %s" % label)
        else:
            print("%-58s %6d %6d %6d %5d" % (label, cpu, stall, total, dmas))

    print()
    pct = lambda cycles: 100.0 * cycles * TICK_HZ / PAL_HZ
    if solo is not None:
        print("a task switching to itself: %d cycles per tick = %.1f%% of a PAL C64"
              % (solo, pct(solo)))
    if kb is not None:
        print("kbPoll with no key: %d cycles per tick = %.1f%%" % (kb, pct(kb)))
    if text is not None:
        pc_total, bc_total, bad = text
        print("printChar %d cycles, blitChar %d; glyphs for all 256 screen codes: %s"
              % (pc_total, bc_total, "match the font" if not bad else
                 "%d MISMATCH(ES): %s" % (len(bad), ", ".join(bad[:8]))))
        if bad:
            return 1
    if args.only in (None, "load"):
        print("loader: %s" % ("the fixtures relocate correctly and eviction swaps its victim"
                              if not load_bad else "WRONG RESULT: %s" % ", ".join(load_bad)))
        if load_bad:
            return 1
    if args.max_file:
        if check_ceilings(args.max_file, args.only is not None):
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
