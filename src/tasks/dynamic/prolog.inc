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

.assert "the zero page window covers the last variable", (PL_ZP_END - PL_ZP_BASE) <= PL_ZP_LEN ? 1 : 0, 1
.assert "the zero page window stays below the kernel's IRQ bytes", (PL_ZP_BASE + PL_ZP_LEN) <= $f0 ? 1 : 0, 1

// --- screen colours: the shell's hires-text colours ---
.const PL_BORDER    = $0b
.const PL_BG0       = $00

// ==========================================
//  prologMain -- the entry; the first label in the body
// ==========================================
prologMain:
    jsr plInit                  // the kMalloc block and the region pointers
    bcs plExit                  // no block: nothing to interpret with, leave
    jsr plScreen                // own surface, the display, a cleared screen
    bcs plExit                  // no surface: nothing to draw on, leave
    jsr plBanner
plLoop:
    jsr plPrompt
    jsr plReadLine
    jsr plIsHalt                // C = 1: the line was "halt."
    bcs plExit
    jsr plIsSelfTest
    bcc plLoopNext
    jsr plSelfTest
plLoopNext:
    jsr plNewline
    jmp plLoop

plExit:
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
    bcs plInFail
    lda kPtr                    // the block, page-aligned
    sta plzBlock
    lda kPtr+1
    sta plzBlock+1
    //  the heap: base, bump pointer and limit
    lda plzBlock
    clc
    adc #<PL_HEAP_OFF
    sta plzHeapBase
    sta plzHeapTop
    lda plzBlock+1
    adc #>PL_HEAP_OFF
    sta plzHeapBase+1
    sta plzHeapTop+1
    lda plzHeapBase
    clc
    adc #<(PL_HEAP_SIZE + 1)    // one past the heap: a top below it is inside
    sta plzHeapLim
    lda plzHeapBase+1
    adc #>(PL_HEAP_SIZE + 1)
    sta plzHeapLim+1
    //  the live bitmap
    lda plzBlock
    clc
    adc #<PL_BITMAP_OFF
    sta plzBits
    lda plzBlock+1
    adc #>PL_BITMAP_OFF
    sta plzBits+1
    //  the atom name pool starts empty
    lda plzBlock
    clc
    adc #<PL_ATOM_NAME
    sta PL_S_NAMETOP
    lda plzBlock+1
    adc #>PL_ATOM_NAME
    sta PL_S_NAMETOP+1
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
    clc
    rts
plInFail:
    sec
    rts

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
//  plIsHalt / plIsSelfTest -- the console words the prompt understands
// ==========================================
plIsHalt:
    lda #<plHalt
    sta plzPtr
    lda #>plHalt
    sta plzPtr+1
    jmp plLineIs

plIsSelfTest:
    lda #<plSelfTestWord
    sta plzPtr
    lda #>plSelfTestWord
    sta plzPtr+1
    jmp plLineIs

// ==========================================
//  plAllocCells -- n contiguous cells from the top of the heap
//  In:  A = the cell count (1..64)
//  Out: C=0: plzIdx = the index of the first cell, each cell's live bit set
//       C=1: the heap is full
//  Clobbers: A, X, Y, plzIdx, plzPtr, plzTmp, plzTmp2
// ==========================================
plAllocCells:
    sta plzTmp                  // the cell count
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
    sta plzIdx+1
    lsr plzIdx+1
    ror plzIdx
    lda plzPtr                  // heapTop = newTop
    sta plzHeapTop
    lda plzPtr+1
    sta plzHeapTop+1
    jmp plBitsSetN              // sets the live bits and returns C=0
pacFull:
    sec
    rts

// ==========================================
//  plBitsSetN -- set the live bits of plzTmp cells from index plzIdx up
//  Out: C = 0, plzIdx unchanged (the run's first index)
// ==========================================
plBitsSetN:
    lda plzIdx
    pha
    lda plzIdx+1
    pha
    lda plzTmp
    beq pbsDone
pbsLoop:
    jsr plBitSet
    jsr plIdxInc
    dec plzTmp
    bne pbsLoop
pbsDone:
    pla
    sta plzIdx+1
    pla
    sta plzIdx
    clc
    rts

// ==========================================
//  plBitSet -- set the live bit of the cell at index plzIdx
//  The bitmap is one bit per cell, bit 0 of byte i >> 3.
// ==========================================
plBitSet:
    lda plzIdx
    and #7
    tax
    lda plBitMasks,x
    sta plzTmp2
    lda plzIdx                  // plzPtr = index >> 3
    sta plzPtr
    lda plzIdx+1
    sta plzPtr+1
    lsr plzPtr+1
    ror plzPtr
    lsr plzPtr+1
    ror plzPtr
    lsr plzPtr+1
    ror plzPtr
    lda plzPtr                  // plzPtr = the bitmap byte
    clc
    adc plzBits
    sta plzPtr
    lda plzPtr+1
    adc plzBits+1
    sta plzPtr+1
    ldy #0
    lda (plzPtr),y
    ora plzTmp2
    sta (plzPtr),y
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
    sta plzV                    // the atom id fits the low byte (PL_MAX_ATOMS is 256)
    lda #0
    sta plzV+1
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
//  plMkNum -- the canonical number cell for a 32-bit signed value
//  In:  plzV = the value's low word, plzW = its high word (two's complement)
//  Out: C=0: plzV = the cell value: INT when the value fits 13 bits, else a LONG
//             cell whose two value words sit in the two cells after it;
//       C=1: out of memory (a LONG takes three cells)
//  Clobbers: A, X, Y, plzW, plzIdx, plzPtr, plzTmp, plzTmp2
// ==========================================
plMkNum:
    lda plzW
    beq pmnPos
    cmp #$ff
    bne pmnLong
    lda plzW+1
    cmp #$ff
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
    sec
    rts

// ==========================================
//  plSelfTest -- the hidden test entry (`selftest.` at the prompt)
//  It builds a fresh atom table and heap and prints the data model's checks as hex:
//      atoms <count>
//      ids <alpha> <alphb> <a>
//      long <cells> <low word> <high word> <the LONG cell>
//      chain <the dereferenced value>
//      unbound <the dereferenced value>
//      oom <cells allocated> <the last allocation's C>
//  It leaves the interpreter's memory empty and full by turns, so the session that
//  uses it ends with `halt.`.
// ==========================================
plSelfTest:
    jsr plStFresh
    //  --- atoms: alpha twice, beta, gamma, alphb, a ---
    :PLINTERN(plTsAlpha)
    :PLINTERN(plTsAlpha)
    :PLINTERN(plTsBeta)
    :PLINTERN(plTsGamma)
    :PLINTERN(plTsAlphb)
    :PLINTERN(plTsA)
    :PLTEXT(plTsSAtoms)
    lda PL_S_ATOMCOUNT
    jsr plPrHexA
    jsr plStNL
    //  the ids again: a repeated name must give back the id it has
    :PLTEXT(plTsSIds)
    :PLINTERN(plTsAlpha)
    jsr plPrHexA
    jsr plPrSp
    :PLINTERN(plTsAlphb)
    jsr plPrHexA
    jsr plPrSp
    :PLINTERN(plTsA)
    jsr plPrHexA
    jsr plStNL
    //  --- a LONG is three cells and its two value words round-trip ---
    :PLTEXT(plTsSLong)
    lda plzHeapTop              // the top before the allocation, on the stack
    pha
    lda plzHeapTop+1
    pha
    lda #$a0                    // 100000 = $000186A0
    sta plzV
    lda #$86
    sta plzV+1
    lda #$01
    sta plzW
    lda #0
    sta plzW+1
    jsr plMkNum
    pla
    sta plzPtr+1
    pla
    sta plzPtr
    lda plzHeapTop              // the cells it took
    sec
    sbc plzPtr
    sta plzIdx
    lda plzHeapTop+1
    sbc plzPtr+1
    sta plzIdx+1
    lsr plzIdx+1
    ror plzIdx
    lda plzIdx
    jsr plPrHexA
    jsr plPrSp
    lda plzV                    // the LONG cell's index, kept in plzW
    sta plzW
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta plzW+1
    sta plzIdx+1
    jsr plIdxInc                // the low word
    jsr plGetCell
    jsr plPrHexW
    jsr plPrSp
    jsr plIdxInc                // the high word
    jsr plGetCell
    jsr plPrHexW
    jsr plPrSp
    lda plzW                    // the LONG cell itself
    sta plzV
    lda plzW+1
    ora #>TAG_LONG
    sta plzV+1
    jsr plPrHexW
    jsr plStNL
    //  --- deref: a three-link chain, and an unbound variable ---
    :PLTEXT(plTsSChain)
    lda #3
    jsr plAllocCells
    lda plzIdx
    sta plzW
    lda plzIdx+1
    sta plzW+1
    lda plzW                    // cell[base] = REF(base+1)
    clc
    adc #1
    sta plzV
    lda plzW+1
    adc #0
    sta plzV+1
    lda #0
    jsr plCellAt
    jsr plPutCell
    lda plzW                    // cell[base+1] = REF(base+2)
    clc
    adc #2
    sta plzV
    lda plzW+1
    adc #0
    sta plzV+1
    lda #1
    jsr plCellAt
    jsr plPutCell
    :PLINTERN(plTsGamma)        // cell[base+2] = ATM(gamma)
    sta plzTmp
    lda #>TAG_ATM
    sta plzV+1
    lda plzTmp
    sta plzV
    lda #2
    jsr plCellAt
    jsr plPutCell
    lda plzW                    // deref(REF(base))
    sta plzV
    lda plzW+1
    sta plzV+1
    jsr plDeref
    jsr plPrHexW
    jsr plStNL
    :PLTEXT(plTsSUnbound)
    lda #1
    jsr plAllocCells
    lda plzIdx                  // the cell holds a REF to itself
    sta plzV
    lda plzIdx+1
    sta plzV+1
    jsr plPutCell
    jsr plDeref
    jsr plPrHexW
    jsr plStNL
    //  --- the heap fills to the last cell, and the next allocation fails ---
    :PLTEXT(plTsSOom)
    jsr plStFresh
    lda #0
    sta plzW
    sta plzW+1
pstOomLoop:
    lda #1
    jsr plAllocCells
    bcs pstOomFull
    inc plzW
    bne pstOomLoop
    inc plzW+1
    bne pstOomLoop              // always
pstOomFull:
    lda plzW
    sta plzV
    lda plzW+1
    sta plzV+1
    jsr plPrHexW
    jsr plPrSp
    lda #1
    jsr plPrHexA
    jsr plStNL
    rts

//  plStFresh -- the selftest's clean slate: an empty atom table and heap
plStFresh:
    lda #0
    sta PL_S_ATOMCOUNT
    lda plzBlock
    clc
    adc #<PL_ATOM_NAME
    sta PL_S_NAMETOP
    lda plzBlock+1
    adc #>PL_ATOM_NAME
    sta PL_S_NAMETOP+1
    lda plzHeapBase
    sta plzHeapTop
    lda plzHeapBase+1
    sta plzHeapTop+1
    lda #<PL_BITMAP_SIZE
    sta plzIdx
    lda #>PL_BITMAP_SIZE
    sta plzIdx+1
    lda plzBits
    sta plzPtr
    lda plzBits+1
    sta plzPtr+1
    lda #0
    sta plzTmp
    jmp plClear

//  plStNL / plPrSp / plPrLabel / plPrHexA / plPrHexW -- the selftest's output
plStNL:
    jmp kNewline

plPrSp:
    lda #$20
    jmp kPrintChar

plPrLabel:
    lda plzPtr
    sta kPtr
    lda plzPtr+1
    sta kPtr+1
    jsr kPrintString
    jmp plPrSp

plPrHexA:
    sta plzTmp
    lda plzBlock
    clc
    adc #<PL_S_HEXBUF
    sta kPtr
    lda plzBlock+1
    adc #>PL_S_HEXBUF
    sta kPtr+1
    lda plzTmp
    jsr kByteToHex              // two screen-code digits at (kPtr)
    ldy #2
    lda #0
    sta (kPtr),y                // the terminator, right after them
    jmp kPrintString

plPrHexW:
    lda plzV+1
    jsr plPrHexA
    lda plzV
    jmp plPrHexA

.macro PLTEXT(label) {
    lda #<label
    sta plzPtr
    lda #>label
    sta plzPtr+1
    jsr plPrLabel
}

.macro PLINTERN(label) {
    lda #<label
    sta kPtr
    lda #>label
    sta kPtr+1
    jsr plAtomIntern
}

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
plSelfTestWord:
    .text "selftest."
    .byte 0

//  the selftest's labels and names
plTsSAtoms:
    .text "atoms"
    .byte 0
plTsSIds:
    .text "ids"
    .byte 0
plTsSLong:
    .text "long"
    .byte 0
plTsSChain:
    .text "chain"
    .byte 0
plTsSUnbound:
    .text "unbound"
    .byte 0
plTsSOom:
    .text "oom"
    .byte 0
plTsAlpha:
    .text "alpha"
    .byte 0
plTsBeta:
    .text "beta"
    .byte 0
plTsGamma:
    .text "gamma"
    .byte 0
plTsAlphb:
    .text "alphb"
    .byte 0
plTsA:
    .text "a"
    .byte 0

//  the live-bit masks, one per bit of a bitmap byte
plBitMasks:
    .byte $01, $02, $04, $08, $10, $20, $40, $80
