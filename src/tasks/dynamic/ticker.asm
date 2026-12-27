// ==========================================
//  ticker.asm -- text scrolling smoothly across the whole screen
// ==========================================
//  Wraps ticker.inc: B2's first demo (the fine scroll, src/kernel/frame-scroll.inc).
//  The screen is filled with a long message and moves one pixel a frame: `run
//  ticker` to the left (38-column mode), `run ticker v` up (24-row mode); every
//  eighth frame the picture is shifted one cell in place.
//  Keys: q exits. The shell can kill it like any task.
.encoding "screencode_mixed"

.const TK_ZP_BASE = $02
.const TK_LAST    = TK_ZP_BASE + 0   // frameCount as of the last frame handled
.const TK_X       = TK_ZP_BASE + 1   // the X fine scroll being shown (7 .. 0)
.const TK_LINE    = TK_ZP_BASE + 2   // the raster line below the row being copied
.const TK_DRAW    = TK_ZP_BASE + 3   // the incoming cells drawn so far (25 rows / 40 glyphs = done)
.const TK_POS     = TK_ZP_BASE + 4   // the message position of column 0
.const TK_ME      = TK_ZP_BASE + 5   // this task's slot
.const TK_STEPS   = TK_ZP_BASE + 6   // coarse steps made (wraps)
.const TK_LATE    = TK_ZP_BASE + 7   // ...of which a row was written too late (wraps)
.const TK_COL     = TK_ZP_BASE + 8   // tkCharAt's cell
.const TK_ROW     = TK_ZP_BASE + 9
.const TK_SRC     = TK_ZP_BASE + 10  // 3 bytes: the slot address of the row being copied
.const TK_TORN    = TK_ZP_BASE + 13  // the first row written too late in this copy ($FF: none)
.const TK_MODE    = TK_ZP_BASE + 14  // 0 = horizontal, 1 = vertical
.const TK_Y       = TK_ZP_BASE + 15  // vertical: the Y fine scroll being shown (7 .. 0)
.const TK_YOLD    = TK_ZP_BASE + 16  // tkChase: the Y scroll of the frame being copied in
.const TK_YNEW    = TK_ZP_BASE + 17  // ...and of the frame that shows the copy
.const TK_NROWS   = TK_ZP_BASE + 18  // tkChase: the char rows to copy from the slot
.const TK_FREC    = TK_ZP_BASE + 19  // 5 bytes: gordon.fnt's record (vertical)
.const TK_DIRTY   = TK_ZP_BASE + 24  // a step stopped when the display went elsewhere
.const TK_BEAM    = TK_ZP_BASE + 25  // tkBeam: the beam's line, bits 0-7
.const TK_ZP_LEN  = 26

tickerBinStart:
    .word HDR_MAGIC              // +0:  magic
    .byte KF_RELOCATABLE | KF_TAKES_ARGS  // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word tickerEnd - ticker     // +5:  code size
    .byte 72, TK_ZP_BASE, TK_ZP_LEN  // +7: data size (args buf), ZP base, ZP len
    .word (1 << LIB_FSREAD)      // +10: libMask -- kReuOpen (vertical: the font)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte tickerNameEnd - tickerName
tickerName:
    .text "ticker"
tickerNameEnd:
    .word 0                      // fixup_count (written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(tickerBinStart)

.import source "ticker.inc"
.label tickerEnd = *
