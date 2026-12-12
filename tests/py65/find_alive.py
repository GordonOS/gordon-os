"""C2 under py65: findNextAlive's gates -- which slots it will schedule.

Usage: python tests/py65/find_alive.py [root]

`findNextAlive` is the single scheduling decision in the kernel, so every state that
means "do not run this one" has to be tested there. Two of them are easy to get
wrong and invisible until something crashes:

  * `TA_SWAPPED` -- the task's code pages have gone back to the pool. Scheduling it
    runs whatever landed there next.
  * `childGate` -- a THREAD child has no dyn entry and runs its PARENT's pages, so
    once the parent has died or been evicted those pages are somebody else's. The
    gate holds such a child, while a `kDynLoad`ed child (which owns its pages) keeps
    running when its spawner dies. A paused or sleeping parent must NOT freeze its
    children -- the thread/ipc demos park the parent in SYS_SLEEP while the children
    work.

Each case below fixes the slots and reads back curTask, the slot the scheduler chose.
Slot 1 is always a plain ALIVE task and curTask, so a round robin that starts at slot
2 either takes slot 2 or falls back to 1: "took 2" means runnable, "stayed 1" means
held or skipped, and the two are not confusable.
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

TA_DEAD, TA_ALIVE, TA_PAUSED, TA_SLEEPING, TA_SWAPPED = 0, 1, 2, 3, 4
SWAPPED_PARENT = 3                       # a slot number, used by the SWAPPED-parent case


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


def pick(states, parents=None, thread=None, cur=1, total=None):
    """Run findNextAlive over the given slots; returns the slot it chose."""
    m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    S = sym
    total = total if total is not None else len(states)
    for slot in range(total):
        state = states[slot] if slot < len(states) else TA_DEAD
        parent = parents[slot] if parents and slot < len(parents) else 0xFF
        is_thread = 1 if (thread and slot < len(thread) and thread[slot]) else 0
        m.poke(S["taskState"] + slot, state)
        m.poke(S["taskParent"] + slot, parent)
        m.poke(S["taskThreadNameReuHi"] + slot, is_thread)
        m.poke(S["taskKeyWait"] + slot, 0)
        m.poke(S["taskPriority"] + slot, 1)
    m.poke(0xFD, cur)                                # curTask
    m.poke(S["totalTasks"], total)
    m.poke(S["kbFocus"], 1)
    m.poke(S["keybCount"], 0)
    m.poke(S["breakReq"], 0xFF)
    m.poke(S["fnaWaiter"], 0xFF)
    m.run(S["findNextAlive"])
    return m.mem[0xFD]


# ---- a plain task is scheduled, and the round robin starts after curTask
check("round robin: from slot 1 with 1 and 2 alive, the next is slot 2",
      pick([TA_DEAD, TA_ALIVE, TA_ALIVE]) == 2, str(pick([TA_DEAD, TA_ALIVE, TA_ALIVE])))

# ---- the states that mean "skip"
check("a PAUSED task is skipped", pick([TA_DEAD, TA_ALIVE, TA_PAUSED]) == 1)
check("a SLEEPING task is skipped", pick([TA_DEAD, TA_ALIVE, TA_SLEEPING]) == 1)
check("a DEAD slot is skipped", pick([TA_DEAD, TA_ALIVE, TA_DEAD]) == 1)
check("a SWAPPED task is skipped -- its pages belong to the pool", 
      pick([TA_DEAD, TA_ALIVE, TA_SWAPPED]) == 1)

# ---- a thread child runs while its parent does
check("a thread child of an ALIVE parent runs",
      pick([TA_DEAD, TA_ALIVE, TA_ALIVE], parents=[0xFF, 1, 1], thread=[0, 0, 1]) == 2)
check("a thread child of a SLEEPING parent still runs (the ipc demos rely on it)",
      pick([TA_DEAD, TA_SLEEPING, TA_ALIVE], parents=[0xFF, 0xFF, 1], thread=[0, 0, 1]) == 2)
check("a thread child of a PAUSED parent still runs",
      pick([TA_DEAD, TA_PAUSED, TA_ALIVE], parents=[0xFF, 0xFF, 1], thread=[0, 0, 1]) == 2)

# ---- the holds childGate exists for
check("a thread child whose parent is DEAD is held (its pages are freed)",
      pick([TA_DEAD, TA_ALIVE, TA_ALIVE], parents=[0xFF, 0xFF, 0], thread=[0, 0, 1]) == 1)
check("a thread child whose parent is SWAPPED is held",
      pick([TA_DEAD, TA_ALIVE, TA_ALIVE, TA_SWAPPED],
           parents=[0xFF, 0xFF, SWAPPED_PARENT, 0xFF], thread=[0, 0, 1, 0], total=4) == 1)
check("a thread child with parent $FF is held -- the slot was recycled",
      pick([TA_DEAD, TA_ALIVE, TA_ALIVE], parents=[0xFF, 0xFF, 0xFF], thread=[0, 0, 1]) == 1)
check("a thread child with parent $FE is held -- the kill cascade already has it",
      pick([TA_DEAD, TA_ALIVE, TA_ALIVE], parents=[0xFF, 0xFF, 0xFE], thread=[0, 0, 1]) == 1)

# ---- but a kDynLoad'ed child owns its pages: it runs whatever its spawner did
check("a kDynLoad'ed child of a DEAD spawner still runs",
      pick([TA_DEAD, TA_ALIVE, TA_ALIVE], parents=[0xFF, 0xFF, 0], thread=[0, 0, 0]) == 2)

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
