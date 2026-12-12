"""The shell with `shell.msg` MISSING: it must start, and say what it can.

    python tests/vice/shell-nofile.py --image temp/REU-nofile.bin [...]

Build the image by removing the file from a good one:

    python tools/reufs.py -i temp/REU-test.bin export temp/fs
    copy temp/REU-test.bin temp/REU-nofile.bin
    python tools/reufs.py -i temp/REU-nofile.bin rm shell.msg

What this checks is the trap the move has to survive: the shell's text lives in a
file, so a message that cannot be read says "? no msgs" -- and the messages that
describe a BROKEN filesystem ("no fs", "? not found", "? no fs or not found") are
carried in the task itself, so they still say what went wrong instead of asking
for a file that is the thing that failed.
"""
import time

from vicetest import Session, arg_parser, RETURN

a = arg_parser(__doc__, "vice-shell-nofile.txt").parse_args()
s = Session(a)
try:
    s.snap("boot (no shell.msg: the prompt is resident)", 6)
    s.cmd("help", 2); s.snap("help with no message file", 4)
    s.cmd("fsinfo", 3); s.snap("fsinfo (its own text: the filesystem is fine)", 4)
    s.cmd("run", 2); s.snap("run with no message file", 4)
    s.cmd("run nosuchfile", 3); s.snap("run nosuchfile (resident text)", 4)
    s.cmd("runbatch nosuch.bat", 3); s.snap("runbatch nosuch.bat (resident text)", 4)
    s.cmd("ver", 2); s.snap("ver still works", 3)
    s.note("shell slot 1 state: %02x (2 = alive)" % s.task_states()[1])
finally:
    s.close()
