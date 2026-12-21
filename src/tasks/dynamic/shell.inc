// ==========================================
//  GordonOS --  shell / Console task
// ==========================================
//  On startup: prints OS banner + " [x]"
//  where x is the task ID, then enters the REPL.
//  Block-cursor input with line buffer.
//  On RETURN, passes accumulated input to
//  processCommand for interpretation.
//
//  Re-entrant: all mutable state at (dataPtr),y offsets.
//  dataPtr ($F1-$F2) is saved/restored per-task by scheduler.

// --- Data buffer offsets (105 bytes total) ---
.const LINEBUF  = 0      // 80 bytes: line input buffer
.const BATERR   = 80     // 1 byte:  batch error flag (0=ok, 1=error)
.const PCSLOT   = 81     // 1 byte:  resolved task slot
.const DECBUF   = 82     // 5 bytes: decimal/hex conversion buffer
.const CMDBASE  = 87     // 2 bytes: cmds/messages block base (runtime)
.const CODEBASE = 89     // 2 bytes: own code base (runtime)
.const BATPOS   = 91     // 2 bytes: batch position within the file
.const BATSIZE  = 93     // 2 bytes: batch file size
.const BATOFF   = 95     // 2 bytes: batch file FS data offset
.const POOLID   = 97     // 1 byte:  pool listing -- owner task id
.const POOLPG   = 98     // 1 byte:  pool listing -- start page
.const POOLLEN  = 99     // 1 byte:  pool listing -- page count
.const POOLM    = 100    // 1 byte:  pool listing -- 0=task, 1=malloc, 2=lib
.const POOLRS   = 103    // 1 byte:  pool listing -- residency records already counted
.const BATOFF2  = 101    // 1 byte:  batch file FS data offset hi (24-bit)
.const BATHI    = 102    // 1 byte:  runbatch directory scan slot hi
.const PCFG     = 104    // 1 byte:  foreground .com child slot (pcFgSpawned/pcFgWait)
.const TSKNAME  = 105    // 2 bytes: target filename pointer, parked across rfSidBusy's FS calls
.const TSKREC   = 107    // 5 bytes: kReuOpen's file record (size + 24-bit base)
.const TSKHDR   = 112    // 12 bytes: the target's header, through the libMask hi byte
.const MSGREC   = 124    // 5 bytes: kReuOpen's record for `shell.msg` (shellMsgOpen)
.const MSGBUF   = 129    // 32 bytes: one message slot, read out of the file and
                         //   printed before the next one is read (printMsg)
//  The prompt line's history and completion (shWsInit &c. at the end of this file).
.const HISTSCAN = 161    // 1 byte:  which older line the prompt shows (0 = none)
.const HISTNEXT = 162    // 1 byte:  the ring's next entry to write (0-15)
.const HISTCNT  = 163    // 1 byte:  entries the ring holds (0-16)
.const HWSLOT   = 164    // 1 byte:  slot x 16 -- this slot's workspace mid byte
.const HWSBANK  = 165    // 1 byte:  ...and its bank
.const HSTART   = 166    // 1 byte:  the completed word's offset in LINEBUF
.const HTMPV    = 167    // 1 byte:  a count being worked off (cells left to blank)
.const HMATCHC  = 168    // 1 byte:  directory entries matching the word
.const HMATCHL  = 169    // 2 bytes: the one matching entry (lo, hi)
.const HDIRI    = 171    // 2 bytes: the directory entry being read (lo, hi)
.const POOLCUR  = 173    // 1 byte:  pool listing -- the page whose rows print this pass

//  The instance buffer must cover the whole offset block above. This is the
//  check that keeps SHELL_DATA_SIZE (shell.asm, emitted in the header) honest:
//  add an offset without enlarging the buffer and the build stops here.
.assert "shell: data size covers the offset block", SHELL_DATA_SIZE, POOLCUR + 1

//  pcPool's shared-record dedup packs one bit per residency record into the
//  single-byte POOLRS bitmask (pcPoolDynBit) -- MAX_RESIDENTS must stay <= 8
//  or the bitmask silently wraps and two records alias the same bit.
.assert "shell: MAX_RESIDENTS fits POOLRS's 1-byte bitmask", (MAX_RESIDENTS <= 8) ? 1 : 0, 1

.const CMD_COUNT     = 14     // internal command-table entries -- any
                              // other word falls through to the ".com"
                              // loader path (pcFgPs) via pcUnknown
// MAX_MALLOC_BLOCKS, MAX_LIBS, dyn flags: src/kernel/kernel-shared.inc /
// src/tasks/kernel-data.inc (imported globally)

// --- printRes(off) -- print resident text at cmdsBlock + off ---
//  Inline: one immediate offset and one call, 5 bytes, against 19 for the
//  cmdsBlock + offset sequence written at the site. Clobbers A, X, Y, kPtr, kArg
//  (kPrintString) -- the same as that sequence.
.macro printRes(off) {
    lda #(off - cmdsBlock)
    jsr shellRes
}

// --- printMsg(idx) -- print one message out of the REU file `shell.msg` ---
//  Inline: the message's S_* index (shell-msgs.inc) and one call. The text is not
//  in the task at all, so a message costs no code page. Clobbers A, X, Y, kPtr,
//  kArg..kArg+7 (kReuReadAt), so it must not be called while a kernel argument
//  block is live.
.macro printMsg(idx) {
    lda #idx
    jsr shellMsg
}

shell:
    // Runtime bases for the fixup-free string/dispatch tables -- set
    // FIRST so even the no-screen error path can print (printMsg
    // reads cmdsBase; the instance buffer is zeroed by spawnCore).
    ldy #CMDBASE
    lda #<cmdsBlock; sta (dataPtr),y
    iny
    lda #>cmdsBlock; sta (dataPtr),y
    ldy #CODEBASE
    lda #<shell; sta (dataPtr),y
    iny
    lda #>shell; sta (dataPtr),y
    // The printed text lives in the REU file `shell.msg`, not in this image:
    // resolve it NOW, because the no-screen error below is one of the messages
    // and nothing can report a missing file if the attempt is deferred.
    jsr shellMsgOpen
    // gettid first -- both the fresh-spawn and the restored path need it
    lda #SYS_GETTID; jsr syscall         // gettid -> A
    ldy #DECBUF
    sta (dataPtr),y             // save task ID for later
    tax
    lda screenAlloc,x
    beq shellAllocScreen
    jmp shellKeepScreen         // cold restart -- surface was preserved
shellAllocScreen:
    // surface colors (all-bitmap: kAllocScreen takes border/bg0/bg1/bg2 in kArg)
    lda #$0b; sta kArg           // border = dark grey (DEFAULT_BORDER_COLOR)
    lda #$00
    sta kArg+1                   // bg0 = black (DEFAULT_BG_COLOR)
    sta kArg+2                   // bg1 (unused for hires)
    sta kArg+3                   // bg2 (unused for hires)
    lda #0; jsr kAllocScreen     // hires-text surface
    bcc shellHasScreen
    // no screens available -- print error and halt this instance
    lda #$00; sta screenBase
    lda #$20; sta screenBase+1       // safe fallback for error print
    :printRes(msgNoScreen - cmdsBlock)
shellHalt:
    lda #SYS_YIELD; jsr syscall               // yield forever
    jmp shellHalt
shellHasScreen:
    // (the OS name/version banner is the built-in `ver` command)

    // Print task name + " [x]" (shared with the built-in `me` command)
    jsr pcMe

    // Switch to this screen
    ldy #DECBUF
    lda (dataPtr),y             // restore task ID
    tax
    jsr kSwitchView
    jsr kEnableCursor
    // Startup command -- "run shell <cmd>" delivers <cmd> into the line
    // buffer (KF_TAKES_ARGS); execute it once, then enter the prompt.
    ldy #LINEBUF
    lda (dataPtr),y
    beq shellMain
    jsr processCommand
    jmp shellMain
shellKeepScreen:
    // Restored instance -- its surface (and content) survived eviction
    // and the loader handed the display back. Don't allocate a new
    // surface and don't steal the view; startup args are gone (restore
    // re-zeroes the instance buffer), so land directly on the prompt.
    // The eviction froze the surface-tail cursor at the last scheduler
    // preemption -- mid-command (e.g. right after the typed "run basic"
    // line). Park it on a fresh row: the pre-eviction blank lines are
    // already on screen. Safe in background too (no scroll there).
    jsr kNewline
    jsr kEnableCursor
shellMain:
    jsr shWsInit                // this slot's REU workspace, for the history ring
    ldy #HISTSCAN
    lda #0
    sta (dataPtr),y             // no remembered line
shRead:
    // kPtr = dataPtr + LINEBUF (pointer to line buffer)
    lda #LINEBUF
    jsr scrPtr                  // kPtr = dataPtr + LINEBUF
    ldx #$80 + 79               // 80-char buffer, bit 7: the line-editor keys
    jsr kReadString             // Y = length, or C=1 and A = a request code
    bcs shRequest
    cpy #0
    bne shellHasInput
    lda #SYS_YIELD
    jsr syscall                 // yield if not focused / empty
    jmp shRead
shRequest:
    cmp #1
    bne shReqNot1
    jmp shPrev
shReqNot1:
    cmp #2
    bne shReqNot2
    jmp shNext
shReqNot2:
    cmp #4                      // RUN/STOP: the shell's line carries on (the call
    bne shReqComp               // with the same buffer resumes it)
    jmp shRead
shReqComp:
    jmp shCompl                 // 3: the left-arrow key
shellHasInput:
    jsr shHistPush              // keep it: up-arrow brings it back
    jsr kNewline
    jsr kNewline                // blank line before command output
    jsr processCommand
    jsr waitRelease
    jsr shCrashReport           // a task the kernel killed for a BRK, if any
    jmp shellMain

// --- shCrashReport -- "task N crashed at $XXXX", once, for the kernel's last BRK ---
//  irqBrk (irq.inc) kills a task that executes BRK and records its slot and the
//  address of the BRK in crashSlot/crashPcLo/crashPcHi; this prints it and clears it.
//  Run after each command, before the next prompt, so a foreground command that
//  crashes is reported at once and a background task's crash after the next command,
//  never into the middle of a half-typed line. Clobbers A, X, Y, kPtr.
shCrashReport:
    lda crashSlot
    cmp #$ff
    beq scrRts                  // nothing to report
    jsr shellMsgOpen            // the command just run may have been `compact`
    lda crashSlot
    pha                         // the slot
    lda crashPcHi
    pha
    lda crashPcLo
    pha
    lda #$ff
    sta crashSlot               // taken: a later crash is a new report
    :printMsg(S_CRASH_TASK)               // "task "
    lda #DECBUF
    jsr scrPtr
    tsx
    lda $0103,x                 // the slot (under PC hi, PC lo)
    jsr kByteToDec              // decimal at (kPtr), Y = length
    lda #0
    sta (kPtr),y
    jsr kPrintString
    :printMsg(S_CRASH_AT)                 // " crashed at $"
    lda #DECBUF+2
    jsr scrPtr
    pla                         // PC lo -> DECBUF+2,+3
    jsr kByteToHex
    lda #DECBUF
    jsr scrPtr
    pla                         // PC hi -> DECBUF+0,+1
    jsr kByteToHex
    lda #DECBUF
    jsr scrPtr
    ldy #4
    lda #0
    sta (kPtr),y
    jsr kPrintString
    pla                         // drop the slot
    jmp kNewline
scrRts:
    rts

// --- scrPtr -- kPtr = dataPtr + A (an instance-buffer offset). Clobbers A. ---
scrPtr:
    clc
    adc dataPtr
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    rts

// --- srcPtrAt -- srcPtr = dataPtr + A (scrPtr's twin for the source pointer) ---
//  Clobbers A.
srcPtrAt:
    clc
    adc dataPtr
    sta srcPtr
    lda dataPtr+1
    adc #0
    sta srcPtr+1
    rts

// --- processCommand -- interpret line at (dataPtr)+LINEBUF ---
processCommand:
    //  The record at MSGREC is a copy of `shell.msg`'s location, and `compact`
    //  moves file data: resolve it before anything this command prints.
    jsr shellMsgOpen
    ldy #LINEBUF
    lda (dataPtr),y
    bne pcNotEmpty
    jmp pcRts
pcNotEmpty:
    ldy #BATERR
    lda #0
    sta (dataPtr),y             // batch: clear error flag
    ldx #0
pcTry:
    cpx #CMD_COUNT
    bcs pcUnknown
    // kPtr = cmdsBase + cmdOffTab[x]. Command strings live in the
    // first 256 bytes of cmdsBlock, so offsets fit in one byte and
    // this loop is fixup-free.
    lda cmdOffTab,x
    clc
    ldy #CMDBASE
    adc (dataPtr),y
    sta kPtr
    lda #0
    iny
    adc (dataPtr),y
    sta kPtr+1
    jsr strCmp                 // clobbers A,Y only -- X survives
    bcs cmdFound
    inx
    bne pcTry
pcUnknown:
    // Not an internal command -- treat the first word as a "<word>.com"
    // command on the REU FS (pcFgPs loads + runs + waits). Blank or
    // space-only lines return silently (an empty word would become
    // ".com").
    ldy #0
    lda (dataPtr),y
    beq pcRts
    cmp #$20
    beq pcRts
    jmp pcFgPs
pcRts:
    rts
cmdFound:
    jmp cmdDispatch

// --- pcFgPs -- run the first word as an external .com command ---
//  Entry point for any non-internal command word (ps, kill, time, dir,
//  banner, user-saved .com files...). Null-terminates the word, copies
//  args to cmdArgsBuf, appends ".com", kDynLoads it, links taskParent
//  so the child can share our screen, waits for it to exit. Errors
//  reuse pcRun's rfErr dispatch.
pcFgPs:
    ldy #0
pcFgTerm:
    lda (dataPtr),y
    beq pcFgNoArgs             // end of line -- no args
    cmp #$20
    beq pcFgHasArgs
    iny
    cpy #12
    bcc pcFgTerm
pcFgNoArgs:
    tya
    sta kArg+4                 // word length -- a kArg scratch is fine HERE: the
                               // next section reads it before any call, so no
                               // yield, DMA or kernel call can intervene
    jmp pcFgArgsDone           // no args -- share the empty-args tail
pcFgHasArgs:
    tya
    sta kArg+4                 // word length (as above)
    lda #0
    sta (dataPtr),y            // null-terminate word
    iny                        // Y = first arg char
pcFgSkip:
    lda (dataPtr),y
    beq pcFgArgsDone
    cmp #$20
    bne pcFgCopy
    iny
    bne pcFgSkip
pcFgArgsDone:
    lda #0
    sta cmdArgsBuf             // empty args (none, or only spaces)
    jmp pcFgAppend
pcFgCopy:
    ldx #0
pcFgCopyLp:
    lda (dataPtr),y
    beq pcFgCopyDone
    sta cmdArgsBuf,x
    inx
    iny
    cpx #37
    bcc pcFgCopyLp
pcFgCopyDone:
    lda #0
    sta cmdArgsBuf,x
pcFgAppend:
    ldy kArg+4                 // word length
    lda #'.'
    sta (dataPtr),y
    iny
    lda #'c'
    sta (dataPtr),y
    iny
    lda #'o'
    sta (dataPtr),y
    iny
    lda #'m'
    sta (dataPtr),y
    iny
    lda #0
    sta (dataPtr),y
    iny
    lda #0
    sta (dataPtr),y            // empty args field -- stale tail must not
                               // be mistaken for args
    lda dataPtr; sta kPtr        // kPtr = lineBuf ("<name>.com")
    lda dataPtr+1; sta kPtr+1
    jsr kDynLoad
    bcc pcFgSpawned
    jmp rfErr                    // error -- reuse run's dispatch
pcFgSpawned:
    txa                          // A = child slot (kDynLoad returns it in X)
    ldy #PCFG
    sta (dataPtr),y              // per-instance: kArg is per-call scratch, so a
                                 // slot that has to survive to the next call
                                 // cannot live there
    lda #SYS_GETTID
    jsr syscall                  // gettid -> A = own slot; X = child (preserved)
    sta taskParent,x             // taskParent[child] = own slot
pcFgWait:
    ldy #PCFG
    lda (dataPtr),y
    tax                          // X = child slot
    lda taskState,x
    beq pcFgDone
    lda #SYS_YIELD
    jsr syscall                  // yield -- never tight-loop (Rule 1)
    jmp pcFgWait
pcFgDone:
    //  A .com that took the keyboard for input (format, a C task's _read) can
    //  have left the shared surface's cursor ON byte off: it became kbFocus
    //  with its own cursorOn, which is 0 for a task that never enabled one, and
    //  the switch-out persists that. The .tsk path restores the shell's cursor at
    //  pcRunOk; this is the same restore for a command.
    jsr kEnableCursor
    rts

pcHelp:
    :printMsg(S_HELP1)
    :printMsg(S_HELP2)
    :printMsg(S_HELP3)
    jsr kNewline
    jsr kNewline
    rts

// --- pcVer -- print the OS name + version (the startup banner) ---
pcVer:
    lda #<osName; sta kPtr
    lda #>osName; sta kPtr+1
    jsr kPrintString
    lda #$20; jsr kPrintChar   // space
    lda #<osVersion; sta kPtr
    lda #>osVersion; sta kPtr+1
    jsr kPrintString
    jsr kNewline
    jsr kNewline
    rts

// --- pcMe -- print own task name + id: "shell [x]" ---
//  The same line the shell prints on startup (shellHasScreen jsr's
//  here). Fetches a FRESH gettid -- DECBUF+0 is scratch that other
//  commands overwrite (decimal/hex conversions, runbatch lengths),
//  so it cannot be trusted after startup. Zero new fixups.
pcMe:
    lda #SYS_GETTID
    jsr syscall                  // gettid -> A (fresh, X preserved)
    ldy #DECBUF
    sta (dataPtr),y              // also refreshes startup's saved copy
    tax
    jsr kGetTaskName            // kPtr = task name (X preserved)
    jsr kPrintString
    lda #$20; jsr kPrintChar   // space
    lda #'['; jsr kPrintChar
    lda #DECBUF+1
    jsr scrPtr                  // kPtr = decBuf+1 (3 digits + null)
    ldy #DECBUF
    lda (dataPtr),y             // task ID -> A
    jsr kByteToDec              // decimal at (kPtr), Y=length
    lda #0
    sta (kPtr),y                // null-terminate for kPrintString
    jsr kPrintString
    lda #']'; jsr kPrintChar
    jsr kNewline
    jsr kNewline
    rts

// --- pcPrint -- echo the rest of the line (print <text>) ---
pcPrint:
    ldy #5                      // skip "print"
pcPrSkSp:
    lda (dataPtr),y
    beq pcPrNewl                // no argument -- just a blank line
    cmp #$20
    bne pcPrArg
    iny
    bne pcPrSkSp
pcPrArg:
    // kPtr = lineBuf + Y (argument start, printed verbatim)
    tya
    clc
    adc dataPtr
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    jsr kPrintString
pcPrNewl:
    jsr kNewline
    jsr kNewline
    rts

// --- pcView -- switch VIC to task's screen: view <id> ---
pcView:
    ldy #4
    lda (dataPtr),y; beq pcViewRts  // no arg -- silent no-op
    jsr parseIntArg; bcc pcViewGo2
    jmp pcViewBad
pcViewGo2:
    ldy #PCSLOT; lda (dataPtr),y; tax
    lda screenAlloc,x
    bne pcViewGo                // has a screen, proceed
    :printMsg(S_VIEW_NO_SCR)
    jsr kNewline; jsr kNewline
    rts
pcViewGo:
    :printMsg(S_VIEWING)
    lda #$20; jsr kPrintChar
    ldy #PCSLOT; lda (dataPtr),y; tax
    jsr kGetTaskName; jsr kPrintString
    jsr kNewline; jsr kNewline
    ldy #PCSLOT; lda (dataPtr),y; tax
    jsr kSwitchView             // switch display + transfer keyboard focus
pcViewRts:
    rts
pcViewBad:
    ldy #BATERR
    lda #1
    sta (dataPtr),y
    :printMsg(S_VIEW_BAD)
    jsr kNewline; jsr kNewline
    rts

// (pcApps + the known-task registry died with the static shell;
//  "run" is the former runf path.)

pcCls:
    jsr kClearScreen
    rts

pcExit:
    lda #SYS_EXIT
    jsr syscall
    // never returns

// --- parseDecimal -- parse decimal number from lineBuf+Y into pcSlot ---
//  Input:  Y = offset into lineBuf (after command word)
//  Output: pcSlot = parsed value (0-255), Y advanced past last digit
//          carry clear = success, carry set = no valid number
//  Clobbers: A, kArg, kArg+2
parseDecimal:
    // skip leading spaces
pdSkipSp:
    lda (dataPtr),y
    beq pdBad
    cmp #$20; bne pdFirst
    iny; bne pdSkipSp
pdFirst:
    sec; sbc #'0'; bcc pdBad
    cmp #10; bcs pdBad
    sty kArg+2                  // save lineBuf Y
    lda #0
    ldy #PCSLOT
    sta (dataPtr),y             // result = 0
    ldy kArg+2                  // restore lineBuf Y
pdLoop:
    lda (dataPtr),y
    beq pdDone
    cmp #$20; beq pdDone
    sec; sbc #'0'; bcc pdBad
    cmp #10; bcs pdBad
    sta kArg                    // save digit
    sty kArg+2                  // save lineBuf Y
    ldy #PCSLOT
    lda (dataPtr),y             // result
    asl; asl; clc; adc (dataPtr),y  // x5
    asl; clc; adc kArg          // x10 + digit
    sta (dataPtr),y
    ldy kArg+2                  // restore lineBuf Y
    iny
    bne pdLoop
pdDone:
    clc
    rts
pdBad:
    sec
    rts

// --- parseIntArg -- parse task ID arg, skip spaces, validate slot ---
//  Input:  Y = offset into lineBuf (after command word)
//  Output: X = task slot in pcSlot, carry clear = valid alive task
//          carry set + kArg+3 = error ($ff=not found, else bad)
//  Prints nothing -- caller handles errors.
parseIntArg:
    jsr parseDecimal
    bcc piaChk
    lda #$ff; sta kArg+3; sec; rts
piaChk:
    sty kArg+2                  // save lineBuf Y from parseDecimal
    ldy #PCSLOT; lda (dataPtr),y; tax
    ldy kArg+2                  // restore lineBuf Y
    cpx totalTasks; bcs piaBad
    lda taskState,x; beq piaBad
    clc; rts
piaBad:
    sec; rts

// --- strCmp -- compare (kPtr) with lineBuf, skip trailing space ---
//  Returns carry set if match, clear if not.
//  Clobbers: A, Y
strCmp:
    ldy #0
stLoop:
    lda (kPtr),y
    beq stCheckEnd
    cmp (dataPtr),y             // lineBuf at offset Y (LINEBUF=0)
    bne stFail
    iny
    bne stLoop
stCheckEnd:
    lda (dataPtr),y             // lineBuf at offset Y
    cmp #$20
    beq stOk
    cmp #0
    beq stOk
stFail:
    clc
    rts
stOk:
    sec
    rts

// --- cmdDispatch -- computed jump to the handler for command X ---
//  Input: X = command index (set by the dispatcher loop)
//  handler = codeBase + handlerOffTab[x] -- offsets are compile-time
//  constants, so this whole mechanism is fixup-free (one jmp in).
cmdDispatch:
    txa
    asl
    tax
    lda handlerOffTab,x
    sta kArg
    lda handlerOffTab+1,x
    sta kArg+1
    ldy #CODEBASE
    lda (dataPtr),y
    clc
    adc kArg
    sta kPtr
    iny
    lda (dataPtr),y
    adc kArg+1
    sta kPtr+1
    jmp (kPtr)                 // handler's RTS returns to the caller
                               // of processCommand
handlerOffTab:
    .word pcHelp - shell      // "help"
    .word pcCls - shell       // "cls"
    .word pcRun - shell       // "run"
    .word pcView - shell      // "view"
    .word pcExit - shell      // "exit"
    .word pcFsinfo - shell    // "fsinfo"
    .word pcPrint - shell     // "print"
    .word pcRunbatch - shell  // "runbatch"
    .word pcPool - shell      // "pool"
    .word pcVer - shell       // "ver"
    .word pcMe - shell        // "me"
    .word pcWait - shell      // "wait"
cmdOffTab:
    .byte cmdHelp - cmdsBlock
    .byte cmdCls - cmdsBlock
    .byte cmdRun - cmdsBlock
    .byte cmdView - cmdsBlock
    .byte cmdExit - cmdsBlock
    .byte cmdFsinfo - cmdsBlock
    .byte cmdPrint - cmdsBlock
    .byte cmdRunbatch - cmdsBlock
    .byte cmdPool - cmdsBlock
    .byte cmdVer - cmdsBlock
    .byte cmdMe - cmdsBlock
    .byte cmdWait - cmdsBlock

// --- pcWait -- print the prompt, wait for any keypress, then return ---
//  kReadKey returns 0 when no key is pending (or the shell doesn't own
//  keyboard focus), so the loop yields to the scheduler instead of
//  busy-spinning. shellMain's waitRelease absorbs the key-up afterwards.
pcWait:
    :printMsg(S_PRESS_KEY)
pcWaitLoop:
    jsr kReadKey
    bne pcWaitKey
    lda #SYS_YIELD
    jsr syscall                // yield -- never tight-loop
    jmp pcWaitLoop
pcWaitKey:
    jsr kNewline
    jsr kNewline
    rts

// --- pcFsinfo -- filesystem info ---
pcFsinfo:
    lda reuFsEnabled
    cmp #$A5
    beq pcfActive
    jmp pcfNoFs
pcfActive:
    // FS active -- print info
    :printMsg(S_FS_ACTIVE)
    // Print bank count (16-bit) as 4 hex digits
    lda #'$'; jsr kPrintChar
    lda #DECBUF
    jsr scrPtr                  // kPtr = dataPtr + DECBUF
    lda reuTotalBanks+1; jsr kByteToHex
    lda #DECBUF+2
    jsr scrPtr                  // kPtr = dataPtr + DECBUF+2
    lda reuTotalBanks; jsr kByteToHex
    lda #DECBUF
    jsr scrPtr                  // kPtr = dataPtr + DECBUF
    ldy #4
    lda #0; sta (kPtr),y
    jsr kPrintString
    // Print size
    :printMsg(S_SIZE)
    // Get size from slot 0: capacity - nextFreeOffset
    lda #LINEBUF
    jsr scrPtr                  // kPtr = dataPtr + LINEBUF
    lda #0; ldx #0; jsr kReuDirEntry   // slot 0 -> kArg+3/+4/+5 = nextFreeOffset
    bcs pcfDone                 // slot 0 unreadable (or filesys.lib failed --
                                //   that message is out already): report no size
                                //   rather than a figure built from leftovers
    // free = reuFsCapacity(3) - nextFreeOffset(3); build the 6 hex chars
    // (MSB first) in LINEBUF, then print once -- kPrintString clobbers kArg.
    sec
    lda reuFsCapacityLo; sbc kArg+3; sta kArg+3
    lda reuFsCapacityHi; sbc kArg+4; sta kArg+4
    lda reuFsCapacity2;  sbc kArg+5; sta kArg+5
    lda dataPtr; sta kPtr
    lda dataPtr+1; sta kPtr+1
    lda kArg+5; jsr kByteToHex           // +0,+1
    lda #2
    jsr scrPtr                  // kPtr = dataPtr + 2
    lda kArg+4; jsr kByteToHex           // +2,+3
    lda #4
    jsr scrPtr                  // kPtr = dataPtr + 4
    lda kArg+3; jsr kByteToHex           // +4,+5
    lda dataPtr; sta kPtr
    lda dataPtr+1; sta kPtr+1
    lda #0; ldy #6; sta (kPtr),y         // null at +6
    jsr kPrintString
pcfDone:
    jsr kNewline; jsr kNewline
    rts
pcfNoFs:
    :printRes(msgNoFs - cmdsBlock)
    jsr kNewline; jsr kNewline
    rts

// --- pcPool -- dynamic-loader memory pool status ---
pcPool:
    // Used/free are accumulated from the rows below (tasks, program-RAM,
    // malloc, libraries) into PCSLOT and printed at the BOTTOM, so the
    // totals always match the listing above them.
    // The rows print in page order: one pass per pool page (POOLCUR), each
    // running the four scans and printing only the rows that START on that
    // page. A row starts on exactly one page, so it prints -- and is counted
    // -- once; 115 passes over a few dozen table entries is nothing for a
    // command a person types.
    ldy #PCSLOT
    lda #0
    sta (dataPtr),y
    ldy #POOLRS
    sta (dataPtr),y
    // Header: "$base-$last, N pages" computed from POOL_BASE/POOL_LAST/POOL_PAGES
    lda #'$'; jsr kPrintChar
    lda #>POOL_BASE; jsr dyHex
    lda #<POOL_BASE; jsr dyHex
    lda #'-'; jsr kPrintChar
    lda #'$'; jsr kPrintChar
    lda #>POOL_LAST; jsr dyHex
    lda #<POOL_LAST; jsr dyHex
    lda #','; jsr kPrintChar
    lda #$20; jsr kPrintChar
    lda #POOL_PAGES
    jsr pcDecA
    :printMsg(S_POOL_PAGES)
    jsr kNewline
    jsr kNewline
    :printMsg(S_POOL_HDR2)
    jsr kNewline
    :printMsg(S_LIST_SEP)
    jsr kNewline
    jsr kNewline
    ldy #POOLCUR
    lda #0
    sta (dataPtr),y
pcPoolPage:
    // code regions (dyn tasks)
    ldx #0
pcPoolDynLp:
    cpx #MAX_DYN_TASKS
    bcs pcPoolDynDone
    lda dynTaskId,x
    cmp #$ff
    beq pcPoolDynNext
    lda dynTaskFlags,x
    and #DYN_FLAG_SWAPPED
    bne pcPoolDynNext           // swapped out -- no pool pages
    lda dynTaskId,x
    ldy #POOLID; sta (dataPtr),y
    txa
    pha                          // save dyn slot (pcRegLine clobbers X)
    lda dynTaskResidency,x
    cmp #$ff
    beq pcPoolDynSingle
    tax                          // X = residency index
    lda resStartPage,x
    ldy #POOLPG; sta (dataPtr),y
    jsr pcPoolIsCur
    bne pcPoolDynSkip            // starts on another page: a later pass
    lda resPageCount,x
    ldy #POOLLEN; sta (dataPtr),y
    // Shared reentrant code: count the pages once per residency record.
    // Bit = 1 << resIdx marks the record in POOLRS; extra instances add 0.
    ldy #1
pcPoolDynBit:
    dex
    bmi pcPoolDynBitOk
    tya
    asl
    tay
    jmp pcPoolDynBit
pcPoolDynBitOk:
    tya                          // A = bit mask
    pha                          // save it across the test
    ldy #POOLRS
    and (dataPtr),y
    bne pcPoolDynSeen            // already counted -> 0 pages
    pla                          // A = bit mask
    ldy #POOLRS
    ora (dataPtr),y
    sta (dataPtr),y              // mark this residency counted
    jmp pcPoolDynRow
pcPoolDynSeen:
    pla                          // discard bit mask
    ldy #POOLLEN
    lda #0
    sta (dataPtr),y              // shared pages already counted -- show 0
    jmp pcPoolDynRow
pcPoolDynSingle:
    lda dynTaskStartPage,x       // X still = dyn slot
    ldy #POOLPG; sta (dataPtr),y
    jsr pcPoolIsCur
    bne pcPoolDynSkip            // starts on another page: a later pass
    lda dynTaskPageCount,x
    ldy #POOLLEN; sta (dataPtr),y
pcPoolDynRow:
    ldy #POOLM; lda #0; sta (dataPtr),y
    jsr pcPoolAdd
    jsr pcRegLine
pcPoolDynSkip:
    pla
    tax                          // restore dyn slot
pcPoolDynNext:
    inx
    jmp pcPoolDynLp              // the cpx at the top ends the loop
pcPoolDynDone:
    // program-RAM blocks (KF_MALLOC_RAM) -- one per dyn slot
    ldx #0
pcPoolRamLp:
    cpx #MAX_DYN_TASKS
    bcs pcPoolRamDone
    lda dynTaskId,x
    cmp #$ff
    beq pcPoolRamNext
    lda dynTaskRamPages,x
    beq pcPoolRamNext
    lda dynTaskRamStartPage,x
    cmp #$ff
    beq pcPoolRamNext           // swapped out -- no pool pages
    lda dynTaskId,x
    ldy #POOLID; sta (dataPtr),y
    lda dynTaskRamStartPage,x
    ldy #POOLPG; sta (dataPtr),y
    jsr pcPoolIsCur
    bne pcPoolRamNext
    lda dynTaskRamPages,x
    ldy #POOLLEN; sta (dataPtr),y
    ldy #POOLM; lda #1; sta (dataPtr),y
    jsr pcPoolAdd
    txa
    pha                          // save dyn slot (pcRegLine clobbers X)
    jsr pcRegLine
    pla
    tax
pcPoolRamNext:
    inx
    bne pcPoolRamLp
pcPoolRamDone:
    // malloc regions
    ldx #0
pcPoolMallocLp:
    cpx #MAX_MALLOC_BLOCKS
    bcs pcPoolLibLp
    lda mallocOwner,x
    cmp #$ff
    beq pcPoolMallocNext
    lda mallocSwapped,x
    bne pcPoolMallocNext        // swapped out -- no pool pages
    lda mallocOwner,x
    ldy #POOLID; sta (dataPtr),y
    lda mallocStartPage,x
    ldy #POOLPG; sta (dataPtr),y
    jsr pcPoolIsCur
    bne pcPoolMallocNext
    lda mallocPages,x
    ldy #POOLLEN; sta (dataPtr),y
    ldy #POOLM; lda #1; sta (dataPtr),y
    jsr pcPoolAdd
    txa
    pha                          // save malloc slot (pcRegLine clobbers X)
    jsr pcRegLine
    pla
    tax
pcPoolMallocNext:
    inx
    bne pcPoolMallocLp
    // libraries (dynamic kernel libraries)
pcPoolLibLp:
    ldx #0
pcPoolLibScan:
    cpx #MAX_LIBS
    bcs pcPoolPageNext
    lda libStartPage,x
    cmp #$ff
    beq pcPoolLibNext           // not loaded
    txa
    ldy #POOLID; sta (dataPtr),y   // POOLID = lib id
    lda libStartPage,x
    ldy #POOLPG; sta (dataPtr),y
    jsr pcPoolIsCur
    bne pcPoolLibNext
    lda libPages,x
    ldy #POOLLEN; sta (dataPtr),y
    ldy #POOLM; lda #2; sta (dataPtr),y   // type 2 = lib
    jsr pcPoolAdd
    txa
    pha                          // save lib id (pcRegLib clobbers X)
    jsr pcRegLib
    pla
    tax
pcPoolLibNext:
    inx
    bne pcPoolLibScan
pcPoolPageNext:
    ldy #POOLCUR
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    cmp #POOL_PAGES
    bcs pcPoolDone
    jmp pcPoolPage
pcPoolDone:
    // bottom totals -- accumulated from the rows above
    jsr kNewline
    jsr kNewline
    ldy #PCSLOT
    lda (dataPtr),y
    jsr pcDecA
    :printMsg(S_POOL_USED)
    ldy #PCSLOT
    lda (dataPtr),y
    sta kArg+6
    lda #POOL_PAGES
    sec
    sbc kArg+6
    jsr pcDecA
    :printMsg(S_POOL_FREE)
    jsr kNewline
    jsr kNewline
    rts

// --- pcPoolIsCur -- Z=1 when the row's start page (POOLPG) is this pass's ---
//  POOLCUR: the row prints in this pass. Clobbers A, Y; X is kept.
pcPoolIsCur:
    ldy #POOLPG
    lda (dataPtr),y
    ldy #POOLCUR
    cmp (dataPtr),y
    rts

// --- pcPoolAdd -- accumulate the row's page count (POOLLEN) into PCSLOT ---
//  Clobbers A, Y.
pcPoolAdd:
    ldy #POOLLEN
    lda (dataPtr),y
    ldy #PCSLOT
    clc
    adc (dataPtr),y
    sta (dataPtr),y
    rts

// --- pcRegLine -- print one pool region row: "pg len type   owner (id)" ---
//  POOLPG = start page, POOLLEN = page count, POOLID = owner task id,
//  POOLM = 0 (task) / 1 (malloc). Clobbers A, X, Y, kPtr.
pcRegLine:
    ldy #POOLPG
    lda (dataPtr),y
    jsr pcDec3Z                 // pg (zero-padded 3 -- see pcDec3Z)
    lda #$20; jsr kPrintChar
    ldy #POOLLEN
    lda (dataPtr),y
    jsr pcDec3                  // len (right-aligned 3)
    lda #$20; jsr kPrintChar
    ldy #POOLM
    lda (dataPtr),y
    bne pcRegMalloc
    :printMsg(S_POOL_TASK)             // "task   "
    jmp pcRegName
pcRegMalloc:
    :printMsg(S_POOL_MALLOC)           // "malloc "
pcRegName:
    ldy #POOLID
    lda (dataPtr),y
    tax
    jsr kGetTaskName            // kPtr = name ptr (X preserved)
    lda kPtr
    ora kPtr+1
    beq pcRegParen              // null name -- just "(id)"
    jsr kPrintString
pcRegParen:
    lda #$20; jsr kPrintChar
    lda #'('; jsr kPrintChar
    ldy #POOLID
    lda (dataPtr),y
    jsr pcDecA                  // id (no padding)
    lda #')'; jsr kPrintChar
    jsr kNewline
    rts

// --- pcRegLib -- print one library row: "pg len lib   <name> (ref N)" ---
//  POOLPG/POOLLEN/POOLID as usual; POOLID = lib id (NOT a task slot).
//  Clobbers A, X, Y, kPtr.
pcRegLib:
    ldy #POOLPG
    lda (dataPtr),y
    jsr pcDec3Z                 // pg (zero-padded 3 -- see pcDec3Z)
    lda #$20; jsr kPrintChar
    ldy #POOLLEN
    lda (dataPtr),y
    jsr pcDec3                  // len (right-aligned 3)
    lda #$20; jsr kPrintChar
    :printMsg(S_POOL_LIB)              // "lib    "
    ldy #POOLID
    lda (dataPtr),y
    tax                         // X = lib id
    lda libNameLo,x; sta kPtr
    lda libNameHi,x; sta kPtr+1
    ldy #POOLPG
    lda #0
    sta (dataPtr),y             // POOLPG = name index (pg display done)
pcRegLibName:
    ldy #POOLPG
    lda (dataPtr),y             // index
    tay
    lda (kPtr),y                // name char
    beq pcRegLibNameDone        // null -> done
    cmp #'.'                    // '.' -> strip the ".lib" extension
    beq pcRegLibNameDone
    jsr kPrintChar              // clobbers A/X/Y/kPtr
    ldy #POOLID
    lda (dataPtr),y             // lib id
    tax
    lda libNameLo,x; sta kPtr   // re-point kPtr
    lda libNameHi,x; sta kPtr+1
    ldy #POOLPG
    lda (dataPtr),y             // index
    clc; adc #1
    sta (dataPtr),y             // index++
    jmp pcRegLibName
pcRegLibNameDone:
    lda #$20; jsr kPrintChar
    lda #'('; jsr kPrintChar
    lda #'r'; jsr kPrintChar
    lda #'e'; jsr kPrintChar
    lda #'f'; jsr kPrintChar
    lda #$20; jsr kPrintChar
    ldy #POOLID
    lda (dataPtr),y
    tax
    lda libRefCount,x
    jsr pcDecA                  // refcount (no padding)
    lda #')'; jsr kPrintChar
    jsr kNewline
    rts

// --- pcDecA -- print A as decimal (no padding) ---
//  Clobbers A, X, Y, kPtr.
pcDecA:
    pha
    lda #DECBUF
    jsr scrPtr                  // kPtr = dataPtr + DECBUF
    pla
    jsr kByteToDec              // Y = length
    lda #0; sta (kPtr),y
    jsr kPrintString
    rts

// --- pcDec3Z -- print A as decimal, ZERO-padded to 3 chars (pool `pg`) ---
//  A page number is 0-108, so a space-padded 2-char field would print three
//  digits from 100 up and push the rest of the row -- and the `owner` header
//  above it -- one column to the right. A fixed-width zero-padded field keeps
//  every row and the header aligned whatever the pages are.
//  Clobbers A, X, Y, kPtr (via pcDecA).
pcDec3Z:
    cmp #100
    bcs pcDecA                  // 3 digits -- nothing to pad
    pha
    lda #'0'; jsr kPrintChar
    pla
    cmp #10
    bcs pcDecA                  // 2 digits -- one pad
    pha
    lda #'0'; jsr kPrintChar
    pla
    jmp pcDecA

// --- pcDec3 -- print A as decimal, space-padded to 3 chars ---
pcDec3:
    cmp #100
    bcs pcDec3Go
    pha
    lda #$20; jsr kPrintChar
    pla
    cmp #10
    bcs pcDec3Go
    pha
    lda #$20; jsr kPrintChar
    pla
pcDec3Go:
    jmp pcDecA

// --- pcSkipSpaces helper ---
pcSkipSpaces:
    lda (dataPtr),y; beq pcSkSpEnd
    cmp #$20; bne pcSkSpDone
    iny; bne pcSkipSpaces
pcSkSpDone:
    clc; rts
pcSkSpEnd:
    sec; rts

// --- pcSkipSpaces2: like pcSkipSpaces but reuses the same logic ---
pcSkipSpaces2:
    lda (dataPtr),y; beq pcSkSp2End
    cmp #$20; bne pcSkSp2Done
    iny; bne pcSkipSpaces2
pcSkSp2Done:
    clc; rts
pcSkSp2End:
    sec; rts

// --- pcRun -- run <name> [args]: load + spawn task from REU FS ---
//  The name gets ".tsk" appended; args (if any) are moved to sit right
//  after the filename's NUL -- the loader copies them into the new task's
//  instance buffer for KF_TAKES_ARGS binaries (e.g. "run shell ps").
pcRun:
    lda #0
    sta kArg+2                  // default: no RAM pages (loader errors for KF_MALLOC_RAM)
    ldy #3                      // skip "run"
pcRunSkSp:
    lda (dataPtr),y
    bne rfChkSp
    jmp pcRunBad               // end of line -> no filename (branch too far)
rfChkSp:
    cmp #$20
    bne pcRunName
    iny
    bne pcRunSkSp
pcRunName:
    sty kArg+6                  // filename offset (kDynLoad clobbers kArg anyway)
    tya                         // kPtr = lineBuf + filename offset
    clc
    adc dataPtr
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    // scan the name: '.' -> refuse, space -> args follow, NUL -> no args
    ldy #0
rfEndScan:
    lda (kPtr),y
    beq rfAppend                // end of line -> no args
    cmp #'.'
    bne rfExtOk
    jmp rfBadExt                // explicit extension -> refuse (too far to branch)
rfExtOk:
    cmp #$20
    beq rfHasArgs               // space -> args follow
    iny
    cpy #11                     // scan the full 11-byte FS name
    bcc rfEndScan
rfAppend:                       // no args -- append ".tsk\0"
    lda #'.'
    sta (kPtr),y
    iny
    lda #'t'
    sta (kPtr),y
    iny
    lda #'s'
    sta (kPtr),y
    iny
    lda #'k'
    sta (kPtr),y
    iny
    lda #0
    sta (kPtr),y
    iny
    lda #0
    sta (kPtr),y                // empty args field -- stale lineBuf tail
                                // must not be mistaken for args
    jmp rfLoad
rfHasArgs:
    // Y = name length; args run from Y+1 to the line's NUL. Shift them
    // right 4 bytes so ".tsk\0" fits between name and args.
    sty kArg+7                  // name length
    lda kPtr
    clc
    adc kArg+7
    adc #1
    sta srcPtr                  // srcPtr = args start (kPtr + nameLen + 1)
    lda kPtr+1
    adc #0
    sta srcPtr+1
    iny                         // Y = index of the first args byte
rfArgsEnd:
    lda (kPtr),y
    beq rfShift                 // Y = index of the line's NUL
    iny
    bne rfArgsEnd
rfShift:
    tya
    sec
    sbc kArg+7
    tay                         // Y = bytes to move (args + terminator)
    lda srcPtr
    clc
    adc #4
    sta kPtr                    // kPtr = dest = args start + 4
    lda srcPtr+1
    adc #0
    sta kPtr+1
rfShiftLp:
    dey
    lda (srcPtr),y
    sta (kPtr),y
    tya
    bne rfShiftLp
    // insert ".tsk\0" at the name end (srcPtr - 1)
    lda srcPtr
    sec
    sbc #1
    sta srcPtr
    bcs rfInsExt
    dec srcPtr+1
rfInsExt:
    ldy #0
    lda #'.'; sta (srcPtr),y
    iny
    lda #'t'; sta (srcPtr),y
    iny
    lda #'s'; sta (srcPtr),y
    iny
    lda #'k'; sta (srcPtr),y
    iny
    lda #0; sta (srcPtr),y
    // reconstruct kPtr = filename (dataPtr + saved offset)
    lda dataPtr
    clc
    adc kArg+6
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    // parse an optional leading page count from the args (KF_MALLOC_RAM)
    lda kArg+6
    clc
    adc kArg+7
    adc #5                     // args offset = nameOffset + nameLen + 5 (".tsk\0")
    tay
    jsr parseDecimal           // C=0 ok (pcSlot), C=1 no digits
    bcc rfHasPages
    jmp rfLoad
rfHasPages:
    ldy #PCSLOT
    lda (dataPtr),y
    sta kArg+2
    jmp rfLoad
rfBadExt:
    :printMsg(S_DOT_C)
    jsr kNewline; jsr kNewline
    rts
rfLoad:
    lda kArg+2
    sta kArg+7                 // stash RAM pages (kDisableCursor clobbers kArg..+3)
    jsr kDisableCursor         // no phantom cursor while the spawned task
                               // takes its own surface (F-key swaps)
    lda kArg+7
    sta kArg+2                 // restore RAM pages
    lda dataPtr
    clc
    adc kArg+6                 // filename offset -- kDisableCursor clobbered kPtr
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    jsr rfSidBusy              // C=1: the target needs sid.lib and a player owns it
    bcc rfGo
    ldy #BATERR
    lda #1
    sta (dataPtr),y
    jsr kEnableCursor          // rfLoad turned it off for the hand-over
    lda #S_DYN_SID_BUSY
    jmp rfPrint
rfGo:
    jsr kDynLoad
    bcs rfErr                   // error path (bcc to pcRunOk too far)
    //  kDynLoad hands the child's slot back in X. A load that had to make room
    //  can leave the new task SWAPPED OUT instead of running (the eviction picks
    //  the largest task, and the request then reads as the command doing nothing
    //  at all), so only a slot that is actually ALIVE counts as a run.
    cpx #$ff
    beq rfLostSpawn
    lda taskState,x
    cmp #TA_ALIVE
    bne rfLostSpawn
    jmp pcRunOk
rfLostSpawn:
    jsr kEnableCursor          // rfLoad turned it off for the hand-over
    lda #S_DYN_NO_SPACE
    jmp rfPrint
rfErr:
    lda kArg
    sta kArg+7                 // stash error code (kEnableCursor clobbers kArg..+3)
    jsr kEnableCursor          // restore the shell cursor before printing
    lda kArg+7
    sta kArg
    // error dispatch on kArg (0=slots, 1=magic, 2=not relocatable, 3=overlap,
    // 4=no space, 5=nofs, 8=align, 9=pages required, 10=res full,
    // 11=already running, 12=instance heap full, 13=no task slots,
    // 14=built for another interface version -- header byte 255 != TASK_ABI)
    ldy #BATERR
    lda #1
    sta (dataPtr),y
    lda kArg
    beq rfFull
    cmp #1
    beq rfBad
    cmp #2
    beq rfNoReloc
    cmp #3
    beq rfOverlap
    cmp #4
    beq rfNoSpace
    cmp #8
    beq rfAlign
    cmp #9
    beq rfPages
    cmp #10
    beq rfResFull
    cmp #11
    beq rfDup
    cmp #12
    beq rfHeap
    cmp #13
    beq rfTaskSlots
    cmp #14
    beq rfAbi
rfNofs:
    lda #(msgDynNoFs - cmdsBlock)
    jmp rfRes                  // no filesystem: the text cannot come from one
rfFull:
    lda #S_DYN_FULL
    jmp rfPrint
rfBad:
    lda #S_DYN_BAD
    jmp rfPrint
rfNoReloc:
    lda #S_DYN_NO_RELOC
    jmp rfPrint
rfOverlap:
    lda #S_DYN_OVERLAP
    jmp rfPrint
rfNoSpace:
    lda #S_DYN_NO_SPACE
    jmp rfPrint
rfHeap:
    lda #S_DYN_HEAP
    jmp rfPrint
rfTaskSlots:
    lda #S_DYN_TASK_SLOTS
    jmp rfPrint
rfAbi:
    lda #S_DYN_ABI
    jmp rfPrint
rfAlign:
    lda #S_DYN_ALIGN
    jmp rfPrint
rfPages:
    lda #S_DYN_PAGES
    jmp rfPrint
rfDup:
    lda #S_DYN_DUP
    jmp rfPrint
rfResFull:
    lda #S_DYN_RES_FULL
rfPrint:
    // A = a message: from the file (rfPrint) or from cmdsBlock (rfRes, for the
    // messages that describe the filesystem the file is read from), then the two
    // blank lines an error is followed by.
    jsr shellMsg
    jmp rfNewlines
rfRes:
    jsr shellRes
rfNewlines:
    jsr kNewline; jsr kNewline
    rts

// --- rfSidBusy -- C=1 when the target declares sid.lib and a task has it loaded ---
//  sid.lib is single-use: one task owns the SID at a time, and a player streams
//  the chip's registers for as long as it plays, so a second player cannot share
//  it. Its page is $FF until the library is really LOADED -- the loader takes a
//  reference for a declared lazy lib without loading it -- so a page there means
//  a player already has the chip. The declaration itself has to be read from the
//  file: a load that then fails on the pool never returns to this frame, so the
//  refusal has to come first.
//  In: kPtr = the target's filename (screen codes).
//  Out: C=1 when the target declares sid.lib and it is loaded. kPtr and the
//       loader's argument bytes kArg+2/+3 come back as they arrived: the FS calls
//       below use the whole kArg block, and kArg+2 is the program-RAM page count
//       `kDynLoad` reads as its first act.
rfSidBusy:
    ldy #TSKNAME                // park the filename pointer -- the FS calls
    lda kPtr                    //   clobber kPtr and the whole kArg block
    sta (dataPtr),y
    iny
    lda kPtr+1
    sta (dataPtr),y
    lda kArg+2                  // the loader's argument, kept across the FS calls
    pha
    lda kArg+3
    pha
    lda libStartPage+LIB_SID
    cmp #$ff
    beq rsNo                    // not loaded -> nothing to refuse
    lda kPtr
    sta kArg
    lda kPtr+1
    sta kArg+1
    ldy #TSKREC
    tya                         // kPtr = the record buffer
    clc
    adc dataPtr
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    jsr kReuOpen                // C=1 not found / FS off -- kDynLoad reports
    bcs rsNo                    //   that itself
    ldy #TSKREC                 // kArg/+1 = that record
    tya
    clc
    adc dataPtr
    sta kArg
    lda dataPtr+1
    adc #0
    sta kArg+1
    lda #0
    sta kArg+2                  // pos 0
    sta kArg+3
    lda #HDR_LIBMASK+2          // read through the mask's high byte
    sta kArg+6
    lda #0
    sta kArg+7
    ldy #TSKHDR                 // kPtr = the header buffer
    tya
    clc
    adc dataPtr
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    jsr kReuReadAt
    bcs rsNo
    ldy #TSKHDR+HDR_LIBMASK
    lda (dataPtr),y
    and #(1 << LIB_SID)
    beq rsNo
    sec
    jmp rsOut
rsNo:
    clc
rsOut:
    ldy #TSKNAME                // kPtr = the filename, for kDynLoad
    lda (dataPtr),y
    sta kPtr
    iny
    lda (dataPtr),y
    sta kPtr+1
    pla                         // the loader's argument, back as it arrived
    sta kArg+3
    pla
    sta kArg+2
    rts
pcRunOk:
    jsr kEnableCursor          // restore the shell cursor after the spawn
    jsr kNewline                // one blank line before the prompt
    rts
pcRunBad:
    ldy #BATERR
    lda #1
    sta (dataPtr),y
    :printMsg(S_RUN_USE)
    jsr kNewline; jsr kNewline
    rts

// --- pcRunbatch -- runbatch <name>: execute a .bat file line by line ---
//  Lines are CR+NUL terminated: CR ($0D) is the DISPLAY separator that
//  `type` renders as a newline, NUL is the real terminator that this
//  loop splits on -- so lines may contain 'm' ($0D is its screen code)
//  and every command (run maze, time, format...) works. A trailing CR is
//  stripped before execution. Streamed from the REU FS in 80-byte
//  windows (no file-size limit). Each line runs through processCommand
//  like typed input; on the first error the failing handler prints its
//  normal message and the batch stops silently (BATERR). Outer batch
//  state is saved on the stack so nested runbatch works.
pcRunbatch:
    // stash outer batch state (BATPOS/BATSIZE/BATOFF) on the stack
    ldy #BATOFF2;  lda (dataPtr),y; pha
    ldy #BATOFF+1; lda (dataPtr),y; pha
    ldy #BATOFF;   lda (dataPtr),y; pha
    ldy #BATSIZE+1; lda (dataPtr),y; pha
    ldy #BATSIZE;  lda (dataPtr),y; pha
    ldy #BATPOS+1; lda (dataPtr),y; pha
    ldy #BATPOS;   lda (dataPtr),y; pha
    ldy #9                      // skip "runbatch"
rbSkSp:
    lda (dataPtr),y
    bne rbChkSp
    jmp rbBad                   // end of line -- no filename
rbChkSp:
    cmp #$20
    bne rbName
    iny
    bne rbSkSp
rbName:
    tya                         // name offset within lineBuf
    ldy #DECBUF
    sta (dataPtr),y             // remember it (scan calls clobber kArg)
    ldy #DECBUF
    lda (dataPtr),y
    clc
    adc dataPtr
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    ldy #0
rbEndScan:
    lda (kPtr),y
    beq rbAppend                // end of line
    cmp #'.'
    bne rbExtOk
    jmp rbBadExt                // explicit extension -> refuse
rbExtOk:
    cmp #$20
    beq rbAppend                // trailing spaces
    iny
    cpy #7                      // name <= 7 chars (".bat" fills the rest)
    bcc rbEndScan
rbAppend:                       // append ".bat\0"
    lda #'.'; sta (kPtr),y
    iny
    lda #'b'; sta (kPtr),y
    iny
    lda #'a'; sta (kPtr),y
    iny
    lda #'t'; sta (kPtr),y
    iny
    lda #0; sta (kPtr),y
    lda reuFsEnabled
    cmp #$A5
    beq rbFsOk
    jmp rbNoFs
rbFsOk:
    ldy #PCSLOT
    lda #1
    sta (dataPtr),y             // scan from slot 1 (slot 0 = allocator)
    ldy #BATHI
    lda #0
    sta (dataPtr),y
rbScan:
    ldy #BATHI
    lda (dataPtr),y
    cmp #2
    bne rbScanGo
    jmp rbNotFound              // exhausted (idx == 512): not found
rbScanGo:
    // kPtr = lineBuf+40 (entry-name buffer; our name lives at lineBuf+0)
    lda #40
    jsr scrPtr                  // kPtr = dataPtr + 40
    ldy #BATHI
    lda (dataPtr),y
    tax                         // X = slot hi
    ldy #PCSLOT
    lda (dataPtr),y             // A = slot lo
    jsr kReuDirEntry
    bcs rbScanNext              // empty/deleted slot
    // compare names: (kPtr) = entry name, (srcPtr) = name in lineBuf
    lda dataPtr
    clc
    ldy #DECBUF
    adc (dataPtr),y             // + name offset
    sta srcPtr
    lda dataPtr+1
    adc #0
    sta srcPtr+1
    ldy #0
rbCmpLp:
    lda (kPtr),y
    cmp (srcPtr),y
    bne rbScanNext
    cmp #0
    beq rbFound                 // both terminated -- match
    iny
    cpy #12
    bcc rbCmpLp
rbFound:
    // stash size + offset (kReuDirEntry outputs; nothing clobbers them
    // between here and rbRun, but the next call would)
    ldy #BATSIZE
    lda kArg
    sta (dataPtr),y
    iny
    lda kArg+1
    sta (dataPtr),y
    ldy #BATOFF
    lda kArg+3
    sta (dataPtr),y
    iny
    lda kArg+4
    sta (dataPtr),y
    ldy #BATOFF2
    lda kArg+5
    sta (dataPtr),y
    jmp rbRun
rbScanNext:
    ldy #PCSLOT
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y             // slot++
    ldy #BATHI
    lda (dataPtr),y
    adc #0
    sta (dataPtr),y
    jmp rbScan
rbRun:
    ldy #BATPOS                 // pos = 0
    lda #0
    sta (dataPtr),y
    iny
    sta (dataPtr),y
rbLine:
    // done when pos >= size (16-bit)
    ldy #BATPOS+1
    lda (dataPtr),y
    ldy #BATSIZE+1
    cmp (dataPtr),y
    bcc rbMore
    bne rbDone
    ldy #BATPOS
    lda (dataPtr),y
    ldy #BATSIZE
    cmp (dataPtr),y
    bcc rbMore
rbDone:
rbPop:
    // restore the saved outer-batch state (LIFO of the entry pushes)
    ldy #BATPOS
    pla
    sta (dataPtr),y
    ldy #BATPOS+1
    pla
    sta (dataPtr),y
    ldy #BATSIZE
    pla
    sta (dataPtr),y
    ldy #BATSIZE+1
    pla
    sta (dataPtr),y
    ldy #BATOFF
    pla
    sta (dataPtr),y
    ldy #BATOFF+1
    pla
    sta (dataPtr),y
    ldy #BATOFF2
    pla
    sta (dataPtr),y
    rts
rbMore:
    // window len = min(80, size - pos)
    ldy #BATSIZE+1
    lda (dataPtr),y
    ldy #BATPOS+1
    sec
    sbc (dataPtr),y
    bne rbLen80                 // >= 256 left -> full window
    ldy #BATSIZE
    lda (dataPtr),y
    ldy #BATPOS
    sec
    sbc (dataPtr),y
    cmp #80
    bcc rbLenSet
rbLen80:
    lda #80
rbLenSet:
    ldy #DECBUF
    sta (dataPtr),y             // save length (DMA clobbers kArg)
    sei
    sta kArg+6                  // length lo
    lda #0
    sta kArg+7                  // length hi
    // reuFsPtr = offset(3) + pos(2)
    ldy #BATOFF
    lda (dataPtr),y             // offset lo
    ldy #BATPOS
    clc
    adc (dataPtr),y             // + pos lo (carry -> mid)
    sta reuFsPtr
    ldy #BATOFF+1
    lda (dataPtr),y             // offset mid
    ldy #BATPOS+1
    adc (dataPtr),y             // + pos hi (carry from lo chain)
    sta reuFsPtr+1
    ldy #BATOFF2
    lda (dataPtr),y             // offset hi
    adc #0                      // + carry
    sta reuFsPtr+2
    lda dataPtr
    sta kPtr                    // dest = lineBuf
    lda dataPtr+1
    sta kPtr+1
    jsr kReuDmaRange
    cli
    // find the NUL terminator in the window (CR is display-only)
    ldy #DECBUF
    lda (dataPtr),y
    sta kArg+5                  // len (scratch)
    ldy #0
rbFindCr:
    cpy kArg+5
    bcs rbCrEnd                 // no terminator in the window -- Y = len
    lda (kPtr),y
    cmp #0
    beq rbExec                  // Y = NUL index
    iny
    bne rbFindCr
rbCrEnd:                        // Y = len, no terminator found
    cpy #80
    bne rbExec                  // final short chunk -- last line
    // full window with no terminator -- error unless this IS the final chunk
    ldy #BATSIZE+1
    lda (dataPtr),y
    ldy #BATPOS+1
    sec
    sbc (dataPtr),y
    bne rbTooLong               // > 256 left -> more data follows
    ldy #BATSIZE
    lda (dataPtr),y
    ldy #BATPOS
    sec
    sbc (dataPtr),y
    cmp #80
    bne rbTooLong               // > 80 left -> line too long
rbExec:                         // Y = line-end index (NUL or len)
    lda #0
    sta (kPtr),y                // terminate
    tya
    clc
    adc #1
    sta kArg+5                  // advance = Y+1 (scratch)
    // strip the display CR -- exactly one (the format guarantees CR sits
    // right before the NUL; stripping all would eat a line ending in 'm')
    dey                         // Y = last line char
    bmi rbPosUp                 // empty line -- nothing to trim
    lda (kPtr),y
    cmp #$0D
    bne rbPosUp                 // no CR (final line without separator)
    lda #0
    sta (kPtr),y                // line now ends at its real content
rbPosUp:
    ldy #BATPOS
    lda (dataPtr),y
    clc
    adc kArg+5
    sta (dataPtr),y
    ldy #BATPOS+1
    lda (dataPtr),y
    adc #0
    sta (dataPtr),y
    // skip empty / space-only lines
    ldy #0
rbSkipSp:
    lda (kPtr),y
    bne rbSkipChk
    jmp rbLine
rbSkipChk:
    cmp #$20
    bne rbExecLine
    iny
    bne rbSkipSp
rbExecLine:
    jsr processCommand
    ldy #BATERR
    lda (dataPtr),y
    beq rbCont
    jmp rbPop                   // error -- handler already printed it
rbCont:
    jmp rbLine
rbTooLong:
    lda #S_BAT_LONG
    jmp rbPrintErr
rbBad:
    lda #S_RB_USE
    jmp rbPrintErr
rbBadExt:
    lda #S_RB_EXT
    jmp rbPrintErr
rbNoFs:
    lda #(msgNoFs - cmdsBlock)
    jmp rbPrintRes
rbNotFound:
    lda #(msgNotFound - cmdsBlock)
rbPrintRes:
    jsr shellRes                // resident text: these describe the filesystem
    jmp rbErrTail
rbPrintErr:
    jsr shellMsg                // A = a message from the file
rbErrTail:
    jsr kNewline; jsr kNewline
    jmp rbPop

// --- dyHex -- print A as 2 hex digits via decBuf ---
dyHex:
    ldy #DECBUF
    sta (dataPtr),y
    lda #DECBUF
    jsr scrPtr                  // kPtr = dataPtr + DECBUF
    ldy #DECBUF
    lda (dataPtr),y
    jsr kByteToHex
    lda #0; ldy #2; sta (kPtr),y
    jsr kPrintString
    rts

// ==========================================
//  The prompt line: history and completion
// ==========================================
//  Up-arrow and down-arrow walk the last 16 lines entered, held in this slot's REU
//  WORKSPACE (REU_WS_BASE + slot x 4 KB), one line per 256-byte page; the
//  left-arrow key completes the line's last word from the REU directory, because
//  CTRL is not scanned (keyTable gives it $00: CTRL+R arrives as the letter r).
//  kReadString returns the three keys as requests (C=1) and keeps the line, so a
//  step is: rebuild the line here, draw it, and call kReadString again, which
//  resumes it in place.

// --- shWsInit -- this slot's workspace base, for the ring's addresses ---
//  REU_WS_BASE + slot x REU_WS_SIZE. The base is page-aligned, so its low byte is
//  0, the shifted slot is the mid byte and the shift's carry moves the bank. A
//  task's slot cannot change while it runs, so the two bytes are kept.
//  Clobbers A, X, Y.
shWsInit:
    lda #SYS_GETTID
    jsr syscall                 // A = this task's slot
    asl
    asl
    asl
    asl                         // slot x 16 IS the mid byte of slot x REU_WS_SIZE
    ldy #HWSLOT
    sta (dataPtr),y
    lda #REU_WS_BANK
    adc #0                      // the shift's carry: slots past 15 are in the next bank
    ldy #HWSBANK
    sta (dataPtr),y
    rts

// --- shHistAddr -- A = a ring entry (0-15) -> kArg..kArg+2 = its REU address ---
//  Entry e is the workspace's page e, and the address's low byte is e as well
//  (the 80-byte line sits at offset e of its page, which still fits: 15 + 80 <
//  256). shHistPush reads the entry back from kArg, so keep the low byte = e.
//  Clobbers A, Y. X preserved.
shHistAddr:
    sta kArg
    ldy #HWSLOT
    lda (dataPtr),y
    clc
    adc kArg
    sta kArg+1
    ldy #HWSBANK
    lda (dataPtr),y
    adc #0
    sta kArg+2
    rts

// --- shHistSame -- Z=1 when LINEBUF is the ring's newest entry, byte for byte ---
//  The entry is read S_MSG_SLOT bytes at a time into MSGBUF (the message slot is
//  free at the prompt) and compared up to the NUL the two share.
//  Clobbers A, X, Y, kPtr, kArg..kArg+4, kArg+6, kArg+7.
shHistSame:
    ldy #HISTNEXT
    lda (dataPtr),y
    sec
    sbc #1
    and #15
    jsr shHistAddr              // kArg..kArg+2 = the newest entry
    ldx #0                      // X = the chunk's offset in the line
shHsChunk:
    lda #MSGBUF
    jsr scrPtr                  // kPtr = dataPtr + MSGBUF
    lda #S_MSG_SLOT
    sta kArg+3
    lda #0
    sta kArg+4
    jsr kReuToC64               // one chunk of the entry -> MSGBUF (X kept)
    stx kArg+7                  // the chunk's offset
    ldx #0                      // X = the byte within the chunk
shHsByte:
    txa
    clc
    adc #MSGBUF
    tay
    lda (dataPtr),y             // the entry's byte
    sta kArg+6
    txa
    clc
    adc kArg+7
    adc #LINEBUF                // (no carry: the offset stays below 96)
    tay
    lda (dataPtr),y             // the line's byte
    cmp kArg+6
    bne shHsRts                 // Z=0: they differ
    tay
    beq shHsRts                 // Z=1: both end here -- the same line
    inx
    cpx #S_MSG_SLOT
    bne shHsByte
    lda kArg
    clc
    adc #S_MSG_SLOT
    sta kArg                    // the entry's next chunk
    lda kArg+7
    clc
    adc #S_MSG_SLOT
    tax
    cpx #3 * S_MSG_SLOT
    bne shHsChunk
    lda #0                      // 96 equal bytes: a line is at most 79, so the same
shHsRts:
    rts

// --- shHistPush -- keep the line just entered as the newest entry ---
//  kReadString terminated the buffer at its length, so the copy ends there; the
//  bytes behind it are stale and every reader stops at the null.
//  Clobbers A, X, Y, kPtr, kArg..kArg+4.
shHistPush:
    ldy #HISTCNT
    lda (dataPtr),y
    beq shHpStore               // an empty ring repeats nothing
    jsr shHistSame              // Z=1: the line is the newest entry already
    bne shHpStore
    rts                         // keep one copy: nothing to store
shHpStore:
    ldy #HISTNEXT
    lda (dataPtr),y
    jsr shHistAddr              // kArg = that entry
    lda #LINEBUF
    jsr scrPtr                  // kPtr = dataPtr + LINEBUF
    lda #80
    sta kArg+3                  // the length: one line buffer
    lda #0
    sta kArg+4
    jsr kReuFromC64
    lda kArg                    // the entry shHistAddr was given
    clc
    adc #1
    and #15
    ldy #HISTNEXT
    sta (dataPtr),y             // the ring's next entry
    ldy #HISTCNT
    lda (dataPtr),y
    cmp #16
    bcs shHpDone                // full: it holds 16
    clc
    adc #1
    sta (dataPtr),y
shHpDone:
    rts

// --- shHistShow -- put entry A ($FF: an empty line) on the prompt line ---
//  The line stays unfinished in kReadString's state, so the caller's next call
//  resumes it: what changes here is the buffer, readStrLen and readStrPos.
//  Clobbers A, X, Y, kPtr, kArg..kArg+4.
shHistShow:
    cmp #$ff
    beq shHsEmpty
    jsr shHistAddr
    lda #LINEBUF
    jsr scrPtr                  // kPtr = dataPtr + LINEBUF
    lda #80
    sta kArg+3
    lda #0
    sta kArg+4
    jsr kReuToC64
    jmp shLineOut
shHsEmpty:
    ldy #LINEBUF
    lda #0
    sta (dataPtr),y             // the prompt with nothing on it
    jmp shLineOut

// --- shLineOut -- draw LINEBUF on the prompt line, then resume the prompt ---
//  Wipes the cells the line occupies now (readStrLen: the editor keeps it equal
//  to what is on screen), so recalling a shorter line does not leave a tail.
//  readStrLen and readStrPos then become the new line's length.
//  Entered by jmp and leaves through shRead, never an rts: the prompt's own frame
//  was popped when kReadString returned.
//  Clobbers A, X, Y, kPtr, kArg.
shLineOut:
    lda readStrLen              // the cells the line on screen took
    pha                         // ...kept for shRowFix after the wipe
    ldy #HTMPV
    sta (dataPtr),y
    ldx #0
    ldy readStrStartRow
    jsr kSetCursor              // the line's first cell
shLoWipe:
    ldy #HTMPV
    lda (dataPtr),y
    beq shLoDraw
    sec
    sbc #1
    sta (dataPtr),y             // one cell left to blank
    lda #$20
    jsr kPrintChar              // blank one cell of the old line
    jmp shLoWipe
shLoDraw:
    pla
    jsr shRowFix                // the wipe may have scrolled the screen
    ldx #0
    ldy readStrStartRow
    jsr kSetCursor              // back to the first cell
    lda #LINEBUF
    jsr scrPtr                  // kPtr = the line
    jsr kStrlen                 // A = the new line's length
    sta readStrLen
    sta readStrPos              // the cursor is after it
    jsr kPrintString            // the line, the cursor left after it
    lda readStrLen
    jsr shRowFix                // ...and so may the line
    jmp shRead                  // on screen: resume the prompt

// --- shRowFix -- follow the prompt line up when a print scrolled the screen ---
//  In: A = the cells just printed from column 0 of readStrStartRow (0-79). They
//  end on that row, or on the next one from 40 on; a wrap off the scroll region's
//  last row scrolls the region up and leaves the cursor on that row (wrapClamp),
//  so a cursor one row short of where the print ends means the line's first row
//  moved up with the screen. string.lib's editor does the same (slrPutChar).
//  Clobbers A, X.
shRowFix:
    ldx readStrStartRow
    cmp #40
    bcc shRfRow                 // under 40 cells: no row crossed
    inx                         // the print crossed onto the next row
shRfRow:
    cpx cursorRow
    beq shRfRts                 // it ends where it should: nothing scrolled
    dec readStrStartRow         // the region scrolled under the line
shRfRts:
    rts

// --- shPrev -- up-arrow: the next older line ---
shPrev:
    ldy #HISTSCAN
    lda (dataPtr),y
    ldy #HISTCNT
    cmp (dataPtr),y             // shown vs stored
    bcs shNoChange              // the oldest is already showing
    ldy #HISTSCAN
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y             // one line further back
    ldy #HISTNEXT
    lda (dataPtr),y
    ldy #HISTSCAN
    sec
    sbc (dataPtr),y             // next - shown = the entry to show
    and #15
    jsr shHistShow
    jmp shRead
// --- shNext -- down-arrow: the next newer line, then the empty line again ---
shNext:
    ldy #HISTSCAN
    lda (dataPtr),y
    beq shNoChange              // a fresh line is already showing
    sec
    sbc #1
    sta (dataPtr),y
    beq shHsEmptyLine
    ldy #HISTNEXT
    lda (dataPtr),y
    ldy #HISTSCAN
    sec
    sbc (dataPtr),y
    and #15
    jsr shHistShow
    jmp shRead
shHsEmptyLine:
    lda #$ff
    jsr shHistShow
    jmp shRead
shNoChange:
    jmp shRead                  // the line stays exactly as it is

// --- shCompl -- the left-arrow key: complete the line's last word ---
//  A word completes only when exactly one entry starts with it, and the extension
//  the shell itself supplies (`.tsk` for `run`, `.bat` for `runbatch`, `.com` for
//  anything else) is dropped, so completing `run gor` leaves `run gortris` rather
//  than the doubled `gortris.tsk.tsk`.
//  Clobbers A, X, Y, kPtr, srcPtr, kArg..kArg+7 (kReuDirEntry, kStrcmp).
shCompl:
    lda readStrLen
    bne shComplGo
    jmp shComBail               // nothing typed
shComplGo:
    lda #LINEBUF
    jsr scrPtr                  // kPtr = dataPtr + LINEBUF
    ldy readStrLen
shComWord:
    dey
    beq shComStart              // the line's first cell
    lda (kPtr),y
    cmp #$20                    // space: the word starts after it
    bne shComWord
    iny
    jmp shComHaveWord
shComStart:
    ldy #0
shComHaveWord:
    tya
    ldy #HSTART
    sta (dataPtr),y             // where the word starts, for the splice
    clc
    adc kPtr
    sta kPtr
    lda kPtr+1
    adc #0
    sta kPtr+1                  // kPtr = the word
    lda #MSGBUF
    jsr srcPtrAt                // srcPtr = dataPtr + MSGBUF
    ldy #0
shComPat:
    lda (kPtr),y
    sta (srcPtr),y              // the prefix, into the pattern buffer
    beq shComStar
    iny
    cpy #14                     // no file name is longer: stop before the
    bcc shComPat                //   pattern buffer reaches the name buffer
    jmp shComBail
shComStar:
    lda #'*'
    sta (srcPtr),y              // "word*": any run after the prefix
    iny
    lda #0
    sta (srcPtr),y
    lda #0
    ldy #HMATCHC
    sta (dataPtr),y             // matches so far
    ldy #HDIRI+1
    sta (dataPtr),y             // index hi
    lda #1
    ldy #HDIRI
    sta (dataPtr),y             // index lo -- entry 0 is the allocator's
shComScan:
    lda #MSGBUF+16
    jsr scrPtr                  // kPtr = dataPtr + MSGBUF+16
    ldy #HDIRI+1
    lda (dataPtr),y
    tax                         // X = index hi
    ldy #HDIRI
    lda (dataPtr),y             // A = index lo
    jsr kReuDirEntry            // C=1: past the end, or an empty slot
    bcs shComNext
    lda #1
    sta kArg                    // wildcard compare
    lda #MSGBUF
    jsr srcPtrAt                // srcPtr = dataPtr + MSGBUF
    jsr kStrcmp                 // Z=1: the name matches
    bne shComNext
    ldy #HMATCHC
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    cmp #2
    bne shComOne                // still the only match
    jmp shComBail
shComOne:
    // remember it: the count stays 1, so the entry is the answer
    ldy #HDIRI
    lda (dataPtr),y
    ldy #HMATCHL
    sta (dataPtr),y
    ldy #HDIRI+1
    lda (dataPtr),y
    ldy #HMATCHL+1
    sta (dataPtr),y
shComNext:
    ldy #HDIRI
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    bcc shComScan
    ldy #HDIRI+1
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    cmp #2
    beq shComFound              // the whole directory has been read
    jmp shComScan
shComFound:
    ldy #HMATCHC
    lda (dataPtr),y
    cmp #1
    bne shComBail              // none, or several: the line stays as it is
    // the one match is the entry HMATCHL holds: read its name and splice it in
    lda #MSGBUF+16
    jsr scrPtr                  // kPtr = dataPtr + MSGBUF+16
    ldy #HMATCHL+1
    lda (dataPtr),y
    tax
    ldy #HMATCHL
    lda (dataPtr),y
    jsr kReuDirEntry
    bcs shComBail              // cannot happen: it was just read
    lda #MSGBUF+16
    jsr srcPtrAt                // srcPtr = dataPtr + MSGBUF+16
    ldy #0
shComLen:
    lda (srcPtr),y
    beq shComStrip
    iny
    bne shComLen
shComStrip:
    jsr shExtStrip              // the name, without .tsk / .com / .bat
    ldy #0
shComNameLen:
    lda (srcPtr),y
    beq shComFit
    iny
    bne shComNameLen
shComFit:
    tya                         // the name's length after the strip
    ldy #HSTART
    clc
    adc (dataPtr),y             // where the completed line would end
    cmp #80
    bcs shComBail               // past the 79-character line: leave it as it is
    ldy #HSTART
    lda (dataPtr),y
    clc
    adc #LINEBUF                // the word's offset in the instance buffer
    clc
    adc dataPtr
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1                  // kPtr = where the word starts
    ldy #0
shComSplice:
    lda (srcPtr),y
    sta (kPtr),y
    beq shComDraw
    iny
    bne shComSplice
shComDraw:
    jmp shLineOut               // drawn, and readStrLen/Pos follow it
shComBail:
    jmp shRead                  // the line stays exactly as it is

// --- shExtStrip -- drop the extension the shell would add itself ---
//  In: srcPtr = a file name, Y = its length. Out: Y = the length without a
//  `.tsk`, `.com` or `.bat` tail (the name is cut there, null terminated).
//  Clobbers A, Y.
shExtStrip:
    cpy #5
    bcc shExtOut                // too short to carry one
    tya
    sec
    sbc #4
    tay                         // Y = the dot before the extension
    lda (srcPtr),y
    cmp #'.'
    bne shExtOut
    iny                         // Y = the extension's first char
    lda (srcPtr),y
    cmp #'t'
    beq shExtTsk
    cmp #'c'
    beq shExtCom
    cmp #'b'
    beq shExtBat
shExtOut:
    rts
shExtTsk:
    iny
    lda (srcPtr),y
    cmp #'s'
    bne shExtOut
    iny
    lda (srcPtr),y
    cmp #'k'
    bne shExtOut
    jmp shExtCut
shExtCom:
    iny
    lda (srcPtr),y
    cmp #'o'
    bne shExtOut
    iny
    lda (srcPtr),y
    cmp #'m'
    bne shExtOut
    jmp shExtCut
shExtBat:
    iny
    lda (srcPtr),y
    cmp #'a'
    bne shExtOut
    iny
    lda (srcPtr),y
    cmp #'t'
    bne shExtOut
shExtCut:
    tya
    sec
    sbc #3                      // the dot's offset: the name's new length
    tay
    lda #0
    sta (srcPtr),y
    rts

// --- waitRelease -- spin until key up ---
waitRelease:
    jsr kScanKeyboard
    cmp #$ff
    bne waitRelease
    rts

// --- shellRes -- print resident text: kPtr = cmdsBlock + A ---
//  In: A = the text's offset from cmdsBlock. The messages that describe a
//  filesystem failure live in cmdsBlock because the file they would otherwise be
//  read from is the thing that failed.
//  Clobbers A, X, Y, kPtr, kArg (kPrintString).
shellRes:
    sta kArg
    lda #0
    sta kArg+1
    ldy #CMDBASE
    lda (dataPtr),y
    clc
    adc kArg
    sta kPtr
    iny
    lda (dataPtr),y
    adc kArg+1
    sta kPtr+1
    jmp kPrintString

// --- shellMsg -- print one message at the cursor ---
//  In: A = an S_* index. "? no msgs" when there is nothing to read, so a damaged
//  image says so instead of printing a slot of padding.
//  Clobbers A, X, Y, kPtr, kArg..kArg+7.
shellMsg:
    jsr shellMsgSet             // C=1: no message at that index
    bcs smNoMsg
    lda #MSGBUF
    jsr scrPtr                  // kPtr = dataPtr + MSGBUF
    jmp kPrintString
smNoMsg:
    lda #<msgNoMsgs
    sta kPtr
    lda #>msgNoMsgs
    sta kPtr+1
    jmp kPrintString

// --- shellMsgSet -- DMA one message slot into MSGBUF ---
//  In: A = an S_* index. Out: C=0 the buffer holds the message, NUL terminated;
//  C=1 no such message (no file at MSGREC's record, an index past the end of it,
//  or a read that fell off it).
//  A slot is S_MSG_SLOT bytes, so a message's file offset is index * S_MSG_SLOT
//  and there is no offset table to read first.
//  Clobbers A, X, Y, kPtr, kArg..kArg+7, srcPtr (kReuReadAt).
.assert "shellMsgSet's offset arithmetic (/8, *32) assumes 32-byte slots", S_MSG_SLOT, 32
shellMsgSet:
    cmp #S_MSG_COUNT
    bcs smsFail
    pha
    lsr
    lsr
    lsr                         // offset hi = index / 8 (eight slots to a page)
    sta kArg+3
    pla
    and #7
    asl
    asl
    asl
    asl
    asl                         // ...and its low byte = (index AND 7) * 32
    sta kArg+2
    lda dataPtr
    clc
    adc #MSGREC
    sta kArg
    lda dataPtr+1
    adc #0
    sta kArg+1
    lda #MSGBUF
    jsr scrPtr                  // kPtr = dataPtr + MSGBUF
    lda #S_MSG_SLOT
    sta kArg+6
    lda #0
    sta kArg+7
    jsr kReuReadAt
    bcs smsFail                 // no filesystem (kArg+6 = 6)
    lda kArg+6
    ora kArg+7
    beq smsFail                 // EOF: the file is shorter than this slot
    ldy #MSGBUF+S_MSG_SLOT-1
    lda #0
    sta (dataPtr),y             // a message that fills its slot must still terminate
    clc
    rts
smsFail:
    sec
    rts

// --- shellMsgOpen -- resolve the message file, once, before anything is printed ---
//  Out: C=0 the record at MSGREC is valid; C=1 there is no file (or no filesystem).
//  Called from the startup path so even the no-screen error can be read.
//  Clobbers A, X, Y, kPtr, kArg..kArg+7.
shellMsgOpen:
    lda #MSGREC
    jsr scrPtr                  // kPtr = dataPtr + MSGREC
    lda #<msgFileName
    sta kArg
    lda #>msgFileName
    sta kArg+1
    jmp kReuOpen

// --- command strings + the messages that must survive a broken filesystem ---
//  ONE contiguous block: string references are computed at runtime as
//  cmdsBlock + compile-time offset (printRes / dispatcher), so this block costs
//  zero fixups. cmd* strings must stay in the first 256 bytes (cmdOffTab holds
//  1-byte offsets).
//  Everything else the shell prints is in the REU file `shell.msg`
//  (assets/ui/shell-msgs.txt, printMsg). These stay HERE because the file they
//  would be read from is the thing that failed: "? no fs" from `fsinfo`, the
//  loader's "? no fs or not found", runbatch's "? not found", and the refusal the
//  startup path prints when it cannot even allocate a screen. "? no msgs" is the
//  fallback for every other message.
.encoding "screencode_mixed"
msgFileName:
    .text "shell.msg"
    .byte 0
cmdsBlock:
cmdHelp:   .text "help";  .byte 0
cmdCls:    .text "cls";   .byte 0
cmdRun:      .text "run";      .byte 0
cmdView:     .text "view";     .byte 0
cmdExit:     .text "exit";     .byte 0
cmdFsinfo:   .text "fsinfo";   .byte 0
cmdPrint:   .text "print"; .byte 0
cmdRunbatch: .text "runbatch"; .byte 0
cmdPool:    .text "pool";    .byte 0
cmdVer:     .text "ver";     .byte 0
cmdMe:      .text "me";      .byte 0
cmdWait:    .text "wait";    .byte 0
msgNoScreen:  .text "? no screens available"; .byte 0
msgDynNoFs:   .text "? no fs or not found"; .byte 0
msgNotFound:  .text "? not found"; .byte 0
msgNoFs:      .text "no fs"; .byte 0
msgNoMsgs:    .text "? no msgs"; .byte 0
msgBlockEnd:

.assert "shell: cmd strings must fit in 256 bytes", (cmdWait - cmdsBlock < 256) ? 1 : 0, 1
.assert "shell: the resident text fits in 256 bytes", (msgBlockEnd - cmdsBlock < 256) ? 1 : 0, 1
