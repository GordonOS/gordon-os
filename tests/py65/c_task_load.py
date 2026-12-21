"""py65: a C task loads at a pool page other than its origin and runs.

The binary is tasks-out/<name>.bin: the same header, code body and high-byte fixup
table every task has. The test places the body at a page that is not its origin,
applies its own fixups, and runs it with the kernel API served from Python
(tools/py65c.py):

* hello relocates between two pool pages (globals, literals and ROPDATA pointers
  all move with the high-byte fixups), prints through the hand-written printf,
  splits argv through the loader's argument line, and mallocs two pages;
* the .tsk path allocates its own surface, switches the view to its own slot and
  reads its argv from the instance buffer;
* cstring reaches cc65's own puts -> _write hook and the string library;
* cgets reaches _read, which echoes keys, handles DEL and returns the line;
* the deepest hardware stack a printf costs is recorded.

Usage: python tests/py65/c_task_load.py [root]
"""
import os
import re
import struct
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65c import CTask  # noqa: E402
from py65prolog import to_screen  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def consts(path):
    out = {}
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            m = re.match(r"\.const\s+([A-Z0-9_]+)\s*=\s*(\$[0-9A-Fa-f]+|\d+)", line.strip())
            if m:
                raw = m.group(2)
                out[m.group(1)] = int(raw[1:], 16) if raw.startswith("$") else int(raw)
    return out


HDR = consts(os.path.join(ROOT, "src", "kernel", "task-header.inc"))

# --- the header and trailer of every C task are a well-formed task binary ---------
for name, is_com in (("hello", True), ("ctsk", False), ("cgfx", False)):
    binary = open(os.path.join(ROOT, "tasks-out", name + ".bin"), "rb").read()
    hdr = binary[:256]
    origin = struct.unpack_from("<H", hdr, HDR["HDR_ORIGIN"])[0]
    code_size = struct.unpack_from("<H", hdr, HDR["HDR_CODE_SIZE"])[0]
    nlen = hdr[HDR["HDR_NAME_LEN"]]
    nfix = struct.unpack_from("<H", hdr, 13 + nlen)[0]
    foff = struct.unpack_from("<H", hdr, 15 + nlen)[0]
    fixups = [struct.unpack_from("<H", binary, 256 + code_size + 2 * i)[0]
              for i in range(nfix)]
    check("%s: magic 'GO', origin aligned to a page, TASK_ABI at 255" % name,
          hdr[0:2] == b"GO" and (origin & 0xFF) == 0 and
          hdr[255] == HDR["TASK_ABI"],
          "magic=%r origin=%04X abi=%d" % (hdr[0:2], origin, hdr[255]))
    check("%s: relocatable and (a .tsk) takes the loader's arguments" % name,
          bool(hdr[HDR["HDR_FLAGS"]] & HDR["KF_RELOCATABLE"]) and
          bool(hdr[HDR["HDR_FLAGS"]] & HDR["KF_TAKES_ARGS"]) == (not is_com),
          "flags=%02X" % hdr[HDR["HDR_FLAGS"]])
    check("%s: name is the task name in screen codes" % name,
          nlen == len(name) and
          bytes(hdr[13:13 + nlen]) == to_screen(name),
          repr(bytes(hdr[13:13 + nlen])))
    check("%s: fixup table follows the body, in range, increasing, sentinel $FFFF" % name,
          foff == 256 + code_size and
          all(fixups[i] < fixups[i + 1] for i in range(len(fixups) - 1)) and
          all(f < code_size for f in fixups) and
          struct.unpack_from("<H", binary, 256 + code_size + 2 * nfix)[0] == 0xFFFF,
          "nfix=%d off=%04X" % (nfix, foff))

# --- hello at two pool pages, neither its origin ----------------------------------
EXPECT_HELLO = "\n".join([
    "hello from C (2 bytes of three)",
    "fib(0) = 0", "fib(1) = 1", "fib(2) = 1", "fib(3) = 2", "fib(4) = 3",
    "fib(5) = 5", "fib(6) = 8", "fib(7) = 13", "fib(8) = 21", "fib(9) = 34",
    "argc=3 [hello] [a] [b]",
    "malloc'd 300 bytes",
])
a = CTask(ROOT, "hello", page=0x60, slot=1, args="a b", is_com=True)
text_a = a.run()
check("hello at page $60 prints the whole program (relocated globals and literals)",
      text_a == EXPECT_HELLO, repr(text_a[:120]))
b = CTask(ROOT, "hello", page=0x70, slot=1, args="a b", is_com=True)
text_b = b.run()
check("hello at page $70 prints the same text (every absolute high byte moved)",
      text_b == EXPECT_HELLO and a.base != b.base, repr(text_b[:120]))
check("hello: argc/argv split from the shell's argument line",
      "[hello] [a] [b]" in text_a and a.calls.count(("syscall", 7)) == 2, a.calls)
check("hello: malloc(300) is a 2-page kMalloc, freed again at the same block",
      a.mallocs == [2] and a.frees == [0xA000], "malloc=%r free=%r" % (a.mallocs, a.frees))
check("hello: the display was shared and locked, unlocked, then SYS_EXIT last",
      ("kShareScreen", 0) in a.calls and ("kLockScreen",) in a.calls and
      ("kUnlockScreen",) in a.calls and a.calls[-1] == ("syscall", 0), a.calls)
depth = 0xFF - a.min_sp
print("     printf deepest hardware SP = $%02X (%d bytes below the task's $F7 top)"
      % (a.min_sp, 0xF7 - a.min_sp))
check("hello: printf leaves the hardware stack clear of the bottom",
      a.min_sp >= 0x20 and depth < 200, "$%02X" % a.min_sp)

# --- the .tsk path: own surface, own slot, argv from the instance buffer ----------
t = CTask(ROOT, "ctsk", page=0x62, slot=2, args="one two", is_com=False)
text = t.run()
expect = "\n".join([
    "ctsk: a C .tsk on its own screen",
    "argc=3", "argv[0]=ctsk", "argv[1]=one", "argv[2]=two",
    "ctsk: done - press a key",
])
check("ctsk (.tsk): prints its argv from the instance buffer", text == expect, repr(text))
check("ctsk: kAllocScreen then kSwitchView to its own slot, then SYS_EXIT",
      any(c[0] == "kAllocScreen" for c in t.calls) and
      ("kSwitchView", 2) in t.calls and t.calls[-1] == ("syscall", 0), t.calls)

# --- the input hook: fgets -> fgetc -> _read --------------------------------------
keys = list(to_screen("ab")) + [0x80] + list(to_screen("c")) + [0x00, 0x81]
g = CTask(ROOT, "cgets", page=0x60, slot=1, keys=keys, is_com=True)
gtext = g.run()
check("cgets: _read echoes keys, DEL rubs out the last byte and RETURN ends the line",
      gtext == "command name: cgets\ntype something: ac\nread: ac", repr(gtext))
check("cgets: DEL redraws the erased cell through kSetCursor and an ignored key is dropped",
      ("kEnableCursor",) in g.calls and
      g.calls.count(("kGetCursor",)) == 1 and
      g.calls.count(("kSetCursor", 17, 1)) == 2, g.calls)
g2 = CTask(ROOT, "cgets", page=0x60, slot=1, keys=[0x80, 0x81], is_com=True)
g2text = g2.run()
check("cgets: DEL at the start of a line is ignored and an empty line still returns",
      g2text == "command name: cgets\ntype something:\nread:" and
      ("kGetCursor",) not in g2.calls, repr(g2text))

# --- cc65's own stdio hook: puts -> fwrite -> _write ------------------------------
s = CTask(ROOT, "cstring", page=0x60, slot=1, lines=["hi"], is_com=True)
s.run()
out = "".join(s.out)
check("cstring: cc65 puts reaches the runtime's _write hook",
      "cstring: cc65 puts reaches _write" in out, repr(out[:160]))
check("cstring: string.lib calls and kReadString come back as ASCII",
      "strcpy=[hello] strlen=5" in out and "strcmp eq=1 ne=0" in out and
      "skipSpaces=[pad]" in out and "read 2: [hi]" in out, repr(out))
check("cstring: printf covers flags, width, precision, * and the l modifier",
      "[-0042][7    ][+3][ 4]" in out and
      "[0x1f][010][     005][ab]" in out and
      "[8     ][      ab][123456][65000][0x1234][%]" in out and
      "[-7][AB][Z]" in out and "[0][0]" in out, repr(out))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
