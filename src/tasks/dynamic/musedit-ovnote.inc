// ==========================================
//  musedit-ovnote.inc -- overlay: entering, filling, splitting and resting a note
// ==========================================
//  Assembled at the window (tools/tasks.json "overlays"). Its entries are reached
//  through the resident stubs in musedit.inc; it calls resident code only (the
//  image seek, the length and gap primitives, the undo stack, the drawing and the
//  message line). Nothing here is written to.

// --- muNoteClickOv -- a piano click enters its pitch on the cursor's row ---
//  The pitch arrives in muNoteLin: the pointer publishes the key it is over in
//  MU_HOV, but a note key also calls this, and MU_HOV belongs to the pointer. The
//  armed length is checked against the tempo in force at that row first, so an
//  entry the player could not express writes nothing.
//  A command has a line of its own above the row it belongs to, and that line shares
//  the row without holding a note: a note belongs on the row's OWN line, so a key
//  pressed on a command line inserts a pair IN FRONT of that command (muNcPairOv)
//  instead of rewriting the event below it, which would change a length the cursor
//  is not pointing at.
muNoteClickOv:
    jsr muPlaying               // a mouse click must not edit while playing
    bcc muNcGoOv
    rts
muNcGoOv:
    lda muNoteLin
    cmp #$fe
    bcc muNcHaveOv                // something under the pointer
    rts                         // nothing under the pointer: there is no note to enter
muNcHaveOv:
    jsr muNoteOpt               // A = the note option byte for that key
    jsr muSeek
    jsr muCurTem                // the tempo the cursor's row plays at -- NOT MU_SEKTEM,
    sta muJifTem                //   which is the recorded event's and is the tune's
                                //   opening tempo when that record is the seek's prime
    lda muDurArm
    jsr muNoteJiffies
    bcs muNcIllegalOv
    sta muDurJif                // the armed length, for the ones below
    jsr muPhArm                 // a body's bytes are every call site's bytes
    jsr muCursorIdx             // the seek is done, so nothing below can undo the anchor
    tay
    lda muLnKind,y
    bne muNcModeOv                // a row's own line: the mode picks the path
    jsr muNcPairOv                // a command's line: the note goes in front of that pair
    bcs muNcNoEvtOv
    jmp muNcOvrOv                 // ...and always so: a command line holds no note to
                                //   replace, whatever the mode says
muNcModeOv:
    lda muInsMode
    beq muNcOvrOv
    jmp muNoteInsModeOv           // insert mode: push the rows below down
muNcOvrOv:
    lda muSekKind
    beq muNcReplaceOv            // an onset on this row: the pair is replaced
    cmp #1
    beq muNcKind1Ov
    cmp #3
    beq muNcFillOv               // 3 = anchored at the pair the cursor's line draws
muNcKind2Ov:
    jsr muSekTailPrev           // the note goes behind the row's command run
muNcFillOv:
    jmp muFillNoteOv              // a gap, or past the voice's last event
muNcKind1Ov:
    jmp muNcSplitOv
muNcReplaceOv:
    jsr muRecAtSek  // the undo record: 2 bytes at the onset...
    lda #2
    sta muRecOldN
    sta muRecNewN
    jsr muCapOld
    jsr muSeekKPtr
    ldy #0
    lda muDurArm                // the armed length and tie, whatever the event there
    ldx muDurTie                //   was: the bar's DUR is what the next note written is
    beq muNcStoreOv               //   measured with, so it replaces a note's length too
    ora #$40                    // bit 6: the player holds it into the next note
muNcStoreOv:
    sta (kPtr),y
    iny
    lda muNewOpt
    sta (kPtr),y
muFlushSettleOv:
    jsr muWinFlush0             // the pair reaches its page before the record reads it
    jsr muPushEdit              // ...become 2 new bytes there
    lda muTgtLo                 // the changed row may move: repaint from the target down
    ldx muTgtHi
    jsr muRedrawBand
    lda muTgtLo                 // ...and leave the cursor on the row that changed
    ldx muTgtHi
    jmp muCurSettleNext
muNcIllegalOv:
    lda #M_ILLEGAL
    jmp muMsgGo
muNcNoEvtOv:
    lda #M_NO_EVENT             // the line's pair was not found, or there is no boundary
    jmp muMsgGo

// --- muNcPairOv -- a note key on a command's line: anchor at that command ---
//  A command consumes no time, so a note written on its line belongs in FRONT of it.
//  The format is a plain stream of pairs, so that position is legal wherever two
//  pairs meet -- including between the END that closes a phrase body and the CALL
//  that replays it, where the note then plays before the call instead of becoming
//  part of the body.
//  Out: C=0 with MU_SEKLO/HI = the pair BEFORE the one this line draws (a fill opens
//       and writes two bytes past it), MU_SEKEND = the cursor's row (so nothing has
//       to be filled) and MU_SEKKIND = 3; C=1 when the line's command was not found.
muNcPairOv:
    jsr muCmdHere               // the pair this line draws
    bcs mncpNoOv
    sta muObjId
    lda muCmdVal
    sta muObjVal
    lda muCmdValHi
    sta muObjValHi
    lda #1
    sta muObjMatch
    jsr muBandRebuild           // muCmdHere walked the producer
    jsr muSeek                  // MU_SKV, MU_TGT and the row's own tempo
    jsr muObjFind
    bcc mncpHaveOv
    jsr muObjTail               // a CALL's row: the run is at the stream's end
    bcs mncpNoOv
mncpHaveOv:
    lda muObjLo                 // the fill opens and writes two bytes PAST MU_SEKLO,
    sec                         //   so the anchor is the pair BEFORE the line's own:
    sbc #2                      //   that puts the note in front of the command and
    sta muSekLo                 //   pushes the command up by two
    lda muObjLo+1
    sbc #0
    sta muSekHi
    lda muTgtLo                 // the note starts on the cursor's row: no rests
    sta muSekEnd
    lda muTgtHi
    sta muSekEnd+1
    lda #3
    sta muSekKind
    clc
    rts
mncpNoOv:
    sec
    rts



// --- muSplitLensOv -- the three runs of a split, in jiffies ---
//  In:  MU_SEKDUR (the pair under the cursor), MU_SEKROW (the row it starts on),
//       MU_TGT (the cursor's row), MU_DURJIF (the armed length)
//  Out: muSplitH = the rows before the cursor, muSplitN = the new note,
//       muSplitT = what the event has left after the note (0 = no tail).
//  The head and the tail are on the event's own option, so the three together
//  last exactly as long as the event did. A tail under two jiffies is dropped and
//  the note takes it: one jiffy is not a length any tempo writes.
muSplitLensOv:
    lda muSekDur
    jsr muNoteJiffies           // the event's whole length
    bcc muSlHaveOv
    sec                         // the tune's own pair is not a length: refuse
    rts
muSlHaveOv:
    sta muLenJ2
    lda #0
    sta muLenJ2+1
    lda muTgtLo                 // ...and the rows of it before the cursor
    sec
    sbc muSekRow
    sta muCountLo
    lda muTgtHi
    sbc muSekRow+1
    sta muCountHi
    lda muCountLo
    ldx muCountHi
    jsr muRowsToJif
    bcc muSlHeadOv
    lda #$ff                    // past every length: the clamp below takes it
muSlHeadOv:
    sta muValLo
    lda muLenJ2                 // the head cannot take the whole event
    sec
    sbc #1
    bcs muSlCapOv
    lda #0
muSlCapOv:
    cmp muValLo                 // A = the most the head may take; the smaller of
    bcc muSlSetOv                 //   that and the rows before the cursor wins
    lda muValLo
muSlSetOv:
    sta muSplitH
    lda #0
    sta muSplitH+1
    lda muLenJ2                 // the jiffies from the cursor to the event's end
    sec
    sbc muSplitH
    sta muCountLo
    lda muLenJ2+1
    sbc muSplitH+1
    sta muCountHi
    lda muDurJif                // the armed note, unless less than that is left
    beq muSlAllOv
    ldx muCountHi
    bne muSlNoteOv
    cmp muCountLo
    bcc muSlNoteOv
    lda muCountLo
muSlNoteOv:
    sta muSplitN
    lda #0
    sta muSplitN+1
    lda muCountLo               // the tail is what the note leaves
    sec
    sbc muSplitN
    sta muSplitT
    lda muCountHi
    sbc muSplitN+1
    sta muSplitT+1
    bne muSlRtsOv                 // 256 or more: a run of its own
    lda muSplitT
    cmp #2
    bcs muSlRtsOv
muSlAllOv:
    lda muCountLo               // too short to write: the note takes it
    sta muSplitN
    lda muCountHi
    sta muSplitN+1
    lda #0
    sta muSplitT
    sta muSplitT+1
muSlRtsOv:
    clc                         // the compares above leave C set
    rts

// --- muSplitPlanOv -- the runs a split writes, and how many bytes they need ---
//  In:  MU_SEKDUR/OPT (the pair under the cursor), MU_SEKROW (its first row),
//       MU_TGT (the cursor's row), MU_DURJIF (the armed length)
//  Out: C=0 muInsN = the bytes to open behind the pair, and the runs themselves
//       in muSplitH/N/T; C=1 a run is not expressible at this tempo, or the
//       three take more events than the byte count can hold.
muSplitPlanOv:
    jsr muSplitLensOv
    bcs muPlRtsOv
    lda #0
    sta muLenMode               // counting pass: nothing is written yet
    sta muN1                    // the events the three runs take
    jsr muLenHead
    ldy #0
    jsr muPlRunOv                 // the rows before the cursor
    bcs muPlRtsOv
    lda muNewOpt
    sta muLenOpt
    ldy #2
    jsr muPlRunOv                 // the note
    bcs muPlRtsOv
    lda muSekOpt
    sta muLenOpt
    ldy #4
    jsr muPlRunOv                 // ...and what the event leaves after it
    bcs muPlRtsOv
    lda muN1                    // k events replace the pair that is there
    bne muPlHaveOv
    sec                         // nothing to write at all: not a split
    rts
muPlHaveOv:
    sec
    sbc #1
    asl
    sta muInsN
    clc
muPlRtsOv:
    rts

// --- muPlRunOv -- count one run of the split into MU_N1's running total ---
//  In: Y = the run's word in muSplitH/N/T (0, 2 or 4); muLenOpt set.
//  Out: C=0 counted; C=1 the tempo cannot express it, or the split is too big.
muPlRunOv:
    lda muSplitH,y
    sta muLenJ
    lda muSplitH+1,y
    sta muLenJ+1
    jsr muLenEmit
    bcs muPlRunRtsOv
    clc
    adc muN1
    bcs muPlBadOv
    cmp #MU_SPLIT_MAX
    bcs muPlBadOv
    sta muN1
    clc
muPlRunRtsOv:
    rts
muPlBadOv:
    sec
    rts

// --- muNcSplitOv -- a note starts at the cursor inside a longer event ---
//  The event is replaced by three runs: the rows before the cursor on the old
//  pitch, the new note at the armed length, and what the event had left after it
//  on the old pitch again. The three together last exactly as long as the event
//  did, so nothing below moves. A run that is not one legal length becomes several
//  tied events.
muNcSplitOv:
    jsr muReadSekPair
    jsr muRecAtSek  // the undo record: 2 bytes at the onset become...
    lda #2
    sta muRecOldN
    jsr muCapOld
    jsr muSplitPlanOv
    bcc muNsGoOv
    jmp muNcIllegalOv
muNsGoOv:
    jsr muInsSek2
    lda muSkV
    jsr muInsGap
    bcc muNsWriteOv
    jmp muStatus                // muInsGap left the reason in MU_STR
muNsWriteOv:
    jsr muSeekKPtr
    lda #1
    sta muLenMode
    sta muLenTie                // a same-pitch run is tied, not re-struck
    lda muDurTie                // the armed tie is the user's, so it comes back
    pha                         //   once the three runs are written
    lda muSekDur                // the head is the event's own start: it keeps the
    and #$40                    //   tie bit that start already carried
    sta muDurTie
    lda muSekOpt
    sta muLenOpt
    ldy #0
    jsr muNsRunOv
    pla
    sta muDurTie
    lda muNewOpt
    sta muLenOpt
    ldy #2
    jsr muNsRunOv                 // the note, at the armed length
    lda muSplitT
    ora muSplitT+1
    beq muNsRecOv                 // no tail: the note took the rest of the event
    lda muDurTie
    pha
    lda #0
    sta muDurTie                // the tail is another pitch: never tied to the note
    lda muSekOpt
    sta muLenOpt
    ldy #4
    jsr muNsRunOv
    pla
    sta muDurTie
muNsRecOv:
    lda muInsN                  // ...2 + the opened bytes, pushed as one action
    clc
    adc #2
    sta muRecNewN
    jsr muPushEdit
    //  --- the rows from the event's first row to its end changed: the head is
    //      the event's own first pair, so its line carries a new length ---
    lda muSekRow
    ldx muSekRow+1
    jsr muBandRow               // the first line the event draws on
    sta muGdFrom
    lda muSekEnd                // the rows the event covers, added to that line
    sec
    sbc muSekRow
    clc
    adc muGdFrom
    cmp #MU_GRID_BOT+1          // the event may run past the band's last row: the
    bcc muNsBandOv                //   repaint is bounded by the band, never by the
    lda #MU_GRID_BOT+1          //   tune's row count
muNsBandOv:
    sta muGdTo                  // ...and ends where the old event did
    tax                         // X = one past the last row
    lda muGdFrom                // A = the first
    jsr muRedrawRows
    lda muTgtLo                 // the cursor stays on the row it split
    ldx muTgtHi
    jmp muCurSettleNext

// --- muNsRunOv -- write one run of a split at the seek's pair ---
//  In: Y = the run's word in muSplitH/N/T (0, 2 or 4); muLenOpt, muLenTie and
//      muDurTie set. MU_SEEKLO/HI advances past the pairs written.
muNsRunOv:
    lda muSplitH,y
    sta muLenJ
    lda muSplitH+1,y
    sta muLenJ+1
    jmp muLenEmit

// --- muFillPlanOv -- the gap a fill has to cross, and how many events it takes ---
//  In:  MU_SEKEND (the row after the recorded event), MU_TGT, MU_DURJIF
//  Out: C=0 muGapJ = the gap in jiffies, muN1 = the rest events, muN2 = the
//       note's; C=1 the tempo cannot express one of them.
muFillPlanOv:
    lda muTgtLo
    sec
    sbc muSekEnd
    sta muCountLo
    lda muTgtHi
    sbc muSekEnd+1
    sta muCountHi
    lda muCountLo
    ldx muCountHi
    jsr muRowsToJif
    bcs muFpRtsOv
    sta muGapJ
    lda #0
    sta muLenOpt
    sta muLenTie
    sta muLenMode               // counting pass
    lda muGapJ
    jsr muLenOne                  // the rests
    bcs muFpRtsOv
    sta muN1
    jsr muLenNote
    bcs muFpRtsOv
    sta muN2
    clc
    adc muN1
    cmp #MU_LEN_MAX
    bcs muFpRtsOv
    clc
muFpRtsOv:
    rts

// --- muFillNoteOv -- the row is a gap: rests to reach it, then the note ---
//  The rests go in right after the event that ran past the row - before the HLT
//  when that event was the voice's last - so the note lands on the cursor's row
//  and every later event keeps its timing.
// --- muGapOpenOv -- open the bytes a note needs and record them for undo ---
//  In: muN1 + muN2 = the pairs the write needs, muSkV = the voice, muGapJ its
//  silence. MU_INSN is their byte count; the undo record replaces 0 bytes with that
//  many, behind the event that runs past the cursor row. Out: C=1 when muInsGap
//  refused (MU_STR holds the reason).
muGapOpenOv:
    lda muN1
    clc
    adc muN2
    asl                         // two bytes a pair
    sta muInsN
    jsr muInsSek2
    jsr muRecAtIns
    lda #0
    sta muRecOldN
    lda muSkV
    jmp muInsGap

muFillNoteOv:
    jsr muFillPlanOv
    bcc muFgGoOv
    jmp muNcIllegalOv
muFgGoOv:
    lda muN1                     // nothing counted: a fill with no rows to rest and no
    clc                          //   events to write at a boundary that already holds a
    adc muN2                     //   pair -- say so instead of doing nothing at all
    bne muFgOpenOv
    lda #M_NO_EVENT
    jmp muMsgGo
muFgOpenOv:
    jsr muGapOpenOv
    bcc muFgWOv
    jmp muStatus                // muInsGap left the reason in MU_STR
muFgWOv:
    jsr muSeekKPtr
    jsr muSekAdv2
muFgRestOv:
    jsr muLenTwo
    lda muInsN                  // the opened bytes, pushed as one action
    sta muRecNewN
    jsr muPushEdit
    lda muSekEnd                // the fill's own first row: the rests start where the
    ldx muSekEnd+1              //   event it found ended, which is often above the
    jsr muRedrawBand            //   cursor, and its line carries the first rest
    lda muTgtLo                 // the cursor stays on the row the note went to
    ldx muTgtHi
    jmp muCurSettleNext


// --- muInsertTimeOv -- A = the rows of silence to open at the cursor row ---
//  The I / SHIFT+I entry: every voice gets rests (muInsNoteV = $ff). Insert mode
//  enters muInsLoopOv with muInsNoteV = the cursor voice and muInsJif = the note.
muInsertTimeOv:
    sta muInsRows
    jsr muCursorAbs
    sta muInsT0
    stx muInsT0+1
    lda muInsRows               // the silence, in jiffies = rows x the row unit
    ldx #0
    jsr muRowsToJif
    bcs muItIllegalOv
    sta muInsJif
    lda #$ff
    sta muInsNoteV
    jsr muPhBlock               // a body's timing is every call site's timing
    bcs muItPhraseOv
    jsr muInsLoopOv
    lda muInsT0                 // the boundary every voice was opened at: nothing above
    ldx muInsT0+1               //   it changes, so its group is where the band starts
    jsr muRedrawBand
    lda muInsT0                 // ...and the cursor stays on the opened row
    ldx muInsT0+1
    jmp muCurSettle
muItIllegalOv:
    lda #M_ILLEGAL
    jmp muMsgGo
muItPhraseOv:
    jmp muPhRefuse              // out of branch range: the refusal prints the phrase

// --- muInsLoopOv -- the splices, as one grouped action; the caller repaints ---
//  MU_INSNOTEV names the voice that gets the note: $ff is insert time, where every
//  voice gets rests and none gets a note, and a real voice is insert mode, where the
//  other lanes are not touched at all.
muInsLoopOv:
    lda #1
    sta muInsFirst              // the first splice opens the grouped action
    lda #0
    sta muItV
muItVLoopOv:
    lda muItV
    cmp muInsNoteV
    beq muItVNoteOv               // the note voice: the note, or a rest in insert time
    lda muInsNoteV              // the others: insert time rests every voice, while a
    cmp #$ff                    //   note insert is the cursor voice's edit alone
    bne muItVNextOv
    lda #0
    sta muInsOpt
    sta muInsTie
    jmp muItVDoOv
muItVNoteOv:
    lda muNewOpt
    sta muInsOpt
    lda #1
    sta muInsTie
muItVDoOv:
    jsr muInsOneVoiceOv
muItVNextOv:
    inc muItV
    lda muItV
    cmp #3
    bcc muItVLoopOv
    rts

// --- muNoteInsModeOv -- insert mode: the note goes AFTER the event the cursor is on ---
//  Only the cursor's voice is spliced -- a note is that lane's own edit, so the other
//  two keep exactly the events they had. The boundary is the END of the event the
//  cursor's line holds, not the line itself, and the cursor then follows the note: a
//  run of entries in one place writes the tune forward instead of stacking every note
//  in front of the last. A gap, a row past the last event and a row inside a longer
//  event have nothing below them to reorder, so those are entered on the cursor's row.
muNoteInsModeOv:
    jsr muCursorAbs
    sta muInsT0
    stx muInsT0+1
    lda muSekKind
    bne muNimSetOv
    lda muSekEnd                // the event's onset plus its rows: the next boundary
    sta muInsT0
    lda muSekEnd+1
    sta muInsT0+1
muNimSetOv:
    lda muDurJif
    sta muInsJif
    lda muVoice
    sta muInsNoteV
    jsr muInsLoopOv
    lda muInsFrom               // the first row the splice touched, which for a fill is
    ldx muInsFrom+1             //   where the event before the gap ended
    jsr muRedrawBand
    lda muInsT0                 // then put the cursor on the row the note starts on
    ldx muInsT0+1
    jsr muCurSettle

// --- muInsGoStepOv -- leave the cursor on the row the new note starts on ---
//  A LINE at a time, because one row can hold command lines of its own, and the
//  cursor goes on the row's OWN line -- that is where a note is, and where the next
//  edit can act on it. The grid is redrawn first, so the walk's line table and the
//  band agree with the image the boundary was measured in and a step taken at the
//  bottom scrolls the window. A line past the tune's end holds $ffff, which is past
//  every boundary and names no own line, so the walk cannot run away.
muInsGoStepOv:
    jsr muCursorAbs             // A/X = the cursor's row, also left in muTmpL/H
    cmp muInsT0
    lda muTmpH
    sbc muInsT0+1
    bcc muIgsDownOv
    lda muTmpH
    cmp #$ff
    beq muIgsRtsOv                // past the tune's end: there is no own line to reach
    jsr muCursorIdx
    tay
    lda muLnKind,y              // the row is reached, but this may be one of its
    beq muIgsDownOv               //   command lines: the note is on the row's own
muIgsRtsOv:
    rts
muIgsDownOv:
    jsr muCurDownGo
    jmp muInsGoStepOv

// --- muInsPushOv -- push the splice just written, first as a group start ---
muInsPushOv:
    lda #1
    sta muRecCont
    lda muInsFirst
    beq muIpGoOv
    lda #0                      // the first splice starts the action
    sta muRecCont
    sta muInsFirst
muIpGoOv:
    jmp muPushEdit

// --- muInsOneVoiceOv -- splice MU_INSJIF jiffies of silence into MU_ITV at T0 ---
muInsOneVoiceOv:
    lda muItV
    sta muSkV
    lda muInsT0
    sta muTgtLo
    lda muInsT0+1
    sta muTgtHi
    jsr muSeekAt
    lda muSekRow                // the first row this voice's splice can touch: the
    sta muInsFrom               //   event's own row, or (in a gap) where the event
    lda muSekRow+1              //   before it ended -- see muIvAppendOv
    sta muInsFrom+1
    lda muSekKind
    beq muIvOnsetOv
muIvNot0Ov:
    cmp #1
    beq muIvStraddleOv
muIvNot1Ov:
    lda muItV                   // kind 2: a rest voice has nothing to push...
    cmp muInsNoteV
    beq muIvAppendOv              // ...but the note voice appends the note here
    rts

// --- muIvAppendOv -- INS mode in an empty/past-end voice: fill, then the note ---
muIvAppendOv:
    lda muSekEnd                // the rests start where the event before the gap
    sta muInsFrom               //   ended, which is above the cursor
    lda muSekEnd+1
    sta muInsFrom+1
    jsr muCurTem                // the row's own tempo: MU_SEKTEM is only the
    sta muJifTem                //   recorded event's, and the prime carries the opening one
    jsr muFillPlanOv              // muGapJ rests, then muN2 note events
    bcc muIvAppFitOv
    rts
muIvAppFitOv:
    jsr muSekTailPrev           // the fills go behind the voice's command run
    jsr muGapOpenOv
    bcs muIvAppRtsOv
    jsr muSeekKPtr
    jsr muSekAdv2
muIvApROv:
    jsr muLenTwo
    lda muInsN
    sta muRecNewN
    jsr muInsPushOv
muIvAppRtsOv:
    rts

// --- muIvOnsetOv -- an event starts exactly at T0: rests go in before it ---
muIvOnsetOv:
    jsr muCurTem                // the row's tempo, for the rest durations
    sta muJifTem
    lda #0
    sta muLenOpt
    sta muLenTie
    sta muLenMode               // count the rest events
    lda muInsJif
    jsr muLenOne                  // the silence
    bcs muIvRtsOv                 // this tempo cannot express the silence: skip
    asl
    sta muInsN                  // the rest events, in bytes
    jsr muRecAtSek
    lda #0
    sta muRecOldN               // nothing is replaced
    lda muSekLo
    sta muInsLo
    lda muSekHi
    sta muInsHi
    lda muSkV
    jsr muInsGap
    bcs muIvRtsOv                 // no room: skip this voice
    jsr muSeekKPtr              // kPtr = the gap just opened
    lda #1
    sta muLenMode
    lda muInsTie                // rests, or the note in insert mode
    sta muLenTie
    lda muInsOpt
    sta muLenOpt
    lda muInsJif
    jsr muLenOne                  // the remainder, a fresh attack
    lda muInsN
    sta muRecNewN
    jsr muInsPushOv
muIvRtsOv:
    rts

// --- muIvStraddleOv -- T0 is inside an event: front, then rests, then remainder ---
//  The event is replaced by three runs: the part up to T0 on its own pitch, the
//  inserted silence, and the part from T0 on (its remainder) with a fresh attack.
//  The three together last exactly the event's length plus the inserted silence.
muIvStraddleOv:
    jsr muReadSekPair
    lda muSekTem
    sta muJifTem
    //  --- the event's length and the front J1 (rows before T0) ---
    lda muSekDur
    jsr muNoteJiffies           // the walk already played it: always a length
    sta muLenJ2                 // eventJ
    lda #0
    sta muLenJ2+1
    lda muTgtLo                 // J1 rows = T0 - the event's onset row
    sec
    sbc muSekRow
    ldx #0
    jsr muRowsToJif
    bcs muIvsBailOv
    sta muItJ1                  // J1 jiffies
    //  --- count: front(J1) + rests(insJif) + remainder(eventJ - J1) ---
    lda #1
    sta muLenTie
    lda #0
    sta muLenMode
    lda muSekOpt
    sta muLenOpt
    lda muItJ1
    jsr muLenOne
    bcs muIvsBailOv
    sta muItN1
    lda #0
    sta muLenTie
    sta muLenOpt
    lda muInsJif
    jsr muLenOne
    bcs muIvsBailOv
    sta muItNr
    lda muLenJ2                 // J2 = eventJ - J1
    sec
    sbc muItJ1
    sta muItJ2
    jsr muLenHead
    lda muItJ2
    jsr muLenOne
    bcs muIvsBailOv
    sta muItN2
    jmp muIvsWriteOv
muIvsBailOv:
    rts
muIvsWriteOv:
    //  --- open the extra bytes and write the three runs at the event ---
    clc
    adc muItN1
    adc muItNr                  // total events
    asl                         // ...in bytes
    sec
    sbc #2                      // the event already holds one pair
    sta muInsN
    jsr muInsSek2
    jsr muRecAtSek
    lda #2
    sta muRecOldN
    jsr muCapOld                // the old pair, for undo
    lda muSkV
    jsr muInsGap
    bcs muIvsBailOv
    jsr muSeekKPtr
    lda #1
    sta muLenMode
    jsr muLenHead
    lda muItJ1
    jsr muLenOne
    lda muInsTie                // the middle: silence, or the note in insert mode
    sta muLenTie
    lda muInsOpt
    sta muLenOpt
    lda muInsJif
    jsr muLenOne
    jsr muLenHead
    lda muItJ2
    jsr muLenOne
    lda muItN1                  // the new byte count = all three runs x 2
    clc
    adc muItNr
    adc muItN2
    asl
    sta muRecNewN
    jmp muInsPushOv


//  Only an onset answers. The duration byte stays, so the length -- and the dots
//  and the triplet with it -- is unchanged and nothing after the event moves;
//  the tie bit is cleared (a rest is silence, not a held note) and the option
//  byte becomes 0, the pair the player reads as a rest.
muRestKeyOv:
    jsr muSeek
    lda muSekKind
    beq muRkGoOv
    jmp muMsgNoEvent
muRkGoOv:
    jsr muRecAtSek  // the undo record: 2 bytes at the onset
    lda #2
    sta muRecOldN
    sta muRecNewN
    jsr muCapOld
    jsr muSeekKPtr
    ldy #0
    lda (kPtr),y
    and #$bf                    // bit 6 is the tie
    sta (kPtr),y
    iny
    lda #0
    sta (kPtr),y
    jmp muFlushSettleOv


