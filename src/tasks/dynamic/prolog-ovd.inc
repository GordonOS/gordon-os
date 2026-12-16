// ==========================================
//  prolog-ovd.inc -- overlay D: the database's maintenance
// ==========================================
//  Assembled at the window (tools/tasks.json "overlays"). One entry, plOvDEntry, with
//  the function in A (PL_OD_*), reached through the resident stubs plDbAssert,
//  plDbAsserta, plDbAbolish and plDbUnlinkFind: storing a clause, dropping a predicate,
//  and taking out the clause retract/1 matched. The lookups, the clause walk and the
//  renamer stay resident -- the solver uses them on every call.

// ==========================================
//  plOvDEntry -- the overlay's entry: function A (PL_OD_*)
// ==========================================
plOvDEntry:
    asl
    tax
    lda plOvDTab+1,x
    pha
    lda plOvDTab,x
    pha
    rts
plOvDTab:
    .word plDbAssertOv-1, plDbAssertaOv-1, plDbAbolishOv-1, plDbUnlinkFindOv-1

// ==========================================
//  plDbCreate -- the record of (atom, arity), adding it when it is new
//  In:  A = the atom id, X = the arity
//  Out: C=0: plzPtr = the record's address (a new one has no clauses);
//       C=1: the table is full
//  Clobbers: A, X, Y, plzPtr, plzTmp, plzTmp2, plzTmpW, PL_S_DBATOM/DBARITY
// ==========================================
plDbCreate:
    sta PL_S_DBATOM
    stx PL_S_DBARITY
    jsr plDbLookup
    :PLBCC(pdcRet)                   // an existing record
    //  the first record whose key is $FF
    lda #<PL_DB_REC_OFF
    sta plzTmpW
    lda #>PL_DB_REC_OFF
    sta plzTmpW+1
pdcScan:
    lda plzTmpW                  // the records end where the block ends
    cmp #<PL_DB_FILL
    bne pdcTry
    lda plzTmpW+1
    cmp #>PL_DB_FILL
    :PLBEQ(pdcFull)
pdcTry:
    jsr plDbRecAddr              // plzPtr = the record
    ldy #PL_DR_KEY
    lda (plzPtr),y
    cmp #$ff
    beq pdcTake
    lda plzTmpW
    clc
    adc #PL_DB_REC_SIZE
    sta plzTmpW
    bcc pdcScan
    inc plzTmpW+1
    jmp pdcScan
pdcTake:
    ldy #PL_DR_KEY
    lda PL_S_DBATOM
    sta (plzPtr),y
    iny
    lda PL_S_DBARITY
    sta (plzPtr),y
    ldy #PL_DR_CLAUSES           // no clauses yet
    lda #0
    sta (plzPtr),y
    iny
    sta (plzPtr),y
    lda plzPtr
    sta PL_S_DBREC
    lda plzPtr+1
    sta PL_S_DBREC+1
    //  link the record at the head of its bucket
    lda PL_S_DBATOM
    ldx PL_S_DBARITY
    jsr plDbHash
    jsr plDbBktAddr              // plzPtr = the bucket head
    ldy #0
    lda (plzPtr),y
    sta PL_S_DBB2
    iny
    lda (plzPtr),y
    sta PL_S_DBB2+1              // the old head
    lda plzTmpW
    ldy #0
    sta (plzPtr),y
    lda plzTmpW+1
    iny
    sta (plzPtr),y               // the bucket head is this record
    lda PL_S_DBREC
    sta plzPtr
    lda PL_S_DBREC+1
    sta plzPtr+1
    ldy #PL_DR_NEXT
    lda PL_S_DBB2
    sta (plzPtr),y
    lda PL_S_DBB2+1
    iny
    sta (plzPtr),y               // this record's next is the old head
    clc
pdcRet:
    rts
pdcFull:
    :PLERR(PL_E_DB)
    sec
    rts

plDbUnlinkNode:
    jsr plDbRecPtr               // the last node going: its predecessor is the last
    ldy #PL_DR_LAST
    lda (plzPtr),y
    cmp PL_S_DBCUR
    bne pduLink
    iny
    lda (plzPtr),y
    cmp PL_S_DBCUR+1
    bne pduLink
    lda PL_S_DBPREV
    ora PL_S_DBPREV+1
    beq pduLink                  // it was the only one: the list is empty
    lda PL_S_DBPREV              // the predecessor: its tail cell - 2, as a STR
    sec
    sbc #2
    dey
    sta (plzPtr),y
    lda PL_S_DBPREV+1
    sbc #0
    ora #>TAG_STR
    iny
    sta (plzPtr),y
pduLink:
    lda PL_S_DBCUR
    sta plzW
    lda PL_S_DBCUR+1
    sta plzW+1
    lda #2
    jsr plDbArg                  // plzV = the node's tail (the one that takes its place)
    bcs pduEnd
    jsr plDbNil
    bcc pduHave
    lda #0                       // the tail was []: the list is now empty
    sta plzV
    sta plzV+1
pduHave:
    lda PL_S_DBPREV
    ora PL_S_DBPREV+1
    bne pduCell
    lda PL_S_DBREC
    sta plzPtr
    lda PL_S_DBREC+1
    sta plzPtr+1
    ldy #PL_DR_CLAUSES
    lda plzV
    sta (plzPtr),y
    iny
    lda plzV+1
    sta (plzPtr),y
    rts
pduCell:
    lda PL_S_DBPREV
    sta plzIdx
    lda PL_S_DBPREV+1
    sta plzIdx+1
    jmp plPutCell
pduEnd:
    rts

//  plDbAdvance -- step over a non-matching node: its tail cell becomes the link
//  Out: C=0: PL_S_DBCUR = the next node; C=1: the end of the list
//  Clobbers: A, Y, plzV, plzIdx, plzPtr, plzTmp, plzTmp2, plzW
plDbAdvance:
    lda PL_S_DBCUR               // the tail cell's index: the node's base + 2
    sta plzIdx
    lda PL_S_DBCUR+1
    and #>PAY_MASK
    sta plzIdx+1
    jsr plIdxInc
    jsr plIdxInc
    lda plzIdx
    sta PL_S_DBPREV
    lda plzIdx+1
    sta PL_S_DBPREV+1
    jmp plDbNextNode

// ==========================================
//  plDbTermKey -- a query term split into head and body, and the head's key
//  In:  plzV = the argument: (Head :- Body) or Head
//  Out: C=0: A = the head's atom id, X = its arity; PL_S_DBHEAD = the head,
//       PL_S_DBBODY2 = the body, PL_S_DBISRULE = 1 when it was a rule;
//       C=1: the head is not callable
//  Clobbers: A, X, Y, plzV, plzW, plzIdx, plzPtr, plzTmp, plzTmp2
// ==========================================
plDbTermKey:
    jsr plDbSplit                // plzW = the head, plzV = the body
    lda plzW
    sta PL_S_DBHEAD
    lda plzW+1
    sta PL_S_DBHEAD+1
    lda plzV
    sta PL_S_DBBODY2
    lda plzV+1
    sta PL_S_DBBODY2+1
    lda PL_S_DBHEAD
    sta plzV
    lda PL_S_DBHEAD+1
    sta plzV+1
    jmp plDbKey

// ==========================================
//  plDbAssert / plDbAsserta -- assertz and asserta
//  In:  plzV = the clause term: (Head :- Body) or Head
//  Out: C=0: asserted; C=1: not a clause, out of memory, or the table is full
//  Clobbers: A, X, Y, plzV, plzIdx, plzPtr, plzTmp, plzTmp2, plzTmpW
// ==========================================
plDbAssertOv:
    lda #0
    sta PL_S_DBATEND
    jmp plDbAssertGo

plDbAssertaOv:
    lda #1
    sta PL_S_DBATEND

plDbAssertGo:
    lda PL_S_DBRAW               // the user's clause changes the database a save keeps
    bne pdaClean                 // (the prelude's and a loaded file's do not)
    jsr pdDirty
pdaClean:
    lda plzV                     // the clause term, over the key's checks
    sta PL_S_DBCL
    lda plzV+1
    sta PL_S_DBCL+1
    jsr plDbTermKey              // A = the head's atom, X = its arity
    :PLBCS(pdaErr)
    jsr plDbCreate               // C=0: plzPtr = the record
    :PLBCS(pdaErr)
    lda plzPtr
    sta PL_S_DBREC
    lda plzPtr+1
    sta PL_S_DBREC+1
    ldy #PL_DR_ARITY             // the prelude's predicates are the library's: marked,
    lda (plzPtr),y               // and the first clause the user asserts for one
    ldx PL_S_DBRAW               // replaces them (as a user's definition overrides a
    beq pdaUser                  // library predicate's); a load marks the predicates it
    ora #PL_DR_LIB               // has not reached, and the file's first clause for one
    sta (plzPtr),y               // replaces it the same way
    bne pdaLibOk                 // always
pdaUser:
    tax
    and #PL_DR_LIB | PL_DR_OLD
    beq pdaLibOk
    txa
    and #<~(PL_DR_LIB | PL_DR_OLD)
    sta (plzPtr),y
    lda #0                       // the old clauses go
    ldy #PL_DR_CLAUSES
    sta (plzPtr),y
    iny
    sta (plzPtr),y
pdaLibOk:
    lda PL_S_DBCL                // the stored clause is a copy: fresh variables (the
    sta plzV                     // prelude's own terms share nothing: they are stored
    lda PL_S_DBCL+1              // as they are)
    sta plzV+1
    lda PL_S_DBRAW
    bne pdaRaw
    jsr plCopyValue
    :PLBCS(pdaErr)
pdaRaw:
    lda plzV
    sta PL_S_DBCL
    lda plzV+1
    sta PL_S_DBCL+1
    lda PL_S_DBREC               // the record again (the copy used plzPtr)
    sta plzPtr
    lda PL_S_DBREC+1
    sta plzPtr+1
    //  the rest of the new node: asserta -> the record's list; assertz -> []
    lda PL_S_DBATEND
    beq pdaRestNil
    ldy #PL_DR_CLAUSES
    lda (plzPtr),y
    sta PL_S_DBREST
    iny
    lda (plzPtr),y
    sta PL_S_DBREST+1
    lda PL_S_DBREST
    ora PL_S_DBREST+1
    bne pdaNode
pdaRestNil:
    lda #ATM_NIL
    jsr plMkAtom
    lda plzV
    sta PL_S_DBREST
    lda plzV+1
    sta PL_S_DBREST+1
pdaNode:
    lda #ATM_DOT            // the node: '.'(Clause, Rest)
    ldx #2
    jsr plMkComp                 // C=0: plzV = the node's STR, plzIdx = its header cell
    :PLBCS(pdaErr)
    lda plzV
    sta PL_S_DBNODE
    lda plzV+1
    sta PL_S_DBNODE+1
    jsr plIdxInc
    lda PL_S_DBCL
    sta plzV
    lda PL_S_DBCL+1
    sta plzV+1
    jsr plPutCell                // arg 1: the clause term
    jsr plIdxInc
    lda PL_S_DBREST
    sta plzV
    lda PL_S_DBREST+1
    sta plzV+1
    jsr plPutCell                // arg 2: the rest
    inc PL_S_GCGEN               // no backtracking resets the heap below it (4.4)
    lda plzHeapTop               // the stored clause is kept: no reset goes below it
    sta PL_S_HEAPKEEP
    lda plzHeapTop+1
    sta PL_S_HEAPKEEP+1
    lda PL_S_DBATEND
    bne pdaHead
    jsr plDbLinkTail
    clc
    rts
pdaHead:
    jsr plDbRecPtr
    ldy #PL_DR_CLAUSES
    lda PL_S_DBNODE
    sta (plzPtr),y
    iny
    lda PL_S_DBNODE+1
    sta (plzPtr),y
    lda PL_S_DBREST+1            // the list was empty (its rest is []): last too
    cmp #>TAG_ATM
    bne pdaDone
    jsr pdlLast
pdaDone:
    clc
    rts
pdaErr:
    sec
    rts

//  plDbLinkTail -- append the node (PL_S_DBNODE) to the end of the record's list
//  The record keeps its last node (PL_DR_LAST), so this is one cell write, never a walk.
//  In:  PL_S_DBREC = the record, PL_S_DBNODE = the new node
//  Clobbers: A, Y, plzV, plzIdx, plzPtr
plDbLinkTail:
    jsr plDbRecPtr
    ldy #PL_DR_CLAUSES
    lda (plzPtr),y
    iny
    ora (plzPtr),y
    bne pdlAppend
    ldy #PL_DR_CLAUSES           // an empty list: the record's head is the node
    lda PL_S_DBNODE
    sta (plzPtr),y
    iny
    lda PL_S_DBNODE+1
    sta (plzPtr),y
    jmp pdlLast
pdlAppend:
    ldy #PL_DR_LAST              // the last node's tail cell (its base + 2) is the node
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
    jsr plDbRecPtr
pdlLast:
    ldy #PL_DR_LAST              // and it is the last node now
    lda PL_S_DBNODE
    sta (plzPtr),y
    iny
    lda PL_S_DBNODE+1
    sta (plzPtr),y
    rts

//  plDbRecPtr -- plzPtr = PL_S_DBREC
plDbRecPtr:
    lda PL_S_DBREC
    sta plzPtr
    lda PL_S_DBREC+1
    sta plzPtr+1
    rts

// ==========================================
//  plDbAbolish -- abolish(Head): drop the predicate and its clause list
//  In:  plzV = a head (or a clause: its head is used)
//  Out: C=0: gone; C=1: no such predicate, or not callable
//  The record leaves its bucket chain and its key becomes $FF, so plDbCreate can take
//  it for any predicate. The clause cells are left to the collector (S10).
//  Clobbers: A, X, Y, plzV, plzW, plzIdx, plzPtr, plzTmp, plzTmp2, plzTmpW
// ==========================================
plDbAbolishOv:
    jsr pdDirty
    jsr plDbTermKey
    bcs pdbAbNo
    jsr plDbLookup               // plzTmpW = the record's offset, plzPtr its address
    bcs pdbAbNo
    ldy #PL_DR_NEXT              // what follows it in the chain
    lda (plzPtr),y
    sta PL_S_DBB2
    iny
    lda (plzPtr),y
    sta PL_S_DBB2+1
    ldy #PL_DR_KEY               // free
    lda #$ff
    sta (plzPtr),y
    lda PL_S_DBATOM              // the link that names it: the bucket head, or a next
    ldx PL_S_DBARITY
    jsr plDbHash
    jsr plDbBktAddr              // plzPtr = the bucket head
pdbAbWalk:
    ldy #0
    lda (plzPtr),y
    cmp plzTmpW
    bne pdbAbNext
    iny
    lda (plzPtr),y
    cmp plzTmpW+1
    beq pdbAbFound
pdbAbNext:
    ldy #0                       // the next record's next field is the link to try
    lda (plzPtr),y
    sta plzIdx
    iny
    lda (plzPtr),y
    sta plzIdx+1
    jsr plDbAddr
    lda plzPtr
    clc
    adc #PL_DR_NEXT
    sta plzPtr
    bcc pdbAbWalk
    inc plzPtr+1
    jmp pdbAbWalk
pdbAbFound:
    ldy #0                       // the link skips the record
    lda PL_S_DBB2
    sta (plzPtr),y
    iny
    lda PL_S_DBB2+1
    sta (plzPtr),y
    clc
    rts
pdbAbNo:
    sec
    rts

//  plDbUnlinkFind -- retract/1's clause (node PL_S_DBNODE of the predicate of
//  PL_S_CALLT) leaves its list; a node another retract took already is left alone
plDbUnlinkFindOv:
    jsr pdDirty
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

//  pdDirty -- the database differs from what was saved or loaded
pdDirty:
    lda #1
    sta PL_S_DIRTY
    rts
