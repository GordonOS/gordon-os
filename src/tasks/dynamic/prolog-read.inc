// ==========================================
//  prolog-read.inc -- the reader: screen codes to terms
// ==========================================
//  The line in the task's data buffer (kReadString's buffer) is lexed and parsed with
//  the fixed operator table of docs/plans/prolog.md section 2.1. A term is heap cells
//  (prolog-data.inc): an atom is its id, a variable is a REF to a fresh cell (one cell
//  per name in the term, '_' always fresh), a number is canonical (plMkNum), and a
//  list is '.'/2 chains ending in the atom [].
//
//  Tokens: PL_S_TT is the type, PL_S_TV/PL_S_TV2 the value. The input pointer is
//  plzLP, a zero page address so the lexer reads it through (zp),y. C=1 from a reader
//  routine is a syntax error; PL_S_PLINE is the line.
//
//  The parser is precedence climbing over a frame stack in the scratch (PL_S_SFRAME,
//  48 frames of [max, operator atom, left operand]): a level costs its 2-byte jsr
//  return address on the task stack, 96 of the 256 bytes at full depth. The cap is a
//  guard -- 48 levels is more nesting than a 127-character line can name. Each level
//  keeps its own max precedence and its own ',' chain left side (PL_S_PMAXSTK,
//  PL_S_CLHSSTK), so a nested term leaves its caller's alone, and the ',' chain itself
//  is iterative: a conjunction of any length costs no depth and comes out left-leaning.
//
//  A functor's arguments and a list's elements go on the argument stack (PL_S_ARGSTK)
//  and are assembled into cells when the closing bracket is read; the counts for each
//  level live on the task stack, so a nested term pops only its own values.

.const TOK_END  = 0
.const TOK_ATOM = 1
.const TOK_VAR  = 2
.const TOK_NUM  = 3
.const TOK_LP   = 4
.const TOK_RP   = 5
.const TOK_LB   = 6
.const TOK_RB   = 7
.const TOK_BAR  = 8
.const TOK_DOT  = 9

//  the screen codes the reader's characters are: the C64 has no '|' key, so the bar
//  is $5D (the vertical bar glyph gordon.fnt has there); the brackets are $1B and $1D
.const PL_SCR_BAR = $5d
.const PL_SCR_LB  = $1b
.const PL_SCR_RB  = $1d

//  the operator table: 1 = xfx, 2 = xfy, 3 = yfx, 4 = fy, 5 = fx
.const OT_XFX = 1
.const OT_XFY = 2
.const OT_YFX = 3
.const OT_FY  = 4
.const OT_FX  = 5

.const PL_OPCOUNT = 24

// ==========================================
//  plReadInit -- the reader's start state: the line in the task's data buffer
// ==========================================
plReadInit:
    lda dataPtr
    sta plzLP
    lda dataPtr+1
    sta plzLP+1
    lda #1
    sta PL_S_PLINE
    lda #0
    sta PL_S_HAVETOK
    sta PL_S_VN
    sta PL_S_SDEPTH
    sta PL_S_OPEXP               // the line starts where a term is expected
    lda #<PL_S_ARGSTK
    sta PL_S_ARGSP
    lda #>PL_S_ARGSTK
    sta PL_S_ARGSP+1
    rts

// ==========================================
//  plReadTerm -- one term, ended by the full stop
//  Out: C=0: plzV = the term; C=1: a syntax error
// ==========================================
plReadTerm:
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
    bne llN5
    lda #TOK_BAR
    jmp llSingle
llN5:
    cmp #'.'
    bne llN6
    lda #TOK_DOT
llSingle:
    sta PL_S_TT
    ldy #0                       // an operator or a term end follows
    cmp #TOK_RP
    beq llsTerm
    cmp #TOK_RB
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
    lda #1                       // a variable ends a term
    sta PL_S_OPEXP
    lda #TOK_VAR
    sta PL_S_TT
    clc
    rts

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

//  plLxGraph -- a graphic run into PL_S_NAME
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
    lda #1                       // a quoted atom ends a term
    sta PL_S_OPEXP
    lda #TOK_ATOM
    sta PL_S_TT
    clc
    rts

// ==========================================
//  llNum / llNegNum -- a 32-bit value in PL_S_TV (low word), PL_S_TV2 (high word)
// ==========================================
llNum:
    lda #0
    sta PL_S_PR1                 // positive
    jsr llDigGo
    clc
    rts
llNegNum:
    lda #1
    sta PL_S_PR1
    jsr llDigGo
    jsr plNeg32
    clc
    rts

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
    lda PL_S_TV                  // + the digit
    clc
    adc plzTmp2
    sta PL_S_TV
    lda PL_S_TV+1
    adc #0
    sta PL_S_TV+1
    lda PL_S_TV2
    adc #0
    sta PL_S_TV2
    lda PL_S_TV2+1
    adc #0
    sta PL_S_TV2+1
    jsr plLxInc
    jmp lldLoop
lldDone:
    lda #1                       // a number ends a term
    sta PL_S_OPEXP
    lda #TOK_NUM
    sta PL_S_TT
    rts

//  plMul10 -- the 32-bit value in PL_S_TV/TV2 times 10 (x8 + x + x)
plMul10:
    lda PL_S_TV                  // PR1/PR2 = the value
    sta PL_S_PR1
    lda PL_S_TV+1
    sta PL_S_PR1+1
    lda PL_S_TV2
    sta PL_S_PR2
    lda PL_S_TV2+1
    sta PL_S_PR2+1
    jsr plShl32
    jsr plShl32
    jsr plShl32                  // x8
    lda PL_S_TV
    clc
    adc PL_S_PR1
    sta PL_S_TV
    lda PL_S_TV+1
    adc PL_S_PR1+1
    sta PL_S_TV+1
    lda PL_S_TV2
    adc PL_S_PR2
    sta PL_S_TV2
    lda PL_S_TV2+1
    adc PL_S_PR2+1
    sta PL_S_TV2+1
    lda PL_S_TV                  // + the value again = x10
    clc
    adc PL_S_PR1
    sta PL_S_TV
    lda PL_S_TV+1
    adc PL_S_PR1+1
    sta PL_S_TV+1
    lda PL_S_TV2
    adc PL_S_PR2
    sta PL_S_TV2
    lda PL_S_TV2+1
    adc PL_S_PR2+1
    sta PL_S_TV2+1
    rts

//  plShl32 -- PL_S_TV/TV2 (the 32-bit value) shifted left one
plShl32:
    asl PL_S_TV
    rol PL_S_TV+1
    rol PL_S_TV2
    rol PL_S_TV2+1
    rts

//  plNeg32 -- PL_S_TV/TV2 (the 32-bit value) negated, two's complement
plNeg32:
    lda PL_S_TV
    eor #$ff
    clc
    adc #1
    sta PL_S_TV
    lda PL_S_TV+1
    eor #$ff
    adc #0
    sta PL_S_TV+1
    lda PL_S_TV2
    eor #$ff
    adc #0
    sta PL_S_TV2
    lda PL_S_TV2+1
    eor #$ff
    adc #0
    sta PL_S_TV2+1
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

// ==========================================
//  the character classes: C = 1 when A is one
// ==========================================
plIsDig:
    cmp #$30
    bcc pidNo
    cmp #$3a
    bcs pidNo
    sec
    rts
pidNo:
    clc
    rts

plIsLower:
    cmp #$01
    bcc pilNo
    cmp #$1b
    bcs pilNo
    sec
    rts
pilNo:
    clc
    rts

plIsUpper:
    cmp #$41
    bcc piuNo
    cmp #$5b
    bcs piuNo
    sec
    rts
piuNo:
    clc
    rts

plIsLetter:
    cmp #$60
    beq pilrYes                  // '_' is a letter inside an identifier
    jsr plIsLower
    bcs pilrYes
    jmp plIsUpper
pilrYes:
    sec
    rts

//  plIsGraphic -- a graphic character, the alphabet of a symbolic atom; A and X kept
plIsGraphic:
    sta plzTmp2
    ldy #0
pigLoop:
    lda plGraphic,y
    beq pigNo
    cmp plzTmp2
    beq pigYes
    iny
    jmp pigLoop
pigYes:
    lda plzTmp2
    sec
    rts
pigNo:
    lda plzTmp2
    clc
    rts

// ==========================================
//  plPushArg / plPopArg -- the argument stack (2 bytes an entry, the values)
//  Clobbers: A, Y, plzPtr
plPushArg:
    lda PL_S_ARGSP
    sta plzPtr
    lda PL_S_ARGSP+1
    sta plzPtr+1
    ldy #0
    lda plzV
    sta (plzPtr),y
    iny
    lda plzV+1
    sta (plzPtr),y
    lda PL_S_ARGSP
    clc
    adc #2
    sta PL_S_ARGSP
    lda PL_S_ARGSP+1
    adc #0
    sta PL_S_ARGSP+1
    rts

plPopArg:
    lda PL_S_ARGSP
    sec
    sbc #2
    sta PL_S_ARGSP
    lda PL_S_ARGSP+1
    sbc #0
    sta PL_S_ARGSP+1
    lda PL_S_ARGSP
    sta plzPtr
    lda PL_S_ARGSP+1
    sta plzPtr+1
    ldy #0
    lda (plzPtr),y
    sta plzV
    iny
    lda (plzPtr),y
    sta plzV+1
    rts

//  plIsOp -- C=1 when atom A is in the operator table (either kind)
//  Clobbers: A, Y, plzTmp
plIsOp:
    sta plzTmp
    ldy #0
pioLoop:
    lda plOpIds,y
    cmp plzTmp
    beq pioYes
    iny
    cpy #PL_OPCOUNT
    bcc pioLoop
    clc
    rts
pioYes:
    sec
    rts

//  plOpFind -- the operator table lookup by atom id
//  In:  A = the atom id, X = 0 for an infix operator, 1 for a prefix one
//  Out: C=0: A = the precedence (x10), X = the type; C=1: not an operator
// ==========================================
plOpFind:
    sta plzTmp
    stx plzTmp2
    ldy #0
pofLoop:
    lda plOpIds,y
    cmp plzTmp
    bne pofNext
    lda plOpTypeTab,y
    ldx plzTmp2
    beq pofInfix
    cmp #OT_FY
    beq pofYes
    cmp #OT_FX
    beq pofYes
    jmp pofNext
pofInfix:
    cmp #OT_FY
    beq pofNext
    cmp #OT_FX
    beq pofNext
pofYes:
    ldx plOpTypeTab,y            // X = the type, A = the precedence
    lda plOpPrecTab,y
    clc
    rts
pofNext:
    iny
    cpy #PL_OPCOUNT
    bcc pofLoop
    sec
    rts

// ==========================================
//  plVarRef -- the REF cell value for the variable named in PL_S_NAME
//  In:  PL_S_NAME = the name (NUL-terminated), PL_S_TL = its length
//  Out: C=0: plzV = the REF value; C=1: the variable table or the heap is full
//  '_' alone is always a fresh variable; any other name keeps one cell per term.
// ==========================================
plVarRef:
    lda PL_S_TL
    cmp #1
    bne pvrLook
    lda PL_S_NAME
    cmp #$60
    beq pvrNew
pvrLook:
    lda #0
    sta PL_S_VLOOP               // the entry number
pvrLoop:
    lda PL_S_VLOOP
    cmp PL_S_VN
    bcs pvrNew
    jsr plVarEnt                 // plzPtr = the entry's address
    :PLPTR(kPtr, PL_S_NAME)      // compare the names with kStrcmp (exact)
    lda plzPtr
    sta srcPtr
    lda plzPtr+1
    sta srcPtr+1
    lda #0
    sta kArg
    jsr kStrcmp
    bne pvrNext
    ldy #16                      // the cell index
    lda (plzPtr),y
    sta plzIdx
    iny
    lda (plzPtr),y
    sta plzIdx+1
    jsr plMkRef
    clc
    rts
pvrNext:
    inc PL_S_VLOOP
    jmp pvrLoop
pvrNew:
    lda #1                       // a fresh variable: one cell, a REF to itself
    jsr plAllocCells
    bcs pvrFull
    jsr plMkRef
    jsr plPutCell
    lda PL_S_TL                  // '_' alone is not remembered
    cmp #1
    bne pvrAdd
    lda PL_S_NAME
    cmp #$60
    beq pvrDone
pvrAdd:
    lda PL_S_VN
    cmp #PL_S_VARMAX
    bcs pvrDone
    jsr plVarEnt                 // plzPtr = the new entry
    :PLPTR(kPtr, PL_S_NAME)      // copy the name into it (kStrcpy: kPtr -> srcPtr)
    lda plzPtr
    sta srcPtr
    lda plzPtr+1
    sta srcPtr+1
    jsr kStrcpy
    ldy #16
    lda plzIdx
    sta (plzPtr),y
    iny
    lda plzIdx+1
    sta (plzPtr),y
    inc PL_S_VN
pvrDone:
    clc
    rts
pvrFull:
    sec
    rts

//  plVarEnt -- plzPtr = the address of variable entry PL_S_PR1 (18 bytes each)
plVarEnt:
    lda PL_S_VLOOP
    asl
    asl
    asl
    asl                          // 16 * n
    sta plzTmp
    lda PL_S_VLOOP
    asl
    clc
    adc plzTmp                   // 18 * n
    sta plzTmp
    lda #<PL_S_VAR
    clc
    adc plzTmp
    sta plzPtr
    lda #>PL_S_VAR
    adc #0
    sta plzPtr+1
    rts

// ==========================================
//  plParseExpr -- precedence climbing
//  In:  A = the max precedence (x10)
//  Out: C=0: plzV = the term; C=1: a syntax error
// ==========================================
plParseExpr:
    ldx PL_S_SDEPTH              // this level's slot holds the caller's max
    sta PL_S_PR1
    lda PL_S_PMAX
    sta PL_S_PMAXSTK,x
    lda PL_S_PR1
    sta PL_S_PMAX
    inc PL_S_SDEPTH
    lda PL_S_SDEPTH
    cmp #PL_S_SDMAX
    bcs plPeErr
    jsr plParsePrimary
    bcs plPeErr
plPeLoop:
    jsr plCurTok
    bcs plPeErr
    lda PL_S_TT
    cmp #TOK_ATOM
    bne plPeDone
    lda PL_S_TV
    cmp PL_S_ATOM_COMMA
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
    bcs plPeErr
    lda PL_S_PR1
    sta PL_S_PMAX
    jsr plParseExpr
    bcs plPeErr
    jsr plPopFrame               // plzW = lhs, PL_S_PMAX restored
    jsr plPeApply                // X=0: lhs is in plzW
    bcs plPeErr
    jmp plPeLoop
plPeDone:
    dec PL_S_SDEPTH
    ldx PL_S_SDEPTH              // the caller's max again
    lda PL_S_PMAXSTK,x
    sta PL_S_PMAX
    clc
    rts
plPeErr:
    sec
    rts

//  plPeComma -- a conjunction: ',' chains iteratively, so a body costs no parser depth
//  Only when the comma applies at this level (100 <= the max); otherwise it is the
//  caller's to handle. The chain is left-leaning (a, b, c -> ','(','(a, b), c)), which
//  writeq prints back as a, b, c: the operator's xfy limits leave both sides unwrapped.
plPeComma:
    lda PL_S_PMAX
    cmp #100
    bcc plPeDone                 // below the comma's level: not ours
    jsr plAdvance
    ldx PL_S_SDEPTH              // this level's slot: a nested comma has its own
    dex
    lda plzV
    sta PL_S_CLHSSTK,x
    lda plzV+1
    sta PL_S_CLHSSTK+1,x
    lda #99                      // the element: below the comma
    jsr plParseExpr
    bcs plPeErr
    ldx PL_S_SDEPTH
    dex
    lda PL_S_CLHSSTK+1,x
    sta plzW+1
    lda PL_S_CLHSSTK,x
    sta plzW
    lda PL_S_ATOM_COMMA
    jsr plMkOp2
    bcs plPeErr
    jmp plPeLoop

//  plPeApply -- the compound op(lhs, rhs) from PL_S_OPAT, plzW (lhs), plzV (rhs)
plPeApply:
    lda PL_S_OPAT
    jmp plMkOp2

//  plMkOp2 -- the compound op(lhs, rhs)
//  In:  A = the atom id, plzW = lhs, plzV = rhs
//  Out: C=0: plzV = the compound; C=1: out of memory
//  Clobbers: A, X, Y, plzIdx, plzPtr, plzTmp, plzTmp2 (plzW survives)
plMkOp2:
    sta PL_S_OPAT
    lda plzV
    sta PL_S_PR1                 // the right operand
    lda plzV+1
    sta PL_S_PR1+1
    lda PL_S_OPAT
    ldx #2
    jsr plMkComp
    bcs plPeApplyErr
    lda plzV
    sta PL_S_PR2                 // the term to return
    lda plzV+1
    sta PL_S_PR2+1
    jsr plIdxInc
    lda plzW
    sta plzV
    lda plzW+1
    sta plzV+1
    jsr plPutCell
    jsr plIdxInc
    lda PL_S_PR1
    sta plzV
    lda PL_S_PR1+1
    sta plzV+1
    jsr plPutCell
    lda PL_S_PR2
    sta plzV
    lda PL_S_PR2+1
    sta plzV+1
    clc
    rts
plPeApplyErr:
    sec
    rts

//  plPushFrame -- push (PL_S_PMAX, PL_S_OPAT, plzV) on the frame stack
plPushFrame:
    ldy PL_S_SDEPTH
    dey                          // the frame of this level: the depth counts this call
    cpy #PL_S_SDMAX
    bcs ppfFull
    jsr plFramePtr
    ldy #0
    lda PL_S_PMAX
    sta (plzPtr),y
    iny
    lda PL_S_OPAT
    sta (plzPtr),y
    iny
    lda plzV
    sta (plzPtr),y
    iny
    lda plzV+1
    sta (plzPtr),y
    clc
    rts
ppfFull:
    sec
    rts

//  plPopFrame -- pop: PL_S_PMAX and PL_S_OPAT restored, plzW = the saved left operand
plPopFrame:
    ldy PL_S_SDEPTH
    dey
    jsr plFramePtr
    ldy #0
    lda (plzPtr),y
    sta PL_S_PMAX
    iny
    lda (plzPtr),y
    sta PL_S_OPAT
    iny
    lda (plzPtr),y
    sta plzW
    iny
    lda (plzPtr),y
    sta plzW+1
    rts

//  plFramePtr -- plzPtr = the address of frame Y (4 bytes each)
plFramePtr:
    tya
    asl
    asl                          // 4 * y
    sta plzTmp
    lda #<PL_S_SFRAME
    clc
    adc plzTmp
    sta plzPtr
    lda #>PL_S_SFRAME
    adc #0
    sta plzPtr+1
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
    bne ppPrimErr
    jmp ppList
ppPrimErr:
    sec
    rts

ppAtom:
    lda PL_S_TV
    ldx #1                       // a prefix operator?
    jsr plOpFind
    bcs ppPlainAtom
    sta plzTmp                   // its precedence
    stx plzTmp2                  // the type
    lda PL_S_TV
    sta PL_S_OPAT
    lda plzTmp
    ldx plzTmp2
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
    bcc *+5
    jmp ppErr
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
    lda plzV
    sta PL_S_PR2
    lda plzV+1
    sta PL_S_PR2+1
    jsr plIdxInc
    lda PL_S_PR1
    sta plzV
    lda PL_S_PR1+1
    sta plzV+1
    jsr plPutCell
    lda PL_S_PR2
    sta plzV
    lda PL_S_PR2+1
    sta plzV+1
    clc
    rts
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
    cmp PL_S_ATOM_COMMA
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
    lda #120
    jsr plParseExpr
    bcc *+5
    jmp ppErr
    jsr plCurTok
    bcc *+5
    jmp ppErr
    lda PL_S_TT
    cmp #TOK_RP
    beq *+5
    jmp ppErr
    jsr plAdvance
    clc
    rts
//  ppList -- [e1, e2, ... | tail]
//  The elements and the tail go on the argument stack, then the '.'/2 chain is built
//  from the right: the elements are popped in reverse, each a cons cell of three cells.
ppList:
    jsr plAdvance                // '['
    jsr plCurTok
    bcc *+5
    jmp ppErr
    lda PL_S_TT
    cmp #TOK_RB
    bne ppLstGo
    jsr plAdvance                // [] is the atom []
    lda PL_S_ATOM_NIL
    jsr plMkAtom
    clc
    rts
ppLstGo:
    lda #0
    pha                          // the element count
ppLstElem:
    lda #99
    jsr plParseExpr
    bcc *+5
    jmp ppLstErr2
    jsr plPushArg
    tsx
    inc $0101,x
    lda $0101,x
    cmp #PL_S_ARGMAX
    bcc *+5
    jmp ppLstErr2
    jsr plCurTok
    bcc *+5
    jmp ppLstErr2
    lda PL_S_TT
    cmp #TOK_ATOM
    bne ppLstTail
    lda PL_S_TV
    cmp PL_S_ATOM_COMMA
    bne ppLstTail
    jsr plAdvance
    jmp ppLstElem
ppLstTail:
    lda PL_S_TT
    cmp #TOK_BAR
    beq ppLstBar
    cmp #TOK_RB
    beq *+5
    jmp ppLstErr2
    jsr plAdvance
    lda PL_S_ATOM_NIL            // a proper list: the innermost tail is []
    jsr plMkAtom
    jmp ppLstBuild
ppLstBar:
    jsr plAdvance
    lda #99
    jsr plParseExpr
    bcc *+5
    jmp ppLstErr2
    jsr plCurTok
    bcc *+5
    jmp ppLstErr2
    lda PL_S_TT
    cmp #TOK_RB
    beq *+5
    jmp ppLstErr2
    jsr plAdvance
ppLstBuild:
    lda plzV
    sta PL_S_PR1                 // the tail built so far
    lda plzV+1
    sta PL_S_PR2
    tsx
    lda $0101,x
    sta PL_S_ARGC
    pla                          // the count, off the stack
ppLstCons:
    lda PL_S_ARGC
    beq ppLstDone
    dec PL_S_ARGC
    lda #3                       // the header and the two arguments
    jsr plAllocCells
    bcc *+5
    jmp ppLstErr
    lda plzIdx
    sta PL_S_ARGHDR
    lda plzIdx+1
    sta PL_S_ARGHDR+1
    lda PL_S_ATOM_DOT
    ldx #2
    jsr plHdrWord
    jsr plPutCell
    jsr plIdxInc
    jsr plPopArg                 // this element
    jsr plPutCell
    jsr plIdxInc
    lda PL_S_PR1
    sta plzV
    lda PL_S_PR2
    sta plzV+1
    jsr plPutCell
    lda PL_S_ARGHDR              // the new tail is this cell
    sta plzIdx
    lda PL_S_ARGHDR+1
    sta plzIdx+1
    jsr plMkStr
    lda plzV
    sta PL_S_PR1
    lda plzV+1
    sta PL_S_PR2
    jmp ppLstCons
ppLstDone:
    lda PL_S_PR1
    sta plzV
    lda PL_S_PR2
    sta plzV+1
    clc
    rts
ppLstErr2:
    pla                          // drop the count
ppLstErr:
    sec
    rts

ppErr:
    sec
ppRet:
    rts

// ==========================================
//  plAtomsInit -- intern the atoms the reader and the tables need
//  Out: C=0: every operator name is interned and plOpIds filled; C=1: the table or
//       the name pool is full
// ==========================================
plAtomsInit:
    lda #0
    sta PL_S_PR1
plAiLoop:
    lda PL_S_PR1
    asl
    tax
    lda plOpNames,x
    sta kPtr
    lda plOpNames+1,x
    sta kPtr+1
    jsr plAtomIntern
    :PLBCS(plAtomsErr)
    ldx PL_S_PR1
    lda plzId
    sta plOpIds,x
    inc PL_S_PR1
    lda PL_S_PR1
    cmp #PL_OPCOUNT
    bcc plAiLoop
    :PLINTERNTO(plNameDot, PL_S_ATOM_DOT)
    :PLINTERNTO(plNameNil, PL_S_ATOM_NIL)
    :PLINTERNTO(plNameComma, PL_S_ATOM_COMMA)
    :PLINTERNTO(plNameNot, PL_S_ATOM_NOT)
    :PLINTERNTO(plNameNotA, PL_S_ATOM_NOTA)
    :PLINTERNTO(plNameIf, PL_S_ATOM_IF)
    :PLINTERNTO(plNameTrue, PL_S_ATOM_TRUE)
    clc
    rts
plAtomsErr:
    sec
    rts

//  the graphic alphabet of a symbolic atom: the backslash is $A0 (prolog.fnt's)
plGraphic:
    .byte $2b, $2d, $2a, $2f, $3c, $3e, $3d, $3a, $a0
    .byte 0

//  the operator table: names, types, precedences (x10), and the ids filled at start
plOpNames:
    .word plOpN1, plOpN2, plOpN3, plOpN4, plOpN5, plOpN6, plOpN7, plOpN8
    .word plOpN9, plOpN10, plOpN11, plOpN12, plOpN13, plOpN14, plOpN15, plOpN16
    .word plOpN17, plOpN18, plOpN19, plOpN20, plOpN21, plOpN22, plOpN23, plOpN24
//  the comma is listed yfx: the reader builds a ',' chain left-leaning (plPeComma), so
//  the writer prints it the same way and the text round-trips
plOpTypeTab:
    .byte OT_XFX, OT_XFX, OT_XFY, OT_XFY, OT_YFX, OT_FY
    .byte OT_XFX, OT_XFX, OT_XFX, OT_XFX, OT_XFX, OT_XFX, OT_XFX, OT_XFX
    .byte OT_XFX, OT_XFX, OT_XFX
    .byte OT_YFX, OT_YFX
    .byte OT_YFX, OT_YFX, OT_YFX, OT_YFX
    .byte OT_FY
plOpPrecTab:
    .byte 120, 120, 110, 105, 100, 90
    .byte 70, 70, 70, 70, 70, 70, 70, 70
    .byte 70, 70, 70
    .byte 50, 50
    .byte 40, 40, 40, 40
    .byte 20
plOpIds:
    .fill PL_OPCOUNT, 0

plOpN1:  .text ":-"
    .byte 0
plOpN2:  .text "-->"
    .byte 0
plOpN3:  .text ";"
    .byte 0
plOpN4:  .text "->"
    .byte 0
plOpN5:  .text ","
    .byte 0
plOpN6:  .byte $a0, $2b         // \+ (the backslash is prolog.fnt's $A0)
    .byte 0
plOpN7:  .text "="
    .byte 0
plOpN8:  .byte $a0, $3d         // \=
    .byte 0
plOpN9:  .text "=="
    .byte 0
plOpN10: .byte $a0, $3d, $3d     // \==
    .byte 0
plOpN11: .text "is"
    .byte 0
plOpN12: .text "<"
    .byte 0
plOpN13: .text ">"
    .byte 0
plOpN14: .text "=<"
    .byte 0
plOpN15: .text ">="
    .byte 0
plOpN16: .text "=:="
    .byte 0
plOpN17: .byte $3d, $a0, $3d     // =\=
    .byte 0
plOpN18: .text "+"
    .byte 0
plOpN19: .text "-"
    .byte 0
plOpN20: .text "*"
    .byte 0
plOpN21: .text "/"
    .byte 0
plOpN22: .text "//"
    .byte 0
plOpN23: .text "mod"
    .byte 0
plOpN24: .text "-"
    .byte 0

//  the atoms the reader adds to the operator names
plNameDot:
    .text "."
    .byte 0
plNameNil:
    .text "[]"
    .byte 0
plNameComma:
    .text ","
    .byte 0
plNameNot:
    .byte $a0, $2b
    .byte 0
plNameNotA:
    .text "not"
    .byte 0
plNameIf:
    .text ":-"
    .byte 0
plNameTrue:
    .text "true"
    .byte 0
