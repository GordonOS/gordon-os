// ==========================================
//  prolog-ovc.inc -- overlay C: prolog.db's compaction
// ==========================================
//  Assembled at the window (tools/tasks.json "overlays"). One entry, plOvCEntry, with
//  the function in A (PL_OC_*): 0 the compaction -- the resident plDbAssert calls it when
//  overlay D finds no room for a record, then asks D again -- and from 1 the file
//  streams (see/1 .. append/1), built-ins that end at a resident return helper
//  (biRProceed ...). get_char/1, put_char/1, and nl/0 and tab/1 to the output file are
//  overlay B2's. It calls resident code only: the header read and the file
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
    cmp #PL_OC_SEE               // the file streams
    bcc pcCompact
    sbc #PL_OC_SEE               // C=1
    asl
    tax
    lda pcIoTab+1,x
    pha
    lda pcIoTab,x
    pha
    rts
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
//  The file streams. Input (see/1): the file's state is an image of PL_S_FREC..FREST in
//  the main block (PL_IO_IN), which overlay F exchanges with them to read a clause, as
//  load reads one; get_char/1 reads it a byte at a time. Output (tell/1, append/1): the
//  writer's text goes through plPutc ($E0 in PL_S_OUTF while a write runs) into
//  prolog.out, a 64 KB file of the session's, at PL_S_FPOS; told/0 makes the named file
//  at exactly that size, copies the text into it and drops the old one (a read-only one
//  stays, and told says so). user is the keyboard and the screen.
// ==========================================
pcIoTab:
    .word pcSee-1, pcSeen-1, pcSeeing-1, pcTell-1, pcTold-1, pcTelling-1, pcAppend-1

//  pcIoPtr -- plzPtr2 = the streams' state in the main block, plus X
pcIoPtr:
    txa
    clc
    adc plzBlock
    sta plzPtr2
    lda plzBlock+1
    adc #0
    sta plzPtr2+1
    lda plzPtr2
    clc
    adc #<PL_IO_OFF
    sta plzPtr2
    lda plzPtr2+1
    adc #>PL_IO_OFF
    sta plzPtr2+1
    rts

//  pcName -- the goal's first argument, an atom, as a file name at PL_IO_OFF + X
//  Out: C=0, A = 1: the atom user; C=0, A = 0: a file name, plzPtr2 its copy;
//       C=1: not an atom (PL_E_ARG), or no name of 1 to 11 characters (PL_E_FNAME)
pcName:
    txa
    pha                          // the field, past the argument's dereference
    lda #1
    jsr biArgD
    pla
    tax
    lda plzV+1
    cmp #>TAG_ATM
    bne pcnArg
    txa
    pha
    lda plzV
    jsr plAtomSrcPtr
    pla
    tax
    jsr pcIoPtr
    ldy #0
pcnCopy:
    lda (srcPtr),y
    sta (plzPtr2),y
    beq pcnEnd
    iny
    cpy #12
    bne pcnCopy
pcnBad:
    lda #PL_E_FNAME
    bne pcnErr                   // always
pcnEnd:
    cpy #0
    beq pcnBad
    ldy #4                       // user (its NUL too)?
pcnUser:
    lda (srcPtr),y
    cmp pcUserName,y
    bne pcnFile
    dey
    bpl pcnUser
    lda #1
    clc
    rts
pcnFile:
    lda #0
    clc
    rts
pcnArg:
    lda #PL_E_ARG
pcnErr:
    sta PL_S_ERR
    sec
    rts

pcErr:
    jmp biRErr

//  see(File): the input from File, from its start; see(user): the keyboard
pcSee:
    ldx #PL_IO_INNAME
    jsr pcName
    bcs pcErr
    cmp #1
    beq pcSeen
    lda plzPtr2
    sta kArg
    lda plzPtr2+1
    sta kArg+1
    jsr kReuFindFile
    bcc pcsFound
    lda #PL_E_NOFILE
    sta PL_S_ERR
    jmp biRErr
pcsFound:
    ldx #PL_IO_IN
    jsr pcIoPtr
    ldy #0
    lda reuFsRemain              // the image: size, FS offset, position 0, line 1
    sta (plzPtr2),y
    iny
    lda reuFsRemain+1
    sta (plzPtr2),y
    iny
    lda reuFsPtr
    sta (plzPtr2),y
    iny
    lda reuFsPtr+1
    sta (plzPtr2),y
    iny
    lda reuFsPtr+2
    sta (plzPtr2),y
    lda #0
pcsZero:
    iny
    sta (plzPtr2),y
    cpy #PL_S_FREST - PL_S_FREC
    bne pcsZero
    lda #1                       // line 1 (the high bytes are zero)
    ldy #PL_S_FLINE - PL_S_FREC
    sta (plzPtr2),y
    ldy #PL_S_FLINE0 - PL_S_FREC
    sta (plzPtr2),y
    lda PL_S_IOF
    ora #1
    sta PL_S_IOF
    jmp biRProceed

//  seen: the input from the keyboard again
pcSeen:
    lda PL_S_IOF
    and #$fe
    sta PL_S_IOF
    jmp biRProceed

//  seeing(F), telling(F): the file's name, or user
pcSeeing:
    lda PL_S_IOF
    ldx #PL_IO_INNAME
    lsr
    bcs pcsgFile
    bcc pcsgUser                 // always
pcTelling:
    ldx #PL_IO_OUTNAME
    bit PL_S_IOF
    bmi pcsgFile
pcsgUser:
    :PLPTR(kPtr, pcUserName)
    jmp pcsgAtom
pcsgFile:
    jsr pcIoPtr
    lda plzPtr2
    sta kPtr
    lda plzPtr2+1
    sta kPtr+1
pcsgAtom:
    jsr plAtomIntern             // C=1: the atom table is full
    bcc pcAtomArg
    :PLERR(PL_E_ATOMS)
    jmp biRErr
//  pcAtomArg -- unify the goal's first argument with the atom A
pcAtomArg:
    jsr plMkAtom
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #1
    jmp biRUnifyArg

//  tell(File): the output to File, from empty; append(File): after what File holds;
//  tell(user): the screen. An output file already open is closed first, as told.
pcAppend:
    lda #1
    .byte $2c
pcTell:
    lda #0
    sta PL_S_RDCH+1              // 1 = append
    jsr pcClose
    :PLBCS(pcErr)
    ldx #PL_IO_OUTNAME
    jsr pcName
    :PLBCS(pcErr)
    cmp #1
    bne pctFile
    jmp biRProceed
pctFile:
    :PLPTR(kArg, pcOutName)      // the buffer: prolog.out, made on the first tell
    jsr kReuFindFile
    bcc pctBuf
    :PLPTR(kArg, pcOutName)
    lda #<PL_DBF_SIZE
    sta kArg+2
    lda #>PL_DBF_SIZE
    sta kArg+3
    jsr kReuCreate
    :PLBCS(pcDisk)
    :PLPTR(kArg, pcOutName)
    jsr kReuFindFile
    bcs pcDisk
pctBuf:
    lda reuFsRemain              // PL_S_FREC: the buffer, at position 0
    sta PL_S_FREC
    lda reuFsRemain+1
    sta PL_S_FREC+1
    lda reuFsPtr
    sta PL_S_FREC+2
    lda reuFsPtr+1
    sta PL_S_FREC+3
    lda reuFsPtr+2
    sta PL_S_FREC+4
    lda #0
    sta PL_S_FPOS
    sta PL_S_FPOS+1
    sta PL_S_FLEN
    :PLPTR(kArg, pcOutName)      // a work file: dir does not list it
    jsr pcHide
    lda PL_S_RDCH+1
    beq pctOpen
    ldx #PL_IO_OUTNAME           // append: what the file holds goes first
    jsr pcIoPtr
    lda plzPtr2
    sta kArg
    lda plzPtr2+1
    sta kArg+1
    jsr kReuFindFile
    bcs pctOpen                  // no such file yet: an empty start
    jsr pcTmpRec                 // the old file's record, as told's new file is kept
    lda reuFsRemain
    sta plzIdx
    lda reuFsRemain+1
    sta plzIdx+1
    jsr pcFromTmp                // its bytes into the buffer
    lda plzIdx
    sta PL_S_FPOS
    lda plzIdx+1
    sta PL_S_FPOS+1
    jsr pcTrim                   // ... the padding of its last line left out
pctOpen:
    lda PL_S_IOF
    ora #$e0
    sta PL_S_IOF
    jmp biRProceed
pcDisk:
    lda #PL_E_DISK
    sta PL_S_ERR
    jmp biRErr

//  told: the output file written and closed; the output is the screen again
pcTold:
    jsr pcClose
    bcs pcErr2
    jmp biRProceed
pcErr2:
    jmp biRErr

//  pcClose -- the open output file (if any) made: prolog.tmp at the text's size, the
//  text copied in, the old file dropped and prolog.tmp given its name. C=1: PL_S_ERR
//  (the file is read-only, or the filesystem has no room); the output is closed either way
pcClose:
    bit PL_S_IOF
    bmi pccGo
    clc
    rts
pccGo:
    lda PL_S_IOF
    and #$1f
    sta PL_S_IOF
    :PLPTR(kArg, pcTmpName)      // a temporary a close that stopped left
    jsr kReuDelete
    :PLPTR(kArg, pcTmpName)
    lda PL_S_FPOS
    sta plzIdx                   // the text's length
    sta kArg+2
    lda PL_S_FPOS+1
    sta plzIdx+1
    sta kArg+3
    ora kArg+2
    bne pccSize
    lda #2                       // a file has a size: an empty text is two NULs
    sta kArg+2
pccSize:
    jsr kReuCreate
    bcs pccDisk
    :PLPTR(kArg, pcTmpName)
    jsr pcPatchCwd              // the output file goes in the task's cwd
    :PLPTR(kArg, pcTmpName)
    jsr kReuFindFile
    bcs pccDisk
    jsr pcTmpRec
    jsr pcToTmp                  // the buffer's text into it
    ldx #PL_IO_OUTNAME
    jsr pcIoPtr
    lda plzPtr2
    sta kArg
    lda plzPtr2+1
    sta kArg+1
    jsr kReuDelete               // the old file
    bcc pccRename
    lda kArg+6                   // not there is no error
    cmp #8
    bne pccRename
    :PLPTR(kArg, pcTmpName)      // read-only: it stays, and the new text goes
    jsr kReuDelete
    lda #PL_E_RDONLY
    sta PL_S_ERR
    sec
    rts
pccRename:
    :PLPTR(kArg, pcTmpName)
    ldx #PL_IO_OUTNAME
    jsr pcIoPtr
    lda plzPtr2
    sta kArg+2
    lda plzPtr2+1
    sta kArg+3
    jsr kReuRename
    bcs pccDisk
    clc
    rts
pccDisk:
    lda #PL_E_DISK
    sta PL_S_ERR
    sec
    rts

//  pcTmpRec -- PL_IO_TMPREC = the record kReuFindFile found
pcTmpRec:
    ldx #PL_IO_TMPREC
    jsr pcIoPtr
    ldy #0
    lda reuFsRemain
    sta (plzPtr2),y
    iny
    lda reuFsRemain+1
    sta (plzPtr2),y
    iny
    lda reuFsPtr
    sta (plzPtr2),y
    iny
    lda reuFsPtr+1
    sta (plzPtr2),y
    iny
    lda reuFsPtr+2
    sta (plzPtr2),y
    rts

//  pcToTmp / pcFromTmp -- plzIdx bytes copied from the buffer (PL_S_FREC) into the file
//  of PL_IO_TMPREC, or back, 128 at a time through the line buffer
pcFromTmp:
    lda #$80
    .byte $2c
pcToTmp:
    lda #0
    sta PL_S_RDCH                // $80: from the temporary file
    lda #0
    sta plzTmpW                  // the position
    sta plzTmpW+1
pcCpNext:
    lda plzIdx                   // what is left: the length - the position
    sec
    sbc plzTmpW
    sta plzTmp
    lda plzIdx+1
    sbc plzTmpW+1
    bne pcCpFull
    lda plzTmp
    :PLBEQ(pcCpDone)
    cmp #128
    bcc pcCpN
pcCpFull:
    lda #128
pcCpN:
    sta plzTmp                   // this chunk
    ldx #PL_IO_TMPREC            // the source's FS offset
    jsr pcIoPtr
    bit PL_S_RDCH
    bmi pcCpSrc
    :PLPTR(plzPtr2, PL_S_FREC)
pcCpSrc:
    sei
    ldy #2
    lda (plzPtr2),y
    clc
    adc plzTmpW
    sta reuFsPtr
    iny
    lda (plzPtr2),y
    adc plzTmpW+1
    sta reuFsPtr+1
    iny
    lda (plzPtr2),y
    adc #0
    sta reuFsPtr+2
    lda plzTmp
    sta kArg+6
    lda #0
    sta kArg+7
    lda dataPtr
    sta kPtr
    lda dataPtr+1
    sta kPtr+1
    jsr kReuDmaRange             // into the line buffer
    cli
    ldx #PL_IO_TMPREC            // the destination's record
    jsr pcIoPtr
    bit PL_S_RDCH
    bpl pcCpDst
    :PLPTR(plzPtr2, PL_S_FREC)
pcCpDst:
    lda plzPtr2
    sta kArg
    lda plzPtr2+1
    sta kArg+1
    lda plzTmpW
    sta kArg+2
    lda plzTmpW+1
    sta kArg+3
    lda plzTmp
    sta kArg+6
    lda #0
    sta kArg+7
    lda dataPtr
    sta kPtr
    lda dataPtr+1
    sta kPtr+1
    jsr kReuWriteAt
    lda plzTmpW
    clc
    adc plzTmp
    sta plzTmpW
    :PLBCC(pcCpNext)
    inc plzTmpW+1
    jmp pcCpNext
pcCpDone:
    rts

//  pcTrim -- append's start: the old text's trailing NULs (its padding, an empty file's
//  two) are not text, so the position goes back over them
pcTrim:
    lda PL_S_FPOS
    ora PL_S_FPOS+1
    beq pctrDone
    lda PL_S_FPOS                // the byte before the position
    sec
    sbc #1
    sta plzTmpW
    lda PL_S_FPOS+1
    sbc #0
    sta plzTmpW+1
    jsr pcOutByte
    bne pctrDone
    lda plzTmpW                  // a NUL: the position goes back over it ...
    sta PL_S_FPOS
    lda plzTmpW+1
    sta PL_S_FPOS+1
    lda PL_S_FPOS                // ... unless it ends a CR NUL line
    ora PL_S_FPOS+1
    beq pctrDone
    lda PL_S_FPOS
    sec
    sbc #1
    sta plzTmpW
    lda PL_S_FPOS+1
    sbc #0
    sta plzTmpW+1
    jsr pcOutByte
    cmp #$0d
    bne pcTrim
    inc PL_S_FPOS                // CR NUL: the line end stays
    bne pctrDone
    inc PL_S_FPOS+1
pctrDone:
    rts

//  pcOutByte -- A = the buffer's byte at plzTmpW (Z=1: a NUL)
pcOutByte:
    sei
    lda PL_S_FREC+2
    clc
    adc plzTmpW
    sta reuFsPtr
    lda PL_S_FREC+3
    adc plzTmpW+1
    sta reuFsPtr+1
    lda PL_S_FREC+4
    adc #0
    sta reuFsPtr+2
    lda #1
    sta kArg+6
    lda #0
    sta kArg+7
    :PLPTR(kPtr, PL_S_RDCH)
    jsr kReuDmaRange
    cli
    lda PL_S_RDCH
    rts

//  pcHide -- the work file named in kArg marked hidden (dir leaves it out). Under
//  SEI from the lookup on, so the directory page kReuFindFile read is still in reuDirBuf:
//  the entry is changed there and the page written back. Clobbers A, X, Y
pcHide:
    sei
    jsr kReuFindFile             // A = its directory page, Y = its entry's offset in it
    pha
    lda reuDirBuf,y
    ora #REU_FS_F_HIDDEN
    sta reuDirBuf,y
    pla
    sec
    jsr kReuDirPageDma           // write
    cli
    rts

pcUserName:
    .text "user"
    .byte 0
pcOutName:
    .text "prolog.out"
    .byte 0
pcTmpName:
    .text "prolog.tmp"
    .byte 0

pcPatchCwd:
    php
    sei
    jsr kReuFindFile              // A = page, Y = this entry's offset in it
    bcs pcPcRts                     // (cannot fail just after a create)
    pha
    ldx curTask
    lda taskCwdLo,x
    sta reuDirBuf+22,y
    lda taskCwdHi,x
    sta reuDirBuf+23,y
    pla
    sec
    jsr kReuDirPageDma            // write the parent back
pcPcRts:
    plp
    rts

