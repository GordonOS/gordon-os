// ==========================================
//  readstr-resume.inc -- a half-typed line survives losing the display
// ==========================================
//  kReadString returns an empty line when its task loses keyboard focus in the
//  middle of a line (rsLoop -> rsLostKeep), and the caller (the shell's prompt loop)
//  yields and calls it again with the same buffer. Without help, that call would
//  start a fresh line: the characters stay on screen but leave the buffer, so
//  finishing the word after switching back runs only the second half.
//
//  readStrLost (the last byte of the switch block, $400E) records "the line was
//  left unfinished". It is per-task for free: kArgDma saves and restores the whole
//  block on every switch. rsEnter, at the top of rsGo, resumes the line when the
//  flag is set AND the caller passes the same buffer; any other call starts fresh
//  and clears the flag. zeroSwitchShadow clears a slot's saved block whenever a
//  task is spawned or cold-restored into it (initTCB_ptr), so a flag can never
//  outlive the line it belongs to.
//
//  scanOrYield (below) is the other half of waiting for input well: kReadString and
//  kWaitKey wait for a key through it, so a task waiting at a prompt gives the CPU
//  away instead of spinning through its time slice.
//
//  Lives in the run after the boot task, below the pinned lib descriptors ($CD0C).

// --- scanOrYield -- the next key, or $FF after giving the CPU away once ---
//  Replaces `jsr kScanKeyboard` in rsLoop and `jsr scanKeyboard` in waitKey (same
//  3 bytes, so the pinned $E11A band does not move). With a key waiting it returns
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

// --- rsEnter -- replaces rsGo's `stx readStrMax` (same 3 bytes, via jsr) ---
//  In:  X = maxLen, kPtr = the caller's buffer (readString's contract)
//  Out: fresh line -> readStrMax = X, readStrLost = 0, returns into rsGo
//       resumed    -> readStrLost = 0, continues at rsLoop with the line as it was
//  Clobbers A
rsEnter:
    lda readStrLost
    beq rseFresh                // nothing left unfinished
    lda #0
    sta readStrLost             // consumed either way
    lda kPtr
    cmp readStrBuf
    bne rseFresh                // another buffer: a new line
    lda kPtr+1
    cmp readStrBuf+1
    bne rseFresh
    pla                         // resume: drop the return into rsGo, so rsLoop's
    pla                         //   eventual rts goes to kReadString's caller
    jmp rsLoop
rseFresh:
    lda #0
    sta readStrLost
    stx readStrMax              // the instruction rsGo had here
    rts

// --- rsLostKeep -- rsLoop's exit when the task loses focus mid-line ---
//  Marks the line unfinished, then returns empty exactly as before (Y = 0): the
//  caller yields and retries, and the retry with the same buffer resumes.
rsLostKeep:
    lda #1
    sta readStrLost
    ldy #0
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
