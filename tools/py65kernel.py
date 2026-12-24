"""py65kernel.py -- the built kernel under py65, for the cycle measurements and the tests.

One loader for every script that executes kernel code on the host: `Machine` maps a
PRG and a REU image into a 6502 with the REU's registers emulated (the real DMA
types, the address registers written back when autoload is off), and `load_symbols`
reads `build/main.sym` so a caller names routines and variables instead of
addresses. `task_state` and `font_state` set the kernel state a scheduler or
output path expects.

Used by `tools/measure-cycles.py` (which measures cycles from it) and by
`tests/py65/*` (which check results through it). Needs py65 (`pip install py65`,
already in the repo's .venv):

    .venv/Scripts/python tools/measure-cycles.py        (Windows)
    .venv/bin/python tests/run_py65.py                  (Linux/macOS)
"""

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
    sys.exit("py65kernel: py65 is not installed -- run it with the repo's .venv "
             "python, or `pip install py65`")

from reufs import ReuImage, FsError  # noqa: E402

PAL_HZ = 985248
TICK_HZ = 59.2
MEASURED_TASK = 1          # the slot the cycle measurements run as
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


def slots(sym):
    """MAX_TASKS, read off the taskState table's own extent: the table runs from
    taskState to totalTasks, so a slot-count change is followed, not restated."""
    return sym["totalTasks"] - sym["taskState"]


def font_offset(image_path):
    """FS data offset of gordon.fnt -- what bootFontResolve stores in fontRec."""
    try:
        img = ReuImage(image_path)
    except FsError as exc:
        sys.exit("py65kernel: %s" % exc)
    entry = img.find("fonts/gordon.fnt")
    if entry is None:
        entry = img.find("gordon.fnt")
    if entry is None:
        sys.exit("py65kernel: gordon.fnt is not in %s" % image_path)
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
            sys.exit("py65kernel: label %s is not in the symbol file -- "
                     "was it renamed?" % name)
        return self.sym[name]

    def slots(self):
        """MAX_TASKS for this build (see the module-level slots())."""
        return slots(self.sym)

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
        sys.exit("py65kernel: $%04X did not reach $%04X (pc=$%04X) -- the kernel "
                 "state set for this path is probably incomplete" % (addr, until, mpu.pc))


# --- kernel state -----------------------------------------------------------------
def task_state(m, alive=1, zp_len=0, prio=1, total=None):
    """Slots 1..alive ALIVE with surfaces; slot 1 focused and displayed."""
    S = m.S
    m.poke(0xFD, MEASURED_TASK)                                   # curTask
    m.poke(S("totalTasks"), total if total is not None else alive + 1)
    ret = S("irqResume") - 1
    for t in range(m.slots()):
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
