"""py65c.py -- a C task under py65: its code relocated at a pool page, the kernel
API served from Python.

A test drives a built C binary -- tasks-out/<name>.bin -- the way the loader does:

* the code body is placed at `page` (not its origin) and relocated with its own
  fixup table (one byte per fixup, the high-byte page delta), the instance buffer
  sits at dataPtr and the declared zero page window is zeroed;
* every jump table entry the C runtime calls is a Python trap: screen output and
  the cursor into a 40x25 screen, the string calls, kMalloc/kFree, the screen
  calls, the syscalls the task makes;
* a task declaring LIB_STDIO gets tasks-out/stdio.bin relocated into the top of
  the emulated pool and each kCrt* call row routed to its library entry table;
* a trap clobbers the registers the real routine is documented to clobber
  (docs/kernel.md), so a program that keeps a live value across a call that eats
  it fails here as it would on the machine. A jump table entry with no trap
  raises: the kernel image is not loaded, so it must never fall through to the
  zeroed bytes there.

Usage:
    from py65c import CTask
    t = CTask(ROOT, "hello", args="a b")
    text = t.run()
    print(text, t.min_sp, t.calls)
"""
import os
import re
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from py65prolog import Screen, from_screen, to_screen, wildcard_match  # noqa: E402
from py65prolog import jumptable  # noqa: E402
import gordon_facts as gf  # noqa: E402
from py65.devices.mpu6502 import MPU  # noqa: E402
from py65.memory import ObservableMemory  # noqa: E402

DATAPTR = 0xF1
KPTR, SRCPTR = 0xF5, 0xF9
KARG = 0x4000
TASKPARENT = 0x4119
CMD_ARGS = 0x4276
INSTANCE = 0x0A00
NAME_TMP = 0x0B00
MALLOC_BASE = 0xA000
MALLOC_PAGES = 64
SYS_EXIT, SYS_YIELD, SYS_GETTID = 0, 3, 7
SYS_KILL, SYS_THREADSPAWN = 2, 12
SYS_SEMWAIT, SYS_SEMSIGNAL = 10, 11
SEMCOUNT, SEMOWNER = 0xE120, 0xE124
KEY_RETURN = 0x81
STDIO_PAGE = 0xC0


def library_tables(root):
    """({LIB_*: id}, {LIB_*: [k call row names]}) from the kernel sources."""
    try:
        ids = gf.lib_ids(root=root)
        tables = gf.lib_tables(root=root)
    except gf.FactsError as exc:
        raise RuntimeError("py65c: %s" % exc)
    calls = {name: [] for name in sorted(ids, key=lambda k: ids[k])}
    for row in tables.call_rows:
        if row.library not in calls:
            raise RuntimeError("py65c: call row %s names unknown library %s"
                               % (row.entry, row.library))
        calls[row.library].append(row.entry)
    return ids, calls


class _ThreadCtx:
    """One C task slot/thread context in the py65c cooperative scheduler."""

    __slots__ = ("mpu", "slot", "stack", "zp_base", "zp_len", "zp",
                 "alive", "is_parent", "sem_retry")

    def __init__(self, mpu, slot, stack, zp_base, zp_len, zp, alive, is_parent):
        self.mpu = mpu
        self.slot = slot
        self.stack = stack
        self.zp_base = zp_base
        self.zp_len = zp_len
        self.zp = zp
        self.alive = alive
        self.is_parent = is_parent
        self.sem_retry = False


class CTask:
    """One run of a C task: `args` is the command line after the task's name."""

    def __init__(self, root, name, page=0x60, slot=1, args="", lines=(),
                 keys=(), is_com=False, frame_clock=False):
        self.root, self.name, self.slot, self.page = root, name, slot, page
        self.frame_clock = frame_clock
        self.rand_state = 0x42
        self.sprite_calls = []
        with open(os.path.join(root, "tasks-out", name + ".bin"), "rb") as fh:
            binary = fh.read()

        self.header = bytes(binary[:256])
        self.origin = struct.unpack_from("<H", binary, 3)[0]
        self.code_size = struct.unpack_from("<H", binary, 5)[0]
        self.data_size = binary[7]
        self.zp_base, self.zp_len = binary[8], binary[9]
        self.flags = binary[2]
        self.libmask = struct.unpack_from("<H", binary, 10)[0]
        name_len = binary[12]
        nfix = struct.unpack_from("<H", binary, 13 + name_len)[0]
        self.fixup_offset = struct.unpack_from("<H", binary, 15 + name_len)[0]
        fixups = [struct.unpack_from("<H", binary, 256 + self.code_size + 2 * i)[0]
                  for i in range(nfix)]
        self.fixups = fixups

        self.base = page << 8
        origin_page = (self.origin >> 8) + 1          # the body runs at origin + 256
        delta = page - origin_page
        code = bytearray(binary[256:256 + self.code_size])
        for off in fixups:
            if off >= len(code):
                raise RuntimeError("py65c: %s: fixup %d is past the body" % (name, off))
            code[off] = (code[off] + delta) & 0xFF

        self.mem = ObservableMemory()
        self.mpu = MPU(memory=self.mem)
        for i, b in enumerate(code):
            self.mem[self.base + i] = b
        self.mem[DATAPTR], self.mem[DATAPTR + 1] = INSTANCE & 0xFF, INSTANCE >> 8
        for a in range(self.zp_base, self.zp_base + self.zp_len):
            self.mem[a] = 0
        if self.base <= INSTANCE < self.base + self.code_size:
            raise RuntimeError("py65c: instance buffer under the code")
        if is_com:
            self._put_bytes(CMD_ARGS, to_screen(args) + b"\0")
        else:
            self._put_bytes(INSTANCE, to_screen(args) + b"\0")
        for i in range(slot + 1):
            self.mem[TASKPARENT + i] = 0              # parent is the shell

        self.screen = Screen()
        self.lines = list(lines)
        self.keys = list(keys)
        # The C waitkey helper (more/manual) reads the keyboard ring directly,
        # as dir does on the machine; mirror the scripted keys there.
        if self.keys:
            for _i, _k in enumerate(self.keys[:16]):
                self.mem[0xE219 + _i] = _k
            self.mem[0xE218] = 0
            self.mem[0xE216] = len(self.keys[:16])
        else:
            self.mem[0xE216] = 0
        self.out = []                  # every character printed, as text
        self.calls = []
        self.mallocs = []              # the page count of every kMalloc that succeeded
        self.frees = []                # the pointer of every kFree
        self.surface = False
        self.viewed = None
        self.text_color = 0x0F
        self.cell_glyphs = [[None] * 40 for _ in range(25)]
        self.cell_chars = [[None] * 40 for _ in range(25)]
        self.cell_colors = [[0] * 40 for _ in range(25)]
        self.exited = False
        self.min_sp = 0xFF             # the deepest the task's hardware stack has been
        self.malloc_next = MALLOC_BASE
        self.malloc_pages_left = MALLOC_PAGES
        self.ctxs = []
        self.ctx = None
        self.thread_slot_next = 2 if slot != 2 else 3

        jt = jumptable(root)
        self.jt = jt
        self.names = {a: n for n, a in jt.items()}
        self.traps = {
            jt["kPrintChar"]: self.kPrintChar,
            jt["kPrintString"]: self.kPrintString,
            jt["kByteToDec"]: self.kByteToDec,
            jt["kNewline"]: self.kNewline,
            jt["kSyscall"]: self.kSyscall,
            jt["kGetTaskName"]: self.kGetTaskName,
            jt["kShareScreen"]: self.kShareScreen,
            jt["kLockScreen"]: self.kLockScreen,
            jt["kUnlockScreen"]: self.kUnlockScreen,
            jt["kAllocScreen"]: self.kAllocScreen,
            jt["kSwitchView"]: self.kSwitchView,
            jt["kMalloc"]: self.kMalloc,
            jt["kFree"]: self.kFree,
            jt["kStrlen"]: self.kStrlen,
            jt["kStrcpy"]: self.kStrcpy,
            jt["kStrcmp"]: self.kStrcmp,
            jt["kSkipSpaces"]: self.kSkipSpaces,
            jt["kByteToHex"]: self.kByteToHex,
            jt["kHexDigit"]: self.kHexDigit,
            jt["kNibbleToHex"]: self.kNibbleToHex,
            jt["kReadString"]: self.kReadString,
            jt["kReadKey"]: self.kReadKey,
            jt["kScanKeyboard"]: self.kScanKeyboard,
            jt["kWaitKey"]: self.kReadKey,
            jt["kEnableCursor"]: self.kEnableCursor,
            jt["kGetCursor"]: self.kGetCursor,
            jt["kSetCursor"]: self.kSetCursor,
            jt["kDisableCursor"]: self.kDisableCursor,
            jt["kBlinkReset"]: self.kBlinkReset,
            jt["kRandom"]: self.kRandom,
            jt["kClearScreen"]: self.kClearScreen,
            jt["kSetTextColor"]: self.kSetTextColor,
            jt["kPrintCharAt"]: self.kPrintCharAt,
            jt["kPrintGlyphAt"]: self.kPrintGlyphAt,
            jt["kSpriteSheet"]: self.kSpriteSheet,
            jt["kSpriteFrame"]: self.kSpriteFrame,
            jt["kSpritePos"]: self.kSpritePos,
            jt["kSpriteReg"]: self.kSpriteReg,
        }
        self.lib_ids, self.lib_calls = library_tables(root)
        stdio_id = self.lib_ids.get("LIB_STDIO")
        if stdio_id is not None and self.libmask & (1 << stdio_id):
            self.load_library("stdio.bin", "LIB_STDIO", STDIO_PAGE)

    # --- libraries ------------------------------------------------------------
    def load_library(self, filename, lib_name, page):
        """Place a built .lib at `page`, apply its fixups, and route its call rows."""
        path = os.path.join(self.root, "tasks-out", filename)
        blob = open(path, "rb").read()
        origin = struct.unpack_from("<H", blob, 3)[0]
        code_size = struct.unpack_from("<H", blob, 5)[0]
        nlen = blob[12]
        nfix = struct.unpack_from("<H", blob, 13 + nlen)[0]
        fixoff = struct.unpack_from("<H", blob, 15 + nlen)[0]
        base = page << 8
        if base + code_size > 0xC600:
            raise RuntimeError("py65c: %s does not fit the pool from page $%02X"
                               % (filename, page))
        if base < self.base + self.code_size:
            raise RuntimeError("py65c: %s at page $%02X overlaps the task code"
                               % (filename, page))
        delta = (page - ((origin >> 8) + 1)) & 0xFF
        body = bytearray(blob[256:256 + code_size])
        for i in range(nfix):
            off = struct.unpack_from("<H", blob, fixoff + 2 * i)[0]
            if off >= len(body):
                raise RuntimeError("py65c: %s: fixup %d is past the body"
                                   % (filename, off))
            body[off] = (body[off] + delta) & 0xFF
        for i, b in enumerate(body):
            self.mem[base + i] = b
        rows = self.lib_calls.get(lib_name, [])
        if len(body) < 2 * len(rows):
            raise RuntimeError("py65c: %s: body has no entry table" % filename)
        for i, name in enumerate(rows):
            entry = struct.unpack_from("<H", body, 2 * i)[0]
            trap = self.jt[name]
            self.traps[trap] = lambda pc=entry: setattr(self.mpu, "pc", pc)

    # --- overlays -------------------------------------------------------------
    def enable_overlays(self, stem):
        """Load overlay.lib and the task's overlay files for kOvInit/kOvChange."""
        import py65overlay as po

        first = open(os.path.join(self.root, "tasks-out", self.name + ".ovl"), "rb").read()
        nfiles = first[7]
        self.ov_files = [first] + [
            open(os.path.join(self.root, "tasks-out", "%s.ov%d" % (self.name, i)), "rb").read()
            for i in range(1, nfiles)]
        self.ov_names = [po.screen(n) for n in
                         (["%s.ovl" % stem] + ["%s.ov%d" % (stem, i) for i in range(1, nfiles)])]
        self.ov_offsets = [po.FILE_OFFSET + 0x10000 * i for i in range(nfiles)]
        self.ov_reads = 0
        for i, b in enumerate((po.FS_DATA_BASE & 0xFF, (po.FS_DATA_BASE >> 8) & 0xFF,
                               (po.FS_DATA_BASE >> 16) & 0xFF)):
            self.mem[po.REU_FS_DATA_BASE_VARS + i] = b
        self.mem[po.TASK_HI + self.slot] = self.page
        lib = open(os.path.join(self.root, "tasks-out", "overlaylib.bin"), "rb").read()
        lcode = struct.unpack_from("<H", lib, 5)[0]
        lnfix = struct.unpack_from("<H", lib, 13 + lib[12])[0]
        lo, hi = self.base, self.base + self.code_size
        trap_addrs = set(self.traps) | set(self.names)
        def free_page(page):
            start = page << 8
            end = start + lcode
            if page < 0x0C or end > 0xE000:
                return False
            if not (end <= lo or start >= hi):
                return False
            return not any(start <= a < end for a in trap_addrs)
        # prefer the gap just below the task image, then scan upward
        first = max(0x0C, (self.base >> 8) - ((lcode + 255) >> 8))
        lib_page = None
        for cand in [first] + list(range(0x0C, 0xE0)):
            if free_page(cand):
                lib_page = cand
                break
        if lib_page is None:
            raise RuntimeError("py65c: no room for overlay.lib")
        body = bytearray(lib[256:256 + lcode])
        for i in range(lnfix):
            o = struct.unpack_from("<H", lib, 256 + lcode + 2 * i)[0]
            body[o] = (body[o] + lib_page - po.ORIGIN_PAGE) & 0xFF
        for i, b in enumerate(body):
            self.mem[(lib_page << 8) + i] = b
        self.lib_init = body[0] | body[1] << 8
        self.lib_change = body[2] | body[3] << 8
        self.traps[self.jt["kOvInit"]] = lambda: setattr(self.mpu, "pc", self.lib_init)
        self.traps[self.jt["kOvChange"]] = lambda: setattr(self.mpu, "pc", self.lib_change)
        self.traps[self.jt["kReuFindFile"]] = self.kReuFindFile
        self.mem.subscribe_to_write([0xDF01], self._reu_command)

    def _reu_command(self, addr, value):
        """$DF01 written: an immediate REU -> C64 transfer from an overlay file."""
        import py65overlay as po
        if value & 0x80 and value & 3 == 1:
            m = self.mem
            c64 = m[0xDF02] | m[0xDF03] << 8
            reu = m[0xDF04] | m[0xDF05] << 8 | m[0xDF06] << 16
            n = (m[0xDF07] | m[0xDF08] << 8) or 0x10000
            assert m[0xDF0A] == 0, "the transfer must count both addresses up"
            for i in range(n):
                b = 0
                for f, off in zip(self.ov_files, self.ov_offsets):
                    pos = reu - po.FS_DATA_BASE - off
                    if 0 <= pos < len(f):
                        b = f[pos]
                        break
                m[(c64 + i) & 0xFFFF] = b
                reu += 1
                if reu & 0x7FFFF == 0:
                    reu -= 0x80000
            self.ov_reads += 1
        return None

    def kReuFindFile(self):
        """The kReuFindFile jump-table entry, against the task's overlay files."""
        import py65overlay as po
        name_ptr = self.mem[KARG] | self.mem[KARG + 1] << 8
        name = self._cstr(name_ptr)
        if name not in self.ov_names or self.ov_names.index(name) >= len(self.ov_files):
            self._cflag(1)
        else:
            i = self.ov_names.index(name)
            fo, size = self.ov_offsets[i], len(self.ov_files[i])
            for j, b in enumerate((fo & 0xFF, (fo >> 8) & 0xFF, (fo >> 16) & 0xFF)):
                self.mem[po.REU_FS_PTR + j] = b
            self.mem[po.REU_FS_REMAIN], self.mem[po.REU_FS_REMAIN + 1] = size & 0xFF, size >> 8
            self._cflag(0)
        self._clobber(kptr=True, srcptr=True)
        self._rts()

    # --- running --------------------------------------------------------------
    def run(self, limit=4000000):
        """Run the task from its entry until its syscall exit; return the screen text."""
        mpu = self.mpu
        mpu.pc, mpu.sp, mpu.p = self.base, 0xF7, 0x24
        zb, zl = self.zp_base, self.zp_len
        self.ctx = _ThreadCtx(mpu, self.slot, bytes(self.mem[0x100:0x200]),
                              zb, zl, bytes(self.mem[zb:zb + zl]), True, True)
        self.ctxs = [self.ctx]
        self.thread_slot_next = 2 if self.slot != 2 else 3
        steps = 0
        while not self.exited:
            steps += 1
            if steps > limit:
                raise RuntimeError("py65c: %s still running after %d instructions at $%04X"
                                   % (self.name, limit, self.mpu.pc))
            self._step()
        return self.screen.text()

    def _ctx_save(self):
        c = self.ctx
        c.stack = bytes(self.mem[0x100:0x200])
        if c.zp_len:
            c.zp = bytes(self.mem[c.zp_base:c.zp_base + c.zp_len])

    def _ctx_load(self, c):
        for i, b in enumerate(c.stack):
            self.mem[0x100 + i] = b
        if c.zp_len:
            for i, b in enumerate(c.zp):
                self.mem[c.zp_base + i] = b
        self.ctx = c
        self.mpu = c.mpu
        self.slot = c.slot

    def _next_alive(self):
        i = self.ctxs.index(self.ctx)
        for step in range(1, len(self.ctxs)):
            c = self.ctxs[(i + step) % len(self.ctxs)]
            if c.alive:
                return c
        return None

    def _step(self):
        mpu = self.mpu
        self.min_sp = min(self.min_sp, mpu.sp)
        trap = self.traps.get(mpu.pc)
        if trap is not None:
            trap()
        elif mpu.pc in self.names:
            raise RuntimeError("py65c: the kernel call %s ($%04X) is not served here"
                               % (self.names[mpu.pc], mpu.pc))
        else:
            mpu.step()

    def text(self):
        return self.screen.text()

    # --- machine helpers ------------------------------------------------------
    def _rts(self):
        mpu, mem = self.mpu, self.mem
        lo = mem[0x100 + ((mpu.sp + 1) & 0xFF)]
        hi = mem[0x100 + ((mpu.sp + 2) & 0xFF)]
        mpu.sp = (mpu.sp + 2) & 0xFF
        mpu.pc = ((hi << 8) | lo) + 1

    def _clobber(self, a=True, x=True, y=True, kptr=False, srcptr=False):
        if a:
            self.mpu.a = 0x99
        if x:
            self.mpu.x = 0x99
        if y:
            self.mpu.y = 0x99
        if kptr:
            self.mem[KPTR], self.mem[KPTR + 1] = 0x99, 0x99
        if srcptr:
            self.mem[SRCPTR], self.mem[SRCPTR + 1] = 0x99, 0x99

    def _cflag(self, v):
        self.mpu.p = (self.mpu.p | 1) if v else (self.mpu.p & ~1)

    def _zflag(self, v):
        self.mpu.p = (self.mpu.p | 2) if v else (self.mpu.p & ~2)

    def _rd(self, addr):
        return self.mem[addr] | self.mem[addr + 1] << 8

    def _wr(self, addr, val):
        self.mem[addr], self.mem[addr + 1] = val & 0xFF, (val >> 8) & 0xFF

    def _cstr(self, addr, limit=256):
        out = bytearray()
        while self.mem[addr] and len(out) < limit:
            out.append(self.mem[addr])
            addr += 1
        return bytes(out)

    def _put_bytes(self, addr, data):
        for i, b in enumerate(data):
            self.mem[addr + i] = b

    # --- the screen -----------------------------------------------------------
    def kPrintChar(self):
        code = self.mpu.a
        ch = from_screen(code)
        self.screen.put(ch)
        self.out.append(ch)
        self.mem[KARG] = code
        self._clobber(kptr=True, srcptr=True)
        self._rts()

    def kPrintString(self):
        ptr = self._rd(KPTR)
        while self.mem[ptr]:
            ch = from_screen(self.mem[ptr])
            self.screen.put(ch)
            self.out.append(ch)
            ptr += 1
        self._wr(KPTR, ptr + 1)
        self._clobber(a=True, x=True, y=True)
        self._rts()

    def kByteToDec(self):
        digits = str(self.mpu.a & 0xFF).encode("ascii")
        dest = self._rd(KPTR)
        for i, b in enumerate(digits):
            self.mem[dest + i] = b
        self.mpu.y = len(digits)
        self._clobber(a=True, x=True, y=False)
        self._rts()

    def kNewline(self):
        self.screen.newline()
        self.out.append("\n")
        self._clobber(kptr=True, srcptr=True)
        self.mem[KARG] = 0x99
        self._rts()

    def kAllocScreen(self):
        self.calls.append(("kAllocScreen", self.mpu.a,
                           [self.mem[KARG + i] for i in range(4)]))
        self.surface = True
        self._cflag(0)
        self._clobber(kptr=True)
        self._rts()

    def kSwitchView(self):
        self.viewed = self.mpu.x
        self.calls.append(("kSwitchView", self.mpu.x))
        self._cflag(0)
        self._clobber(a=True, x=False, y=True, kptr=True)
        self._rts()

    def kShareScreen(self):
        self.calls.append(("kShareScreen", self.mpu.x))
        self._cflag(0)
        self._clobber(a=True, x=False, y=True)
        self._rts()

    def kLockScreen(self):
        self.calls.append(("kLockScreen",))
        self._clobber(a=True, x=True, y=False)
        self._rts()

    def kUnlockScreen(self):
        self.calls.append(("kUnlockScreen",))
        self._clobber(a=True, x=True, y=False, kptr=True)
        self._rts()

    def kGetTaskName(self):
        slot = self.mpu.x
        self.calls.append(("kGetTaskName", slot))
        self._put_bytes(NAME_TMP, to_screen(self.name) + b"\0")
        self._wr(KPTR, NAME_TMP)
        self.mpu.a = 0x99
        self._rts()

    # --- text layer / custom glyph cells --------------------------------------
    def kClearScreen(self):
        self.calls.append(("kClearScreen",))
        for r in range(25):
            self.cell_glyphs[r] = [None] * 40
            self.cell_chars[r] = [None] * 40
            self.cell_colors[r] = [0] * 40
        self._clobber(kptr=True, srcptr=True)
        self._rts()

    def kSetTextColor(self):
        self.calls.append(("kSetTextColor", self.mpu.a))
        self.text_color = self.mpu.a & 0x0F
        self._clobber()
        self._rts()

    def kPrintCharAt(self):
        col, row, code = self.mpu.x, self.mpu.y, self.mpu.a
        if col < 40 and row < 25:
            self.cell_chars[row][col] = code
            self.cell_glyphs[row][col] = None
            self.cell_colors[row][col] = self.text_color
        self.calls.append(("kPrintCharAt", col, row, code))
        self._clobber(kptr=True, srcptr=True)
        self._rts()

    def kPrintGlyphAt(self):
        col, row = self.mpu.x, self.mpu.y
        src = self._rd(SRCPTR)
        glyph = bytes(self.mem[src:src + 8])
        if col < 40 and row < 25:
            self.cell_glyphs[row][col] = glyph
            self.cell_chars[row][col] = None
            self.cell_colors[row][col] = self.text_color
        self.calls.append(("kPrintGlyphAt", col, row, self.text_color))
        self._clobber(kptr=True)
        self._rts()

    # --- sprites and cursor ---------------------------------------------------
    def kDisableCursor(self):
        self.calls.append(("kDisableCursor",))
        self._clobber(kptr=True)
        self.mem[KARG + 6] = 0x99
        self._rts()

    def kBlinkReset(self):
        self.calls.append(("kBlinkReset",))
        self._clobber(kptr=True)
        self.mem[KARG + 7] = 0x99
        self._rts()

    def kRandom(self):
        v = self.rand_state
        carry = v & 0x80
        v = (v << 1) & 0xFF
        if carry:
            v ^= 0x1D
        self.rand_state = v
        self.mpu.a = v
        self.mpu.y = 0x99
        self._rts()

    def kSpriteSheet(self):
        slot = self.mpu.a
        name = self._cstr(self._rd(KPTR))
        self.sprite_calls.append(("kSpriteSheet", slot, name))
        self._cflag(0)
        self._clobber(srcptr=True)
        self.mpu.y = 0x99
        self._rts()

    def kSpriteFrame(self):
        slot, frame = self.mpu.a, self.mpu.x
        self.sprite_calls.append(("kSpriteFrame", slot, frame))
        self._cflag(0)
        self._clobber(kptr=True, srcptr=True)
        self._rts()

    def kSpritePos(self):
        slot = self.mpu.x
        x = self.mpu.a | ((self.mpu.p & 1) << 8)
        y = self.mpu.y
        self.sprite_calls.append(("kSpritePos", slot, x, y))
        self._cflag(0)
        self._clobber(kptr=True)
        self._rts()

    def kSpriteReg(self):
        offset, value = self.mpu.x, self.mpu.a
        self.sprite_calls.append(("kSpriteReg", offset, value))
        self._cflag(0)
        self._clobber(a=False, x=False, y=True)
        self._rts()

    # --- input ----------------------------------------------------------------
    def kReadString(self):
        buf = self._rd(KPTR)
        maxlen = self.mpu.x & 0x7F
        if not self.lines:
            raise RuntimeError("py65c: the session ran out of scripted input")
        line = self.lines.pop(0)
        data = to_screen(line)[:maxlen]
        for b in data:
            self.screen.put(from_screen(b))            # the editor echoes as it goes
        self._put_bytes(buf, data)
        self.mem[buf + len(data)] = 0
        self._wr(KPTR, buf + len(data) + 1)
        self.mpu.y = len(data)
        self._cflag(0)
        self._zflag(len(data) == 0)
        self.mpu.a = 0x99
        self.mpu.x = 0x99
        self._rts()

    def kReadKey(self):
        self.mpu.a = self.keys.pop(0) if self.keys else KEY_RETURN
        self._clobber(x=True, y=True, a=False)
        self._rts()

    def kScanKeyboard(self):
        self.mpu.a = self.keys.pop(0) if self.keys else 0xFF
        self._clobber(x=True, y=True, a=False)
        self._rts()

    def kEnableCursor(self):
        self.calls.append(("kEnableCursor",))
        self._clobber(kptr=True)
        self.mem[KARG] = 0x99
        self._rts()

    def kGetCursor(self):
        self.calls.append(("kGetCursor",))
        self.mpu.x, self.mpu.y = self.screen.col, self.screen.row
        self._rts()

    def kSetCursor(self):
        col, row = self.mpu.x, self.mpu.y
        self.calls.append(("kSetCursor", col, row))
        self.screen.col, self.screen.row = col, row
        self._rts()

    # --- strings --------------------------------------------------------------
    def kStrlen(self):
        self.mpu.a = len(self._cstr(self._rd(KPTR)))
        self.mpu.y = 0x99                              # X is preserved
        self._rts()

    def kStrcpy(self):
        data = self._cstr(self._rd(KPTR))
        self._put_bytes(self._rd(SRCPTR), data + b"\0")
        self.mpu.a, self.mpu.y = 0x99, 0x99            # X is preserved
        self._rts()

    def kStrcmp(self):
        mode = self.mem[KARG]
        a, b = self._cstr(self._rd(KPTR)), self._cstr(self._rd(SRCPTR))
        match = (a == b) if mode == 0 else wildcard_match(a, b)
        self._zflag(match)
        self.mpu.a, self.mpu.y = 0x99, 0x99            # X is preserved
        self._rts()

    def kSkipSpaces(self):
        p = self._rd(KPTR)
        while self.mem[p] == 0x20:
            p += 1
        self._wr(KPTR, p)
        self.mpu.a = self.mem[p]
        self.mpu.y = 0x99                              # X is preserved
        self._cflag(self.mem[p] == 0)
        self._rts()

    def kByteToHex(self):
        v = self.mpu.a
        dest = self._rd(KPTR)
        for i, nib in enumerate((v >> 4, v & 0x0F)):
            self.mem[dest + i] = (0x30 + nib) if nib < 10 else (1 + nib - 10)
        self._clobber(x=True, y=True, a=True)
        self._rts()

    def kHexDigit(self):
        c = self.mpu.a
        if 0x30 <= c <= 0x39:
            self.mpu.a = c - 0x30
            self._cflag(0)
        elif 0x01 <= c <= 0x06:
            self.mpu.a = c + 9
            self._cflag(0)
        else:
            self.mpu.a = 0
            self._cflag(1)
        self.mpu.y = 0x99                              # X and Y preserved
        self._rts()

    def kNibbleToHex(self):
        nib = self.mpu.a & 0x0F
        self.mpu.a = (0x30 + nib) if nib < 10 else (1 + nib - 10)
        self._rts()

    # --- memory and the syscalls ----------------------------------------------
    def kMalloc(self):
        pages = self.mpu.a
        if pages == 0 or pages > self.malloc_pages_left:
            self._cflag(1)
            self._clobber(y=True)
            self.mem[KARG] = 0x99
            self._rts()
            return
        block = self.malloc_next
        self.malloc_next += pages << 8
        self.malloc_pages_left -= pages
        self.mallocs.append(pages)
        self._wr(KPTR, block)
        self._cflag(0)
        self._clobber(y=False, kptr=False)             # kPtr is the output
        self._rts()

    def kFree(self):
        self.frees.append(self._rd(KPTR))
        self._cflag(0)
        self._clobber(y=False, kptr=False)
        self._rts()

    def kSyscall(self):
        n = self.mpu.a
        if n == SYS_SEMWAIT and self.ctx is not None and self.ctx.sem_retry:
            self.ctx.sem_retry = False       # the kernel's internal yield/retry path
        else:
            self.calls.append(("syscall", n))
        if n == SYS_EXIT:
            if self.ctx is not None and not self.ctx.is_parent:
                self.ctx.alive = False
                nxt = self._next_alive()
                if nxt is None:
                    self.exited = True
                else:
                    self._ctx_load(nxt)
                return
            if self.ctx is not None:
                self.ctx.alive = False
            self.exited = True                         # never returns
            return
        if n == SYS_GETTID:
            self.mpu.a, self.mpu.y = self.slot, 0x99   # X is preserved
        elif n == SYS_YIELD:
            self.mpu.a, self.mpu.y = 0, 6              # Y = syscall# * 2
            if self.frame_clock:
                self.mem[0xCFFF] = (self.mem[0xCFFF] + 1) & 0xFF
            nxt = self._next_alive() if self.ctx is not None else None
            self._rts()
            if nxt is not None:
                self._ctx_save()
                self._ctx_load(nxt)
            return
        elif n == SYS_THREADSPAWN:
            self._sys_threadspawn()
            return
        elif n == SYS_KILL:
            self._sys_kill()
            return
        elif n == SYS_SEMWAIT:
            self._sys_semwait()
            return
        elif n == SYS_SEMSIGNAL:
            self._sys_semsignal()
            return
        else:
            raise RuntimeError("py65c: syscall %d is not served here" % n)
        self._rts()

    def _sys_threadspawn(self):
        m = self.mem
        entry = m[0xF7] | (m[0xF8] << 8)
        zb, zl = m[0x4006], m[0x4007]
        slot = self.thread_slot_next
        self.thread_slot_next += 1
        if slot >= 20:
            self._cflag(1)
            self.mpu.x = 0
            self._rts()
            return
        child_mpu = MPU(memory=m)
        child_mpu.pc, child_mpu.sp, child_mpu.p = entry, 0xF7, 0x24
        child = _ThreadCtx(child_mpu, slot, bytearray(256), zb, zl,
                           bytearray(zl), True, False)
        self.ctxs.append(child)
        self.mpu.x, self.mpu.a = slot, 0
        self._cflag(0)
        self._rts()

    def _sys_semwait(self):
        x = self.mpu.x
        count = self.mem[SEMCOUNT + x]
        if count:
            if count == 1:
                self.mem[SEMOWNER + x] = self.slot
            self.mem[SEMCOUNT + x] = count - 1
            self.mpu.y = 0x99                    # X is preserved; Y is not the ABI
            self._rts()
            return
        # count == 0: semWait yields inside the kernel and retries the same
        # syscall on a later slice, without returning to its C caller.
        if self.ctx is not None:
            self.ctx.sem_retry = True
            nxt = self._next_alive()
            if nxt is not None and nxt is not self.ctx:
                self._ctx_save()
                self._ctx_load(nxt)
        return

    def _sys_semsignal(self):
        x = self.mpu.x
        count = self.mem[SEMCOUNT + x]
        if count == 0:
            self.mem[SEMCOUNT + x] = 1
            self.mem[SEMOWNER + x] = 0xFF
        elif count < 255:
            self.mem[SEMCOUNT + x] = count + 1
        self.mpu.a = 0x99                        # X is preserved
        self.mpu.y = 0x99
        self._rts()

    def _sys_kill(self):
        target = self.mpu.x
        for c in self.ctxs:
            if c.slot == target and c.alive:
                if c is self.ctx:
                    c.alive = False
                    nxt = self._next_alive()
                    if nxt is None:
                        self.exited = True
                    else:
                        self._ctx_load(nxt)
                    return
                c.alive = False
                break
        self._rts()
