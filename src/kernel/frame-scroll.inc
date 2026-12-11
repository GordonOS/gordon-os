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
//    * the frame hook: if its taskHookHi is not 0 and it is ALIVE, PAUSED or SLEEPING
//      (its code is resident), frameScroll jumps to taskHookLo/Hi through fscVec with
//      decimal mode off; the hook's rts returns to the NMI. Its contract is in
//      docs/kernel.md (Frame state).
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
    lda taskState,x             // X = the display owner (fscGo keeps X)
    beq fscRts                  // dead: its pages may be gone
    cmp #TA_SWAPPED
    bcs fscRts                  // swapped out: no code
    lda taskHookHi,x
    beq fscRts                  // no hook
    sta fscVec+1
    lda taskHookLo,x
    sta fscVec
    cld
    jmp (fscVec)                // the hook's rts returns to frameService's caller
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
.label frameScrollEnd = *
