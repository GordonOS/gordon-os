.encoding "screencode_mixed"

.const HNY_ROW = $02
.const HNY_RADIUS = $03
.const HNY_INDEX = $04
.const HNY_FRAME = $05
.const HNY_TICKS = $06
.const HNY_PHASE = $07

hnydemoBinStart:
    .word HDR_MAGIC
    .byte KF_RELOCATABLE | KF_RE_RUNNABLE
    .word $5000
    .word hnydemoEnd - hnydemoStart
    .byte 0, HNY_ROW, 6
    .word (1 << LIB_GFX)
    .byte hnydemoNameEnd - hnydemoName
hnydemoName:
    .text "hnydemo"
hnydemoNameEnd:
    .word 0, 0
    HeaderTail(hnydemoBinStart)

hnydemoStart:
    lda #0
    sta kArg
    sta kArg+1
    sta kArg+2
    sta kArg+3
    lda #1
    jsr kAllocBitmap
    bcc hnyAllocated
    lda #SYS_EXIT
    jsr syscall
hnyAllocated:
    jsr kDisableCursor
    lda #0
    jsr kClearBitmap
    lda #$57
    jsr kFillMatrix
    lda #2
    jsr kFillColorRam
    lda #SYS_GETTID
    jsr syscall
    tax
    php
    sei
    txa
    pha
    jsr kBlinkReset
    pla
    tax
    jsr kSwitchView
    plp

    lda #40
    sta HNY_ROW
    lda #0
    sta HNY_RADIUS
hnyTree:
    sei
    lda #80
    sec
    sbc HNY_RADIUS
    sta kArg
    lda #0
    sta kArg+1
    sta kArg+5
    lda HNY_ROW
    sta kArg+2
    sta kArg+6
    lda #80
    clc
    adc HNY_RADIUS
    sta kArg+4
    lda #1
    jsr kLine
    lda #SYS_YIELD
    jsr syscall
    inc HNY_ROW
    lda HNY_ROW
    and #1
    bne hnySameRadius
    inc HNY_RADIUS
hnySameRadius:
    lda HNY_ROW
    cmp #80
    bne hnyLowerTier
    lda #12
    sta HNY_RADIUS
    bne hnyTree
hnyLowerTier:
    cmp #120
    bne hnyCheckEnd
    lda #22
    sta HNY_RADIUS
    bne hnyTree
hnyCheckEnd:
    lda HNY_ROW
    cmp #160
    bcc hnyTree

    lda #0
    sta HNY_INDEX
    sta HNY_PHASE
    jsr hnyShapes
    lda frameCount
    sta HNY_FRAME
    lda #16
    sta HNY_TICKS
hnyIdle:
    jsr kReadKey
    cmp #'q'
    beq hnyExit
    lda frameCount
    cmp HNY_FRAME
    beq hnyYield
    sta HNY_FRAME
    dec HNY_TICKS
    bne hnyYield
    lda #16
    sta HNY_TICKS
    lda HNY_PHASE
    eor #1
    sta HNY_PHASE
    lda #30
    sta HNY_INDEX
    jsr hnyShapes
hnyYield:
    lda #SYS_YIELD
    jsr syscall
    jmp hnyIdle
hnyExit:
    lda #SYS_EXIT
    jsr syscall

hnyShapes:
    ldx HNY_INDEX
    lda hnyBoxes,x
    cmp #$ff
    beq hnyShapesDone
    sei
    sta kArg
    lda #0
    sta kArg+1
    sta kArg+5
    lda hnyBoxes+1,x
    sta kArg+2
    lda hnyBoxes+2,x
    sta kArg+4
    lda hnyBoxes+3,x
    sta kArg+6
    cpx #30
    bcc hnyShapeColor
    cpx #95
    bcs hnyShapeColor
    lda hnyBoxes+4,x
    ldy HNY_PHASE
    beq hnyShapeDraw
    eor #1
    bne hnyShapeDraw
hnyShapeColor:
    lda hnyBoxes+4,x
hnyShapeDraw:
    jsr kFillBox
    lda HNY_INDEX
    clc
    adc #5
    sta HNY_INDEX
    jmp hnyShapes
hnyShapesDone:
    rts

hnyBoxes:
    .byte 76, 159, 9, 18, 2
    .byte 79, 19, 3, 3, 2
    .byte 77, 22, 7, 3, 2
    .byte 75, 25, 11, 3, 2
    .byte 77, 28, 7, 3, 2
    .byte 79, 31, 3, 9, 2
    .byte 71, 68, 3, 5, 3
    .byte 86, 74, 3, 5, 2
    .byte 70, 91, 3, 5, 3
    .byte 88, 98, 3, 5, 3
    .byte 76, 108, 3, 5, 2
    .byte 62, 115, 3, 5, 3
    .byte 96, 116, 3, 5, 2
    .byte 60, 132, 3, 5, 3
    .byte 103, 134, 3, 5, 3
    .byte 77, 139, 3, 5, 2
    .byte 48, 151, 3, 5, 2
    .byte 91, 149, 3, 5, 3
    .byte 111, 153, 3, 5, 2
    .byte 28, 169, 13, 9, 3
    .byte 119, 170, 12, 8, 2
    .byte $ff
hnydemoEnd: