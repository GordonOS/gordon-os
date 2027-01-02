"""The headless smoke session: boot, shell, filesystem, a task, BASIC and its
messages, a load refused for room, a new musedit pair, the pool, the Prolog
interpreter.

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
`charsets/gordon.fnt`, so the golden is the text a user reads, not pixels. The
block cursor is written into that matrix and blinks, so its own cell is blanked
by position (`cursorCol`/`cursorRow`) before a screen is read: an idle screen is
otherwise never unchanged for long enough to settle, and a capture could catch
either state. Text in the matrix is stable between runs and diffs readably in a
pull request.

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


TAIL_COL = 0x07E8       # the displayed matrix's tail: cursor column, then row
TA_ALIVE = 1            # taskState: 0 dead, 1 alive, 2 paused, 3 sleeping, 4 swapped


def masked_rows(sess):
    """The screen text with the cursor's own cell blanked.

    The block cursor is written into the character matrix, so the cell it sits on
    alternates between its glyph and a space as it blinks: an idle screen is never
    unchanged for long enough to settle, and a capture could catch either state.
    Blanking the cell by position leaves every other character alone, `?` included.
    The position is the video matrix's tail ($0400 + GFX_CURSOR_COL/ROW), not
    `cursorCol`/`cursorRow` -- those two are the line editor's. A task that turns the
    cursor off (musedit) leaves a stale position there, so the cell is blanked only
    while the tail's enable byte says the cursor is shown.
    """
    rows = sess.screen()
    col, row, shown = sess.rd(TAIL_COL, 3)    # the tail's third byte: cursor enable
    if shown and row < len(rows) and col < len(rows[row]):
        rows[row] = (rows[row][:col] + " " + rows[row][col + 1:]).rstrip()
    return rows


def snap(sess, tag, n=10, top=False):
    """Record the last `n` non-blank screen lines under a step tag -- or, with `top`,
    the first `n` (a full-screen task whose state is in its head line)."""
    lines = [l for l in masked_rows(sess) if l.strip()]
    sess.log.append("== " + tag)
    sess.log.extend("   " + l for l in (lines[:n] if top else lines[-n:]))
    sess.flush()
    print("step:", tag, flush=True)


def settle(sess, quiet=0.8, timeout=60.0):
    """Wait until the screen text has been unchanged for `quiet` seconds."""
    deadline = time.time() + timeout
    last, since = None, time.time()
    while time.time() < deadline:
        cur = "\n".join(masked_rows(sess))
        if cur != last:
            last, since = cur, time.time()
        elif time.time() - since >= quiet:
            return True
        time.sleep(0.25)
    return False


def step(sess, tag, cmd=None, keys=None, n=10, pause=2.0, quiet=0.8,
         timeout=60.0, top=False, expect=None):
    """Type a command (or a key sequence), let the screen settle, snap it.

    With `expect`, wait up to `timeout` for that text to reach the screen
    instead of relying on a fixed pause; a large task (Prolog) can take longer
    to load on a busy emulator, and the old shell screen is already "settled".
    """
    if cmd is not None:
        sess.keys(list(cmd))
        time.sleep(0.25)
        sess.keys([RETURN])
    if keys is not None:
        sess.keys(keys)
    if expect is None:
        time.sleep(pause)
    else:
        wanted = (expect,) if isinstance(expect, str) else tuple(expect)
        deadline = time.time() + timeout
        while time.time() < deadline:
            screen_text = "\n".join(masked_rows(sess))
            if all(item in screen_text for item in wanted):
                break
            time.sleep(0.25)
    if not settle(sess, quiet, timeout):
        raise SystemExit("smoke: the screen never settled after %r" % (tag,))
    snap(sess, tag, n, top)


def run_session(sess):
    step(sess, "boot", pause=0.5, n=8)

    step(sess, "ver", cmd="ver", n=4)
    step(sess, "help", cmd="help", n=5)
    step(sess, "ps", cmd="ps", n=8)

    step(sess, "dir /gordonos *.com", cmd="dir /gordonos *.com", n=14)
    step(sess, "dir /music *.mus", cmd="dir /music *.mus", n=6)
    step(sess, "attrib /gordonos/basic.msg", cmd="attrib /gordonos/basic.msg", n=3)
    step(sess, "del /gordonos/basic.msg (refused)", cmd="del /gordonos/basic.msg", n=3)
    step(sess, "fsinfo", cmd="fsinfo", n=3)

    # BASIC: its own screen, the DIR statement, and back to the shell.
    step(sess, "run basic", cmd="run basic", n=6, pause=15.0, timeout=90.0)
    step(sess, "basic dir", cmd="dir", n=10, pause=15.0, timeout=120.0)
    # Its messages come from the REU file basic.msg: an error in direct mode, one
    # raised by a program (" in line N"), and INPUT's complaint about extra data.
    step(sess, "basic: an error", cmd="print 1/0", n=3)
    step(sess, "basic: a program line", cmd="10 print 1/0", n=2, pause=1.0)
    step(sess, "basic: error in line", cmd="run", n=3)
    step(sess, "basic: an input line", cmd="10 input a", n=2, pause=1.0)
    step(sess, "basic: run the input", cmd="run", n=2)
    step(sess, "basic: extra ignored", cmd="1,2", n=4)
    step(sess, "exit basic", cmd="exit", n=6, pause=8.0, timeout=60.0)

    # A task: the display goes to it, the F-key brings the shell back, `view`
    # hands the display over again, and `kill` ends it.
    step(sess, "run sprdemo", cmd="run sprdemo", n=4, pause=4.0)
    sess.focus(1)                     # the F-key path back to the shell
    if not settle(sess, 1.0, 30.0):
        raise SystemExit("smoke: the screen never settled after the F-key switch")
    snap(sess, "shell after the F-key", 5)
    step(sess, "ps with a task", cmd="ps", n=8)
    states = sess.task_states()
    task = next((i for i, st in enumerate(states)
                 if i > 1 and st == TA_ALIVE), None)
    if task is None:
        raise SystemExit("smoke: run sprdemo left no runnable task to view")
    step(sess, "view %d" % task, cmd="view %d" % task, n=3, pause=4.0)
    sess.note("kbFocus while viewing task %d: %02x"
              % (task, sess.peek("kbFocus")[0]))
    sess.focus(1)
    if not settle(sess, 1.0, 30.0):
        raise SystemExit("smoke: the screen never settled after switching back")
    snap(sess, "shell after the round trip", 6)
    step(sess, "kill %d" % task, cmd="kill %d" % task, n=4, pause=3.0)
    step(sess, "ps after the kill", cmd="ps", n=8)

    # A load that cannot fit: gortris is pinned in the middle of the pool, so
    # grpaint has no run however much is evicted -- the shell must refuse it with
    # a message and stay as it is, not be swapped out and restarted.
    step(sess, "run gortris", cmd="run gortris", n=3, pause=6.0)
    sess.focus(1)
    if not settle(sess, 1.0, 30.0):
        raise SystemExit("smoke: the screen never settled after the F-key switch")
    snap(sess, "shell beside gortris", 3)
    step(sess, "run grpaint (no room)", cmd="run grpaint smoke", n=3, pause=6.0)
    states = sess.task_states()
    game = next((i for i, st in enumerate(states) if i > 1 and st == TA_ALIVE), None)
    if game is None:
        raise SystemExit("smoke: run gortris left no task to kill")
    step(sess, "kill gortris", cmd="kill %d" % game, n=3, pause=3.0)
    step(sess, "ps after gortris", cmd="ps", n=8)

    # A new tune asked for as a pair: both working files are made at start-up, so
    # the head shows the left half with no "? no scratch", and V
    # reaches the right half. Nothing is edited, so Q leaves at once.
    step(sess, "run musedit, a new pair", cmd="run musedit smkpair 2", n=1,
         pause=10.0, timeout=90.0, top=True)
    step(sess, "musedit: V to half 2", keys=["v"], n=1, pause=3.0, top=True)
    step(sess, "musedit: quit", keys=["q"], n=4, pause=4.0)

    # The pool listing: the shell, its two resident libraries and the free total.
    # `pool` takes no keypress, so nothing may be typed after it -- a key left
    # standing in the shell's line buffer becomes the first character of the next
    # command, and a line that starts with a space is silently ignored.
    step(sess, "pool", cmd="pool", n=8, pause=4.0)

    # The Prolog interpreter: the largest task in the image (112 of the 115 pool
    # pages, ten overlays behind one window), its own screen, the banner and the
    # `?-` prompt, one query answered, and `halt.` back to the shell. It makes
    # prolog.db in the REU on this first run, which is why it goes last.
    step(sess, "run prolog", cmd="run prolog", n=3, timeout=180.0, top=True,
         expect=("GordonProlog", "?-"))
    step(sess, "prolog: a query", cmd="X is 2 + 3 * 4.", n=3, timeout=90.0,
         top=True, expect="X = 14.")
    step(sess, "prolog: halt", cmd="halt.", n=6, pause=8.0, timeout=90.0)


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
              if l.startswith("   ") and any(ch.isalpha() for ch in l)), None)
    if n is None:
        print("FAIL  the golden holds no screen line with a letter to change")
        return False
    line = lines[n]
    pos = next(p for p, ch in enumerate(line) if ch.isalpha())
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
    failed = True
    try:
        run_session(sess)
        sess.flush()
        run_text = "\n".join(sess.log) + "\n"
        if update:
            golden.parent.mkdir(parents=True, exist_ok=True)
            golden.write_text(run_text, encoding="utf-8", newline="\n")
            print("wrote %s (%d lines)" % (golden, len(run_text.splitlines())))
            failed = False
        elif not golden.is_file():
            print("smoke: no golden at %s -- run once with --update" % golden)
        else:
            diff = compare(golden.read_text(encoding="utf-8"), run_text)
            if diff:
                print(diff)
                print("smoke: FAILED -- the screens differ from %s" % golden)
            else:
                print("smoke: the session matches the golden (%d lines)"
                      % len(run_text.splitlines()))
                failed = False
    finally:
        sess.close(keep=failed)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
