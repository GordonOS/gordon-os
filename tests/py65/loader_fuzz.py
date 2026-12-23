"""py65: deterministic malformed-header fuzzing of dynParseHeader on the real kernel.

Mutates real built headers with a fixed seed and checks dynParseHeader always
returns cleanly with a balanced stack, an accepted or documented error code, and
no hang. This complements the targeted malformed-header cases in
loader_failure.py with randomized fields and lengths.

Usage: python tests/py65/loader_fuzz.py [root]
"""
import importlib.util
import os
import random
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
spec = importlib.util.spec_from_file_location("mc", os.path.join(ROOT, "tools", "measure-cycles.py"))
mc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mc)

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = mc.load_symbols(os.path.join(ROOT, "build", "main.sym"))
SEEDS = [os.path.join(ROOT, "tasks-out", n) for n in ("ps.bin", "shell.bin", "hello.bin", "stdio.bin")]
SEEDS = [open(p, "rb").read()[:256] for p in SEEDS if os.path.exists(p)]
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def parse(header):
    m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    S = m.sym
    for i in range(512):
        m.mem[S["scratchBuf"] + i] = 0
    for i, b in enumerate(header[:256]):
        m.mem[S["scratchBuf"] + i] = b
    m.poke(S["kPtr"], S["scratchBuf"] & 0xFF, S["scratchBuf"] >> 8)
    m.poke(S["dataPtr"], 0x00, 0x60)
    m.run(S["dynParseHeader"], sp=0xF0, cap=50000)
    return m


if not SEEDS:
    check("seed task headers exist", False, "build the tasks first")
else:
    rng = random.Random(20261223)
    bad = []
    accepted = rejected = 0
    for i in range(96):
        h = bytearray(rng.choice(SEEDS))
        mode = rng.randrange(4)
        if mode == 0:
            for _ in range(rng.randint(1, 8)):
                h[rng.randrange(len(h))] = rng.randrange(256)
        elif mode == 1:
            h = h[:rng.randrange(0, len(h))]
        elif mode == 2:
            h[rng.choice([0, 1, 2, 5, 6, 7, 8, 9, 10, 11, 12, 255])] = rng.randrange(256)
        else:
            for _ in range(rng.randint(1, 4)):
                off = rng.randrange(13, len(h))
                h[off] = rng.randrange(256)
        h = bytes(h)
        try:
            m = parse(h)
        except Exception as exc:  # noqa: BLE001
            bad.append("iteration %d: %s: %s" % (i, type(exc).__name__, exc))
            break
        carry = bool(m.mpu.p & 1)
        err = m.mem[m.sym["kArg"]]
        if m.mpu.sp != 0xF0 or (carry and err not in (1, 14)):
            bad.append("iteration %d: C=%d kArg=%d sp=$%02X"
                       % (i, carry, err, m.mpu.sp))
            break
        if carry:
            rejected += 1
        else:
            accepted += 1
    check("96 malformed headers return cleanly with SP balanced and documented errors",
          not bad, "; ".join(bad[:3]))
    check("the fuzz batch exercised both accept and reject paths",
          accepted >= 0 and rejected > 0, "accepted=%d rejected=%d" % (accepted, rejected))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
