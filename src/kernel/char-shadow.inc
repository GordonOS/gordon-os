// ==========================================
//  CHAR SHADOWS -- opt-in per-surface screen-code mirrors (bank 0)
// ==========================================
//  Revived from the dead text-model char shadows: a surface can mirror
//  its 1000 screen codes into a 1 KB REU region (SHADOW_BASE +
//  gfxSlotx$400, bank 0 -- $2000-$7FFF, the freed ex-color-snapshot
//  area) so text can be read back exactly -- no glyph OCR. Lives in the
//  free pocket after boot ($CDA6-$DFFF).
//
//  Opt-in: kSetCharShadow (A=1/0) for the CURRENT task. Disabled tasks
//  pay one flag check per printed char. printChar/clearScreen/
//  scrollScreen sync the shadow (hooks in screen-io.inc).
//
//  Eviction/restore: the surface slot survives pool eviction, so the
//  shadow region (same slot math, bank 0) survives with it. Restoring
//  spawns the task again, which clears the flag -- the entry must call
//  kSetCharShadow(1) BEFORE drawing (idempotent). A FRESH allocation
//  blanks the region in allocScreen, so a reused slot never exposes the
//  previous owner's text. freeScreen/sysKill/spawn/sharing clear the flag.

.pc = $CE00

// --- setCharShadow -- A=1 enable, A=0 disable for curTask ---
//  Clobbers: A, X, Y. C=0 always.
setCharShadow:
    pha
    ldx curTask
    lda screenAlloc,x
    bne scsHaveScr
    lda #0
    sta taskShadowFlag,x        // no surface -- shadow impossible
    pla
    clc
    rts
scsHaveScr:
    pla
    sta taskShadowFlag,x
    beq scsDone                 // disabling -- nothing to compute
    jsr shadowHiOf              // A = SHADOW_BASE + gfxSlotx$400 page hi
    ldx curTask
    sta taskShadowHi,x
scsDone:
    clc
    rts

// --- shadowHiOf -- A = shadow page hi (bank 0) for curTask's slot ---
//  Shadow = SHADOW_BASE + gfxSlotx$400 (lo always 0, bank 0).
//  Clobbers: A, X, Y, kArg..kArg+3, kResult.
shadowHiOf:
    ldx curTask
    lda taskGfxReuBank,x
    sec
    sbc #GFX_SLOT_BASE_BANK
    sta kArg+1                  // hi of slotx$28
    lda taskGfxReuHi,x
    sta kArg                    // lo of slotx$28
    lda #<$28
    sta kArg+2
    lda #>$28
    sta kArg+3
    jsr kDiv16                  // kResult = gfx slot (clobbers X, Y)
    lda kResult
    asl
    asl                         // slotx4
    clc
    adc #>SHADOW_BASE
    rts

// --- seedSlotCursorTail -- slot+$23e8/$23e9 = (0,0), +$23ea = 1 ---
//  Fresh surfaces must own a valid cursor tail: surfClearSlot preserves
//  the tail bytes, so a reused slot still holds the previous owner's
//  state -- a stale ON=0 there would gate the blink off for the new
//  owner (svRestCurOn loads the tail into live cursorOn every switch).
//  Input: X = task index (preserved). Clobbers: A, kPtr, kArg..kArg+5.
seedSlotCursorTail:
    lda #<cursorState
    sta kPtr
    lda #>cursorState
    sta kPtr+1                  // cursorState = live (0,0) -- home
    lda taskGfxReuLo,x
    clc
    adc #<(GFX_SLOT_MATRIX + GFX_CURSOR_COL)
    sta kArg
    lda taskGfxReuHi,x
    adc #>(GFX_SLOT_MATRIX + GFX_CURSOR_COL)
    sta kArg+1
    lda taskGfxReuBank,x
    adc #0
    sta kArg+2
    lda #2
    sta kArg+3
    lda #0
    sta kArg+4
    sta kArg+5
    jsr kReuFromC64             // tail col/row = (0,0)
    lda kArg
    clc
    adc #(GFX_CURSOR_ON - GFX_CURSOR_COL)
    sta kArg
    lda kArg+1
    adc #0
    sta kArg+1                  // +2 -> ON byte
    lda #1
    sta kArg+3                  // len = 1 (kArg+4 still 0 from above)
    lda #1
    jmp kReuFillReu             // tail ON = 1; its rts returns to our caller

// --- pcShadowChar -- mirror the char in kArg+6 to the shadow cell ---
//  Called from printChar (SEI held) and kReadString's DEL erase (SEI
//  held) when taskShadowFlag[curTask] != 0. Mirrors the cell at the
//  LIVE cursor -- both call sites write exactly there. X = curTask,
//  preserved. A clobbered.
pcShadowChar:
    ldy cursorRow
    lda gfxCellRowLutLo,y
    clc
    adc cursorCol
    sta $df04                   // REU lo = cell index (0-999)
    lda gfxCellRowLutHi,y
    adc taskShadowHi,x          // + shadow page hi (lo carry propagates)
    sta $df05
    lda #0
    sta $df06                   // bank 0
    lda #<$4006
    sta $df02                   // C64 source = kArg+6 (the char)
    lda #>$4006
    sta $df03
    lda #1
    sta $df07
    lda #0
    sta $df08
    sta $df0a
    lda #$90
    sta $df01
    jmp reuWait                 // reuWait's rts returns to this routine's caller

// --- pcShadowScroll -- scroll the shadow's region the same way as the surface ---
//  Called from scrollScreenFocused and scrollScreenSlot when
//  taskShadowFlag[curTask] != 0 (SEI held, cursorOn = 0). Reads the rows the
//  caller derived -- kArg+6/+7 (T and R) are still live and
//  scrSrc/scrDst/scrBlank are set -- so the shadow can never disagree with
//  the framebuffer about the direction. Moves R rows one place and blanks
//  the vacated row with $20. X = curTask, preserved.
//
//  One row (40B) at a time through scratchBuf, walked from the far end of
//  the move towards the vacated row, so a screenful (up to 960B) moves
//  through the 512B buffer and every source row is read before a move
//  overwrites it. kArg+5 holds the destination row (the DMA routines do
//  not read it); kArg+2..+4 stay the bank and the row length across the
//  whole loop.
pcShadowScroll:
    lda #0
    sta kArg+2                  // bank 0
    sta kArg+4                  // length hi = 0
    lda #SCREEN_COLS
    sta kArg+3                  // length lo = 40
    lda #<scratchBuf
    sta kPtr
    lda #>scratchBuf
    sta kPtr+1
    lda kArg+7
    beq pcssClear               // R == 0 -> blank the vacated row only
    ldy scrDst                  // up: the first destination (T)
    lda scrollStep
    bmi pcssStart
    lda scrBlank                // down: the first destination is B = T + R
    clc
    adc kArg+7
    tay
pcssStart:
    tya
    sta kArg+5                  // destination row
pcssRow:
    ldy kArg+5
    tya
    sec
    sbc scrollStep              // source = destination - step
    tay
    jsr pcssRowAddr
    jsr kReuToC64               // source row -> scratchBuf
    ldy kArg+5
    jsr pcssRowAddr
    jsr kReuFromC64             // scratchBuf -> destination row
    lda kArg+5
    sec
    sbc scrollStep              // towards the vacated row
    sta kArg+5
    cmp scrBlank
    bne pcssRow
pcssClear:
    ldy scrBlank
    jsr pcssRowAddr
    lda #$20
    jmp kReuFillReu             // X preserved; its rts returns to our caller

// --- pcssRowAddr -- kArg/kArg+1 = shadow address of row Y ---
//  In: Y = row (0-24), X = curTask. Out: kArg/kArg+1 = address.
//  Clobbers: A. X and Y preserved.
pcssRowAddr:
    lda gfxCellRowLutLo,y
    sta kArg
    lda gfxCellRowLutHi,y
    clc
    adc taskShadowHi,x
    sta kArg+1
    rts

// --- charAt -- read a screen code back from the char shadow ---
//  Input:  A = col (0-39), Y = row (0-24) -- matches kGetCursor's X/Y
//  Output: A = screen code at (col,row); C=1 + A=$20 when the task has
//          no surface or the shadow is disabled
//  Clobbers: A, X, kArg+6/+7. Y preserved. SEI-guarded: the shadow
//  belongs to the CALLING task, so the read must be atomic vs switching.
charAt:
    sei
    sta kArg+7                  // col (survives the curTask reload)
    ldx curTask
    lda screenAlloc,x
    beq caUnavail
    lda taskShadowFlag,x
    beq caUnavail
    lda gfxCellRowLutLo,y       // row*40 lo
    clc
    adc kArg+7                  // + col
    sta $df04
    lda gfxCellRowLutHi,y
    adc taskShadowHi,x          // + shadow page hi (lo carry propagates)
    sta $df05
    lda #0
    sta $df06                   // bank 0
    sta $df0a                   // increment mode
    jsr reuGo                   // the cell's screen code -> kArg+6
    .word $4006, 1
    .byte $91
    lda kArg+6
    cli
    clc
    rts
caUnavail:
    lda #$20
    cli
    sec
    rts

//  End of the char-shadow block. $CFA4+ holds the sprite tables (sprite.inc);
//  main.asm asserts this stays below them -- before this label existed there
//  was no way for that assert to catch this 420B block growing into its
//  neighbour.
.label charShadowEnd = *
