"""R1/R2 under py65 on the built kernel.
R2: irqHandler entered with a BRK frame (pushed status has B set) records crashSlot =
    curTask and crashPc = the BRK's address, and reaches sysKill with X = curTask;
    entered with a hardware frame (B clear) it still reaches switchTask.
R1: scanOrYield with the key ring empty calls syscall with A = SYS_YIELD; with a key
    waiting it returns the key and never calls syscall. Also: the IRQ entry cost."""
import importlib.util
import os
import sys
from pathlib import Path

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")))
spec = importlib.util.spec_from_file_location("mc", ROOT / "tools" / "measure-cycles.py")
mc = importlib.util.module_from_spec(spec)
sys.argv = [sys.argv[0]]
spec.loader.exec_module(mc)

prg = (ROOT / "build" / "gordon-os.prg").read_bytes()
sym = mc.load_symbols(ROOT / "build" / "main.sym")
fails = []


def irq_entry(status, pc):
    m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    mc.task_state(m, alive=2)
    m.poke(sym["crashSlot"], 0xFF)
    m.mpu.sp = 0xFF
    m.push(pc >> 8)                 # what the CPU pushes: PCH, PCL, P
    m.push(pc & 0xFF)
    m.push(status)
    return m


# R2a: BRK at $6823 pushes PC $6825 and P with B set
for slot in (1, 2):
    m = irq_entry(0x30, 0x6825)
    m.poke(0xFD, slot)
    m.run(m.S("irqHandler"), sp=m.mpu.sp, until=m.S("sysKill"))
    got = (m.mem[sym["crashSlot"]], m.mem[sym["crashPcLo"]] | m.mem[sym["crashPcHi"]] << 8, m.mpu.x)
    ok = got == (slot, 0x6823, slot)
    print("  BRK in slot %d -> sysKill, crashSlot %d, crashPc $%04X, X %d: %s"
          % (slot, got[0], got[1], got[2], "ok" if ok else "FAIL"))
    if not ok:
        fails.append("brk slot %d" % slot)

# R2b: a timer interrupt (B clear) is not mistaken for BRK
m = irq_entry(0x20, 0x6825)
cyc = m.run(m.S("irqHandler"), sp=m.mpu.sp, until=m.S("switchTask"))
ok = m.mem[sym["crashSlot"]] == 0xFF
print("  timer IRQ (B clear) -> switchTask, crashSlot untouched: %s  (%d cycles to switchTask)"
      % ("ok" if ok else "FAIL", cyc))
if not ok:
    fails.append("timer irq")

# R1: scanOrYield
SYS_YIELD = 3
m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
mc.task_state(m, alive=1)
m.poke(sym["keybCount"], 0)                                   # keybCount = 0
m.run(m.S("scanOrYield"), until=m.S("syscall"))
ok = m.mpu.a == SYS_YIELD
print("  scanOrYield, no key -> syscall with A=%d: %s" % (m.mpu.a, "ok" if ok else "FAIL"))
if not ok:
    fails.append("yield")

m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
mc.task_state(m, alive=1)
m.poke(sym["keybCount"], 1, 1, 0)                             # count 1, head 1, tail 0
m.poke(sym["keybBuffer"], 0x04)                                # buffer[0] = 'd'
called = []
m.mem.subscribe_to_read([m.S("syscall")], lambda a: called.append(a) or m.mem._data[a] if hasattr(m.mem, "_data") else 0)
m.run(m.S("scanOrYield"))
ok = m.mpu.a == 0x04 and not called
print("  scanOrYield, key waiting -> A=$%02X, no syscall: %s" % (m.mpu.a, "ok" if ok else "FAIL"))
if not ok:
    fails.append("key")
print("R1/R2 checks: %s" % ("all correct" if not fails else "FAILED: " + ", ".join(fails)))
sys.exit(1 if fails else 0)
