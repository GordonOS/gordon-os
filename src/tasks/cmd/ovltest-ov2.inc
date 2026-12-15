// ==========================================
//  ovltest-ov2.inc -- overlay 2 of the "ovltest" command
// ==========================================
//  The largest overlay: 40 address words that must all point at its own table (40
//  fixups, several fixup reads), and a body that runs past 256 bytes of the window,
//  so a fixup offset's high byte is non-zero. ovt2Main returns OVT_SIG2, or $EE if a
//  word is wrong; ovt2Abort leaves through the resident ovtAbort without returning.

.const OVT2_WORDS = 40

ovt2Main:
    ldx #(OVT2_WORDS - 1) * 2
ovt2Check:
    lda ovt2Words,x
    cmp #<ovt2Tab
    bne ovt2Wrong
    lda ovt2Words+1,x
    cmp #>ovt2Tab
    bne ovt2Wrong
    dex
    dex
    bpl ovt2Check
    jsr ovt2Far                 // past the first 256 bytes of the window
    ldx #3
    lda #0
ovt2Sum:
    clc
    adc ovt2Tab,x
    dex
    bpl ovt2Sum
    eor #$80
    jmp ovtResInc
ovt2Wrong:
    lda #$EE
    rts

ovt2Abort:
    jmp ovtAbort                // resident: resets the stack and the depth

ovt2Words:
    .for (var i = 0; i < OVT2_WORDS; i++) { .word ovt2Tab }
ovt2Tab:
    .byte 5, 6, 7, 8
    .fill 220, $EA              // padding: ovt2Far lands beyond offset 256
ovt2Far:
    lda ovt2FarByte             // an absolute reference past offset 256
    cmp #$5A
    bne ovt2FarBad
    rts
ovt2FarBad:
    pla                         // drop ovt2Main's return into this routine
    pla
    lda #$EE
    rts
ovt2FarByte:
    .byte $5A
