// pwd.inc -- print the current directory path (dir.lib + fsread.lib)
.const PWD_MAX    = 15
.const PWD_DEPTH  = 60
.const PWD_COUNT  = 61
.const PWD_SLOTLO = 62
.const PWD_SLOTHI = 63
.const PWD_OFF    = 64
.const PWD_FIRST  = 65
pwd:
    lda #SYS_GETTID
    jsr syscall
    tax
    lda taskParent,x
    tax
    jsr kShareScreen
    bcc pwScr
    lda #SYS_EXIT
    jsr syscall
pwScr:
    jsr kLockScreen
    jsr kDirGetCwd
    bcc pwGot
    lda #<pwBadStr; sta kPtr
    lda #>pwBadStr; sta kPtr+1
    jsr kPrintString
    jmp pwDone
pwGot:
    ldy #PWD_DEPTH; lda #0; sta (dataPtr),y
    ldy #PWD_OFF; lda #PWD_FIRST; sta (dataPtr),y
    ldy #PWD_SLOTLO; lda kArg+2; sta (dataPtr),y
    ldy #PWD_SLOTHI; lda kArg+3; sta (dataPtr),y
pwLoop:
    ldy #PWD_SLOTHI; lda (dataPtr),y; tax
    ldy #PWD_SLOTLO; lda (dataPtr),y
    cpx #0; bne pwWalk
    cmp #0; beq pwPrint
pwWalk:
    ldy #PWD_DEPTH; lda (dataPtr),y; cmp #PWD_MAX; bcc pwDepthOk
    jmp pwTooDeep
pwDepthOk:
    ldy #PWD_OFF; lda (dataPtr),y
    clc; adc dataPtr; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    ldy #PWD_SLOTHI; lda (dataPtr),y; tax
    ldy #PWD_SLOTLO; lda (dataPtr),y
    jsr kReuDirEntry
    bcs pwPrint
    ldy #PWD_SLOTLO; lda kArg+6; sta (dataPtr),y
    ldy #PWD_SLOTHI; lda kArg+7; sta (dataPtr),y
    ldy #PWD_DEPTH; lda (dataPtr),y; clc; adc #1; sta (dataPtr),y
    ldy #PWD_OFF; lda (dataPtr),y; clc; adc #12; sta (dataPtr),y
    jmp pwLoop
pwPrint:
    lda #<pwSlash; sta kPtr
    lda #>pwSlash; sta kPtr+1
    jsr kPrintString
    ldy #PWD_DEPTH; lda (dataPtr),y
    ldy #PWD_COUNT; sta (dataPtr),y
pwSegLoop:
    ldy #PWD_COUNT; lda (dataPtr),y; beq pwDone
    sec; sbc #1; sta (dataPtr),y
    ldy #PWD_OFF; lda (dataPtr),y; sec; sbc #12; sta (dataPtr),y
    clc; adc dataPtr; sta kPtr
    lda dataPtr+1; adc #0; sta kPtr+1
    jsr kPrintString
    ldy #PWD_COUNT; lda (dataPtr),y; beq pwDone
    lda #<pwSlash; sta kPtr
    lda #>pwSlash; sta kPtr+1
    jsr kPrintString
    jmp pwSegLoop
pwDone:
    jsr kNewline
    jsr kNewline
    jsr kUnlockScreen
    lda #SYS_EXIT
    jsr syscall
pwTooDeep:
    lda #<pwDeepStr; sta kPtr
    lda #>pwDeepStr; sta kPtr+1
    jsr kPrintString
    jmp pwDone
pwSlash:  .text "/"; .byte 0
pwBadStr: .text "? bad cwd"; .byte 0
pwDeepStr: .text "? path too long"; .byte 0
