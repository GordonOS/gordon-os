// ==========================================
//  ovltest-ov1.inc -- overlay 1 of the "ovltest" command
// ==========================================
//  ovt1Main returns OVT_SIG1 the way overlay 0 returns its own. ovt1Nest calls a
//  resident routine that tries to enter overlay 2 while this one is on the stack, and
//  returns the error that entry got (it must be OV_ERR_BUSY).

ovt1Main:
    ldx #3
    lda #0
ovt1Sum:
    clc
    adc ovt1Tab,x
    dex
    bpl ovt1Sum
    jsr ovt1Mix
    jsr ovtResInc
    rts

ovt1Mix:
    eor #$01
    rts

ovt1Nest:
    jsr ovtTryEnter2            // resident: refused, returns the error in A
    rts                         // back into this overlay: it must still be the one here

ovt1Tab:
    .byte 10, 20, 30, 40
