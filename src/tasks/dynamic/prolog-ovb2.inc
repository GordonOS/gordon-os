// ==========================================
//  prolog-ovb2.inc -- overlay B2: term construction, term_variables, '$bag', and the
//  character built-ins: get_char/1, put_char/1, and nl/0 and tab/1 to the output file
// ==========================================
//  Assembled at the window (tools/tasks.json "overlays"). One entry, plOvB2Entry, with
//  the built-in in A (PL_OB2_*), reached through the resident wrappers of the same names
//  less "Ov" (prolog-builtins.inc). A built-in here is a subroutine: it ends at a
//  resident return helper (biRProceed, biRFail, biRFailOrErr, biRErr, biRArgErr,
//  biRUnifyArg) that returns its action in A, and the wrapper acts on it (plBiAct).
//  Everything it calls is resident; the file streams' state (overlay C's) is in the main
//  block (PL_IO_OFF).

plOvB2Entry:
    asl
    tax
    lda plOvB2Tab+1,x
    pha
    lda plOvB2Tab,x
    pha
    rts
plOvB2Tab:
    .word biFunctorOv-1, biArgOv-1, biUnivOv-1, biCopyOv-1, biTermVarsOv-1, biBagOv-1
    .word pcGetChar-1, pcPutChar-1, pcNl-1, pcTab-1

// ==========================================
//  functor/3, arg/3, =../2, copy_term/2, term_variables/2
// ==========================================
biFunctorOv:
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
    :PLBCS(biRFailOrErr)
    lda PL_S_TV
    sta plzW
    lda #>TAG_INT
    sta plzW+1
    lda #3
    jmp biRUnifyArg
bfMake:
    lda #3                       // build: the arity must be a small number
    jsr biArgD
    jsr plSmallInt
    :PLBCS(biRArgErr)
    cmp #PL_S_ARGMAX
    :PLBCS(biRArgErr)
    sta PL_S_TV
    lda #2
    jsr biArgD
    lda PL_S_TV
    bne bfComp
    jsr plTagBit                 // arity 0: the name itself, which must be atomic
    and #$1c
    :PLBEQ(biRArgErr)
    jmp bfTerm
bfComp:
    lda plzV+1                   // a compound: its name must be an atom
    and #>TAG_MASK
    cmp #>TAG_ATM
    :PLBNE(biRArgErr)
    lda plzV
    ldx PL_S_TV
    jsr plMkFresh
    :PLBCS(biRErr)
bfTerm:
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #1
    jmp biRUnifyArg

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

biArgOv:
    lda #1
    jsr biArgD
    jsr plSmallInt
    :PLBCS(biRArgErr)
    sta PL_S_TV                  // N
    lda #2
    jsr biArgD
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_STR
    :PLBNE(biRArgErr)
    jsr plStrHdr
    jsr plHdrArity
    cmp PL_S_TV
    :PLBCC(biRFail)         // N past the arity
    lda PL_S_TV
    :PLBEQ(biRFail)         // N = 0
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
    jmp biRUnifyArg

//  T =.. L
biUnivOv:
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
    :PLBCS(biRErr)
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
    :PLBCS(biRErr)
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #2
    jmp biRUnifyArg
buMake:
    lda #2                       // build T from [Name | Args]
    jsr biArgD
    jsr plListHead               // plzV = Name, PL_S_GREST = Args
    :PLBCS(biRArgErr)
    lda plzV
    sta PL_S_TV
    lda plzV+1
    sta PL_S_TV+1
    jsr plListLen                // A = the length of Args
    :PLBCS(biRArgErr)
    cmp #PL_S_ARGMAX
    :PLBCS(biRArgErr)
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
    jmp biRUnifyArg
buComp:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_ATM
    :PLBNE(biRArgErr)
    lda plzV
    ldx PL_S_UARITY
    jsr plMkComp
    :PLBCS(biRErr)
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
    jmp biRUnifyArg

biCopyOv:
    lda #1
    jsr plGoalArg
    jsr plCopyValue
    :PLBCS(biRErr)
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #2
    jmp biRUnifyArg

biTermVarsOv:
    lda #0
    sta PL_S_CPYVN
    lda #1
    jsr plGoalArg
    jsr plTermVars
    :PLBCS(biRErr)
    lda #0
    jsr plVarList                // plzV = the list of them, from the first
    :PLBCS(biRErr)
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #2
    jmp biRUnifyArg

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
//  '$bag'(T, G, W, G1) and '$groups'(Pairs, Groups): bagof/3's helpers
// ==========================================
//  '$bag': G1 is G without its V^ prefixes, W the witness: w(V1, .., Vn) of the
//  variables of G1 that are neither in T nor bound by a ^ (the atom w when none is)
biBagOv:
    lda #0
    sta PL_S_CPYVN
    lda #1                       // the variables of T
    jsr plGoalArg
    jsr plTermVars
    :PLBCS(biRErr)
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
    :PLBCS(biRErr)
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
    :PLBCS(biRErr)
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
    :PLBCS(biRErr)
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
    :PLBCS(biRFailOrErr)
    lda #3
    jmp biRUnifyArg

// ==========================================
//  get_char(C): the next character of the input file, or the next key (not echoed): a
//  one-character atom; a line's end (RETURN, a file's CR NUL) is end_of_line, the
//  file's end or RUN/STOP end_of_file, the DEL key del (an atom like any other, made
//  when DEL is first pressed); the cursor keys, HOME and INST are passed over
// ==========================================
pcGetChar:
    lda PL_S_IOF
    lsr
    bcs pgcFile
pgcKey:
    jsr kReadKey
    cmp #0
    bne pgcGot
    lda #SYS_YIELD
    jsr syscall
    jmp pgcKey
pgcGot:
    cmp #$83                     // RUN/STOP
    bne pgcNotStop
pgcEof:
    lda #ATM_EOF
    bne pgcAtom
pgcNotStop:
    cmp #$81                     // RETURN
    bne pgcNotRet
pgcEol:
    lda #ATM_EOL
    bne pgcAtom
pgcNotRet:
    cmp #$80
    bcc pgcChar
    beq pgcDel                   // DEL ($80)
    cmp #$89
    bcc pgcKey                   // another of the kernel's special keys
pgcChar:
    sta PL_S_RDCH
    lda #0
    sta PL_S_RDCH+1
    :PLPTR(kPtr, PL_S_RDCH)
pgcIntern:
    jsr plAtomIntern             // C=1: the atom table is full
    bcc pgcAtom
    :PLERR(PL_E_ATOMS)
    jmp biRErr
pgcAtom:
    jmp pbAtomArg
pgcDel:
    :PLPTR(kPtr, pgcDelName)
    jmp pgcIntern
pgcDelName:
    .text "del"
    .byte 0
pgcFile:
    jsr pgcByte                  // C=1: the file's end
    bcs pgcEof
    cmp #0
    beq pgcFile                  // a NUL: padding, not text
    cmp #$0d
    bne pgcChar
    jsr pgcByte                  // CR NUL is a line's end; CR alone is the letter m
    bcs pgcM
    cmp #0
    beq pgcEol
    jsr pgcBack
pgcM:
    lda #$0d
    bne pgcChar                  // always

//  pgcByte -- the input file's next byte. C=1: none left
pgcByte:
    ldx #PL_IO_IN
    jsr pbIoPtr
    ldy #PL_S_FPOS - PL_S_FREC   // left: size - position
    lda (plzPtr2),y
    ldy #0
    cmp (plzPtr2),y
    ldy #PL_S_FPOS - PL_S_FREC + 1
    lda (plzPtr2),y
    ldy #1
    sbc (plzPtr2),y
    bcc pgbHave                  // position < size
    sec
    rts
pgbHave:
    sei
    ldy #2
    lda (plzPtr2),y
    ldy #PL_S_FPOS - PL_S_FREC
    clc
    adc (plzPtr2),y
    sta reuFsPtr
    ldy #3
    lda (plzPtr2),y
    ldy #PL_S_FPOS - PL_S_FREC + 1
    adc (plzPtr2),y
    sta reuFsPtr+1
    ldy #4
    lda (plzPtr2),y
    adc #0
    sta reuFsPtr+2
    lda #1
    sta kArg+6
    lda #0
    sta kArg+7
    :PLPTR(kPtr, PL_S_RDCH)
    jsr kReuDmaRange
    cli
    ldy #PL_S_FPOS - PL_S_FREC   // the position moves on
    lda (plzPtr2),y
    clc
    adc #1
    sta (plzPtr2),y
    iny
    lda (plzPtr2),y
    adc #0
    sta (plzPtr2),y
    lda PL_S_RDCH
    clc
    rts

//  pgcBack -- the input file's position one byte back
pgcBack:
    ldy #PL_S_FPOS - PL_S_FREC
    lda (plzPtr2),y
    sec
    sbc #1
    sta (plzPtr2),y
    iny
    lda (plzPtr2),y
    sbc #0
    sta (plzPtr2),y
    rts

// ==========================================
//  put_char(C), nl, tab(N): to the output file while one is open (nl, tab here only
//  then: the resident ones print to the screen)
// ==========================================
pcPutChar:
    lda #1
    jsr biArgD
    lda plzV+1
    cmp #>TAG_ATM
    bne pcpBad
    lda plzV
    jsr plAtomSrcPtr
    ldy #1
    lda (srcPtr),y
    bne pcpDel
    dey
    lda (srcPtr),y
    jsr pcOutOn
    jsr plPutc
pcOutOff:
    lda #0
    sta PL_S_OUTF
    jmp biRProceed
pcpBad:
    jmp biRArgErr

//  put_char(del): the character before the cursor rubbed out -- the cursor back one
//  place (to the end of the row above from a row's start), a space there, the cursor
//  back on it. The character was printed before, so the cursor wrapped past it then:
//  the space cannot scroll the screen. To a file it writes nothing.
pcpDel:
    ldy #3                       // the name, its NUL included
pcpdCmp:
    lda (srcPtr),y
    cmp pgcDelName,y
    bne pcpBad
    dey
    bpl pcpdCmp
    bit PL_S_IOF                 // $E0: the output is a file
    bmi pcpdDone
    jsr kGetCursor
    dex
    bpl pcpdBack
    tya
    beq pcpdDone                 // the screen's first place: nothing before it
    dey
    ldx #39
pcpdBack:
    stx PL_S_RDCH
    sty PL_S_RDCH+1
    jsr kSetCursor
    lda #$20
    jsr kPrintChar
    ldx PL_S_RDCH
    ldy PL_S_RDCH+1
    jsr kSetCursor
pcpdDone:
    jmp biRProceed

pcNl:
    jsr pcOutOn
    lda #$0d                     // the text files' line end: CR, NUL
    jsr plPutc
    lda #0
    jsr plPutc
    jmp pcOutOff

pcTab:
    lda #1
    jsr biArgD
    jsr plSmallInt
    bcs pcpBad
    tax
    jsr pcOutOn
pctbNext:
    txa
    beq pcOutOff
    pha
    lda #$20
    jsr plPutc
    pla
    tax
    dex
    jmp pctbNext

//  pcOutOn -- plPutc to the output file while one is open (PL_S_OUTF from PL_S_IOF); A kept
pcOutOn:
    pha
    lda PL_S_IOF
    and #$e0
    sta PL_S_OUTF
    pla
    rts

//  pbIoPtr -- plzPtr2 = the streams' state in the main block, plus X
pbIoPtr:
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

//  pbAtomArg -- unify the goal's first argument with the atom A
pbAtomArg:
    jsr plMkAtom
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #1
    jmp biRUnifyArg
