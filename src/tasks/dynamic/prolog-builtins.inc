// ==========================================
//  prolog-builtins.inc -- the built-ins that are not arithmetic (S7)
// ==========================================
//  Each built-in is a handler the solver jumps to (plBiJmp) with PL_S_GOAL the goal,
//  dereferenced, PL_S_FID/PL_S_FAR its functor. A handler ends by jumping to
//  slvProceed (it succeeded), slvBacktrack (it failed), slvFailOrErr (a routine it called
//  failed: an error if PL_S_ERR is set), or biUnifyArg (its answer is one argument).
//
//  findall/3 runs its goal inside the solver: a PL_CPK_FINDALL choice point holds the
//  solutions found so far, and a frame whose goal is an internal one (TAG_INTERNAL)
//  copies each solution onto the list and fails into the next. A solution's copy is
//  kept as an assert keeps a clause: the generation moves on, so no backtracking resets
//  the heap below it. bagof/3 and setof/3 are Prolog (plPreludeText) over findall,
//  keysort and the two helpers '$bag'/4 and '$groups'/2.
//
//  Standard order (plCompare): variables < numbers < atoms < compounds; numbers by
//  value, atoms by their names in character order, compounds by arity, then name, then
//  arguments from the left. sort/2, msort/2 and keysort/2 are one stable merge sort
//  over it, on lists of up to 255 elements.

// ==========================================
//  the helpers
// ==========================================

//  biArgD -- plzV = argument A of the goal, dereferenced
biArgD:
    jsr plGoalArg
    jmp plDeref

//  biUnifyArg -- unify argument A of the goal with plzW: proceed, or fail
biUnifyArg:
    jsr plGoalArg
    jsr plUnify
    :PLBCC(slvProceed)
    jmp slvFailOrErr

//  biArgErr -- a built-in's argument is unbound or of the wrong kind
biArgErr:
    :PLERR(PL_E_ARG)
    sec
    rts

//  plTagBit -- A = one bit for plzV's tag: REF 1, STR 2, ATM 4, INT 8, LONG 16
plTagBit:
    lda plzV+1
    lsr
    lsr
    lsr
    lsr
    lsr
    tax
    lda plTagBits,x
    rts

//  plSmallInt -- C=0: A = the value of plzV (dereferenced), an INT 0..255; C=1: not one
plSmallInt:
    lda plzV+1
    cmp #>TAG_INT
    bne psiNo
    lda plzV
    clc
    rts
psiNo:
    sec
    rts

//  plSetKey -- PL_S_FID/PL_S_FAR from the callable term plzV; C=1: not callable
plSetKey:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_ATM
    beq pskAtom
    cmp #>TAG_STR
    bne psiNo
    lda plzV                     // a compound: its header
    pha
    lda plzV+1
    pha
    jsr plStrHdr
    lda plzV
    sta PL_S_FID
    jsr plHdrArity
    sta PL_S_FAR
    pla
    sta plzV+1
    pla
    sta plzV
    clc
    rts
pskAtom:
    lda plzV
    sta PL_S_FID
    lda #0
    sta PL_S_FAR
    clc
    rts

//  plNumGet -- PL_S_WNUM = the 32-bit value of the number plzV (dereferenced)
plNumGet:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_LONG
    beq pngLong
    lda plzV                     // INT: the 13-bit value, sign-extended
    sta PL_S_WNUM
    lda plzV+1
    and #$1f
    ldx #0
    cmp #$10                     // bit 12: negative
    bcc pngPos
    ora #$e0
    dex
pngPos:
    sta PL_S_WNUM+1
    stx PL_S_WNUM+2
    stx PL_S_WNUM+3
    rts
pngLong:
    jsr plStrHdr                 // plzIdx = the LONG's own cell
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
    rts

// ==========================================
//  the built-ins in overlays B1 and B2: a wrapper each, and the actions they return
// ==========================================
//  each wrapper is its function's lda, the bit abs opcode ($2c) skipping the next
//  wrapper's lda, down to the one call
biCmpOp:
    lda #0
    .byte $2c
biCompare:
    lda #1
    .byte $2c
biSort:
    lda #2
    .byte $2c
biGroups:
    lda #3
    jsr plOvB1
    jmp plBiAct
biFunctor:
    lda #0
    .byte $2c
biArg:
    lda #1
    .byte $2c
biUniv:
    lda #2
    .byte $2c
biCopy:
    lda #3
    .byte $2c
biTermVars:
    lda #4
    .byte $2c
biBag:
    lda #5
    jsr plOvB2
    jmp plBiAct

//  plBiAct -- act on the action a built-in in an overlay returned in A: 0 proceed, 1 fail,
//  2 fail (an error if PL_S_ERR is set), 3 an error
plBiAct:
    cmp #1
    :PLBCC(slvProceed)
    :PLBEQ(slvBacktrack)
    cmp #2
    :PLBEQ(slvFailOrErr)
    jmp slvErr

//  the return helpers an overlay's built-in ends at: each returns from the overlay's
//  entry to its stub with the action in A
biRProceed:
    lda #0
    rts
biRFail:
    lda #1
    rts
biRArgErr:
    :PLERR(PL_E_ARG)
biRErr:
    lda #3
    rts
//  biRUnifyArg -- unify argument A of the goal with plzW: proceed, or fail (or an error)
biRUnifyArg:
    jsr plGoalArg
    jsr plUnify
    bcc biRProceed
biRFailOrErr:
    lda #2
    rts

// ==========================================
//  the type tests, ==, \==, \=, compare/3, once/1
// ==========================================
biType:
    lda #1
    jsr biArgD
    jsr plTagBit
    sta plzTmp
    ldx PL_S_FID
    lda plBiMask-ATM_VAR,x
    and plzTmp
    :PLBEQ(slvBacktrack)
    jmp slvProceed

biIsList:
    lda #1
    jsr biArgD
bilLoop:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_ATM
    bne bilStr
    lda plzV
    cmp #ATM_NIL
    :PLBNE(slvBacktrack)
    jmp slvProceed
bilStr:
    cmp #>TAG_STR
    :PLBNE(slvBacktrack)
    jsr plStrHdr
    lda plzV
    cmp #ATM_DOT
    :PLBNE(slvBacktrack)
    lda plzV+1
    cmp #2 << 2
    :PLBNE(slvBacktrack)
    jsr plIdxInc
    jsr plIdxInc
    jsr plGetCell
    jsr plDeref
    jmp bilLoop

//  A \= B: they do not unify. The try is undone, so it is trailed in full while it runs.
biNotUnify:
    lda PL_S_HB
    pha
    lda PL_S_HB+1
    pha
    jsr plTrailAll
    lda #2
    jsr plGoalArg
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #1
    jsr plGoalArg
    jsr plUnify
    lda #0
    rol                          // 1 = they do not unify
    sta PL_S_FAR
    lda PL_S_UMARK               // whatever the try bound goes
    sta plzV
    lda PL_S_UMARK+1
    sta plzV+1
    jsr plTrailUndo
    pla
    sta PL_S_HB+1
    pla
    sta PL_S_HB
    lda PL_S_FAR
    :PLBEQ(slvBacktrack)
    lda PL_S_ERR
    :PLBNE(slvErr)
    jmp slvProceed

//  once(G): (G -> true ; fail)
biOnce:
    lda #1
    jsr plGoalArg
    lda plzV
    sta PL_S_DBBODY2
    lda plzV+1
    sta PL_S_DBBODY2+1
    lda #ATM_TRUE
    jsr plMkAtom
    lda plzV
    sta PL_S_NODE
    lda plzV+1
    sta PL_S_NODE+1
    lda #ATM_FAIL
    jsr plMkAtom
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    jmp slvIte

//  plNilV -- plzV = []
plNilV:
    lda #ATM_NIL
    jmp plMkAtom

//  plListHead -- the list plzV (or PL_S_GREST when the caller says so) split:
//  plzV = its head, PL_S_GREST = its tail. C=1: not a non-empty list.
plListHead:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_STR
    bne plhNo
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
    cmp #ATM_DOT
    bne plhNo
    lda plzV+1
    cmp #2 << 2
    bne plhNo
    jsr plIdxInc                 // the head, as it is (a deref moves plzIdx)
    jsr plGetCell
    lda plzV
    pha
    lda plzV+1
    pha
    jsr plIdxInc                 // the tail
    jsr plGetCell
    jsr plDeref
    lda plzV
    sta PL_S_GREST
    lda plzV+1
    sta PL_S_GREST+1
    pla
    sta plzV+1
    pla
    sta plzV
    jsr plDeref                  // the head, dereferenced
    clc
    rts
plhNo:
    sec
    rts

//  plListLen -- A = the length of the proper list PL_S_GREST (it is kept); C=1: not a
//  proper list, or longer than 255
plListLen:
    lda PL_S_GREST
    sta plzV
    lda PL_S_GREST+1
    sta plzV+1
    lda #0
    sta PL_S_LCNT
pllLoop:
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_ATM
    bne pllStr
    lda plzV
    cmp #ATM_NIL
    bne plhNo
    lda PL_S_LCNT
    clc
    rts
pllStr:
    cmp #>TAG_STR
    bne plhNo
    jsr plStrHdr
    lda plzV
    cmp #ATM_DOT
    bne plhNo
    lda plzV+1
    cmp #2 << 2
    bne plhNo
    jsr plIdxInc
    jsr plIdxInc
    jsr plGetCell
    jsr plDeref
    inc PL_S_LCNT
    bne pllLoop
    sec
    rts

// ==========================================
//  findall/3
// ==========================================
biFindall:
    lda PL_S_GOAL                // the choice point holds the findall term and the list
    sta plzW
    lda PL_S_GOAL+1
    sta plzW+1
    lda #0
    sta PL_S_DBCUR               // no solution yet (its NODE)
    sta PL_S_DBCUR+1
    sta PL_S_CUTB                // ... nor a last one (its CUTB)
    sta PL_S_CUTB+1
    lda #PL_CPK_FINDALL
    jsr plPushCP
    :PLBCS(slvErr)
    jsr plCpPtr                  // the collector's frame: its barrier names the choice point
    lda plzPtr
    sta PL_S_CUTB
    lda plzPtr+1
    sta PL_S_CUTB+1
    lda #<(TAG_INTERNAL | PL_IN_COLLECT)
    sta plzW
    lda #>(TAG_INTERNAL | PL_IN_COLLECT)
    sta plzW+1
    lda #0
    sta plzTmpW
    sta plzTmpW+1
    jsr plEnvPush
    :PLBCS(slvErr)
    lda PL_S_BTOP                // the goal runs with a barrier of its own
    sta PL_S_CUTB
    lda PL_S_BTOP+1
    sta PL_S_CUTB+1
    lda #2
    jsr plGoalArg
    jmp slvGoalV

//  slvInternal -- an internal goal: findall's collector (the only one). PL_S_CUTB is
//  the findall's choice point: a copy of its template joins the list, and the goal fails
//  into its next solution.
slvInternal:
    lda PL_S_CUTB
    sta plzPtr
    lda PL_S_CUTB+1
    sta plzPtr+1
    ldy #PL_CP_GOAL              // the template: the findall term's first argument
    lda (plzPtr),y
    sta plzV
    iny
    lda (plzPtr),y
    sta plzV+1
    jsr plStrHdr
    jsr plIdxInc
    jsr plGetCell
    jsr plCopyValue
    :PLBCS(slvErr)
    lda plzV                     // the node '.'(Copy, [])
    sta plzW
    lda plzV+1
    sta plzW+1
    jsr plNilV
    lda #ATM_DOT
    jsr plMkOp2
    :PLBCS(slvErr)
    lda plzV
    sta PL_S_DBNODE
    lda plzV+1
    sta PL_S_DBNODE+1
    lda PL_S_CUTB
    sta plzPtr
    lda PL_S_CUTB+1
    sta plzPtr+1
    ldy #PL_CP_NODE              // the first solution: the list's head
    lda (plzPtr),y
    iny
    ora (plzPtr),y
    bne sinLink
    lda PL_S_DBNODE+1
    sta (plzPtr),y
    dey
    lda PL_S_DBNODE
    sta (plzPtr),y
    jmp sinLast
sinLink:
    ldy #PL_CP_CUTB              // a later one: the last node's tail cell is it
    lda (plzPtr),y
    clc
    adc #2
    sta plzIdx
    iny
    lda (plzPtr),y
    and #>PAY_MASK
    adc #0
    sta plzIdx+1
    lda PL_S_DBNODE
    sta plzV
    lda PL_S_DBNODE+1
    sta plzV+1
    jsr plPutCell
    lda PL_S_CUTB
    sta plzPtr
    lda PL_S_CUTB+1
    sta plzPtr+1
sinLast:
    ldy #PL_CP_CUTB              // and the last node is it
    lda PL_S_DBNODE
    sta (plzPtr),y
    iny
    lda PL_S_DBNODE+1
    sta (plzPtr),y
    inc PL_S_GCGEN               // no backtracking resets the heap below the copy
    jmp slvBacktrack

//  slvFaDone -- backtracking reached a findall's choice point (plzPtr): every solution
//  is in; the list goes to the third argument
slvFaDone:
    ldy #PL_CP_NODE
    lda (plzPtr),y
    sta plzW
    iny
    lda (plzPtr),y
    sta plzW+1
    ora plzW
    bne sfdList
    lda #ATM_NIL                 // none: []
    sta plzW
    lda #>TAG_ATM
    sta plzW+1
sfdList:
    lda plzPtr                   // the choice point is spent
    sta PL_S_BTOP
    lda plzPtr+1
    sta PL_S_BTOP+1
    jsr plSetHB
    lda #3
    jmp biUnifyArg

// ==========================================
//  write/1, writeq/1, print/1, nl/0, tab/1
// ==========================================
biWrite:
    lda #1
    jsr plGoalArg
    lda PL_S_IOF                 // the output file's, while one is open
    and #$e0
    sta PL_S_OUTF
    lda PL_S_FID
    cmp #ATM_WRITE
    bne bwQ
    jsr plWriteRaw
    jmp bwDone
bwQ:
    jsr plWriteTerm
bwDone:
    lda #0                       // the console's own text goes to the screen
    sta PL_S_OUTF
    jmp slvProceed

biNl:
    bit PL_S_IOF
    :PLBMI(biNlFile)
    jsr kNewline
    jmp slvProceed

biTab:
    bit PL_S_IOF
    :PLBMI(biTabFile)
    lda #1
    jsr biArgD
    jsr plSmallInt
    :PLBCS(biArgErr)
    tax
btLoop:
    txa
    :PLBEQ(slvProceed)
    pha
    lda #$20
    jsr kPrintChar
    pla
    tax
    dex
    jmp btLoop

// ==========================================
//  read/1, get_char/1, put_char/1: the keyboard and the screen
// ==========================================
//  read(X): a term typed at "|: ", over as many lines as it takes to its full stop, as
//  the console reads a query, or the input file's next one (see/1) -- overlay F puts
//  the text in the line buffer; RUN/STOP or the file's end is end_of_file. Its variables
//  are its own: the reader looks names up from the query's last entry on, and the
//  query's table is put back after it. The line is read once: a rerun after a
//  collection (PL_S_RDKEEP) parses the same buffer again.
biRead:
    lda PL_S_RDKEEP
    bne brdParse
    lda #PL_OF_READ              // C=1: an error; A = 0: end_of_file; A = 1: a line
    jsr plOvF
    bcs brdErr
    cmp #0
    bne brdGot
    lda #ATM_EOF
    jsr plMkAtom
    jmp brdUnify
brdGot:
    lda #1
    sta PL_S_RDKEEP
brdParse:
    lda PL_S_VN
    sta PL_S_RDVN
    lda PL_S_VARTOP
    sta PL_S_RDVTOP
    jsr plReadInit
    lda PL_S_RDVN
    sta PL_S_VN
    sta PL_S_VBASE
    lda PL_S_RDVTOP
    sta PL_S_VARTOP
    jsr plReadTerm               // C=1: it did not read (PL_S_ERR)
    php
    lda PL_S_RDVN                // the query's table again
    sta PL_S_VN
    lda PL_S_RDVTOP
    sta PL_S_VARTOP
    plp                          // PL_S_VBASE stays: every read's plReadInit clears it
    bcs brdErr
    lda #0
    sta PL_S_RDKEEP
brdUnify:
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #1
    jmp biUnifyArg
//  an error ends the query, and the next one clears PL_S_RDKEEP; out of memory keeps
//  it, for the rerun after a collection
brdErr:
    lda PL_S_ERR                 // 0: the reader's syntax error, which ends a query too
    bne brdErrGo
    lda #PL_E_FSYN
    sta PL_S_ERR
brdErrGo:
    jmp slvErr

//  the file streams are in overlay C, get_char/1, put_char/1, and nl/0 and tab/1 to the
//  output file in B2: each wrapper is its function's lda, the bit abs opcode ($2c)
//  skipping the next wrapper's lda, down to its piece's call
biSee:
    lda #PL_OC_SEE
    .byte $2c
biSeen:
    lda #PL_OC_SEE + 1
    .byte $2c
biSeeing:
    lda #PL_OC_SEE + 2
    .byte $2c
biTell:
    lda #PL_OC_SEE + 3
    .byte $2c
biTold:
    lda #PL_OC_SEE + 4
    .byte $2c
biTelling:
    lda #PL_OC_SEE + 5
    .byte $2c
biAppend:
    lda #PL_OC_SEE + 6
    jsr plOvC
    jmp plBiAct
biGetChar:
    lda #PL_OB2_GETCH
    .byte $2c
biPutChar:
    lda #PL_OB2_PUTCH
    .byte $2c
biNlFile:
    lda #PL_OB2_NL
    .byte $2c
biTabFile:
    lda #PL_OB2_TAB
    jsr plOvB2
    jmp plBiAct

// ==========================================
//  clause/2, retract/1, abolish/1 (retractall/1 is the prelude's)
// ==========================================
biClause:
    lda #1
    jsr biArgD
    lda #PL_CPK_CLAUSE2
    jmp bcWalk
biRetract:
    lda #1
    jsr biArgD
    jsr plRuleHead
    lda #PL_CPK_RETRACT
bcWalk:
    sta PL_S_CMODE
    lda plzV
    sta PL_S_CALLT
    lda plzV+1
    sta PL_S_CALLT+1
    jsr plSetKey
    :PLBCS(biArgErr)
    jmp slvWalk

biAbolish:
    lda #1
    jsr biArgD
    jsr plDbAbolish              // a predicate that is not there: nothing to do
    jmp slvProceed

// ==========================================
//  garbage_collect/0, gc_stats/3 (overlay G)
// ==========================================
biGc:
    lda #PL_G_SOLVER
    jsr plGc
    :PLBCS(slvErr)
    jmp slvProceed
biGcStats:
    lda #1
    jsr plOvG
    jmp plBiAct

// ==========================================
//  the tables
// ==========================================
//  the tag bits (plTagBit), by the tag's top three bits
plTagBits:
    .byte 1, 2, 4, 8, 16, 32, 0, 0
//  the tags each type test accepts, from var (ATM_VAR) on
plBiMask:
    .byte 1                      // var
    .byte 2 | 4 | 8 | 16         // nonvar
    .byte 4                      // atom
    .byte 8 | 16                 // integer
    .byte 8 | 16                 // number
    .byte 4 | 8 | 16             // atomic
    .byte 2                      // compound
    .byte 2 | 4                  // callable
