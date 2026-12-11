"""C2 under py65: a switch that stays on the same task touches nothing.

Usage: python tests/py65/solo_switch.py [root]

Three cases, from the two shortcuts `switchTask` takes and the full path it replaces:

  * one task alive, its slice spent -- the scheduler finds itself. The whole path
    runs, so everything it saves it also restores: the per-task arrays, the ZP
    shadow in the REU and the kArg block must all come back byte for byte, and the
    every other slot must not be touched at all.
  * priority 2 with slices left -- `svSameTask`, which returns after the slice
    counter and nothing else may move.
  * two tasks, focused -> background -- the full path, where the ZP window is the
    thing to check: the outgoing task's bytes must land in ITS REU shadow and the
    incoming task's bytes must be in ZP afterwards. That is the per-task ZP
    preservation the scheduler promises, and a shared shadow or a swapped stride
    would show up as one task reading another's state.
"""
import importlib.util
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
spec = importlib.util.spec_from_file_location("mc", os.path.join(ROOT, "tools", "measure-cycles.py"))
mc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mc)

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = mc.load_symbols(os.path.join(ROOT, "build", "main.sym"))
fails = 0
ZP_BASE = 0x02
ZP_LEN = 4


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


def tick(m, sp=0xFF):
    """Run switchTask as the timer leaves the stack: flags, A, X, Y, then the return
    address into irqResume."""
    mpu = m.mpu
    mpu.sp = sp
    for b in (0x12, 0x34, 0x20, 0, 0, 0):
        m.push(b)
    ret = sym["irqResume"] - 1
    m.push(ret >> 8)
    m.push(ret & 0xFF)
    return m.run(sym["switchTask"], sp=mpu.sp, until=sym["irqResume"])


def snapshot(m):
    """The state a switch must leave alone: the per-task arrays, kArg and the REU
    shadow of every slot."""
    S = sym
    out = {}
    for name in ("savedSP", "taskZpLen", "taskZpBase", "taskZpReuLo", "taskZpReuHi",
                 "taskGfxReuLo", "taskGfxReuHi", "taskGfxReuBank", "taskState",
                 "taskPriority", "taskSliceLeft", "taskParent", "taskThreadNameReuHi",
                 "taskKeyWait"):
        out[name] = bytes(m.mem[S[name] + i] for i in range(m.slots()))
    out["kArg"] = bytes(m.mem[0x4000 + i] for i in range(8))
    out["reu"] = bytes(m.reu[:m.slots() * 256])        # every slot's shadow block
    return out


def diff(a, b):
    return [k for k in a if a[k] != b[k]]


def boot(alive, prio=1, zp_len=ZP_LEN):
    m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    mc.task_state(m, alive=alive, zp_len=zp_len, prio=prio)
    return m


# ---------------------------------------------------------------- the task stays: nothing moves
m = boot(alive=1)
before = snapshot(m)
cycles = tick(m)
after = snapshot(m)
check("one task alive: the scheduler stays on it (curTask 1)", m.mem[0xFD] == 1, "curTask %d" % m.mem[0xFD])
check("  ...and every per-task array, kArg and the whole REU shadow are unchanged",
      diff(before, after) == [], "changed: %s" % diff(before, after))
check("  ...in %d cycles" % cycles, cycles > 0)

# ---------------------------------------------------------------- svSameTask: only the slice moves
m = boot(alive=1, prio=2)
# priority 2 gives 2 slices on entry (task_state sets taskSliceLeft = prio); spend one
m.poke(sym["taskSliceLeft"] + 1, 2)
before = snapshot(m)
cycles = tick(m)
after = snapshot(m)
check("priority 2 with slices left: the scheduler stays on the task", m.mem[0xFD] == 1)
check("  ...only taskSliceLeft changed (2 -> 1)",
      diff(before, after) == ["taskSliceLeft"] and m.mem[sym["taskSliceLeft"] + 1] == 1,
      "changed: %s, slice %d" % (diff(before, after), m.mem[sym["taskSliceLeft"] + 1]))
check("  ...and no DMA ran at all (%d cycles, no transfer to save or restore)" % cycles,
      m.dmas == 0, "%d DMAs" % m.dmas)

# ---------------------------------------------------------------- two tasks: the ZP window moves both ways
A, B = 1, 2
a_zp = [0xAA, 0xBB, 0xCC, 0xDD]
b_zp = [0x11, 0x22, 0x33, 0x44]
m = boot(alive=2)
m.poke(ZP_BASE, *a_zp)                                  # task A's window
# zpDma copies to bank 0 at the slot's own 16-bit shadow address (REU addr hi:lo),
# not to a 24-bit address: every slot's shadow sits in one bank, a page each.
a_shadow = (m.mem[sym["taskZpReuHi"] + A] << 8) | m.mem[sym["taskZpReuLo"] + A]
b_shadow = (m.mem[sym["taskZpReuHi"] + B] << 8) | m.mem[sym["taskZpReuLo"] + B]
m.reu[b_shadow:b_shadow + ZP_LEN] = bytes(b_zp)         # what task B was using
tick(m)
check("two tasks: the scheduler moved to B", m.mem[0xFD] == B, "curTask %d" % m.mem[0xFD])
check("  ...A's ZP window landed in A's own REU shadow",
      bytes(m.reu[a_shadow:a_shadow + ZP_LEN]) == bytes(a_zp),
      str(list(m.reu[a_shadow:a_shadow + ZP_LEN])))
check("  ...and B's window is now in ZP",
      [m.mem[ZP_BASE + i] for i in range(ZP_LEN)] == b_zp,
      str([m.mem[ZP_BASE + i] for i in range(ZP_LEN)]))
check("  ...the two shadows do not overlap", a_shadow != b_shadow,
      "A $%06X, B $%06X" % (a_shadow, b_shadow))

# switching back restores A's window exactly
a_zp2 = [0x5A, 0x6B, 0x7C, 0x8D]
b_shadow_now = b_shadow
m.reu[a_shadow:a_shadow + ZP_LEN] = bytes(a_zp2)        # (as if A had run since)
m.poke(sym["kbFocus"], A)                               # curTask is B: it must not be
m.poke(sym["taskSliceLeft"] + B, 1)                     #   the focus owner, slice spent
tick(m)
check("switching back to A reloads A's window", m.mem[0xFD] == A, "curTask %d" % m.mem[0xFD])
check("  ...byte for byte", [m.mem[ZP_BASE + i] for i in range(ZP_LEN)] == a_zp2,
      str([m.mem[ZP_BASE + i] for i in range(ZP_LEN)]))
check("  ...and B's window went back to B's shadow",
      bytes(m.reu[b_shadow_now:b_shadow_now + ZP_LEN]) == bytes(b_zp),
      str(list(m.reu[b_shadow_now:b_shadow_now + ZP_LEN])))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
