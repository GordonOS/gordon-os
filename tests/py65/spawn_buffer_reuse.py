"""py65: spawnCore hands a zero-data-size slot's old buffer back to the free-list.

Reproduces the reported run grchess -> quit -> run gortris -> quit -> run grchess
failure at the allocator level. The shell holds the first 255-byte buffer; a
255-byte task (grchess) takes the remaining 255 of the 704-byte heap, leaving
194 bytes. A dataSize 0 task (gortris) spawning into that slot used to clear its
data record and orphan the 255-byte buffer, so the next 255-byte spawn found no
fits and failed with instance heap full.

Usage: python tests/py65/spawn_buffer_reuse.py [root]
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


m = pk.Machine(prg, bytearray(16 * 1024 * 1024), sym)
pk.task_state(m, alive=1, total=2)
S = m.S


def spawn(ds):
    m.poke(0xF3, 0x00); m.poke(0xF4, 0x50)          # taskNamePtr
    m.poke(0xF7, 0x00); m.poke(0xF8, 0x50)          # spawnPtr
    m.poke(S("kArg") + 1, ds)
    m.poke(S("kArg") + 6, 0); m.poke(S("kArg") + 7, 0)
    m.run(S("spawnCore"), cap=500000)
    return (m.mpu.p & 1), m.mem[S("kArg")], m.mpu.x


def slot(x):
    return (m.mem[S("taskState") + x], m.mem[S("taskDataSize") + x],
            m.mem[S("taskDataPtrLo") + x] | (m.mem[S("taskDataPtrHi") + x] << 8))


def free_list():
    return [(m.mem[S("freeListSize") + i],
             m.mem[S("freeListLo") + i] | (m.mem[S("freeListHi") + i] << 8))
            for i in range(4)]


def heap():
    return m.mem[S("dataHeap")] | (m.mem[S("dataHeap") + 1] << 8)


# Shell (slot 1) already holds the first 255-byte buffer at $1D40; the heap
# pointer is $1E3F, leaving $2000 - $1E3F = 449 bytes.
m.poke(S("taskDataSize") + 1, 255)
m.poke(S("taskDataPtrLo") + 1, 0x40)
m.poke(S("taskDataPtrHi") + 1, 0x1D)
m.poke(S("dataHeap"), 0x3F)
m.poke(S("dataHeap") + 1, 0x1E)

carry, err, x = spawn(255)
check("first 255-byte spawn (grchess) takes slot 2 and fresh heap at $1E3F",
      not carry and x == 2 and slot(2) == (1, 255, 0x1E3F) and heap() == 0x1F3E,
      "carry=%d err=%d x=%d slot=%r heap=$%04X" % (carry, err, x, slot(2), heap()))

m.poke(S("taskState") + 2, 0)                        # grchess exits
before = heap()
carry, err, x = spawn(0)
check("zero-data spawn (gortris) into slot 2 returns its 255-byte buffer to the free-list",
      not carry and x == 2 and slot(2) == (1, 0, 0) and heap() == before and
      (255, 0x1E3F) in free_list(),
      "carry=%d err=%d x=%d slot=%r heap=$%04X free=%r"
      % (carry, err, x, slot(2), heap(), free_list()))

m.poke(S("taskState") + 2, 0)                        # gortris exits
carry, err, x = spawn(255)
check("second 255-byte spawn (grchess) reuses the returned buffer, no heap growth",
      not carry and x == 2 and slot(2) == (1, 255, 0x1E3F) and heap() == before,
      "carry=%d err=%d x=%d slot=%r heap=$%04X free=%r"
      % (carry, err, x, slot(2), heap(), free_list()))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
