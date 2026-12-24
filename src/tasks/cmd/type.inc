// ==========================================
//  type.inc -- REU-FS file dump body
// ==========================================
//  Prints a file's raw screen-code bytes on the shell's shared screen.
//  Full filename comes from cmdArgsBuf (the shell's pcFgPs copies the
//  args); it is NOT extended -- "type boot.bat" shows boot.bat.
//  Streaming mirrors runbatch: 80-byte DMA windows via kReuToC64,
//  pos/size/offset kept in the instance buffer. Rendering rules:
//  CR followed by NUL = line terminator -> newline; CR followed by
//  anything else = the screen code for 'm' -> printed as a glyph; NUL
//  is skipped. A CR at the last window byte is deferred (TYPE_PEND) --
//  its follower lives in the next window. The byte cursor lives in the
//  instance buffer (not srcPtr) because kPrintChar -> kScrollScreen
//  clobbers srcPtr mid-dump.
//  taskParent/reuFs*/cmdArgsBuf come from src/tasks/kernel-data.inc
//  (imported globally by tools/assemble-tasks.asm).

.const TYPE_WIN  = 0           // 80 bytes: DMA window / entry-name buffer
.const TYPE_POS  = 80          // 2 bytes: position within the file
.const TYPE_SIZE = 82          // 2 bytes: file size
.const TYPE_OFF  = 84          // 3 bytes: file FS data offset (lo/mid/hi)
.const TYPE_SLOT = 86          // 1 byte:  directory scan slot lo
.const TYPE_LEN  = 87          // 1 byte:  window length
.const TYPE_END  = 88          // 2 bytes: window end pointer
.const TYPE_CUR  = 90          // 2 bytes: print byte cursor
.const TYPE_PEND = 92          // 1 byte:  CR deferred across a window edge
.const TYPE_OFF2 = 93          // 1 byte:  file FS data offset hi
.const TYPE_ASCII = 94         // 1 byte:  detected format: 0=screen CR+NUL, 1=ASCII
.const TYPE_REC    = 95        // 5 bytes: kDirOpenPath record

type:
    // owner = taskParent[own slot] (the shell)
    lda #SYS_GETTID
    jsr syscall                 // gettid -> A
    tax
    lda taskParent,x            // shell slot
    tax
    jsr kShareScreen            // X = shell (preserved); C=0 ok
    bcc tyScr
    lda #SYS_EXIT
    jsr syscall                 // no screen -- exit
tyScr:
    jsr kLockScreen
    lda reuFsEnabled
    cmp #$A5
    beq tyFs
    lda #<tyNoFs
    sta kPtr
    lda #>tyNoFs
    sta kPtr+1
    jsr kPrintString
    jsr kNewline; jsr kNewline
    jmp tyExit
tyFs:
    // copy the first argument token into TYPE_WIN (path up to 31 chars)
    ldy #0
tySkSp:
    lda cmdArgsBuf,y
    bne tySkChk
    jmp tyBad                   // no filename
tySkChk:
    cmp #$20
    bne tyName
    iny
    bne tySkSp
tyName:
    tya
    clc
    adc #<cmdArgsBuf
    sta srcPtr
    lda #>cmdArgsBuf
    adc #0
    sta srcPtr+1                // srcPtr = token start
    lda dataPtr
    clc
    adc #TYPE_WIN
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    ldy #0
tyCopy:
    lda (srcPtr),y
    beq tyCopyDone
    cmp #$20
    beq tyCopyDone              // trailing spaces
    cpy #31
    bcc tyCopyStore
    jmp tyBad                   // path longer than 31 chars
tyCopyStore:
    sta (kPtr),y
    iny
    bne tyCopy
tyCopyDone:
    lda #0
    sta (kPtr),y
    // resolve the explicit/cwd path through dir.lib -> record at TYPE_REC
    lda dataPtr
    clc
    adc #TYPE_WIN
    sta kArg
    lda dataPtr+1
    adc #0
    sta kArg+1
    lda dataPtr
    clc
    adc #TYPE_REC
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    jsr kDirOpenPath
    bcc tyOpened
    jmp tyNotFound
tyOpened:
    // copy the record into the streaming fields
    lda dataPtr
    clc
    adc #TYPE_REC
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    ldy #0
    lda (kPtr),y
    ldy #TYPE_SIZE
    sta (dataPtr),y
    ldy #1
    lda (kPtr),y
    ldy #TYPE_SIZE+1
    sta (dataPtr),y
    ldy #2
    lda (kPtr),y
    ldy #TYPE_OFF
    sta (dataPtr),y
    ldy #3
    lda (kPtr),y
    ldy #TYPE_OFF+1
    sta (dataPtr),y
    ldy #4
    lda (kPtr),y
    ldy #TYPE_OFF2
    sta (dataPtr),y
    jsr tyDetect
    jmp tyRun
// --- tyDetect -- detect ASCII vs screen-code text from the first window ---
//  A NUL or screen-code control byte means the CR+NUL screen-code format;
//  otherwise the file is plain ASCII (LF lines, printable bytes).
tyDetect:
    lda #0
    ldy #TYPE_ASCII
    sta (dataPtr),y
    // window len = min(80, size)
    ldy #TYPE_SIZE+1
    lda (dataPtr),y
    bne tyD80
    ldy #TYPE_SIZE
    lda (dataPtr),y
    beq tyDRts
    cmp #80
    bcc tyDlen
tyD80:
    lda #80
tyDlen:
    ldy #TYPE_LEN
    sta (dataPtr),y
    sta kArg+6
    lda #0
    sta kArg+7
    ldy #TYPE_OFF
    lda (dataPtr),y
    sta reuFsPtr
    ldy #TYPE_OFF+1
    lda (dataPtr),y
    sta reuFsPtr+1
    ldy #TYPE_OFF2
    lda (dataPtr),y
    sta reuFsPtr+2
    lda dataPtr
    sta kPtr
    lda dataPtr+1
    sta kPtr+1
    sei
    jsr kReuDmaRange
    cli
    ldy #TYPE_LEN
    lda (dataPtr),y
    tax
    ldy #0
tyDLp:
    txa
    beq tyDAscii
    dex
    lda (dataPtr),y
    beq tyDRts                  // NUL -> screen-code
    cmp #$01
    bcc tyDNext
    cmp #$1B
    bcs tyDHigh
    cmp #$0A
    beq tyDNext                 // screen j or ASCII LF
    cmp #$0D
    beq tyDNext                 // screen m or ASCII CR
    jmp tyDRts                  // screen control byte
tyDHigh:
    cmp #$61
    bcc tyDNext
    cmp #$7B
    bcs tyDNext
    jmp tyDAscii                // ASCII lowercase
tyDNext:
    iny
    jmp tyDLp
tyDAscii:
    lda #1
    ldy #TYPE_ASCII
    sta (dataPtr),y
tyDRts:
    rts

tyRun:
    ldy #TYPE_POS
    lda #0
    sta (dataPtr),y
    iny
    sta (dataPtr),y             // pos = 0
tyLine:
    // done when pos >= size (16-bit)
    ldy #TYPE_POS+1
    lda (dataPtr),y
    ldy #TYPE_SIZE+1
    cmp (dataPtr),y
    bcc tyMore
    bne tyDone
    ldy #TYPE_POS
    lda (dataPtr),y
    ldy #TYPE_SIZE
    cmp (dataPtr),y
    bcc tyMore
tyDone:
    jsr kNewline
    jsr kNewline
    jmp tyExit
tyMore:
    // window len = min(80, size - pos)
    ldy #TYPE_SIZE+1
    lda (dataPtr),y
    ldy #TYPE_POS+1
    sec
    sbc (dataPtr),y
    bne tyLen80                 // >= 256 left -> full window
    ldy #TYPE_SIZE
    lda (dataPtr),y
    ldy #TYPE_POS
    sec
    sbc (dataPtr),y
    cmp #80
    bcc tyLenSet
tyLen80:
    lda #80
tyLenSet:
    ldy #TYPE_LEN
    sta (dataPtr),y             // save length
    sei
    sta kArg+6                  // length lo
    lda #0
    sta kArg+7                  // length hi
    // reuFsPtr = offset(3) + pos(2)
    ldy #TYPE_OFF
    lda (dataPtr),y             // offset lo
    ldy #TYPE_POS
    clc
    adc (dataPtr),y             // + pos lo (carry -> mid)
    sta reuFsPtr
    ldy #TYPE_OFF+1
    lda (dataPtr),y             // offset mid
    ldy #TYPE_POS+1
    adc (dataPtr),y             // + pos hi (carry from lo chain)
    sta reuFsPtr+1
    ldy #TYPE_OFF2
    lda (dataPtr),y             // offset hi
    adc #0                      // + carry
    sta reuFsPtr+2
    lda dataPtr
    sta kPtr                    // dest = window at (dataPtr)
    lda dataPtr+1
    sta kPtr+1
    jsr kReuDmaRange
    cli
    // print the window: cursor = window start, end = start + len.
    // The cursor lives in the instance buffer because kPrintChar ->
    // kScrollScreen clobbers srcPtr/kPtr.
    lda dataPtr
    ldy #TYPE_CUR
    sta (dataPtr),y
    lda dataPtr+1
    iny
    sta (dataPtr),y             // cursor = dataPtr
    ldy #TYPE_LEN
    lda (dataPtr),y
    clc
    adc dataPtr
    ldy #TYPE_END
    sta (dataPtr),y             // end lo
    lda dataPtr+1
    adc #0
    iny
    sta (dataPtr),y             // end hi
tyPrLp:
    jsr tyBreakCheck
    bcs tyDone
    ldy #TYPE_CUR+1
    lda (dataPtr),y             // cursor hi
    ldy #TYPE_END+1
    cmp (dataPtr),y             // end hi
    beq tyPrChkLo
    jmp tyPrGo                  // cursor hi < end hi -> print (jmp: out of range)
tyPrChkLo:
    ldy #TYPE_CUR
    lda (dataPtr),y             // cursor lo
    ldy #TYPE_END
    cmp (dataPtr),y             // end lo
    beq tyPrDone
    jmp tyPrGo                  // cursor lo < end lo -> print
tyPrDone:
    jmp tyNextWin               // cursor == end -> window done
tyPrGo:
    ldy #TYPE_CUR
    lda (dataPtr),y
    sta kPtr
    ldy #TYPE_CUR+1
    lda (dataPtr),y
    sta kPtr+1                  // kPtr = cursor
    ldy #0
    lda (kPtr),y                // byte
    pha
    ldy #TYPE_ASCII
    lda (dataPtr),y
    beq tyPrScrGo
    pla                         // ASCII byte
    beq tyAdvance               // NUL -> skip
    cmp #$0A
    beq tyNewline               // LF -> newline
    cmp #$0D
    beq tyAdvance               // CR -> skip
    cmp #$09
    bne tyAscNotTab
    lda #$20                    // tab -> one space
tyAscNotTab:
    cmp #$61
    bcc tyPrintIt
    cmp #$7B
    bcs tyPrintIt
    sec
    sbc #$60                    // ASCII lowercase -> screen code
    jmp tyPrintIt
tyPrScrGo:
    ldy #TYPE_PEND
    lda (dataPtr),y             // CR deferred from the previous window?
    beq tyPrGoByte
    lda #0
    sta (dataPtr),y
    pla
    bne tyPendM                 // pending CR was followed by real text
    jmp tyNewline               // CR+NUL split at the window edge
tyPendM:                        // pending CR was an 'm'
    pha
    lda #$0D
    jsr kPrintChar
    pla
    jmp tyPrintIt
tyPrGoByte:
    pla
    cmp #$0D
    bne tyChkNul
    // CR -- the window's LAST byte cannot be decided here (its follower
    // is in the next window) -> defer it.
    ldy #TYPE_CUR
    lda (dataPtr),y
    clc
    adc #1
    ldy #TYPE_END
    cmp (dataPtr),y
    bne tyCrLook
    ldy #TYPE_CUR+1
    lda (dataPtr),y
    adc #0
    ldy #TYPE_END+1
    cmp (dataPtr),y
    bne tyCrLook
    ldy #TYPE_PEND
    lda #1
    sta (dataPtr),y
    jmp tyAdvance
tyCrLook:                       // the next byte decides the CR's meaning
    ldy #1
    lda (kPtr),y
    beq tyNewline               // CR+NUL = line terminator
    ldy #0
    lda (kPtr),y                // reload the CR -- print IT, not the lookahead
    jmp tyPrintIt               // CR = 'm' glyph
tyChkNul:
    cmp #0
    beq tyAdvance               // NUL -> skip
tyPrintIt:
    jsr kPrintChar
    jmp tyAdvance
tyNewline:
    jsr kNewline
tyAdvance:
    // cursor++
    ldy #TYPE_CUR
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    ldy #TYPE_CUR+1
    lda (dataPtr),y
    adc #0
    sta (dataPtr),y
    jmp tyPrLp
tyNextWin:
    // pos += len
    ldy #TYPE_POS
    lda (dataPtr),y
    ldy #TYPE_LEN
    clc
    adc (dataPtr),y
    ldy #TYPE_POS
    sta (dataPtr),y
    ldy #TYPE_POS+1
    lda (dataPtr),y
    adc #0
    sta (dataPtr),y
    jmp tyLine
// --- tyBreakCheck -- C=1 when RUN/STOP ($83) is in the keyboard ring ---
//  Scans without consuming other keys; on break it drains the ring under SEI.
tyBreakCheck:
    sei
    ldx keybCount
    beq tyBrkNo
    ldy keybTail
tyBrkLp:
    lda keybBuffer,y
    cmp #$83
    beq tyBrkYes
    iny
    cpy #16
    bcc tyBrkNext
    ldy #0
tyBrkNext:
    dex
    bne tyBrkLp
tyBrkNo:
    cli
    clc
    rts
tyBrkYes:
    lda #0
    sta keybCount
    lda keybHead
    sta keybTail
    cli
    sec
    rts

tyBad:
    lda #<tyUse
    sta kPtr
    lda #>tyUse
    sta kPtr+1
    jsr kPrintString
    jsr kNewline; jsr kNewline
    jmp tyExit
tyNotFound:
    lda #<tyNf
    sta kPtr
    lda #>tyNf
    sta kPtr+1
    jsr kPrintString
    jsr kNewline; jsr kNewline
tyExit:
    jsr kUnlockScreen
    lda #SYS_EXIT
    jsr syscall
    // never returns

tyNoFs:  .text "no fs"; .byte 0
tyUse:   .text "? type <filename>"; .byte 0
tyNf:    .text "? not found"; .byte 0
