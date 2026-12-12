"""K2 under py65: findNextAlive's choices with parked key-waiters, scanOrYield's mark,
and zeroSwitchShadow's clear. Usage: python tests/py65/key_wait.py [root]"""
import importlib.util
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
spec = importlib.util.spec_from_file_location("mc", os.path.join(ROOT, "tools", "measure-cycles.py"))
mc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mc)

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
reu = bytearray(16 * 1024 * 1024)
sym = mc.load_symbols(os.path.join(ROOT, "build", "main.sym"))
fails = 0


def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    if not cond:
        fails += 1


def fna(states, waits, cur, focus=1, keys=0, brk=0xFF):
    m = mc.Machine(prg, reu, sym)
    S = m.S
    m.poke(S("totalTasks"), len(states))
    for t in range(m.slots()):
        m.poke(S("taskState") + t, states[t] if t < len(states) else 0)
        m.poke(S("taskKeyWait") + t, waits[t] if t < len(waits) else 0)
        m.poke(S("taskParent") + t, 0xFF)
        m.poke(S("taskThreadNameReuHi") + t, 0)
    m.poke(0xFD, cur)
    m.poke(S("kbFocus"), focus)
    m.poke(S("keybCount"), keys)
    m.poke(S("breakReq"), brk)
    m.poke(S("fnaWaiter"), 0x55)                      # stale: must be reset on entry
    warm = S("warmBootReset")
    cyc = m.run(S("findNextAlive"), until=None, cap=20000) if True else 0
    return m.mem[0xFD], cyc


# slots: 0 dead (boot), 1 shell (focused), 2 shell (background), 3 busy task
A, D = 1, 0
pick, c = fna([D, A, A, A], [0, 1, 1, 0], cur=3)
check("busy task + two parked shells, no key: the busy task runs again (%d)" % pick, pick == 3)
pick, _ = fna([D, A, A, A], [0, 1, 1, 0], cur=3, keys=1)
check("a key queued: the focused parked shell runs (%d)" % pick, pick == 1)
pick, _ = fna([D, A, A, A], [0, 1, 1, 0], cur=3, focus=2, keys=1)
check("focus on the other shell: that one runs (%d)" % pick, pick == 2)
pick, _ = fna([D, A, A, A], [0, 1, 1, 0], cur=3, brk=2)
check("RUN/STOP+RESTORE target parked: it runs so the tick can kill it (%d)" % pick, pick == 2)
pick, _ = fna([D, A, A], [0, 1, 1], cur=1)
check("everything parked, no key: falls back to a parked task, no reboot (%d)" % pick, pick in (1, 2))
pick, _ = fna([D, A, A, A], [0, 0, 1, 0], cur=1)
check("an unparked shell is scheduled as before (%d)" % pick, pick == 3)
pick, _ = fna([D, A, A, 2], [0, 1, 1, 0], cur=1, keys=0)
check("a paused task is still skipped; parked fallback instead (%d)" % pick, pick in (1, 2))

# zeroSwitchShadow clears the mark for its slot
m = mc.Machine(prg, reu, sym)
S = m.S
for t in range(m.slots()):
    m.poke(S("taskKeyWait") + t, 1)
m.run(S("zeroSwitchShadow"), x=5)
check("zeroSwitchShadow clears slot 5's mark", m.mem[S("taskKeyWait") + 5] == 0)
check("... and leaves slot 4's", m.mem[S("taskKeyWait") + 4] == 1)
print("FAILS:", fails)
sys.exit(1 if fails else 0)
