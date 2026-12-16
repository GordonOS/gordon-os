// ==========================================
//  prolog-ovg.inc -- overlay G: the garbage collector
// ==========================================
//  Assembled at the window (tools/tasks.json "overlays"). One entry, plOvGEntry, with the
//  function in A: 0 a collection (plGc, prolog.inc), 1 gc_stats/3 (a built-in that ends
//  at a resident return helper, as B1's and B2's do). A collection is entered only from
//  resident code between units of work (prolog-solve.inc, plLoopRdErr): no piece is
//  mid-call, no term is half built, and the shared scratch (PL_S_U) is free.
//
//  The collector slides: the live cells keep their order and close up at the bottom of
//  the heap, so a heap mark (a choice point's, the console's, an assert's) moves with
//  them and backtracking still resets the heap after a collection. Four passes:
//    1. mark, from the roots of the site PL_G_SITE names, with the mark stack in PL_S_U.
//       A compound's header word becomes $C0 | arity as it is marked: no cell has a tag
//       of 6 or 7, so the passes below tell a header from a cell by its high byte. A
//       LONG's own cell (TAG_LONG | its own index) is followed by its two raw words. A
//       full mark stack drops the value and sets PL_G_OVF; a pass over the marked cells
//       then marks from each again, until a pass drops nothing.
//    2. count: the live cells below each 32-cell block (PL_G_CNTL/H), so a cell's new
//       index is its block's count plus the marked cells before it in the block.
//    3. move every pointer to its new index: in each marked cell, then in each root.
//    4. slide each marked cell down to its new index, each header restored.
//  A cell's mark is bit (index & 7) of bitmap byte (index >> 3).

plOvGEntry:
    cmp #0
    beq plGcOv
    jmp biGcStatsOv

// ==========================================
//  plGcOv -- a collection
//  In:  PL_G_SITE = the site (PL_G_CONSOLE, PL_G_SOLVER, PL_G_RENAME)
//  Out: C=0; the heap top is the end of the live cells, the trail boundary follows the
//       newest choice point's moved heap mark, PL_S_GCN/GCLIVE/GCFREED are updated
// ==========================================
plGcOv:
    lda plzHeapTop               // T = the heap top's cell index
    sec
    sbc plzHeapBase
    sta PL_G_T
    lda plzHeapTop+1
    sbc plzHeapBase+1
    lsr
    sta PL_G_T+1
    ror PL_G_T
    lda plzBits                  // no cell is marked
    sta plzPtr
    lda plzBits+1
    sta plzPtr+1
    lda #<PL_BITMAP_SIZE
    sta plzIdx
    lda #>PL_BITMAP_SIZE
    sta plzIdx+1
    lda #0
    sta plzTmp
    jsr plClear
    lda #0                       // 1. mark from the roots
    sta PL_G_SP
    sta PL_G_OVF
    sta PL_G_OP
    jsr gcRoots
gcMarkMore:
    lda PL_G_OVF                 // ... and again from the marked cells while a value
    beq gcMarked                 // was dropped
    lda #0
    sta PL_G_OVF
    jsr gcRescan
    jmp gcMarkMore
gcMarked:
    jsr gcCount                  // 2.
    jsr gcUpdHeap                // 3.
    inc PL_G_OP
    jsr gcRoots
    jsr gcSlide                  // 4.
    lda PL_G_LIVE                // the heap top: the live cells' end
    asl
    sta plzTmpW
    lda PL_G_LIVE+1
    rol
    sta plzTmpW+1
    lda plzTmpW
    clc
    adc plzHeapBase
    sta plzHeapTop
    lda plzTmpW+1
    adc plzHeapBase+1
    sta plzHeapTop+1
    lda PL_G_LIVE                // the counters
    sta PL_S_GCLIVE
    lda PL_G_LIVE+1
    sta PL_S_GCLIVE+1
    lda PL_G_T
    sec
    sbc PL_G_LIVE
    sta PL_S_GCFREED
    lda PL_G_T+1
    sbc PL_G_LIVE+1
    sta PL_S_GCFREED+1
    inc PL_S_GCN
    bne gcStatOk
    inc PL_S_GCN+1
gcStatOk:
    lda PL_S_HB                  // inside a query the trail boundary is the newest
    and PL_S_HB+1                // choice point's heap mark, which has moved
    cmp #$ff
    beq gcDone
    jsr plSetHB
gcDone:
    clc
    rts

// ==========================================
//  gcRoots -- every root of the site, marked from (PL_G_OP = 0) or moved (1)
//  The solver's sites: its current goal (and at a rename the walk's term and the clause
//  node), the environment frames' goals, each choice point's goal, its clause node or
//  findall's two list ends, and its heap mark; the trail; the query's variables. Every
//  site: the database's clause lists and the console's two heap marks.
// ==========================================
gcRoots:
    lda PL_G_SITE
    :PLBEQ(gcRtDb)
    lda #PL_S_GOAL
    jsr gcRootZp
    lda PL_G_SITE
    cmp #PL_G_RENAME
    bne gcRtEnv
    lda #PL_S_CALLT
    jsr gcRootZp
    lda #PL_S_NODE
    jsr gcRootZp
gcRtEnv:
    lda PL_S_EBASE               // the frames: each one's goal (PL_EF_GOAL)
    sta PL_G_RP
    lda PL_S_EBASE+1
    sta PL_G_RP+1
gcRtEnvNext:
    lda PL_G_RP
    cmp PL_S_ETOP
    lda PL_G_RP+1
    sbc PL_S_ETOP+1
    bcs gcRtCps
    jsr gcRootV
    lda PL_G_RP
    clc
    adc #PL_EF_SIZE
    sta PL_G_RP
    bcc gcRtEnvNext
    inc PL_G_RP+1
    jmp gcRtEnvNext
gcRtCps:
    lda PL_S_BBASE               // the choice points
    sta PL_G_CP
    lda PL_S_BBASE+1
    sta PL_G_CP+1
gcRtCpNext:
    lda PL_G_CP
    cmp PL_S_BTOP
    lda PL_G_CP+1
    sbc PL_S_BTOP+1
    bcs gcRtTrail
    ldy #PL_CP_KIND
    lda (PL_G_CP),y
    sta PL_G_KIND
    lda #PL_CP_GOAL              // its goal: the call, the alternative, findall's term
    jsr gcRootCp
    lda PL_G_KIND
    cmp #PL_CPK_ALT              // an alternative's node is not a node
    beq gcRtCpHeap
    cmp #PL_CPK_FINDALL
    bne gcRtCpNode
    lda #PL_CP_CUTB              // findall: its last solution's node (0 = none)
    jsr gcRootCpNz
gcRtCpNode:
    lda #PL_CP_NODE              // the next clause node, or findall's first solution's
    jsr gcRootCpNz
gcRtCpHeap:
    lda #PL_CP_HEAP
    jsr gcRpCp
    jsr gcRootM
    lda PL_G_CP
    clc
    adc #PL_CP_SIZE
    sta PL_G_CP
    bcc gcRtCpNext
    inc PL_G_CP+1
    jmp gcRtCpNext
gcRtTrail:
    lda plzTrailLim              // the trail: each entry a bound cell's index
    sec
    sbc #<PL_TRAIL_SIZE
    sta PL_G_RP
    lda plzTrailLim+1
    sbc #>PL_TRAIL_SIZE
    sta PL_G_RP+1
gcRtTrNext:
    lda PL_G_RP
    cmp plzTrail
    lda PL_G_RP+1
    sbc plzTrail+1
    bcs gcRtVars
    jsr gcRootIdx
    lda PL_G_RP
    clc
    adc #PL_TRAIL_ENTRY
    sta PL_G_RP
    bcc gcRtTrNext
    inc PL_G_RP+1
    jmp gcRtTrNext
gcRtVars:
    lda #0                       // the query's variables: [name, cell index] entries
    sta PL_G_KIND
gcRtVarNext:
    lda PL_G_KIND
    cmp PL_S_VN
    bcs gcRtDb
    clc
    adc #<(PL_S_VAR + 1)
    sta PL_G_RP
    lda #>(PL_S_VAR + 1)
    adc #0
    sta PL_G_RP+1
    jsr gcRootIdx
    lda PL_G_KIND
    clc
    adc #3
    sta PL_G_KIND
    jmp gcRtVarNext
gcRtDb:
    lda plzDb                    // the database: each record's clause list and last node
    clc
    adc #<PL_DB_REC_OFF
    sta PL_G_CP
    lda plzDb+1
    adc #>PL_DB_REC_OFF
    sta PL_G_CP+1
    lda plzDb                    // the records' end (PL_G_DST is the slide's, later)
    clc
    adc #<PL_DB_FILL
    sta PL_G_DST
    lda plzDb+1
    adc #>PL_DB_FILL
    sta PL_G_DST+1
gcRtDbNext:
    lda PL_G_CP
    cmp PL_G_DST
    lda PL_G_CP+1
    sbc PL_G_DST+1
    bcs gcRtMarks
    ldy #PL_DR_KEY
    lda (PL_G_CP),y
    cmp #$ff
    beq gcRtDbSkip
    ldy #PL_DR_CLAUSES           // an empty list is 0, and its last node is stale
    lda (PL_G_CP),y
    iny
    ora (PL_G_CP),y
    beq gcRtDbSkip
    lda #PL_DR_CLAUSES
    jsr gcRootCp
    lda #PL_DR_LAST
    jsr gcRootCp
gcRtDbSkip:
    lda PL_G_CP
    clc
    adc #PL_DB_REC_SIZE
    sta PL_G_CP
    bcc gcRtDbNext
    inc PL_G_CP+1
    jmp gcRtDbNext
gcRtMarks:
    lda #PL_S_HEAPKEEP           // the console's heap marks
    jsr gcRpZp
    jsr gcRootM
    lda #PL_S_LINETOP
    jsr gcRpZp
    jmp gcRootM

//  gcRpZp / gcRpCp -- PL_G_RP = the zero page slot A, or the choice point's (or the
//  record's) field A
gcRpZp:
    sta PL_G_RP
    lda #0
    sta PL_G_RP+1
    rts
gcRpCp:
    clc
    adc PL_G_CP
    sta PL_G_RP
    lda PL_G_CP+1
    adc #0
    sta PL_G_RP+1
    rts

//  gcRootZp / gcRootCp -- the cell value in the zero page slot A, or in the field A
gcRootZp:
    jsr gcRpZp
    jmp gcRootV
gcRootCp:
    jsr gcRpCp
    jmp gcRootV
//  gcRootCpNz -- the field A, when it is not 0 (0 = none)
gcRootCpNz:
    jsr gcRpCp
    ldy #0
    lda (PL_G_RP),y
    iny
    ora (PL_G_RP),y
    bne gcRootV
    rts

//  gcRootV -- the root at PL_G_RP is a cell value: marked from, or its pointer moved
gcRootV:
    ldy #0
    lda (PL_G_RP),y
    sta plzV
    iny
    lda (PL_G_RP),y
    sta plzV+1
    lda PL_G_OP
    :PLBEQ(gcMarkV)
    jsr gcFwdV
gcRvPut:
    ldy #0
    lda plzV
    sta (PL_G_RP),y
    iny
    lda plzV+1
    sta (PL_G_RP),y
    rts

//  gcRootIdx -- the root at PL_G_RP is a cell index (a trail entry, a query variable):
//  the cell is marked from as a REF to it is, or the index moves
gcRootIdx:
    ldy #0
    lda (PL_G_RP),y
    sta plzV
    iny
    lda (PL_G_RP),y
    sta plzV+1
    lda PL_G_OP
    :PLBEQ(gcMarkV)
    lda plzV
    sta plzIdx
    lda plzV+1
    sta plzIdx+1
    jsr gcFwd
    lda plzIdx
    sta plzV
    lda plzIdx+1
    sta plzV+1
    jmp gcRvPut

//  gcRootM -- the root at PL_G_RP is a heap mark (an address): it moves with the cells
//  (an address at the top becomes the live cells' end)
gcRootM:
    lda PL_G_OP
    beq gcRmDone
    ldy #0
    lda (PL_G_RP),y
    sec
    sbc plzHeapBase
    sta plzIdx
    iny
    lda (PL_G_RP),y
    sbc plzHeapBase+1
    lsr
    sta plzIdx+1
    ror plzIdx
    jsr gcFwd
    asl plzIdx
    rol plzIdx+1
    ldy #0
    lda plzIdx
    clc
    adc plzHeapBase
    sta (PL_G_RP),y
    iny
    lda plzIdx+1
    adc plzHeapBase+1
    sta (PL_G_RP),y
gcRmDone:
    rts

// ==========================================
//  the mark
// ==========================================
//  gcMarkV -- mark everything the value plzV reaches
gcMarkV:
    jsr gcMark1
gcMvPop:
    ldx PL_G_SP
    beq gcMvDone
    dex
    dex
    stx PL_G_SP
    lda PL_G_STK,x
    sta plzV
    lda PL_G_STK+1,x
    sta plzV+1
    jsr gcMark1
    jmp gcMvPop
gcMvDone:
    rts

//  gcMark1 -- mark what plzV points at, and push the values to mark from next: a REF's
//  cell and its value; a compound's header and arguments, and the arguments' values (the
//  last first, so a list's tail is popped after its head and the stack stays shallow); a
//  LONG's three cells
gcMark1:
    lda plzV+1
    and #>TAG_MASK
    sta PL_G_TAG
    beq gcM1Go                   // REF
    cmp #>TAG_STR
    beq gcM1Go
    cmp #>TAG_LONG
    beq gcM1Go
    rts                          // an atom, a number, an internal goal: no cell
gcM1Go:
    lda plzV
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta plzIdx+1
    lda plzIdx                   // a cell at or above the top is no cell
    cmp PL_G_T
    lda plzIdx+1
    sbc PL_G_T+1
    bcs gcM1Ret
    jsr gcBitPos
    ldy #0
    lda (PL_G_BP),y
    and gcBit,x
    bne gcM1Ret                  // marked already
    lda (PL_G_BP),y
    ora gcBit,x
    sta (PL_G_BP),y
    jsr gcAddr
    lda PL_G_TAG
    beq gcM1Ref
    cmp #>TAG_STR
    beq gcM1Str
    jsr gcMarkNext               // a LONG: its two words
    jmp gcMarkNext
gcM1Ref:
    ldy #0                       // the cell's value
    lda (plzPtr),y
    sta plzV
    iny
    lda (plzPtr),y
    sta plzV+1
    jmp gcPush
gcM1Str:
    ldy #1                       // the header's high byte is the arity << 2
    lda (plzPtr),y
    lsr
    lsr
    sta PL_G_N
    ora #$c0                     // the header, marked
    sta (plzPtr),y
    lda PL_G_N
    beq gcM1Ret
    clc                          // from the last argument down
    adc plzIdx
    sta plzIdx
    bcc gcM1Arg
    inc plzIdx+1
gcM1Arg:
    jsr gcBitPos
    ldy #0
    lda (PL_G_BP),y
    ora gcBit,x
    sta (PL_G_BP),y
    jsr gcAddr
    ldy #0
    lda (plzPtr),y
    sta plzV
    iny
    lda (plzPtr),y
    sta plzV+1
    jsr gcPush
    lda plzIdx
    bne gcM1Dec
    dec plzIdx+1
gcM1Dec:
    dec plzIdx
    dec PL_G_N
    bne gcM1Arg
gcM1Ret:
    rts

//  gcMarkNext -- the cell after plzIdx, marked
gcMarkNext:
    inc plzIdx
    bne gcMnBit
    inc plzIdx+1
gcMnBit:
    jsr gcBitPos
    ldy #0
    lda (PL_G_BP),y
    ora gcBit,x
    sta (PL_G_BP),y
    rts

//  gcPush -- the value plzV onto the mark stack; a full stack drops it (PL_G_OVF)
gcPush:
    ldx PL_G_SP
    cpx #PL_G_STKN * 2
    bcs gcPushFull
    lda plzV
    sta PL_G_STK,x
    lda plzV+1
    sta PL_G_STK+1,x
    inx
    inx
    stx PL_G_SP
    rts
gcPushFull:
    lda #1
    sta PL_G_OVF
    rts

//  gcRescan -- mark again from every marked cell's value (after the stack dropped one:
//  each dropped value is a marked cell's)
gcRescan:
    lda #0
    sta PL_G_I
    sta PL_G_I+1
gcRsNext:
    lda PL_G_I
    cmp PL_G_T
    lda PL_G_I+1
    sbc PL_G_T+1
    bcs gcRsDone
    jsr gcCellI                  // C=1: not marked, or a header
    bcs gcRsStep
    jsr gcIsBox
    bcc gcRsMark
    jsr gcSkip2                  // a LONG's own cell: its words are not cells
    jmp gcRsStep
gcRsMark:
    jsr gcMarkV
gcRsStep:
    jsr gcINext
    jmp gcRsNext
gcRsDone:
    rts

// ==========================================
//  the count and the new indices
// ==========================================
//  gcCount -- PL_G_CNTL/H = the live cells below each block; PL_G_LIVE = all of them
gcCount:
    lda #0
    sta PL_G_LIVE
    sta PL_G_LIVE+1
    sta PL_G_B
    lda plzBits
    sta PL_G_BP
    lda plzBits+1
    sta PL_G_BP+1
gcCnNext:
    ldx PL_G_B
    lda PL_G_LIVE
    sta PL_G_CNTL,x
    lda PL_G_LIVE+1
    sta PL_G_CNTH,x
    ldy #0
gcCnByte:
    lda (PL_G_BP),y
    jsr gcPop
    clc
    adc PL_G_LIVE
    sta PL_G_LIVE
    bcc gcCnNc
    inc PL_G_LIVE+1
gcCnNc:
    iny
    cpy #4
    bne gcCnByte
    lda PL_G_BP
    clc
    adc #4
    sta PL_G_BP
    bcc gcCnBp
    inc PL_G_BP+1
gcCnBp:
    inc PL_G_B
    lda PL_G_B
    cmp #PL_G_BLOCKS
    bne gcCnNext
    rts

//  gcFwd -- plzIdx = the new index of cell plzIdx: the live cells below it (an index at
//  or above the top: all of them)
//  Clobbers: A, X, Y, plzTmpW, PL_G_BP, PL_G_PC, PL_G_K
gcFwd:
    lda plzIdx
    cmp PL_G_T
    lda plzIdx+1
    sbc PL_G_T+1
    bcc gcFwIn
    lda PL_G_LIVE
    sta plzIdx
    lda PL_G_LIVE+1
    sta plzIdx+1
    rts
gcFwIn:
    lda plzIdx                   // the block: index >> 5 (an index is below 8192)
    lsr
    lsr
    lsr
    lsr
    lsr
    sta PL_G_PC
    lda plzIdx+1
    asl
    asl
    asl
    ora PL_G_PC
    tax
    lda PL_G_CNTL,x
    sta plzTmpW
    lda PL_G_CNTH,x
    sta plzTmpW+1
    lda #0                       // its first bitmap byte: the bitmap + 4 x the block
    sta PL_G_BP+1
    txa
    asl
    rol PL_G_BP+1
    asl
    rol PL_G_BP+1
    clc
    adc plzBits
    sta PL_G_BP
    lda PL_G_BP+1
    adc plzBits+1
    sta PL_G_BP+1
    lda plzIdx                   // the whole bytes before the cell's
    lsr
    lsr
    lsr
    and #3
    sta PL_G_K
    ldy #0
gcFwByte:
    cpy PL_G_K
    beq gcFwPart
    lda (PL_G_BP),y
    jsr gcPop
    jsr gcFwAdd
    iny
    bne gcFwByte                 // always
gcFwPart:
    lda plzIdx                   // and the marked cells before it in its own byte
    and #7
    tax
    lda (PL_G_BP),y
    and gcLow,x
    jsr gcPop
    jsr gcFwAdd
    lda plzTmpW
    sta plzIdx
    lda plzTmpW+1
    sta plzIdx+1
    rts
gcFwAdd:
    clc
    adc plzTmpW
    sta plzTmpW
    bcc gcFwAdded
    inc plzTmpW+1
gcFwAdded:
    rts

//  gcPop -- A = the set bits of A
//  Clobbers: X, PL_G_PC
gcPop:
    pha
    and #$0f
    tax
    lda gcNib,x
    sta PL_G_PC
    pla
    lsr
    lsr
    lsr
    lsr
    tax
    lda gcNib,x
    clc
    adc PL_G_PC
    rts

//  gcFwdV -- the pointer in the value plzV (a REF, STR or LONG) moved to its new index
gcFwdV:
    lda plzV+1
    and #>TAG_MASK
    beq gcFvGo
    cmp #>TAG_STR
    beq gcFvGo
    cmp #>TAG_LONG
    bne gcFvDone
gcFvGo:
    sta PL_G_TAG
    lda plzV
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta plzIdx+1
    jsr gcFwd
    lda plzIdx
    sta plzV
    lda plzIdx+1
    ora PL_G_TAG
    sta plzV+1
gcFvDone:
    rts

//  gcUpdHeap -- every pointer in a marked cell moved (the headers and a LONG's words
//  are not pointers)
gcUpdHeap:
    lda #0
    sta PL_G_I
    sta PL_G_I+1
gcUhNext:
    lda PL_G_I
    cmp PL_G_T
    lda PL_G_I+1
    sbc PL_G_T+1
    bcs gcUhDone
    jsr gcCellI
    bcs gcUhStep
    jsr gcIsBox
    php
    jsr gcFwdV
    ldy #0                       // plzPtr is still the cell
    lda plzV
    sta (plzPtr),y
    iny
    lda plzV+1
    sta (plzPtr),y
    plp
    bcc gcUhStep
    jsr gcSkip2                  // a LONG's own cell: past its words
gcUhStep:
    jsr gcINext
    jmp gcUhNext
gcUhDone:
    rts

// ==========================================
//  the slide
// ==========================================
//  gcSlide -- each marked cell to its new index (PL_G_DST, at PL_G_DP), in order: a
//  header gets its word back, a LONG's own cell brings its two words with it
gcSlide:
    lda #0
    sta PL_G_I
    sta PL_G_I+1
    sta PL_G_DST
    sta PL_G_DST+1
    lda plzHeapBase
    sta PL_G_DP
    lda plzHeapBase+1
    sta PL_G_DP+1
gcSlNext:
    lda PL_G_I
    cmp PL_G_T
    lda PL_G_I+1
    sbc PL_G_T+1
    bcs gcUhDone
    lda PL_G_I
    sta plzIdx
    lda PL_G_I+1
    sta plzIdx+1
    jsr gcBitPos
    ldy #0
    lda (PL_G_BP),y
    and gcBit,x
    beq gcSlStep
    jsr gcAddr
    ldy #0
    lda (plzPtr),y
    sta plzV
    iny
    lda (plzPtr),y
    sta plzV+1
    cmp #$c0
    bcc gcSlCell
    and #$3f                     // a header: arity << 2, the atom id in the low byte
    asl
    asl
    sta plzV+1
    jmp gcSlPut
gcSlCell:
    and #>TAG_MASK               // a LONG's own cell points at its own new index
    cmp #>TAG_LONG
    bne gcSlPut
    lda plzV
    cmp PL_G_DST
    bne gcSlPut
    lda plzV+1
    and #>PAY_MASK
    cmp PL_G_DST+1
    bne gcSlPut
    ldy #0                       // the cell and its two words, upwards (the new place
gcSlLong:                        // is never above the old one)
    lda (plzPtr),y
    sta (PL_G_DP),y
    iny
    cpy #6
    bne gcSlLong
    lda #3
    jsr gcDstAdd
    jsr gcSkip2
    jmp gcSlStep
gcSlPut:
    ldy #0
    lda plzV
    sta (PL_G_DP),y
    iny
    lda plzV+1
    sta (PL_G_DP),y
    lda #1
    jsr gcDstAdd
gcSlStep:
    jsr gcINext
    jmp gcSlNext

//  gcDstAdd -- the slide's next cell is A cells on
gcDstAdd:
    pha
    clc
    adc PL_G_DST
    sta PL_G_DST
    bcc gcDaIdx
    inc PL_G_DST+1
gcDaIdx:
    pla
    asl
    clc
    adc PL_G_DP
    sta PL_G_DP
    bcc gcDaDone
    inc PL_G_DP+1
gcDaDone:
    rts

// ==========================================
//  the cell helpers
// ==========================================
//  gcCellI -- cell PL_G_I: C=1 when it is not marked or is a header; else C=0 and plzV
//  is its value, plzPtr its address
gcCellI:
    lda PL_G_I
    sta plzIdx
    lda PL_G_I+1
    sta plzIdx+1
    jsr gcBitPos
    ldy #0
    lda (PL_G_BP),y
    and gcBit,x
    beq gcCiNo
    jsr gcAddr
    ldy #1
    lda (plzPtr),y
    cmp #$c0
    bcs gcCiNo
    sta plzV+1
    dey
    lda (plzPtr),y
    sta plzV
    clc
    rts
gcCiNo:
    sec
    rts

//  gcIsBox -- C=1 when the value plzV is the LONG whose own cell is PL_G_I
gcIsBox:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_LONG
    bne gcIbNo
    lda plzV
    cmp PL_G_I
    bne gcIbNo
    lda plzV+1
    and #>PAY_MASK
    cmp PL_G_I+1
    bne gcIbNo
    sec
    rts
gcIbNo:
    clc
    rts

//  gcINext / gcSkip2 -- PL_G_I on by one, or by two
gcSkip2:
    jsr gcINext
gcINext:
    inc PL_G_I
    bne gcInDone
    inc PL_G_I+1
gcInDone:
    rts

//  gcBitPos -- PL_G_BP = the bitmap byte of cell plzIdx, X = its bit's number
gcBitPos:
    lda plzIdx
    and #7
    tax
    lda plzIdx+1
    sta PL_G_BP+1
    lda plzIdx
    lsr PL_G_BP+1
    ror
    lsr PL_G_BP+1
    ror
    lsr PL_G_BP+1
    ror
    clc
    adc plzBits
    sta PL_G_BP
    lda PL_G_BP+1
    adc plzBits+1
    sta PL_G_BP+1
    rts

//  gcAddr -- plzPtr = the address of cell plzIdx
gcAddr:
    lda plzIdx
    asl
    sta plzPtr
    lda plzIdx+1
    rol
    sta plzPtr+1
    lda plzPtr
    clc
    adc plzHeapBase
    sta plzPtr
    lda plzPtr+1
    adc plzHeapBase+1
    sta plzPtr+1
    rts

// ==========================================
//  gc_stats(Collections, Live, Freed): the collections so far, and the cells the last
//  one kept and freed
// ==========================================
biGcStatsOv:
    lda PL_S_GCN                 // the count first: past 4095 it is a LONG, an
    sta plzV                     // allocation, and nothing is bound before it
    lda PL_S_GCN+1
    sta plzV+1
    lda #0
    sta plzW
    sta plzW+1
    jsr plMkNum
    bcc gcsCount
    jmp biRFailOrErr
gcsCount:
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #1
    jsr plGoalArg
    jsr plUnify
    bcs gcsFail
    lda PL_S_GCLIVE              // the cell counts are INTs: at most the heap's cells
    sta plzW
    lda PL_S_GCLIVE+1
    ora #>TAG_INT
    sta plzW+1
    lda #2
    jsr plGoalArg
    jsr plUnify
    bcs gcsFail
    lda PL_S_GCFREED
    sta plzW
    lda PL_S_GCFREED+1
    ora #>TAG_INT
    sta plzW+1
    lda #3
    jmp biRUnifyArg
gcsFail:
    jmp biRFailOrErr

// ==========================================
//  the tables
// ==========================================
gcBit:                           // the bit of each cell in its byte
    .byte $01, $02, $04, $08, $10, $20, $40, $80
gcLow:                           // the bits below it
    .byte $00, $01, $03, $07, $0f, $1f, $3f, $7f
gcNib:                           // the set bits of a nibble
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.assert "prolog: every cell count fits an INT", (PL_HEAP_CELLS <= INT_MAX) ? 1 : 0, 1
