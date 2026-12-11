// ==========================================
//  frame-scroll.inc -- the displayed task's frame state: fine scroll and frame hook
// ==========================================
//  Run every frame by the NMI frame service (nmi.inc), last, in the frame's invisible
//  lines, when the NMI is on time. Every task has its own frame state, published per
//  slot (frame-state.inc): taskFineD011/taskFineD016 and taskHookLo/taskHookHi. For
//  the display owner (kbFocus):
//    * the fine scroll: the low bits of its taskFineD011/taskFineD016 go into
//      $D011/$D016 (Y/X fine scroll, 25 rows / 40 columns); with no display owner the
//      standard ones (25 rows, 40 columns, Y scroll 3, X scroll 0). A task that never
//      writes them has the standard values (fineReset at spawn). The rest of each
//      register is kept ($D011's display enable, bitmap and extended-colour bits,
//      $D016's multicolour bit); $D011 bit 7 (the raster compare's bit 8) is written 0.
//    * the frame hook, through hookRun (frame-split.inc) with X = 0: called if its
//      taskHookHi is not 0 and it is ALIVE, PAUSED or SLEEPING (its code is
//      resident), with decimal mode off. Its contract is in docs/kernel.md (Frame
//      state).
//  The two masked merges read the register twice and take only the masked bits from
//  the first read: none of those bits changes between the reads. $D011 bit 7 may (the
//  raster line), so it is cleared after the merge.
//  In the run after readstr-resume.inc, below the pinned lib descriptors ($CD0C).
//  Clobbers A, X, Y.
frameScroll:
    ldy #VIC_D011_BITMAP & $0F  // the standard low bits
    lda #VIC_D016_HIRES & $0F
    ldx kbFocus
    bmi fscGo                   // nothing displayed
    ldy taskFineD011,x
    lda taskFineD016,x
    jsr fscGo
    lda #0                      // X = the display owner (fscGo keeps X), event 0
    jmp hookRun                 // its frame hook (frame-split.inc)
fscGo:                          // A = $D016 bits, Y = $D011 bits (low nibbles)
    eor $d016
    and #$0F
    eor $d016                   // A's low nibble over $D016's high one
    sta $d016
    tya
    eor $d011
    and #$0F
    eor $d011
    and #$7F                    // the raster compare stays on line 0-255
    sta $d011
fscRts:
    rts

// --- splitGate -- before an REU transfer piece: wait while a raster split is near ---
//  Timer B (frame-split.inc) runs only while a split is armed. Under 1,280 cycles to
//  go, a piece of up to 1 KB (~1,100 cycles across bad lines) could still be moving
//  when it fires, and the split's NMI would wait for it: the piece waits for the
//  split instead. Called by reuRun, and by reuToC64/reuFromC64 for transfers of 256
//  bytes and more: a shorter one holds the CPU for under 4 lines, and the many small
//  transfers a background task's drawing makes would each pay the call. Clobbers A.
splitGate:
    lda $dd0f
    lsr
    bcc sgOut                   // no split armed
    lda $dd07
    cmp #>1280
    bcc splitGate               // close: let it fire first
sgOut:
    rts
.label frameScrollEnd = *
