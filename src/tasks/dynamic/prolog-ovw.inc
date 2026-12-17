// ==========================================
//  prolog-ovw.inc -- overlay W: the writer, and the console's answer and error lines
// ==========================================
//  Assembled at the window (tools/tasks.json "overlays"). One entry, plOvWEntry, with
//  the function in A (PL_OW_*), reached through the resident stubs plWriteTerm,
//  plWriteRaw, plAnswer and plConsoleErr. It calls resident code only: the cells, the
//  atom table, the character classes and the operator table, plNumGet.
//
//  The writer itself:
//  plWriteTerm writes plzV. The walk is iterative: an explicit work stack in the
//  scratch (PL_S_WSTK, 64 items of 4 bytes) means nesting costs no task stack. An
//  item is [kind, a, b, c]:
//    0 PRINT_V     a = the context precedence (x10), b/c = the cell value
//    1 PRINT_STR   a = the string table index
//    2 PRINT_RAW   a = the atom id, its name printed as it is (an operator)
//    3 PRINT_ATOM  a = the atom id, quoted when the reader could not read it bare
//    4 PRINT_TAIL  b/c = the rest of a list: one more element, or its end
//
//  Operators come from the reader's own table (plOpFind), so the parens they print
//  with are the parens the reader needs: an operator whose precedence is below the
//  context's is wrapped once and re-written at the top level. '.'/2 is a list,
//  an unbound variable is named _A .. _Z in the order its cells first appear, and a
//  functor whose name is an operator is quoted so the functor form reads back. A
//  negative number after a symbolic operator is spaced from it (a - -1, not a--1).
//
//  A list or a right-leaning chain (',', ';') costs the work stack nothing as it goes;
//  a term nested deeper than the stack holds is written up to that depth and ends in
//  " ..." (PL_S_WOVF).

// ==========================================
//  plOvWEntry -- the overlay's entry: function A (PL_OW_*)
// ==========================================
plOvWEntry:
    ldx #0                       // a term's text starts afresh: no symbol before it
    stx PL_S_LASTC
    asl
    tax
    lda plOvWTab+1,x
    pha
    lda plOvWTab,x
    pha
    rts
plOvWTab:
    .word plWqOv-1, plWRawOv-1, plAnswerOv-1, plConsoleErrOv-1, plWClauseOv-1

//  the literal strings an item prints
.const PL_WS_RP    = 0
.const PL_WS_COMMA = 1
.const PL_WS_RB    = 2
.const PL_WS_BAR   = 3
.const PL_WS_SP    = 4
.const PL_WS_MORE  = 5
.const PL_WS_RBR   = 6

// ==========================================
//  plWriteTerm -- write plzV at the top level
//  In:  plzV = a cell value
//  Clobbers: A, X, Y, kPtr, kArg, srcPtr, plzV, plzIdx, plzPtr, plzTmp, plzTmp2,
//            the writer's slots
// ==========================================
plWqOv:
    lda #1                       // writeq: quoted where the reader needs it
    .byte $2c                    // bit abs: skips the lda #0
//  plWriteRaw -- write/1: atoms as they are, never quoted
plWRawOv:
    lda #0
    sta PL_S_WQUOTE
    lda #120                     // the widest operator binds at 120

//  plWriteAt -- write plzV with the context precedence A (x10)
plWriteAt:
    sta PL_S_PR1
    lda #0
    sta PL_S_WVN                 // no variable named yet
    sta PL_S_WN                  // an empty work stack
    sta PL_S_WOVF
    jsr plWPushV                 // PRINT_V of plzV at PL_S_PR1

// ==========================================
//  plWRun -- pop an item and do it, until the stack is empty
// ==========================================
plWRun:
    lda PL_S_WOVF
    bne plWOver
    jsr plWPop
    bcc plWGo
    rts
plWOver:
    lda #PL_WS_MORE              // the term went deeper than the stack: say so, and stop
    sta PL_S_WIA
    jmp plWItemStrGo
plWGo:
    lda PL_S_WIK
    bne plWN1
    jmp plWTerm
plWN1:
    cmp #1
    bne plWN2
    jmp plWItemStr
plWN2:
    cmp #2
    bne plWN3
    jmp plWItemRaw
plWN3:
    cmp #3
    bne plWN4
    jmp plWItemAtom
plWN4:
    jmp plWItemTail

// ==========================================
//  plWPush / plWPop -- the work stack
//  plWPush: A = kind, PL_S_PR1 = a, plzTmp = b, plzTmp2 = c; C=1: the stack is full
//  plWPop:  C=1: the stack is empty, else PL_S_WIK/WIA/WIB/WIC = the item
//  Clobbers: A, X, plzId (plWPush); A, X (plWPop)
// ==========================================
//  plWPushV -- push PRINT_V for the value in plzV (A, PL_S_PR1 = the precedence)
plWPushV:
    lda plzV
    sta plzTmp
    lda plzV+1
    sta plzTmp2
    lda #0
    jmp plWPush

//  plWPushStr -- push PRINT_STR of the string A (PL_WS_*)
plWPushStr:
    sta PL_S_PR1
    lda #1

plWPush:
    sta plzId
    lda PL_S_WN
    cmp #PL_S_WSTKN
    bcc pwOk
    sta PL_S_WOVF                // non-zero: the walk ends at the next item
    sec
    rts
pwOk:
    inc PL_S_WN
    asl                          // 4 x the index: the stack is 256 bytes, X-indexed
    asl
    tax
    lda plzId
    sta PL_S_WSTK,x
    lda PL_S_PR1
    sta PL_S_WSTK+1,x
    lda plzTmp
    sta PL_S_WSTK+2,x
    lda plzTmp2
    sta PL_S_WSTK+3,x
    clc
    rts

plWPop:
    lda PL_S_WN
    beq pwpEmpty
    dec PL_S_WN
    lda PL_S_WN
    asl
    asl
    tax
    lda PL_S_WSTK,x
    sta PL_S_WIK
    lda PL_S_WSTK+1,x
    sta PL_S_WIA
    lda PL_S_WSTK+2,x
    sta PL_S_WIB
    lda PL_S_WSTK+3,x
    sta PL_S_WIC
    clc
    rts
pwpEmpty:
    sec
    rts

// ==========================================
//  the literal and atom items
// ==========================================
plWItemStr:
    lda PL_S_WIA
plWItemStrGo:
    asl
    tax
    lda plWStrTab,x
    sta kPtr
    lda plWStrTab+1,x
    sta kPtr+1
    jsr plPuts
    lda PL_S_WOVF
    beq *+3
    rts                          // " ..." was the last thing written
    jmp plWRun

plWItemRaw:
    lda PL_S_WIA
    jsr plAtomSrcPtr             // srcPtr = the name
    jsr plWName
    jmp plWRun

plWItemAtom:
    lda PL_S_WIA
    ldx #0                       // quoted only when the reader needs it
    jsr plWAtomName
    jmp plWRun

//  plWName -- print the NUL-terminated name at srcPtr; a symbolic name after a symbol
//  character would read as one atom with it (:- then \+ is :-\+), so a space goes
//  between them
plWName:
    lda srcPtr
    sta kPtr
    lda srcPtr+1
    sta kPtr+1
    ldy #0
    lda (kPtr),y
    jsr plIsGraphic
    bcc pwnPrint
    lda PL_S_LASTC
    jsr plIsGraphic
    bcc pwnPrint
    lda kPtr
    pha
    lda kPtr+1
    pha
    jsr plPrSpace
    pla
    sta kPtr+1
    pla
    sta kPtr
pwnPrint:
    jmp plPuts

// ==========================================
//  plWAtomName -- write an atom's name
//  In:  A = the atom id, X = 0: bare when the reader could read it bare,
//       X = 1: always quoted
//  Clobbers: A, X, Y, kPtr, kArg, srcPtr, plzPtr, plzPtr2, plzTmp, plzTmp2, PL_S_WID
// ==========================================
plWAtomName:
    sta PL_S_WID
    ldy PL_S_WQUOTE              // write/1: never quoted
    beq pwamBare
    cpx #0
    bne pwamQuoted
    jsr plWAtomQuote             // C=1: quoting needed
    bcs pwamQuoted
pwamBare:
    lda PL_S_WID
    jsr plAtomSrcPtr
    jmp plWName
pwamQuoted:
    lda #$27                     // '
    jsr plPutc
    lda PL_S_WID
    jsr plAtomSrcPtr
    jsr plWQuoted
    lda #$27
    jmp plPutc

//  plWQuoted -- print the name at srcPtr, each ' doubled (the reader's rule)
//  The walk keeps its pointer in plzPtr: kPrintChar clobbers srcPtr.
//  Clobbers: A, Y, plzPtr
plWQuoted:
    lda srcPtr
    sta plzPtr
    lda srcPtr+1
    sta plzPtr+1
plWqLoop:
    ldy #0
    lda (plzPtr),y
    beq plWqDone
    jsr plPutc
    ldy #0
    lda (plzPtr),y
    cmp #$27
    bne plWqNext
    jsr plPutc
plWqNext:
    inc plzPtr
    bne plWqLoop
    inc plzPtr+1
    jmp plWqLoop
plWqDone:
    rts

//  plWAtomQuote -- C=1 when the atom's name cannot be read bare
//  In:  A = the atom id
//  A bare name is a lowercase letter followed by lowercase letters, digits or '_';
//  [], {} and ! read bare too.
//  Clobbers: A, X, Y, srcPtr, plzPtr, plzPtr2, plzTmp, plzTmp2
plWAtomQuote:
    cmp #ATM_NIL
    beq pwaqNo
    cmp #ATM_CURLY
    beq pwaqNo
    cmp #ATM_CUT
    beq pwaqNo
    jsr plAtomSrcPtr             // srcPtr = the name
    ldy #0
    lda (srcPtr),y
    jsr plIsLower
    bcc pwaqYes
    iny
pwaqLoop:
    lda (srcPtr),y
    beq pwaqNo
    jsr plIsLower
    bcs pwaqNext
    jsr plIsDig
    bcs pwaqNext
    cmp #$60                     // '_'
    bne pwaqYes
pwaqNext:
    iny
    jmp pwaqLoop
pwaqYes:
    sec
    rts
pwaqNo:
    clc
    rts

// ==========================================
//  plWTerm -- a term: a variable, an atom, a number or a compound
// ==========================================
plWTerm:
    lda PL_S_WIB
    sta plzV
    lda PL_S_WIC
    sta plzV+1
    jsr plDeref
    lda plzV+1
    and #>TAG_MASK
    :PLBEQ(plWVar)
    cmp #>TAG_STR
    :PLBEQ(plWStrV)
    cmp #>TAG_ATM
    :PLBEQ(plWAtomV)
    jmp plWNum

plWAtomV:
    lda plzV
    ldx #0
    jsr plWAtomName
    jmp plWRun

//  plWVar -- an unbound variable: _A .. _Z, or _ once the table is full
plWVar:
    lda plzV
    sta PL_S_WCELL
    lda plzV+1
    sta PL_S_WCELL+1
    :PLPTR(plzPtr, PL_S_WVAR)
    lda #0
    sta PL_S_WI
pwvLoop:
    lda PL_S_WI
    cmp PL_S_WVN
    bcs pwvNew
    ldy #0
    lda (plzPtr),y
    cmp PL_S_WCELL
    bne pwvNext
    iny
    lda (plzPtr),y
    cmp PL_S_WCELL+1
    beq pwvNamed
pwvNext:
    lda plzPtr
    clc
    adc #2
    sta plzPtr
    lda plzPtr+1
    adc #0
    sta plzPtr+1
    inc PL_S_WI
    jmp pwvLoop
pwvNew:
    lda PL_S_WVN
    cmp #PL_S_WVARMAX
    bcs pwvAnon
    ldy #0
    lda PL_S_WCELL
    sta (plzPtr),y
    iny
    lda PL_S_WCELL+1
    sta (plzPtr),y
    lda PL_S_WVN
    sta PL_S_WI
    inc PL_S_WVN
pwvNamed:
    lda #$60                     // '_'
    jsr plPutc
    lda PL_S_WI
    clc
    adc #$41                     // 'A' + the entry number
    jsr plPutc
    jmp plWRun
pwvAnon:
    lda #$60
    jsr plPutc
    jmp plWRun

// ==========================================
//  plWString -- a string, '[]'(C1, .., Cn): write prints the characters, writeq
//  quotes them ("...", a " doubled) so the reader reads them back
// ==========================================
plWString:
    jsr pwsQuote
pwsLoop:
    inc PL_S_WHDR                // the next argument cell
    bne *+4
    inc PL_S_WHDR+1
    lda PL_S_WHDR
    sta plzIdx
    lda PL_S_WHDR+1
    sta plzIdx+1
    jsr plGetCell
    lda plzV
    pha
    jsr plPutc
    pla
    cmp #$22
    bne pwsNext
    jsr pwsQuote                 // writeq: "" for a "
pwsNext:
    dec PL_S_WAR
    bne pwsLoop
    jsr pwsQuote
    jmp plWRun
pwsQuote:
    lda PL_S_WQUOTE
    beq pwsQDone
    lda #$22
    jmp plPutc
pwsQDone:
    rts

// ==========================================
//  plWStrV -- a compound: a list, an operator or a functor with arguments
// ==========================================
plWStrV:
    lda PL_S_WIA
    sta PL_S_WMAX                // the context precedence
    lda plzV
    sta PL_S_WCELL               // the value, for a parenthesised re-push
    sta plzIdx
    lda plzV+1
    sta PL_S_WCELL+1
    and #>PAY_MASK
    sta plzIdx+1
    lda plzIdx
    sta PL_S_WHDR
    lda plzIdx+1
    sta PL_S_WHDR+1
    jsr plGetCell                // plzV = the header word
    jsr plHdrArity
    sta PL_S_WAR
    lda plzV
    sta PL_S_WID
    cmp #ATM_DOT            // '.'/2 is a list
    bne plWNotList
    lda PL_S_WAR
    cmp #2
    :PLBEQ(plWList)
plWNotList:
    lda PL_S_WID                 // '[]'/N is a string: its characters
    cmp #ATM_NIL
    bne plWNotString
    jmp plWString
plWNotString:
    lda PL_S_WID                 // '{}'/1 is a braced term: { T }
    cmp #ATM_CURLY
    bne plWNotBrace
    lda PL_S_WAR
    cmp #1
    bne plWNotBrace
    lda #PL_SCR_LBR
    jsr plPutc
    lda #PL_WS_RBR
    jsr plWPushStr
    lda #120
    sta PL_S_PR1
    lda #1
    jsr plWGetArg
    jsr plWPushV
    jmp plWRun
plWNotBrace:
    lda PL_S_WAR
    cmp #2
    bne plWTryPrefix
    lda PL_S_WID
    ldx #0                       // an infix operator?
    jsr plOpFind
    :PLBCC(plWInfix)
plWTryPrefix:
    lda PL_S_WAR
    cmp #1
    :PLBNE(plWFunctor)
    lda PL_S_WID
    ldx #1                       // a prefix operator?
    jsr plOpFind
    :PLBCC(plWPrefix)
    jmp plWFunctor

//  plWParenWrap -- print '(' and push the term again at the top precedence, then ')'
//  In:  PL_S_WCELL = the term's value
plWParenWrap:
    lda #$28                     // '('
    jsr plPutc
    lda #PL_WS_RP
    jsr plWPushStr
    lda #120
    sta PL_S_PR1
    lda PL_S_WCELL
    sta plzTmp
    lda PL_S_WCELL+1
    sta plzTmp2
    lda #0                       // PRINT_V
    jmp plWPush

//  plWGetArg -- plzV = the compound's argument cell
//  In:  A = the offset (1 = the first argument), PL_S_WHDR = the header's index
//  Clobbers: A, Y, plzV, plzIdx, plzPtr, plzTmp, plzTmp2
plWGetArg:
    clc
    adc PL_S_WHDR
    sta plzIdx
    lda PL_S_WHDR+1
    adc #0
    sta plzIdx+1
    jmp plGetCell

// ==========================================
//  the infix operator: lhs op rhs
//  xfx: both sides bind tighter (p-1); xfy: the right side at p; yfx: the left at p
// ==========================================
plWInfix:
    sta PL_S_WP
    stx PL_S_WT
    lda PL_S_WP
    cmp PL_S_WMAX
    bcc plWInfRun
    beq plWInfRun
    jsr plWParenWrap
    jmp plWRun
plWInfRun:
    lda PL_S_WT
    cmp #OT_XFY
    beq plWRMaxP
    lda PL_S_WP
    sec
    sbc #1
    jmp plWRHave
plWRMaxP:
    lda PL_S_WP
plWRHave:
    sta PL_S_PR1
    lda #2                       // the right operand
    jsr plWGetArg
    jsr plWPushV                 // PRINT_V of plzV at PL_S_PR1
    lda PL_S_WID
    cmp #ATM_COMMA
    beq plWInfComma
    jsr plWOpAlpha               // C=1: an alphabetic name, so it is spaced
    bcs plWInfSp
    lda #2                       // a symbolic one: spaced only from a negative number
    jsr plWGetArg
    jsr plWNegNum
    bcc plWInfOp
plWInfSp:
    jsr plWPushSp
plWInfOp:
    lda PL_S_WID
    sta PL_S_PR1
    lda #2                       // PRINT_RAW
    jsr plWPush
    jsr plWOpAlpha
    bcc plWInfLeft
    jsr plWPushSp
    jmp plWInfLeft
plWInfComma:
    lda #PL_WS_COMMA
    jsr plWPushStr
plWInfLeft:
    lda PL_S_WT
    cmp #OT_YFX
    beq plWLMaxP
    lda PL_S_WP
    sec
    sbc #1
    jmp plWLHave
plWLMaxP:
    lda PL_S_WP
plWLHave:
    sta PL_S_PR1
    lda #1                       // the left operand
    jsr plWGetArg
    jsr plWPushV                 // PRINT_V of plzV at PL_S_PR1
    jmp plWRun

//  plWNegNum -- C=1 when plzV (a cell value) is a negative number
//  Clobbers: A, Y, plzV, plzIdx, plzPtr, plzTmp, plzTmp2
plWNegNum:
    jsr plDeref
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_INT
    bne pwnLong
    lda plzV+1                   // an INT: its sign is bit 12
    and #$10
    bne pwnYes
pwnNo:
    clc
    rts
pwnLong:
    cmp #>TAG_LONG
    bne pwnNo
    lda plzV                     // a LONG: the sign of its high word
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta plzIdx+1
    jsr plIdxInc
    jsr plIdxInc
    jsr plGetCell
    lda plzV+1
    bpl pwnNo
pwnYes:
    sec
    rts

//  plWOpAlpha -- C=1 when the operator in PL_S_WID is an alphabetic name
//  Clobbers: A, X, Y, srcPtr, plzPtr, plzPtr2, plzTmp, plzTmp2
plWOpAlpha:
    lda PL_S_WID
    jsr plAtomSrcPtr
    ldy #0
    lda (srcPtr),y
    jmp plIsLower

//  plWPushSp -- push the single space
plWPushSp:
    lda #PL_WS_SP
    jmp plWPushStr

// ==========================================
//  the prefix operator: op operand, with a space so a number stays an operand
// ==========================================
plWPrefix:
    sta PL_S_WP
    stx PL_S_WT
    lda PL_S_WP
    cmp PL_S_WMAX
    bcc plWPreRun
    beq plWPreRun
    jsr plWParenWrap
    jmp plWRun
plWPreRun:
    lda PL_S_WT
    cmp #OT_FY
    beq plWPreMax
    lda PL_S_WP
    sec
    sbc #1
    jmp plWPreHave
plWPreMax:
    lda PL_S_WP
plWPreHave:
    sta PL_S_PR1
    lda #1
    jsr plWGetArg
    jsr plWPushV                 // PRINT_V of plzV at PL_S_PR1
    jsr plWNeedSp                // a space only where the operand would join the name
    bcc plWPreOp
    jsr plWPushSp
plWPreOp:
    lda PL_S_WID
    sta PL_S_PR1
    lda #2                       // PRINT_RAW
    jsr plWPush
    jmp plWRun

//  plWNeedSp -- C=1 when a prefix operator needs a space before its operand plzV: a
//  number (- 1 is the compound, -1 the number), an operator's atom, or a term written
//  with an operator (\+ \+a, \+ (a,b): without the space \+(a,b) is \+/2)
//  Clobbers: A, X, Y, plzV, plzIdx, plzPtr, plzTmp, plzTmp2
plWNeedSp:
    jsr plDeref
    lda plzV+1
    and #>TAG_MASK
    beq pwsNo                    // a variable
    cmp #>TAG_ATM
    beq pwsAtom
    cmp #>TAG_STR
    bne pwsYes                   // a number
    lda plzV
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta plzIdx+1
    jsr plGetCell                // the functor's atom id
    lda plzV+1
    cmp #3 << 2                  // arity 1 or 2: written with its operator
    bcs pwsNo
    cmp #1 << 2
    bcc pwsNo
pwsAtom:
    lda plzV
    jsr plOpRow
    bcs pwsNo
pwsYes:
    sec
    rts
pwsNo:
    clc
    rts

// ==========================================
//  the functor: name(arg, arg), the name quoted when it is an operator's
// ==========================================
plWFunctor:
    lda PL_S_WID
    jsr plIsOp
    bcc plWFnPlain
    lda PL_S_WID
    ldx #1                       // an operator's name: always quoted
    jsr plWAtomName
    jmp plWFnArgs
plWFnPlain:
    lda PL_S_WID
    ldx #0
    jsr plWAtomName
plWFnArgs:
    lda #$28                     // '('
    jsr plPutc
    lda #PL_WS_RP
    jsr plWPushStr
    lda PL_S_WAR
    sta PL_S_WI
plWArgLoop:
    lda PL_S_WI
    beq plWArgDone
    dec PL_S_WI
    lda #99                      // an argument binds tighter than ',' (100)
    sta PL_S_PR1
    lda PL_S_WI
    clc
    adc #1
    jsr plWGetArg
    jsr plWPushV                 // PRINT_V of plzV at PL_S_PR1
    lda PL_S_WI
    beq plWArgLoop
    lda #PL_WS_COMMA
    jsr plWPushStr
    jmp plWArgLoop
plWArgDone:
    jmp plWRun

// ==========================================
//  the list: [head, head | tail]
// ==========================================
plWList:
    lda #PL_SCR_LB               // '['
    jsr plPutc
    lda #2                       // the tail first, so the head prints first
    jsr plWGetArg
    lda plzV
    sta PL_S_WCELL
    lda plzV+1
    sta PL_S_WCELL+1
    lda #0
    sta PL_S_PR1
    lda PL_S_WCELL
    sta plzTmp
    lda PL_S_WCELL+1
    sta plzTmp2
    lda #4                       // PRINT_TAIL
    jsr plWPush
    lda #99
    sta PL_S_PR1
    lda #1                       // the head
    jsr plWGetArg
    jsr plWPushV                 // PRINT_V of plzV at PL_S_PR1
    jmp plWRun

//  PRINT_TAIL -- the rest of a list, its value in the item's b/c
plWItemTail:
    lda PL_S_WIB
    sta plzV
    lda PL_S_WIC
    sta plzV+1
    jsr plDeref
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_ATM
    bne plWTailStr
    lda plzV
    cmp #ATM_NIL
    bne plWTailOpen
    lda #PL_SCR_RB               // ']'
    jsr plPutc
    jmp plWRun
plWTailStr:
    cmp #>TAG_STR
    bne plWTailOpen              // a number or a variable: an open list
    lda plzV
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta plzIdx+1
    lda plzIdx
    sta PL_S_WHDR
    lda plzIdx+1
    sta PL_S_WHDR+1
    jsr plGetCell
    jsr plHdrArity
    cmp #2
    bne plWTailOpen
    lda plzV
    cmp #ATM_DOT
    bne plWTailOpen
    lda #0
    sta PL_S_PR1
    lda #2                       // the next tail
    jsr plWGetArg
    lda plzV
    sta plzTmp
    lda plzV+1
    sta plzTmp2
    lda #4                       // PRINT_TAIL
    jsr plWPush
    lda #99
    sta PL_S_PR1
    lda #1                       // the next head
    jsr plWGetArg
    jsr plWPushV                 // PRINT_V of plzV at PL_S_PR1
    lda #PL_WS_COMMA
    jsr plWPushStr
    jmp plWRun
plWTailOpen:
    lda #PL_WS_RB
    jsr plWPushStr
    lda #99
    sta PL_S_PR1
    lda PL_S_WIB
    sta plzTmp
    lda PL_S_WIC
    sta plzTmp2
    lda #0                       // PRINT_V: the tail itself
    jsr plWPush
    lda #PL_WS_BAR
    jsr plWPushStr
    jmp plWRun

// ==========================================
//  plWNum -- a number: INT or LONG, printed as decimal
// ==========================================
plWNum:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_LONG
    beq plWNumLong
    lda plzV                     // INT: the 13-bit value, sign-extended
    sta PL_S_WNUM
    lda plzV+1
    and #$1f
    sta PL_S_WNUM+1
    lda #0
    sta PL_S_WNUM+2
    sta PL_S_WNUM+3
    lda PL_S_WNUM+1
    and #$10                     // bit 12: negative, so sign-extend the word above it
    beq plWNumGo
    lda PL_S_WNUM+1
    ora #$e0
    sta PL_S_WNUM+1
    lda #$ff
    sta PL_S_WNUM+2
    sta PL_S_WNUM+3
    jmp plWNumGo
plWNumLong:
    lda plzV
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta plzIdx+1
    jsr plIdxInc
    jsr plGetCell                // the low word
    lda plzV
    sta PL_S_WNUM
    lda plzV+1
    sta PL_S_WNUM+1
    jsr plIdxInc
    jsr plGetCell                // the high word
    lda plzV
    sta PL_S_WNUM+2
    lda plzV+1
    sta PL_S_WNUM+3
plWNumGo:
    lda PL_S_WNUM+3
    bpl plWNumPos
    jsr plWNeg32
    lda #$2d                     // '-'
    jsr plPutc
plWNumPos:
    jsr plWPrn32
    jmp plWRun

//  plWPrn32 -- print the 32-bit value in PL_S_WNUM as unsigned decimal
//  Clobbers: A, Y, plzPtr, plzTmp, PL_S_WQ, PL_S_PR1, PL_S_WCNT, PL_S_WLEAD
plWPrn32:
    lda #<plPow10
    sta plzPtr
    lda #>plPow10
    sta plzPtr+1
    lda #10
    sta PL_S_WCNT
    lda #0
    sta PL_S_WLEAD
plWNLoop:
    jsr plWDigit                 // A = the digit, PL_S_WNUM reduced
    sta plzTmp
    lda PL_S_WLEAD
    bne plWNPrint
    lda PL_S_WCNT
    cmp #1
    beq plWNPrint                // the units digit always prints
    lda plzTmp
    beq plWNNext                 // a leading zero
plWNPrint:
    lda #1
    sta PL_S_WLEAD
    lda plzTmp
    clc
    adc #$30
    jsr plPutc
plWNNext:
    lda plzPtr
    clc
    adc #4
    sta plzPtr
    lda plzPtr+1
    adc #0
    sta plzPtr+1
    dec PL_S_WCNT
    bne plWNLoop
    rts

//  plWNeg32 -- PL_S_WNUM = -PL_S_WNUM (two's complement, 32 bits)
//  Clobbers: A
plWNeg32:
    lda PL_S_WNUM
    eor #$ff
    clc
    adc #1
    sta PL_S_WNUM
    lda PL_S_WNUM+1
    eor #$ff
    adc #0
    sta PL_S_WNUM+1
    lda PL_S_WNUM+2
    eor #$ff
    adc #0
    sta PL_S_WNUM+2
    lda PL_S_WNUM+3
    eor #$ff
    adc #0
    sta PL_S_WNUM+3
    rts

// ==========================================
//  plWDigit -- one decimal digit by subtraction of the power
//  In:  plzPtr = the power (4 bytes, little-endian), PL_S_WNUM = the value
//  Out: A = the digit, PL_S_WNUM reduced by digit x the power
//  Clobbers: A, Y, plzTmp, plzTmp2, PL_S_WQ, PL_S_PR1
// ==========================================
plWDigit:
    lda #0
    sta PL_S_PR1
pwdSub:
    ldy #0
    lda PL_S_WNUM
    sec
    sbc (plzPtr),y
    sta PL_S_WQ
    iny
    lda PL_S_WNUM+1
    sbc (plzPtr),y
    sta PL_S_WQ+1
    iny
    lda PL_S_WNUM+2
    sbc (plzPtr),y
    sta PL_S_WQ+2
    iny
    lda PL_S_WNUM+3
    sbc (plzPtr),y
    sta PL_S_WQ+3
    bcc pwdDone                  // it does not go: done
    lda PL_S_WQ
    sta PL_S_WNUM
    lda PL_S_WQ+1
    sta PL_S_WNUM+1
    lda PL_S_WQ+2
    sta PL_S_WNUM+2
    lda PL_S_WQ+3
    sta PL_S_WNUM+3
    inc PL_S_PR1
    jmp pwdSub
pwdDone:
    lda PL_S_PR1
    rts

//  the decimal powers, 10^9 down to 10^0, 4 bytes each (little-endian)
plPow10:
    .byte $00, $ca, $9a, $3b     // 1,000,000,000
    .byte $00, $e1, $f5, $05     // 100,000,000
    .byte $80, $96, $98, $00     // 10,000,000
    .byte $40, $42, $0f, $00     // 1,000,000
    .byte $a0, $86, $01, $00     // 100,000
    .byte $10, $27, $00, $00     // 10,000
    .byte $e8, $03, $00, $00     // 1,000
    .byte $64, $00, $00, $00     // 100
    .byte $0a, $00, $00, $00     // 10
    .byte $01, $00, $00, $00     // 1

//  the item strings
plWStrTab:
    .word plWsRP, plWsComma, plWsRB, plWsBar, plWsSp, plWsMore, plWsRBr
plWsRP:
    .text ")"
    .byte 0
plWsComma:
    .text ","
    .byte 0
plWsRB:
    .text "]"
    .byte 0
plWsBar:
    .byte PL_SCR_BAR             // "|" -- the bar is not ASCII in screencode_mixed
    .byte 0
plWsSp:
    .text " "
    .byte 0
plWsRBr:
    .byte PL_SCR_RBR, 0          // "}": prolog.fnt's glyph
plWsMore:
    .text " ..."
    .byte 0

//  plAnswer -- the solved query's answer: each named variable that is bound, as
//  Name = Value (writeq), joined by ", "; "true" when there is none. The caller ends the
//  line (with "." or, when more is asked for, " ;"). Out: A = how many were shown.
//  A name that starts with '_' is not shown.
plAnswerOv:
    lda #0
    sta PL_S_VLOOP
    sta PL_S_CPEX                // how many have been shown
plAnLoop:
    lda PL_S_VLOOP
    cmp PL_S_VN
    bcs plAnEnd
    tax
    lda PL_S_VAR,x               // the name
    clc
    adc #<PL_S_VARNAMES
    sta plzLP
    lda #>PL_S_VARNAMES
    adc #0
    sta plzLP+1
    ldy #0
    lda (plzLP),y
    cmp #$60
    beq plAnNext                  // '_Name': not shown
    lda PL_S_VAR+1,x             // its value
    sta plzV
    lda PL_S_VAR+2,x
    sta plzV+1
    jsr plDeref
    lda plzV+1
    and #>TAG_MASK
    beq plAnNext                  // unbound: not shown
    lda plzV
    pha
    lda plzV+1
    pha
    lda PL_S_CPEX
    beq plAnFirst
    lda #<plStrSep
    sta kPtr
    lda #>plStrSep
    sta kPtr+1
    jsr plPuts
plAnFirst:
    inc PL_S_CPEX
    lda plzLP
    sta kPtr
    lda plzLP+1
    sta kPtr+1
    jsr plPuts
    lda #<plStrEq
    sta kPtr
    lda #>plStrEq
    sta kPtr+1
    jsr plPuts
    pla
    sta plzV+1
    pla
    sta plzV
    jsr plWqOv
plAnNext:
    lda PL_S_VLOOP
    clc
    adc #3
    sta PL_S_VLOOP
    jmp plAnLoop
plAnEnd:
    lda PL_S_CPEX                // A = how many were shown
    bne plAnDone
    lda #<plStrTrue
    sta kPtr
    lda #>plStrTrue
    sta kPtr+1
    jsr plPuts
    lda #0
plAnDone:
    rts

//  plPrSpace -- one space; plPrByte -- A in decimal
plPrSpace:
    lda #$20
    jmp plPutc
plPrByte:
    ldx #0
//  plPrWord -- the unsigned 16-bit number A (low), X (high), in decimal
plPrWord:
    sta PL_S_WNUM
    stx PL_S_WNUM+1
    lda #0
    sta PL_S_WNUM+2
    sta PL_S_WNUM+3
    jmp plWPrn32

//  plWClauseOv -- a stored clause (plzV) as save/1 and listing/1 write it: its writeq,
//  then its full stop (after a space when the text ends in a symbol
//  character, which would take the stop into its atom) and its line end
plWClauseOv:
    jsr plWqOv
    lda PL_S_LASTC
    jsr plIsGraphic
    bcc pstDot
    lda #$20
    jsr plPutc
pstDot:
    lda #$2e
    jsr plPutc
    bit PL_S_OUTF
    bmi pstFile
    jmp kNewline
pstFile:
    lda #$0d                     // the text files' line end: CR, NUL
    jsr plPutc
    lda #0
    jmp plPutc

//  plConsoleErrOv -- what follows the console's error message (overlay F prints it): a
//  syntax error's line number, an unknown predicate's name/arity
plConsoleErrOv:
    lda PL_S_ERR
    beq pceLine
    cmp #PL_E_FSYN
    bne pceUnknown
pceLine:
    lda PL_S_PLINE
    ldx PL_S_PLINEH
    jmp plPrWord
pceUnknown:
    cmp #PL_E_UNKNOWN
    bne pceDone
    jsr plPrSpace
    lda PL_S_FID
    ldx #0
    jsr plWAtomName
    lda #'/'
    jsr plPutc
    lda PL_S_FAR
    jmp plPrByte
pceDone:
    rts

// the console's strings
plStrTrue:
    .text "true"
    .byte 0
plStrSep:
    .text ", "
    .byte 0
plStrEq:
    .text " = "
    .byte 0

