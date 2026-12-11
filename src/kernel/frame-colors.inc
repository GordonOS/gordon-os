// ==========================================
//  frame-colors.inc -- the display owner's colours, applied at the frame start
// ==========================================
//  Assembled right after libstubs.inc (main.asm), in the run below screen.lib's
//  pinned name at $1C58; irqHandler's raster branch calls it when a colour is
//  waiting (gfxColorPending), so the kernel core carries only that test.

// --- gfxColorApply -- the display owner's colours, at the frame boundary ---
//  kSetGfxColor (gfx.lib) stores a task's colour and sets gfxColorPending; the
//  four registers are written here, in the vertical blank, so a colour change
//  never shows the old colour above some line and the new one below it. Too late
//  in the frame (at or past COLOR_DEADLINE, or on line 256 and up, where $D012
//  wraps), the flag stays set and the next frame applies it. With no display
//  owner there is nothing to apply. Runs with I=1 from irqHandler; clobbers A, X.
gfxColorApply:
    lda $d011
    bmi gcaLate                 // raster bit 8 set: lines 256-311
    lda $d012
    cmp #COLOR_DEADLINE
    bcs gcaLate
    ldx kbFocus
    bmi gcaDone                 // no display owner
    lda taskGfxBorder,x; sta $d020
    lda taskGfxBg0,x;    sta $d021
    lda taskGfxBg1,x;    sta $d022
    lda taskGfxBg2,x;    sta $d023
gcaDone:
    lda #0
    sta gfxColorPending
gcaLate:
    rts
.label frameColorsEnd = *
