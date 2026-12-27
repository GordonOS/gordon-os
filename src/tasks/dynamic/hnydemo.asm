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

//  The snow: asterisks drawn with kGfxChar (a doubled MC glyph, 16x16 pixels), each
//  with its own countdown so they come and go out of step. They are drawn and erased
//  by the SAME call: the kernel's pixel op inverts what is under the glyph, so the
//  tree comes back untouched. The op is kernel state that the scheduler clears on
//  every switch, so setting it, the glyph and clearing it are one SEI'd run.
.const HNY_GFXOP   = $ED5D      // the kernel's gfxOp: 1 = XOR
.const HNY_SNOW    = 15         // flakes at once, each on its own timer
.const HNY_SNOW_INK = 3         // MC pixel value 3: the colour-RAM nibble, white
//  The greeting sits in the bottom two cell rows, which is exactly one doubled glyph
//  (16 lines): 18 characters at 8 MC pixels each is 144 of the 160, so 8 centres it.
.const HNY_GREET_Y  = 184
.const HNY_GREET_X  = 8

hnydemoBinStart:
    .word HDR_MAGIC
    //  ONE INSTANCE: the demo plays through sid.lib and the machine has one player, so
    //  a second `run hnydemo` is refused at the loader rather than loaded and left
    //  silent -- and the pool is never asked for a second copy of sid.lib.
    .byte KF_RELOCATABLE
    .word $5000
    .word hnydemoEnd - hnydemoStart
    .byte 0, HNY_ROW, 6
    .word (1 << LIB_GFX) | (1 << LIB_SID)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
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
    lda #1
    jsr kFillColorRam            // colour 1, white: MC pixel value 3 (the presents,
                                 //   and the snow) takes this nibble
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
    jsr hnyGreeting              // the tree is up: the greeting goes in at the bottom
    lda frameCount
    sta HNY_FRAME
    lda #16
    sta HNY_TICKS
    jsr hnySnowInit              // the flakes' countdowns, all off to begin with
hnyIdle:
    jsr kReadKey
    cmp #'q'
    beq hnyExit
    lda frameCount
    cmp HNY_FRAME
    beq hnyYield
    sta HNY_FRAME
    jsr hnySnowTick              // the flakes come and go on their own timers
    dec HNY_TICKS
    bne hnyYield
    lda #16
    sta HNY_TICKS
    lda HNY_PHASE
    eor #1
    sta HNY_PHASE
    jsr hnySnowAll               // XORed away before the boxes are repainted ...
    lda #30
    sta HNY_INDEX
    jsr hnyShapes
    jsr hnySnowAll               // ... and put back afterwards, so a flake can never
hnyYield:                        //   land on a fresh box and stay there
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
    sta hnyBx
    lda hnyBoxes+1,x
    sta hnyBy
    lda hnyBoxes+2,x
    sta hnyBw
    lda hnyBoxes+3,x
    sta hnyBh
    lda hnyBoxes+4,x
    cpx #30
    bcc hnyShapeDraw
    cpx #95
    bcs hnyShapeDraw
    ldy HNY_PHASE
    beq hnyShapeDraw
    eor #1                       // the lights the phase toggles
hnyShapeDraw:
    sta hnyBc
    jsr hnyBox
    lda HNY_INDEX
    clc
    adc #5
    sta HNY_INDEX
    jmp hnyShapes
hnyShapesDone:
    rts

// --- hnyBox -- fill a box one 2-bit pixel at a time, through kPlot ---
//  In: hnyBx (left, MC pixels), hnyBy (top line), hnyBw, hnyBh, hnyBc (colour 0-3).
//  kFillBox holds SEI for its whole loop, and thirteen boxes of it every repaint is a
//  stretch the scheduler cannot preempt -- the music child misses jiffies and the tune
//  stutters. kPlot takes its interrupt window one pixel at a time, so the scheduler
//  gets in between, and it writes the task's REU slot when the surface is not displayed,
//  which is why nothing here touches the framebuffer itself.
hnyBox:
    lda hnyBy
    sta hnyRow
    lda hnyBh
    sta hnyRows
hnyBoxRow:
    lda hnyBx
    sta hnyCol
    lda hnyBw
    sta hnyBn
hnyBoxPix:
    lda hnyBc
    ldx hnyCol
    ldy hnyRow
    clc                         // the column's high bit: a box is under 160 wide
    jsr kPlot
    inc hnyCol
    dec hnyBn
    bne hnyBoxPix
    inc hnyRow
    dec hnyRows
    bne hnyBoxRow
    rts

hnyBx:      .byte 0
hnyBy:      .byte 0
hnyBw:      .byte 0
hnyBh:      .byte 0
hnyBc:      .byte 0
hnyBn:      .byte 0
hnyRow:     .byte 0
hnyCol:     .byte 0
hnyRows:    .byte 0

// --- hnyGreeting -- the greeting in the bottom two rows, one doubled glyph at a time
//  kGfxChar takes 8 MC pixels a glyph and clobbers Y, so the index lives in memory
//  and each position is the index times eight, offset to centre the line.
hnyGreeting:
    lda #0
    sta hnyGrIx
hnyGrLoop:
    ldy hnyGrIx
    lda hnyGreet,y
    beq hnyGrDone
    sta hnyGrCh
    tya
    asl
    asl
    asl                         // x = the character * 8 pixels
    clc
    adc #HNY_GREET_X
    sta kArg
    lda #0
    sta kArg+1
    lda #HNY_GREET_Y
    sta kArg+2
    lda #HNY_SNOW_INK           // white, like the snow
    ldx hnyGrCh
    jsr kGfxChar
    inc hnyGrIx
    jmp hnyGrLoop
hnyGrDone:
    rts

hnyGrIx:    .byte 0
hnyGrCh:    .byte 0
hnyGreet:
    .text "Season's Greetings"
    .byte 0

// ==========================================
//  SNOW -- asterisks that come and go, drawn with the kernel's XOR pixel op
// ==========================================//  hnySnowInit -- every flake off, with a countdown of its own so they never move
//  in step.
hnySnowInit:
    ldx #0
hnySiLoop:
    lda #0
    sta hnySnOn,x
    jsr hnySnReset
    inx
    cpx #HNY_SNOW
    bcc hnySiLoop
    rts

//  hnySnowTick -- one frame of the snowfall: a flake whose countdown has run out
//  toggles -- off where it stands, or on somewhere new -- and counts down again.
hnySnowTick:
    ldx #0
hnySnLoop:
    dec hnySnT,x
    bne hnySnNext
    lda hnySnOn,x
    eor #1
    sta hnySnOn,x
    bne hnySnOnNow
    jsr hnySnBlit                // it is going out: the XOR takes it away
    jmp hnySnReload
hnySnOnNow:
    jsr hnySnPlace               // it is coming in: somewhere new
    jsr hnySnBlit
hnySnReload:
    jsr hnySnReset
hnySnNext:
    inx
    cpx #HNY_SNOW
    bcc hnySnLoop
    rts

//  hnySnReset -- a fresh countdown for flake X (20..83 frames). It takes the byte's
//  top six bits rather than a low mask, for the same reason the position does. kRandom
//  keeps X.
hnySnReset:
    jsr kRandom
    lsr
    lsr
    clc
    adc #20
    sta hnySnT,x
    rts

//  hnySnPlace -- a new position for flake X, anywhere a glyph fits: x 0..159 and
//  y 0..184 (the glyph is 16 lines tall, so 184 is the last top line). kRandom gives a
//  whole byte, so the range is folded back with ONE subtraction. A mask of the low bits
//  is what to avoid: it is the weakest end of an LFSR, and multiplying it reaches only
//  every eighth column.
hnySnPlace:
    stx hnySnIx
    jsr kRandom
    cmp #160
    bcc hnySpX
    sbc #160                    // 160..255 -> 0..95
hnySpX:
    ldy hnySnIx
    sta hnySnX,y
    jsr kRandom
    cmp #185
    bcc hnySpY
    sbc #185                    // 185..255 -> 0..70
hnySpY:
    sta hnySnY,y
    rts

//  hnySnBlit -- XOR the flake's glyph at its position. Called to draw and to erase:
//  the op inverts what is under it, so the tree comes back exactly as it was.
hnySnBlit:
    stx hnySnIx
    php
    sei
    lda #1
    sta HNY_GFXOP               // XOR -- kernel state, and a switch clears it
    lda hnySnX,x
    sta kArg
    lda #0
    sta kArg+1
    lda hnySnY,x
    sta kArg+2
    lda #HNY_SNOW_INK
    ldx #'*'
    jsr kGfxChar
    lda #0
    sta HNY_GFXOP
    plp
    ldx hnySnIx
    rts

//  hnySnowAll -- XOR every flake that is up. Twice over is a no-op, which is why one
//  routine serves both the take-it-away and the put-it-back around the lights.
hnySnowAll:
    ldx #0
hnySaLoop:
    lda hnySnOn,x
    beq hnySaNext
    jsr hnySnBlit
hnySaNext:
    inx
    cpx #HNY_SNOW
    bcc hnySaLoop
    rts

hnySnX:     .fill HNY_SNOW, 0
hnySnY:     .fill HNY_SNOW, 0
hnySnT:     .fill HNY_SNOW, 0
hnySnOn:    .fill HNY_SNOW, 0
hnySnIx:    .byte 0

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