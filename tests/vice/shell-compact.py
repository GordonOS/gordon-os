"""The shell's messages after `compact` moves `shell.msg`.

The shell holds a copy of where `shell.msg` lives (its MSGREC record) and reads one
message slot at a time from there. `compact` moves file data down over the gaps
deleted files leave, so the shell resolves the file again before each command. This
deletes the image's first file (`basic.tsk`, so everything after it moves), runs
`compact`, and checks that the help line and the pool header still read as text.

    python tests/vice/shell-compact.py --image temp/REU-x.bin

The session boots a copy of the image, so deleting a file here changes nothing on
disk.
"""
import sys

from vicetest import Session, arg_parser

a = arg_parser(__doc__, "vice-shell-compact.txt").parse_args()
s = Session(a)
fails = []


def check(tag, want, rows=8):
    text = " ".join([l for l in s.screen() if l.strip()][-rows:])
    ok = want in text
    s.note("%-44s %s" % (tag, "ok" if ok else "FAIL"))
    if not ok:
        fails.append(tag)


try:
    s.cmd("help", 2); s.snap("help before", 4)
    check("help reads before compact", "help cls view run exit print")
    s.cmd("mkdir cdir", 3); s.snap("mkdir cdir", 3)
    s.cmd("mkdir cdir/sub", 3); s.snap("mkdir cdir/sub", 3)
    s.cmd("copy boot.bat cdir/t.bat", 4); s.snap("copy into cdir", 3)
    s.cmd("mkdir ctmp", 3); s.snap("mkdir ctmp", 3)
    s.cmd("rmdir ctmp", 3); s.snap("rmdir ctmp (dir tombstone)", 3)
    s.cmd("attrib -r /gordonos/basic.tsk", 3); s.snap("attrib -r /gordonos/basic.tsk", 3)
    s.cmd("del /gordonos/basic.tsk", 3); s.snap("del /gordonos/basic.tsk", 3)
    s.cmd("compact", 60); s.snap("compact", 8)
    s.cmd("dir /cdir", 5); s.snap("dir /cdir after compact", 8)
    check("directories survive compact", "sub", rows=10)
    check("files inside directories survive compact", "t.bat", rows=10)
    s.cmd("type /cdir/t.bat", 4); s.snap("type /cdir/t.bat", 6)
    check("a nested file still reads after compact", "speed", rows=10)
    s.cmd("compact", 15); s.snap("compact again", 4)
    check("directory and file tombstones were purged", "already compact", rows=6)
    s.cmd("help", 2); s.snap("help after compact", 4)
    check("help reads after compact moved shell.msg", "help cls view run exit print")
    s.cmd("pool", 3); s.snap("pool after compact", 8)
    check("the pool header reads after compact", " pages", rows=12)
    s.note("task states: %s" % s.task_states())
finally:
    s.close()
print("shell after compact: %s" % ("all correct" if not fails else "%d FAILURE(S)" % len(fails)))
sys.exit(1 if fails else 0)
