"""basic's paths end to end, for comparing two builds of basic.tsk: every graphics
statement in program mode (PLOT, LINE, BOX, FILLBOX, CIRCLE, ELLIPSE, FLOOD, GCHAR,
GTEXT, GDEF/GLYPH, PRINTAT, LOCATE, the colours and GETPIXEL), the x/y range errors
in hires and multicolour with BOX and FILLBOX after them, SCROLL/SCROLLBY/SHADOW/
CURSOR, arithmetic and FP functions, DEF FN, the string functions and LEFT$'s
function-call error, program edits that move blocks both ways (35 lines, a line 5
inserted in front of them, a line replaced, lines deleted), LIST ranges including a
malformed one, SAVE/LOAD with their refusals, DIR, the line editor's keys (left,
right, DEL, INS, a wrapped line, CRSR-up onto it, HOME, CRSR-down) and INPUT.

After each step the log holds the whole screen (the block cursor's cell shown as
`#`, so an idle screen settles), the border and background colours, and after the
drawing steps a hash of the bitmap. The session checks nothing itself: run it on two
images and diff the logs. Any difference is a change in behaviour, apart from timing
(keys arrive while the machine runs).

    python tests/vice/basic-paths.py --image temp/REU-base.bin --out temp/bpaths-base.txt --port 6531
    python tests/vice/basic-paths.py --image temp/REU-test.bin --out temp/bpaths-new.txt --port 6532
    git diff --no-index temp/bpaths-base.txt temp/bpaths-new.txt
"""
import hashlib
import time

from vicetest import Session, arg_parser, RETURN, DEL, STOP

UP, DOWN, RIGHT, LEFT, HOME, INS = 0x85, 0x84, 0x86, 0x87, 0x82, 0x88
TAIL = 0x07E8   # the video matrix's tail: cursor col, row, shown

a = arg_parser(__doc__, "vice-basic-paths.txt").parse_args()
s = Session(a)


def screen_masked():
    rows = s.screen()
    col, row, shown = s.rd(TAIL, 3)
    rows = rows + [""] * (25 - len(rows))
    if shown and row < 25:
        r = rows[row].ljust(40)
        rows[row] = (r[:col] + "#" + r[col + 1:]).rstrip()
    return rows


def step(tag, wait=1.5, bitmap=False):
    time.sleep(wait)
    rows = screen_masked()
    s.log.append("== " + tag)
    s.log.extend("   |" + l for l in rows)
    extra = "d020=%x d021=%x" % (s.rd(0xD020)[0] & 15, s.rd(0xD021)[0] & 15)
    if bitmap:
        extra += " bitmap=" + hashlib.sha1(s.rd(0x2000, 8000)).hexdigest()[:16]
    s.log.append("   " + extra)
    s.flush()
    print("step:", tag, flush=True)


def line(text, wait=0.6):
    s.keys(list(text))
    time.sleep(0.2)
    s.keys([RETURN])
    time.sleep(wait)


try:
    s.cmd("run basic", 10)
    step("started", 2)

    # --- graphics in program mode ---------------------------------------------
    for t in ['10 mode 0:cls:cursor 0',
              '20 plot 10,10,1:line 0,0,100,50,1',
              '30 box 20,60,50,30,1:fillbox 90,60,40,30,1',
              '40 circle 200,50,20,1:ellipse 250,120,30,15,1',
              '50 box 150,150,40,30,1:flood 160,160,1',
              '60 gchar 8,170,"a",1:gtext 20,180,1,"hello"',
              '70 gdef 1,255,129,129,129,129,129,129,255',
              '80 locate 0,22:glyph 1:printat 5,23,7,"at"',
              '90 locate 0,24:print getpixel(10,10);getpixel(30,70);getpixel(100,70);getpixel(5,5);',
              '100 colour 14:border 6:pen1 2:pen2 3:pen3 4:pen0 0',
              '110 goto 110']:
        line(t)
    s.cmd("run", 8)
    step("graphics program", 1, bitmap=True)
    s.keys([STOP]); time.sleep(1.5)
    s.cmd("cursor 1", 1)
    step("after break")

    # --- range errors, then BOX and FILLBOX each drawing its own shape ----------
    s.cmd("cls", 1)
    s.cmd("fillbox 10,250,10,10,1", 1)
    s.cmd("box 400,10,10,10,1", 1)
    s.cmd("box 10,10,30,30,1:print getpixel(20,20)", 1.5)
    s.cmd("fillbox 100,10,30,30,1:print getpixel(110,20)", 1.5)
    s.cmd("box 10,100,30,30,1:print getpixel(20,110)", 1.5)
    step("box/fillbox after errors", 1, bitmap=True)
    s.cmd("mode 1:plot 159,10,2:print getpixel(159,10)", 1.5)
    s.cmd("plot 160,10,2", 1)
    s.cmd("mode 0", 1)
    step("multicolour range")

    # --- scrolling, shadow, cursor ----------------------------------------------
    s.cmd("cls:for i=1 to 12:print i:next", 2)
    s.cmd("scroll 2,10", 1)
    s.cmd("scrollby 1:scrollby -1:scrollby 2:scrollby 0", 1.5)
    s.cmd("scroll 0,24:shadow 0:shadow 1:cursor 0:cursor 1", 1)
    step("scroll and shadow")

    # --- arithmetic, functions, strings -----------------------------------------
    s.cmd("new", 1)
    s.cmd("cls", 1)
    s.cmd("print 7/2;log(10);tan(1);atn(1);sin(1);cos(1);sqr(2);exp(1)", 2)
    s.cmd("10 def fna(x)=x*2+1:print fna(3);fna(-2):print fnb(1)", 1)
    s.cmd("run", 2)
    s.cmd("new", 1)
    s.cmd('a$="abc":print a$;len(a$);left$(a$,2);right$(a$,2);mid$(a$,2,1)', 1.5)
    s.cmd('print left$("abc",0)', 1.5)
    step("functions and strings")

    # --- program edits: block moves up and down ---------------------------------
    s.cmd("new", 1)
    for n in range(100, 135):
        line('%d rem ' % n + "x" * 24, 0.35)
    line('5 b$="xyz"+"q":dim q(20):for i=0 to 20:q(i)=i*i:next:print b$;q(20)', 0.8)
    line('110 rem replaced', 0.6)
    line('120', 0.6)
    s.cmd("run", 3)
    s.cmd("cls:list 5-110", 3)
    step("edits, run, list n-m")
    s.cmd("cls:list 130-", 2)
    s.cmd("list 100-105x", 1.5)
    s.cmd("list -101", 2)
    step("list ranges")
    line('5', 0.8)
    s.cmd("cls:list -105", 2)
    s.cmd("print fre(0)", 1.5)
    step("line 5 deleted")

    # --- save / load / dir ------------------------------------------------------
    s.cmd("cls", 1)
    s.cmd('save "bpaths"', 4)
    s.cmd('save ""', 2)
    s.cmd('new', 1)
    s.cmd('load "nosuchfile"', 3)
    s.cmd('load ""', 2)
    step("save and load errors")
    s.cmd("cls", 1)
    s.cmd('load "bpaths"', 4)
    s.cmd("list 100-102", 2)
    step("save and load")
    s.cmd("cls:dir x", 2)
    s.cmd("dir", 4)
    step("dir")

    # --- the line editor --------------------------------------------------------
    s.cmd("cls", 1)
    s.keys(list("print 12345"))
    s.keys([LEFT, LEFT, LEFT, DEL, INS])
    s.keys(list("9"))
    s.keys([RIGHT, RIGHT, RIGHT])
    s.keys([RETURN]); time.sleep(1)
    line('print "' + "abcdefghij" * 5 + '"', 1.2)
    s.keys([UP, UP, UP, UP]); time.sleep(0.4)
    s.keys([RETURN]); time.sleep(1.2)
    s.keys([HOME]); time.sleep(0.4)
    s.keys([DOWN, DOWN]); time.sleep(0.4)
    s.keys([RETURN]); time.sleep(1.2)
    step("editor keys")
    s.cmd('10 input a$,b:print a$;b', 1)
    s.cmd("run", 1.5)
    s.keys(list("hi,7")); s.keys([RETURN]); time.sleep(1.5)
    step("input")
    s.cmd("exit", 4)
    step("exit")
    s.note("task states: %s" % s.task_states())
finally:
    s.close()
