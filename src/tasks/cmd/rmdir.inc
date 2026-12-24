// rmdir.inc -- remove an empty directory path (dir.lib)
rmdir:
    lda #SYS_GETTID
    jsr syscall
    tax
    lda taskParent,x
    tax
    jsr kShareScreen
    bcc rmScr
    lda #SYS_EXIT
    jsr syscall
rmScr:
    jsr kLockScreen
    lda reuFsEnabled
    cmp #$A5
    beq rmFs
    lda #<rmNoFs; sta kPtr
    lda #>rmNoFs; sta kPtr+1
    jsr kPrintString
    jmp rmDone
rmFs:
    ldy #0
rmSkip:
    lda cmdArgsBuf,y
    beq rmBad
    cmp #$20
    bne rmArg
    iny
    bne rmSkip
rmArg:
    tya
    clc
    adc #<cmdArgsBuf
    sta kArg
    lda #>cmdArgsBuf
    adc #0
    sta kArg+1
    // trim trailing spaces
rmEnd:
    lda cmdArgsBuf,y
    beq rmTrim
    iny
    bne rmEnd
rmTrim:
    cpy #0
    beq rmBad
    lda cmdArgsBuf-1,y
    cmp #$20
    bne rmTerm
    dey
    jmp rmTrim
rmTerm:
    lda #0
    sta cmdArgsBuf,y
    jsr kDirRmdir
    bcs rmErr
    lda #<rmOk; sta kPtr
    lda #>rmOk; sta kPtr+1
    jsr kPrintString
    jmp rmDone
rmErr:
    lda kArg+6
    beq rmBadPath
    cmp #1
    beq rmNotFound
    cmp #3
    beq rmNotEmpty
    cmp #4
    beq rmInUse
    jmp rmBadPath
rmBad:
    lda #<rmBadStr; sta kPtr
    lda #>rmBadStr; sta kPtr+1
    jmp rmPrint
rmNotFound:
    lda #<rmNfStr; sta kPtr
    lda #>rmNfStr; sta kPtr+1
    jmp rmPrint
rmNotEmpty:
    lda #<rmNotStr; sta kPtr
    lda #>rmNotStr; sta kPtr+1
    jmp rmPrint
rmInUse:
    lda #<rmUseStr; sta kPtr
    lda #>rmUseStr; sta kPtr+1
    jmp rmPrint
rmBadPath:
    lda #<rmBadStr; sta kPtr
    lda #>rmBadStr; sta kPtr+1
rmPrint:
    jsr kPrintString
rmDone:
    jsr kNewline
    jsr kNewline
    jsr kUnlockScreen
    lda #SYS_EXIT
    jsr syscall
rmOk:       .text "removed"; .byte 0
rmBadStr:   .text "? bad path"; .byte 0
rmNfStr:    .text "? not found"; .byte 0
rmNotStr:   .text "? not empty"; .byte 0
rmUseStr:   .text "? in use"; .byte 0
rmNoFs:     .text "no fs"; .byte 0
