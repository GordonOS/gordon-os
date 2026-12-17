// ==========================================
//  prolog-ovd.inc -- overlay D: the database's maintenance
// ==========================================
//  Assembled at the window (tools/tasks.json "overlays"). One entry, plOvDEntry, with
//  the function in A, reached through the resident stubs plDbAssert and plDbAsserta:
//  storing a clause (a grammar rule translated first), and through plDbAbolish and
//  plDbUnlinkFind abolish/1 and retract/1's unlink. The clauses are records in
//  prolog.db (prolog-data.inc's PL_RH_*): assert compiles one and appends it, linking
//  it into its predicate's chain (compacting a full file is overlay C's). The walk and
//  the fetch stay resident -- the solver uses them on every call.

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
    lda #0                       // no clauses yet
    ldy #PL_DR_CLAUSES
    sta (plzPtr),y
    iny
    sta (plzPtr),y
    ldy #PL_DR_LAST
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
    jsr pdDcgRule                // a grammar rule (H --> B) is the clause it stands for
    :PLBCS(pdaErr)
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
    ldy #PL_DR_LAST
    sta (plzPtr),y
    iny
    sta (plzPtr),y
pdaLibOk:
    lda plzHeapTop               // the copy: a contiguous run from the heap's top
    sta PL_S_DBSTART
    lda plzHeapTop+1
    sta PL_S_DBSTART+1
    lda PL_S_DBCL
    sta plzV
    lda PL_S_DBCL+1
    sta plzV+1
    jsr plCopyValue
    :PLBCS(pdaErr)
    lda plzV                     // cell 0: the clause term
    sta PL_S_NH+PL_RH_SIZE
    lda plzV+1
    sta PL_S_NH+PL_RH_SIZE+1
    jsr pdKey                    // the head's first argument, before the headers change
    jsr pdMark                   // the headers marked
    :PLBCS(pdaErr)
    jsr pdRel                    // the payloads relative
    lda #0
    sta PL_S_NH+PL_RH_MARK
    jsr pdRoom                   // room at the file's free offset (a compaction if not)
    :PLBCS(pdaErr)
    jsr plDbRecPtr               // the link: the new record is PL_S_DBFREE
    lda PL_S_DBATEND
    beq pdaZ
    ldy #PL_DR_CLAUSES           // asserta: in front of the first
    lda (plzPtr),y
    sta PL_S_NH+PL_RH_NEXT
    lda PL_S_DBFREE
    sta (plzPtr),y
    iny
    lda (plzPtr),y
    sta PL_S_NH+PL_RH_NEXT+1
    lda PL_S_DBFREE+1
    sta (plzPtr),y
    ldy #PL_DR_LAST              // the last too, when it was the only one
    lda (plzPtr),y
    iny
    ora (plzPtr),y
    bne pdaWrite
    beq pdaLast                  // always
pdaZ:
    lda #0                       // assertz: after the last
    sta PL_S_NH+PL_RH_NEXT
    sta PL_S_NH+PL_RH_NEXT+1
    ldy #PL_DR_LAST
    lda (plzPtr),y
    sta plzTmpW
    iny
    lda (plzPtr),y
    sta plzTmpW+1
    ora plzTmpW
    bne pdaAfter
    ldy #PL_DR_CLAUSES           // none yet: it is the first
    lda PL_S_DBFREE
    sta (plzPtr),y
    iny
    lda PL_S_DBFREE+1
    sta (plzPtr),y
    jmp pdaLast
pdaAfter:
    :PLPTR(kPtr, PL_S_DBFREE)    // the last one's next is the new one
    lda #2
    jsr pdWrite
    jsr plDbRecPtr
pdaLast:
    ldy #PL_DR_LAST
    lda PL_S_DBFREE
    sta (plzPtr),y
    iny
    lda PL_S_DBFREE+1
    sta (plzPtr),y
pdaWrite:
    jsr pdBlock                  // its cells: 1 + the copy's bytes / 2
    lsr plzTmp2
    ror plzTmp
    inc plzTmp
    bne *+4
    inc plzTmp2
    lda plzTmp
    sta PL_S_NH+PL_RH_LEN
    lda plzTmp2
    sta PL_S_NH+PL_RH_LEN+1
    lda PL_S_DBFREE              // the header and cell 0
    sta plzTmpW
    lda PL_S_DBFREE+1
    sta plzTmpW+1
    :PLPTR(kPtr, PL_S_NH)
    lda #PL_RH_SIZE + 2
    jsr pdWrite
    jsr pdBlock                  // the cells after it: plzTmp2/plzTmp bytes
    lda plzTmp
    ora plzTmp2
    beq pdaMoved
    lda PL_S_DBFREE
    clc
    adc #PL_RH_SIZE + 2
    sta plzTmpW
    lda PL_S_DBFREE+1
    adc #0
    sta plzTmpW+1
    lda PL_S_DBSTART
    sta kPtr
    lda PL_S_DBSTART+1
    sta kPtr+1
    lda plzTmp
    ldx plzTmp2
    jsr pdWriteAX
pdaMoved:
    jsr pdBlock                  // the free offset on by the record
    lda PL_S_DBFREE
    clc
    adc #PL_RH_SIZE + 2
    sta PL_S_DBFREE
    bcc *+5
    inc PL_S_DBFREE+1
    lda PL_S_DBFREE
    clc
    adc plzTmp
    sta PL_S_DBFREE
    lda PL_S_DBFREE+1
    adc plzTmp2
    sta PL_S_DBFREE+1
    lda PL_S_DBSTART             // the copy is garbage now
    sta plzHeapTop
    lda PL_S_DBSTART+1
    sta plzHeapTop+1
    lda #0                       // a header changed: none is held
    sta PL_S_DHOFF
    sta PL_S_DHOFF+1
    clc
    rts
pdaErr:
    sec
    rts

//  plDbRecPtr -- plzPtr = PL_S_DBREC
plDbRecPtr:
    lda PL_S_DBREC
    sta plzPtr
    lda PL_S_DBREC+1
    sta plzPtr+1
    rts

//  pdBlock -- plzTmp2/plzTmp = the copy's bytes after cell 0: heap top - its start
pdBlock:
    lda plzHeapTop
    sec
    sbc PL_S_DBSTART
    sta plzTmp
    lda plzHeapTop+1
    sbc PL_S_DBSTART+1
    sta plzTmp2
    rts

//  pdWrite / pdWriteAX -- A (or A low, X high) bytes from kPtr to the file at plzTmpW
pdWrite:
    ldx #0
pdWriteAX:
    sta kArg+6
    stx kArg+7
    :PLPTR(kArg, PL_S_DBF)
    lda plzTmpW
    sta kArg+2
    lda plzTmpW+1
    sta kArg+3
    jmp kReuWriteAt

//  pdIdx -- plzIdx = the cell index of the heap address in A (low), X (high)
pdIdx:
    sec
    sbc plzHeapBase
    sta plzIdx
    txa
    sbc plzHeapBase+1
    lsr
    sta plzIdx+1
    ror plzIdx
    rts

// ==========================================
//  pdKey -- the new record's key: its head's first argument (PL_S_NH's KEY, KTAG)
//  In:  PL_S_NH+PL_RH_SIZE = the clause term (in the heap, its headers not yet marked)
// ==========================================
pdKey:
    lda #0
    sta PL_S_NH+PL_RH_KTAG       // no argument: any call fits
    lda PL_S_NH+PL_RH_SIZE
    sta plzV
    lda PL_S_NH+PL_RH_SIZE+1
    sta plzV+1
    jsr plDbSplit                // plzW = the head
    lda plzW+1
    and #>TAG_MASK
    cmp #>TAG_STR
    bne pdkDone
    lda plzW
    sta plzV
    lda plzW+1
    sta plzV+1
    jsr plStrHdr                 // plzIdx = its header cell
    jsr plIdxInc
    jsr plGetCell                // its first argument
    jsr plDeref
    lda plzV+1
    and #>TAG_MASK
    sta PL_S_NH+PL_RH_KTAG
    cmp #>TAG_STR
    bne pdkCell
    jsr plStrHdr                 // a compound: its header word is the key
pdkCell:
    lda plzV
    sta PL_S_NH+PL_RH_KEY
    lda plzV+1
    sta PL_S_NH+PL_RH_KEY+1
pdkDone:
    rts

// ==========================================
//  pdMark -- every compound header of the copy marked ($C0 | arity), walking the term
//  from cell 0 with the stack in PL_S_U; the bitmap says which headers are done (a
//  shared compound is met twice). C=1: the term is too deep for the stack (PL_E_DEEP)
// ==========================================
pdMark:
    lda plzBits                  // the bitmap clear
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
    lda #0
    sta PL_G_SP
    lda PL_S_NH+PL_RH_SIZE
    sta plzV
    lda PL_S_NH+PL_RH_SIZE+1
    sta plzV+1
pdmValue:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_STR
    bne pdmPop
    lda plzV
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta plzIdx+1
    jsr pdBitPos
    ldy #0
    lda (PL_G_BP),y
    and pdBit,x
    bne pdmPop                   // done already
    lda (PL_G_BP),y
    ora pdBit,x
    sta (PL_G_BP),y
    jsr plIdxAddr                // plzPtr = the header
    ldy #1
    lda (plzPtr),y
    lsr
    lsr
    sta PL_G_N
    ora #$c0
    sta (plzPtr),y
    lda PL_G_N                   // its arguments, the last first: argument k is
    beq pdmPop                   // bytes 2k (low) and 2k+1 after the header
    asl
    tay
    iny
pdmArg:
    lda (plzPtr),y
    sta plzV+1
    dey
    lda (plzPtr),y
    sta plzV
    dey
    ldx PL_G_SP
    cpx #PL_G_STKN * 2
    bcs pdmDeep
    sta PL_G_STK,x
    lda plzV+1
    sta PL_G_STK+1,x
    inx
    inx
    stx PL_G_SP
    cpy #2
    bcs pdmArg
pdmPop:
    ldx PL_G_SP
    beq pdmDone
    dex
    dex
    stx PL_G_SP
    lda PL_G_STK,x
    sta plzV
    lda PL_G_STK+1,x
    sta plzV+1
    jmp pdmValue
pdmDone:
    clc
    rts
pdmDeep:
    :PLERR(PL_E_DEEP)
    sec
    rts

// ==========================================
//  pdRel -- the copy's payloads relative to the record's cell 0 (a heap cell at the
//  copy's start is the record's cell 1); cell 0 too
// ==========================================
pdRel:
    lda PL_S_DBSTART             // the copy's first cell index, less 1: what a payload
    ldx PL_S_DBSTART+1           // loses
    jsr pdIdx
    lda plzIdx
    bne *+4
    dec plzIdx+1
    dec plzIdx
    :PLPTR(plzPtr2, PL_S_NH + PL_RH_SIZE)
    jsr pdrCell                  // cell 0
    lda PL_S_DBSTART
    sta plzPtr2
    lda PL_S_DBSTART+1
    sta plzPtr2+1
pdrNext:
    lda plzPtr2
    cmp plzHeapTop
    lda plzPtr2+1
    sbc plzHeapTop+1
    bcs pdrlDone
    jsr pdrCell
    jmp pdrNext
pdrlDone:
    rts
//  pdrCell -- the cell at plzPtr2 made relative; plzPtr2 past it (and past a LONG's
//  two words)
pdrCell:
    ldy #1
    lda (plzPtr2),y
    cmp #$c0
    bcs pdrStep                  // a header
    and #>TAG_MASK
    beq pdrSub
    cmp #>TAG_STR
    beq pdrSub
    cmp #>TAG_LONG
    bne pdrStep
    lda plzPtr2                  // a LONG whose payload is its own cell: its words follow
    ldx plzPtr2+1
    jsr pdIdxW                   // plzTmpW = this cell's index
    ldy #0
    lda (plzPtr2),y
    cmp plzTmpW
    bne pdrSub
    iny
    lda (plzPtr2),y
    and #>PAY_MASK
    cmp plzTmpW+1
    bne pdrSub
    jsr pdrSubGo
    lda #6
    bne pdrOn                    // always
pdrSub:
    jsr pdrSubGo
pdrStep:
    lda #2
pdrOn:
    clc
    adc plzPtr2
    sta plzPtr2
    bcc *+4
    inc plzPtr2+1
    rts
pdrSubGo:
    ldy #0
    lda (plzPtr2),y
    sec
    sbc plzIdx
    sta (plzPtr2),y
    iny
    lda (plzPtr2),y
    sbc plzIdx+1
    sta (plzPtr2),y
    rts
//  pdIdxW -- plzTmpW = the cell index of the heap address in A, X
pdIdxW:
    sec
    sbc plzHeapBase
    sta plzTmpW
    txa
    sbc plzHeapBase+1
    lsr
    sta plzTmpW+1
    ror plzTmpW
    rts

// ==========================================
//  pdRoom -- room in the file for the new record (12 bytes and its cells). C=1: none
//  (PL_E_DBFULL), the copy given back: the resident plDbAssert has overlay C compact
//  the file and asks again
// ==========================================
pdRoom:
    jsr pdFits
    bcc pdrmOk
    lda PL_S_DBSTART
    sta plzHeapTop
    lda PL_S_DBSTART+1
    sta plzHeapTop+1
    :PLERR(PL_E_DBFULL)
    sec
    rts
pdrmOk:
    clc
    rts
//  pdFits -- C=0 when free + 12 + the copy's bytes <= the file's size
pdFits:
    jsr pdBlock
    lda PL_S_DBFREE
    clc
    adc #PL_RH_SIZE + 2
    sta plzTmpW
    lda PL_S_DBFREE+1
    adc #0
    sta plzTmpW+1
    lda plzTmpW
    clc
    adc plzTmp
    sta plzTmpW
    lda plzTmpW+1
    adc plzTmp2
    bcs pdfsNo                   // past 64 KB
    sta plzTmpW+1
    lda PL_S_DBF                 // fits when the size >= the end
    cmp plzTmpW
    lda PL_S_DBF+1
    sbc plzTmpW+1
    bcs pdfsYes
pdfsNo:
    sec
    rts
pdfsYes:
    clc
    rts




//  pdDirty -- the database differs from what was saved or loaded
pdDirty:
    lda #1
    sta PL_S_DIRTY
    rts

//  pdBitPos -- PL_G_BP = the bitmap byte of cell plzIdx, X = its bit's number
pdBitPos:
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
pdBit:
    .byte $01, $02, $04, $08, $10, $20, $40, $80

//  pdDcgRule -- C=1 when plzV is a grammar rule (H --> B): PL_S_ERR = PL_E_DCG, and the
//  resident plDbAssert has overlay S translate it and asks again; C=0 (plzV kept) when
//  it is not
pdDcgRule:
    jsr plDeref
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_STR
    bne pdgdNo
    lda plzV
    pha
    lda plzV+1
    pha
    jsr plStrHdr
    lda plzV
    tay
    lda plzV+1
    tax
    pla
    sta plzV+1
    pla
    sta plzV
    cpy #ATM_DCG
    bne pdgdNo
    cpx #2 << 2
    bne pdgdNo
    :PLERR(PL_E_DCG)
    sec
    rts
pdgdNo:
    clc
    rts

// ==========================================
//  plDbAbolish -- abolish(Head): drop the predicate and its clause list
//  In:  plzV = a head (or a clause: its head is used)
//  Out: C=0: gone; C=1: no such predicate, or not callable
//  The record leaves its bucket chain and its key becomes $FF, so plDbCreate can take
//  it for any predicate. Its clauses' records are dead: a compaction frees them.
//  Clobbers: A, X, Y, plzV, plzW, plzIdx, plzPtr, plzTmp, plzTmp2, plzTmpW
// ==========================================
plDbAbolishOv:
    jsr pcDirty
    jsr pdSlashKey               // Name/Arity names the predicate
    bcc pdbAbKey
    jsr pcTermKey                // else a head (or a clause: its head)
    bcs pdbAbNo
pdbAbKey:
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

//  pdSlashKey -- C=0 when plzV is Name/Arity (an atom, an integer 0..63): A = the atom
//  id, X = the arity; C=1 when it is not
pdSlashKey:
    jsr plDeref
    lda plzV                     // the term, kept for a caller whose term is a head
    sta PL_S_VROOT
    lda plzV+1
    sta PL_S_VROOT+1
    jsr pdskTry
    bcc pdskDone
    lda PL_S_VROOT
    sta plzV
    lda PL_S_VROOT+1
    sta plzV+1
    sec
pdskDone:
    rts
pdskTry:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_STR
    bne pdskNo
    jsr plStrHdr                 // plzIdx = the header cell
    lda plzV
    cmp #ATM_SLASH
    bne pdskNo
    lda plzV+1
    cmp #2 << 2
    bne pdskNo
    lda plzIdx
    sta plzTmpW
    lda plzIdx+1
    sta plzTmpW+1
    jsr plIdxInc                 // the name
    jsr plGetCell
    jsr plDeref
    lda plzV+1
    cmp #>TAG_ATM
    bne pdskNo
    lda plzV
    pha
    lda plzTmpW                  // the arity: the header + 2
    sta plzIdx
    lda plzTmpW+1
    sta plzIdx+1
    jsr plIdxInc
    jsr plIdxInc
    jsr plGetCell
    jsr plDeref
    jsr plSmallInt               // C=0: A = 0..255
    tax
    pla
    bcs pdskNo
    cpx #64
    bcs pdskNo
    clc
    rts
pdskNo:
    sec
    rts

//  pcTermKey -- A = the atom id, X = the arity of the head of the term plzV (a clause's
//  head, or the term); C=1: not callable
pcTermKey:
    jsr plDbSplit                // plzW = the head
    lda plzW
    sta plzV
    lda plzW+1
    sta plzV+1
    jmp plDbKey

//  pcDirty -- the database differs from what was saved or loaded
pcDirty:
    lda #1
    sta PL_S_DIRTY
    rts

//  plDbUnlinkFind -- retract/1's clause (node PL_S_DBNODE of the predicate of
//  PL_S_CALLT) leaves its list; a node another retract took already is left alone
plDbUnlinkFindOv:
    jsr pcDirty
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
    jmp pduFind
pduRet:
    rts

// ==========================================
//  plDbUnlinkFind -- retract/1's clause (the record PL_S_DBNODE of the predicate of
//  PL_S_CALLT) leaves its chain; a record another retract took already is left alone
// ==========================================
pduFind:
    lda #0
    sta PL_S_DBPREV
    sta PL_S_DBPREV+1
pduLoop:
    lda PL_S_DBCUR
    cmp PL_S_DBNODE
    bne pduNext
    lda PL_S_DBCUR+1
    cmp PL_S_DBNODE+1
    beq pduFound
pduNext:
    lda PL_S_DBCUR
    sta PL_S_DBPREV
    lda PL_S_DBCUR+1
    sta PL_S_DBPREV+1
    jsr plDbNextNode
    bcc pduLoop
    rts
pduFound:
    jsr plDbHdr                  // what follows it takes its place
    lda PL_S_DBPREV
    ora PL_S_DBPREV+1
    bne pduMid
    jsr pduRecPtr               // it was the first
    ldy #PL_DR_CLAUSES
    lda PL_S_DH+PL_RH_NEXT
    sta (plzPtr),y
    iny
    lda PL_S_DH+PL_RH_NEXT+1
    sta (plzPtr),y
    jmp pduLast
pduMid:
    lda PL_S_DBPREV              // the one before it: its NEXT
    sta plzTmpW
    lda PL_S_DBPREV+1
    sta plzTmpW+1
    :PLPTR(kPtr, PL_S_DH + PL_RH_NEXT)
    lda #2
    jsr pduWrite
pduLast:
    jsr pduRecPtr               // it was the last: the one before it is now
    ldy #PL_DR_LAST
    lda (plzPtr),y
    cmp PL_S_DBNODE
    bne pduDone
    iny
    lda (plzPtr),y
    cmp PL_S_DBNODE+1
    bne pduDone
    lda PL_S_DBPREV+1
    sta (plzPtr),y
    dey
    lda PL_S_DBPREV
    sta (plzPtr),y
pduDone:
    lda #0
    sta PL_S_DHOFF
    sta PL_S_DHOFF+1
    rts

//  pduRecPtr -- plzPtr = the predicate record PL_S_DBREC
pduRecPtr:
    lda PL_S_DBREC
    sta plzPtr
    lda PL_S_DBREC+1
    sta plzPtr+1
    rts

//  pduWrite / pduWriteAX -- A (or A low, X high) bytes from kPtr to the file at plzTmpW
pduWrite:
    ldx #0
pduWriteAX:
    sta kArg+6
    stx kArg+7
    :PLPTR(kArg, PL_S_DBF)
    lda plzTmpW
    sta kArg+2
    lda plzTmpW+1
    sta kArg+3
    jmp kReuWriteAt

