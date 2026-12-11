// ==========================================
//  GordonOS -- IRQ handler
// ==========================================
//
//  Entry point from hardware vector ($FFFE).
//  CIA #1 Timer A triggers this ~60 times/sec.
//
//  On entry the 6502 has already pushed
//  PCH, PCL, SR (hardware). We save the
//  remaining registers, ack the CIA, and
//  call the scheduler. When the scheduler
//  moves to another task it does not return
//  to this invocation -- it RTS's into the
//  NEXT task's irqRet below. When the task
//  stays it returns, and this invocation
//  resumes through irqResume.

irqHandler:
    cld                         // ensure BCD off for kernel math
    pha                         // save A
    txa
    pha                         // save X
    tya
    pha                         // save Y

    //  BRK comes through this vector too. Its pushed status has B set, which no
    //  hardware interrupt sets, so a task that executes $00 -- running into zeroed
    //  memory, or a deliberate panic -- is told apart here and killed (irqBrk),
    //  instead of being resumed past each BRK to keep running wild.
    tsx
    lda $0104,x                 // the status pushed on entry (Y, X, A are $0101-3)
    and #$10
    bne irqBrk

    // --- Dispatch. Two interrupt sources: VIC raster + CIA Timer A. ---
    //  $D019 bit 0 is the raster flag, cleared by WRITING a 1 to it; $DC0D is
    //  cleared by READING it. Each ack happens exactly once, and neither may be
    //  skipped -- a missing VIC ack means the interrupt re-fires forever and the
    //  machine locks up.
    //  WARNING: test bit 0, never the whole register: bits 4-6 of $D019 always
    //  read 1, so `lda $d019 / beq` is never taken, and every CIA tick would run
    //  the raster branch -- a second sprite commit and frame count 59 times a
    //  second, mid-frame.
    lda $d019
    and #$01
    beq irqNotVic               // not the raster: the CIA tick alone
    sta $d019                   // ack the raster flag (writes $01)
    lda gfxColorPending
    beq irqNoColor              // no colour change waiting: the common case
    jsr gfxColorApply
irqNoColor:
    jsr rasterCommit            // sprite state -> $D000-$D02E in vblank.
                                // Runs with I=1: no CLI, no kernel calls, no
                                // kernel ZP.

irqNotVic:
    lda $dc0d                   // ack CIA #1 Timer A
    and #$01                    // ONLY Timer A may reach the scheduler --
    beq irqResume               // a raster-only interrupt must not switch

    inc tickCount               // the clock kSidPlay sleeps against: one per jiffy

    jsr kbPoll                  // scan keyboard -> ring buffer

    // --- process sleep ticks: decrement SLEEPING tasks ---
    ldx #0
irqSleepLp:
    cpx totalTasks
    bcs irqSleepDone
    lda taskState,x
    cmp #TA_SLEEPING
    bne irqSleepNext
    dec taskSleepTicks,x
    bne irqSleepNext            // still sleeping
    lda #TA_ALIVE
    sta taskState,x             // wake up
irqSleepNext:
    inx
    bne irqSleepLp              // always branches (totalTasks <= MAX_TASKS=24)

irqSleepDone:
    //  RUN/STOP+RESTORE (nmiHandler, main.asm) names a task in breakReq; it is killed
    //  here, through the same sysKill a BRK uses, on a tick when it is the task
    //  running -- so a task that hangs in a loop is caught on its next turn. A request
    //  whose task has died meanwhile is dropped, so it cannot hit a later occupant.
    ldx breakReq
    bmi irqNoBreak              // $FF: nothing asked for
    lda taskState,x
    beq irqBreakDrop            // the task is gone already
    cpx curTask
    bne irqNoBreak              // not its turn: catch it when it runs
    lda #$ff
    sta breakReq
    jmp sysKill                 // X = curTask: the forcible teardown, never returns
irqBreakDrop:
    lda #$ff
    sta breakReq
irqNoBreak:
    jsr switchTask              // stay (returns) or move to the next task

// ==========================================
//  irqResume -- the task that was interrupted resumes
//  Reached two ways, both with the same epilogue: a raster-only interrupt, and
//  switchTask's RTS when it decides the running task stays. Entry pushed
//  PCH/PCL/SR (hardware) then A/X/Y (software), so irqRet unwinds it.
// ==========================================
irqResume:
    jmp irqRet

// ==========================================
//  irqRet -- all tasks resume here
//  The scheduler's RTS lands here after
//  restoring a task's stack. We pop the
//  saved registers and RTI into the task.
// ==========================================
irqRet:
    pla                         // -> Y
    tay
    pla                         // -> X
    tax
    pla                         // -> A
    rti                         // pop SR, PCL, PCH -> task

// ==========================================
//  irqBrk -- the running task executed BRK: record where, then kill it
//  X = the stack index from the entry test. The PC that BRK pushes is its own
//  address + 2. sysKill on curTask is the forcible teardown (surface, threads,
//  pages, semaphores) and ends in `jmp reschedule`, so this never returns: the
//  task's frame is abandoned with the rest of its stack. A hardware interrupt that
//  was pending as well stays asserted and is taken after the switch. crashSlot is
//  written last: it is what the shell polls (shCrashReport), and $FF means "none".
// ==========================================
irqBrk:
    sec
    lda $0105,x
    sbc #2
    sta crashPcLo
    lda $0106,x
    sbc #0
    sta crashPcHi
    lda curTask
    sta crashSlot
    tax                         // sysKill's target: the running task itself
    jmp sysKill
