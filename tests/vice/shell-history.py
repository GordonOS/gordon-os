"""F1: the prompt line's history and completion, driven in VICE.

CRSR-up walks back through the lines already entered, CRSR-down forward and then
to the empty line, and the left-arrow key completes the line's last word from the
REU directory -- only when exactly one entry starts with it, and only when the
result still fits the 79-character line. A line entered twice in a row is kept
once. (CTRL is not scanned by the kernel, so CTRL+R would just be the letter r.)

The key codes are the ones the kernel's keyTable gives: CRSR-down is $84 (the
unshifted key) and CRSR-up $85 (shifted), so a real keyboard behaves the same.

The bottom-row cases fill the screen first: a 45-character line wraps off the last
row and scrolls the screen, and the editor and the shell's recall both have to
follow the line up a row.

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
UP, DOWN, ARROW_LEFT, HOME = 0x85, 0x84, 0x1f, 0x82


def main():
    args = vicetest.arg_parser("F1 shell history and completion", "vice-shell-history.log").parse_args()
    sess = vicetest.Session(args)
    fails = []

    def raw_line():
        lines = [l for l in sess.screen() if l.strip()]
        return lines[-1].rstrip() if lines else ""

    def line():
        return raw_line().strip()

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
    check("recall keeps the cwd prompt prefix", "/>me", got=raw_line())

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

    # the same line twice in a row is kept once
    sess.cmd("me")
    sess.keys([UP])
    sess.snap("up after a repeated line")
    check("up recalls the repeated line", "me")
    sess.keys([UP])
    sess.snap("up again")
    check("the line before it is next, not a second copy", "ver")
    sess.keys([DOWN, DOWN])
    sess.snap("back to the empty line")

    # completion: one entry starts `gor`; none starts with `g` alone
    sess.keys(list("run gort") + [ARROW_LEFT])
    sess.snap("complete unique")
    check("the left arrow completes to the file name", "run gortris")
    check("completion redraws the cwd prompt prefix", "/>run gortris", got=raw_line())

    sess.keys([DEL] * 14)
    sess.snap("erased")

    sess.keys(list("run g") + [ARROW_LEFT])
    sess.snap("complete ambiguous")
    check("the left arrow leaves an ambiguous word alone", "run g")

    sess.keys([DEL] * 6)

    # a completion that would pass 79 characters leaves the line alone
    sess.keys(list("x" * 72 + " grk") + [ARROW_LEFT])
    sess.snap("complete past the line's end")
    tail = " ".join(sess.screen()[-3:])
    check("a too-long completion leaves the word as typed", " grk", got=tail)
    ok = "grknoid" not in tail
    print("  %-46s %s" % ("... and does not splice the name in", "ok" if ok else "FAIL"), flush=True)
    if not ok:
        fails.append("too-long completion spliced")
    sess.keys([DEL] * 76)
    sess.snap("erased")

    # bottom row: fill the screen, so the prompt is on the last row
    for _ in range(9):
        sess.cmd("ver", 1.0)
    long_line = "z" * 45
    sess.cmd(long_line, 2.0)                    # typed past the last row, then entered
    sess.keys([UP])
    sess.snap("recall a 45-character line on the bottom row")
    rows = sess.screen()
    check("recall: the prompt sits at row 23 column 0", "/>", got=rows[23][:2])
    check("recall: the line's first 38 cells follow the prompt on row 23", "z" * 38, got=rows[23])
    check("recall: its last 7 cells are on row 24", "zzzzzzz", got=rows[24])
    sess.keys([DOWN])
    sess.snap("back to the empty line from a wrapped recall")
    rows = sess.screen()
    ok = "zzzzz" not in rows[23] and "zzzzz" not in rows[24]
    print("  %-46s %s  (%r | %r)" % ("the wipe clears both rows", "ok" if ok else "FAIL",
                                       rows[23].strip(), rows[24].strip()), flush=True)
    if not ok:
        fails.append("wrapped recall not wiped")

    # the editor: type past the last row, HOME, and the start of the line is row 23
    sess.keys(list("q" * 45) + [HOME] + ["k"])
    sess.snap("HOME after typing past the bottom row")
    rows = sess.screen()
    check("HOME goes to the line's real start after the prompt (row 23)",
          "kqqq", got=rows[23][2:6])
    sess.keys([RETURN])

    sess.cmd("ver")
    sess.snap("still alive")
    recent = " ".join(sess.screen()[-6:])
    check("the shell still runs commands", "gordonOS", got=recent)

    sess.close()
    print("shell history/completion: %s" % ("all correct" if not fails else "%d FAILURE(S)" % len(fails)))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
