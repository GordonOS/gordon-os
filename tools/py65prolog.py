"""py65prolog.py -- the prolog task under py65: its code relocated at a pool page, the
kernel API served from Python, and a scripted console session.

A test drives the built binary -- tasks-out/prolog.bin -- as the machine runs it:

* the code is placed at `page` and relocated with its own fixup table (the loader's
  one-byte-per-fixup page delta), the instance buffer sits at dataPtr, and the declared
  zero page window is ordinary memory;
* every jump table entry the task calls is a Python trap: the screen output routines
  and the cursor into a 40x25 character screen, kReadString and kReadKey from a
  scripted input, kStrcmp / kStrlen / kStrcpy / kSkipSpaces / kByteToHex / kByteToDec,
  the screen calls (kAllocScreen and kSwitchView are no-ops that record the call),
  kMalloc, the syscalls the task makes, and the REU filesystem on an in-memory
  name -> bytes store;
* a trap clobbers the registers the real routine is documented to clobber
  (docs/kernel.md), so a task that keeps a live value in X across a call that eats it
  fails here as it would on the machine. A jump table entry with no trap raises: the
  kernel image is not loaded, so it must never fall through to the zeroed bytes there.

Screen codes decode to text the way tools/vice-drive.py decodes them, plus the two
glyphs prolog.fnt adds: $60 is '_' and $A0 is '\\'.

Usage:
    from py65prolog import Session
    s = Session(["halt."])           # the lines typed at the prompt
    print(s.run())                   # the screen as text; s.exited is True
"""
import os
import re
import struct
import sys

try:
    from py65.devices.mpu6502 import MPU
    from py65.memory import ObservableMemory
except ImportError:
    sys.exit("py65prolog: py65 is not installed -- run it with the repo's .venv "
             "python, or `pip install py65`")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

KARG, KRESULT = 0x4000, 0x4004
DATAPTR, TASKNAMEPTR, KPTR, SPAWNPTR, SRCPTR = 0xF1, 0xF3, 0xF5, 0xF7, 0xF9
KEY_RETURN = 0x81               # what kReadKey gives once the scripted keys run out
OVB_RES, OVB_DEPTH, OVB_OK, OVB_DELTA, OVB_WIN, OVB_HEAD = 0, 1, 2, 3, 5, 9   # overlay.inc's
INSTANCE = 0x0A00               # the instance buffer: dataPtr, the line buffer at +0
MALLOC_BASE = 0xA000            # the pool block kMalloc hands out (above the task image)
MALLOC_PAGES = 64
SENTINEL = 0x0300               # the return address a call started from the harness uses
SCRATCH_TEXT = 0x0B00           # a name or text a Machine call hands the task
SCREEN_W, SCREEN_H = 40, 25
SYS_EXIT, SYS_YIELD, SYS_GETTID, SYS_SLEEP = 0, 3, 7, 13
#  The two fonts a session sees by default: the OS font the record starts on, and the
#  one the interpreter installs. Only their FS offsets and sizes matter to the task.
RUN_STOP = "\x03"               # a scripted line that is RUN/STOP pressed at the prompt
DEFAULT_FONTS = {"gordon.fnt": bytes(2048), "prolog.fnt": bytes(2048)}


# --- screen codes and text -----------------------------------------------------
#  the screen codes that differ from ASCII: the two glyphs prolog.fnt adds ($60 and
#  $A0), the bar the kernel's SHIFT+'+' key gives ($5D), the two brackets, and the
#  up-arrow key's $1E, which the reader takes as '^'.
SCR_EXTRA = {"_": 0x60, "\\": 0xA0, "|": 0x5D, "[": 0x1B, "]": 0x1D, "^": 0x1E, "{": 0x74, "}": 0x6A, "@": 0xDE}
SCR_BACK = {v: k for k, v in SCR_EXTRA.items()}


def to_screen(text):
    """Text -> the screen codes the interpreter sees: lowercase is $01-$1A, uppercase
    and the punctuation below $40 are their ASCII codes, and the rest is SCR_EXTRA."""
    out = bytearray()
    for ch in text:
        if "a" <= ch <= "z":
            out.append(ord(ch) - 0x60)
        elif ch in SCR_EXTRA:
            out.append(SCR_EXTRA[ch])
        elif 0x20 <= ord(ch) <= 0x5F:
            out.append(ord(ch))
        else:
            raise ValueError("to_screen: no screen code for %r" % ch)
    return bytes(out)


def prolog_file(text):
    """A program's text as the image holds it (tools/build-reu.ps1 seeds src/prolog/):
    screen codes, each line ended by CR NUL."""
    return b"".join(to_screen(line.rstrip()) + b"\r\0" for line in text.splitlines())


def sample_files(root):
    """The sample programs of src/prolog/, by file name, as the image holds them."""
    folder = os.path.join(root, "src", "prolog")
    return {name: prolog_file(open(os.path.join(folder, name), encoding="utf-8").read())
            for name in sorted(os.listdir(folder)) if name.endswith(".pl")}


def from_screen(code):
    if code == 0:
        return "@"
    if 1 <= code <= 26:
        return chr(ord("a") + code - 1)
    if code in SCR_BACK:
        return SCR_BACK[code]
    if 0x20 <= code <= 0x3F or 0x41 <= code <= 0x5A:
        return chr(code)
    return "?"


class Screen:
    """The task's surface as the console sees it: 40x25 cells, a cursor, wrap at column
    39 and a scroll of the whole screen at the bottom row (the kernel's own defaults)."""

    def __init__(self):
        self.cells = [[" "] * SCREEN_W for _ in range(SCREEN_H)]
        self.row = self.col = 0

    def clear(self):
        self.cells = [[" "] * SCREEN_W for _ in range(SCREEN_H)]
        self.row = self.col = 0

    def _scroll(self):
        self.cells.pop(0)
        self.cells.append([" "] * SCREEN_W)

    def put(self, ch):
        self.cells[self.row][self.col] = ch
        self.col += 1
        if self.col == SCREEN_W:
            self.col = 0
            if self.row == SCREEN_H - 1:
                self._scroll()
            else:
                self.row += 1

    def newline(self):
        self.col = 0
        if self.row == SCREEN_H - 1:
            self._scroll()
        else:
            self.row += 1

    def text(self):
        rows = ["".join(r).rstrip() for r in self.cells]
        while rows and not rows[-1]:
            rows.pop()
        return "\n".join(rows)


# --- the two sources of kernel addresses ---------------------------------------
def jumptable(root):
    """name -> address, from the one authority for the jump table (jumptable.inc)."""
    names = {}
    with open(os.path.join(root, "src", "kernel", "jumptable.inc"), encoding="utf-8") as fh:
        for line in fh:
            m = re.match(r"\.const\s+(\w+)\s*=\s*\$([0-9A-Fa-f]+)", line.strip())
            if m:
                names[m.group(1)] = int(m.group(2), 16)
    return names


def kernel_vars(root, *wanted):
    """The addresses of named kernel variables, read off src/tasks/kernel-data.inc."""
    found = {}
    with open(os.path.join(root, "src", "tasks", "kernel-data.inc"), encoding="utf-8") as fh:
        for line in fh:
            m = re.match(r"\.const\s+(\w+)\s*=\s*\$([0-9A-Fa-f]+)", line.strip())
            if m and m.group(1) in wanted:
                found[m.group(1)] = int(m.group(2), 16)
    missing = [w for w in wanted if w not in found]
    if missing:
        sys.exit("py65prolog: kernel-data.inc has no %s" % ", ".join(missing))
    return found


# --- the REU filesystem --------------------------------------------------------
class Files:
    """The harness's REU filesystem: name -> bytes, with an FS offset handed out when a
    file is created. Names are screen codes; a caller may give plain text."""

    def __init__(self, files=None):
        self.by_name = {}
        self.by_offset = {}
        self.readonly = set()           # names kReuDelete and kReuRename refuse (code 8)
        self.slot = {}                  # name -> its directory entry (page = slot >> 3)
        self.flags = {}                 # name -> its entry's flags byte (kReuDirPageDma's view)
        self.next = 0x1000
        for name, data in (files or {}).items():
            self.add(name, data)

    def add(self, name, data):
        key = to_screen(name) if isinstance(name, str) else bytes(name)
        entry = [self.next, bytearray(data)]
        self.next += (len(data) + 0xFF) & ~0xFF        # files are page-packed
        self.by_name[key] = entry
        self.by_offset[entry[0]] = entry
        self.slot.setdefault(key, len(self.slot) + 1)  # slot 0 is the allocator's
        self.flags[key] = 0
        return entry[0]

    def remove(self, key):
        entry = self.by_name.pop(key)
        del self.by_offset[entry[0]]


def wildcard_match(name, pattern):
    """kStrcmp's wildcard mode: '*' any run, '?' one character."""
    if not pattern:
        return not name
    p = pattern[0]
    if p == "*":
        return wildcard_match(name, pattern[1:]) or (bool(name) and wildcard_match(name[1:], pattern))
    if not name:
        return False
    return (p == "?" or p == name[0]) and wildcard_match(name[1:], pattern[1:])


class Session:
    """One run of the prolog task: `lines` are the lines kReadString hands back, one
    per call; `files` seeds the harness's filesystem. run() returns the screen text."""

    def __init__(self, lines=(), page=0x60, slot=3, root=None, files=None,
                 no_screen=False, no_malloc=False, prompt="?- ",
                 font_record=None, on_read=None, no_overlays=False, keys=(), args=None):
        self.root = root or ROOT
        with open(os.path.join(self.root, "tasks-out", "prolog.bin"), "rb") as fh:
            binary = fh.read()
        self.code_size = struct.unpack_from("<H", binary, 5)[0]
        self.data_size = binary[7]
        self.zp_base, self.zp_len = binary[8], binary[9]
        name_len = binary[12]
        nfix = struct.unpack_from("<H", binary, 13 + name_len)[0]
        fixups = [struct.unpack_from("<H", binary, 256 + self.code_size + 2 * i)[0]
                  for i in range(nfix)]

        self.slot = slot
        self.page = page
        self.base = page << 8
        origin_page = (struct.unpack_from("<H", binary, 3)[0] >> 8) + 1   # the body runs at
        delta = page - origin_page                                       # origin + 256
        code = bytearray(binary[256:256 + self.code_size])
        for off in fixups:
            code[off] = (code[off] + delta) & 0xFF

        self.mem = ObservableMemory()
        self.mpu = MPU(memory=self.mem)
        for i, b in enumerate(code):
            self.mem[self.base + i] = b
        self.mem[DATAPTR], self.mem[DATAPTR + 1] = INSTANCE & 0xFF, INSTANCE >> 8
        for a in range(self.zp_base, self.zp_base + self.zp_len):
            self.mem[a] = 0
        if args is not None:                       # what `run prolog <args>` delivers
            self._put_bytes(INSTANCE, to_screen(args) + b"\0")
        assert self.data_size <= 0x100, "the instance buffer is one page"
        assert not (self.base <= INSTANCE < self.base + self.code_size), "instance under code"

        self.screen = Screen()
        self.lines = list(lines)
        self.out = []                  # what the task printed, as text: no wrapping
        self.replies = []              # one per input line: the text the task printed for it
        self.prompt = prompt
        self.readline_mark = None
        self.files = Files(DEFAULT_FONTS if files is None else files)
        self.fs_writes = []           # (call, name): every filesystem write the task made
        self.focused = True
        self.no_screen = no_screen
        self.no_malloc = no_malloc
        self.font_at_prompts = []     # the font record at each kReadString call
        self.on_read = on_read        # a hook the test runs at each of them
        self.surface = False
        self.viewed = None
        self.text_color = 0
        self.cursor_on = False
        self.scroll_top, self.scroll_bottom = 0, SCREEN_H - 1
        self.keys = list(keys)          # the keys kReadKey hands out; RETURN once they run out
        self.overlay_dir = None if no_overlays else load_overlays(self.root)
        self.overlay_changes = []      # the overlay of every change, in order
        self.malloc_next = MALLOC_BASE
        self.malloc_pages_left = MALLOC_PAGES
        self.calls = []
        self.exited = False
        self.min_sp = 0xFF            # the deepest the task's stack has been

        kv = kernel_vars(self.root, "reuFsPtr", "reuFsRemain", "reuFsEnabled", "reuDirBuf",
                         "FONT_REC_LO")
        self.reu_fs_ptr = kv["reuFsPtr"]
        self.reu_fs_remain = kv["reuFsRemain"]
        self.reu_fs_enabled = kv["reuFsEnabled"]
        self.reu_dir_buf = kv["reuDirBuf"]
        self.font_rec = kv["FONT_REC_LO"]             # the 3 bytes name a font file
        self.mem[self.reu_fs_enabled] = 0xA5          # the FS is enabled: the image has one
        os_font = self.files.by_name.get(to_screen("gordon.fnt"))
        if os_font is not None:                       # boot resolves gordon.fnt into the record
            self._wr3(self.font_rec, os_font[0])
        if font_record is not None:                   # what a killed session left behind
            self._wr3(self.font_rec, font_record)

        jt = jumptable(self.root)
        self.names = {a: n for n, a in jt.items()}
        self.traps = {
            jt["kClearScreen"]: self.kClearScreen,
            jt["kPrintChar"]: self.kPrintChar,
            jt["kPrintString"]: self.kPrintString,
            jt["kSetCursor"]: self.kSetCursor,
            jt["kNewline"]: self.kNewline,
            jt["kScrollScreen"]: self.kScrollScreen,
            jt["kEnableCursor"]: lambda: self.kCsr(True),
            jt["kDisableCursor"]: lambda: self.kCsr(False),
            jt["kCsrBoth"]: lambda: self.kCsr(bool(self.mpu.a)),
            jt["kReadKey"]: self.kReadKey,
            jt["kScanKeyboard"]: self.kScanKeyboard,
            jt["kWaitKey"]: self.kWaitKey,
            jt["kStrlen"]: self.kStrlen,
            jt["kStrcpy"]: self.kStrcpy,
            jt["kStrcmp"]: self.kStrcmp,
            jt["kSkipSpaces"]: self.kSkipSpaces,
            jt["kByteToHex"]: self.kByteToHex,
            jt["kByteToDec"]: self.kByteToDec,
            jt["kHexDigit"]: self.kHexDigit,
            jt["kNibbleToHex"]: self.kNibbleToHex,
            jt["kMul16"]: self.kMul16,
            jt["kDiv16"]: self.kDiv16,
            jt["kRandom"]: self.kRandom,
            jt["kGetCursor"]: self.kGetCursor,
            jt["kCursorAddr"]: self.kCursorAddr,
            jt["kGetTaskName"]: self.kGetTaskName,
            jt["kAllocScreen"]: self.kAllocScreen,
            jt["kFreeScreen"]: self.kFreeScreen,
            jt["kSwitchView"]: self.kSwitchView,
            jt["kReadString"]: self.kReadString,
            jt["kSetTextColor"]: self.kSetTextColor,
            jt["kSetCursorColor"]: self.kSetCursorColor,
            jt["kBlinkReset"]: self.kBlinkReset,
            jt["kCharAt"]: self.kCharAt,
            jt["kPrintCharAt"]: self.kPrintCharAt,
            jt["kSetScrollRegion"]: self.kSetScrollRegion,
            jt["kGetScrollRegion"]: self.kGetScrollRegion,
            jt["kMalloc"]: self.kMalloc,
            jt["kFree"]: self.kFree,
            jt["kSyscall"]: self.kSyscall,
            jt["kReuFindFile"]: self.kReuFindFile,
            jt["kReuLoad"]: self.kReuLoad,
            jt["kReuSave"]: self.kReuSave,
            jt["kReuDelete"]: self.kReuDelete,
            jt["kReuRename"]: self.kReuRename,
            jt["kReuCreate"]: self.kReuCreate,
            jt["kReuOpen"]: self.kReuOpen,
            jt["kReuReadAt"]: self.kReuReadAt,
            jt["kReuWriteAt"]: self.kReuWriteAt,
            jt["kReuDmaRange"]: self.kReuDmaRange,
            jt["kReuDirPageDma"]: self.kReuDirPageDma,
            jt["kOvInit"]: self.kOvInit,
            jt["kOvChange"]: self.kOvChange,
        }

    # --- running --------------------------------------------------------------
    def run(self, limit=5000000):
        """Run the task from its entry until it exits; return the screen text."""
        mpu = self.mpu
        mpu.pc, mpu.sp, mpu.p = self.base, 0xFD, 0x24    # entry, own stack, IRQs on
        steps = 0
        while not self.exited:
            steps += 1
            if steps > limit:
                raise RuntimeError("prolog: still running after %d instructions at $%04X"
                                   % (limit, mpu.pc))
            self._step()
        self._close_reply()
        return self.screen.text()

    def _step(self):
        """One instruction, or the kernel call the PC has reached."""
        mpu = self.mpu
        self.min_sp = min(self.min_sp, mpu.sp)
        trap = self.traps.get(mpu.pc)
        if trap is not None:
            trap()
        elif mpu.pc in self.names:
            raise RuntimeError("prolog: the kernel call %s ($%04X) is not served here"
                               % (self.names[mpu.pc], mpu.pc))
        else:
            mpu.step()

    def text(self):
        return self.screen.text()

    def font_record(self):
        """The three bytes the blitter reads: the FS offset of the font in use."""
        return bytes(self.mem[self.font_rec + i] for i in range(3))

    def file_offset(self, name):
        """The FS offset of a file in the harness's store (None when it has none)."""
        entry = self.files.by_name.get(to_screen(name))
        return None if entry is None else entry[0]

    def _close_reply(self):
        """End the chunk of output belonging to the last line kReadString returned: the
        text printed for it, without the prompt printed before the next read."""
        if self.readline_mark is None:
            return
        chunk = "".join(self.out[self.readline_mark:])
        if self.prompt and chunk.endswith(self.prompt):
            chunk = chunk[:-len(self.prompt)]
        self.replies.append(chunk)
        self.readline_mark = None

    # --- machine helpers ------------------------------------------------------
    def _rts(self):
        mpu, mem = self.mpu, self.mem
        lo = mem[0x100 + ((mpu.sp + 1) & 0xFF)]
        hi = mem[0x100 + ((mpu.sp + 2) & 0xFF)]
        mpu.sp = (mpu.sp + 2) & 0xFF
        mpu.pc = ((hi << 8) | lo) + 1

    def _clobber(self, a=True, x=True, y=True, kptr=False, srcptr=False):
        """The registers the real routine clobbers, junked."""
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

    def _rd3(self, addr):
        return self.mem[addr] | self.mem[addr + 1] << 8 | self.mem[addr + 2] << 16

    def _wr3(self, addr, val):
        for i in range(3):
            self.mem[addr + i] = (val >> (8 * i)) & 0xFF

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
    def kClearScreen(self):
        self.screen.clear()
        self.out = []
        self.readline_mark = None
        self._clobber(kptr=True)
        self.mem[KARG] = 0x99
        self._rts()

    def kPrintChar(self):
        code = self.mpu.a
        ch = from_screen(code)
        self.screen.put(ch)
        self.out.append(ch)
        self.mem[KARG] = code                     # the real one leaves the char in kArg
        self._clobber(kptr=True, srcptr=True)
        self._rts()

    def kPrintString(self):
        p = self._rd(KPTR)
        text = []
        while self.mem[p]:
            ch = from_screen(self.mem[p])
            self.screen.put(ch)
            text.append(ch)
            p += 1
        self.out.append("".join(text))
        self._wr(KPTR, (p + 1) & 0xFFFF)          # past the terminator
        self._clobber(srcptr=True)
        self.mem[KARG] = 0x99
        self._rts()

    def kNewline(self):
        self.screen.newline()
        self.out.append("\n")
        self._clobber(kptr=True, srcptr=True)
        self.mem[KARG] = 0x99
        self._rts()

    def kScrollScreen(self):
        self.screen._scroll()
        self._clobber(kptr=True, srcptr=True)
        self.mem[KARG] = 0x99
        self._rts()

    def kSetCursor(self):
        self.screen.col, self.screen.row = self.mpu.x, self.mpu.y   # only routine that
        self._rts()                                                 # preserves X and Y

    def kGetCursor(self):
        self.mpu.x, self.mpu.y = self.screen.col, self.screen.row
        self._rts()

    def kCursorAddr(self):
        self._wr(KPTR, 0x2000 + self.screen.row * SCREEN_W + self.screen.col)
        self._rts()

    def kCsr(self, on):
        self.cursor_on = on
        self._clobber(kptr=True)
        for i in range(4):
            self.mem[KARG + i] = 0x99
        self._cflag(0)
        self._rts()

    def kBlinkReset(self):
        self._clobber(kptr=True)
        self.mem[KARG + 7] = 0x99
        self._rts()

    def kSetTextColor(self):
        self.text_color = self.mpu.a
        self._clobber(kptr=True)
        self.mem[KARG] = 0x99
        self._rts()

    def kSetCursorColor(self):
        self.mem[KARG] = 0x99
        self._clobber(kptr=True)
        self._rts()

    def kCharAt(self):
        col, row = self.mpu.a, self.mpu.y
        if not self.surface:
            self.mpu.a = 0x20
            self._cflag(1)
        else:
            self.mpu.a = to_screen(self.screen.cells[row][col])[0]
            self._cflag(0)
        self.mpu.x = 0x99
        self._rts()

    def kPrintCharAt(self):
        code, col, row = self.mpu.a, self.mpu.x, self.mpu.y
        self.screen.cells[row][col] = from_screen(code)
        self._clobber(kptr=True, srcptr=True)
        for i in range(8):
            self.mem[KARG + i] = 0x99
        self._rts()

    def kSetScrollRegion(self):
        top, bottom = self.mpu.a, self.mpu.x
        if top > bottom or bottom >= SCREEN_H:
            self._cflag(1)
        else:
            self.scroll_top, self.scroll_bottom = top, bottom
            self._cflag(0)
        self._clobber(kptr=True)
        for i in range(7):
            self.mem[KARG + i] = 0x99
        self._rts()

    def kGetScrollRegion(self):
        self.mpu.a, self.mpu.x = self.scroll_top, self.scroll_bottom
        self._cflag(0)
        self._rts()

    # --- the screen calls -----------------------------------------------------
    def kAllocScreen(self):
        self.calls.append(("kAllocScreen", self.mpu.a, [self.mem[KARG + i] for i in range(4)]))
        if self.no_screen:
            self.surface = False
            self._cflag(1)
        else:
            self.surface = True
            self._cflag(0)
            self.screen.clear()
        self._clobber(kptr=True)
        self._rts()

    def kFreeScreen(self):
        self.calls.append(("kFreeScreen",))
        self.surface = False
        self._clobber(y=False)
        self._rts()

    def kSwitchView(self):
        self.viewed = self.mpu.x                  # X is the input and is preserved
        self.calls.append(("kSwitchView", self.mpu.x))
        self._cflag(0)
        self._clobber(y=True, kptr=True)
        self._rts()

    # --- input ----------------------------------------------------------------
    def kReadString(self):
        self.font_at_prompts.append(self.font_record())
        if self.on_read is not None:
            self.on_read(self, len(self.font_at_prompts) - 1)
        self._close_reply()                       # the text for the previous line is done
        self.readline_mark = len(self.out)
        buf = self._rd(KPTR)
        maxlen = self.mpu.x & 0x7F
        if not self.focused:
            self.mpu.y = 0
            self._rts()
            return
        if not self.lines:
            raise RuntimeError("prolog: the session ran out of scripted input")
        line = self.lines.pop(0)
        if line == RUN_STOP:                      # the editor's request key, code 4
            if not self.mpu.x & 0x80:
                raise RuntimeError("prolog: RUN/STOP at a prompt that did not ask for it")
            self._put_bytes(buf, b"\0")
            self.mpu.a = 4
            self._cflag(1)
            self._rts()
            return
        data = to_screen(line)
        if len(data) > maxlen:
            raise RuntimeError("prolog: kReadString was given %d characters, max %d"
                               % (len(data), maxlen))
        for b in data:
            self.screen.put(from_screen(b))       # the editor echoes as it goes
        self._put_bytes(buf, data)
        self.mem[buf + len(data)] = 0
        self._wr(KPTR, (buf + len(data) + 1) & 0xFFFF)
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

    def kWaitKey(self):
        self.kReadKey()

    # --- strings and numbers --------------------------------------------------
    def kStrlen(self):
        self.mpu.a = len(self._cstr(self._rd(KPTR)))
        self.mpu.y = 0x99                         # X is preserved
        self._rts()

    def kStrcpy(self):
        data = self._cstr(self._rd(KPTR))
        self._put_bytes(self._rd(SRCPTR), data + b"\0")
        self.mpu.a, self.mpu.y = 0x99, 0x99       # pointers not advanced, X preserved
        self._rts()

    def kStrcmp(self):
        mode = self.mem[KARG]
        a, b = self._cstr(self._rd(KPTR)), self._cstr(self._rd(SRCPTR))
        match = (a == b) if mode == 0 else wildcard_match(a, b)
        self._zflag(match)
        self.mpu.a, self.mpu.y = 0x99, 0x99       # X is preserved
        if mode:
            self._clobber(kptr=True, srcptr=True)
            for i in range(2, 8):
                self.mem[KARG + i] = 0x99
        self._rts()

    def kSkipSpaces(self):
        p = self._rd(KPTR)
        while self.mem[p] == 0x20:
            p += 1
        self._wr(KPTR, p)
        self.mpu.a = self.mem[p]
        self.mpu.y = 0x99                         # X is preserved
        self._cflag(self.mem[p] == 0)
        self._rts()

    def kByteToHex(self):
        v = self.mpu.a
        for i, nib in enumerate((v >> 4, v & 0x0F)):
            self.mem[self._rd(KPTR) + i] = (0x30 + nib) if nib < 10 else (1 + nib - 10)
        self._clobber(x=True, y=True, a=False)
        self._rts()

    def kByteToDec(self):
        digits = to_screen(str(self.mpu.a))
        self._put_bytes(self._rd(KPTR), digits)
        self.mpu.y = len(digits)
        self._clobber(a=True, x=True, y=False)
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
        self.mpu.y = 0x99                         # X and Y preserved
        self._rts()

    def kNibbleToHex(self):
        nib = self.mpu.a & 0x0F
        self.mpu.a = (0x30 + nib) if nib < 10 else (1 + nib - 10)
        self.mpu.y = 0x99
        self._rts()

    def kMul16(self):
        a, b = self._rd(KARG), self._rd(KARG + 2)
        prod = a * b
        for i in range(4):
            self.mem[KRESULT + i] = (prod >> (8 * i)) & 0xFF
        self._clobber(a=True, x=True, y=False)
        self._rts()

    def kDiv16(self):
        a, b = self._rd(KARG), self._rd(KARG + 2)
        if b == 0:
            raise RuntimeError("prolog: kDiv16 with a zero divisor")
        self._wr(KRESULT, a // b)
        self._wr(KRESULT + 2, a % b)
        self._clobber()
        self._rts()

    def kRandom(self):
        self.mem[0xCFFE] = (self.mem[0xCFFE] + 1) & 0xFF   # a stand-in LFSR: any byte
        self.mpu.a = self.mem[0xCFFE]
        self._rts()

    def kGetTaskName(self):
        name = to_screen("prolog")
        self._put_bytes(0x0B00, name + b"\0")
        self._wr(KPTR, 0x0B00)
        self._rts()                               # X is preserved

    # --- overlay.lib: the contract lib-overlay.md gives, served from prolog.ovl -------
    #  overlay.lib itself is tested on its own (tests/py65/overlay_load.py); here a
    #  change is what the library leaves behind: the body in the window, each fixup's
    #  byte moved by the task's page delta.
    def kOvInit(self):
        block = self.mpu.x | (self.mpu.y << 8)
        ok = (self.overlay_dir is not None and
              bytes(self.mem[block + OVB_HEAD + i] for i in range(8)) == self.overlay_dir[0])
        self.mem[block + OVB_OK] = 1 if ok else 0
        self.mem[block + OVB_DELTA] = (self.page - 0x51) & 0xFF
        self.mem[KARG], self.mem[KARG + 1] = 0x99, 0x99
        self._clobber()
        self._cflag(0 if ok else 1)
        self._rts()

    def kOvChange(self):
        want = self.mpu.a
        block = self.mpu.x | (self.mpu.y << 8)
        self.ovb_block = block
        for i in range(8):
            self.mem[KARG + i] = 0x99
        if not self.mem[block + OVB_OK]:
            err = 1
        elif self.mem[block + OVB_DEPTH]:
            err = 2
        elif want >= len(self.overlay_dir[2]):
            err = 3
        else:
            err = 0
        if err:
            self._clobber()
            self.mpu.a = err
            self._cflag(1)
            self._rts()
            return
        _, data, entries = self.overlay_dir
        body_off, body_len, table_off, nfix = entries[want]
        win = self._rd(block + OVB_WIN)
        delta = self.mem[block + OVB_DELTA]
        body = bytearray(data[body_off:body_off + body_len])
        for k in range(nfix):
            off = struct.unpack_from("<H", data, table_off + 2 * k)[0]
            body[off] = (body[off] + delta) & 0xFF
        self._put_bytes(win, body)
        self.mem[block + OVB_RES] = want
        self.overlay_changes.append(want)
        self._clobber()
        self._cflag(0)
        self._rts()

    # --- memory and the syscalls ----------------------------------------------
    def kMalloc(self):
        pages = self.mpu.a
        if self.no_malloc or pages == 0 or pages > self.malloc_pages_left:
            self._cflag(1)
            self._clobber(y=True, kptr=False)
            for i in range(8):
                self.mem[KARG + i] = 0x99
            self._rts()
            return
        block = self.malloc_next
        self.malloc_next += pages << 8
        self.malloc_pages_left -= pages
        self._wr(KPTR, block)
        self._cflag(0)
        self._clobber(y=False, kptr=False)        # kPtr is the output
        for i in range(8):
            self.mem[KARG + i] = 0x99
        self._rts()

    def kFree(self):
        self._cflag(0)
        self._clobber(y=False, kptr=False)
        for i in range(4, 8):
            self.mem[KARG + i] = 0x99
        self._rts()

    def kSyscall(self):
        n = self.mpu.a
        self.calls.append(("syscall", n))
        if n == SYS_EXIT:
            self.exited = True                    # never returns
            return
        if n == SYS_GETTID:
            self.mpu.a, self.mpu.y = self.slot, 0x99
        elif n == SYS_YIELD:
            self.mpu.a, self.mpu.y = 0, 6         # Y = syscall# * 2
        elif n == SYS_SLEEP:
            self._clobber()
        else:
            raise RuntimeError("prolog: syscall %d is not served here" % n)
        self._rts()

    # --- the REU filesystem ---------------------------------------------------
    def kReuFindFile(self):
        name = self._cstr(self._rd(KARG), 12)
        entry = self.files.by_name.get(name)
        self._clobber(y=True, srcptr=True)
        if entry is None:
            self._cflag(1)
        else:
            self._wr3(self.reu_fs_ptr, entry[0])
            self._wr(self.reu_fs_remain, len(entry[1]))
            slot = self.files.slot[name]
            self.mpu.a, self.mpu.x = slot >> 3, slot & 7   # page, entry index
            self.mpu.y = (slot & 7) * 32                   # the entry's offset in the page
            self._cflag(0)
        self._rts()

    def kReuDirPageDma(self):
        """A = a directory page; C=0 reads it into reuDirBuf, C=1 writes it back. Only the
        flags byte of each entry is modelled (the rest reads as 0)."""
        page, write = self.mpu.a, bool(self.mpu.p & 1)
        for name, slot in self.files.slot.items():
            if slot >> 3 != page or name not in self.files.by_name:
                continue
            at = self.reu_dir_buf + (slot & 7) * 32
            if write:
                self.files.flags[name] = self.mem[at]
            else:
                self.mem[at] = self.files.flags.get(name, 0)
        self._clobber(a=True, x=False, y=False)
        self._rts()

    def kReuLoad(self):
        name = self._cstr(self._rd(KARG), 12)
        entry = self.files.by_name.get(name)
        dest = self._rd(KPTR)
        self._clobber(x=True, y=True, kptr=True)
        if entry is None:
            self._cflag(1)
        else:
            self._put_bytes(dest, entry[1])
            self._wr(KARG + 2, len(entry[1]))
            self._cflag(0)
        for i in range(4, 8):
            self.mem[KARG + i] = 0x99
        self._rts()

    def kReuSave(self):
        name = self._cstr(self._rd(KARG), 12)
        start, end = self._rd(KPTR), self._rd(KARG + 2)
        self._clobber()
        self._cflag(1)
        self.fs_writes.append(("save", bytes(name)))
        if not 1 <= len(name) <= 11:
            self.mem[KARG + 6] = 2
        elif name in self.files.by_name:
            self.mem[KARG + 6] = 0
        elif end < start:
            self.mem[KARG + 6] = 1
        else:
            data = bytes(self.mem[start + i] for i in range(end - start))
            self.files.add(name, data)
            self._wr(KARG + 4, len(data))
            self._cflag(0)
        self._rts()

    def kReuDelete(self):
        name = self._cstr(self._rd(KARG), 12)
        self._clobber()
        self.fs_writes.append(("delete", bytes(name)))
        if name in self.files.readonly:
            self.mem[KARG + 6] = 8
            self._cflag(1)
        elif name in self.files.by_name:
            self.files.remove(name)
            self._cflag(0)
        else:
            self.mem[KARG + 6] = 0
            self._cflag(1)
        self._rts()

    def kReuDmaRange(self):
        """The bytes at the 24-bit FS offset reuFsPtr, kArg+6/+7 of them, to kPtr."""
        off, n, dest = self._rd3(self.reu_fs_ptr), self._rd(KARG + 6), self._rd(KPTR)
        data = bytearray(n)
        for base, entry in self.files.by_offset.items():
            if base <= off < base + len(entry[1]):
                part = entry[1][off - base:off - base + n]
                data[:len(part)] = part
                break
        self._put_bytes(dest, bytes(data))
        self._clobber()
        self._rts()

    def kReuRename(self):
        old = self._cstr(self._rd(KARG), 12)
        new = self._cstr(self._rd(KARG + 2), 12)
        self._clobber()
        self.fs_writes.append(("rename", bytes(old), bytes(new)))
        self._cflag(1)
        if not 1 <= len(new) <= 11:
            self.mem[KARG + 6] = 2
        elif old not in self.files.by_name:
            self.mem[KARG + 6] = 0
        elif old in self.files.readonly:
            self.mem[KARG + 6] = 8
        elif new in self.files.by_name:
            self.mem[KARG + 6] = 1
        else:
            entry = self.files.by_name.pop(old)
            self.files.by_name[new] = entry
            self.files.slot[new] = self.files.slot.pop(old)   # the entry, renamed: its
            self.files.flags[new] = self.files.flags.pop(old)  # place and flags go with it
            self._cflag(0)
        self._rts()

    def kReuCreate(self):
        name = self._cstr(self._rd(KARG), 12)
        size = self._rd(KARG + 2)
        self._clobber()
        self.fs_writes.append(("create", bytes(name)))
        self._cflag(1)
        if size == 0:
            self.mem[KARG + 6] = 5
        elif not name:
            self.mem[KARG + 6] = 4
        elif len(name) > 11:
            self.mem[KARG + 6] = 3
        elif name in self.files.by_name:
            self.mem[KARG + 6] = 0
        else:
            self.files.add(name, bytes(size))
            self._cflag(0)
        self._rts()

    def _record(self, rec):
        """The 5-byte file record at `rec`: (size, base) -- what kReuOpen wrote."""
        return self._rd(rec), self._rd3(rec + 2)

    def kReuOpen(self):
        name = self._cstr(self._rd(KARG), 12)
        entry = self.files.by_name.get(name)
        self._clobber(kptr=False)
        if entry is None:
            self.mem[KARG + 6] = 6
            self._cflag(1)
        else:
            rec = self._rd(KPTR)
            self._wr(rec, len(entry[1]))
            self._wr3(rec + 2, entry[0])
            self._cflag(0)
        self._rts()

    def kReuReadAt(self):
        rec = self._rd(KARG)
        pos, want, dest = self._rd(KARG + 2), self._rd(KARG + 6), self._rd(KPTR)
        size, base = self._record(rec)
        entry = self.files.by_offset.get(base)
        if entry is None or pos >= size:
            n = 0
            data = b""
        else:
            n = min(want, size - pos)
            data = bytes(entry[1][pos:pos + n])
        self._put_bytes(dest, data)
        self._wr(KARG + 6, n)
        self._clobber(kptr=False)
        self._cflag(0)
        self._rts()

    def kReuWriteAt(self):
        rec = self._rd(KARG)
        pos, n, src = self._rd(KARG + 2), self._rd(KARG + 6), self._rd(KPTR)
        size, base = self._record(rec)
        entry_name = next((k for k, v in self.files.by_name.items() if v[0] == base), None)
        self.fs_writes.append(("writeAt", entry_name))
        entry = self.files.by_offset.get(base)
        self._clobber(kptr=False)
        if entry is None or pos + n > size:
            self.mem[KARG + 6] = 7
            self._cflag(1)
        else:
            entry[1][pos:pos + n] = bytes(self.mem[src + i] for i in range(n))
            self._cflag(0)
        self._rts()


# --- overlay.lib, as the task sees it ---------------------------------------------
def load_overlays(root):
    """tasks-out/prolog.ovl parsed: (the 8-byte head, the file's bytes, the entries
    [(body offset, body length, table offset, fixup count)]), or None without one. Every
    piece is in this one file (the manifest's "sources")."""
    path = os.path.join(root, "tasks-out", "prolog.ovl")
    if not os.path.exists(path):
        return None
    with open(path, "rb") as fh:
        data = fh.read()
    head = data[:8]
    count = data[4]
    entries = []
    for k in range(count):
        e = data[8 + 9 * k:8 + 9 * k + 9]
        assert e[0] == 0, "prolog.ovl: every overlay is in the first file"
        entries.append(struct.unpack_from("<HHHH", e, 1))
    return head, data, entries


# --- the routines one by one ----------------------------------------------------
def task_symbols(root):
    """name -> value for every label tools/assemble-tasks.sym lists, and the names
    that more than one task defines (those cannot be looked up)."""
    values, dup = {}, set()
    with open(os.path.join(root, "tools", "assemble-tasks.sym"), encoding="utf-8") as fh:
        for line in fh:
            m = re.match(r"\.label\s+(\w+)=\$([0-9A-Fa-f]+)", line.strip())
            if m:
                name, val = m.group(1), int(m.group(2), 16)
                if name in values and values[name] != val:
                    dup.add(name)
                values[name] = val
    return values, dup


def zp_consts(root):
    """The zero page slots prolog-data.inc declares with .const (the zp-indirect lint
    resolves a .const chain, so the pointers read through (zp),y are written that way):
    name -> address, from `.const NAME = PL_ZP_BASE+N` and prolog.asm's PL_ZP_BASE."""
    src = os.path.join(root, "src", "tasks", "dynamic")
    with open(os.path.join(src, "prolog.asm"), encoding="utf-8") as fh:
        base = int(re.search(r"\.const\s+PL_ZP_BASE\s*=\s*\$([0-9A-Fa-f]+)", fh.read()).group(1), 16)
    out = {}
    with open(os.path.join(src, "prolog-data.inc"), encoding="utf-8") as fh:
        for line in fh:
            m = re.match(r"\.const\s+(\w+)\s*=\s*PL_ZP_BASE\s*\+\s*(\d+)", line.strip())
            if m:
                out[m.group(1)] = base + int(m.group(2))
    return out


class Machine(Session):
    """The task booted to its first prompt, its routines then called one by one.

    boot() runs the entry -- the kMalloc blocks, the atom table, the font switch, the
    banner -- and stops where the prompt loop reads its first line. call() runs one
    routine from there by its label and returns the carry. A label is looked up in
    tools/assemble-tasks.sym (the build writes it) and moved by the placement: a label
    inside the task's code moves with it, a zero page label stays where it is."""

    def __init__(self, **kw):
        super().__init__(lines=(), **kw)
        self.syms, self.dups = task_symbols(self.root)
        self.syms.update(zp_consts(self.root))
        self.origin = self.syms["prologMain"]
        self.booted = False

    def sym(self, name):
        if name in self.dups:
            raise KeyError("py65prolog: %s is defined by more than one task" % name)
        v = self.syms[name]
        if self.origin <= v < self.origin + self.code_size:
            return self.base + (v - self.origin)
        return v

    def boot(self, limit=2000000):
        mpu = self.mpu
        mpu.pc, mpu.sp, mpu.p = self.base, 0xFD, 0x24
        stop = next(a for a, n in self.names.items() if n == "kReadString")
        steps = 0
        while mpu.pc != stop:
            steps += 1
            if steps > limit or self.exited:
                raise RuntimeError("prolog: the task did not reach its prompt")
            self._step()
        #  The prompt's kReadString is called from overlay F's line reader, so the
        #  overlay entry is still counted on the stack: a test that calls the task's
        #  routines from here stands where the console loop does, with no piece
        #  entered, so the count goes back to 0 as the task's own reset sets it.
        block = getattr(self, "ovb_block", None)
        if block is not None:
            self.mem[block + OVB_DEPTH] = 0
        self.booted = True
        return self

    def call(self, name, a=None, x=None, y=None, limit=5000000):
        """Run the routine at label `name` until it returns; C is the result."""
        mpu, mem = self.mpu, self.mem
        if a is not None:
            mpu.a = a
        if x is not None:
            mpu.x = x
        if y is not None:
            mpu.y = y
        sp = mpu.sp
        ret = SENTINEL - 1
        mem[0x100 + sp] = ret >> 8
        mem[0x100 + ((sp - 1) & 0xFF)] = ret & 0xFF
        mpu.sp = (sp - 2) & 0xFF
        mpu.pc = self.sym(name)
        steps = 0
        while not (mpu.pc == SENTINEL and mpu.sp == sp):
            steps += 1
            if steps > limit:
                raise RuntimeError("prolog: %s still running after %d instructions at $%04X"
                                   % (name, limit, mpu.pc))
            if self.exited:
                raise RuntimeError("prolog: %s left the task" % name)
            self._step()
        return bool(mpu.p & 1)

    # --- memory by label ------------------------------------------------------
    def byte(self, name):
        return self.mem[self.sym(name)]

    def set_byte(self, name, v):
        self.mem[self.sym(name)] = v & 0xFF

    def word(self, name):
        return self._rd(self.sym(name))

    def set_word(self, name, v):
        self._wr(self.sym(name), v)

    def cell(self, idx):
        """The value of heap cell `idx`."""
        return self._rd(self.word("plzHeapBase") + 2 * idx)

    def set_cell(self, idx, v):
        self._wr(self.word("plzHeapBase") + 2 * idx, v)

    def deref(self, v):
        self.set_word("plzV", v)
        self.call("plDeref")
        return self.word("plzV")

    # --- terms by text ----------------------------------------------------------
    def atom(self, name):
        """The id of atom `name`, interned if it is new (None when the table is full)."""
        data = to_screen(name) if isinstance(name, str) else bytes(name)
        self._put_bytes(SCRATCH_TEXT, data + b"\0")
        self._wr(KPTR, SCRATCH_TEXT)
        if self.call("plAtomIntern"):
            return None
        return self.byte("plzId")

    def parse(self, text):
        """The term `text` reads as (None on a syntax error); the reader's own path:
        the line buffer, plReadInit, plReadTerm."""
        data = to_screen(text)
        assert len(data) < self.data_size, "parse: longer than the line buffer"
        self._put_bytes(INSTANCE, data + b"\0")
        self.call("plReadInit")
        if self.call("plReadTerm"):
            return None
        return self.word("plzV")

    def write(self, v):
        """What writeq prints for the cell value `v`."""
        mark = len(self.out)
        self.set_word("plzV", v)
        self.call("plWriteTerm")
        return "".join(self.out[mark:])
