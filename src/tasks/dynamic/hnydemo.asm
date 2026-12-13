.encoding "screencode_mixed"

.const HNY_ROW = $02
.const HNY_RADIUS = $03
.const HNY_INDEX = $04
.const HNY_FRAME = $05
.const HNY_TICKS = $06
.const HNY_PHASE = $07

//  The music: `fuguegm.mus` + `fuguegm.str` as a PAIR, one half per SID chip, played
//  by a thread child through sid.lib. The config is the 20 bytes mode 2 takes: the
//  left file's FS offset, its three windows, the right file's offset, its three
//  windows, then the second chip's base. Both halves name the SAME three pages --
//  the player records which stream filled a window, so a shared set plays
//  identically and costs three pages instead of six.
.const HNY_REAP = 60             // yields to wait for the child to leave

hnydemoBinStart:
    .word HDR_MAGIC
    .byte KF_RELOCATABLE | KF_RE_RUNNABLE
    .word $5000
    .word hnydemoEnd - hnydemoStart
    .byte 0, HNY_ROW, 6
    .word (1 << LIB_GFX) | (1 << LIB_SID)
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

    jsr hnyMusic                 // the tune starts with the demo

    lda #40
    sta HNY_ROW
    lda #0
    sta HNY_RADIUS
hnyTree:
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
    jsr hnyMusicBye              // hush, reap the child, hand the windows back
    lda #SYS_EXIT
    jsr syscall

// ==========================================
//  MUSIC -- sid.lib called directly, from a thread child
// ==========================================
//  hnyMusic -- locate both halves, take the three windows, start the child.
//  Every failure is simply "no music": the demo is already on screen, and a tune is
//  not worth an error the viewer has to dismiss. kReuFindFile and kMalloc clobber
//  kPtr and kArg, so each name is set in kArg just before its call.
hnyMusic:
    lda #<hnyMusName
    sta kArg
    lda #>hnyMusName
    sta kArg+1
    jsr kReuFindFile             // C=1: not in the FS, so no music at all
    bcs hnyMuDone
    ldx #0
hnyMuLeft:
    lda reuFsPtr,x
    sta hnyCfg,x                 // config +0..+2: the left half's offset
    inx
    cpx #3
    bne hnyMuLeft
    lda #<hnyStrName
    sta kArg
    lda #>hnyStrName
    sta kArg+1
    jsr kReuFindFile             // no right half: a pair is not half a tune
    bcs hnyMuDone
    ldx #0
hnyMuRight:
    lda reuFsPtr,x
    sta hnyCfg+9,x               // config +9..+11: the right half's offset
    inx
    cpx #3
    bne hnyMuRight
    lda #3                       // three pages, shared by both streams
    jsr kMalloc
    bcs hnyMuDone
    lda kPtr
    sta hnyWinLo
    lda kPtr+1
    sta hnyWinHi
    ldy #3                       // the left stream's windows: +3..+8
    jsr hnyMuWinSet
    ldy #12                      // the right stream names the same three: +12..+17
    jsr hnyMuWinSet
    lda #0
    sta hnyCfg+18                // the second chip: $DE00
    lda #$de
    sta hnyCfg+19
    lda #<hnyMusicThread
    sta spawnPtr
    lda #>hnyMusicThread
    sta spawnPtr+1
    lda #$02
    sta kArg+6                   // the CHILD's ZP window: sid.lib's scratch range
    lda #9
    sta kArg+7
    lda #SYS_THREADSPAWN
    jsr syscall
    bcs hnyMuDone                // no free slot: the demo runs silent
    stx hnySlot
hnyMuDone:
    rts

//  hnyMuWinSet -- config +Y..+Y+5 := the three window pages, lo/hi interleaved.
//  The block is page-aligned, so every low byte is its own and the high bytes count
//  up from it. Clobbers A, X, Y.
hnyMuWinSet:
    ldx #0
hnyMuWinLoop:
    lda hnyWinLo
    sta hnyCfg,y
    iny
    txa
    clc
    adc hnyWinHi
    sta hnyCfg,y
    iny
    inx
    cpx #3
    bne hnyMuWinLoop
    rts

//  hnyMusicThread -- the child: the pair, for ever, until kSidHush ends it.
hnyMusicThread:
    lda #<hnyCfg
    sta kPtr
    lda #>hnyCfg
    sta kPtr+1
    lda #1
    sta kArg                     // delay: one tick a jiffy at 100%
    lda #0
    sta kArg+1                   // 0 = repeat for ever
    sta kArg+2                   // transpose: none, octaves and semitones
    sta kArg+3
    sta kArg+4                   // no silent jiffies: start at the first row
    sta kArg+5
    lda #2                       // a .mus + .str pair, one chip each
    jsr kSidPlay                 // returns when the hush ends the loop
    lda #SYS_EXIT
    jsr syscall

//  hnyMusicBye -- the exit: hush the chips (which ends the player loop), wait for
//  the child to go, and only then hand the windows back -- it may still be reading
//  them. A THREAD child shares this code, so it must not outlive the demo: sysExit
//  does not reap one (only `kill` cascades), hence the wait and the kill.
hnyMusicBye:
    lda hnySlot
    cmp #$ff
    beq hnyMbDone                // no child: nothing playing, nothing to free
    jsr kSidHush
    ldy #HNY_REAP
hnyMbWait:
    ldx hnySlot
    lda taskState,x
    beq hnyMbFree                // DEAD: it has left
    lda #SYS_YIELD
    jsr syscall
    dey
    bne hnyMbWait
    ldx hnySlot                  // it will not leave: take it out
    lda #SYS_KILL
    jsr syscall
hnyMbFree:
    lda hnyWinLo
    ora hnyWinHi
    beq hnyMbDone
    lda hnyWinLo
    sta kPtr
    lda hnyWinHi
    sta kPtr+1
    jsr kFree
hnyMbDone:
    rts

hnyCfg:     .fill 20, 0          // the pair's config block (mode 2)
hnyWinLo:   .byte 0
hnyWinHi:   .byte 0
hnySlot:    .byte $ff            // the music child's slot ($FF: none)
hnyMusName:
    .text "fuguegm.mus"
    .byte 0
hnyStrName:
    .text "fuguegm.str"
    .byte 0

hnyShapes:
    ldx HNY_INDEX
    lda hnyBoxes,x
    cmp #$ff
    beq hnyShapesDone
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