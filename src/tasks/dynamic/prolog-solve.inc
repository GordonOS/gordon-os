// ==========================================
//  prolog-solve.inc -- the solver: resolution, backtracking, cut, the control constructs
// ==========================================
//  plSolve runs a goal to its first solution. The machine is flat -- no 6502 recursion:
//
//    PL_S_GOAL   the goal to run next
//    PL_S_CONT   what to do after it: a chain of environment frames (prolog-data.inc's
//                PL_EF_*), each a goal, the frame after it and that goal's cut barrier;
//                0 is the end of the query
//    PL_S_CUTB   the current goal's cut barrier: the choice stack top a '!' cuts back to
//    PL_S_BTOP   the choice stack's top: each choice point (PL_CP_*) is either the next
//                clause of a call or the other branch of a ';', with the trail mark, the
//                heap top and the environment top to go back to
//
//  A call of a user predicate renames the clause (plCopyValue), unifies its head with
//  the goal and runs its body with the cut barrier the call had before its own choice
//  point -- so '!' in a body removes the other clauses and everything the body made
//  before it, and nothing of the caller's. A choice point is made only while another
//  clause is left; the last clause takes it away (it is never cut, it is spent). A
//  clause whose head's first argument cannot match the call's (another atom, number or
//  functor) is passed over before it is renamed, and a choice point is made only while a
//  clause that could match is left -- so a call on a bound first argument leaves no
//  choice point behind.
//
//  The trail is conditional (PL_S_HB): a binding is trailed only when its cell is below
//  the newest choice point's heap top, since a younger cell goes when the heap top is
//  reset. Backtracking resets the heap top only when no assert came after the choice
//  point (PL_S_GCGEN), so a stored clause is never under a reset.
//
//  A frame is taken back when it is the environment stack's top and no choice point
//  holds it, so deterministic code costs a frame only while its continuation is live.
//
//  Out of memory is not final at once. A goal's run and a clause's rename are units: a
//  unit binds nothing before its last allocation, so the collector (overlay G) can run
//  and the unit run again. A goal that runs out is run again from its start (slvAfter,
//  slvResume); a rename that runs out is renamed again (slvRenOom). PL_S_GCTRY allows one
//  collection a unit; the next out-of-memory in the same unit is the error.

// ==========================================
//  plSolve -- run the goal in plzV to its first solution
//  Out: C=0: solved, the bindings in place; C=1: no solution (PL_S_ERR = 0) or an error
//       (PL_S_ERR says which). The choice stack is left as it is: a later step asks it
//       for the next solution.
// ==========================================
plSolve:
    lda #0
    sta PL_S_CONT
    sta PL_S_CONT+1
    sta PL_S_ERR
    sta PL_S_GCTRY
    lda plzTrailLim              // the trail starts empty: every binding it will hold
    sec                          // is the query's
    sbc #<PL_TRAIL_SIZE
    sta plzTrail
    lda plzTrailLim+1
    sbc #>PL_TRAIL_SIZE
    sta plzTrail+1
    lda PL_S_EBASE
    sta PL_S_ETOP
    lda PL_S_EBASE+1
    sta PL_S_ETOP+1
    lda PL_S_BBASE
    sta PL_S_BTOP
    sta PL_S_CUTB
    lda PL_S_BBASE+1
    sta PL_S_BTOP+1
    sta PL_S_CUTB+1
    jsr plSetHB
    jsr slvGoalV
    jmp slvAfter

// ==========================================
//  plSolveNext -- the next solution of the query plSolve last solved: its newest choice
//  point is taken (the console's ';'). Out: as plSolve.
// ==========================================
plSolveNext:
    lda #0
    sta PL_S_ERR
    jsr plSetHB                  // the trail boundary the query had (the console reset it)
    jsr slvBacktrack
//  slvAfter -- the solver stopped: out of memory in a unit that has had no collection is
//  a collection and the unit again (the goal PL_S_GOAL, from its start)
slvAfter:
    bcc slvAfDone
    lda PL_S_ERR
    cmp #PL_E_MEM
    bne slvAfFail
    lda PL_S_GCTRY
    bne slvAfFail
    inc PL_S_GCTRY
    lda #PL_G_SOLVER
    jsr plGc
    bcs slvAfDone                // overlay G would not load: PL_S_ERR says so
    lda #0
    sta PL_S_ERR
    jsr slvResume
    jmp slvAfter
slvAfFail:
    sec
slvAfDone:
    rts

slvGoalV:
    lda plzV                     // GOAL = plzV, then run it
    sta PL_S_GOAL
    lda plzV+1
    sta PL_S_GOAL+1
slvLoop:
    lsr PL_S_GCTRY               // a new unit: it may have a collection of its own
slvResume:
    lda PL_S_GOAL
    sta plzV
    lda PL_S_GOAL+1
    sta plzV+1
    jsr plDeref
    lda plzV
    sta PL_S_GOAL
    sta PL_S_FID                 // an atom's id, or overwritten below
    lda plzV+1
    sta PL_S_GOAL+1
    and #>TAG_MASK
    cmp #>TAG_STR
    beq slvStr
    cmp #>TAG_ATM
    beq slvAtomGoal
    cmp #>TAG_INTERNAL
    :PLBEQ(slvInternal)
    bne slvNotCallable           // always
slvAtomGoal:
    lda #0
    sta PL_S_FAR
    beq slvDispatch               // always
slvNotCallable:
    :PLERR(PL_E_CALL)            // a variable or a number
slvErr:
    sec
    rts
slvStr:
    lda plzV
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta plzIdx+1
    jsr plGetCell                // the header word
    jsr plHdrArity
    sta PL_S_FAR
    lda plzV
    sta PL_S_FID
slvDispatch:
    lda PL_S_FID                 // a built-in the solver knows?
    cmp #ATM_BIEND
    bcs slvUser
    tax
    ldy plBiCode,x
    beq slvUser
    lda plBiArity,x
    cmp PL_S_FAR
    bne slvUser
    lda plBiJmp-2,y
    sta plzPtr2
    lda plBiJmp-1,y
    sta plzPtr2+1
    jmp (plzPtr2)

// ==========================================
//  a user predicate: its clauses in turn
// ==========================================
slvUser:
    lda #PL_CPK_CLAUSE           // a call: the clauses' heads match the goal itself
    sta PL_S_CMODE
    lda PL_S_GOAL
    sta PL_S_CALLT
    lda PL_S_GOAL+1
    sta PL_S_CALLT+1
//  slvWalk -- walk the clauses of PL_S_FID/PL_S_FAR in mode PL_S_CMODE, matching heads
//  with PL_S_CALLT: a call runs the body, clause/2 matches it, retract/1 matches it and
//  removes the clause
slvWalk:
    lda PL_S_FID
    ldx PL_S_FAR
    jsr plDbLookup
    bcc slvKnown
    lda PL_S_CMODE               // clause/2 and retract/1 on no predicate: they fail
    :PLBNE(slvBacktrack)
    :PLERR(PL_E_UNKNOWN)
    sec
    rts
slvKnown:
    jsr plDbFirst                // PL_S_DBCUR = the first clause node
    :PLBCS(slvBacktrack)          // a predicate with no clauses: it fails
    lda #0
    sta PL_S_CPEX
    jsr plGoalKey
slvSeek:
    jsr plClauseFits             // the first clause that could match
    bcs slvSeekHit
    jsr plDbNextNode
    bcc slvSeek
    jmp slvBacktrack             // none could
slvSeekHit:
    lda PL_S_DBCUR
    sta PL_S_NODE
    lda PL_S_DBCUR+1
    sta PL_S_NODE+1
//  slvTryNode -- try the clause node PL_S_NODE (one that could match) for PL_S_GOAL;
//  PL_S_CPEX = 1 when the call's choice point is on top already (a retry)
slvTryNode:
    lda PL_S_NODE
    sta PL_S_DBCUR
    lda PL_S_NODE+1
    sta PL_S_DBCUR+1
slvNextFit:
    jsr plDbNextNode             // C=0: PL_S_DBCUR = the clause after it
    bcs slvLast
    jsr plClauseFits
    bcc slvNextFit
    lda PL_S_CPEX                // another clause could match: the choice point names it
    bne slvRetry
    lda PL_S_GOAL
    sta plzW
    lda PL_S_GOAL+1
    sta plzW+1
    lda PL_S_CMODE               // the choice point's kind is the walk's mode
    jsr plPushCP
    :PLBCS(slvErr)
    jmp slvBarrier
slvRetry:
    jsr plCpPtr
    ldy #PL_CP_NODE
    lda PL_S_DBCUR
    sta (plzPtr),y
    iny
    lda PL_S_DBCUR+1
    sta (plzPtr),y
slvBarrier:
    jsr plCpPtr                  // the barrier: the top below the call's choice point
    lda plzPtr
    sta PL_S_CUTB
    lda plzPtr+1
    sta PL_S_CUTB+1
    jmp slvRename
slvLast:
    lda PL_S_CPEX                // the last clause: its choice point is spent
    beq slvNoCP
    jsr plCpPtr
    lda plzPtr
    sta PL_S_BTOP
    lda plzPtr+1
    sta PL_S_BTOP+1
    jsr plSetHB
slvNoCP:
    lda PL_S_BTOP
    sta PL_S_CUTB
    lda PL_S_BTOP+1
    sta PL_S_CUTB+1
slvRename:
    lda PL_S_NODE                // the stored clause, renamed
    sta plzW
    lda PL_S_NODE+1
    sta plzW+1
    lda #1
    jsr plDbArg
    jsr plCopyValue
    :PLBCS(slvRenOom)                 // the copy stopped: PL_S_ERR says why
    jsr plDbSplit                // plzW = the head, plzV = the body
    lda PL_S_NODE                // the node, for retract/1
    sta PL_S_DBNODE
    lda PL_S_NODE+1
    sta PL_S_DBNODE+1
    lda plzV
    sta PL_S_NODE
    lda plzV+1
    sta PL_S_NODE+1
    lda plzW
    sta plzV
    lda plzW+1
    sta plzV+1
    lda PL_S_CALLT
    sta plzW
    lda PL_S_CALLT+1
    sta plzW+1
    jsr plUnify
    bcs slvFailOrErr
    lda PL_S_CMODE
    bne slvMatchBody
    lda PL_S_NODE                // a call: the body runs next
    sta plzV
    lda PL_S_NODE+1
    sta plzV+1
    jmp slvGoalV
//  clause/2 and retract/1: the body is matched, not run -- with clause/2's second
//  argument, or the body retract/1's term names (true when it is not a rule)
slvMatchBody:
    lda PL_S_NODE
    sta plzW
    lda PL_S_NODE+1
    sta plzW+1
    lda PL_S_CMODE
    cmp #PL_CPK_CLAUSE2
    bne slvMbRetract
    lda #2
    jsr plGoalArg
    jmp slvMbUnify
slvMbRetract:
    lda #1
    jsr biArgD
    jsr plRuleBody               // plzV = the rule's body, or true
slvMbUnify:
    jsr plUnify
    bcs slvFailOrErr
    lda PL_S_CMODE
    cmp #PL_CPK_RETRACT
    bne slvMbDone
    jsr plDbUnlinkFind           // the clause goes
slvMbDone:
    jmp slvProceed

slvFailOrErr:
    lda PL_S_ERR
    beq slvBacktrack
    sec
    rts

// ==========================================
//  slvProceed -- the goal succeeded: the continuation's next goal
// ==========================================
slvProceed:
    lda PL_S_CONT
    ora PL_S_CONT+1
    bne slvPrPop
    clc                          // the query is solved
    rts
slvPrPop:
    lda PL_S_CONT
    sta plzPtr
    lda PL_S_CONT+1
    sta plzPtr+1
    ldy #PL_EF_GOAL
    lda (plzPtr),y
    sta PL_S_GOAL
    iny
    lda (plzPtr),y
    sta PL_S_GOAL+1
    iny                          // PL_EF_NEXT
    lda (plzPtr),y
    sta plzTmpW
    iny
    lda (plzPtr),y
    sta plzTmpW+1
    iny                          // PL_EF_CUTB
    lda (plzPtr),y
    sta PL_S_CUTB
    iny
    lda (plzPtr),y
    sta PL_S_CUTB+1
    iny                          // PL_EF_ITEB: an if-then-else's condition succeeded
    lda (plzPtr),y
    tax
    iny
    lda (plzPtr),y
    beq slvPrNoIte
    sta PL_S_BTOP+1              // cut back to before its choice point
    stx PL_S_BTOP
    jsr plSetHB
slvPrNoIte:
    lda PL_S_CONT                // the frame goes when it is the top and no choice
    clc                          // point holds it
    adc #PL_EF_SIZE
    tax
    lda PL_S_CONT+1
    adc #0
    cmp PL_S_ETOP+1
    bne slvPrKeep
    cpx PL_S_ETOP
    bne slvPrKeep
    jsr plEnvFloor               // plzW = the lowest frame a choice point holds
    lda PL_S_CONT
    cmp plzW
    lda PL_S_CONT+1
    sbc plzW+1
    bcc slvPrKeep
    lda PL_S_CONT
    sta PL_S_ETOP
    lda PL_S_CONT+1
    sta PL_S_ETOP+1
slvPrKeep:
    lda plzTmpW
    sta PL_S_CONT
    lda plzTmpW+1
    sta PL_S_CONT+1
    jmp slvLoop

// ==========================================
//  slvBacktrack -- the newest choice point: its state back, its alternative run
// ==========================================
slvBacktrack:
    lda PL_S_BTOP
    cmp PL_S_BBASE
    bne slvBtGo
    lda PL_S_BTOP+1
    cmp PL_S_BBASE+1
    bne slvBtGo
    sec                          // none left: no (more) solutions
    rts
slvBtGo:
    lsr PL_S_GCTRY               // a new unit: the choice point's alternative
    jsr plCpPtr
    ldy #PL_CP_TRAIL
    lda (plzPtr),y
    sta plzV
    iny
    lda (plzPtr),y
    sta plzV+1
    jsr plTrailUndo
    jsr plCpPtr
    ldy #PL_CP_GEN               // the heap top too, unless an assert came after it
    lda (plzPtr),y
    cmp PL_S_GCGEN
    bne slvBtKeepHeap
    ldy #PL_CP_HEAP
    lda (plzPtr),y
    sta plzHeapTop
    iny
    lda (plzPtr),y
    sta plzHeapTop+1
slvBtKeepHeap:
    ldy #PL_CP_ETOP
    lda (plzPtr),y
    sta PL_S_ETOP
    iny
    lda (plzPtr),y
    sta PL_S_ETOP+1
    ldy #PL_CP_CONT
    lda (plzPtr),y
    sta PL_S_CONT
    iny
    lda (plzPtr),y
    sta PL_S_CONT+1
    ldy #PL_CP_GOAL
    lda (plzPtr),y
    sta PL_S_GOAL
    iny
    lda (plzPtr),y
    sta PL_S_GOAL+1
    ldy #PL_CP_KIND
    lda (plzPtr),y
    cmp #PL_CPK_ALT
    beq slvBtAlt
    cmp #PL_CPK_FINDALL
    :PLBEQ(slvFaDone)
    sta PL_S_CMODE               // the next clause of a walk, in the walk's mode
    ldy #PL_CP_NODE
    lda (plzPtr),y
    sta PL_S_NODE
    iny
    lda (plzPtr),y
    sta PL_S_NODE+1
    lda #1
    sta PL_S_CPEX
    jsr plCallTerm
    jsr plGoalKey
    jmp slvTryNode
slvBtAlt:
    ldy #PL_CP_CUTB              // the other branch of a ';': the choice point is spent
    lda (plzPtr),y
    sta PL_S_CUTB
    iny
    lda (plzPtr),y
    sta PL_S_CUTB+1
    lda plzPtr
    sta PL_S_BTOP
    lda plzPtr+1
    sta PL_S_BTOP+1
    jsr plSetHB
    jmp slvLoop

//  slvRenOom -- the rename stopped: out of memory once in this try is a collection and
//  the rename again (its node and the walk's term are roots); else the error
slvRenOom:
    lda PL_S_ERR
    cmp #PL_E_MEM
    :PLBNE(slvErr)
    lda PL_S_GCTRY
    :PLBNE(slvErr)
    inc PL_S_GCTRY
    lda #PL_G_RENAME
    jsr plGc
    :PLBCS(slvErr)
    lda #0
    sta PL_S_ERR
    jmp slvRename

// ==========================================
//  the built-ins the solver runs itself
// ==========================================

//  ','(A, B): B joins the continuation, A runs
slvAnd:
    lda #2
    jsr plGoalArg
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #0
    sta plzTmpW
    sta plzTmpW+1
    jsr plEnvPush
    :PLBCS(slvErrB)
    lda #1
    jsr plGoalArg
    jmp slvGoalV

//  !: every choice point since the clause began goes
slvCut:
    lda PL_S_CUTB
    sta PL_S_BTOP
    lda PL_S_CUTB+1
    sta PL_S_BTOP+1
    jsr plSetHB
    jmp slvProceed

//  call(G): G runs with a barrier of its own, so a '!' in it is local
slvCall:
    lda PL_S_BTOP
    sta PL_S_CUTB
    lda PL_S_BTOP+1
    sta PL_S_CUTB+1
    lda #1
    jsr plGoalArg
    jmp slvGoalV

//  ';'(A, B): A, and B on backtracking -- or if-then-else when A is (C -> T)
slvOr:
    lda #1
    jsr plGoalArg
    jsr plDeref
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_STR
    bne slvOrPlain
    lda plzV                     // A, over the header read
    pha
    lda plzV+1
    pha
    sta plzIdx+1
    lda plzV
    sta plzIdx
    lda plzIdx+1
    and #>PAY_MASK
    sta plzIdx+1
    jsr plGetCell
    pla
    sta plzW+1
    pla
    sta plzW
    lda plzV                     // '->'/2: the atom 3 and arity 2
    cmp #ATM_ARROW
    bne slvOrPlainW
    lda plzV+1
    cmp #2 << 2
    bne slvOrPlainW
    lda #2                       // else: E = B
    jsr plGoalArg
    lda plzV
    pha
    lda plzV+1
    pha
    lda plzW                     // C and T from A
    sta PL_S_GOAL
    lda plzW+1
    sta PL_S_GOAL+1
    pla
    sta plzW+1
    pla
    sta plzW
    jmp slvIteGoal
slvOrPlainW:
    lda plzW                     // A again
    sta plzV
    lda plzW+1
    sta plzV+1
slvOrPlain:
    lda plzV                     // A runs; B is the alternative
    pha
    lda plzV+1
    pha
    lda #2
    jsr plGoalArg
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #PL_CPK_ALT
    jsr plPushCP
    pla
    sta plzV+1
    pla
    sta plzV
    bcs slvErrB
    jmp slvGoalV
slvErrB:
    sec
    rts

//  C -> T: if-then-else with the else fail
slvIf:
    lda #ATM_FAIL
    jsr plMkAtom
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
//  slvIteGoal -- PL_S_GOAL = (C -> T), plzW = E
slvIteGoal:
    lda #1                       // C, over the choice point push
    jsr plGoalArg
    lda plzV
    sta PL_S_DBBODY2
    lda plzV+1
    sta PL_S_DBBODY2+1
    lda #2                       // T
    jsr plGoalArg
    lda plzV
    sta PL_S_NODE
    lda plzV+1
    sta PL_S_NODE+1
//  slvIte -- C in PL_S_DBBODY2, T in PL_S_NODE, E in plzW: E is the alternative, T joins
//  the continuation behind a frame that cuts back to before that alternative, and C runs
//  with a barrier of its own (a '!' in a condition is local)
slvIte:
    lda PL_S_BTOP
    sta plzTmpW
    lda PL_S_BTOP+1
    sta plzTmpW+1
    lda #PL_CPK_ALT
    jsr plPushCP
    bcs slvErrB
    lda PL_S_NODE
    sta plzW
    lda PL_S_NODE+1
    sta plzW+1
    jsr plEnvPush
    bcs slvErrB
    lda PL_S_BTOP
    sta PL_S_CUTB
    lda PL_S_BTOP+1
    sta PL_S_CUTB+1
    lda PL_S_DBBODY2
    sta plzV
    lda PL_S_DBBODY2+1
    sta plzV+1
    jmp slvGoalV

//  \+ G: (G -> fail ; true)
slvNot:
    lda #1
    jsr plGoalArg
    lda plzV
    sta PL_S_DBBODY2
    lda plzV+1
    sta PL_S_DBBODY2+1
    lda #ATM_FAIL
    jsr plMkAtom
    lda plzV
    sta PL_S_NODE
    lda plzV+1
    sta PL_S_NODE+1
    lda #ATM_TRUE
    jsr plMkAtom
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    jmp slvIte

//  A = B
slvUnify:
    lda #2
    jsr plGoalArg
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #1
    jsr plGoalArg
    jsr plUnify
    :PLBCC(slvProceed)
    jmp slvFailOrErr

//  assert/assertz/asserta(Clause): stored as a copy; a term that is not a clause is an
//  error
slvAssertZ:
    lda #1
    jsr plGoalArg
    jsr plDbAssert
    jmp slvAssertC
slvAssertA:
    lda #1
    jsr plGoalArg
    jsr plDbAsserta
slvAssertC:
    :PLBCC(slvProceed)
    lda PL_S_ERR
    :PLBNE(slvErrB)
    :PLERR(PL_E_CALL)
    sec
    rts

// ==========================================
//  the solver's helpers
// ==========================================

//  plGoalArg -- plzV = argument A (1 = the first) of the compound PL_S_GOAL
plGoalArg:
    clc
    adc PL_S_GOAL
    sta plzIdx
    lda PL_S_GOAL+1
    and #>PAY_MASK
    adc #0
    sta plzIdx+1
    jmp plGetCell

//  plCallTerm -- PL_S_CALLT for the walk PL_S_CMODE of PL_S_GOAL: the goal itself, or
//  clause/2's head, or retract/1's head (the head of its rule)
plCallTerm:
    lda PL_S_GOAL
    sta plzV
    lda PL_S_GOAL+1
    sta plzV+1
    lda PL_S_CMODE
    beq pctSet
    lda #1
    jsr plGoalArg
    jsr plDeref
    lda PL_S_CMODE
    cmp #PL_CPK_RETRACT
    bne pctSet
    jsr plRuleHead
pctSet:
    lda plzV
    sta PL_S_CALLT
    lda plzV+1
    sta PL_S_CALLT+1
    rts

//  plRuleHead / plRuleBody -- of the term plzV (dereferenced): (H :- B) gives H and B, any
//  other term T gives T and the atom true
plRuleHead:
    lda #1
    .byte $2c                    // bit abs: skips the lda #2
plRuleBody:
    lda #2
    sta plzTmp2
    lda plzV+1
    and #>TAG_MASK
    cmp #>TAG_STR
    bne prbNotRule
    lda plzV                     // the term, over the header read
    pha
    lda plzV+1
    pha
    jsr plStrHdr
    pla
    tax
    pla
    tay
    lda plzV
    cmp #ATM_IF
    bne prbNotRuleXY
    lda plzV+1
    cmp #2 << 2
    bne prbNotRuleXY
    lda plzIdx                   // the argument: the header + 1 or + 2
    clc
    adc plzTmp2
    sta plzIdx
    bcc *+4
    inc plzIdx+1
    jsr plGetCell
    jmp plDeref
prbNotRuleXY:
    sty plzV
    stx plzV+1
prbNotRule:
    lda plzTmp2                  // not a rule: the head is the term, the body true
    cmp #2
    bne prbHead
    lda #ATM_TRUE
    jmp plMkAtom
prbHead:
    rts

//  plGoalKey -- PL_S_GARG1 and PL_S_GKEY for the walk's term PL_S_CALLT
plGoalKey:
    lda #0
    sta PL_S_GARG1
    sta PL_S_GARG1+1
    lda PL_S_CALLT+1
    and #>TAG_MASK
    cmp #>TAG_STR
    bne pgkDone                  // an atom: no argument, any clause fits
    lda PL_S_CALLT
    sta plzV
    lda PL_S_CALLT+1
    sta plzV+1
    jsr plStrHdr                 // plzIdx = its header cell
    jsr plIdxInc
    jsr plGetCell
    jsr plDeref
    lda plzV
    sta PL_S_GARG1
    sta PL_S_GKEY
    lda plzV+1
    sta PL_S_GARG1+1
    sta PL_S_GKEY+1
    and #>TAG_MASK
    cmp #>TAG_STR
    bne pgkDone
    jsr plStrHdr                 // a compound: its header word is the key
    lda plzV
    sta PL_S_GKEY
    lda plzV+1
    sta PL_S_GKEY+1
pgkDone:
    rts

//  plStrHdr -- plzV = the header word of the compound plzV (plzIdx = its cell)
plStrHdr:
    lda plzV
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta plzIdx+1
    jmp plGetCell

//  plClauseFits -- C=1 when the clause at node PL_S_DBCUR could match the call: its
//  head's first argument is a variable, or the call's is, or both are the same atom or
//  number, or compounds of the same functor (a LONG fits a LONG: the value is unify's)
//  Clobbers: A, Y, plzV, plzW, plzIdx, plzPtr, plzTmp, plzTmp2
plClauseFits:
    lda PL_S_GARG1+1
    and #>TAG_MASK
    beq pcfYes                   // the call's is a variable (or it has none)
    lda PL_S_DBCUR
    sta plzW
    lda PL_S_DBCUR+1
    sta plzW+1
    lda #1
    jsr plDbArg                  // plzV = the stored clause, a compound
    jsr plStrHdr                 // a rule: its head is the first argument
    lda plzV
    cmp #ATM_IF
    bne pcfHead
    lda plzV+1
    cmp #2 << 2
    bne pcfHead
    jsr plIdxInc
    jsr plGetCell                // plzV = the head (a compound: the call has arguments)
    jsr plStrHdr
pcfHead:
    jsr plIdxInc                 // the head's first argument
    jsr plGetCell
    jsr plDeref
    lda plzV+1
    and #>TAG_MASK
    beq pcfYes                   // a variable fits anything
    sta plzTmp
    lda PL_S_GARG1+1
    and #>TAG_MASK
    cmp plzTmp
    bne pcfNo                    // a different kind of term
    cmp #>TAG_LONG
    beq pcfYes
    cmp #>TAG_STR
    bne pcfCell
    jsr plStrHdr                 // compounds: the same functor
pcfCell:
    lda plzV
    cmp PL_S_GKEY
    bne pcfNo
    lda plzV+1
    cmp PL_S_GKEY+1
    bne pcfNo
pcfYes:
    sec
    rts
pcfNo:
    clc
    rts

//  plCpPtr -- plzPtr = the newest choice point (PL_S_BTOP - its size)
plCpPtr:
    lda PL_S_BTOP
    sec
    sbc #PL_CP_SIZE
    sta plzPtr
    lda PL_S_BTOP+1
    sbc #0
    sta plzPtr+1
    rts

//  plSetHB -- the trail boundary: the newest choice point's heap top as a cell index,
//  or 0 when there is none (no binding needs undoing then)
//  Clobbers: A, Y, plzPtr
plSetHB:
    lda PL_S_BTOP
    cmp PL_S_BBASE
    bne slvHbCP
    lda PL_S_BTOP+1
    cmp PL_S_BBASE+1
    bne slvHbCP
    lda #0
    sta PL_S_HB
    sta PL_S_HB+1
    rts
slvHbCP:
    jsr plCpPtr
    ldy #PL_CP_HEAP
    lda (plzPtr),y
    sec
    sbc plzHeapBase
    sta PL_S_HB
    iny
    lda (plzPtr),y
    sbc plzHeapBase+1
    lsr
    sta PL_S_HB+1
    ror PL_S_HB
    rts

//  plEnvFloor -- plzW = the lowest environment frame a choice point holds: the newest
//  choice point's environment top, or the stack's base when there is none
plEnvFloor:
    lda PL_S_BTOP
    cmp PL_S_BBASE
    bne slvEfCP
    lda PL_S_BTOP+1
    cmp PL_S_BBASE+1
    bne slvEfCP
    lda PL_S_EBASE
    sta plzW
    lda PL_S_EBASE+1
    sta plzW+1
    rts
slvEfCP:
    jsr plCpPtr
    ldy #PL_CP_ETOP
    lda (plzPtr),y
    sta plzW
    iny
    lda (plzPtr),y
    sta plzW+1
    rts

//  plPushCP -- a choice point of kind A: its goal plzW, its node PL_S_DBCUR (a clause
//  choice), the continuation, the barrier, the trail mark, the heap and environment tops
//  Out: C=1: the choice stack is full (PL_S_ERR = PL_E_STACK)
//  Clobbers: A, Y, plzIdx, plzPtr (plzTmpW survives)
plPushCP:
    pha
    lda PL_S_BTOP                // the new top must fit
    clc
    adc #PL_CP_SIZE
    sta plzIdx
    lda PL_S_BTOP+1
    adc #0
    sta plzIdx+1
    lda PL_S_BLIM
    cmp plzIdx
    lda PL_S_BLIM+1
    sbc plzIdx+1
    bcc slvCpFull
    lda PL_S_BTOP
    sta plzPtr
    lda PL_S_BTOP+1
    sta plzPtr+1
    pla
    ldy #PL_CP_KIND
    sta (plzPtr),y
    iny                          // PL_CP_GEN
    lda PL_S_GCGEN
    sta (plzPtr),y
    iny                          // PL_CP_GOAL
    lda plzW
    sta (plzPtr),y
    iny
    lda plzW+1
    sta (plzPtr),y
    iny                          // PL_CP_NODE
    lda PL_S_DBCUR
    sta (plzPtr),y
    iny
    lda PL_S_DBCUR+1
    sta (plzPtr),y
    iny                          // PL_CP_CONT
    lda PL_S_CONT
    sta (plzPtr),y
    iny
    lda PL_S_CONT+1
    sta (plzPtr),y
    iny                          // PL_CP_CUTB
    lda PL_S_CUTB
    sta (plzPtr),y
    iny
    lda PL_S_CUTB+1
    sta (plzPtr),y
    iny                          // PL_CP_TRAIL
    lda plzTrail
    sta (plzPtr),y
    iny
    lda plzTrail+1
    sta (plzPtr),y
    iny                          // PL_CP_HEAP
    lda plzHeapTop
    sta (plzPtr),y
    iny
    lda plzHeapTop+1
    sta (plzPtr),y
    iny                          // PL_CP_ETOP
    lda PL_S_ETOP
    sta (plzPtr),y
    iny
    lda PL_S_ETOP+1
    sta (plzPtr),y
    lda plzIdx
    sta PL_S_BTOP
    lda plzIdx+1
    sta PL_S_BTOP+1
    jsr plSetHB
    clc
    rts
slvCpFull:
    pla
    :PLERR(PL_E_STACK)
    sec
    rts

//  plEnvPush -- a frame for the goal plzW in front of the continuation, with the current
//  barrier and the if-then-else cut point plzTmpW (0 = none); PL_S_CONT is the new frame
//  Out: C=1: the environment stack is full (PL_S_ERR = PL_E_STACK)
//  Clobbers: A, Y, plzIdx, plzPtr
plEnvPush:
    lda PL_S_ETOP
    clc
    adc #PL_EF_SIZE
    sta plzIdx
    lda PL_S_ETOP+1
    adc #0
    sta plzIdx+1
    lda PL_S_ELIM
    cmp plzIdx
    lda PL_S_ELIM+1
    sbc plzIdx+1
    bcc slvEpFull
    lda PL_S_ETOP
    sta plzPtr
    lda PL_S_ETOP+1
    sta plzPtr+1
    ldy #PL_EF_GOAL
    lda plzW
    sta (plzPtr),y
    iny
    lda plzW+1
    sta (plzPtr),y
    iny                          // PL_EF_NEXT
    lda PL_S_CONT
    sta (plzPtr),y
    iny
    lda PL_S_CONT+1
    sta (plzPtr),y
    iny                          // PL_EF_CUTB
    lda PL_S_CUTB
    sta (plzPtr),y
    iny
    lda PL_S_CUTB+1
    sta (plzPtr),y
    iny                          // PL_EF_ITEB
    lda plzTmpW
    sta (plzPtr),y
    iny
    lda plzTmpW+1
    sta (plzPtr),y
    lda plzPtr
    sta PL_S_CONT
    lda plzPtr+1
    sta PL_S_CONT+1
    lda plzIdx
    sta PL_S_ETOP
    lda plzIdx+1
    sta PL_S_ETOP+1
    clc
    rts
slvEpFull:
    :PLERR(PL_E_STACK)
    sec
    rts

//  the built-ins by atom id: the handler (an even code into plBiJmp, 0 = none) and the
//  arity it takes (prolog-data.inc's ATM_* name the ids)
plBiCode:
    .byte 0, 0, 2, 4, 6, 8, 10, 12, 14, 14, 66, 68, 68, 68, 68, 68
    .byte 68, 16, 0, 0, 0, 0, 0, 0, 0, 0, 0, 8, 18, 20, 22, 24
    .byte 26, 28, 26, 30, 32, 34, 34, 34, 34, 34, 34, 34, 34, 36, 38, 40
    .byte 42, 44, 46, 48, 50, 50, 50, 52, 52, 52, 54, 56, 58, 0, 60, 62
    .byte 64, 0, 0, 0, 70, 0, 0, 72, 74, 76, 78, 80, 80, 82
plBiArity:
    .byte 0, 0, 2, 2, 2, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2
    .byte 2, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1
    .byte 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 3, 3
    .byte 3, 2, 2, 3, 2, 2, 2, 1, 1, 1, 0, 1, 2, 0, 1, 4
    .byte 2, 0, 0, 0, 2, 0, 0, 0, 0, 3, 1, 1, 1, 1
plBiJmp:
    .word slvOr, slvIf, slvAnd, slvNot, slvUnify, biNotUnify
    .word biCmpOp, biUniv, slvProceed, slvBacktrack, slvCut, slvCall
    .word slvAssertZ, slvAssertA, biRetract, biOnce, biType, biIsList
    .word biCompare, biFunctor, biArg, biCopy, biTermVars, biFindall
    .word biSort, biWrite, biNl, biTab, biClause, biAbolish
    .word biBag, biGroups, biIs, biArithCmp, biSucc, biHalt
    .word biGc, biGcStats, biSave, biConsult, biListing
.assert "prolog: the built-in table has one row per atom below ATM_BIEND",
        (plBiArity - plBiCode == ATM_BIEND && plBiJmp - plBiArity == ATM_BIEND) ? 1 : 0, 1
