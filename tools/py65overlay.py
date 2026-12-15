"""py65 harness for task overlays: a task's code placed and relocated at a pool page, so
src/tasks/overlay.inc's manager runs exactly as built. Used by tests/py65/overlay_load.py
and tools/measure-cycles.py (--only overlay).

Around the code: the kernel's kReuFindFile and the syscall are served from Python, and
the REU is a model of the real one -- the manager programs its registers itself, and a
write of a transfer command to $DF01 copies the bytes from the task file, placed at an FS
offset (FILE_OFFSET unless the caller picks one) in a data area at FS_DATA_BASE, as the
hardware would -- including its counter: it carries into the next bank inside a 512 KB
block but not out of bank 7, 15, 23, ..., where the rest of a transfer lands 512 KB
lower, as on a REU larger than 512 KB and in VICE. A transfer costs one stall cycle per
byte, while the REU holds the CPU.

The offsets of the manager's entry points and state come from the task's ovmeta segment
(tools/gen-task-asm.ps1 writes it): a macro call's labels are not in the symbol file.
"""
import os
import struct

from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

K_REU_FIND_FILE, K_SYSCALL = 0xE0BA, 0xE090
TASK_HI = 0x1883
REU_FS_DATA_BASE_VARS = 0x4260          # reuFsDataBaseLo/Hi/Bank
REU_FS_PTR, REU_FS_REMAIN = 0x426A, 0x426D
SLOT = 3
KARG, KPTR, SRCPTR = 0x4000, 0xF5, 0xF9
SENTINEL = 0x0300
OV_ERR_NOFILE, OV_ERR_BUSY, OV_ERR_RANGE, OV_ERR_READ = 1, 2, 3, 4
OV_RES_INIT = 0xFE
ORIGIN_PAGE = 0x51
FS_DATA_BASE = 0x05D000
FILE_OFFSET = 0x012345                  # REU $06F345: the file sits inside one bank


class TaskFile:
    """A built task file with overlays, and its ovmeta segment."""

    def __init__(self, root, name, out=None):
        self.out = os.path.join(root, "tasks-out")
        self.name = name
        self.data = open(os.path.join(self.out, out or name + ".bin"), "rb").read()
        f = self.data
        self.code = struct.unpack_from("<H", f, 5)[0]
        namelen = f[12]
        nfix = struct.unpack_from("<H", f, 13 + namelen)[0]
        self.fixups = [struct.unpack_from("<H", f, 256 + self.code + 2 * i)[0] for i in range(nfix)]
        self.dir = 256 + self.code + 2 * nfix + 2
        self.count = f[self.dir + 4]
        meta = open(os.path.join(self.out, "temp", name + ".ovmeta.base.bin"), "rb").read()
        (self.win_off, self.stamp_off, self.win_size, self.init, self.ensure, self.reset,
         self.res, self.depth, self.ok, self.delta) = struct.unpack("<10H", meta[:20])

    def overlay(self, k, data=None):
        f = data if data is not None else self.data
        body, length, table, nfix = struct.unpack_from("<4H", f, self.dir + 7 + 8 * k)
        fix = [struct.unpack_from("<H", f, table + 2 * i)[0] for i in range(nfix)]
        return body, length, fix

    def expected(self, k, delta):
        """overlay k as the window should hold it: base bytes, fixups moved by delta."""
        body, length, fix = self.overlay(k)
        data = bytearray(self.data[body:body + length])
        for o in fix:
            data[o] = (data[o] + delta) & 0xFF
        return bytes(data)


def screen(s):
    return bytes(ord(c) - 0x60 if "a" <= c <= "z" else ord(c) for c in s)


class Task:
    """A TaskFile's code at `page`, relocated as the loader does, with the file served
    from `image` (the built file by default) under the FS name `fs_name`."""

    def __init__(self, tf, page, fs_name, image=None, file_offset=FILE_OFFSET):
        self.tf = tf
        self.file_offset = file_offset
        self.mem = ObservableMemory()
        self.mpu = MPU(memory=self.mem)
        self.page = page
        self.image = bytearray(tf.data if image is None else image)
        self.name = screen(fs_name)
        self.base = page << 8
        delta = page - ORIGIN_PAGE
        code = bytearray(tf.data[256:256 + tf.code])
        for o in tf.fixups:
            code[o] = (code[o] + delta) & 0xFF
        for i, b in enumerate(code):
            self.mem[self.base + i] = b
        self.mem[TASK_HI + SLOT] = page
        for i, b in enumerate((FS_DATA_BASE & 0xFF, FS_DATA_BASE >> 8 & 0xFF, FS_DATA_BASE >> 16)):
            self.mem[REU_FS_DATA_BASE_VARS + i] = b
        self.mem.subscribe_to_write([0xDF01], self._reu_command)
        self.reads = 0
        self.stall = 0

    def a(self, off):
        return self.base + off

    def window(self, n):
        return bytes(self.mem[self.a(self.tf.win_off) + i] for i in range(n))

    def _reu_command(self, addr, value):
        """$DF01 written: an immediate REU -> C64 transfer from the task file."""
        if value & 0x80 and value & 3 == 1:
            m = self.mem
            c64 = m[0xDF02] | m[0xDF03] << 8
            reu = m[0xDF04] | m[0xDF05] << 8 | m[0xDF06] << 16
            n = (m[0xDF07] | m[0xDF08] << 8) or 0x10000
            assert m[0xDF0A] == 0, "the transfer must count both addresses up"
            start = FS_DATA_BASE + self.file_offset
            for i in range(n):
                pos = reu - start
                m[(c64 + i) & 0xFFFF] = self.image[pos] if 0 <= pos < len(self.image) else 0
                reu += 1
                if reu & 0x7FFFF == 0:              # out of bank 7, 15, ...: no carry
                    reu -= 0x80000
            self.reads += 1
            self.stall += n
        return None

    def _rts(self):
        mpu = self.mpu
        lo = self.mem[0x100 + ((mpu.sp + 1) & 0xFF)]
        hi = self.mem[0x100 + ((mpu.sp + 2) & 0xFF)]
        mpu.sp = (mpu.sp + 2) & 0xFF
        mpu.pc = ((hi << 8) | lo) + 1

    def _trap(self):
        mpu, mem = self.mpu, self.mem
        if mpu.pc == K_SYSCALL:
            assert mpu.a == 7, "only SYS_GETTID is expected"
            mpu.a = SLOT
        elif mpu.pc == K_REU_FIND_FILE:
            name_ptr = mem[KARG] | mem[KARG + 1] << 8
            name = bytes(mem[name_ptr + i] for i in range(16)).split(b"\0")[0]
            if name != self.name or not self.image:
                mpu.p |= 1
            else:
                fo = self.file_offset
                for i, b in enumerate((fo & 0xFF, fo >> 8 & 0xFF, fo >> 16)):
                    mem[REU_FS_PTR + i] = b
                mem[REU_FS_REMAIN], mem[REU_FS_REMAIN + 1] = len(self.image) & 0xFF, len(self.image) >> 8
                mpu.p &= ~1
        else:
            return False
        mpu.x, mpu.y = 0x99, 0x99                    # X, Y clobbered
        self._rts()
        return True

    def call(self, off, a=0):
        """Run the routine at code offset `off`; return (C, A). self.cycles is its CPU
        cycles, self.stall the bytes its transfers moved, self.reads their number."""
        mpu = self.mpu
        self.stall = 0
        self.reads = 0
        start = mpu.processorCycles
        ret = SENTINEL - 1
        self.mem[0x1FF], self.mem[0x1FE] = ret >> 8, ret & 0xFF
        mpu.sp = 0xFD
        mpu.pc, mpu.a, mpu.p = self.a(off), a, 0x24
        for _ in range(2000000):
            if mpu.pc == SENTINEL:
                self.cycles = mpu.processorCycles - start
                return mpu.p & 1, mpu.a
            if mpu.pc in (K_SYSCALL, K_REU_FIND_FILE):
                self._trap()
                continue
            mpu.step()
        raise SystemExit("py65overlay: $%04X did not return" % self.a(off))
