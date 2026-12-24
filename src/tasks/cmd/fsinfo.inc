// fsinfo.inc -- "fsinfo" command task body (moved out of the shell so the shell stays 17 pages)
.const PLF_DEC = 0
.const PLF_LINE = 8
.const PLF_FILES = 15
.const PLF_DIRS  = 17
.const PLF_DEAD  = 19
.const PLF_PG    = 21
.const PLF_IDX   = 22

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
    jsr fsCounts
pcfDone:
    jsr kNewline; jsr kNewline
    rts
pcfNoFs:
    :fsMsg(fsS_NOFS)
    jsr kNewline; jsr kNewline
    rts


// --- fsInc -- increment the 16-bit counter at instance offset Y ---
fsInc:
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    bcc fsIncRts
    iny
    lda (dataPtr),y
    adc #0
    sta (dataPtr),y
fsIncRts:
    rts

// --- fsCounts -- print "files:N dirs:N deleted:N" on a new line ---
//  Scans all 511 directory slots: live files (size != 0), live directories
//  (DIR flag, size 0), and tombstones (deleted bit).
fsCounts:
    ldy #PLF_FILES
    ldx #6
fcZero:
    lda #0
    sta (dataPtr),y
    iny
    dex
    bne fcZero
    ldy #PLF_PG
    lda #0
    sta (dataPtr),y
fcPage:
    ldy #PLF_PG
    lda (dataPtr),y
    cmp #64
    bcc fcPageGo
    jmp fcDone
fcPageGo:
    php
    sei
    clc
    jsr kReuDirPageDma
    ldy #PLF_IDX
    lda #0
    sta (dataPtr),y
fcEntry:
    ldy #PLF_IDX
    lda (dataPtr),y
    cmp #8
    bcc fcEntryGo
    jmp fcPageEnd
fcEntryGo:
    // skip slot 0 (page 0, entry 0 = filesystem header)
    cmp #0
    bne fcNotSlot0
    ldy #PLF_PG
    lda (dataPtr),y
    beq fcNext
fcNotSlot0:
    ldy #PLF_IDX
    lda (dataPtr),y
    asl; asl; asl; asl; asl
    tay
    lda reuDirBuf,y
    and #$80
    beq fcNotDead
    ldy #PLF_DEAD
    jsr fsInc
    jmp fcNext
fcNotDead:
    lda reuDirBuf,y
    and #REU_FS_F_DIR
    beq fcFile
    ldy #PLF_DIRS
    jsr fsInc
    jmp fcNext
fcFile:
    lda reuDirBuf+20,y
    bne fcFileLive
    lda reuDirBuf+21,y
    beq fcNext                 // size 0 non-directory: empty/stray
fcFileLive:
    ldy #PLF_FILES
    jsr fsInc
fcNext:
    ldy #PLF_IDX
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    jmp fcEntry
fcPageEnd:
    plp
    ldy #PLF_PG
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    jmp fcPage
fcDone:
    jsr kNewline
    :fsMsg(fsS_FILES)
    ldy #PLF_FILES
    lda (dataPtr),y
    pha
    iny
    lda (dataPtr),y
    tax
    pla
    jsr fsPrintDec
    :fsMsg(fsS_DIRS)
    ldy #PLF_DIRS
    lda (dataPtr),y
    pha
    iny
    lda (dataPtr),y
    tax
    pla
    jsr fsPrintDec
    :fsMsg(fsS_DEAD)
    ldy #PLF_DEAD
    lda (dataPtr),y
    pha
    iny
    lda (dataPtr),y
    tax
    pla
    jsr fsPrintDec
    jsr kNewline
    rts

// --- fsPrintDec -- print the 16-bit value in A(lo)/X(hi) as decimal ---
//  Values are 0..511 (directory slot counts). Builds up to 3 digits in
//  PLF_DEC (instance offset 0) and prints the string.
fsPrintDec:
    sta kArg
    stx kArg+1
    ldy #0
    ldx #0                      // hundreds digit
fpDH:
    lda kArg+1
    bne fpDHSub
    lda kArg
    cmp #100
    bcc fpDHDone
fpDHSub:
    lda kArg
    sec
    sbc #100
    sta kArg
    lda kArg+1
    sbc #0
    sta kArg+1
    inx
    jmp fpDH
fpDHDone:
    cpx #0
    beq fpDNoH
    txa
    clc
    adc #$30
    sta (dataPtr),y
    iny
fpDNoH:
    ldx #0                      // tens digit
fpDT:
    lda kArg
    cmp #10
    bcc fpDTDone
    sec
    sbc #10
    sta kArg
    inx
    jmp fpDT
fpDTDone:
    cpy #0
    bne fpDTShow
    cpx #0
    beq fpDNoT
fpDTShow:
    txa
    clc
    adc #$30
    sta (dataPtr),y
    iny
fpDNoT:
    lda kArg
    clc
    adc #$30
    sta (dataPtr),y
    iny
    lda #0
    sta (dataPtr),y
    lda dataPtr
    sta kPtr
    lda dataPtr+1
    sta kPtr+1
    jmp kPrintString

.encoding "screencode_mixed"
fsS_ACTIVE: .text "FS active  banks:"; .byte 0
fsS_SIZE:   .text " size:$"; .byte 0
fsS_NOFS:   .text "no fs"; .byte 0
fsS_FILES:  .text "files:"; .byte 0
fsS_DIRS:   .text " dirs:"; .byte 0
fsS_DEAD:   .text " deleted:"; .byte 0
