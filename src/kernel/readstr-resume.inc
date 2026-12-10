// ==========================================
//  readstr-resume.inc -- the resident half of waiting for a line or a key
// ==========================================
//  The line editor itself (kReadString) is string.lib's. What stays resident:
//  - scanOrYield: kReadString and kWaitKey wait for a key through it, so a task
//    waiting at a prompt is parked instead of spinning through its time slice.
//  - zeroSwitchShadow: clears a slot's saved switch block whenever a task is spawned
//    or cold-restored into it (initTCB_ptr). The block carries kReadString's state,
//    including readStrLost ($400E, "the line was left unfinished"), so a half-typed
//    line can never outlive the task it belongs to.
//
//  Lives in the run after the boot task, below the pinned lib descriptors ($CD0C).

// --- scanOrYield -- the next key, or $FF after giving the CPU away once ---
//  Called by kReadString's loop (string.lib) and by waitKey. With a key waiting it returns
//  exactly what scanKeyboard returns; with none it yields first, so a task waiting
//  for input -- the shell at its prompt, above all -- leaves the machine to whatever
//  runs beside it instead of spinning through its own time slice. Both callers loop on $FF and reload
//  what they need, so the yield's clobbers do not matter to them.
//  Out: A = key, or $FF.  Clobbers A, X, Y.
//  While it is parked in the yield, taskKeyWait marks it: findNextAlive then does not
//  run it again until it can get a key (or everything else is idle too), so a waiting
//  task costs no task switches. The mark is cleared as soon as it runs again; the
//  caller's loop rescans, so a wake that finds nothing just parks it again.
scanOrYield:
    jsr scanKeyboard
    cmp #$ff
    bne soyRts                  // a key: return it as is
    ldx curTask
    inc taskKeyWait,x           // 0 -> 1: park (a key queued meanwhile still wakes it)
    lda #SYS_YIELD
    jsr syscall                 // nothing yet: let the other tasks run
    ldx curTask
    lda #0
    sta taskKeyWait,x           // running again: clear the mark
    lda #$ff
soyRts:
    rts

// --- zeroSwitchShadow -- clear slot X's saved switch block in the REU ---
//  Called from initTCB_ptr (spawn and cold restore). Uses the REU registers
//  directly, NOT kArg: the spawn path still needs its kArg arguments after this.
//  The C64 address is held fixed on zsZero, so KARG_BLOCK_LEN copies of one zero
//  byte go out. An immediate transfer is finished when the trigger store retires
//  (see NO STATUS POLL in scheduler.inc).
//  In:  X = slot.  Out: X preserved.  Clobbers A.
zeroSwitchShadow:
    txa
    asl
    asl
    asl
    asl                         // slot x 16: low byte, C = high-byte carry
    sta $df04
    lda #>REU_KARG_BASE
    adc #0
    sta $df05
    lda #0
    sta $df06                   // bank 0
    sta $df08                   // length hi
    lda #<zsZero
    sta $df02
    lda #>zsZero
    sta $df03
    lda #KARG_BLOCK_LEN
    sta $df07
    lda #$80
    sta $df0a                   // fix the C64 address: the same zero byte each time
    lda #$90
    sta $df01                   // C64 -> REU, immediate
    lda #0
    sta $df0a                   // leave increment mode, as the other transfers expect
    sta taskKeyWait,x           // a new or restarted task is not waiting for a key
    rts
zsZero:
    .byte 0                     // never written
.label readStrResumeEnd = *
