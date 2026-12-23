// ==========================================
//  attrib.inc -- REU-FS attribute body
// ==========================================
//  "attrib <pattern>" lists the matching files and says whether each is
//  read-only and whether it is hidden; "attrib +r <pattern>" makes them
//  read-only and "attrib -r <pattern>" writable again; "attrib +h <pattern>"
//  hides them from dir and BASIC's DIR (dir /h still lists them) and
//  "attrib -h <pattern>" shows them again. The pattern is a
//  wildcard like dir's and del's ('*' any run, '?' any single character); a
//  bare name is an exact match, and no pattern at all lists every file.
//  The read-only bit is the directory entry's flags bit 6
//  (REU_FS_F_READONLY): kReuDelete and kReuRename refuse an entry that
//  carries it, so a system file cannot be deleted by accident until the user
//  clears the bit here. The hidden bit is flags bit 5 (REU_FS_F_HIDDEN).
//  attrib writes the entry itself through the resident kReuDirPageDma -- the
//  same read-modify-write window compact uses -- so neither the kernel nor a
//  library has an entry for it:
//    page = (idxhi << 5) | (idxlo >> 3), entry offset = (idxlo & 7) << 5.
//  taskParent/reuFsEnabled/reuDirBuf come from src/tasks/kernel-data.inc
//  (imported globally by tools/assemble-tasks.asm).

.const AT_MODE   = 0    // 1 byte:  0 show, 1 set (+r/+h), 2 clear (-r/-h)
.const AT_IDX    = 1    // 1 byte:  entry index lo
.const AT_IDXHI  = 2    // 1 byte:  entry index hi (0..1)
.const AT_RO     = 3    // 1 byte:  the entry's read-only and hidden bits
.const AT_CNT    = 4    // 1 byte:  files matched
.const AT_NAM    = 5    // 12 bytes: entry name buffer (kReuDirEntry)
.const AT_PATH   = 17   // 32 bytes: path/pattern token
.const AT_PAT    = 49   // 12 bytes: leaf wildcard pattern + null
.const AT_PAR    = 61   // 2 bytes: resolved parent directory slot
.const AT_PAGE   = 63   // 1 byte:  directory page of the matched entry
.const AT_EOFF   = 64   // 1 byte:  entry offset within that page
.const AT_PAD    = 65   // 1 byte:  spaces still to print after the name
.const AT_BIT    = 66   // 1 byte:  the bit +/- sets or clears (REU_FS_F_READONLY or _HIDDEN)

.const AT_SHOWN  = REU_FS_F_READONLY | REU_FS_F_HIDDEN
.const AT_MASK   = REU_FS_F_READONLY | REU_FS_F_HIDDEN | REU_FS_F_DIR

attrib:
    // owner = taskParent[own slot] (the shell)
    lda #SYS_GETTID
    jsr syscall                 // gettid -> A
    tax
    lda taskParent,x            // shell slot
    tax
    jsr kShareScreen            // X = shell (preserved); C=0 ok
    bcc atScr
    lda #SYS_EXIT
    jsr syscall                 // no screen -- exit
atScr:
    jsr kLockScreen
    lda reuFsEnabled
    cmp #$A5
    beq atFs
    lda #<atNoFs
    sta kPtr
    lda #>atNoFs
    sta kPtr+1
    jsr kPrintString
    jmp atEnd2
atFs:
    ldy #AT_MODE
    lda #0
    sta (dataPtr),y             // mode = show
    // --- args: an optional +r/-r, then the pattern ---
    ldx #0
atSk:
    lda cmdArgsBuf,x
    beq atNoName                // nothing left
    cmp #$20
    bne atTok
    inx
    bne atSk
atTok:
    cmp #'+'
    beq atPlus
    cmp #'-'
    beq atMinus
    jmp atPatCopy               // X = the pattern's first character
atPlus:
    ldy #AT_MODE
    lda #1
    sta (dataPtr),y
    jmp atOptR
atMinus:
    ldy #AT_MODE
    lda #2
    sta (dataPtr),y
atOptR:
    inx
    lda cmdArgsBuf,x
    ora #$40                    // r or R, h or H
    ldy #REU_FS_F_READONLY
    cmp #'R'
    beq atOptBit
    ldy #REU_FS_F_HIDDEN
    cmp #'H'
    beq atOptBit
    jmp atUsage                 // "+x" is not an option
atOptBit:
    tya
    ldy #AT_BIT
    sta (dataPtr),y
atOptSk:
    inx
    lda cmdArgsBuf,x
    beq atNoName
    cmp #$20
    beq atOptSk                 // spaces between the option and the pattern
    jmp atPatCopy
atNoName:
    // No pattern: a listing covers every file, a set/clear has nothing to do.
    ldy #AT_MODE
    lda (dataPtr),y
    beq atAllFiles
    jmp atUsage
atAllFiles:
    lda #'*'
    ldy #AT_PATH
    sta (dataPtr),y
    iny
    lda #0
    sta (dataPtr),y
    jmp atPathSplit
atPatCopy:
    lda dataPtr; clc; adc #AT_PATH; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    ldy #0
atPatLp:
    lda cmdArgsBuf,x
    beq atPatEnd
    cmp #$20
    beq atPatEnd
    cpy #31
    bcc atPatStore
    jmp atUsage                 // path longer than the 31-char limit
atPatStore:
    sta (kPtr),y
    inx
    iny
    bne atPatLp
atPatEnd:
    lda #0
    sta (kPtr),y
atPathSplit:
    // split the token into parent slot + leaf, then copy the leaf to AT_PAT
    lda dataPtr; clc; adc #AT_PATH; sta kArg
    lda dataPtr+1; adc #0; sta kArg+1
    jsr kDirSplit
    bcc atPathOk
    lda kArg+6
    beq atPathBad
    cmp #6
    beq atPathNoFs
    lda #<atNf; sta kPtr
    lda #>atNf; sta kPtr+1
    jsr kPrintString
    jmp atEnd2
atPathNoFs:
    lda #<atNoFs; sta kPtr
    lda #>atNoFs; sta kPtr+1
    jsr kPrintString
    jmp atEnd2
atPathBad:
    lda #<atBadStr; sta kPtr
    lda #>atBadStr; sta kPtr+1
    jsr kPrintString
    jmp atEnd2
atPathOk:
    ldy #AT_PAR
    lda kArg+2
    sta (dataPtr),y
    iny
    lda kArg+3
    sta (dataPtr),y
    lda kArg+4
    sta srcPtr
    lda kArg+5
    sta srcPtr+1
    lda dataPtr; clc; adc #AT_PAT; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    ldy #0
atLeafCopy:
    lda (srcPtr),y
    beq atLeafDone
    cpy #11
    bcs atLeafDone
    sta (kPtr),y
    iny
    bne atLeafCopy
atLeafDone:
    lda #0
    sta (kPtr),y
    // --- scan entries 1..511 (slot 0 is the allocator) ---
atScan:
    ldy #AT_IDX
    lda #1
    sta (dataPtr),y             // idx lo = 1
    ldy #AT_IDXHI
    lda #0
    sta (dataPtr),y             // idx hi = 0
    ldy #AT_CNT
    sta (dataPtr),y             // matched = 0
atLoop:
    ldy #AT_IDXHI
    lda (dataPtr),y
    cmp #2
    bne atEntry
    jmp atDone                  // idx == 512 -> exhausted
atEntry:
    lda dataPtr; clc; adc #AT_NAM; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    ldy #AT_IDXHI
    lda (dataPtr),y
    tax                         // X = idx hi
    ldy #AT_IDX
    lda (dataPtr),y             // A = idx lo
    jsr kReuDirEntry
    bcc atMatch
    jmp atNext                  // empty/deleted -> skip
atMatch:
    // keep only children of the resolved parent
    ldy #AT_PAR
    lda (dataPtr),y
    cmp kArg+6
    bne atNextJ
    ldy #AT_PAR+1
    lda (dataPtr),y
    cmp kArg+7
    bne atNextJ
    // keep the read-only, hidden and DIR bits first: kStrcmp clobbers kArg
    lda kArg+2
    and #AT_MASK
    ldy #AT_RO
    sta (dataPtr),y
    // wildcard match: kPtr = name, srcPtr = pattern
    lda dataPtr; clc; adc #AT_NAM; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    lda dataPtr; clc; adc #AT_PAT; sta srcPtr
    lda dataPtr+1; adc #0; sta srcPtr+1
    lda #1
    sta kArg                     // wildcard mode
    jsr kStrcmp
    bne atNext                   // no match
    ldy #AT_CNT
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y              // matched++
    ldy #AT_MODE
    lda (dataPtr),y
    beq atShow                   // a listing leaves the entry alone
    jmp atApply                  // (far -> jmp)
atShow:
    jsr atPrintLine
    jmp atNext
atNextJ:
    jmp atNext
atNext:
    ldy #AT_IDX
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    ldy #AT_IDXHI
    lda (dataPtr),y
    adc #0
    sta (dataPtr),y
    jmp atLoop

// --- atApply -- set or clear the entry's read-only or hidden bit (AT_BIT) ---
//  idx -> page and in-page offset, then one SEI window around the page
//  read, the flags change and the page write: the context switch drives the
//  same REU registers and reuDirBuf is shared, so the buffer must not be
//  touched by anything else between the two DMAs.
atApply:
    ldy #AT_IDX
    lda (dataPtr),y
    lsr; lsr; lsr               // lo >> 3
    ldy #AT_PAGE
    sta (dataPtr),y
    ldy #AT_IDXHI
    lda (dataPtr),y
    beq atPageOk
    ldy #AT_PAGE
    lda (dataPtr),y
    ora #32                     // hi = 1: pages 32..63
    sta (dataPtr),y
atPageOk:
    ldy #AT_IDX
    lda (dataPtr),y
    and #$07
    asl; asl; asl; asl; asl     // (lo & 7) * 32
    ldy #AT_EOFF
    sta (dataPtr),y
    sei
    ldy #AT_PAGE
    lda (dataPtr),y
    clc
    jsr kReuDirPageDma          // read the page into reuDirBuf (X preserved)
    ldy #AT_EOFF
    lda (dataPtr),y
    tax                         // X = entry offset in the page
    ldy #AT_MODE
    lda (dataPtr),y
    cmp #1
    beq atSetBit
    ldy #AT_BIT
    lda (dataPtr),y
    eor #$ff
    and reuDirBuf,x             // clear the bit
    jmp atPutBit
atSetBit:
    ldy #AT_BIT
    lda (dataPtr),y
    ora reuDirBuf,x             // set the bit
atPutBit:
    sta reuDirBuf,x
    and #AT_MASK                // what the entry now says, for the line below
    ldy #AT_RO
    sta (dataPtr),y
    ldy #AT_PAGE
    lda (dataPtr),y
    sec
    jsr kReuDirPageDma          // write the page back
    cli
    jmp atShow

// --- atPrintLine -- one line: name padded to 11, then its attributes ---
//  Name at AT_NAM, read-only and hidden bits at AT_RO. Clobbers A, X, Y, kPtr, kArg.
atPrintLine:
    lda dataPtr; clc; adc #AT_NAM; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    ldy #0
atPlLen:
    lda (kPtr),y
    beq atPlGot
    iny
    cpy #11
    bcc atPlLen
atPlGot:
    tya
    ldy #AT_PAD
    sta (dataPtr),y             // length
    lda #11
    sec
    sbc (dataPtr),y
    sta (dataPtr),y             // pad = 11 - length
    jsr kPrintString            // the name (kPrintString clobbers kPtr)
atPlPad:
    ldy #AT_PAD
    lda (dataPtr),y
    beq atPlWord
    sec
    sbc #1
    sta (dataPtr),y
    lda #$20
    jsr kPrintChar
    jmp atPlPad
atPlWord:
    ldy #AT_RO
    lda (dataPtr),y
    and #REU_FS_F_DIR
    beq atPlFile
    lda #<atDirStr
    sta kPtr
    lda #>atDirStr
    sta kPtr+1
    jsr kPrintString
    ldy #AT_RO
    lda (dataPtr),y
    and #REU_FS_F_READONLY
    beq atPlHid
    lda #<atRoComma
    sta kPtr
    lda #>atRoComma
    sta kPtr+1
    jsr kPrintString
    jmp atPlHid
atPlFile:
    ldy #AT_RO
    lda (dataPtr),y
    and #REU_FS_F_READONLY
    beq atPlRw
    lda #<atRoStr
    sta kPtr
    lda #>atRoStr
    sta kPtr+1
    jmp atPlPrint
atPlRw:
    lda #<atRwStr
    sta kPtr
    lda #>atRwStr
    sta kPtr+1
atPlPrint:
    jsr kPrintString
atPlHid:
    ldy #AT_RO
    lda (dataPtr),y
    and #REU_FS_F_HIDDEN
    beq atPlEol
    lda #<atHidStr
    sta kPtr
    lda #>atHidStr
    sta kPtr+1
    jsr kPrintString
atPlEol:
    jmp kNewline                // tail call

atDone:
    ldy #AT_CNT
    lda (dataPtr),y
    bne atBlank
    lda #<atNf
    sta kPtr
    lda #>atNf
    sta kPtr+1
    jsr kPrintString
    jsr kNewline
atBlank:
    jsr kNewline
    jmp atUnlock
atUsage:
    lda #<atUsageStr
    sta kPtr
    lda #>atUsageStr
    sta kPtr+1
    jsr kPrintString
atEnd2:
    jsr kNewline
    jsr kNewline
atUnlock:
    jsr kUnlockScreen
    lda #SYS_EXIT
    jsr syscall                 // exit -- never returns

.encoding "screencode_mixed"
atUsageStr: .text "? attrib +r/-r/+h/-h <name>"; .byte 0
atNoFs:     .text "no fs";                 .byte 0
atNf:       .text "? not found";           .byte 0
atBadStr:   .text "? bad path";            .byte 0
atDirStr:   .text "  dir";                 .byte 0
atRoComma:  .text ", read-only";           .byte 0
atRoStr:    .text "  read-only";           .byte 0
atRwStr:    .text "  writable";            .byte 0
atHidStr:   .text ", hidden";              .byte 0
