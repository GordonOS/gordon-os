// ==========================================
//  del.inc -- REU-FS delete body (wildcard support)
// ==========================================
//  "del <pattern>" deletes every FS entry whose name matches the
//  wildcard pattern ('*' any run incl. empty, '?' any single char),
//  then exits. Iterates the directory (kReuDirEntry), matches each
//  entry against the pattern (string.lib kStrcmp, wildcard mode), and
//  kReuDelete's each match. Prints "deleted" (>=1 match) or
//  "? not found" (none). A pattern with no wildcards deletes exactly
//  that file (kStrcmp wildcard does exact matching when '*'/'?' are
//  absent). A read-only file is refused by the kernel (kArg+6 = 8) and
//  reported as "? <name> is read-only" -- one line per file, and the
//  footer then says nothing else.
//  taskParent/reuFsEnabled/cmdArgsBuf come from src/tasks/kernel-data.inc
//  (imported globally by tools/assemble-tasks.asm).

.const DEL_NAM   = 0    // 12 bytes: entry name buffer
.const DEL_IDX   = 12   // 1 byte:  directory scan index lo
.const DEL_IDXHI = 13   // 1 byte:  directory scan index hi
.const DEL_CNT   = 14   // 1 byte:  deleted count
.const DEL_PAT   = 15   // 12 bytes: leaf wildcard pattern + null
.const DEL_RO    = 27   // 1 byte:  refusals happened (so the footer stays quiet)
.const DEL_PATH  = 28   // 32 bytes: path/pattern token
.const DEL_PAR   = 60   // 2 bytes: resolved parent directory slot
.const DEL_ISDIR = 62   // 1 byte:  current match is a directory

del:
    // owner = taskParent[own slot] (the shell)
    lda #SYS_GETTID
    jsr syscall                 // gettid -> A
    tax
    lda taskParent,x            // shell slot
    tax
    jsr kShareScreen            // X = shell (preserved); C=0 ok
    bcc delScr
    lda #SYS_EXIT
    jsr syscall                 // no screen -- exit
delScr:
    jsr kLockScreen
    lda reuFsEnabled
    cmp #$A5
    beq delFs
    lda #<delNoFs
    sta kPtr
    lda #>delNoFs
    sta kPtr+1
    jsr kPrintString
    jmp delNewlines
delFs:
    // --- parse pattern (skip spaces, copy <=11 chars, reject longer) ---
    ldx #0
delSk:
    lda cmdArgsBuf,x
    bne delSkChk
    jmp delBad                   // no pattern
delSkChk:
    cmp #$20
    bne delCopy
    inx
    bne delSk
delCopy:
    lda dataPtr; clc; adc #DEL_PATH; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    ldy #0
delCopyLp:
    lda cmdArgsBuf,x
    beq delCopyDone
    cmp #$20
    beq delCopyDone
    cpy #31
    bcc delCopyStore             // up to 31 chars
    jmp delBad                   // path > 31 chars
delCopyStore:
    sta (kPtr),y
    inx
    iny
    bne delCopyLp
delCopyDone:
    lda #0
    sta (kPtr),y                 // null-terminate path token
    lda dataPtr; clc; adc #DEL_PATH; sta kArg
    lda dataPtr+1; adc #0; sta kArg+1
    jsr kDirSplit
    bcc delSplitOk
    lda kArg+6
    beq delBadHere
    cmp #6
    beq delNoFsJ
    jmp delNotFoundExit
delNoFsJ:
    lda #<delNoFs
    sta kPtr
    lda #>delNoFs
    sta kPtr+1
    jmp delExit
delNotFoundExit:
    lda #<delNf
    sta kPtr
    lda #>delNf
    sta kPtr+1
    jmp delExit
delBadHere:
    lda #<delBadStr
    sta kPtr
    lda #>delBadStr
    sta kPtr+1
    jmp delExit
delSplitOk:
    ldy #DEL_PAR
    lda kArg+2
    sta (dataPtr),y
    iny
    lda kArg+3
    sta (dataPtr),y
    lda kArg+4
    sta srcPtr
    lda kArg+5
    sta srcPtr+1
    lda dataPtr; clc; adc #DEL_PAT; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    ldy #0
delLeafCopy:
    lda (srcPtr),y
    beq delLeafDone
    cpy #11
    bcs delLeafDone
    sta (kPtr),y
    iny
    bne delLeafCopy
delLeafDone:
    lda #0
    sta (kPtr),y
    // --- init scan (entry 1..511; slot 0 is the allocator) ---
    ldy #DEL_IDX
    lda #1
    sta (dataPtr),y              // idx lo = 1
    ldy #DEL_IDXHI
    lda #0
    sta (dataPtr),y              // idx hi = 0
    ldy #DEL_CNT
    lda #0
    sta (dataPtr),y              // count = 0
    ldy #DEL_RO
    sta (dataPtr),y              // read-only refusals = 0
delLoop:
    ldy #DEL_IDXHI
    lda (dataPtr),y
    cmp #2
    bne delEntry
    jmp delDone                  // idx == 512 -> exhausted
delEntry:
    lda dataPtr; clc; adc #DEL_NAM; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    ldy #DEL_IDXHI
    lda (dataPtr),y
    tax                          // X = idx hi
    ldy #DEL_IDX
    lda (dataPtr),y              // A = idx lo
    jsr kReuDirEntry
    bcc delMatch
    jmp delNext                  // empty/deleted -> skip
delNextJ:
    jmp delNext
delMatch:
    // keep only children of the resolved parent; remember DIR for the refusal
    ldy #DEL_PAR
    lda (dataPtr),y
    cmp kArg+6
    bne delNextJ
    ldy #DEL_PAR+1
    lda (dataPtr),y
    cmp kArg+7
    bne delNextJ
    lda kArg+2
    and #REU_FS_F_DIR
    ldy #DEL_ISDIR
    sta (dataPtr),y
    // wildcard match: kPtr = name, srcPtr = pattern
    lda dataPtr; clc; adc #DEL_NAM; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    lda dataPtr; clc; adc #DEL_PAT; sta srcPtr
    lda dataPtr+1; adc #0; sta srcPtr+1
    lda #1
    sta kArg                     // wildcard mode
    jsr kStrcmp
    bne delNextJ                 // Z=0 no match
    ldy #DEL_ISDIR
    lda (dataPtr),y
    beq delIsFile
    // directories are not deleted by del -- rmdir removes empty ones
    lda #<delRo1
    sta kPtr
    lda #>delRo1
    sta kPtr+1
    jsr kPrintString
    lda dataPtr; clc; adc #DEL_NAM; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    jsr kPrintString
    lda #<delDir2
    sta kPtr
    lda #>delDir2
    sta kPtr+1
    jsr kPrintString
    jsr kNewline
    ldy #DEL_RO
    lda #1
    sta (dataPtr),y
    jmp delNext
delIsFile:
    // delete the matching entry
    lda dataPtr; clc; adc #DEL_NAM; sta kArg
    lda dataPtr+1; adc #0; sta kArg+1
    jsr kReuDelete
    bcc delCounted
    lda kArg+6
    cmp #8
    bne delCounted               // some other refusal: treated as before
    //  A read-only file: say which, and leave it be. The name is still in
    //  DEL_NAM (kReuDirEntry wrote it there and kReuDelete leaves it).
    lda #<delRo1
    sta kPtr
    lda #>delRo1
    sta kPtr+1
    jsr kPrintString
    lda dataPtr; clc; adc #DEL_NAM; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    jsr kPrintString
    lda #<delRo2
    sta kPtr
    lda #>delRo2
    sta kPtr+1
    jsr kPrintString
    jsr kNewline
    ldy #DEL_RO
    lda #1
    sta (dataPtr),y
    jmp delNext
delCounted:
    ldy #DEL_CNT
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y              // count++
delNext:
    ldy #DEL_IDX
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    ldy #DEL_IDXHI
    lda (dataPtr),y
    adc #0
    sta (dataPtr),y
    jmp delLoop
delDone:
    ldy #DEL_CNT
    lda (dataPtr),y
    beq delNoDel
    lda #<delOk
    sta kPtr
    lda #>delOk
    sta kPtr+1
    jmp delExit
delNoDel:
    ldy #DEL_RO
    lda (dataPtr),y
    bne delRefused               // refusals were printed as they happened
    lda #<delNf
    sta kPtr
    lda #>delNf
    sta kPtr+1
    jmp delExit
delRefused:
    jsr kNewline                 // the usual blank line before the prompt
    jmp delUnlock
delBad:
    lda #<delBadStr
    sta kPtr
    lda #>delBadStr
    sta kPtr+1
    jmp delExit
delExit:
    jsr kPrintString
delNewlines:
    jsr kNewline
    jsr kNewline
delUnlock:
    jsr kUnlockScreen
    lda #SYS_EXIT
    jsr syscall                 // exit -- never returns

.encoding "screencode_mixed"
delOk:     .text "deleted";     .byte 0
delNf:     .text "? not found"; .byte 0
delBadStr: .text "? bad name";  .byte 0
delNoFs:   .text "no fs";       .byte 0
delRo1:    .text "? ";          .byte 0
delRo2:    .text " is read-only"; .byte 0
delDir2:   .text " is a directory"; .byte 0
