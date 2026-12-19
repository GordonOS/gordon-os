// ==========================================
//  musedit-ovplay.inc -- overlay: playback, the playhead and the playing-note dots
// ==========================================
//  Assembled at the window. Its entries are reached through the resident stubs in
//  musedit.inc; it calls resident code only (the walk tables, the drawing, the
//  SID config). Nothing here is written to.

// --- muDotsOv -- one pass: put each sounding voice's dot on its key ---
//  Called once per displayed frame. kSpritePos writes the shadow only, so the
//  dots move with the music and the kernel's raster commit publishes them.
muDotsOv:
    lda #0
    sta muDotMask
    sta muDotV
muDvLpOv:
    ldx muDotV                  // the newest event at or above the playhead: the
    lda muHistN,x               //   ring is walked newest first, so the first row
    sec                         //   that is not below the playhead's is the one
    sbc #1                      //   that is sounding
    and #MU_HIST-1
    sta muDotS
    lda #MU_HIST
    sta muDotC
    txa
    asl
    asl
    asl
    asl
    asl
    sta muDotBase               // voice x MU_HIST
muDvScanOv:
    lda muDotS
    clc
    adc muDotBase
    tay
    lda muHistRHi,y
    cmp muPhCurLo+1
    bcc muDvFoundOv               // a row below the playhead's high byte: it is at or
    bne muDvScanNxOv
muDvRowCmpOv:                     //   before the playhead, so it is the one sounding
    lda muHistRLo,y
    cmp muPhCurLo
    bcc muDvFoundOv
    beq muDvFoundOv
muDvScanNxOv:
    dec muDotS
    lda muDotS
    and #MU_HIST-1
    sta muDotS
    dec muDotC
    bne muDvScanOv
    jmp muDvNextOv                // nothing recorded yet for this voice
muDvFoundOv:
    lda muHistOpt,y
    sta muDotOpt
    lda #0                      // a natural reads one row lower than an accidental
    sta muDotNat
    lda muDotOpt
    and #$07
    beq muDvNextOv                // a rest: no dot
    lda muDotOpt
    jsr muPitchSplit            // A = the semitone, X = the octave, C = 1 if rolled
    ldy #MU_DOTSEM              // the semitone the split landed on
    sta (dataPtr),y
    bcs muDvNatKeyOv              // a rolled pitch is the neighbouring octave's natural
    lda muDotOpt
    and #$c0
    cmp #$80                    // 10 is plain: a white key as well
    bne muDvOctOv
muDvNatKeyOv:
    lda #1
    sta muDotNat
muDvOctOv:
    ldy #MU_DOTSEM              // the semitone the split landed on...
    lda (dataPtr),y             //   ...and the octave muPitchSplit left in X
    tay
    jsr muDotPos                // muDotX/muDotXHi = the dot's x and its ninth bit
    ldx muDotV                  // this voice's slot bit in the enable mask
    lda muDotBit,x
    ora muDotMask
    sta muDotMask
    lda muDotV                  // kSpritePos: X = sprite, A = x lo, Y = y, C = 0
    clc
    adc #MU_DOT_SLOT0
    tax
    ldy #MU_DOT_Y               // an accidental: up on the black key
    lda muDotNat
    beq muDvYOv
    ldy #MU_DOT_YN              // a natural: below the black keys
muDvYOv:
    lda muDotXHi                // C = the ninth bit of x (kSpritePos takes it in C)
    lsr
    lda muDotX                  // ...and A = the low byte. lda/ldx/ldy leave C alone
    jsr kSpritePos
muDvNextOv:
    inc muDotV
    lda muDotV
    cmp #3
    bcs muDvEndOv
    jmp muDvLpOv
muDvEndOv:
    lda muDotMask
    ora #%00000011              // the pointer's two slots stay on
    ldx #SPR_SHD_ENABLE
    jmp kSpriteReg


// --- muPlayToggleOv -- SPACE: start when stopped, stop when playing ---
muPlayToggleOv:
    lda muPlayOn
    bne muPlayStopOv
muPtStartOv:
    lda muPlaySlot
    cmp #$ff
    beq muPtNoChildOv             // the player is gone (see muPlayTick): nothing can play
    lda #0
    sta muPlayHush              // arm a fresh stop
    jsr muPlayBaseOv              // the tick the cursor's row starts at
    ldx #0                      // the published count is the half on screen's own clock
    lda muHalf                  //   -- the same one muPhSyncOv follows
    beq muPsOldOv
    ldx #(sidPosTick2 - (MU_POS_BLOCK+6))
muPsOldOv:
    lda MU_POS_BLOCK+6,x        // the published count is the last pass's until the
    sta muPhOld                 //   player restarts it, so the playhead holds the
    lda #1                      //   cursor's row until the music reaches it
    sta muPhWait
    lda #MU_BAR_PLAY
    jsr muBarActive             // the bar shows PLAY
    lda #1
    sta muPlayOn                // the music starts here, the view ready
    rts
muPtNoChildOv:
    lda #M_NO_PLAYER
    jmp muMsgGo

// --- muPlayBaseOv -- the tick the cursor's row starts at, into MU_PHBASE ---
//  The walk records every drawn line's tick, so the row under the cursor is the
//  number of jiffies the player must play, silently, before the music is heard. The
//  playhead's row is preset to the cursor's own, so the head reads the row that will
//  sound from the moment PLAY is pressed, and the view does not move at all.
//  A line past the tune's end holds no row: the pass starts at the beginning instead.
//  Clobbers A, X, Y.
muPlayBaseOv:
    lda #0
    sta muPhBaseLo
    sta muPhBaseHi
    jsr muCursorIdx
    tax
    lda muLnTbHi,x
    cmp #$ff
    beq muPbCurOv
    lda muLnTick,x
    sta muPhBaseLo
    lda muLnTickHi,x
    sta muPhBaseHi
muPbCurOv:
    jsr muCursorAbs
    sta muPhCurLo
    stx muPhCurLo+1
    rts


// --- muPlayStopOv -- silence the chip and ask the child to idle ---
//  The child may be about to claim the SID inside kSidPlay; a single hush can
//  land in that sliver. A second hush a slice later catches it (muKeyIdle).
muPlayStopOv:
    lda #0
    sta muPlayOn
    sta muPlayHush
    jsr muDotsOff
    jmp muSidHushSafe

// --- muPlayRewindOv -- a pass is over: the playhead restarts at the beginning ---
//  Reached when the child reports a natural end (muPlayTick). The player is spawned
//  for a single pass, and it clears its own jiffy count as it starts (sidInitSong),
//  so the view restarts with it.
muPlayRewindOv:
    jsr muBarPlayOff            // the pass is over: PLAY goes plain in this redraw

// --- muRewindViewOv -- the score and the cursor go back to the first row ---
//  The player always begins a pass at the tune's first row, so the view has to
//  begin there too: the window, the history ring and the cursor all go home and
//  the score is redrawn from row 0. Nothing else rewinds, so a stopped cursor is
//  still where the editing is -- until the next SPACE rewinds it with the music.
muRewindViewOv:
    lda #0
    sta muPhCurLo
    sta muPhCurLo+1
    sta muTop
    sta muTop+1
    sta muToff
    sta muHistN
    sta muHistN+1
    sta muHistN+2
    muSetZ(muRow, MU_GRID_TOP)  // the cursor, and with it the head's BAR and R
    jsr muDotsOff
    jmp muRedrawAll             // grid, head and cursor, in that order


// --- muPlayheadOv -- the playhead is the clock ---
//  The player publishes the jiffies it has played in this pass, and the walk records
//  the tick each line's row starts at, so the row under the playhead is read from the
//  player's own clock through the map the walk drew: it is the row the music is inside.
//  The cursor walks down one row at a time, and the window follows it a line at a time.
muPlayheadOv:
    jsr muPhSyncOv                // the row is the player's own song tick, mapped
    jsr muPhFollowOv
    jmp muPhCursorOv

// --- muPhSyncOv -- the playhead row, found by the tick the line was walked at ---
//  The player publishes a 16-bit count of the jiffies it has played in this pass,
//  and every drawn line records the tick its row starts at (MU_LNTICK), so the
//  playhead's row is that line's row: the deepest line whose tick the music has
//  reached, walked back to the first line that carries that tick. Nothing is
//  extrapolated, which is what makes a tune that changes tempo -- or that changes it
//  more than once, or inside a phrase body -- follow exactly what the walk drew,
//  because it IS what the walk drew.
//  The walk back matters where a row spans several lines: a row's own line and the
//  command lines above it carry the row's tick, and the cursor must stand on the line
//  that shows the notes. Every ROW carries its own tick -- one unit past the row above
//  it -- so a note that lasts several rows gives each of them a distinct tick and the
//  playhead walks through the note one row at a time, exactly as the music does.
//  A tick above every line clamps to the band's last row, which is still below the
//  follow's target, so the band scrolls and the next line answers properly.
//  The count is one jiffy ahead of the row being played: the player starts every
//  voice's counter at 1 and increments before it processes.
//  Clobbers A, X, Y and kArg.
muPhSyncOv:
    ldx #0                      // the half on screen's own clock: stream 0's count is
    lda muHalf                  //   in the position block, stream 1's is its own pair
    beq muPsClockOv               //   of bytes (kernel-shared.inc), and the two differ
    ldx #(sidPosTick2 - (MU_POS_BLOCK+6))   //   by a constant, so X indexes the read
muPsClockOv:
    lda MU_POS_BLOCK+6,x        // SID_POS_TICK = MU_POS_BLOCK + 6: the block is
    sec                         //   contiguous, so the low byte is +6 and the high +7
    sbc #1
    sta kArg
    lda MU_POS_BLOCK+7,x
    sbc #0
    cmp #$ff                    // a count of zero wraps: no jiffy has played yet
    bne muPsPubOv
    lda #0
    sta kArg
muPsPubOv:
    sta kArg+1
    lda muPhWait                // the count belongs to ONE pass, and a stop leaves it
    beq muPsLookOv                //   where the music stopped: until the player publishes
    lda MU_POS_BLOCK+6,x        //   a different value the view must not chase it. The
    cmp muPhOld                 //   published byte, against the one recorded at the
    beq muPsRtsOv                 //   start -- the adjusted low byte below is a different
    lda kArg+1                  //   number and would never match. Then the player is
    cmp muPhBaseHi              //   still fast-forwarding to the row PLAY started from,
    bcc muPsRtsOv                 //   which the count reaches before any sound is heard
    bne muPsGoOv
    lda kArg
    cmp muPhBaseLo
    bcc muPsRtsOv
muPsGoOv:
    lda #0
    sta muPhWait
muPsLookOv:
    ldx #MU_GRID_ROWS-1
muPsLpOv:
    lda muLnTbHi,x              // a line past the tune's end holds no row
    cmp #$ff
    beq muPsNextOv
    lda kArg+1                  // has the music reached this line's tick?
    cmp muLnTick+MU_GRID_ROWS,x
    bcc muPsNextOv
    bne muPsTakeOv
    lda kArg
    cmp muLnTick,x
    bcc muPsNextOv
muPsTakeOv:
    cpx #0                      // a row's own line and the command lines above it
    beq muPsSetOv                 //   carry the row's tick, so the deepest qualifying
    lda muLnTickHi-1,x          //   line is the row's last one: walk back to the
    cmp muLnTickHi,x            //   row's first line, which is the row itself
    bne muPsSetOv
    lda muLnTick-1,x
    cmp muLnTick,x
    bne muPsSetOv
    lda muLnTbHi-1,x            // a line past the tune's end holds no row
    cmp #$ff
    beq muPsSetOv
    dex
    jmp muPsTakeOv
muPsSetOv:
    lda muLnTbLo,x
    sta muPhCurLo
    lda muLnTbHi,x
    sta muPhCurLo+1
    rts
muPsNextOv:
    dex
    bpl muPsLpOv
    lda muLnTbLo                // before the band's first line: the top row
    sta muPhCurLo
    lda muLnTbHi
    sta muPhCurLo+1
muPsRtsOv:
    rts

// --- muLnFindOv -- X = the visible index of the playhead's own line, or $ff ---
//  The scan runs from the bottom up and skips the command lines (MU_LNKIND): a
//  row can hold several lines and only the one with the notes may take the cursor.
muLnFindOv:
    ldx #MU_GRID_ROWS-1
mlfLpOv:
    lda muLnKind,x
    beq mlfNextOv
    lda muLnTbHi,x
    cmp muPhCurLo+1
    bne mlfNextOv
    lda muLnTbLo,x
    cmp muPhCurLo
    beq mlfRtsOv
mlfNextOv:
    dex
    bpl mlfLpOv
    ldx #$ff
mlfRtsOv:
    rts

// --- muPhCursorOv -- the cursor marks the sounding row ---
//  Whatever muLnFindOv reports, the cursor is one indicator and stopping leaves it
//  where it is.
muPhCursorOv:
    jsr muCursorHide            // already out when the follow moved the band, so
                                //   this only matters for a playhead that stays put
    jsr muLnFindOv
    cpx #$ff
    beq muPcGoneOv
    txa
    clc
    adc #MU_GRID_TOP
    sta muRow
    jsr muCursorShow
    jmp muPhHead                // the bar and the row both follow the playhead
muPcGoneOv:
    rts                         // the sounding row is not in the window: the cursor
                                //   simply stays out rather than jumping to the top

// --- muPhFollowOv -- hold the playhead's own line MU_FOLLOW_CENTER above the bottom ---
//  The test is in LINES, never in rows. A row with three commands is four lines, so
//  "the bottom line ten rows below the playhead" can be more lines than the band
//  holds: that target is unreachable, and a row-based follow scrolls to its cap on
//  every pass and runs the window away from the music while the cursor's row falls
//  out of it. muLnFindOv gives the playhead's line, and the band scrolls until that
//  line sits MU_FOLLOW_CENTER from the bottom -- always reachable, one line a scroll.
//  A settled playhead costs one scan per frame and nothing more.
//  The walk ends when the playhead's line is AT the target, not after a fixed number
//  of lines: a row occupies as many lines as it has commands above it, so a tune whose
//  rows carry commands asks the band for several lines per pass, and a one-line walk
//  falls behind for as long as that lasts. MU_FOLLOW_WALK is the most lines one pass
//  may walk, so a long catch-up (a seek, a pass the producer stalled on) still ends.
//  WARNING: the target is MU_FOLLOW1, not the constant: a row's own line sits as many
//  lines down as that row has commands above it, so the tune's FIRST row can already
//  be deeper than the centre. Aiming at the centre there scrolls the view off the
//  tune's own opening before a note has played, and the music then walks back up to
//  where the pencil already is. muLnRowDraw raises the target to whatever the opening
//  turns out to be, for any tune, and muScrollBand puts it back the moment the band
//  leaves the opening -- so the centre is where the playhead lives once the music, and
//  not the opening's commands, is what fills the band.
muPhFollowOv:
    jsr muCursorHide            // out before the band can move: one hide for the
                                //   whole pass, however many lines it walks, and
                                //   muPhCursorOv puts it back where the row now is
    lda #MU_FOLLOW_WALK
    sta muPfN
muPfStepOv:
    jsr muLnFindOv
    cpx #$ff
    beq muPfBlindOv
    cpx muFollow1               // settled once the line is at or above the target
    bcc muPfRtsOv                 //   the playhead is pinned to, counted from the top
muPfMoveOv:
    jsr muScrollBand            // one line: the band moves, only it is drawn
    dec muPfN
    bne muPfStepOv
muPfRtsOv:
    rts
muPfBlindOv:
    lda muLnTbHi+MU_GRID_ROWS-1 // the playhead's line is not in the band
    cmp muPhCurLo+1
    bcc muPfMoveOv                // the band is behind it: scroll on
    bne muPfRtsOv                 // it is above the band: never scroll away from it
    lda muLnTbLo+MU_GRID_ROWS-1
    cmp muPhCurLo
    bcc muPfMoveOv
    bne muPfRtsOv
    lda muGrpSt                 // the band has reached the row and is still emitting
    bne muPfMoveOv                //   it: finish the row so its own line can be found
    rts

// --- muPlayFrameOv -- one displayed playback frame: the dots, then the playhead ---
muPlayFrameOv:
    jsr muDotsOv
    jmp muPlayheadOv


