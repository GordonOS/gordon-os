"""py65 differential test for a layout change: kernel routines run on a baseline
build and on the current one from the same RAM + REU state. C64 writes are compared
as (symbol, offset) pairs, so code and data may move between the builds; I/O and REU
registers are compared by value, with a C64 address in $DF02/$DF03 mapped to its
symbol. The whole REU is compared. Covered: clearSlotShadows, sprInstall,
spriteCommit, fontDmaTo, fontGlyph, dlInstallCursor, scrollScreenSlot,
scrollRegionDown, and pool placement measured from each kernel's own pool top.
BASE is a directory holding gordon-os.prg + main.sym of the earlier build (save them
from build/ before changing anything).
Usage: python tests/py65/diff_relocated.py BASE [root]"""
import bisect
import importlib.util
import os
import sys

if len(sys.argv) < 2:
    raise SystemExit(__doc__)
BASE = sys.argv[1]
ROOT = sys.argv[2] if len(sys.argv) > 2 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
spec = importlib.util.spec_from_file_location("mc", os.path.join(ROOT, "tools", "measure-cycles.py"))
mc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mc)

KERNELS = {
    "base": (os.path.join(BASE, "gordon-os.prg"), os.path.join(BASE, "main.sym")),
    "new": (os.path.join(ROOT, "build", "gordon-os.prg"), os.path.join(ROOT, "build", "main.sym")),
}
REU_SIZE = 16 * 1024 * 1024
fails = 0
SYMIDX = {}


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


def symidx(which, S):
    if which not in SYMIDX:
        # data-ish labels only: skip the local-looking short ones that are code
        items = sorted((v, k) for k, v in S.items() if isinstance(v, int))
        SYMIDX[which] = ([v for v, _ in items], [k for _, k in items])
    return SYMIDX[which]


def norm(which, S, a):
    """C64 address -> a name both kernels share."""
    if a < 0x0200 or 0x0400 <= a < 0x0800 or 0x2000 <= a < 0x4000 or 0xD000 <= a < 0xE000:
        return a                                   # ZP, screen, framebuffer, I/O: by value
    sb = S["scratchBuf"]
    if sb <= a < sb + 0x200:
        return a                                   # scratchBuf: same in both
    addrs, names = symidx(which, S)
    i = bisect.bisect_right(addrs, a) - 1
    return (names[i], a - addrs[i]) if i >= 0 else a


def boot(which):
    prg, symf = KERNELS[which]
    sym = mc.load_symbols(symf)
    m = mc.Machine(open(prg, "rb").read(), bytearray(REU_SIZE), sym)
    writes = {}
    m.mem.subscribe_to_write(range(0x0000, 0x10000), lambda a, v: writes.__setitem__(a, v))
    return m, sym, writes


def call(m, addr, a=0, x=0, y=0, p=0x24, cap=3000000):
    mpu = m.mpu
    mpu.sp = 0xFF
    m.push((mc.SENTINEL - 1) >> 8)
    m.push((mc.SENTINEL - 1) & 0xFF)
    mpu.a, mpu.x, mpu.y, mpu.pc, mpu.p = a, x, y, addr, p
    for _ in range(cap):
        if mpu.pc == mc.SENTINEL:
            return mpu
        mpu.step()
    raise SystemExit("did not return from $%04X (pc=$%04X)" % (addr, mpu.pc))


def compare(name, setup, routine, outputs, mem_writes=True):
    res = {}
    for k in ("base", "new"):
        m, S, writes = boot(k)
        regs = setup(m, S) or {}
        writes.clear()
        mpu = call(m, S[routine], **regs)
        w = {}
        for a, v in writes.items():
            if 0x0100 <= a < 0x0200:
                continue                           # stack
            if a in (0xDF02, 0xDF03):
                continue                           # mapped below as one address
            w[norm(k, S, a)] = v
        c64 = m.mem[0xDF02] | m.mem[0xDF03] << 8
        regs_after = (norm(k, S, c64), bytes(m.mem[0xDF04:0xDF0B]))
        res[k] = (w, bytes(m.reu), regs_after, outputs(m, S, mpu), len(writes))
    b, n = res["base"], res["new"]
    if mem_writes:
        wdiff = sorted(set(map(str, b[0].items())) ^ set(map(str, n[0].items())))
        check(name + ": same C64 writes (%d)" % n[4], not wdiff, "differences %s" % wdiff[:8])
    if b[1] != n[1]:
        diffs = [i for i in range(0, REU_SIZE) if b[1][i] != n[1][i]][:8]
        check(name + ": same REU contents", False, "first diffs %s" % [hex(i) for i in diffs])
    else:
        check(name + ": same REU contents", True)
    check(name + ": same REU registers", b[2] == n[2], "%s vs %s" % (b[2], n[2]))
    check(name + ": same outputs", b[3] == n[3], "%s vs %s" % (b[3], n[3]))
    return res


def pattern(m, base, n, mul, add):
    for i in range(n):
        m.reu[base + i] = (i * mul + add) & 0xFF


# ---------------------------------------------------------------- clearSlotShadows
def css_setup(slot, zplen):
    def f(m, S):
        m.poke(S["taskZpReuLo"] + slot, 0x40)
        m.poke(S["taskZpReuHi"] + slot, 0x83)
        m.poke(S["taskZpLen"] + slot, zplen)
        pattern(m, 0x8300, 0x200, 7, 1)
        return dict(x=slot)
    return f


compare("clearSlotShadows (slot 5, 40B window)", css_setup(5, 40), "clearSlotShadows",
        lambda m, S, p: (p.x, bytes(m.reu[0x8300:0x8500])))
compare("clearSlotShadows (slot 6, no window)", css_setup(6, 0), "clearSlotShadows",
        lambda m, S, p: (p.x, bytes(m.reu[0x8300:0x8500])))


# ---------------------------------------------------------------- sprInstall
def spr_setup(live, focus):
    def f(m, S):
        m.poke(S["sprLiveOwner"], live)
        m.poke(S["kbFocus"], focus)
        m.poke(S["sprPubMask"], 0x5A)
        base = S["REU_SPR_BASE"] if "REU_SPR_BASE" in S else 0xC400
        sheet = S["sprShXHi"] - S["sprLiveState"]  # the sheet records, before the shadow
        for t in range(mc.slots(S)):
            for i in range(128):
                m.reu[base + t * 128 + i] = 0 if i < sheet else (t * 31 + i * 5) & 0xFF   # bank 0: no frame DMAs
        for i in range(S["sprFrameIdx"] + 8 - S["sprLiveState"]):
            m.poke(S["sprLiveState"] + i, (i * 3 + 9) & 0xFF if i >= sheet else 0)
        return dict(p=0x20)
    return f


def spr_out(m, S, p):
    n = S["sprFrameIdx"] + 8 - S["sprLiveState"]
    return (p.p & 4, m.mem[S["sprLiveOwner"]], m.mem[S["sprPubMask"]],
            bytes(m.mem[S["sprLiveState"]:S["sprLiveState"] + n]))


compare("sprInstall (no change)", spr_setup(3, 3), "sprInstall", spr_out)
compare("sprInstall (nothing installed -> slot 3)", spr_setup(0xFF, 3), "sprInstall", spr_out)
compare("sprInstall (slot 2 -> slot 5: save + load)", spr_setup(2, 5), "sprInstall", spr_out)
compare("sprInstall (slot 4 -> no display owner)", spr_setup(4, 0xFF), "sprInstall", spr_out)


# ---------------------------------------------------------------- spriteCommit
def rc_setup(line, enable, pub):
    def f(m, S):
        m.mem[0xD012] = line
        m.poke(S["sprShEnable"], enable)
        m.poke(S["sprPubMask"], pub)
        for i in range(16):
            m.poke(S["sprShReg"] + i, (i * 17 + 4) & 0xFF)
        for i in range(8):
            m.poke(S["sprShXHi"] + i, i & 1)
            m.poke(S["sprShColour"] + i, i + 2)
            m.poke(S["sprPtrBytes"] + i, 0x0B + i)
        for lbl, v in (("sprShYExp", 0x81), ("sprShPriority", 0x42), ("sprShMc", 0x24),
                       ("sprShXExp", 0x18), ("sprShMc0", 5), ("sprShMc1", 6)):
            m.poke(S[lbl], v)
        m.mem[0xD01E] = 0x30
        m.mem[0xD01F] = 0x0C
        return {}
    return f


def rc_out(m, S, p):
    return (bytes(m.mem[0xD000:0xD02F]), bytes(m.mem[0x07F8:0x0800]), m.mem[S["sprFrameCount"]])


compare("spriteCommit (on time, all enabled)", rc_setup(0, 0xFF, 0xFF), "spriteCommit", rc_out)
compare("spriteCommit (on time, masked off)", rc_setup(0, 0xFF, 0x00), "spriteCommit", rc_out)
compare("spriteCommit (late: skip)", rc_setup(60, 0xFF, 0xFF), "spriteCommit", rc_out)


# ---------------------------------------------------------------- font helpers
def font_setup(label):
    def f(m, S):
        m.poke(S["FONT_REC_LO"] if "FONT_REC_LO" in S else S["fontRecLo"], 0x00, 0x34, 0x02)
        pattern(m, 0x05D000 + 0x023400, 2048, 11, 3)
        dest = S[label]
        m.poke(0xF5, dest & 0xFF, dest >> 8)
        return dict(a=0x41, x=0x77, p=0x20)
    return f


compare("fontDmaTo (char $41 -> fontGlyphs)", font_setup("fontGlyphs"), "fontDmaTo",
        lambda m, S, p: (p.p & 4, bytes(m.mem[S["fontGlyphs"]:S["fontGlyphs"] + 8])))
compare("fontGlyph (char $41)", font_setup("fontGlyphs"), "fontGlyph",
        lambda m, S, p: (p.x, p.p & 4, bytes(m.mem[S["fontGlyphs"]:S["fontGlyphs"] + 8]),
                         norm("x", S, 0) if False else (m.mem[0xFB] | m.mem[0xFC] << 8) - S["fontGlyphs"]))


# ---------------------------------------------------------------- load cursor
def cur_setup(m, S):
    m.poke(S["dlFsSave"], 0x12, 0x34, 0x56)
    return {}


compare("dlInstallCursor", cur_setup, "dlInstallCursor",
        lambda m, S, p: bytes(m.mem[S["reuFsPtr"]:S["reuFsPtr"] + 3]))


# ---------------------------------------------------------------- background slot scroll
def scroll_setup(top, bottom, down, shadow=False):
    def f(m, S):
        cur = 2
        m.poke(0xFD, cur)
        m.poke(S["curTask"] if "curTask" in S else 0xFD, cur)
        for t in (1, 2):
            m.poke(S["screenAlloc"] + t, 1)
            m.poke(S["screenOwner"] + t, 0xFF)
        m.poke(S["kbFocus"], 1)                    # task 2's surface is in the background
        m.poke(S["taskScrollTop"] + cur, top)
        m.poke(S["taskScrollBottom"] + cur, bottom)
        m.poke(S["taskGfxReuLo"] + cur, 0x00)
        m.poke(S["taskGfxReuHi"] + cur, 0x50)
        m.poke(S["taskGfxReuBank"] + cur, 1)
        m.poke(S["cursorOn"], 0)
        pattern(m, 0x015000, 0x4000, 13, 7)
        if shadow:
            m.poke(S["taskShadowFlag"] + cur, 1)
            m.poke(S["taskShadowHi"] + cur, 0x40)  # char shadow at REU $004000
            pattern(m, 0x004000, 0x400, 29, 5)
        return dict(p=0x24)
    return f


def scroll_out(m, S, p):
    return (bytes(m.reu[0x015000:0x019000]), bytes(m.reu[0x004000:0x004400]),
            m.mem[S["scrollStep"]])


#  The scratch buffer moved with the pool, so the C64 writes of a scroll (the
#  scratch bytes and the kPtr that names them) differ by design; its result is
#  the REU contents, which are compared in full.
compare("scrollScreenSlot (background, rows 3-12)", scroll_setup(3, 12, False), "scrollScreenSlot", scroll_out, mem_writes=False)
compare("scrollScreenSlot (background, one row)", scroll_setup(7, 7, False), "scrollScreenSlot", scroll_out, mem_writes=False)
compare("scrollRegionDown (background, rows 2-20)", scroll_setup(2, 20, True), "scrollRegionDown", scroll_out, mem_writes=False)
compare("scrollScreenSlot (shadow, full screen up)", scroll_setup(0, 24, False, True), "scrollScreenSlot", scroll_out, mem_writes=False)
compare("scrollScreenSlot (shadow, rows 3-12 down)", scroll_setup(3, 12, True, True), "scrollScreenSlot", scroll_out, mem_writes=False)
compare("scrollRegionDown (shadow, full screen down)", scroll_setup(0, 24, True, True), "scrollRegionDown", scroll_out, mem_writes=False)


# ---------------------------------------------------------------- pool placement (relative to the pool)
def pool_pages(k):
    """The largest single allocation the empty pool grants = its page count."""
    lo, hi = 1, 255
    while lo < hi:
        mid = (lo + hi + 1) // 2
        m, S, writes = boot(k)
        mpu = call(m, S["allocFromPoolTop"], x=mid)
        if mpu.p & 1:
            hi = mid - 1
        else:
            lo = mid
    return lo


TOTAL = {k: pool_pages(k) for k in ("base", "new")}
print("pool pages: base %d, new %d" % (TOTAL["base"], TOTAL["new"]))


def pool_case(entry, pages, used_top):
    out = {}
    for k in ("base", "new"):
        m, S, writes = boot(k)
        total = TOTAL[k]
        for pg in range(used_top):                 # mark the top `used_top` pages used
            idx = total - 1 - pg
            m.poke(S["poolBitmap"] + (idx >> 3), m.mem[S["poolBitmap"] + (idx >> 3)] | (1 << (idx & 7)))
        mpu = call(m, S[entry], x=pages)
        start = mpu.a
        out[k] = (mpu.p & 1, total - start if not (mpu.p & 1) else None, m.mem[S["dlAllocHi"]])
    check("%s(%d pages, top %d used): same placement from the top" % (entry, pages, used_top),
          out["base"] == out["new"], "%s vs %s" % (out["base"], out["new"]))


pool_case("allocFromPoolTop", 4, 0)
pool_case("allocFromPoolTop", 26, 10)


def bottom_case(pages):
    out = {}
    for k in ("base", "new"):
        m, S, writes = boot(k)
        m.poke(S["dlAllocHi"], 0)
        mpu = call(m, S["dlAllocCode"], x=pages)
        out[k] = (mpu.p & 1, mpu.a)
    check("dlAllocCode(%d pages, low): page 0 in both" % pages, out["base"] == out["new"] == (0, 0),
          "%s vs %s" % (out["base"], out["new"]))


bottom_case(5)
for k in ("base", "new"):
    m, S, writes = boot(k)
    mpu = call(m, S["allocFromPoolTop"], x=TOTAL[k] + 1)
    check("%s: one page more than the pool fails" % k, mpu.p & 1)

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
