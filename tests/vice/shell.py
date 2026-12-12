"""The shell's printed text: every message the shell can reach, on one screen each.

    python tests/vice/shell.py --image temp/REU-x.bin [--prg ... --sym ...] [--out ...]

The shell reads its messages out of the REU file `shell.msg` (assets/ui/
shell-msgs.txt), so this walks the paths that print one -- the help line, the
loader's refusals, the pool listing, the batch runner's -- and records the screen
after each. Run it on two builds and diff the logs: the text must be identical,
which is the whole point of moving it.

`--no-file` boots the same image with `shell.msg` REMOVED (see --strip): the shell
must still start, still say "? no msgs" for a message it cannot read, and still
report a filesystem failure with the text it carries itself ("? no fs", "? not
found"). Build the stripped image once with:

    python tools/reufs.py -i temp/REU-nofile.bin rm shell.msg
"""
import time

from vicetest import Session, arg_parser, RETURN

a = arg_parser(__doc__, "vice-shell.txt").parse_args()
s = Session(a)
try:
    s.snap("boot", 6)

    s.cmd("help", 2); s.snap("help (S_HELP1..3)", 4)
    s.cmd("ver", 2); s.snap("ver", 3)
    s.cmd("me", 2); s.snap("me", 3)

    # run: no argument, then a name that is not in the filesystem (the loader's
    # "? no fs or not found" is resident: the file it would be read from is the
    # thing that failed), then one with no extension.
    s.cmd("run", 2); s.snap("run (S_RUN_USE)", 4)
    s.cmd("run nosuchfile", 3); s.snap("run nosuchfile (resident)", 4)
    s.cmd("run shell", 2); s.snap("run shell (S_DOT_C)", 4)

    # runbatch: no argument, then a name with no extension, then a missing file.
    s.cmd("runbatch", 2); s.snap("runbatch (S_RB_USE)", 4)
    s.cmd("runbatch x", 2); s.snap("runbatch x (S_RB_EXT)", 4)
    s.cmd("runbatch nosuch.bat", 3); s.snap("runbatch nosuch.bat (resident)", 4)

    # view: a slot that holds nothing.
    s.cmd("view 9", 2); s.snap("view 9 (S_VIEW_BAD)", 4)

    # fsinfo: the active filesystem, its bank count and its free size.
    s.cmd("fsinfo", 3); s.snap("fsinfo (S_FS_ACTIVE + S_SIZE)", 4)

    # pool: the header, the separator, the per-row type words and the totals, then
    # the press-any-key prompt that holds the listing on the screen.
    s.keys(list("pool") + [RETURN]); time.sleep(3)
    s.snap("pool (S_POOL_PAGES/HDR2/LIST_SEP/rows)", 8)
    s.keys([0x20]); time.sleep(1); s.snap("pool after a key", 6)

    # a command that runs and comes back, so the prompt path is exercised after
    # every message above.
    s.cmd("dir *.mus", 3); s.snap("dir *.mus (unchanged: a task's own text)", 10)
    s.cmd("type thetune.mus", 3); s.snap("type thetune.mus (unchanged)", 4)

    # the shell keeps its own surface: it is still the one displayed and alive.
    s.note("shell slot 1 state: %02x (2 = alive)" % s.task_states()[1])
    s.note("kbFocus: %02x" % s.peek("kbFocus")[0])
finally:
    s.close()
