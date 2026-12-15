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

.macro PLTEXT(label) {
    lda #<label
    sta plzPtr
    lda #>label
    sta plzPtr+1
    jsr plPrLabel
}

.macro PLSPARSE(label) {
    lda #<label
    sta kPtr
    lda #>label
    sta kPtr+1
    jsr plStParse
}

.macro PLINTERN(label) {
    lda #<label
    sta kPtr
    lda #>label
    sta kPtr+1
    jsr plAtomIntern
}

.macro PLINTERNTO(label, slot) {
    lda #<label
    sta kPtr
    lda #>label
    sta kPtr+1
    jsr plAtomIntern
    bcs plAtomsErr               // the table or the pool is full: cannot happen at start
    lda plzId
    sta slot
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
    jsr plIsSelfTest
    :PLBCC(plLoopTerm)
    jsr plSelfTest
plLoopNext:
    jsr plNewline
    jmp plLoop

//  a line that is neither a console word nor halt: read the term and write it back
plLoopTerm:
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
    jsr plWriteTerm
    jmp plLoopNext
plLoopErr:
    jsr plNewline
    lda #<plStrSyntax
    sta kPtr
    lda #>plStrSyntax
    sta kPtr+1
    jsr kPrintString
    lda PL_S_PLINE
    sta PL_S_WNUM
    lda #0
    sta PL_S_WNUM+1
    sta PL_S_WNUM+2
    sta PL_S_WNUM+3
    jsr plWPrn32
    jmp plLoopNext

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
    //  the trail: empty, up to its hard end
    lda plzBlock
    clc
    adc #<PL_TRAIL_OFF
    sta plzTrail
    lda plzBlock+1
    adc #>PL_TRAIL_OFF
    sta plzTrail+1
    lda plzBlock
    clc
    adc #<(PL_TRAIL_OFF + PL_TRAIL_SIZE)
    sta plzTrailLim
    lda plzBlock+1
    adc #>(PL_TRAIL_OFF + PL_TRAIL_SIZE)
    sta plzTrailLim+1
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
    jsr plAtomsInit              // the operator names and the atoms the reader needs
    bcs plInEnd
    jmp plDbInit                 // the empty database block; C
plInEnd:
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
//  plFontPush / plFontAssert / plFontRestore -- the prolog.fnt switch
//  The machine's font is a three-byte kernel record (FONT_REC_LO..HI) naming a file
//  in the REU filesystem; the blitter reads the glyphs from there. The interpreter
//  writes those three bytes and nothing else: no font file is ever written.
//  plFontPush: resolve prolog.fnt, check it is a 2 KB font, save the record in place
//    (or gordon.fnt's when the record is already ours -- a killed session), install
//    ours under sei. C=1: prolog.fnt is missing or too small, nothing was switched.
//  plFontAssert: at every prompt, put our record back if it is no longer ours.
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

//  plFontAssert -- at the prompt: put our record back if it is no longer ours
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
//  Out: C=0: the cell holds the value and its index is on the trail;
//       C=1: the trail is full
// ==========================================
plBind:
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
pbFull:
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
//  An entry is 4 bytes: the two cell values. plUnifyPush takes them in plzV, plzW.
//  plUnifyPop puts the next pair back in plzV, plzW; C=1: the list is empty.
//  C=1 from plUnifyPush: the list is full
// ==========================================
plUnifyPush:
    lda PL_S_UNIFYN
    cmp #PL_S_UNIFY_MAX
    bcs pupFull
    asl
    asl                         // 4 * depth
    sta plzTmp
    lda #<PL_S_UNIFY
    clc
    adc plzTmp
    sta plzPtr
    lda #>PL_S_UNIFY
    adc #0
    sta plzPtr+1
    ldy #0
    lda plzV
    sta (plzPtr),y
    iny
    lda plzV+1
    sta (plzPtr),y
    iny
    lda plzW
    sta (plzPtr),y
    iny
    lda plzW+1
    sta (plzPtr),y
    inc PL_S_UNIFYN
    clc
    rts
pupFull:
    sec
    rts

plUnifyPop:
    lda PL_S_UNIFYN
    beq pupEmpty
    dec PL_S_UNIFYN
    lda PL_S_UNIFYN
    asl
    asl
    sta plzTmp
    lda #<PL_S_UNIFY
    clc
    adc plzTmp
    sta plzPtr
    lda #>PL_S_UNIFY
    adc #0
    sta plzPtr+1
    ldy #0
    lda (plzPtr),y
    sta plzV
    iny
    lda (plzPtr),y
    sta plzV+1
    iny
    lda (plzPtr),y
    sta plzW
    iny
    lda (plzPtr),y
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
    jsr plStUnify                // the unification checks
    jsr plStDb                   // the clause database checks
    rts

// ==========================================
//  plStUnify -- the selftest's unification and trail checks
//  It starts from a fresh atom table and heap and prints:
//      u1 <C> <the value X was bound to>          X = foo
//      u2 <C> <X> <Y>                             f(X, b) = f(a, Y)
//      u3 <C> <trail entries left>                a and b do not unify
//      u4 <C of 100000 against 100000> <C of 100000 against 100001>
//      undo <the value at X after the trail undo> <X's own cell>
//      arity <C>                                  f(a) against f(a, b)
//  The atoms are foo = 0, f = 1, b = 2, a = 3.
// ==========================================
plStUnify:
    jsr plStFresh
    :PLINTERN(plTsFoo)
    :PLINTERN(plTsF)
    :PLINTERN(plTsB)
    :PLINTERN(plTsA)
    //  --- u1: X = foo ---
    lda #1
    jsr plAllocCells             // the variable's cell, empty
    lda plzIdx
    sta PL_S_STW
    lda plzIdx+1
    sta PL_S_STW+1
    jsr plMkRef
    jsr plPutCell                // the cell holds a REF to itself: unbound
    lda #0                       // ATM(foo)
    jsr plMkAtom
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda PL_S_STW
    sta plzV
    lda PL_S_STW+1
    sta plzV+1
    jsr plUnify
    lda #0
    rol
    sta plzId
    :PLTEXT(plTsSU1)
    lda plzId
    jsr plPrHexA
    jsr plPrSp
    lda PL_S_STW
    sta plzV
    lda PL_S_STW+1
    sta plzV+1
    jsr plDeref
    jsr plPrHexW
    jsr plStNL
    //  --- u2: f(X, b) = f(a, Y)  ->  X = a, Y = b ---
    lda #2
    jsr plAllocCells             // the two variables, adjacent: X then Y
    lda plzIdx
    sta PL_S_STW
    lda plzIdx+1
    sta PL_S_STW+1
    jsr plMkRef
    jsr plPutCell
    jsr plIdxInc
    jsr plMkRef
    jsr plPutCell
    lda #1                       // the left compound: f(X, b)
    ldx #2
    jsr plMkComp
    lda plzV
    sta PL_S_STW2
    lda plzV+1
    sta PL_S_STW2+1
    jsr plIdxInc
    lda PL_S_STW
    sta plzV
    lda PL_S_STW+1
    sta plzV+1
    jsr plPutCell
    jsr plIdxInc
    lda #2                       // ATM(b)
    jsr plMkAtom
    jsr plPutCell
    lda #1                       // the right compound: f(a, Y)
    ldx #2
    jsr plMkComp
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    jsr plIdxInc
    lda #3                       // ATM(a)
    jsr plMkAtom
    jsr plPutCell
    jsr plIdxInc
    lda PL_S_STW               // Y is the cell after X
    clc
    adc #1
    sta plzV
    lda PL_S_STW+1
    adc #0
    sta plzV+1
    jsr plPutCell
    lda PL_S_STW2
    sta plzV
    lda PL_S_STW2+1
    sta plzV+1
    jsr plUnify
    lda #0
    rol
    sta plzId
    :PLTEXT(plTsSU2)
    lda plzId
    jsr plPrHexA
    jsr plPrSp
    lda PL_S_STW
    sta plzV
    lda PL_S_STW+1
    sta plzV+1
    jsr plDeref
    jsr plPrHexW
    jsr plPrSp
    lda PL_S_STW               // Y
    clc
    adc #1
    sta plzV
    lda PL_S_STW+1
    adc #0
    sta plzV+1
    jsr plDeref
    jsr plPrHexW
    jsr plStNL
    //  --- u3: a and b do not unify, and the trail is untouched ---
    lda plzTrail
    sta PL_S_STW
    lda plzTrail+1
    sta PL_S_STW+1
    lda #3                       // ATM(a)
    jsr plMkAtom
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda #2                       // ATM(b)
    jsr plMkAtom
    jsr plUnify
    lda #0
    rol
    sta plzId
    :PLTEXT(plTsSU3)
    lda plzId
    jsr plPrHexA
    jsr plPrSp
    lda plzTrail
    sec
    sbc PL_S_STW
    jsr plPrHexA
    jsr plStNL
    //  --- u4: 100000 against itself, and against 100001 ---
    lda #$a0                     // 100000 = $0001:86A0
    sta plzV
    lda #$86
    sta plzV+1
    lda #$01
    sta plzW
    lda #0
    sta plzW+1
    jsr plMkNum
    lda plzV
    sta PL_S_STW
    lda plzV+1
    sta PL_S_STW+1
    lda #$a0
    sta plzV
    lda #$86
    sta plzV+1
    lda #$01
    sta plzW
    lda #0
    sta plzW+1
    jsr plMkNum                  // a second 100000
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda PL_S_STW
    sta plzV
    lda PL_S_STW+1
    sta plzV+1
    jsr plUnify
    lda #0
    rol
    sta plzId
    :PLTEXT(plTsSU4)
    lda plzId
    jsr plPrHexA
    jsr plPrSp
    lda #$a1                     // 100001 = $0001:86A1
    sta plzV
    lda #$86
    sta plzV+1
    lda #$01
    sta plzW
    lda #0
    sta plzW+1
    jsr plMkNum
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda PL_S_STW
    sta plzV
    lda PL_S_STW+1
    sta plzV+1
    jsr plUnify
    jsr plPrCarry
    jsr plStNL
    //  --- undo: a bound variable is unbound again at the mark ---
    lda #1
    jsr plAllocCells
    lda plzIdx
    sta PL_S_STW
    lda plzIdx+1
    sta PL_S_STW+1
    jsr plMkRef
    jsr plPutCell
    jsr plTrailSave              // the mark, in the selftest's own word
    lda plzV
    sta PL_S_STW2
    lda plzV+1
    sta PL_S_STW2+1
    lda #0                       // ATM(foo)
    jsr plMkAtom
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    lda PL_S_STW
    sta plzV
    lda PL_S_STW+1
    sta plzV+1
    jsr plUnify                  // binds X = foo
    lda PL_S_STW2
    sta plzV
    lda PL_S_STW2+1
    sta plzV+1
    jsr plTrailUndo              // back to the mark: X is unbound again
    :PLTEXT(plTsSUndo)
    lda PL_S_STW
    sta plzV
    lda PL_S_STW+1
    sta plzV+1
    jsr plDeref
    jsr plPrHexW
    jsr plPrSp
    lda PL_S_STW
    sta plzV
    lda PL_S_STW+1
    sta plzV+1
    jsr plPrHexW
    jsr plStNL
    //  --- arity: f(a) against f(a, b) ---
    lda #1
    ldx #1
    jsr plMkComp
    lda plzV
    sta PL_S_STW2
    lda plzV+1
    sta PL_S_STW2+1
    jsr plIdxInc
    lda #3
    jsr plMkAtom
    jsr plPutCell
    lda #1
    ldx #2
    jsr plMkComp
    lda plzV
    sta plzW
    lda plzV+1
    sta plzW+1
    jsr plIdxInc
    lda #3
    jsr plMkAtom
    jsr plPutCell
    jsr plIdxInc
    lda #3
    jsr plMkAtom
    jsr plPutCell
    lda PL_S_STW2
    sta plzV
    lda PL_S_STW2+1
    sta plzV+1
    jsr plUnify
    :PLTEXT(plTsSArity)
    jsr plPrCarry
    jsr plStNL
    rts

// ==========================================
//  plStDb -- the selftest's clause database checks
//  It starts from the empty database plInit built and prints:
//      db1 <C> <the clause count>              assert p(a), p(b); asserta p(z)
//      db2 <C> <X> <B>                         clause(p(X), B): z and true
//      db3 <C> <C> <the clause count>          retract(p(b)), then again
//      db4 <the count> <C> <C> <the count>     assert r(a) :- p(a), r(a);
//                                              retract r(a) :- p(b);
//                                              retract r(a) :- p(a)
//      db5 <C> <X> <B>                         clause(r(X), B): a and true
//      db6 <C> <the clause count>              retractall(r(_))
//      db7 <C> <C>                             abolish(p(_)), then count(p(_))
//      db8 <C> <C>                             assert(1), assert(X)
//      db9 <C> <C>                             retract(p(a)), clause(p(X), B) after it
//  Every X and B is printed as its cell value: an atom's tag word (the id in the low
//  byte) and the atom true.
// ==========================================
plStDb:
    jsr plStFresh                // a clean heap and atom table
    jsr plDbClear                // and an empty database
    jsr plAtomsInit              // the operator names interned into it again
    :PLBCS(plStDbEnd)
    //  --- db1: assertz p(a), p(b); asserta p(z) ---
    :PLSPARSE(plTsSDbPa)
    jsr plDbAssert
    :PLSPARSE(plTsSDbPb)
    jsr plDbAssert
    :PLSPARSE(plTsSDbPz)
    jsr plDbAsserta
    :PLTEXT(plTsSDb1)
    :PLSPARSE(plTsSDbPVar)
    jsr plDbCount
    jsr plPrCarry
    jsr plPrSp
    jsr plStCount
    jsr plStNL
    //  --- db2: clause(p(X), B) shows the asserta'd clause first ---
    :PLTEXT(plTsSDb2)
    :PLSPARSE(plTsSDbPQuery)
    lda plzV
    sta PL_S_STW
    lda plzV+1
    sta PL_S_STW+1
    :PLSPARSE(plTsSDbBVar)
    lda plzV
    sta PL_S_STW2
    lda plzV+1
    sta PL_S_STW2+1
    jsr plStClause
    //  --- db3: retract(p(b)) twice ---
    :PLTEXT(plTsSDb3)
    :PLSPARSE(plTsSDbPb)
    jsr plDbRetract
    jsr plPrCarry
    jsr plPrSp
    :PLSPARSE(plTsSDbPb)
    jsr plDbRetract
    jsr plPrCarry
    jsr plPrSp
    :PLSPARSE(plTsSDbPVar)
    jsr plDbCount
    jsr plStCount
    jsr plStNL
    //  --- db4: a rule and a fact; retract by head+body ---
    :PLTEXT(plTsSDb4)
    :PLSPARSE(plTsSDbRule)
    jsr plDbAssert
    :PLSPARSE(plTsSDbRFact)
    jsr plDbAssert
    :PLSPARSE(plTsSDbRVar)
    jsr plDbCount
    jsr plStCount
    jsr plPrSp
    :PLSPARSE(plTsSDbRuleB)
    jsr plDbRetract
    jsr plPrCarry
    jsr plPrSp
    :PLSPARSE(plTsSDbRule)
    jsr plDbRetract
    jsr plPrCarry
    jsr plPrSp
    :PLSPARSE(plTsSDbRVar)
    jsr plDbCount
    jsr plStCount
    jsr plStNL
    //  --- db5: clause(r(X), B) on the fact that is left ---
    :PLTEXT(plTsSDb5)
    :PLSPARSE(plTsSDbRQuery)
    lda plzV
    sta PL_S_STW
    lda plzV+1
    sta PL_S_STW+1
    :PLSPARSE(plTsSDbBVar)
    lda plzV
    sta PL_S_STW2
    lda plzV+1
    sta PL_S_STW2+1
    jsr plStClause
    //  --- db6: retractall(r(_)) ---
    :PLTEXT(plTsSDb6)
    :PLSPARSE(plTsSDbRVar)
    jsr plDbRetractAll
    jsr plPrCarry
    jsr plPrSp
    :PLSPARSE(plTsSDbRVar)
    jsr plDbCount
    jsr plStCount
    jsr plStNL
    //  --- db7: abolish(p(_)), then the predicate is gone ---
    :PLTEXT(plTsSDb7)
    :PLSPARSE(plTsSDbPVar)
    jsr plDbAbolish
    jsr plPrCarry
    jsr plPrSp
    :PLSPARSE(plTsSDbPVar)
    jsr plDbCount
    jsr plPrCarry
    jsr plStNL
    //  --- db8: a number and an unbound variable are not clauses ---
    :PLTEXT(plTsSDb8)
    :PLSPARSE(plTsSDbNum)
    jsr plDbAssert
    jsr plPrCarry
    jsr plPrSp
    :PLSPARSE(plTsSDbBVar)
    jsr plDbAssert
    jsr plPrCarry
    jsr plStNL
    //  --- db9: the abolished predicate: retract and clause both fail ---
    :PLTEXT(plTsSDb9)
    :PLSPARSE(plTsSDbPa)
    jsr plDbRetract
    jsr plPrCarry
    jsr plPrSp
    :PLSPARSE(plTsSDbPQuery)
    lda plzV
    sta PL_S_STW
    lda plzV+1
    sta PL_S_STW+1
    :PLSPARSE(plTsSDbBVar)
    lda plzV
    sta PL_S_STW2
    lda plzV+1
    sta PL_S_STW2+1
    lda PL_S_STW
    sta plzV
    lda PL_S_STW+1
    sta plzV+1
    lda PL_S_STW2
    sta plzW
    lda PL_S_STW2+1
    sta plzW+1
    jsr plDbClause
    jsr plPrCarry
    jsr plStNL
plStDbEnd:
    rts

//  plStClause -- clause/2 with the query head in PL_S_STW and the body in PL_S_STW2;
//  prints C, the dereferenced first argument of the head and the dereferenced body
plStClause:
    lda PL_S_STW
    sta plzV
    lda PL_S_STW+1
    sta plzV+1
    lda PL_S_STW2
    sta plzW
    lda PL_S_STW2+1
    sta plzW+1
    jsr plDbClause
    jsr plPrCarry
    jsr plPrSp
    lda PL_S_STW
    sta plzV
    lda PL_S_STW+1
    sta plzV+1
    jsr plStArg1
    jsr plPrHexW
    jsr plPrSp
    lda PL_S_STW2
    sta plzV
    lda PL_S_STW2+1
    sta plzV+1
    jsr plDeref
    jsr plPrHexW
    jsr plStNL
    rts

//  plStArg1 -- the first argument of a compound, dereferenced
//  In:  plzV = a STR cell value -> plzV = the argument's value
plStArg1:
    lda plzV
    sta plzIdx
    lda plzV+1
    and #>PAY_MASK
    sta plzIdx+1
    jsr plIdxInc
    jsr plGetCell
    jmp plDeref

//  plStCount -- print PL_S_DBN as four hex digits
plStCount:
    lda PL_S_DBN
    sta plzV
    lda PL_S_DBN+1
    sta plzV+1
    jmp plPrHexW

//  plStParse -- parse one term from a string
//  In:  kPtr = the NUL-terminated text
//  Out: C=0: plzV = the term; C=1: a syntax error
plStParse:
    jsr plReadInit
    lda kPtr
    sta plzLP
    lda kPtr+1
    sta plzLP+1
    jmp plReadTerm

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
    lda #<PL_S_HEXBUF
    sta kPtr
    lda #>PL_S_HEXBUF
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

//  plPrCarry -- print the carry as two hex digits (00 or 01)
plPrCarry:
    lda #0
    rol
    jmp plPrHexA

// ==========================================
//  the reader, the writer and the database (after the entry label: it must stay first)
// ==========================================
.import source "prolog-read.inc"
.import source "prolog-write.inc"
.import source "prolog-db.inc"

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

//  the selftest's labels and names
plTsSDb1:
    .text "db1"
    .byte 0
plTsSDb2:
    .text "db2"
    .byte 0
plTsSDb3:
    .text "db3"
    .byte 0
plTsSDb4:
    .text "db4"
    .byte 0
plTsSDb5:
    .text "db5"
    .byte 0
plTsSDb6:
    .text "db6"
    .byte 0
plTsSDb7:
    .text "db7"
    .byte 0
plTsSDb8:
    .text "db8"
    .byte 0
plTsSDb9:
    .text "db9"
    .byte 0
plTsSDbPa:
    .text "p(a)."
    .byte 0
plTsSDbPb:
    .text "p(b)."
    .byte 0
plTsSDbPz:
    .text "p(z)."
    .byte 0
plTsSDbPVar:
    .byte $10, $28, $60, $29, $2e, 0   // p(_). -- the underscore is $60, not ASCII
plTsSDbPQuery:
    .text "p(X)."
    .byte 0
plTsSDbBVar:
    .text "B."
    .byte 0
plTsSDbRQuery:
    .text "r(X)."
    .byte 0
plTsSDbRule:
    .text "r(a) :- p(a)."
    .byte 0
plTsSDbRuleB:
    .text "r(a) :- p(b)."
    .byte 0
plTsSDbRFact:
    .text "r(a)."
    .byte 0
plTsSDbRVar:
    .byte $12, $28, $60, $29, $2e, 0   // r(_).
plTsSDbNum:
    .text "1."
    .byte 0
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

//  the unification checks' labels and names
plTsSU1:
    .text "u1"
    .byte 0
plTsSU2:
    .text "u2"
    .byte 0
plTsSU3:
    .text "u3"
    .byte 0
plTsSU4:
    .text "u4"
    .byte 0
plTsSUndo:
    .text "undo"
    .byte 0
plTsSArity:
    .text "arity"
    .byte 0
plTsFoo:
    .text "foo"
    .byte 0
plTsF:
    .text "f"
    .byte 0
plTsB:
    .text "b"
    .byte 0

//  the live-bit masks, one per bit of a bitmap byte
plBitMasks:
    .byte $01, $02, $04, $08, $10, $20, $40, $80

//  the interpreter's scratch: the slots prolog-data.inc names PL_S_*
plScratch:
    .fill PL_SCRATCH_SIZE, 0
