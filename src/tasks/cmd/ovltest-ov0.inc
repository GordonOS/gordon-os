// ==========================================
//  ovltest-ov0.inc -- overlay 0 of the "ovltest" command
// ==========================================
//  Assembled at the window (tools/tasks.json "overlays"). Returns OVT_SIG0 in A from
//  its own table (absolute: fixups), its own subroutine (a fixup) and a resident
//  routine (a fixup).

ovt0Main:
    ldx #3
    lda #0
ovt0Sum:
    clc
    adc ovt0Tab,x
    dex
    bpl ovt0Sum
    jsr ovt0Mix
    jmp ovtResInc               // resident: A + 1, and its rts returns to the stub

ovt0Mix:
    eor #$40
    rts

ovt0Tab:
    .byte 1, 2, 3, 4
