// mkdir.inc -- create a directory path (dir.lib)
mkdir:
    lda #SYS_GETTID
    jsr syscall
    tax
    lda taskParent,x
    tax
    jsr kShareScreen
    bcc mkScr
    lda #SYS_EXIT
    jsr syscall
mkScr:
    jsr kLockScreen
    lda reuFsEnabled
    cmp #$A5
    beq mkFs
    lda #<mkNoFs; sta kPtr
    lda #>mkNoFs; sta kPtr+1
    jsr kPrintString
    jmp mkDone
mkFs:
    ldy #0
mkSkip:
    lda cmdArgsBuf,y
    beq mkBad
    cmp #$20
    bne mkArg
    iny
    bne mkSkip
mkArg:
    tya
    clc
    adc #<cmdArgsBuf
    sta kArg
    lda #>cmdArgsBuf
    adc #0
    sta kArg+1
    // trim trailing spaces
mkEnd:
    lda cmdArgsBuf,y
    beq mkTrim
    iny
    bne mkEnd
mkTrim:
    cpy #0
    beq mkBad
    lda cmdArgsBuf-1,y
    cmp #$20
    bne mkTerm
    dey
    jmp mkTrim
mkTerm:
    lda #0
    sta cmdArgsBuf,y
    jsr kDirMkdir
    bcs mkErr
    lda #<mkOk; sta kPtr
    lda #>mkOk; sta kPtr+1
    jsr kPrintString
    jmp mkDone
mkErr:
    lda kArg+6
    beq mkBadPath
    cmp #1
    beq mkNotFound
    cmp #2
    beq mkExists
    cmp #5
    beq mkFull
    jmp mkBadPath
mkBad:
    lda #<mkBadStr; sta kPtr
    lda #>mkBadStr; sta kPtr+1
    jmp mkPrint
mkNotFound:
    lda #<mkNfStr; sta kPtr
    lda #>mkNfStr; sta kPtr+1
    jmp mkPrint
mkExists:
    lda #<mkExStr; sta kPtr
    lda #>mkExStr; sta kPtr+1
    jmp mkPrint
mkFull:
    lda #<mkFullStr; sta kPtr
    lda #>mkFullStr; sta kPtr+1
    jmp mkPrint
mkBadPath:
    lda #<mkBadStr; sta kPtr
    lda #>mkBadStr; sta kPtr+1
mkPrint:
    jsr kPrintString
mkDone:
    jsr kNewline
    jsr kNewline
    jsr kUnlockScreen
    lda #SYS_EXIT
    jsr syscall
mkOk:       .text "created"; .byte 0
mkBadStr:   .text "? bad path"; .byte 0
mkNfStr:    .text "? not found"; .byte 0
mkExStr:    .text "? exists"; .byte 0
mkFullStr:  .text "? dir full"; .byte 0
mkNoFs:     .text "no fs"; .byte 0
