// ==========================================
//  edit-store.inc -- the document store: records and the line index in the REU
// ==========================================
//  A line is a 41-byte record (len + 40 screen codes). The records live in up
//  to four hidden REU files of 1,024 records each, named "ed" + the task slot
//  in hex + '0'..'3', created as the document needs them. The line index -- a
//  2-byte record number per line -- is a gap buffer of MAX_LINES entries in a
//  fifth file (tag 'i'): lines [0, gap) sit at their own position and lines
//  [gap, N) at position + (MAX_LINES - N), so an insert or a delete at the gap
//  moves nothing, and the gap travels only when an edit happens elsewhere. A
//  deleted line's record goes on a free list threaded through bytes 1-2 of the
//  free records. The clipboard is a sixth file (tag 'c'), sized to the largest
//  copy so far.
//
//  The editor reads and writes records in C64 memory through a 32-slot cache
//  in its kMalloc block (ED_ZB points at it, page-aligned). edRecAddr hands
//  back a slot pointer the caller reads and writes in place; a slot is written
//  back to the REU when it is evicted. A caller may hold the pointers from its
//  last four record calls: the four most recently returned slots are never
//  chosen for eviction.
//
//  compact refuses to run while this task is alive, so a file's REU address
//  is fixed for the session and the store DMAs it directly. Every transfer is
//  clamped at the 64 KB bank boundary, which an REU transfer must not cross.
//
//  The public calls (edRecAddr, edRecRead, edInsLine, edDelLine, the clipboard
//  stream) keep the caller's kArg block and srcPtr: callers hold values in
//  both across them.

// (the constants are in edit-store-defs.inc, imported at the top of edit.inc)

// slot n at SB_SLOTS + n x 41
stSlotLo: .fill ST_SLOTS, <(SB_SLOTS + i * REC_SIZE)
stSlotHi: .fill ST_SLOTS, >(SB_SLOTS + i * REC_SIZE)

// ------------------------------------------------------------------------
//  Setup and teardown
// ------------------------------------------------------------------------

// --- stInit -- the store block and the index file; C=1 when either is refused ---
//  Leaves an empty document (ED_LINES = 0): the caller inserts line 0.
stInit:
    lda #ST_PAGES
    jsr kMalloc
    bcc stInitBlk
    rts                              // no pool room for the block
stInitBlk:
    lda kPtr
    sta ED_ZB
    lda kPtr+1
    sta ED_ZB+1
    lda #0
    ldy #SB_RFN
    sta (ED_ZB),y
    ldy #SB_CLPCAP
    sta (ED_ZB),y
    iny
    sta (ED_ZB),y
    ldy #SB_CLPLEN
    sta (ED_ZB),y
    iny
    sta (ED_ZB),y
    jsr stReset
    lda #'i'
    ldy #SB_TAG
    sta (ED_ZB),y
    lda #<IDX_FILE_SIZE
    ldy #SB_SIZE
    sta (ED_ZB),y
    lda #>IDX_FILE_SIZE
    iny
    sta (ED_ZB),y
    jsr stOpenFile                   // C=1 -> the filesystem refused it
    bcs stInitRts
    ldy #SB_IDXB
    lda kArg
    sta (ED_ZB),y
    iny
    lda kArg+1
    sta (ED_ZB),y
    iny
    lda kArg+2
    sta (ED_ZB),y
    clc
stInitRts:
    rts

// --- stReset -- an empty store: no records, no lines, an empty cache ---
//  The files stay (they are reused); the caller sets ED_LINES = 0.
stReset:
    ldy #SB_DIRTY-1
    lda #$FF
stRsTag:                             // tags hi = $FF: every slot empty
    sta (ED_ZB),y
    dey
    cpy #SB_TAGHI
    bcs stRsTag
    lda #0
    ldy #SB_DIRTY+ST_SLOTS-1
stRsDirty:
    sta (ED_ZB),y
    dey
    cpy #SB_DIRTY
    bcs stRsDirty
    lda #0
    ldy #SB_GAP
    sta (ED_ZB),y
    iny
    sta (ED_ZB),y
    ldy #SB_HW
    sta (ED_ZB),y
    iny
    sta (ED_ZB),y
    ldy #SB_ROTOR
    sta (ED_ZB),y
    lda #$FF
    ldy #SB_FREE
    sta (ED_ZB),y
    iny
    sta (ED_ZB),y
    ldy #SB_MSLOT
    sta (ED_ZB),y
    ldy #SB_RECENT
    sta (ED_ZB),y
    iny
    sta (ED_ZB),y
    iny
    sta (ED_ZB),y
    iny
    sta (ED_ZB),y
    rts

// --- stDropFiles -- delete every working file this session made ---
stDropFiles:
    lda #'i'
    jsr stDropOne
    ldy #SB_RFN
    lda (ED_ZB),y
stDropRec:
    beq stDropClip
    sec
    sbc #1
    pha
    clc
    adc #'0'
    jsr stDropOne
    pla
    jmp stDropRec
stDropClip:
    ldy #SB_CLPCAP
    lda (ED_ZB),y
    iny
    ora (ED_ZB),y
    beq stDropRts
    lda #'c'
    jsr stDropOne
stDropRts:
    rts
stDropOne:                           // A = tag
    ldy #SB_TAG
    sta (ED_ZB),y
    jsr stMakeName
    jsr stNameArg
    jmp kReuDelete

// ------------------------------------------------------------------------
//  Working files
// ------------------------------------------------------------------------

// --- stMakeName -- SB_NAME = "ed" + task slot in hex + SB_TAG ---
stMakeName:
    ldy #SB_NAME
    lda #'e'
    sta (ED_ZB),y
    iny
    lda #'d'
    sta (ED_ZB),y
    lda #SB_NAME+2
    sta kPtr
    lda ED_ZB+1
    sta kPtr+1
    ldy #ED_TASKID
    lda (dataPtr),y
    jsr kByteToHex                   // two digits at kPtr
    ldy #SB_TAG
    lda (ED_ZB),y
    ldy #SB_NAME+4
    sta (ED_ZB),y
    lda #0
    iny
    sta (ED_ZB),y
    rts

// --- stNameArg -- kArg = the name in SB_NAME ---
stNameArg:
    lda #SB_NAME
    sta kArg
    lda ED_ZB+1
    sta kArg+1
    rts

// --- stOpenRec -- kReuOpen the name into SB_FREC; C as it returns ---
stOpenRec:
    jsr stNameArg
    lda #SB_FREC
    sta kPtr
    lda ED_ZB+1
    sta kPtr+1
    jmp kReuOpen

// --- stOpenFile -- open or create the hidden working file SB_TAG at SB_SIZE ---
//  A file of that name and size left by an earlier session in this slot is
//  reused; one of another size is replaced. Out: C=0 and kArg..kArg+2 = the
//  data's REU address; C=1 the filesystem refused it. Keeps srcPtr.
stOpenFile:
    lda srcPtr
    pha
    lda srcPtr+1
    pha
    jsr stMakeName
    jsr stOpenRec
    bcs stSofCreate
    ldy #SB_FREC                     // there already: reuse it at the same size
    lda (ED_ZB),y
    ldy #SB_SIZE
    cmp (ED_ZB),y
    bne stSofDrop
    ldy #SB_FREC+1
    lda (ED_ZB),y
    ldy #SB_SIZE+1
    cmp (ED_ZB),y
    beq stSofHave
stSofDrop:
    jsr stNameArg
    jsr kReuDelete
stSofCreate:
    jsr stNameArg
    ldy #SB_SIZE
    lda (ED_ZB),y
    sta kArg+2
    iny
    lda (ED_ZB),y
    sta kArg+3
    jsr kReuCreate
    bcs stSofFail
    jsr stOpenRec                    // kReuCreate hands back no record
    bcs stSofFail
stSofHave:
    jsr stNameArg                    // hidden: dir does not list it. Under SEI from
    sei                              //   the lookup on, the page kReuFindFile read is
    jsr kReuFindFile                 //   still in reuDirBuf; A = page, Y = the entry
    pha
    lda reuDirBuf,y
    ora #REU_FS_F_HIDDEN
    sta reuDirBuf,y
    pla
    sec
    jsr kReuDirPageDma               // the page written back
    cli
    ldy #SB_FREC+2                   // REU address = file base + FS_DATA_REU
    lda (ED_ZB),y
    clc
    adc #<FS_DATA_REU
    sta kArg
    iny
    lda (ED_ZB),y
    adc #>FS_DATA_REU
    sta kArg+1
    iny
    lda (ED_ZB),y
    adc #(FS_DATA_REU >> 16)
    sta kArg+2
    pla
    sta srcPtr+1
    pla
    sta srcPtr
    clc
    rts
stSofFail:
    pla
    sta srcPtr+1
    pla
    sta srcPtr
    sec
    rts

// --- stNewRecFile -- A = file number: create it and record its address ---
//  C=1 refused.
stNewRecFile:
    pha                              // [k]
    clc
    adc #'0'
    ldy #SB_TAG
    sta (ED_ZB),y
    lda #<REC_FILE_SIZE
    ldy #SB_SIZE
    sta (ED_ZB),y
    lda #>REC_FILE_SIZE
    iny
    sta (ED_ZB),y
    jsr stOpenFile
    pla                              // k (PLA keeps C)
    bcs stSnrRts
    pha
    sta ED_ZT
    asl
    adc ED_ZT                        // k x 3 (k <= 3: no carry)
    adc #SB_RECB
    tay
    lda kArg
    sta (ED_ZB),y
    iny
    lda kArg+1
    sta (ED_ZB),y
    iny
    lda kArg+2
    sta (ED_ZB),y
    pla
    clc
    adc #1
    ldy #SB_RFN
    sta (ED_ZB),y                    // one more file
    clc
stSnrRts:
    rts

// ------------------------------------------------------------------------
//  Transfers
// ------------------------------------------------------------------------

// --- stSaveArg / stLoadArg -- park and restore the caller's kArg block ---
stSaveArg:
    ldx #7
    ldy #SB_KARG+7
stSsaLp:
    lda kArg,x
    sta (ED_ZB),y
    dey
    dex
    bpl stSsaLp
    rts
stLoadArg:
    ldx #7
    ldy #SB_KARG+7
stSlaLp:
    lda (ED_ZB),y
    sta kArg,x
    dey
    dex
    bpl stSlaLp
    rts

// --- stDma -- A = 0: REU -> C64, A = 1: C64 -> REU ---
//  kArg..kArg+2 = the REU address, kArg+3/+4 = the length (1..$FFFF),
//  kPtr = the C64 address. A transfer that would run past the end of its
//  64 KB bank is split there, the second part starting at the next bank.
//  Clobbers A, Y, kArg, kPtr.
stDma:
    ldy #SB_DIR
    sta (ED_ZB),y
    lda #0                           // room = $10000 - address (0 = a whole bank)
    sec
    sbc kArg
    ldy #SB_DT
    sta (ED_ZB),y
    lda #0
    sbc kArg+1
    iny
    sta (ED_ZB),y
    dey
    ora (ED_ZB),y
    beq stDmaGo                      // at a bank start: a length <= $FFFF fits
    lda kArg+3                       // length - room
    sec
    ldy #SB_DT
    sbc (ED_ZB),y
    ldy #SB_DS
    sta (ED_ZB),y
    lda kArg+4
    ldy #SB_DT+1
    sbc (ED_ZB),y
    ldy #SB_DS+1
    sta (ED_ZB),y
    bcc stDmaGo                      // length < room: one transfer
    ldy #SB_DS
    ora (ED_ZB),y
    beq stDmaGo                      // length == room: one transfer
    ldy #SB_DT                       // first part: up to the bank end
    lda (ED_ZB),y
    sta kArg+3
    iny
    lda (ED_ZB),y
    sta kArg+4
    jsr stDmaGo
    lda kPtr                         // the rest from the next bank's start
    clc
    adc kArg+3
    sta kPtr
    lda kPtr+1
    adc kArg+4
    sta kPtr+1
    lda #0
    sta kArg
    sta kArg+1
    inc kArg+2
    ldy #SB_DS
    lda (ED_ZB),y
    sta kArg+3
    iny
    lda (ED_ZB),y
    sta kArg+4
stDmaGo:
    lda #0
    sta kArg+5
    ldy #SB_DIR
    lda (ED_ZB),y
    bne stDmaUp
    jmp kReuToC64
stDmaUp:
    jmp kReuFromC64

// ------------------------------------------------------------------------
//  The line index (a gap buffer)
// ------------------------------------------------------------------------

// --- stIdxAddr -- A lo / X hi = position: kArg..kArg+2 = its REU address ---
stIdxAddr:
    sta kArg
    txa
    asl kArg
    rol
    sta kArg+1                       // 2 x position (< 8192)
    ldy #SB_IDXB
    lda (ED_ZB),y
    clc
    adc kArg
    sta kArg
    iny
    lda (ED_ZB),y
    adc kArg+1
    sta kArg+1
    iny
    lda (ED_ZB),y
    adc #0
    sta kArg+2
    rts

// --- stEntPtr -- kPtr = SB_ENT; kArg+3/+4 = 2 ---
stEntPtr:
    lda #SB_ENT
    sta kPtr
    lda ED_ZB+1
    sta kPtr+1
    lda #2
    sta kArg+3
    lda #0
    sta kArg+4
    rts

// --- stIdxRead -- A lo / X hi = position: A lo / X hi = its entry ---
stIdxRead:
    jsr stIdxAddr
    jsr stEntPtr
    lda #0
    jsr stDma
    ldy #SB_ENT+1
    lda (ED_ZB),y
    tax
    dey
    lda (ED_ZB),y
    rts

// --- stIdxWrite -- A lo / X hi = position: write SB_ENT there ---
stIdxWrite:
    jsr stIdxAddr
    jsr stEntPtr
    lda #1
    jmp stDma

// --- stGapSize -- SB_GS = MAX_LINES - ED_LINES. Clobbers A, Y ---
stGapSize:
    ldy #ED_LINES
    lda #<MAX_LINES
    sec
    sbc (dataPtr),y
    ldy #SB_GS
    sta (ED_ZB),y
    ldy #ED_LINES+1
    lda #>MAX_LINES
    sbc (dataPtr),y
    ldy #SB_GS+1
    sta (ED_ZB),y
    rts

// --- stPhys -- A lo / X hi = line: A lo / X hi = its index position ---
stPhys:
    pha                              // [line lo]
    txa
    ldy #SB_GAP+1
    cmp (ED_ZB),y
    bcc stPhysLow                    // line < gap: its own position
    bne stPhysHigh
    pla
    pha
    ldy #SB_GAP
    cmp (ED_ZB),y
    bcc stPhysLow
stPhysHigh:                          // line >= gap: + the gap size
    jsr stGapSize
    pla
    ldy #SB_GS
    clc
    adc (ED_ZB),y
    pha
    txa
    ldy #SB_GS+1
    adc (ED_ZB),y
    tax
    pla
    rts
stPhysLow:
    pla
    rts

// --- stCopyEnt -- copy SB_N entries from position SB_S to position SB_T ---
//  Through SB_XFER: the whole run is read before any of it is written, so a
//  run may overlap its destination.
stCopyEnt:
    ldy #SB_S+1
    lda (ED_ZB),y
    tax
    dey
    lda (ED_ZB),y
    jsr stIdxAddr
    jsr stXferLen
    lda #0
    jsr stDma
    ldy #SB_T+1
    lda (ED_ZB),y
    tax
    dey
    lda (ED_ZB),y
    jsr stIdxAddr
    jsr stXferLen
    lda #1
    jmp stDma
stXferLen:                           // kPtr = SB_XFER, length = 2 x SB_N
    lda #<SB_XFER
    sta kPtr
    lda ED_ZB+1
    clc
    adc #>SB_XFER
    sta kPtr+1
    ldy #SB_N
    lda (ED_ZB),y
    asl
    sta kArg+3
    lda #0
    rol
    sta kArg+4
    rts

// --- stMoveGap -- move the gap to line SB_L ---
//  Gap above the target: entries [L, gap) move up by the gap size, highest
//  run first. Gap below: entries [gap, L) come down from gap + size, lowest
//  run first. Runs are at most 128 entries (one 256-byte buffer).
stMoveGap:
    jsr stGapSize
    ldy #SB_GS
    lda (ED_ZB),y
    iny
    ora (ED_ZB),y
    bne stSmgHave
    jmp stSmgSet                       // no gap (a full index): positions are lines
stSmgHave:
    ldy #SB_L+1
    lda (ED_ZB),y
    ldy #SB_GAP+1
    cmp (ED_ZB),y
    bcc stSmgDown
    bne stSmgUp
    ldy #SB_L
    lda (ED_ZB),y
    ldy #SB_GAP
    cmp (ED_ZB),y
    bcc stSmgDown
    bne stSmgUp
    rts                              // already there
stSmgDown:                             // L < gap: S walks down from the gap to L
    ldy #SB_GAP
    lda (ED_ZB),y
    ldy #SB_S
    sta (ED_ZB),y
    ldy #SB_GAP+1
    lda (ED_ZB),y
    ldy #SB_S+1
    sta (ED_ZB),y
stSmgDnLp:
    ldy #SB_S                        // d = S - L
    lda (ED_ZB),y
    ldy #SB_L
    sec
    sbc (ED_ZB),y
    tax
    ldy #SB_S+1
    lda (ED_ZB),y
    ldy #SB_L+1
    sbc (ED_ZB),y
    bne stSmgDn128
    txa
    bne stSmgDnSome
    jmp stSmgSet                       // d = 0: done
stSmgDnSome:
    cmp #129
    bcc stSmgDnN
stSmgDn128:
    lda #128
stSmgDnN:
    ldy #SB_N
    sta (ED_ZB),y
    ldy #SB_S                        // S -= n: the run's start
    lda (ED_ZB),y
    sec
    ldy #SB_N
    sbc (ED_ZB),y
    ldy #SB_S
    sta (ED_ZB),y
    iny
    lda (ED_ZB),y
    sbc #0
    sta (ED_ZB),y
    ldy #SB_S                        // T = S + gap size
    lda (ED_ZB),y
    ldy #SB_GS
    clc
    adc (ED_ZB),y
    ldy #SB_T
    sta (ED_ZB),y
    ldy #SB_S+1
    lda (ED_ZB),y
    ldy #SB_GS+1
    adc (ED_ZB),y
    ldy #SB_T+1
    sta (ED_ZB),y
    jsr stCopyEnt
    jmp stSmgDnLp
stSmgUp:                               // L > gap: U walks up from the gap to L
    ldy #SB_GAP
    lda (ED_ZB),y
    ldy #SB_U
    sta (ED_ZB),y
    ldy #SB_GAP+1
    lda (ED_ZB),y
    ldy #SB_U+1
    sta (ED_ZB),y
stSmgUpLp:
    ldy #SB_L                        // d = L - U
    lda (ED_ZB),y
    ldy #SB_U
    sec
    sbc (ED_ZB),y
    tax
    ldy #SB_L+1
    lda (ED_ZB),y
    ldy #SB_U+1
    sbc (ED_ZB),y
    bne stSmgUp128
    txa
    beq stSmgSet
    cmp #129
    bcc stSmgUpN
stSmgUp128:
    lda #128
stSmgUpN:
    ldy #SB_N
    sta (ED_ZB),y
    ldy #SB_U                        // T = U, S = U + gap size
    lda (ED_ZB),y
    ldy #SB_T
    sta (ED_ZB),y
    ldy #SB_GS
    clc
    adc (ED_ZB),y
    ldy #SB_S
    sta (ED_ZB),y
    ldy #SB_U+1
    lda (ED_ZB),y
    ldy #SB_T+1
    sta (ED_ZB),y
    ldy #SB_GS+1
    adc (ED_ZB),y
    ldy #SB_S+1
    sta (ED_ZB),y
    jsr stCopyEnt
    ldy #SB_U                        // U += n
    lda (ED_ZB),y
    clc
    ldy #SB_N
    adc (ED_ZB),y
    ldy #SB_U
    sta (ED_ZB),y
    iny
    lda (ED_ZB),y
    adc #0
    sta (ED_ZB),y
    jmp stSmgUpLp
stSmgSet:
    ldy #SB_L
    lda (ED_ZB),y
    ldy #SB_GAP
    sta (ED_ZB),y
    ldy #SB_L+1
    lda (ED_ZB),y
    ldy #SB_GAP+1
    sta (ED_ZB),y
    rts

// ------------------------------------------------------------------------
//  The record cache
// ------------------------------------------------------------------------

// --- stSlotPtr -- X = slot: kPtr = the slot. Keeps X ---
stSlotPtr:
    lda stSlotLo,x
    sta kPtr
    lda stSlotHi,x
    clc
    adc ED_ZB+1
    sta kPtr+1
    rts

// --- stDirty -- X = slot: mark it changed. Keeps X ---
stDirty:
    txa
    clc
    adc #SB_DIRTY
    tay
    lda #1
    sta (ED_ZB),y
    rts

// --- stRecReu -- A lo / X hi = record: kArg..kArg+2 = its REU address ---
//  Record r is entry r & 1023 of file r >> 10. Clobbers A, Y, kArg..kArg+5.
stRecReu:
    sta kArg                         // r lo
    txa
    lsr
    lsr
    sta kArg+5                       // the file
    txa
    and #3
    sta kArg+1                       // r hi (r = record & 1023)
    lda kArg                         // kArg+3/+4 = r x 8
    sta kArg+3
    lda kArg+1
    sta kArg+4
    asl kArg+3
    rol kArg+4
    asl kArg+3
    rol kArg+4
    asl kArg+3
    rol kArg+4
    lda kArg                         // r += r x 8
    clc
    adc kArg+3
    sta kArg
    lda kArg+1
    adc kArg+4
    sta kArg+1
    asl kArg+3                       // r x 32
    rol kArg+4
    asl kArg+3
    rol kArg+4
    lda kArg                         // r x 41
    clc
    adc kArg+3
    sta kArg
    lda kArg+1
    adc kArg+4
    sta kArg+1
    lda kArg+5                       // + the file's address
    asl
    adc kArg+5                       // file x 3 (file <= 3: no carry)
    adc #SB_RECB
    tay
    lda (ED_ZB),y
    clc
    adc kArg
    sta kArg
    iny
    lda (ED_ZB),y
    adc kArg+1
    sta kArg+1
    iny
    lda (ED_ZB),y
    adc #0
    sta kArg+2
    rts

// --- stFind -- SB_REC in the cache? C=0 X = its slot, C=1 not cached ---
stFind:
    ldx #ST_SLOTS-1
stSfLp:
    txa
    tay                              // SB_TAGLO + slot (SB_TAGLO = 0)
    lda (ED_ZB),y
    ldy #SB_REC
    cmp (ED_ZB),y
    bne stSfNext
    txa
    clc
    adc #SB_TAGHI
    tay
    lda (ED_ZB),y
    ldy #SB_REC+1
    cmp (ED_ZB),y
    beq stSfHit
stSfNext:
    dex
    bpl stSfLp
    sec
    rts
stSfHit:
    clc
    rts

// --- stTouch -- X = slot: make it the newest of the four protected slots ---
//  An entry already in the ring moves to the front instead of repeating, so
//  the ring always holds the last four DIFFERENT slots handed out. Keeps X.
stTouch:
    ldy #SB_RECENT
stTchLp:
    txa
    cmp (ED_ZB),y
    beq stTchShift                   // Y = its own entry
    iny
    cpy #SB_RECENT+3
    bcc stTchLp                      // absent: Y = the last entry, which drops
stTchShift:
    cpy #SB_RECENT
    beq stTchPut
    dey
    lda (ED_ZB),y
    iny
    sta (ED_ZB),y
    dey
    jmp stTchShift
stTchPut:
    txa
    sta (ED_ZB),y
    rts

// --- stVictim -- X = a slot to reuse: the next one round, never a protected one ---
stVictim:
    ldy #SB_ROTOR
    lda (ED_ZB),y
stSvLp:
    clc
    adc #1
    and #ST_SLOTS-1
    tax
    ldy #SB_RECENT
stSvChk:
    txa
    cmp (ED_ZB),y
    beq stSvLp                         // protected: try the next (A = this slot)
    iny
    cpy #SB_RECENT+4
    bcc stSvChk
    txa
    ldy #SB_ROTOR
    sta (ED_ZB),y
    rts

// --- stEvict -- X = slot: write it back when it has changed. Keeps X ---
stEvict:
    txa
    clc
    adc #SB_DIRTY
    tay
    lda (ED_ZB),y
    beq stSeRts                        // clean (or empty)
    lda #0
    sta (ED_ZB),y                    // clean from now on (a dirty slot is a tagged one)
    txa
    pha                              // [slot]
    clc
    adc #SB_TAGHI
    tay
    lda (ED_ZB),y
    pha                              // [slot, tag hi]
    txa
    tay
    lda (ED_ZB),y                    // tag lo (SB_TAGLO = 0)
    tay
    pla
    tax                              // X = tag hi
    tya                              // A = tag lo
    jsr stRecReu
    pla
    tax
    pha
    jsr stSlotPtr
    lda #REC_SIZE
    sta kArg+3
    lda #0
    sta kArg+4
    lda #1
    jsr stDma
    pla
    tax
stSeRts:
    rts

// --- stGet -- SB_REC into the cache: X = its slot, kPtr = the slot ---
//  stClaim is the same for a record the caller is about to fill whole: a
//  slot is found or freed for it, but its old contents are not read.
stClaim:
    lda #1
    bne stGetSet
stGet:
    lda #0
stGetSet:
    ldy #SB_NOLOAD
    sta (ED_ZB),y
    jsr stFind
    bcc stGetHave
    jsr stVictim
    txa
    ldy #SB_MSLOT
    cmp (ED_ZB),y
    bne stGetFree
    lda #$FF
    sta (ED_ZB),y                    // the remembered line's slot is going
stGetFree:
    jsr stEvict
    ldy #SB_NOLOAD
    lda (ED_ZB),y
    bne stGetTag                     // a claim: nothing to read
    txa
    pha                              // [slot]
    ldy #SB_REC+1
    lda (ED_ZB),y
    tax
    dey
    lda (ED_ZB),y
    jsr stRecReu
    pla
    tax
    pha
    jsr stSlotPtr
    lda #REC_SIZE
    sta kArg+3
    lda #0
    sta kArg+4
    jsr stDma                        // A = 0: REU -> the slot
    pla
    tax
stGetTag:                            // tag the slot, clean
    ldy #SB_REC
    lda (ED_ZB),y
    pha
    txa
    tay
    pla
    sta (ED_ZB),y                    // tag lo
    ldy #SB_REC+1
    lda (ED_ZB),y
    pha
    txa
    clc
    adc #SB_TAGHI
    tay
    pla
    sta (ED_ZB),y                    // tag hi
    txa
    clc
    adc #SB_DIRTY
    tay
    lda #0
    sta (ED_ZB),y
stGetHave:
    jsr stTouch
    jmp stSlotPtr

// --- stAlloc -- a record for a new line: SB_REC; C=1 none left ---
//  The free list first; otherwise the next new record, creating its file
//  when it is the first record of one.
stAlloc:
    ldy #SB_FREE+1
    lda (ED_ZB),y
    cmp #$FF
    beq stSaNew
    ldy #SB_FREE                     // pop: rec = head, head = rec's bytes 1-2
    lda (ED_ZB),y
    ldy #SB_REC
    sta (ED_ZB),y
    ldy #SB_FREE+1
    lda (ED_ZB),y
    ldy #SB_REC+1
    sta (ED_ZB),y
    jsr stGet
    ldy #1
    lda (kPtr),y
    ldy #SB_FREE
    sta (ED_ZB),y
    ldy #2
    lda (kPtr),y
    ldy #SB_FREE+1
    sta (ED_ZB),y
    clc
    rts
stSaNew:
    ldy #SB_HW
    lda (ED_ZB),y
    ldy #SB_REC
    sta (ED_ZB),y
    ldy #SB_HW+1
    lda (ED_ZB),y
    ldy #SB_REC+1
    sta (ED_ZB),y
    lsr
    lsr                              // its file = hw >> 10
    ldy #SB_RFN
    cmp (ED_ZB),y
    bcc stSaHaveFile
    cmp #MAX_RFILES
    bcs stSaFail
    jsr stNewRecFile
    bcs stSaFail
stSaHaveFile:
    ldy #SB_HW
    lda (ED_ZB),y
    clc
    adc #1
    sta (ED_ZB),y
    iny
    lda (ED_ZB),y
    adc #0
    sta (ED_ZB),y
    clc
    rts
stSaFail:
    sec
    rts

// --- stFree -- push record SB_REC on the free list ---
stFree:
    jsr stClaim                      // its contents are dead: only the link is written
    ldy #SB_FREE
    lda (ED_ZB),y
    ldy #1
    sta (kPtr),y
    ldy #SB_FREE+1
    lda (ED_ZB),y
    ldy #2
    sta (kPtr),y
    jsr stDirty
    ldy #SB_REC
    lda (ED_ZB),y
    ldy #SB_FREE
    sta (ED_ZB),y
    ldy #SB_REC+1
    lda (ED_ZB),y
    ldy #SB_FREE+1
    sta (ED_ZB),y
    rts

// ------------------------------------------------------------------------
//  The record calls
// ------------------------------------------------------------------------

// --- edRecAddr / edRecRead -- A lo / X hi = line: kPtr = its record ---
//  edRecAddr is for a caller that may write the record; edRecRead for one
//  that only reads it (its slot is not marked changed). Clobbers A, X, Y.
edRecRead:
    ldy #0
    beq stErGo
edRecAddr:
    ldy #1
stErGo:
    sta ED_ZT                        // the line
    stx ED_ZT+1
    tya
    ldy #SB_RO
    sta (ED_ZB),y
    ldy #SB_MSLOT                    // the same line as last time?
    lda (ED_ZB),y
    bmi stErLookup
    ldy #SB_MLINE
    lda (ED_ZB),y
    cmp ED_ZT
    bne stErLookup
    iny
    lda (ED_ZB),y
    cmp ED_ZT+1
    bne stErLookup
    ldy #SB_MSLOT
    lda (ED_ZB),y
    tax
    jmp stErHave
stErLookup:
    jsr stSaveArg
    lda ED_ZT
    ldx ED_ZT+1
    jsr stPhys
    jsr stIdxRead                    // A lo / X hi = the record
    ldy #SB_REC
    sta (ED_ZB),y
    iny
    txa
    sta (ED_ZB),y
    jsr stGet                        // X = its slot
    txa
    pha
    jsr stLoadArg
    pla
    tax
    ldy #SB_MSLOT
    sta (ED_ZB),y
    lda ED_ZT
    ldy #SB_MLINE
    sta (ED_ZB),y
    lda ED_ZT+1
    iny
    sta (ED_ZB),y
stErHave:
    jsr stTouch
    ldy #SB_RO
    lda (ED_ZB),y
    beq stErRead
    jsr stDirty
stErRead:
    jmp stSlotPtr

// edRecCur -- kPtr = the record at the cursor line (clobbers A, X, Y)
edRecCur:
    ldy #ED_CURL+1
    lda (dataPtr),y
    tax
    dey
    lda (dataPtr),y
    jmp edRecAddr

// --- edInsLine -- A lo / X hi = line: insert a blank record there ---
//  The lines from there on move down one. C=1 refused -- MAX_LINES lines, a
//  document whose saved file would pass 65,535 bytes, or no record left --
//  and nothing changed. Clobbers A, X, Y, kPtr.
edInsLine:
    ldy #SB_L
    sta (ED_ZB),y
    iny
    txa
    sta (ED_ZB),y
    ldy #ED_LINES+1
    lda (dataPtr),y
    cmp #>MAX_LINES
    bcs stEilFail                      // MAX_LINES lines already
    lda #2
    jsr edRoom                       // a CR+NUL more
    bcs stEilFail
    jsr stSaveArg
    jsr stAlloc
    bcs stEilFailArg
    jsr stMoveGap                    // the gap to the line (N still the old count)
    ldy #SB_REC                      // index[gap] = the record
    lda (ED_ZB),y
    ldy #SB_ENT
    sta (ED_ZB),y
    ldy #SB_REC+1
    lda (ED_ZB),y
    ldy #SB_ENT+1
    sta (ED_ZB),y
    ldy #SB_GAP+1
    lda (ED_ZB),y
    tax
    dey
    lda (ED_ZB),y
    jsr stIdxWrite
    ldy #SB_GAP                      // gap++
    lda (ED_ZB),y
    clc
    adc #1
    sta (ED_ZB),y
    iny
    lda (ED_ZB),y
    adc #0
    sta (ED_ZB),y
    ldy #ED_LINES                    // ED_LINES++
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    iny
    lda (dataPtr),y
    adc #0
    sta (dataPtr),y
    jsr stClaim                      // blank the record (no read: it is zeroed whole)
    ldy #REC_SIZE-1
    lda #0
stEilBlank:
    sta (kPtr),y
    dey
    bpl stEilBlank
    jsr stDirty
    lda #$FF
    ldy #SB_MSLOT
    sta (ED_ZB),y                    // lines moved: forget the remembered line
    jsr stLoadArg
    clc
    rts
stEilFailArg:
    jsr stLoadArg
stEilFail:
    sec
    rts

// --- edDelLine -- A lo / X hi = line: delete it; the lines below move up ---
//  The only line is never deleted. Clobbers A, X, Y, kPtr.
edDelLine:
    ldy #SB_L
    sta (ED_ZB),y
    iny
    txa
    sta (ED_ZB),y
    ldy #ED_LINES+1                  // one line: nothing to do
    lda (dataPtr),y
    bne edlRange
    dey
    lda (dataPtr),y
    cmp #2
    bcs edlRange
    rts
edlRange:
    ldy #SB_L                        // a line past the end: nothing to do
    lda (ED_ZB),y
    ldy #ED_LINES
    cmp (dataPtr),y
    ldy #SB_L+1
    lda (ED_ZB),y
    ldy #ED_LINES+1
    sbc (dataPtr),y
    bcc edlGo
    rts
edlGo:
    jsr stSaveArg
    jsr stMoveGap                    // the gap to the line
    jsr stGapSize                    // the line's entry sits right after the gap
    ldy #SB_L
    lda (ED_ZB),y
    ldy #SB_GS
    clc
    adc (ED_ZB),y
    pha
    ldy #SB_L+1
    lda (ED_ZB),y
    ldy #SB_GS+1
    adc (ED_ZB),y
    tax
    pla
    jsr stIdxRead
    ldy #SB_REC
    sta (ED_ZB),y
    iny
    txa
    sta (ED_ZB),y
    ldy #ED_LINES                    // ED_LINES--: the gap takes the entry
    lda (dataPtr),y
    sec
    sbc #1
    sta (dataPtr),y
    iny
    lda (dataPtr),y
    sbc #0
    sta (dataPtr),y
    jsr stFree
    lda #$FF
    ldy #SB_MSLOT
    sta (ED_ZB),y
    jsr stLoadArg
    rts

// --- edRoom -- C=1 when A more bytes would take the saved file past 65,535 ---
//  ED_SIZE characters plus a CR+NUL per line bound the file. Clobbers A, X, Y.
edRoom:
    sta ED_ZT
    lda #0
    sta ED_ZT+1
    ldy #ED_SIZE
    lda (dataPtr),y
    clc
    adc ED_ZT
    sta ED_ZT
    iny
    lda (dataPtr),y
    adc ED_ZT+1
    sta ED_ZT+1
    bcs edRoomFull
    ldy #ED_LINES                    // + 2 x lines (< 8,192: no carry from rol)
    lda (dataPtr),y
    asl
    pha
    iny
    lda (dataPtr),y
    rol
    tax
    pla
    clc
    adc ED_ZT
    txa
    adc ED_ZT+1
    bcs edRoomFull
    clc
    rts
edRoomFull:
    sec
    rts

// ------------------------------------------------------------------------
//  The clipboard stream
// ------------------------------------------------------------------------

// --- stClipReserve -- SB_SIZE bytes of clipboard; C=1 the filesystem refused ---
//  The file grows in 1 KB steps (65,535 at the top) and is replaced, never
//  shrunk. Clobbers A, X, Y, kPtr.
stClipReserve:
    ldy #SB_CLPCAP                   // cap >= size: already room
    lda (ED_ZB),y
    ldy #SB_SIZE
    cmp (ED_ZB),y
    ldy #SB_CLPCAP+1
    lda (ED_ZB),y
    ldy #SB_SIZE+1
    sbc (ED_ZB),y
    bcc stScrGrow
    clc
    rts
stScrGrow:
    ldy #SB_SIZE                     // size + 1023, rounded down to 1 KB
    lda (ED_ZB),y
    clc
    adc #<1023
    lda #0
    sta (ED_ZB),y                    // lo = 0
    iny
    lda (ED_ZB),y
    adc #>1023
    bcs stScrTop
    and #$FC
    sta (ED_ZB),y
    jmp stScrOpen
stScrTop:
    lda #$FF                         // past 64 KB: the largest file there is
    sta (ED_ZB),y
    dey
    sta (ED_ZB),y
stScrOpen:
    jsr stSaveArg
    lda #'c'
    ldy #SB_TAG
    sta (ED_ZB),y
    jsr stOpenFile
    bcs stScrFail
    ldy #SB_CLPB
    lda kArg
    sta (ED_ZB),y
    iny
    lda kArg+1
    sta (ED_ZB),y
    iny
    lda kArg+2
    sta (ED_ZB),y
    ldy #SB_SIZE
    lda (ED_ZB),y
    ldy #SB_CLPCAP
    sta (ED_ZB),y
    ldy #SB_SIZE+1
    lda (ED_ZB),y
    ldy #SB_CLPCAP+1
    sta (ED_ZB),y
    jsr stLoadArg
    clc
    rts
stScrFail:
    jsr stLoadArg
    sec
    rts

// --- stClipAddr -- kArg..kArg+2 = the clipboard + A lo / X hi ---
stClipAddr:
    ldy #SB_CLPB
    clc
    adc (ED_ZB),y
    sta kArg
    txa
    iny
    adc (ED_ZB),y
    sta kArg+1
    iny
    lda (ED_ZB),y
    adc #0
    sta kArg+2
    rts

// --- stClipBuf -- kPtr = SB_CLBUF ---
stClipBuf:
    lda #<SB_CLBUF
    sta kPtr
    lda ED_ZB+1
    clc
    adc #>SB_CLBUF
    sta kPtr+1
    rts

// --- stClipWStart / stClipPut / stClipWEnd -- write the clipboard from 0 ---
//  stClipPut: A = a byte. The buffer goes to the REU whenever it fills and at
//  the end. Keeps kArg and srcPtr; clobbers A, X, Y, kPtr.
stClipWStart:
    lda #0
    ldy #SB_CLWP
    sta (ED_ZB),y
    iny
    sta (ED_ZB),y
    rts
stClipPut:
    pha
    lda #<SB_CLBUF                   // ED_ZT = the buffer
    sta ED_ZT
    lda ED_ZB+1
    clc
    adc #>SB_CLBUF
    sta ED_ZT+1
    ldy #SB_CLWP
    lda (ED_ZB),y
    tay
    pla
    sta (ED_ZT),y                    // buffer[pos & 255]
    ldy #SB_CLWP
    lda (ED_ZB),y
    clc
    adc #1
    sta (ED_ZB),y
    bne stScpRts
    iny
    lda (ED_ZB),y
    adc #0
    sta (ED_ZB),y
    lda #0                           // a full buffer: 256 bytes ending here
    jmp stClipFlushN
stScpRts:
    rts
stClipWEnd:
    ldy #SB_CLWP                     // the bytes since the last flush
    lda (ED_ZB),y
    beq stScweRts                      // none
    jmp stClipFlushN
stScweRts:
    rts
// stClipFlushN -- A = bytes in the buffer (0 = 256), ending at SB_CLWP
stClipFlushN:
    pha                              // [n]
    jsr stSaveArg
    ldy #SB_CLWP                     // the block starts at (pos - 1) & ~255
    lda (ED_ZB),y
    sec
    sbc #1
    iny
    lda (ED_ZB),y
    sbc #0
    tax
    lda #0
    jsr stClipAddr
    pla                              // n
    sta kArg+3
    lda #0
    sta kArg+4
    lda kArg+3
    bne stScfGo
    inc kArg+4                       // 0 = 256
stScfGo:
    jsr stClipBuf
    lda #1
    jsr stDma
    jmp stLoadArg

// --- stClipRStart / stClipGet -- read the clipboard from 0 ---
//  stClipGet: A = the next byte; the buffer refills at each 256-byte block.
//  The caller counts what is left. Keeps kArg and srcPtr; clobbers A, X, Y, kPtr.
stClipRStart:
    lda #0
    ldy #SB_CLRP
    sta (ED_ZB),y
    iny
    sta (ED_ZB),y
    rts
stClipGet:
    ldy #SB_CLRP
    lda (ED_ZB),y
    bne stScgHave                      // inside a block: the buffer holds it
    jsr stSaveArg                    // a new block: min(256, len - pos) bytes
    ldy #SB_CLPLEN
    lda (ED_ZB),y
    ldy #SB_CLRP
    sec
    sbc (ED_ZB),y
    sta kArg+3
    ldy #SB_CLPLEN+1
    lda (ED_ZB),y
    ldy #SB_CLRP+1
    sbc (ED_ZB),y
    beq stScgShort
    lda #0                           // 256 or more left: a whole block
    sta kArg+3
    lda #1
    sta kArg+4
    jmp stScgRead
stScgShort:
    lda #0
    sta kArg+4
stScgRead:
    lda kArg+3
    pha
    lda kArg+4
    pha
    ldy #SB_CLRP+1
    lda (ED_ZB),y
    tax
    lda #0
    jsr stClipAddr
    pla
    sta kArg+4
    pla
    sta kArg+3
    jsr stClipBuf
    lda #0
    jsr stDma
    jsr stLoadArg
stScgHave:
    lda #<SB_CLBUF
    sta ED_ZT
    lda ED_ZB+1
    clc
    adc #>SB_CLBUF
    sta ED_ZT+1
    ldy #SB_CLRP
    lda (ED_ZB),y
    tay
    lda (ED_ZT),y                    // the byte
    pha
    ldy #SB_CLRP                     // pos++
    lda (ED_ZB),y
    clc
    adc #1
    sta (ED_ZB),y
    iny
    lda (ED_ZB),y
    adc #0
    sta (ED_ZB),y
    pla
    rts
