"""py65: dlEvict stress against the built kernel -- multiple victims, libraries,
program-RAM and malloc blocks, pinned/sleeping/self skips, and pool accounting.

Usage: python tests/py65/eviction_stress.py [root]
"""
import importlib.util
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
spec = importlib.util.spec_from_file_location("mc", os.path.join(ROOT, "tools", "measure-cycles.py"))
mc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mc)

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = mc.load_symbols(os.path.join(ROOT, "build", "main.sym"))
TA_ALIVE, TA_SLEEPING, TA_SWAPPED = 1, 3, 4
DYN_SWAPPED = 0x80
NOT_EVICTABLE = 0x40
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def used(m, S):
    out = set()
    for p in range(115):
        if m.mem[S["poolBitmap"] + (p >> 3)] & (1 << (p & 7)):
            out.add(p)
    return out


def boot(alive=4):
    m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    S = m.sym
    mc.task_state(m, alive=alive)
    for i in range(15):
        m.poke(S["poolBitmap"] + i, 0)
    for slot in range(8):
        m.poke(S["dynTaskId"] + slot, 0xFF)
        m.poke(S["dynTaskFlags"] + slot, 0)
        m.poke(S["dynTaskResidency"] + slot, 0xFF)
        m.poke(S["dynTaskRamPages"] + slot, 0)
        m.poke(S["dynTaskRamStartPage"] + slot, 0xFF)
        m.poke(S["dynTaskLibMaskLo"] + slot, 0)
        m.poke(S["dynTaskLibMaskHi"] + slot, 0)
    for i in range(15):
        m.poke(S["libStartPage"] + i, 0xFF)
        m.poke(S["libPages"] + i, 0)
        m.poke(S["libRefCount"] + i, 0)
    for i in range(8):
        m.poke(S["mallocOwner"] + i, 0xFF)
        m.poke(S["mallocStartPage"] + i, 0)
        m.poke(S["mallocPages"] + i, 0)
        m.poke(S["mallocSwapped"] + i, 0)
    m.poke(S["mallocCount"], 0)
    m.poke(S["dlNoSelfEvict"], 0)
    return m, S


def mark(m, S, start, pages):
    for p in range(start, start + pages):
        a = S["poolBitmap"] + (p >> 3)
        m.poke(a, m.mem[a] | (1 << (p & 7)))


def add_task(m, S, slot, task_id, start, pages, state=TA_ALIVE):
    m.poke(S["dynTaskId"] + slot, task_id)
    m.poke(S["dynTaskStartPage"] + slot, start)
    m.poke(S["dynTaskPageCount"] + slot, pages)
    m.poke(S["taskState"] + task_id, state)
    mark(m, S, start, pages)


def add_lib(m, S, lib, start, pages, refs=1):
    m.poke(S["libStartPage"] + lib, start)
    m.poke(S["libPages"] + lib, pages)
    m.poke(S["libRefCount"] + lib, refs)
    mark(m, S, start, pages)


def evict(m, S):
    m.run(S["dlEvict"], cap=300000)
    return bool(m.mpu.p & 1)


# --- one victim with code, program RAM, library and malloc block -------------
m, S = boot()
add_task(m, S, 0, 2, 0, 16)
m.poke(S["dynTaskRamStartPage"], 20)
m.poke(S["dynTaskRamPages"], 8)
mark(m, S, 20, 8)
m.poke(S["dynTaskLibMaskLo"], 1)             # LIB_TIME
add_lib(m, S, 0, 30, 2)
m.poke(S["mallocOwner"], 2)
m.poke(S["mallocStartPage"], 40)
m.poke(S["mallocPages"], 3)
m.poke(S["mallocCount"], 1)
mark(m, S, 40, 3)
before = used(m, S)
check("fixture marks exactly the victim's code, RAM, library and malloc pages",
      before == set(range(0, 16)) | set(range(20, 28)) | {30, 31} | set(range(40, 43)),
      sorted(before))
check("dlEvict chooses the task and succeeds", not evict(m, S))
check("evicted task is SWAPPED, RAM is marked swapped, library and malloc released",
      m.mem[S["taskState"] + 2] == TA_SWAPPED and
      (m.mem[S["dynTaskFlags"]] & DYN_SWAPPED) != 0 and
      m.mem[S["dynTaskRamStartPage"]] == 0xFF and
      m.mem[S["libStartPage"]] == 0xFF and m.mem[S["libPages"]] == 0 and
      m.mem[S["libRefCount"]] == 0 and
      m.mem[S["mallocSwapped"]] == 1 and m.mem[S["mallocStartPage"]] == 0,
      "state=%d flags=%02X ram=%02X lib=%02X/%d/%d malloc=%d/%d"
      % (m.mem[S["taskState"] + 2], m.mem[S["dynTaskFlags"]],
         m.mem[S["dynTaskRamStartPage"]], m.mem[S["libStartPage"]],
         m.mem[S["libPages"]], m.mem[S["libRefCount"]],
         m.mem[S["mallocSwapped"]], m.mem[S["mallocStartPage"]]))
check("every page the victim owned is back in the pool",
      used(m, S) == set(), sorted(used(m, S)))
check("a second dlEvict finds no eligible victim and changes nothing",
      evict(m, S) and used(m, S) == set() and
      m.mem[S["taskState"] + 2] == TA_SWAPPED)

# --- multiple victims: largest first, shared library refcount, all pages back ---
m, S = boot(alive=4)
add_task(m, S, 0, 2, 0, 10)
m.poke(S["dynTaskLibMaskLo"], 1)
add_lib(m, S, 0, 50, 2, refs=2)              # shared by tasks 2 and 3
add_task(m, S, 1, 3, 10, 14)
m.poke(S["dynTaskLibMaskLo"] + 1, 1)
check("first dlEvict takes the larger task 3 (14 pages) and keeps the shared lib",
      not evict(m, S) and m.mem[S["taskState"] + 3] == TA_SWAPPED and
      m.mem[S["taskState"] + 2] == TA_ALIVE and
      m.mem[S["libRefCount"]] == 1 and m.mem[S["libStartPage"]] == 50 and
      used(m, S) == set(range(0, 10)) | {50, 51},
      "used=%r refs=%d" % (sorted(used(m, S)), m.mem[S["libRefCount"]]))
check("second dlEvict takes task 2, frees the shared library and leaves no pages",
      not evict(m, S) and m.mem[S["taskState"] + 2] == TA_SWAPPED and
      m.mem[S["libRefCount"]] == 0 and m.mem[S["libStartPage"]] == 0xFF and
      used(m, S) == set(), "used=%r" % sorted(used(m, S)))
check("third dlEvict has no victim", evict(m, S) and used(m, S) == set())

# --- pinned, sleeping and self are not victimized ----------------------------
m, S = boot(alive=2)
add_task(m, S, 0, 2, 0, 12)
m.poke(S["dynTaskFlags"], NOT_EVICTABLE)
check("a NOT_EVICTABLE task is skipped with its pages intact",
      evict(m, S) and used(m, S) == set(range(0, 12)) and
      m.mem[S["taskState"] + 2] == TA_ALIVE)

m, S = boot(alive=2)
add_task(m, S, 0, 2, 0, 12, state=TA_SLEEPING)
check("a SLEEPING task is skipped with its pages intact",
      evict(m, S) and used(m, S) == set(range(0, 12)) and
      m.mem[S["taskState"] + 2] == TA_SLEEPING)

m, S = boot(alive=2)
add_task(m, S, 0, 2, 0, 12)
m.poke(0xFD, 2)                              # curTask = the victim id
m.poke(S["dlNoSelfEvict"], 1)
check("the caller is skipped when dlNoSelfEvict is set",
      evict(m, S) and used(m, S) == set(range(0, 12)) and
      m.mem[S["taskState"] + 2] == TA_ALIVE)

print("FAILS:", fails)
sys.exit(1 if fails else 0)
