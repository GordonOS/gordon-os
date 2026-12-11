// ==========================================
//  frame-scroll.inc -- B2: the display owner's fine scroll, applied every frame
// ==========================================
//  A task that scrolls smoothly publishes the low bits of $D011 and $D016 it wants
//  and names itself the owner:
//      fineD011 bits 0-2 = Y fine scroll, bit 3 = 25 rows (RSEL; 0 = 24 rows)
//      fineD016 bits 0-2 = X fine scroll, bit 3 = 40 columns (CSEL; 0 = 38 columns)
//      fineOwner = its slot (SYS_GETTID); $FF = nobody
//  It writes the two values, then fineOwner; every byte is written whole, so no
//  lock is needed, and it may change the values every frame. frameScroll runs from
//  the NMI frame service (nmi.inc) in the frame's invisible lines: while the owner
//  is the display owner its bits go in, otherwise the standard ones (25 rows, 40
//  columns, Y scroll 3, X scroll 0) -- so a switch to another screen shows normal
//  borders at once, and a switch back restores the owner's within one frame.
//  The rest of each register is kept: $D011's display enable (the screen switch
//  blanks it while it moves the surfaces), bitmap and extended-colour bits, and
//  $D016's multicolour bit. Bit 7 of $D011 (the raster compare's bit 8) is written 0.
//  fineOwner is cleared when its slot is reused (clearKArgShadow) and at every boot
//  (frmTimerInit). Clobbers A, X, Y.
//  Assembled after the library names in main.asm's $FF7E block.
// --- published (src/tasks/kernel-data.inc): first, so their addresses do not move ---
fineOwner:  .byte $ff           // the slot whose fine scroll applies, $FF = nobody
fineD011:   .byte VIC_D011_BITMAP & $0F
fineD016:   .byte VIC_D016_HIRES & $0F
fscBits:    .byte 0
frameScroll:
    ldy #VIC_D011_BITMAP & $0F  // the standard low bits
    lda #VIC_D016_HIRES & $0F
    ldx fineOwner
    bmi fscGo                   // nobody scrolls
    cpx kbFocus
    bne fscGo                   // the owner is not displayed
    lda fineD011
    and #$0F
    tay
    lda fineD016
    and #$0F
fscGo:
    sta fscBits
    lda $d016
    and #$F0                    // keep multicolour (and the unused bits)
    ora fscBits
    sta $d016
    sty fscBits
    lda $d011
    and #$70                    // keep extended colour, bitmap and display enable
    ora fscBits
    sta $d011
    rts

.label frameScrollEnd = *
