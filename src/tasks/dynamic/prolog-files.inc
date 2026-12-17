// ==========================================
//  prolog-files.inc -- save/1, load/1 and consult/1, listing/1, halt's check (S12)
// ==========================================
//  What stays resident of the file built-ins: the loops that alternate two overlays.
//  A save writes every user clause with the writer (W) into a file that overlay F
//  creates and names; a load has F put the file's next clause in the line buffer, then
//  reads it (R) and stores it (D). The rest -- the names, the filesystem calls, the
//  line reading, the messages -- is F's.
//
//  The writer prints through plPutc and plPuts, which send its text to the screen,
//  count it, gather it in the line buffer for the file, or write it to the output file
//  a character at a time (PL_S_OUTF). A save counts first, so the file it creates is
//  exactly the size the text is; tell/1's text goes into prolog.out, and told/0 makes
//  the file at its size (overlay C).

// ==========================================
//  plPutc -- the character A to the output PL_S_OUTF: the screen (kPrintChar), the
//  save's count, the save's buffer (written out when it fills), or the output file
//  (written out at once, so the line buffer keeps what read/1 left of an input line)
//  Clobbers: what kPrintChar clobbers; to the count or the buffer, A only (plPuts walks
//  a string with Y and kPtr)
// ==========================================
plPutc:
    sta PL_S_LASTC
    bit PL_S_OUTF
    bmi ppcFile
    jmp kPrintChar
ppcFile:
    bvs ppcBuf
    inc PL_S_FCNT
    bne ppcDone
    inc PL_S_FCNT+1
ppcDone:
    rts
ppcBuf:
    tya
    pha
    ldy PL_S_FLEN
    lda PL_S_LASTC
    sta (dataPtr),y
    iny
    sty PL_S_FLEN
    bmi ppcNow                   // 128 bytes: the buffer is full
    lda PL_S_OUTF                // the output file's ($E0): each character at once,
    and #$20                     // so the line buffer keeps what a read of the input
    beq ppcKept                  // file left in it
ppcNow:
    jsr plFlush
ppcKept:
    pla
    tay
    rts

//  plPuts -- the string at kPtr to the output (its last character noted, as plPutc does)
plPuts:
    bit PL_S_OUTF
    bmi ppsFile
    ldy #$ff
ppsLast:
    iny
    lda (kPtr),y
    bne ppsLast
    dey
    bmi ppsScreen                // an empty string
    lda (kPtr),y
    sta PL_S_LASTC
ppsScreen:
    jmp kPrintString
ppsFile:
    ldy #0
ppsNext:
    lda (kPtr),y
    beq ppcDone
    jsr plPutc
    iny
    bne ppsNext
    rts

//  plFlush -- the buffer's bytes written at PL_S_FPOS of the file PL_S_FREC
//  Keeps kPtr; clobbers A, X, Y, kArg, srcPtr
plFlush:
    lda PL_S_FLEN
    beq ppcDone
    lda kPtr
    pha
    lda kPtr+1
    pha
    :PLPTR(kArg, PL_S_FREC)
    lda PL_S_FPOS
    sta kArg+2
    lda PL_S_FPOS+1
    sta kArg+3
    lda PL_S_FLEN
    sta kArg+6
    lda #0
    sta kArg+7
    lda dataPtr
    sta kPtr
    lda dataPtr+1
    sta kPtr+1
    jsr kReuWriteAt              // the size was counted: it fits
    lda PL_S_FPOS
    clc
    adc PL_S_FLEN
    sta PL_S_FPOS
    bcc pflKept
    inc PL_S_FPOS+1
pflKept:
    lda #0
    sta PL_S_FLEN
    pla
    sta kPtr+1
    pla
    sta kPtr
    rts

// ==========================================
//  plListDb -- every user clause of the predicate PL_S_FATOM/PL_S_FARITY ($FF: any) to
//  the output: its writeq, a full stop, a line end. The library's are not the user's.
// ==========================================
plListDb:
    lda #<PL_DB_REC_OFF
    sta PL_S_LREC
    lda #>PL_DB_REC_OFF
    sta PL_S_LREC+1
pldRec:
    lda PL_S_LREC
    cmp #<PL_DB_FILL
    bne pldGo
    lda PL_S_LREC+1
    cmp #>PL_DB_FILL
    bne pldGo
    rts
pldGo:
    lda PL_S_LREC
    sta plzTmpW
    lda PL_S_LREC+1
    sta plzTmpW+1
    jsr plDbRecAddr              // plzPtr = the record
    ldy #PL_DR_KEY
    lda (plzPtr),y
    cmp #$ff
    beq pldNext                  // a free record
    ldx PL_S_FATOM
    cpx #$ff
    beq pldArity
    cmp PL_S_FATOM
    bne pldNext
pldArity:
    ldy #PL_DR_ARITY
    lda (plzPtr),y
    bmi pldNext                  // the library's
    ldx PL_S_FARITY
    cpx #$ff
    beq pldClauses
    cmp PL_S_FARITY
    bne pldNext
pldClauses:
    jsr plDbFirst                // PL_S_DBCUR = the first node
    bcs pldNext
pldClause:
    lda plzHeapTop               // the clause fetched into the heap, written, and its
    pha                          // cells given back
    lda plzHeapTop+1
    pha
    lda PL_S_DBCUR
    sta plzW
    lda PL_S_DBCUR+1
    sta plzW+1
    jsr plDbFetch                // plzV = the clause
    bcs pldGone
    lda #4                       // its writeq and its full stop (the writer's)
    jsr plOvW
pldGone:
    pla
    sta plzHeapTop+1
    pla
    sta plzHeapTop
    jsr plDbNextNode
    bcc pldClause
pldNext:
    lda PL_S_LREC
    clc
    adc #PL_DB_REC_SIZE
    sta PL_S_LREC
    bcc pldRec
    inc PL_S_LREC+1
    jmp pldRec

// ==========================================
//  save(Name): the user's clauses to Name.pl
// ==========================================
biSave:
    lda #$80                     // the text's size first
    sta PL_S_OUTF
    lda #0
    sta PL_S_FCNT
    sta PL_S_FCNT+1
    lda #$ff
    sta PL_S_FATOM
    sta PL_S_FARITY
    jsr plListDb
    lda #PL_OF_SAVEOPEN          // a temporary file of that size
    jsr plOvF
    bcs bsvEnd
    lda #$c0                     // the text into it
    sta PL_S_OUTF
    jsr plListDb
    jsr plFlush
    lda #PL_OF_SAVEDONE          // and it takes the name
    jsr plOvF
bsvEnd:
    lda #0
    sta PL_S_OUTF
    :PLBCS(slvErr)
    jmp slvProceed

// ==========================================
//  listing(Spec): the user's clauses on the screen -- Spec unbound: all; an atom: that
//  name's; Name/Arity: that predicate's
// ==========================================
biListing:
    lda #PL_OF_LISTARG
    jsr plOvF
    :PLBCS(slvErr)
    jsr plListDb
    lda #0                       // the output file's (F set it), and the screen again
    sta PL_S_OUTF
    jmp slvProceed

// ==========================================
//  load(Name), consult(Name): each clause of Name.pl asserted, the file's first clause
//  for a predicate replacing the clauses it had (a file loaded again does not double).
//  Out of memory once in a clause is a collection and the clause again; a clause that
//  does not read stops the load with its line, the clauses before it kept.
// ==========================================
biConsult:
    lda #PL_OF_LOADOPEN
    jsr plOvF
    bcs bcnEnd
bcnNext:
    lda #PL_OF_LOADNEXT          // C=0: the next clause is in the line buffer
    jsr plOvF
    bcs bcnEnd
    lda #0
    sta PL_S_GCTRY
bcnStep:
    jsr plReadInit
    jsr plReadTerm
    bcs bcnFail
    jsr plDbAssert
    bcc bcnNext
bcnFail:
    lda PL_S_ERR
    cmp #PL_E_MEM
    bne bcnBad
    lda PL_S_GCTRY
    bne bcnBad
    inc PL_S_GCTRY
    lda #PL_G_SOLVER
    jsr plGc
    bcs bcnEnd
    lda #0
    sta PL_S_ERR
    jmp bcnStep
bcnBad:
    lda PL_S_ERR
    bne bcnEnd
    lda #PL_E_FSYN               // a syntax error: the line the clause starts on
    sta PL_S_ERR
    lda PL_S_FLINE0
    sta PL_S_PLINE
    lda PL_S_FLINE0+1
    sta PL_S_PLINEH
bcnEnd:
    lda #PL_OF_LOADEND           // no predicate is waiting for the file any more
    jsr plOvF
    lda #0                       // the variable table held the file's clauses: the
    sta PL_S_VN                  // query has no bindings to show
    lda PL_S_ERR
    :PLBNE(slvErr)
    sta PL_S_DIRTY               // the database is the file's
    jmp slvProceed

// ==========================================
//  halt: once with the database unsaved it is the warning, the second time it leaves
// ==========================================
biHalt:
    jsr plHaltOk
    :PLBCS(slvErr)
    jmp plExit
//  plHaltOk -- C=0: leave; C=1: the warning (PL_S_ERR = PL_E_UNSAVED)
plHaltOk:
    lda #PL_OF_HALT
    jmp plOvF
