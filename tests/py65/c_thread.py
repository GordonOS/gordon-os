"""py65: the C thread runtime on the built cthread.com.

The demo spawns two C workers with gos_thread_spawn, waits for both with
gos_thread_join (yielding while they run), spawns a spinning worker and stops
it with gos_thread_kill, then exercises gos_thread_spawn_arg/
gos_thread_self, the semaphore wrappers over syscalls 10/11, and their
out-of-range guards.  Each thread child has its own task slot, ZP window and
128-byte C software stack, and shares the task's code and globals.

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
    "cthread: sums 55 15 j0 (want 55 15 0)",
    "cthread: killed after 1 ticks",
    "cthread: arg 7 self 0 h 0 r 128",
    "cthread: main self -1 (want -1)",
    "cthread: sem 1 (want 1)",
    "cthread: done",
]
for page in (0x60, 0x70):
    t = CTask(ROOT, "cthread", page=page, is_com=True)
    lines = [line.strip() for line in t.run().splitlines() if line.strip()]
    check("cthread at page $%02X spawns, joins and kills its C threads" % page,
          lines == want, repr(lines))
    children = [c for c in t.ctxs if not c.is_parent]
    check("cthread at page $%02X created five separate thread slots" % page,
          len(children) == 5 and len({c.slot for c in children}) == 5 and
          all(c.slot != t.slot for c in children),
          [c.slot for c in children])
    check("cthread at page $%02X left every child dead after join/kill" % page,
          all(not c.alive for c in children) and t.exited)
    check("cthread at page $%02X used SYS_THREADSPAWN, SYS_KILL and SYS_YIELD" % page,
          t.calls.count(("syscall", 12)) == 5 and
          t.calls.count(("syscall", 2)) == 5 and
          t.calls.count(("syscall", 3)) >= 20, t.calls)
    check("cthread at page $%02X used SYS_GETTID and the semaphore syscalls" % page,
          t.calls.count(("syscall", 7)) == 8 and
          t.calls.count(("syscall", 10)) == 3 and
          t.calls.count(("syscall", 11)) == 2, t.calls)
    check("cthread at page $%02X gave each child a separate software stack" % page,
          all(isinstance(c.stack, (bytes, bytearray)) and len(c.stack) == 256
              for c in children))
    check("cthread at page $%02X left the semaphore counts and guards right" % page,
          list(t.mem[0xE120:0xE124]) == [0, 0, 1, 0] and
          t.mem[0xE124] == 0 and t.mem[0xE125] == t.slot and
          t.mem[0xE126] == 0xFF and t.mem[0xE127] == 0,
          (list(t.mem[0xE120:0xE128]), t.slot))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
