"""py65 test of the eight sprite slots ($0200 + 64N, pages 2-3): sprFrameDma puts each
frame in its slot and writes nothing else in $0200-$0FFF; sprRestoreFrames fills all
eight from sprFrameIdx; spriteCommit publishes the pointer bytes ($08..$0F).
With --base DIR (a gordon-os.prg + main.sym of another build), the same frames are
also loaded on that kernel and must give the same bytes in slot N.
Usage: python tests/py65/sprite_slots.py [--base DIR] [root]"""
import importlib.util
import os
import sys

args = sys.argv[1:]
BASE = None
if "--base" in args:
    i = args.index("--base")
    BASE = args[i + 1]
    del args[i:i + 2]
ROOT = args[0] if args else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
spec = importlib.util.spec_from_file_location("mc", os.path.join(ROOT, "tools", "measure-cycles.py"))
mc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mc)
REU_SIZE = 16 * 1024 * 1024
KERNELS = {"new": (os.path.join(ROOT, "build", "gordon-os.prg"), os.path.join(ROOT, "build", "main.sym"))}
if BASE:
    KERNELS["base"] = (os.path.join(BASE, "gordon-os.prg"), os.path.join(BASE, "main.sym"))
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


def call(m, addr, a=0, x=0, y=0, p=0x24, cap=2000000):
    mpu = m.mpu
    mpu.sp = 0xFF
    m.push((mc.SENTINEL - 1) >> 8)
    m.push((mc.SENTINEL - 1) & 0xFF)
    mpu.a, mpu.x, mpu.y, mpu.pc, mpu.p = a, x, y, addr, p
    for _ in range(cap):
        if mpu.pc == mc.SENTINEL:
            return mpu
        mpu.step()
    raise SystemExit("did not return from $%04X" % addr)


def boot(k):
    prg, symf = KERNELS[k]
    S = mc.load_symbols(symf)
    m = mc.Machine(open(prg, "rb").read(), bytearray(REU_SIZE), S)
    writes = {}
    m.mem.subscribe_to_write(range(0x0000, 0x10000), lambda a, v: writes.__setitem__(a, v))
    # eight sheets at FS offsets $010000 + n * $1000, each frame patterned by sheet+frame
    for n in range(8):
        off = 0x010000 + n * 0x1000
        m.poke(S["spriteSheetLo"] + n, off & 0xFF)
        m.poke(S["spriteSheetMid"] + n, (off >> 8) & 0xFF)
        m.poke(S["spriteSheetHi"] + n, off >> 16)
        for f in range(4):
            for i in range(64):
                m.reu[0x05D000 + off + f * 64 + i] = (n * 37 + f * 11 + i * 3 + 1) & 0xFF
    return m, S, writes


def frame(n, f):
    return bytes((n * 37 + f * 11 + i * 3 + 1) & 0xFF for i in range(64))


slots = {}
for k in KERNELS:
    m, S, w = boot(k)
    slots[k] = [S["spriteSlotLo"], S["spriteSlotHi"]]
    addrs = [m.mem[S["spriteSlotLo"] + n] | m.mem[S["spriteSlotHi"] + n] << 8 for n in range(8)]
    ptrs = list(m.mem[S["sprPtrBytes"]:S["sprPtrBytes"] + 8])
    if k == "new":
        check("new slot addresses are $0200 + 64N", addrs == [0x0200 + 64 * n for n in range(8)], str([hex(a) for a in addrs]))
        check("new pointer bytes are $08..$0F", ptrs == list(range(8, 16)), str(ptrs))
    slots[k] = addrs
    content = {}
    for n in range(8):
        f = (n * 3) % 4
        w.clear()
        mpu = call(m, S["sprFrameDma"], a=n, x=f, p=0x20)
        got = bytes(m.mem[addrs[n]:addrs[n] + 64])
        content[n] = got
        low = sorted(a for a in w if 0x0200 <= a < 0x1000 and not (addrs[n] <= a < addrs[n] + 64))
        check("%s sprFrameDma slot %d frame %d: C=0, the frame's 64 bytes at $%04X" % (k, n, f, addrs[n]),
              not (mpu.p & 1) and got == frame(n, f), "C=%d" % (mpu.p & 1))
        check("%s sprFrameDma slot %d: nothing else written in $0200-$0FFF" % (k, n), not low,
              str([hex(a) for a in low[:6]]))
    slots[k + "c"] = content
    # sprRestoreFrames: every slot reloaded from sprFrameIdx
    for n in range(8):
        m.poke(S["sprFrameIdx"] + n, (n + 1) % 4)
        for i in range(64):
            m.mem[addrs[n] + i] = 0
    w.clear()
    call(m, S["sprRestoreFrames"], p=0x20)
    ok = all(bytes(m.mem[addrs[n]:addrs[n] + 64]) == frame(n, (n + 1) % 4) for n in range(8))
    low = sorted(a for a in w if 0x0200 <= a < 0x1000 and not any(addrs[n] <= a < addrs[n] + 64 for n in range(8)))
    check("%s sprRestoreFrames fills all eight slots from sprFrameIdx" % k, ok)
    check("%s sprRestoreFrames writes nothing else in $0200-$0FFF" % k, not low, str([hex(a) for a in low[:6]]))
    # spriteCommit publishes the pointer bytes
    m.mem[0xD012] = 0
    m.poke(S["sprShEnable"], 0xFF)
    m.poke(S["sprPubMask"], 0xFF)
    call(m, S["spriteCommit"])
    check("%s spriteCommit publishes $07F8-$07FF = the pointer bytes" % k,
          list(m.mem[0x07F8:0x0800]) == [a // 64 for a in addrs], str(list(m.mem[0x07F8:0x0800])))

if BASE:
    check("base and new load the same frame bytes into slot N", slots["basec"] == slots["newc"])
print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
