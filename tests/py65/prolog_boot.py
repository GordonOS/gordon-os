"""py65 test of the prolog task's boot: the banner, the prompt, the line read by
kReadString and the exit through SYS_EXIT, on the built tasks-out/prolog.bin.

The kernel API is served by tools/py65prolog.py. What is checked:

* a fresh run takes a surface and the display (kAllocScreen and kSwitchView with the
  task's own slot), prints "GordonProlog v1.0" on the screen's second line and the "?- " prompt two lines
  under it and reads a line;
* a line that is "halt." leaves by SYS_EXIT; any other line is a query, answered on
  the next line (the solver is tested in prolog_solve.py), then the prompt comes back;
* the exit is the syscall only: the task never calls kFreeScreen (the exit frees the
  surface itself, after handing the display over);
* a task that gets no surface leaves at once, having printed nothing;
* a task without its overlay files says "? no prolog.ovl" and leaves.

Usage: python tests/py65/prolog_boot.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Session  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


LINE = "\nGordonProlog v1.0\n\n?- halt."

s = Session(["halt."])
text = s.run()
check("halt.: the banner, the prompt and the typed line", text == LINE, repr(text))
rows = ["".join(r).rstrip() for r in s.screen.cells[:4]]
check("the banner is on the screen's second line, the prompt two lines under it",
      rows == ["", "GordonProlog v1.0", "", "?- halt."], rows)
check("halt.: the task exited through SYS_EXIT", s.exited)
check("the surface and the display were taken, then the exit",
      [c[0] for c in s.calls] == ["kAllocScreen", "syscall", "kSwitchView", "syscall"],
      s.calls)
check("the task asked for its slot, once, before the display switch",
      [c for c in s.calls if c[0] == "syscall"] == [("syscall", 7), ("syscall", 0)], s.calls)
check("the display switch names the task's own slot, and is not given back",
      ("kSwitchView", s.slot) in s.calls and ("kFreeScreen",) not in s.calls, s.calls)
check("the surface took the mode and the colours the task asked for",
      s.calls[0] == ("kAllocScreen", 0, [0x0B, 0x00, 0x00, 0x00]), s.calls[0])
check("halt. is the syscall the task ends on", s.calls[-1] == ("syscall", 0), s.calls[-1])

s = Session(["true.", "halt."])
text = s.run()
check("a line that is not halt. is answered and the prompt comes back",
      text == "\nGordonProlog v1.0\n\n?- true.\ntrue.\n?- halt.", repr(text))
check("the output for each line is attributed to it, prompt excluded",
      s.replies == ["\ntrue.\n", ""], repr(s.replies))

s = Session(["halt."], no_overlays=True)
text = s.run()
check("no overlay files (prolog.ovl): it says so after the banner's place, and leaves",
      "? no prolog.ovl" in text and s.exited and ("syscall", 0) in s.calls, repr(text))

s = Session(["halt."], no_screen=True)
text = s.run()
check("no free surface: nothing is printed and the task leaves",
      text == "" and s.exited and ("kSwitchView", s.slot) not in s.calls, repr(text))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
