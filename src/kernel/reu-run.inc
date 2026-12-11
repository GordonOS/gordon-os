// ==========================================
//  reu-run.inc -- reuRun: start a transfer whose registers are set, in pieces
// ==========================================
//  Appended to the kernel core's first part (syscall.inc), after frame-timer.inc.
//  In:  A = the command ($90 | direction: execute, immediate), rrLen = the length,
//       $DF02-$DF06 and $DF0A set. reuRunArg takes the length from kArg+3/kArg+4,
//       where reuToC64, reuFromC64 and reuFillReu keep it.
//  A transfer halts the CPU, and the NMI frame timer (nmi.inc) waits with it, so a
//  long one is split: the REU leaves both address registers just past the last
//  byte it moved (no autoload: bit 5 of the command is 0), so each further piece
//  is a length and a trigger. With an address fixed (the fills) the fixed side
//  simply stays fixed. An NMI between pieces touches no REU register. A length of
//  0 is 64 KB, as for a single transfer.
//  WARNING: A TASK SWITCH BETWEEN PIECES IS NOT SURVIVABLE YET. splitGate waits with
//  the addresses already advanced, and `sei` does not mask the CIA #2 NMI, so a tick
//  that switches tasks (and a screen change in it moves data) leaves $DF02-$DF0A
//  describing that other transfer; the next piece then moves the wrong bytes to the
//  wrong place. Fixing it means keeping the running addresses in kPtr/kArg (both
//  per-task) and re-establishing the registers per piece (docs/bugs.md #233).
//  Clobbers A only: the primitives' callers keep X and Y across a transfer.
//  Leaves the status unread (the callers' reuWait reads it).
reuRunArg:
    pha
    lda kArg+3
    sta rrLen
    lda kArg+4
    sta rrLen+1
    pla
reuRun:
    sta rrCmd
    tya
    pha                         // Y is the callers'
    ldy rrLen+1                 // Y counts the length's high byte down
rrLoop:
    cpy #>REU_CHUNK
    bcc rrLast                  // under one piece left
    bne rrPiece                 // more than one piece left
    lda rrLen
    beq rrLast                  // exactly one piece left: it is the last
rrPiece:
    lda #<REU_CHUNK
    sta $df07
    lda #>REU_CHUNK
    sta $df08
    jsr splitGate               // not across a raster split (frame-split.inc)
    lda rrCmd
    sta $df01                   // one piece; the CPU runs on when it has moved
    tya
    sec
    sbc #>REU_CHUNK
    tay
    bcs rrLoop                  // always: Y was at least one piece
rrLast:
    lda rrLen
    sta $df07
    sty $df08
    jsr splitGate
    lda rrCmd
    sta $df01
    pla
    tay
    rts
rrCmd:  .byte 0
rrLen:  .word 0
.label reuRunEnd = *
.assert "REU_CHUNK is whole pages", (REU_CHUNK & $FF) == 0 ? 1 : 0, 1
