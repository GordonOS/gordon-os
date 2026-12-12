#!/usr/bin/env python3
"""gen-pan-pattern.py -- the 640 x 400 test pattern the `pan` demo scrolls across.

The demo shows a window of a picture twice as wide and twice as tall and pans it
smoothly in both directions (B2's fine scroll). A test pattern rather than a photo,
because what has to be judged is the motion: straight lines show any tear as a
break, the diagonals show a skipped or doubled frame as a kink, and each 64 x 80
block is labelled with its column and row digits, so they say where the window is.

Layout: the hires bitmap's own cell order, 80 cells wide instead of 40 -- char row R
(0-49), cell C (0-79), pixel line y (0-7) at byte R * 640 + C * 8 + y, most
significant bit leftmost. A window starting at cell C is therefore, for each char
row, the 320 contiguous bytes at R * 640 + C * 8: one REU transfer per row.

Output: assets/gfx/pan.wid (32,000 bytes), shipped as `pan.wid`.

Usage:
    python tools/gen-pan-pattern.py            write it
    python tools/gen-pan-pattern.py -Check     exit 1 if it is not current
"""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "gfx", "pan.wid")
W, H = 640, 400

# 3 x 5 digits, one string per row, '#' = on
DIGITS = {
    "0": ["###", "#.#", "#.#", "#.#", "###"],
    "1": [".#.", "##.", ".#.", ".#.", "###"],
    "2": ["###", "..#", "###", "#..", "###"],
    "3": ["###", "..#", "###", "..#", "###"],
    "4": ["#.#", "#.#", "###", "..#", "..#"],
    "5": ["###", "#..", "###", "..#", "###"],
    "6": ["###", "#..", "###", "#.#", "###"],
    "7": ["###", "..#", "..#", "..#", "..#"],
    "8": ["###", "#.#", "###", "#.#", "###"],
    "9": ["###", "#.#", "###", "..#", "###"],
}
SCALE = 4


def pixels():
    on = [[False] * W for _ in range(H)]
    for y in range(H):
        for x in range(W):
            if x % 32 == 0 or (x % 64 in (0, 1)):          # thin every 32, thick every 64
                on[y][x] = True
            elif y % 40 == 0:                               # horizontal rules
                on[y][x] = True
            elif (x + y) % 64 < 3 or (x - y) % 96 < 2:      # two families of diagonals
                on[y][x] = True
    for k in range(W // 64):                                # each block: column, row
        for j in range(H // 80):
            for d, digit in enumerate((k % 10, j)):
                glyph = DIGITS[str(digit)]
                for gy, row in enumerate(glyph):
                    for gx, ch in enumerate(row):
                        if ch != "#":
                            continue
                        for sy in range(SCALE):
                            for sx in range(SCALE):
                                x = k * 64 + 8 + d * 16 + gx * SCALE + sx
                                y = j * 80 + 8 + gy * SCALE + sy
                                on[y][x] = True
    return on


def encode(on):
    out = bytearray(W // 8 * H)
    for y in range(H):
        for x in range(W):
            if on[y][x]:
                out[(y // 8) * (W // 8 * 8) + (x // 8) * 8 + (y % 8)] |= 0x80 >> (x % 8)
    return bytes(out)


def main():
    data = encode(pixels())
    if "-Check" in sys.argv:
        try:
            with open(OUT, "rb") as fh:
                have = fh.read()
        except FileNotFoundError:
            print("gen-pan-pattern: %s is missing" % OUT)
            return 1
        if have != data:
            print("gen-pan-pattern: %s is stale -- run the generator" % OUT)
            return 1
        print("gen-pan-pattern: OK (%d bytes)" % len(data))
        return 0
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "wb") as fh:
        fh.write(data)
    print("gen-pan-pattern: wrote %s (%d bytes)" % (OUT, len(data)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
