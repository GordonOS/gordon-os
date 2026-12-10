// ==========================================
//  reuGo -- one REU transfer with a constant C64 address, length and command
// ==========================================
//  For the kernel's non-hot transfers (charAt, csrSyncTail, getTaskName,
//  initTCB_ptr, zeroSwitchShadow, reuFillC64's bounce write), so they need not
//  write every REU register inline. The caller sets what varies -- the REU
//  address and bank ($DF04-$DF06) and the address control ($DF0A) -- and puts
//  the constant part right after the call:
//
//      jsr reuGo
//      .word c64Address            // -> $DF02/$DF03
//      .word length                // -> $DF07/$DF08
//      .byte $90                   // the command -> $DF01 (C64->REU; $91 REU->C64)
//
//  and execution continues after those 5 bytes. Every command the kernel issues
//  is IMMEDIATE, so the transfer has finished when the trigger store retires
//  (see NO STATUS POLL in scheduler.inc): reuGo does not read $DF00.
//
//  Preserves X, Y and the caller's interrupt flag; clobbers A and tmpPtr.
//  tmpPtr is the IRQ's scratch pointer (keyboard.inc's blink); reuGo holds SEI
//  while it uses it, and no caller holds tmpPtr across the call.
//  WARNING: the inline bytes are data, not code -- a reader stepping through
//  must skip them, and a disassembler will show them as instructions.
reuGo:
    php                         // the caller's I flag
    sei
    stx rgX
    sty rgY
    tsx                         // $0101,x = P, $0102,x = ret lo, $0103,x = ret hi
    lda $0102,x                 // the return address is the jsr's last byte;
    sta tmpPtr                  //   the inline block follows it
    clc
    adc #5
    sta $0102,x                 // return past the 5 inline bytes
    lda $0103,x
    sta tmpPtr+1
    adc #0
    sta $0103,x
    ldy #1
    lda (tmpPtr),y              // C64 address lo
    sta $df02
    iny
    lda (tmpPtr),y              // C64 address hi
    sta $df03
    iny
    lda (tmpPtr),y              // length lo
    sta $df07
    iny
    lda (tmpPtr),y              // length hi
    sta $df08
    iny
    lda (tmpPtr),y              // the command: the transfer runs as this store retires
    sta $df01
    ldx rgX
    ldy rgY
    plp
    rts

rgX:    .byte 0
rgY:    .byte 0
