// ==========================================
//  prolog-builtins.inc -- the built-ins that are not arithmetic (S7)
// ==========================================
//  Each built-in is a handler the solver jumps to (plBiJmp) with PL_S_GOAL the goal,
//  dereferenced, PL_S_FID/PL_S_FAR its functor. A handler ends by jumping to
//  slvProceed (it succeeded), slvBacktrack (it failed), slvFailOrErr (a routine it called
//  failed: an error if PL_S_ERR is set), or biUnifyArg (its answer is one argument).
//
//  findall/3 runs its goal inside the solver: a PL_CPK_FINDALL choice point holds the
//  solutions found so far, and a frame whose goal is an internal one (TAG_INTERNAL)
//  copies each solution onto the list and fails into the next. A solution's copy is
//  kept as an assert keeps a clause: the generation moves on, so no backtracking resets
//  the heap below it. bagof/3 and setof/3 are Prolog (plPreludeText) over findall,
//  keysort and the two helpers '$bag'/4 and '$groups'/2.
//
//  Standard order (plCompare): variables < numbers < atoms < compounds; numbers by
//  value, atoms by their names in character order, compounds by arity, then name, then
//  arguments from the left. sort/2, msort/2 and keysort/2 are one stable merge sort
//  over it, on lists of up to 255 elements.

// ==========================================
//  the helpers
// ==========================================

//  biArgD -- plzV = argument A of the goal, dereferenced
biArgD:
    jsr plGoalArg
    jmp plDeref

//  biUnifyArg -- unify argument A of the goal with plzW: proceed, or fail
biUnifyArg:
    jsr plGoalArg
    jsr plUnify
    :PLBCC(slvProceed)
    jmp slvFailOrErr

//  biArgErr -- a built-in's argument is unbound or of the wrong kind
biArgErr:
    :PLERR(PL_E_ARG)
    sec
    rts

//  plTagBit -- A = one bit for plzV's tag: REF 1, STR 2, ATM 4, INT 8, LONG 16
plTagBit:
    lda plzV+1
    lsr
    lsr
    lsr
    lsr
    lsr
    tax
    lda plTagBits,x
    rts

//  plSmallInt -- C=0: A = the value of plzV (dereferenced), an INT 0..255; C=1: not one
plSmallInt:
    lda plzV+1
    cmp #>TAG_INT
    bne psiNo
    lda plzV
    clc
    rts
psiNo:
    sec
    rts

//  plSetKey -- PL_S_FID/PL_S_FAR from the callable term plzV; C=1: not callable
plSetKey:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_ATM
    beq pskAtom
    cmp #>TAG_STR
    bne psiNo
    lda plzV                     // a compound: its header
    pha
    lda plzV+1
    pha
    jsr plStrHdr
    lda plzV
    sta PL_S_FID
    jsr plHdrArity
    sta PL_S_FAR
    pla
    sta plzV+1
    pla
    sta plzV
    clc
    rts
pskAtom:
    lda plzV
    sta PL_S_FID
    lda #0
    sta PL_S_FAR
    clc
    rts

//  plNumGet -- PL_S_WNUM = the 32-bit value of the number plzV (dereferenced)
plNumGet:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_LONG
    beq pngLong
    lda plzV                     // INT: the 13-bit value, sign-extended
    sta PL_S_WNUM
    lda plzV+1
    and #$1f
    ldx #0
    cmp #$10                     // bit 12: negative
    bcc pngPos
    ora #$e0
    dex
pngPos:
    sta PL_S_WNUM+1
    stx PL_S_WNUM+2
    stx PL_S_WNUM+3
    rts
pngLong:
    jsr plStrHdr                 // plzIdx = the LONG's own cell
    jsr plIdxInc
    jsr plGetCell                // the low word
    lda plzV
    sta PL_S_WNUM
    lda plzV+1
    sta PL_S_WNUM+1
    jsr plIdxInc
    jsr plGetCell                // the high word
    lda plzV
    sta PL_S_WNUM+2
    lda plzV+1
    sta PL_S_WNUM+3
    rts

//  plScrAsc -- A = the character order of screen code A (ASCII's): the letters, the
//  brackets, '_', '\' and '|' are where ASCII puts them, so names sort as on any Prolog.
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
    bne psaDone
    lda #$7c                     // '|'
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

// ==========================================
//  the type tests, ==, \==, \=, compare/3, once/1
// ==========================================
biType:
    lda #1
    jsr biArgD
    jsr plTagBit
    sta plzTmp
    ldx PL_S_FID
    lda plBiMask-ATM_VAR,x
    and plzTmp
    :PLBEQ(slvBacktrack)
    jmp slvProceed

biIsList:
    lda #1
    jsr biArgD
bilLoop:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_ATM
    bne bilStr
    lda plzV
    cmp #ATM_NIL
    :PLBNE(slvBacktrack)
    jmp slvProceed
bilStr:
    cmp #>TAG_STR
    :PLBNE(slvBacktrack)
    jsr plStrHdr
    lda plzV
    cmp #ATM_DOT
    :PLBNE(slvBacktrack)
    lda plzV+1
    cmp #2 << 2
    :PLBNE(slvBacktrack)
    jsr plIdxInc
    jsr plIdxInc
    jsr plGetCell
    jsr plDeref
    jmp bilLoop

//  == and \==: the standard order's "identical", and its negation
biCmpOp:
    jsr biCmpArgs
    ldx PL_S_FID
    and plCmpMask-8,x            // == is atom 8, \== atom 9
    :PLBEQ(slvBacktrack)
    jmp slvProceed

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
biCompare:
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
    jmp biUnifyArg

//  A \= B: they do not unify. The try is undone, so it is trailed in full while it runs.
biNotUnify:
    lda PL_S_HB
    pha
    lda PL_S_HB+1
    pha
    jsr plTrailAll
    lda #2
    jsr plGoalArg
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #1
    jsr plGoalArg
    jsr plUnify
    lda #0
    rol                          // 1 = they do not unify
    sta PL_S_FAR
    lda PL_S_UMARK               // whatever the try bound goes
    sta plzV
    lda PL_S_UMARK+1
    sta plzV+1
    jsr plTrailUndo
    pla
    sta PL_S_HB+1
    pla
    sta PL_S_HB
    lda PL_S_FAR
    :PLBEQ(slvBacktrack)
    lda PL_S_ERR
    :PLBNE(slvErr)
    jmp slvProceed

//  once(G): (G -> true ; fail)
biOnce:
    lda #1
    jsr plGoalArg
    lda plzV
    sta PL_S_DBBODY2
    lda plzV+1
    sta PL_S_DBBODY2+1
    lda #ATM_TRUE
    jsr plMkAtom
    lda plzV
    sta PL_S_NODE
    lda plzV+1
    sta PL_S_NODE+1
    lda #ATM_FAIL
    jsr plMkAtom
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    jmp slvIte

// ==========================================
//  functor/3, arg/3, =../2, copy_term/2, term_variables/2
// ==========================================
biFunctor:
    lda #1
    jsr biArgD
    lda plzV+1
    and #>TAG_MASK
    beq bfMake
    cmp #>TAG_STR
    bne bfAtomic
    jsr plStrHdr                 // a compound: its name and arity
    jsr plHdrArity
    sta PL_S_TV                  // the arity
    lda plzV
    jsr plMkAtom
    jmp bfAnswer
bfAtomic:
    lda #0                       // an atom or a number: itself, arity 0
    sta PL_S_TV
bfAnswer:
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #2
    jsr plGoalArg
    jsr plUnify
    :PLBCS(slvFailOrErr)
    lda PL_S_TV
    sta plzW
    lda #>TAG_INT
    sta plzW+1
    lda #3
    jmp biUnifyArg
bfMake:
    lda #3                       // build: the arity must be a small number
    jsr biArgD
    jsr plSmallInt
    :PLBCS(biArgErr)
    cmp #PL_S_ARGMAX
    :PLBCS(biArgErr)
    sta PL_S_TV
    lda #2
    jsr biArgD
    lda PL_S_TV
    bne bfComp
    jsr plTagBit                 // arity 0: the name itself, which must be atomic
    and #$1c
    :PLBEQ(biArgErr)
    jmp bfTerm
bfComp:
    lda plzV+1                   // a compound: its name must be an atom
    and #>TAG_MASK
    cmp #>TAG_ATM
    :PLBNE(biArgErr)
    lda plzV
    ldx PL_S_TV
    jsr plMkFresh
    :PLBCS(slvErr)
bfTerm:
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #1
    jmp biUnifyArg

//  plMkFresh -- the compound A(_, .., _) of X fresh variables -> plzV
//  Out: C=1: out of memory
plMkFresh:
    stx PL_S_ARGC
    jsr plMkComp
    bcs pmfRet
    jsr plMkSave                 // PL_S_PR2 = the compound
pmfLoop:
    jsr plIdxInc
    jsr plMkRef
    jsr plPutCell
    dec PL_S_ARGC
    bne pmfLoop
    jmp plMkDone
pmfRet:
    rts

biArg:
    lda #1
    jsr biArgD
    jsr plSmallInt
    :PLBCS(biArgErr)
    sta PL_S_TV                  // N
    lda #2
    jsr biArgD
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_STR
    :PLBNE(biArgErr)
    jsr plStrHdr
    jsr plHdrArity
    cmp PL_S_TV
    :PLBCC(slvBacktrack)         // N past the arity
    lda PL_S_TV
    :PLBEQ(slvBacktrack)         // N = 0
    clc
    adc plzIdx
    sta plzIdx
    bcc *+4
    inc plzIdx+1
    jsr plGetCell
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #3
    jmp biUnifyArg

//  T =.. L
biUniv:
    lda #1
    jsr biArgD
    lda plzV+1
    and #>TAG_MASK
    :PLBEQ(buMake)
    cmp #>TAG_STR
    beq buSplit
    lda plzV                     // atomic: [T]
    sta plzW
    lda plzV+1
    sta plzW+1
    jsr plNilV
    jmp buCons
buSplit:
    jsr plStrHdr                 // [Name, A1 .. An], built from the right
    lda plzIdx
    sta PL_S_UAIDX
    lda plzIdx+1
    sta PL_S_UAIDX+1
    lda plzV
    sta PL_S_ARGID
    jsr plHdrArity
    sta PL_S_UARITY
    jsr plNilV
buArg:
    lda plzV                     // the list so far
    sta PL_S_TV
    lda plzV+1
    sta PL_S_TV+1
    lda PL_S_UARITY
    beq buName
    clc
    adc PL_S_UAIDX
    sta plzIdx
    lda PL_S_UAIDX+1
    adc #0
    sta plzIdx+1
    jsr plGetCell
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda PL_S_TV
    sta plzV
    lda PL_S_TV+1
    sta plzV+1
    lda #ATM_DOT
    jsr plMkOp2
    :PLBCS(slvErr)
    dec PL_S_UARITY
    jmp buArg
buName:
    lda PL_S_ARGID
    jsr plMkAtom
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda PL_S_TV
    sta plzV
    lda PL_S_TV+1
    sta plzV+1
buCons:
    lda #ATM_DOT
    jsr plMkOp2
    :PLBCS(slvErr)
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #2
    jmp biUnifyArg
buMake:
    lda #2                       // build T from [Name | Args]
    jsr biArgD
    jsr plListHead               // plzV = Name, PL_S_GREST = Args
    :PLBCS(biArgErr)
    lda plzV
    sta PL_S_TV
    lda plzV+1
    sta PL_S_TV+1
    jsr plListLen                // A = the length of Args
    :PLBCS(biArgErr)
    cmp #PL_S_ARGMAX
    :PLBCS(biArgErr)
    sta PL_S_UARITY
    lda PL_S_TV
    sta plzV
    lda PL_S_TV+1
    sta plzV+1
    lda PL_S_UARITY
    bne buComp
    lda plzV                     // [Name]: T is Name
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #1
    jmp biUnifyArg
buComp:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_ATM
    :PLBNE(biArgErr)
    lda plzV
    ldx PL_S_UARITY
    jsr plMkComp
    :PLBCS(slvErr)
    jsr plMkSave
buFill:
    jsr plIdxInc                 // each argument from the list
    lda plzIdx
    pha
    lda plzIdx+1
    pha
    lda PL_S_GREST
    sta plzV
    lda PL_S_GREST+1
    sta plzV+1
    jsr plListHead               // plzV = the next element, PL_S_GREST its rest
    pla
    sta plzIdx+1
    pla
    sta plzIdx
    jsr plPutCell
    dec PL_S_UARITY
    bne buFill
    lda PL_S_PR2
    sta plzW
    lda PL_S_PR2+1
    sta plzW+1
    lda #1
    jmp biUnifyArg

//  plNilV -- plzV = []
plNilV:
    lda #ATM_NIL
    jmp plMkAtom

//  plListHead -- the list plzV (or PL_S_GREST when the caller says so) split:
//  plzV = its head, PL_S_GREST = its tail. C=1: not a non-empty list.
plListHead:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_STR
    bne plhNo
    lda plzV
    pha
    lda plzV+1
    pha
    jsr plStrHdr
    pla
    tax
    pla
    tay
    lda plzV
    cmp #ATM_DOT
    bne plhNo
    lda plzV+1
    cmp #2 << 2
    bne plhNo
    jsr plIdxInc                 // the head, as it is (a deref moves plzIdx)
    jsr plGetCell
    lda plzV
    pha
    lda plzV+1
    pha
    jsr plIdxInc                 // the tail
    jsr plGetCell
    jsr plDeref
    lda plzV
    sta PL_S_GREST
    lda plzV+1
    sta PL_S_GREST+1
    pla
    sta plzV+1
    pla
    sta plzV
    jsr plDeref                  // the head, dereferenced
    clc
    rts
plhNo:
    sec
    rts

//  plListLen -- A = the length of the proper list PL_S_GREST (it is kept); C=1: not a
//  proper list, or longer than 255
plListLen:
    lda PL_S_GREST
    sta plzV
    lda PL_S_GREST+1
    sta plzV+1
    lda #0
    sta plzTmp2
pllLoop:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_ATM
    bne pllStr
    lda plzV
    cmp #ATM_NIL
    bne plhNo
    lda plzTmp2
    clc
    rts
pllStr:
    cmp #>TAG_STR
    bne plhNo
    jsr plStrHdr
    lda plzV
    cmp #ATM_DOT
    bne plhNo
    lda plzV+1
    cmp #2 << 2
    bne plhNo
    jsr plIdxInc
    jsr plIdxInc
    jsr plGetCell
    jsr plDeref
    inc plzTmp2
    bne pllLoop
    sec
    rts

biCopy:
    lda #1
    jsr plGoalArg
    jsr plCopyValue
    :PLBCS(slvErr)
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #2
    jmp biUnifyArg

biTermVars:
    lda #0
    sta PL_S_CPYVN
    lda #1
    jsr plGoalArg
    jsr plTermVars
    :PLBCS(slvErr)
    lda #0
    jsr plVarList                // plzV = the list of them, from the first
    :PLBCS(slvErr)
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #2
    jmp biUnifyArg

//  plTermVars -- add the distinct variables of plzV, left to right, to PL_S_TVARR
//  (PL_S_CPYVN of them so far). C=1: the walk or the array is full (PL_S_ERR).
//  The terms still to walk are a stack of cells in PL_S_TVSTK (PL_S_CPYN bytes).
plTermVars:
    lda #0
    sta PL_S_CPYN
    jsr ptvPush
ptvLoop:
    ldx PL_S_CPYN
    bne ptvPop
    clc
    rts
ptvPop:
    dex
    dex
    stx PL_S_CPYN
    lda PL_S_TVSTK,x
    sta plzV
    lda PL_S_TVSTK+1,x
    sta plzV+1
    jsr plDeref
    lda plzV+1
    and #>TAG_MASK
    beq ptvVar
    cmp #>TAG_STR
    bne ptvLoop
    jsr plStrHdr                 // a compound: its arguments, the last pushed first
    jsr plHdrArity
    sta PL_S_CPYAR
    lda plzIdx
    sta PL_S_CPYP
    lda plzIdx+1
    sta PL_S_CPYP+1
ptvArgs:
    lda PL_S_CPYAR
    beq ptvLoop
    clc
    adc PL_S_CPYP
    sta plzIdx
    lda PL_S_CPYP+1
    adc #0
    sta plzIdx+1
    jsr plGetCell
    jsr ptvPush
    bcs ptvRet
    dec PL_S_CPYAR
    jmp ptvArgs
ptvVar:
    lda PL_S_CPYVN               // a variable: the array holds it once
    asl
    sta plzTmp2
    ldx #0
ptvSeek:
    cpx plzTmp2
    bcs ptvAdd
    lda PL_S_TVARR,x
    cmp plzV
    bne ptvNext
    lda PL_S_TVARR+1,x
    cmp plzV+1
    beq ptvLoop
ptvNext:
    inx
    inx
    jmp ptvSeek
ptvAdd:
    cpx #2 * PL_S_TVMAX
    bcs ptvMany
    lda plzV
    sta PL_S_TVARR,x
    lda plzV+1
    sta PL_S_TVARR+1,x
    inc PL_S_CPYVN
    jmp ptvLoop
ptvMany:
    :PLERR(PL_E_VARS)
    sec
ptvRet:
    rts
ptvPush:
    ldx PL_S_CPYN
    cpx #2 * PL_S_TVMAX
    bcs ptvDeep
    lda plzV
    sta PL_S_TVSTK,x
    lda plzV+1
    sta PL_S_TVSTK+1,x
    inx
    inx
    stx PL_S_CPYN
    clc
    rts
ptvDeep:
    :PLERR(PL_E_DEEP)
    sec
    rts

//  plVarList -- plzV = the list of PL_S_TVARR's entries from A up to PL_S_CPYVN
//  C=1: out of memory
plVarList:
    sta plzTmp
    jsr plNilV
pvlLoop:
    lda PL_S_CPYVN
    cmp plzTmp
    beq pvlDone
    bcc pvlDone
    dec PL_S_CPYVN
    lda PL_S_CPYVN
    asl
    tax
    lda PL_S_TVARR,x
    sta plzW
    lda PL_S_TVARR+1,x
    sta plzW+1
    lda plzTmp
    pha
    lda #ATM_DOT
    jsr plMkOp2
    pla
    sta plzTmp
    bcc pvlLoop
    rts
pvlDone:
    clc
    rts

// ==========================================
//  findall/3
// ==========================================
biFindall:
    lda PL_S_GOAL                // the choice point holds the findall term and the list
    sta plzW
    lda PL_S_GOAL+1
    sta plzW+1
    lda #0
    sta PL_S_DBCUR               // no solution yet (its NODE)
    sta PL_S_DBCUR+1
    sta PL_S_CUTB                // ... nor a last one (its CUTB)
    sta PL_S_CUTB+1
    lda #PL_CPK_FINDALL
    jsr plPushCP
    :PLBCS(slvErr)
    jsr plCpPtr                  // the collector's frame: its barrier names the choice point
    lda plzPtr
    sta PL_S_CUTB
    lda plzPtr+1
    sta PL_S_CUTB+1
    lda #<(TAG_INTERNAL | PL_IN_COLLECT)
    sta plzW
    lda #>(TAG_INTERNAL | PL_IN_COLLECT)
    sta plzW+1
    lda #0
    sta plzTmpW
    sta plzTmpW+1
    jsr plEnvPush
    :PLBCS(slvErr)
    lda PL_S_BTOP                // the goal runs with a barrier of its own
    sta PL_S_CUTB
    lda PL_S_BTOP+1
    sta PL_S_CUTB+1
    lda #2
    jsr plGoalArg
    jmp slvGoalV

//  slvInternal -- an internal goal: findall's collector (the only one). PL_S_CUTB is
//  the findall's choice point: a copy of its template joins the list, and the goal fails
//  into its next solution.
slvInternal:
    lda PL_S_CUTB
    sta plzPtr
    lda PL_S_CUTB+1
    sta plzPtr+1
    ldy #PL_CP_GOAL              // the template: the findall term's first argument
    lda (plzPtr),y
    sta plzV
    iny
    lda (plzPtr),y
    sta plzV+1
    jsr plStrHdr
    jsr plIdxInc
    jsr plGetCell
    jsr plCopyValue
    :PLBCS(slvErr)
    lda plzV                     // the node '.'(Copy, [])
    sta plzW
    lda plzV+1
    sta plzW+1
    jsr plNilV
    lda #ATM_DOT
    jsr plMkOp2
    :PLBCS(slvErr)
    lda plzV
    sta PL_S_DBNODE
    lda plzV+1
    sta PL_S_DBNODE+1
    lda PL_S_CUTB
    sta plzPtr
    lda PL_S_CUTB+1
    sta plzPtr+1
    ldy #PL_CP_NODE              // the first solution: the list's head
    lda (plzPtr),y
    iny
    ora (plzPtr),y
    bne sinLink
    lda PL_S_DBNODE+1
    sta (plzPtr),y
    dey
    lda PL_S_DBNODE
    sta (plzPtr),y
    jmp sinLast
sinLink:
    ldy #PL_CP_CUTB              // a later one: the last node's tail cell is it
    lda (plzPtr),y
    clc
    adc #2
    sta plzIdx
    iny
    lda (plzPtr),y
    and #>PAY_MASK
    adc #0
    sta plzIdx+1
    lda PL_S_DBNODE
    sta plzV
    lda PL_S_DBNODE+1
    sta plzV+1
    jsr plPutCell
    lda PL_S_CUTB
    sta plzPtr
    lda PL_S_CUTB+1
    sta plzPtr+1
sinLast:
    ldy #PL_CP_CUTB              // and the last node is it
    lda PL_S_DBNODE
    sta (plzPtr),y
    iny
    lda PL_S_DBNODE+1
    sta (plzPtr),y
    inc PL_S_GCGEN               // no backtracking resets the heap below the copy
    jmp slvBacktrack

//  slvFaDone -- backtracking reached a findall's choice point (plzPtr): every solution
//  is in; the list goes to the third argument
slvFaDone:
    ldy #PL_CP_NODE
    lda (plzPtr),y
    sta plzW
    iny
    lda (plzPtr),y
    sta plzW+1
    ora plzW
    bne sfdList
    lda #ATM_NIL                 // none: []
    sta plzW
    lda #>TAG_ATM
    sta plzW+1
sfdList:
    lda plzPtr                   // the choice point is spent
    sta PL_S_BTOP
    lda plzPtr+1
    sta PL_S_BTOP+1
    jsr plSetHB
    lda #3
    jmp biUnifyArg

// ==========================================
//  sort/2, msort/2, keysort/2
// ==========================================
biSort:
    lda PL_S_FID
    sta PL_S_SKIND
    lda #1
    jsr biArgD
    lda plzV
    sta PL_S_GREST
    lda plzV+1
    sta PL_S_GREST+1
    jsr plListLen
    :PLBCS(biArgErr)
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
    :PLBCS(slvErr)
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
    :PLBCS(biArgErr)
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
    :PLBCS(slvErr)
    ldx PL_S_SI
    jmp bsBuild
bsAnswer:
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #2
    jmp biUnifyArg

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

// ==========================================
//  '$bag'(T, G, W, G1) and '$groups'(Pairs, Groups): bagof/3's helpers
// ==========================================
//  '$bag': G1 is G without its V^ prefixes, W the witness: w(V1, .., Vn) of the
//  variables of G1 that are neither in T nor bound by a ^ (the atom w when none is)
biBag:
    lda #0
    sta PL_S_CPYVN
    lda #1                       // the variables of T
    jsr plGoalArg
    jsr plTermVars
    :PLBCS(slvErr)
    lda #2
    jsr biArgD
bbStrip:
    lda plzV+1                   // V^G: V's variables are bound too
    and #>TAG_MASK
    cmp #>TAG_STR
    bne bbBody
    lda plzV
    pha
    lda plzV+1
    pha
    jsr plStrHdr
    pla
    tax
    pla
    tay
    lda plzV
    cmp #ATM_CARET
    bne bbBodyXY
    lda plzV+1
    cmp #2 << 2
    bne bbBodyXY
    lda plzIdx
    pha
    lda plzIdx+1
    pha
    jsr plIdxInc
    jsr plGetCell
    jsr plTermVars
    pla
    sta plzIdx+1
    pla
    sta plzIdx
    :PLBCS(slvErr)
    jsr plIdxInc
    jsr plIdxInc
    jsr plGetCell
    jsr plDeref
    jmp bbStrip
bbBodyXY:
    sty plzV
    stx plzV+1
bbBody:
    lda plzV                     // G1
    sta PL_S_GKEYV
    lda plzV+1
    sta PL_S_GKEYV+1
    lda PL_S_CPYVN               // the variables from here on are free
    sta PL_S_SN
    jsr plTermVars
    :PLBCS(slvErr)
    lda PL_S_CPYVN
    sec
    sbc PL_S_SN
    bne bbComp
    lda #ATM_W                   // none: the atom w
    jsr plMkAtom
    jmp bbW
bbComp:
    tax
    lda #ATM_W
    jsr plMkComp
    :PLBCS(slvErr)
    jsr plMkSave
    ldx PL_S_SN
bbFill:
    cpx PL_S_CPYVN
    beq bbFilled
    txa
    pha
    jsr plIdxInc
    pla
    pha
    asl
    tax
    lda PL_S_TVARR,x
    sta plzV
    lda PL_S_TVARR+1,x
    sta plzV+1
    jsr plPutCell
    pla
    tax
    inx
    jmp bbFill
bbFilled:
    jsr plMkDone
bbW:
    lda plzV                     // W, over G1's unify
    pha
    lda plzV+1
    pha
    lda PL_S_GKEYV
    sta plzW
    lda PL_S_GKEYV+1
    sta plzW+1
    lda #4
    jsr plGoalArg
    jsr plUnify
    pla
    sta plzW+1
    pla
    sta plzW
    :PLBCS(slvFailOrErr)
    lda #3
    jmp biUnifyArg

//  '$groups'(Pairs, Groups): Pairs is sorted by key; each run of pairs whose keys are
//  identical becomes Key-[V1, .., Vn], in order
biGroups:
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
    :PLBCS(biArgErr)
    lda #ATM_DOT                 // the group's list: [V | hole]
    jsr plMkHole
    :PLBCS(slvErr)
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
    :PLBCS(slvErr)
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
    :PLBCS(slvErr)
    lda #ATM_DOT                 // and it joins the groups: [G | hole]
    jsr plMkHole
    :PLBCS(slvErr)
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
    jmp biUnifyArg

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
// ==========================================
//  write/1, writeq/1, print/1, nl/0, tab/1
// ==========================================
biWrite:
    lda #1
    jsr plGoalArg
    lda PL_S_FID
    cmp #ATM_WRITE
    bne bwQ
    jsr plWriteRaw
    jmp slvProceed
bwQ:
    jsr plWriteTerm
    jmp slvProceed

biNl:
    jsr kNewline
    jmp slvProceed

biTab:
    lda #1
    jsr biArgD
    jsr plSmallInt
    :PLBCS(biArgErr)
    tax
btLoop:
    txa
    :PLBEQ(slvProceed)
    pha
    lda #$20
    jsr kPrintChar
    pla
    tax
    dex
    jmp btLoop

// ==========================================
//  clause/2, retract/1, abolish/1 (retractall/1 is the prelude's)
// ==========================================
biClause:
    lda #1
    jsr biArgD
    lda #PL_CPK_CLAUSE2
    jmp bcWalk
biRetract:
    lda #1
    jsr biArgD
    jsr plRuleHead
    lda #PL_CPK_RETRACT
bcWalk:
    sta PL_S_CMODE
    lda plzV
    sta PL_S_CALLT
    lda plzV+1
    sta PL_S_CALLT+1
    jsr plSetKey
    :PLBCS(biArgErr)
    jmp slvWalk

biAbolish:
    lda #1
    jsr biArgD
    jsr plDbAbolish              // a predicate that is not there: nothing to do
    jmp slvProceed

//  plDbUnlinkFind -- retract/1's clause (node PL_S_DBNODE of the predicate of
//  PL_S_CALLT) leaves its list; a node another retract took already is left alone
plDbUnlinkFind:
    lda PL_S_CALLT
    sta plzV
    lda PL_S_CALLT+1
    sta plzV+1
    jsr plSetKey
    lda PL_S_FID
    ldx PL_S_FAR
    jsr plDbLookup
    bcs pduRet
    jsr plDbFirst
    bcs pduRet
    lda #0
    sta PL_S_DBPREV
    sta PL_S_DBPREV+1
pduLoop:
    lda PL_S_DBCUR
    cmp PL_S_DBNODE
    bne pduNext
    lda PL_S_DBCUR+1
    cmp PL_S_DBNODE+1
    bne pduNext
    jmp plDbUnlinkNode
pduNext:
    jsr plDbAdvance
    bcc pduLoop
pduRet:
    rts

// ==========================================
//  the tables
// ==========================================
//  the tag bits (plTagBit), by the tag's top three bits
plTagBits:
    .byte 1, 2, 4, 8, 16, 32, 0, 0
//  the standard order's class of each tag: variables, numbers, atoms, compounds
plCmpClass:
    .byte 0, 3, 2, 1, 1, 0, 0, 0
//  the tags each type test accepts, from var (ATM_VAR) on
plBiMask:
    .byte 1                      // var
    .byte 2 | 4 | 8 | 16         // nonvar
    .byte 4                      // atom
    .byte 8 | 16                 // integer
    .byte 8 | 16                 // number
    .byte 4 | 8 | 16             // atomic
    .byte 2                      // compound
    .byte 2 | 4                  // callable
//  ==, \==: the results each accepts (plCompare: 1 first, 2 identical, 4 second)
plCmpMask:
    .byte 2, 1 | 4

// ==========================================
//  the prelude: Prolog asserted at start (plPrelude), one clause a string
// ==========================================
//  bagof/3 and setof/3 are built here over findall/3, keysort/2 and the two helpers above
//  (the free variables' witness, the grouping); retractall/1 over retract/1. Generated from the text by the build's
//  screen-code mapping: '_' is $60 and '|' is $5D, as the keyboard types them.
plPreludeText:
    .import source "prolog-prelude.inc"
    .byte 0
