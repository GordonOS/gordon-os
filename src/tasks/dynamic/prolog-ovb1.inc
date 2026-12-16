// ==========================================
//  prolog-ovb1.inc -- overlay B1: standard order, the sorts, '$groups'
// ==========================================
//  Assembled at the window (tools/tasks.json "overlays"). One entry, plOvB1Entry, with
//  the built-in in A (PL_OB1_*), reached through the resident wrappers of the same names
//  less "Ov" (prolog-builtins.inc). A built-in here is a subroutine: it ends at a
//  resident return helper (biRProceed, biRFail, biRFailOrErr, biRErr, biRArgErr,
//  biRUnifyArg) that returns its action in A, and the wrapper acts on it (plBiAct).
//  Everything it calls is resident.

plOvB1Entry:
    asl
    tax
    lda plOvB1Tab+1,x
    pha
    lda plOvB1Tab,x
    pha
    rts
plOvB1Tab:
    .word biCmpOpOv-1, biCompareOv-1, biSortOv-1, biGroupsOv-1

//  plScrAsc -- A = the character order of screen code A (ASCII's): the letters, the
//  brackets, '_', '\', '|', '@' and the braces are where ASCII puts them, so names sort
//  as on any Prolog.
//  Y and X kept.
plScrAsc:
    cmp #$20
    bcs psaHigh
    cmp #$1b
    bcs psaPunct
    cmp #$01
    bcc psaDone
    adc #$5f                     // C=1: $01-$1A -> $61-$7A
    rts
psaPunct:
    adc #$3f                     // C=1: $1B-$1F -> $5B-$5F
    rts
psaHigh:
    cmp #$60
    bne psaBack
    lda #$5f                     // '_'
    rts
psaBack:
    cmp #$a0
    bne psaBar
    lda #$5c                     // '\'
    rts
psaBar:
    cmp #$5d
    bne psaAt
    lda #$7c                     // '|'
    rts
psaAt:
    cmp #PL_SCR_AT
    bne psaLbr
    lda #$40                     // '@'
    rts
psaLbr:
    cmp #PL_SCR_LBR
    bne psaRbr
    lda #$7b                     // '{'
    rts
psaRbr:
    cmp #PL_SCR_RBR
    bne psaDone
    lda #$7d                     // '}'
psaDone:
    rts

// ==========================================
//  plCompare -- the standard order of plzV and plzW
//  Out: A = 1 (plzV first), 2 (identical in the order), 4 (plzW first)
//  The pairs still to compare are on the unify work list, so the walk does not recurse.
//  Clobbers: A, X, Y, plzV, plzW, plzIdx, plzPtr, plzPtr2, plzTmp, plzTmp2, plzTmpW, kPtr,
//            srcPtr, the unify slots, PL_S_WNUM, PL_S_WQ
// ==========================================
plCompare:
    lda #0
    sta PL_S_UNIFYN
    jsr plUnifyPush
pcmNext:
    jsr plUnifyPop
    bcc pcmGo
    lda #2                       // nothing left: identical
    rts
pcmGo:
    jsr plDeref                  // a -> plzTmpW
    lda plzV
    sta plzTmpW
    lda plzV+1
    sta plzTmpW+1
    lda plzW
    sta plzV
    lda plzW+1
    sta plzV+1
    jsr plDeref                  // b in plzV, a in plzW
    lda plzTmpW
    sta plzW
    lda plzTmpW+1
    sta plzW+1
    cmp plzV+1
    bne pcmDiff
    lda plzW
    cmp plzV
    beq pcmNext                  // the same cell value
pcmDiff:
    jsr plTagBit                 // b's class
    lda plCmpClass,x
    sta plzTmp2
    lda plzW+1
    lsr
    lsr
    lsr
    lsr
    lsr
    tax
    lda plCmpClass,x             // a's class
    cmp plzTmp2
    beq pcmSame
pcmByC:
    bcc pcmLess
pcmMore:
    lda #4
    rts
pcmLess:
    lda #1
    rts
pcmSame:
    cmp #1
    :PLBCC(pcmVar)
    :PLBEQ(pcmNum)
    cmp #2
    :PLBEQ(pcmAtom)
    //  compounds: the arity, the name, then the arguments from the left
    jsr plStrHdr                 // b's header
    lda plzIdx
    sta PL_S_UBIDX
    lda plzIdx+1
    sta PL_S_UBIDX+1
    lda plzV
    sta plzTmpW                  // b's header word
    lda plzV+1
    sta plzTmpW+1
    lda plzW
    sta plzV
    lda plzW+1
    sta plzV+1
    jsr plStrHdr                 // a's header in plzV
    lda plzIdx
    sta PL_S_UAIDX
    lda plzIdx+1
    sta PL_S_UAIDX+1
    lda plzV+1                   // the arity: the header's high byte (atom ids < 256)
    cmp plzTmpW+1
    bne pcmByC
    lda plzV                     // the name
    cmp plzTmpW
    beq pcmArgs
    ldx plzTmpW
    jmp plAtomCmp
pcmArgs:
    lda plzV+1
    lsr
    lsr
    sta PL_S_UARITY
pcmArgLoop:
    lda PL_S_UARITY              // the last argument first: the first is compared first
    beq pcmToNext
    clc
    adc PL_S_UBIDX
    sta plzIdx
    lda PL_S_UBIDX+1
    adc #0
    sta plzIdx+1
    jsr plGetCell
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda PL_S_UARITY
    clc
    adc PL_S_UAIDX
    sta plzIdx
    lda PL_S_UAIDX+1
    adc #0
    sta plzIdx+1
    jsr plGetCell
    jsr plUnifyPush
    bcs pcmToNext                // a work list that is full: compare what it holds
    dec PL_S_UARITY
    jmp pcmArgLoop
pcmToNext:
    jmp pcmNext
pcmVar:
    lda plzW                     // variables: by their cells
    cmp plzV
    lda plzW+1
    sbc plzV+1
    jmp pcmByC
pcmNum:
    jsr plNumGet                 // b
    ldx #3
pcmNumB:
    lda PL_S_WNUM,x
    sta PL_S_WQ,x
    dex
    bpl pcmNumB
    lda plzW
    sta plzV
    lda plzW+1
    sta plzV+1
    jsr plNumGet                 // a in PL_S_WNUM, b in PL_S_WQ
    ldx #3
pcmNumEq:
    lda PL_S_WNUM,x
    cmp PL_S_WQ,x
    bne pcmNumCmp
    dex
    bpl pcmNumEq
    jmp pcmNext                  // the same value
pcmNumCmp:
    lda PL_S_WNUM                // a - b, signed
    cmp PL_S_WQ
    lda PL_S_WNUM+1
    sbc PL_S_WQ+1
    lda PL_S_WNUM+2
    sbc PL_S_WQ+2
    lda PL_S_WNUM+3
    sbc PL_S_WQ+3
    bvc *+4
    eor #$80
    bpl *+5
    jmp pcmLess
    jmp pcmMore
pcmAtom:
    lda plzW
    ldx plzV
//  plAtomCmp -- the order of atoms A and X (different ids): their names, character by
//  character in ASCII's order (plScrAsc). Out: A = 1 (A's first) or 4.
plAtomCmp:
    pha
    txa
    tay
    pla
    pha
    tya
    pha                          // X on top, A under it
    tsx
    lda $0102,x
    jsr plAtomSrcPtr             // A's name -> kPtr
    lda srcPtr
    sta kPtr
    lda srcPtr+1
    sta kPtr+1
    pla
    jsr plAtomSrcPtr             // X's name in srcPtr
    pla
    ldy #0
pacLoop:
    lda (kPtr),y
    jsr plScrAsc
    sta plzTmp
    lda (srcPtr),y
    jsr plScrAsc
    cmp plzTmp
    bne pacDiff
    lda plzTmp
    beq pacSame
    iny
    bne pacLoop
pacSame:
    lda #2
    rts
pacDiff:
    bcs pacFirst                 // X's character is above A's: A's name is first
    lda #4
    rts
pacFirst:
    lda #1
    rts

//  ==, \==, @<, @>, @=< and @>=: the standard order's tests
biCmpOpOv:
    jsr biCmpArgs
    ldx PL_S_FID
    cpx #ATM_ATLT
    bcc bcoMask                  // == is atom 8, \== atom 9: masks 0 and 1
    pha
    txa
    sbc #ATM_ATLT - 10           // C=1: @< .. @>= are masks 2 .. 5
    tax
    pla
bcoMask:
    and plCmpMask-8,x
    :PLBEQ(biRFail)
    jmp biRProceed

//  biCmpArgs -- A = plCompare of the goal's first two arguments
biCmpArgs:
    lda #2
    jsr plGoalArg
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #1
    jsr plGoalArg
    jmp plCompare

//  compare(Order, A, B)
biCompareOv:
    lda #3                       // A and B are the second and third arguments
    jsr plGoalArg
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #2
    jsr plGoalArg
    jsr plCompare
    ldx #ATM_LT
    cmp #1
    beq bcOrder
    ldx #ATM_EQ
    cmp #2
    beq bcOrder
    ldx #ATM_GT
bcOrder:
    txa
    jsr plMkAtom
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #1
    jmp biRUnifyArg

// ==========================================
//  sort/2, msort/2, keysort/2
// ==========================================
biSortOv:
    lda PL_S_FID
    sta PL_S_SKIND
    lda #1
    jsr biArgD
    lda plzV
    sta PL_S_GREST
    lda plzV+1
    sta PL_S_GREST+1
    jsr plListLen
    :PLBCS(biRArgErr)
    sta PL_S_SN
    bne bsGo
    jsr plNilV                   // [] sorts to []
    jmp bsAnswer
bsGo:
    asl                          // two arrays of n cells: from and to
    sta plzTmpW
    lda #0
    rol
    sta plzTmpW+1
    jsr plAllocN
    :PLBCS(biRErr)
    lda plzIdx
    sta PL_S_SSRC
    clc
    adc PL_S_SN
    sta PL_S_SDST
    lda plzIdx+1
    sta PL_S_SSRC+1
    adc #0
    sta PL_S_SDST+1
    lda #0                       // the elements into the first array
    sta PL_S_SK
bsFill:
    lda PL_S_GREST
    sta plzV
    lda PL_S_GREST+1
    sta plzV+1
    jsr plListHead
    ldx PL_S_SK
    jsr bsPutSrc
    inc PL_S_SK
    lda PL_S_SK
    cmp PL_S_SN
    bne bsFill
    lda PL_S_SKIND               // keysort: every element must be a pair
    cmp #ATM_KEYSORT
    bne bsSort
    lda #0
    sta PL_S_SK
bsCheck:
    ldx PL_S_SK
    jsr bsGetSrc
    jsr bsKey
    :PLBCS(biRArgErr)
    inc PL_S_SK
    lda PL_S_SK
    cmp PL_S_SN
    bne bsCheck
bsSort:
    jsr plMergeSort
    jsr plNilV                   // the list, built from the right
    lda #$ff
    sta PL_S_SK                  // 255: nothing kept yet
    ldx PL_S_SN
bsBuild:
    dex
    cpx #$ff
    beq bsAnswer
    stx PL_S_SI
    lda plzV                     // the list so far
    sta PL_S_GROOT
    lda plzV+1
    sta PL_S_GROOT+1
    lda PL_S_SKIND               // sort/2: an element identical to the one after it goes
    cmp #ATM_SORT
    bne bsKeep
    lda PL_S_SK
    cmp #$ff
    beq bsKeep
    ldx PL_S_SI
    jsr bsGetSrc
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    ldx PL_S_SK
    jsr bsGetSrc
    jsr plCompare
    cmp #2
    bne bsKeep
    lda PL_S_GROOT
    sta plzV
    lda PL_S_GROOT+1
    sta plzV+1
    ldx PL_S_SI
    jmp bsBuild
bsKeep:
    lda PL_S_SI
    sta PL_S_SK
    tax
    jsr bsGetSrc
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda PL_S_GROOT
    sta plzV
    lda PL_S_GROOT+1
    sta plzV+1
    lda #ATM_DOT
    jsr plMkOp2
    :PLBCS(biRErr)
    ldx PL_S_SI
    jmp bsBuild
bsAnswer:
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #2
    jmp biRUnifyArg

//  bsGetSrc / bsPutSrc / bsPutDst -- element X of the sort's arrays <-> plzV
bsGetSrc:
    jsr bsSrcIdx
    jmp plGetCell
bsPutSrc:
    jsr bsSrcIdx
    jmp plPutCell
bsSrcIdx:
    txa
    clc
    adc PL_S_SSRC
    sta plzIdx
    lda PL_S_SSRC+1
    adc #0
    sta plzIdx+1
    rts
bsPutDst:
    txa
    clc
    adc PL_S_SDST
    sta plzIdx
    lda PL_S_SDST+1
    adc #0
    sta plzIdx+1
    jmp plPutCell

//  bsKey -- plzV = the sort key of the element plzV: itself, or keysort's Key of Key-V
//  C=1: keysort's element is not a pair
bsKey:
    jsr plDeref
    lda PL_S_SKIND
    cmp #ATM_KEYSORT
    bne bskOk
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_STR
    bne bskNo
    jsr plStrHdr
    lda plzV
    cmp #ATM_MINUS
    bne bskNo
    lda plzV+1
    cmp #2 << 2
    bne bskNo
    jsr plIdxInc
    jsr plGetCell
bskOk:
    clc
    rts
bskNo:
    sec
    rts

//  plMergeSort -- the PL_S_SN cells at PL_S_SSRC in order, stably (an element moves before
//  one on its left only when it is strictly first); the result is at PL_S_SSRC
plMergeSort:
    lda #1
    sta PL_S_SW
pmsPass:
    lda PL_S_SW
    :PLBEQ(pmsDone)                  // the width passed 128: one run holds every element
    cmp PL_S_SN
    :PLBCS(pmsDone)
    lda #0
    sta PL_S_SI
pmsPair:
    lda PL_S_SI
    cmp PL_S_SN
    :PLBCS(pmsSwap)
    sta PL_S_SL
    sta PL_S_SK
    jsr pmsEnd                   // LE = min(I + W, N)
    sta PL_S_SLE
    sta PL_S_SR
    jsr pmsEnd                   // RE = min(LE + W, N)
    sta PL_S_SRE
pmsMerge:
    lda PL_S_SL
    cmp PL_S_SLE
    bcs pmsRight
    lda PL_S_SR
    cmp PL_S_SRE
    bcs pmsTakeL
    ldx PL_S_SR                  // right strictly first?
    jsr bsGetSrc
    jsr bsKey
    lda plzV
    pha
    lda plzV+1
    pha
    ldx PL_S_SL
    jsr bsGetSrc
    jsr bsKey
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    pla
    sta plzV+1
    pla
    sta plzV
    jsr plCompare
    cmp #1
    beq pmsTakeR
pmsTakeL:
    ldx PL_S_SL
    inc PL_S_SL
    jmp pmsTake
pmsTakeR:
    ldx PL_S_SR
    inc PL_S_SR
pmsTake:
    jsr bsGetSrc
    ldx PL_S_SK
    inc PL_S_SK
    jsr bsPutDst
    jmp pmsMerge
pmsRight:
    lda PL_S_SR                  // the left run is done: the right one's rest
    cmp PL_S_SRE
    bcs pmsPairDone
    ldx PL_S_SR
    inc PL_S_SR
    jmp pmsTake
pmsPairDone:
    lda PL_S_SRE
    sta PL_S_SI
    jmp pmsPair
pmsSwap:
    ldx #1                       // the merged array is the one to merge from next
pmsSw:
    lda PL_S_SSRC,x
    ldy PL_S_SDST,x
    sta PL_S_SDST,x
    tya
    sta PL_S_SSRC,x
    dex
    bpl pmsSw
    asl PL_S_SW
    jmp pmsPass
pmsDone:
    rts
//  pmsEnd -- A = min(A + W, N), for the run that starts at A
pmsEnd:
    clc
    adc PL_S_SW
    bcs pmeN
    cmp PL_S_SN
    bcc pmeRet
pmeN:
    lda PL_S_SN
pmeRet:
    rts

//  plAllocN -- plzTmpW cells from the heap's top (a 16-bit count)
//  Out: C=0: plzIdx = the first; C=1: the heap is full (PL_E_MEM)
plAllocN:
    lda plzTmpW
    asl
    sta plzTmp2
    lda plzTmpW+1
    rol
    sta plzTmp
    lda plzHeapTop
    clc
    adc plzTmp2
    sta plzPtr
    lda plzHeapTop+1
    adc plzTmp
    sta plzPtr+1
    bcs panFull
    lda plzPtr
    cmp plzHeapLim
    lda plzPtr+1
    sbc plzHeapLim+1
    bcs panFull
    lda plzHeapTop
    sec
    sbc plzHeapBase
    sta plzIdx
    lda plzHeapTop+1
    sbc plzHeapBase+1
    lsr
    sta plzIdx+1
    ror plzIdx
    lda plzPtr
    sta plzHeapTop
    lda plzPtr+1
    sta plzHeapTop+1
    clc
    rts
panFull:
    :PLERR(PL_E_MEM)
    sec
    rts

//  '$groups'(Pairs, Groups): Pairs is sorted by key; each run of pairs whose keys are
//  identical becomes Key-[V1, .., Vn], in order
biGroupsOv:
    lda #1
    jsr biArgD
    lda plzV
    sta PL_S_GREST
    lda plzV+1
    sta PL_S_GREST+1
    lda #0
    sta PL_S_GROOT
    sta PL_S_GROOT+1
bgGroup:
    lda PL_S_GREST
    sta plzV
    lda PL_S_GREST+1
    sta plzV+1
    jsr plListHead               // the next pair, and the pairs after it
    :PLBCS(bgClose)
    jsr bgPair                   // PL_S_GKEYV = its key, plzV = its value
    :PLBCS(biRArgErr)
    lda #ATM_DOT                 // the group's list: [V | hole]
    jsr plMkHole
    :PLBCS(biRErr)
    lda plzV
    sta PL_S_VROOT
    lda plzV+1
    sta PL_S_VROOT+1
    lda PL_S_CHAIN
    sta PL_S_VHOLE
    lda PL_S_CHAIN+1
    sta PL_S_VHOLE+1
bgSame:
    lda PL_S_GREST               // the list from the next pair, kept until it is grouped
    sta plzV
    pha
    lda PL_S_GREST+1
    sta plzV+1
    pha
    jsr plListHead               // plzV = the pair, PL_S_GREST = the pairs after it
    bcs bgNotP
    lda plzV
    pha
    lda plzV+1
    pha
    jsr bgPairKey                // plzV = its key
    bcs bgNot
    lda PL_S_GKEYV
    sta plzW
    lda PL_S_GKEYV+1
    sta plzW+1
    jsr plCompare
    cmp #2
    bne bgNot
    pla                          // the same key: its value joins the group
    sta plzV+1
    pla
    sta plzV
    jsr bgPair
    pla
    pla
    lda #ATM_DOT
    jsr plMkHole
    :PLBCS(biRErr)
    jsr bgFillV                  // the old hole holds the new node
    lda PL_S_CHAIN
    sta PL_S_VHOLE
    lda PL_S_CHAIN+1
    sta PL_S_VHOLE+1
    jmp bgSame
bgNot:
    pla                          // another key: this group is complete, and the pair
    pla                          // starts the next one
bgNotP:
    pla
    sta PL_S_GREST+1
    pla
    sta PL_S_GREST
bgEnd:
    jsr plNilV                   // the group's list ends
    jsr bgFillV
    lda PL_S_GKEYV               // Key-[V..]
    sta plzW
    lda PL_S_GKEYV+1
    sta plzW+1
    lda PL_S_VROOT
    sta plzV
    lda PL_S_VROOT+1
    sta plzV+1
    lda #ATM_MINUS
    jsr plMkOp2
    :PLBCS(biRErr)
    lda #ATM_DOT                 // and it joins the groups: [G | hole]
    jsr plMkHole
    :PLBCS(biRErr)
    lda PL_S_GROOT
    ora PL_S_GROOT+1
    bne bgLink
    lda plzV
    sta PL_S_GROOT
    lda plzV+1
    sta PL_S_GROOT+1
    jmp bgHole
bgLink:
    lda PL_S_GHOLE
    sta plzIdx
    lda PL_S_GHOLE+1
    sta plzIdx+1
    jsr plPutCell
bgHole:
    lda PL_S_CHAIN
    sta PL_S_GHOLE
    lda PL_S_CHAIN+1
    sta PL_S_GHOLE+1
    jmp bgGroup
bgClose:
    jsr plNilV                   // the groups' list ends
    lda PL_S_GROOT
    ora PL_S_GROOT+1
    beq bgNone
    lda PL_S_GHOLE
    sta plzIdx
    lda PL_S_GHOLE+1
    sta plzIdx+1
    jsr plPutCell
    lda PL_S_GROOT
    sta plzV
    lda PL_S_GROOT+1
    sta plzV+1
bgNone:
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #2
    jmp biRUnifyArg

//  bgPair -- the pair plzV: PL_S_GKEYV = its key, plzV = its value. C=1: not K-V.
bgPair:
    jsr bgPairKey
    bcs bgpRet
    lda plzV
    sta PL_S_GKEYV
    lda plzV+1
    sta PL_S_GKEYV+1
    jsr plIdxInc                 // the value: the cell after the key
    jsr plGetCell
    clc
bgpRet:
    rts
//  bgPairKey -- plzV = the key of the pair plzV (plzIdx = its cell). C=1: not K-V.
bgPairKey:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_STR
    bne bgkNo
    jsr plStrHdr
    lda plzV
    cmp #ATM_MINUS
    bne bgkNo
    lda plzV+1
    cmp #2 << 2
    bne bgkNo
    jsr plIdxInc
    jmp plGetCell                // C=0 from the compare
bgkNo:
    sec
    rts
//  bgFillV -- the group's open hole := plzV
bgFillV:
    lda PL_S_VHOLE
    sta plzIdx
    lda PL_S_VHOLE+1
    sta plzIdx+1
    jmp plPutCell
//  the standard order's class of each tag: variables, numbers, atoms, compounds
plCmpClass:
    .byte 0, 3, 2, 1, 1, 0, 0, 0
//  ==, \==: the results each accepts (plCompare: 1 first, 2 identical, 4 second)
plCmpMask:
    .byte 2, 1 | 4, 1, 4, 1 | 2, 2 | 4         // ==, \==, @<, @>, @=<, @>=
