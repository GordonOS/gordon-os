// ==========================================
//  libstubs.inc -- the lazy call cold path
// ==========================================
//  A lazy call entry is `jsr libLazy` until its library is loaded, when
//  libLoad rewrites the entry in place to `jmp <routine>` (a 3-cycle warm
//  dispatch -- no bit/bmi/vec test). ONE routine serves every lazy library:
//  it is entered with the call's own entry address on the stack, which tells it
//  which call index -- and therefore which library -- was reached.
//
//  The cold path saves A/X/Y + kArg[0..7] + kPtr + dataPtr + srcPtr into
//  libSaveBuf, loads the library, restores them and then returns through the
//  now-patched entry. srcPtr is preserved because string.lib's strcpy/strcmp
//  take it as INPUT; taskNamePtr/spawnPtr are still CLOBBERED (no library uses
//  them). The caller's flags survive too.
//
//  Lives at $1A1B -- the pocket right after the static data block
//  (taskShadowHi) and before the data heap ($1D40). It cannot move back into
//  the loader band (dynload $4310-$5284, scrollScreenSlot $54AB): the four
//  filesys in-place I/O entries alone outgrow what is left there.

.pc = $1A1B

// --- shared cold-path register save/restore (C-preserving) ---
libColdSave:
    sta libSaveBuf+0
    stx libSaveBuf+1
    sty libSaveBuf+2
    lda kArg;   sta libSaveBuf+3
    lda kArg+1; sta libSaveBuf+4
    lda kArg+2; sta libSaveBuf+5
    lda kArg+3; sta libSaveBuf+6
    lda kArg+4; sta libSaveBuf+7
    lda kArg+5; sta libSaveBuf+8
    lda kArg+6; sta libSaveBuf+9
    lda kArg+7; sta libSaveBuf+10
    lda kPtr;   sta libSaveBuf+11
    lda kPtr+1; sta libSaveBuf+12
    lda dataPtr; sta libSaveBuf+13
    lda dataPtr+1; sta libSaveBuf+14
    lda srcPtr;   sta libSaveBuf+15
    lda srcPtr+1; sta libSaveBuf+16
    rts

libColdRestore:
    lda libSaveBuf+3;  sta kArg
    lda libSaveBuf+4;  sta kArg+1
    lda libSaveBuf+5;  sta kArg+2
    lda libSaveBuf+6;  sta kArg+3
    lda libSaveBuf+7;  sta kArg+4
    lda libSaveBuf+8;  sta kArg+5
    lda libSaveBuf+9;  sta kArg+6
    lda libSaveBuf+10; sta kArg+7
    lda libSaveBuf+11; sta kPtr
    lda libSaveBuf+12; sta kPtr+1
    lda libSaveBuf+13; sta dataPtr
    lda libSaveBuf+14; sta dataPtr+1
    lda libSaveBuf+15; sta srcPtr
    lda libSaveBuf+16; sta srcPtr+1
    ldx libSaveBuf+1
    ldy libSaveBuf+2
    lda libSaveBuf+0
    rts

libSaveBuf:
    .fill 17, 0

// --- libPickCold -- what a freed library's call entries revert to ---
//  X = lib id. Writes the 3-byte entry triple libFree copies over each of the
//  library's call entries: `jsr libLazy` for a LAZY library, which reloads it on
//  the next call, and `jmp libTrap` (a silent `sec/rts`) for an EAGER one, whose
//  calls go nowhere until a task that declares it loads it again.
//  Lives here rather than in lib.inc: it is 37 bytes of one-off work on the
//  release path, and lib.inc sits in the code chain whose growth room is small.
//  Clobbers A, Y; X and the flags are preserved.
libPickCold:
    lda libEager,x
    beq lpcLazy
    lda #$4C                    // jmp
    ldy #<libTrap
    sty libColdLo
    ldy #>libTrap
    sty libColdHi
lpcSet:
    sta libColdOp
    rts
lpcLazy:
    lda #$20                    // jsr
    ldy #<libLazy
    sty libColdLo
    ldy #>libLazy
    sty libColdHi
    jmp lpcSet

// --- libLazy -- the one cold stub every lazy call entry uses ---
//  A lazy call entry IS this 3-byte `jsr libLazy`; libLoad rewrites it to
//  `jmp <routine>`, so the body below runs once per library load.
//
//  On entry the entry's own `jsr` has left the entry address + 2 on top of the
//  stack, with the task's return address below it (or nothing, for a tail
//  `jmp kXxx`; the stack depth is the same either way). The call is identified
//  by that ENTRY ADDRESS -- libJumpLo/Hi holds every call entry -- which is how
//  one routine serves them all: find the entry, then walk libEntryCount to turn
//  the call index into a library id.
//
//  It returns to the ENTRY (E), which libLoad has just made `jmp <routine>`; the
//  routine's rts then goes to the task exactly as it did before.
//
//  Clobbers: nothing the caller can see. libColdSave/libColdRestore preserve
//  A/X/Y, kArg[0..7], kPtr, dataPtr and srcPtr, and plp restores the caller's
//  own flags exactly.
libLazy:
    php                         // caller flags: stack = P, (E+2).lo, (E+2).hi
    sei
    jsr libColdSave             // its own jsr/rts balances: SP is as after php
    tsx                         // $0101,x = P, $0102,x = (E+2).lo, $0103,x = hi
    sec                         // E+2 -> E in place, so the scan can match it
    lda $0102,x
    sbc #2
    sta $0102,x
    bcs lzScan
    dec $0103,x
lzScan:
    ldy #LIB_CALLS-1
lzNext:
    lda libJumpLo,y
    cmp $0102,x
    bne lzNo
    lda libJumpHi,y
    cmp $0103,x
    beq lzFound
lzNo:
    dey
    bpl lzNext
    jmp lzUnknown               // not a call entry: a build error, report it
lzFound:
    tya                         // A = call index -> library id
    ldy #0
lzId:
    cmp libEntryCount,y
    bcc lzIdDone                // index < this library's count
    sbc libEntryCount,y         // C was set by the cmp that failed
    iny
    bne lzId
lzIdDone:
    tya
    jsr libLoad                 // C=0 loaded (entry is now `jmp <routine>`)
    bcs lzFail                  // C=1 failed -- libLoad stored dlLibId for us
    tsx                         // E -> E-1, so this rts lands on the entry
    lda $0102,x
    bne lzDecLo
    dec $0103,x
lzDecLo:
    dec $0102,x
    jsr libColdRestore
    plp                         // the caller's flags (I included)
    rts                         // -> E, now `jmp <routine>`
lzFail:
    jmp libLoadFail
//  The caller jumped to an address no libJumpLo/Hi row names (an entry added
//  without its row, or a jump into the middle of one). No library was loaded, so
//  dlLibId names whatever ran last -- report the real problem instead.
lzUnknown:
    lda #<msgLibBadEntry
    sta kPtr
    lda #>msgLibBadEntry
    sta kPtr+1
    jsr kPrintString            // "bad library entry"
    jmp libFailExit

// --- libLoadFail -- a lazy lib load failed: report it, then leave through
//     libFailExit. ---
//  dlLibId holds the lib id (libLoad stores it before it can fail).
//  Reached from libLazy with interrupts OFF (its php/sei) and with the task's
//  kArg/kPtr/dataPtr/srcPtr as libLoad left them, NOT restored: nothing below
//  needs them. The first kPrintString turns interrupts back on (printChar ends
//  in cli), so libFailExit always runs with I clear.
//  Reporting here and returning would be useless on its own: C cannot carry
//  the news, because the stub's C=1 is also a perfectly ordinary library
//  result, so callers read a load failure as "empty slot" / "end of list"
//  and carry on (`banner`, `del`, `dir`), or ignore it outright (`format`,
//  `ps`). Every trampoline above reaches this, once per failed call.
libLoadFail:
    lda #<msgLibLoadFail
    sta kPtr
    lda #>msgLibLoadFail
    sta kPtr+1
    jsr kPrintString            // "could not load "
    ldx dlLibId
    lda libNameLo,x
    sta kPtr
    lda libNameHi,x
    sta kPtr+1
    jsr kPrintString            // "<name>.lib"

// --- libFailExit -- what the task that could not load its library does ---
//  A command task cannot do its job without the library, and C cannot carry
//  the news (see above), so it ends. That is the whole point: it refuses
//  without any of its own code testing anything.
//
//  The system shell has to survive, but the COMMAND it was running must not.
//  It is re-entered at its own entry with a fresh stack, which is the path a
//  restored instance takes (the entry finds the surface it kept and lands on
//  the prompt), so this needs no state and no shell changes. Without it a
//  command whose library is missing prints this message once per library
//  call and then carries on with stale buffers -- `pool` calls dyHex four
//  times for its header and prints whatever the last decimal left there.
//
//  The shell is identified by its parent link: slot 0 is the boot task and
//  findFreeSlot never hands it to a spawn, so a parent of 0 is the boot
//  target. dlRegister writes that link once and initTCB_ptr does not touch
//  it, so it survives eviction and restore and cannot go stale the way a
//  recycled id can. dataPtr is not trusted on this path (libLazy fails
//  without restoring it); it is reloaded below from the task's own record.
//
//  $F7 is the stack a cold-started task gets (initTCB_ptr), so the abandoned
//  command's frames are dropped instead of leaking one stack frame per abort.
//  taskLo/taskHi is a task's code address, i.e. its entry label; pool pages
//  are 256-aligned, so the low byte is 0 and `jmp (kPtr)` cannot hit the NMOS
//  indirect-jump page-boundary bug. dataPtr is taken from the task's own
//  instance-buffer record, not from the restored ZP value: a library may
//  clobber dataPtr as scratch (`gfx.lib` does, for its string drawer), and
//  the entry writes into that buffer before anything else. dlRestore's cold
//  restart sets it the same way.
//  Clobbers A, X, Y, kPtr, dataPtr. Never returns for a command task.
libFailExit:
    ldy curTask
    lda taskParent,y
    beq lfeRestart
    jmp sysExit                 // command task -- the message is out, end it
lfeRestart:
    lda taskDataPtrLo,y
    sta dataPtr
    lda taskDataPtrHi,y
    sta dataPtr+1
    lda taskLo,y
    sta kPtr
    lda taskHi,y
    sta kPtr+1
    ldx #$f7
    txs
    jmp (kPtr)                  // the shell: abandon the command, prompt again

msgLibLoadFail:
    .text "could not load "
    .byte 0
msgLibBadEntry:
    .text "bad library entry"
    .byte 0

.label libStubsEnd = *

//  WARNING: NOTHING MAY BE ADDED AFTER `libStubsEnd`. The block ends at $1BC3,
//  and `$1C63` -- where main.asm's pinned kJoyCall block begins, just below
//  `syscall.inc`'s sysExit block at $1C6E -- is its limit (`main.asm` asserts it). There is no per-call stub to add: a new lazy call
//  needs a 3-byte entry (`jsr libLazy`) and a row in libJumpLo/Hi, both in the
//  pinned table block, and nothing here.
