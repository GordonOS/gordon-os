// ==========================================
//  GordonOS -- Scheduler (context switch)
// ==========================================
//
//  All context switches use REU DMA (~256 cycles).
//  REU is required -- boot halts if not detected.
//
//  Stack images stored in REU at task x 256.
//  reschedule() skips save, used by exit/kill/yield.

// ==========================================
//  switchTask -- stay on the current task, or move to the next one
// ==========================================
//  The tick's ordinary case is a task that stays: nothing else can run, so
//  nothing it owns is read back before it is written again, and the save and the
//  restore are both wasted work (1,055 cycles a tick). The gate below decides that
//  before anything is touched, and simply returns. It only does so when the full
//  path would have changed nothing:
//    kbScreenReq = $FF      -- a pending screen switch is applied by kbScreenGate,
//                              which is on the full path only
//    curTask = kbFocus      -- a task sharing another task's surface is not the
//                              focus owner, and its cursor lives in the matrix
//                              tail that only the save half refreshes
//    curTask = sprLiveOwner -- i.e. kbFocus = sprLiveOwner, the test sprInstall
//                              opens with: otherwise it has a hand-over to do
//  When it does find another task, stNext carries it to svNoReq, which is where
//  the full path has just finished saving -- so the caller's own frame, and the
//  resume point sysYield relies on, are untouched. stFull is entered only by the
//  gate's refusals and clears stNext there, so a decision this path has made is
//  never mistaken for one that has not been made.
switchTask:
    lda kbScreenReq
    bpl stFull
    ldx curTask
    cpx kbFocus
    bne stFull
    cpx sprLiveOwner
    bne stFull
    dec taskSliceLeft,x
    bne stStay                  // slices left (priority > 1): keep running
    lda taskPriority,x
    sta taskSliceLeft,x
    stx stPrev
    jsr findNextAlive           // curTask = the next runnable (may be this one)
    lda curTask
    cmp stPrev
    beq stStay                  // nobody else: keep running
    sta stNext                  // someone else: the save half runs for stPrev
    lda stPrev
    sta curTask
    jmp stBody                  // past stFull: the decision must survive it
stStay:
    rts
stFull:
    lda #$ff
    sta stNext                  // this path decides for itself
stBody:
    tsx
    stx saveSP

    ldx curTask
    lda saveSP
    sta savedSP,x               // savedSP[curTask] = SP

    // save kernel ZP so scrollScreen/clearScreen survive preemption
    lda kPtr; sta taskKPtrLo,x
    lda kPtr+1; sta taskKPtrHi,x
    lda srcPtr; sta taskSrcPtrLo,x
    lda srcPtr+1; sta taskSrcPtrHi,x
    // save kArg/kResult to REU (8 bytes at $4000)
    lda #$90                    // C64->REU
    jsr kArgDma

    //  --- the pixel op does not cross a switch (gfxOp) ---
    //  It is kernel state that a drawing call reads, so it must not outlive the task
    //  that set it: left standing, the next task to draw would inherit a XOR from a
    //  preview that was interrupted mid-band. Clearing it IS the hand-over -- gfx.lib
    //  re-reads the byte for every pixel, and a task re-asserts its own op each time
    //  it draws -- so nothing needs saving per slot. Only a real switch reaches this
    //  point, so a band cut by a tick that leaves its task running keeps its op and
    //  XORs its tail correctly. A per-slot REU shadow would remove the residue a real
    //  switch leaves (a band cut in half by a preemption has its tail SET rather than
    //  XORed, so erasing it can flip a few pixels of the picture underneath), but a
    //  second 1-byte DMA is ~20 bytes at each of the two sites and the core's headroom
    //  is 15.
    lda #0
    sta gfxOp

    // save task-private data pointer (re-entrant task support)
    lda dataPtr; sta taskDataPtrLo,x
    lda dataPtr+1; sta taskDataPtrHi,x

    // --- save per-task ZP region via REU DMA (if declared) ---
    ldx curTask
    lda taskZpLen,x
    beq svZpDone
    lda #$90                       // C64->REU, immediate
    jsr zpDma
svZpDone:

    jsr saveStackReu
    // kReadString's state needs no copy here: it is in the switch block ($4008),
    // which kArgDma has already saved.

    // save per-task cursor to its screen's matrix tail (all-bitmap)
    ldx curTask
    lda screenAlloc,x
    bne svCurSave
    jmp svNoCurSave             // no surface (label out of branch range)
svCurSave:
    jsr surfDisplayed            // C=1 iff this task's surface is displayed
    bcs svSaveCurDisplayed
    // background surface -> col/row to slot tail (+$23e8)
    ldx curTask                  // surfDisplayed clobbered X
    lda #$90                     // C64->REU
    jsr curRowDma
    jmp svSaveCurOn
svSaveCurDisplayed:
    lda cursorCol; sta GFX_MATRIX_BASE + GFX_CURSOR_COL
    lda cursorRow; sta GFX_MATRIX_BASE + GFX_CURSOR_ROW
svSaveCurOn:
    ldx curTask                  // surfDisplayed clobbered X
    cpx kbFocus
    beq svSaveOnFocused          // focused: the framebuffer tail is this surface's own
    lda screenOwner,x
    bpl svNoCurSave              // sharer: the ON byte belongs to the surface's owner
    // cursorOn -> slot+$23ea (1 byte)
    lda #$90                     // C64->REU
    jsr curOnDma
    jmp svNoCurSave
svSaveOnFocused:
    lda cursorOn;  sta GFX_MATRIX_BASE + GFX_CURSOR_ON
svNoCurSave:
    //  --- a display change the keyboard asked for is applied HERE, not in kbPoll.
    //      kbPoll runs before switchTask in the same tick, and the switch writes kArg
    //      (fromTask) and swaps two surfaces through the kReu* calls, whose
    //      parameters ARE kArg -- applied there, those writes land in the middle of
    //      whatever the running task had in the block. Here the outgoing task's kArg
    //      is already saved above and the incoming task's is restored below, so
    //      nothing a task can see is touched. kbScreenGate returns to svNoReq when
    //      no key asked for anything, which is every tick but the F-key's. ---
    jmp kbScreenGate
svNoReq:
    //  the fast path may have chosen the next task already; if it did there is
    //  nothing left to decide -- the save half has run for the old one
    lda stNext
    bmi svDecide                // $ff: no decision pending, decide as before
    sta curTask
    lda #$ff
    sta stNext
    jmp svRestore
svDecide:

    // --- priority: stay on same task if slices remain ---
    ldx curTask
    dec taskSliceLeft,x
    bne svSameTask

    lda taskPriority,x
    sta taskSliceLeft,x
    jsr findNextAlive
    jmp svRestore

svSameTask:
    jmp svRestoreStack

svRestore:
    //  SPRITE HAND-OVER. The install must run on the restore path and NOWHERE
    //  before it: it clobbers kPtr and kArg, and this routine has just saved the
    //  outgoing task's copies and is about to load the incoming task's -- so the
    //  clobber is invisible. Called from the tick, and from every path that goes
    //  through here (yield, sleep, exit/kill), which is what makes a display
    //  change made inside an interrupt land without a task being involved.
    jsr sprInstall
    // kReadString's state comes back with the switch block (kArgDma, below).

    // restore per-task cursor from its screen's matrix tail (all-bitmap)
    ldx curTask
    lda screenAlloc,x
    bne svCurRest
    jmp svNoCurRest             // no surface (label out of branch range)
svCurRest:
    jsr surfDisplayed            // C=1 iff this task's surface is displayed
    bcs svRestCurDisplayed
    // background surface -> slot tail -> cursorState (col/row at +$23e8)
    ldx curTask                  // surfDisplayed clobbered X
    lda #$91                     // REU->C64
    jsr curRowDma
    jmp svRestCurOn
svRestCurDisplayed:
    lda GFX_MATRIX_BASE + GFX_CURSOR_COL; sta cursorCol
    lda GFX_MATRIX_BASE + GFX_CURSOR_ROW; sta cursorRow
svRestCurOn:
    ldx curTask                  // surfDisplayed clobbered X
    cpx kbFocus
    beq svRestOnFocused
    // slot+$23ea -> cursorOn (1 byte)
    lda #$91                     // REU->C64
    jsr curOnDma
    jmp svNoCurRest
svRestOnFocused:
    lda GFX_MATRIX_BASE + GFX_CURSOR_ON;  sta cursorOn
svNoCurRest:

    // --- restore per-task ZP region via REU DMA (if declared) ---
    ldx curTask
    lda taskZpLen,x
    beq svZpRestDone
    lda #$91                       // REU->C64, immediate
    jsr zpDma
svZpRestDone:
    // restore kernel ZP for this task
    lda taskKPtrLo,x; sta kPtr
    lda taskKPtrHi,x; sta kPtr+1
    lda taskSrcPtrLo,x; sta srcPtr
    lda taskSrcPtrHi,x; sta srcPtr+1
    // restore kArg/kResult from REU (8 bytes at $4000)
    lda #$91                    // REU->C64
    jsr kArgDma
    // restore task-private data pointer (re-entrant task support)
    lda taskDataPtrLo,x; sta dataPtr
    lda taskDataPtrHi,x; sta dataPtr+1
svRestoreStack:
    jmp restoreStack            // restoreStack's rts goes to irqRet, never returns here

//  The fast path's two bytes. stNext holds a slot from the decision until the save
//  half has finished, and stFull clears it, so no state from an earlier tick or
//  session can be read as a decision.
stPrev:     .byte 0
stNext:     .byte $ff

// ==========================================
//  stackDma -- DMA the USED portion of the task stack to/from its REU image
//  In:  Y = $90 (C64 -> REU, switch-away) or $91 (REU -> C64, switch-in)
//       saveSP = the SP to transfer from/to, curTask = the task
//  Out: $0100+saveSP..$01FF transferred to/from REU_STACK_BASE + task*256.
//
//  WARNING: this routine is entered by `jmp`, never by `jsr`, and it polls the
//  REU INLINE rather than calling reuWait. On the switch-in half the transfer
//  covers $0100+saveSP..$01FF -- the stack the CPU is standing on -- so a JSR
//  frame or a callee's return address there is overwritten by the incoming
//  image mid-flight. The exit is what makes it safe: SP is reset to the
//  RESTORED value first (`txs`) and only then does the `rts` pop, which is how
//  the switch-in half returns into the incoming task's context at all.
//  For the same reason the direction rides in Y and is moved to A only at the
//  trigger -- parking it on the stack would place it inside the copied range.
//  Clobbers A
// ==========================================
stackDma:
    lda #$00
    sta $df0a                   // address control: increment
    lda saveSP
    sta $df02                   // C64 low  = $0100 + saveSP
    lda #$01
    sta $df03                   // C64 high = $01
    ldx curTask                 // reload X (caller may have clobbered)
    //  The task's image is REU_STACK_BASE + task*256 (bank 0). The base is $0000
    //  (asserted in main.asm), so the low byte is saveSP and the high byte is the
    //  task number: no table and no carry.
    lda saveSP
    sta $df04                   // REU low  = saveSP
    txa
    sta $df05                   // REU high = task
    lda #0
    sta $df06                   // bank 0
    // length = $0100 - saveSP
    sec
    lda #$00
    sbc saveSP
    sta $df07                   // length lo
    lda #$01
    sbc #$00
    sta $df08                   // length hi (1 if saveSP=0, else 0)
    //  Switch-in: park SP at the bottom of the page first. Between the end of the
    //  transfer and the `txs` below, SP would still be the OLD task's, inside the
    //  image just restored, and an NMI there (nmi.inc: the frame timer, RESTORE)
    //  would push into the incoming task's live stack. Parked, its pushes land in
    //  $0108-$010F, below every task's stack and outside the transfer.
    cpy #$91
    bne sdGo
    ldx #SD_PARK_SP
    txs
sdGo:
    tya
    sta $df01
sdWait:
    lda $df00                   // inline, not reuWait -- see the warning above
    and #REU_ST_EOB
    beq sdWait
    cpy #$91                    // switch-in half: adopt the RESTORED SP now
    bne sdDone
    ldx saveSP
    txs
sdDone:
    rts

// ==========================================
//  NO STATUS POLL -- kArgDma, zpDma, curRowDma and curOnDma end at the trigger.
//  An immediate command (execute set, the $FF00 trigger off: $90/$91) starts the
//  transfer as the write to $DF01 completes, and the REU holds the CPU off the bus
//  until the last byte has moved, so the instruction after the store runs with the
//  transfer finished. A status read could only ever see end-of-block, and reuWait
//  cost 21 cycles a call for that. Three things make leaving $DF00 unread safe:
//  nothing enables REU interrupts ($DF09 is never written), so an unread status
//  cannot hold the IRQ line; no caller looks at A or the flags these return; and
//  no transfer here is a verify, so there is no fault bit to collect. The stale
//  end-of-block it leaves is harmless to every later poll (stackDma's included):
//  each of them follows its own trigger, which has finished by then too.
//  reuDma8 (syscall.inc) relies on the same behaviour for the glyph path.
// ==========================================

// ==========================================
//  kArgDma -- DMA the switch block ($4000-$400E: kArg/kResult + kReadString's
//  state, KARG_BLOCK_LEN bytes) for task X to/from its shadow
//  In:  A = $90 (C64 -> REU) or $91 (REU -> C64); X = task index
//  The shadow address is `REU_KARG_BASE + task x 16`: the base is page-aligned, so
//  four shifts ARE the low byte and the carry out of the fourth is the high byte's
//  increment (task < 32, asserted).
//  Clobbers A
// ==========================================
kArgDma:
    pha
    txa; asl; asl; asl; asl       // task x 16: low byte, C = high-byte carry
    sta $df04
    lda #>REU_KARG_BASE
    adc #0
    sta $df05
    lda #0; sta $df06
    lda #<kArg; sta $df02
    lda #>kArg; sta $df03
    lda #KARG_BLOCK_LEN; sta $df07
    lda #0; sta $df08; sta $df0a
    pla
    sta $df01                   // done when this store retires: see NO STATUS POLL
    rts

// ==========================================
//  zpDma -- DMA task X's declared ZP window to/from its REU shadow
//  In:  A = $90 (C64 -> REU) or $91 (REU -> C64); X = the task
//       taskZpLen[x] must be non-zero -- the caller owns that test, because a
//       zero window is the common case and the test is cheaper there
//  Clobbers A
// ==========================================
zpDma:
    pha
    lda taskZpBase,x; sta $df02    // C64 addr lo = ZP base
    lda #$00; sta $df03            // C64 addr hi (ZP is always $00xx)
    lda taskZpReuLo,x; sta $df04   // REU shadow addr lo
    lda taskZpReuHi,x; sta $df05   // REU shadow addr hi
    lda #$00; sta $df06            // REU bank 0
    lda taskZpLen,x; sta $df07     // length lo
    lda #$00; sta $df08            // length hi (max 240)
    lda #REU_CTRL_INC; sta $df0a   // increment mode
    pla
    sta $df01                   // done when this store retires: see NO STATUS POLL
    rts

// ==========================================
//  curRowDma -- the surface's cursor column/row (2B) to/from the slot tail
//  In:  A = $90 (C64 -> REU) or $91 (REU -> C64); X = curTask
//  The cursor belongs to the SURFACE, not the task, so it travels in the slot's
//  matrix tail (+$23E8) with the rest of the surface's own state.
//  Clobbers A
// ==========================================
curRowDma:
    pha
    lda taskGfxReuLo,x; clc; adc #<(GFX_SLOT_MATRIX + GFX_CURSOR_COL); sta $df04
    lda taskGfxReuHi,x; adc #>(GFX_SLOT_MATRIX + GFX_CURSOR_COL); sta $df05
    lda taskGfxReuBank,x; adc #0; sta $df06
    lda #<cursorState; sta $df02
    lda #>cursorState; sta $df03
    lda #2; sta $df07
    lda #0; sta $df08; sta $df0a
    pla
    sta $df01                   // done when this store retires: see NO STATUS POLL
    rts

// ==========================================
//  curOnDma -- the surface's cursorOn byte (1B) to/from the slot tail
//  In:  A = $90 (C64 -> REU) or $91 (REU -> C64); X = curTask
//  A SEPARATE transfer from the col/row pair, not a third byte on the end of
//  it, because the two run under different tests: cursorOn goes to the slot when
//  this task is not the focus owner, while col/row go there when the SURFACE is
//  not displayed. A task sharing another task's screen satisfies both
//  differently in the same switch. (The slot side IS contiguous -- $23E8/E9/EA
//  -- but the C64 side is not: cursorState is at $E11A and cursorOn at $E22C.)
//  Clobbers A
// ==========================================
curOnDma:
    pha
    lda taskGfxReuLo,x; clc; adc #<(GFX_SLOT_MATRIX + GFX_CURSOR_ON); sta $df04
    lda taskGfxReuHi,x; adc #>(GFX_SLOT_MATRIX + GFX_CURSOR_ON); sta $df05
    lda taskGfxReuBank,x; adc #0; sta $df06
    lda #<cursorOn; sta $df02
    lda #>cursorOn; sta $df03
    lda #1; sta $df07
    lda #0; sta $df08; sta $df0a
    pla
    sta $df01                   // done when this store retires: see NO STATUS POLL
    rts

// ==========================================
//  saveStackReu -- switch-away half of the stack transfer
// ==========================================
saveStackReu:
    ldy #$90                    // C64->REU, immediate
    jmp stackDma

// ==========================================
//  findNextAlive -- round-robin, skip DEAD
// ==========================================
//  A task parked in scanOrYield (taskKeyWait) is skipped unless it can get a key now
//  -- it owns the display and the ring holds one -- or RUN/STOP+RESTORE named it
//  (the tick kills a break target only while it runs). If nothing else can run, the
//  last parked task skipped is run anyway: it rescans and parks again, which is the
//  idle loop.
findNextAlive:
    lda #$ff
    sta fnaWaiter
    ldy #0
fnaLoop:
    inc curTask
    lda curTask
    cmp totalTasks
    bcc fnaChk
    lda #0
    sta curTask
fnaChk:
    ldx curTask
    lda taskState,x
    cmp #TA_ALIVE               // only schedule ALIVE tasks
    bne fnaNext
    lda taskKeyWait,x
    bne fnaParked
fnaGate:
    jsr childGate               // C=1: a thread child whose parent is not running
    bcs fnaNext
fnaDone:
    rts
fnaParked:
    stx fnaWaiter               // the idle fallback, if nothing else can run
    cpx breakReq
    beq fnaGate                 // RUN/STOP+RESTORE's target: let the tick catch it
    cpx kbFocus
    bne fnaNext                 // no key can reach it
    lda keybCount
    bne fnaGate                 // a key is waiting for it
fnaNext:
    iny
    cpy totalTasks
    bcc fnaLoop
    ldx fnaWaiter
    bmi fnaNone                 // nothing parked either
    stx curTask                 // everything is idle: run a parked task
    rts
fnaNone:
    // No alive tasks -- reboot GordonOS.
    //  Through warmBootReset, which drops the state a warm reboot must not carry
    //  over (every library, and the sprite intent) and then `jmp start` -- see
    //  kernel/warm-boot-reset.inc. A reboot that left a library loaded would leave
    //  its patched call entries pointing into pages the fresh bitmap calls free.
    jmp warmBootReset

// ==========================================
//  restoreStack -- read savedSP, then DMA REU -> $0100 + set SP
// ==========================================
restoreStack:
    ldx curTask
    lda savedSP,x
    sta saveSP
    // fall through to restoreStackReu

// ==========================================
//  restoreStackReu -- switch-in half: transfer, then run on the restored stack
// ==========================================
restoreStackReu:
    ldy #$91                    // REU->C64, immediate
    jmp stackDma                // entered without a frame -- see stackDma

// ==========================================
//  reschedule -- skip save, find next, restore ZP + stack
// ==========================================
reschedule:
    jsr findNextAlive
    jmp svRestore               // restore screen, ZP, dataPtr, stack -> irqRet
