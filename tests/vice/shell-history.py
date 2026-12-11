"""F1: the prompt line's history and completion, driven in VICE.

Up-arrow walks back through the lines already entered, down-arrow forward and
then to the empty line, and the left-arrow key completes the line's last word
from the REU directory -- only when exactly one entry starts with it. (CTRL is
not scanned by the kernel, so CTRL+R would just be the letter r.)

Every check reads the framebuffer, so "the prompt is showing 'me'" is byte
evidence rather than an expectation. The prompt line is the last non-blank line
on screen: the block cursor sits one cell past the text, so a recalled line is
compared with `in`/`startswith`, never for equality.
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import vicetest  # noqa: E402

RETURN, DEL = vicetest.RETURN, vicetest.DEL
UP, DOWN, ARROW_LEFT = 0x84, 0x85, 0x1f


def main():
    args = vicetest.arg_parser("F1 shell history and completion", "vice-shell-history.log").parse_args()
    sess = vicetest.Session(args)
    fails = []

    def line():
        lines = [l for l in sess.screen() if l.strip()]
        return lines[-1].strip() if lines else ""

    def check(tag, want, got=None):
        got = line() if got is None else got
        ok = want in got
        print("  %-46s %s  (%r)" % (tag, "ok" if ok else "FAIL", got), flush=True)
        sess.log.append("check %-40s want %r got %r -> %s"
                        % (tag, want, got, "ok" if ok else "FAIL"))
        if not ok:
            fails.append(tag)

    def check_not(tag, unwanted):
        got = line()
        ok = unwanted not in got
        print("  %-46s %s  (%r)" % (tag, "ok" if ok else "FAIL", got), flush=True)
        sess.log.append("check %-40s not %r got %r -> %s"
                        % (tag, unwanted, got, "ok" if ok else "FAIL"))
        if not ok:
            fails.append(tag)

    # two commands, so the ring holds something to walk
    sess.cmd("ver")
    sess.snap("ver")
    sess.cmd("me")
    sess.snap("me")

    sess.keys([UP])
    sess.snap("up 1")
    check("up recalls the last line", "me")

    sess.keys([UP])
    sess.snap("up 2")
    check("up again recalls the one before it", "ver")

    sess.keys([UP])
    sess.snap("up 3 (oldest)")
    check("up at the oldest keeps the oldest", "ver")

    sess.keys([DOWN])
    sess.snap("down 1")
    check("down comes back to the newer line", "me")

    sess.keys([DOWN])
    sess.snap("down 2 (empty)")
    check_not("down past the newest gives an empty line", "me")

    # completion: one entry starts `gor`; none starts with `g` alone
    sess.keys(list("run gort") + [ARROW_LEFT])
    sess.snap("complete unique")
    check("the left arrow completes to the file name", "run gortris")

    sess.keys([DEL] * 14)
    sess.snap("erased")

    sess.keys(list("run g") + [ARROW_LEFT])
    sess.snap("complete ambiguous")
    check("the left arrow leaves an ambiguous word alone", "run g")

    sess.keys([DEL] * 6)
    sess.cmd("ver")
    sess.snap("still alive")
    recent = " ".join(sess.screen()[-6:])
    check("the shell still runs commands", "gordonOS", got=recent)

    sess.close()
    print("shell history/completion: %s" % ("all correct" if not fails else "%d FAILURE(S)" % len(fails)))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
