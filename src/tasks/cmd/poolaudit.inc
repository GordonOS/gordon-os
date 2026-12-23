// ==========================================
//  poolaudit.inc -- pool bitmap consistency audit
// ==========================================
//  Expected bitmap is built in the instance buffer from the same tables the
//  shell's `pool` command walks:
//    - dyn tasks: code pages (shared residency records once, swapped skipped)
//      and program-RAM pages;
//    - malloc blocks: unswapped owner blocks;
//    - loaded libraries: libStartPage/libPages.
//  Then every pool page 0..POOL_PAGES-1 is compared with poolBitmap.

.const PA_EXPECT = 0            // 15 bytes: expected bitmap
.const PA_PAGE   = 15
.const PA_TMP    = 16
.const PA_CUR    = 17
.const PA_N      = 18
.const PA_MIS    = 19
.const PA_USED   = 20
.const PA_FREE   = 21
.const PA_RUNS   = 22
.const PA_MAX    = 23
.const PA_RUNLEN = 24
.const PA_INRUN  = 25
.const PA_IDX    = 26
.const PA_DEC    = 27           // 4 bytes: decimal output buffer

poolaudit:
    lda #SYS_GETTID
    jsr syscall                 // A = own slot
    tax
    lda taskParent,x            // shell owns the screen we print on
    tax
    jsr kShareScreen
    bcc paScr
    lda #SYS_EXIT
    jsr syscall
paScr:
    jsr kLockScreen

    // zero the expected bitmap and counters
    ldy #0
    ldx #15
    lda #0
paZero:
    sta (dataPtr),y
    iny
    dex
    bne paZero
    ldy #PA_MIS
    ldx #12
    lda #0
paZero2:
    sta (dataPtr),y
    iny
    dex
    bne paZero2

    // --- loaded libraries ---
    ldx #0
paLibLp:
    cpx #MAX_LIBS
    bcs paLibDone
    txa
    ldy #PA_IDX
    sta (dataPtr),y
    lda libStartPage,x
    cmp #$ff
    beq paLibNext
    pha                         // start page
    lda libPages,x
    tax                         // pages
    pla
    jsr paMarkRun
paLibNext:
    ldy #PA_IDX
    lda (dataPtr),y
    clc
    adc #1
    tax
    jmp paLibLp
paLibDone:

    // --- dynamic task code pages ---
    ldx #0
paDynLp:
    cpx #MAX_DYN_TASKS
    bcs paDynDone
    txa
    ldy #PA_IDX
    sta (dataPtr),y
    lda dynTaskId,x
    cmp #$ff
    beq paDynNext
    lda dynTaskFlags,x
    and #DYN_FLAG_SWAPPED
    bne paDynNext               // swapped out -- no pool pages
    lda dynTaskResidency,x
    cmp #$ff
    beq paDynSingle
    tax                         // X = residency record index
    lda resStartPage,x
    pha
    lda resPageCount,x
    tax                         // X = page count
    pla
    jsr paMarkRun
    jmp paDynNext
paDynSingle:
    lda dynTaskStartPage,x
    pha
    lda dynTaskPageCount,x
    tax
    pla
    jsr paMarkRun
paDynNext:
    ldy #PA_IDX
    lda (dataPtr),y
    clc
    adc #1
    tax
    jmp paDynLp
paDynDone:

    // --- program-RAM blocks (one per dyn slot) ---
    ldx #0
paRamLp:
    cpx #MAX_DYN_TASKS
    bcs paRamDone
    txa
    ldy #PA_IDX
    sta (dataPtr),y
    lda dynTaskId,x
    cmp #$ff
    beq paRamNext
    lda dynTaskRamPages,x
    beq paRamNext
    lda dynTaskRamStartPage,x
    cmp #$ff
    beq paRamNext               // swapped out -- no pool pages
    pha
    lda dynTaskRamPages,x
    tax
    pla
    jsr paMarkRun
paRamNext:
    ldy #PA_IDX
    lda (dataPtr),y
    clc
    adc #1
    tax
    jmp paRamLp
paRamDone:

    // --- malloc blocks ---
    ldx #0
paMalLp:
    cpx #MAX_MALLOC_BLOCKS
    bcs paMalDone
    txa
    ldy #PA_IDX
    sta (dataPtr),y
    lda mallocOwner,x
    cmp #$ff
    beq paMalNext
    lda mallocSwapped,x
    bne paMalNext               // swapped out -- no pool pages
    lda mallocStartPage,x
    pha
    lda mallocPages,x
    tax
    pla
    jsr paMarkRun
paMalNext:
    ldy #PA_IDX
    lda (dataPtr),y
    clc
    adc #1
    tax
    jmp paMalLp
paMalDone:

    // --- compare every pool page and compute fragmentation ---
    ldx #0
paAudLp:
    cpx #POOL_PAGES
    bcs paAudDone
    txa
    ldy #PA_IDX
    sta (dataPtr),y
    txa
    jsr paExpBit
    ldy #PA_TMP
    sta (dataPtr),y             // expected mask
    ldy #PA_IDX
    lda (dataPtr),y
    jsr paActBit
    ldy #PA_TMP
    eor (dataPtr),y
    beq paMatch
    ldy #PA_MIS
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
paMatch:
    ldy #PA_TMP
    lda (dataPtr),y
    beq paFreePage
    // used page: count, break any free run
    ldy #PA_USED
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    ldy #PA_RUNLEN
    lda #0
    sta (dataPtr),y
    ldy #PA_INRUN
    lda #0
    sta (dataPtr),y
    jmp paAudNext
paFreePage:
    ldy #PA_FREE
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    ldy #PA_INRUN
    lda (dataPtr),y
    bne paHaveRun
    lda #1
    sta (dataPtr),y
    ldy #PA_RUNS
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
paHaveRun:
    ldy #PA_RUNLEN
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    ldy #PA_MAX
    cmp (dataPtr),y
    bcc paAudNext
    beq paAudNext
    sta (dataPtr),y
paAudNext:
    ldy #PA_IDX
    lda (dataPtr),y
    clc
    adc #1
    tax
    jmp paAudLp
paAudDone:

    // --- report ---
    ldy #PA_MIS
    lda (dataPtr),y
    bne paMismatch
paOkStr:
    lda #<paS0
    sta kPtr
    lda #>paS0
    sta kPtr+1
    jsr kPrintString
    jmp paLine2
paMismatch:
    lda #<paS1
    sta kPtr
    lda #>paS1
    sta kPtr+1
    jsr kPrintString
    ldy #PA_MIS
    lda (dataPtr),y
    jsr paDec
paLine2:
    jsr kNewline
    lda #<paS2
    sta kPtr
    lda #>paS2
    sta kPtr+1
    jsr kPrintString
    ldy #PA_USED
    lda (dataPtr),y
    jsr paDec
    lda #<paS3
    sta kPtr
    lda #>paS3
    sta kPtr+1
    jsr kPrintString
    ldy #PA_FREE
    lda (dataPtr),y
    jsr paDec
    lda #<paS4
    sta kPtr
    lda #>paS4
    sta kPtr+1
    jsr kPrintString
    ldy #PA_RUNS
    lda (dataPtr),y
    jsr paDec
    lda #<paS5
    sta kPtr
    lda #>paS5
    sta kPtr+1
    jsr kPrintString
    ldy #PA_MAX
    lda (dataPtr),y
    jsr paDec
    jsr kNewline
    jsr kUnlockScreen
    lda #SYS_EXIT
    jsr syscall

// --- paMarkRun -- A = start page, X = page count ---
paMarkRun:
    ldy #PA_CUR
    sta (dataPtr),y
    ldy #PA_N
    txa
    sta (dataPtr),y
paMrLp:
    ldy #PA_N
    lda (dataPtr),y
    beq paMrRts
    ldy #PA_CUR
    lda (dataPtr),y
    jsr paSetBit
    ldy #PA_CUR
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    ldy #PA_N
    lda (dataPtr),y
    sec
    sbc #1
    sta (dataPtr),y
    jmp paMrLp
paMrRts:
    rts

// --- paSetBit -- A = page, set its bit in the expected bitmap ---
paSetBit:
    ldy #PA_PAGE
    sta (dataPtr),y
    lsr
    lsr
    lsr
    clc
    adc dataPtr
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    ldy #0
    lda (kPtr),y
    ldy #PA_TMP
    sta (dataPtr),y
    ldy #PA_PAGE
    lda (dataPtr),y
    and #7
    tax
    lda paBits,x
    ldy #PA_TMP
    ora (dataPtr),y
    ldy #0
    sta (kPtr),y
    rts

// --- paExpBit -- A = page, return its expected bit mask in A ---
paExpBit:
    ldy #PA_PAGE
    sta (dataPtr),y
    lsr
    lsr
    lsr
    clc
    adc dataPtr
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    ldy #PA_PAGE
    lda (dataPtr),y
    and #7
    tax
    ldy #0
    lda (kPtr),y
    and paBits,x
    rts

// --- paActBit -- A = page, return its poolBitmap bit mask in A ---
paActBit:
    ldy #PA_PAGE
    sta (dataPtr),y
    lsr
    lsr
    lsr
    tax
    lda poolBitmap,x
    pha
    ldy #PA_PAGE
    lda (dataPtr),y
    and #7
    tax
    pla
    and paBits,x
    rts

// --- paDec -- A = byte, print decimal at cursor ---
paDec:
    pha
    lda dataPtr
    clc
    adc #PA_DEC
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    pla
    jsr kByteToDec
    lda #0
    sta (kPtr),y
    lda dataPtr
    clc
    adc #PA_DEC
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    jmp kPrintString

paBits:
    .byte $01, $02, $04, $08, $10, $20, $40, $80
paS0: .text "POOLAUDIT OK"; .byte 0
paS1: .text "POOLAUDIT MISMATCH "; .byte 0
paS2: .text "USED "; .byte 0
paS3: .text " FREE "; .byte 0
paS4: .text " RUNS "; .byte 0
paS5: .text " MAX "; .byte 0
