#!/usr/bin/env python3
"""gen-shell-msgs.py -- the shell's printed text, out of its code and into the REU.

The shell is resident almost all the time and is a relocatable task, so a character
of text costs a byte of the pool pages it lives in: its messages are ~800 bytes of
them. They live in one file in the REU filesystem (`shell.msg`) that the shell reads
a slot at a time, so the text is not in the task at all -- and neither is its
addressing: a `printMsg(S_X)` site is 5 bytes (one index, one call) where a
`block + offset` site is 19.

One file, fixed SLOT-byte slots: a slot is longer than every message, so a message's
offset is `index * SLOT` and there is no offset table to read first. `shellMsg` DMAs
one whole slot into its buffer and prints that, so a message needs no copy and the
slot's padding is never read (the buffer's last byte is forced to NUL).

The .bin holds SCREEN CODES, not ASCII -- the shell prints it straight to the screen,
and the two differ for every letter. A lower-case letter is $01-$1A; an upper-case
one is its ASCII code ($41-$5A); everything else passes through. That is exactly what
`.text` under `.encoding "screencode_mixed"` emits, so a message reads the same
whether it is assembled into the task or loaded from the image.

Output, from assets/ui/shell-msgs.txt:

    assets/ui/shell-msgs.bin             the slots, shipped as `shell.msg`
    src/tasks/dynamic/shell-msgs.inc     one S_* index per message

Usage:
    python tools/gen-shell-msgs.py            write both files
    python tools/gen-shell-msgs.py -Check     exit 1 if either is not current
"""

import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "ui", "shell-msgs.txt")
BIN = os.path.join(ROOT, "assets", "ui", "shell-msgs.bin")
INC = os.path.join(ROOT, "src", "tasks", "dynamic", "shell-msgs.inc")

SLOT = 32                       # bytes per message slot -- a message and its NUL
                                #   must fit, which is checked as each one is read

LINE = re.compile(r'^([A-Z][A-Z0-9_]*)\s+"(.*)"$')


def write_if_changed(path, data):
    """Write `data` to `path` unless the file holds exactly that already."""
    try:
        with open(path, "rb") as fh:
            if fh.read() == data:
                return
    except OSError:
        pass
    with open(path, "wb") as fh:
        fh.write(data)


def screencode(text):
    """The bytes the screen wants, exactly as `.text` under `screencode_mixed`
    emits them: a lower-case letter is $01-$1A, and every other character --
    upper-case letters included -- is its own ASCII code ($20-$3F and $41-$5A).

    The file has to hold these rather than ASCII: the shell prints it straight to
    the screen, and ASCII $52 for 'R' is a graphics character.
    """
    return bytes((ord(c) - 96) if "a" <= c <= "z" else ord(c) for c in text)


# The mapping above is the assembler's, so it is checked against the values
# KickAssembler gives for the same text rather than trusted.
assert screencode("aZ") == b"\x01\x5a", "screencode does not match screencode_mixed"


def mapped(c):
    """True for the characters screencode() maps as screencode_mixed does: the
    letters and $20-$3F. '@', '[', '\\', ']', '^', '_' and the rest are not
    their own codes there ('@' is $00, which would end the message)."""
    return "a" <= c <= "z" or "A" <= c <= "Z" or 0x20 <= ord(c) <= 0x3F


def parse():
    """[(name, text)] in slot order. `//` comments and blank lines are skipped."""
    out = []
    seen = set()
    with open(SRC, encoding="ascii", newline="\n") as fh:
        for n, line in enumerate(fh, 1):
            s = line.strip()
            if not s or s.startswith("//"):
                continue
            m = LINE.match(s)
            if not m:
                raise SystemExit("%s:%d: not 'NAME \"text\"': %s" % (SRC, n, s))
            name, text = m.group(1), m.group(2)
            if not name.startswith("S_"):
                raise SystemExit("%s:%d: %s is not an S_* message name" % (SRC, n, name))
            if name in seen:
                raise SystemExit("%s:%d: %s is declared twice" % (SRC, n, name))
            if len(text) >= SLOT:
                raise SystemExit("%s:%d: %s is %d characters, a slot holds %d"
                                 % (SRC, n, name, len(text), SLOT - 1))
            try:
                text.encode("ascii")
            except UnicodeEncodeError:
                raise SystemExit("%s:%d: %s is not ASCII" % (SRC, n, name))
            odd = sorted({c for c in text if not mapped(c)})
            if odd:
                raise SystemExit("%s:%d: %s uses %s, which screencode() does not map the way "
                                 "screencode_mixed does" % (SRC, n, name, " ".join(repr(c) for c in odd)))
            seen.add(name)
            out.append((name, text))
    if not out:
        raise SystemExit("%s: no messages" % SRC)
    if len(out) > 255:
        raise SystemExit("%s: %d messages -- the shell reads a slot index from one byte"
                         % (SRC, len(out)))
    return out


def build_blob(msgs):
    blob = bytearray()
    for name, text in msgs:
        rec = screencode(text) + b"\0"
        if len(rec) > SLOT:
            raise SystemExit("%s: %s is %d characters and does not fit a %d-byte slot"
                             % (SRC, name, len(text), SLOT))
        blob += rec + b"\0" * (SLOT - len(rec))
    return bytes(blob)


def build_inc(msgs):
    out = []
    out.append("// ==========================================")
    out.append("//  shell-msgs.inc -- GENERATED, do not edit by hand.")
    out.append("//  Source: assets/ui/shell-msgs.txt (tools/gen-shell-msgs.py)")
    out.append("// ==========================================")
    out.append("//  One index per string the shell prints. The text is not here: the REU")
    out.append("//  image holds it as `shell.msg`, one S_MSG_SLOT-byte record per index, in")
    out.append("//  this order, each NUL terminated. shellMsg DMAs one record into its")
    out.append("//  buffer and prints that, so a message costs no code page at all.")
    out.append(".const S_MSG_COUNT = %d" % len(msgs))
    out.append(".const S_MSG_SLOT = %d" % SLOT)
    for i, (name, _text) in enumerate(msgs):
        out.append(".const %-16s = %d" % (name, i))
    out.append("")
    out.append("// The longest message, for the buffer beside it in shell.inc: a slot is")
    out.append("// read whole, so this only has to be checked against S_MSG_SLOT.")
    out.append(".const S_MSG_MAX_LEN = %d" % max(len(t) for _, t in msgs))
    out.append("")
    return "\n".join(out)


def main():
    msgs = parse()
    blob = build_blob(msgs)
    inc = build_inc(msgs)

    if "-Check" in sys.argv:
        bad = False
        for path, want in ((INC, inc.encode("ascii")), (BIN, blob)):
            try:
                with open(path, "rb") as fh:
                    have = fh.read()
            except FileNotFoundError:
                print("gen-shell-msgs: %s is missing" % path)
                bad = True
                continue
            if have != want:
                print("gen-shell-msgs: %s is stale -- run the generator" % path)
                bad = True
        if bad:
            return 1
        print("gen-shell-msgs: OK (%d messages, %d bytes)" % (len(msgs), len(blob)))
        return 0

    # an unchanged file is not rewritten: the kernel's sources are watched (VS64's
    # autoBuild rebuilds build/ on a change, and the VICE labels with it)
    write_if_changed(INC, inc.encode("ascii"))
    write_if_changed(BIN, blob)
    print("gen-shell-msgs: wrote %d messages, %d bytes" % (len(msgs), len(blob)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
