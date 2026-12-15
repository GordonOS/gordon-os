// ==========================================
//  overlay.inc -- task overlays: the manager and the entry stub
// ==========================================
//  A task keeps code it runs rarely in the REU, appended to its own task file, and
//  copies one overlay at a time into a window inside its code image. The build
//  (tools/gen-task-asm.ps1, tools/gen-fixups.asm) assembles each overlay at the
//  window, derives its fixups like a task body's, and appends a directory, the
//  bodies and their fixup tables after the task's own fixup table. The loader never
//  reads past that table, so the task loads the overlays itself, through fsread.lib.
//  How to use it, the rules and the costs: docs/writing-relocatable-tasks.md,
//  section 16 (Overlays).
//
//  This file holds macros only and is imported once, globally, by
//  tools/assemble-tasks.asm. A task that uses overlays:
//    - has an "overlays" object in its tools/tasks.json entry (window label, size,
//      the label of its OvManager call, one source per overlay); the generator defines
//      <name>OvWinSize, <name>OvCount and <name>OvFsName before the task's source;
//    - declares LIB_FSREAD (kReuOpen, kReuReadAt) and is not KF_REENTRANT;
//    - places the window in its resident code, with this macro and a label (the build
//      checks that what is reserved there is exactly the manifest's size):
//          myWin:  :OvWindow(myOvWinSize)
//    - instantiates the manager once, with a label, so its routines and state are
//      reachable as <label>.init, <label>.ensure, <label>.reset, <label>.depth:
//          myOvm:  :OvManager(myWin, myOvWinSize, myOvCount, myFsName, myNameLen,
//                             myBuf, 64, 0)
//      where myFsName is `.text myOvFsName` + `.byte 0` and myNameLen is the length
//      of the name in the task's header (the header's +12 byte);
//    - calls <label>.init once at startup (C=1: no overlays -- the file is missing,
//      is another build, or has no directory) and enters overlays through stubs:
//          openPanel:  :OvEntry(myOvm.ensure, myOvm.depth, 1, panelMain, ovFailed)
//    - clears the depth on every path that resets its stack: jsr <label>.reset.
//
//  Registers: <label>.ensure takes the overlay number in A and returns C=0 with the
//  overlay in the window, or C=1 with A = OV_ERR_*; it clobbers A, X, Y and keeps
//  kPtr, srcPtr and kArg..kArg+7 as the caller had them. Interrupts stay enabled:
//  the window is private to the task's main thread.

.const OV_ERR_NOFILE = 1        // init failed: no file, another build, or no directory
.const OV_ERR_BUSY   = 2        // an overlay is on the stack: replacing it is refused
.const OV_ERR_RANGE  = 3        // no such overlay
.const OV_ERR_READ   = 4        // the file ended early or the entry is bad; the window holds none

.const OV_DIR_HEAD   = 7        // 'O','V', stamp (2), count (1), window size (2)
.const OV_ENTRY      = 8        // body offset, body length, table offset, fixup count
.const OV_ORIGIN_PAGE = $51     // the code's page in the base assembly ($5000 origin + 256)

// ------------------------------------------------------------------------------
//  OvManager -- the per-task manager: state, init, ensure, reset
//    win      the window's first byte (a label in the task's resident code)
//    winSize  its size in bytes (the generator's <name>OvWinSize)
//    count    the number of overlays (the generator's <name>OvCount)
//    fsName   the task's FS name, NUL-terminated, screen codes (<name>OvFsName)
//    nameLen  the length of the name in the task's header
//    buf      a buffer for the header and the fixup tables
//    bufSize  its size: at least 17 + nameLen and 16; an even number up to 256
//    hook     a routine called after every change, or 0 for none (a task that
//             lends buf from a cache of its own empties the cache there)
// ------------------------------------------------------------------------------
.macro OvManager(win, winSize, count, fsName, nameLen, buf, bufSize, hook) {
    .assert "OvManager: the buffer holds the header", bufSize >= 17 + nameLen, true
    .assert "OvManager: the buffer is 16-256 bytes and even", bufSize >= 16 && bufSize <= 256 && (bufSize & 1) == 0, true
    .assert "OvManager: 1-31 overlays", count >= 1 && count <= 31, true
    .const CHUNK = bufSize / 2              // fixups per read

// --- init: open the task's own file, find and check the directory, find the delta ---
//  C=0 overlays available; C=1 not (ok stays 0, every entry refuses with OV_ERR_NOFILE).
initNoEarly:                    // the early checks' exit: init is longer than a branch reaches
    sec
    rts
init:
    lda #0
    sta ok
    lda #<fsName
    sta kArg
    lda #>fsName
    sta kArg+1
    lda #<rec
    sta kPtr
    lda #>rec
    sta kPtr+1
    jsr kReuOpen
    bcs initNoEarly
    // the header: code size (+5/+6) and the fixup count (+13+nameLen)
    lda #0
    sta kArg+2
    sta kArg+3
    sta kArg+7
    lda #17 + nameLen
    sta kArg+6
    lda #<buf
    sta kPtr
    lda #>buf
    sta kPtr+1
    jsr read
    bcs initNoEarly
    lda kArg+6
    cmp #17 + nameLen
    bne initNoEarly
    // dir = 256 + code size + 2 x fixup count + 2
    lda buf+13+nameLen
    asl
    sta dir
    lda buf+14+nameLen
    rol
    sta dir+1
    clc
    lda dir
    adc buf+5
    sta dir
    lda dir+1
    adc buf+6
    sta dir+1
    clc
    lda dir
    adc #2
    sta dir
    lda dir+1
    adc #1
    sta dir+1
    // the directory's head: 'O','V', the stamp, the count, the window size
    lda dir
    sta kArg+2
    lda dir+1
    sta kArg+3
    lda #OV_DIR_HEAD
    sta kArg+6
    lda #0
    sta kArg+7
    lda #<buf
    sta kPtr
    lda #>buf
    sta kPtr+1
    jsr read
    bcs initNo
    lda kArg+6
    cmp #OV_DIR_HEAD
    bne initNo
    lda buf
    cmp #$4F                    // 'O'
    bne initNo
    lda buf+1
    cmp #$56                    // 'V'
    bne initNo
    lda buf+2
    cmp stamp
    bne initNo
    lda buf+3
    cmp stamp+1
    bne initNo
    lda buf+4
    cmp #count
    bne initNo
    lda buf+5
    cmp #<winSize
    bne initNo
    lda buf+6
    cmp #>winSize
    bne initNo
    // the delta: the page the loader put the code at, less the assembled page
    lda #SYS_GETTID
    jsr syscall
    tax
    lda taskHi,x
    sec
    sbc #OV_ORIGIN_PAGE
    sta delta
    lda #1
    sta ok
    clc
    rts
initNo:
    sec
    rts

// --- ensure: A = the overlay wanted; C=0 in the window, C=1 refused (A = OV_ERR_*) ---
ensure:
    cmp res
    bne change
    clc
    rts
change:
    ldx ok
    bne okFile
    lda #OV_ERR_NOFILE
    sec
    rts
okFile:
    ldx depth
    beq notBusy
    lda #OV_ERR_BUSY
    sec
    rts
notBusy:
    cmp #count
    bcc inRange
    lda #OV_ERR_RANGE
    sec
    rts
failA:                          // the entry and body checks' exit: ensure is longer than a branch reaches
    jmp fail
inRange:
    sta want
    ldx #7
saveArg:
    lda kArg,x
    sta save+4,x
    dex
    bpl saveArg
    lda kPtr
    sta save
    lda kPtr+1
    sta save+1
    lda srcPtr
    sta save+2
    lda srcPtr+1
    sta save+3
    lda #$FF
    sta res                     // the window is not a complete overlay from here
    // the directory entry: dir + 7 + 8 x want
    lda want
    asl
    asl
    asl
    clc
    adc #OV_DIR_HEAD
    clc
    adc dir
    sta kArg+2
    lda dir+1
    adc #0
    sta kArg+3
    lda #OV_ENTRY
    sta kArg+6
    lda #0
    sta kArg+7
    lda #<entry
    sta kPtr
    lda #>entry
    sta kPtr+1
    jsr read
    bcs failA
    lda kArg+6
    cmp #OV_ENTRY
    bne failA
    // the body: at most the window's size, read whole
    lda entry+3
    cmp #>winSize
    bcc lenOk
    bne failA
    lda entry+2
    cmp #<winSize
    beq lenOk
    bcs failA
lenOk:
    lda entry
    sta kArg+2
    lda entry+1
    sta kArg+3
    lda entry+2
    sta kArg+6
    lda entry+3
    sta kArg+7
    lda #<win
    sta kPtr
    lda #>win
    sta kPtr+1
    jsr read
    bcs failB
    lda kArg+6
    cmp entry+2
    bne failB
    lda kArg+7
    cmp entry+3
    bne failB
    // the fixups, a buffer at a time
    lda entry+4
    sta fpos
    lda entry+5
    sta fpos+1
    lda entry+6
    sta fleft
    lda entry+7
    sta fleft+1
chunkLoop:
    lda fleft
    ora fleft+1
    bne chunkGo
    lda want
    sta res
    .if (hook != 0) {
        jsr hook
    }
    jsr restore
    clc
    rts
failB:                          // the body checks' exit, as failA
    jmp fail
chunkGo:
    lda fleft+1
    bne chunkFull
    lda fleft
    cmp #CHUNK
    bcc chunkPart
chunkFull:
    lda #CHUNK
chunkPart:
    sta chunk
    asl
    sta kArg+6
    lda #0
    rol
    sta kArg+7
    lda fpos
    sta kArg+2
    lda fpos+1
    sta kArg+3
    lda #<buf
    sta kPtr
    lda #>buf
    sta kPtr+1
    jsr read
    bcs fail
    lda chunk
    asl
    cmp kArg+6                  // a short read is a damaged file
    bne fail
    // fpos += 2 x chunk; fleft -= chunk
    clc
    lda fpos
    adc kArg+6
    sta fpos
    lda fpos+1
    adc kArg+7
    sta fpos+1
    sec
    lda fleft
    sbc chunk
    sta fleft
    lda fleft+1
    sbc #0
    sta fleft+1
    // apply: kPtr = the window's page plus the offset's high byte, Y = its low byte
    lda #<buf
    sta srcPtr
    lda #>buf
    sta srcPtr+1
    ldx chunk
apply:
    ldy #1
    lda (srcPtr),y              // offset high byte
    cmp entry+3                 // the offset is inside the body
    bcc offOk
    bne fail
    dey
    lda (srcPtr),y
    cmp entry+2
    bcs fail
    ldy #1
    lda (srcPtr),y
offOk:
    clc
    adc #>win
    sta kPtr+1
    lda #<win
    sta kPtr
    ldy #0
    lda (srcPtr),y              // offset low byte
    tay
    lda (kPtr),y
    clc
    adc delta
    sta (kPtr),y
    clc
    lda srcPtr
    adc #2
    sta srcPtr
    bcc nextFix
    inc srcPtr+1
nextFix:
    dex
    bne apply
    jmp chunkLoop
fail:
    jsr restore
    lda #OV_ERR_READ
    sec
    rts

// --- reset: every path that resets the task's stack calls it ---
reset:
    lda #0
    sta depth
    rts

// --- helpers ---
read:                           // kReuReadAt on the task's own file record
    lda #<rec
    sta kArg
    lda #>rec
    sta kArg+1
    jmp kReuReadAt
restore:
    ldx #7
restArg:
    lda save+4,x
    sta kArg,x
    dex
    bpl restArg
    lda save
    sta kPtr
    lda save+1
    sta kPtr+1
    lda save+2
    sta srcPtr
    lda save+3
    sta srcPtr+1
    rts

// --- state: in the code image, so a load or a cold restart resets it ---
res:    .byte $FF               // the overlay in the window ($FF: none)
depth:  .byte 0                 // overlay entries on the stack
delta:  .byte 0                 // the code's page now, less its assembled page
ok:     .byte 0                 // init found and checked the file
want:   .byte 0
chunk:  .byte 0
dir:    .word 0                 // the directory's file offset
fpos:   .word 0
fleft:  .word 0
rec:    .fill 5, 0              // kReuOpen's record of the task's own file
entry:  .fill OV_ENTRY, 0       // the directory entry being loaded
save:   .fill 12, 0             // kPtr, srcPtr, kArg..kArg+7
stamp:  .word 0                 // the build stamp, written by gen-fixups.asm
}

// ------------------------------------------------------------------------------
//  OvWindow -- the window: `size` bytes, assembled empty. Call it with a label; the
//  label's `.end` is the byte after it, which the build compares with the manifest.
// ------------------------------------------------------------------------------
.macro OvWindow(size) {
    .fill size, 0
end:
}

// ------------------------------------------------------------------------------
//  OvEntry -- a resident stub: make overlay `id` resident, then call `target` in it
//    ensure, depth  <manager>.ensure and <manager>.depth
//    fail           the task's routine for a refused entry, entered with A = OV_ERR_*
//  A and the flags reach `target` as the stub's caller had them; X and Y do not when
//  the overlay changes. `target`'s A and flags come back to the caller.
// ------------------------------------------------------------------------------
.macro OvEntry(ensure, depth, id, target, fail) {
    php
    pha
    lda #id
    jsr ensure
    bcc in
    tax                         // the error code
    pla
    pla
    txa
    jmp fail
in:
    pla
    plp
    inc depth
    jsr target
    php
    dec depth
    plp
    rts
}
