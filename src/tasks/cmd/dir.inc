// ==========================================
//  dir.inc -- REU-FS directory listing body
// ==========================================
//  Prints name, its access letter and size for each FS entry (skipping
//  slot 0 and hidden entries): "basic.tsk   r $3e00" -- the name padded to
//  11, a space, w (writable) or r (read-only), a space, the size. Then a
//  footer "N file(s) $xxxx free", counting the entries listed. Uses dataPtr scratch instead
//  of kArg+7 so it does not depend on kArg surviving kReuDirEntry
//  (which clobbers kArg+2..kArg+7).
//  Options (from cmdArgsBuf):
//    /w -- wide: two 19-char columns per line, one space between (39
//         characters: a 40th would leave the cursor past the last column)
//    /h -- hidden too: hidden entries are listed, and every entry's access
//         field is two letters, w or r then h or a space ("llama01.anm rh
//         $eb20"): 20 wide, so /h /w fills all 40 columns with no gap, and the
//         line's newline is left out when the 40th character has already moved
//         the cursor to the next line
//    /p -- paged: every 24 lines print "press any key to continue..."
//         and wait for a keypress (consumed from the keyboard ring
//         buffer under SEI -- a command task never owns kbFocus, so
//         the kernel's kWaitKey would spin forever)
//    <pattern> -- wildcard filter ('*' any run, '?' any single char);
//         options and pattern combine in any order, e.g. "dir /w *.com"
//         or "dir *.com /p"; matching delegates to string.lib's
//         kStrcmp (wildcard mode, Z=1 match)
//  taskParent/reuFs*/cmdArgsBuf/keybCount/keybTail/keybBuffer come from
//  src/tasks/kernel-data.inc (imported globally by assemble-tasks.asm).

.const DIR_IDX     = 0          // entry index (1..255)
.const DIR_LINEBUF = 1          // 12 bytes: entry name buffer
.const DIR_DECBUF  = 13         // 6 bytes: hex/decimal conversion buffer
.const DIR_PAD     = 19         // 1 byte:  filename pad count
.const DIR_SZLO    = 20         // 1 byte:  saved size lo
.const DIR_SZHI    = 21         // 1 byte:  saved size hi
.const DIR_MODE    = 22         // 0=plain, 1=wide (/w), 2=paged (/p)
.const DIR_LINES   = 23         // lines printed since last /p pause
.const DIR_PATTERN = 24         // 12 bytes: wildcard pattern + null
.const DIR_IDXHI   = 36         // 1 byte:  entry index hi (0..1)
.const DIR_RO      = 37         // 1 byte:  entry flags & REU_FS_F_READONLY
.const DIR_HID     = 38         // 1 byte:  1 = /h, hidden entries listed
.const DIR_HB      = 39         // 1 byte:  entry flags & REU_FS_F_HIDDEN
.const DIR_SLOTLO  = 40         // 2 bytes: target directory slot
.const DIR_SLOTHI  = 41
.const DIR_DIR     = 42         // 1 byte:  entry flags & REU_FS_F_DIR
.const DIR_PATH    = 43         // 32 bytes: parsed path token
.const DIR_SAVX    = 75         // 1 byte:  cmdArgsBuf index across dir.lib
.const DIR_DOT     = 76         // 1 byte:  virtual "."/".." rows left (2,1,0)

dir:
    // owner = taskParent[own slot] (the shell)
    lda #SYS_GETTID
    jsr syscall                 // gettid -> A
    tax
    lda taskParent,x            // shell slot
    tax
    jsr kShareScreen            // X = shell (preserved); C=0 ok
    bcc dirScr
    lda #SYS_EXIT
    jsr syscall                 // no screen -- exit
dirScr:
    jsr kLockScreen
    lda reuFsEnabled
    cmp #$A5
    beq dirGo
    lda #<dirNoFs
    sta kPtr
    lda #>dirNoFs
    sta kPtr+1
    jsr kPrintString
    jsr kNewline
    jsr kNewline
    jmp dirUnlock
dirGo:
    // Default target directory is the cwd; a path token below overrides it.
    jsr kDirGetCwd
    ldy #DIR_SLOTLO
    lda kArg+2
    sta (dataPtr),y
    ldy #DIR_SLOTHI
    lda kArg+3
    sta (dataPtr),y
    // Args: options /w and /p plus an optional wildcard pattern, in
    // any order (e.g. "dir *.com /p" or "dir /w *.com"). Repeated
    // options are fine (last one wins); the first non-option token is
    // the pattern.
    ldy #DIR_MODE
    lda #0
    sta (dataPtr),y             // mode = plain
    ldy #DIR_LINES
    sta (dataPtr),y             // page line counter = 0
    ldy #DIR_HID
    sta (dataPtr),y             // hidden entries left out
    ldy #DIR_PATTERN
    sta (dataPtr),y             // pattern[0] = 0 -> match everything
    ldx #0                      // X = cmdArgsBuf index
dirArgSk:
    lda cmdArgsBuf,x
    bne dirArgSkNonEmpty
    jmp dirInit
dirArgSkNonEmpty:
    cmp #$20
    bne dirArgTok
    inx
    bne dirArgSk
dirArgTok:                      // A = first char of token
    cmp #'/'
    beq dirArgOpt
    cmp #'-'
    bne dirArgPat
dirArgOpt:
    inx                         // char after '/' or '-'
    lda cmdArgsBuf,x
    cmp #'w'
    beq dirArgOptW
    cmp #'p'
    beq dirArgOptP
    cmp #'h'
    beq dirArgOptH
    dex                         // unknown option -- treat as a pattern token
    jmp dirArgPat
dirArgOptW:
    ldy #DIR_MODE
    lda #1
    sta (dataPtr),y
    jmp dirArgSkipTok
dirArgOptP:
    ldy #DIR_MODE
    lda #2
    sta (dataPtr),y
    jmp dirArgSkipTok
dirArgOptH:
    ldy #DIR_HID
    lda #1
    sta (dataPtr),y
dirArgSkipTok:                  // consume the rest of the token
    inx
    lda cmdArgsBuf,x
    bne dirArgSkipTokChk
    jmp dirInit
dirArgSkipTokChk:
    cmp #$20
    bne dirArgSkipTok
    jmp dirArgSk
dirArgPat:                      // non-option token: directory path or pattern
    lda dataPtr; clc; adc #DIR_PATH; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    ldy #0
dirPatCp:
    cpy #31
    bcs dirPatTerm
    lda cmdArgsBuf,x
    beq dirPatTerm
    cmp #$20
    beq dirPatTerm
    sta (kPtr),y
    inx
    iny
    bne dirPatCp
dirPatTerm:
    lda #0
    sta (kPtr),y
    txa
    ldy #DIR_SAVX
    sta (dataPtr),y
    lda dataPtr; clc; adc #DIR_PATH; sta kArg
    lda dataPtr+1; adc #0; sta kArg+1
    jsr kDirResolve
    bcs dirPatNotDir
    ldy #DIR_SLOTLO; lda kArg+2; sta (dataPtr),y
    ldy #DIR_SLOTHI; lda kArg+3; sta (dataPtr),y
    jmp dirArgRestore
dirPatNotDir:
    lda dataPtr; clc; adc #DIR_PATH; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    ldy #0
dirPatSlash:
    lda (kPtr),y
    beq dirPatPattern
    cmp #'/'
    beq dirPatBad
    iny
    bne dirPatSlash
dirPatPattern:
    ldy #DIR_PATTERN
    lda (dataPtr),y
    bne dirArgRestore
    lda dataPtr; clc; adc #DIR_PATH; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    lda dataPtr; clc; adc #DIR_PATTERN; sta srcPtr
    lda dataPtr+1; adc #0; sta srcPtr+1
    ldy #0
dirPatCopy:
    lda (kPtr),y
    beq dirPatCopyEnd
    cpy #11
    bcs dirPatCopyEnd
    sta (srcPtr),y
    iny
    bne dirPatCopy
dirPatCopyEnd:
    lda #0
    sta (srcPtr),y
dirArgRestore:
    ldy #DIR_SAVX
    lda (dataPtr),y
    tax
    jmp dirArgSk
dirPatBad:
    lda #<dirBadPath
    sta kPtr
    lda #>dirBadPath
    sta kPtr+1
    jsr kPrintString
    jsr kNewline
    jsr kNewline
    jmp dirUnlock
dirInit:
    // non-root listings offer virtual "." and ".." entries first
    ldy #DIR_DOT
    lda #2
    sta (dataPtr),y
    ldy #DIR_SLOTLO
    lda (dataPtr),y
    ldy #DIR_SLOTHI
    ora (dataPtr),y
    bne dirInitIdx
    ldy #DIR_DOT
    lda #0
    sta (dataPtr),y             // root has no . or ..
dirInitIdx:
    ldy #DIR_IDX
    lda #1
    sta (dataPtr),y             // start at 1 (skip slot 0)
    ldy #DIR_IDXHI
    lda #0
    sta (dataPtr),y
    lda #0
    pha                         // file count on stack
    jmp dirLoop
dirLoop:
    jsr dirBreakCheck
    bcc dirLoopGo
    jmp dirDone
dirLoopGo:
    ldy #DIR_MODE
    lda (dataPtr),y
    cmp #1
    bne dirSingle
    jmp dirWide                 // wide listing
dirSingle:
    jsr dirBreakCheck
    bcc dirSingleGo
    jmp dirDone
dirSingleGo:
    jsr dirFindNext
    bcc dirShow
    jmp dirDone
dirShow:
    jsr dirPrintEntry
    jsr kNewline
    // /p: pause after every 24 printed lines
    ldy #DIR_MODE
    lda (dataPtr),y
    cmp #2
    bne dirSingle
    ldy #DIR_LINES
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    cmp #24
    bne dirSingle
    lda #0
    sta (dataPtr),y             // reset the page counter
    lda #<dirPressKey
    sta kPtr
    lda #>dirPressKey
    sta kPtr+1
    jsr kPrintString
    jsr dirWaitKey              // wait for (and consume) a keypress
    cmp #$83                    // RUN/STOP breaks the listing
    bne dirPageGo
    jmp dirDone
dirPageGo:
    jsr kNewline
    jmp dirSingle

dirDone:
    // Footer: N file(s) $xxxx free
    jsr kNewline                // blank line before the count
    lda dataPtr; clc; adc #DIR_DECBUF; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    pla                         // pull file count from stack
    jsr kByteToDec
    lda #0; sta (kPtr),y
    lda dataPtr; clc; adc #DIR_DECBUF; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    jsr kPrintString
    lda #<dirFileS
    sta kPtr
    lda #>dirFileS
    sta kPtr+1
    jsr kPrintString            // " file(s) $"
    // free space from slot 0
    lda dataPtr; clc; adc #DIR_LINEBUF; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    lda #0
    ldx #0
    jsr kReuDirEntry
    jsr dirPrint24
dirFoot:
    lda #<dirFree
    sta kPtr
    lda #>dirFree
    sta kPtr+1
    jsr kPrintString            // " free"
    jsr kNewline
    jsr kNewline
dirUnlock:
    jsr kUnlockScreen
    lda #SYS_EXIT
    jsr syscall                 // exit -- never returns

// dirPrint24 -- print free space as 6 hex digits (MSB first).
//  Input: kArg+3/kArg+4/kArg+5 = nextFreeOffset (set by kReuDirEntry slot 0)
//  Computes free = reuFsCapacity(3) - nextFreeOffset(3).
dirPrint24:
    sec
    lda reuFsCapacityLo; sbc kArg+3; sta kArg+3   // byte 0
    lda reuFsCapacityHi; sbc kArg+4; sta kArg+4   // byte 1
    lda reuFsCapacity2;  sbc kArg+5; sta kArg+5   // byte 2
    // Build the 6-char hex string first (MSB first) -- kPrintString
    // clobbers kArg, so every kByteToHex must happen before any print.
    lda dataPtr; clc; adc #DIR_DECBUF; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    lda kArg+5; jsr kByteToHex           // +0,+1
    lda dataPtr; clc; adc #DIR_DECBUF+2; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    lda kArg+4; jsr kByteToHex           // +2,+3
    lda dataPtr; clc; adc #DIR_DECBUF+4; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    lda kArg+3; jsr kByteToHex           // +4,+5
    lda dataPtr; clc; adc #DIR_DECBUF; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    lda #0; ldy #6; sta (kPtr),y         // null at +6 (DIR_PAD, unused now)
    jsr kPrintString                     // print all 6 chars at once
    rts

// --- dirWide (/w): two 19-char columns, one space between; with /h two
//  20-char columns and no space ---
dirWide:
    jsr dirBreakCheck
    bcc dirWideGo
    jmp dirDone
dirWideGo:
    jsr dirFindNext
    bcc dirWideCol1
    jmp dirDone
dirWideCol1:
    jsr dirPrintEntry
    jsr dirFindNext
    bcs dirWideEol              // odd count -- no second column
    ldy #DIR_HID
    lda (dataPtr),y
    bne dirWideCol2             // /h: the columns meet
    lda #$20; jsr kPrintChar
dirWideCol2:
    jsr dirPrintEntry
dirWideEol:
    jsr kGetCursor              // X = the column: 0 when the 40th character
    cpx #0                      //   already took the cursor to the next line
    beq dirWide
    jsr kNewline
    jmp dirWide

// --- dirFindNext -- next non-empty entry matching the pattern ---
//  C=0: name at DIR_LINEBUF, size at DIR_SZLO/HI, idx advanced past it.
//  C=1: exhausted (index reached 512).
//  Clobbers: A, X, Y, kPtr, kArg, srcPtr
dirFindNext:
    ldy #DIR_DOT
    lda (dataPtr),y
    beq dirFnScan
    sec
    sbc #1
    sta (dataPtr),y
    cmp #1
    bne dirFnDotDot
    // "." row
    ldy #DIR_LINEBUF
    lda #'.'
    sta (dataPtr),y
    iny
    lda #0
    sta (dataPtr),y
    jmp dirFnDotFields
dirFnDotDot:
    // ".." row
    ldy #DIR_LINEBUF
    lda #'.'
    sta (dataPtr),y
    iny
    sta (dataPtr),y
    iny
    lda #0
    sta (dataPtr),y
dirFnDotFields:
    ldy #DIR_SZLO
    lda #0
    sta (dataPtr),y
    ldy #DIR_SZHI
    sta (dataPtr),y
    ldy #DIR_RO
    sta (dataPtr),y
    ldy #DIR_HB
    sta (dataPtr),y
    ldy #DIR_DIR
    lda #REU_FS_F_DIR
    sta (dataPtr),y
    clc
    rts
dirFnScan:
    ldy #DIR_IDXHI
    lda (dataPtr),y
    cmp #2
    bne dirFnGo                 // hi != 2 -> continue
    jmp dirFnExh                // hi == 2 -> exhausted (idx == 512)
dirFnGo:
    lda dataPtr; clc; adc #DIR_LINEBUF; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    ldy #DIR_IDXHI
    lda (dataPtr),y
    tax                         // X = idx hi
    ldy #DIR_IDX
    lda (dataPtr),y             // A = idx lo
    jsr kReuDirEntry
    bcc dirFnCheck
dirFnSkipDir:
    jmp dirFnSkip
dirFnSkip:                      // empty slot -- advance and retry
    ldy #DIR_IDX
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    ldy #DIR_IDXHI
    lda (dataPtr),y
    adc #0
    sta (dataPtr),y
    jmp dirFindNext
dirFnExh:
    sec
    rts
dirFnCheck:
    ldy #DIR_SLOTLO
    lda kArg+6
    cmp (dataPtr),y
    bne dirFnSkipDir
    ldy #DIR_SLOTHI
    lda kArg+7
    cmp (dataPtr),y
    bne dirFnSkipDir
    // stash the entry size (kReuDirEntry left it in kArg/kArg+1) --
    // kStrcmp (wildcard mode) clobbers kArg.
    ldy #DIR_SZLO
    lda kArg
    sta (dataPtr),y
    ldy #DIR_SZHI
    lda kArg+1
    sta (dataPtr),y
    // ...and its flags (kReuDirEntry left the flags byte in kArg+2)
    ldy #DIR_RO
    lda kArg+2
    and #REU_FS_F_READONLY
    sta (dataPtr),y
    ldy #DIR_HB
    lda kArg+2
    and #REU_FS_F_HIDDEN
    sta (dataPtr),y
    ldy #DIR_DIR
    lda kArg+2
    and #REU_FS_F_DIR
    sta (dataPtr),y
    ldy #DIR_HB
    lda (dataPtr),y
    beq dirFnShown              // not hidden
    ldy #DIR_HID
    lda (dataPtr),y
    bne dirFnShown              // /h lists it
    jmp dirFnSkip
dirFnShown:
    // wildcard filter -- skip entries that don't match the pattern.
    // Delegates to string.lib's kStrcmp (wildcard mode, Z=1 match).
    ldy #DIR_PATTERN
    lda (dataPtr),y
    beq dirFnFound              // no pattern -- accept
    lda dataPtr; clc; adc #DIR_LINEBUF; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    lda dataPtr; clc; adc #DIR_PATTERN; sta srcPtr
    lda dataPtr+1; adc #0; sta srcPtr+1
    lda #1
    sta kArg                    // wildcard mode
    jsr kStrcmp
    beq dirFnFound              // Z=1 match
    jmp dirFnSkip               // no match -- skip it
dirFnFound:
    ldy #DIR_IDX
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    ldy #DIR_IDXHI
    lda (dataPtr),y
    adc #0
    sta (dataPtr),y
    clc
    rts

// --- dirPrintEntry -- print one entry (name padded to 11 + " w $xxxx") ---
//  No newline. Name at DIR_LINEBUF, size at DIR_SZLO/HI. count++.
//  Clobbers: A, Y, kPtr, kArg
dirPrintEntry:
    // virtual "." and ".." rows are not counted in the footer
    ldy #DIR_LINEBUF
    lda (dataPtr),y
    cmp #'.'
    bne dirPeCount
    ldy #DIR_LINEBUF+1
    lda (dataPtr),y
    beq dirPeNoCount            // "."
    cmp #'.'
    bne dirPeCount
    ldy #DIR_LINEBUF+2
    lda (dataPtr),y
    beq dirPeNoCount            // ".."
dirPeCount:
    // count++ -- the count lives on the stack UNDER this routine's own
    // return address (pushed by the caller's jsr), so address it via SP.
    tsx
    lda $0103,x
    clc
    adc #1
    sta $0103,x                 // file count++
dirPeNoCount:
    lda dataPtr; clc; adc #DIR_LINEBUF; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    ldy #0
dirPeLen:
    lda (kPtr),y
    beq dirPeGot
    iny
    cpy #11
    bcc dirPeLen
dirPeGot:
    tya                         // A = name len
    ldy #DIR_PAD
    sta (dataPtr),y
    lda #11
    sec
    sbc (dataPtr),y             // A = 11 - len
    sta (dataPtr),y
    jsr kPrintString            // print name (clobbers kArg; kPtr = lineBuf)
dirPePad:
    ldy #DIR_PAD
    lda (dataPtr),y
    beq dirPePadDone
    sec
    sbc #1
    sta (dataPtr),y
    lda #$20
    jsr kPrintChar
    jmp dirPePad
dirPePadDone:
    lda #$20; jsr kPrintChar    // a space, the access letter, a space
    ldy #DIR_DIR
    lda (dataPtr),y
    beq dirPeRW
    lda #$04                    // 'd': directory
    jsr kPrintChar
    jmp dirPeSize
dirPeRW:
    ldy #DIR_RO
    lda (dataPtr),y
    beq dirPeW
    lda #$12                    // 'r': read-only
    .byte $2c                   // bit abs: skips the next lda
dirPeW:
    lda #$17                    // 'w': writable
    jsr kPrintChar
    ldy #DIR_HID
    lda (dataPtr),y
    beq dirPeSize               // no /h: one letter
    ldy #DIR_HB
    lda (dataPtr),y
    beq dirPeNotH
    lda #$08                    // 'h': hidden
    .byte $2c                   // bit abs: skips the next lda
dirPeNotH:
    lda #$20
    jsr kPrintChar
dirPeSize:
    lda #$20; jsr kPrintChar
    lda #'$'; jsr kPrintChar
    lda dataPtr; clc; adc #DIR_DECBUF; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    ldy #DIR_SZHI
    lda (dataPtr),y
    jsr kByteToHex              // size hi
    lda dataPtr; clc; adc #DIR_DECBUF+2; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    ldy #DIR_SZLO
    lda (dataPtr),y
    jsr kByteToHex              // size lo
    lda #0; ldy #2; sta (kPtr),y
    lda dataPtr; clc; adc #DIR_DECBUF; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    jmp kPrintString            // the size (tail call)

// --- dirBreakCheck -- C=1 when RUN/STOP ($83) is in the keyboard ring ---
//  Scans without consuming other keys; on break it drains the ring under SEI.
dirBreakCheck:
    sei
    ldx keybCount
    beq dirBrkNo
    ldy keybTail
dirBrkLp:
    lda keybBuffer,y
    cmp #$83
    beq dirBrkYes
    iny
    cpy #16
    bcc dirBrkNext
    ldy #0
dirBrkNext:
    dex
    bne dirBrkLp
dirBrkNo:
    cli
    clc
    rts
dirBrkYes:
    lda #0
    sta keybCount
    lda keybHead
    sta keybTail
    cli
    sec
    rts

// --- dirWaitKey -- wait for any keypress, consuming it ---
//  A command task never owns kbFocus, so the kernel's kWaitKey would
//  spin forever. Pops the IRQ keyboard ring buffer directly under SEI
//  (same semantics as kScanKeyboard + kWaitKey without the focus
//  check); release events ($ff) are discarded.
dirWaitKey:
    sei
    lda keybCount
    beq dirWkNone
    dec keybCount
    ldy keybTail
    lda keybBuffer,y
    iny
    cpy #16
    bcc dirWkTail
    ldy #0
dirWkTail:
    sty keybTail
    cli
    cmp #$ff
    beq dirWaitKey              // release event -- keep waiting
    rts
dirWkNone:
    cli
    lda #SYS_YIELD
    jsr syscall                 // yield -- never tight-loop
    jmp dirWaitKey

.encoding "screencode_mixed"
dirNoFs:
    .text "no fs"
    .byte 0
dirPressKey:
    .text "press any key to continue..."
    .byte 0
dirFileS:
    .text " file(s) $"
    .byte 0
dirFree:
    .text " free"
    .byte 0

dirBadPath: .text "? bad path"
    .byte 0
