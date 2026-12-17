// ==========================================
//  prolog-read.inc -- the reader: screen codes to terms
// ==========================================
//  The line in the task's data buffer (kReadString's buffer) is lexed and parsed with
//  the fixed operator table of docs/prolog.md (Operators). A term is heap cells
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
.const TOK_LBR  = 10                     // '{' (SHIFT+'*', $74)
.const TOK_RBR  = 11                     // '}' (SHIFT+'^', $6A)
.const TOK_STR  = 12                     // "...": PL_S_TV = its first character, PL_S_TL = the count

//  the screen codes the reader's characters are: the C64 has no '|' key, so the bar
//  is $5D (the vertical bar glyph gordon.fnt has there); the brackets are $1B and $1D;
//  the braces are prolog.fnt's $74 and $6A (SHIFT+'*' and SHIFT+'^')
.const PL_SCR_BAR = $5d
.const PL_SCR_LB  = $1b
.const PL_SCR_RB  = $1d
.const PL_SCR_LBR = $74
.const PL_SCR_RBR = $6a
.const PL_SCR_AT  = $de                 // '@': prolog.fnt's glyph (SHIFT+'@')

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
    sta PL_S_PLINEH
    sta PL_S_HAVETOK
    sta PL_S_VN
    sta PL_S_VBASE
    sta PL_S_SDEPTH
    sta PL_S_OPEXP               // the line starts where a term is expected
    sta PL_S_ARGSP
    sta PL_S_VARTOP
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

//  plOpRow -- the operator table's row of atom A
//  Out: C=0: Y = the row; C=1: atom A is not an operator
//  Clobbers: A, Y
plOpRow:
    cmp #ATM_NOPS
    bcc porRow
    sbc #ATM_ATLT                // C=1
    cmp #ATM_ATGE + 1 - ATM_ATLT
    bcs porNo
    adc #PL_OP_ATROW             // C=0
porRow:
    tay
    clc
porNo:
    rts

//  plIsOp -- C=1 when atom A is an operator (either kind): the atoms 0 .. ATM_NOPS-1
//  and ATM_ATLT .. ATM_ATGE
//  Clobbers: A, Y
plIsOp:
    jsr plOpRow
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
    jsr plOpRow
    bcs pofNo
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


//  the graphic alphabet of a symbolic atom: the backslash is $A0 and the at sign $DE
//  (prolog.fnt's), the caret the C64's up-arrow key ($1E)
plGraphic:
    .byte $2b, $2d, $2a, $2f, $3c, $3e, $3d, $3a, $a0, $2e, $1e, PL_SCR_AT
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
    .text "halt"                       // 71
    .byte 0
    .byte $07, $01, $12, $02, $01, $07, $05, $60, $03, $0f, $0c, $0c, $05, $03, $14, 0 // 72 garbage_collect
    .byte $07, $03, $60, $13, $14, $01, $14, $13, 0 // 73 gc_stats
    .text "save"                       // 74
    .byte 0
    .text "load"                       // 75
    .byte 0
    .text "consult"                    // 76
    .byte 0
    .text "listing"                    // 77
    .byte 0
    .byte PL_SCR_AT, $3c, 0            // 78 @<  xfx 700
    .byte PL_SCR_AT, $3e, 0            // 79 @>
    .byte PL_SCR_AT, $3d, $3c, 0       // 80 @=<
    .byte PL_SCR_AT, $3e, $3d, 0       // 81 @>=
    .text "read"                       // 82
    .byte 0
    .byte $07, $05, $14, $60, $03, $08, $01, $12, 0 // 83 get_char
    .byte $10, $15, $14, $60, $03, $08, $01, $12, 0 // 84 put_char
    .text "see"                        // 85
    .byte 0
    .text "seen"                       // 86
    .byte 0
    .text "seeing"                     // 87
    .byte 0
    .text "tell"                       // 88
    .byte 0
    .text "told"                       // 89
    .byte 0
    .text "telling"                    // 90
    .byte 0
    .text "append"                     // 91, append/1 (append/3 is the prelude's)
    .byte 0
    .byte PL_SCR_LBR, PL_SCR_RBR, 0    // 92 {}, a braced term's functor (not a built-in)
    .text "phrase"                     // 93, a grammar's entry (the prelude's)
    .byte 0
    .byte $05, $0e, $04, $60, $0f, $06, $60, $06, $09, $0c, $05, 0 // 94 end_of_file
    .byte $05, $0e, $04, $60, $0f, $06, $60, $0c, $09, $0e, $05, 0 // 95 end_of_line
    .byte 0

//  the operator table, one row per operator (plOpRow): the type (0 = none) and the
//  precedence x10, infix and prefix; rows 0 .. 24 are the atoms 0 .. 24, rows 25 .. 28
//  the atoms @< @> @=< @>=
plOpInType:
    .byte OT_XFX, OT_XFX, OT_XFY, OT_XFY, OT_XFY, 0, OT_XFX, OT_XFX
    .byte OT_XFX, OT_XFX, OT_XFX, OT_XFX, OT_XFX, OT_XFX, OT_XFX, OT_XFX
    .byte OT_XFX, OT_XFX, OT_YFX, OT_YFX, OT_YFX, OT_YFX, OT_YFX, OT_YFX
    .byte OT_XFY, OT_XFX, OT_XFX, OT_XFX, OT_XFX
plOpInPrec:
    .byte 120, 120, 110, 105, 100, 0, 70, 70
    .byte 70, 70, 70, 70, 70, 70, 70, 70
    .byte 70, 70, 50, 50, 40, 40, 40, 40
    .byte 20, 70, 70, 70, 70
plOpPreType:
    .byte 0, 0, 0, 0, 0, OT_FY, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, OT_FY, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0
plOpPrePrec:
    .byte 0, 0, 0, 0, 0, 90, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 20, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0
.const PL_OP_ROWS = ATM_NOPS + ATM_ATGE + 1 - ATM_ATLT
.assert "prolog: the operator tables have one row per operator",
        (plOpInPrec - plOpInType == PL_OP_ROWS && plOpPreType - plOpInPrec == PL_OP_ROWS &&
         plOpPrePrec - plOpPreType == PL_OP_ROWS) ? 1 : 0, 1
