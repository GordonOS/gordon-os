// ==========================================
//  sprmult.asm -- dynamic library "sprmult.lib" (lib 12, 5 entries, eager)
// ==========================================
//  Sprite multiplexing: more virtual sprites than the VIC's eight hardware
//  slots, drawn by moving the slots down the screen behind the beam with the
//  kernel's raster splits (frame-split.inc).
//
//      call 49  kSpriteVPos     X = virtual 0-15, A = x lo, Y = y, C = x high bit
//      call 50  kSpriteVLook    A = virtual, X = colour, Y = image slot 0-7
//      call 51  kSpriteVHide    A = virtual -- stops it being drawn
//      call 52  kSpriteVUpdate  kPtr = the task's own hook (0 = none); once a frame,
//                    and the same value every time: it is published only when it
//                    changes, and a change holds that frame's remaining bands
//      call 53  kSpriteVOff     stop multiplexing
//
//  HOW IT WORKS. Once a frame kSpriteVUpdate sorts the enabled virtual sprites
//  by y and gives each one the lowest hardware slot that is free by the band's
//  split line -- the previous occupant's 21 lines plus SPRM_MARGIN must have
//  passed by then. A sprite no slot can take is not drawn that frame, because
//  eight is the hardware limit on one line. A band's split is SPRM_LEAD lines
//  above its first sprite, which is the room its publish needs, and sprites a
//  free slot does not allow are pushed into a band of their own, up to
//  SPRM_SPLITS of them. The call then registers sprVHook as the task's frame
//  hook; the hook publishes one band per event and asks for the next.
//
//  The frame call (X = 0) publishes band 0 and asks for the split band 1 is
//  written at; every split publishes one band and asks for the next. ALL bands
//  come from the same plan and from the NMI, so no band can be newer than
//  another and no task-context store is ever seen half-done by the VIC. The
//  kernel's shadow is left empty: the commit publishes $D015 = 0 at line 0 and
//  the frame call turns the slots back on in the border, long before the first
//  sprite can show.
//  All eight slots belong to the multiplexer. The four control bytes
//  ($D017/$D01B/$D01C/$D01D) and the two MC colours stay the task's own through
//  kSpriteReg, and they are per HARDWARE SLOT, so virtual sprites that follow one
//  another in the same slot share them: a game mixing hires and MC virtual
//  sprites has to keep the two kinds in different slot columns.
//
//  WHERE THE STATE LIVES. The virtual sprites, the schedule and the hook are one
//  copy in the library's own pages, stamped with the slot that built them
//  (sprVOwner). The hook does nothing unless kbFocus is that slot, so a display
//  hand-over can never publish the previous owner's sprites, and a task that was
//  displayed, left and came back must call kSpriteVUpdate again before its
//  sprites reappear. That is also why every call is focus-guarded, exactly like
//  sprite.lib's: what is live belongs to the displayed task alone.
//
//  THE HOOK RUNS IN THE NMI and obeys the frame hook's contract (docs/kernel.md,
//  Frame state): library bytes and VIC registers only -- no zero page, no kArg,
//  no kernel call, no REU, no CIA. It needs 2 of the 4 stack bytes (its call to
//  the publish half), which leaves a chained task hook 2.
//
//  WARNING: a task that multiplexes must not release this library. The hook is an
//  address inside these pages, so kLibHold'ing it (or letting every task that
//  declares it die while the hook is still registered) leaves the NMI jumping
//  into whatever code the pool hands those pages to next. Call kSpriteVOff first.
//  The kernel already refuses a hook whose task is dead or swapped out.
//  That is also why the library is EAGER: it is loaded once, at spawn, and
//  nothing ever reloads it at another address -- a lazy library can be released
//  and reloaded wherever the pool has room, which would strand the hook.
//
//  All labels prefixed sprV* -- imported files share ONE KickAssembler namespace.
//
//  Entry order = call-index order (base 49): pos, look, hide, update, off.

.encoding "screencode_mixed"

// (kArg/kPtr/kbFocus/curTask/taskHookLo/taskHookHi/splitLineLo/splitLineHi/
//  sprInstall come from kernel-data.inc, and the call consts from jumptable.inc
//  -- all imported globally by assemble-tasks.asm, so nothing is re-declared
//  here.)

sprmultBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE         // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word sprmultEnd - sprVCode  // +5:  code size
    .byte 0, 0, 0                // +7:  data size, ZP base, ZP len (none)
    .word 0                      // +10: reserved (libs consume no libMask)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte sprmultNameEnd - sprmultName // +13: name len
sprmultName:
    .text "sprmult"
sprmultNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(sprmultBinStart)

sprVCode:
    .word sprVPos, sprVLook, sprVHide, sprVUpdate, sprVOff

// ==========================================
//  the virtual sprites
// ==========================================
.const SPRM_VCOUNT   = 16    // virtual sprites; two per hardware slot per screen
.const SPRM_HW       = 8     // hardware slots
.const SPRM_SPLITS   = 16    // splits per frame (the kernel refuses a split closer
                             //   than 8 lines to the last, and every sprite that
                             //   cannot start its own joins the one before it)
.const SPRM_LEAD     = 20    // lines between a split and the first sprite it serves,
                             //   for the FIRST band of a frame. A later band takes
                             //   the earliest line that clears the band above and has
                             //   a free slot, so this is the most lead any band gets.
                             //   WARNING: a band's publish must finish before the beam
                             //   reaches its sprite, or that sprite is not drawn that
                             //   frame: measured 14 raster lines from the split to the
                             //   last register write of a full band, so a band is
                             //   never given less than SPRM_MIN_LEAD
.const SPRM_SPR_H    = 21    // a sprite is 21 lines tall, so a slot is busy until
                             //   y + SPRM_SPR_H
.const SPRM_MARGIN   = 3     // lines of slack between a slot's previous use ending
                             //   and the band's split line: the split must never
                             //   fire while the sprite this slot is drawing is
                             //   still on the beam
.const SPRM_MIN_LEAD = 14    // the least room a band's publish can have between its
                             //   split and its first sprite: measured fourteen
                             //   lines for a full band of eight (sprVTr2 - sprVTr).
                             //   A later band of a frame is pushed down to its
                             //   earliest usable line, and this is the floor
.const SPRM_PUB      = 16    // raster lines one band's publish occupies: measured
                             //   fourteen for a full band of eight, plus the event's
                             //   own entry. Two bands closer together than this
                             //   overlap, and the later one's writes land after the
                             //   sprites they serve (sprVTr2 - sprVTr)
.const SPRM_YMIN     = 52    // the first line a virtual sprite can be placed on.
                             //   Band 0 is published by the frame call, which runs
                             //   from the frame timer in the BOTTOM border -- PAL
                             //   raster 300, which $D012 reports as 44 -- so its
                             //   fourteen lines of writes finish before line 51 of
                             //   the next frame, the first line a sprite can show
                             //   on. 52 keeps one line of margin for the event's
                             //   own entry, and it is the top of the picture.

// the sprites, one array per field (X = virtual sprite for every read)
sprVXLo:    .fill SPRM_VCOUNT, 0
sprVXHi:    .fill SPRM_VCOUNT, 0   // the x high bit, 0 or 1
sprVY:      .fill SPRM_VCOUNT, 0
sprVCol:    .fill SPRM_VCOUNT, 0
sprVSlot:   .fill SPRM_VCOUNT, $08 // the VIC pointer byte: 8 + image slot (0-7)
sprVOn:     .fill SPRM_VCOUNT, 0   // 1 = drawn

// the schedule sprVBuild makes (TASK context)
sprVOrder:  .fill SPRM_VCOUNT, 0   // the drawn sprites, sorted by y
sprVHw:     .fill SPRM_VCOUNT, 0   // ...and the hardware slot each was given
sprVSLine:  .fill SPRM_SPLITS, 0   // per split: the line to ask for
sprVSFirst: .fill SPRM_SPLITS, 0   // ...and its first entry in sprVOrder
sprVReady:  .fill SPRM_HW, 0       // per slot: the y of its current use (0 = free)
sprVBusy:   .byte 0                 // 1 while the build runs (task ctx); nothing
                                    //   gates on it -- a diagnostic, and the
                                    //   probe that showed the build's share of the CPU
sprVBits:   .byte 1, 2, 4, 8, 16, 32, 64, 128

// the schedule the HOOK publishes from -- TWO banks, and the hook is told which
// one by sprVBank. The build runs in task context and `sei` does NOT mask the
// sprite NMI, so the arrays it is writing must never be the ones a split reads:
// a half-written plan puts sprites from one band in another band's slots and a
// split count that disagrees with the lines already armed. The build
// therefore writes its result into the INACTIVE bank and flips sprVBank as its
// last store, so a split always reads a bank that was complete before the frame
// began -- and no copy is needed at the frame event, where there is no time for
// one (a 90-byte copy is 11 raster lines).
//  SPRM_VCOUNT and SPRM_SPLITS are both 16, so ONE bias (0 or 16) selects a
// bank in either array.
.assert "sprmult plan banks share one bias", (SPRM_VCOUNT == SPRM_SPLITS) ? 1 : 0, 1
sprVLOrder:  .fill SPRM_VCOUNT*2, 0
sprVLHw:     .fill SPRM_VCOUNT*2, 0
sprVLSLine:  .fill SPRM_SPLITS*2, 0
sprVLSFirst: .fill SPRM_SPLITS*2, 0

sprVN:      .byte 0                 // drawn sprites this frame
sprVI:      .byte 0                 // the build's read index
sprVK:      .byte 0                 // the build's write index
sprVNSplit: .byte 0                 // splits this frame
sprVLNB:    .fill 2, 0              // per bank: the last entry (N + the bank bias)
sprVLNSplit:.fill 2, 0              // per bank: the band count
sprVBank:   .byte 0                 // the bank holding the last COMPLETE plan
sprVLatch:  .byte 0                 // the bank the last frame call latched (NMI)
sprVBiasTab:.byte 0, SPRM_VCOUNT    // bank -> the bias that selects it
sprVOwner:  .byte $ff               // the slot that built the schedule ($FF = none)
sprVSeq:    .byte 0                 // the event the hook is serving (NMI)
sprVTr:     .fill SPRM_SPLITS+1, 0  // per event: the raster line it actually ran on
sprVTr2:    .fill SPRM_SPLITS+1, 0  // ...and the line its publish finished on
sprVMissLo: .byte 0                 // sprite writes that landed after their line
sprVMissHi: .byte 0
sprVChkLo:  .byte 0                 // sprite writes measured
sprVChkHi:  .byte 0
sprVMsk:    .byte 0                 // the frame's ninth-x bits, one per slot
sprVLate:   .fill SPRM_SPLITS+1, 0  // per event: 1 if any sprite was written late
//  TWO scratch banks, and they must stay two: the hook runs in the NMI, which
//  `sei` cannot mask, so it can interrupt a setter or the build half-way through
//  one of their parked values. Everything that runs in TASK context uses sprVTmp*,
//  the hook and its publish half use sprVHk*.
sprVTmp0:   .byte 0
sprVTmp1:   .byte 0
sprVTmp2:   .byte 0
sprVTmp3:   .byte 0
sprVTmp4:   .byte 0
sprVTmp5:   .byte 0                 // the line a new band is being given
sprVHk0:    .byte 0                 // the hook's own (NMI only)
sprVHk1:    .byte 0
sprVHk2:    .byte 0
sprVHk3:    .byte 0
sprVHk4:    .byte 0
sprVHk5:    .byte 0                 // 1 = this band wrote a sprite after its line
sprVHk6:    .byte 0                 // this frame's bank bias (NMI only)
sprVHk7:    .byte 0                 // ...and its band count, biased
sprVHk8:    .byte 0                 // ...and its end entry, biased
sprVChain:  .word 0                 // the task's own frame hook (0 = none)
sprVHook:   .word sprVHookCode      // our hook's address, so the call need not know it

//  JMP (indirect) reads the high byte from the NEXT page when the pointer's low
//  byte is $FF, so the chain word must not straddle one.
.if ((sprVChain & $ff) == $ff) { .error "sprVChain straddles a page" }

// ==========================================
//  kSpriteVPos -- place a virtual sprite, and turn it on
// ==========================================
//  Input:  X = virtual sprite (0-15; 16+ rejected), A = x LOW byte, Y = y,
//          C = x high bit
//  Output: C=0 applied / C=1 rejected (virtual sprite out of range, or not the
//          display owner)
//  The register shape is kSpritePos's, so a game moving from hardware sprites to
//  virtual ones changes the call name and nothing else. Nothing reaches the VIC
//  here: the position is scheduled and written by a split at the sprite's line.
//  Clobbers: A, X, Y (all three are inputs).
sprVPos:
    pha                         // [1] x lo -- pha leaves the flags, and so the
                                //   carry, alone
    sei                         // the guard and the stores are ONE step: a tick
                                //   between them would let the display change hands
    lda #0
    rol                         // A = the x high bit. WARNING: this is the FIRST
                                //   thing that may run: cpx/cmp below clear the
                                //   carry, and the carry IS that ninth bit
    sta sprVTmp0
    cpx #SPRM_VCOUNT
    bcs spBad                   // out of range: only [1] is parked
    tya
    pha                         // [2] y
    inx
    txa
    pha                         // [3] the virtual sprite + 1, so X is free for
    ldy curTask                 //   the guard's own use
    cpy kbFocus
    bne spOut                   // not the displayed task: nothing changes
    pla
    tax
    dex                         // X = the virtual sprite
    pla
    sta sprVY,x
    lda sprVTmp0
    sta sprVXHi,x
    pla                         // x lo
    sta sprVXLo,x
    lda #1
    sta sprVOn,x
    cli
    clc
    rts
spOut:
    pla                         // drop [3] and [2], then fall into the [1] pop
    pla
spBad:
    pla
    cli
    sec
    rts

// ==========================================
//  kSpriteVLook -- a virtual sprite's colour and image
// ==========================================
//  Input:  A = virtual sprite (0-15), X = colour (0-15), Y = image slot (0-7)
//  Output: C=0 applied / C=1 rejected (an argument out of range, or not the
//          display owner)
//  The image slot is one of the eight 64-byte frames the task loaded with
//  kSpriteSheet/kSpriteFrame; several virtual sprites may share one.
//  Clobbers: nothing a caller can hold -- A, X and Y are all inputs.
sprVLook:
    sei
    cmp #SPRM_VCOUNT
    bcs sprVLookBad
    cpx #16
    bcs sprVLookBad
    cpy #SPRM_HW
    bcs sprVLookBad
    pha                         // [1] the virtual sprite
    tya
    pha                         // [2] the image slot
    txa
    pha                         // [3] the colour
    ldy curTask
    cpy kbFocus
    bne sprVLookOut
    pla
    sta sprVTmp0                // the colour
    pla
    clc
    adc #$08                    // the VIC pointer byte: 8 + image slot
    sta sprVTmp1
    pla
    tax                         // X = the virtual sprite
    lda sprVTmp0
    sta sprVCol,x
    lda sprVTmp1
    sta sprVSlot,x
    cli
    clc
    rts
sprVLookOut:
    pla                         // drop the three parked bytes
    pla
    pla
sprVLookBad:
    cli
    sec
    rts

// ==========================================
//  kSpriteVHide -- stop drawing a virtual sprite
// ==========================================
//  Input:  A = virtual sprite (0-15)
//  Output: C=0 applied / C=1 rejected (out of range, or not the display owner)
//  The position, colour and image are kept, so kSpriteVPos brings it back where
//  it was. A hidden sprite frees its hardware slot on the next update.
//  Clobbers: A, X, Y.
sprVHide:
    sei
    cmp #SPRM_VCOUNT
    bcs svBad
    pha
    ldy curTask
    cpy kbFocus
    bne svOut
    pla
    tax
    lda #0
    sta sprVOn,x
    cli
    clc
    rts
svOut:
    pla
svBad:
    cli
    sec
    rts

// ==========================================
//  kSpriteVUpdate -- build the frame's schedule and take the frame hook
// ==========================================
//  Input:  kPtr/kPtr+1 = the task's own frame hook, or 0 for none
//  Output: C=0 applied / C=1 rejected (not the display owner)
//  Call it once a frame -- after frameCount changes, or from the chained hook's
//  frame call -- and before the splits run. It costs several thousand cycles
//  with 16 virtual sprites (the sort and the slot assignment are the bulk of
//  it), which is why the plan it produces is published through a bank flip
//  rather than copied at the frame call.
//  The chain: this library owns the task's frame hook, and calls the task's hook
//  from it at every event (0 at the frame call, 1.. at each split). A chained
//  hook must NOT write splitLineLo/splitLineHi -- the multiplexer's next split is
//  asked for after it returns, so its own request would be lost -- and it may
//  write only what a hook may write plus anything except sprite registers.
//  The chain is published ONLY when it changes. It is a two-byte store that the
//  NMI composes at every event, and the hook is what asks for the split that arms
//  the next band -- so taking the hook out to make that store atomic costs the
//  rest of the frame's bands, while this routine runs once per frame with the same
//  chain. Comparing first is what keeps the idle call free of both the store and
//  the window.
//  Clobbers: A, X, Y, kArg..kArg+7, kPtr, reuFsPtr (sprInstall).
sprVUpdate:
    sei
    ldy curTask
    cpy kbFocus
    bne suOut
    lda kPtr+1                  // kPtr is still ours: sprInstall below clobbers it
    cmp sprVChain+1
    bne suNewChain
    lda kPtr
    cmp sprVChain
    beq suChainOk               // unchanged: nothing is written and the hook stays in
suNewChain:
    ldx curTask
    lda #0
    sta taskHookHi,x            // a chain that DOES change: the hook comes out, so no
    lda kPtr                    //   frame can jump through half the new address
    sta sprVChain
    lda kPtr+1
    sta sprVChain+1
suChainOk:
    jsr sprInstall              // make OUR sprite state the live one: the commit
                                //   publishes the live owner's shadow, and ours
                                //   is empty because the hook draws every slot
    lda curTask
    sta sprVOwner               // the schedule is this slot's
    //  ONE BUILD PER FRAME CALL. The build writes the bank sprVBank is not, and a
    //  frame call latches sprVBank for the whole picture. Once a build has flipped
    //  and no frame call has latched it yet, the bank a new build would write IS
    //  the one this picture's splits read, so the new build waits: the waiting
    //  plan is used, and the next call after the frame call builds.
    lda sprVBank
    cmp sprVLatch
    bne suBuilt
    jsr sprVBuild
suBuilt:
    //  The shadow is NOT used: the multiplexer publishes all eight slots itself,
    //  from the hook, every frame. The commit's own publish is therefore empty
    //  ($D015 = 0 at line 0, because this task's sprShEnable is 0), and the
    //  frame call's publish turns the slots back on before the beam reaches the
    //  first one. That is what keeps the whole picture -- band 0 included -- off
    //  one plan, written in the NMI, where no task-context store can be seen
    //  half-done.
    ldx curTask                 // register the hook: high byte 0 first, so the
    lda #0                      //   NMI never sees half an address
    sta taskHookHi,x
    lda sprVHook
    sta taskHookLo,x
    lda sprVHook+1
    sta taskHookHi,x
    cli
    clc
    rts
suOut:
    cli
    sec
    rts

// ==========================================
//  kSpriteVOff -- stop multiplexing
// ==========================================
//  Output: C=0 always (it is never refused: a task must be able to clear its own
//          hook even if it lost the display)
//  Takes the hook out first, so no NMI can run into a schedule that is being
//  torn down, then forgets every virtual sprite. The multiplexer never writes
//  the kernel's shadow, so the next commit publishes an enable mask of 0 and
//  every slot goes dark.
//  Clobbers: A, X, Y.
sprVOff:
    sei
    ldx curTask
    lda #0
    sta taskHookHi,x            // the hook goes first
    sta taskHookLo,x
    lda sprVOwner               // the shared state is torn down only by its owner
    bmi soClear                 //   (or when nobody has built a schedule): another
    cmp curTask                 //   task's call must not blank the displayed one
    bne soDone
soClear:
    lda #0
    sta sprVNSplit
    sta sprVChain
    sta sprVChain+1
    sta sprVLNB                 // both plan banks are emptied, so nothing a frame
    sta sprVLNB+1               //   call still asks for can publish a sprite
    sta sprVLNSplit
    sta sprVLNSplit+1
    lda #$ff
    sta sprVOwner
    ldx #SPRM_VCOUNT-1
    lda #0
soClr:
    sta sprVOn,x
    dex
    bpl soClr
soDone:
    cli
    clc
    rts

// ==========================================
//  sprVBuild -- sort, assign slots, group the splits
// ==========================================
//  Called with interrupts off from kSpriteVUpdate. Reads the virtual sprites and
//  writes the schedule; touches nothing else.
//  Clobbers: A, X, Y.
sprVBuild:
    //  --- collect the enabled sprites that are inside the picture ---
    lda #1
    sta sprVBusy                // the arrays below are inconsistent until bgDone
    ldx #0
    ldy #0
bvCollect:
    lda sprVOn,y
    beq bvNext
    lda sprVY,y
    cmp #SPRM_YMIN              // above the display: no line to ask for
    bcc bvNext
    tya
    sta sprVOrder,x
    inx
bvNext:
    iny
    cpy #SPRM_VCOUNT
    bcc bvCollect
    stx sprVN

    //  --- insertion sort by y (nearly sorted between frames) ---
    lda #1
    sta sprVI
bsOuter:
    lda sprVI
    cmp sprVN
    bcs bsDone
    ldy sprVI
    lda sprVOrder,y
    sta sprVTmp0                // the id being placed
    tay
    lda sprVY,y
    sta sprVTmp1                // its y
    ldy sprVI                   // the hole
bsInner:
    lda sprVOrder-1,y
    tax
    lda sprVY,x
    cmp sprVTmp1
    bcc bsPlace                 // the one above is higher up: it stays
    beq bsPlace                 // equal y: keep the order (stable)
    lda sprVOrder-1,y
    sta sprVOrder,y
    dey
    bne bsInner
bsPlace:
    lda sprVTmp0
    sta sprVOrder,y
    inc sprVI
    jmp bsOuter
bsDone:

    //  --- the greedy: a slot whose previous use is over, checked against the line
    //  the band is written on (see bgSlot) ---
    ldx #0
    lda #0
bgClear:
    sta sprVReady,x
    inx
    cpx #SPRM_HW
    bcc bgClear
    sta sprVNSplit
    sta sprVI                   // the read index
    sta sprVK                   // the write index, always <= the read one
bgLoop:
    lda sprVI
    cmp sprVN
    bcc bgMore
    jmp bgDone
bgMore:
    tay
    lda sprVOrder,y
    sta sprVTmp0                // the id
    tay
    lda sprVY,y
    sta sprVTmp1                // its y
    sec
    sbc #SPRM_LEAD
    sta sprVTmp2                // the split line this sprite would need
    lda #0
    sta sprVTmp3                // 0 = its own band not made yet
bgRetry:
    lda sprVNSplit
    bne bgBandOk
    jmp bgMake
bgBandOk:
    ldx sprVNSplit
    dex
    lda sprVSLine,x
    sta sprVTmp4                // the line the band being filled is written on
    ldx #0
bgSlot:
    lda sprVReady,x             // the slot's previous use ends before the band's
    clc                         //   split line?
    adc #SPRM_MARGIN
    bcs bgNext                  // past 255: not this slot
    cmp sprVTmp4
    bcc bgTakeJ
    beq bgTakeJ
bgNext:
    inx
    cpx #SPRM_HW
    bcc bgSlot
    //  No slot free in this band. The sprite gets a band of its own -- unless this
    //  already IS its own band, in which case no slot can serve it this frame.
    lda sprVTmp3
    beq bgMakeJ
    jmp bgNo
bgMakeJ:
    jmp bgMake
bgNo:
    lda sprVTmp3                // a band made for this sprite that could not take
    beq bgNoDone                //   it must be rolled back, or it stays in the list
    dec sprVNSplit              //   as an empty band and shifts the ones after it
bgNoDone:
    inc sprVI                   // not drawn this frame (eight is the hardware limit)
    jmp bgLoop
bgTakeJ:
    jmp bgTake
bgTake:
    lda sprVTmp1
    clc
    adc #SPRM_SPR_H
    bcc bgReady
    lda #$ff                    // drawn past line 255: busy for the rest of the frame
bgReady:                        //   (a wrapped value would free the slot at once)
    sta sprVReady,x             // the slot is drawn on until this line
    ldy sprVK
    lda sprVTmp0
    sta sprVOrder,y             // the compacted list: dropping a sprite closes
    txa                         //   the gap here rather than in the hook
    sta sprVHw,y
    inc sprVK
    inc sprVI
    jmp bgLoop
bgMake:
    //  A band of its own. Its line is NOT simply y - LEAD: it has to be clear of
    //  the band above (SPRM_PUB, or two publishes overlap) AND late enough that a
    //  slot has finished with its previous sprite (ready + SPRM_MARGIN) -- and it
    //  still has to be SPRM_MIN_LEAD above the sprite, or its publish would land
    //  after the beam. Taking the earliest line that satisfies all three is what
    //  makes the tight case work: eight sprites in one band's window and eight in
    //  the next, where y - LEAD is a line at which every slot is still busy.
    //  The first band of a frame has no predecessor and uses y - SPRM_LEAD.
    ldx sprVNSplit
    beq bgMakeFirst
    cpx #SPRM_SPLITS
    bcs bgMakeFullJ
    //  candidate = the band above's line + SPRM_PUB
    lda sprVTmp4                // (the line the band being filled is written on)
    clc
    adc #SPRM_PUB
    sta sprVTmp5
    //  candidate = max(candidate, the earliest slot that will be free)
    lda #$ff
    ldy #0
bgMakeMin:
    cmp sprVReady,y
    bcc bgMakeMinNext
    lda sprVReady,y
bgMakeMinNext:
    iny
    cpy #SPRM_HW
    bcc bgMakeMin
    clc
    adc #SPRM_MARGIN
    cmp sprVTmp5
    bcc bgMakeChk
    sta sprVTmp5
bgMakeChk:
    lda sprVTmp2                // y - SPRM_MIN_LEAD, the latest usable line
    clc
    adc #SPRM_LEAD-SPRM_MIN_LEAD
    cmp sprVTmp5
    bcc bgMakeLateJ             // the earliest usable line is already too late
    lda sprVTmp5
    jmp bgMakeSet
bgMakeLateJ:
    jmp bgNo
bgMakeFirst:
    ldx sprVNSplit
    lda sprVTmp2
bgMakeSet:
    sta sprVSLine,x
    lda sprVK
    sta sprVSFirst,x
    inc sprVNSplit
    lda #1
    sta sprVTmp3
    jmp bgRetry
bgMakeFullJ:
    jmp bgNo                    // out of splits: not drawn this frame
bgDone:
    lda sprVK
    sta sprVN                   // the number of sprites actually drawn
    //  --- publish the plan into the INACTIVE bank, then flip ---
    //  Task context, so a split can interrupt this: it reads the other bank,
    //  which this cannot touch. The flip is the last store, so the hook sees
    //  either the plan before this build or the whole of this one.
    lda sprVBank
    eor #1
    sta sprVTmp0                // the target bank
    tax
    lda sprVBiasTab,x
    sta sprVTmp4                // ...and its bias
    tay
    ldx #0
cpPlan:
    lda sprVOrder,x
    sta sprVLOrder,y
    lda sprVHw,x
    sta sprVLHw,y
    iny
    inx
    cpx sprVN
    bcc cpPlan
    ldy sprVTmp4
    ldx #0
cpSplits:
    lda sprVSLine,x
    sta sprVLSLine,y
    lda sprVSFirst,x
    sta sprVLSFirst,y
    iny
    inx
    cpx #SPRM_SPLITS
    bcc cpSplits
    lda sprVN
    clc
    adc sprVTmp4                // the end entry, biased like the firsts
    ldx sprVTmp0
    sta sprVLNB,x
    lda sprVNSplit
    sta sprVLNSplit,x
    lda #0
    sta sprVBusy
    lda sprVTmp0                // WARNING: the flip is what publishes this plan:
    sta sprVBank                //   nothing may be written to that bank after it
    rts

// ==========================================
//  sprVHookCode -- the frame hook
// ==========================================
//  Entered by hookRun's `jmp (fscVec)` with X = the event: 0 at the frame call,
//  then 1, 2, ... at each split. Returns with rts like any hook.
//  NMI CONTEXT: this code and the VIC, nothing else. It uses 2 stack bytes for
//  its call to sprVPublish, and 2 more if it chains.
//  It does nothing unless the displayed task is the one that built the schedule:
//  that is what makes a display hand-over safe without any kernel help.
sprVHookCode:
    stx sprVSeq
    lda $d012                   // the line this event actually ran on
    sta sprVTr,x
    ldy sprVOwner
    cpy kbFocus
    beq shOwner
    rts                         // not the displayed task: nothing to draw
shOwner:
    cpx #0
    bne shBand
    ldx sprVBank                // the bank the last complete plan went into
    stx sprVLatch               // ...is this picture's: no build may write it now
    lda sprVBiasTab,x
    sta sprVHk6                 // this frame's bias (same for both arrays)
    lda sprVLNB,x
    sta sprVHk8                 // ...and the plan's end, biased
    lda sprVLNSplit,x
    clc
    adc sprVHk6
    sta sprVHk7                 // ...and its band count, biased
    lda #0
    sta sprVMsk                 // no ninth-x bit set yet this frame: the commit
                                //   has just published $D010 = 0
shBand:
    //  Event k writes band k, whole, before the beam can reach its first
    //  sprite. Event 0 runs in the border at the end of the previous frame, so
    //  band 0 -- the top of the picture -- is published from the same plan, in
    //  the same context, as every band below it.
    ldx sprVSeq
    txa
    clc
    adc sprVHk6                 // the biased split index
    tax
    lda sprVLSFirst,x
    clc
    adc sprVHk6                 // a first-ENTRY index: biased the same way
    sta sprVHk0
    inx
    cpx sprVHk7
    bcs shLast
    lda sprVLSFirst,x           // the next band's first entry is this one's end
    clc
    adc sprVHk6
    jmp shEnd
shLast:
    lda sprVHk8                 // the last band runs to the end of the list
shEnd:
    sta sprVHk2
    jsr sprVPublish
    lda $d012                   // the line the publish finished on
    ldx sprVSeq
    sta sprVTr2,x
shPlan:
    lda sprVSeq
    clc
    adc sprVHk6
    tax
    inx                         // the next band
    cpx sprVHk7
    bcs shChain                 // no further band this frame
    lda sprVLSLine,x
    sta splitLineLo
    lda #0
    sta splitLineHi             // 0 = a split is asked for
shChain:
    lda sprVChain+1
    beq shOut
    ldx sprVSeq                 // the task's own hook sees the same event
    jmp (sprVChain)
shOut:
    rts


// ==========================================
//  sprVPublish -- write one split's sprites
// ==========================================
//  In:  sprVHk0 = the first entry, sprVHk2 = the end (exclusive)
//  Two passes because the destination index differs: colours and pointers are
//  indexed by the hardware slot ($D027+n, $07F8+n) while x and y are the slot's
//  register pair ($D000+2n, $D001+2n), and $D010 is one assembled byte.
//  Clobbers A, X, Y and the scratch bytes.
sprVPublish:
    lda sprVHk0
    sta sprVHk1
    lda #0
    sta sprVHk4                 // the enable mask this band turns on
    sta sprVHk5                 // no sprite of this band written late (yet)
spP1:
    lda sprVHk1
    cmp sprVHk2
    bcs spP2Start
    tay
    lda sprVLOrder,y            // the virtual sprite: the source index
    tax
    lda sprVLHw,y               // the hardware slot: the destination index
    tay
    lda sprVBits,y
    ora sprVHk4
    sta sprVHk4
    lda sprVCol,x
    sta $d027,y
    lda sprVSlot,x
    sta $07f8,y
    inc sprVHk1
    jmp spP1
spP2Start:
    lda sprVHk0
    sta sprVHk1
    lda #0
    sta sprVHk3                // the $D010 mask
spP2:
    lda sprVHk1
    cmp sprVHk2
    bcs spP2End
    tay
    lda sprVLOrder,y
    tax
    lda sprVLHw,y
    asl                         // 2 x the slot
    tay
    lda sprVXLo,x
    sta $d000,y
    lda sprVY,x
    sta $d001,y
    cmp $d012                   // has the beam reached this sprite already?
    bcs spP2OnTime              // y >= current line: written ahead of it
    lda #1
    sta sprVHk5                 // this band has a sprite written too late
    lda sprVY,x
    inc sprVMissLo
    bne spP2OnTime
    inc sprVMissHi
spP2OnTime:
    inc sprVChkLo
    bne spP2Counted
    inc sprVChkHi
spP2Counted:
    lda sprVXHi,x
    beq spP2Next
    tya
    lsr                         // back to the slot
    tay
    lda sprVBits,y
    ora sprVHk3
    sta sprVHk3
spP2Next:
    inc sprVHk1
    jmp spP2
spP2End:
    lda sprVHk4                 // the slots this band wrote
    eor #$ff
    and sprVMsk                 // forget their old ninth-x bits, keep everyone else's
    ora sprVHk3                 // and set the ones this band needs
    sta sprVMsk
    sta $d010                   // one assembled MSB byte: a slot reused lower down
                                //   cannot inherit the bit of the use above it
    lda sprVHk4                 // turn this band's slots on. The commit cleared
    ora $d015                   //   $D015 at line 0 (the shadow's own enable mask
    sta $d015                   //   is 0), so the bands alone decide what is drawn
    ldx sprVSeq
    lda sprVHk5
    sta sprVLate,x
    rts

.label sprmultEnd = *
