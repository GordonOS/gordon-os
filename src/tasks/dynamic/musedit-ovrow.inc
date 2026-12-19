// ==========================================
//  musedit-ovrow.inc -- overlay: deleting keys and rows, the armed duration
// ==========================================
//  Assembled at the window. Its entries are reached through the resident stubs in
//  musedit.inc; it calls resident code only (the seek, the gap primitives, the
//  undo stack, the drawing). Nothing here is written to.

// --- muDelPairOv -- splice the 2-byte event at MU_SEKLO/HI out of MU_SKV ---
//  One undo record, so a caller that splices several voices decides the grouping
//  itself through muRecCont. Clobbers A, X, Y, kPtr.
muDelPairOv:
    jsr muRecAtSek  // the undo record: 2 bytes at the onset go away
    lda #2
    sta muRecOldN
    lda #0
    sta muRecNewN
    jsr muCapOld
    lda #2
    sta muInsN
    lda muSekLo
    sta muInsLo
    lda muSekHi
    sta muInsHi
    lda muSkV
    jsr muDelGap
    jmp muPushEdit

// --- muDelKeyOv -- remove the event at the cursor and close the gap ---
//  Only an onset answers, and the HLT pair is never a timed event, so the
//  terminator cannot be deleted and the voice keeps its last pair.
muDelKeyOv:
    jsr muSeek
    lda muSekKind
    beq muDkGoOv
    jmp muMsgNoEvent
muDkGoOv:
    jsr muPhHere                // a body's timing is every call site's timing
    bcs muDkPhraseOv
    jsr muDelPairOv
    lda muSekRow                // the row the event was on: its line, and the HLT line
    ldx muSekRow+1              //   above it when this was the voice's first event
    jsr muRedrawBand
    lda muTgtLo                 // the cursor stays on the row it deleted from
    ldx muTgtHi
    jmp muCurSettle
muDkPhraseOv:
    jmp muPhRefuse

// --- muDelRowsOv -- delete the A rows at the cursor row from every voice ---
//  A row of music is what all three voices play on it, so a row delete takes those
//  rows' events out of every voice. The voices need not tile the rows the same way
//  -- a whole-bar rest in one lane over sixteen 16ths in another is the same bar of
//  music -- so each voice is walked on its own, consuming an event by its own length
//  until the window is empty.
//  Every voice is walked once BEFORE any of them is spliced, and an event that runs
//  past either end of the window is refused with that voice named: a row boundary
//  inside a note is not a row to remove. A refusal leaves the image untouched, and
//  however many splices the delete takes, it is one undo action.
//  In: A = rows to delete, 1 or more. Clobbers A, X, Y, kPtr.
muDelRowsOv:
    sta muDrRows
    jsr muPhBlock               // a body's timing is every call site's timing
    bcc muDrOpenOv
    jmp muDrPhraseOv              // out of branch range: the refusal prints the phrase
muDrOpenOv:
    jsr muCursorAbs             // the window starts on the cursor's row
    sta muDrT0
    stx muDrT0+1
    lda #0
    sta muDrPass
    sta muRecCont               // the first splice opens the undo action
    jmp muDrPassGoOv              // (the refusal below is reached by branch only)
muDrSpanOv:
    lda muSkV                   // the message names the voice that blocks the window
    clc
    adc #M_SPAN1
    jmp muMsgGo
muDrPassGoOv:
    lda #0
    sta muSkV
muDrVoiceOv:
    lda muDrT0                  // every voice is walked from the top of the window
    sta muTgtLo
    lda muDrT0+1
    sta muTgtHi
    clc                         // muDrEnd = the row the window ends on
    lda muTgtLo
    adc muDrRows
    sta muDrEnd
    lda muTgtHi
    adc #0
    sta muDrEnd+1
muDrEventOv:
    jsr muSeekAt
    lda muSekKind
    cmp #2
    beq muDrVoiceNextOv           // the voice ends inside the window: nothing more
    cmp #0
    bne muDrSpanOv                // an event that starts above the window...
    lda muDrEnd                 // ...or one that runs past the bottom of it
    sec
    sbc muSekEnd
    lda muDrEnd+1
    sbc muSekEnd+1
    bcc muDrSpanOv
    lda muDrPass
    bne muDrTakeOv
    lda muSekEnd                // checking: step to the event that follows this one
    sta muTgtLo
    lda muSekEnd+1
    sta muTgtHi
    jmp muDrMoreOv
muDrTakeOv:
    jsr muDelPairOv               // the pair goes and the voice's tail closes up
    lda #1                      // the next splice appends to the action in flight
    sta muRecCont
    lda muDrEnd                 // the window closes by the rows that event held
    sec
    sbc muSekSpan
    sta muDrEnd
    lda muDrEnd+1
    sbc muSekSpan+1
    sta muDrEnd+1
muDrMoreOv:
    lda muTgtLo                 // rows are left while the walk is above the end
    cmp muDrEnd
    lda muTgtHi
    sbc muDrEnd+1
    bcc muDrEventOv
muDrVoiceNextOv:
    inc muSkV
    lda muSkV
    cmp #3
    bcc muDrVoiceOv
    lda muDrPass
    bne muDrDoneOv
    lda #1
    sta muDrPass                // every voice fitted: walk them again, splicing
    jmp muDrPassGoOv
muDrDoneOv:
    lda muRecCont               // nothing was spliced: the rows held no event
    beq muDrNoneOv
    lda #0
    sta muRecCont               // the action is closed: the next edit starts one
    lda muDrT0
    ldx muDrT0+1
    jsr muRedrawBand
    lda muDrT0                  // the cursor stays on the rows it emptied
    ldx muDrT0+1
    jmp muCurSettle
muDrNoneOv:
    lda #M_NO_EVENT
    jmp muMsgGo
muDrPhraseOv:
    jmp muPhRefuse

// --- muDelKey2Ov -- SHIFT+INST/DEL: the command on this line, else the row's event ---
muDelKey2Ov:
    jsr muCmdHere
    bcc mdkCmdOv                  // a command on this line: that is what goes
    jsr muCursorIdx
    tay
    cpy #MU_GRID_ROWS
    bcs mdkEventOv
    lda muLnKind,y
    beq mdkGoneOv                 // a command line another lane owns: nothing here
mdkEventOv:                       // the row's own line: the event's own delete
    jmp muDelKeyOv
mdkKeepOv:
    lda #M_KEEP_HLT
    jmp muMsgGo
mdkCmdOv:
    cmp #MU_MN_HLT              // the voice's last pair is its terminator: remove it
    beq mdkKeepOv                 //   and the walk has no end, so the voice cannot be
    sta muObjId                 //   read again. The id names the pair: a removal is
    lda muCmdVal                //   the nearest one of that id at this boundary, so a
    sta muObjVal                //   value wider than a byte cannot hide it
    lda #0
    sta muObjMatch
    jsr muBandRebuild
    jsr muSeek
    jsr muSekTailOk             // a pair in the run before the HLT reads as an onset
    lda muSekKind
    bne mdkGoneOv                 // the row's event started above: no boundary
    jsr muObjFind
    bcs mdkGoneOv                 // not in the run: nothing to remove
    jsr muRecAtObj              // the undo record: two bytes at MU_OBJLO/HI
    lda #2
    sta muRecOldN
    lda #0
    sta muRecNewN
    jsr muCapOld
    lda #2
    sta muInsN
    lda muObjLo
    sta muInsLo
    lda muObjLo+1
    sta muInsHi
    lda muSkV
    jsr muDelGap
    jsr muPushEdit
    lda muCmdRow                // the line came out of the group, so everything from
    ldx muCmdRow+1              //   the command's own row down has moved up
    jsr muRedrawBand
    lda muCmdRow                // the cursor stays on the row the command was on
    ldx muCmdRow+1
    jmp muCurSettle
mdkGoneOv:
    jmp muNoEvent               // rebuild the band, then "no event"

// --- muArmKeyOv -- '1'..'9' arms the duration a new note is written with ---
//  1-7 are the plain classes (whole ... 64th, muDurTab's order) and the dot
//  state rides along; 8 and 9 are the utility lengths UTL and UTV -- class 1,
//  where bit 5 picks UTV, so they carry no dots at all.
muArmKeyOv:
    sec
    sbc #'1'
    cmp #7
    bcs muAkUtilOv
    tax
    jsr muDotBits               // the dot or triplet mark the new class keeps
    sta muTmp
    lda muDurTab,x
    ora muTmp
    sta muDurArm
    jmp muDrawArm
muAkUtilOv:
    cmp #8
    beq muAkUtvOv
    lda #$04                    // UTL
    bne muAkSetOv
muAkUtvOv:
    lda #$24                    // UTV
muAkSetOv:
    sta muDurArm
    jmp muDrawArm

// --- muDotCycleOv -- '.': none -> dotted -> double-dotted -> triplet -> none ---
//  The utility class does not cycle: its bit 5 picks UTV, not a dot. The 64th has no
//  dot either -- its class byte IS $20 -- so on a 64th the key swaps the plain length
//  for a triplet and back, which is the only pair the format can write there.
muDotCycleOv:
    lda muDurArm
    and #$1c
    bne muDcClassOv               // a plain class: bits 5 and 7 are the dot state
    lda muDurArm                // the 64th: plain <-> triplet
    eor #$80
    sta muDurArm
    jmp muDrawArm
muDcClassOv:
    cmp #$04                    // class 1
    beq muDcRtsOv
    lda muDurArm
    and #$a0
    beq muDcDotOv
    cmp #$20
    beq muDcDdOv
    cmp #$a0
    beq muDcTriOv
    lda #$00                    // triplet -> plain
    beq muDcSetOv
muDcDotOv:
    lda #$20
    bne muDcSetOv
muDcDdOv:
    lda #$a0
    bne muDcSetOv
muDcTriOv:
    lda #$80
muDcSetOv:
    sta muTmp
    lda muDurArm
    and #$1c
    ora muTmp
    sta muDurArm
    jmp muDrawArm
muDcRtsOv:
    rts

