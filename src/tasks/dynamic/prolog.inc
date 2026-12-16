// ==========================================
//  prolog.inc -- the GordonProlog task body
// ==========================================
//  The task: its own surface, the banner, the "?- " prompt, a line read by the kernel's
//  own line editor (kReadString, string.lib) and `halt.` leaving through SYS_EXIT.
//  Behind the prompt is the data model: one kMalloc block (prolog-data.inc), the atom
//  table, the heap allocator and the cell accessors. The interpreter is built up in
//  the steps of docs/plans/prolog.md.

.encoding "screencode_mixed"

.import source "prolog-data.inc"

.assert "the zero page window stays below the kernel's IRQ bytes", (PL_ZP_BASE + PL_ZP_LEN) <= $f0 ? 1 : 0, 1

//  PL_S_ERR = code: why the routine that fails next has failed
.macro PLERR(code) {
    lda #code
    sta PL_S_ERR
}

//  ptr = the address of a scratch slot (an immediate, relocated with the image)
.macro PLPTR(ptr, addr) {
    lda #<addr
    sta ptr
    lda #>addr
    sta ptr+1
}

//  a branch that may be more than 128 bytes from its target
.macro PLBEQ(target) {
    bne *+5
    jmp target
}
.macro PLBNE(target) {
    beq *+5
    jmp target
}
.macro PLBCS(target) {
    bcc *+5
    jmp target
}
.macro PLBMI(target) {
    bpl *+5
    jmp target
}
.macro PLBCC(target) {
    bcs *+5
    jmp target
}


// --- screen colours: the shell's hires-text colours ---
.const PL_BORDER    = $0b
.const PL_BG0       = $00

// ==========================================
//  prologMain -- the entry; the first label in the body
// ==========================================
prologMain:
    jsr plInit                  // the kMalloc block and the region pointers
    :PLBCS(plExit)                  // no block: nothing to interpret with, leave
    jsr plScreen                // own surface, the display, a cleared screen
    :PLBCS(plExit)                  // no surface: nothing to draw on, leave
    jsr plFontPush              // install prolog.fnt (the three-byte record only)
    bcc plFontOk
    lda #<plFontMiss
    sta kPtr
    lda #>plFontMiss
    sta kPtr+1
    jsr kPrintString
    jsr kNewline
plFontOk:
    jsr plBanner
plLoop:
    jsr plFontAssert            // another task's setfont may not spoil the session
    jsr plPrompt
    jsr plReadLine
    jsr plIsHalt                // C = 1: the line was "halt."
    :PLBCS(plExit)
    lda plzHeapTop              // the line's cells are given back when it is done
    sta PL_S_LINETOP
    lda plzHeapTop+1
    sta PL_S_LINETOP+1
    lda #0
    sta PL_S_ERR
    jsr plReadInit
    jsr plReadTerm
    bcs plLoopErr
    lda plzV
    sta PL_S_ROOT
    lda plzV+1
    sta PL_S_ROOT+1
    jsr plNewline
    lda PL_S_ROOT
    sta plzV
    lda PL_S_ROOT+1
    sta plzV+1
    jsr plSolve                 // the line is a query: its first solution
    php
    jsr plTrailAll
    plp
    php
    jsr plFreshLine             // an answer starts its own line, after what the query wrote
    plp
    bcs plLoopNo
    jsr plAnswer
    jmp plLoopNext
plLoopNo:
    lda PL_S_ERR
    bne plLoopErrCode
    lda #<plStrFalse
    sta kPtr
    lda #>plStrFalse
    sta kPtr+1
    jsr kPrintString
plLoopNext:
    jsr plNewline
    jsr plLineFree
    jmp plLoop

//  a line that did not read: why, and where
plLoopErr:
    jsr plNewline
    lda PL_S_ERR
    bne plLoopErrCode
    lda #<plStrSyntax
    sta kPtr
    lda #>plStrSyntax
    sta kPtr+1
    jsr kPrintString
    lda PL_S_PLINE
    jsr plPrByte
    jmp plLoopNext
plLoopErrCode:
    pha
    jsr plPrintErr
    pla
    cmp #PL_E_UNKNOWN            // which one: " name/arity"
    bne plLoopNext
    jsr plPrSpace
    lda PL_S_FID
    ldx #0
    jsr plWAtomName
    lda #'/'
    jsr kPrintChar
    lda PL_S_FAR
    jsr plPrByte
    jmp plLoopNext

//  plAnswer -- the solved query's answer: each named variable that is bound, as
//  Name = Value (writeq), joined by ", " and ended by "."; "true." when there is none.
//  A name that starts with '_' is not shown.
plAnswer:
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
    jsr kPrintString
plAnFirst:
    inc PL_S_CPEX
    lda plzLP
    sta kPtr
    lda plzLP+1
    sta kPtr+1
    jsr kPrintString
    lda #<plStrEq
    sta kPtr
    lda #>plStrEq
    sta kPtr+1
    jsr kPrintString
    pla
    sta plzV+1
    pla
    sta plzV
    jsr plWriteTerm
plAnNext:
    lda PL_S_VLOOP
    clc
    adc #3
    sta PL_S_VLOOP
    jmp plAnLoop
plAnEnd:
    lda PL_S_CPEX
    bne plAnDot
    lda #<plStrTrue
    sta kPtr
    lda #>plStrTrue
    sta kPtr+1
    jsr kPrintString
plAnDot:
    lda #'.'
    jmp kPrintChar

//  plFreshLine -- a new line unless the cursor is at the start of one
plFreshLine:
    jsr kGetCursor              // X = the column
    cpx #0
    beq pflDone
    jsr kNewline
pflDone:
    rts

//  plPrSpace -- one space; plPrByte -- A in decimal
plPrSpace:
    lda #$20
    jmp kPrintChar
plPrByte:
    sta PL_S_WNUM
    lda #0
    sta PL_S_WNUM+1
    sta PL_S_WNUM+2
    sta PL_S_WNUM+3
    jmp plWPrn32

//  plPrintErr -- "? " and the message of error code A (1..)
plPrintErr:
    asl
    tax
    lda plErrTab-2,x
    sta kPtr
    lda plErrTab-1,x
    sta kPtr+1
    jmp kPrintString

//  plPrelude -- assert each clause of plPreludeText (prolog-builtins.inc): text in the
//  image, one NUL-terminated clause a string, read by the reader and stored as any
//  assert stores. C=1: one did not read or store (the build's tests make that never)
plPrelude:
    :PLPTR(PL_S_GROOT, plPreludeText)
pprLoop:
    lda PL_S_GROOT
    sta kPtr
    lda PL_S_GROOT+1
    sta kPtr+1
    ldy #0
    lda (kPtr),y
    beq pprDone
    jsr kStrlen                  // the next clause starts after this one's NUL
    sec
    adc PL_S_GROOT
    pha
    lda PL_S_GROOT+1
    adc #0
    pha
    lda PL_S_GROOT
    ldx PL_S_GROOT+1
    jsr plReadInitAX
    jsr plReadTerm
    bcs pprFail
    inc PL_S_DBRAW               // the parsed clause is stored as it is
    jsr plDbAssert
    dec PL_S_DBRAW
    bcs pprFail
    pla
    sta PL_S_GROOT+1
    pla
    sta PL_S_GROOT
    jmp pprLoop
pprFail:
    pla
    pla
    sec
    rts
pprDone:
    clc
    rts

//  plLineFree -- the heap back to where the line started, but never below what an
//  assert left (PL_S_HEAPKEEP): what the line built is garbage once it is answered
plLineFree:
    lda PL_S_LINETOP
    cmp PL_S_HEAPKEEP
    lda PL_S_LINETOP+1
    sbc PL_S_HEAPKEEP+1
    bcs plLfTake                // the line's start is at or above the kept top
    lda PL_S_HEAPKEEP
    sta PL_S_LINETOP
    lda PL_S_HEAPKEEP+1
    sta PL_S_LINETOP+1
plLfTake:
    lda PL_S_LINETOP
    sta plzHeapTop
    lda PL_S_LINETOP+1
    sta plzHeapTop+1
    rts

plExit:
    jsr plFontRestore           // the font this session found, into the record
    lda #SYS_EXIT
    jsr syscall                 // hands the display away and frees our surface
    jmp plExit                  // never reached

// ==========================================
//  plScreen -- an own hires-text surface, the display, a cleared screen
//  C = 1: no free surface slot
// ==========================================
plScreen:
    lda #PL_BORDER              // kArg = border, bg0, bg1, bg2; A = 0 -> hires text
    sta kArg
    lda #PL_BG0
    sta kArg+1
    lda #0
    sta kArg+2
    sta kArg+3
    jsr kAllocScreen
    bcs plScrFail               // C=1: no free surface slot (A is clobbered either way)
    lda #SYS_GETTID
    jsr syscall
    sta plzSlot
    php
    sei
    jsr kBlinkReset             // un-draw the live block before taking over
    ldx plzSlot
    jsr kSwitchView             // display + keyboard focus to us
    plp
    jsr kClearScreen
    jsr kEnableCursor           // the line editor blinks the same block
    clc
    rts
plScrFail:
    sec
    rts

// ==========================================
//  plInit -- the kMalloc block, and every region pointer into it
//  C = 1: no room for the block
// ==========================================
plInit:
    lda #PL_BLOCK_PAGES
    jsr kMalloc
    bcc plInGo                  // C=1: no room for the block
    sec
    rts
plInGo:
    lda kPtr                    // the block, page-aligned
    sta plzBlock
    lda kPtr+1
    sta plzBlock+1
    ldx #plInTabEnd - plInTab - 3  // every region pointer: the block + its offset
plInPtr:
    ldy plInTab,x                // the zero page slot
    lda plzBlock
    clc
    adc plInTab+1,x
    sta $0000,y
    lda plzBlock+1
    adc plInTab+2,x
    sta $0001,y
    dex
    dex
    dex
    bpl plInPtr
    jsr plTrailAll               // outside a query every binding is trailed
    lda #0
    sta PL_S_ATOMCOUNT
    sta PL_S_GCGEN
    sta PL_S_HOLES
    //  a clear bitmap: kMalloc's pages hold whatever was in the pool before
    lda plzBits
    sta plzPtr
    lda plzBits+1
    sta plzPtr+1
    lda #<PL_BITMAP_SIZE
    sta plzIdx
    lda #>PL_BITMAP_SIZE
    sta plzIdx+1
    lda #0
    sta plzTmp
    jsr plClear
    jsr plAtomsInit              // the operator names and the atoms the reader needs
    bcs plInEnd
    jsr plDbInit                 // the empty database block
    bcs plInEnd
    lda #0
    sta PL_S_DBRAW               // asserts copy, except the prelude's own
    jmp plPrelude                // the Prolog-written built-ins; C
plInEnd:
    sec
    rts

//  the region pointers plInit sets: [zero page slot, offset from the block lo, hi]
plInTab:
    .byte plzHeapBase, <PL_HEAP_OFF, >PL_HEAP_OFF
    .byte plzHeapTop, <PL_HEAP_OFF, >PL_HEAP_OFF            // the heap starts empty
    .byte PL_S_HEAPKEEP, <PL_HEAP_OFF, >PL_HEAP_OFF
    .byte plzHeapLim, <(PL_HEAP_OFF + PL_HEAP_SIZE + 1), >(PL_HEAP_OFF + PL_HEAP_SIZE + 1)
                                                            // one past: a top below is inside
    .byte plzBits, <PL_BITMAP_OFF, >PL_BITMAP_OFF
    .byte plzTrail, <PL_TRAIL_OFF, >PL_TRAIL_OFF            // the trail starts empty
    .byte plzTrailLim, <(PL_TRAIL_OFF + PL_TRAIL_SIZE), >(PL_TRAIL_OFF + PL_TRAIL_SIZE)
    .byte PL_S_NAMETOP, <PL_ATOM_NAME, >PL_ATOM_NAME        // the name pool starts empty
    .byte PL_S_EBASE, <PL_ENV_OFF, >PL_ENV_OFF
    .byte PL_S_ELIM, <(PL_ENV_OFF + PL_ENV_SIZE), >(PL_ENV_OFF + PL_ENV_SIZE)
    .byte PL_S_BBASE, <PL_CHOICE_OFF, >PL_CHOICE_OFF
    .byte PL_S_BLIM, <(PL_CHOICE_OFF + PL_CHOICE_SIZE), >(PL_CHOICE_OFF + PL_CHOICE_SIZE)
plInTabEnd:

// ==========================================
//  plClear -- fill a memory range with one byte
//  In:  plzPtr = the first address, plzIdx = the length, plzTmp = the byte
//  Clobbers: A, Y, plzPtr, plzIdx
// ==========================================
plClear:
    lda plzIdx
    ora plzIdx+1
    beq plClrDone
    ldy #0
    lda plzTmp
    sta (plzPtr),y
    inc plzPtr
    bne plClrNoCarry
    inc plzPtr+1
plClrNoCarry:
    lda plzIdx
    bne plClrNoBorrow
    dec plzIdx+1
plClrNoBorrow:
    dec plzIdx
    jmp plClear
plClrDone:
    rts

// ==========================================
//  plBanner / plPrompt / plNewline -- the fixed text
// ==========================================
plBanner:
    lda #<plStrBanner
    sta kPtr
    lda #>plStrBanner
    sta kPtr+1
    jsr kPrintString
plNewline:
    jmp kNewline                // tail call

plPrompt:
    lda #<plStrPrompt
    sta kPtr
    lda #>plStrPrompt
    sta kPtr+1
    jmp kPrintString

// ==========================================
//  plReadLine -- one line, by the kernel's line editor
//  kReadString (string.lib): echo, cursor keys, DEL, the blinking cursor and
//  a NUL-terminated buffer; Y = length. Y = 0 means an empty line or that we
//  do not own the keyboard, and the shell's loop yields and re-reads either way.
// ==========================================
plReadLine:
    lda dataPtr                 // kPtr = the line buffer (PL_LINEBUF = 0)
    sta kPtr
    lda dataPtr+1
    sta kPtr+1
    ldx #PL_LINE_MAX            // no bit 7: the line-editor request keys are not used
    jsr kReadString             // Y = length
    cpy #0
    bne plRlDone
    lda #SYS_YIELD
    jsr syscall                 // empty line or not focused: leave the CPU and read again
    jmp plReadLine
plRlDone:
    rts

// ==========================================
//  plLineIs -- C = 1 when the typed line equals the string at (plzPtr)
// ==========================================
plLineIs:
    lda dataPtr                 // kPtr = the line buffer
    sta kPtr
    lda dataPtr+1
    sta kPtr+1
    lda plzPtr
    sta srcPtr
    lda plzPtr+1
    sta srcPtr+1
    lda #0
    sta kArg                    // exact compare: kArg must be set on every call
    jsr kStrcmp                 // Z = 1 when equal
    beq plLiYes
    clc
    rts
plLiYes:
    sec
    rts

// ==========================================
//  plIsHalt -- the console word the prompt understands
// ==========================================
plIsHalt:
    lda #<plHalt
    sta plzPtr
    lda #>plHalt
    sta plzPtr+1
    jmp plLineIs

// ==========================================
//  plFontPush / plFontAssert / plFontRestore -- the prolog.fnt switch
//  The machine's font is a three-byte kernel record (FONT_REC_LO..HI) naming a file
//  in the REU filesystem; the blitter reads the glyphs from there. The interpreter
//  writes those three bytes and nothing else: no font file is ever written.
//  plFontPush: resolve prolog.fnt, check it is a 2 KB font, save the record in place
//    (or gordon.fnt's when the record is already ours -- a killed session), install
//    ours under sei. C=1: prolog.fnt is missing or too small, nothing was switched.
//  plFontAssert: at every prompt, put our record back if it is not ours.
//  plFontRestore: at exit, write the saved record back under sei.
// ==========================================
plFontPush:
    lda #<plFontName
    sta kArg
    lda #>plFontName
    sta kArg+1
    jsr kReuFindFile
    bcs plFpMiss
    lda reuFsRemain+1
    cmp #8                      // >= 2048 bytes (a 2 KB font)?
    bcc plFpMiss
    lda reuFsPtr                // our three bytes
    sta PL_S_FONTOUR
    lda reuFsPtr+1
    sta PL_S_FONTOUR+1
    lda reuFsPtr+2
    sta PL_S_FONTOUR+2
    lda FONT_REC_LO             // the restore target: what is in place now
    sta PL_S_FONTREST
    lda FONT_REC_MID
    sta PL_S_FONTREST+1
    lda FONT_REC_HI
    sta PL_S_FONTREST+2
    jsr plFontSame
    bne plFpKeep                // someone else's font: that is what we restore
    lda #<plGordonName          // ours already (a kill): restore gordon.fnt instead
    sta kArg
    lda #>plGordonName
    sta kArg+1
    jsr kReuFindFile
    bcs plFpMiss
    lda reuFsPtr
    sta PL_S_FONTREST
    lda reuFsPtr+1
    sta PL_S_FONTREST+1
    lda reuFsPtr+2
    sta PL_S_FONTREST+2
plFpKeep:
    jsr plFontInstall
    lda #1
    sta PL_S_FONTON
    clc
    rts
plFpMiss:
    sec
    rts

//  plFontSame -- Z=1 when the live record is plFonto's (PL_S_FONTOUR)
plFontSame:
    lda FONT_REC_LO
    cmp PL_S_FONTOUR
    bne plFsDiff
    lda FONT_REC_MID
    cmp PL_S_FONTOUR+1
    bne plFsDiff
    lda FONT_REC_HI
    cmp PL_S_FONTOUR+2
plFsDiff:
    rts

//  plFontInstall -- our three bytes into the record, under sei
plFontInstall:
    php
    sei
    lda PL_S_FONTOUR
    sta FONT_REC_LO
    lda PL_S_FONTOUR+1
    sta FONT_REC_MID
    lda PL_S_FONTOUR+2
    sta FONT_REC_HI
    plp
    rts

//  plFontAssert -- at the prompt: put our record back if it is not ours
plFontAssert:
    lda PL_S_FONTON
    beq plFaDone
    jsr plFontSame
    beq plFaDone
    jmp plFontInstall
plFaDone:
    rts

//  plFontRestore -- the saved record back into the kernel, under sei
plFontRestore:
    lda PL_S_FONTON
    beq plFrDone
    php
    sei
    lda PL_S_FONTREST
    sta FONT_REC_LO
    lda PL_S_FONTREST+1
    sta FONT_REC_MID
    lda PL_S_FONTREST+2
    sta FONT_REC_HI
    plp
plFrDone:
    rts

// ==========================================
//  plAllocCells -- n contiguous cells from the top of the heap
//  In:  A = the cell count (1..64)
//  Out: C=0: plzIdx = the index of the first cell
//       C=1: the heap is full (PL_S_ERR = PL_E_MEM)
//  The bump allocator sets no bitmap bits: a cell above the top a collection saw is
//  never one of its holes, and every cell below it is marked by the collection itself.
//  Clobbers: A, plzIdx, plzPtr, plzTmp2
// ==========================================
plAllocCells:
    asl                         // 2n bytes
    sta plzTmp2
    lda plzHeapTop              // the candidate new top
    clc
    adc plzTmp2
    sta plzPtr
    lda plzHeapTop+1
    adc #0
    sta plzPtr+1
    lda plzPtr                  // newTop < heapLim ?
    cmp plzHeapLim
    lda plzPtr+1
    sbc plzHeapLim+1
    bcs pacFull
    lda plzHeapTop              // the index: (heapTop - heapBase) / 2
    sec
    sbc plzHeapBase
    sta plzIdx
    lda plzHeapTop+1
    sbc plzHeapBase+1
    lsr
    sta plzIdx+1
    ror plzIdx
    lda plzPtr                  // heapTop = newTop
    sta plzHeapTop
    lda plzPtr+1
    sta plzHeapTop+1
    clc
    rts
pacFull:
    :PLERR(PL_E_MEM)
    sec
    rts

// ==========================================
//  plIdxInc -- plzIdx = plzIdx + 1
// ==========================================
plIdxInc:
    inc plzIdx
    bne plIdxIncDone
    inc plzIdx+1
plIdxIncDone:
    rts

// ==========================================
//  plIdxAddr -- plzPtr = the address of the heap cell with index plzIdx
// ==========================================
plIdxAddr:
    lda plzIdx
    asl
    sta plzPtr
    lda plzIdx+1
    rol
    sta plzPtr+1
    lda plzPtr
    clc
    adc plzHeapBase
    sta plzPtr
    lda plzPtr+1
    adc plzHeapBase+1
    sta plzPtr+1
    rts

// ==========================================
//  plCellAt -- plzIdx = plzW + A (an offset within an allocated run)
//  In:  A = the offset, plzW = the run's base index
// ==========================================
plCellAt:
    clc
    adc plzW
    sta plzIdx
    lda plzW+1
    adc #0
    sta plzIdx+1
    rts

// ==========================================
//  plPutCell / plGetCell -- a heap cell's value
//  In:  plzIdx = the cell's index; plzPut: plzV = the value to store
//  Out: plGet: plzV = the value
// ==========================================
plPutCell:
    jsr plIdxAddr
    ldy #0
    lda plzV
    sta (plzPtr),y
    iny
    lda plzV+1
    sta (plzPtr),y
    rts

plGetCell:
    jsr plIdxAddr
    ldy #0
    lda (plzPtr),y
    sta plzV
    iny
    lda (plzPtr),y
    sta plzV+1
    rts

// ==========================================
//  plDeref -- follow a REF chain to its value
//  In:  plzV = a cell value
//  Out: plzV = the value at the end of the chain; a REF whose cell holds a REF to
//       itself is an unbound variable and is left as it is
//  Clobbers: A, Y, plzIdx, plzPtr, plzTmp, plzTmp2
// ==========================================
plDeref:
    lda plzV+1
    and #>TAG_MASK
    bne pdrDone                 // not a REF: it is its own value
    lda plzV                    // plzIdx = the referenced cell
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta plzIdx+1
    jsr plIdxAddr
    ldy #0
    lda (plzPtr),y
    sta plzTmp
    iny
    lda (plzPtr),y
    sta plzTmp2
    lda plzTmp2                 // a REF to itself: unbound, the value stays
    and #>TAG_MASK
    bne pdrTake
    lda plzTmp
    cmp plzV
    bne pdrTake
    lda plzTmp2
    cmp plzV+1
    beq pdrDone
pdrTake:
    lda plzTmp
    sta plzV
    lda plzTmp2
    sta plzV+1
    jmp plDeref
pdrDone:
    rts

// ==========================================
//  plMkRef / plMkStr / plMkAtom / plHdrWord -- cell values from their parts
//  plMkRef:  plzIdx = the variable's heap cell      -> plzV
//  plMkStr:  plzIdx = the compound header cell      -> plzV
//  plMkAtom: A = the atom id                        -> plzV
//  plHdrWord: A = the atom id, X = the arity        -> plzV
// ==========================================
plMkRef:
    lda plzIdx
    sta plzV
    lda plzIdx+1
    sta plzV+1
    rts

plMkStr:
    lda plzIdx
    sta plzV
    lda plzIdx+1
    ora #>TAG_STR
    sta plzV+1
    rts

plMkAtom:
    sta plzV
    lda #>TAG_ATM
    sta plzV+1
    rts

plHdrWord:
    sta plzV                    // the atom id fits the low byte (PL_MAX_ATOMS is 255)
    txa
    asl
    asl                         // the arity in the top 6 bits
    sta plzV+1
    rts

//  plHdrArity -- the arity in a header word (plzV) -> A
plHdrArity:
    lda plzV+1
    lsr
    lsr
    rts

// ==========================================
//  plMkComp -- allocate a compound and set its header word
//  In:  A = the atom id, X = the arity (1..63)
//  Out: C=0: plzV = the STR cell value, plzIdx = the header cell's index; the
//             arity cells after it are the arguments, and the caller fills every one
//       C=1: out of memory
//  Clobbers: A, X, Y, plzV, plzIdx, plzPtr, plzTmp, plzTmp2
// ==========================================
plMkComp:
    sta plzId                   // the atom id (the allocator's scratch is plzTmp)
    stx plzTmpW                 // the arity
    txa
    clc
    adc #1                      // the header and its arguments
    jsr plAllocCells
    bcs pmcOom
    lda plzTmpW                 // the header word: the arity in the top 6 bits
    asl
    asl
    sta plzV+1
    lda plzId
    sta plzV
    jsr plPutCell
    jsr plMkStr                 // plzIdx is the header cell
    clc
    rts
pmcOom:
    sec
    rts

// ==========================================
//  plTrailSave -- plzV = the trail's mark (its top), for a later plTrailUndo
// ==========================================
plTrailSave:
    lda plzTrail
    sta plzV
    lda plzTrail+1
    sta plzV+1
    rts

// ==========================================
//  plBind -- bind a variable to a value, recording the cell on the trail
//  In:  plzIdx = the variable's cell index, plzV = the value
//  The cell is trailed only when it is below PL_S_HB (prolog-solve.inc): outside a
//  query PL_S_HB is $FFFF and every binding is trailed.
//  Out: C=0: the cell holds the value and (below the boundary) its index is on the trail;
//       C=1: the trail is full
// ==========================================
plBind:
    lda plzIdx                  // a cell at or above the boundary is not trailed: it goes
    cmp PL_S_HB                 // when the heap top is reset
    lda plzIdx+1
    sbc PL_S_HB+1
    bcs pbStore
    lda plzTrail
    cmp plzTrailLim
    lda plzTrail+1
    sbc plzTrailLim+1
    bcs pbFull
    ldy #0
    lda plzIdx
    sta (plzTrail),y
    iny
    lda plzIdx+1
    sta (plzTrail),y
    lda plzTrail
    clc
    adc #PL_TRAIL_ENTRY
    sta plzTrail
    bcc pbStore
    inc plzTrail+1
pbStore:
    jsr plPutCell
    clc
    rts

//  plTrailAll -- PL_S_HB = $FFFF: every binding is trailed (the state outside a query)
plTrailAll:
    lda #$ff
    sta PL_S_HB
    sta PL_S_HB+1
    rts
pbFull:
    :PLERR(PL_E_TRAIL)
    sec
    rts

// ==========================================
//  plTrailUndo -- unbind every cell on the trail above the mark
//  In:  plzV = the mark (a value plTrailSave returned)
//  Each cell becomes a REF to itself again: the cell's index is its own value.
// ==========================================
plTrailUndo:
    lda plzTrail
    cmp plzV
    bne ptuDo
    lda plzTrail+1
    cmp plzV+1
    beq ptuDone
ptuDo:
    lda plzTrail
    sec
    sbc #PL_TRAIL_ENTRY
    sta plzTrail
    bcs ptuNoBorrow
    dec plzTrail+1
ptuNoBorrow:
    ldy #0
    lda (plzTrail),y
    sta plzIdx
    iny
    lda (plzTrail),y
    sta plzIdx+1
    jsr plIdxAddr               // the cell holds a REF to itself again
    ldy #0
    lda plzIdx
    sta (plzPtr),y
    iny
    lda plzIdx+1
    sta (plzPtr),y
    jmp plTrailUndo
ptuDone:
    rts

// ==========================================
//  plUnifyPush / plUnifyPop -- the work list of the pairs still to unify
//  An entry is 4 bytes: the two cell values, at 4 x its index (X-indexed: the list is
//  256 bytes). plUnifyPush takes them in plzV, plzW; C=1: the list is full.
//  plUnifyPop puts the next pair back in plzV, plzW; C=1: the list is empty.
//  Clobbers: A, X
// ==========================================
plUnifyPush:
    lda PL_S_UNIFYN
    cmp #PL_S_UNIFY_MAX
    bcs pupFull
    inc PL_S_UNIFYN
    asl
    asl
    tax
    lda plzV
    sta PL_S_UNIFY,x
    lda plzV+1
    sta PL_S_UNIFY+1,x
    lda plzW
    sta PL_S_UNIFY+2,x
    lda plzW+1
    sta PL_S_UNIFY+3,x
    clc
    rts
pupFull:
    :PLERR(PL_E_DEEP)
    sec
    rts

plUnifyPop:
    lda PL_S_UNIFYN
    beq pupEmpty
    dec PL_S_UNIFYN
    lda PL_S_UNIFYN
    asl
    asl
    tax
    lda PL_S_UNIFY,x
    sta plzV
    lda PL_S_UNIFY+1,x
    sta plzV+1
    lda PL_S_UNIFY+2,x
    sta plzW
    lda PL_S_UNIFY+3,x
    sta plzW+1
    clc
    rts
pupEmpty:
    sec
    rts

// ==========================================
//  plUnify -- unify two cell values
//  In:  plzV, plzW = the two cell values
//  Out: C=0: unified -- the bindings are on the trail;
//       C=1: not unified -- every binding this call made is undone, so the trail is
//            exactly where it was
//  The work list is explicit (plUnifyPush/plUnifyPop): no recursion.
//  Numbers are canonical, so two numbers with the same value are the same cell value
//  and a differing tag is never a numeric match.
// ==========================================
plUnify:
    lda plzTrail                // the mark a failure undoes to
    sta PL_S_UMARK
    lda plzTrail+1
    sta PL_S_UMARK+1
    lda #0
    sta PL_S_UNIFYN
    jsr plUnifyPush             // the pair to start with
    bcc puLoop
    jmp puFail
puLoop:
    jsr plUnifyPop
    bcc puWork
    jmp puDone                  // C=1: nothing left to unify
puWork:
    jsr plDeref                 // a = plzTmpW
    lda plzV
    sta plzTmpW
    lda plzV+1
    sta plzTmpW+1
    lda plzW
    sta plzV
    lda plzW+1
    sta plzV+1
    jsr plDeref                 // b = plzV
    lda plzV                    // equal values: nothing to do
    cmp plzTmpW
    bne puDiff
    lda plzV+1
    cmp plzTmpW+1
    beq puLoop
puDiff:
    lda plzTmpW+1               // a is a variable: bind it to b
    and #>TAG_MASK
    bne puNotRefA
    lda plzTmpW
    sta plzIdx
    lda plzTmpW+1
    and #>PAY_MASK
    sta plzIdx+1
    jsr plBind
    bcc puBound
    jmp puFail
puBound:
    jmp puLoop
puNotRefA:
    lda plzV+1                  // b is a variable: bind it to a
    and #>TAG_MASK
    bne puConsts
    lda plzV
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta plzIdx+1
    lda plzTmpW
    sta plzV
    lda plzTmpW+1
    sta plzV+1
    jsr plBind
    bcc puBound
    jmp puFail
puConsts:
    lda plzTmpW+1               // the tags must agree
    and #>TAG_MASK
    sta plzTmp
    lda plzV+1
    and #>TAG_MASK
    cmp plzTmp
    beq puSameTag
    jmp puFail
puSameTag:
    lda plzTmp
    cmp #>TAG_STR
    beq puStr
    cmp #>TAG_LONG
    bne puNotLong
    jmp puLong
puNotLong:
    jmp puFail                  // ATM or INT with differing values
puStr:
    lda plzV                    // keep b's STR value
    sta plzW
    lda plzV+1
    sta plzW+1
    lda plzTmpW                 // a's header word -> plzPtr2
    sta plzIdx
    lda plzTmpW+1
    and #>PAY_MASK
    sta plzIdx+1
    jsr plGetCell
    lda plzV
    sta plzPtr2
    lda plzV+1
    sta plzPtr2+1
    lda plzW                    // b's header word
    sta plzIdx
    lda plzW+1
    and #>PAY_MASK
    sta plzIdx+1
    jsr plGetCell
    lda plzV
    cmp plzPtr2
    beq puHdrLo
    jmp puFail
puHdrLo:
    lda plzV+1
    cmp plzPtr2+1
    beq puHdrOk
    jmp puFail
puHdrOk:
    lda plzV+1                  // the header words agree: the argument pairs
    lsr
    lsr
    sta PL_S_UARITY
    lda plzTmpW                 // a's first argument cell
    clc
    adc #1
    sta PL_S_UAIDX
    lda plzTmpW+1
    and #>PAY_MASK
    adc #0
    sta PL_S_UAIDX+1
    lda plzW                    // b's first argument cell
    clc
    adc #1
    sta PL_S_UBIDX
    lda plzW+1
    and #>PAY_MASK
    adc #0
    sta PL_S_UBIDX+1
puArgs:
    lda PL_S_UARITY
    bne puArgGo
    jmp puLoop
puArgGo:
    dec PL_S_UARITY
    lda PL_S_UAIDX
    sta plzIdx
    lda PL_S_UAIDX+1
    sta plzIdx+1
    jsr plGetCell
    lda plzV
    sta plzTmpW
    lda plzV+1
    sta plzTmpW+1
    lda PL_S_UBIDX
    sta plzIdx
    lda PL_S_UBIDX+1
    sta plzIdx+1
    jsr plGetCell
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda plzTmpW
    sta plzV
    lda plzTmpW+1
    sta plzV+1
    jsr plUnifyPush
    bcc puArgOk
    jmp puFail
puArgOk:
    inc PL_S_UAIDX
    bne puArgA
    inc PL_S_UAIDX+1
puArgA:
    inc PL_S_UBIDX
    bne puArgs
    inc PL_S_UBIDX+1
    jmp puArgs
puLong:
    lda plzTmpW+1               // the two LONG cell indices
    and #>PAY_MASK
    sta plzTmpW+1
    lda plzV
    sta plzW
    lda plzV+1
    and #>PAY_MASK
    sta plzW+1
    lda #2
    sta plzTmp                  // two words
puLongWord:
    lda plzTmpW                 // a's next word -> plzPtr2
    sta plzIdx
    lda plzTmpW+1
    sta plzIdx+1
    jsr plIdxInc
    lda plzIdx
    sta plzTmpW
    lda plzIdx+1
    sta plzTmpW+1
    jsr plGetCell
    lda plzV
    sta plzPtr2
    lda plzV+1
    sta plzPtr2+1
    lda plzW                    // b's next word
    sta plzIdx
    lda plzW+1
    sta plzIdx+1
    jsr plIdxInc
    lda plzIdx
    sta plzW
    lda plzIdx+1
    sta plzW+1
    jsr plGetCell
    lda plzV
    cmp plzPtr2
    beq puWordLo
    jmp puFail
puWordLo:
    lda plzV+1
    cmp plzPtr2+1
    beq puWordOk
    jmp puFail
puWordOk:
    dec plzTmp
    bne puLongWord
    jmp puLoop
puFail:
    lda PL_S_UMARK              // undo this call's bindings
    sta plzV
    lda PL_S_UMARK+1
    sta plzV+1
    jsr plTrailUndo
    sec
    rts
puDone:
    clc
    rts

// ==========================================
//  plMkNum -- the canonical number cell for a 32-bit signed value
//  In:  plzV = the value's low word, plzW = its high word (two's complement)
//  Out: C=0: plzV = the cell value: INT when the value fits 13 bits, else a LONG
//             cell whose two value words sit in the two cells after it;
//       C=1: out of memory (a LONG takes three cells)
//  Clobbers: A, X, Y, plzW, plzIdx, plzPtr, plzTmp, plzTmp2
// ==========================================
plMkNum:
    lda plzW                    // the high word is $0000 or $FFFF, both bytes, or it
    cmp plzW+1                  // is a LONG
    bne pmnLong
    tax
    beq pmnPos
    inx
    bne pmnLong
    lda plzV+1                  // negative: fits when the low word >= $F000
    cmp #$f0
    bcc pmnLong
    jmp pmnInt
pmnPos:
    lda plzV+1                  // positive: fits when the low word <= $0FFF
    cmp #$10
    bcs pmnLong
pmnInt:
    lda plzV+1
    and #>PAY_MASK
    ora #>TAG_INT
    sta plzV+1
    clc
    rts
pmnLong:
    lda #3
    jsr plAllocCells
    bcs pmnOom
    lda plzIdx                  // the run's base index
    sta plzTmpW
    lda plzIdx+1
    sta plzTmpW+1
    jsr plIdxInc                // cell[base+1] = the low word
    jsr plPutCell
    jsr plIdxInc                // cell[base+2] = the high word
    lda plzW
    sta plzV
    lda plzW+1
    sta plzV+1
    jsr plPutCell
    lda plzTmpW                 // the LONG cell: TAG_LONG | the base index
    sta plzIdx
    lda plzTmpW+1
    sta plzIdx+1
    lda plzTmpW
    sta plzV
    lda plzTmpW+1
    and #>PAY_MASK
    ora #>TAG_LONG
    sta plzV+1
    jsr plPutCell
    clc
    rts
pmnOom:
    sec
    rts

// ==========================================
//  plAtomEnt -- plzPtr = the offset-table entry of atom id A
//  In:  A = the atom id (the caller has checked it)
//  Clobbers: A, plzPtr, plzTmp, plzTmp2
// ==========================================
plAtomEnt:
    asl                         // 2 * id, low byte; C = the id's top bit
    sta plzTmp
    lda #0
    rol                         // the carry into the high byte
    sta plzTmp2
    lda #<PL_ATOM_OFF
    clc
    adc plzTmp
    sta plzPtr
    lda #>PL_ATOM_OFF
    adc plzTmp2
    sta plzPtr+1
    lda plzPtr
    clc
    adc plzBlock
    sta plzPtr
    lda plzPtr+1
    adc plzBlock+1
    sta plzPtr+1
    rts

// ==========================================
//  plAtomSrcPtr -- srcPtr = the name record of atom id A
//  In:  A = the atom id (0 .. PL_S_ATOMCOUNT-1)
//  Clobbers: A, Y, srcPtr, plzPtr, plzPtr2, plzTmp, plzTmp2
// ==========================================
plAtomSrcPtr:
    jsr plAtomEnt
    ldy #0
    lda (plzPtr),y
    sta plzPtr2
    iny
    lda (plzPtr),y
    sta plzPtr2+1
    lda plzPtr2                 // srcPtr = block + the pool + the offset
    clc
    adc #<PL_ATOM_NAME
    sta srcPtr
    lda plzPtr2+1
    adc #>PL_ATOM_NAME
    sta srcPtr+1
    lda srcPtr
    clc
    adc plzBlock
    sta srcPtr
    lda srcPtr+1
    adc plzBlock+1
    sta srcPtr+1
    rts

// ==========================================
//  plAtomIntern -- the atom id of a name, adding the atom if it is new
//  In:  kPtr = the name (NUL-terminated screen codes, 1..11 characters)
//  Out: C=0: A = plzId = the atom id; C=1: the atom table or the name pool is full
//  The names are compared with kStrcmp in exact mode, so a name is a match only in
//  full: "a" is not "alpha".
// ==========================================
plAtomIntern:
    lda kPtr                    // keep the name's address (plzPtr is scratch here)
    sta plzTmpW
    lda kPtr+1
    sta plzTmpW+1
    lda #0
    sta plzId                   // the candidate id
paiLoop:
    lda plzId
    cmp PL_S_ATOMCOUNT
    bcs paiNew                  // past the last atom: it is a new one
    jsr plAtomSrcPtr            // A = the candidate id: srcPtr = its name
    lda plzTmpW
    sta kPtr
    lda plzTmpW+1
    sta kPtr+1
    lda #0
    sta kArg                    // exact compare: kArg must be set on every call
    jsr kStrcmp
    beq paiFound
    inc plzId
    bne paiLoop
    jmp paiNew                  // wrapped past 255: every id was tried
paiFound:
    lda plzId
    clc
    rts
paiNew:
    lda PL_S_ATOMCOUNT
    cmp #PL_MAX_ATOMS
    bcs paiFull
    lda plzTmpW                 // the name, for its length and the copy
    sta kPtr
    lda plzTmpW+1
    sta kPtr+1
    jsr kStrlen                 // A = the length
    clc
    adc #1                      // + the terminator
    sta plzId                   // the record's size
    lda PL_S_NAMETOP            // the record would end here
    clc
    adc plzId
    sta plzPtr2
    lda PL_S_NAMETOP+1
    adc #0
    sta plzPtr2+1
    lda plzPtr2                 // the pool ends at the heap (the regions are adjacent)
    cmp plzHeapBase
    lda plzPtr2+1
    sbc plzHeapBase+1
    bcs paiFull
    lda PL_S_NAMETOP            // srcPtr = the new record; kStrcpy copies the name
    sta srcPtr
    lda PL_S_NAMETOP+1
    sta srcPtr+1
    jsr kStrcpy                 // kPtr is still the name
    lda PL_S_NAMETOP            // the offset from the pool base
    sec
    sbc plzBlock
    sta plzIdx
    lda PL_S_NAMETOP+1
    sbc plzBlock+1
    sta plzIdx+1
    lda plzIdx
    sec
    sbc #<PL_ATOM_NAME
    sta plzIdx
    lda plzIdx+1
    sbc #>PL_ATOM_NAME
    sta plzIdx+1
    lda PL_S_ATOMCOUNT          // store it at atomOffsets[count]
    jsr plAtomEnt
    ldy #0
    lda plzIdx
    sta (plzPtr),y
    iny
    lda plzIdx+1
    sta (plzPtr),y
    lda PL_S_NAMETOP            // the pool pointer moves on by the record's size
    clc
    adc plzId
    sta PL_S_NAMETOP
    lda PL_S_NAMETOP+1
    adc #0
    sta PL_S_NAMETOP+1
    lda PL_S_ATOMCOUNT          // the new atom's id is the old count
    sta plzId
    inc PL_S_ATOMCOUNT
    clc
    rts
paiFull:
    :PLERR(PL_E_ATOMS)
    sec
    rts

// ==========================================
//  the reader, the writer and the database (after the entry label: it must stay first)
// ==========================================
.import source "prolog-read.inc"
.import source "prolog-write.inc"
.import source "prolog-db.inc"
.import source "prolog-solve.inc"
.import source "prolog-builtins.inc"
.import source "prolog-arith.inc"

// ==========================================
//  Data
// ==========================================
plStrBanner:
    .text "GordonProlog"
    .byte 0
plStrPrompt:
    .text "?- "
    .byte 0
plHalt:
    .text "halt."
    .byte 0
plFontName:
    .text "prolog.fnt"
    .byte 0
plGordonName:
    .text "gordon.fnt"
    .byte 0
plFontMiss:
    .text "? no prolog.fnt"
    .byte 0
plStrSyntax:
    .text "? syntax error, line "
    .byte 0
plStrFalse:
    .text "false."
    .byte 0
plStrTrue:
    .text "true"
    .byte 0
plStrSep:
    .text ", "
    .byte 0
plStrEq:
    .text " = "
    .byte 0

//  the error messages, one per PL_E_* code from 1
plErrTab:
    .word plErrMem, plErrAtoms, plErrTrail, plErrDeep, plErrVars, plErrDb
    .word plErrUnknown, plErrCall, plErrStack, plErrArg, plErrZero
.assert "prolog: plErrTab has a message for every error code", (* - plErrTab) / 2, PL_E_LAST
plErrMem:
    .text "? out of memory"
    .byte 0
plErrAtoms:
    .text "? atom table full"
    .byte 0
plErrTrail:
    .text "? trail full"
    .byte 0
plErrDeep:
    .text "? term too deep"
    .byte 0
plErrVars:
    .text "? too many variables"
    .byte 0
plErrDb:
    .text "? predicate table full"
    .byte 0
plErrUnknown:
    .text "? unknown predicate"
    .byte 0
plErrCall:
    .text "? not callable"
    .byte 0
plErrStack:
    .text "? stack full"
    .byte 0
plErrArg:
    .text "? bad argument"
    .byte 0
plErrZero:
    .text "? division by zero"
    .byte 0

//  the interpreter's scratch: the slots prolog-data.inc names PL_S_*
plScratch:
    .fill PL_SCRATCH_SIZE, 0
