// ==========================================
//  prolog-arith.inc -- arithmetic (S8): is/2, the comparisons, succ/2
// ==========================================
//  plEval computes an expression in 32-bit two's complement, wrapping on overflow, with
//  no 6502 recursion: a work stack of the expressions still to do (PL_S_AWSTK: a cell
//  to evaluate, or an operation to apply to the values done) and a value stack of the
//  results (PL_S_AVSTK), both in the shared scratch -- an evaluation calls no other user
//  of it. The operations: + - * / // mod, unary -, abs, sign. There are no floats, so /
//  truncates as // does; mod takes the divisor's sign (ISO); a division by zero is an
//  error. A result is made canonical by plMkNum, so 2+3 is the very cell 5 is.

.const PL_AOP_ADD  = 1
.const PL_AOP_SUB  = 2
.const PL_AOP_MUL  = 3
.const PL_AOP_DIV  = 4                          // / -- truncating, as //
.const PL_AOP_IDIV = 5                          // //
.const PL_AOP_MOD  = 6
.const PL_AOP_NEG  = 7
.const PL_AOP_ABS  = 8
.const PL_AOP_SIGN = 9

// ==========================================
//  plEval -- the value of the expression plzV
//  Out: C=0: PL_S_WNUM = the value; C=1: PL_S_ERR -- PL_E_ARG (an unbound variable, or
//       a term that is not an expression), PL_E_ZERO, PL_E_DEEP (nested too deep)
// ==========================================
plEval:
    lda #0
    sta PL_S_CPYN                // the work stack's bytes
    sta PL_S_CPYVN               // the value stack's bytes
    jsr pevWPush
pevLoop:
    ldx PL_S_CPYN
    bne pevPop
    jsr pevVPop                  // the one value left
    ldx #3
pevResult:
    lda PL_S_AA,x
    sta PL_S_WNUM,x
    dex
    bpl pevResult
    clc
    rts
pevPop:
    dex
    dex
    dex
    dex
    stx PL_S_CPYN
    lda PL_S_AWSTK+2,x           // an operation to apply?
    :PLBNE(pevApply)
    lda PL_S_AWSTK,x
    sta plzV
    lda PL_S_AWSTK+1,x
    sta plzV+1
    jsr plDeref
    jsr plTagBit
    cmp #8                       // a number: its value
    bcc pevNotNum
    cmp #32
    :PLBCS(pevBad)
    jsr plNumGet
    ldx #3
pevNum:
    lda PL_S_WNUM,x
    sta PL_S_AA,x
    dex
    bpl pevNum
    jsr pevVPush
    :PLBCS(pevRet)
    jmp pevLoop
pevNotNum:
    cmp #2                       // a compound: an operator, then its operands
    bne pevBad
    jsr plStrHdr
    jsr plHdrArity
    tay
    lda plzV                     // the functor's operation
    ldx #0
    cpy #1
    beq pevUnary
    cpy #2
    bne pevBad
    sec
    sbc #ATM_PLUS
    cmp #6
    bcs pevBad
    adc #1                       // C=0: + .. mod are 1 .. 6
    jmp pevOp
pevUnary:
    ldx #PL_AOP_NEG
    cmp #ATM_MINUS
    beq pevOpX
    ldx #PL_AOP_ABS
    cmp #ATM_ABS
    beq pevOpX
    ldx #PL_AOP_SIGN
    cmp #ATM_SIGN
    bne pevBad
pevOpX:
    txa
pevOp:
    sta plzTmp                   // the operation, done after its operands
    sty plzTmp2                  // the arity
    lda plzIdx                   // the header's cell, over the pushes
    pha
    lda plzIdx+1
    pha
    lda plzTmp
    jsr pevWPushOp
    pla
    sta plzIdx+1
    pla
    sta plzIdx
    bcs pevRet
    lda plzTmp2                  // the operands, the last pushed first: the first is
    clc                          // evaluated first
    adc plzIdx
    sta plzIdx
    bcc *+4
    inc plzIdx+1
pevArgs:
    jsr plGetCell
    lda plzIdx
    pha
    lda plzIdx+1
    pha
    jsr pevWPush
    pla
    sta plzIdx+1
    pla
    sta plzIdx
    bcs pevRet
    dec plzTmp2
    beq pevLoopJ
    lda plzIdx
    bne *+4
    dec plzIdx+1
    dec plzIdx
    jmp pevArgs
pevLoopJ:
    jmp pevLoop
pevBad:
    :PLERR(PL_E_ARG)             // an unbound variable, an atom, or not an operator
    sec
pevRet:
    rts

//  pevApply -- operation A on the values: B is popped, then A (a unary one has no B)
pevApply:
    sta plzTmp
    cmp #PL_AOP_NEG
    bcs pevOne
    jsr pevVPop                  // B
    ldx #3
pevB:
    lda PL_S_AA,x
    sta PL_S_AB,x
    dex
    bpl pevB
pevOne:
    jsr pevVPop                  // A
    lda plzTmp
    asl
    tax
    lda pevOps-2,x
    sta plzPtr2
    lda pevOps-1,x
    sta plzPtr2+1
    jsr pevJump
    bcs pevRet
    jsr pevVPush
    bcs pevRet
    jmp pevLoop
pevJump:
    jmp (plzPtr2)

//  pevWPush -- the cell plzV to evaluate; pevWPushOp -- operation A to apply
//  C=1: the work stack is full
pevWPush:
    lda #0
pevWPushOp:
    ldx PL_S_CPYN
    cpx #4 * PL_S_AWMAX
    bcs pevDeep
    sta PL_S_AWSTK+2,x
    lda plzV
    sta PL_S_AWSTK,x
    lda plzV+1
    sta PL_S_AWSTK+1,x
    inx
    inx
    inx
    inx
    stx PL_S_CPYN
    clc
    rts
pevDeep:
    :PLERR(PL_E_DEEP)
    sec
    rts

//  pevVPush -- PL_S_AA onto the value stack (C=1: full); pevVPop -- the top into PL_S_AA
pevVPush:
    ldx PL_S_CPYVN
    cpx #4 * PL_S_AWMAX
    bcs pevDeep
    ldy #0
pevVPu:
    lda PL_S_AA,y
    sta PL_S_AVSTK,x
    inx
    iny
    cpy #4
    bne pevVPu
    stx PL_S_CPYVN
    clc
    rts
pevVPop:
    ldx PL_S_CPYVN
    ldy #3
pevVPo:
    dex
    lda PL_S_AVSTK,x
    sta PL_S_AA,y
    dey
    bpl pevVPo
    stx PL_S_CPYVN
    rts

//  the operations: PL_S_AA (op) PL_S_AB -> PL_S_AA; C=1: an error (PL_S_ERR)
pevOps:
    .word plAAdd, plASub, plAMul, plADiv, plADiv, plAMod, plANeg, plAAbs, plASign

plAAdd:
    clc
    ldx #0
    ldy #4
paaLoop:
    lda PL_S_AA,x
    adc PL_S_AB,x
    sta PL_S_AA,x
    inx
    dey
    bne paaLoop
    clc
    rts

plASub:
    sec
    ldx #0
    ldy #4
pasLoop:
    lda PL_S_AA,x
    sbc PL_S_AB,x
    sta PL_S_AA,x
    inx
    dey
    bne pasLoop
    clc
    rts

//  plAMul -- the low 32 bits of A x B: shift and add (the same bits signed or not)
plAMul:
    ldx #3
pamZero:
    lda #0
    sta PL_S_AR,x
    dex
    bpl pamZero
    ldy #32
pamLoop:
    lsr PL_S_AB+3                // B's low bit out
    ror PL_S_AB+2
    ror PL_S_AB+1
    ror PL_S_AB
    bcc pamShift
    tya                          // the bit count, over the add (Y counts it)
    pha
    clc
    ldx #0
    ldy #4
pamAdd:
    lda PL_S_AR,x
    adc PL_S_AA,x
    sta PL_S_AR,x
    inx
    dey                          // dey: the carry rides on to the next byte
    bne pamAdd
    pla
    tay
pamShift:
    asl PL_S_AA
    rol PL_S_AA+1
    rol PL_S_AA+2
    rol PL_S_AA+3
    dey
    bne pamLoop
    ldx #3
pamOut:
    lda PL_S_AR,x
    sta PL_S_AA,x
    dex
    bpl pamOut
    clc
    rts

//  plADiv -- A / B truncated toward zero; plAMod -- A mod B with the divisor's sign
plADiv:
    jsr plADivide
    bcs padRet
    lda PL_S_ASGN                // the quotient is negative when the signs differ
    and #$81
    beq padOk
    cmp #$81
    beq padOk
    jsr plANeg
padOk:
    clc
padRet:
    rts
plAMod:
    jsr plADivide
    bcs padRet
    ldx #3                       // the remainder, with the dividend's sign
pamdR:
    lda PL_S_AR,x
    sta PL_S_AA,x
    dex
    bpl pamdR
    lda PL_S_ASGN
    bpl pamdPos
    jsr plANeg
pamdPos:
    lda PL_S_AA                  // a remainder of 0 stays 0
    ora PL_S_AA+1
    ora PL_S_AA+2
    ora PL_S_AA+3
    beq padOk
    lda PL_S_AA+3                // a sign other than the divisor's: add the divisor
    eor PL_S_AB+3
    bpl padOk
    jmp plAAdd

//  plADivide -- |A| / |B|: the quotient in PL_S_AA, the remainder in PL_S_AR; B is
//  left with its sign. PL_S_ASGN bit 7 = A was negative, bit 0 = B is negative.
//  C=1: B is 0 (PL_E_ZERO)
plADivide:
    lda PL_S_AB
    ora PL_S_AB+1
    ora PL_S_AB+2
    ora PL_S_AB+3
    bne padGo
    :PLERR(PL_E_ZERO)
    sec
    rts
padGo:
    lda PL_S_AA+3
    and #$80
    sta PL_S_ASGN
    bpl padAPos
    jsr plANeg
padAPos:
    lda PL_S_AB+3
    bpl padBPos
    inc PL_S_ASGN                // bit 0: B is negative
    jsr pabSwap                  // |B|, by negating it through A
    jsr plANeg
    jsr pabSwap
padBPos:
    ldx #3
padZero:
    lda #0
    sta PL_S_AR,x
    dex
    bpl padZero
    ldy #32
padLoop:
    asl PL_S_AA                  // the next bit of A into the remainder
    rol PL_S_AA+1
    rol PL_S_AA+2
    rol PL_S_AA+3
    rol PL_S_AR
    rol PL_S_AR+1
    rol PL_S_AR+2
    rol PL_S_AR+3
    lda PL_S_AR                  // the remainder >= |B|: subtract, and the bit is 1
    cmp PL_S_AB
    lda PL_S_AR+1
    sbc PL_S_AB+1
    lda PL_S_AR+2
    sbc PL_S_AB+2
    lda PL_S_AR+3
    sbc PL_S_AB+3
    bcc padNext
    sta PL_S_AR+3                // the top byte is the compare's; C=1, so the rest again
    lda PL_S_AR
    sbc PL_S_AB
    sta PL_S_AR
    lda PL_S_AR+1
    sbc PL_S_AB+1
    sta PL_S_AR+1
    lda PL_S_AR+2
    sbc PL_S_AB+2
    sta PL_S_AR+2
    inc PL_S_AA
padNext:
    dey
    bne padLoop
    lda PL_S_ASGN                // B back to its sign (mod adds it)
    lsr
    bcc padDone
    jsr pabSwap
    jsr plANeg
    jsr pabSwap
padDone:
    clc
    rts
//  pabSwap -- PL_S_AA <-> PL_S_AB
pabSwap:
    ldx #3
pabsLoop:
    lda PL_S_AA,x
    ldy PL_S_AB,x
    sta PL_S_AB,x
    tya
    sta PL_S_AA,x
    dex
    bpl pabsLoop
    rts

plANeg:
    sec
    ldx #0
    ldy #4
panLoop:
    lda #0
    sbc PL_S_AA,x
    sta PL_S_AA,x
    inx
    dey
    bne panLoop
    clc
    rts

plAAbs:
    lda PL_S_AA+3
    bmi plANeg
    clc
    rts

plASign:
    lda PL_S_AA+3
    bmi pasNeg
    ora PL_S_AA
    ora PL_S_AA+1
    ora PL_S_AA+2
    beq pasOut                   // 0 stays 0
    lda #1
    ldx #0
    beq pasSet                   // always
pasNeg:
    lda #$ff
    tax
pasSet:
    sta PL_S_AA
    stx PL_S_AA+1
    stx PL_S_AA+2
    stx PL_S_AA+3
pasOut:
    clc
    rts

// ==========================================
//  is/2, the comparisons, succ/2
// ==========================================

//  X is E
biIs:
    lda #2
    jsr plGoalArg
    jsr plEval
    :PLBCS(slvErr)
    jsr plMkNumW                 // plzW = the canonical number
    :PLBCS(slvErr)
    lda #1
    jmp biUnifyArg

//  plMkNumW -- plzW = the canonical number cell for PL_S_WNUM; C=1: out of memory
plMkNumW:
    lda PL_S_WNUM
    sta plzV
    lda PL_S_WNUM+1
    sta plzV+1
    lda PL_S_WNUM+2
    sta plzW
    lda PL_S_WNUM+3
    sta plzW+1
    jsr plMkNum
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    rts

//  =:= =\= < > =< >=: both sides evaluated, then compared as signed 32-bit values
biArithCmp:
    lda #1
    jsr plGoalArg
    jsr plEval
    :PLBCS(slvErr)
    ldx #3
bacSave:
    lda PL_S_WNUM,x
    sta PL_S_AC,x
    dex
    bpl bacSave
    lda #2
    jsr plGoalArg
    jsr plEval
    :PLBCS(slvErr)
    ldx #3                       // 2: equal
bacEq:
    lda PL_S_AC,x
    cmp PL_S_WNUM,x
    bne bacDiff
    dex
    bpl bacEq
    lda #2
    bne bacMask                  // always
bacDiff:
    lda PL_S_AC                  // left - right, signed: 1 when the left is less
    cmp PL_S_WNUM
    lda PL_S_AC+1
    sbc PL_S_WNUM+1
    lda PL_S_AC+2
    sbc PL_S_WNUM+2
    lda PL_S_AC+3
    sbc PL_S_WNUM+3
    bvc *+4
    eor #$80
    bmi bacLess
    lda #4
    bne bacMask                  // always
bacLess:
    lda #1
bacMask:
    ldx PL_S_FID
    and plArithMask-ATM_IS-1,x   // < is atom 11 .. =\= atom 16
    :PLBEQ(slvBacktrack)
    jmp slvProceed

//  succ(X, Y): Y = X + 1, X >= 0 -- from whichever side is a number
biSucc:
    lda #1
    jsr biArgD
    jsr plTagBit
    and #8 | 16
    beq bsuY
    jsr plNumGet                 // X: Y is X + 1
    lda PL_S_WNUM+3
    :PLBMI(biArgErr)
    jsr bsuAdd1
    jsr plMkNumW
    :PLBCS(slvErr)
    lda #2
    jmp biUnifyArg
bsuY:
    lda #2                       // Y: X is Y - 1
    jsr biArgD
    jsr plTagBit
    and #8 | 16
    :PLBEQ(biArgErr)
    jsr plNumGet
    lda PL_S_WNUM+3
    :PLBMI(biArgErr)
    ora PL_S_WNUM+2
    ora PL_S_WNUM+1
    ora PL_S_WNUM
    :PLBEQ(slvBacktrack)         // succ(X, 0) has no answer
    lda PL_S_WNUM                // - 1
    sec
    sbc #1
    sta PL_S_WNUM
    ldx #1
    ldy #3
bsuSub:
    lda PL_S_WNUM,x
    sbc #0
    sta PL_S_WNUM,x
    inx
    dey                          // dey: the borrow rides on to the next byte
    bne bsuSub
    jsr plMkNumW
    :PLBCS(slvErr)
    lda #1
    jmp biUnifyArg
//  bsuAdd1 -- PL_S_WNUM + 1
bsuAdd1:
    inc PL_S_WNUM
    bne bsuRet
    inc PL_S_WNUM+1
    bne bsuRet
    inc PL_S_WNUM+2
    bne bsuRet
    inc PL_S_WNUM+3
bsuRet:
    rts

//  the results each comparison accepts (1 less, 2 equal, 4 greater), from < (atom 11)
plArithMask:
    .byte 1                      // <
    .byte 4                      // >
    .byte 1 | 2                  // =<
    .byte 4 | 2                  // >=
    .byte 2                      // =:=
    .byte 1 | 4                  // =\=
