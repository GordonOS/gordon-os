// ==========================================
//  prolog-ovp.inc -- overlay P: the prelude's text
// ==========================================
//  Assembled at the window (tools/tasks.json "overlays"). The prelude is the Prolog the
//  interpreter asserts at start (prolog-prelude.pl, written as screen codes by
//  tools/gen-prolog-prelude.py): bagof/3, setof/3, retractall/1, between/3, length/2 and
//  the list library. It is read once, so it lives here, not in the resident image: one
//  entry, plOvPEntry, copies clause PL_S_PREN into the line buffer, where the reader
//  (overlay R) reads it as it reads a typed line.

// ==========================================
//  plOvPEntry -- clause PL_S_PREN (0 ..) of the prelude into the line buffer
//  Out: C=0: it is there, NUL-terminated; C=1: there is no such clause (the end)
// ==========================================
plOvPEntry:
    lda #<plPreludeText          // kPtr walks the text: past PL_S_PREN clauses
    sta kPtr
    lda #>plPreludeText
    sta kPtr+1
    ldx PL_S_PREN
    ldy #0
popSkip:
    lda (kPtr),y
    beq popEnd                   // the empty string ends the list
    cpx #0
    beq popCopy
popPast:
    lda (kPtr),y                 // on past this clause and its NUL
    inc kPtr
    bne *+4
    inc kPtr+1
    cmp #0
    bne popPast
    dex
    jmp popSkip
popCopy:
    lda (kPtr),y                 // the clause, its NUL included
    sta (dataPtr),y
    beq popDone
    iny
    bne popCopy
popDone:
    clc
    rts
popEnd:
    sec
    rts

//  the clauses, one NUL-terminated string each, then an empty one
plPreludeText:
    .import source "prolog-prelude.inc"
    .byte 0
