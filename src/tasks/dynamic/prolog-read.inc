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
//  32 frames of [max, operator atom, left operand]). A level also costs the task's own
//  stack 2-6 bytes (the return addresses, a count, a chain's hole), so every level
//  first checks the real stack pointer against PL_STACK_FLOOR: a term nested deeper
//  than the stack can take is "term too deep", never a stack that runs into the page
//  below. Each level keeps its own max precedence and its own ',' chain root
//  (PL_S_PMAXSTK, PL_S_CLHSSTK), so a nested term leaves its caller's alone.
//
//  A ',' chain and a list are built top-down as they are read: each new node is linked
//  into the hole the previous one left, so a conjunction or a list of any length costs
//  no depth and no stack, and comes out right-leaning as standard Prolog has it --
//  (a, b, c) is ','(a, ','(b, c)). A functor's arguments go on the argument stack
//  (PL_S_ARGSTK, a byte index) and are assembled into cells at the closing bracket;
//  each level's count lives on the task stack, so a nested term pops only its own.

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


// ==========================================
//  plReadInit -- the reader's start state: the line in the task's data buffer
// ==========================================
plReadInit:
    lda dataPtr
    ldx dataPtr+1
//  plReadInitAX -- the same, the text at A (low), X (high)
plReadInitAX:
    sta plzLP
    stx plzLP+1
    lda #1
    sta PL_S_PLINE
    lda #0
    sta PL_S_HAVETOK
    sta PL_S_VN
    sta PL_S_SDEPTH
    sta PL_S_OPEXP               // the line starts where a term is expected
    sta PL_S_ARGSP
    sta PL_S_VARTOP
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
    jsr llDigGo
    clc
    rts
llNegNum:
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

//  plIsOp -- C=1 when atom A is an operator (either kind): the operators are the
//  atoms 0 .. ATM_NOPS-1
plIsOp:
    cmp #ATM_NOPS
    bcs pioNo
    sec
    rts
pioNo:
    clc
    rts

//  plOpFind -- the operator table lookup by atom id
//  In:  A = the atom id, X = 0 for an infix operator, 1 for a prefix one
//  Out: C=0: A = the precedence (x10), X = the type; C=1: not an operator of that kind
//  Clobbers: A, X, Y
// ==========================================
plOpFind:
    cmp #ATM_NOPS
    bcs pofNo
    tay
    cpx #0
    bne pofPre
    lda plOpInType,y
    beq pofNo
    tax
    lda plOpInPrec,y
    clc
    rts
pofPre:
    lda plOpPreType,y
    beq pofNo
    tax
    lda plOpPrePrec,y
    clc
    rts
pofNo:
    sec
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
    lda #0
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

//  plNewVar -- a fresh unbound variable: one cell holding a REF to itself
//  Out: C=0: plzIdx = its index; C=1: the heap is full
plNewVar:
    lda #1
    jsr plAllocCells
    bcs pnvRet
    jsr plMkRef
    jsr plPutCell
    clc
pnvRet:
    rts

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

//  plMkOp2 -- the compound op(lhs, rhs)
//  In:  A = the atom id, plzW = lhs, plzV = rhs
//  Out: C=0: plzV = the compound; C=1: out of memory
//  Clobbers: A, X, Y, plzIdx, plzPtr, plzTmp2, plzId, plzTmpW, PL_S_PR1, PL_S_PR2
//  (plzW survives)
plMkOp2:
    ldx plzV                     // the right operand
    stx PL_S_PR1
    ldx plzV+1
    stx PL_S_PR1+1
    ldx #2
    jsr plMkComp
    bcs pmoRet
    jsr plMkSave                 // PL_S_PR2 = the term to return
    jsr plIdxInc
    lda plzW
    sta plzV
    lda plzW+1
    sta plzV+1
    jsr plPutCell
    jmp plMkLast                 // the last argument from PL_S_PR1, plzV = the term

//  plMkHole -- the compound op(lhs, hole): its second argument a fresh unbound cell
//  that the caller fills later
//  In:  A = the atom id, plzV = lhs
//  Out: C=0: plzV = the compound, PL_S_CHAIN = the hole's cell index; C=1: out of memory
//  Clobbers: A, X, Y, plzIdx, plzPtr, plzTmp2, plzId, plzTmpW, PL_S_PR1, PL_S_PR2
plMkHole:
    ldx plzV
    stx PL_S_PR1
    ldx plzV+1
    stx PL_S_PR1+1
    ldx #2
    jsr plMkComp
    bcs pmoRet
    jsr plMkSave
    jsr plIdxInc                 // the first argument: lhs
    lda PL_S_PR1
    sta plzV
    lda PL_S_PR1+1
    sta plzV+1
    jsr plPutCell
    jsr plIdxInc                 // the second: the hole, a REF to itself until filled
    lda plzIdx
    sta PL_S_CHAIN
    lda plzIdx+1
    sta PL_S_CHAIN+1
    jsr plMkRef
    jsr plPutCell
    jmp plMkDone

//  plMkSave -- PL_S_PR2 = plzV (a compound just made); plMkLast -- the next argument
//  cell gets PL_S_PR1; plMkDone -- plzV = PL_S_PR2, C=0
plMkSave:
    lda plzV
    sta PL_S_PR2
    lda plzV+1
    sta PL_S_PR2+1
    rts
plMkLast:
    jsr plIdxInc
    lda PL_S_PR1
    sta plzV
    lda PL_S_PR1+1
    sta plzV+1
    jsr plPutCell
plMkDone:
    lda PL_S_PR2
    sta plzV
    lda PL_S_PR2+1
    sta plzV+1
    clc
pmoRet:
    rts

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

// ==========================================
//  plAtomsInit -- the atoms the interpreter knows by id
//  Out: C=0. The table is empty when this runs, so each name in plAtomNames gets the id
//  of its place in the list (ATM_*): the operators first, 0 .. ATM_NOPS-1, so an
//  operator's id indexes its row in the operator tables. The names stay in the image --
//  the name pool holds only the atoms the session interns.
// ==========================================
plAtomsInit:
    :PLPTR(plzLP, plAtomNames)
paiNext:
    ldy #0
    lda (plzLP),y
    beq paiDone                  // the empty name ends the list
    lda PL_S_ATOMCOUNT           // the entry's offset reaches the name where it is, in
    jsr plAtomEnt                // the image: the offset is from the pool's base, so it
    lda plzLP                    // wraps round 64 KB to it (plAtomSrcPtr adds it back)
    sec
    sbc plzBlock
    sta plzTmp
    lda plzLP+1
    sbc plzBlock+1
    sta plzTmp2
    lda plzTmp
    sec
    sbc #<PL_ATOM_NAME
    ldy #0
    sta (plzPtr),y
    lda plzTmp2
    sbc #>PL_ATOM_NAME
    iny
    sta (plzPtr),y
    inc PL_S_ATOMCOUNT
paiSkip:
    ldy #0                       // on past the name and its NUL
    lda (plzLP),y
    inc plzLP
    bne *+4
    inc plzLP+1
    tax
    bne paiSkip
    jmp paiNext
paiDone:
    clc
    rts

//  the graphic alphabet of a symbolic atom: the backslash is $A0 (prolog.fnt's), the
//  caret the C64's up-arrow key ($1E)
plGraphic:
    .byte $2b, $2d, $2a, $2f, $3c, $3e, $3d, $3a, $a0, $2e, $1e
    .byte 0

//  the atoms the interpreter knows by id, in id order (ATM_* in prolog-data.inc)
plAtomNames:
    .text ":-"                         // 0   xfx 1200
    .byte 0
    .text "-->"                        // 1   xfx 1200
    .byte 0
    .text ";"                          // 2   xfy 1100
    .byte 0
    .text "->"                         // 3   xfy 1050
    .byte 0
    .text ","                          // 4   xfy 1000
    .byte 0
    .byte $a0, $2b, 0                  // 5  \+ fy 900
    .text "="                          // 6   xfx 700
    .byte 0
    .byte $a0, $3d, 0                  // 7  \=
    .text "=="                         // 8
    .byte 0
    .byte $a0, $3d, $3d, 0             // 9  \==
    .text "is"                         // 10
    .byte 0
    .text "<"                          // 11
    .byte 0
    .text ">"                          // 12
    .byte 0
    .text "=<"                         // 13
    .byte 0
    .text ">="                         // 14
    .byte 0
    .text "=:="                        // 15
    .byte 0
    .byte $3d, $a0, $3d, 0             // 16 =\=
    .text "=.."                        // 17
    .byte 0
    .text "+"                          // 18  yfx 500
    .byte 0
    .text "-"                          // 19  yfx 500, and fy 200
    .byte 0
    .text "*"                          // 20  yfx 400
    .byte 0
    .text "/"                          // 21
    .byte 0
    .text "//"                         // 22
    .byte 0
    .text "mod"                        // 23
    .byte 0
    .byte $1e, 0                       // 24 ^ xfy 200 (the up-arrow key)
    .text "."                          // 25
    .byte 0
    .text "[]"                         // 26
    .byte 0
    .text "not"                        // 27
    .byte 0
    .text "true"                       // 28
    .byte 0
    .text "fail"                       // 29
    .byte 0
    .text "!"                          // 30
    .byte 0
    .text "call"                       // 31
    .byte 0
    .text "assert"                     // 32
    .byte 0
    .text "asserta"                    // 33
    .byte 0
    .text "assertz"                    // 34
    .byte 0
    .text "retract"                    // 35
    .byte 0
    .text "once"                       // 36
    .byte 0
    .text "var"                        // 37
    .byte 0
    .text "nonvar"                     // 38
    .byte 0
    .text "atom"                       // 39
    .byte 0
    .text "integer"                    // 40
    .byte 0
    .text "number"                     // 41
    .byte 0
    .text "atomic"                     // 42
    .byte 0
    .text "compound"                   // 43
    .byte 0
    .text "callable"                   // 44
    .byte 0
    .byte $09, $13, $60, $0c, $09, $13, $14, 0 // 45 is_list
    .text "compare"                    // 46
    .byte 0
    .text "functor"                    // 47
    .byte 0
    .text "arg"                        // 48
    .byte 0
    .byte $03, $0f, $10, $19, $60, $14, $05, $12, $0d, 0 // 49 copy_term
    .byte $14, $05, $12, $0d, $60, $16, $01, $12, $09, $01, $02, $0c, $05, $13, 0 // 50 term_variables
    .text "findall"                    // 51
    .byte 0
    .text "sort"                       // 52
    .byte 0
    .text "msort"                      // 53
    .byte 0
    .text "keysort"                    // 54
    .byte 0
    .text "write"                      // 55
    .byte 0
    .text "writeq"                     // 56
    .byte 0
    .text "print"                      // 57
    .byte 0
    .text "nl"                         // 58
    .byte 0
    .text "tab"                        // 59
    .byte 0
    .text "clause"                     // 60
    .byte 0
    .text "retractall"                 // 61
    .byte 0
    .text "abolish"                    // 62
    .byte 0
    .text "$bag"                       // 63
    .byte 0
    .text "$groups"                    // 64
    .byte 0
    .text "w"                          // 65
    .byte 0
    .text "between"                    // 66
    .byte 0
    .text "length"                     // 67
    .byte 0
    .text "succ"                       // 68
    .byte 0
    .text "abs"                        // 69
    .byte 0
    .text "sign"                       // 70
    .byte 0
    .byte 0

//  the operator table, one row per operator atom: the type (0 = none) and the
//  precedence x10, infix and prefix
plOpInType:
    .byte OT_XFX, OT_XFX, OT_XFY, OT_XFY, OT_XFY, 0, OT_XFX, OT_XFX
    .byte OT_XFX, OT_XFX, OT_XFX, OT_XFX, OT_XFX, OT_XFX, OT_XFX, OT_XFX
    .byte OT_XFX, OT_XFX, OT_YFX, OT_YFX, OT_YFX, OT_YFX, OT_YFX, OT_YFX
    .byte OT_XFY
plOpInPrec:
    .byte 120, 120, 110, 105, 100, 0, 70, 70
    .byte 70, 70, 70, 70, 70, 70, 70, 70
    .byte 70, 70, 50, 50, 40, 40, 40, 40
    .byte 20
plOpPreType:
    .byte 0, 0, 0, 0, 0, OT_FY, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, OT_FY, 0, 0, 0, 0
    .byte 0
plOpPrePrec:
    .byte 0, 0, 0, 0, 0, 90, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 20, 0, 0, 0, 0
    .byte 0
.assert "prolog: the operator tables have one row per operator atom",
        (plOpInPrec - plOpInType == ATM_NOPS && plOpPreType - plOpInPrec == ATM_NOPS &&
         plOpPrePrec - plOpPreType == ATM_NOPS) ? 1 : 0, 1
