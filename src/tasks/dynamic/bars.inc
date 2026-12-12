// ==========================================
//  bars.inc -- colour bars from raster splits
// ==========================================
//  The frame hook (taskHookLo/Hi) runs in the NMI with X = the event: 0 below the
//  picture once a frame, then 1, 2, ... at each split it asked for. At the frame
//  call it sets the colours for the top of the picture, moves the bars, and asks for
//  the first split; at each split it sets the next bar's colour and asks for the next
//  line, BR_BARS of them, BR_HEIGHT lines apart. Consecutive splits must be at least
//  8 lines apart to be timed (docs/kernel.md, Frame state), and each is asked for two
//  lines early. The last entry of the colour table is the
//  background below the bars.
//  A split's NMI starts within a few cycles of its line's start, but how many varies
//  (the current instruction, a bad line's stall), so a colour written as soon as the
//  hook runs would change part-way across the line, at a different place every frame:
//  a ragged, flickering edge. So each split is asked for two lines early (brLine - 2:
//  a bad line in the NMI's entry costs 40 cycles, which can carry a hook asked one
//  line early into the bar's own line), and the hook waits for $D012 to reach brLine
//  before writing: the write lands in the first cycles of the line, in the left border. In multicolour bitmap mode a 0 pixel is the background
//  ($D021), and nothing is drawn, so the whole picture shows it.
//  The hook keeps to the NMI's rules: VIC registers and this task's own bytes (no
//  zero page), a few cycles per event.

.const BR_BARS   = 17                    // splits a frame: 16 bars and the background
.const BR_HEIGHT = 10                    // lines a bar
.const BR_TOP    = 56                    // the highest the bars go
.const BR_SWING  = 32                    // ...and how far they move down
.assert "bars: brAsk multiplies by 10", BR_HEIGHT == 10, true
.assert "bars: the last split is on a line below 256", BR_TOP + BR_SWING - 1 + (BR_BARS - 1) * BR_HEIGHT < 256, true

bars:
    lda #1                       // mode 1: multicolour bitmap
    ldx #0;   stx kArg           // border: black
    stx kArg+1; stx kArg+2; stx kArg+3
    jsr kAllocScreen
    bcc brScreen
brIdle0:
    lda #SYS_YIELD
    jsr syscall                  // no screens: idle forever
    jmp brIdle0

brScreen:
    jsr kDisableCursor
    lda #SYS_GETTID
    jsr syscall
    sta BR_ME
    tax
    php
    sei
    txa
    pha
    jsr kBlinkReset
    pla
    tax
    jsr kSwitchView              // display it + take kbFocus
    plp
    ldx BR_ME
    lda #0
    sta taskHookHi,x             // no half-written address
    lda #<brHook
    sta taskHookLo,x
    lda #>brHook
    sta taskHookHi,x             // from the next displayed frame
brLoop:
    jsr kReadKey
    cmp #'q'
    beq brExit
    lda #SYS_YIELD
    jsr syscall
    jmp brLoop
brExit:
    lda #SYS_EXIT
    jsr syscall

// --- brHook -- the frame hook: X = the event (NMI context) ---
brHook:
    cpx #0
    bne brSplit
    //  The frame: black above the bars, and the bars' top line for this frame,
    //  bouncing between BR_TOP and BR_TOP + BR_SWING - 1.
    stx $d020                    // X = 0: black
    stx $d021
    stx brIdx
    inc brPhase
    lda brPhase
    and #(BR_SWING * 2) - 1
    cmp #BR_SWING
    bcc brDown
    eor #(BR_SWING * 2) - 1      // on the way back up
brDown:
    clc
    adc #BR_TOP
    sta brBase
    bne brAsk                    // always: brBase >= BR_TOP
brSplit:
    ldy brIdx
    lda brColours,y
    tax
    lda brLine
brWait:
    cmp $d012
    beq brPaint
    bcs brWait                   // the line before: wait for the bar's own
brPaint:
    stx $d021
    stx $d020
    inc brIdx
brAsk:
    lda brIdx
    cmp #BR_BARS
    bcs brDone                   // the last split was the background below
    asl
    sta brLine                   // x 2
    asl
    asl                          // x 8
    adc brLine                   // x 10 = BR_HEIGHT (C = 0: brIdx < 17)
    adc brBase                   // (C = 0: under 256)
    sta brLine                   // the bar's first line
    sbc #1                       // C = 0: two lines early (brBase >= BR_TOP, so no wrap)
    sta splitLineLo
    lda #0
    sta splitLineHi              // the next split
brDone:
    rts

brIdx:      .byte 0              // the next bar
brPhase:    .byte 0              // frames, for the bounce
brBase:     .byte 0              // this frame's top line
brLine:     .byte 0              // the next bar's first line
brColours:  .byte 9, 2, 8, 10, 15, 7, 1, 7, 15, 10, 8, 2, 9, 6, 14, 3, 0
.assert "bars: one colour per split", brColours + BR_BARS == * ? 1 : 0, 1
