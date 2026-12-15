"""The headless smoke session: boot, shell, filesystem, a task, BASIC, the pool.

    python tests/vice/smoke.py --image temp/REU-test.bin
    python tests/vice/smoke.py --image temp/REU-test.bin --update
    python tests/vice/smoke.py --selfcheck

Boots a copy of the image in VICE, types one fixed script of commands and records
the screen after each step, then compares the whole log with the golden file
`tests/vice/golden/smoke.txt` -- the same log shape the other sessions write (`==`
a step, three spaces then a screen line). A difference is printed as a unified
diff and the run exits 1; so a screen that changed without the golden changing is
a failure.

The screen is read from the character matrix at $2000 and decoded through
`charsets/gordon.fnt`, so the golden is the text a user reads, not pixels: the
block cursor is drawn into the framebuffer and blinks, and comparing it would
need its cell masked out. Text in the matrix is stable between runs and diffs
readably in a pull request.

A step waits for the screen to stop changing (`settle`) after a short fixed pause;
the pause bridges the load before the first output (a task load, the BASIC image)
and the settle is the rest. `--update` rewrites the golden from a run -- a
deliberate commit, with the reason in its message. `--selfcheck` needs no
emulator: it proves the comparison catches a changed line, so a run that passed
cannot be one whose comparison never looked.
"""
import difflib
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
GOLDEN = HERE / "golden" / "smoke.txt"

sys.path.insert(0, str(HERE))
import vicetest  # noqa: E402

RETURN = vicetest.RETURN
SPACE = 0x20


def settle(sess, quiet=0.8, timeout=60.0):
    """Wait until the screen text has been unchanged for `quiet` seconds."""
    deadline = time.time() + timeout
    last, since = None, time.time()
    while time.time() < deadline:
        cur = "\n".join(sess.screen())
        if cur != last:
            last, since = cur, time.time()
        elif time.time() - since >= quiet:
            return True
        time.sleep(0.25)
    return False


def step(sess, tag, cmd=None, keys=None, n=10, pause=2.0, quiet=0.8,
         timeout=60.0):
    """Type a command (or a key sequence), let the screen settle, snap it."""
    if cmd is not None:
        sess.keys(list(cmd))
        time.sleep(0.25)
        sess.keys([RETURN])
    if keys is not None:
        sess.keys(keys)
    time.sleep(pause)
    if not settle(sess, quiet, timeout):
        raise SystemExit("smoke: the screen never settled after %r" % (tag,))
    sess.snap(tag, n)


def run_session(sess):
    step(sess, "boot", pause=0.5, n=8)

    step(sess, "ver", cmd="ver", n=4)
    step(sess, "help", cmd="help", n=5)
    step(sess, "ps", cmd="ps", n=8)

    step(sess, "dir *.com", cmd="dir *.com", n=14)
    step(sess, "dir *.mus", cmd="dir *.mus", n=6)
    step(sess, "attrib basic.msg", cmd="attrib basic.msg", n=3)
    step(sess, "del basic.msg (refused)", cmd="del basic.msg", n=3)
    step(sess, "fsinfo", cmd="fsinfo", n=3)

    # BASIC: its own screen, the DIR statement, and back to the shell.
    step(sess, "run basic", cmd="run basic", n=6, pause=15.0, timeout=90.0)
    step(sess, "basic dir", cmd="dir", n=10, pause=15.0, timeout=120.0)
    step(sess, "exit basic", cmd="exit", n=6, pause=8.0, timeout=60.0)

    # A task, the display switched away and back, and the kill.
    step(sess, "run sprdemo", cmd="run sprdemo", n=5, pause=4.0)
    step(sess, "ps with a task", cmd="ps", n=8)
    states = sess.task_states()
    task = next((i for i, st in enumerate(states) if i > 1 and st == 2), None)
    if task is None:
        raise SystemExit("smoke: run sprdemo left no runnable task to view")
    step(sess, "view %d" % task, cmd="view %d" % task, n=3, pause=4.0)
    sess.note("kbFocus while viewing task %d: %02x"
              % (task, sess.peek("kbFocus")[0]))
    sess.focus(1)                     # the F-key path back to the shell
    if not settle(sess, 1.0, 30.0):
        raise SystemExit("smoke: the screen never settled after the F-key switch")
    sess.snap("shell after the round trip", 6)
    step(sess, "kill %d" % task, cmd="kill %d" % task, n=4, pause=3.0)
    step(sess, "ps after the kill", cmd="ps", n=8)

    # The pool listing and its press-any-key prompt.
    step(sess, "pool", cmd="pool", n=8, pause=4.0)
    step(sess, "pool after a key", keys=[SPACE], n=6, pause=1.0)


def compare(golden, run):
    """The unified diff between the golden text and a run; "" when they agree."""
    return "".join(difflib.unified_diff(golden.splitlines(True),
                                        run.splitlines(True), "golden", "run"))


def selfcheck(golden):
    """Prove the comparison catches a changed screen line, without an emulator."""
    ok = True
    if compare(golden, golden) != "":
        print("FAIL  the golden does not compare equal to itself")
        ok = False
    else:
        print("ok    an unchanged run compares equal to the golden")

    lines = golden.splitlines(True)
    n = next((i for i, l in enumerate(lines)
              if l.startswith("   ") and l.strip()), None)
    if n is None:
        print("FAIL  the golden holds no screen line to change")
        return False
    line = lines[n]
    pos = next((p for p, ch in enumerate(line) if ch.isalpha()), None)
    if pos is None:
        print("FAIL  the golden's first screen line has no letter to change")
        return False
    broken = list(lines)
    broken[n] = line[:pos] + ("Q" if line[pos] != "Q" else "Z") + line[pos + 1:]
    if compare(golden, "".join(broken)) == "":
        print("FAIL  a changed screen line was not caught")
        ok = False
    else:
        print("ok    a changed screen line is caught")

    dropped = lines[:-1]
    if compare(golden, "".join(dropped)) == "":
        print("FAIL  a missing line was not caught")
        ok = False
    else:
        print("ok    a missing line is caught")
    return ok


def main():
    argv = sys.argv[1:]
    golden = GOLDEN
    if "--golden" in argv:
        i = argv.index("--golden")
        golden = Path(argv[i + 1])
        del argv[i:i + 2]
    if "--selfcheck" in argv:
        if not golden.is_file():
            print("smoke: no golden at %s -- record one with --update" % golden)
            return 1
        return 0 if selfcheck(golden.read_text(encoding="utf-8")) else 1

    update = "--update" in argv
    if update:
        argv.remove("--update")
    sys.argv = [sys.argv[0]] + argv

    args = vicetest.arg_parser(__doc__, "vice-smoke.log").parse_args()
    sess = vicetest.Session(args)
    try:
        run_session(sess)
        sess.flush()
    finally:
        sess.close()

    run_text = "\n".join(sess.log) + "\n"
    if update:
        golden.parent.mkdir(parents=True, exist_ok=True)
        golden.write_text(run_text, encoding="utf-8", newline="\n")
        print("wrote %s (%d lines)" % (golden, len(run_text.splitlines())))
        return 0
    if not golden.is_file():
        print("smoke: no golden at %s -- run once with --update" % golden)
        return 1
    diff = compare(golden.read_text(encoding="utf-8"), run_text)
    if diff:
        print(diff)
        print("smoke: FAILED -- the screens differ from %s" % golden)
        return 1
    print("smoke: the session matches the golden (%d lines)"
          % len(run_text.splitlines()))
    return 0


if __name__ == "__main__":
    sys.exit(main())
