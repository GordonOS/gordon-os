"""py65: dlSelfEvictedExit parks the loader error for the cold-restarted caller.

When a load evicts the caller and then fails, dlRestore rebuilds the caller's
TCB and zeroes its buffer, destroying kArg. dlSelfEvictedExit must copy kArg
and curTask into dlPendingErr/dlPendingSlot before dlRestore, so the shell's
cold-restart path can print the normal error message instead of failing
silently. Checked with an error code (12, instance heap full) and task slot 3.

Usage: python tests/py65/loader_pending_error.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import py65kernel as pk  # noqa: E402

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = pk.load_symbols(os.path.join(ROOT, "build", "main.sym"))
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def exit_case(err, slot, want_err, want_slot):
    m = pk.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    S = m.S
    m.poke(S("dlPendingErr"), 0)
    m.poke(S("dlPendingSlot"), 0xFF)
    for dyn in range(8):
        m.poke(S("dynTaskId") + dyn, 0xFF)
        m.poke(S("dynTaskFlags") + dyn, 0)
    m.poke(S("kbFocus"), 1)               # no focus hand-back on an empty restore
    m.poke(0xFD, slot)                    # curTask
    m.poke(S("kArg"), err)
    m.run(S("dlSelfEvictedExit"), until=S("reschedule"), cap=300000)
    return m.mem[S("dlPendingErr")], m.mem[S("dlPendingSlot")]


err, slot = exit_case(12, 3, 12, 3)
check("dlSelfEvictedExit parks error 12 for task slot 3 before restoring",
      (err, slot) == (12, 3), "dlPendingErr=%d dlPendingSlot=%d" % (err, slot))

err, slot = exit_case(4, 2, 4, 2)
check("dlSelfEvictedExit parks error 4 for another caller slot",
      (err, slot) == (4, 2), "dlPendingErr=%d dlPendingSlot=%d" % (err, slot))

# The addresses are published to tasks: shell reads them from kernel-data.inc,
# and the layout gate checks the constants against these symbols.
check("pending error variables are published labels",
      "dlPendingErr" in sym and "dlPendingSlot" in sym,
      "err=$%04X slot=$%04X" % (sym.get("dlPendingErr", 0), sym.get("dlPendingSlot", 0)))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
