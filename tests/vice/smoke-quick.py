"""A fast headless VICE smoke session: boot, shell, filesystem, C .com and overlay,
a library-backed C demo, a graphics/sprite task and return to the shell.

    python tests/vice/smoke-quick.py --image temp/REU-test.bin
    python tests/vice/smoke-quick.py --image temp/REU-test.bin --update
    python tests/vice/smoke-quick.py --selfcheck

The full nightly session is tests/vice/smoke.py and golden/smoke.txt. This short
profile keeps the representative checks for main-branch pushes and release tags:
boot/version prompt, dir and fsinfo, hello a b, covl (overlays), cfp (fp.lib),
and sprdemo (sprite task) with the F-key return to the shell and kill.

Comparison, screen masking and settle logic are shared with smoke.py; the golden
is tests/vice/golden/smoke-quick.txt.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
GOLDEN = HERE / "golden" / "smoke-quick.txt"

sys.path.insert(0, str(HERE))
import vicetest  # noqa: E402
import smoke  # noqa: E402

RETURN = vicetest.RETURN
TA_ALIVE = 1


def run_session(sess):
    smoke.step(sess, "boot", pause=0.5, n=6)
    smoke.step(sess, "ver", cmd="ver", n=4)
    smoke.step(sess, "dir /gordonos *.com", cmd="dir /gordonos *.com", n=8)
    smoke.step(sess, "fsinfo", cmd="fsinfo", n=3)

    smoke.step(sess, "hello a b", cmd="hello a b", n=10, pause=3.0)
    smoke.step(sess, "covl", cmd="covl", n=8, pause=4.0)
    smoke.step(sess, "cfp", cmd="cfp", n=8, pause=4.0)
    smoke.step(sess, "ps after C demos", cmd="ps", n=6)

    smoke.step(sess, "run sprdemo", cmd="run sprdemo", n=4, pause=4.0)
    sess.focus(1)
    if not smoke.settle(sess, 1.0, 30.0):
        raise SystemExit("smoke-quick: screen never settled after the F-key switch")
    smoke.snap(sess, "shell after the F-key", 5)
    states = sess.task_states()
    task = next((i for i, st in enumerate(states)
                 if i > 1 and st == TA_ALIVE), None)
    if task is None:
        raise SystemExit("smoke-quick: run sprdemo left no runnable task to kill")
    smoke.step(sess, "kill %d" % task, cmd="kill %d" % task, n=4, pause=3.0)
    smoke.step(sess, "ps after the kill", cmd="ps", n=6)


def main():
    argv = sys.argv[1:]
    golden = GOLDEN
    if "--golden" in argv:
        i = argv.index("--golden")
        golden = Path(argv[i + 1])
        del argv[i:i + 2]
    if "--selfcheck" in argv:
        if not golden.is_file():
            print("smoke-quick: no golden at %s -- record one with --update" % golden)
            return 1
        return 0 if smoke.selfcheck(golden.read_text(encoding="utf-8")) else 1

    update = "--update" in argv
    if update:
        argv.remove("--update")
    sys.argv = [sys.argv[0]] + argv
    args = vicetest.arg_parser(__doc__, "vice-smoke-quick.log").parse_args()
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
            print("smoke-quick: no golden at %s -- run once with --update" % golden)
        else:
            diff = smoke.compare(golden.read_text(encoding="utf-8"), run_text)
            if diff:
                print(diff)
                print("smoke-quick: FAILED -- the screens differ from %s" % golden)
            else:
                print("smoke-quick: the session matches the golden (%d lines)"
                      % len(run_text.splitlines()))
                failed = False
    finally:
        sess.close(keep=failed)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
