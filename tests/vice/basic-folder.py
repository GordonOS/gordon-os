"""BASIC SAVE/LOAD use the /basic folder, including when BASIC starts from a nested cwd."""
import sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import vicetest  # noqa: E402

RETURN = vicetest.RETURN

def main():
    args = vicetest.arg_parser("basic folder", "vice-basic-folder.log").parse_args()
    sess = vicetest.Session(args)
    fails = []
    def check(tag, want, got):
        ok = bool(want) if isinstance(want, bool) else (want in got)
        print("  %-46s %s  (%r)" % (tag, "ok" if ok else "FAIL", got[-160:]), flush=True)
        if not ok:
            fails.append(tag)
    try:
        out = "\n".join(sess.screen())
        check("boot reaches root shell", "/>", out)
        sess.cmd("cd /music", 3)
        out = "\n".join(sess.screen())
        check("cd /music changes the prompt", "/music>", out)
        sess.cmd("run basic", 10)
        sess.keys(list('10 print 7') + [RETURN]); time.sleep(1)
        sess.keys(list('save "bfold"') + [RETURN]); time.sleep(2)
        out = "\n".join(sess.screen())
        check("BASIC SAVE succeeds", "saved", out.lower())
        sess.keys(list("new") + [RETURN]); time.sleep(1)
        sess.keys(list('load "bfold"') + [RETURN]); time.sleep(2)
        sess.keys(list("run") + [RETURN]); time.sleep(2)
        out = "\n".join(sess.screen())
        check("BASIC LOAD finds the saved program and RUN prints 7", "7", out)
        sess.keys(list("exit") + [RETURN]); time.sleep(5)
        sess.cmd("dir /basic", 4)
        out = "\n".join(sess.screen())
        check("SAVE placed bfold.bas in /basic", "bfold.bas", out)
        check("shell cwd stayed in /music", "/music>", out)
        sess.cmd("dir /", 4)
        out = "\n".join(sess.screen()[-14:])
        row = [l for l in out.splitlines() if l.strip().startswith("bfold.bas")]
        check("bfold.bas is not in the root", not row, out[-240:])
    finally:
        sess.close()
    print("basic folder: %s" % ("all correct" if not fails else "%d FAILURE(S)" % len(fails)))
    return 1 if fails else 0

if __name__ == "__main__":
    sys.exit(main())
