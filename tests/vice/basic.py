"""basic from a fresh boot: INPUT, a FOR loop, and RUN/STOP breaking a running
program (the Ctrl-C check that EhBASIC's ccflag/vec_cc drive). Then the colours:
PEN0 (kSetGfxColor) reaches $D021 at the next frame start, and a POKE to the border
register stays (the kernel applies colours only when one changes).

    python tests/vice/basic.py --image temp/REU-x.bin
"""
import time

from vicetest import Session, arg_parser, RETURN, STOP

a = arg_parser(__doc__, "vice-basic.txt").parse_args()
s = Session(a)
try:
    s.cmd("run basic", 10)
    s.snap("basic started", 6)
    s.keys(list('10 input a$:print "got ";a$') + [RETURN]); time.sleep(1)
    s.cmd("run", 2); s.snap("INPUT prompt", 3)
    s.keys(list("hello") + [RETURN]); time.sleep(1.5); s.snap("INPUT answered", 4)
    s.keys(list("10 for i=1 to 3:print i*i:next") + [RETURN]); time.sleep(1)
    s.cmd("run", 3); s.snap("FOR loop", 6)
    s.keys(list("10 i=i+1:goto 10") + [RETURN]); time.sleep(1)
    s.cmd("run", 3)
    s.keys([STOP]); time.sleep(2); s.snap("RUN/STOP breaks the loop", 4)
    s.keys(list("print i>0") + [RETURN]); time.sleep(1.5); s.snap("the loop ran (-1 = true)", 3)
    text = " ".join(s.screen()).lower()
    s.note("got hello: %s; break in line 10: %s" % ("got hello" in text, "break in line 10" in text))
    s.cmd("pen0 3", 1.0)
    s.note("PEN0 3 reaches $D021: %s" % ((s.rd(0xD021)[0] & 0x0F) == 3))
    s.cmd("poke 53280,5", 1.5)
    s.note("POKE 53280,5 stays on $D020: %s" % ((s.rd(0xD020)[0] & 0x0F) == 5))
    s.note("task states: %s" % s.task_states())
finally:
    s.close()
