.encoding "screencode_mixed"

// ==========================================
//  bchdemo -- the tune's OWN published clock, drawn
// ==========================================
//  A four-voice visualiser for `cpcts04` (Contrapunctus IV). The music is the
//  `.mus` + `.str` pair on both SID chips, played from a thread child through
//  sid.lib -- and everything the screen shows comes from what the player
//  publishes:
//
//      SID_POS_TICK   (SID_POS_BLOCK + 6)   the jiffies this pass has played
//      sidMeasure     ($404B)               the bar the tune last declared
//
//  The roll: four lanes (soprano, alto, tenor, bass), 40 one-pixel pitch lines
//  each (five cell rows of eight, drawn with kPrintGlyphAt); a column is one
//  EIGHTH of the bar (TEM $48 -> quarter 18 jiffies, eighth 9, bar 72), so the
//  40 columns of a lane are exactly five bars. The sweep writes one column per
//  eighth and moves on, wrapping at 40 -- so the strip is a rotating chart
//  recorder: the column the sweep is standing on is "now", the ones behind it
//  are the last five bars.
//
//  The caption line (row 24) is the TUNE TALKING. `cpcts04` carries an FLG
//  command at every landmark of the fugue -- the subject, the answer, the
//  episode, each middle entry, the stretti, the cadence -- and the player
//  publishes its operand: `sidFlag` for the .mus half, `sidFlag2` for the
//  bass's .str half. Each code selects one line of the caption table below, so
//  the music announces what it is doing and the program only prints it. The
//  landmarks and keys are those of the analysis of the piece published by
//  teoria.com ("Contrapunctus IV from the Art of the Fugue", Jose Rodriguez
//  Alvira); the codes and the wording are this task's own. A flag is a LEVEL,
//  not a queue: a caption holds until the next FLG arrives. A line
//  about one voice is printed in that voice's lane colour; an episode or a
//  chord, which belongs to no single voice, is printed in white.
//
//  The four parts come from the two tune files, decoded here as the sweep
//  reaches them: `.mus` carries voices 1-3 (soprano, alto, tenor) and `.str`
//  carries 1, 2 and 4 -- the bass is its third stream. Voices 1 and 2 are
//  played twice (once per chip); they are drawn once, from `.mus`.
//
//  The player's position block cannot supply the four playheads: a pair ticks
//  BOTH streams each jiffy and SID_POS_BLOCK holds whichever stream was
//  processed last, so a reader would see the two halves alternating every
//  jiffy. The sweep is therefore driven from the shared tick alone and its own
//  walk of the streams -- which is what makes the four lanes line up with the
//  sound, one column per eighth, exactly.
//
//  Keys: q exits (hushes the chips, reaps the child, hands the windows back).
//  The tune plays ONCE; once the player has gone the last screen is held for
//  a few seconds and the demo exits by itself.

.const BCH_POS_TICK = SID_POS_BLOCK + 6   // the player's played-jiffies word
.const BCH_EIGHTH   = 9                   // jiffies in an eighth at TEM $48
.const BCH_BARS     = 138                 // bars in this piece (the ruler's end)
.const BCH_BAR      = 72                  // jiffies in a 4/4 bar
.const BCH_REAP     = 60                  // yields to wait for the child to leave
.const BCH_LINGER   = 150                 // display frames the end screen is held (3 s)
.const BCH_SPACE    = $20
.const BCH_BARCOL   = 13                  // bar and beat: their own colour
.const BCH_MSGS     = 21                  // caption codes the tune publishes (FLG 1-21)

bchdemoBinStart:
    .word HDR_MAGIC
    .byte KF_RELOCATABLE
    .word $5000
    .word bchdemoEnd - bchdemoStart
    .byte 0, 0, 0                 // data size 0; no ZP window
    .word (1 << LIB_GFX) | (1 << LIB_SID)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte bchdemoNameEnd - bchdemoName
bchdemoName:
    .text "bchdemo"
bchdemoNameEnd:
    .word 0, 0
    HeaderTail(bchdemoBinStart)

bchdemoStart:
    lda #0
    sta kArg                  // border: black
    sta kArg+1                // bg0: black (the paper)
    sta kArg+2                // bg1/bg2: unused in hires, but kAllocScreen reads them
    sta kArg+3
    lda #0                    // standard hires bitmap
    jsr kAllocBitmap
    bcc bchHaveSurface
    lda #SYS_EXIT
    jsr syscall
bchHaveSurface:
    jsr kDisableCursor
    lda #0
    jsr kClearBitmap
    //  onto the screen the same way every demo does: the blink block lives in
    //  framebuffer pixels, so it is un-drawn inside the switch's SEI window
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

    jsr bchFurniture          // title, labels, ruler: drawn once
    jsr bchSetup             // the two files, the four stream starts, the music

bchIdle:
    jsr kReadKey
    cmp #'q'
    beq bchExit
    lda frameCount
    cmp bchFrame
    beq bchYield
    sta bchFrame
    lda bchRun
    beq bchYield
    jsr bchFrameStep
    ldx bchSlot               // the player child: once it has gone the tune is over
    lda taskState,x
    bne bchYield
    lda bchEnd                // hold the last screen, then leave
    bne bchEndHold
    lda #BCH_LINGER
    sta bchEnd
bchEndHold:
    dec bchEnd
    bne bchYield
    jmp bchExit
bchYield:
    lda #SYS_YIELD
    jsr syscall
    jmp bchIdle
bchExit:
    jsr bchMusicBye
    lda #SYS_EXIT
    jsr syscall

// ==========================================
//  SETUP
// ==========================================

//  bchSetup -- locate both halves, take the three player windows, decode the
//  two headers into the four stream starts, and spawn the child. Any failure
//  leaves bchRun = 0: the demo stays on screen, silent and still.
bchSetup:
    lda #0
    sta bchRun
    lda #<bchMusName
    sta kArg
    lda #>bchMusName
    sta kArg+1
    jsr kReuFindFile
    bcc bchHaveMus
    rts                       // no tune: bchRun stays 0
bchHaveMus:
    FSCopy(reuFsPtr, bchBaseM)
    lda #<bchStrName
    sta kArg
    lda #>bchStrName
    sta kArg+1
    jsr kReuFindFile
    bcc bchHaveStr
    rts
bchHaveStr:
    FSCopy(reuFsPtr, bchBaseS)

    //  the two 8-byte headers: load address, then the three stream sizes
    FSCopy(bchBaseM, reuFsPtr)
    lda #<bchHdr
    sta kPtr
    lda #>bchHdr
    sta kPtr+1
    lda #8
    sta bchLen16
    lda #0
    sta bchLen16+1
    jsr bchDma
    FSCopy(bchBaseS, reuFsPtr)
    lda #<bchHdr2
    sta kPtr
    lda #>bchHdr2
    sta kPtr+1
    lda #8
    sta bchLen16
    lda #0
    sta bchLen16+1
    jsr bchDma

    //  the stream starts: .mus voice n = 8 + the sizes before it
    FSCopy(bchBaseM, bchT)
    lda #8
    sta bchAdd
    lda #0
    sta bchAdd+1
    jsr bchTAdd
    ldx #0
    jsr bchTStore             // soprano
    lda bchHdr+2
    sta bchAdd
    lda bchHdr+3
    sta bchAdd+1
    jsr bchTAdd
    ldx #1
    jsr bchTStore             // alto
    lda bchHdr+4
    sta bchAdd
    lda bchHdr+5
    sta bchAdd+1
    jsr bchTAdd
    ldx #2
    jsr bchTStore             // tenor
    //  the bass: the .str's third stream
    FSCopy(bchBaseS, bchT)
    lda #8
    sta bchAdd
    lda #0
    sta bchAdd+1
    jsr bchTAdd
    lda bchHdr2+2
    sta bchAdd
    lda bchHdr2+3
    sta bchAdd+1
    jsr bchTAdd
    lda bchHdr2+4
    sta bchAdd
    lda bchHdr2+5
    sta bchAdd+1
    jsr bchTAdd
    ldx #3
    jsr bchTStore             // bass
    //  and the starts to rewind to when the tune repeats
    ldx #3
bchStartCopy:
    lda bchFsLo,x
    sta bchStartLo,x
    lda bchFsMid,x
    sta bchStartMid,x
    lda bchFsHi,x
    sta bchStartHi,x
    dex
    bpl bchStartCopy

    //  the player: three shared window pages, the 20-byte pair config, a child
    lda #3
    jsr kMalloc
    bcs bchSetupDone
    lda kPtr
    sta bchWinLo
    lda kPtr+1
    sta bchWinHi
    FSCopy(bchBaseM, bchCfg)          // config +0..+2: the left file
    ldy #3
    jsr bchWinSet             // ... its three windows at +3..+8
    FSCopy(bchBaseS, bchCfg+9)        // config +9..+11: the right file
    ldy #12
    jsr bchWinSet             // ... and the same three at +12..+17
    lda #0
    sta bchCfg+18             // the second chip: $DE00
    lda #$de
    sta bchCfg+19
    lda #<bchMusicThread
    sta spawnPtr
    lda #>bchMusicThread
    sta spawnPtr+1
    lda #$02
    sta kArg+6                // the CHILD's ZP window: sid.lib's scratch range
    lda #9
    sta kArg+7
    //  the player publishes the played jiffies as it goes but does NOT zero
    //  them when it claims the SID, so the sweep would start by reading the
    //  PREVIOUS pass's count and write every column at once: zero the word it
    //  follows before the child can publish its first jiffy
    lda #0
    sta BCH_POS_TICK
    sta BCH_POS_TICK+1
    lda #SYS_THREADSPAWN
    jsr syscall
    bcs bchSetupDone
    stx bchSlot
    lda #1
    sta bchRun
bchSetupDone:
    rts

//  bchWinSet -- config +Y..+Y+5 := the three window pages, lo/hi interleaved.
//  Clobbers A, X, Y.
bchWinSet:
    ldx #0
bchWinLoop:
    lda bchWinLo
    sta bchCfg,y
    iny
    txa
    clc
    adc bchWinHi
    sta bchCfg,y
    iny
    inx
    cpx #3
    bne bchWinLoop
    rts

//  bchDma -- kReuDmaRange with reuFsPtr and kPtr already set and the length in
//  bchLen16. The FS offset is kernel scratch shared with the loader and the
//  font, so the setup and the call are one interrupt-masked window.
bchDma:
    lda bchLen16
    sta kArg+6
    lda bchLen16+1
    sta kArg+7
    sei
    jsr kReuDmaRange
    cli
    rts

//  bchTAdd -- bchT (24 bits) += the 16-bit bchAdd. Clobbers A.
bchTAdd:
    lda bchT
    clc
    adc bchAdd
    sta bchT
    lda bchT+1
    adc bchAdd+1
    sta bchT+1
    lda bchT+2
    adc #0
    sta bchT+2
    rts

//  bchTStore -- bchFs[X] := bchT. Clobbers A.
bchTStore:
    lda bchT
    sta bchFsLo,x
    lda bchT+1
    sta bchFsMid,x
    lda bchT+2
    sta bchFsHi,x
    rts

// ==========================================
//  THE MUSIC -- sid.lib from a thread child
// ==========================================
bchMusicThread:
    lda #<bchCfg
    sta kPtr
    lda #>bchCfg
    sta kPtr+1
    lda #1
    sta kArg                  // delay: one tick a jiffy at 100%
    lda #1
    sta kArg+1                // 1 = play once: the child ends with the tune
    lda #0                    // and EVERY other argument is zero: an unset
    sta kArg+2                // transpose: none
    sta kArg+3
    sta kArg+4                // no silent jiffies: start at the first row
    sta kArg+5
    lda #2                    // a .mus + .str pair, one chip each
    jsr kSidPlay
    lda #SYS_EXIT
    jsr syscall

//  bchMusicBye -- hush the chips (which ends the player loop), wait for the
//  child to go, and only then hand the windows back: it may still be reading
//  them. A THREAD child shares this code, so it must not outlive the demo.
bchMusicBye:
    lda bchSlot
    cmp #$ff
    beq bchMbDone
    jsr kSidHush
    ldy #BCH_REAP
bchMbWait:
    ldx bchSlot
    lda taskState,x
    beq bchMbFree
    lda #SYS_YIELD
    jsr syscall
    dey
    bne bchMbWait
    ldx bchSlot
    lda #SYS_KILL
    jsr syscall
bchMbFree:
    lda bchWinLo
    ora bchWinHi
    beq bchMbDone
    lda bchWinLo
    sta kPtr
    lda bchWinHi
    sta kPtr+1
    jsr kFree
bchMbDone:
    rts

// ==========================================
//  THE ROLL
// ==========================================

//  bchFrameStep -- once per displayed frame: read the published jiffies and
//  write every sweep column the clock has reached. A clock that went backwards
//  is the player looping the tune: the walk starts again from bar 1.
bchFrameStep:
    lda BCH_POS_TICK
    sta bchTick
    lda BCH_POS_TICK+1
    sta bchTick+1
    lda bchTick
    cmp bchLast
    lda bchTick+1
    sbc bchLast+1
    bcs bchNoRewind
    jsr bchRewind
bchNoRewind:
    lda bchTick
    sta bchLast
    lda bchTick+1
    sta bchLast+1
bchSweepLoop:
    lda bchTick
    cmp bchNext
    lda bchTick+1
    sbc bchNext+1
    bcc bchSweepDone
    jsr bchColumn
    lda bchNext
    clc
    adc #BCH_EIGHTH
    sta bchNext
    lda bchNext+1
    adc #0
    sta bchNext+1
    jmp bchSweepLoop
bchSweepDone:
    jsr bchShowBar            // the bar and the beat, from the published measure
    jsr bchFlags              // and the caption the tune has published
    jsr bchWipeCol            // a column of the ring wipe, if one is running
    rts

//  bchRewind -- the tune began again: back to each stream's start, column 0.
bchRewind:
    ldx #3
bchRewindLoop:
    lda bchStartLo,x
    sta bchFsLo,x
    lda bchStartMid,x
    sta bchFsMid,x
    lda bchStartHi,x
    sta bchFsHi,x
    lda #0
    sta bchLeft,x
    dex
    bpl bchRewindLoop
    lda #0
    sta bchCol
    sta bchNext
    sta bchNext+1
    sta bchEighth
    sta bchBeat
    rts

//  bchColumn -- write one sweep column for all four voices, advance the
//  column (wrapping at 40) and the eighth within the bar.
bchColumn:
    lda #0
    sta bchV
bchColVoice:
    ldx bchV
    lda bchLeft,x
    bne bchColHave
    jsr bchFetch              // decode the next note of this voice
    ldx bchV
bchColHave:
    dec bchLeft,x
    lda bchColour,x
    jsr kSetTextColor
    lda #0
    sta bchR
bchColRow:
    lda bchV
    tax
    lda bchRow,x              // the pitch level, 0 (lane top) to 39, or $FF
    cmp #40
    bcs bchColBlank
    lsr
    lsr
    lsr                       // the cell row inside the lane
    cmp bchR
    bne bchColBlank
    lda bchV
    tax
    lda bchRow,x
    and #$07                  // the line within that cell
    jmp bchColGlyph
bchColBlank:
    lda #8                    // the blank glyph
bchColGlyph:
    asl
    asl
    asl                       // glyph index * 8
    sta bchTmp
    lda #<bchGlyphs
    clc
    adc bchTmp
    sta srcPtr
    lda #>bchGlyphs
    adc #0
    sta srcPtr+1
    lda bchV
    tax
    lda bchLaneTop,x
    clc
    adc bchR
    tay
    ldx bchCol
    jsr kPrintGlyphAt
    inc bchR
    lda bchR
    cmp #5
    bne bchColRow
    inc bchV
    lda bchV
    cmp #4
    bne bchColVoice
    //  the beat this column belongs to (two columns an beat)
    lda bchEighth
    lsr
    clc
    adc #1
    cmp bchBeat
    beq bchColBeatOk
    sta bchBeat
    jsr bchShowBeat
bchColBeatOk:
    inc bchEighth
    lda bchEighth
    cmp #8
    bne bchColNext
    lda #0
    sta bchEighth
bchColNext:
    lda bchCol
    clc
    adc #1
    cmp #40
    bne bchColStore
    //  the ring has wrapped: everything to the right of column 0 still holds
    //  the PREVIOUS pass, so start wiping it -- one column a frame
    lda #0
    sta bchCol
    lda #1
    sta bchWipe
    rts
bchColStore:
    sta bchCol
    rts

//  bchWipeCol -- one column of that wipe: blank it in all four lanes. The
//  sweep keeps writing to the left of the wipe (a column an eighth, the wipe a
//  column a frame), so the two never meet; a column the sweep has already
//  rewritten this pass is skipped rather than blanked.
bchWipeCol:
    lda bchWipe
    beq bchWipeDone
    cmp bchCol
    bcc bchWipeNext
    jsr bchClearCol
bchWipeNext:
    inc bchWipe
    lda bchWipe
    cmp #40
    bne bchWipeDone
    lda #0
    sta bchWipe
bchWipeDone:
    rts

//  bchClearCol -- the blank glyph down column bchWipe, all four lanes.
bchClearCol:
    lda #<bchBlankGlyph
    sta srcPtr
    lda #>bchBlankGlyph
    sta srcPtr+1
    lda #0
    sta bchV
bchClrVoice:
    lda #0
    sta bchR
bchClrRow:
    lda bchV
    tax
    lda bchLaneTop,x
    clc
    adc bchR
    tay
    ldx bchWipe
    jsr kPrintGlyphAt
    inc bchR
    lda bchR
    cmp #5
    bne bchClrRow
    inc bchV
    lda bchV
    cmp #4
    bne bchClrVoice
    rts

//  bchFetch -- decode the next note of the voice in X from its stream in the
//  REU filesystem. Sets bchLeft,x (eighths) and bchRow,x (the lane line, 0 at
//  the lane top to 39 at its bottom, or $FF for a rest) and advances the
//  cursor. X is the voice on entry and return.
bchFetch:
    stx bchV
bchFetchLoop:
    ldx bchV
    lda bchFsLo,x
    sta reuFsPtr
    lda bchFsMid,x
    sta reuFsPtr+1
    lda bchFsHi,x
    sta reuFsPtr+2
    lda #<bchPair
    sta kPtr
    lda #>bchPair
    sta kPtr+1
    lda #2
    sta bchLen16
    lda #0
    sta bchLen16+1
    jsr bchDma
    ldx bchV
    lda bchFsLo,x
    clc
    adc #2
    sta bchFsLo,x
    lda bchFsMid,x
    adc #0
    sta bchFsMid,x
    lda bchFsHi,x
    adc #0
    sta bchFsHi,x
    lda bchPair
    and #$03
    beq bchFetchNote
    //  a command pair: HLT means the stream ended -- rewind this voice
    lda bchPair
    cmp #$01
    bne bchFetchLoop
    lda bchPair+1
    cmp #$4f
    bne bchFetchLoop
    ldx bchV
    lda bchStartLo,x
    sta bchFsLo,x
    lda bchStartMid,x
    sta bchFsMid,x
    lda bchStartHi,x
    sta bchFsHi,x
    jmp bchFetchLoop
bchFetchNote:
    //  duration: bits 2-4 hold the code (2 whole, 3 half, 4 quarter, 5 eighth)
    lda bchPair
    lsr
    lsr
    and #$07
    sec
    sbc #2
    tay
    lda bchLen8,y
    sta bchTmp
    lda bchPair
    and #$20                  // dotted: one and a half
    beq bchFetchLen
    lda bchTmp
    lsr
    clc
    adc bchTmp
    sta bchTmp
bchFetchLen:
    ldx bchV
    lda bchTmp
    sta bchLeft,x
    //  pitch: note 1..7 = C..B, then the accidental, then the octave
    lda bchPair+1
    and #$07
    beq bchFetchRest
    tay
    lda bchSemi,y
    sta bchTmp2
    lda bchPair+1
    lsr
    lsr
    lsr
    lsr
    lsr
    lsr                       // bits 6-7: 1 sharp, 2 normal, 3 flat
    cmp #1
    bne bchAccCheck
    inc bchTmp2
    jmp bchAccDone
bchAccCheck:
    cmp #3
    bne bchAccDone
    dec bchTmp2
bchAccDone:
    lda bchPair+1
    lsr
    lsr
    lsr
    and #$07                  // the field is 7 - octave
    sta bchTmp
    lda #7
    sec
    sbc bchTmp
    clc
    adc #1                    // octave + 1
    sta bchTmp
    asl
    asl                       // 4 * (octave + 1)
    sta bchChar
    asl                       // 8 * (octave + 1)
    clc
    adc bchChar
    clc
    adc bchTmp2
    ldx bchV
    sec
    sbc bchLow,x              // the voice's lowest pitch -> the table index
    bcc bchFetchRest
    cmp #32
    bcs bchFetchRest
    sta bchTmp
    lda bchV
    asl
    asl
    asl
    asl
    asl                       // voice * 32
    clc
    adc bchTmp
    tay
    lda bchLvlTab,y
    ldx bchV
    sta bchRow,x
    rts
bchFetchRest:
    ldx bchV
    lda #$ff
    sta bchRow,x
    rts

// ==========================================
//  THE SCREEN
// ==========================================

//  bchFurniture -- the static cells: title, the BEAT/BAR labels, the ruler
//  under the roll and the four voice colours.
bchFurniture:
    lda #1
    jsr kSetTextColor
    lda #1
    sta bchDcol
    lda #0
    sta bchTrow
    lda #<bchTitle
    sta kPtr
    lda #>bchTitle
    sta kPtr+1
    jsr bchPuts
    lda #1
    sta bchDcol
    lda #1
    sta bchTrow
    lda #<bchSub
    sta kPtr
    lda #>bchSub
    sta kPtr+1
    jsr bchPuts
    lda #BCH_BARCOL
    jsr kSetTextColor
    lda #0
    sta bchDcol
    lda #22
    sta bchTrow
    lda #<bchBarLbl
    sta kPtr
    lda #>bchBarLbl
    sta kPtr+1
    jsr bchPuts
    lda #8
    sta bchDcol
    lda #<bchBeatLbl
    sta kPtr
    lda #>bchBeatLbl
    sta kPtr+1
    jsr bchPuts
    lda #1
    jsr kSetTextColor
    lda #0
    sta bchDcol
    lda #23
    sta bchTrow
    lda #<bchRuler
    sta kPtr
    lda #>bchRuler
    sta kPtr+1
    jsr bchPuts
    rts

// ==========================================
//  THE CAPTION LINE -- the tune's FLG codes, printed
// ==========================================

//  bchFlags -- follow the tune's two flag bytes and print the caption of any
//  value that is new. sidFlag carries the .mus half (soprano, alto, tenor),
//  sidFlag2 the bass's .str half; both are zeroed when the player claims the
//  SID, so a caption is only ever printed for a code the tune itself published.
bchFlags:
    lda sidFlag
    cmp bchFlag
    beq bchFlagsTwo
    sta bchFlag
    jsr bchSay
bchFlagsTwo:
    lda sidFlag2
    cmp bchFlag2
    beq bchFlagsDone
    sta bchFlag2
    jsr bchSay
bchFlagsDone:
    rts

//  bchSay -- the caption for the flag code in A, on row 24. The table is one
//  NUL-terminated blob (code 0 is the empty string), so the code walks it: a
//  code past the end, or 0, leaves the line blank.
bchSay:
    sta bchCode
    sta bchTmp
    lda #<bchBlank
    sta kPtr
    lda #>bchBlank
    sta kPtr+1
    lda #0
    sta bchDcol
    lda #24
    sta bchTrow
    jsr bchPuts                // blank the line (a space glyph draws nothing)
    lda bchTmp
    beq bchSayDone
    cmp #BCH_MSGS + 1
    bcs bchSayDone
    ldx bchCode
    lda bchMsgCol,x            // the caption's own colour
    jsr kSetTextColor
    lda #<bchMsgs
    sta kPtr
    lda #>bchMsgs
    sta kPtr+1
bchSayWalk:
    lda bchTmp
    beq bchSayShow
    dec bchTmp
bchSaySkip:
    ldy #0
    lda (kPtr),y
    beq bchSayNext
    jsr bchSpNext
    jmp bchSaySkip
bchSayNext:
    jsr bchSpNext
    jmp bchSayWalk
bchSayShow:
    lda #0
    sta bchDcol
    lda #24
    sta bchTrow
    jsr bchPuts
bchSayDone:
    rts

//  bchSpNext -- kPtr := kPtr + 1.
bchSpNext:
    inc kPtr
    bne bchSpNext2
    inc kPtr+1
bchSpNext2:
    rts

//  bchPuts -- print the NUL-terminated string at (kPtr) at (bchDcol, bchTrow)
//  in the current text colour. kPrintCharAt clobbers kPtr, so the walking
//  pointer lives in bchSP and is loaded into kPtr before every read.
bchPuts:
    lda kPtr
    sta bchSP
    lda kPtr+1
    sta bchSP+1
bchPutsLoop:
    lda bchSP
    sta kPtr
    lda bchSP+1
    sta kPtr+1
    ldy #0
    lda (kPtr),y
    beq bchPutsDone
    ldx bchDcol
    ldy bchTrow
    jsr kPrintCharAt
    inc bchDcol
    inc bchSP
    bne bchPutsLoop
    inc bchSP+1
    jmp bchPutsLoop
bchPutsDone:
    rts

//  bchShowBar -- the bar from the published `sidMeasure`, and the progress
//  marker under the roll, reprinted only when the declaration changes.
bchShowBar:
    lda sidMeasure
    cmp bchBar
    bne bchBarNew
    lda sidMeasure+1
    cmp bchBarHi
    bne bchBarNew
    rts
bchBarNew:
    lda sidMeasure
    sta bchBar
    lda sidMeasure+1
    sta bchBarHi
    lda #BCH_BARCOL
    jsr kSetTextColor
    //  blank the three digit cells, then place the digits right-aligned
    lda #BCH_SPACE
    ldx #4
    ldy #22
    jsr kPrintCharAt
    lda #BCH_SPACE
    ldx #5
    ldy #22
    jsr kPrintCharAt
    lda #BCH_SPACE
    ldx #6
    ldy #22
    jsr kPrintCharAt
    lda #<bchDec
    sta kPtr
    lda #>bchDec
    sta kPtr+1
    lda sidMeasure            // the piece is 138 bars, so a byte holds it
    jsr kByteToDec            // Y = digits written, bchDec holds them
    tya
    sta bchCount
    lda #7
    sec
    sbc bchCount
    sta bchDcol
    lda #0
    sta bchIdx
bchBarPut:
    ldy bchIdx
    cpy bchCount
    beq bchBarProg
    lda bchDec,y
    ldx bchDcol
    ldy #22
    jsr kPrintCharAt
    inc bchDcol
    inc bchIdx
    jmp bchBarPut
bchBarProg:
    //  the progress marker: one cell per four bars
    lda bchBar
    lsr
    lsr
    cmp bchProg
    beq bchShowBarRts
    sta bchTmp
    lda bchProg
    cmp #$ff
    beq bchProgNew
    //  put the ruler's dash back where the marker was
    lda #1
    jsr kSetTextColor
    lda #'-'
    ldx bchProg
    ldy #23
    jsr kPrintCharAt
bchProgNew:
    lda bchTmp
    sta bchProg
    lda #1
    jsr kSetTextColor
    lda #'#'
    ldx bchProg
    ldy #23
    jsr kPrintCharAt
bchShowBarRts:
    rts

//  bchShowBeat -- A = the beat (1-4): one cell at row 22, column 14.
bchShowBeat:
    clc
    adc #$30                  // '0' + beat: the same code in both encodings
    sta bchChar
    lda #BCH_BARCOL
    jsr kSetTextColor
    lda bchChar
    ldx #14
    ldy #22
    jsr kPrintCharAt
    rts

// ==========================================
//  DATA
// ==========================================
bchTitle:
    .text "bchdemo - Contrapunctus IV (J.S. Bach)"
    .byte 0
bchSub:
    .text "4 voices, one column an eighth"
    .byte 0
bchBarLbl:
    .text "BAR"
    .byte 0
bchBeatLbl:
    .text "BEAT"
    .byte 0
bchRuler:
    .text "-----------------------------------"
    .byte 0
bchMusName:
    .text "cpcts04.mus"
    .byte 0
bchStrName:
    .text "cpcts04.str"
    .byte 0

//  the captions, in FLG code order: a NUL-terminated line each, code 0 blank, so
//  the code is a WALK over this blob -- no pointer table and no fixups
bchMsgs:
    .byte 0
    .text "Soprano: subject - the theme inverted"
    .byte 0
    .text "Alto: tonal answer, a 4th below"
    .byte 0
    .text "Tenor: the subject again"
    .byte 0
    .text "Bass: answer - exposition complete"
    .byte 0
    .text "Episode: the motives in dialogue"
    .byte 0
    .text "Soprano: subject in F major"
    .byte 0
    .text "Alto: subject in C major"
    .byte 0
    .text "Tenor: subject in G minor"
    .byte 0
    .text "Bass: subject in G minor, then D minor"
    .byte 0
    .text "Long episode: the motives modulate"
    .byte 0
    .text "Bass: varied subject in F major"
    .byte 0
    .text "Tenor: varied subject in G minor"
    .byte 0
    .text "Alto: subject in D minor"
    .byte 0
    .text "Soprano: subject in A minor"
    .byte 0
    .text "Episode: the motives carry on"
    .byte 0
    .text "Tenor and bass: stretto in thirds"
    .byte 0
    .text "Soprano and alto: stretto in sixths"
    .byte 0
    .text "Episode: the last modulation"
    .byte 0
    .text "Tenor: varied subject in G minor"
    .byte 0
    .text "Alto: the final entry of the subject"
    .byte 0
    .text "D major chord - the fugue ends"
    .byte 0

//  the colour each caption is printed in: the voice's own lane colour when the
//  line is about one voice (S 7, A 5, T 3, B 10), else white (1)
bchMsgCol:
    .byte 1, 7, 5, 3, 10, 1, 7, 5, 3, 10, 1
    .byte 10, 3, 5, 7, 1, 1, 1, 1, 3, 5, 1

//  forty spaces: the caption line's own clear
bchBlank:
    .text "                                        "
    .byte 0


//  lane tops (row of the lane's first line) and voice colours:
//  soprano 7 yellow, alto 5 green, tenor 3 cyan, bass 10 light red
bchLaneTop:
    .byte 2, 7, 12, 17
bchColour:
    .byte 7, 5, 3, 10
//  each voice's lowest pitch: the row table is indexed by midi - this
bchLow:
    .byte 62, 57, 47, 38
//  duration code - 2 (whole, half, quarter, eighth) -> eighths
bchLen8:
    .byte 8, 4, 2, 1
//  note index 1..7 (C..B) -> semitone within the octave
bchSemi:
    .byte 0, 0, 2, 4, 5, 7, 9, 11
//  pitch -> lane line (0..39), 32 bytes a voice, indexed by midi - bchLow[voice].
//  Line 0 is the TOP of the lane, so the table runs DOWN as the pitch RISES;
//  the spans are the score's own ranges (soprano D4..C6, alto A3..G5,
//  tenor B2..Bb4, bass D2..D4) and $FF means "off the lane" (a rest).
bchLvlTab:
    .byte 39, 37, 35, 34, 32, 30, 28, 27, 25, 23, 21, 20, 18, 16, 14, 12, 11, 9, 7, 5, 4, 2, 0, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 39, 37, 35, 34, 32, 30, 28, 27, 25, 23, 21, 20, 18, 16, 14, 12, 11, 9, 7, 5, 4, 2, 0, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 39, 37, 36, 34, 32, 31, 29, 27, 25, 24, 22, 20, 19, 17, 15, 14, 12, 10, 8, 7, 5, 3, 2, 0, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 39, 37, 36, 34, 32, 31, 29, 28, 26, 24, 23, 21, 20, 18, 16, 15, 13, 11, 10, 8, 6, 5, 3, 2, 0, 255, 255, 255, 255, 255, 255, 255

//  nine 8-byte glyphs for kPrintGlyphAt: a full-width (8-pixel) bar on one line of the
//  cell (indices 0..7), then the blank a column's idle rows draw (index 8),
//  so five cells of eight lines give each lane 40 pitch lines
bchGlyphs:
    .byte $ff, 0, 0, 0, 0, 0, 0, 0
    .byte 0, $ff, 0, 0, 0, 0, 0, 0
    .byte 0, 0, $ff, 0, 0, 0, 0, 0
    .byte 0, 0, 0, $ff, 0, 0, 0, 0
    .byte 0, 0, 0, 0, $ff, 0, 0, 0
    .byte 0, 0, 0, 0, 0, $ff, 0, 0
    .byte 0, 0, 0, 0, 0, 0, $ff, 0
    .byte 0, 0, 0, 0, 0, 0, 0, $ff
bchBlankGlyph:
    .byte 0, 0, 0, 0, 0, 0, 0, 0

// --- state -------------------------------------------------------------
bchFrame:   .byte 0
bchCol:     .byte 0
bchR:       .byte 0
bchV:       .byte 0
bchEighth:  .byte 0
bchBeat:    .byte 0
bchBar:     .byte 0
bchBarHi:   .byte 0
bchProg:    .byte $ff
bchRun:     .byte 0
bchEnd:     .byte 0
bchFlag:    .byte 0
bchFlag2:   .byte 0
bchWipe:    .byte 0
bchCode:    .byte 0
bchTmp:     .byte 0
bchTmp2:    .byte 0
bchChar:    .byte 0
bchCount:   .byte 0
bchIdx:     .byte 0
bchDcol:    .byte 0
bchSP:      .word 0
bchTick:    .word 0
bchLast:    .word 0
bchNext:    .word 0
bchLen16:   .word 0
bchAdd:     .word 0
bchT:       .fill 3, 0
bchBaseM:   .fill 3, 0
bchBaseS:   .fill 3, 0
bchHdr:     .fill 8, 0
bchHdr2:    .fill 8, 0
bchPair:    .fill 2, 0
bchDec:     .fill 4, 0
bchFsLo:    .fill 4, 0
bchFsMid:   .fill 4, 0
bchFsHi:    .fill 4, 0
bchStartLo: .fill 4, 0
bchStartMid:.fill 4, 0
bchStartHi: .fill 4, 0
bchLeft:    .fill 4, 0
bchRow:     .fill 4, 5
bchTrow:    .byte 0
bchCfg:     .fill 20, 0
bchWinLo:   .byte 0
bchWinHi:   .byte 0
bchSlot:    .byte $ff

bchdemoEnd:
