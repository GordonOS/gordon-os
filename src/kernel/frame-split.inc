// ==========================================
//  frame-split.inc -- raster splits: the displayed task's frame hook, again mid-frame
// ==========================================
//  CIA #2 drives the NMI. Timer A is the frame timer (frame-timer.inc): it fires on
//  the same line every frame and runs the frame service (nmi.inc). Timer B is a
//  one-shot for splits. The displayed task's frame hook (frame-state.inc) is called
//  with X = the event: 0 from the frame service, then 1, 2, ... at each split. A
//  hook that wants another split this frame stores the line (0-255; NTSC 14-255) in
//  splitLineLo and 0 in splitLineHi, and splitArm starts timer B to fire at the
//  start of that line; splitArm puts splitLineHi back to $FF (none) as it reads it.
//  A line too close to time (closer than ~8 lines to the split that asks, or one a
//  delayed split has already passed) arms no timer: splitArm waits in this NMI for
//  the line before it and calls the hook with the next event there, so the hook
//  starts early in its line (a few dozen cycles later than a timer's), and a delayed
//  chain of splits catches up at once. Lines 256 and on end the frame's
//  chain; hooks ask for lines in order down the frame. A split's
//  register writes are the hook's business: one that changes a register changes it
//  back in a later split, or the frame call (X = 0) sets the frame's values.
//
//  The line becomes a timer B count through timer A, which counts the frame down
//  from the fire line: at the start of line L timer A reads T(L) = T0 - L x C (T0
//  and C, the cycles per line, per standard: ftT0Lo/Hi, ftCycles in
//  frame-timer.inc), so timer B's count is A_now - T0 + L x C.
//
//  While a split is armed, splitGate (frame-scroll.inc) holds back REU transfer
//  pieces that could overlap it: a transfer halts the CPU, and the NMI waits for it.
//  All of it runs in the NMI: no kernel calls, no zero page, no kArg, no REU
//  registers. In the chain tail (kernel.asm), after font-help.inc.

// --- hookRun -- the frame hook of slot X, if it is resident: A = the event ---
//  The hook runs with X = the event and decimal mode off; its rts returns to
//  hookRun's caller.
hookRun:
    sta splitEvent
    stx splitOwner
    lda taskState,x
    and #%00000011              // DEAD (0) and SWAPPED (4) give 0: no code to call
    beq hrOut
    lda taskHookHi,x
    beq hrOut                   // no hook
    sta fscVec+1
    lda taskHookLo,x
    sta fscVec
    ldx splitEvent
    cld
    jmp (fscVec)
hrOut:
    rts

// --- timerNmi -- nmiHandler's timer branch: A = $DD0D's timer bits (bit 0 A, bit 1 B) ---
timerNmi:
    lsr
    pha                         // bit 0 now: timer B
    bcc tnSplit
    jsr frameService            // colours, sprites, fine scroll, the hook (X = 0)
    jsr splitArm
tnSplit:
    pla
    lsr
    bcc hrOut                   // no split this time (hookRun's rts)
tnNext:                         // the next event (splitArm's near lines come here)
    ldx kbFocus
    cpx splitOwner
    bne saOut                   // another screen since the frame: its splits end
    lda splitEvent
    adc #0                      // C = 1 from the lsr: the next event
    jsr hookRun                 // ...then on into splitArm, below

// --- splitArm -- timer B for the line the hook asked for (splitLineLo), if any ---
//  WARNING: TIMER B MUST NOT RUN OUT BEFORE THIS NMI'S RTI. The NMI is taken on an
//  edge, and `sei` does not hold it off, so a count shorter than the way out
//  (54 cycles from the trigger to the rti, plus a bad line's 40 and the sprites'
//  19 the CPU can lose on the way) starts a second NMI on top of this one. During
//  a task switch-in the NMI runs on the 16 bytes stackDma parks SP in, and a
//  second frame there wraps onto $01FF: the incoming task's top of stack, its
//  saved PC among it. SA_MIN is the shortest count armed: a line nearer than that
//  (or reached) is waited for here, and its hook called from this NMI.
.const SA_MIN = 128
splitArm:
    lda splitLineHi
    bne saOut                   // nothing asked
    dec splitLineHi             // $FF, read once: the next hook asks afresh
    ldx frmStandard
    //  P = L x C: shift-and-add, the product's high byte in A, its low in saP
    lda splitLineLo
    sta saP
    lda #0
    ldy #8
    lsr saP
saMul:
    bcc saNoAdd
    clc
    adc ftCycles,x
saNoAdd:
    ror
    ror saP
    dey
    bne saMul
    sta saP+1
saRead:                         //  timer A, read consistently: high, low, high again
    ldy $dd05
    lda $dd04
    cpy $dd05
    bne saRead
    //  count = A_now - T0 + P
    sec
    sbc ftT0Lo,x
    sta saQ
    tya
    sbc ftT0Hi,x
    tay
    lda saQ
    clc
    adc saP
    tax
    tya
    adc saP+1
    bmi saNear                  // the line's timer would have run out already
    bne saArm                   // 256 cycles or more away
    cpx #SA_MIN
    bcs saArm
saNear:                         // reached, or too close for this NMI to end first:
    bit $d011                   //   no timer; the hook is called from here
    bmi saOut                   // line 256 and on: the chain ends for this frame
    ldx splitLineLo
    dex                         // the line before the one asked for: the way to
    cpx $d012                   //   the hook takes about a line, so it starts
    bcc tnNext                  //   early in the line it asked for
    beq tnNext
    bne saNear                  // always: not yet
saArm:
    stx $dd06
    sta $dd07
    lda #%00011001              // timer B: start, one-shot, load the latch now
    sta $dd0f
saOut:
    rts
.label frameSplitEnd = *
