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

Options: --prg, --sym, --image to point at other files; --only switch|irq|text|reu to
run one group; --max FILE to check every measured path against a ceiling file (CI
runs this, see tools/cycle-ceilings.json). `--max` exits 1 on a path over its
ceiling, and also when a ceiling names no row -- renaming a case must not silently
drop its guard. Otherwise compare its output before and after a change.
"""

import argparse
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, os.pardir))
sys.path.insert(0, HERE)  # reufs.py, for the font's FS offset

try:
    from py65.devices.mpu6502 import MPU
    from py65.memory import ObservableMemory
except ImportError:
    sys.exit("measure-cycles: py65 is not installed -- run it with the repo's .venv "
             "python, or `pip install py65`")

from reufs import ReuImage, FsError  # noqa: E402

PAL_HZ = 985248
TICK_HZ = 59.2
MEASURED_TASK = 1          # the slot whose paths are measured
SENTINEL = 0xFFF0          # a return address nothing else uses


# --- inputs -----------------------------------------------------------------------
def load_symbols(path):
    sym = {}
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            m = re.match(r"\.label (\w+)=\$([0-9a-fA-F]+)", line.strip())
            if m:
                sym.setdefault(m.group(1), int(m.group(2), 16))
    return sym


def font_offset(image_path):
    """FS data offset of gordon.fnt -- what bootFontResolve stores in fontRec."""
    try:
        img = ReuImage(image_path)
    except FsError as exc:
        sys.exit("measure-cycles: %s" % exc)
    entry = img.find("gordon.fnt")
    if entry is None:
        sys.exit("measure-cycles: gordon.fnt is not in %s" % image_path)
    return entry.offset


# --- the machine ------------------------------------------------------------------
class Machine:
    def __init__(self, prg, reu, sym):
        self.sym = sym
        self.reu = bytearray(reu)            # a private copy: transfers write to it
        self.mem = ObservableMemory()
        base = prg[0] | prg[1] << 8
        for i, b in enumerate(prg[2:]):
            self.mem[base + i] = b
        self.regs = [0] * 16
        self.status = 0
        self.stall = 0
        self.dmas = 0
        self.mem.subscribe_to_read(range(0xDF00, 0xDF10), self._reu_read)
        self.mem.subscribe_to_write(range(0xDF00, 0xDF10), self._reu_write)
        self.mem.subscribe_to_read([0xDC01], lambda a: 0xFF)
        self.mem.subscribe_to_read([0xDC0D], lambda a: 0x01)
        self.mem.subscribe_to_read([0xD019], lambda a: 0x00)
        self.mpu = MPU(memory=self.mem)

    def S(self, name):
        if name not in self.sym:
            sys.exit("measure-cycles: label %s is not in the symbol file -- "
                     "was it renamed?" % name)
        return self.sym[name]

    def _reu_read(self, addr):
        reg = addr - 0xDF00
        if reg == 0:
            value = self.status | 0x10       # bit 4: a 256K-or-larger chip
            self.status = 0                  # reading clears IRQ/EOB/fault
            return value
        return self.regs[reg]

    def _reu_write(self, addr, value):
        reg = addr - 0xDF00
        self.regs[reg] = value
        if reg == 1 and value & 0x80:
            self._transfer(value)

    def _transfer(self, cmd):
        g = self.regs
        c64 = g[2] | g[3] << 8
        reu = (g[4] | g[5] << 8 | g[6] << 16) & 0xFFFFFF
        count = (g[7] | g[8] << 8) or 0x10000
        fix_c64, fix_reu = g[10] & 0x80, g[10] & 0x40
        kind = cmd & 3
        for _ in range(count):
            if kind == 0:
                self.reu[reu] = self.mem[c64]
            elif kind == 1:
                self.mem[c64] = self.reu[reu]
            elif kind == 2:
                self.mem[c64], self.reu[reu] = self.reu[reu], self.mem[c64]
            if not fix_c64:
                c64 = (c64 + 1) & 0xFFFF
            if not fix_reu:
                reu = (reu + 1) & 0xFFFFFF
        self.stall += count * (2 if kind == 2 else 1)
        self.dmas += 1
        self.status |= 0x40                  # end of block
        if not cmd & 0x20:                   # no autoload: registers show the end
            g[2], g[3] = c64 & 0xFF, c64 >> 8
            g[4], g[5], g[6] = reu & 0xFF, reu >> 8 & 0xFF, reu >> 16
            g[7], g[8] = 1, 0

    def poke(self, addr, *values):
        for i, v in enumerate(values):
            self.mem[addr + i] = v

    def push(self, value):
        self.mem[0x100 + self.mpu.sp] = value
        self.mpu.sp = (self.mpu.sp - 1) & 0xFF

    def run(self, addr, a=0, x=0, y=0, until=None, sp=0xFF, cap=500000):
        """Run from addr until `until` (or the pushed sentinel return). Returns CPU cycles."""
        mpu = self.mpu
        mpu.sp = sp
        if until is None:
            self.push((SENTINEL - 1) >> 8)
            self.push((SENTINEL - 1) & 0xFF)
            until = SENTINEL
        mpu.a, mpu.x, mpu.y, mpu.pc, mpu.p = a, x, y, addr, 0x24
        self.stall = 0
        self.dmas = 0
        start = mpu.processorCycles
        for _ in range(cap):
            if mpu.pc == until:
                return mpu.processorCycles - start
            mpu.step()
        sys.exit("measure-cycles: $%04X did not reach $%04X (pc=$%04X) -- the kernel "
                 "state set for this path is probably incomplete" % (addr, until, mpu.pc))


# --- kernel state -----------------------------------------------------------------
def task_state(m, alive=1, zp_len=0, prio=1, total=None):
    """Slots 1..alive ALIVE with surfaces; slot 1 focused and displayed."""
    S = m.S
    m.poke(0xFD, MEASURED_TASK)                                   # curTask
    m.poke(S("totalTasks"), total if total is not None else alive + 1)
    ret = S("irqResume") - 1
    for t in range(24):
        live = 1 <= t <= alive
        m.poke(S("taskState") + t, 1 if live else 0)
        m.poke(S("taskPriority") + t, 1)
        m.poke(S("taskSliceLeft") + t, 1)
        m.poke(S("screenAlloc") + t, 1 if live else 0)
        m.poke(S("screenOwner") + t, 0xFF)
        m.poke(S("taskZpLen") + t, zp_len if live else 0)
        m.poke(S("taskZpBase") + t, 0x02)
        m.poke(S("taskZpReuLo") + t, 0)
        m.poke(S("taskZpReuHi") + t, 0x80 + t)
        m.poke(S("taskThreadNameReuHi") + t, 0)
        m.poke(S("taskParent") + t, 0xFF)
        m.poke(S("taskGfxReuLo") + t, 0)
        m.poke(S("taskGfxReuHi") + t, (0x28 * t) & 0xFF)
        m.poke(S("taskGfxReuBank") + t, 1 + t // 6)
        m.poke(S("savedSP") + t, 0xF6)
        # every task's REU stack image returns into irqResume from savedSP + 1
        m.reu[t * 256 + 0xF7] = ret & 0xFF
        m.reu[t * 256 + 0xF8] = ret >> 8
    m.poke(S("taskPriority") + MEASURED_TASK, prio)
    m.poke(S("taskSliceLeft") + MEASURED_TASK, prio)
    m.poke(S("kbFocus"), MEASURED_TASK)
    m.poke(S("kbScreenReq"), 0xFF)
    m.poke(S("sprLiveOwner"), MEASURED_TASK)
    m.poke(S("keybLast"), 0xFF)


def font_state(m, font_off):
    S = m.S
    task_state(m)
    m.poke(0x19DB, font_off & 0xFF, font_off >> 8 & 0xFF, font_off >> 16)  # FONT_REC_*
    m.poke(S("taskShadowFlag") + MEASURED_TASK, 0)
    m.poke(S("cursorOn"), 0)
    m.poke(S("cursorState"), 5, 5)                                # col 5, row 5: no wrap
    m.poke(S("taskTextColor") + MEASURED_TASK, 1)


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


def measure_text(new, font_off):
    section("text output: one character on the displayed screen")
    m = new()
    font_state(m, font_off)
    pc_total = row("printChar (screen code $01)", m.run(m.S("printChar"), a=0x01), m)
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


def measure_reu(new):
    section("REU helpers")
    m = new()
    m.status = 0x40
    row("reuWait on a finished transfer", m.run(m.S("reuWait")), m)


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
    ap.add_argument("--only", choices=("switch", "irq", "text", "reu"))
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
    if args.only in (None, "reu"):
        measure_reu(new)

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
    if args.max_file:
        if check_ceilings(args.max_file, args.only is not None):
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
