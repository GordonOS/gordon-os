"""Phase 3 shell config: shell.cfg aliases and runbatch arguments in VICE."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import vicetest  # noqa: E402


def main():
    args = vicetest.arg_parser("shell aliases and runbatch args", "vice-shell-config.log").parse_args()
    sess = vicetest.Session(args)
    fails = []

    def check(tag, want, got):
        ok = want in got
        print("  %-44s %s  (%r)" % (tag, "ok" if ok else "FAIL", got[-160:]), flush=True)
        sess.log.append("check %-40s want %r -> %s" % (tag, want, "ok" if ok else "FAIL"))
        if not ok:
            fails.append(tag)

    sess.cmd("ls /gordonos *.com", 4)
    out = "\n".join(sess.screen())
    sess.snap("alias ls=dir with argument")
    check("alias ls runs dir and keeps the argument", "56 file(s)", out)

    sess.cmd("lsh /gordonos *.com", 4)
    out = "\n".join(sess.screen())
    sess.snap("alias lsh=dir -h with argument")
    check("alias lsh runs dir -h with the argument", "56 file(s)", out)

    sess.cmd("ll /gordonos *.com", 4)
    out = "\n".join(sess.screen())
    sess.snap("alias ll=dir /w with argument")
    check("alias ll runs dir /w with the argument", "56 file(s)", out)

    sess.cmd("alias q=ver", 3)
    sess.cmd("q", 3)
    out = "\n".join(sess.screen())
    sess.snap("alias command adds q=ver on the fly")
    check("alias command adds an alias used by the next command", "gordonOS v1.2pr", out)

    sess.cmd("alias ls=dir -h", 3)
    sess.cmd("alias", 3)
    out = "\n".join(sess.screen())
    sess.snap("alias command updates ls and lists aliases")
    check("alias command updates an existing alias and lists name=value",
          "ls=dir -h", out)

    sess.cmd("alias w=wait", 3)
    sess.cmd("alias", 3)
    out = "\n".join(sess.screen())
    sess.snap("alias command adds a fifth alias")
    check("alias command is not limited to four aliases", "w=wait", out)

    sess.cmd("runbatch args one two", 3)
    out = "\n".join(sess.screen())
    sess.snap("runbatch args $1 $2")
    check("runbatch passes $1 and $2 to batch lines", "one two", out)

    sess.close()
    print("shell config/args: %s" % ("all correct" if not fails else "%d FAILURE(S)" % len(fails)))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
