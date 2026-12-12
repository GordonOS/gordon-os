// ==========================================
//  ticker.inc -- text scrolling smoothly across the whole screen
// ==========================================
//  Two directions, picked by the argument:
//    horizontal (`run ticker`): X scroll 7 down to 0 through taskFineD016, 38 columns
//      (CSEL 0). The incoming column is 39, always under the 38-column border (it
//      starts at x >= 336, the window ends at 334), so it is drawn at leisure, four
//      rows a frame with kPrintCharAt.
//    vertical (`run ticker v`): Y scroll 7 down to 0 through taskFineD011, 24 rows
//      (RSEL 0). The incoming row is 24, hidden only while Y scroll is 7 (it starts
//      at line 247, the window ends at 246), so it is built off screen: six glyphs a
//      frame are copied from gordon.fnt into tkLineBuf, and the step copies the
//      buffer into row 24 while it is hidden.
//  The NMI frame service applies the fine values below the picture
//  (frame-scroll.inc), one step a displayed frame.
//
//  The coarse step, every eighth frame, in place (there is no second screen to draw
//  into), chases the beam. In the frame before, the bitmap is copied out to this
//  task's REU surface slot (nothing changes on screen). In the frame that shows the
//  last fine value (0), the fine value is set to 7 -- the NMI applies it below this
//  frame's picture -- and the picture comes back from the slot one cell further on
//  (8 bytes to the left, or 320 bytes up), char row by char row, each once the beam
//  has drawn it in this frame. The next frame shows the new picture and the new
//  fine scroll together, and a row has almost a whole frame to arrive: from the
//  beam leaving it in this frame to the beam reaching it in the next.
//  A row written after the beam has reached it in the next frame tears that frame;
//  TK_LATE counts those steps against TK_STEPS.
//
//  The step reads and writes the framebuffer directly, so each transfer runs only
//  while the screen is displayed (kbFocus = this task, tested with the transfer
//  under sei). A display switch stops the step and sets TK_DIRTY; the loop then
//  draws the whole screen again through kPrintCharAt, which writes the REU slot
//  while the screen is elsewhere, and starts the scroll cycle over.
//
//  The message is uniform white on black, so the colour matrix never moves.

.const TK_MSG_LEN = tkMsgEnd - tkMsg
//  Horizontal: rows TK_BAND-24 are a status band that does not scroll. A raster split
//  at its first line (51 + 8 x TK_BAND, at Y scroll 3) turns the fine scroll off for
//  it: tkHook, the frame hook, asks for that line at the frame call (X = 0) and at the
//  split sets $D016 to 40 columns, X scroll 0. The NMI puts the task's fine scroll
//  back below the picture, for the next frame's top.
.const TK_BAND      = 22
.const TK_BAND_LINE = 51 + 8 * TK_BAND
//  $D012 at PAL line 300, with $D011 bit 7 set: the low byte from which the frame
//  is the next one's lead-in, before its picture (NTSC never reaches it).
.const TK_LEAD_LO = 300 - 256

ticker:
    lda #0                       // mode 0: hires
    ldx #6;   stx kArg           // border: blue
    ldx #0;   stx kArg+1         // bg0: black
    stx kArg+2; stx kArg+3
    jsr kAllocScreen
    bcc tkScreen
tkNoScreen:
    lda #SYS_YIELD
    jsr syscall                  // no screens: idle forever
    jmp tkNoScreen

tkScreen:
    // --- the direction: a first argument starting with v is vertical ---
    lda #0
    sta TK_MODE
    lda dataPtr
    ora dataPtr+1
    beq tkArgDone
    ldy #0
tkArgSp:
    lda (dataPtr),y
    beq tkArgDone
    cmp #' '
    bne tkArgCh
    iny
    bne tkArgSp
    beq tkArgDone
tkArgCh:
    cmp #'v'
    bne tkArgDone
    //  Vertical needs the font's record, to copy glyphs from it.
    lda #<tkFontName
    sta kArg
    lda #>tkFontName
    sta kArg+1
    lda #<TK_FREC
    sta kPtr
    lda #>TK_FREC
    sta kPtr+1
    jsr kReuOpen
    bcs tkArgDone                // no font file: horizontal
    inc TK_MODE
tkArgDone:
    jsr kDisableCursor
    lda #SYS_GETTID
    jsr syscall
    sta TK_ME
    tax
    php
    sei
    txa
    pha
    jsr kBlinkReset
    pla
    tax
    jsr kSwitchView              // display it + take kbFocus
    plp
    //  Priority 5: a tick during a coarse step's copy keeps this task on the CPU (see
    //  pan.inc); every frame's work still ends in a yield.
    ldx TK_ME
    lda #5
    sta kArg+1
    lda #SYS_SETPRIO
    jsr syscall
    lda #1
    jsr kSetTextColor            // white glyphs
    lda #0
    sta TK_POS
    sta TK_STEPS
    sta TK_LATE
    jsr tkStart
    lda frameCount
    sta TK_LAST
    jmp tkLoop

// --- tkStart -- the whole screen at TK_POS, and the scroll cycle from its start ---
tkStart:
    ldx #25                      // vertical: every row scrolls
    lda TK_MODE
    bne tkStRows
    ldx #TK_BAND                 // horizontal: the band does not
tkStRows:
    stx TK_NROWS
    lda #0
    sta TK_DIRTY
    sta TK_ROW
tkFillRow:
    lda #0
    sta TK_COL
tkFillCell:
    jsr tkCharAt
    ldx TK_COL
    ldy TK_ROW
    jsr kPrintCharAt
    inc TK_COL
    lda TK_COL
    cmp #40
    bne tkFillCell
    inc TK_ROW
    lda TK_ROW
    cmp TK_NROWS
    bne tkFillRow
    lda TK_MODE
    bne tkVStart
    // --- horizontal: the status band, in yellow, and the hook that keeps it still ---
    lda #7
    jsr kSetTextColor
    lda #0
    sta TK_COL
tkBandLp:                        // the status text on the band's middle row, from column 1
    ldy TK_COL
    lda tkBand,y
    ldx TK_COL
    inx
    ldy #TK_BAND + 1
    jsr kPrintCharAt
    inc TK_COL
    lda TK_COL
    cmp #tkBandEnd - tkBand
    bne tkBandLp
    lda #1
    jsr kSetTextColor            // white again, for column 39
    ldx TK_ME
    lda #0
    sta taskHookHi,x             // no half-written address
    lda #<tkHook
    sta taskHookLo,x
    lda #>tkHook
    sta taskHookHi,x
    // --- horizontal: 38 columns, X scroll 7, 25 rows as standard ---
    ldy TK_ME
    lda #7
    sta TK_X
    sta taskFineD016,y           // CSEL 0 + X scroll 7
    lda #$0B                     // 25 rows (RSEL), Y scroll 3: the standard
    sta taskFineD011,y
    lda #TK_BAND
    sta TK_DRAW                  // column 39 is drawn
    rts
    // --- vertical: 24 rows, Y scroll 7, 40 columns ---
tkVStart:
    ldy TK_ME
    lda #7
    sta TK_Y
    sta taskFineD011,y           // RSEL 0 + Y scroll 7
    lda #$08                     // 40 columns (CSEL), X scroll 0: the standard
    sta taskFineD016,y
    lda #0
    sta TK_DRAW                  // the incoming line is due
    rts

tkLoop:
    jsr kReadKey
    cmp #'q'
    beq tkExit
    lda TK_DIRTY
    beq tkLoopFocus
    jsr tkStart                  // a stopped step: the whole screen again
tkLoopFocus:
    lda kbFocus
    cmp TK_ME
    bne tkIdle                   // not displayed: the scroll waits
    lda frameCount
    cmp TK_LAST
    beq tkIdle                   // the same frame
    sta TK_LAST
    jsr tkFrame
tkIdle:
    lda #SYS_YIELD
    jsr syscall
    jmp tkLoop
tkExit:
    lda #SYS_EXIT
    jsr syscall

// --- tkFrame -- one displayed frame's work (TK_LAST = this frame) ---
tkFrame:
    lda TK_MODE
    beq tkHFrame
    jmp tkVFrame
tkHFrame:
    jsr tkDrawColumn
    lda TK_X
    bne tkHFine
    //  X scroll 0 is on screen: the coarse step. X scroll 7 is set (the NMI applies
    //  it below this frame's picture), and the picture, in the slot since the frame
    //  before, comes back one cell to the left, behind the beam.
    ldy TK_ME
    lda #7
    sta TK_X
    sta taskFineD016,y
    lda #3
    sta TK_YOLD                  // Y scroll 3 throughout
    sta TK_YNEW
    lda #TK_BAND
    sta TK_NROWS                 // the band stays
    lda #8                       // one cell on
    ldx #0
    jsr tkChase
    lda TK_DIRTY
    bne tkFrameRts               // stopped: the loop draws it all again
    jsr tkCount
    lda #0
    sta TK_DRAW                  // column 39 is due: draw it over the next frames
    lda #1                       // the message moves on one column
    jmp tkAdvance
tkHFine:
    dec TK_X
    ldy TK_ME
    lda TK_X
    sta taskFineD016,y           // CSEL 0: the byte is the X scroll
    bne tkFrameRts
    //  X scroll 0 from the next frame, the coarse step's frame: the picture goes out
    //  to the slot now. Column 39 is complete (4 rows a frame over the 7 frames
    //  since the last step) and nothing else draws, so the slot copy stays current.
    jmp tkSave
tkFrameRts:
    rts

tkVFrame:
    jsr tkBuildLine
    lda TK_Y
    bne tkVFine
    //  Y scroll 0 is on screen: the coarse step. Y scroll 7 is set, and the picture
    //  comes back one char row up, behind the beam; row 24, hidden under Y scroll 7,
    //  takes the line built in tkLineBuf.
    lda #0
    sta TK_YOLD
    lda #7
    sta TK_Y
    sta TK_YNEW
    ldy TK_ME
    sta taskFineD011,y           // RSEL 0: the byte is the Y scroll
    lda #24
    sta TK_NROWS
    lda #<320                    // one char row on
    ldx #>320
    jsr tkChase
    lda TK_DIRTY
    bne tkFrameRts               // stopped: the loop draws it all again
    jsr tkLineToRow24
    lda TK_DIRTY
    bne tkFrameRts
    jsr tkCount
    lda #0
    sta TK_DRAW                  // the next incoming line is due
    lda #3                       // the message moves on one row (3 characters)
    jmp tkAdvance
tkVFine:
    dec TK_Y
    ldy TK_ME
    lda TK_Y
    sta taskFineD011,y
    bne tkFrameRts
    //  Y scroll 0 from the next frame: the picture goes out to the slot now. The
    //  incoming line is in tkLineBuf (6 glyphs a frame over the 7 frames since the
    //  last step) and nothing draws on screen.
    jmp tkSave

// --- tkAdvance -- TK_POS += A, wrapped to the message ---
tkAdvance:
    clc
    adc TK_POS
    cmp #TK_MSG_LEN
    bcc tkAdvSet
    sbc #TK_MSG_LEN
tkAdvSet:
    sta TK_POS
    rts

// --- tkCount -- a coarse step made; late if a row was ---
tkCount:
    inc TK_STEPS
    lda TK_TORN
    bmi tkCountRts
    inc TK_LATE
tkCountRts:
    rts

// --- tkSave -- the bitmap out to this task's REU surface slot ---
tkSave:
    jsr tkSlot
    lda #<$2000
    sta kPtr
    lda #>$2000
    sta kPtr+1
    lda #<8000
    sta kArg+3
    lda #>8000
    sta kArg+4
    php
    sei                          // the framebuffer is this screen only while displayed
    lda kbFocus
    cmp TK_ME
    bne tkLost
    jsr kReuFromC64
    plp
    rts

// --- tkLost -- the display went elsewhere mid-step (I set by the caller, P stacked) ---
tkLost:
    plp
    lda #1
    sta TK_DIRTY
    rts

// --- tkSlot -- kArg..kArg+2 = this task's REU surface slot ---
tkSlot:
    ldx TK_ME
    lda taskGfxReuLo,x
    sta kArg
    lda taskGfxReuHi,x
    sta kArg+1
    lda taskGfxReuBank,x
    sta kArg+2
    rts

// --- tkChase -- the picture back from the slot, offset A/X, behind the beam ---
//  Screen row R (0 .. TK_NROWS-1) comes from slot + offset + 320R, 320 bytes (row
//  24 312: the slot holds 8000). Char row R starts at line 48 + Y + 8R for Y scroll
//  Y. A frame, as frameCount counts it, starts at the NMI's fire line, below the
//  picture (PAL 300, NTSC 13), so PAL lines 300-311 come before its picture. Row R
//  is copied once the beam has drawn it in frame TK_LAST (the raster is at
//  56 + TK_YOLD + 8R or below, before line 300) or that frame is over, and is late if the beam has
//  reached it in the next one (line 48 + TK_YNEW + 8R) by the time it is written.
//  TK_TORN = the first late row ($FF: none). Clobbers A, X, Y, kPtr, kArg..kArg+4.
tkChase:
    pha
    txa
    pha
    lda #$ff
    sta TK_TORN
    jsr tkSlot
    pla
    tax
    pla
    clc
    adc kArg
    sta TK_SRC
    txa
    adc kArg+1
    sta TK_SRC+1
    lda kArg+2
    adc #0
    sta TK_SRC+2
    lda #<$2000
    sta kPtr
    lda #>$2000
    sta kPtr+1
    lda #0
    sta TK_ROW
tkChRow:
    lda TK_ROW
    asl
    asl
    asl                          // x 8 (R <= 24: no carry)
    adc #56
    adc TK_YOLD
    sta TK_LINE                  // the first line below row R (<= 255)
tkChWait:
    lda frameCount
    cmp TK_LAST
    bne tkChGo                   // frame TK_LAST is over: no more waiting
    jsr tkBeam                   // A = the line's low byte, C = its bit 8
    bcc tkChWaitLine
    cmp #TK_LEAD_LO
    bcs tkChWait                 // PAL 300-311: this frame's picture is still to come
    bcc tkChGo                   // 256-299: below the picture
tkChWaitLine:
    cmp TK_LINE
    bcc tkChWait                 // the beam is still above the row's end
tkChGo:
    lda TK_SRC
    sta kArg
    lda TK_SRC+1
    sta kArg+1
    lda TK_SRC+2
    sta kArg+2
    lda #<320
    sta kArg+3
    lda #>320
    sta kArg+4
    lda TK_ROW
    cmp #24
    bne tkChLen
    lda #<312
    sta kArg+3                   // row 24: the slot's last 312 bytes
tkChLen:
    php
    sei                          // no display switch between the test and the write
    lda kbFocus
    cmp TK_ME
    beq tkChWrite
    jmp tkLost                   // returns from tkChase with TK_DIRTY set
tkChWrite:
    jsr kReuToC64
    plp
    //  In time? Frame TK_LAST: yes. The next frame: if the beam has not reached
    //  the row (line 48 + TK_YNEW + 8R). Any later frame: no.
    lda TK_TORN
    bpl tkChNext                 // this copy is already late
    sec
    lda frameCount
    sbc TK_LAST
    beq tkChNext
    cmp #1
    bne tkChLate
    jsr tkBeam
    bcc tkLateLine
    cmp #TK_LEAD_LO
    bcs tkChNext                 // PAL 300-311: the next picture has not begun
    bcc tkChLate                 // 256-299: past the whole picture
tkLateLine:
    lda TK_LINE
    sec
    sbc #8
    sec
    sbc TK_YOLD
    clc
    adc TK_YNEW                  // the row's first line in the next frame
    cmp TK_BEAM
    beq tkChLate
    bcs tkChNext                 // the row starts below the beam
tkChLate:
    lda TK_ROW
    sta TK_TORN
tkChNext:
    clc
    lda kPtr
    adc #<320
    sta kPtr
    lda kPtr+1
    adc #>320
    sta kPtr+1
    clc
    lda TK_SRC
    adc #<320
    sta TK_SRC
    lda TK_SRC+1
    adc #>320
    sta TK_SRC+1
    lda TK_SRC+2
    adc #0
    sta TK_SRC+2
    inc TK_ROW
    lda TK_ROW
    cmp TK_NROWS
    beq tkChDone
    jmp tkChRow
tkChDone:
    rts

// --- tkLineToRow24 -- tkLineBuf into char row 24 ($3E00), behind the beam ---
//  Once the beam has drawn row 24 in frame TK_LAST (line 248 at Y scroll 0). The
//  next frame shows Y scroll 7, which hides row 24, so the row has until the beam
//  reaches it in the frame after that.
tkLineToRow24:
    lda frameCount
    cmp TK_LAST
    bne tkL24Go                  // frame TK_LAST is over
    jsr tkBeam
    bcc tkL24Line
    cmp #TK_LEAD_LO
    bcs tkLineToRow24            // PAL 300-311: this frame's picture is still to come
    bcc tkL24Go                  // 256-299: below the picture
tkL24Line:
    cmp #248
    bcc tkLineToRow24
tkL24Go:
    php
    sei                          // no display switch between the test and the writes
    lda kbFocus
    cmp TK_ME
    beq tkL24Write
    jmp tkLost
tkL24Write:
    ldx #0
tkL24Lo:
    lda tkLineBuf,x
    sta $3E00,x
    inx
    bne tkL24Lo
    ldx #63
tkL24Hi:
    lda tkLineBuf+256,x
    sta $3F00,x
    dex
    bpl tkL24Hi
    plp
    rts

// --- tkBeam -- the beam's line, read consistently ---
//  $D011 bit 7 and $D012 are one 9-bit line in two registers: read separately, a
//  wrap from line 311 to 0 between the reads gives line 256. $D012 is read before
//  and after $D011, and the read repeats if the line moved.
//  Output: A = TK_BEAM = bits 0-7, C = bit 8. Clobbers X.
tkBeam:
    ldx $d012
    lda $d011
    cpx $d012
    bne tkBeam
    asl                          // C = bit 8
    stx TK_BEAM
    txa
    rts

// --- tkDrawColumn -- horizontal: up to four rows of column 39 (under the border) ---
//  Rows 0 .. TK_BAND-1: the band does not scroll.
tkDrawColumn:
    lda TK_DRAW
    cmp #TK_BAND
    bcs tkDrawRts
    lda #39
    sta TK_COL
    ldx #4
tkDrawLp:
    txa
    pha
    lda TK_DRAW
    sta TK_ROW
    jsr tkCharAt
    ldx #39
    ldy TK_ROW
    jsr kPrintCharAt
    pla
    tax
    inc TK_DRAW
    lda TK_DRAW
    cmp #TK_BAND
    bcs tkDrawRts
    dex
    bne tkDrawLp
tkDrawRts:
    rts

// --- tkBuildLine -- vertical: up to six glyphs of the incoming line into tkLineBuf ---
//  The incoming line is row 25 at the current message position: after the next
//  step (position + 3) it is row 24. Glyph g of the font is 8 bytes at its record's
//  base + 8g, copied with kReuDmaRange to tkLineBuf + 8 x column.
tkBuildLine:
    lda TK_DRAW
    cmp #40
    bcs tkBuildRts
    ldx #6
tkBuildLp:
    txa
    pha
    lda TK_DRAW
    sta TK_COL
    lda #25
    sta TK_ROW
    jsr tkCharAt                 // A = the screen code
    ldx #0
    stx reuFsPtr+1
    asl
    rol reuFsPtr+1
    asl
    rol reuFsPtr+1
    asl
    rol reuFsPtr+1               // x 8
    clc
    adc TK_FREC+2
    sta reuFsPtr
    lda reuFsPtr+1
    adc TK_FREC+3
    sta reuFsPtr+1
    lda #0
    adc TK_FREC+4
    sta reuFsPtr+2
    lda TK_DRAW
    ldx #0
    stx kPtr+1
    asl
    rol kPtr+1
    asl
    rol kPtr+1
    asl
    rol kPtr+1                   // x 8
    clc
    adc #<tkLineBuf
    sta kPtr
    lda kPtr+1
    adc #>tkLineBuf
    sta kPtr+1
    lda #8
    sta kArg+6
    lda #0
    sta kArg+7
    jsr kReuDmaRange
    pla
    tax
    inc TK_DRAW
    lda TK_DRAW
    cmp #40
    bcs tkBuildRts
    dex
    bne tkBuildLp
tkBuildRts:
    rts

// --- tkCharAt -- A = the message character for cell (TK_COL, TK_ROW) ---
//  Rows are staggered by three characters, so the screen reads as a moving pattern
//  rather than 25 copies of one line. TK_ROW reaches 25 (the vertical incoming line).
tkCharAt:
    lda TK_ROW
    asl
    clc
    adc TK_ROW                   // 3 x row
    adc TK_COL
    adc TK_POS
    cmp #TK_MSG_LEN
    bcc tkCaGo
    sbc #TK_MSG_LEN
tkCaGo:
    tay
    lda tkMsg,y
    rts

// --- tkHook -- the frame hook (horizontal): X = the event (NMI context) ---
tkHook:
    cpx #0
    bne tkHookBand
    lda #TK_BAND_LINE - 2        // the frame: two lines before the band's, please
    sta splitLineLo
    lda #0
    sta splitLineHi
    rts
tkHookBand:
    lda #TK_BAND_LINE
tkHookWait:
    cmp $d012
    beq tkHookSet
    bcs tkHookWait               // wait for the band's first line: the write lands
tkHookSet:                       //   in its first cycles, never part-way across it
    lda $d016
    and #$F0
    ora #$08                     // 40 columns, X scroll 0: the band stands still
    sta $d016
    rts

tkBand:
    .text "the band is a raster split -- q quits"
tkBandEnd:

tkFontName:
    .text "gordon.fnt"
    .byte 0
tkMsg:
    .text "gordonOS smooth scrolling -- the fine scroll is applied by the NMI frame service in the invisible lines, the coarse step chases the beam -- "
tkMsgEnd:
//  3 x 25 + 39 + (TK_MSG_LEN - 1) must stay below 256 and below 2 x TK_MSG_LEN: one
//  byte, and one subtraction back into range.
.assert "ticker: the message fits the one-subtraction index", TK_MSG_LEN > 113 && TK_MSG_LEN < 143, true
tkLineBuf:
    .fill 320, 0
