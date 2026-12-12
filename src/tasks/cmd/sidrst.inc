// ==========================================
//  sidrst.inc -- zero all SID registers
// ==========================================
//  Clears $D400-$D418 (voice freq/pulse/control, ADSR, filter, volume) and, when a
//  dual play published one, the same 25 registers of the second chip.
//  $D419-$D41C are read-only (pots/OSC3/ENV3) -- not written.
//
//  The second chip's base comes from sidChip2Lo/Hi -- kSidPlay publishes it and
//  clears it when the play ends -- because this task holds none of the player's
//  state. The store's operand is patched for that pass and restored before exit.

.const sidrstBase = $d400

sidrst:
    lda #0
    sta sidrstRound
sidrstAgain:
    lda #0
    ldx #0
sidrstStore:
    sta sidrstBase,x            // absolute,X -- the operand is patched for chip 2 below
    inx
    cpx #25                     // $D400..$D418 = 25 writeable registers
    bcc sidrstStore
    lda sidrstRound
    bne sidrstDone
    lda sidChip2Hi              // $00 = a dual play published no second chip
    beq sidrstDone
    sta sidrstStore+2
    lda sidChip2Lo
    sta sidrstStore+1
    inc sidrstRound
    jmp sidrstAgain
sidrstDone:
    lda #0
    sta sidrstStore+1           // put $D400 back
    lda #$d4
    sta sidrstStore+2
    lda #SYS_EXIT               // exit syscall
    jsr syscall

sidrstRound: .byte 0
