// ==========================================
//  overlay.inc -- task overlays: the manager and the entry stub
// ==========================================
//  A task keeps code it runs rarely in the REU, appended to its own task file, and
//  copies one overlay at a time into a window inside its code image. The build
//  (tools/gen-task-asm.ps1, tools/gen-fixups.asm) assembles each overlay at the
//  window, derives its fixups like a task body's, and appends a directory, the
//  bodies and their fixup tables after the task's own fixup table. The loader never
//  reads past that table, so the task loads the overlays itself: it finds its file
//  once with the kernel's resident kReuFindFile and then reads it with its own REU
//  transfers, programmed as the kernel programs them -- no library is involved.
//  How to use it, the rules and the costs: docs/writing-relocatable-tasks.md,
//  section 16 (Overlays).
//
//  This file holds macros only and is imported once, globally, by
//  tools/assemble-tasks.asm. A task that uses overlays:
//    - has an "overlays" object in its tools/tasks.json entry (the window's size, the
//      label of its OvManager call, one source per overlay); the generator defines
//      <name>OvWinSize, <name>OvCount and <name>OvFsName before the task's source;
//    - is not KF_REENTRANT (its instances would share one window);
//    - instantiates the manager once, in its resident code, with that label:
//          myOvm:  :OvManager(myOvWinSize, myOvCount, myFsName, myNameLen, myBuf, 64, 0)
//      where myFsName is `.text myOvFsName` + `.byte 0` and myNameLen is the length
//      of the name in the task's header (the header's +12 byte). The manager
//      reserves the window itself, as myOvm.win;
//    - calls myOvm.init once at startup (C=1: no overlays -- the file is missing,
//      is another build, or has no directory) and enters overlays through stubs:
//          openPanel:  :OvEntry(myOvm.ensure, myOvm.depth, 1, panelMain, ovFailed)
//    - clears the depth on every path that resets its stack: jsr myOvm.reset.
//
//  Registers: <label>.ensure takes the overlay number in A and returns C=0 with the
//  overlay in the window, or C=1 with A = OV_ERR_*; it clobbers A, X, Y, touches no
//  kernel scratch (kArg, srcPtr) and gives kPtr back as the caller had it. <label>.init
//  clobbers A, X, Y, kArg and kArg+1. Interrupts stay enabled between transfers: the
//  window is private to the task's main thread, and each transfer's register set-up
//  runs under sei.

.const OV_ERR_NOFILE = 1        // init failed or was not run: no file, another build, no directory
.const OV_ERR_BUSY   = 2        // an overlay is on the stack: replacing it is refused
.const OV_ERR_RANGE  = 3        // no such overlay
.const OV_ERR_READ   = 4        // the file ended early or the entry is bad; the window holds none

.const OV_DIR_HEAD   = 7        // 'O','V', stamp (2), count (1), window size (2)
.const OV_ENTRY      = 8        // body offset, body length, table offset, fixup count
.const OV_ORIGIN_PAGE = $51     // the code's page in the base assembly ($5000 origin + 256)
.const OV_RES_INIT   = $FE      // res: the window still holds init (no overlay number is this high)

// ------------------------------------------------------------------------------
//  OvManager -- the per-task manager: state, init, ensure, reset, and the window
//    winSize  the window's size in bytes (the generator's <name>OvWinSize); at
//             least the size of init, which runs from the window (asserted)
//    count    the number of overlays (the generator's <name>OvCount)
//    fsName   the task's FS name, NUL-terminated, screen codes (<name>OvFsName)
//    nameLen  the length of the name in the task's header
//    buf      a buffer for the header and the fixup tables
//    bufSize  its size: at least 17 + nameLen and 16; an even number up to 256
//    hook     a routine called after every change, or 0 for none (a task that
//             lends buf from a cache of its own empties the cache there)
//
//  init's work is assembled into the window: the window is empty until the first
//  overlay arrives, and init runs once before that. A load or a cold restart puts
//  it back (res = OV_RES_INIT); init refuses (C=1) once a change has begun to
//  overwrite it.
// ------------------------------------------------------------------------------
.macro OvManager(winSize, count, fsName, nameLen, buf, bufSize, hook) {
    .assert "OvManager: the buffer holds the header", bufSize >= 17 + nameLen, true
    .assert "OvManager: the buffer is 16-256 bytes and even", bufSize >= 16 && bufSize <= 256 && (bufSize & 1) == 0, true
    .assert "OvManager: 1-31 overlays", count >= 1 && count <= 31, true
    .const CHUNK = bufSize / 2              // fixups per read

// --- init: the resident entry; the work runs from the window while it holds it ---
init:
    lda res
    cmp #OV_RES_INIT
    bne initNo
    jmp winInit
initNo:
    sec
    rts

// --- the refusals: one exit, entered at the code ---
errNoFile:
    lda #OV_ERR_NOFILE
    .byte $2c                   // bit abs: skips the next lda
errBusy:
    lda #OV_ERR_BUSY
    .byte $2c
errRange:
    lda #OV_ERR_RANGE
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
    beq errNoFile
    ldx depth
    bne errBusy
    cmp #count
    bcs errRange
    sta want
    lda kPtr                    // the one caller register a change uses
    pha
    lda kPtr+1
    pha
    lda #$FF
    sta res                     // from here the window holds no complete overlay, nor init
    // the directory entry: dir + 7 + 8 x want (want < 32, so no carry out of the asl)
    lda want
    asl
    asl
    asl
    adc #OV_DIR_HEAD
    adc dir
    sta entReq
    lda dir+1
    adc #0
    sta entReq+1
    ldx #entReq - rq
    lda #<entry
    ldy #>entry
    jsr readAt
    bcs fail
    // the body: at most the window's size (C=1 when winSize >= its length)
    lda #<winSize
    cmp entry+2
    lda #>winSize
    sbc entry+3
    bcc fail
    ldx #entry - rq             // the entry's first four bytes: the body's offset, length
    lda #<win
    ldy #>win
    jsr readAt
    bcc fixups
// the exits sit here, in the middle of ensure, so every branch reaches them
fail:
    pla
    sta kPtr+1
    pla
    sta kPtr
    lda #OV_ERR_READ
    sec
    rts
done:
    lda want
    sta res
    .if (hook != 0) {
        jsr hook
    }
    pla
    sta kPtr+1
    pla
    sta kPtr
    clc
    rts
    // the fixups, a buffer at a time
fixups:
    lda entry+4
    sta fixReq
    lda entry+5
    sta fixReq+1
    lda entry+6
    sta fleft
    lda entry+7
    sta fleft+1
chunkLoop:
    lda fleft
    ora fleft+1
    beq done
    ldx #CHUNK
    lda fleft+1
    bne chunkSet
    cpx fleft
    bcc chunkSet                // more than a buffer left
    ldx fleft
chunkSet:
    stx chunk
    txa
    asl
    sta fixReq+2
    lda #0
    rol
    sta fixReq+3
    ldx #fixReq - rq
    lda #<buf
    ldy #>buf
    jsr readAt
    bcs fail
    sec
    lda fleft
    sbc chunk
    sta fleft
    lda fleft+1
    sbc #0
    sta fleft+1
    ora fleft
    beq lastChunk               // the last buffer: no next read to position
    clc                         // the next read starts after this one
    lda fixReq
    adc fixReq+2
    sta fixReq
    lda fixReq+1
    adc fixReq+3
    sta fixReq+1
lastChunk:
    // apply: kPtr = the window plus the offset's high byte, Y = its low byte; X walks
    // the buffer two bytes a fixup and stops at the read's length (256 wraps X to 0)
    lda #<win
    sta kPtr
    ldx #0
apply:
    lda buf+1,x                 // offset high byte
    cmp entry+3                 // the offset is inside the body
    bcc offOk
    bne badOffset
    lda buf,x
    cmp entry+2
    bcs badOffset
    lda buf+1,x                 // C=0 on both ways in
offOk:
    adc #>win
    sta kPtr+1
    ldy buf,x                   // offset low byte
    lda (kPtr),y
    clc
    adc delta
    sta (kPtr),y
    inx
    inx
    cpx fixReq+2
    bne apply
    jmp chunkLoop
badOffset:                      // an offset outside the body: a damaged file
    jmp fail

// --- reset: every path that resets the task's stack calls it ---
reset:
    lda #0
    sta depth
    rts

// --- readAt: REU transfers from the task's own file. X = a request (position, length)
//     as an offset from rq; A/Y = the destination. C=1 when the request runs past the
//     end of the file (nothing is read). The registers are programmed under sei, as the
//     kernel programs them, and in immediate mode the REU holds the CPU until the last
//     byte has moved, so nothing polls. A request that crosses the end of a 64 KB bank
//     is two transfers, the second with its bank written whole: one transfer across a
//     512 KB step would carry into the wrong bank (docs/c64_1750_REU_programming_guide.md).
//     The bank is never read back from $DF06. ---
readAt:
    php
    sei
    sta $df02                   // C64 address
    sta rdC64
    sty $df03
    sty rdC64+1
    clc                         // the request's end must not pass the file's
    lda rq,x
    adc rq+2,x
    tay
    lda rq+1,x
    adc rq+3,x
    cmp fsize+1
    bcc rdIn
    bne rdOut
    cpy fsize
    bcc rdIn
    beq rdIn
rdOut:
    plp
    sec
    rts
rdIn:
    lda rq+2,x                  // length
    sta $df07
    lda rq+3,x
    sta $df08
    clc                         // REU address = the file's base + the position
    lda fbase
    adc rq,x
    sta $df04
    tay
    lda fbase+1
    adc rq+1,x
    sta $df05
    sta rdHi
    lda fbase+2
    adc #0
    sta $df06
    sta rdBank
    clc                         // past the bank's end? address + length > $10000
    tya
    adc rq+2,x
    sta rdEx                    // with C=1: the bytes past the end
    lda rdHi
    adc rq+3,x
    sta rdEx+1
    bcc rdOne
    ora rdEx
    bne rdSplit                 // (exactly at the end is still one transfer)
rdOne:
    lda #0
    sta $df0a                   // both addresses count up
    lda #$91                    // REU -> C64, now
    sta $df01
    plp
    clc
    rts
rdSplit:                        // up to the bank's end, then the rest from the next bank
    sec
    lda rq+2,x
    sbc rdEx
    sta $df07
    sta rdFirst
    lda rq+3,x
    sbc rdEx+1
    sta $df08
    sta rdFirst+1
    lda #0
    sta $df0a
    lda #$91
    sta $df01
    clc
    lda rdC64
    adc rdFirst
    sta $df02
    lda rdC64+1
    adc rdFirst+1
    sta $df03
    lda #0
    sta $df04
    sta $df05
    ldy rdBank                  // the next bank, written whole -- never read back from $DF06
    iny
    sty $df06
    lda rdEx
    sta $df07
    lda rdEx+1
    sta $df08
    jmp rdOne

// --- state: in the code image, so a load or a cold restart resets it ---
res:    .byte OV_RES_INIT       // the overlay in the window; OV_RES_INIT: init, $FF: none
depth:  .byte 0                 // overlay entries on the stack
ok:     .byte 0                 // init found and checked the file
delta:  .byte 0                 // the code's page now, less its assembled page
want:   .byte 0
chunk:  .byte 0
fleft:  .word 0                 // fixups still to apply
fbase:  .fill 3, 0              // the task file's REU address
fsize:  .word 0                 // its size
rdC64:  .word 0                 // readAt, for a split transfer: the C64 address,
rdHi:   .byte 0                 //   the REU address's high byte,
rdBank: .byte 0                 //   the bank,
rdEx:   .word 0                 //   the bytes past the bank's end,
rdFirst: .word 0                //   and the bytes before it
head:   .byte $4F, $56          // the directory head this build expects: 'O','V',
stamp:  .word 0                 //   the build stamp (written by gen-fixups.asm),
        .byte count             //   the overlay count
        .word winSize           //   and the window's size
// the read requests: position, length (offsets from rq, under 256)
rq:
hdrReq: .word 0, 17 + nameLen   // the header, up to the fixup count
dir:    .word 0, OV_DIR_HEAD    // the directory's head (dir: its file offset)
entReq: .word 0, OV_ENTRY       // one directory entry
entry:  .fill OV_ENTRY, 0       // the entry read; its first four bytes: the body's request
fixReq: .word 0, 0              // a buffer of fixups

// --- the window: assembled holding init's work ---
win:
wiNoEarly:                      // init's early exit: init is longer than a branch reaches
    sec
    rts
winInit:
    lda #<fsName
    sta kArg
    lda #>fsName
    sta kArg+1
    jsr kReuFindFile            // resident: reuFsPtr = the file's FS offset, reuFsRemain its size
    bcs wiNoEarly
    clc                         // the REU address: the FS data base + the offset
    lda reuFsPtr
    adc reuFsDataBaseLo
    sta fbase
    lda reuFsPtr+1
    adc reuFsDataBaseHi
    sta fbase+1
    lda reuFsPtr+2
    adc reuFsDataBaseBank
    sta fbase+2
    lda reuFsRemain
    sta fsize
    lda reuFsRemain+1
    sta fsize+1
    ldx #hdrReq - rq
    lda #<buf
    ldy #>buf
    jsr readAt
    bcs wiNoEarly
    // dir = 256 + code size + 2 x fixup count + 2 (no carries: the file is under 32 KB)
    lda buf+13+nameLen
    asl
    sta dir
    lda buf+14+nameLen
    rol
    sta dir+1
    lda dir
    adc buf+5
    sta dir
    lda dir+1
    adc buf+6
    sta dir+1
    lda dir
    adc #2
    sta dir
    lda dir+1
    adc #1
    sta dir+1
    ldx #dir - rq
    lda #<buf
    ldy #>buf
    jsr readAt
    bcs wiNo
    ldx #OV_DIR_HEAD - 1        // magic, stamp, count, window size: as this build expects
wiHead:
    lda buf,x
    cmp head,x
    bne wiNo
    dex
    bpl wiHead
    lda #SYS_GETTID
    jsr syscall
    tax
    lda taskHi,x
    sec
    sbc #OV_ORIGIN_PAGE
    sta delta
    inc ok
    clc
    rts
wiNo:
    sec
    rts
    .assert "OvManager: init fits the window", (* - win) <= winSize, true
    .fill winSize - (* - win), 0
winEnd:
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
