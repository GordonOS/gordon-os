// cd.inc -- change the current directory (dir.lib)
cd:
    lda #SYS_GETTID
    jsr syscall
    tax
    lda taskParent,x
    tax
    jsr kShareScreen
    bcc cdScr
    lda #SYS_EXIT
    jsr syscall
cdScr:
    jsr kLockScreen
    lda reuFsEnabled
    cmp #$A5
    beq cdFs
    lda #<cdNoFs; sta kPtr
    lda #>cdNoFs; sta kPtr+1
    jsr kPrintString
    jmp cdDone
cdFs:
    ldy #0
cdSkip:
    lda cmdArgsBuf,y
    beq cdBad
    cmp #$20
    bne cdArg
    iny
    bne cdSkip
cdArg:
    tya
    clc
    adc #<cmdArgsBuf
    sta kArg
    lda #>cmdArgsBuf
    adc #0
    sta kArg+1
cdEnd:
    lda cmdArgsBuf,y
    beq cdTrim
    iny
    bne cdEnd
cdTrim:
    lda cmdArgsBuf-1,y
    cmp #$20
    bne cdTerm
    dey
    jmp cdTrim
cdTerm:
    lda #0
    sta cmdArgsBuf,y
    jsr kDirSetCwd
    bcs cdErr
    lda kArg+2
    sta kArg+4
    lda kArg+3
    sta kArg+5
    lda #SYS_GETTID
    jsr syscall
    tax
    lda taskParent,x
    tax
    lda kArg+4
    sta taskCwdLo,x
    lda kArg+5
    sta taskCwdHi,x
    jmp cdQuiet
cdErr:
    lda kArg+6
    beq cdBadPath
    lda #<cdNfStr; sta kPtr
    lda #>cdNfStr; sta kPtr+1
    jmp cdPrint
cdBad:
    lda #<cdBadStr; sta kPtr
    lda #>cdBadStr; sta kPtr+1
    jmp cdPrint
cdBadPath:
    lda #<cdBadStr; sta kPtr
    lda #>cdBadStr; sta kPtr+1
cdPrint:
    jsr kPrintString
    jsr kNewline
    jsr kNewline
cdDone:
    jsr kUnlockScreen
    lda #SYS_EXIT
    jsr syscall
cdQuiet:
    jsr kUnlockScreen
    lda #SYS_EXIT
    jsr syscall
cdBadStr:   .text "? bad path"; .byte 0
cdNfStr:    .text "? not found"; .byte 0
cdNoFs:     .text "no fs"; .byte 0
