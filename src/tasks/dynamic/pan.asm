// ==========================================
//  pan.asm -- a picture wider than the screen, panned smoothly
// ==========================================
//  Wraps pan.inc: B2's second demo (the fine scroll, src/kernel/frame-scroll.inc).
//  A 640 x 400 test pattern (pan.wid, tools/gen-pan-pattern.py) sits in the REU
//  filesystem; the screen is a window on it that moves one pixel a frame, bouncing
//  off the picture's edges: `run pan` diagonally, `run pan h` horizontally only,
//  `run pan v` vertically only. Keys: q exits.
.encoding "screencode_mixed"

.const PN_ZP_BASE = $02
.const PN_LAST    = PN_ZP_BASE + 0   // frameCount as of the last frame handled
.const PN_X       = PN_ZP_BASE + 1   // the X fine scroll being shown (0 .. 7)
.const PN_LINE    = PN_ZP_BASE + 2   // the raster line below the row being copied
.const PN_DX      = PN_ZP_BASE + 3   // 0 = the camera moves right, 1 = left
.const PN_COL     = PN_ZP_BASE + 4   // the window's first cell in the picture (0 .. 40)
.const PN_ME      = PN_ZP_BASE + 5   // this task's slot
.const PN_STEPS   = PN_ZP_BASE + 6   // coarse steps made (wraps)
.const PN_LATE    = PN_ZP_BASE + 7   // ...of which a row was written too late (wraps)
.const PN_ROW     = PN_ZP_BASE + 8   // the row being copied
.const PN_PTR     = PN_ZP_BASE + 9   // 3 bytes: the row's FS offset
.const PN_REC     = PN_ZP_BASE + 12  // 5 bytes: pan.wid's record (size, 24-bit base)
.const PN_TORN    = PN_ZP_BASE + 17  // the first row written too late in this copy ($FF: none)
.const PN_WORST   = PN_ZP_BASE + 18  // the highest such row in any copy ($FF: none)
.const PN_Y       = PN_ZP_BASE + 19  // the Y fine scroll being set (0 .. 7)
.const PN_YOLD    = PN_ZP_BASE + 20  // ...and the one this frame shows
.const PN_DY      = PN_ZP_BASE + 21  // 0 = the camera moves down, 1 = up
.const PN_RW      = PN_ZP_BASE + 22  // the window's first char row in the picture (0 .. 25)
.const PN_MOVED   = PN_ZP_BASE + 23  // the window moved a cell this frame
.const PN_MODE    = PN_ZP_BASE + 24  // 0 = diagonal, 1 = horizontal only, 2 = vertical only
.const PN_DIRTY   = PN_ZP_BASE + 25  // a copy stopped when the display went elsewhere
.const PN_BEAM    = PN_ZP_BASE + 26  // pnBeam: the beam's line, bits 0-7
.const PN_ZP_LEN  = 27

panBinStart:
    .word HDR_MAGIC              // +0:  magic
    .byte KF_RELOCATABLE | KF_TAKES_ARGS  // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word panEnd - pan           // +5:  code size
    .byte 72, PN_ZP_BASE, PN_ZP_LEN  // +7: data size (args buf), ZP base, ZP len
    .word (1 << LIB_FSREAD)      // +10: libMask -- kReuOpen
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte panNameEnd - panName
panName:
    .text "pan"
panNameEnd:
    .word 0                      // fixup_count (written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(panBinStart)

.import source "pan.inc"
.label panEnd = *
