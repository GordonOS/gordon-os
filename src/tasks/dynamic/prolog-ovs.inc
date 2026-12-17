// ==========================================
//  prolog-ovs.inc -- overlay S: the start
// ==========================================
//  Assembled at the window (tools/tasks.json "overlays"). One entry, plOvSEntry, with
//  the function in A: 0 the start (plInitOv), once, after the overlay manager -- the
//  interpreter's kMalloc block and its region pointers, the database block, the atom
//  table with the built-in names (which stay in the resident image: the table points at
//  them), and the banner; 1 a grammar rule's translation (plDcgOv), which the resident
//  plDbAssert asks for when overlay D meets a rule; 2 prolog.fnt installed at start, 3
//  the font checked at every prompt, 4 the font put back at exit (PL_OS_*). None runs
//  per inference.

plOvSEntry:
    cmp #PL_OS_DCG
    beq psDcg
    bcc plInitOv                 // PL_OS_INIT
    cmp #PL_OS_FONTASSERT
    bcc psFont                   // PL_OS_FONT
    :PLBEQ(plFontAssert)
    jmp plFontRestore            // PL_OS_FONTREST
psDcg:
    jmp plDcgOv
psFont:
    jmp pfFont


// ==========================================
//  plInitOv -- the kMalloc block, and every region pointer into it
//  C = 1: no room for the block
// ==========================================
plInitOv:
    lda #PL_BLOCK_PAGES
    jsr kMalloc
    bcc plInGo                  // C=1: no room for the block
    sec
    rts
plInGo:
    lda kPtr                    // the block, page-aligned
    sta plzBlock
    lda kPtr+1
    sta plzBlock+1
    ldx #plInTabEnd - plInTab - 3  // every region pointer: the block + its offset
plInPtr:
    ldy plInTab,x                // the zero page slot
    lda plzBlock
    clc
    adc plInTab+1,x
    sta $0000,y
    lda plzBlock+1
    adc plInTab+2,x
    sta $0001,y
    dex
    dex
    dex
    bpl plInPtr
    jsr plTrailAll               // outside a query every binding is trailed
    lda #0
    sta PL_S_ATOMCOUNT
    sta PL_S_GCGEN
    sta PL_S_GCTRY
    sta PL_S_DIRTY
    sta PL_S_OUTF
    sta PL_S_FLEN
    sta PL_S_GCN
    sta PL_S_GCN+1
    sta PL_S_GCLIVE
    sta PL_S_GCLIVE+1
    sta PL_S_GCFREED
    sta PL_S_GCFREED+1
    //  a clear bitmap: kMalloc's pages hold whatever was in the pool before
    lda plzBits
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
    jsr plAtomsInit              // the operator names and the atoms the reader needs
    bcs plInEnd
    jsr plDbInit                 // the empty database block
    bcs plInEnd
    lda #PL_ENV_PAGES            // the environment stack's block
    jsr kMalloc
    bcs plInEnd
    lda kPtr
    sta PL_S_EBASE
    clc
    adc #<PL_ENV_SIZE
    sta PL_S_ELIM
    lda kPtr+1
    sta PL_S_EBASE+1
    adc #>PL_ENV_SIZE
    sta PL_S_ELIM+1
    lda #0
    sta PL_S_DBRAW               // the user's asserts (the prelude's are the library's)
    jsr kNewline                 // the banner: the screen's second line, a blank under it
    :PLPTR(kPtr, psBanner)
    jsr kPrintString
    jsr kNewline
    jsr kNewline
    clc
    rts
plInEnd:
    sec
    rts

psBanner:
    .text "GordonProlog v1.0"
    .byte 0

//  the region pointers plInit sets: [zero page slot, offset from the block lo, hi]
plInTab:
    .byte plzHeapBase, <PL_HEAP_OFF, >PL_HEAP_OFF
    .byte plzHeapTop, <PL_HEAP_OFF, >PL_HEAP_OFF            // the heap starts empty
    .byte PL_S_HEAPKEEP, <PL_HEAP_OFF, >PL_HEAP_OFF
    .byte plzHeapLim, <(PL_HEAP_OFF + PL_HEAP_SIZE + 1), >(PL_HEAP_OFF + PL_HEAP_SIZE + 1)
                                                            // one past: a top below is inside
    .byte plzBits, <PL_BITMAP_OFF, >PL_BITMAP_OFF
    .byte plzTrail, <PL_TRAIL_OFF, >PL_TRAIL_OFF            // the trail starts empty
    .byte plzTrailLim, <(PL_TRAIL_OFF + PL_TRAIL_SIZE), >(PL_TRAIL_OFF + PL_TRAIL_SIZE)
    .byte PL_S_NAMETOP, <PL_ATOM_NAME, >PL_ATOM_NAME        // the name pool starts empty
    .byte PL_S_BBASE, <PL_CHOICE_OFF, >PL_CHOICE_OFF
    .byte PL_S_BLIM, <(PL_CHOICE_OFF + PL_CHOICE_SIZE), >(PL_CHOICE_OFF + PL_CHOICE_SIZE)
plInTabEnd:


// ==========================================
//  plAtomsInit -- the atoms the interpreter knows by id
//  Out: C=0. The table is empty when this runs, so each name in plAtomNames gets the id
//  of its place in the list (ATM_*): the operators first, 0 .. ATM_NOPS-1, so an
//  operator's id indexes its row in the operator tables. The names stay in the image --
//  the name pool holds only the atoms the session interns.
// ==========================================
plAtomsInit:
    :PLPTR(plzLP, plAtomNames)
paiNext:
    ldy #0
    lda (plzLP),y
    beq paiDone                  // the empty name ends the list
    lda PL_S_ATOMCOUNT           // the entry's offset reaches the name where it is, in
    jsr plAtomEnt                // the image: the offset is from the pool's base, so it
    lda plzLP                    // wraps round 64 KB to it (plAtomSrcPtr adds it back)
    sec
    sbc plzBlock
    sta plzTmp
    lda plzLP+1
    sbc plzBlock+1
    sta plzTmp2
    lda plzTmp
    sec
    sbc #<PL_ATOM_NAME
    ldy #0
    sta (plzPtr),y
    lda plzTmp2
    sbc #>PL_ATOM_NAME
    iny
    sta (plzPtr),y
    inc PL_S_ATOMCOUNT
paiSkip:
    ldy #0                       // on past the name and its NUL
    lda (plzLP),y
    inc plzLP
    bne *+4
    inc plzLP+1
    tax
    bne paiSkip
    jmp paiNext
paiDone:
    clc
    rts

// ==========================================
//  plDbInit -- the database block, and an empty table in it
//  Out: C=0: the block is ours and every bucket head and record key is $FFFF;
//       C=1: no room for the block
//  Clobbers: A, Y, plzPtr, plzIdx, plzTmp, plzDb
// ==========================================
plDbInit:
    lda #PL_DB_PAGES
    jsr kMalloc
    bcs pdiDone
    lda kPtr
    sta plzDb
    lda kPtr+1
    sta plzDb+1
    jsr plDbClear
    clc
pdiDone:
    rts

// ==========================================
//  plDbClear -- an empty table: every bucket head and record key is $FFFF
//  Clobbers: A, Y, plzPtr, plzIdx, plzTmp
// ==========================================
plDbClear:
    lda plzDb
    sta plzPtr
    lda plzDb+1
    sta plzPtr+1
    lda #<PL_DB_FILL
    sta plzIdx
    lda #>PL_DB_FILL
    sta plzIdx+1
    lda #$ff
    sta plzTmp
    jmp plClear

// ==========================================
//  plDcgOv -- the grammar rule plzV (H --> B) made the clause it stands for: H with two
//  more arguments S0 and S, and B's goals threaded through them (pdgBody). The resident
//  plDbAssert calls it when overlay D finds a rule. C=1: a rule whose head or a body
//  goal is not callable (PL_E_ARG), or no room (PL_E_MEM)
// ==========================================
plDcgOv:
    jsr plDeref
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_STR
    :PLBNE(pdgKeep)
    lda plzV
    pha
    lda plzV+1
    pha
    jsr plStrHdr                 // plzIdx = the header cell
    pla
    tax
    pla
    ldy plzV                     // the functor: -->/2?
    cpy #ATM_DCG
    bne pdgNot
    ldy plzV+1
    cpy #2 << 2
    bne pdgNot
    jsr plIdxInc                 // H, held over the two fresh variables
    jsr plGetCell
    lda plzV
    pha
    lda plzV+1
    pha
    jsr plIdxInc                 // B
    jsr plGetCell
    lda plzV
    pha
    lda plzV+1
    pha
    jsr pdgVar                   // S0
    bcs pdgOom4
    sta PL_DG_IN
    stx PL_DG_IN+1
    jsr pdgVar                   // S
    bcs pdgOom4
    sta PL_DG_OUT
    stx PL_DG_OUT+1
    pla                          // the body, translated
    sta plzV+1
    pla
    sta plzV
    jsr pdgBody
    bcs pdgOom2
    pla                          // the head, the two arguments added
    tax
    pla
    sta plzW
    stx plzW+1
    lda plzV                     // (the body, over the head's build)
    pha
    lda plzV+1
    pha
    lda plzW
    sta plzV
    lda plzW+1
    sta plzV+1
    jsr plDeref
    jsr pdgAdd
    bcs pdgOom2
    lda plzV                     // H' :- B'
    sta plzW
    lda plzV+1
    sta plzW+1
    pla
    sta plzV+1
    pla
    sta plzV
    lda #ATM_IF
    jmp plMkOp2
pdgNot:
    sta plzV
    stx plzV+1
pdgKeep:
    clc
    rts
pdgOom4:
    pla
    pla
pdgOom2:
    pla
    pla
    sec
    rts

//  pdgVar -- A (low), X (high) = a fresh variable's value; C=1: no room
pdgVar:
    jsr plNewVar
    bcs pdgvDone
    jsr plMkRef
    lda plzV
    ldx plzV+1
pdgvDone:
    rts

//  pdgEq -- plzV = (PL_DG_IN = PL_DG_OUT)
pdgEq:
    lda PL_DG_IN
    sta plzW
    lda PL_DG_IN+1
    sta plzW+1
    lda PL_DG_OUT
    sta plzV
    lda PL_DG_OUT+1
    sta plzV+1
    lda #ATM_EQ
    jmp plMkOp2

//  pdgThen -- plzV = (G, PL_DG_IN = PL_DG_OUT), G in A (low), X (high): a goal that
//  takes nothing from the list
pdgThen:
    pha
    txa
    pha
    jsr pdgEq
    pla
    sta plzW+1
    pla
    sta plzW
    bcs pdgvDone
    lda #ATM_COMMA
    jmp plMkOp2

// ==========================================
//  pdgBody -- plzV = the body goal plzV translated, threaded from PL_DG_IN to
//  PL_DG_OUT (both kept). C=1: not callable (PL_E_ARG), or no room
// ==========================================
pdgBody:
    jsr plDeref
    lda plzV+1
    and #>TAG_MASK
    bne pdgbNotVar
    lda plzV                     // a variable: phrase(V), then S0 and S added
    pha
    lda plzV+1
    pha
    lda #ATM_PHRASE
    ldx #1
    jsr plMkComp                 // plzV = phrase(_), plzIdx = its header
    pla
    tax
    pla
    bcs pdgbRet
    pha
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    pla
    sta plzV
    stx plzV+1
    jsr plIdxInc
    jsr plPutCell                // its argument: V
    lda plzW
    sta plzV
    lda plzW+1
    sta plzV+1
    jmp pdgAdd
pdgbNotVar:
    cmp #>TAG_ATM
    bne pdgbStr
    lda plzV
    cmp #ATM_NIL                 // []: nothing taken
    bne pdgbNotNil
    jmp pdgEq
pdgbNotNil:
    cmp #ATM_CUT                 // !: (!, S0 = S)
    bne pdgbAdd
    lda plzV
    ldx plzV+1
    jmp pdgThen
pdgbAdd:
    jmp pdgAdd
pdgbStr:
    cmp #>TAG_STR
    beq pdgbComp
    :PLERR(PL_E_ARG)             // a number is no goal
    sec
pdgbRet:
    rts
pdgbComp:
    lda plzV                     // the goal, over its header's read
    pha
    lda plzV+1
    pha
    jsr plStrHdr                 // plzIdx = its header, plzV = the header word
    pla
    tax
    pla
    ldy plzV+1                   // the arity << 2
    cpy #2 << 2
    :PLBEQ(pdgb2)
    cpy #1 << 2
    beq pdgb1
pdgbPlain:
    sta plzV
    stx plzV+1
    jmp pdgAdd
pdgb1:
    ldy plzV
    cpy #ATM_CURLY               // {G}: (G, S0 = S)
    bne pdgbNot1
    jsr plIdxInc
    jsr plGetCell
    lda plzV
    ldx plzV+1
    jmp pdgThen
pdgbNot1:
    cpy #ATM_NOT                 // \+ G: (\+ G', S0 = S), G' on S0 .. a fresh end
    bne pdgbPlain
    jsr plIdxInc
    jsr plGetCell
    lda plzV
    pha
    lda plzV+1
    pha
    lda PL_DG_OUT                // the end, over G's translation
    pha
    lda PL_DG_OUT+1
    pha
    jsr pdgVar
    bcs pdgbOom4
    sta PL_DG_OUT
    stx PL_DG_OUT+1
    pla
    tax
    pla
    sta plzTmpW                  // (the real end, held a moment)
    stx plzTmpW+1
    pla
    sta plzV+1
    pla
    sta plzV
    lda plzTmpW
    pha
    lda plzTmpW+1
    pha
    jsr pdgBody                  // G'
    pla
    sta PL_DG_OUT+1
    pla
    sta PL_DG_OUT
    bcs pdgbRet
    lda plzV
    pha
    lda plzV+1
    pha
    lda #ATM_NOT
    ldx #1
    jsr plMkComp
    pla
    tax
    pla
    :PLBCS(pdgbRet)
    pha
    lda plzV                     // \+ G' : its STR, the argument stored
    sta plzW
    lda plzV+1
    sta plzW+1
    pla
    sta plzV
    stx plzV+1
    jsr plIdxInc
    jsr plPutCell
    lda plzW
    ldx plzW+1
    jmp pdgThen
pdgbOom4:
    pla
    pla
    pla
    pla
    sec
    rts
pdgb2:
    ldy plzV
    cpy #ATM_DOT                 // a list: S0 = the list with S as its tail
    bne pdgbNotList
    sta plzV
    stx plzV+1
    jmp pdgList
pdgbNotList:
    cpy #ATM_COMMA
    beq pdgbSeq
    cpy #ATM_ARROW
    beq pdgbSeq
    cpy #ATM_SEMI
    :PLBNE(pdgbPlain)
    //  A ; B: both from S0 to S
    tya                          // the functor, under B, over both translations
    pha
    jsr pdgArgs                  // stack: F, B (low, high); plzV = A
    jsr pdgBody
    lda PL_DG_IN                 // B starts where A did
    sta PL_S_GREST
    lda PL_DG_IN+1
    sta PL_S_GREST+1
    jmp pdgbJoin
pdgbSeq:                         // A, B and A -> B: A to a fresh middle, B on from it
    tya                          // the functor
    pha
    jsr pdgArgs
    lda PL_DG_OUT                // the end, over A's translation
    pha
    lda PL_DG_OUT+1
    pha
    lda plzV
    pha
    lda plzV+1
    pha
    jsr pdgVar                   // the middle
    bcs pdgbOom6
    sta PL_DG_OUT
    stx PL_DG_OUT+1
    pla
    sta plzV+1
    pla
    sta plzV
    jsr pdgBody                  // A' on S0 .. the middle
    pla                          // the end back; the middle is B's start
    tax
    pla
    bcs pdgbOom2b
    ldy PL_DG_OUT
    sty PL_S_GREST
    ldy PL_DG_OUT+1
    sty PL_S_GREST+1
    sta PL_DG_OUT
    stx PL_DG_OUT+1
//  pdgbJoin -- stack: the functor, B; plzV = A'; PL_S_GREST = B's start. B' from there
//  to PL_DG_OUT, then A' op B' -- PL_DG_IN as it was
pdgbJoin:
    bcs pdgbOom2b
    pla
    sta plzW+1                   // B, and A' held over its translation
    pla
    sta plzW
    lda PL_DG_IN                 // the rule's start, kept over B's
    pha
    lda PL_DG_IN+1
    pha
    lda PL_S_GREST               // B's start
    sta PL_DG_IN
    lda PL_S_GREST+1
    sta PL_DG_IN+1
    lda plzV
    pha
    lda plzV+1
    pha
    lda plzW
    sta plzV
    lda plzW+1
    sta plzV+1
    jsr pdgBody                  // B'
    pla                          // A' -> plzW
    sta plzW+1
    pla
    sta plzW
    pla
    sta PL_DG_IN+1
    pla
    sta PL_DG_IN
    pla                          // the functor
    bcs pdgbRet2
    jmp plMkOp2                  // A' op B'
pdgbOom6:                        // the end and A on top of the functor and B
    pla
    pla
    pla
    pla
pdgbOom2b:                       // the functor and B
    pla
    pla
    pla
    sec
pdgbRet2:
    rts

//  pdgArgs -- the compound at plzIdx's header: its second argument pushed (low, high)
//  under the caller's return, its first in plzV
pdgArgs:
    pla                          // the return address, over the push
    sta plzTmpW
    pla
    sta plzTmpW+1
    jsr plIdxInc
    jsr plGetCell                // A, held a moment
    lda plzV
    sta PL_S_VROOT
    lda plzV+1
    sta PL_S_VROOT+1
    jsr plIdxInc
    jsr plGetCell                // B: pushed
    lda plzV
    pha
    lda plzV+1
    pha
    lda PL_S_VROOT               // plzV = A
    sta plzV
    lda PL_S_VROOT+1
    sta plzV+1
    lda plzTmpW+1
    pha
    lda plzTmpW
    pha
    rts

//  pdgPutIn / pdgPutOut -- the cell plzIdx = PL_DG_IN or PL_DG_OUT
pdgPutIn:
    lda PL_DG_IN
    sta plzV
    lda PL_DG_IN+1
    sta plzV+1
    jmp plPutCell
pdgPutOut:
    lda PL_DG_OUT
    sta plzV
    lda PL_DG_OUT+1
    sta plzV+1
    jmp plPutCell

// ==========================================
//  pdgAdd -- plzV = the goal plzV (an atom or a compound) with PL_DG_IN and PL_DG_OUT
//  as two more arguments. C=1: not callable (PL_E_ARG), or no room
// ==========================================
pdgAdd:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_ATM
    bne pdgaStr
    lda plzV                     // an atom: a/2
    ldx #0
    beq pdgaMake                 // always
pdgaStr:
    cmp #>TAG_STR
    beq pdgaComp
    :PLERR(PL_E_ARG)
    sec
    rts
pdgaComp:
    jsr plStrHdr                 // plzIdx = the header, plzV = the header word
    lda plzIdx
    sta PL_S_CPYSRC
    lda plzIdx+1
    sta PL_S_CPYSRC+1
    jsr plHdrArity
    tax
    lda plzV
pdgaMake:
    stx PL_S_CPYI                // n
    inx
    inx
    jsr plMkComp                 // f/(n+2): plzV = its STR, plzIdx = its header
    bcs pdgaRet
    lda plzV
    sta PL_S_CPYDST              // (the STR, kept for the end)
    lda plzV+1
    sta PL_S_CPYDST+1
    ldx #0
pdgaCopy:
    cpx PL_S_CPYI                // the n arguments, in order
    beq pdgaEnds
    inx
    stx plzTmp2
    txa
    clc
    adc PL_S_CPYSRC
    sta plzIdx
    lda PL_S_CPYSRC+1
    adc #0
    sta plzIdx+1
    jsr plGetCell
    lda PL_S_CPYDST
    clc
    adc plzTmp2
    sta plzIdx
    lda PL_S_CPYDST+1
    and #>PAY_MASK
    adc #0
    sta plzIdx+1
    jsr plPutCell
    ldx plzTmp2
    jmp pdgaCopy
pdgaEnds:
    inx                          // then S0 and S
    txa
    clc
    adc PL_S_CPYDST
    sta plzIdx
    lda PL_S_CPYDST+1
    and #>PAY_MASK
    adc #0
    sta plzIdx+1
    jsr pdgPutIn
    jsr plIdxInc
    jsr pdgPutOut
    lda PL_S_CPYDST
    sta plzV
    lda PL_S_CPYDST+1
    sta plzV+1
    clc
pdgaRet:
    rts

// ==========================================
//  pdgList -- plzV = (PL_DG_IN = the list plzV with PL_DG_OUT as its tail): the
//  terminals a rule's body names. C=1: not a proper list (PL_E_ARG), or no room
// ==========================================
pdgList:
    lda #0
    sta PL_S_GHOLE               // no node yet
    sta PL_S_GHOLE+1
pdglNext:
    jsr plDeref
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_ATM
    :PLBEQ(pdglEnd)
    cmp #>TAG_STR
    :PLBNE(pdglBad)
    jsr plStrHdr                 // plzIdx = its header
    lda plzV
    cmp #ATM_DOT
    :PLBNE(pdglBad)
    lda plzIdx                   // the source node's header, over the build
    sta PL_S_CPYSRC
    lda plzIdx+1
    sta PL_S_CPYSRC+1
    lda #ATM_DOT
    ldx #2
    jsr plMkComp                 // the new node: plzV = its STR, plzIdx its header
    :PLBCS(pdglRet)
    lda PL_S_GHOLE               // linked from the previous node's tail, or the root
    ora PL_S_GHOLE+1
    bne pdglLink
    lda plzV
    sta PL_S_GROOT
    lda plzV+1
    sta PL_S_GROOT+1
    jmp pdglHead
pdglLink:
    lda plzIdx                   // (the new header, over the link's store)
    pha
    lda plzIdx+1
    pha
    lda PL_S_GHOLE
    sta plzIdx
    lda PL_S_GHOLE+1
    sta plzIdx+1
    jsr plPutCell
    pla
    sta plzIdx+1
    pla
    sta plzIdx
pdglHead:
    jsr plIdxInc                 // its head: the source's element
    lda plzIdx
    sta PL_S_GHOLE
    lda plzIdx+1
    sta PL_S_GHOLE+1
    lda PL_S_CPYSRC
    sta plzIdx
    lda PL_S_CPYSRC+1
    sta plzIdx+1
    jsr plIdxInc
    jsr plGetCell
    lda PL_S_GHOLE
    sta plzIdx
    lda PL_S_GHOLE+1
    sta plzIdx+1
    jsr plPutCell
    jsr plIdxInc                 // its tail: the hole the next node fills
    lda plzIdx
    sta PL_S_GHOLE
    lda plzIdx+1
    sta PL_S_GHOLE+1
    lda PL_S_CPYSRC              // on to the source's tail
    sta plzIdx
    lda PL_S_CPYSRC+1
    sta plzIdx+1
    jsr plIdxInc
    jsr plIdxInc
    jsr plGetCell
    jmp pdglNext
pdglEnd:
    lda plzV
    cmp #ATM_NIL
    bne pdglBad
    lda PL_S_GHOLE               // [] closes it: the last tail is S
    sta plzIdx
    lda PL_S_GHOLE+1
    sta plzIdx+1
    jsr pdgPutOut
    lda PL_S_GROOT               // S0 = the list
    sta plzV
    lda PL_S_GROOT+1
    sta plzV+1
    lda PL_DG_IN
    sta plzW
    lda PL_DG_IN+1
    sta plzW+1
    lda #ATM_EQ
    jmp plMkOp2
pdglBad:
    :PLERR(PL_E_ARG)
    sec
pdglRet:
    rts

// ==========================================
//  the prolog.fnt switch: pfFont, plFontAssert, plFontRestore
//  The machine's font is a three-byte kernel record (FONT_REC_LO..HI) naming a file
//  in the REU filesystem; the blitter reads the glyphs from there. The interpreter
//  writes those three bytes and nothing else: no font file is ever written.
//  pfFont (run once at start): resolve prolog.fnt, check it is a
//    2 KB font, save the record in place (or gordon.fnt's when the record is already
//    ours -- a killed session), install ours under sei; or say it is missing.
//  plFontAssert: at every prompt, put our record back if it is not ours (the console
//    calls it through overlay S).
//  plFontRestore: at exit, write the saved record back under sei.
// ==========================================
//  plFontSame -- Z=1 when the live record is plFonto's (PL_S_FONTOUR)
plFontSame:
    lda FONT_REC_LO
    cmp PL_S_FONTOUR
    bne plFsDiff
    lda FONT_REC_MID
    cmp PL_S_FONTOUR+1
    bne plFsDiff
    lda FONT_REC_HI
    cmp PL_S_FONTOUR+2
plFsDiff:
    rts

//  plFontInstall -- our three bytes into the record, under sei
plFontInstall:
    php
    sei
    lda PL_S_FONTOUR
    sta FONT_REC_LO
    lda PL_S_FONTOUR+1
    sta FONT_REC_MID
    lda PL_S_FONTOUR+2
    sta FONT_REC_HI
    plp
    rts

//  plFontAssert -- at the prompt: put our record back if it is not ours
plFontAssert:
    lda PL_S_FONTON
    beq plFaDone
    jsr plFontSame
    beq plFaDone
    jmp plFontInstall
plFaDone:
    rts

//  plFontRestore -- the saved record back into the kernel, under sei
plFontRestore:
    lda PL_S_FONTON
    beq plFrDone
    php
    sei
    lda PL_S_FONTREST
    sta FONT_REC_LO
    lda PL_S_FONTREST+1
    sta FONT_REC_MID
    lda PL_S_FONTREST+2
    sta FONT_REC_HI
    plp
plFrDone:
    rts

// ==========================================
//  pfFont -- prolog.fnt installed at start (the record only); a missing or short one is
//  said, and nothing switches
// ==========================================
pfFont:
    lda #<pfFontName
    sta kArg
    lda #>pfFontName
    sta kArg+1
    jsr kReuFindFile
    bcs pffMiss
    lda reuFsRemain+1
    cmp #8                      // >= 2048 bytes (a 2 KB font)?
    bcc pffMiss
    lda reuFsPtr                // our three bytes
    sta PL_S_FONTOUR
    lda reuFsPtr+1
    sta PL_S_FONTOUR+1
    lda reuFsPtr+2
    sta PL_S_FONTOUR+2
    lda FONT_REC_LO             // the restore target: what is in place now
    sta PL_S_FONTREST
    lda FONT_REC_MID
    sta PL_S_FONTREST+1
    lda FONT_REC_HI
    sta PL_S_FONTREST+2
    jsr plFontSame
    bne pffKeep                // someone else's font: that is what we restore
    lda #<pfGordonName          // ours already (a kill): restore gordon.fnt instead
    sta kArg
    lda #>pfGordonName
    sta kArg+1
    jsr kReuFindFile
    bcs pffMiss
    lda reuFsPtr
    sta PL_S_FONTREST
    lda reuFsPtr+1
    sta PL_S_FONTREST+1
    lda reuFsPtr+2
    sta PL_S_FONTREST+2
pffKeep:
    jsr plFontInstall
    lda #1
    sta PL_S_FONTON
    clc
    rts
pffMiss:
    :PLPTR(kPtr, pfFontMiss)     // it is said, and the font stays
    jsr kPrintString
    jmp kNewline

pfFontName:
    .text "prolog.fnt"
    .byte 0
pfGordonName:
    .text "gordon.fnt"
    .byte 0
pfFontMiss:
    .text "? no prolog.fnt"
    .byte 0
