"""py65: crash command shows and consumes the kernel BRK crash record."""
import os
import re
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from py65c import CTask  # noqa: E402


def constants(path):
    out = {}
    for line in open(path, encoding="utf-8", errors="replace"):
        m = re.match(r"\s*\.const\s+(\w+)\s*=\s*\$([0-9a-fA-F]+)", line)
        if m:
            out[m.group(1)] = int(m.group(2), 16)
    return out


KD = constants(os.path.join(ROOT, "src", "tasks", "kernel-data.inc"))
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


t = CTask(ROOT, "crash", page=0x60, slot=1, is_com=True)
t.mem[KD["crashSlot"]] = 0xFF
out = t.run()
check("no pending crash reports CRASH NONE", out == "CRASH NONE", repr(out))
check("no pending crash leaves crashSlot $FF", t.mem[KD["crashSlot"]] == 0xFF)

t = CTask(ROOT, "crash", page=0x60, slot=1, is_com=True)
t.mem[KD["crashSlot"]] = 3
t.mem[KD["crashPcLo"]] = 0x34
t.mem[KD["crashPcHi"]] = 0x12
out = t.run()
check("pending crash shows slot, PC and task name",
      out == "CRASH SLOT 3 PC $1234 NAME crash", repr(out))
check("crash command consumes the pending record",
      t.mem[KD["crashSlot"]] == 0xFF, hex(t.mem[KD["crashSlot"]]))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
