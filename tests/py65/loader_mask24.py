"""py65: ABI v10 24-bit libMask bits 16-23 in the kernel loader.

Uses the real built kernel and a synthetic header (no shipped library occupies
ids 16-23 yet):
* dynParseHeader reads all three mask bytes into dlLibMask/dlLibMaskHi/dlLibMaskTop;
* dlLibEagerLoad takes a reference for a bit in dynTaskLibMaskTop (ids 16-23) and
  dlLibRelease drops it again;
* dlReLibs copies the top mask byte and dlEvLibs sees a top-only mask;
* kLibHold clears the top mask byte (ids 8-23 are always released).

Usage: python tests/py65/loader_mask24.py [root]
"""
import importlib.util
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
spec = importlib.util.spec_from_file_location("mc", os.path.join(ROOT, "tools", "measure-cycles.py"))
mc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mc)

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = mc.load_symbols(os.path.join(ROOT, "build", "main.sym"))
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def new_machine():
    m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    return m, m.sym


# --- dynParseHeader reads the 3-byte mask -----------------------------------------
hdr = bytearray(open(os.path.join(ROOT, "tasks-out", "ps.bin"), "rb").read()[:256])
hdr[10:13] = bytes([0xCD, 0xAB, 0xEF])
m, S = new_machine()
for i, b in enumerate(hdr):
    m.mem[S["scratchBuf"] + i] = b
m.poke(S["kPtr"], S["scratchBuf"] & 0xFF, S["scratchBuf"] >> 8)
m.poke(S["dataPtr"], 0x00, 0x60)
m.poke(S["kArg"] + 1, 0xAA)
m.run(S["dynParseHeader"], sp=0xF0, cap=50000)
check("dynParseHeader reads the 3-byte libMask into dlLibMask/Hi/Top",
      (m.mpu.p & 1) == 0 and m.mem[S["dlLibMask"]] == 0xCD and
      m.mem[S["dlLibMaskHi"]] == 0xAB and m.mem[S["dlLibMaskTop"]] == 0xEF,
      "C=%d lo=%02X hi=%02X top=%02X kArg=%d" % (m.mpu.p & 1, m.mem[S["dlLibMask"]],
                                                 m.mem[S["dlLibMaskHi"]],
                                                 m.mem[S["dlLibMaskTop"]],
                                                 m.mem[S["kArg"]]))

# --- eager refcount and release for a top-byte bit (LIB_RESERVED16 = bit 16) -----
m, S = new_machine()
for i in range(24):
    m.poke(S["libRefCount"] + i, 0)
    m.poke(S["libStartPage"] + i, 0xFF)
m.poke(S["dynTaskLibMaskLo"], 0)
m.poke(S["dynTaskLibMaskHi"], 0)
m.poke(S["dynTaskLibMaskTop"], 0x05)       # ids 16 and 18
m.run(S["dlLibEagerLoad"], y=0, cap=200000)
check("dlLibEagerLoad references top-byte libraries 16 and 18, not others",
      m.mem[S["libRefCount"] + 16] == 1 and m.mem[S["libRefCount"] + 18] == 1 and
      all(m.mem[S["libRefCount"] + i] == 0 for i in (0, 8, 15, 17, 23)),
      "rc16=%d rc18=%d rc17=%d" % (m.mem[S["libRefCount"] + 16],
                                   m.mem[S["libRefCount"] + 18],
                                   m.mem[S["libRefCount"] + 17]))
m.run(S["dlLibRelease"], y=0, cap=200000)
check("dlLibRelease walks the top-byte bits back to zero",
      m.mem[S["libRefCount"] + 16] == 0 and m.mem[S["libRefCount"] + 18] == 0,
      "rc16=%d rc18=%d" % (m.mem[S["libRefCount"] + 16], m.mem[S["libRefCount"] + 18]))

# --- dlReLibs copies the top mask byte, dlEvLibs sees a top-only mask --------------
m, S = new_machine()
for i in range(24):
    m.poke(S["libRefCount"] + i, 0)
    m.poke(S["libStartPage"] + i, 0xFF)
m.poke(S["dynTaskLibMaskLo"], 0)
m.poke(S["dynTaskLibMaskHi"], 0)
m.poke(S["dynTaskLibMaskTop"], 0x80)       # id 23
m.run(S["dlReLibs"], y=0, cap=200000)
check("dlReLibs copies the top byte and re-references id 23",
      m.mem[S["dlLibMaskTop"]] == 0x80 and m.mem[S["libRefCount"] + 23] == 1,
      "masktop=%02X rc23=%d" % (m.mem[S["dlLibMaskTop"]], m.mem[S["libRefCount"] + 23]))
m.run(S["dlEvLibs"], y=0, cap=200000)
check("dlEvLibs sees a top-only mask and releases id 23",
      m.mem[S["libRefCount"] + 23] == 0, "rc23=%d" % m.mem[S["libRefCount"] + 23])

# --- kLibHold clears the top mask byte (high libraries always released) ------------
m, S = new_machine()
m.poke(S["curTask"], 1)
for slot in range(8):
    m.poke(S["dynTaskId"] + slot, 0xFF)
m.poke(S["dynTaskId"], 1)
m.poke(S["dynTaskLibMaskLo"], 0x01)        # LIB_TIME kept
m.poke(S["dynTaskLibMaskHi"], 0)
m.poke(S["dynTaskLibMaskTop"], 0x01)       # reserved id 16 released
for i in range(24):
    m.poke(S["libRefCount"] + i, 0)
m.poke(S["libRefCount"] + 0, 1)
m.poke(S["libRefCount"] + 16, 1)
m.run(S["libHold"], a=0x01, sp=0xFF)
check("kLibHold keeps LIB_TIME and clears/releases the top-byte library",
      m.mem[S["dynTaskLibMaskLo"]] == 0x01 and m.mem[S["dynTaskLibMaskHi"]] == 0 and
      m.mem[S["dynTaskLibMaskTop"]] == 0 and m.mem[S["libRefCount"] + 0] == 1 and
      m.mem[S["libRefCount"] + 16] == 0 and m.mpu.sp == 0xFF,
      "mask=%02X/%02X/%02X rc0=%d rc16=%d sp=%02X"
      % (m.mem[S["dynTaskLibMaskLo"]], m.mem[S["dynTaskLibMaskHi"]],
         m.mem[S["dynTaskLibMaskTop"]], m.mem[S["libRefCount"] + 0],
         m.mem[S["libRefCount"] + 16], m.mpu.sp))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
