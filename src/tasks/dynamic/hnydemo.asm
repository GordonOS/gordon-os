.encoding "screencode_mixed"

.const HNY_ROW = $02
.const HNY_RADIUS = $03
.const HNY_INDEX = $04
.const HNY_FRAME = $05
.const HNY_TICKS = $06
.const HNY_PHASE = $07
.const HNY_ME = $08

//  The scrolling band, one row above the bottom: a doubled multicolour glyph is 8
//  pixels wide and 16 lines tall, so the band is the bitmap's last 16 lines and the
//  message is 20 characters across. The X scroll is PER TASK and the kernel applies
//  it to the whole picture once a frame, which would drag the tree along with the
//  text -- so it reaches the band through a raster split at the band's first line
//  (the hook below), and the frame call's own 40-columns/no-scroll value covers the
//  top of the next frame.
.const HNY_BAND_Y    = 184        // the band's first raster line
.const HNY_BAND_TOP  = 182        // the split is asked for two lines early
.const HNY_BAND_ROWS = 16
.const HNY_BAND_FB   = $2000 + HNY_BAND_Y * 40
.const HNY_CHARS     = 20         // 8 pixels a character across a 160-pixel row
.const HNY_INC_X     = (HNY_CHARS - 1) * 8
.const HNY_INK       = 1          // MC pixel value 1: the matrix's high nibble
.const HNY_COLS      = $08        // $D016: 40 columns, no X scroll
.const HNY_MSG_LEN   = 61         // asserted against the message itself at the end

hnydemoBinStart:
    .word HDR_MAGIC
    .byte KF_RELOCATABLE | KF_RE_RUNNABLE
    .word $5000
    .word hnydemoEnd - hnydemoStart
    .byte 0, HNY_ROW, 7
    .word (1 << LIB_GFX)
    .byte hnydemoNameEnd - hnydemoName
hnydemoName:
    .text "hnydemo"
hnydemoNameEnd:
    .word 0, 0
    HeaderTail(hnydemoBinStart)

hnydemoStart:
    lda #0
    sta kArg
    sta kArg+1
    sta kArg+2
    sta kArg+3
    lda #1
    jsr kAllocBitmap
    bcc hnyAllocated
    lda #SYS_EXIT
    jsr syscall
hnyAllocated:
    jsr kDisableCursor
    lda #0
    jsr kClearBitmap
    lda #$57
    jsr kFillMatrix
    lda #2
    jsr kFillColorRam
    lda #SYS_GETTID
    jsr syscall
    sta HNY_ME
    tax
    php
    sei
    txa
    pha
    jsr kBlinkReset
    pla
    tax
    jsr kSwitchView
    plp

    lda #40
    sta HNY_ROW
    lda #0
    sta HNY_RADIUS
hnyTree:
    lda #80
    sec
    sbc HNY_RADIUS
    sta kArg
    lda #0
    sta kArg+1
    sta kArg+5
    lda HNY_ROW
    sta kArg+2
    sta kArg+6
    lda #80
    clc
    adc HNY_RADIUS
    sta kArg+4
    lda #1
    jsr kLine
    lda #SYS_YIELD
    jsr syscall
    inc HNY_ROW
    lda HNY_ROW
    and #1
    bne hnySameRadius
    inc HNY_RADIUS
hnySameRadius:
    lda HNY_ROW
    cmp #80
    bne hnyLowerTier
    lda #12
    sta HNY_RADIUS
    bne hnyTree
hnyLowerTier:
    cmp #120
    bne hnyCheckEnd
    lda #22
    sta HNY_RADIUS
    bne hnyTree
hnyCheckEnd:
    lda HNY_ROW
    cmp #160
    bcc hnyTree

    lda #0
    sta HNY_INDEX
    sta HNY_PHASE
    jsr hnyShapes

    // --- the scrolling band: its fine scroll, the hook, and the first screenful ---
    lda #0
    sta hnyFine
    sta hnyPos
    ldx HNY_ME
    lda #HNY_COLS
    sta taskFineD016,x           // 40 columns, no scroll, for the top of every frame
    lda #0
    sta taskHookHi,x             // no half-written address
    lda #<hnyHook
    sta taskHookLo,x
    lda #>hnyHook
    sta taskHookHi,x             // from the next displayed frame
    jsr hnyBandFill

    lda frameCount
    sta HNY_FRAME
    lda #16
    sta HNY_TICKS
hnyIdle:
    jsr kReadKey
    cmp #'q'
    beq hnyExit
    lda frameCount
    cmp HNY_FRAME
    beq hnyYield
    sta HNY_FRAME
    jsr hnyBandTick
    dec HNY_TICKS
    bne hnyYield
    lda #16
    sta HNY_TICKS
    lda HNY_PHASE
    eor #1
    sta HNY_PHASE
    lda #30
    sta HNY_INDEX
    jsr hnyShapes
hnyYield:
    lda #SYS_YIELD
    jsr syscall
    jmp hnyIdle
hnyExit:
    lda #SYS_EXIT
    jsr syscall

hnyShapes:
    ldx HNY_INDEX
    lda hnyBoxes,x
    cmp #$ff
    beq hnyShapesDone
    sta kArg
    lda #0
    sta kArg+1
    sta kArg+5
    lda hnyBoxes+1,x
    sta kArg+2
    lda hnyBoxes+2,x
    sta kArg+4
    lda hnyBoxes+3,x
    sta kArg+6
    cpx #30
    bcc hnyShapeColor
    cpx #95
    bcs hnyShapeColor
    lda hnyBoxes+4,x
    ldy HNY_PHASE
    beq hnyShapeDraw
    eor #1
    bne hnyShapeDraw
hnyShapeColor:
    lda hnyBoxes+4,x
hnyShapeDraw:
    jsr kFillBox
    lda HNY_INDEX
    clc
    adc #5
    sta HNY_INDEX
    jmp hnyShapes
hnyShapesDone:
    rts

// --- hnyBandFill -- draw the band's HNY_CHARS characters, from hnyPos ---
hnyBandFill:
    lda #0
    sta hnyCol
hnyBfLoop:
    lda hnyPos
    clc
    adc hnyCol
    jsr hnyMsgChar               // A = the message character there
    sta hnyChar
    lda hnyCol
    asl
    asl
    asl                          // x = the column * 8 pixels
    sta kArg
    lda #0
    sta kArg+1
    lda #HNY_BAND_Y
    sta kArg+2
    lda #HNY_INK
    ldx hnyChar
    jsr kGfxChar
    inc hnyCol
    lda hnyCol
    cmp #HNY_CHARS
    bcc hnyBfLoop
    rts

// --- hnyBandTick -- one frame of the band: the fine scroll, then the coarse step ---
hnyBandTick:
    inc hnyFine
    lda hnyFine
    cmp #8
    bcc hnyBtDone
    lda #0
    sta hnyFine                  // the split shows 0 while the picture steps
    jsr hnyBandStep
hnyBtDone:
    rts

// --- hnyBandStep -- one character further on: shift the band, draw what enters ---
//  The band is HNY_BAND_ROWS rows of 40 bytes and a character is 8 MC pixels, two
//  bytes, so the shift is a two-byte slide of every row. It runs at the top of a
//  frame with the beam below the picture, so the step is never seen half drawn.
hnyBandStep:
    lda hnyPos
    clc
    adc #1
    cmp #HNY_MSG_LEN
    bcc hnyBsPos
    sbc #HNY_MSG_LEN             // the message runs round
hnyBsPos:
    sta hnyPos
    lda #<HNY_BAND_FB
    sta kPtr
    lda #>HNY_BAND_FB
    sta kPtr+1                   // the band's first row
    lda kPtr
    clc
    adc #2
    sta srcPtr
    lda kPtr+1
    adc #0
    sta srcPtr+1                 // ...two bytes on: the same row, one character
    ldx #HNY_BAND_ROWS
hnyBsRow:
    ldy #0
hnyBsByte:
    lda (srcPtr),y
    sta (kPtr),y
    iny
    cpy #38
    bcc hnyBsByte
    lda #0
    sta (kPtr),y                 // the two bytes the shift left behind
    iny
    sta (kPtr),y
    clc
    lda kPtr
    adc #40
    sta kPtr
    bcc hnyBsK
    inc kPtr+1
hnyBsK:
    clc
    lda srcPtr
    adc #40
    sta srcPtr
    bcc hnyBsS
    inc srcPtr+1
hnyBsS:
    dex
    bne hnyBsRow
    lda hnyPos
    clc
    adc #(HNY_CHARS - 1)         // the column the shift opened
    jsr hnyMsgChar
    tax
    lda #HNY_INC_X
    sta kArg
    lda #0
    sta kArg+1
    lda #HNY_BAND_Y
    sta kArg+2
    lda #HNY_INK
    jsr kGfxChar
    rts

// --- hnyMsgChar -- A = an index -> A = that character of the message, wrapped ---
//  The largest index asked for is HNY_MSG_LEN - 1 + HNY_CHARS, so one subtract
//  is enough.
hnyMsgChar:
    cmp #HNY_MSG_LEN
    bcc hnyMcGet
    sbc #HNY_MSG_LEN
hnyMcGet:
    tax
    lda hnyMsg,x
    rts

// --- hnyHook -- the frame hook: X = 0 at the frame call, 1 at the band's split ---
//  The fine scroll has to reach $D016 for the band's 16 lines only. The frame call
//  asks for a split two lines above the band; the split waits for the band's own
//  line and writes the value there, so the edge is clean. The kernel's frame call
//  puts 40 columns and no scroll back for the top of the next frame, so none of the
//  band's scroll reaches the tree. 38 columns (bit 3 clear) is what keeps the partly
//  scrolled column in the border.
hnyHook:
    cpx #0
    bne hnyHookSplit
    lda #HNY_BAND_TOP
    sta splitLineLo
    lda #0
    sta splitLineHi
    rts
hnyHookSplit:
    lda #HNY_BAND_Y
hnyHookWait:
    cmp $d012
    beq hnyHookPaint
    bcs hnyHookWait              // the beam is above the line: wait for it
hnyHookPaint:
    lda hnyFine                  // 38 columns + the X scroll, multicolour kept
    ora #$10
    sta $d016
    rts

hnyFine:    .byte 0              // the band's X scroll, 0..7 (the hook reads it)
hnyPos:     .byte 0              // the message index at the band's first column
hnyCol:     .byte 0
hnyChar:    .byte 0
hnyMsg:
    .text "GordonOS wishes you have Merry Christmas and a Happy New Year"
hnyMsgEnd:
.assert "hnydemo: HNY_MSG_LEN is the message's real length",
         (hnyMsgEnd - hnyMsg) == HNY_MSG_LEN ? 1 : 0, 1

hnyBoxes:
    .byte 76, 159, 9, 18, 2
    .byte 79, 19, 3, 3, 2
    .byte 77, 22, 7, 3, 2
    .byte 75, 25, 11, 3, 2
    .byte 77, 28, 7, 3, 2
    .byte 79, 31, 3, 9, 2
    .byte 71, 68, 3, 5, 3
    .byte 86, 74, 3, 5, 2
    .byte 70, 91, 3, 5, 3
    .byte 88, 98, 3, 5, 3
    .byte 76, 108, 3, 5, 2
    .byte 62, 115, 3, 5, 3
    .byte 96, 116, 3, 5, 2
    .byte 60, 132, 3, 5, 3
    .byte 103, 134, 3, 5, 3
    .byte 77, 139, 3, 5, 2
    .byte 48, 151, 3, 5, 2
    .byte 91, 149, 3, 5, 3
    .byte 111, 153, 3, 5, 2
    .byte 28, 169, 13, 9, 3
    .byte 119, 170, 12, 8, 2
    .byte $ff
hnydemoEnd: