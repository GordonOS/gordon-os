// ==========================================
//  overlay.asm -- dynamic library "overlay.lib" (lib 13, 2 entries)
// ==========================================
//  Loads a task's overlays: code the task keeps in the REU, in overlay files beside
//  its task file (<stem>.ovl, which holds the directory, then <stem>.ov1 .. .ov9, up
//  to 64 KB each), and copies one at a time into a window inside its code image
//  (src/tasks/overlay.inc is the task side; docs/lib-overlay.md is this library's
//  reference; how a task uses it: docs/writing-relocatable-tasks.md section 16).
//
//      kOvInit      X/Y = the task's control block (OVB_* in overlay.inc)
//                   -> C=0 overlays available; C=1 not (an overlay file is missing,
//                   is another build's, or is not one). Sets each file's REU address
//                   and size, OVB_DELTA and OVB_OK.
//      kOvChange    A = the overlay, X/Y = the control block
//                   -> C=0 the overlay is in the window, relocated by the task's page
//                   delta; C=1 refused, A = OV_ERR_*. The task answers the case where
//                   the overlay is already resident itself, so this runs only for a
//                   change.
//  Both clobber A, X, Y and kArg..kArg+7, and give kPtr and srcPtr back as the
//  caller had them.
//
//  SHARED BY EVERY TASK THAT USES OVERLAYS, so it is reentrant: a task can be
//  preempted in the middle of a change and another task can start its own. What a
//  call carries from one step to the next lives in the calling task's control block,
//  its kArg block and its kPtr/srcPtr -- all per task, the scheduler saves them -- and
//  the library's own bytes (the fixup buffer, a read's scratch) are used only with
//  interrupts off, from the set-up of a read to the end of what uses its result. So a
//  change keeps interrupts off while it reads a directory entry and moves the body
//  (the REU holds the CPU for the body anyway), and for each buffer of 32 fixups.
//  A kernel call may use srcPtr (kReuFindFile's name compare, the syscall dispatch),
//  so the block's pointer is kept on the stack across each one.
//
//  THE REU, as the kernel drives it (docs/c64_1750_REU_programming_guide.md): each
//  file is found once with the resident kReuFindFile, and every read programs an
//  immediate REU-to-C64 transfer; the REU holds the CPU until the last byte has moved,
//  so nothing polls. The bank is never read back from $DF06, and a read that crosses
//  the end of a 64 KB bank is two transfers, the second with its bank written whole --
//  one transfer across a 512 KB step would land 512 KB lower. A read never passes the
//  end of its file.
//
//  LAZY: a task's first kOvInit loads the library.
//  All labels inside the ovl namespace (one global KickAssembler namespace).

.encoding "screencode_mixed"

// (kernel aliases + overlay.inc constants are imported globally by
//  tools/assemble-tasks.asm -- do not re-declare them here.)

ovlBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE        // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word ovlEnd - ovlCode       // +5:  code size
    .byte 0, 0, 0                // +7:  data size, ZP base, ZP len (libs: none)
    .word 0                      // +10: reserved (libs consume no libMask)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte ovlNameEnd - ovlName   // +13: name len
ovlName:
    .text "overlay"
ovlNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(ovlBinStart)

ovlCode:
    .word ovl.init               // entry table: call 54 (kOvInit)
    .word ovl.change             //              call 55 (kOvChange)

.namespace ovl {

.const CHUNK = 32               // fixups a buffer
.const BUF   = CHUNK * 2

// a branch to a label further than a branch reaches
.macro BcsFar(target) {
    bcc skip
    jmp target
skip:
}
.macro BccFar(target) {
    bcs skip
    jmp target
skip:
}
.macro BneFar(target) {
    beq skip
    jmp target
skip:
}

// ------------------------------------------------------------------------------
//  init -- X/Y = the control block
// ------------------------------------------------------------------------------
initNo:                         // a file is missing: before init, where its branch reaches
    sec
    jmp leave
init:
    lda srcPtr                  // the caller's kPtr and srcPtr, given back at leave
    pha
    lda srcPtr+1
    pha
    lda kPtr
    pha
    lda kPtr+1
    pha
    stx srcPtr
    sty srcPtr+1
    lda #0
    ldy #OVB_OK
    sta (srcPtr),y
    ldy #OVB_WANT               // the file being found (the block's spare byte, per task)
    sta (srcPtr),y
    ldy #OVB_NAMES              // kPtr walks the names, NUL-terminated, in file order
    lda (srcPtr),y
    sta kPtr
    iny
    lda (srcPtr),y
    sta kPtr+1
findLoop:
    lda kPtr
    sta kArg
    lda kPtr+1
    sta kArg+1
    lda srcPtr                  // kReuFindFile's name compare uses srcPtr, and it may use
    pha                         //   kPtr: keep both across it
    lda srcPtr+1
    pha
    lda kPtr
    pha
    lda kPtr+1
    pha
    jsr kReuFindFile            // resident: reuFsPtr = the FS offset, reuFsRemain the size
    pla                         // (pla leaves C alone)
    sta kPtr+1
    pla
    sta kPtr
    pla
    sta srcPtr+1
    pla
    sta srcPtr
    bcs initNo
    ldy #OVB_WANT               // Y = OVB_FILE + 5 x the file
    lda (srcPtr),y
    asl
    asl
    adc (srcPtr),y
    adc #OVB_FILE
    tay
    clc                         // its REU address: the FS data base + the offset
    lda reuFsPtr
    adc reuFsDataBaseLo
    sta (srcPtr),y
    iny
    lda reuFsPtr+1
    adc reuFsDataBaseHi
    sta (srcPtr),y
    iny
    lda reuFsPtr+2
    adc reuFsDataBaseBank
    sta (srcPtr),y
    iny
    lda reuFsRemain             // and its size
    sta (srcPtr),y
    iny
    lda reuFsRemain+1
    sta (srcPtr),y
    ldy #0                      // past this name and its NUL
skipName:
    lda (kPtr),y
    beq nameEnd
    iny
    bne skipName
nameEnd:
    iny
    tya
    clc
    adc kPtr
    sta kPtr
    bcc nextFile
    inc kPtr+1
nextFile:
    ldy #OVB_WANT
    lda (srcPtr),y
    clc
    adc #1
    sta (srcPtr),y
    ldy #OVB_FILES
    cmp (srcPtr),y
    bcc findLoop
    // every file found: the first's directory head, then each further file's head
    php
    sei
    lda #0
    sta rqFile
    sta rqPos
    sta rqPos+1
    sta rqLen+1
    lda #OV_DIR_HEAD
    sta rqLen
    lda #<buf
    ldy #>buf
    jsr read
    :BcsFar(initNoI)
    ldx #OV_DIR_HEAD - 1        // magic, stamp, count, window size, file count
    ldy #OVB_HEAD + OV_DIR_HEAD - 1
headLoop:
    lda buf,x
    cmp (srcPtr),y
    :BneFar(initNoI)
    dey
    dex
    bpl headLoop
fileHead:
    inc rqFile                  // each further file starts 'O','V' + the stamp
    lda rqFile
    ldy #OVB_FILES
    cmp (srcPtr),y
    bcs headsOk
    lda #OV_FILE_HEAD
    sta rqLen
    lda #<buf
    ldy #>buf
    jsr read
    bcs initNoI
    ldx #OV_FILE_HEAD - 1
    ldy #OVB_HEAD + OV_FILE_HEAD - 1
fileHeadLoop:
    lda buf,x
    cmp (srcPtr),y
    bne initNoI
    dey
    dex
    bpl fileHeadLoop
    bmi fileHead
headsOk:
    plp
    lda srcPtr                  // the syscall dispatch uses srcPtr too
    pha
    lda srcPtr+1
    pha
    lda #SYS_GETTID             // the delta: the page the loader put the code at,
    jsr syscall                 //   less its assembled page
    tax
    pla
    sta srcPtr+1
    pla
    sta srcPtr
    lda taskHi,x
    sec
    sbc #OV_ORIGIN_PAGE
    ldy #OVB_DELTA
    sta (srcPtr),y
    lda #1
    ldy #OVB_OK
    sta (srcPtr),y
    clc
    jmp leave
initNoI:
    plp
    sec
    jmp leave

// --- change's refusals: before it, where its first branches reach them ---
failI:
    plp
fail:
    lda #OV_ERR_READ
    .byte $2c                   // bit abs: skips the next lda
errNoFile:
    lda #OV_ERR_NOFILE
    .byte $2c
errBusy:
    lda #OV_ERR_BUSY
    .byte $2c
errRange:
    lda #OV_ERR_RANGE
    sec
    jmp leave

// ------------------------------------------------------------------------------
//  change -- A = the overlay, X/Y = the control block
// ------------------------------------------------------------------------------
change:
    sta kArg                    // the overlay, until it is in the block
    lda srcPtr
    pha
    lda srcPtr+1
    pha
    lda kPtr
    pha
    lda kPtr+1
    pha
    stx srcPtr
    sty srcPtr+1
    ldy #OVB_OK
    lda (srcPtr),y
    beq errNoFile
    ldy #OVB_DEPTH
    lda (srcPtr),y
    bne errBusy
    lda kArg
    ldy #OVB_COUNT
    cmp (srcPtr),y
    bcs errRange
    ldy #OVB_WANT
    sta (srcPtr),y
    lda #$FF
    ldy #OVB_RES
    sta (srcPtr),y              // from here the window holds no complete overlay
    php
    sei
    lda #0                      // the directory entry, in the first file: 8 + 9 x overlay
    sta rqFile
    sta rqPos+1
    sta rqLen+1
    lda kArg
    asl
    asl
    asl
    adc kArg                    // (overlay < 32: 9 x overlay + 8 < 512)
    bcc entryLo
    inc rqPos+1
    clc
entryLo:
    adc #OV_DIR_HEAD
    sta rqPos
    bcc entryHi
    inc rqPos+1
entryHi:
    lda #OV_ENTRY
    sta rqLen
    lda #<buf
    ldy #>buf
    jsr read                    // buf: file, body offset, body length, table offset, fixups
    bcs failI
    lda buf                     // its file is one of the task's
    ldy #OVB_FILES
    cmp (srcPtr),y
    :BcsFar(failI)
    ldy #OVB_WINSIZE            // its body is at most the window's size
    lda (srcPtr),y
    cmp buf+3
    iny
    lda (srcPtr),y
    sbc buf+4
    :BccFar(failI)
    lda buf                     // what the fixups need, per task: kArg+0 the file,
    sta kArg                    //   +1/2 the body's length, +3/4 the table's next
    sta rqFile                  //   position, +5/6 the fixups left
    lda buf+3
    sta kArg+1
    sta rqLen
    lda buf+4
    sta kArg+2
    sta rqLen+1
    lda buf+5
    sta kArg+3
    lda buf+6
    sta kArg+4
    lda buf+7
    sta kArg+5
    lda buf+8
    sta kArg+6
    lda buf+1                   // the body into the window
    sta rqPos
    lda buf+2
    sta rqPos+1
    ldy #OVB_WIN
    lda (srcPtr),y
    tax
    iny
    lda (srcPtr),y
    tay
    txa
    jsr read
    :BcsFar(failI)
    plp
chunkLoop:                      // the fixups, a buffer at a time
    lda kArg+5
    ora kArg+6
    bne chunkGo
    jmp done
chunkGo:
    php
    sei
    ldx #CHUNK
    lda kArg+6
    bne chunkSet
    cpx kArg+5
    bcc chunkSet                // more than a buffer left
    ldx kArg+5
chunkSet:
    stx chunk
    txa
    asl
    sta rqLen
    lda #0
    sta rqLen+1
    lda kArg
    sta rqFile
    lda kArg+3
    sta rqPos
    lda kArg+4
    sta rqPos+1
    lda #<buf
    ldy #>buf
    jsr read
    :BcsFar(failI)
    clc                         // the next buffer starts after this one
    lda kArg+3
    adc rqLen
    sta kArg+3
    bcc posDone
    inc kArg+4
posDone:
    sec
    lda kArg+5
    sbc chunk
    sta kArg+5
    bcs leftDone
    dec kArg+6
leftDone:
    ldy #OVB_DELTA              // apply: kPtr = the window plus the offset's high byte,
    lda (srcPtr),y              //   Y = its low byte; X walks the buffer two bytes a fixup
    sta delta
    ldy #OVB_WIN
    lda (srcPtr),y
    sta kPtr
    iny
    lda (srcPtr),y
    sta winHi
    ldx #0
apply:
    lda buf+1,x                 // offset high byte
    cmp kArg+2                  // the offset is inside the body
    bcc offOk
    bne badOffset
    lda buf,x
    cmp kArg+1
    bcs badOffset
    lda buf+1,x                 // C=0 on both ways in
offOk:
    adc winHi
    sta kPtr+1
    ldy buf,x                   // offset low byte
    lda (kPtr),y
    clc
    adc delta
    sta (kPtr),y
    inx
    inx
    cpx rqLen
    bne apply
    plp
    jmp chunkLoop
badOffset:                      // an offset outside the body: a damaged file
    jmp failI
done:
    ldy #OVB_WANT
    lda (srcPtr),y
    ldy #OVB_RES
    sta (srcPtr),y
    clc
leave:                          // the caller's kPtr and srcPtr back; A and C kept
    tax
    pla
    sta kPtr+1
    pla
    sta kPtr
    pla
    sta srcPtr+1
    pla
    sta srcPtr
    txa
    rts

// ------------------------------------------------------------------------------
//  read -- one read from one of the task's overlay files, with interrupts already
//  off: rqFile = the file, rqPos/rqLen = the position and length, A/Y = the
//  destination, srcPtr = the control block. C=1 when it would run past the end of
//  the file (nothing is read).
// ------------------------------------------------------------------------------
read:
    sta $df02                   // C64 address
    sta rdC64
    sty $df03
    sty rdC64+1
    lda rqFile                  // Y = this file's slot: OVB_FILE + 5 x the file
    asl
    asl
    adc rqFile
    adc #OVB_FILE + 3           // its size, high byte at +4
    tay
    clc                         // the end must not pass the file's
    lda rqPos
    adc rqLen
    pha
    lda rqPos+1
    adc rqLen+1
    bcs rdOutP                  // past 64 KB: past any file's end
    iny
    cmp (srcPtr),y
    bcc rdInP
    bne rdOutP
    pla
    dey
    cmp (srcPtr),y
    bcc rdIn
    beq rdIn
    sec
    rts
rdOutP:
    pla
    sec
    rts
rdInP:
    dey
    pla
rdIn:
    lda rqLen                   // length
    sta $df07
    lda rqLen+1
    sta $df08
    dey                         // Y = the file's REU address, at +0
    dey
    dey
    clc                         // REU address = the file's base + the position
    lda (srcPtr),y
    adc rqPos
    sta $df04
    sta rdLo
    iny
    lda (srcPtr),y
    adc rqPos+1
    sta $df05
    sta rdHi
    iny
    lda (srcPtr),y
    adc #0
    sta $df06
    sta rdBank
    clc                         // past the bank's end? address + length > $10000
    lda rdLo
    adc rqLen
    sta rdEx                    // with C=1: the bytes past the end
    lda rdHi
    adc rqLen+1
    sta rdEx+1
    bcc rdOne
    ora rdEx
    bne rdSplit                 // (exactly at the end is still one transfer)
rdOne:
    lda #0
    sta $df0a                   // both addresses count up
    lda #$91                    // REU -> C64, now
    sta $df01
    clc
    rts
rdSplit:                        // up to the bank's end, then the rest from the next bank
    sec
    lda rqLen
    sbc rdEx
    sta $df07
    sta rdFirst
    lda rqLen+1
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

// --- the library's own bytes: used only with interrupts off ---
rqFile:  .byte 0                // a read's file,
rqPos:   .word 0                //   position in it,
rqLen:   .word 0                //   and length
rdC64:   .word 0                // a split transfer's C64 address,
rdLo:    .byte 0                //   REU address,
rdHi:    .byte 0
rdBank:  .byte 0                //   bank,
rdEx:    .word 0                //   bytes past the bank's end,
rdFirst: .word 0                //   and bytes before it
chunk:   .byte 0                // fixups in this buffer
delta:   .byte 0                // the task's page delta, for this buffer
winHi:   .byte 0                // its window's page, for this buffer
buf:     .fill BUF, 0           // a directory entry or head, a buffer of fixups
}

.label ovlEnd = *
