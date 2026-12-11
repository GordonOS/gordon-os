"""The fine-scroll demos (ticker, pan): coarse steps made and how many were late.

Each demo counts its coarse steps (zero page $08) and the steps with a row written
after the beam had reached it (zero page $09: the frame tears). Five runs: ticker
(horizontal), ticker v (vertical), pan (diagonal), pan h and pan v. A task's zero page is
only in place while it runs, so each sample stops the machine, and is kept only when
the demo is the current task and its own slot byte ($07) is in place. Each demo runs alone, then beside spirog, which draws
on its own screen all the time.

    python tests/vice/fine-scroll.py --image temp/REU-x.bin [--seconds 20]

It also checks the hand-over -- over 8 switches to the shell and back, the shell's
screen keeps its lines and does not change while the demo runs behind it -- the demo's fine bits are in $D011/$D016 while it is
displayed, the standard values ($3B, $C8) while another screen is, and its own again
when it comes back; `q` gives the fine scroll up (fineOwner $FF).
"""
import sys
import time

from vicetest import Session, arg_parser

p = arg_parser(__doc__, "vice-fine-scroll.txt")
p.add_argument("--seconds", type=float, default=20.0, help="how long each measurement runs")
p.add_argument("--only", help="run only this demo command, e.g. \"pan v\"")
a = p.parse_args()
s = Session(a)
fails = []
FINE_OWNER, CUR_TASK, KB_FOCUS = 0xFFA5, 0xFD, s.S.get("kbFocus", 0xE1FF)
SHELL = s.rd(KB_FOCUS)[0]  # the shell has the display at the prompt


def check(tag, ok, detail=""):
    s.note("%-52s %s %s" % (tag, "ok" if ok else "FAIL", detail))
    if not ok:
        fails.append(tag)


def sample(slot, tries=400):
    """(steps, late, pan's highest torn row) read while `slot` is the current task, or None."""
    for _ in range(tries):
        zp = s.m.mem_get(0x00, 0x100)[1]
        s.m.resume()
        if zp[CUR_TASK] == slot and zp[0x07] == slot:  # its own zero page: TK_ME / PN_ME
            return zp[0x08], zp[0x09], zp[0x14]
        time.sleep(0.01)
    return None


def vic():
    v = s.rd(0xD011, 6)
    return v[0], v[5]


def measure(name, slot, label):
    first = sample(slot)
    time.sleep(a.seconds)
    last = sample(slot)
    if first is None or last is None:
        check("%s: samples while it runs" % label, False)
        return
    steps = (last[0] - first[0]) & 0xFF
    late = (last[1] - first[1]) & 0xFF
    rate = steps / a.seconds
    s.note("%s: %d coarse steps in %.0f s (%.2f/s), %d late (%.1f%%)"
           % (label, steps, a.seconds, rate, late, 100.0 * late / steps if steps else 0))
    if name == "pan":
        s.note("%s: the highest row the beam overtook: %s" % (label, "none" if last[2] == 0xFF else last[2]))
    check("%s: it steps" % label, steps > 0)


def shell_intact(shell_lines):
    """The shell's screen holds its lines from before the demo, in order (it may
    have scrolled up since), and does not change while the demo runs behind it."""
    before = s.screen()
    time.sleep(1.0)
    after = s.screen()
    now = [l for l in after if l.strip()]
    for k in range(len(shell_lines)):
        kept = shell_lines[k:]
        if now[:len(kept)] == kept:
            return before == after, "" if before == after else "changed while the demo ran"
    s.log.append("== the shell's lines before the demo, then its screen now")
    s.log.extend("   " + l for l in shell_lines)
    s.log.append("   --")
    s.log.extend("   " + l for l in now)
    return False, "its lines from before the demo are damaged"


def borders(name, cols38, rows24):
    """The 38-column / 24-row modes the demo asks for, and nothing else."""
    d011, d016 = vic()
    return ((d016 & 0x08 == 0) == cols38 and (d011 & 0x08 == 0) == rows24,
            "$D016=%02X $D011=%02X" % (d016, d011))


def run_demo(command, cols38, rows24):
    name = command.split()[0]
    shell_lines = [l for l in s.screen() if l.strip()]
    s.cmd("run " + command, 6)
    slot = s.rd(FINE_OWNER)[0]
    check("%s owns the fine scroll" % command, slot != 0xFF and s.rd(KB_FOCUS)[0] == slot, "slot %d" % slot)
    ok, regs = borders(name, cols38, rows24)
    check("%s: its border modes while displayed" % command, ok, regs)
    measure(name, slot, command + " alone")
    # the hand-over: another screen, then back
    #  Switch away and back 8 times: a copy is in flight in about one frame of 8.
    for i in range(8):
        s.focus(SHELL)
        ok, why = shell_intact(shell_lines)
        if not ok:
            break
        s.focus(slot)
    check("%s: the shell's screen stays the shell's (8 switches)" % command, ok, why)
    s.focus(SHELL)
    time.sleep(0.3)
    d011, d016 = vic()
    check("%s: the shell's screen shows the standard bits" % command,
          (d011 & 0x7F) == 0x3B and (d016 & 0x1F) == 0x08, "$D016=%02X $D011=%02X" % (d016, d011))
    s.cmd("run spirog", 4)
    spirog = s.rd(KB_FOCUS)[0]
    s.focus(slot)
    time.sleep(0.3)
    ok, regs = borders(name, cols38, rows24)
    check("%s: its own bits again when it comes back" % command, ok, regs)
    measure(name, slot, command + " beside spirog")
    s.snap(command, 25)
    s.keys(["q"])
    time.sleep(1.0)
    check("%s: q gives the fine scroll up" % command, s.rd(FINE_OWNER)[0] == 0xFF)
    s.focus(SHELL)
    s.cmd("kill %d" % spirog, 2)
    d011, d016 = vic()
    check("%s: the standard bits after it exits" % command,
          (d011 & 0x7F) == 0x3B and (d016 & 0x1F) == 0x08, "$D016=%02X $D011=%02X" % (d016, d011))


try:
    for command, cols38, rows24 in (("ticker", True, False), ("ticker v", False, True),
                                    ("pan", True, True), ("pan h", True, True),
                                    ("pan v", True, True)):
        if a.only is None or a.only == command:
            run_demo(command, cols38, rows24)
    s.note("task states: %s" % s.task_states())
finally:
    s.close()
print("fine scroll: %s" % ("all correct" if not fails else "%d FAILURE(S)" % len(fails)))
sys.exit(1 if fails else 0)
