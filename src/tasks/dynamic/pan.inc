// ==========================================
//  pan.inc -- a picture wider than the screen, panned smoothly
// ==========================================
//  The picture (pan.wid) is the hires bitmap's own cell order, 80 cells wide and
//  50 char rows tall: char row R, cell C at file offset R * 640 + C * 8. The screen
//  shows cells PN_COL .. PN_COL + 39 of rows PN_RW .. PN_RW + 24, so each char row of
//  the window is 320 contiguous bytes of the file.
//
//  The fine scroll, through the kernel's published fineD016 and fineD011 (38 columns
//  and 24 rows: CSEL and RSEL 0, so the border hides the partly scrolled edges),
//  applied by the NMI frame service at line 300 (PAL; line 13 NTSC), below the
//  picture. Each axis that moves (both by default; the argument h or v keeps to
//  one, the other staying at its start) moves one pixel a frame: moving right the X scroll runs 7 down
//  to 0, moving left 0 up to 7, and likewise Y for down and up. When an axis runs
//  out of fine values the window moves a cell (a coarse step) and that axis starts
//  again at the other end. At an edge the axis holds for one frame and turns round:
//  its steps keep their place in the 8-frame cycle, so the two axes, which start
//  together, always step in the same frame and one copy covers both. The two values are stored one after the other; an NMI
//  that lands between the two stores (a 4-cycle window) shows one frame with the
//  new X and the old Y.
//  The coarse step chases the beam: in the frame that shows the last fine value,
//  the new fine values are set and the window is copied from the file row by row,
//  each row once the beam has drawn it in this frame (25 transfers of 320 bytes
//  through kReuDmaRange). The NMI applies the new fine values below the picture, so
//  the next frame shows the new cells and the new fine scroll together. A row has
//  almost a whole frame to arrive: from the beam leaving it in this frame to the
//  beam reaching it in the next.
//  A row written after the beam has reached it in the next frame tears that frame:
//  PN_LATE counts those steps against PN_STEPS, PN_WORST holds the highest row it
//  happened at.
//  The pattern is uniform white on black: the colour matrix is set once, at the
//  start, and never moves.

pan:
    lda #0                       // mode 0: hires
    ldx #6;   stx kArg           // border: blue
    ldx #0;   stx kArg+1         // bg0: black
    stx kArg+2; stx kArg+3
    jsr kAllocScreen
    bcc pnScreen
pnIdle0:
    lda #SYS_YIELD
    jsr syscall                  // no screens (or no picture): idle forever
    jmp pnIdle0

pnScreen:
    // --- the direction: a first argument h or v keeps to one axis ---
    lda #0
    sta PN_MODE
    lda dataPtr
    ora dataPtr+1
    beq pnArgDone
    ldy #0
pnArgSp:
    lda (dataPtr),y
    beq pnArgDone
    cmp #' '
    bne pnArgCh
    iny
    bne pnArgSp
    beq pnArgDone
pnArgCh:
    ldx #1
    cmp #'h'
    beq pnArgSet
    inx
    cmp #'v'
    bne pnArgDone
pnArgSet:
    stx PN_MODE
pnArgDone:
    // --- the picture's record: pan.wid in the REU filesystem ---
    lda #<pnName
    sta kArg
    lda #>pnName
    sta kArg+1
    lda #<PN_REC
    sta kPtr
    lda #>PN_REC
    sta kPtr+1
    jsr kReuOpen
    bcs pnIdle0                  // no pan.wid: nothing to show
    jsr kDisableCursor
    lda #SYS_GETTID
    jsr syscall
    sta PN_ME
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
    lda #1
    jsr kSetTextColor            // white pixels on black
    //  A space in every cell: printing sets the cell's colour (the matrix byte is
    //  the text colour over bg0), and nothing else here writes the matrix.
    lda #0
    sta PN_ROW
pnColourRow:
    lda #0
    sta PN_X
pnColourCell:
    lda #' '
    ldx PN_X
    ldy PN_ROW
    jsr kPrintCharAt
    inc PN_X
    lda PN_X
    cmp #40
    bne pnColourCell
    inc PN_ROW
    lda PN_ROW
    cmp #25
    bne pnColourRow
    // --- the window at the top left, X and Y scroll 7, the camera moving right and down ---
    lda #$ff
    sta PN_WORST
    lda #0
    sta PN_DIRTY
    lda #7
    sta PN_X
    sta PN_Y
    sta PN_YOLD
    lda #0
    sta PN_COL
    sta PN_RW
    sta PN_DX
    sta PN_DY
    sta PN_STEPS
    sta PN_LATE
    lda frameCount
    sta PN_LAST
    jsr pnCopy
    lda #0
    sta PN_LATE                  // the first copy is not a step
    lda #$ff
    sta PN_WORST
    lda #7
    sta fineD016                 // CSEL 0 + X scroll 7
    sta fineD011                 // RSEL 0 + Y scroll 7
    lda PN_ME
    sta fineOwner                // last: the values are in place
pnLoop:
    jsr kReadKey
    cmp #'q'
    beq pnExit
    lda kbFocus
    cmp PN_ME
    bne pnIdle                   // not displayed: the pan waits
    lda frameCount
    cmp PN_LAST
    beq pnIdle                   // the same frame
    sta PN_LAST
    lda PN_DIRTY
    beq pnFrameGo
    lda #0
    sta PN_DIRTY
    lda PN_Y
    sta PN_YOLD
    jsr pnCopy                   // back on screen after a stopped copy: all of it
    jmp pnIdle
pnFrameGo:
    jsr pnFrame
pnIdle:
    lda #SYS_YIELD
    jsr syscall
    jmp pnLoop
pnExit:
    lda #$ff
    sta fineOwner                // the standard picture from the next frame
    lda #SYS_EXIT
    jsr syscall

// --- pnFrame -- one displayed frame's work (PN_LAST = this frame) ---
pnFrame:
    lda PN_Y
    sta PN_YOLD
    lda #0
    sta PN_MOVED
    lda PN_MODE
    cmp #2
    beq pnNoX                    // vertical only
    jsr pnAxisX
pnNoX:
    lda PN_MODE
    cmp #1
    beq pnNoY                    // horizontal only
    jsr pnAxisY
pnNoY:
    lda PN_X
    ldx PN_Y
    sta fineD016                 // the NMI applies them below this frame's picture
    stx fineD011
    lda PN_MOVED
    beq pnFrameRts
    jsr pnCopy                   // ...and the new cells arrive behind the beam
    inc PN_STEPS
    lda PN_TORN
    bmi pnFrameRts               // every row arrived in time
    inc PN_LATE
    cmp PN_WORST
    bcs pnFrameRts
    sta PN_WORST
pnFrameRts:
    rts

// --- pnAxisX -- the next X scroll; a cell step sets PN_MOVED ---
pnAxisX:
    lda PN_DX
    bne pnXLeft
    // the camera moves right: the picture moves left, X scroll 7 -> 0
    lda PN_X
    beq pnXRStep
    dec PN_X
    rts
pnXRStep:
    lda PN_COL
    cmp #40
    bne pnXRGo
    lda #1
    sta PN_DX                    // the right edge: turn round, holding one frame
    rts
pnXRGo:
    inc PN_COL                   // one cell on, shown with X scroll 7
    lda #7
    sta PN_X
    inc PN_MOVED
    rts
    // the camera moves left: the picture moves right, X scroll 0 -> 7
pnXLeft:
    lda PN_X
    cmp #7
    beq pnXLStep
    inc PN_X
    rts
pnXLStep:
    lda PN_COL
    bne pnXLGo
    lda #0
    sta PN_DX                    // the left edge: turn round, holding one frame
    rts
pnXLGo:
    dec PN_COL                   // one cell back, shown with X scroll 0
    lda #0
    sta PN_X
    inc PN_MOVED
    rts

// --- pnAxisY -- the next Y scroll; a char-row step sets PN_MOVED ---
pnAxisY:
    lda PN_DY
    bne pnYUp
    // the camera moves down: the picture moves up, Y scroll 7 -> 0
    lda PN_Y
    beq pnYDStep
    dec PN_Y
    rts
pnYDStep:
    lda PN_RW
    cmp #25
    bne pnYDGo
    lda #1
    sta PN_DY                    // the bottom edge: turn round, holding one frame
    rts
pnYDGo:
    inc PN_RW                    // one row on, shown with Y scroll 7
    lda #7
    sta PN_Y
    inc PN_MOVED
    rts
    // the camera moves up: the picture moves down, Y scroll 0 -> 7
pnYUp:
    lda PN_Y
    cmp #7
    beq pnYUStep
    inc PN_Y
    rts
pnYUStep:
    lda PN_RW
    bne pnYUGo
    lda #0
    sta PN_DY                    // the top edge: turn round, holding one frame
    rts
pnYUGo:
    dec PN_RW                    // one row back, shown with Y scroll 0
    lda #0
    sta PN_Y
    inc PN_MOVED
    rts

// --- pnCopy -- the window (cells PN_COL .. +39) to the screen, behind the beam ---
//  Char row R starts at line 48 + Y + 8R for Y scroll Y. Row R is copied once the
//  beam has drawn it in frame PN_LAST (the raster is at 56 + PN_YOLD + 8R or below)
//  or that frame is over, and is late if the beam has reached it in the next one
//  (line 48 + PN_Y + 8R) by the time it is written.
//  The screen is written only while it is displayed (kbFocus = this task, tested
//  with the write under sei): a display switch stops the copy, leaving PN_DIRTY
//  set, and the loop copies the whole window again when the screen comes back.
//  Clobbers A, X, Y, kPtr, kArg..kArg+7, reuFsPtr.
pnCopy:
    lda #$ff
    sta PN_TORN
    // PN_PTR = the record's base + PN_COL x 8
    lda PN_COL
    asl
    asl
    asl
    sta PN_PTR
    lda #0
    rol                          // the carry out of the shift (40 x 8 = 320)
    sta PN_PTR+1
    clc
    lda PN_PTR
    adc PN_REC+2
    sta PN_PTR
    lda PN_PTR+1
    adc PN_REC+3
    sta PN_PTR+1
    lda #0
    adc PN_REC+4
    sta PN_PTR+2
    ldx PN_RW                    // + PN_RW x 640: the window's first row
    beq pnRowBase
pnRowAdd:
    clc
    lda PN_PTR
    adc #<640
    sta PN_PTR
    lda PN_PTR+1
    adc #>640
    sta PN_PTR+1
    lda PN_PTR+2
    adc #0
    sta PN_PTR+2
    dex
    bne pnRowAdd
pnRowBase:
    lda #<$2000
    sta kPtr
    lda #>$2000
    sta kPtr+1
    lda #0
    sta PN_ROW
pnCopyRow:
    lda PN_ROW
    asl
    asl
    asl                          // x 8 (R <= 24: no carry)
    adc #56
    adc PN_YOLD
    sta PN_LINE                  // the first line below row R (<= 255)
pnWait:
    lda frameCount
    cmp PN_LAST
    bne pnGo                     // frame PN_LAST is over: no more waiting
    lda $d011
    bmi pnGo                     // lines 256 and up: below the picture
    lda PN_LINE
    cmp $d012
    beq pnGo
    bcs pnWait                   // the beam is still above the row's end
pnGo:
    lda PN_PTR
    sta reuFsPtr
    lda PN_PTR+1
    sta reuFsPtr+1
    lda PN_PTR+2
    sta reuFsPtr+2
    lda #<320
    sta kArg+6
    lda #>320
    sta kArg+7
    php
    sei                          // no display switch between the test and the write
    lda kbFocus
    cmp PN_ME
    bne pnCopyLost
    jsr kReuDmaRange             // kPtr comes back as it went in
    plp
    //  In time? Frame PN_LAST: yes. The next frame: if the beam has not reached
    //  the row (line 48 + PN_Y + 8R). Any later frame: no.
    lda PN_TORN
    bpl pnRowNext                // this copy is already late
    sec
    lda frameCount
    sbc PN_LAST
    beq pnRowNext
    cmp #1
    bne pnRowLate
    lda $d011
    bmi pnRowLate                // lines 256 and up: past the whole picture
    lda PN_LINE
    sec
    sbc #8
    sec
    sbc PN_YOLD
    clc
    adc PN_Y                     // line 48 + PN_Y + 8R: the row's first line
    cmp $d012
    beq pnRowLate
    bcs pnRowNext                // the row starts below the beam
pnRowLate:
    lda PN_ROW
    sta PN_TORN
pnRowNext:
    clc
    lda kPtr
    adc #<320
    sta kPtr
    lda kPtr+1
    adc #>320
    sta kPtr+1
    clc                          // the next row of the picture: 640 bytes on
    lda PN_PTR
    adc #<640
    sta PN_PTR
    lda PN_PTR+1
    adc #>640
    sta PN_PTR+1
    lda PN_PTR+2
    adc #0
    sta PN_PTR+2
    inc PN_ROW
    lda PN_ROW
    cmp #25
    beq pnCopyDone
    jmp pnCopyRow
pnCopyDone:
    rts
pnCopyLost:
    plp
    lda #1
    sta PN_DIRTY                 // the whole window again once it is displayed
    rts

pnName:
    .text "pan.wid"
    .byte 0
