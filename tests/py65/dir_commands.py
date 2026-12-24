"""py65: mkdir/rmdir/cd/pwd command tasks with trapped dir.lib entries."""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from py65c import CTask, KARG, KPTR  # noqa: E402
from py65prolog import to_screen  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def dec(b):
    return "".join(chr(x + 96) if 1 <= x <= 26 else chr(x) for x in b)


def run(name, args, code=None, slot=0, log=None):
    t = CTask(ROOT, name, page=0x60, slot=1, is_com=True, args=args)
    t.mem[0x4268] = 0xA5             # reuFsEnabled
    log = log if log is not None else []

    def add(op):
        def trap():
            log.append((op, dec(bytes(t.mem[t._rd(KARG):t._rd(KARG) + 24]).split(b"\0")[0])))
            if code is None:
                t.mem[KARG + 2] = slot & 0xFF
                t.mem[KARG + 3] = slot >> 8
                t._cflag(0)
            else:
                t.mem[KARG + 6] = code
                t._cflag(1)
            t._clobber(a=True, x=True, y=True, kptr=True)
            t._rts()
        return trap

    for op, key in (("mkdir", "kDirMkdir"), ("rmdir", "kDirRmdir"),
                    ("cd", "kDirSetCwd"), ("pwd", "kDirGetCwd")):
        t.traps[t.jt[key]] = add(op)
    t.run()
    return t, log


log = []
t, log = run("mkdir", "foo", slot=7, log=log)
check("mkdir calls kDirMkdir with the parsed path", log == [("mkdir", "foo")], log)
check("mkdir prints created", "created" in t.text(), t.text())

for code, text in ((2, "? exists"), (1, "? not found"), (5, "? dir full"), (0, "? bad path")):
    t, _ = run("mkdir", "foo", code=code)
    check("mkdir code %d prints %r" % (code, text), text in t.text(), t.text())

t, log = run("mkdir", "   ")
check("mkdir rejects empty args without a call", not log and "? bad path" in t.text(), t.text())

log = []
t, log = run("rmdir", "sub", slot=8, log=log)
check("rmdir calls kDirRmdir and prints removed", log == [("rmdir", "sub")] and "removed" in t.text(), t.text())
for code, text in ((3, "? not empty"), (4, "? in use"), (1, "? not found"), (0, "? bad path")):
    t, _ = run("rmdir", "sub", code=code)
    check("rmdir code %d prints %r" % (code, text), text in t.text(), t.text())

log = []
t, log = run("cd", "/music", slot=3, log=log)
check("cd calls kDirSetCwd with the path", log == [("cd", "/music")], log)
check("cd is quiet on success", t.text().strip() == "", repr(t.text()))
check("cd stores the new cwd in the parent shell slot",
      t.mem[0x0F72] == (3 & 0xFF) and t.mem[0x176F] == (3 >> 8),
      "lo=%02X hi=%02X" % (t.mem[0x0F72], t.mem[0x176F]))
t, _ = run("cd", "missing", code=1)
check("cd not found prints ? not found", "? not found" in t.text(), t.text())

# pwd
t = CTask(ROOT, "pwd", page=0x60, slot=1, is_com=True)

def getcwd():
    t.mem[KARG + 2] = 12
    t.mem[KARG + 3] = 0
    t._cflag(0)
    t._clobber(a=True, x=True, y=True)
    t._rts()

tree = {12: ("sub", 3), 3: ("music", 0)}
def direntry():
    slot_num = (t.mpu.x << 8) | t.mpu.a
    name, parent = tree[slot_num]
    t._put_bytes(t._rd(KPTR), to_screen(name) + b"\0")
    t.mem[KARG] = 0
    t.mem[KARG + 1] = 0
    t.mem[KARG + 2] = 0x10
    t.mem[KARG + 6] = parent & 0xFF
    t.mem[KARG + 7] = parent >> 8
    t._cflag(0)
    t._clobber(a=True, x=True, y=True, kptr=True)
    t._rts()

t.traps[t.jt["kDirGetCwd"]] = getcwd
t.traps[t.jt["kReuDirEntry"]] = direntry
t.run()
check("pwd prints /music/sub", "/music/sub" in t.text(), repr(t.text()))

def run_pwd(tree, start):
    tp = CTask(ROOT, "pwd", page=0x60, slot=1, is_com=True)
    def gc():
        tp.mem[KARG + 2] = start & 0xFF
        tp.mem[KARG + 3] = start >> 8
        tp._cflag(0)
        tp._clobber(a=True, x=True, y=True)
        tp._rts()
    def de():
        sn = (tp.mpu.x << 8) | tp.mpu.a
        name, parent = tree[sn]
        tp._put_bytes(tp._rd(KPTR), to_screen(name) + b"\0")
        tp.mem[KARG] = 0; tp.mem[KARG + 1] = 0; tp.mem[KARG + 2] = 0x10
        tp.mem[KARG + 6] = parent & 0xFF; tp.mem[KARG + 7] = parent >> 8
        tp._cflag(0)
        tp._clobber(a=True, x=True, y=True, kptr=True)
        tp._rts()
    tp.traps[tp.jt["kDirGetCwd"]] = gc
    tp.traps[tp.jt["kReuDirEntry"]] = de
    tp.run()
    return tp.text()

deep = {}
parent = 0
for i, name in enumerate("abcdef", 1):
    slot = 20 + i
    deep[slot] = (name, parent)
    parent = slot
text = run_pwd(deep, parent)
check("pwd walks more than five components from root", "/a/b/c/d/e/f" in text, repr(text))

too_deep = {}
parent = 0
for i in range(1, 17):
    slot = 100 + i
    too_deep[slot] = ("d", parent)
    parent = slot
text = run_pwd(too_deep, parent)
check("pwd reports overflow instead of a false path",
      "? path too long" in text and "/d/d/d" not in text, repr(text))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
