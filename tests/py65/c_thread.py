"""py65: the C thread runtime on the built cthread.com.

The demo spawns two C workers with gos_thread_spawn, waits for both with
gos_thread_join (yielding while they run), then spawns a third worker that
spins and stops it with gos_thread_kill.  Each thread child has its own task
slot, ZP window and 128-byte C software stack, and shares the task's code and
globals.

Usage: python tests/py65/c_thread.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65c import CTask  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


want = [
    "cthread: two C workers",
    "cthread: sums 55 15 (want 55 15)",
    "cthread: killed after 1 ticks",
    "cthread: done",
]
for page in (0x60, 0x70):
    t = CTask(ROOT, "cthread", page=page, is_com=True)
    lines = [line.strip() for line in t.run().splitlines() if line.strip()]
    check("cthread at page $%02X spawns, joins and kills its C threads" % page,
          lines == want, repr(lines))
    children = [c for c in t.ctxs if not c.is_parent]
    check("cthread at page $%02X created three separate thread slots" % page,
          len(children) == 3 and len({c.slot for c in children}) == 3 and
          all(c.slot != t.slot for c in children),
          [c.slot for c in children])
    check("cthread at page $%02X left every child dead after join/kill" % page,
          all(not c.alive for c in children) and t.exited)
    check("cthread at page $%02X used SYS_THREADSPAWN, SYS_KILL and SYS_YIELD" % page,
          t.calls.count(("syscall", 12)) == 3 and
          t.calls.count(("syscall", 2)) == 3 and
          t.calls.count(("syscall", 3)) >= 18, t.calls)
    check("cthread at page $%02X gave each child a separate software stack" % page,
          all(isinstance(c.stack, (bytes, bytearray)) and len(c.stack) == 256
              for c in children))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
