// ==========================================
//  prolog-ovc.inc -- overlay C: prolog.db's compaction
// ==========================================
//  Assembled at the window (tools/tasks.json "overlays"). One entry, plOvCEntry, with
//  the function in A: 0 the compaction -- the resident plDbAssert calls it when overlay
//  D finds no room for a record, then asks D again -- 1 abolish/1 and 2 retract/1's
//  unlink (D's window holds assert and the grammar translation). It calls resident code only: the header read and the file
//  read (prolog-db.inc), the database's lookups, and the kernel's write.

// ==========================================
//  pdCompact -- the live records slid to the file's start, the dead ones' space freed.
//  Live: every predicate's chain, and every clause choice point's next clause and the
//  chain after it (a retracted clause a walk still stands on). Four passes:
//    1. mark: each live record's MARK = this compaction's generation;
//    2. forward: each live record's FWD = where it goes (in order, from the start);
//    3. the links: each live record's NEXT, each predicate's first and last, each
//       clause choice point's next clause -- its target's FWD;
//    4. slide: each live record copied down to its FWD, through the heap above its top.
// ==========================================
plOvCEntry:
    cmp #1
    bne pcNotAb
    jmp plDbAbolishOv
pcNotAb:
    cmp #2
    bne pcCompact
    jmp plDbUnlinkFindOv
pcCompact:
    inc PL_S_DBGEN               // the generation: never 0 (a new record's MARK)
    bne pdcpGen
    inc PL_S_DBGEN
pdcpGen:
    lda #0
    sta PL_S_DHOFF
    sta PL_S_DHOFF+1
    lda #0                       // 1. mark: the predicates' chains
    jsr pdEachPred
    lda #0                       // ... and the choice points' walks
    jsr pdEachCp
    lda #<PL_DBF_FIRST           // 2. forward
    sta PL_S_NH                  // (the next new offset, held in PL_S_NH's first bytes)
    lda #>PL_DBF_FIRST
    sta PL_S_NH+1
    lda #0
    jsr pdEachRec
    lda #1                       // 3. the links
    jsr pdEachRec
    lda #1
    jsr pdEachPred
    lda #1
    jsr pdEachCp
    lda #2                       // 4. slide
    jsr pdEachRec
    lda PL_S_NH                  // the free offset: the live records' end
    sta PL_S_DBFREE
    lda PL_S_NH+1
    sta PL_S_DBFREE+1
    lda #0
    sta PL_S_DHOFF
    sta PL_S_DHOFF+1
    rts

//  pdEachPred -- every predicate: A = 0, its chain marked; A = 1, its first and last
//  clause offsets forwarded
pdEachPred:
    sta PL_G_OP
    lda #<PL_DB_REC_OFF
    sta PL_S_LREC
    lda #>PL_DB_REC_OFF
    sta PL_S_LREC+1
pdepNext:
    lda PL_S_LREC
    cmp #<PL_DB_FILL
    bne pdepGo
    lda PL_S_LREC+1
    cmp #>PL_DB_FILL
    bne pdepGo
    rts
pdepGo:
    lda PL_S_LREC
    sta plzTmpW
    lda PL_S_LREC+1
    sta plzTmpW+1
    jsr plDbRecAddr              // plzPtr = the predicate's record
    lda plzPtr
    sta PL_S_DBREC
    lda plzPtr+1
    sta PL_S_DBREC+1
    ldy #PL_DR_KEY
    lda (plzPtr),y
    cmp #$ff
    beq pdepStep
    lda PL_G_OP
    bne pdepFwd
    ldy #PL_DR_CLAUSES           // mark the chain
    lda (plzPtr),y
    sta plzTmpW
    iny
    lda (plzPtr),y
    sta plzTmpW+1
    jsr pdMarkChain
    jmp pdepStep
pdepFwd:
    lda #PL_DR_CLAUSES
    jsr pdFwdField
    lda #PL_DR_LAST
    jsr pdFwdField
pdepStep:
    lda PL_S_LREC
    clc
    adc #PL_DB_REC_SIZE
    sta PL_S_LREC
    bcc pdepNext
    inc PL_S_LREC+1
    jmp pdepNext

//  pdFwdField -- the offset in field A of the predicate's record (PL_S_DBREC) forwarded
pdFwdField:
    sta PL_G_N
    jsr pcRecPtr
    ldy PL_G_N
    lda (plzPtr),y
    sta plzTmpW
    iny
    lda (plzPtr),y
    sta plzTmpW+1
    jsr pdFwdOf                  // plzTmpW = its new offset (0 stays 0)
    jsr pcRecPtr
    ldy PL_G_N
    lda plzTmpW
    sta (plzPtr),y
    iny
    lda plzTmpW+1
    sta (plzPtr),y
    rts

//  pdEachCp -- every clause choice point: A = 0, its walk's chain marked; A = 1, its
//  next clause forwarded
pdEachCp:
    sta PL_G_OP
    lda PL_S_BBASE
    sta PL_G_CP
    lda PL_S_BBASE+1
    sta PL_G_CP+1
pdecNext:
    lda PL_G_CP
    cmp PL_S_BTOP
    lda PL_G_CP+1
    sbc PL_S_BTOP+1
    bcs pdecDone
    ldy #PL_CP_KIND
    lda (PL_G_CP),y
    cmp #PL_CPK_ALT              // a clause walk's kinds: CLAUSE, CLAUSE2, RETRACT
    beq pdecStep
    cmp #PL_CPK_FINDALL
    beq pdecStep
    ldy #PL_CP_NODE
    lda (PL_G_CP),y
    sta plzTmpW
    iny
    lda (PL_G_CP),y
    sta plzTmpW+1
    lda PL_G_OP
    bne pdecFwd
    jsr pdMarkChain
    jmp pdecStep
pdecFwd:
    jsr pdFwdOf
    ldy #PL_CP_NODE
    lda plzTmpW
    sta (PL_G_CP),y
    iny
    lda plzTmpW+1
    sta (PL_G_CP),y
pdecStep:
    lda PL_G_CP
    clc
    adc #PL_CP_SIZE
    sta PL_G_CP
    bcc pdecNext
    inc PL_G_CP+1
    jmp pdecNext
pdecDone:
    rts

//  pdMarkChain -- the record at plzTmpW and the chain after it marked, to the end or to
//  a record marked already
pdMarkChain:
    lda plzTmpW
    ora plzTmpW+1
    beq pdmcDone
    jsr plDbHdrAt
    lda PL_S_DH+PL_RH_MARK
    cmp PL_S_DBGEN
    beq pdmcDone
    lda PL_S_DBGEN
    sta PL_S_DH+PL_RH_MARK
    lda plzTmpW                  // write the mark byte
    pha
    clc
    adc #PL_RH_MARK
    sta plzTmpW
    lda plzTmpW+1
    pha
    adc #0
    sta plzTmpW+1
    :PLPTR(kPtr, PL_S_DH + PL_RH_MARK)
    lda #1
    jsr pcWrite
    pla
    sta plzTmpW+1
    pla
    sta plzTmpW
    lda PL_S_DH+PL_RH_NEXT
    sta plzTmpW
    lda PL_S_DH+PL_RH_NEXT+1
    sta plzTmpW+1
    lda #0                       // the held header is this one, MARK written: keep it
    jmp pdMarkChain
pdmcDone:
    rts

//  pdFwdOf -- plzTmpW = the FWD of the record at plzTmpW (0 stays 0)
pdFwdOf:
    lda plzTmpW
    ora plzTmpW+1
    beq pdfoDone
    jsr plDbHdrAt
    lda PL_S_DH+PL_RH_FWD
    sta plzTmpW
    lda PL_S_DH+PL_RH_FWD+1
    sta plzTmpW+1
pdfoDone:
    rts

//  pdEachRec -- every record from the file's start to its free offset, in order:
//  A = 0, a live one's FWD written (PL_S_NH: the next new offset); A = 1, a live one's
//  NEXT forwarded; A = 2, a live one copied down to its FWD
pdEachRec:
    sta PL_G_OP
    lda #<PL_DBF_FIRST
    sta PL_S_LREC
    lda #>PL_DBF_FIRST
    sta PL_S_LREC+1
pderNext:
    lda PL_S_LREC
    cmp PL_S_DBFREE
    lda PL_S_LREC+1
    sbc PL_S_DBFREE+1
    bcc pderGo
    rts
pderGo:
    lda PL_S_LREC
    sta plzTmpW
    lda PL_S_LREC+1
    sta plzTmpW+1
    lda #0                       // read afresh: a pass writes headers
    sta PL_S_DHOFF
    sta PL_S_DHOFF+1
    jsr plDbHdrAt
    lda PL_S_DH+PL_RH_LEN        // the record's bytes: 10 + 2 x its cells
    asl
    sta PL_G_I
    lda PL_S_DH+PL_RH_LEN+1
    rol
    sta PL_G_I+1
    lda PL_G_I
    clc
    adc #PL_RH_SIZE
    sta PL_G_I
    bcc *+4
    inc PL_G_I+1
    lda PL_S_DH+PL_RH_MARK
    cmp PL_S_DBGEN
    bne pderStep                 // dead
    lda PL_G_OP
    beq pderFwd
    cmp #1
    beq pderLink
    jsr pdSlide
    jmp pderStep
pderFwd:
    lda PL_S_NH                  // FWD = the next new offset
    sta PL_S_DH+PL_RH_FWD
    lda PL_S_NH+1
    sta PL_S_DH+PL_RH_FWD+1
    lda #PL_RH_FWD
    jsr pdWriteHdrField2
    lda PL_S_NH                  // ... which moves on by the record
    clc
    adc PL_G_I
    sta PL_S_NH
    lda PL_S_NH+1
    adc PL_G_I+1
    sta PL_S_NH+1
    jmp pderStep
pderLink:
    lda PL_S_DH+PL_RH_NEXT
    sta plzTmpW
    lda PL_S_DH+PL_RH_NEXT+1
    sta plzTmpW+1
    jsr pdFwdOf
    lda plzTmpW
    sta PL_S_DH+PL_RH_NEXT
    lda plzTmpW+1
    sta PL_S_DH+PL_RH_NEXT+1
    lda #PL_RH_NEXT
    jsr pdWriteHdrField2
pderStep:
    lda PL_S_LREC
    clc
    adc PL_G_I
    sta PL_S_LREC
    lda PL_S_LREC+1
    adc PL_G_I+1
    sta PL_S_LREC+1
    bcc pderMore                 // past 64 KB: a damaged length -- the pass ends
    rts
pderMore:
    jmp pderNext

//  pdWriteHdrField2 -- the 2 bytes of PL_S_DH at field A written to the record PL_S_LREC
pdWriteHdrField2:
    pha
    clc
    adc PL_S_LREC
    sta plzTmpW
    lda PL_S_LREC+1
    adc #0
    sta plzTmpW+1
    pla
    clc
    adc #<PL_S_DH
    sta kPtr
    lda #>PL_S_DH
    adc #0
    sta kPtr+1
    lda #0
    sta PL_S_DHOFF
    sta PL_S_DHOFF+1
    lda #2
    jmp pcWrite

//  pdSlide -- the live record at PL_S_LREC (PL_G_I bytes) copied to its FWD, through
//  the heap above its top (a record came from the heap: it fits there)
pdSlide:
    lda PL_S_DH+PL_RH_FWD
    cmp PL_S_LREC
    bne pdslGo
    lda PL_S_DH+PL_RH_FWD+1
    cmp PL_S_LREC+1
    beq pdslDone                 // in place already
pdslGo:
    lda PL_S_LREC
    sta plzTmpW
    lda PL_S_LREC+1
    sta plzTmpW+1
    lda plzHeapTop
    sta kPtr
    lda plzHeapTop+1
    sta kPtr+1
    lda PL_G_I
    ldx PL_G_I+1
    jsr plDbRead
    lda PL_S_DH+PL_RH_FWD
    sta plzTmpW
    lda PL_S_DH+PL_RH_FWD+1
    sta plzTmpW+1
    lda plzHeapTop
    sta kPtr
    lda plzHeapTop+1
    sta kPtr+1
    lda PL_G_I
    ldx PL_G_I+1
    jsr pcWriteAX
pdslDone:
    rts


//  pcRecPtr -- plzPtr = PL_S_DBREC
pcRecPtr:
    lda PL_S_DBREC
    sta plzPtr
    lda PL_S_DBREC+1
    sta plzPtr+1
    rts

//  pcWrite / pcWriteAX -- A (or A low, X high) bytes from kPtr to the file at plzTmpW
pcWrite:
    ldx #0
pcWriteAX:
    sta kArg+6
    stx kArg+7
    :PLPTR(kArg, PL_S_DBF)
    lda plzTmpW
    sta kArg+2
    lda plzTmpW+1
    sta kArg+3
    jmp kReuWriteAt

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
    jsr pcRecPtr               // it was the first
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
    jsr pcWrite
pduLast:
    jsr pcRecPtr               // it was the last: the one before it is now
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
