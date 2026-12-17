// ==========================================
//  prolog-ovr.inc -- overlay R: the reader (the lexer and the parser)
// ==========================================
//  Assembled at the window (tools/tasks.json "overlays"). Its one entry is plReadTermOv,
//  reached through the resident stub plReadTerm; it calls resident code only (the atom
//  table, the allocator, the term builders, the character classes and the operator
//  table in prolog-read.inc). The reader's own state is in the zero page window and the
//  shared scratch: nothing here is written to.

// ==========================================
//  plReadTerm -- one term, ended by the full stop
//  Out: C=0: plzV = the term; C=1: a syntax error
// ==========================================
plReadTermOv:
    lda #120
    jsr plParseExpr
    bcs plRtRet
    jsr plCurTok
    bcs plRtRet
    lda PL_S_TT
    cmp #TOK_DOT
    bne plRtErr
    jsr plAdvance
    clc
    rts
plRtErr:
    sec
plRtRet:
    rts

// ==========================================
//  plCurTok / plAdvance -- one-token lookahead
// ==========================================
plCurTok:
    lda PL_S_HAVETOK
    bne pctOk
    jsr plLex
    bcs pctErr
    lda #1
    sta PL_S_HAVETOK
pctOk:
    clc
    rts
pctErr:
    sec
    rts

plAdvance:
    lda #0
    sta PL_S_HAVETOK
    rts

// ==========================================
//  plLex -- the next token
//  Out: C=0: PL_S_TT = the type, PL_S_TV/PL_S_TV2 the value; C=1: a bad character
// ==========================================
plLex:
llSkip:
    jsr plLxChar
    beq llEnd
    cmp #$20
    bne llNotSp
    jsr plLxInc
    jmp llSkip
llNotSp:
    cmp #'%'
    bne llGo
    lda #0                       // a comment runs to the end of the line
    sta PL_S_TT
    clc
    rts
llEnd:
    lda #0
    sta PL_S_TT
    clc
    rts
llGo:
    cmp #'('
    bne llN1
    lda #TOK_LP
    jmp llSingle
llN1:
    cmp #')'
    bne llN2
    lda #TOK_RP
    jmp llSingle
llN2:
    cmp #'['
    bne llN3
    lda #TOK_LB
    jmp llSingle
llN3:
    cmp #']'
    bne llN4
    lda #TOK_RB
    jmp llSingle
llN4:
    cmp #PL_SCR_BAR              // the C64 has no '|' key: SHIFT+'+' gives $5D
    bne llN4a
    lda #TOK_BAR
    jmp llSingle
llN4a:
    cmp #PL_SCR_LBR              // the braces: prolog.fnt's glyphs (SHIFT+'*', '^')
    bne llN4b
    lda #TOK_LBR
    jmp llSingle
llN4b:
    cmp #PL_SCR_RBR
    bne llN5
    lda #TOK_RBR
    jmp llSingle
llN5:
    cmp #'.'
    bne llN6
    jsr plIsEnd                  // the end of the clause, or the start of a graphic run
    bcs llDot
    lda #'.'
    jmp llGraphic
llDot:
    lda #TOK_DOT
llSingle:
    sta PL_S_TT
    ldy #0                       // an operator or a term end follows
    cmp #TOK_RP
    beq llsTerm
    cmp #TOK_RB
    beq llsTerm
    cmp #TOK_RBR
    bne llsSet
llsTerm:
    iny
llsSet:
    sty PL_S_OPEXP
    jsr plLxInc
    clc
    rts
llN6:
    cmp #'-'
    bne llN7
    lda PL_S_OPEXP
    bne llN6Op                  // after a term '-' is the binary operator
    //  '-' with a digit after it is a negative number literal
    jsr plLxInc
    jsr plLxChar
    jsr plIsDig
    bcc *+5
    jmp llNegNum
    lda plzLP                  // not a number: a graphic run starting at '-'
    sec
    sbc #1
    sta plzLP
    bcc *+5
    jmp llGraphic
    dec plzLP+1
    jmp llGraphic
llN6Op:
    lda #'-'
    jmp llGraphic
//  llString -- "...": PL_S_TV = where its characters start, PL_S_TL = how many ("" is
//  one "); the parser reads them from the line
llString:
    jsr plLxInc
    lda plzLP
    sta PL_S_TV
    lda plzLP+1
    sta PL_S_TV+1
    ldx #0
llsLoop:
    jsr plLxChar
    beq llsErr                   // the line ended inside the quotes
    cmp #$22
    bne llsPut
    jsr plLxInc
    jsr plLxChar
    cmp #$22                     // a doubled quote
    bne llsEnd
llsPut:
    inx
    jsr plLxInc
    jmp llsLoop
llsEnd:
    stx PL_S_TL
    lda #TOK_STR
    jmp llTEnd
llsErr:
    sec
    rts

llN7:
    jsr plIsDig
    bcc *+5
    jmp llNum
    jsr plIsLower
    bcs llAtom
    cmp #$60
    beq llVar
    jsr plIsUpper
    bcs llVar
    cmp #$27
    bne *+5
    jmp llQuoted
    cmp #$22
    beq llString
    cmp #','                     // a solo atom: one character, never part of a run
    beq llSolo
    cmp #';'
    beq llSolo
    cmp #'!'
    beq llSolo
    jsr plIsGraphic
    bcc *+5
    jmp llGraphic
    sec
    rts

llSolo:
    sta PL_S_NAME
    lda #0
    sta PL_S_NAME+1
    lda #1
    sta plzTmp
    jsr plLxInc                  // the one character is the whole token
    jmp llAtomGo

//  a run of letters, digits and '_' -> an atom id
//  An operator's name leaves an operand expected; any other atom ends a term.
llAtom:
    jsr plLxName
    bcc *+5
    jmp llErr
llAtomGo:
    jsr plLxIntern
    bcc *+5
    jmp llErr
    lda PL_S_TV
    jsr plIsOp
    lda #1
    bcc llaSet
    lda #0
llaSet:
    sta PL_S_OPEXP
    lda #TOK_ATOM
    sta PL_S_TT
    clc
    rts

//  uppercase or '_' -> a variable: the name's address and length
llVar:
    jsr plLxName
    bcc *+5
    jmp llErr
    :PLPTR(PL_S_TV, PL_S_NAME)   // the name's address (the lexical value of a variable)
    lda plzTmp                   // the length (plLxName leaves it there)
    sta PL_S_TL
    lda #TOK_VAR                 // a variable ends a term
    jmp llTEnd

//  a graphic run -> an atom id (an operator: an operand follows)
llGraphic:
    jsr plLxGraph
    bcc *+5
    jmp llErr
    jsr plLxIntern
    bcc *+5
    jmp llErr
    lda #0
    sta PL_S_OPEXP
    lda #TOK_ATOM
    sta PL_S_TT
    clc
    rts

llErr:
    sec
    rts

// ==========================================
//  plLxName -- a run of letters, digits and '_' into PL_S_NAME (NUL-terminated)
//  Out: C=0: plzTmp = the length; C=1: too long or empty
// ==========================================
plLxName:
    ldx #0
llnLoop:
    jsr plLxChar
    beq llnDone
    cmp #$60                     // '_'
    beq llnPut
    jsr plIsLetter
    bcs llnPut
    jsr plIsDig
    bcc llnDone
    jsr plLxChar
llnPut:
    cpx #PL_S_NAME_MAX
    bcs llnErr
    sta PL_S_NAME,x
    inx
    jsr plLxInc
    jmp llnLoop
llnDone:
    txa
    beq llnErr
    lda #0
    sta PL_S_NAME,x
    stx plzTmp
    clc
    rts
llnErr:
    sec
    rts

//  plLxGraph -- a graphic run into PL_S_NAME, as long as it goes (ISO): =.. is one
//  token, and a '.' only ends a clause on its own (llN5)
plLxGraph:
    ldx #0
plgLoop:
    jsr plLxChar
    beq plgDone
    jsr plIsGraphic
    bcc plgDone
    cpx #PL_S_NAME_MAX
    bcs plgErr
    sta PL_S_NAME,x
    inx
    jsr plLxInc
    jmp plgLoop
plgDone:
    txa
    beq plgErr
    lda #0
    sta PL_S_NAME,x
    stx plzTmp
    clc
    rts
plgErr:
    sec
    rts

//  plLxIntern -- intern the name in PL_S_NAME: PL_S_TV = its atom id
plLxIntern:
    :PLPTR(kPtr, PL_S_NAME)
    jsr plAtomIntern
    bcs plxErr
    sta PL_S_TV
    clc
    rts
plxErr:
    sec
    rts

// ==========================================
//  llQuoted -- '...' atom; '' is one quote
// ==========================================
llQuoted:
    jsr plLxInc
    ldx #0
llqLoop:
    jsr plLxChar
    bne *+5    // the line ended inside the quotes
    jmp llErr
    cmp #$27
    bne llqPut
    jsr plLxInc
    jsr plLxChar
    cmp #$27                     // a doubled quote
    bne llqClose
    lda #$27
llqPut:
    cpx #PL_S_NAME_MAX
    bcc llqOk
    jmp llErr
llqOk:
    sta PL_S_NAME,x
    inx
    jsr plLxInc
    jmp llqLoop
llqClose:
    lda #0
    sta PL_S_NAME,x
    jsr plLxIntern
    bcc *+5
    jmp llErr
    lda #TOK_ATOM                // a quoted atom ends a term
//  llTEnd -- the token A, which ends a term: an operator comes next
llTEnd:
    sta PL_S_TT
    lda #1
    sta PL_S_OPEXP
    clc
    rts

// ==========================================
//  llNum / llNegNum -- a 32-bit value in PL_S_TV (low word), PL_S_TV2 (high word)
//  PL_S_TV2 is PL_S_TV + 2, so the loops below take the four bytes in turn: X runs
//  $FC .. $FF and PL_S_TV+4,x wraps round the zero page to PL_S_TV .. PL_S_TV+3.
// ==========================================
.assert "prolog: PL_S_TV2 follows PL_S_TV", PL_S_TV2, PL_S_TV + 2
llNegNum:
    jsr llDigGo
    jsr plNeg32
    jmp llNumT
llNum:
    jsr llDigGo
llNumT:
    lda #TOK_NUM                 // a number ends a term
    jmp llTEnd

//  the digits: value = value * 10 + d
llDigGo:
    lda #0
    sta PL_S_TV
    sta PL_S_TV+1
    sta PL_S_TV2
    sta PL_S_TV2+1
lldLoop:
    jsr plLxChar
    jsr plIsDig
    bcc lldDone
    sec
    sbc #$30
    sta plzTmp2                  // the digit
    jsr plMul10
    lda plzTmp2                  // + the digit
    ldx #$fc
    clc
lldAdd:
    adc PL_S_TV+4,x
    sta PL_S_TV+4,x
    lda #0
    inx
    bne lldAdd
    jsr plLxInc
    jmp lldLoop
lldDone:
    rts

//  plMul10 -- the 32-bit value in PL_S_TV/TV2 times 10: (x4 + x) x2, the copy of x in
//  PL_S_WNUM (the writer's and the evaluator's, neither running while the reader is)
plMul10:
    ldx #$fc
pm10Copy:
    lda PL_S_TV+4,x
    sta PL_S_WNUM+4,x
    inx
    bne pm10Copy
    jsr plShl32
    jsr plShl32                  // x4
    ldx #$fc
    clc
pm10Add:
    lda PL_S_TV+4,x
    adc PL_S_WNUM+4,x
    sta PL_S_TV+4,x
    inx
    bne pm10Add
    jmp plShl32                  // x2

//  plShl32 -- PL_S_TV/TV2 (the 32-bit value) shifted left one
plShl32:
    asl PL_S_TV
    rol PL_S_TV+1
    rol PL_S_TV2
    rol PL_S_TV2+1
    rts

//  plNeg32 -- PL_S_TV/TV2 (the 32-bit value) negated, two's complement: 0 - value
plNeg32:
    ldx #$fc
    sec
pn32Loop:
    lda #0
    sbc PL_S_TV+4,x
    sta PL_S_TV+4,x
    inx
    bne pn32Loop
    rts

// ==========================================
//  plLxChar -- A = the character at plzLP (0 at the end of the line); X kept
//  plLxInc  -- plzLP on by one
// ==========================================
plLxChar:
    stx plzTmp2
    ldy #0
    lda (plzLP),y
    php                          // ldx below would set Z from X, not from the character
    ldx plzTmp2
    plp
    rts

plLxInc:
    inc plzLP
    bne plLxIncD
    inc plzLP+1
plLxIncD:
    rts

//  plIsEnd -- C=1 when the '.' at plzLP ends the clause: the end of the line, a space
//  or a '%' follows it; X kept
plIsEnd:
    ldy #1
    lda (plzLP),y
    beq pieYes
    cmp #$20
    beq pieYes
    cmp #'%'
    beq pieYes
    clc
    rts
pieYes:
    sec
    rts

// ==========================================
//  plPushArg / plPopArg -- the argument stack (2 bytes an entry, the values)
//  plPushArg: plzV -> C=1 when the stack is full (PL_S_ERR = PL_E_DEEP)
//  PL_S_ARGSP is the byte index of the next free entry.
//  Clobbers: A, X
plPushArg:
    ldx PL_S_ARGSP
    cpx #2 * PL_S_ARGMAX
    bcs ppaFull
    lda plzV
    sta PL_S_ARGSTK,x
    lda plzV+1
    sta PL_S_ARGSTK+1,x
    inx
    inx
    stx PL_S_ARGSP
    clc
    rts
ppaFull:
    :PLERR(PL_E_DEEP)
    sec
    rts

plPopArg:
    ldx PL_S_ARGSP
    dex
    dex
    stx PL_S_ARGSP
    lda PL_S_ARGSTK,x
    sta plzV
    lda PL_S_ARGSTK+1,x
    sta plzV+1
    rts

// ==========================================
//  plVarRef -- the REF cell value for the variable named in PL_S_NAME
//  In:  PL_S_NAME = the name (NUL-terminated), PL_S_TL = its length
//  Out: C=0: plzV = the REF value; C=1: the heap is full (PL_E_MEM) or the term has
//       more named variables than the table holds (PL_E_VARS)
//  '_' alone is always a fresh variable; any other name keeps one cell per term. The
//  table is PL_S_VARMAX entries [name offset, cell lo, cell hi] and a pool their names
//  share (PL_S_VARNAMES); a name is compared in full (kStrcmp, exact).
// ==========================================
plVarRef:
    lda PL_S_TL
    cmp #1
    bne pvrLook
    lda PL_S_NAME
    cmp #$60
    :PLBEQ(pvrFresh)
pvrLook:
    lda PL_S_VBASE               // a read's names are its own: the query's come before
    sta PL_S_VLOOP               // 3 x the entry number
pvrLoop:
    lda PL_S_VLOOP
    cmp PL_S_VN
    bcs pvrNew
    tax
    lda PL_S_VAR,x               // srcPtr = the entry's name
    clc
    adc #<PL_S_VARNAMES
    sta srcPtr
    lda #>PL_S_VARNAMES
    adc #0
    sta srcPtr+1
    :PLPTR(kPtr, PL_S_NAME)
    lda #0
    sta kArg                     // exact compare: kArg must be set on every call
    jsr kStrcmp
    bne pvrNext
    ldx PL_S_VLOOP
    lda PL_S_VAR+1,x
    sta plzIdx
    lda PL_S_VAR+2,x
    sta plzIdx+1
    jmp plMkRefOk
pvrNext:
    lda PL_S_VLOOP
    clc
    adc #3
    sta PL_S_VLOOP
    jmp pvrLoop
pvrNew:
    cmp #3 * PL_S_VARMAX         // A = PL_S_VN: the table is full
    bcs pvrMany
    lda PL_S_VARTOP              // the name and its NUL must fit the pool
    sec
    adc PL_S_TL
    cmp #PL_S_VARPOOL + 1
    bcs pvrMany
    jsr plNewVar                 // plzIdx = a fresh unbound cell
    bcs pvrRet
    ldx PL_S_VN
    lda PL_S_VARTOP
    sta PL_S_VAR,x
    lda plzIdx
    sta PL_S_VAR+1,x
    lda plzIdx+1
    sta PL_S_VAR+2,x
    lda PL_S_VARTOP              // srcPtr = the name's place in the pool
    clc
    adc #<PL_S_VARNAMES
    sta srcPtr
    lda #>PL_S_VARNAMES
    adc #0
    sta srcPtr+1
    :PLPTR(kPtr, PL_S_NAME)      // kStrcpy: kPtr -> srcPtr
    jsr kStrcpy
    lda PL_S_VARTOP
    sec
    adc PL_S_TL
    sta PL_S_VARTOP
    lda PL_S_VN
    clc
    adc #3
    sta PL_S_VN
plMkRefOk:
    jsr plMkRef
    clc
pvrRet:
    rts
pvrMany:
    :PLERR(PL_E_VARS)
    sec
    rts
pvrFresh:
    jsr plNewVar
    bcs pvrRet
    jmp plMkRefOk

// ==========================================
//  plParseExpr -- precedence climbing
//  In:  A = the max precedence (x10)
//  Out: C=0: plzV = the term; C=1: a syntax error, or PL_S_ERR says why
// ==========================================
plParseExpr:
    tsx                          // the task's stack must have room for one more level
    cpx #PL_STACK_FLOOR
    bcc plPeDeep
    ldx PL_S_SDEPTH
    cpx #PL_S_SDMAX
    bcs plPeDeep
    sta PL_S_PR1
    lda PL_S_PMAX                // this level's slot holds the caller's max
    sta PL_S_PMAXSTK,x
    lda PL_S_PR1
    sta PL_S_PMAX
    inc PL_S_SDEPTH
    jsr plParsePrimary
    bcs plPeErr
plPeLoop:
    jsr plCurTok
    bcs plPeErr
    lda PL_S_TT
    cmp #TOK_ATOM
    bne plPeDone
    lda PL_S_TV
    cmp #ATM_COMMA
    beq plPeComma
    ldx #0                       // an infix operator
    jsr plOpFind
    bcs plPeDone
    sta plzTmp                   // its precedence
    cmp PL_S_PMAX
    beq plPeGo
    bcs plPeDone                 // above this level: the caller's
plPeGo:
    lda PL_S_TV
    sta PL_S_OPAT                // the operator's atom id
    lda plzTmp                   // its precedence
    cpx #OT_XFY                  // the type from plOpFind
    beq plPeRMax
    sec
    sbc #1
    bpl plPeRMax
    lda #0
plPeRMax:
    sta PL_S_PR1                 // the right side's max, over the frame push
    jsr plAdvance
    jsr plPushFrame              // (pmax, op, lhs)
    lda PL_S_PR1
    sta PL_S_PMAX
    jsr plParseExpr
    bcs plPeErr
    jsr plPopFrame               // plzW = lhs, PL_S_PMAX restored
    lda PL_S_OPAT
    jsr plMkOp2                  // op(lhs, rhs)
    bcs plPeErr
    jmp plPeLoop
plPeDone:
    dec PL_S_SDEPTH
    ldx PL_S_SDEPTH              // the caller's max again
    lda PL_S_PMAXSTK,x
    sta PL_S_PMAX
    clc
    rts
plPeDeep:
    :PLERR(PL_E_DEEP)
plPeErr:
    sec
    rts

//  plPeComma -- a conjunction, built top-down: ','(lhs, hole), then each further
//  element is either the last (it fills the hole) or the left side of a new ','
//  node that fills it. Only when the comma applies at this level (100 <= the max);
//  otherwise it is the caller's to handle. The chain's root is this level's
//  PL_S_CLHSSTK slot; the hole is on the task stack while an element is read, since
//  the element may hold a chain of its own.
plPeComma:
    lda PL_S_PMAX
    cmp #100
    bcc plPeDone                 // below the comma's level: not ours
    jsr plAdvance
    lda #ATM_COMMA
    jsr plMkHole                 // plzV = ','(lhs, hole), PL_S_CHAIN = the hole
    bcs plPeErr
    lda PL_S_SDEPTH              // this level's root slot: 2 x (the depth - 1)
    asl
    tax
    lda plzV
    sta PL_S_CLHSSTK-2,x
    lda plzV+1
    sta PL_S_CLHSSTK-1,x
plPcElem:
    lda PL_S_CHAIN+1             // the hole, over the element's own parse
    pha
    lda PL_S_CHAIN
    pha
    lda #99                      // the element: below the comma
    jsr plParseExpr
    pla
    sta PL_S_CHAIN
    pla
    sta PL_S_CHAIN+1
    bcs plPeErr
    jsr plCurTok
    bcs plPeErr
    lda PL_S_TT
    cmp #TOK_ATOM
    bne plPcLast
    lda PL_S_TV
    cmp #ATM_COMMA
    bne plPcLast
    jsr plAdvance                // another element: a node of its own fills the hole
    lda PL_S_CHAIN+1
    pha
    lda PL_S_CHAIN
    pha
    lda #ATM_COMMA
    jsr plMkHole                 // plzV = ','(element, hole'), PL_S_CHAIN = hole'
    pla
    sta plzIdx
    pla
    sta plzIdx+1
    bcs plPeErr
    jsr plPutCell                // the old hole holds the new node
    jmp plPcElem
plPcLast:
    lda PL_S_CHAIN               // the last element fills the hole
    sta plzIdx
    lda PL_S_CHAIN+1
    sta plzIdx+1
    jsr plPutCell
    lda PL_S_SDEPTH              // the chain is the term this level has read so far
    asl
    tax
    lda PL_S_CLHSSTK-2,x
    sta plzV
    lda PL_S_CLHSSTK-1,x
    sta plzV+1
    jmp plPeLoop

//  plPushFrame -- this level's frame = (PL_S_PMAX, PL_S_OPAT, plzV)
//  plPopFrame  -- PL_S_PMAX and PL_S_OPAT back, plzW = the saved left operand
//  A frame is 4 bytes at 4 x (the depth - 1); plParseExpr has checked the depth.
plPushFrame:
    jsr plFrameX
    lda PL_S_PMAX
    sta PL_S_SFRAME,x
    lda PL_S_OPAT
    sta PL_S_SFRAME+1,x
    lda plzV
    sta PL_S_SFRAME+2,x
    lda plzV+1
    sta PL_S_SFRAME+3,x
    rts

plPopFrame:
    jsr plFrameX
    lda PL_S_SFRAME,x
    sta PL_S_PMAX
    lda PL_S_SFRAME+1,x
    sta PL_S_OPAT
    lda PL_S_SFRAME+2,x
    sta plzW
    lda PL_S_SFRAME+3,x
    sta plzW+1
    rts

plFrameX:
    lda PL_S_SDEPTH
    asl
    asl
    tax
    dex
    dex
    dex
    dex
    rts

// ==========================================
//  plParsePrimary -- a prefix operator, then an atom, a variable, a number, a
//  parenthesised expression or a list
//  Out: C=0: plzV = the term; C=1: a syntax error
// ==========================================
plParsePrimary:
    jsr plCurTok
    bcc ppPrimGo
    rts                          // a bad character: C=1
ppPrimGo:
    lda PL_S_TT
    cmp #TOK_ATOM
    bne ppN1
    jmp ppAtom
ppN1:
    cmp #TOK_VAR
    bne ppN2
    jmp ppVar
ppN2:
    cmp #TOK_NUM
    bne ppN3
    jmp ppNum
ppN3:
    cmp #TOK_LP
    bne ppN4
    jmp ppParen
ppN4:
    cmp #TOK_LB
    bne ppN5
    jmp ppList
ppN5:
    cmp #TOK_LBR
    bne ppN6
    jmp ppBrace
ppN6:
    cmp #TOK_STR
    beq ppString
ppPrimErr:
    sec
    rts

//  ppString -- "..." is '[]'(C1, .., Cn), a character code each: the writer prints it
//  as text; "" is []
ppString:
    lda PL_S_TL
    bne ppsGo
    lda #ATM_NIL
    jsr plMkAtom
    jmp ppsAdv
ppsGo:
    cmp #64                      // a compound holds 63 arguments
    bcs ppPrimErr
    tax
    lda #ATM_NIL
    jsr plMkComp                 // plzIdx = the header cell
    bcs ppPrimErr
    jsr plMkSave
ppsLoop:                         // the characters again, from the line
    ldy #0
    lda (PL_S_TV),y
    cmp #$22
    bne ppsPut
    jsr ppsInc                   // "" is one "
ppsPut:
    sta plzV
    lda #>TAG_INT
    sta plzV+1
    jsr plIdxInc
    jsr plPutCell
    jsr ppsInc
    dec PL_S_TL
    bne ppsLoop
    jsr plMkDone                 // plzV = the string
ppsAdv:
    jsr plAdvance
    clc
    rts
ppsInc:
    inc PL_S_TV
    bne *+4
    inc PL_S_TV+1
    rts

ppAtom:
    lda PL_S_TV
    ldx #1                       // a prefix operator?
    jsr plOpFind
    bcs ppPlainAtom
    ldy PL_S_TV                  // A = its precedence, X = its type
    sty PL_S_OPAT
    cpx #OT_FY
    beq ppPreMax
    sec
    sbc #1
    bpl ppPreMax
    lda #0
ppPreMax:
    sta PL_S_PR1                 // the operand's max, over the frame push
    jsr plAdvance
    jsr plPushFrame
    lda PL_S_PR1
    sta PL_S_PMAX
    jsr plParseExpr
    bcc *+5
    jmp ppErr
    jsr plPopFrame               // restores the level (its lhs word is unused)
    lda plzV
    sta PL_S_PR1
    lda plzV+1
    sta PL_S_PR1+1
    lda PL_S_OPAT
    ldx #1                       // op(x): arity 1
    jsr plMkComp
    bcc *+5
    jmp ppErr
    jsr plMkSave
    jmp plMkLast                 // the operand into the argument cell, plzV = op(x)
//  ppPlainAtom -- an atom on its own, or a functor with an argument list
ppPlainAtom:
    lda PL_S_TV
    sta PL_S_ARGID
    jsr plMkAtom
    jsr plAdvance
    jsr plCurTok
    bcc *+5
    jmp ppErr
    lda PL_S_TT
    cmp #TOK_LP
    bne ppAtomDone
    jmp ppArgs
ppAtomDone:
    clc
    rts

//  ppArgs -- a functor's argument list, '(' ... ')'
//  The functor's atom id and the argument count are on the task stack, so a compound
//  inside an argument cannot overwrite them; the values are on the argument stack.
ppArgs:
    lda PL_S_ARGID
    pha
    lda #0
    pha                          // the count
    jsr plAdvance                // the '('
ppArgLoop:
    lda #99                      // an argument binds tighter than ',' (100)
    jsr plParseExpr
    bcc *+5
    jmp ppArgErr2
    jsr plPushArg
    bcc *+5
    jmp ppArgErr2
    tsx
    inc $0101,x
    lda $0101,x
    cmp #PL_S_ARGMAX
    bcc *+5
    jmp ppArgErr2
    jsr plCurTok
    bcc *+5
    jmp ppArgErr2
    lda PL_S_TT
    cmp #TOK_ATOM
    bne ppArgEnd
    lda PL_S_TV
    cmp #ATM_COMMA
    bne ppArgEnd
    jsr plAdvance
    jmp ppArgLoop
ppArgEnd:
    lda PL_S_TT
    cmp #TOK_RP
    beq *+5
    jmp ppArgErr2
    jsr plAdvance
    tsx
    lda $0101,x
    sta PL_S_ARGC
    pla                          // the count
    pla                          // the functor's atom id
    sta PL_S_ARGID
    lda PL_S_ARGC
    clc
    adc #1                       // the header and its arguments
    jsr plAllocCells
    bcc *+5
    jmp ppErr
    lda plzIdx
    sta PL_S_ARGHDR
    lda plzIdx+1
    sta PL_S_ARGHDR+1
    lda PL_S_ARGID
    ldx PL_S_ARGC
    jsr plHdrWord
    jsr plPutCell
    jsr plMkStr                  // plzIdx is the header cell
    lda plzV
    sta PL_S_PR1
    lda plzV+1
    sta PL_S_PR2
ppArgFill:
    lda PL_S_ARGC
    beq ppArgDone
    lda PL_S_ARGHDR              // the last argument cell: header + the count
    clc
    adc PL_S_ARGC
    sta plzIdx
    lda PL_S_ARGHDR+1
    adc #0
    sta plzIdx+1
    jsr plPopArg                 // the values were pushed in order: the top is the last
    jsr plPutCell
    dec PL_S_ARGC
    jmp ppArgFill
ppArgDone:
    lda PL_S_PR1
    sta plzV
    lda PL_S_PR2
    sta plzV+1
    clc
    rts
ppArgErr2:
    pla                          // drop the count
    pla                          // and the functor
ppArgErr:
    sec
    rts

ppVar:
    jsr plVarRef
    bcc *+5
    jmp ppErr
    jsr plAdvance
    clc
    rts
ppNum:
    lda PL_S_TV
    sta plzV
    lda PL_S_TV+1
    sta plzV+1
    lda PL_S_TV2
    sta plzW
    lda PL_S_TV2+1
    sta plzW+1
    jsr plMkNum
    bcc *+5
    jmp ppErr
    jsr plAdvance
    clc
    rts
ppParen:
    jsr plAdvance
    lda #TOK_RP
//  plPClose -- a term at the top precedence, then the closing token A
//  Out: C=0: plzV = the term, the closer read; C=1: a syntax error
plPClose:
    pha                          // the closer, over the parse (which can nest)
    lda #120
    jsr plParseExpr
    bcs prcPop
    jsr plCurTok
    bcs prcPop
    pla
    cmp PL_S_TT
    bne prcErr
    jsr plAdvance
    clc
    rts
prcPop:
    pla
prcErr:
    sec
    rts
//  ppBrace -- { T }: the term '{}'(T), T read at the top precedence (a DCG body's
//  plain goals are written so); {} alone is the atom {}
ppBrace:
    jsr plAdvance                // '{'
    jsr plCurTok
    bcc *+5
    jmp ppErr
    lda PL_S_TT
    cmp #TOK_RBR
    bne ppBrGo
    jsr plAdvance
    lda #ATM_CURLY
    jsr plMkAtom
    clc
    rts
ppBrGo:
    lda #TOK_RBR
    jsr plPClose
    bcs prcErr
    lda plzV                     // T, the argument plMkLast stores
    sta PL_S_PR1
    lda plzV+1
    sta PL_S_PR1+1
    lda #ATM_CURLY
    ldx #1
    jsr plMkComp                 // plzV = '{}'(_), plzIdx = its header
    bcs prcErr
    jsr plMkSave
    jmp plMkLast                 // T into the argument cell, plzV = '{}'(T)
//  ppList -- [e1, e2, ... | tail], built top-down: each element is a '.'(e, hole)
//  node whose hole the next node, the tail or [] fills. The list's root and its open
//  hole live on the task stack while the elements are read (an element may hold a
//  list of its own): after tsx, $0101,x/$0102,x are the hole (hi, lo) and
//  $0103,x/$0104,x the root (hi, lo).
ppList:
    jsr plAdvance                // '['
    jsr plCurTok
    bcc *+5
    jmp ppErr
    lda PL_S_TT
    cmp #TOK_RB
    bne ppLstGo
    jsr plAdvance                // [] is the atom []
    lda #ATM_NIL
    jsr plMkAtom
    clc
    rts
ppLstGo:
    lda #99
    jsr plParseExpr
    bcc *+5
    jmp ppErr
    lda #ATM_DOT
    jsr plMkHole                 // plzV = '.'(e1, hole), PL_S_CHAIN = the hole
    bcc *+5
    jmp ppErr
    lda plzV                     // the root
    pha
    lda plzV+1
    pha
    lda PL_S_CHAIN               // the open hole
    pha
    lda PL_S_CHAIN+1
    pha
ppLstNext:
    jsr plCurTok
    bcs ppLstErr4
    lda PL_S_TT
    cmp #TOK_ATOM
    bne ppLstTail
    lda PL_S_TV
    cmp #ATM_COMMA
    bne ppLstTail
    jsr plAdvance                // another element: its node fills the open hole
    lda #99
    jsr plParseExpr
    bcs ppLstErr4
    lda #ATM_DOT
    jsr plMkHole
    bcs ppLstErr4
    jsr ppLstFill                // the open hole holds the new node
    tsx                          // ... whose own hole is the open one now
    lda PL_S_CHAIN
    sta $0102,x
    lda PL_S_CHAIN+1
    sta $0101,x
    jmp ppLstNext
ppLstTail:
    lda PL_S_TT
    cmp #TOK_BAR
    beq ppLstBar
    cmp #TOK_RB
    bne ppLstErr4
    jsr plAdvance
    lda #ATM_NIL                 // a proper list: its last hole is []
    jsr plMkAtom
    jmp ppLstClose
ppLstBar:
    jsr plAdvance
    lda #99
    jsr plParseExpr
    bcs ppLstErr4
    jsr plCurTok
    bcs ppLstErr4
    lda PL_S_TT
    cmp #TOK_RB
    bne ppLstErr4
    jsr plAdvance
ppLstClose:
    jsr ppLstFill                // the tail fills the last hole
    pla
    pla
    pla
    sta plzV+1
    pla
    sta plzV
    clc
    rts
ppLstErr4:
    pla
    pla
    pla
    pla
    sec
    rts

//  ppLstFill -- the open hole (on the stack, above this call's return address) := plzV
ppLstFill:
    tsx
    lda $0104,x
    sta plzIdx
    lda $0103,x
    sta plzIdx+1
    jmp plPutCell

ppErr:
    sec
ppRet:
    rts
