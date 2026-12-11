// ==========================================
//  frame-timer.inc -- lock CIA #2 timer A to the frame (boot)
// ==========================================
//  The NMI frame service (nmi.inc) needs an interrupt on the same raster line every
//  frame that no `sei` can hold off. CIA #2 drives the NMI line, and its timer A
//  counts the CPU's own clock, so a timer whose period is exactly one frame and that
//  is started once on a known line keeps firing on that line for good.
//  The frame's length depends on the VIC: this measures the last raster line, then
//  picks the period, the line to fire on and the on-time limit for that standard:
//
//      standard      last line   cycles/frame   fires on   on time while the timer is
//      PAL               311    63 x 312 = 19,656   300       >= $4700 (<= ~1,480 late)
//      NTSC (6567R8)     262    65 x 263 = 17,095    13       >= $3D00 (<= ~1,480 late)
//      NTSC (6567R56A)   261    64 x 262 = 16,768    13       >= $3C00 (<= ~1,400 late)
//
//  The fire line opens the lines no screen shows (PAL 300-311 and 0-15, NTSC 13-40);
//  the on-time limit leaves the frame service time to finish before they end.
//  Appended to the kernel core's first part (syscall.inc), called once from init with
//  interrupts off. Clobbers A, X, Y.
frmTimerInit:
    lda #$7f
    sta $dd0d                   // no CIA #2 interrupt while it is set up
    lda $dd0d                   // acknowledge anything pending
    lda #0
    sta $dd0e                   // timer A stopped
    sta $dd0f                   // timer B (the splits) stopped
    //  The last line's low byte: wait while the line counts up; the first fall is the
    //  wrap to line 0 ($FF -> $00 at line 256 compares negative and keeps waiting).
ftLine:
    lda $d012
ftSame:
    cmp $d012
    beq ftSame
    bmi ftLine
    ldx #0                      // PAL: $37
    cmp #$20
    bcs ftStd
    inx                         // NTSC: $06
    cmp #$06
    beq ftStd
    inx                         // the first NTSC VIC: $05
ftStd:
    stx frmStandard
    lda ftLatchLo,x
    sta $dd04
    lda ftLatchHi,x
    sta $dd05                   // the period, less one (the timer counts through 0)
    lda ftOnTime,x
    sta frmOnTimeHi
    //  Start it on the fire line: low byte in $D012, bit 8 in $D011 bit 7.
ftWait:
    lda ftFireLo,x
ftWaitLo:
    cmp $d012
    bne ftWaitLo
    lda $d011
    eor ftFireHi,x
    bmi ftWait                  // the other line with that low byte
    lda #%00010001              // start, continuous, load the latch now
    sta $dd0e
    lda #$83
    sta $dd0d                   // NMI on every underflow of A, and of B (the splits)
    rts

ftLatchLo:  .byte <19655, <17094, <16767
ftLatchHi:  .byte >19655, >17094, >16767
ftFireLo:   .byte <300, 13, 13
ftFireHi:   .byte $80, 0, 0          // $D011 bit 7 = raster bit 8
ftOnTime:   .byte $47, $3d, $3c
frmStandard: .byte 0                 // 0 PAL, 1 NTSC, 2 the first NTSC VIC
//  For raster splits (frame-split.inc): the cycles per line, and T0, timer A's value at
//  the start of line 0 -- the period less the lines from the fire line round to line
//  0 (PAL 19,655 - 12 x 63; NTSC 17,094 + 13 x 65; the first NTSC VIC 16,767 + 13 x 64)
//  -- plus FT_SPLIT_LEAD lines less 40 cycles: the split's NMI, its dispatch and the
//  timer's phase in the fire line take about that long (measured in VICE), so the
//  hook starts at the beginning of the line it asked for, give or take the NMI's
//  wait for the current instruction and a bad line's stall (within a line).
.const FT_SPLIT_LEAD = 4
ftCycles:   .byte 63, 65, 64
ftT0Lo:     .byte <(19655 - 12*63 + FT_SPLIT_LEAD*63 - 40), <(17094 + 13*65 + FT_SPLIT_LEAD*65 - 40), <(16767 + 13*64 + FT_SPLIT_LEAD*64 - 40)
ftT0Hi:     .byte >(19655 - 12*63 + FT_SPLIT_LEAD*63 - 40), >(17094 + 13*65 + FT_SPLIT_LEAD*65 - 40), >(16767 + 13*64 + FT_SPLIT_LEAD*64 - 40)
.label frameTimerEnd = *
