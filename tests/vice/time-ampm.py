"""`time` sets the CIA #1 TOD in 12-hour and 24-hour form, and shows AM and PM right.

    python tests/vice/time-ampm.py --image temp/REU-test.bin [...]

The TOD keeps the 6526 datasheet's hours: BCD 1-12 with bit 7 set for PM. For each
argument the session reads the hours register ($DC0B, read with no side effects, so
the TOD's latch is untouched) and the line `time` prints, and checks both:

* with am/pm the hours are 01-12, with or without a space before the suffix;
* without a suffix they are 24-hour, 00-23 (00 is 12 AM, 12 is 12 PM);
* 12 o'clock lands with the flag asked for -- a written 12 does not keep its flag, so
  kSetTime rolls over into it from 11:59:59.9;
* 11:59:59 PM rolls over to 12 AM, and 11:59:59 AM to 12 PM;
* hours, minutes or seconds out of range are refused with the usage line.

Exits 1 on the first mismatch.
"""
import re
import sys
import time

from vicetest import Session, arg_parser

TOD_HR = 0xDC0B
SHOWN = re.compile(r"(\d\d):(\d\d):(\d\d) ([AP])M")

# argument, the hours byte it stores, then the hours, minutes and A/P `time` shows
SETS = [
    ("030000am",   0x03, "03", "00", "A"),
    ("030000pm",   0x83, "03", "00", "P"),
    ("030000 pm",  0x83, "03", "00", "P"),
    ("093045 am",  0x09, "09", "30", "A"),
    ("120000am",   0x12, "12", "00", "A"),
    ("120000pm",   0x92, "12", "00", "P"),
    ("123400am",   0x12, "12", "34", "A"),
    ("123400pm",   0x92, "12", "34", "P"),
    ("000000",     0x12, "12", "00", "A"),
    ("013015",     0x01, "01", "30", "A"),
    ("120000",     0x92, "12", "00", "P"),
    ("150000",     0x83, "03", "00", "P"),
    ("233000",     0x91, "11", "30", "P"),
]
BAD = ["130000pm", "000000am", "240000", "126000", "120060", "030000xm", "030000pm x"]
# set, wait, then the hours byte, the hours, minutes and A/P after the rollover
ROLL = [
    ("115959pm", 0x12, "12", "00", "A"),
    ("115959am", 0x92, "12", "00", "P"),
]

a = arg_parser(__doc__, "vice-time-ampm.txt").parse_args()
s = Session(a)
fails = 0


def check(tag, ok, detail):
    global fails
    s.note("%s %s: %s" % ("ok  " if ok else "FAIL", tag, detail))
    if not ok:
        fails += 1


def shown():
    for line in reversed(s.screen()):
        m = SHOWN.search(line)
        if m:
            return m.group(1), m.group(2), m.group(4)
    return None


try:
    for arg, hr, hh, mm, ap in SETS:
        s.cmd("cls", 1.0)
        s.cmd("time " + arg, 1.5)
        got = s.rd(TOD_HR)[0]
        s.cmd("time", 1.5)
        show = shown()
        check("time " + arg, got == hr and show == (hh, mm, ap),
              "stored $%02X (want $%02X), shows %s (want %s:%s %sM)" % (got, hr, show, hh, mm, ap))
    for arg in BAD:
        s.cmd("cls", 1.0)
        s.cmd("time " + arg, 1.5)
        refused = any("? time: use hhmmss" in l for l in s.screen())
        check("time " + arg, refused, "refused" if refused else "accepted")
    for arg, hr, hh, mm, ap in ROLL:
        s.cmd("cls", 1.0)
        s.cmd("time " + arg, 2.5)
        got = s.rd(TOD_HR)[0]
        s.cmd("time", 1.5)
        show = shown()
        check("rollover from " + arg, got == hr and show == (hh, mm, ap),
              "stored $%02X (want $%02X), shows %s (want %s:%s %sM)" % (got, hr, show, hh, mm, ap))
    s.snap("last screen", 6)
finally:
    s.close()

s.note("%d failure(s)" % fails)
sys.exit(1 if fails else 0)
