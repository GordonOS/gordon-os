// fsinfo.inc -- "fsinfo" command task body (moved out of the shell so the shell stays 17 pages)
.const PLF_DEC = 0
.const PLF_LINE = 8

.macro fsMsg(label) {
    lda #<label
    sta kPtr
    lda #>label
    sta kPtr+1
    jsr kPrintString
}

fsinfoTaskStart:
    lda #SYS_GETTID
    jsr syscall
    tax
    lda taskParent,x
    tax
    jsr kShareScreen
    bcc fsScr
    lda #SYS_EXIT
    jsr syscall
fsScr:
    jsr kLockScreen
    jsr pcFsinfo
    jsr kUnlockScreen
    lda #SYS_EXIT
    jsr syscall

fsScrPtr:
    clc
    adc dataPtr
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    rts

// --- pcFsinfo -- filesystem info ---
pcFsinfo:
    lda reuFsEnabled
    cmp #$A5
    beq pcfActive
    jmp pcfNoFs
pcfActive:
    // FS active -- print info
    :fsMsg(fsS_ACTIVE)
    // Print bank count (16-bit) as 4 hex digits
    lda #'$'; jsr kPrintChar
    lda #PLF_DEC
    jsr fsScrPtr                  // kPtr = dataPtr + PLF_DEC
    lda reuTotalBanks+1; jsr kByteToHex
    lda #PLF_DEC+2
    jsr fsScrPtr                  // kPtr = dataPtr + PLF_DEC+2
    lda reuTotalBanks; jsr kByteToHex
    lda #PLF_DEC
    jsr fsScrPtr                  // kPtr = dataPtr + PLF_DEC
    ldy #4
    lda #0; sta (kPtr),y
    jsr kPrintString
    // Print size
    :fsMsg(fsS_SIZE)
    // Get size from slot 0: capacity - nextFreeOffset
    lda #PLF_LINE
    jsr fsScrPtr                  // kPtr = dataPtr + PLF_LINE
    lda #0; ldx #0; jsr kReuDirEntry   // slot 0 -> kArg+3/+4/+5 = nextFreeOffset
    bcs pcfDone                 // slot 0 unreadable (or filesys.lib failed --
                                //   that message is out already): report no size
                                //   rather than a figure built from leftovers
    // free = reuFsCapacity(3) - nextFreeOffset(3); build the 6 hex chars
    // (MSB first) in PLF_LINE, then print once -- kPrintString clobbers kArg.
    sec
    lda reuFsCapacityLo; sbc kArg+3; sta kArg+3
    lda reuFsCapacityHi; sbc kArg+4; sta kArg+4
    lda reuFsCapacity2;  sbc kArg+5; sta kArg+5
    lda dataPtr; sta kPtr
    lda dataPtr+1; sta kPtr+1
    lda kArg+5; jsr kByteToHex           // +0,+1
    lda #2
    jsr fsScrPtr                  // kPtr = dataPtr + 2
    lda kArg+4; jsr kByteToHex           // +2,+3
    lda #4
    jsr fsScrPtr                  // kPtr = dataPtr + 4
    lda kArg+3; jsr kByteToHex           // +4,+5
    lda dataPtr; sta kPtr
    lda dataPtr+1; sta kPtr+1
    lda #0; ldy #6; sta (kPtr),y         // null at +6
    jsr kPrintString
pcfDone:
    jsr kNewline; jsr kNewline
    rts
pcfNoFs:
    :fsMsg(fsS_NOFS)
    jsr kNewline; jsr kNewline
    rts


.encoding "screencode_mixed"
fsS_ACTIVE: .text "FS active  banks:"; .byte 0
fsS_SIZE:   .text " size:$"; .byte 0
fsS_NOFS:   .text "no fs"; .byte 0
