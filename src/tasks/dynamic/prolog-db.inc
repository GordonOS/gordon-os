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
//  of its argument, so the stored clause shares no variable with the caller; clause/2
//  and retract/1 match a fresh copy of each stored clause, so neither binds the store.
//  A copy that runs out of room is an error (PL_S_ERR), never a quiet no-match: the
//  walks over a clause list stop at it.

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
//  plDbArg -- an argument of a '.'/2 clause list node
//  In:  plzW = the node's value (a STR), A = the offset (1 = the clause, 2 = the tail)
//  Out: C=0: plzV = the value; C=1: not a node
//  Clobbers: A, Y, plzV, plzIdx, plzPtr, plzTmp, plzTmp2
// ==========================================
plDbArg:
    sta plzTmp
    lda plzW+1
    and #>TAG_MASK
    cmp #>TAG_STR
    bne pdaBad
    lda plzW                     // the node's header cell: the STR's payload
    sta plzIdx
    lda plzW+1
    and #>PAY_MASK
    sta plzIdx+1
    lda plzTmp
    clc
    adc plzIdx
    sta plzIdx
    bcc pdaGo
    inc plzIdx+1
pdaGo:
    jsr plGetCell
    clc
    rts
pdaBad:
    sec
    rts

// ==========================================
//  plDbNil -- C=1 when plzV ends a clause list: the atom [] or the empty 0
//  Clobbers: A
// ==========================================
plDbNil:
    lda plzV
    ora plzV+1
    beq pdnYes                   // 0: an empty list
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_ATM
    bne pdnNo
    lda plzV
    cmp #ATM_NIL
    bne pdnNo
pdnYes:
    sec
    rts
pdnNo:
    clc
    rts

// ==========================================
//  plDbFirst / plDbNextNode / plDbUnlinkNode -- walking a clause list
//  plDbFirst:     plzPtr = the record -> C=0: PL_S_DBREC and PL_S_DBCUR (the first
//                 node); C=1: the predicate has no clauses
//  plDbNextNode:  PL_S_DBCUR = a node -> C=0: the next node; C=1: the end ([])
//  plDbUnlinkNode: writes PL_S_DBCUR's tail into the link that points at the node --
//                 PL_S_DBPREV (a tail cell's index) or the record's head (0) -- and
//                 stores 0 when the tail was the atom [] (an empty list)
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
    lda PL_S_DBCUR
    ora PL_S_DBCUR+1
    beq pdbEmpty
    lda PL_S_DBCUR+1
    and #>TAG_MASK
    cmp #>TAG_STR
    bne pdbEmpty                 // not a node: the list is empty
    clc
    rts
pdbEmpty:
    sec
    rts

plDbNextNode:
    lda PL_S_DBCUR
    sta plzW
    lda PL_S_DBCUR+1
    sta plzW+1
    lda #2
    jsr plDbArg                  // plzV = the tail
    bcs pdnEnd                   // not a node: the end
    lda plzV
    sta PL_S_DBCUR
    lda plzV+1
    sta PL_S_DBCUR+1
    jmp plDbNil                  // C=1: the atom [] ends the list
pdnEnd:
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
plDbAssert:
    lda #0
    sta PL_S_DBATEND
    jmp plDbAssertGo

plDbAsserta:
    lda #1
    sta PL_S_DBATEND

plDbAssertGo:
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
    lda PL_S_DBCL                // the stored clause is a copy: fresh variables
    sta plzV
    lda PL_S_DBCL+1
    sta plzV+1
    jsr plCopyValue
    :PLBCS(pdaErr)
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
//  plDbSetup -- the record and the first clause node of the query in plzV
//  In:  plzV = the query term: (Head :- Body) or Head
//  Out: C=0: PL_S_DBHEAD and PL_S_DBBODY2 are the split's head and body,
//       PL_S_DBISRULE = 1 when the query was a rule, PL_S_DBREC is the record and
//       PL_S_DBCUR its first node, PL_S_DBPREV = 0 (the node is the record's head);
//       C=1: not callable, no such predicate, or no clauses
//  Clobbers: A, X, Y, plzV, plzW, plzIdx, plzPtr, plzTmp, plzTmp2, plzTmpW
// ==========================================
plDbSetup:
    lda #0                       // the first node is linked by the record's head
    sta PL_S_DBPREV
    sta PL_S_DBPREV+1
    jsr plDbTermKey
    bcs pdtNo
    jsr plDbLookup
    bcs pdtNo
    jmp plDbFirst
pdtNo:
    sec
    rts

// ==========================================
//  plDbMatch -- rename the stored clause at PL_S_DBCUR and unify it with the query
//  In:  PL_S_DBHEAD = the head the query asked for, PL_S_DBBODY2 = its body,
//       PL_S_DBMODE = 1: the body must unify too; 0: the head alone
//  Out: C=0: matched -- the bindings are on the trail and PL_S_DBMARK is the mark they
//            started at; C=1: no match, the trail is where it was
//  A renaming that runs out of room fails with PL_S_ERR set: the caller's walk stops.
//  Clobbers: A, X, Y, plzV, plzW, plzIdx, plzPtr, plzTmp, plzTmp2, plzTmpW
// ==========================================
plDbMatch:
    lda PL_S_DBCUR
    sta plzW
    lda PL_S_DBCUR+1
    sta plzW+1
    lda #1
    jsr plDbArg                  // plzV = the stored clause term
    :PLBCS(pdmNo)
    jsr plCopyValue              // plzV = the renamed copy (a GC root)
    :PLBCS(pdmNo)
    lda plzV
    sta PL_S_DBCOPY
    lda plzV+1
    sta PL_S_DBCOPY+1
    jsr plDbSplit                // plzW = the head copy, plzV = the body copy
    lda plzW
    sta PL_S_DBB2
    lda plzW+1
    sta PL_S_DBB2+1
    lda plzV
    sta PL_S_CPYVAL
    lda plzV+1
    sta PL_S_CPYVAL+1
    jsr plTrailSave              // the mark the pair is undone to
    lda plzV
    sta PL_S_DBMARK
    lda plzV+1
    sta PL_S_DBMARK+1
    lda PL_S_DBB2                // the head
    sta plzV
    lda PL_S_DBB2+1
    sta plzV+1
    lda PL_S_DBHEAD
    sta plzW
    lda PL_S_DBHEAD+1
    sta plzW+1
    jsr plUnify
    bcs pdmUndo
    lda PL_S_DBMODE
    beq pdmYes                   // a head argument matches on the head alone
pdmBody:
    lda PL_S_CPYVAL              // the body
    sta plzV
    lda PL_S_CPYVAL+1
    sta plzV+1
    lda PL_S_DBBODY2
    sta plzW
    lda PL_S_DBBODY2+1
    sta plzW+1
    jsr plUnify
    bcc pdmYes
pdmUndo:
    lda PL_S_DBMARK
    sta plzV
    lda PL_S_DBMARK+1
    sta plzV+1
    jsr plTrailUndo
pdmNo:
    sec
    rts
pdmYes:
    clc
    rts

// ==========================================
//  plDbClause -- clause(Head, Body): one clause of the head's predicate
//  In:  plzV = the head to match, plzW = the body to match
//  Out: C=0: a clause matched -- the bindings are on the trail; C=1: none
//  This answers the first match; the choice point over the rest is the solver's (S6).
//  Clobbers: A, X, Y, plzV, plzW, plzIdx, plzPtr, plzTmp, plzTmp2, plzTmpW
// ==========================================
plDbClause:
    lda #0
    sta PL_S_ERR
    lda plzW                     // the caller's body, over the setup
    sta PL_S_DBCL
    lda plzW+1
    sta PL_S_DBCL+1
    jsr plDbSetup
    bcs pdcNo
    lda PL_S_DBCL
    sta PL_S_DBBODY2
    lda PL_S_DBCL+1
    sta PL_S_DBBODY2+1
    lda #1
    sta PL_S_DBMODE
pdcLoop:
    jsr plDbMatch
    bcc pdcYes
    lda PL_S_ERR
    bne pdcNo
    jsr plDbNextNode
    bcc pdcLoop
pdcNo:
    sec
    rts
pdcYes:
    clc
    rts

// ==========================================
//  plDbRetract -- retract(Clause): remove the first clause that unifies with it
//  In:  plzV = the argument: (Head :- Body) or Head
//  Out: C=0: removed, and the bindings are on the trail; C=1: no clause matched
//  A Head that is not (Head :- Body) is (Head :- true), as standard Prolog has it: it
//  removes a fact, never a rule.
//  Clobbers: A, X, Y, plzV, plzW, plzIdx, plzPtr, plzTmp, plzTmp2, plzTmpW
// ==========================================
plDbRetract:
    lda #0
    sta PL_S_ERR
    jsr plDbSetup
    bcs pdrNo
    lda #1                       // the body too: retract(Head) is retract((Head :- true))
    sta PL_S_DBMODE
pdrLoop:
    jsr plDbMatch
    bcs pdrNext
    jsr plDbUnlinkNode
    clc
    rts
pdrNext:
    lda PL_S_ERR
    bne pdrNo
    jsr plDbAdvance
    bcc pdrLoop
pdrNo:
    sec
    rts

// ==========================================
//  plDbRetractAll -- retractall(Head): remove every clause whose head unifies with it
//  The argument's variables are not bound: every candidate's bindings are undone.
//  In:  plzV = a head (or a clause: its head is used)
//  Out: C=0: done, also when the predicate does not exist; C=1: not callable
//  Clobbers: A, X, Y, plzV, plzW, plzIdx, plzPtr, plzTmp, plzTmp2, plzTmpW
// ==========================================
plDbRetractAll:
    lda #0
    sta PL_S_ERR
    jsr plDbTermKey
    bcs pdxNo
    jsr plDbLookup
    bcs pdxOk                    // no such predicate: nothing to remove
    jsr plDbFirst
    bcs pdxOk
    lda #0
    sta PL_S_DBPREV
    sta PL_S_DBPREV+1
    lda #0                       // the head alone: retractall(Head) takes rules too
    sta PL_S_DBMODE
pdxLoop:
    jsr plDbMatch
    bcs pdxNext
    lda PL_S_DBMARK              // retractall binds nothing
    sta plzV
    lda PL_S_DBMARK+1
    sta plzV+1
    jsr plTrailUndo
    jsr plDbUnlinkNode           // the node is gone; the same link now leads to its tail
    jsr plDbNextNode
    bcc pdxLoop
    clc
    rts
pdxNext:
    lda PL_S_ERR
    bne pdxNo
    jsr plDbAdvance
    bcc pdxLoop
pdxOk:
    clc
    rts
pdxNo:
    sec
    rts

// ==========================================
//  plDbAbolish -- abolish(Head): drop the predicate and its clause list
//  In:  plzV = a head (or a clause: its head is used)
//  Out: C=0: gone; C=1: no such predicate, or not callable
//  The record leaves its bucket chain and its key becomes $FF, so plDbCreate can take
//  it for any predicate. The clause cells are left to the collector (S10).
//  Clobbers: A, X, Y, plzV, plzW, plzIdx, plzPtr, plzTmp, plzTmp2, plzTmpW
// ==========================================
plDbAbolish:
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

// ==========================================
//  plDbCount -- how many clauses a predicate has
//  In:  plzV = a head (or a clause)
//  Out: C=0: PL_S_DBN = the count; C=1: no such predicate or not callable
//  Clobbers: A, X, Y, plzV, plzW, plzIdx, plzPtr, plzTmp, plzTmp2, plzTmpW
// ==========================================
plDbCount:
    lda #0
    sta PL_S_DBN
    sta PL_S_DBN+1
    jsr plDbTermKey
    bcs pdcnNo
    jsr plDbLookup
    bcs pdcnNo
    jsr plDbFirst
    bcs pdcnOk
pdcnLoop:
    inc PL_S_DBN
    bne pdcnStep
    inc PL_S_DBN+1
pdcnStep:
    jsr plDbNextNode
    bcc pdcnLoop
pdcnOk:
    clc
    rts
pdcnNo:
    sec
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
