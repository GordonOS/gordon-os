// ==========================================
//  prolog-ovf.inc -- overlay F: files, the messages, halt's check
// ==========================================
//  Assembled at the window (tools/tasks.json "overlays"). One entry, plOvFEntry, with
//  the function in A (PL_OF_*), reached from the resident file built-ins
//  (prolog-files.inc), the console and halt. It calls resident code and the kernel only.
//
//  A program `family` is the file `family.pl`: text in screen codes, each line ended by
//  CR NUL ($0D $00) -- the house format `type` prints and `edit` edits. A CR that no NUL
//  follows is the letter m (its screen code), and a lone NUL is padding.
//
//  Reading needs no fsread.lib: kReuFindFile gives the file's size and FS offset, and
//  kReuDmaRange copies any range of it. A save writes with fswrite.lib into a temporary
//  file of the counted size, then deletes the old file and renames the temporary, so a
//  save that fails leaves the old file as it was.

plOvFEntry:
    asl
    tax
    lda pfTab+1,x
    pha
    lda pfTab,x
    pha
    rts
pfTab:
    .word pfMsg-1, pfSaveOpen-1, pfSaveDone-1, pfLoadOpen-1, pfLoadNext-1, pfListArg-1
    .word pfArgKeep-1, pfArgLine-1, pfHalt-1, pfLoadEnd-1, pfFont-1, pfDbOpen-1
    .word pfGetChar-1, pfPutChar-1

// ==========================================
//  pfMsg -- "? " and the message for PL_S_ERR (0: a line that did not read)
// ==========================================
pfMsg:
    lda #$3f
    jsr kPrintChar
    lda #$20
    jsr kPrintChar
    lda PL_S_ERR
    bne pfmCode
    lda #PL_E_FSYN
pfmCode:
    asl
    tax
    lda pfMsgTab-2,x
    sta kPtr
    lda pfMsgTab-1,x
    sta kPtr+1
    jmp kPrintString

// ==========================================
//  pfName -- PL_S_U = the file name of the goal's first argument, an atom: its name
//  and ".pl". C=1: not an atom (PL_E_ARG), or a name of no characters or more than 8
//  (PL_E_FNAME)
// ==========================================
pfName:
    lda #1
    jsr biArgD
    lda plzV+1
    cmp #>TAG_ATM
    bne pfnArg
    lda plzV
    jsr plAtomSrcPtr
    ldy #0
pfnCopy:
    lda (srcPtr),y
    beq pfnEnd
    sta PL_S_U,y
    iny
    cpy #9
    bne pfnCopy
pfnBad:
    lda #PL_E_FNAME
    bne pfnErr                   // always
pfnEnd:
    cpy #0
    beq pfnBad
    ldx #0
pfnExt:
    lda pfExt,x
    sta PL_S_U,y
    iny
    inx
    cpx #4
    bne pfnExt
    clc
    rts
pfnArg:
    lda #PL_E_ARG
pfnErr:
    sta PL_S_ERR
    sec
    rts

//  pfNameArg -- kArg = PL_S_U, the name pfName built
pfNameArg:
    :PLPTR(kArg, PL_S_U)
    rts
//  pfTmpArg -- kArg = the temporary file's name
pfTmpArg:
    :PLPTR(kArg, pfTmpName)
    rts

//  pfRecord -- PL_S_FREC = the file kReuFindFile found: its size and FS offset; the
//  position 0
pfRecord:
    lda reuFsRemain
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
    rts

// ==========================================
//  pfSaveOpen -- the temporary file, PL_S_FCNT bytes (2 for an empty database: a file
//  has a size), open for the writes
// ==========================================
pfSaveOpen:
    jsr pfName
    bcs pfsRet
    jsr pfTmpArg                 // a temporary a save that stopped left
    jsr kReuDelete
    jsr pfTmpArg
    lda PL_S_FCNT
    sta kArg+2
    lda PL_S_FCNT+1
    sta kArg+3
    ora kArg+2
    bne pfsSize
    lda #2
    sta kArg+2
pfsSize:
    jsr kReuCreate
    bcs pfsDisk
    jsr pfTmpArg
    jsr kReuFindFile
    bcs pfsDisk
    jsr pfRecord
    clc
pfsRet:
    rts
pfsDisk:
    lda #PL_E_DISK
    bne pfnErr                   // always

// ==========================================
//  pfSaveDone -- the old file goes and the temporary takes its name; a read-only old
//  file stays, and the temporary goes instead
// ==========================================
pfSaveDone:
    jsr pfName
    bcs pfsRet
    jsr pfNameArg
    jsr kReuDelete
    bcc pfdRename
    lda kArg+6                   // not there is no error
    cmp #8
    bne pfdRename
    jsr pfTmpArg
    jsr kReuDelete
    lda #PL_E_RDONLY
    jmp pfnErr
pfdRename:
    jsr pfTmpArg
    lda #<PL_S_U
    sta kArg+2
    lda #>PL_S_U
    sta kArg+3
    jsr kReuRename
    bcs pfsDisk
    lda #0
    sta PL_S_DIRTY               // the database is the file's
    clc
    rts

// ==========================================
//  pfLoadOpen -- the program's file, its first line next
// ==========================================
pfLoadOpen:
    jsr pfName
    bcs pfsRet
    jsr pfNameArg
    jsr kReuFindFile
    bcc pfoFound
    lda #PL_E_NOFILE
    jmp pfnErr
pfoFound:
    lda #PL_DR_OLD               // every user predicate waits for the file's clauses
    jsr pfMarks
    jsr pfRecord
    lda #1
    sta PL_S_FLINE
    sta PL_S_FLINE0
    lda #0
    sta PL_S_FREST
    clc
    rts

//  pfLoadEnd -- no predicate waits for the file any more
pfLoadEnd:
    lda #0
//  pfMarks -- every user predicate's PL_DR_OLD bit set (A = PL_DR_OLD) or cleared (A = 0)
pfMarks:
    sta plzTmp
    lda plzDb
    clc
    adc #<PL_DB_REC_OFF
    sta plzPtr
    lda plzDb+1
    adc #>PL_DB_REC_OFF
    sta plzPtr+1
    ldx #PL_DB_RECS
pfmkNext:
    ldy #PL_DR_KEY
    lda (plzPtr),y
    cmp #$ff
    beq pfmkSkip
    ldy #PL_DR_ARITY
    lda (plzPtr),y
    bmi pfmkSkip                 // the library's
    and #<~PL_DR_OLD
    ora plzTmp
    sta (plzPtr),y
pfmkSkip:
    lda plzPtr
    clc
    adc #PL_DB_REC_SIZE
    sta plzPtr
    bcc pfmkCount
    inc plzPtr+1
pfmkCount:
    dex
    bne pfmkNext
    rts

// ==========================================
//  pfLoadNext -- the file's next clause in the line buffer, its lines joined by a
//  space and its comments gone. C=0: there is one; C=1: the end of the file (PL_S_ERR
//  = 0), or a clause too long for the buffer or not ended by the file's end
//  (PL_E_FSYN, PL_S_PLINE its line)
// ==========================================
pfLoadNext:
    lda #0
    sta PL_S_LLEN
    lda PL_S_FREST               // the buffer was read: what the reader left of it
    beq pflScan                  // is the next clause's start
    lda #0
    sta PL_S_FREST
    ldy #0
pflRest:
    lda (plzLP),y
    sta (dataPtr),y
    beq pflRested
    iny
    bne pflRest
pflRested:
    sty PL_S_LLEN
pflScan:
    ldy PL_S_LLEN
    lda #0
    sta (dataPtr),y
    jsr plLineEnds               // C=1: it ends a clause, or holds nothing (A = 0)
    bcc pflMore
    cmp #0
    bne pflReady
    lda #0                       // nothing: a blank or a comment line
    sta PL_S_LLEN
pflMore:
    jsr pfLine
    bcc pflScan
    lda PL_S_ERR
    bne pflErr
    lda PL_S_LLEN                // the end: nothing pending, or a clause left open
    beq pflEnd
pflOpen:
    lda #PL_E_FSYN
    sta PL_S_ERR
pflErr:
    lda PL_S_FLINE0
    sta PL_S_PLINE
pflEnd:
    sec
    rts
pflReady:
    lda #1
    sta PL_S_FREST
    clc
    rts

//  pfLine -- the file's next line after the buffer's PL_S_LLEN bytes (a space between
//  them), its leading spaces and its comment gone. C=1: the end of the file (PL_S_ERR = 0), or a line too
//  long for the buffer (PL_E_FSYN)
pfLine:
    lda PL_S_FREC                // the bytes left: size - pos
    sec
    sbc PL_S_FPOS
    sta plzTmpW
    lda PL_S_FREC+1
    sbc PL_S_FPOS+1
    sta plzTmpW+1
    ora plzTmpW
    bne pflnLeft
    sec                          // the end
    rts
pflnLeft:
    ldy PL_S_LLEN
    bne pflnJoin
    lda PL_S_FLINE               // the clause starts on this line
    sta PL_S_FLINE0
    jmp pflnRoom
pflnJoin:
    lda #$20                     // the line break
    sta (dataPtr),y
    iny
    sty PL_S_LLEN
pflnRoom:
    lda #128                     // the window: what fits, up to the buffer's last byte
    sec                          // (the byte after a line's text is looked at, and the
    sbc PL_S_LLEN                // NUL goes in its place)
    ldx plzTmpW+1
    bne pflnN
    cmp plzTmpW
    bcc pflnN
    lda plzTmpW
pflnN:
    sta plzTmp2                  // n bytes
    sei
    lda PL_S_FREC+2              // the FS offset of the position
    clc
    adc PL_S_FPOS
    sta reuFsPtr
    lda PL_S_FREC+3
    adc PL_S_FPOS+1
    sta reuFsPtr+1
    lda PL_S_FREC+4
    adc #0
    sta reuFsPtr+2
    lda plzTmp2
    sta kArg+6
    lda #0
    sta kArg+7
    lda dataPtr
    clc
    adc PL_S_LLEN
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    jsr kReuDmaRange
    cli
    lda PL_S_LLEN                // the scan: from the line's start to its end
    clc
    adc plzTmp2
    sta plzTmp                   // one past the window
    lda #$ff
    sta PL_S_TL                  // the comment's start ($FF: none)
    lda #0
    sta PL_S_WIK                 // 1 = inside quotes
    ldy PL_S_LLEN
pflnByte:
    cpy plzTmp
    bcs pflnNoEnd
    lda (dataPtr),y
    beq pflnNul                  // a NUL ends the line (CR NUL's, or padding)
    cmp #$0d
    bne pflnChar
    iny                          // CR NUL is the line's end; CR alone is the letter m
    cpy plzTmp
    bcs pflnNoEnd
    lda (dataPtr),y
    dey
    cmp #0
    bne pflnNext
    tya                          // the end: the CR and the NUL are consumed
    tax
    iny
    jmp pflnEnd
pflnChar:
    cmp #$27
    bne pflnPct
    lda PL_S_WIK
    eor #1
    sta PL_S_WIK
    jmp pflnNext
pflnPct:
    cmp #$25
    bne pflnNext
    lda PL_S_WIK
    bne pflnNext
    lda PL_S_TL
    bpl pflnNext
    sty PL_S_TL                  // a comment: the text ends here
pflnNext:
    iny
    jmp pflnByte
pflnNul:
    tya
    tax
    jmp pflnEnd
pflnNoEnd:
    lda plzTmp2                  // no end in the window: the file's last line, when
    cmp plzTmpW                  // the window took the rest of it
    bne pflnLong
    lda plzTmpW+1
    bne pflnLong
    ldx plzTmp
    dey
pflnEnd:                         // X = where the text ends, Y = its last byte consumed
    iny
    tya                          // the position moves past what the line took
    sec
    sbc PL_S_LLEN
    clc
    adc PL_S_FPOS
    sta PL_S_FPOS
    bcc pflnPos
    inc PL_S_FPOS+1
pflnPos:
    inc PL_S_FLINE
    lda PL_S_TL                  // the comment's start ends the text first
    bmi pflnCut
    tax
pflnCut:
    stx plzTmp                   // the text's end
    ldy PL_S_LLEN                // an indented line's leading spaces go
pflnLead:
    cpy plzTmp
    bcs pflnLed
    lda (dataPtr),y
    cmp #$20
    bne pflnLed
    iny
    bne pflnLead
pflnLed:
    tya                          // k spaces: the text moves k bytes down
    sec
    sbc PL_S_LLEN
    sta plzTmp2
    clc
    adc dataPtr
    sta plzPtr
    lda dataPtr+1
    adc #0
    sta plzPtr+1
    lda plzTmp
    sec
    sbc plzTmp2
    sta plzTmp
    ldy PL_S_LLEN
pflnMove:
    cpy plzTmp
    bcs pflnMoved
    lda (plzPtr),y
    sta (dataPtr),y
    iny
    bne pflnMove
pflnMoved:
    ldx plzTmp
    cpx #PL_LINE_MAX + 1         // the NUL must fit the buffer
    bcs pflnLong
    txa
    tay
    lda #0
    sta (dataPtr),y
    sty PL_S_LLEN
    clc
    rts
pflnLong:
    lda #PL_E_FSYN
    sta PL_S_ERR
    sec
    rts

// ==========================================
//  pfListArg -- listing's argument: unbound, all; an atom, that name's predicates;
//  Name/Arity, that one. C=1: none of those (PL_E_ARG)
// ==========================================
pfListArg:
    lda #$ff
    sta PL_S_FATOM
    sta PL_S_FARITY
    lda #0
    sta PL_S_OUTF
    lda #1
    jsr biArgD
    lda plzV+1
    and #>TAG_MASK
    beq pflaOk                   // unbound: all
    cmp #>TAG_ATM
    beq pflaName
    cmp #>TAG_STR
    bne pflaBad
    jsr plStrHdr                 // Name/Arity: plzIdx = its header cell
    lda plzV
    cmp #ATM_SLASH
    bne pflaBad
    lda plzV+1
    cmp #2 << 2
    bne pflaBad
    lda plzIdx
    sta plzTmpW
    lda plzIdx+1
    sta plzTmpW+1
    jsr plIdxInc                 // the name
    jsr plGetCell
    jsr plDeref
    lda plzV+1
    cmp #>TAG_ATM
    bne pflaBad
    lda plzV
    sta PL_S_FATOM
    lda plzTmpW                  // the arity: the header + 2
    sta plzIdx
    lda plzTmpW+1
    sta plzIdx+1
    jsr plIdxInc
    jsr plIdxInc
    jsr plGetCell
    jsr plDeref
    jsr plSmallInt
    bcs pflaBad
    sta PL_S_FARITY
    clc
    rts
pflaName:
    lda plzV
    sta PL_S_FATOM
pflaOk:
    clc
    rts
pflaBad:
    lda #PL_E_ARG
    jmp pfnErr

// ==========================================
//  pfArgKeep -- the name `run prolog <name>` left at the line buffer's start, kept at
//  the environment stack's start (no query runs before it is used, and the prelude's
//  asserts use the bitmap): up to 8 characters, to a space, a dot or the end
// ==========================================
pfArgKeep:
    jsr pfBits
    ldy #0
pfakCopy:
    lda (dataPtr),y
    beq pfakEnd
    cmp #$20
    beq pfakEnd
    cmp #$2e
    beq pfakEnd
    sta (plzPtr),y
    iny
    cpy #8
    bne pfakCopy
pfakEnd:
    lda #0
    sta (plzPtr),y
    rts

//  pfBits -- plzPtr = the environment stack's start, where the name is kept
pfBits:
    lda PL_S_EBASE
    sta plzPtr
    lda PL_S_EBASE+1
    sta plzPtr+1
    rts

// ==========================================
//  pfArgLine -- C=0: the kept name as the line "consult(<name>)." in the line buffer,
//  shown at a prompt as if typed; C=1: there is none
// ==========================================
pfArgLine:
    jsr pfBits
    ldy #0
    lda (plzPtr),y
    bne pfalGo
    sec
    rts
pfalGo:
    ldx #0
pfalHead:
    lda pfConsult,x
    beq pfalName
    sta (dataPtr),y
    iny
    inx
    bne pfalHead
pfalName:
    sty PL_S_LLEN
    ldy #0
pfalCopy:
    lda (plzPtr),y
    beq pfalTail
    sty plzTmp
    ldy PL_S_LLEN
    sta (dataPtr),y
    inc PL_S_LLEN
    ldy plzTmp
    iny
    bne pfalCopy
pfalTail:
    ldy PL_S_LLEN
    lda #$29                     // ")."
    sta (dataPtr),y
    iny
    lda #$2e
    sta (dataPtr),y
    iny
    lda #0
    sta (dataPtr),y
    ldy #0
    sta (plzPtr),y              // the name is used once
    jsr plPrompt
    lda dataPtr
    sta kPtr
    lda dataPtr+1
    sta kPtr+1
    jsr kPrintString
    lda #1                       // A != 0: a line to read
    clc
    rts

// ==========================================
//  pfHalt -- C=0: halt leaves; C=1: the database changed since a save or a load, and
//  this halt is the warning (PL_E_UNSAVED) -- the next one leaves
// ==========================================
pfHalt:
    lda PL_S_DIRTY
    cmp #1
    bne pfhLeave
    lda #$80
    sta PL_S_DIRTY
    lda #PL_E_UNSAVED
    sta PL_S_ERR
    sec
    rts
pfhLeave:
    clc
    rts

// ==========================================
//  pfFont -- prolog.fnt installed at start (the record only: the switch of prolog.inc's
//  plFontAssert/plFontRestore); a missing or short one is said, and nothing switches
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

// ==========================================
//  pfDbOpen -- prolog.db found, or made on the first run (fswrite.lib), and empty for
//  this session. C=1: no room for it in the filesystem -- said, and the task leaves
// ==========================================
pfDbOpen:
    :PLPTR(kArg, pfDbName)
    jsr kReuFindFile
    bcc pfdbFound
    :PLPTR(kArg, pfDbName)
    lda #<PL_DBF_SIZE
    sta kArg+2
    lda #>PL_DBF_SIZE
    sta kArg+3
    jsr kReuCreate
    bcs pfdbNone
    :PLPTR(kArg, pfDbName)
    jsr kReuFindFile
    bcs pfdbNone
pfdbFound:
    lda reuFsRemain              // the file record: its size and its FS offset
    sta PL_S_DBF
    lda reuFsRemain+1
    sta PL_S_DBF+1
    lda reuFsPtr
    sta PL_S_DBF+2
    lda reuFsPtr+1
    sta PL_S_DBF+3
    lda reuFsPtr+2
    sta PL_S_DBF+4
    lda #<PL_DBF_FIRST           // empty: the records start afresh
    sta PL_S_DBFREE
    lda #>PL_DBF_FIRST
    sta PL_S_DBFREE+1
    lda #0
    sta PL_S_DHOFF
    sta PL_S_DHOFF+1
    sta PL_S_DBGEN
    clc
    rts
pfdbNone:
    :PLPTR(kPtr, pfDbMiss)
    jsr kPrintString
    jsr kNewline
    sec
    rts

// ==========================================
//  the names and the messages
// ==========================================
pfExt:
    .byte $2e, $10, $0c, 0           // ".pl"
pfTmpName:
    .text "prolog.tmp"
    .byte 0
pfConsult:
    .text "consult("
    .byte 0
pfFontName:
    .text "prolog.fnt"
    .byte 0
pfDbName:
    .text "prolog.db"
    .byte 0
pfDbMiss:
    .text "? no room for prolog.db"
    .byte 0
pfGordonName:
    .text "gordon.fnt"
    .byte 0
pfFontMiss:
    .text "? no prolog.fnt"
    .byte 0
//  the messages, one per PL_E_* code from 1; pfMsg prints "? " before each
pfMsgTab:
    .word pfmMem, pfmAtoms, pfmTrail, pfmDeep, pfmVars, pfmDb
    .word pfmUnknown, pfmCall, pfmStack, pfmArg, pfmZero, pfmOvl
    .word pfmSyntax, pfmNoFile, pfmRdOnly, pfmDisk, pfmFName, pfmUnsaved, pfmDbFull
.assert "prolog: pfMsgTab has a message for every error code", (* - pfMsgTab) / 2, PL_E_LAST
pfmMem:
    .text "out of memory"
    .byte 0
pfmAtoms:
    .text "atom table full"
    .byte 0
pfmTrail:
    .text "trail full"
    .byte 0
pfmDeep:
    .text "term too deep"
    .byte 0
pfmVars:
    .text "too many variables"
    .byte 0
pfmDb:
    .text "predicate table full"
    .byte 0
pfmUnknown:
    .text "unknown predicate"
    .byte 0
pfmCall:
    .text "not callable"
    .byte 0
pfmStack:
    .text "stack full"
    .byte 0
pfmArg:
    .text "bad argument"
    .byte 0
pfmZero:
    .text "division by zero"
    .byte 0
pfmOvl:
    .text "overlay failed"
    .byte 0
pfmSyntax:
    .text "syntax error, line "
    .byte 0
pfmNoFile:
    .text "no such file"
    .byte 0
pfmRdOnly:
    .text "file is read-only"
    .byte 0
pfmDisk:
    .text "disk full"
    .byte 0
pfmFName:
    .text "bad file name"
    .byte 0
pfmUnsaved:
    .text "unsaved changes: halt again to leave"
    .byte 0
pfmDbFull:
    .text "database full"
    .byte 0

// ==========================================
//  get_char(C): the next key, not echoed: a one-character atom; RETURN is end_of_line,
//  RUN/STOP end_of_file; the cursor keys, DEL, HOME and INST are passed over. A built-in
//  of the piece's: it ends at a resident return helper (biRUnifyArg, biRErr)
// ==========================================
pfGetChar:
    jsr kReadKey
    cmp #0
    bne pgcGot
    lda #SYS_YIELD
    jsr syscall
    jmp pfGetChar
pgcGot:
    cmp #$83                     // RUN/STOP
    bne pgcNotStop
    lda #ATM_EOF
    bne pgcAtom
pgcNotStop:
    cmp #$81                     // RETURN
    bne pgcNotRet
    lda #ATM_EOL
    bne pgcAtom
pgcNotRet:
    cmp #$80
    bcc pgcChar
    cmp #$89
    bcc pfGetChar                // another of the kernel's special keys
pgcChar:
    sta PL_S_RDCH
    lda #0
    sta PL_S_RDCH+1
    :PLPTR(kPtr, PL_S_RDCH)
    jsr plAtomIntern             // C=1: the atom table is full
    bcc pgcAtom
    :PLERR(PL_E_ATOMS)
    jmp biRErr
pgcAtom:
    jsr plMkAtom
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #1
    jmp biRUnifyArg

//  put_char(C): print the one-character atom C
pfPutChar:
    lda #1
    jsr biArgD
    lda plzV+1
    cmp #>TAG_ATM
    bne pfpcBad
    lda plzV
    jsr plAtomSrcPtr
    ldy #1
    lda (srcPtr),y
    bne pfpcBad
    dey
    lda (srcPtr),y
    jsr kPrintChar
    jmp biRProceed
pfpcBad:
    jmp biRArgErr
