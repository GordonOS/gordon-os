"""py65: run every C demo that does not have its own py65 test.

Each demo is executed from its built binary with the kernel entries it calls
served by Python traps: the time, screen, gfx, sprite/sprmult, sid, ipc, mouse,
joy, loader and REU filesystem calls. The traps check the register / kArg / kPtr
contracts the shims rely on, and the test checks the printed output and the call
traces.

Covers: ctime, cscreen, cfs, cvol, cgfx, csid, cipc, cmouse, cjoy, cspr, csprm.

Usage: python tests/py65/c_demos.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65c import CTask, KARG, KPTR  # noqa: E402
from py65prolog import from_screen, to_screen  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def dec(data):
    return "".join(from_screen(b) for b in data)


def screen(text):
    """What py65c's 40-column Screen shows for `text` (auto-wrap at column 40)."""
    rows, r, col = [""], 0, 0
    for ch in text:
        if ch == "\n":
            r += 1
            col = 0
            rows.append("")
        else:
            rows[r] += ch
            col += 1
            if col == 40:
                col = 0
                r += 1
                rows.append("")
    rows = [row.rstrip() for row in rows]
    while rows and not rows[-1]:
        rows.pop()
    return "\n".join(rows)


def install(t, traps):
    for name, fn in traps.items():
        t.traps[t.jt[name]] = fn


def rts_clobber(t, **kw):
    t._clobber(**kw)
    t._rts()


# --- ctime ------------------------------------------------------------------------
t = CTask(ROOT, "ctime", page=0x60, slot=1, is_com=True)
got_time = []


def get_time():
    got_time.append(True)
    t.mem[KARG], t.mem[KARG + 1] = 0x00, 0x30
    t.mem[KARG + 2], t.mem[KARG + 3] = 0x59, 0x91
    rts_clobber(t, a=False)


install(t, {"kGetTime": get_time})
out = t.run()
check("ctime reads the BCD clock through the kGetTime shim",
      out == screen("ctime: TOD h=11 m=59 s=30 .=00 PM\n") and got_time == [True], repr(out))

# --- cscreen ----------------------------------------------------------------------
t = CTask(ROOT, "cscreen", page=0x60, slot=1, is_com=True)
screen_calls = []


def get_region():
    screen_calls.append(("kGetScrollRegion",))
    t._clobber()
    t.mpu.a, t.mpu.x = 0, 24
    t._cflag(0)
    t._rts()


def surf_displayed():
    screen_calls.append(("kSurfDisplayed", t.mpu.x))
    t._clobber()
    t._cflag(1)
    t._rts()


def set_cursor_color():
    screen_calls.append(("kSetCursorColor", t.mpu.a))
    rts_clobber(t)


def set_scroll_region():
    screen_calls.append(("kSetScrollRegion", t.mpu.a, t.mpu.x))
    t._clobber()
    t._cflag(0)
    t._rts()


def view_screen():
    screen_calls.append(("kViewScreen", t.mpu.x))
    rts_clobber(t)


install(t, {
    "kGetScrollRegion": get_region,
    "kSurfDisplayed": surf_displayed,
    "kSetCursorColor": set_cursor_color,
    "kSetScrollRegion": set_scroll_region,
    "kViewScreen": view_screen,
})
out = t.run()
want = "\n".join([
    "cscreen: slot=1 displayed=1 scroll=0..24",
    "cscreen: sets a scroll region (rows 2..8)",
    "cscreen: region restored",
    "cscreen: done",
]) + "\n"
check("cscreen exercises screen.lib scroll/display/cursor calls",
      out == screen(want) and
      ("kGetScrollRegion",) in screen_calls and
      ("kSurfDisplayed", 1) in screen_calls and
      ("kSetCursorColor", 3) in screen_calls and
      ("kSetScrollRegion", 2, 8) in screen_calls and
      ("kSetScrollRegion", 0, 24) in screen_calls and
      ("kViewScreen", 1) in screen_calls,
      "%r %r" % (out, screen_calls))

# --- cfs --------------------------------------------------------------------------
t = CTask(ROOT, "cfs", page=0x60, slot=1, is_com=True)
reu_store = {}
files = {}                  # name (bytes) -> {"data": bytearray, "off": int, "flags": int}
next_off = [0x2000]
fs_calls = []


def reu_get(bank, addr):
    return reu_store.get((bank, addr & 0xFFFF), 0)


def reu_put(bank, addr, val):
    reu_store[(bank, addr & 0xFFFF)] = val & 0xFF


def reu_fill_reu():
    val, addr, bank, ln = t.mpu.a, t._rd(KARG), t.mem[KARG + 2], t._rd(KARG + 3)
    fs_calls.append(("kReuFillReu", addr, bank, val, ln))
    for i in range(ln):
        reu_put(bank, addr + i, val)
    rts_clobber(t)


def reu_fill_c64():
    val, ln, dest = t.mpu.a, t._rd(KARG), t._rd(KPTR)
    fs_calls.append(("kReuFillC64", dest, val, ln))
    for i in range(ln):
        t.mem[dest + i] = val
    rts_clobber(t)


def reu_to_c64():
    addr, bank, ln, dest = t._rd(KARG), t.mem[KARG + 2], t._rd(KARG + 3), t._rd(KPTR)
    fs_calls.append(("kReuToC64", dest, addr, bank, ln))
    for i in range(ln):
        t.mem[dest + i] = reu_get(bank, addr + i)
    rts_clobber(t)


def reu_from_c64():
    addr, bank, ln, src = t._rd(KARG), t.mem[KARG + 2], t._rd(KARG + 3), t._rd(KPTR)
    fs_calls.append(("kReuFromC64", src, addr, bank, ln))
    for i in range(ln):
        reu_put(bank, addr + i, t.mem[src + i])
    rts_clobber(t)


def name_at(ptr):
    return bytes(t._cstr(ptr))


def fail_fs(code):
    t.mem[KARG + 6] = code
    t._cflag(1)
    t._clobber()
    t._rts()


def fs_ok():
    t._cflag(0)
    t._clobber()
    t._rts()


def fs_save():
    name, start, end = name_at(t._rd(KARG)), t._rd(KPTR), t._rd(KARG + 2)
    fs_calls.append(("kReuSave", name, start, end))
    if name in files or end <= start:
        return fail_fs(0 if name in files else 0xFF)
    off = next_off[0]
    next_off[0] += (end - start + 63) & ~63
    files[name] = {"data": bytearray(t.mem[start + i] for i in range(end - start)),
                   "off": off, "flags": 0}
    fs_ok()


def fs_load():
    name, dest = name_at(t._rd(KARG)), t._rd(KPTR)
    fs_calls.append(("kReuLoad", name, dest))
    f = files.get(name)
    if f is None:
        return fail_fs(2)
    for i, b in enumerate(f["data"]):
        t.mem[dest + i] = b
    t.mem[KARG + 2] = len(f["data"]) & 0xFF
    t.mem[KARG + 3] = len(f["data"]) >> 8
    fs_ok()


def fs_delete():
    name = name_at(t._rd(KARG))
    fs_calls.append(("kReuDelete", name))
    f = files.get(name)
    if f is None:
        return fail_fs(0)
    if f["flags"] & 0x40:
        return fail_fs(8)
    del files[name]
    fs_ok()


def fs_rename():
    old, new = name_at(t._rd(KARG)), name_at(t._rd(KARG + 2))
    fs_calls.append(("kReuRename", old, new))
    if old not in files or new in files:
        return fail_fs(0)
    items = [(new if k == old else k, v) for k, v in files.items()]
    files.clear()
    files.update(items)
    fs_ok()


def fs_create():
    name, size = name_at(t._rd(KARG)), t._rd(KARG + 2)
    fs_calls.append(("kReuCreate", name, size))
    if name in files or size == 0:
        return fail_fs(0 if name in files else 5)
    off = next_off[0]
    next_off[0] += (size + 63) & ~63
    files[name] = {"data": bytearray(size), "off": off, "flags": 0}
    fs_ok()


def write_rec(rec_ptr, f):
    t.mem[rec_ptr] = len(f["data"]) & 0xFF
    t.mem[rec_ptr + 1] = len(f["data"]) >> 8
    t.mem[rec_ptr + 2] = f["off"] & 0xFF
    t.mem[rec_ptr + 3] = (f["off"] >> 8) & 0xFF
    t.mem[rec_ptr + 4] = (f["off"] >> 16) & 0xFF


def read_rec(rec_ptr):
    size = t.mem[rec_ptr] | (t.mem[rec_ptr + 1] << 8)
    base = t.mem[rec_ptr + 2] | (t.mem[rec_ptr + 3] << 8) | (t.mem[rec_ptr + 4] << 16)
    return size, base


def rec_file(rec_ptr):
    _, base = read_rec(rec_ptr)
    for f in files.values():
        if f["off"] == base:
            return f
    return None


def fs_open():
    name, rec = name_at(t._rd(KARG)), t._rd(KPTR)
    fs_calls.append(("kReuOpen", name, rec))
    f = files.get(name)
    if f is None:
        return fail_fs(6)
    write_rec(rec, f)
    fs_ok()


def fs_write_at():
    rec, pos, ln, src = t._rd(KARG), t._rd(KARG + 2), t._rd(KARG + 6), t._rd(KPTR)
    fs_calls.append(("kReuWriteAt", rec, pos, ln, src))
    f = rec_file(rec)
    if f is None or pos + ln > len(f["data"]):
        return fail_fs(7)
    for i in range(ln):
        f["data"][pos + i] = t.mem[src + i]
    fs_ok()


def fs_read_at():
    rec, pos = t._rd(KARG), t._rd(KARG + 2)
    ln, dest = t._rd(KARG + 6), t._rd(KPTR)
    fs_calls.append(("kReuReadAt", rec, pos, ln, dest))
    f = rec_file(rec)
    if f is None:
        return fail_fs(6)
    n = max(0, min(ln, len(f["data"]) - pos))
    for i in range(n):
        t.mem[dest + i] = f["data"][pos + i]
    t.mem[KARG + 6] = n & 0xFF
    t.mem[KARG + 7] = n >> 8
    fs_ok()


def fs_find_file():
    name = name_at(t._rd(KARG))
    fs_calls.append(("kReuFindFile", name))
    f = files.get(name)
    if f is None:
        t._cflag(1)
        t._clobber(kptr=True, srcptr=True)
        t._rts()
        return
    slot = list(files).index(name) + 1
    off = f["off"]
    size = len(f["data"])
    t.mem[0x426A], t.mem[0x426B], t.mem[0x426C] = off & 0xFF, (off >> 8) & 0xFF, (off >> 16) & 0xFF
    t.mem[0x426D], t.mem[0x426E] = size & 0xFF, size >> 8
    t._clobber(a=False, x=False, y=False, kptr=True, srcptr=True)
    t.mpu.a, t.mpu.x, t.mpu.y = 1, slot, 0
    t._cflag(0)
    t._rts()


def fs_dir_entry():
    idx = t.mpu.a | (t.mpu.x << 8)
    buf = t._rd(KPTR)
    fs_calls.append(("kReuDirEntry", idx))
    if idx < 1 or idx > len(files):
        t._cflag(1)
        t._clobber(a=True, x=True, y=True)
        t._rts()
        return
    name = list(files)[idx - 1]
    f = files[name]
    t._put_bytes(buf, name + b"\0")
    t.mem[KARG], t.mem[KARG + 1] = len(f["data"]) & 0xFF, len(f["data"]) >> 8
    t.mem[KARG + 2] = f["flags"]
    off = f["off"]
    t.mem[KARG + 3], t.mem[KARG + 4], t.mem[KARG + 5] = off & 0xFF, (off >> 8) & 0xFF, (off >> 16) & 0xFF
    t._cflag(0)
    t._clobber(a=True, x=True, y=True)
    t._rts()


def fs_dir_page_dma():
    fs_calls.append(("kReuDirPageDma", t.mpu.a))
    t._clobber()
    t._cflag(0)
    t._rts()


def fs_cmp_name():
    fs_calls.append(("kReuCmpName", t.mpu.y))
    t._clobber()
    t.mpu.a = 0
    t._rts()


def fs_dma_range():
    dest, ln = t._rd(KPTR), t._rd(KARG + 6)
    off = t.mem[0x426A] | (t.mem[0x426B] << 8) | (t.mem[0x426C] << 16)
    fs_calls.append(("kReuDmaRange", dest, off, ln))
    f = None
    for k, v in files.items():
        if v["off"] == off:
            f = v
            break
    if f is not None:
        for i in range(min(ln, len(f["data"]))):
            t.mem[dest + i] = f["data"][i]
    rts_clobber(t)


install(t, {
    "kReuFillReu": reu_fill_reu,
    "kReuFillC64": reu_fill_c64,
    "kReuToC64": reu_to_c64,
    "kReuFromC64": reu_from_c64,
    "kReuSave": fs_save,
    "kReuLoad": fs_load,
    "kReuDelete": fs_delete,
    "kReuRename": fs_rename,
    "kReuCreate": fs_create,
    "kReuOpen": fs_open,
    "kReuWriteAt": fs_write_at,
    "kReuReadAt": fs_read_at,
    "kReuFindFile": fs_find_file,
    "kReuDirEntry": fs_dir_entry,
    "kReuDirPageDma": fs_dir_page_dma,
    "kReuCmpName": fs_cmp_name,
    "kReuDmaRange": fs_dma_range,
})
out = t.run()
want = "\n".join([
    "cfs: REU DMA and filesystem from C",
    "fillReu->toC64: 55 55 (expect 55 55)",
    "fromC64->toC64: a0 a1 (expect a0 a1)",
    "save/load ok size=32 first=41 last=60",
    "find size=32 page=1 range0=41",
    "rename ok",
    "inplace ok size=16 actual=8 d0=10 d7=17",
    "dir[1] cdemo2 size=32 rw",
    "dir[2] cdemo1 size=16 rw",
    "dir entries=2",
    "dirpage=1 match=0",
    "cfs: done",
]) + "\n"
check("cfs exercises REU DMA and the filesystem calls end to end",
      out == screen(want), repr(out))

# --- cvol -------------------------------------------------------------------------
t = CTask(ROOT, "cvol", page=0x60, slot=1, is_com=True)
dyn = []
libhold = []


def dyn_load():
    name = bytes(t._cstr(t._rd(KPTR)))
    dyn.append((name, t.mem[KARG + 2]))
    if name == to_screen("ctime.com"):
        t._cflag(0)
        t._clobber(a=True, x=False, y=True)
        t.mpu.x = 5
        t._rts()
    else:
        t.mem[KARG] = 1
        t._cflag(1)
        t._clobber()
        t._rts()


def lib_hold():
    libhold.append(t.mpu.a)
    rts_clobber(t)


install(t, {"kDynLoad": dyn_load, "kLibHold": lib_hold})
out = t.run()
want = "\n".join([
    "cvol: loader and misc from C (tid=1)",
    "kSyscall(GETTID)=1",
    "kDynLoad ctime.com -> 5",
    "kDynLoad nosuch.com -> -2 (negative)",
    "cvol: done",
]) + "\n"
check("cvol calls kDynLoad on success and failure and releases libs",
      out == screen(want) and dyn == [(to_screen("ctime.com"), 0), (to_screen("nosuch.com"), 0)]
      and libhold == [0], "%r %r %r" % (out, dyn, libhold))

# --- cgfx -------------------------------------------------------------------------
t = CTask(ROOT, "cgfx", page=0x60, slot=1, is_com=False)
gfx_calls = []


def gfx_clear():
    gfx_calls.append(("clear", t.mpu.a))
    rts_clobber(t)


def gfx_mode():
    gfx_calls.append(("mode", t.mpu.a))
    t._clobber()
    t._cflag(0)
    t._rts()


def gfx_color():
    gfx_calls.append(("color", t.mpu.x, t.mpu.a))
    rts_clobber(t)


def gfx_fill_matrix():
    gfx_calls.append(("fill_matrix", t.mpu.a))
    rts_clobber(t)


def gfx_fill_color():
    gfx_calls.append(("fill_color", t.mpu.a))
    rts_clobber(t)


def gfx_string():
    s = bytes(t._cstr(t._rd(KPTR)))
    gfx_calls.append(("string", t._rd(KARG), t.mem[KARG + 2], dec(s), t.mpu.a))
    rts_clobber(t)


def gfx_line():
    gfx_calls.append(("line", t._rd(KARG), t.mem[KARG + 2], t._rd(KARG + 4),
                      t.mem[KARG + 6], t.mpu.a))
    rts_clobber(t)


def gfx_box(name):
    def fn():
        gfx_calls.append((name, t._rd(KARG), t.mem[KARG + 2], t._rd(KARG + 4),
                          t.mem[KARG + 6], t.mpu.a))
        rts_clobber(t)
    return fn


def gfx_circle():
    gfx_calls.append(("circle", t._rd(KARG), t.mem[KARG + 2], t.mem[KARG + 3], t.mpu.a))
    rts_clobber(t)


def gfx_ellipse():
    gfx_calls.append(("ellipse", t._rd(KARG), t.mem[KARG + 2], t.mem[KARG + 3],
                      t.mem[KARG + 4], t.mpu.a))
    rts_clobber(t)


def gfx_plot():
    x = t.mpu.x | ((t.mpu.p & 1) << 8)
    gfx_calls.append(("plot", x, t.mpu.y, t.mpu.a))
    rts_clobber(t)


def gfx_flood():
    gfx_calls.append(("flood", t._rd(KARG), t.mem[KARG + 2], t.mpu.a))
    rts_clobber(t)


def gfx_get_pixel():
    x = t.mpu.x | ((t.mpu.p & 1) << 8)
    gfx_calls.append(("getpixel", x, t.mpu.y))
    t._clobber()
    t._cflag(0)
    t.mpu.a = 0
    t._rts()


install(t, {
    "kClearBitmap": gfx_clear,
    "kSetGfxMode": gfx_mode,
    "kSetGfxColor": gfx_color,
    "kFillMatrix": gfx_fill_matrix,
    "kFillColorRam": gfx_fill_color,
    "kGfxString": gfx_string,
    "kLine": gfx_line,
    "kBox": gfx_box("box"),
    "kFillBox": gfx_box("fillbox"),
    "kCircle": gfx_circle,
    "kEllipse": gfx_ellipse,
    "kPlot": gfx_plot,
    "kFloodFill": gfx_flood,
    "kGetPixel": gfx_get_pixel,
})
out = t.run()
want_calls = [
    ("clear", 0),
    ("mode", 0),
    ("color", 0, 0),
    ("color", 1, 0),
    ("fill_matrix", 0x1E),
    ("fill_color", 3),
    ("string", 16, 8, "C GFX DEMO", 7),
    ("box", 20, 40, 100, 50, 2),
    ("fillbox", 30, 60, 30, 20, 5),
    ("line", 140, 40, 280, 170, 3),
    ("circle", 240, 100, 40, 6),
    ("ellipse", 100, 150, 50, 25, 7),
    ("plot", 300, 20, 1),
    ("flood", 35, 65, 4),
    ("getpixel", 100, 150),
    ("string", 16, 190, "PIXEL CLEAR", 2),
]
check("cgfx exercises the gfx.lib calls and prints no text",
      out == "" and gfx_calls == want_calls, "%r\n%r" % (out, gfx_calls))

# --- csid -------------------------------------------------------------------------
t = CTask(ROOT, "csid", page=0x60, slot=1, is_com=True)
sid_play = []


def sid_find():
    name = bytes(t._cstr(t._rd(KARG)))
    if name == to_screen("ringmod.mus"):
        t.mem[0x426A], t.mem[0x426B], t.mem[0x426C] = 0x00, 0x40, 0x00
        t.mem[0x426D], t.mem[0x426E] = 100, 0
        t._clobber(a=False, x=False, y=False, kptr=True, srcptr=True)
        t.mpu.a, t.mpu.x, t.mpu.y = 1, 1, 0
        t._cflag(0)
    else:
        t._cflag(1)
        t._clobber(kptr=True, srcptr=True)
    t._rts()


def sid_load():
    name, dest = bytes(t._cstr(t._rd(KARG))), t._rd(KPTR)
    if name == to_screen("ringmod.mus"):
        for i in range(4):
            t.mem[dest + i] = i
        t.mem[KARG + 2], t.mem[KARG + 3] = 100, 0
        t._clobber()
        t._cflag(0)
    else:
        t._clobber()
        t._cflag(1)
    t._rts()


def sid_call():
    sid_play.append((t.mpu.a, t._rd(KPTR), t.mem[KARG], t.mem[KARG + 1],
                     t.mem[KARG + 4], t.mem[KARG + 5], t._rd(KARG + 6)))
    t._clobber()
    t._cflag(0)
    t._rts()


install(t, {"kReuFindFile": sid_find, "kReuLoad": sid_load, "kSidPlay": sid_call})
out = t.run()
check("csid finds/loads ringmod.mus and calls kSidPlay in RAM mode",
      out == screen("csid: playing ringmod.mus via sid.lib\ncsid: done\n") and
      len(sid_play) == 1 and sid_play[0][0] == 0 and sid_play[0][2] == 1 and
      sid_play[0][3] == 1 and sid_play[0][4] == 0 and sid_play[0][5] == 0,
      "%r %r" % (out, sid_play))

# --- cipc -------------------------------------------------------------------------
t = CTask(ROOT, "cipc", page=0x60, slot=1, is_com=True)
ipc_bytes = []
ipc_blocks = []
ipc_calls = []
ipc_owner = [0xFF, 0xFF]


def ipc_post():
    ch, val, src = t.mpu.x, t.mpu.a, t._rd(KPTR)
    ipc_calls.append(("post", ch, val, src))
    if 0xE0 <= ch < 0xE8:                  # cooperative claim + code
        code = ch - 0xE0
        if code == 0 and val < 2:
            ipc_owner[val] = 1
            t._cflag(0)
        else:
            t._cflag(1)
    elif 0xE8 <= ch < 0xF0:                # release + code
        code = ch - 0xE8
        if code == 0:
            ipc_owner[0] = ipc_owner[1] = 0xFF
        t._cflag(0)
    elif 0xF0 <= ch < 0xF8:                # owner query + code
        code = ch - 0xF0
        if code == 0:
            t.mem[src] = ipc_owner[0]
            t.mem[src + 1] = ipc_owner[1]
            t._cflag(0)
        else:
            t._cflag(1)
    elif 0 <= ch < 4:
        ipc_bytes.append(val)
        t._cflag(0)
    elif 0x80 <= ch < 0x84:
        ipc_blocks.append((ch, bytes(t.mem[src + i] for i in range(val))))
        t._cflag(0)
    else:
        t._cflag(1)
    t._clobber()
    t._rts()


def ipc_pick():
    ch, dest = t.mpu.x, t._rd(KPTR)
    ipc_calls.append(("pick", ch, dest))
    if 0 <= ch < 4:
        if not ipc_bytes:
            t._cflag(1)
            t._clobber()
            t._rts()
            return
        val = ipc_bytes.pop(0)
        t._clobber()
        t._cflag(0)
        t.mpu.a = val
        t._rts()
    elif 0x80 <= ch < 0x84:
        if not ipc_blocks:
            t._cflag(1)
            t._clobber()
            t._rts()
            return
        _, data = ipc_blocks.pop(0)
        for i, b in enumerate(data):
            t.mem[dest + i] = b
        t._clobber()
        t._cflag(0)
        t.mpu.a = len(data) & 0xFF
        t._rts()
    else:
        t._cflag(1)
        t._clobber()
        t._rts()


install(t, {"kIpcPost": ipc_post, "kIpcPick": ipc_pick})
out = t.run()
want = ["cipc: ipc.lib byte and block channels from C", "claim ok"]
want += ["ch0 pick %d = %02x" % (i, 0x40 + i) for i in range(8)]
want += ["empty pick = -1", "block frame len=64 rx0=1 rx63=64", "cipc: done"]
check("cipc round-trips a byte channel and a 64-byte block channel",
      out == screen("\n".join(want) + "\n") and
      ipc_blocks == [] and ipc_bytes == [],
      repr(out))

# --- cmouse -----------------------------------------------------------------------
t = CTask(ROOT, "cmouse", page=0x60, slot=1, is_com=True)
mouse_state = {"enabled": False, "reads": 0}
mouse_calls = []


def mouse_call():
    op = t.mpu.a
    mouse_calls.append(op)
    if op == 0:                                     # READ
        if not mouse_state["enabled"]:
            t._cflag(1)
            t._clobber()
            t._rts()
            return
        mouse_state["reads"] += 1
        if mouse_state["reads"] == 1:
            vals = (100, 150, 0x02, 0xFD)
        else:
            vals = (101, 148, 0xFF, 0x04)
        for i, v in enumerate(vals):
            t.mem[KARG + i] = v
        t._clobber()
        t._cflag(0)
        t.mpu.a = 0
        t._rts()
    elif op == 1:                                   # ENABLE
        mouse_state["enabled"] = True
        t._clobber()
        t._cflag(0)
        t._rts()
    elif op == 2:                                   # DISABLE
        mouse_state["enabled"] = False
        t._clobber()
        t._cflag(0)
        t._rts()
    else:
        t._cflag(1)
        t._clobber()
        t._rts()


install(t, {"kMouseCall": mouse_call})
out = t.run()
want = "\n".join([
    "cmouse: mouse.lib from C",
    "read before enable = -1 (expect -1)",
    "read1 buttons=0 raw=100,150 d=2,-3",
    "read2 buttons=0 d=-1,4",
    "cmouse: done",
]) + "\n"
check("cmouse refuses a read before enable then reads deltas and disables",
      out == screen(want) and mouse_calls == [0, 1, 0, 0, 2],
      "%r %r" % (out, mouse_calls))

# --- cjoy -------------------------------------------------------------------------
t = CTask(ROOT, "cjoy", page=0x60, slot=1, is_com=True)
joy_calls = []


def joy_call():
    joy_calls.append((t.mpu.a, t.mpu.x))
    bits = 0x05 if t.mpu.x == 2 else 0x10
    t._clobber()
    t.mpu.a = bits
    t._cflag(0)
    t._rts()


install(t, {"kJoyCall": joy_call})
out = t.run()
want = "\n".join([
    "cjoy: joy.lib from C",
    "port 2 = 5 bits=05",
    "port 1 = 16 bits=10",
    "cjoy: done",
]) + "\n"
check("cjoy reads both joystick ports through kJoyCall",
      out == screen(want) and joy_calls == [(0, 2), (0, 1)], "%r %r" % (out, joy_calls))

# --- cspr -------------------------------------------------------------------------
t = CTask(ROOT, "cspr", page=0x60, slot=1, is_com=False, frame_clock=True)
collide_calls = []


def sprite_collide():
    collide_calls.append(True)
    t._clobber()
    t.mpu.a, t.mpu.x = 0x01, 0x02
    t._cflag(0)
    t._rts()


install(t, {"kSpriteCollide": sprite_collide})
out = t.run(limit=20000000)
positions = [c for c in t.sprite_calls if c[0] == "kSpritePos"]
check("cspr bounces two sprites for 300 frames and reads collisions",
      out == screen("cspr: sprites done - press a key\n") and len(collide_calls) == 10 and
      any(c[0] == "kSpriteSheet" for c in t.sprite_calls) and
      len(positions) == 2 + 300 * 2 and
      positions[:2] == [("kSpritePos", 0, 40, 60), ("kSpritePos", 1, 240, 140)] and
      all(24 <= x <= 280 and 60 <= y <= 190 for _, _, x, y in positions),
      "%r calls=%d pos=%d" % (out, len(t.sprite_calls), len(positions)))

# --- csprm ------------------------------------------------------------------------
t = CTask(ROOT, "csprm", page=0x60, slot=1, is_com=False, frame_clock=True)
vpos, vlook, vupdate, voff = [], [], [], []


def spr_vpos():
    x = t.mpu.a | ((t.mpu.p & 1) << 8)
    vpos.append((t.mpu.x, x, t.mpu.y))
    t._clobber()
    t._cflag(0)
    t._rts()


def spr_vlook():
    vlook.append((t.mpu.a, t.mpu.x, t.mpu.y))
    t._clobber()
    t._cflag(0)
    t._rts()


def spr_vupdate():
    vupdate.append(t._rd(KPTR))
    t._clobber()
    t._cflag(0)
    t._rts()


def spr_voff():
    voff.append(True)
    rts_clobber(t)


install(t, {
    "kSpriteVPos": spr_vpos,
    "kSpriteVLook": spr_vlook,
    "kSpriteVUpdate": spr_vupdate,
    "kSpriteVOff": spr_voff,
})
out = t.run(limit=30000000)
check("csprm drives sixteen virtual sprites for 360 frames",
      out == screen("csprm: 16 virtual sprites done - press a key\n") and
      len(vlook) == 16 and len(vpos) == 16 + 360 * 16 and
      len(vupdate) == 360 and voff == [True] and
      all(0 <= v < 16 and 24 <= x <= 280 and 60 <= y <= 190 for v, x, y in vpos) and
      all(0 <= v < 16 and 1 <= c <= 8 for v, c, i in vlook) and
      all(h == 0 for h in vupdate),
      "%r vpos=%d vlook=%d vupd=%d voff=%r" % (out, len(vpos), len(vlook), len(vupdate), voff))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
