// ==========================================
//  crash.inc -- pending kernel crash record viewer
// ==========================================

.const CR_DEC  = 0              // 6 bytes: decimal/hex output
.const CR_SLOT = 8

crash:
    lda #SYS_GETTID
    jsr syscall
    tax
    lda taskParent,x
    tax
    jsr kShareScreen
    bcc crScr
    lda #SYS_EXIT
    jsr syscall
crScr:
    jsr kLockScreen
    lda crashSlot
    cmp #$ff
    bne crHas
    jmp crNone
crHas:
    pha                         // slot
    lda crashPcHi
    pha
    lda crashPcLo
    pha
    lda #$ff
    sta crashSlot               // consume the record like the shell does
    lda #<crS0
    sta kPtr
    lda #>crS0
    sta kPtr+1
    jsr kPrintString
    tsx
    lda $0103,x                 // slot saved under PC hi/lo
    tay
    lda #CR_DEC
    jsr crPtr
    tya
    jsr kByteToDec
    lda #0
    sta (kPtr),y
    lda #CR_DEC
    jsr crPtr
    jsr kPrintString
    lda #<crS1
    sta kPtr
    lda #>crS1
    sta kPtr+1
    jsr kPrintString
    pla                         // PC lo
    tay
    lda #CR_DEC+2
    jsr crPtr
    tya
    jsr kByteToHex
    pla                         // PC hi
    tay
    lda #CR_DEC
    jsr crPtr
    tya
    jsr kByteToHex
    lda #CR_DEC
    jsr crPtr
    ldy #4
    lda #0
    sta (kPtr),y
    lda #CR_DEC
    jsr crPtr
    jsr kPrintString
    lda #<crS2
    sta kPtr
    lda #>crS2
    sta kPtr+1
    jsr kPrintString
    tsx
    lda $0103,x                 // slot again
    tax
    jsr kGetTaskName            // kPtr = name pointer
    lda kPtr
    ora kPtr+1
    beq crNoName
    jsr kPrintString
    jmp crEnd
crNoName:
    lda #'?'
    jsr kPrintChar
crEnd:
    jsr kNewline
    jsr kUnlockScreen
    lda #SYS_EXIT
    jsr syscall
crNone:
    lda #<crS3
    sta kPtr
    lda #>crS3
    sta kPtr+1
    jsr kPrintString
    jsr kNewline
    jsr kUnlockScreen
    lda #SYS_EXIT
    jsr syscall

// --- crPtr -- kPtr = dataPtr + A ---
crPtr:
    clc
    adc dataPtr
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    rts

crS0: .text "CRASH SLOT "; .byte 0
crS1: .text " PC $"; .byte 0
crS2: .text " NAME "; .byte 0
crS3: .text "CRASH NONE"; .byte 0
