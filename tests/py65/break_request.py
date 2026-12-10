"""R3 under py65 on the built kernel.
nmiHandler (entered as the CPU enters an NMI: PCH, PCL, P pushed):
  RESTORE alone                  -> breakReq stays $FF, frame untouched
  RUN/STOP held, focus = task 2  -> breakReq = 2
     interrupted in the pool with I set   -> I cleared in the saved P
     interrupted in the kernel with I set -> saved P untouched
  RUN/STOP held, focus = a shell -> no request
  $DC00 is put back every time; the RTI returns to the interrupted PC
the tick (irqHandler up to switchTask / sysKill):
  breakReq = curTask        -> sysKill with X = curTask, breakReq cleared
  breakReq = another live   -> switchTask, request kept
  breakReq = a dead task    -> switchTask, request dropped"""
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
BREQ, FOCUS, PARENT = sym["breakReq"], sym["kbFocus"], sym["taskParent"]
fails = []


def check(name, ok, detail=""):
    print("  %-58s %s %s" % (name, "ok" if ok else "FAIL", detail))
    if not ok:
        fails.append(name)


def nmi_case(runstop, focus, pc, p_in):
    m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    mc.task_state(m, alive=2)
    m.poke(PARENT + 1, 0x00)           # slot 1 is the shell (parent = boot)
    m.poke(PARENT + 2, 0x01)           # slot 2 was run from the shell
    m.poke(FOCUS, focus)
    m.poke(BREQ, 0xFF)
    m.mem[0xDC00] = 0xFE               # the column a scan left selected
    # $DC01: row 7 low (RUN/STOP) only while column 7 is selected and the key is held
    m.mem.subscribe_to_read([0xDC01], lambda a: 0x7F if (runstop and m.mem[0xDC00] == 0x7F) else 0xFF)
    m.mpu.sp = 0xFF
    m.push(pc >> 8)
    m.push(pc & 0xFF)
    m.push(p_in)
    sp_frame = m.mpu.sp
    m.run(m.S("nmiHandler"), sp=sp_frame, until=pc)
    return m, m.mem[0x100 + sp_frame + 1], m.mem[BREQ]


m, p, req = nmi_case(False, 2, 0x6810, 0x24)
check("RESTORE alone: no request, frame untouched", req == 0xFF and p == 0x24 and m.mem[0xDC00] == 0xFE)
m, p, req = nmi_case(True, 2, 0x6810, 0x24)
check("RUN/STOP+RESTORE, task 2, pool PC, I set: request + I cleared",
      req == 2 and p == 0x20 and m.mem[0xDC00] == 0xFE, "(breakReq %d, saved P $%02X)" % (req, p))
m, p, req = nmi_case(True, 2, 0xE300, 0x24)
check("RUN/STOP+RESTORE, task 2, kernel PC, I set: request, P kept",
      req == 2 and p == 0x24, "(breakReq %d, saved P $%02X)" % (req, p))
m, p, req = nmi_case(True, 2, 0x6810, 0x20)
check("RUN/STOP+RESTORE, task 2, pool PC, I clear: request, P kept",
      req == 2 and p == 0x20, "(saved P $%02X)" % p)
m, p, req = nmi_case(True, 1, 0x5710, 0x24)
check("RUN/STOP+RESTORE with the shell in front: no request", req == 0xFF and p == 0x24)
m, p, req = nmi_case(True, 0xFF, 0x6810, 0x24)
check("RUN/STOP+RESTORE with nobody in front: no request", req == 0xFF)


def tick_case(req, cur, alive_target=True):
    m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    mc.task_state(m, alive=2)
    m.poke(0xFD, cur)
    m.poke(BREQ, req)
    if not alive_target:
        m.poke(sym["taskState"] + req, 0)
    m.mpu.sp = 0xFF
    for b in (0x68, 0x10, 0x20):       # a hardware IRQ frame (B clear)
        m.push(b)
    stops = {m.S("sysKill"): "sysKill", m.S("switchTask"): "switchTask"}
    mpu = m.mpu
    mpu.pc, mpu.p = m.S("irqHandler"), 0x24
    for _ in range(100000):
        if mpu.pc in stops:
            break
        mpu.step()
    return stops.get(mpu.pc, "?"), mpu.x, m.mem[BREQ]


where, x, req = tick_case(2, 2)
check("tick, breakReq = running task 2: sysKill, X = 2, cleared", where == "sysKill" and x == 2 and req == 0xFF,
      "(%s, X %d, breakReq $%02X)" % (where, x, req))
where, x, req = tick_case(2, 1)
check("tick, breakReq = task 2, task 1 running: switch, kept", where == "switchTask" and req == 2,
      "(%s, breakReq $%02X)" % (where, req))
where, x, req = tick_case(2, 1, alive_target=False)
check("tick, breakReq = dead task: switch, dropped", where == "switchTask" and req == 0xFF,
      "(%s, breakReq $%02X)" % (where, req))
print("R3 checks: %s" % ("all correct" if not fails else "FAILED: " + ", ".join(fails)))
sys.exit(1 if fails else 0)
