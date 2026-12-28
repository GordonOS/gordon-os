"""py65 test of ipc.lib cooperative channel ownership and mailbox roles.

Loads tasks-out/ipclib.bin at its origin and calls the two public entries the way
a task does, changing curTask between calls to act as different tasks. The
only kernel routines stubbed are the REU DMA helpers used by block channels
and the syscall used by the wait paths (not entered in these checks).

Checks:
* claim/release/owner query for byte and block channels; conflicting claims
  refused; idempotent own claim/release; cooperative force release;
* recorded producers/consumers are enforced on post/pick (an unclaimed channel
  keeps the legacy open behaviour);
* mailbox 0 convention: block channel 0 = requests, block channel 1 = replies;
  client claims producer(req)+consumer(rep), server the reverse, and a request
  with the 2-byte header (opcode, sequence) gets a reply echoing the sequence;
* cooperative cleanup: explicit release and force-release recover claims after
  a peer is gone -- nothing is automatic without a kernel death hook.

Usage: python tests/py65/ipc_coop.py [root]
"""
import os
import re
import sys
from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))

K = {}
for line in open(os.path.join(ROOT, "src/tasks/kernel-data.inc"), encoding="utf-8"):
    m = re.match(r"\.const (\w+)\s*=\s*\$([0-9A-Fa-f]+)", line.strip())
    if m:
        K[m.group(1)] = int(m.group(2), 16)

# Read the library's public control constants from its own source.
TXT = open(os.path.join(ROOT, "src/libs/ipc.asm"), encoding="utf-8").read()
C = {}
for m in re.finditer(r"^\.const\s+(IPC_\w+)\s*=\s*(\$[0-9A-Fa-f]+|\d+)", TXT, re.M):
    v = m.group(2)
    C[m.group(1)] = int(v[1:], 16) if v.startswith("$") else int(v, 10)
CLAIM = C["IPC_CTL_CLAIM"]
RELEASE = C["IPC_CTL_RELEASE"]
OWNER = C["IPC_CTL_OWNER"]
ROLE_P = C["IPC_ROLE_PROD"]
ROLE_C = C["IPC_ROLE_CONS"]
ROLE_A = C["IPC_ROLE_ALL"]
CHANNELS = C["IPC_CHANNELS"]
BLK = C["IPC_BLK_CODE"]

image = open(os.path.join(ROOT, "tasks-out/ipclib.bin"), "rb").read()
ORIGIN = 0x5000
CODE = ORIGIN + 0x100
CURTASK = K["curTask"]
KARG = 0x4000
KPTR = 0xF5
KR_FROM = 0xE06C
KR_TO = 0xE069

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def machine():
    mem = ObservableMemory()
    mpu = MPU(memory=mem)
    for i, b in enumerate(image):
        mem[ORIGIN + i] = b
    reu = {}

    def reu_from():
        addr = mem[KARG] | mem[KARG + 1] << 8
        bank = mem[KARG + 2]
        ln = mem[KARG + 3] | mem[KARG + 4] << 8
        src = mem[KPTR] | mem[KPTR + 1] << 8
        for i in range(ln):
            reu[(bank, (addr + i) & 0xFFFF)] = mem[(src + i) & 0xFFFF]
        return 0x60

    def reu_to():
        addr = mem[KARG] | mem[KARG + 1] << 8
        bank = mem[KARG + 2]
        ln = mem[KARG + 3] | mem[KARG + 4] << 8
        dst = mem[KPTR] | mem[KPTR + 1] << 8
        for i in range(ln):
            mem[(dst + i) & 0xFFFF] = reu.get((bank, (addr + i) & 0xFFFF), 0)
        return 0x60

    mem[KR_FROM] = 0x60
    mem[KR_TO] = 0x60
    mem.subscribe_to_read([KR_FROM], lambda addr: reu_from())
    mem.subscribe_to_read([KR_TO], lambda addr: reu_to())
    return mpu, mem, reu


def entry(mem, i):
    return mem[CODE + 2 * i] | mem[CODE + 2 * i + 1] << 8


def call(mpu, mem, task, i, a=0, x=0, y=0x77, kptr=0, p=0x20, cap=5000):
    e = entry(mem, i)
    mem[CURTASK] = task
    mem[KPTR] = kptr & 0xFF
    mem[KPTR + 1] = kptr >> 8
    mem[0x0200], mem[0x0201], mem[0x0202], mem[0x0203] = 0x20, e & 0xFF, e >> 8, 0xEA
    mpu.pc, mpu.a, mpu.x, mpu.y, mpu.sp, mpu.p = 0x0200, a, x, y, 0xFF, p
    n = 0
    while mpu.pc != 0x0203:
        mpu.step()
        n += 1
        if n > cap:
            raise SystemExit("ipc_coop: entry %d did not return" % i)
    return mpu


def post(mpu, mem, task, x, a=0, kptr=0):
    return call(mpu, mem, task, 0, a=a, x=x, kptr=kptr)


def pick(mpu, mem, task, x, kptr=0):
    return call(mpu, mem, task, 1, x=x, kptr=kptr)


def cflag(r):
    return bool(r.p & 1)


def claim(mpu, mem, task, code, role):
    return post(mpu, mem, task, CLAIM + code, a=role)


def release(mpu, mem, task, code, role):
    return post(mpu, mem, task, RELEASE + code, a=role)


def owners(mpu, mem, task, code):
    addr = 0x0300
    r = post(mpu, mem, task, OWNER + code, a=0, kptr=addr)
    return cflag(r), mem[addr], mem[addr + 1]


# --- initial state and byte-channel claims ---------------------------------------
mpu, mem, reu = machine()
ok, p, c = owners(mpu, mem, 3, 0)
check("all channels start unclaimed", not ok and p == 0xFF and c == 0xFF, (ok, p, c))
r = claim(mpu, mem, 3, 0, ROLE_P)
check("task 3 claims byte channel 0 producer", not cflag(r) and r.a == 3, (r.p, r.a))
ok, p, c = owners(mpu, mem, 3, 0)
check("owner query reports producer 3, consumer unclaimed", not ok and p == 3 and c == 0xFF, (p, c))
r = claim(mpu, mem, 4, 0, ROLE_P)
check("conflicting producer claim is refused with the owner in A",
      cflag(r) and r.a == 3, (cflag(r), r.a))
r = claim(mpu, mem, 3, 0, ROLE_P)
check("re-claiming the same role is idempotent", not cflag(r), r.a)
r = claim(mpu, mem, 4, 0, ROLE_C)
check("task 4 claims byte channel 0 consumer", not cflag(r) and r.a == 4, (r.p, r.a))
ok, p, c = owners(mpu, mem, 3, 0)
check("owner query reports producer 3, consumer 4", not ok and p == 3 and c == 4, (p, c))
r = claim(mpu, mem, 3, 0, 2)
check("claim with an invalid role is refused (A=$FF)", cflag(r) and r.a == 0xFF, r.a)
r = post(mpu, mem, 3, 0xDF, a=0)
check("channel-like X below the control range is still refused",
      cflag(r), cflag(r))

# enforcement on post/pick
r = post(mpu, mem, 5, 0, a=0x11)
check("non-producer post to a claimed channel is refused", cflag(r), cflag(r))
r = pick(mpu, mem, 5, 0)
check("non-consumer pick from a claimed channel returns empty", cflag(r), cflag(r))
r = pick(mpu, mem, 3, 0)
check("producer cannot pick its own channel while consumer is another task",
      cflag(r), cflag(r))
r = post(mpu, mem, 3, 0, a=0x42)
check("recorded producer can post", not cflag(r), cflag(r))
r = pick(mpu, mem, 3, 0)
check("wrong-role pick on a claimed channel is refused immediately",
      cflag(r), cflag(r))
# Waiting pick with the wrong role must also refuse at once rather than yield
# forever; it never reaches the yield path for a refused role.
r = pick(mpu, mem, 3, C["IPC_WAIT"] + 0)
check("wrong-role waiting pick returns empty immediately", cflag(r), cflag(r))
r = pick(mpu, mem, 4, 0)
check("recorded consumer picks the byte", not cflag(r) and r.a == 0x42,
      (cflag(r), r.a))
r = pick(mpu, mem, 4, 0)
check("channel is empty after the pick", cflag(r), cflag(r))

# release rules
r = release(mpu, mem, 4, 0, ROLE_P)
check("non-owner producer release is refused with owner in A",
      cflag(r) and r.a == 3, (cflag(r), r.a))
r = release(mpu, mem, 3, 0, ROLE_P)
check("owner producer release succeeds", not cflag(r), cflag(r))
ok, p, c = owners(mpu, mem, 3, 0)
check("producer cleared, consumer stays", not ok and p == 0xFF and c == 4, (p, c))
r = release(mpu, mem, 3, 0, ROLE_P)
check("releasing an already-unclaimed role is idempotent", not cflag(r), cflag(r))
r = release(mpu, mem, 4, 0, ROLE_A)
check("force release (role 2) clears both roles", not cflag(r), cflag(r))
ok, p, c = owners(mpu, mem, 3, 0)
check("force release left both owners $FF", not ok and p == 0xFF and c == 0xFF, (p, c))

# unclaimed channels keep the legacy open behaviour
r = post(mpu, mem, 7, 2, a=0x5A)
r2 = pick(mpu, mem, 9, 2)
check("unclaimed byte channel remains open to any task",
      not cflag(r) and not cflag(r2) and r2.a == 0x5A,
      (cflag(r), cflag(r2), r2.a))

# invalid control ops remain refused
r = post(mpu, mem, 3, 0xF8, a=0)
check("control op above $F7 is refused", cflag(r), cflag(r))

# --- block channel claims + enforcement ------------------------------------------
mpu, mem, reu = machine()
r = claim(mpu, mem, 3, 4, ROLE_P)          # block channel 0 = code 4
r2 = claim(mpu, mem, 4, 4, ROLE_C)
check("block channel 0 accepts producer 3 and consumer 4",
      not cflag(r) and not cflag(r2), (cflag(r), cflag(r2)))
r = post(mpu, mem, 5, BLK + 0, a=3, kptr=0x0300)
check("non-producer block post is refused", cflag(r), cflag(r))
src = 0x0300
for i in range(4):
    mem[src + i] = 0xA0 + i
r = post(mpu, mem, 3, BLK + 0, a=4, kptr=src)
check("recorded producer block post succeeds", not cflag(r), cflag(r))
r = pick(mpu, mem, 4, BLK + 0, kptr=0x0400)
check("recorded consumer block pick returns length 4", not cflag(r) and r.a == 4,
      (cflag(r), r.a))
check("block payload copied through the REU stub",
      [mem[0x0400 + i] for i in range(4)] == [0xA0 + i for i in range(4)])
r = pick(mpu, mem, 3, BLK + 0, kptr=0x0400)
check("non-consumer block pick returns empty", cflag(r), cflag(r))
# byte code 0 claims must not affect block code 4
ok, p, c = owners(mpu, mem, 3, 0)
check("block ownership is separate from byte ownership",
      not ok and p == 0xFF and c == 0xFF, (p, c))

# --- mailbox 0 protocol convention: block 0 request, block 1 reply ---------------
# client=5: producer req (code 4), consumer rep (code 5)
# server=6: consumer req (code 4), producer rep (code 5)
mpu, mem, reu = machine()
for task, code, role in ((5, 4, ROLE_P), (5, 5, ROLE_C),
                         (6, 4, ROLE_C), (6, 5, ROLE_P)):
    r = claim(mpu, mem, task, code, role)
    check("mailbox claim task %d code %d role %d" % (task, code, role),
          not cflag(r), cflag(r))
req = 0x0300
rep = 0x0400
# request envelope: opcode 1, sequence 7, two payload bytes
for i, b in enumerate((1, 7, 0xDE, 0xAD)):
    mem[req + i] = b
r = post(mpu, mem, 5, BLK + 0, a=4, kptr=req)
check("client sends mailbox request", not cflag(r), cflag(r))
r = pick(mpu, mem, 6, BLK + 0, kptr=rep)
check("server receives mailbox request (opcode 1, seq 7)",
      not cflag(r) and r.a == 4 and
      [mem[rep + i] for i in range(4)] == [1, 7, 0xDE, 0xAD],
      (cflag(r), r.a, [mem[rep + i] for i in range(4)]))
# server replies on reply channel with same opcode/status byte and echoed seq
for i, b in enumerate((0x81, 7, 0x55, 0xAA)):
    mem[req + i] = b
r = post(mpu, mem, 6, BLK + 1, a=4, kptr=req)
check("server sends mailbox reply", not cflag(r), cflag(r))
r = pick(mpu, mem, 5, BLK + 1, kptr=rep)
check("client receives reply with echoed sequence",
      not cflag(r) and r.a == 4 and
      [mem[rep + i] for i in range(4)] == [0x81, 7, 0x55, 0xAA],
      (cflag(r), r.a, [mem[rep + i] for i in range(4)]))
# wrong-side attempts are refused by the claim table
r = post(mpu, mem, 5, BLK + 1, a=1, kptr=req)
check("client cannot post on the reply channel", cflag(r), cflag(r))
r = pick(mpu, mem, 5, BLK + 0, kptr=rep)
check("client cannot pick the request channel while claimed", cflag(r), cflag(r))

# --- cooperative cleanup after a peer is gone ------------------------------------
# client releases its own roles; server force-releases the dead client's roles on
# the request channel, then both explicit releases leave the mailbox reusable.
for task, code, role in ((5, 4, ROLE_P), (5, 5, ROLE_C)):
    r = release(mpu, mem, task, code, role)
    check("client releases own roles", not cflag(r), cflag(r))
r = release(mpu, mem, 6, 4, ROLE_A)
ok, p, c = owners(mpu, mem, 6, 4)
check("server force-releases the request channel claims", not cflag(r) and p == 0xFF and c == 0xFF,
      (cflag(r), p, c))
# reclaim by a new pair proves the channel is clean
r = claim(mpu, mem, 7, 4, ROLE_P)
r2 = claim(mpu, mem, 8, 4, ROLE_C)
check("mailbox channel can be reclaimed after cooperative cleanup",
      not cflag(r) and not cflag(r2), (cflag(r), cflag(r2)))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
