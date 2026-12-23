"""VICE directory command suite: mkdir, rmdir, cd, pwd and dir paths."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import vicetest  # noqa: E402


def main():
    args = vicetest.arg_parser("directory commands", "vice-directory-commands.log").parse_args()
    sess = vicetest.Session(args)
    fails = []

    def check(tag, want, got):
        ok = bool(want) if not isinstance(want, str) else (want in got)
        print("  %-44s %s  (%r)" % (tag, "ok" if ok else "FAIL", got[-160:]), flush=True)
        sess.log.append("check %-40s want %r -> %s" % (tag, want, "ok" if ok else "FAIL"))
        if not ok:
            fails.append(tag)

    def run(text, wait=3):
        sess.cmd(text, wait)
        return "\n".join(sess.screen())

    out = run("pwd")
    sess.snap("pwd at root")
    check("pwd at root prints /", "/", out)
    check("root prompt shows the cwd prefix", "/>", out)

    out = run("mkdir testdir")
    sess.snap("mkdir testdir")
    check("mkdir creates a directory", "created", out)

    out = run("mkdir testdir")
    sess.snap("mkdir duplicate")
    check("mkdir duplicate reports exists", "? exists", out)

    out = run("dir /testdir", 5)
    sess.snap("dir into testdir")
    check("dir /testdir resolves the path", "0 file(s)" in out, out)

    run("cd testdir", 4)
    out = run("pwd")
    sess.snap("pwd in /testdir")
    check("cd changes cwd and pwd prints /testdir", "/testdir", out)
    check("prompt prefix follows cd into /testdir", "/testdir>", out)

    out = run("mkdir sub")
    check("mkdir creates a nested directory", "created", out)
    run("cd sub")
    out = run("pwd")
    sess.snap("pwd in /testdir/sub")
    check("pwd prints /testdir/sub", "/testdir/sub", out)
    check("prompt prefix shows the nested cwd", "/testdir/sub>", out)

    out = run("rmdir /testdir/sub")
    sess.snap("rmdir current dir refused")
    check("rmdir refuses the current directory", "? in use", out)

    out = run("cd /")
    sess.snap("cd back to root")
    check("prompt prefix returns to / after cd /", "/>", out)
    out = run("rmdir /testdir")
    sess.snap("rmdir non-empty refused")
    check("rmdir refuses a non-empty directory", "? not empty", out)

    out = run("rmdir /testdir/sub")
    sess.snap("rmdir empty subdir")
    check("rmdir removes an empty nested directory", "removed", out)
    out = run("rmdir testdir")
    sess.snap("rmdir empty testdir")
    check("rmdir removes the root test directory", "removed", out)

    out = run("rmdir missing")
    check("rmdir missing reports not found", "? not found", out)
    out = run("dir /missing")
    check("dir missing path reports bad path", "? bad path", out)

    sess.close()
    print("directory commands: %s" % ("all correct" if not fails else "%d FAILURE(S)" % len(fails)))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
