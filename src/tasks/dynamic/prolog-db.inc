// ==========================================
//  prolog-db.inc -- the clause database
// ==========================================
//  The database is its own kMalloc block (PL_DB_PAGES pages): PL_DB_BUCKETS bucket
//  heads of 2 bytes, then PL_DB_RECS predicate records of 8 bytes (prolog-data.inc's
//  PL_DR_*: the key, the arity, the clause list, the chain link, the list's last node).
//  A bucket chains the records that hash to it; a record's key is its functor's atom id
//  and arity, and its clause list is a heap cons chain:
//
//      '.'(Clause, '.'(Clause, ... '[]'))
//
//  where a clause is the term assert was given -- (Head :- Body) or Head. An empty
//  clause list is the offset 0 in the record; the end of a non-empty one is the atom
//  '[]', so the chain is an ordinary term the collector can mark (S10).
//
//  The database is never trailed: an assert, a retract and an abolish stay done when
//  a query backtracks. Clause lists are roots (4.5 of docs/plans/prolog.md), and the
//  only root the routines here rely on is plzDb, the block's base.
//
//  The renamer (plCopyValue) gives a term's variables fresh cells. assert stores a copy
//  of its argument, so the stored clause shares no variable with the caller. Matching
//  the stored clauses -- a call, clause/2, retract/1 -- is the solver's clause walk
//  (prolog-solve.inc), which renames each clause it tries; a copy that runs out of room
//  is an error (PL_S_ERR), never a quiet no-match.

// ==========================================
//  plDbAddr / plDbBktAddr / plDbRecAddr -- addresses inside the database block
//  plDbAddr:    plzIdx = a 16-bit offset -> plzPtr = plzDb + the offset
//  plDbBktAddr: A = the bucket index -> plzPtr = the bucket head's address
//  plDbRecAddr: plzTmpW = a record's offset -> plzPtr = the record's address
// ==========================================
plDbAddr:
    lda plzDb
    clc
    adc plzIdx
    sta plzPtr
    lda plzDb+1
    adc plzIdx+1
    sta plzPtr+1
    rts

plDbBktAddr:
    asl                          // 2 bytes a head
    sta plzIdx
    lda #0
    sta plzIdx+1
    jmp plDbAddr

plDbRecAddr:
    lda plzTmpW
    sta plzIdx
    lda plzTmpW+1
    sta plzIdx+1
    jmp plDbAddr

// ==========================================
//  plDbHash -- the bucket of (atom, arity): (atom + 5 x arity) mod the buckets
//  In:  A = the atom id, X = the arity
//  Out: A = the bucket index
//  Clobbers: A, plzTmp, plzTmp2
// ==========================================
plDbHash:
    sta plzTmp
    txa
    asl
    asl                          // 4 x arity
    clc
    adc plzTmp
    sta plzTmp2
    txa
    clc
    adc plzTmp2                  // the atom id + 5 x the arity
    and #(PL_DB_BUCKETS - 1)
    rts

// ==========================================
//  plDbLookup -- the record of (atom, arity)
//  In:  A = the atom id, X = the arity
//  Out: C=0: plzPtr = the record's address; C=1: no such predicate
//  Clobbers: A, X, Y, plzPtr, plzTmp, plzTmp2, plzTmpW, PL_S_DBATOM/DBARITY
// ==========================================
plDbLookup:
    sta PL_S_DBATOM
    stx PL_S_DBARITY
    jsr plDbHash
    jsr plDbBktAddr              // plzPtr = the bucket head
    ldy #0
    lda (plzPtr),y
    sta plzTmpW
    iny
    lda (plzPtr),y
    sta plzTmpW+1
pdlLoop:
    lda plzTmpW
    cmp #$ff
    bne pdlGo
    lda plzTmpW+1
    cmp #$ff
    beq pdlMiss                  // $FFFF: the end of the chain
pdlGo:
    jsr plDbRecAddr              // plzPtr = the record
    ldy #PL_DR_KEY
    lda (plzPtr),y
    cmp PL_S_DBATOM
    bne pdlNext
    ldy #PL_DR_ARITY
    lda (plzPtr),y
    and #<~(PL_DR_LIB | PL_DR_OLD) // the two flags are not part of the key
    cmp PL_S_DBARITY
    beq pdlHit
pdlNext:
    ldy #PL_DR_NEXT
    lda (plzPtr),y
    sta plzTmpW
    iny
    lda (plzPtr),y
    sta plzTmpW+1
    jmp pdlLoop
pdlHit:
    clc
    rts
pdlMiss:
    sec
    rts

// ==========================================
//  plDbKey -- the functor of a head term
//  In:  plzV = the head's value
//  Out: C=0: A = the atom id, X = the arity; C=1: not a callable term (an unbound
//       variable or a number: not a clause)
//  Clobbers: A, X, Y, plzV, plzIdx, plzPtr, plzTmp, plzTmp2
// ==========================================
plDbKey:
    jsr plDeref
    lda plzV+1
    and #>TAG_MASK
    beq pdkBad                   // an unbound variable
    cmp #>TAG_STR
    beq pdkStr
    cmp #>TAG_ATM
    bne pdkBad                   // a number
    lda plzV                     // an atom: arity 0
    ldx #0
    clc
    rts
pdkStr:
    lda plzV
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta plzIdx+1
    jsr plGetCell                // the header word
    jsr plHdrArity
    tax                          // X = the arity
    lda plzV                     // A = the atom id, the header word's low byte
    clc
    rts
pdkBad:
    sec
    rts

// ==========================================
//  plDbSplit -- the head and the body of a clause term
//  In:  plzV = the term: (Head :- Body) or Head
//  Out: plzW = the head's value, plzV = the body's value (the atom true for a fact);
//       PL_S_DBISRULE = 1 when the term was ':-'/2
//  Clobbers: A, Y, plzV, plzW, plzIdx, plzPtr, plzTmp, plzTmp2
// ==========================================
plDbSplit:
    lda plzV                     // the term itself, over the header read
    pha
    lda plzV+1
    pha
    lda #0
    sta PL_S_DBISRULE
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_STR
    bne pdsFact
    lda plzV                     // the header cell's index
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta plzIdx+1
    jsr plGetCell                // plzV = the header word
    jsr plHdrArity
    cmp #2
    bne pdsFact
    lda plzV                     // the functor's atom id
    cmp #ATM_IF
    bne pdsFact
    lda #1
    sta PL_S_DBISRULE
    pla                          // drop the saved term
    pla
    jsr plIdxInc
    jsr plGetCell                // plzV = the head
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    jsr plIdxInc
    jsr plGetCell                // plzV = the body
    clc
    rts
pdsFact:
    pla
    sta plzV+1
    pla
    sta plzV
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #ATM_TRUE
    jsr plMkAtom                 // plzV = the atom true
    clc
    rts

// ==========================================
//  the clauses in prolog.db: the walk, the header, the fetch
//  plDbFirst:    plzPtr = the predicate's record -> C=0: PL_S_DBREC, PL_S_DBCUR = its
//                first clause's offset; C=1: it has no clauses
//  plDbNextNode: PL_S_DBCUR = a clause's offset -> C=0: the next one; C=1: the end
//  plDbHdr:      PL_S_DH = the header of the clause PL_S_DBCUR (plDbHdrAt: plzTmpW's);
//                the header last read is held (PL_S_DHOFF), and overlay D forgets it
//                when it writes one
//  plDbFetch:    plzW = a clause's offset -> C=0: plzV = the clause term, fetched into
//                the heap at its top: its variables are fresh cells, so the fetch is
//                the renaming; C=1: out of memory (PL_S_ERR)
// ==========================================
plDbFirst:
    lda plzPtr
    sta PL_S_DBREC
    lda plzPtr+1
    sta PL_S_DBREC+1
    ldy #PL_DR_CLAUSES
    lda (plzPtr),y
    sta PL_S_DBCUR
    iny
    lda (plzPtr),y
    sta PL_S_DBCUR+1
    ora PL_S_DBCUR
    beq pdbEmpty
    clc
    rts
pdbEmpty:
    sec
    rts

plDbNextNode:
    jsr plDbHdr
    lda PL_S_DH+PL_RH_NEXT
    sta PL_S_DBCUR
    lda PL_S_DH+PL_RH_NEXT+1
    sta PL_S_DBCUR+1
    ora PL_S_DBCUR
    beq pdbEmpty
    clc
    rts

plDbHdr:
    lda PL_S_DBCUR
    sta plzTmpW
    lda PL_S_DBCUR+1
    sta plzTmpW+1
plDbHdrAt:
    lda plzTmpW
    cmp PL_S_DHOFF
    bne pdhRead
    lda plzTmpW+1
    cmp PL_S_DHOFF+1
    beq pdhHave
pdhRead:
    lda plzTmpW
    sta PL_S_DHOFF
    lda plzTmpW+1
    sta PL_S_DHOFF+1
    :PLPTR(kPtr, PL_S_DH)
    lda #PL_RH_SIZE
    ldx #0
//  plDbRead -- A (low), X (high) bytes at the file offset plzTmpW into kPtr
plDbRead:
    sta kArg+6
    stx kArg+7
    sei
    lda PL_S_DBF+2
    clc
    adc plzTmpW
    sta reuFsPtr
    lda PL_S_DBF+3
    adc plzTmpW+1
    sta reuFsPtr+1
    lda PL_S_DBF+4
    adc #0
    sta reuFsPtr+2
    jsr kReuDmaRange
    cli
pdhHave:
    rts

plDbFetch:
    lda plzW
    sta plzTmpW
    lda plzW+1
    sta plzTmpW+1
    jsr plDbHdrAt                // its length
    lda PL_S_DH+PL_RH_LEN        // the bytes: 2 x the cells
    asl
    sta plzTmp
    lda PL_S_DH+PL_RH_LEN+1
    rol
    sta plzTmp2
    lda plzHeapTop               // room: top + bytes < limit
    clc
    adc plzTmp
    sta plzPtr2
    lda plzHeapTop+1
    adc plzTmp2
    sta plzPtr2+1
    lda plzPtr2
    cmp plzHeapLim
    lda plzPtr2+1
    sbc plzHeapLim+1
    bcc pdfRoom
    :PLERR(PL_E_MEM)
    sec
    rts
pdfRoom:
    lda plzHeapTop               // the destination, and its cell index (T)
    sta kPtr
    sta plzPtr
    sec
    sbc plzHeapBase
    sta plzIdx
    lda plzHeapTop+1
    sta kPtr+1
    sta plzPtr+1
    sbc plzHeapBase+1
    lsr
    sta plzIdx+1
    ror plzIdx
    lda plzPtr2                  // the heap's new top
    sta plzHeapTop
    lda plzPtr2+1
    sta plzHeapTop+1
    lda plzW                     // the cells: after the header
    clc
    adc #PL_RH_SIZE
    sta plzTmpW
    lda plzW+1
    adc #0
    sta plzTmpW+1
    lda plzTmp
    ldx plzTmp2
    jsr plDbRead
    lda #0                       // the relocation: cell i of n
    sta PL_S_CPYSRC
    sta PL_S_CPYSRC+1
pdfCell:
    lda PL_S_CPYSRC
    cmp PL_S_DH+PL_RH_LEN
    lda PL_S_CPYSRC+1
    sbc PL_S_DH+PL_RH_LEN+1
    bcs pdfDone
    ldy #1
    lda (plzPtr),y
    cmp #$c0
    bcc pdfTagged
    and #$3f                     // a header: arity << 2, the atom id in the low byte
    asl
    asl
    sta (plzPtr),y
    jmp pdfNext1
pdfTagged:
    and #>TAG_MASK
    beq pdfMove                  // REF
    cmp #>TAG_STR
    beq pdfMove
    cmp #>TAG_LONG
    bne pdfNext1
    dey                          // a LONG whose payload is its own cell: its two words
    lda (plzPtr),y               // follow, raw
    cmp PL_S_CPYSRC
    bne pdfMove
    iny
    lda (plzPtr),y
    and #>PAY_MASK
    cmp PL_S_CPYSRC+1
    bne pdfMove
    jsr pdfAdd
    lda #3
    jmp pdfStep
pdfMove:
    jsr pdfAdd
pdfNext1:
    lda #1
pdfStep:
    pha                          // i and the pointer on by A cells
    clc
    adc PL_S_CPYSRC
    sta PL_S_CPYSRC
    bcc pdfI
    inc PL_S_CPYSRC+1
pdfI:
    pla
    asl
    clc
    adc plzPtr
    sta plzPtr
    bcc pdfCell
    inc plzPtr+1
    jmp pdfCell
pdfDone:
    lda kPtr                     // cell 0 is the clause term
    sta plzPtr
    lda kPtr+1
    sta plzPtr+1
    ldy #0
    lda (plzPtr),y
    sta plzV
    iny
    lda (plzPtr),y
    sta plzV+1
    clc
    rts
//  pdfAdd -- the cell at plzPtr's payload + T (plzIdx): relative to absolute
pdfAdd:
    ldy #0
    lda (plzPtr),y
    clc
    adc plzIdx
    sta (plzPtr),y
    iny
    lda (plzPtr),y
    adc plzIdx+1
    sta (plzPtr),y
    rts

// ==========================================
//  plCopyValue -- copy a term, every variable cell becoming a fresh one
//  In:  plzV = the term's cell value
//  Out: C=0: plzV = the copy (which shares no variable with the original);
//       C=1: PL_S_ERR says why -- out of memory, more than PL_S_CPYVMAX variables, or
//       more than PL_S_CPYWMAX compounds waiting on the work list
//  The walk is iterative: a work list of (source, copy) cell pairs and a map from an
//  original variable's cell to its copy's cell, both in the shared scratch.
//  Clobbers: A, X, Y, plzV, plzIdx, plzPtr, plzTmp, plzTmp2, plzW
// ==========================================
plCopyValue:
    lda #0
    sta PL_S_CPYN                // an empty work list
    sta PL_S_CPYVN               // no variable copied yet
    jsr plCopyOne
    bcs pcvRet
    lda plzV
    sta PL_S_CPYTOP
    lda plzV+1
    sta PL_S_CPYTOP+1
pcvLoop:
    jsr plCopyPop                // C=1: the copy is complete
    bcs pcvDone
    jsr plCopyPair
    bcs pcvRet
    jmp pcvLoop
pcvDone:
    lda PL_S_CPYTOP
    sta plzV
    lda PL_S_CPYTOP+1
    sta plzV+1
    clc
pcvRet:
    rts

//  plCopyOne -- one cell value's copy
//  In:  plzV = the value
//  Out: C=0: plzV = the copy; C=1: out of memory or the work list is full
//  A compound's cells are allocated and the pair is queued; a LONG is three cells and
//  is copied here; a variable is mapped to its fresh cell.
//  Clobbers: A, Y, plzV, plzIdx, plzPtr, plzTmp, plzTmp2
plCopyOne:
    jsr plDeref
    lda plzV+1
    and #>TAG_MASK
    beq pcoVar
    cmp #>TAG_STR
    beq pcoStr
    cmp #>TAG_LONG
    :PLBEQ(pcoLong)
    clc                          // an atom or an INT: it is its own copy
    rts
pcoVar:
    jmp plCopyVar
pcoStr:
    lda plzV
    sta PL_S_CPYSRC
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta PL_S_CPYSRC+1
    sta plzIdx+1
    jsr plGetCell                // the header word
    jsr plHdrArity
    clc
    adc #1                       // the header and its arguments
    jsr plAllocCells             // C=0: plzIdx = the copy's base
    :PLBCS(pcoOom)
    lda plzIdx
    sta PL_S_CPYDST
    lda plzIdx+1
    sta PL_S_CPYDST+1
    jsr plCopyPush               // queue the pair (PL_S_CPYSRC, PL_S_CPYDST)
    :PLBCS(pcoOom)
    lda PL_S_CPYDST
    sta plzIdx
    lda PL_S_CPYDST+1
    sta plzIdx+1
    jsr plMkStr
    clc
    rts
pcoLong:
    lda plzV
    sta PL_S_CPYSRC
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta PL_S_CPYSRC+1
    sta plzIdx+1
    lda #3
    jsr plAllocCells             // C=0: plzIdx = the copy's base
    bcs pcoOom
    lda plzIdx
    sta PL_S_CPYDST
    lda plzIdx+1
    sta PL_S_CPYDST+1
    lda #1
    jsr plCopyWord
    lda #2
    jsr plCopyWord
    lda PL_S_CPYDST              // the LONG cell at the copy's base: TAG_LONG | the base
    sta plzIdx
    sta plzV
    lda PL_S_CPYDST+1
    sta plzIdx+1
    ora #>TAG_LONG
    sta plzV+1
    jsr plPutCell
    clc
    rts
pcoOom:
    sec
    rts

//  plCopyWord -- one value word of a LONG: cell[src + A] -> cell[copy + A]
//  In:  A = the offset (1 or 2), PL_S_CPYSRC = the source base, PL_S_CPYDST = the copy
//  Clobbers: A, Y, plzV, plzIdx, plzPtr, plzW, PL_S_CPYVAL
plCopyWord:
    sta plzTmp
    lda PL_S_CPYSRC
    sta plzW
    lda PL_S_CPYSRC+1
    sta plzW+1
    lda plzTmp
    jsr plCellAt                 // plzIdx = the source cell
    jsr plGetCell                // plzV = the value
    lda plzV
    sta PL_S_CPYVAL
    lda plzV+1
    sta PL_S_CPYVAL+1
    lda PL_S_CPYDST
    sta plzW
    lda PL_S_CPYDST+1
    sta plzW+1
    lda plzTmp
    jsr plCellAt
    lda PL_S_CPYVAL
    sta plzV
    lda PL_S_CPYVAL+1
    sta plzV+1
    jmp plPutCell

//  plCopyPair -- copy one queued pair: the header word, then its arguments
//  In:  plzW = the source base, plzIdx = the copy's base
//  Out: C=0: done, C=1: out of memory
//  Clobbers: A, Y, plzV, plzIdx, plzPtr, plzTmp, plzTmp2, plzW
plCopyPair:
    lda plzW                     // the pair's own bases, safe from plCopyOne
    sta PL_S_CPYP
    lda plzW+1
    sta PL_S_CPYP+1
    lda plzIdx
    sta PL_S_CPYQ
    lda plzIdx+1
    sta PL_S_CPYQ+1
    lda PL_S_CPYP
    sta plzIdx
    lda PL_S_CPYP+1
    sta plzIdx+1
    jsr plGetCell                // plzV = the header word
    jsr plHdrArity
    sta PL_S_CPYAR
    lda PL_S_CPYQ
    sta plzIdx
    lda PL_S_CPYQ+1
    sta plzIdx+1
    jsr plPutCell                // the same header word in the copy
    lda #0
    sta PL_S_CPYI
pcyArg:
    lda PL_S_CPYI
    cmp PL_S_CPYAR
    :PLBCS(pcyDone)
    lda PL_S_CPYP
    sta plzW
    lda PL_S_CPYP+1
    sta plzW+1
    lda PL_S_CPYI
    clc
    adc #1
    jsr plCellAt                 // plzIdx = the source argument cell
    jsr plGetCell                // plzV = the argument's value
    jsr plCopyOne                // plzV = its copy
    bcs pcyOom
    lda plzV
    sta PL_S_CPYVAL
    lda plzV+1
    sta PL_S_CPYVAL+1
    lda PL_S_CPYQ
    sta plzW
    lda PL_S_CPYQ+1
    sta plzW+1
    lda PL_S_CPYI
    clc
    adc #1
    jsr plCellAt                 // plzIdx = the copy's argument cell
    lda PL_S_CPYVAL
    sta plzV
    lda PL_S_CPYVAL+1
    sta plzV+1
    jsr plPutCell
    inc PL_S_CPYI
    jmp pcyArg
pcyDone:
    clc
    rts
pcyOom:
    sec
    rts

//  plCopyVar -- the copy of an unbound variable: one fresh cell per original
//  In:  plzV = the variable's REF value (its cell index in the payload)
//  Out: C=0: plzV = the copy's REF value; C=1: out of memory or the map is full
//  The map is scanned with X, so plCopyPair's argument index (PL_S_CPYI) survives.
//  Clobbers: A, X, Y, plzV, plzIdx, plzPtr, plzTmp2
plCopyVar:
    lda plzV
    sta PL_S_CPYOLD
    lda plzV+1
    and #>PAY_MASK
    sta PL_S_CPYOLD+1
    lda PL_S_CPYVN               // the map's end: 4 bytes an entry
    asl
    asl
    sta plzTmp2
    ldx #0
pcwLook:
    cpx plzTmp2
    bcs pcwNew
    lda PL_S_CPYMAP,x
    cmp PL_S_CPYOLD
    bne pcwNext
    lda PL_S_CPYMAP+1,x
    cmp PL_S_CPYOLD+1
    bne pcwNext
    lda PL_S_CPYMAP+2,x          // mapped already: the same copy
    sta plzIdx
    lda PL_S_CPYMAP+3,x
    sta plzIdx+1
    jmp pcwRef
pcwNext:
    inx
    inx
    inx
    inx
    jmp pcwLook
pcwNew:
    lda PL_S_CPYVN
    cmp #PL_S_CPYVMAX
    bcs pcwMany
    jsr plNewVar                 // plzIdx = a fresh cell holding a REF to itself
    bcs pcwFull
    lda PL_S_CPYVN               // record [old, new] in the map
    asl
    asl
    tax
    lda PL_S_CPYOLD
    sta PL_S_CPYMAP,x
    lda PL_S_CPYOLD+1
    sta PL_S_CPYMAP+1,x
    lda plzIdx
    sta PL_S_CPYMAP+2,x
    lda plzIdx+1
    sta PL_S_CPYMAP+3,x
    inc PL_S_CPYVN
pcwRef:
    jsr plMkRef
    clc
    rts
pcwMany:
    :PLERR(PL_E_VARS)
pcwFull:
    sec
    rts

//  plCopyPush / plCopyPop -- the copy work list: PL_S_CPYWMAX pairs of [src base, copy base]
//  plCopyPush: PL_S_CPYSRC, PL_S_CPYDST; C=1: the list is full
//  plCopyPop:  C=0: plzW = the source base, plzIdx = the copy's base; C=1: empty
//  Clobbers: A, X
plCopyPush:
    lda PL_S_CPYN
    cmp #PL_S_CPYWMAX
    bcs pcpFull
    inc PL_S_CPYN
    asl
    asl
    tax
    lda PL_S_CPYSRC
    sta PL_S_CPYW,x
    lda PL_S_CPYSRC+1
    sta PL_S_CPYW+1,x
    lda PL_S_CPYDST
    sta PL_S_CPYW+2,x
    lda PL_S_CPYDST+1
    sta PL_S_CPYW+3,x
    clc
    rts
pcpFull:
    :PLERR(PL_E_DEEP)
    sec
    rts

plCopyPop:
    lda PL_S_CPYN
    beq pcpoEmpty
    dec PL_S_CPYN
    lda PL_S_CPYN
    asl
    asl
    tax
    lda PL_S_CPYW,x
    sta plzW
    lda PL_S_CPYW+1,x
    sta plzW+1
    lda PL_S_CPYW+2,x
    sta plzIdx
    lda PL_S_CPYW+3,x
    sta plzIdx+1
    clc
    rts
pcpoEmpty:
    sec
    rts
