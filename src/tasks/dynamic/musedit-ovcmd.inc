// ==========================================
//  musedit-ovcmd.inc -- overlay: the command picker, the bar prompt and the link
// ==========================================
//  Assembled at the window. Its entries are reached through the resident stubs in
//  musedit.inc; it calls resident code only (the decoder, the encoder, the note
//  queries, the undo stack, the drawing). Nothing here is written to.

// --- muFindCmdOv -- the first row that draws a given command ---
//  In: MU_FINDID (the mnemonic id), MU_FINDVAL (its operand), MU_FINDANY (1 = any
//      row), MU_FINDAFTER (the 16-bit row to pass when MU_FINDANY is 0).
//  Out: C=0 with MU_FNDROW = that row and MU_FNDLINE = the command's line index
//      inside the row's group (0 is the row's top line); C=1 when the tune has no
//      such command.
//  A row's commands are logged per voice and class, so the search covers all six
//  blocks: the caller picks its lane from the depth afterwards.
muFindCmdOv:
    jsr muWalkStart
mfcRowOv:
    jsr muGrpOpen
    bcc mfcScanOv
    jmp mfcNoneOv                 // the tune ended: no such command
mfcScanOv:
    lda muFindAny               // a row at or above MU_FINDAFTER cannot match when
    bne mfcBlocksOv               //   the caller wants the next one; skip its scan
    lda muGrpRow+1
    cmp muFindAfter+1
    bcc mfcNextRowOv
    bne mfcBlocksOv
    lda muGrpRow
    cmp muFindAfter
    bcc mfcNextRowOv
    beq mfcNextRowOv
mfcBlocksOv:
    ldx #0                      // one queue per voice, so the voices are the blocks
mfcBlockOv:
    lda muLogN,x
    beq mfcBlkNextOv
    lda muLogBase,x
    sta muTmp2                  // the slot, from the block's first
    lda #0
    sta muTmpH                  // ...and its depth in the block
mfcSlotOv:
    ldy muTmp2
    lda (muLogIdP),y
    cmp muFindId
    bne mfcStepOv
    lda muLogHi,y
    bne mfcStepOv                 // a 16-bit operand is never a phrase number
    lda (muLogLoP),y
    cmp muFindVal
    beq mfcMaybeOv
mfcStepOv:
    inc muTmp2
    inc muTmpH
    lda muTmpH
    cmp muLogN,x
    bcc mfcSlotOv
mfcBlkNextOv:
    inx
    cpx #3
    bcc mfcBlockOv
mfcNextRowOv:
    lda muOn                    // the producer reports no row for a tune that has
    ora muOn+1                  //   ended, so its own halt flags are the end test
    ora muOn+2
    beq mfcNoneOv
    jmp mfcRowOv
mfcMaybeOv:
    lda muFindAny
    bne mfcTakeOv
    lda muGrpRow+1              // only a row past MU_FINDAFTER will do
    cmp muFindAfter+1
    bcc mfcStepOv
    bne mfcTakeOv
    lda muGrpRow
    cmp muFindAfter
    bcc mfcStepOv
    beq mfcStepOv                 // the cursor's own row is not after itself
mfcTakeOv:
    stx muFndVoice              // the block IS the voice
    lda muTmpH                  // ...and the depth IS the line
    sta muFndLine
    lda muGrpRow
    sta muFndRow
    lda muGrpRow+1
    sta muFndRow+1
    clc
    rts
mfcNoneOv:
    sec
    rts

// --- muBarFindOv -- the first row that falls in bar MU_OBJVAL ---
//  In: MU_OBJVAL/MU_OBJVALHI = the bar wanted, 1-based, and no walk state to preserve:
//  the walk never touches those two bytes, which is what lets them carry the target.
//  Out: C=0 with MU_FNDROW, MU_FNDLINE and MU_FNDVOICE set for mlkJumpOv -- the line is
//  the row's OWN line, the last of its group -- or C=1 when the tune ends first. The
//  producer is left parked where the search stopped, so a refusing caller must rebuild
//  the band (muBandRebuild) before drawing anything.
muBarFindOv:
    jsr muWalkStart
mbfRowOv:
    jsr muGrpOpen
    bcs mbfNoneOv                 // every voice halted: the tune ends inside that bar
    lda muBarNo+1               // the bar the row just opened falls in
    cmp muObjValHi
    bcc mbfNextOv
    bne mbfTakeOv
    lda muBarNo
    cmp muObjVal
    bcs mbfTakeOv
mbfNextOv:
    lda muOn                    // the halt flags are the walk's own end test
    ora muOn+1
    ora muOn+2
    bne mbfRowOv
mbfNoneOv:
    sec
    rts
mbfTakeOv:
    lda muGrpRow
    sta muFndRow
    lda muGrpRow+1
    sta muFndRow+1
    lda muLogLns                // the group's command lines come first, so the row's
    sta muFndLine               //   own line is the one after all of them
    lda muVoice                 // the jump keeps the cursor's voice
    sta muFndVoice
    clc
    rts

// --- muBarPrevOv -- the bar before the cursor's, when there is one ---
//  Falls into muBarGoOv when there is one. The key chain reaches this routine with a
//  jmp, so the "nothing before bar 1" path ends in the idle loop like every other
//  key handler: an rts here pops a frame the chain never pushed.
muBarPrevOv:
    jsr muBarOf
    sec
    sbc #1
    sta muObjVal
    txa
    sbc #0
    sta muObjValHi
    ora muObjVal
    beq muBarIdleOv               // bar 1 has nothing before it

// --- muBarGoOv -- jump to bar MU_OBJVAL, or say there is no such bar ---
//  A bar move is refused while the player runs: the playhead's follow owns the band,
//  and the search below walks the tune, so a jump would leave the two apart.
muBarGoOv:
    jsr muPlaying
    bcs muBarIdleOv
    jsr muBarFindOv
    bcc mbgGoOv
    jsr muBandRebuild           // the search walked the producer: put it back
    lda #M_NO_BAR
    jsr muMsgGo                 // this path returns: the dispatch pushed no frame
muBarIdleOv:
    rts
mbgGoOv:
    jmp mlkJumpOv

// --- muBarNextOv -- the bar after the cursor's ---
muBarNextOv:
    jsr muBarOf                 // A/X = the cursor's bar
    clc
    adc #1
    sta muObjVal
    txa
    adc #0
    sta muObjValHi
    jmp muBarGoOv

// --- muBarPromptOv -- row 0: type the bar to go to ---
//  The object panel's operand entry with a different last step: RETURN jumps to the
//  bar and STOP leaves the view alone. The value starts at the cursor's own bar, so
//  the prompt opens showing where you are, and the first digit typed replaces it.
muBarPromptOv:
    jsr muPlaying               // a jump would fight the playhead's follow
    bcs muBarIdleOv               // "? stop first" owns row 0 until it retires
    jsr muBarOf
    sta muObjVal
    stx muObjValHi
    lda #0
    sta muObjFresh              // the first digit starts the number afresh
    sta muObjEmpty              // and the bar it opened on shows
mbtDrawOv:
    jsr muBlinkOff              // the repaint below must not race a live block
    jsr muClearRow0
    lda #M_BAR2
    jsr muMsg
    lda muObjEmpty              // empty only when every character was deleted: the bar
    bne mbtNoNumOv                //   the prompt opened on still reads as itself
    lda muObjVal
    ldx muObjValHi
    jsr muNum16
mbtNoNumOv:
    jsr muBlinkOn               // the block follows the value as digits come and go
mbtKeyOv:
    jsr kReadKey
    beq mbtWaitOv
    cmp #$81                    // RETURN: go there
    beq mbtTakeOv
    cmp #$83                    // STOP: leave the view alone
    beq mbtRtsOv
    cmp #$80                    // INST/DEL: back one digit
    beq mbtBackOv
    sec
    sbc #'0'
    bcc mbtKeyOv                  // not a digit
    cmp #10
    bcs mbtKeyOv
    jsr muValAcc                // the first digit replaces the bar, later ones extend
    jmp mbtDrawOv
mbtWaitOv:
    lda #SYS_YIELD
    jsr syscall
    jmp mbtKeyOv
mbtBackOv:
    lda muObjEmpty
    bne mbtDrawOv                 // nothing shown: there is nothing to delete
    lda #1
    sta muObjFresh              // a digit typed now extends what the delete leaves
    lda muObjVal
    ora muObjValHi
    beq mbtBackClearOv            // the lone '0' was the last character: it goes too
    jsr muValDiv10
    lda muObjVal
    ora muObjValHi
    bne mbtDrawOv                 // a digit is left: repaint it
mbtBackClearOv:
    lda #1
    sta muObjEmpty
    jmp mbtDrawOv
mbtTakeOv:
    jsr muBlinkOff              // RETURN ends the prompt, whether it jumps or refuses
    lda muObjVal
    ora muObjValHi
    beq mbtRtsOv                  // bar 0 does not exist
    jmp muBarGoOv                 // muBarGoOv is out of branch range from here
mbtRtsOv:
    jsr muBlinkOff              // STOP -- a no-op when mbtTakeOv already ran it
    jsr muDrawHead              // the prompt only touched row 0, so the head takes it back
    rts

// --- muLinkKeyOv -- SHIFT+D: from a call to its definition, and back to a call ---
//  On a CALL's line the cursor goes to that phrase's DEF; on a DEF's line it goes
//  to the next call of the same phrase below the cursor, and round to the first
//  one when there is none below, so repeated presses tour the call sites. The
//  cursor lands on the line that carries the command, not on the row's own line,
//  and the window puts that row at its top.
muLinkKeyOv:
    lda #0                      // nothing has walked the producer yet
    sta muLinkW
    jsr muCmdHere
    bcc mlkHaveOv
    lda #M_NOT_PHRASE
    jmp mlkSayOv
mlkHaveOv:
    cmp #MU_MN_CALL
    bne mlkNotCallOv
    lda #MU_MN_DEF              // a definition is anywhere: the first one
    sta muFindId
    lda muCmdVal
    sta muFindVal
    lda #1
    sta muFindAny
    jsr muFindCmdOv
    bcc mlkJumpOv
    lda #M_NO_DEF
    jmp mlkSayOv
mlkNotCallOv:
    cmp #MU_MN_DEF
    beq mlkDefOv
    lda #M_NOT_PHRASE
    jmp mlkSayOv
mlkDefOv:
    lda #MU_MN_CALL             // the next call below the cursor, if there is one
    sta muFindId
    lda muCmdVal
    sta muFindVal
    lda #0
    sta muFindAny
    lda muCmdRow
    sta muFindAfter
    lda muCmdRow+1
    sta muFindAfter+1
    jsr muFindCmdOv
    bcc mlkJumpOv
    lda #1                      // none below: round to the tune's first call
    sta muFindAny
    jsr muFindCmdOv
    bcc mlkJumpOv
    lda #M_NO_CALL
mlkSayOv:
    pha                         // the message index, across the walk back below
    lda muLinkW                 // only a search moved the producer: a refusal on a
    beq mlkMsgOv                  //   note's line walked nothing
    jsr muBandRebuild
mlkMsgOv:
    pla
    jsr muMsgGo                 // this path returns: the dispatch pushed no frame
    rts
mlkJumpOv:
    lda muFndRow
    sta muTop
    lda muFndRow+1
    sta muTop+1
    lda #0                      // the search names a row, so the band starts at its
    sta muToff                  //   first line and the cursor brings the line in
    lda muFndVoice
    sta muVoice                 // the cursor follows the command into its lane
    lda muFndLine               // the line carrying the command, clamped to the band
    clc
    adc #MU_GRID_TOP
    cmp #MU_GRID_BOT+1
    bcc mlkSetOv
    lda #MU_GRID_BOT
mlkSetOv:
    sta muRow
    jmp muCurRedraw

// --- muObjAddOv -- SHIFT+C: a new pair in front of the command on this line ---
//  A command line carries one pair, and a row a CALL replays carries that CALL and
//  the END that closed the body in the same group -- so a pair that has to govern
//  the call itself, a TPS or a TEM, must go BETWEEN the two. The new pair is
//  spliced where the line's own pair is, so that one moves up and the new pair draws
//  above it. A row's OWN line needs none of this: C adds a pair there already.
muObjAddOv:
    jsr muPlaying
    bcs moaRtsOv
    jsr muCmdHere               // a command on the cursor's line?
    bcs moaNoCmdOv
    sta muObjId
    lda muCmdVal
    sta muObjVal
    lda muCmdValHi
    sta muObjValHi
    lda #1
    sta muObjMatch
    jsr muBandRebuild           // muCmdHere walked the producer
    jsr muSeek                  // MU_SKV, which the tail scan needs
    jsr muObjFind
    bcc moaHaveOv
    jsr muObjTail               // a CALL's row: the run is at the stream's end
    bcs moaGoneOv
moaHaveOv:
    lda muObjLo                 // the pair takes this one's place, so this one moves up
    sta muSekLo
    lda muObjLo+1
    sta muSekHi
    lda #2                      // 2 = a pair to ADD at MU_SEKLO
    bne mqObjSetOv                // always: the rest is mqObjNewOv's
moaNoCmdOv:
    jsr muBandRebuild
    lda #M_NO_CMD
    jmp muMsgGo
moaGoneOv:
    lda #M_NO_EVENT
    jmp muMsgGo
moaRtsOv:
    rts

// --- muObjKeyOv -- C, and the bar's CMD cell ---
muObjKeyOv:
    jsr muPlaying
    bcs mqRtsOv                   // "? stop first" is already up
    jsr muCmdHere               // a command on the cursor's line?
    bcs mqObjNotCmdOv             // no: a new pair needs a row's OWN line
    cmp #MU_MN_HLT              // the terminator's own line: a pair written here
    beq mqObjTailOv               //   sits above the HLT, so it is a new pair
    jmp mqHaveOv                  // any other command line: that pair is what C changes
mqObjNotCmdOv:
    jsr muCursorIdx
    tay
    cpy #MU_GRID_ROWS
    bcs mqRefuseOv                // below the band: there is no row there
    lda muLnKind,y
    beq mqNoCmdOv                 // a command line this lane has nothing on
    jsr muSeek
    jsr muSekTailOk             // past the voice's last event -> at its HLT
    lda muSekKind
    bne mqRefuseOv                // inside a note: the format cannot split it
    jmp mqObjNewOv
mqObjTailOv:
    jsr muSeek                  // the HLT's line: the boundary is the HLT itself
    jsr muSekTailOk
    lda muSekKind
    bne mqRefuseOv
mqObjNewOv:
    lda #0                      // 0 = a pair to be added at the boundary
mqObjSetOv:                       // A = the kind (moaHaveOv comes in with 2)
    sta muObjKind
    lda #MU_MN_TEM
    sta muObjId
    lda #0
    sta muObjVal
    sta muObjValHi
    jmp mqPickOv
mqNoCmdOv:
    jsr muBandRebuild           // muCmdHere walked the producer to find out
    lda #M_NO_CMD
    jmp muMsgGo
mqHaveOv:
    sta muObjId                 // every mnemonic the picker offers has an encoder,
                                //   so a structural id and a sound one take the same path
    lda muCmdVal
    sta muObjVal
    lda muCmdValHi
    sta muObjValHi
    lda #1                      // 1 = the pair exists: its two bytes are replaced
    sta muObjKind
    sta muObjMatch
    jsr muBandRebuild           // the walk left the producer parked
    jsr muSeek
    jsr muSekTailOk             // a pair in the run before the HLT reads as an onset
    lda muSekKind
    bne mqGoneOv                  // the row's event started above: no boundary
    jsr muObjFind               // its offset, by mnemonic and operand
    bcc mqPickGoOv
    jsr muObjTail               // a CALL's row: that run is at the stream's end
    bcc mqPickGoOv
mqGoneOv:
mqRefuseOv:
    jsr muBandRebuild
    lda #M_NO_EVENT
    jmp muMsgGo
mqPickGoOv:
    jmp mqPickOv
mqRtsOv:
    rts


// --- the picker's list window ---
//  The mnemonic step shows a boxed list over the grid band: all 49 mnemonics at
//  once, MU_POP_ROWS to a column, column-major in the format's own order. The
//  selected entry is a reversed bar drawn through kBlitCharRev (muPutC with
//  MU_REVTEXT set), so the bar cells are reverse spaces. The list is drawn once
//  and a move repaints only the entry that lost the bar and the one that gained it.

// --- mqPosOv -- A = mnemonic id -> X = the field's left cell, Y = its screen row ---
//  MU_POP_ROWS is 17, so the column is the quotient and the row the remainder.
mqPosOv:
    sec
    sbc #1
    ldx #0
mqPosLpOv:
    cmp #MU_POP_ROWS
    bcc mqPosDoneOv
    sbc #MU_POP_ROWS
    inx
    jmp mqPosLpOv
mqPosDoneOv:
    tay
    lda muPopColOv,x
    tax
    tya
    clc
    adc #MU_POP_T+1
    tay
    rts

muPopColOv:
    .byte MU_POP_X0, MU_POP_X1, MU_POP_X2

// --- mqAtPutOv -- print A at (X, Y) without touching the text cursor's state ---
//  In: A = screen code, X = column, Y = row.
mqAtPutOv:
    sta muTmpL
    stx muCurCol
    tya
    ldy #MU_CURROW
    sta (dataPtr),y
    lda muTmpL
    jmp muPutC

// --- mqBoxOv -- the picker window's border ---
mqBoxOv:
    lda #0
    sta muRevText
    lda #MU_BOX_TL
    ldx #MU_POP_L
    ldy #MU_POP_T
    jsr mqAtPutOv
    lda #MU_BOX_TR
    ldx #MU_POP_R
    ldy #MU_POP_T
    jsr mqAtPutOv
    lda #MU_BOX_BL
    ldx #MU_POP_L
    ldy #MU_POP_B
    jsr mqAtPutOv
    lda #MU_BOX_BR
    ldx #MU_POP_R
    ldy #MU_POP_B
    jsr mqAtPutOv
    ldx #MU_POP_L+1
mqBoxHOv:
    txa
    pha
    lda #MU_BOX_H
    ldy #MU_POP_T
    jsr mqAtPutOv
    pla
    tax
    pha
    lda #MU_BOX_H
    ldy #MU_POP_B
    jsr mqAtPutOv
    pla
    tax
    inx
    cpx #MU_POP_R
    bcc mqBoxHOv
    ldy #MU_POP_T+1
mqBoxVOv:
    tya
    pha
    lda #MU_BOX_V
    ldx #MU_POP_L
    jsr mqAtPutOv
    pla
    tay
    pha
    lda #MU_BOX_V
    ldx #MU_POP_R
    jsr mqAtPutOv
    pla
    tay
    iny
    cpy #MU_POP_B
    bcc mqBoxVOv
    rts

// --- mqClearWinOv -- blank the window's interior (cols L+1..R-1, rows T+1..B-1) ---
mqClearWinOv:
    lda #0
    sta muRevText
    lda #MU_POP_T+1
    sta muTmp2
mqCwRowOv:
    ldy #MU_CURROW
    lda muTmp2
    sta (dataPtr),y
    lda #MU_POP_L+1
    sta muCurCol
    ldx #MU_POP_INNER
mqCwColOv:
    txa
    pha
    lda #MU_SPACE
    jsr muPutC
    pla
    tax
    dex
    bne mqCwColOv
    inc muTmp2
    lda muTmp2
    cmp #MU_POP_B
    bcc mqCwRowOv
    rts

// --- mqCellNOv -- draw entry A (mnemonic id) plain: blank the field, then the mnemonic ---
mqCellNOv:
    pha
    jsr mqPosOv
    stx muTmpL
    tya
    ldy #MU_CURROW
    sta (dataPtr),y
    stx muCurCol
    lda #0
    sta muRevText
    ldx #MU_POP_FIELD
mqCnLpOv:
    txa
    pha
    lda #MU_SPACE
    jsr muPutC
    pla
    tax
    dex
    bne mqCnLpOv
    lda muTmpL
    clc
    adc #1
    sta muCurCol
    pla
    jmp muMnPrint

// --- mqCellROv -- draw entry A reversed: a full bar, then the mnemonic on it ---
mqCellROv:
    pha
    jsr mqPosOv
    stx muTmpL
    tya
    ldy #MU_CURROW
    sta (dataPtr),y
    stx muCurCol
    lda #1
    sta muRevText
    ldx #MU_POP_FIELD
mqCrLpOv:
    txa
    pha
    lda #MU_SPACE
    jsr muPutC
    pla
    tax
    dex
    bne mqCrLpOv
    lda muTmpL
    clc
    adc #1
    sta muCurCol
    pla
    jmp muMnPrint

// --- mqListOpenOv -- draw the picker window and highlight the current mnemonic ---
mqListOpenOv:
    ldy #MU_POP_HOV
    lda #$ff
    sta (dataPtr),y             // the pointer's hover starts on no entry
    jsr mqBoxOv
    jsr mqClearWinOv
    lda #MU_MN_TEM
    sta muTmp2
mqLoLpOv:
    lda muTmp2
    jsr mqCellNOv
    inc muTmp2
    lda muTmp2
    cmp #MU_MN_LAST+1
    bcc mqLoLpOv
    lda muObjId
    jmp mqCellROv

// --- mqListMoveOv -- A = the new id: repaint the old entry plain and the new one reversed ---
mqListMoveOv:
    pha
    lda muObjId
    jsr mqCellNOv
    pla
    sta muObjId
    jmp mqCellROv

// --- mqPickOv -- the row-0 prompt: pick the mnemonic, then type the operand ---
mqPickOv:
    lda #0
    sta muObjPhase
    sta muObjFresh
    sta muObjEmpty
    ldy #MU_OBJNEG
    sta (dataPtr),y             // no sign yet: the raw field shows as it stands
    jsr mqListOpenOv
mqDrawOv:
    jsr muBlinkOff              // the repaint below must not race a live block
    jsr muObjEnc                // the operand's maximum, and the encoded pair
    jsr mqLimitOv               // the operand step's signed maximum, where it applies
    jsr mqClampOv                 // a mnemonic picked after a value was typed keeps it
    jsr muClearRow0
    lda #M_CMD
    jsr muMsg
    lda #1                      // the mnemonic reads as a bar, as it does in the grid
    sta muRevText
    lda muObjId
    jsr muMnPrint               // leaves MU_REVTEXT at 0
    lda muObjId                 // TAL, HLT and END take no operand
    cmp #MU_MN_TAL
    beq mqDrawEndOv
    cmp #MU_MN_HLT
    beq mqDrawEndOv
    cmp #MU_MN_END
    beq mqDrawEndOv
    lda #MU_SPACE
    jsr muPutC
    lda muObjEmpty              // only a delete empties the field, so a value of 0
    bne mqDrawEndOv               //   that was there or typed still reads as 0
    jsr mqValPrintOv
mqDrawEndOv:
    lda muObjPhase
    beq mqIdKeyOv                 // picking the mnemonic: there is no parameter yet
    jsr muBlinkOn               // the operand step: the block follows the value
    jmp mqValKeyOv

// --- the mnemonic step: the cursor keys pick from the list, RETURN takes one ---
mqIdKeyOv:
    jsr kReadKey
    beq mqIdWaitOv
    cmp #$84                    // CRSR down: the next mnemonic
    beq mqIdDownOv
    cmp #$85                    // CRSR up: the previous one
    beq mqIdUpOv
    cmp #$86                    // CRSR right: the next column
    beq mqIdRightOv
    cmp #$87                    // CRSR left: the previous column
    beq mqIdLeftOv
    cmp #$81                    // RETURN: take it
    beq mqIdTakeOv
    cmp #$83                    // STOP: cancel
    bne mqIdKeyOv
    jmp mqCancelOv
mqIdWaitOv:
    jsr mqPtrPollOv             // the pointer works the list too
    cmp #1
    beq mqIdPtrMoveOv
    cmp #2
    beq mqIdPtrTakeOv
    lda #SYS_YIELD
    jsr syscall
    jmp mqIdKeyOv
mqIdPtrMoveOv:
    txa
    jmp mqIdMoveOv              // the hovered entry becomes the selection
mqIdPtrTakeOv:
    stx muObjId
    jmp mqIdTakeOv              // a click takes the entry, as RETURN does
mqIdDownOv:
    lda muObjId
    cmp #MU_MN_LAST
    bcc mqIdIncOv
    lda #MU_MN_TEM-1            // past the last: wrap to the first
mqIdIncOv:
    clc
    adc #1
    jmp mqIdMoveOv
mqIdUpOv:
    lda muObjId
    cmp #MU_MN_TEM
    bne mqIdDecOv
    lda #MU_MN_LAST+1           // before the first: wrap to the last
mqIdDecOv:
    sec
    sbc #1
    jmp mqIdMoveOv
mqIdRightOv:
    lda muObjId
    cmp #MU_POP_ROWS*2+1        // the last column already: no column to the right
    bcs mqIdKeyOv
    clc
    adc #MU_POP_ROWS
    cmp #MU_MN_LAST+1
    bcc mqIdMoveOv
    lda #MU_MN_LAST             // the column is shorter: take its last entry
    jmp mqIdMoveOv
mqIdLeftOv:
    lda muObjId
    cmp #MU_POP_ROWS+1          // the first column: no column to the left
    bcc mqIdKeyOv
    sbc #MU_POP_ROWS            // C is set by the cmp: id >= MU_POP_ROWS+1
mqIdMoveOv:
    jsr mqListMoveOv
    jmp mqDrawOv
mqIdTakeOv:
    jsr muRedrawNoHead          // the list goes: the grid and the cursor come back
    lda muObjId
    cmp #MU_MN_TAL
    beq mqIdGoOv
    cmp #MU_MN_HLT
    beq mqIdGoOv
    cmp #MU_MN_END
    beq mqIdGoOv
    lda #1
    sta muObjPhase
    lda #0
    sta muObjFresh
    sta muObjEmpty              // entering the operand step: the value shows
    jsr mqToSignedOv            // the raw field becomes the signed value it means
    jmp mqDrawOv
mqIdGoOv:
    jmp mqTakeOv                  // mqTakeOv is out of branch range from the three tests

// --- the operand step: digits build the value, INST/DEL backs one out ---
mqValKeyOv:
    jsr kReadKey
    bne mqValGotOv
    jmp mqValWaitOv               // out of branch range: invert and jump
mqValGotOv:
    cmp #$81                    // RETURN: write the pair
    beq mqValTakeOv
    cmp #$83                    // STOP: cancel
    beq mqValCancelOv
    jmp mqValDigitOv
mqValCancelOv:
    jmp mqCancelOv
mqValTakeOv:
    jmp mqTakeOv
mqValDigitOv:
    cmp #$80                    // INST/DEL: back one digit
    beq mqValBackOv
    cmp #'-'                    // minus: a negative operand, for the signed commands
    bne mqValNotMinusOv
    lda muObjId
    jsr muSignedClass
    beq mqValKeyOv                // an unsigned command takes no sign
    lda #0
    sta muObjVal
    sta muObjValHi
    sta muObjEmpty
    lda #1
    sta muObjFresh              // the digits that follow are this number's digits
    ldy #MU_OBJNEG
    lda #1
    sta (dataPtr),y
    jmp mqDrawOv
mqValNotMinusOv:
    pha                         // the key, while the sign check runs
    lda muObjFresh
    bne mqValFreshOv
    ldy #MU_OBJNEG              // a first digit replaces the sign with the value
    lda #0
    sta (dataPtr),y
mqValFreshOv:
    pla
    sec
    sbc #'0'
    bcc mqValKeyOv                // not a digit
    cmp #10
    bcs mqValKeyOv
    jsr muValAcc                // the first digit replaces the operand, later ones extend
    jsr mqLimitOv                 // the signed limit, where the command is signed
    jsr mqClampOv                 // never past the maximum
    jmp mqDrawOv

// --- mqClampOv -- MU_OBJVAL := min(MU_OBJVAL, MU_OBJMAX), both 16-bit ---
mqClampOv:
    lda muObjValHi
    cmp muObjMaxHi
    bcc mqClRtsOv                 // below the maximum
    bne mqClSetOv                 // above it
    lda muObjVal
    cmp muObjMax
    bcc mqClRtsOv
mqClSetOv:
    lda muObjMax
    sta muObjVal
    lda muObjMaxHi
    sta muObjValHi
mqClRtsOv:
    rts
mqValBackOv:
    lda muObjVal
    ora muObjValHi
    bne mqVbGoOv                  // digits left: drop one
    lda muObjEmpty
    bne mqVbMnemOv                // nothing shown at all: back to the mnemonic
    jmp mqVbEmptyOv             // the lone '0' was the last character: it goes too
mqVbGoOv:
    sta muObjFresh              // a digit typed now extends what is left
    jsr muValDiv10
    lda muObjVal
    ora muObjValHi
    bne mqVbDrawOv                // a digit is left: repaint it
mqVbEmptyOv:
    lda #1                      // that was the last digit: the field is now empty
    sta muObjEmpty
    ldy #MU_OBJNEG              // an emptied field drops the sign with the digits
    lda #0
    sta (dataPtr),y
mqVbDrawOv:
    jmp mqDrawOv
mqVbMnemOv:
    lda #0
    sta muObjPhase
    sta muObjEmpty              // the value reads again on the mnemonic step
    ldy #MU_OBJNEG
    sta (dataPtr),y
    jsr mqListOpenOv
    jmp mqDrawOv
mqValWaitOv:
    jsr mqPtrPollOv             // the pointer still follows while the prompt is up
    lda #SYS_YIELD
    jsr syscall
    jmp mqValKeyOv

// --- muValAcc -- MU_OBJVAL := MU_OBJVAL * 10 + A, the digit typed ---
//  Both numeric prompts type their number this way. kMul16 does the arithmetic in 16
//  bits, so a value above 255 is exact and one byte of entry can carry two digits.
//  MU_OBJFRESH is 0 until the first digit of a prompt, so that digit REPLACES the
//  value the prompt opened on and later ones extend it -- the two prompts agree by
//  construction because the rule lives here and not at the call sites.
muValAcc:
    sta muTmpL
    lda #0
    sta muObjEmpty              // a digit is on the field again
    lda muObjFresh
    bne muVaAdd                 // a digit has been typed: extend it
    lda #1
    sta muObjFresh
    lda #0
    sta muObjVal
    sta muObjValHi
muVaAdd:
    jsr muObjToKArg10
    jsr kMul16
    lda kArg+4                  // the product's low two bytes
    clc
    adc muTmpL
    sta muObjVal
    lda kArg+5
    adc #0
    sta muObjValHi
    rts

// --- muValDiv10 -- MU_OBJVAL := MU_OBJVAL / 10, its last digit dropped ---
muValDiv10:
    jsr muObjToKArg10
    jsr kDiv16
    lda kArg+4
    sta muObjVal
    lda kArg+5
    sta muObjValHi
    rts

// --- muObjToKArg10 -- kArg := MU_OBJVAL as a 16-bit value, kArg+2/3 := 10 ---
muObjToKArg10:
    lda muObjVal
    sta kArg
    lda muObjValHi
    sta kArg+1
    lda #10
    sta kArg+2
    lda #0
    sta kArg+3
    rts

// --- mqLimitOv -- MU_OBJMAX/HI := the largest value the prompt may hold now ---
//  The mnemonic step and an unsigned command keep muObjEnc's raw field maximum.
//  In the operand step a signed command's value is a magnitude, so its limit is
//  the signed range: 127 up or 128 down for a signed byte, 7 either way for SCA,
//  2047 up or 2048 down for DTN, and for the packed transposes the semitone
//  interval they hold -- TPS +-95, RTP 68 up and 47 down. Called after muObjEnc
//  (which sets the field maximum) and before mqClampOv.
mqLimitOv:
    lda muObjPhase
    beq mqLimRtsOv
    lda muObjId
    jsr muSignedClass
    beq mqLimRtsOv
    tax
    dex                         // class 1-5 -> 0-4
    ldy #MU_OBJNEG
    lda (dataPtr),y
    beq mqLimPosOv
    lda mqNegMaxLoOv,x
    sta muObjMax
    lda mqNegMaxHiOv,x
    sta muObjMaxHi
    rts
mqLimPosOv:
    lda mqPosMaxLoOv,x
    sta muObjMax
    lda mqPosMaxHiOv,x
    sta muObjMaxHi
mqLimRtsOv:
    rts
mqNegMaxLoOv: .byte <128, <7, <2048, 95, 47
mqNegMaxHiOv: .byte >128, >7, >2048, 0, 0
mqPosMaxLoOv: .byte 127, 7, <2047, 95, 68
mqPosMaxHiOv: .byte 0, 0, >2047, 0, 0

// --- mqToSignedOv -- the raw field value -> the operand step's signed state ---
//  A signed command's raw field is two's complement for its width (8 bits, or 12
//  for DTN), so a value in the top half becomes a negative magnitude: 256 - v or
//  4096 - v, with MU_OBJNEG set. A packed transpose is decoded instead: its field
//  is not a count, and the magnitude becomes the semitone interval it means. An
//  unsigned command, or a lower-half value, keeps its number with no sign. Called
//  as the operand step opens.
mqToSignedOv:
    ldy #MU_OBJNEG
    lda #0
    sta (dataPtr),y
    lda muObjId
    jsr muSignedClass
    beq mqTsRtsOv
    cmp #3
    beq mqTsDtnOv
    cmp #4
    bcs mqTsTrans
    lda muObjVal
    cmp #128
    bcc mqTsRtsOv
    eor #$ff
    clc
    adc #1
    sta muObjVal
    lda #0
    sta muObjValHi
    beq mqTsNegOv               // always: the high byte is clear
mqTsDtnOv:
    lda muObjValHi
    cmp #8
    bcc mqTsRtsOv
    sec
    lda #0
    sbc muObjVal
    sta muTmpL
    lda #$10
    sbc muObjValHi
    and #$0f
    sta muObjValHi
    lda muTmpL
    sta muObjVal
    jmp mqTsNegOv
mqTsTrans:
    tax                         // the class, for the decode
    lda muObjVal
    jsr muTrDec                 // A = the semitone magnitude, C = 1 when negative
    sta muObjVal
    lda #0
    sta muObjValHi
    bcs mqTsNegOv
mqTsRtsOv:
    rts
mqTsNegOv:
    lda #1
    ldy #MU_OBJNEG
    sta (dataPtr),y
    rts

// --- mqToRawOv -- the operand step's signed state -> the raw field value ---
//  A negative magnitude becomes two's complement for the command's width: 256 - m
//  for a byte, 4096 - m for DTN. A packed transpose packs its interval instead,
//  sign or not, because its field is not a count (mqTransEncOv). A positive value,
//  or any unsigned command, is already the field. Called as the pair is taken, so
//  the encode, the overwrite search and the undo record all see the raw operand.
mqToRawOv:
    lda muObjPhase
    beq mqTrRtsOv
    lda muObjId
    jsr muSignedClass
    beq mqTrRtsOv
    tax                         // the class, while the sign is read
    cpx #4
    bcs mqTrTrans
    ldy #MU_OBJNEG
    lda (dataPtr),y
    beq mqTrRtsOv
    cpx #3
    beq mqTrDtnOv
    sec
    lda #0
    sbc muObjVal
    sta muObjVal
    lda #0
    sta muObjValHi
    rts
mqTrTrans:
    jmp mqTransEncOv            // the magnitude and the sign pack into the field
mqTrDtnOv:
    sec
    lda #0
    sbc muObjVal
    sta muTmpL
    lda #$10
    sbc muObjValHi
    and #$0f
    sta muObjValHi
    lda muTmpL
    sta muObjVal
mqTrRtsOv:
    rts

// --- mqTransEncOv -- the operand step's semitone value -> the packed field ---
//  In: MU_OBJVAL/HI = the magnitude in semitones, MU_OBJNEG = its sign, MU_OBJID
//      = TPS or RTP. Out: MU_OBJVAL/HI = the raw operand the player reads.
//  The decode's own arithmetic run backwards: measure the octaves out of the
//  magnitude a semitone at a time, then pack the fields.
//    TPS, up:    16 x s + 14 - 2 x o        (o 0-7, s 0-11)
//    TPS, down:  191 less the up form       (16 x (11 - s) + 2 x o + 1)
//    RTP, up:    8 x s + 91 + o             (o 0-4, and o 4 with s 12-20 past 59)
//    RTP, down:  91 less 8 x s + o          (o 0-3)
//  Clobbers A, X, Y, MU_TMP, MU_TMP2 and MU_TMPL.
mqTransEncOv:
    lda muObjVal
    ldx #0
    sec
mqEeLp:
    inx
    sbc #12
    bcs mqEeLp
    adc #12
    dex                         // X = the octaves, A = the semitones left
    ldy muObjId
    cpy #MU_MN_RTP
    beq mqEeRtp
    sta muTmp                   // s
    stx muTmp2                  // o
    asl
    asl
    asl
    asl                         // 16 x s
    sta muTmpL
    lda muTmp2
    asl
    sta muTmp                   // 2 x o
    lda muTmpL
    sec
    sbc muTmp
    clc
    adc #14                     // the up form
    sta muTmpL
    ldy #MU_OBJNEG
    lda (dataPtr),y
    bne mqEeTpsDn
    lda muTmpL
    jmp mqEeStore
mqEeTpsDn:
    lda #191
    sec
    sbc muTmpL                  // down: 191 less the up form
    jmp mqEeStore
mqEeRtp:
    cpx #5                      // 60 and up: o 5 is past the field, so o 4 and s 12-20
    bcc mqEeRtp0
    ldx #4
    clc
    adc #12
mqEeRtp0:
    sta muTmp                   // s
    stx muTmp2                  // o
    asl
    asl
    asl                         // 8 x s
    clc
    adc muTmp2                  // 8 x s + o
    sta muTmpL
    ldy #MU_OBJNEG
    lda (dataPtr),y
    bne mqEeRtpDn
    lda muTmpL
    clc
    adc #91                     // up: 91 + 8 x s + o
    bne mqEeStore                 // always
mqEeRtpDn:
    lda #91
    sec
    sbc muTmpL                  // down: 91 less 8 x s + o
mqEeStore:
    sta muObjVal
    lda #0
    sta muObjValHi
    rts

// --- mqValPrintOv -- the operand on row 0, signed for the signed commands ---
//  In the mnemonic step MU_OBJVAL is the raw field, so the half above the signed
//  range prints as a negative magnitude (256 - v for a byte, 4096 - v for DTN) and
//  a packed transpose prints as the semitone interval it means; in the operand
//  step MU_OBJNEG is the sign and MU_OBJVAL is already the magnitude. Both print
//  as '-' then the digits. Clobbers A, X and Y.
mqValPrintOv:
    lda muObjPhase
    bne mqVpEntryOv
    lda muObjId
    jsr muSignedClass
    beq mqVpPosOv
    cmp #3
    beq mqVpRawDtnOv
    cmp #4
    bcs mqVpRawTrans
    lda muObjVal                // a signed byte: 128..255 reads as 256 - v
    cmp #128
    bcc mqVpPosOv
    eor #$ff
    clc
    adc #1
    ldx #0
    jmp mqVpNegOv
mqVpRawTrans:
    tax                         // the class, for the decode
    lda muObjVal
    jsr muTrDec                 // A = the semitone magnitude, C = 1 when negative
    ldx #0
    bcs mqVpNegOv
    jmp muNum16
mqVpRawDtnOv:
    lda muObjValHi
    cmp #8
    bcc mqVpPosOv
    sec
    lda #0
    sbc muObjVal                // the low byte of 4096 - v
    sta muTmpL
    lda #$10
    sbc muObjValHi
    and #$0f
    tax
    lda muTmpL
    jmp mqVpNegOv
mqVpEntryOv:
    ldy #MU_OBJNEG
    lda (dataPtr),y
    beq mqVpPosOv
    lda muObjVal
    ldx muObjValHi
mqVpNegOv:
    pha
    txa
    pha
    lda #'-'
    jsr muPutC
    pla
    tax
    pla
    jmp muNum16
mqVpPosOv:
    lda muObjVal
    ldx muObjValHi
    jmp muNum16

// --- mqPtrPollOv -- one pointer sample per displayed frame for the picker ---
//  Out: A = 0 nothing, 1 = the hover moved to another entry (X = its id),
//       2 = the left button clicked the entry under the pointer (X = its id).
//  The list opens with MU_POP_HOV none, so the first sample only records what is
//  under the pointer: a pointer already resting over the list does not move the
//  selection the moment the picker opens, and the cursor keys keep working while
//  it sits there. A hover acts when the entry under the pointer changes. The
//  click edge is MU_PREVLEFT, the idle loop's own, so the button has to be let
//  go before it can click again.
mqPtrPollOv:
    lda frameCount
    ldy #MU_FRAME
    cmp (dataPtr),y
    beq mqPpNoneOv
    sta (dataPtr),y
    jsr muSample
    jsr mqPtrIdOv               // A = the entry under the pointer, 0 = none
    sta muTmp2
    ldy #MU_BTN
    lda (dataPtr),y
    and #MU_BTN_LEFT
    bne mqPpUpOv
    lda muPrevLeft
    bne mqPpNoneOv              // still held: no second click
    lda #1
    sta muPrevLeft
    lda muTmp2
    ldy #MU_POP_HOV
    sta (dataPtr),y
    lda muTmp2
    beq mqPpNoneOv
    tax
    lda #2
    rts
mqPpUpOv:
    lda #0
    sta muPrevLeft
    ldy #MU_POP_HOV
    lda (dataPtr),y
    cmp #$ff
    beq mqPpPrimeOv             // the first sample in this list: record only
    cmp muTmp2
    beq mqPpNoneOv              // the pointer is on the same entry as before
    lda muTmp2
    beq mqPpStoreOv             // off the list: remember it, select nothing
    ldy #MU_POP_HOV
    sta (dataPtr),y
    tax
    lda #1
    rts
mqPpPrimeOv:
    lda muTmp2
mqPpStoreOv:
    ldy #MU_POP_HOV
    sta (dataPtr),y
mqPpNoneOv:
    lda #0
    rts

// --- mqPtrIdOv -- the mnemonic entry under the pointer, 0 = none ---
//  The window is three columns of MU_POP_ROWS fields of MU_POP_FIELD cells, so the
//  pointer's cell row and column name the entry: column * MU_POP_ROWS + row + 1.
//  A cell in the border, in a gap between columns, or past the last mnemonic
//  names nothing.
mqPtrIdOv:
    ldy #MU_POS+2
    lda (dataPtr),y
    lsr
    lsr
    lsr                         // the pointer's screen row
    sec
    sbc #MU_POP_T+1
    cmp #MU_POP_ROWS
    bcs mqPidNoneOv
    sta muTmpL                  // the entry's row inside the list
    jsr muPtrCol                // A = the pointer's cell column
    ldx #0
    cmp #MU_POP_X0
    bcc mqPidNoneOv
    cmp #MU_POP_X0+MU_POP_FIELD
    bcc mqPidHaveOv
    ldx #1
    cmp #MU_POP_X1
    bcc mqPidNoneOv
    cmp #MU_POP_X1+MU_POP_FIELD
    bcc mqPidHaveOv
    ldx #2
    cmp #MU_POP_X2
    bcc mqPidNoneOv
    cmp #MU_POP_X2+MU_POP_FIELD
    bcs mqPidNoneOv
mqPidHaveOv:
    lda mqPidBaseOv,x           // column * MU_POP_ROWS
    clc
    adc muTmpL
    clc
    adc #1                      // mnemonic ids start at 1
    cmp #MU_MN_LAST+1
    bcc mqPidRtsOv
mqPidNoneOv:
    lda #0
mqPidRtsOv:
    rts

mqPidBaseOv:
    .byte 0, MU_POP_ROWS, MU_POP_ROWS*2


// --- mqTakeOv -- encode the pair and write it ---
mqTakeOv:
    jsr muBlinkOff              // RETURN ends the prompt: the block goes before the write
    jsr mqToRawOv               // the operand step's sign and magnitude -> the raw field
    lda muErr                   // was the tune walkable before this write? MU_OBJFRESH
    sta muObjFresh              //   holds the answer until mqDoneOv reads it
    jsr muObjEnc
    lda muObjKind
    cmp #1
    beq mqPutOv                   // the pair exists: replace it in place
    cmp #2
    beq mqInsOv                   // 2 = a pair to add in front of the one on the line
    lda muInsMode
    bne mqInsOv                   // insert mode: a second pair, same command or not
    lda #0
    sta muObjMatch              // overwrite mode: the same command at this boundary?
    jsr muObjFind
    bcs mqInsOv
mqPutOv:
    jsr muRecAtObj              // the undo record: two bytes at MU_OBJLO/HI
    lda #2
    sta muRecOldN
    sta muRecNewN
    jsr muCapOld
    jsr mqPutPairOv
    jmp mqDoneOv
mqInsOv:
    lda muSekLo                 // the new pair goes where the event's own pair is:
    sta muObjLo                 //   the gap opens there and the event moves up
    lda muSekHi
    sta muObjLo+1
    lda #0
    sta muRecOldN
    lda #2
    sta muInsN
    lda muObjLo
    sta muInsLo
    lda muObjLo+1
    sta muInsHi
    jsr muRecAtIns              // after the offset: the record copies MU_INSLO/HI
    lda muSkV
    jsr muInsGap
    bcs mqStatusOv                // muInsGap left the reason in MU_STR
    lda #2
    sta muRecNewN
    jsr mqPutPairOv
mqDoneOv:
    jsr muPushEdit
    jsr muRedrawNoHead          // the repaint walks the tune, and that walk is the first
    lda muErr                   //   to see a pair the player cannot play
    beq mqFineOv
    ldx muObjFresh              // a tune that was already unwalkable is not this pair's
    bne mqFineOv                  //   doing: leave it alone, so its marks stay editable
    cmp #MU_ERR_LEN             // a length this tempo cannot express is its own answer:
    beq mqBadTempoOv              //   the tempo is what the user just changed
    lda #M_UNDONE
    bne mqUndoGoOv
mqBadTempoOv:
    lda #M_BAD_TEMPO
mqUndoGoOv:
    pha                         // muUndo repaints, and that walk clears MU_ERR, so the
    jsr muUndo                  //   message is chosen first: the edit is taken back here,
    lda muUndoTop               //   nothing is left for the user to undo, and the grid
    sta muUndoLim               //   comes back as it was
    lda muUndoTop+1             // the redo limit follows the top down, because a redo
    sta muUndoLim+1             //   would only write the refused pair again
    pla
    jmp muMsgGo
mqFineOv:
    jmp muStatArm               // the prompt stands a moment, then row 0 is the head's
mqStatusOv:
    jmp muStatus
mqCancelOv:
    jsr muBlinkOff              // STOP ends the prompt whether or not an operand was up
    lda muObjPhase
    bne mqCancelHeadOv
    jmp muRedrawAll             // the picker window goes: grid, head and cursor come back
mqCancelHeadOv:
    jmp muDrawHead              // the operand step only wrote row 0

// --- mqPutPairOv -- the encoded pair into the image at MU_OBJLO/HI ---
mqPutPairOv:
    lda muObjLo
    sta muWinOfs
    lda muObjLo+1
    jsr muWinSeat0
    ldy #0
    lda muObjCmdB
    sta (kPtr),y
    iny
    lda muObjOptB
    sta (kPtr),y
    jmp muWinFlush0             // the pair reaches the page it lives on


