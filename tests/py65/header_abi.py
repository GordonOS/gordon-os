"""R6 under py65: dynParseHeader on the built kernel with real headers from tasks-out.
Usage: python tests/py65/header_abi.py [root]"""
import importlib.util
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
spec = importlib.util.spec_from_file_location("mc", os.path.join(ROOT, "tools", "measure-cycles.py"))
mc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mc)
import re as _re
TASK_ABI = int(_re.search(r"\.const TASK_ABI\s*=\s*(\d+)", open(os.path.join(ROOT, "src", "kernel", "task-header.inc")).read()).group(1))
prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = mc.load_symbols(os.path.join(ROOT, "build", "main.sym"))
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


def parse(header, sp=0xF0):
    m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    for i, b in enumerate(header[:256]):
        m.mem[sym["scratchBuf"] + i] = b
    m.poke(0xF5, sym["scratchBuf"] & 0xFF, sym["scratchBuf"] >> 8)   # kPtr = scratchBuf
    m.poke(0xF1, 0x00, 0xC0)                       # dataPtr = $C000 (name buffer)
    m.poke(0x4000, 0xEE)                           # kArg: a marker
    mpu = m.mpu
    mpu.sp = sp
    m.push((mc.SENTINEL - 1) >> 8)
    m.push((mc.SENTINEL - 1) & 0xFF)
    mpu.pc, mpu.p = m.S("dynParseHeader"), 0x24
    for _ in range(5000):
        if mpu.pc == mc.SENTINEL:
            break
        mpu.step()
    else:
        raise SystemExit("dynParseHeader did not return")
    return m, mpu


for name in ("ps.bin", "shell.bin", "joylib.bin", "basic.bin", "screenlib.bin"):
    h = bytearray(open(os.path.join(ROOT, "tasks-out", name), "rb").read()[:256])
    m, p = parse(h)
    code = h[5] | h[6] << 8
    check("%-14s valid header: C=0, code size parsed, SP balanced" % name,
          not (p.p & 1) and (m.mem[0x4002] | m.mem[0x4003] << 8) == code and p.sp == 0xF0,
          "p=%02x size=%04x sp=%02x" % (p.p, m.mem[0x4002] | m.mem[0x4003] << 8, p.sp))
    for v in sorted({0, TASK_ABI - 1, TASK_ABI + 1, 0xFF} - {TASK_ABI}):   # the neighbours and the extremes
        bad = bytearray(h)
        bad[255] = v
        m, p = parse(bad)
        check("%-14s byte 255 = %3d: C=1, kArg = 14, back at the caller, SP balanced" % (name, v),
              (p.p & 1) and m.mem[0x4000] == 14 and p.sp == 0xF0, "p=%02x kArg=%d sp=%02x" % (p.p, m.mem[0x4000], p.sp))

h = bytearray(open(os.path.join(ROOT, "tasks-out", "ps.bin"), "rb").read()[:256])
bad = bytearray(h); bad[0] ^= 0xFF
m, p = parse(bad)
check("bad magic: C=1, kArg = 1", (p.p & 1) and m.mem[0x4000] == 1 and p.sp == 0xF0, "kArg=%d" % m.mem[0x4000])
n = h[12]
for off, what in ((13 + n + 2, "fixup_offset lo"), (13 + n + 3, "fixup_offset hi")):
    bad = bytearray(h); bad[off] ^= 0x01
    m, p = parse(bad)
    check("wrong %s: C=1, kArg = 1 (via dphBadFixup's jmp)" % what,
          (p.p & 1) and m.mem[0x4000] == 1 and p.sp == 0xF0, "kArg=%d p=%02x" % (m.mem[0x4000], p.p))
print("FAILS:", fails)
sys.exit(1 if fails else 0)
