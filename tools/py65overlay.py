"""py65 harness for task overlays: a task's code placed and relocated at a pool page,
with kReuOpen, kReuReadAt and the syscall served from Python against the task file's
bytes, so src/tasks/overlay.inc's manager runs exactly as built. Used by
tests/py65/overlay_load.py and tools/measure-cycles.py (--only overlay).

The offsets of the manager's entry points and state come from the task's ovmeta segment
(tools/gen-task-asm.ps1 writes it): a macro call's labels are not in the symbol file.
A read costs one stall cycle per byte, as a real REU transfer does; fsread.lib's own
call overhead is not counted (the reads are served from Python).
"""
import os
import struct

from py65.devices.mpu6502 import MPU

K_REU_OPEN, K_REU_READ_AT, K_SYSCALL = 0xE0FC, 0xE0FF, 0xE090
TASK_HI = 0x1883
SLOT = 3
KARG, KPTR, SRCPTR = 0x4000, 0xF5, 0xF9
SENTINEL = 0x0300
OV_ERR_NOFILE, OV_ERR_BUSY, OV_ERR_RANGE, OV_ERR_READ = 1, 2, 3, 4
ORIGIN_PAGE = 0x51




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

    def __init__(self, tf, page, fs_name, image=None):
        self.tf = tf
        self.mpu = MPU()
        self.mem = self.mpu.memory
        self.page = page
        self.image = bytearray(tf.data if image is None else image)
        self.name = screen(fs_name)
        self.base = page << 8
        delta = page - ORIGIN_PAGE
        code = bytearray(tf.data[256:256 + tf.code])
        for o in tf.fixups:
            code[o] = (code[o] + delta) & 0xFF
        self.mem[self.base:self.base + tf.code] = code
        self.mem[TASK_HI + SLOT] = page
        self.reads = 0
        self.stall = 0

    def a(self, off):
        return self.base + off

    def window(self, n):
        return bytes(self.mem[self.a(self.tf.win_off):self.a(self.tf.win_off) + n])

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
        elif mpu.pc == K_REU_OPEN:
            name_ptr = mem[KARG] | mem[KARG + 1] << 8
            name = bytes(mem[name_ptr:name_ptr + 16]).split(b"\0")[0]
            if name != self.name or not self.image:
                mpu.p |= 1
            else:
                rec = mem[KPTR] | mem[KPTR + 1] << 8
                mem[rec:rec + 5] = [len(self.image) & 0xFF, len(self.image) >> 8, 0x5A, 0x5A, 0x5A]
                mpu.p &= ~1
        elif mpu.pc == K_REU_READ_AT:
            self.reads += 1
            pos = mem[KARG + 2] | mem[KARG + 3] << 8
            want = mem[KARG + 6] | mem[KARG + 7] << 8
            dest = mem[KPTR] | mem[KPTR + 1] << 8
            got = self.image[pos:pos + want] if pos < len(self.image) else b""
            mem[dest:dest + len(got)] = got
            self.stall += len(got)
            for i in range(6):                       # what kReuReadAt clobbers
                mem[KARG + i] = 0xAA
            mem[SRCPTR], mem[SRCPTR + 1] = 0xBB, 0xBB
            mem[KARG + 6], mem[KARG + 7] = len(got) & 0xFF, len(got) >> 8
            mpu.p &= ~1
        else:
            return False
        mpu.a, mpu.x, mpu.y = mpu.a, 0x99, 0x99      # X, Y clobbered
        self._rts()
        return True

    def call(self, off, a=0):
        """Run the routine at code offset `off`; return (C, A). self.cycles is its CPU
        cycles, self.stall the bytes its reads moved."""
        mpu = self.mpu
        self.stall = 0
        start = mpu.processorCycles
        mpu.sp = 0xFF
        ret = SENTINEL - 1
        self.mem[0x1FF], self.mem[0x1FE] = ret >> 8, ret & 0xFF
        mpu.sp = 0xFD
        mpu.pc, mpu.a, mpu.p = self.a(off), a, 0x24
        for _ in range(2000000):
            if mpu.pc == SENTINEL:
                self.cycles = mpu.processorCycles - start
                return mpu.p & 1, mpu.a
            if mpu.pc in (K_SYSCALL, K_REU_OPEN, K_REU_READ_AT):
                self._trap()
                continue
            mpu.step()
        raise SystemExit("py65overlay: $%04X did not return" % self.a(off))

