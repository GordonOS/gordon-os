// pool.inc -- "pool" command task body (moved out of the shell so the shell stays 17 pages)
.const PLP_SUM = 0
.const PLP_DEC = 1
.const PLP_ID  = 7
.const PLP_PG  = 8
.const PLP_LEN = 9
.const PLP_M   = 10
.const PLP_RS  = 11
.const PLP_CUR = 12

.macro poolMsg(label) {
    lda #<label
    sta kPtr
    lda #>label
    sta kPtr+1
    jsr kPrintString
}

poolTaskStart:
    lda #SYS_GETTID
    jsr syscall
    tax
    lda taskParent,x
    tax
    jsr kShareScreen
    bcc poolScr
    lda #SYS_EXIT
    jsr syscall
poolScr:
    jsr kLockScreen
    jsr pcPool
    jsr kUnlockScreen
    lda #SYS_EXIT
    jsr syscall

// --- pcPool -- dynamic-loader memory pool status ---
pcPool:
    // Used/free are accumulated from the rows below (tasks, program-RAM,
    // malloc, libraries) into PLP_SUM and printed at the BOTTOM, so the
    // totals always match the listing above them.
    // The rows print in page order: one pass per pool page (PLP_CUR), each
    // running the four scans and printing only the rows that START on that
    // page. A row starts on exactly one page, so it prints -- and is counted
    // -- once; 115 passes over a few dozen table entries is nothing for a
    // command a person types.
    ldy #PLP_SUM
    lda #0
    sta (dataPtr),y
    ldy #PLP_RS
    sta (dataPtr),y
    // Header: "$base-$last, N pages" computed from POOL_BASE/POOL_LAST/POOL_PAGES
    lda #'$'; jsr kPrintChar
    lda #>POOL_BASE; jsr poolDyHex
    lda #<POOL_BASE; jsr poolDyHex
    lda #'-'; jsr kPrintChar
    lda #'$'; jsr kPrintChar
    lda #>POOL_LAST; jsr poolDyHex
    lda #<POOL_LAST; jsr poolDyHex
    lda #','; jsr kPrintChar
    lda #$20; jsr kPrintChar
    lda #POOL_PAGES
    jsr pcDecA
    :poolMsg(plS_PAGES)
    jsr kNewline
    jsr kNewline
    :poolMsg(plS_HDR)
    jsr kNewline
    :poolMsg(plS_SEP)
    jsr kNewline
    jsr kNewline
    ldy #PLP_CUR
    lda #0
    sta (dataPtr),y
pcPoolPage:
    // code regions (dyn tasks)
    ldx #0
pcPoolDynLp:
    cpx #MAX_DYN_TASKS
    bcs pcPoolDynDone
    lda dynTaskId,x
    cmp #$ff
    beq pcPoolDynNext
    lda dynTaskFlags,x
    and #DYN_FLAG_SWAPPED
    bne pcPoolDynNext           // swapped out -- no pool pages
    lda dynTaskId,x
    ldy #PLP_ID; sta (dataPtr),y
    txa
    pha                          // save dyn slot (pcRegLine clobbers X)
    lda dynTaskResidency,x
    cmp #$ff
    beq pcPoolDynSingle
    tax                          // X = residency index
    lda resStartPage,x
    ldy #PLP_PG; sta (dataPtr),y
    jsr pcPoolIsCur
    bne pcPoolDynSkip            // starts on another page: a later pass
    lda resPageCount,x
    ldy #PLP_LEN; sta (dataPtr),y
    // Shared reentrant code: count the pages once per residency record.
    // Bit = 1 << resIdx marks the record in PLP_RS; extra instances add 0.
    ldy #1
pcPoolDynBit:
    dex
    bmi pcPoolDynBitOk
    tya
    asl
    tay
    jmp pcPoolDynBit
pcPoolDynBitOk:
    tya                          // A = bit mask
    pha                          // save it across the test
    ldy #PLP_RS
    and (dataPtr),y
    bne pcPoolDynSeen            // already counted -> 0 pages
    pla                          // A = bit mask
    ldy #PLP_RS
    ora (dataPtr),y
    sta (dataPtr),y              // mark this residency counted
    jmp pcPoolDynRow
pcPoolDynSeen:
    pla                          // discard bit mask
    ldy #PLP_LEN
    lda #0
    sta (dataPtr),y              // shared pages already counted -- show 0
    jmp pcPoolDynRow
pcPoolDynSingle:
    lda dynTaskStartPage,x       // X still = dyn slot
    ldy #PLP_PG; sta (dataPtr),y
    jsr pcPoolIsCur
    bne pcPoolDynSkip            // starts on another page: a later pass
    lda dynTaskPageCount,x
    ldy #PLP_LEN; sta (dataPtr),y
pcPoolDynRow:
    ldy #PLP_M; lda #0; sta (dataPtr),y
    jsr pcPoolAdd
    jsr pcRegLine
pcPoolDynSkip:
    pla
    tax                          // restore dyn slot
pcPoolDynNext:
    inx
    jmp pcPoolDynLp              // the cpx at the top ends the loop
pcPoolDynDone:
    // program-RAM blocks (KF_MALLOC_RAM) -- one per dyn slot
    ldx #0
pcPoolRamLp:
    cpx #MAX_DYN_TASKS
    bcs pcPoolRamDone
    lda dynTaskId,x
    cmp #$ff
    beq pcPoolRamNext
    lda dynTaskRamPages,x
    beq pcPoolRamNext
    lda dynTaskRamStartPage,x
    cmp #$ff
    beq pcPoolRamNext           // swapped out -- no pool pages
    lda dynTaskId,x
    ldy #PLP_ID; sta (dataPtr),y
    lda dynTaskRamStartPage,x
    ldy #PLP_PG; sta (dataPtr),y
    jsr pcPoolIsCur
    bne pcPoolRamNext
    lda dynTaskRamPages,x
    ldy #PLP_LEN; sta (dataPtr),y
    ldy #PLP_M; lda #1; sta (dataPtr),y
    jsr pcPoolAdd
    txa
    pha                          // save dyn slot (pcRegLine clobbers X)
    jsr pcRegLine
    pla
    tax
pcPoolRamNext:
    inx
    bne pcPoolRamLp
pcPoolRamDone:
    // malloc regions
    ldx #0
pcPoolMallocLp:
    cpx #MAX_MALLOC_BLOCKS
    bcs pcPoolLibLp
    lda mallocOwner,x
    cmp #$ff
    beq pcPoolMallocNext
    lda mallocSwapped,x
    bne pcPoolMallocNext        // swapped out -- no pool pages
    lda mallocOwner,x
    ldy #PLP_ID; sta (dataPtr),y
    lda mallocStartPage,x
    ldy #PLP_PG; sta (dataPtr),y
    jsr pcPoolIsCur
    bne pcPoolMallocNext
    lda mallocPages,x
    ldy #PLP_LEN; sta (dataPtr),y
    ldy #PLP_M; lda #1; sta (dataPtr),y
    jsr pcPoolAdd
    txa
    pha                          // save malloc slot (pcRegLine clobbers X)
    jsr pcRegLine
    pla
    tax
pcPoolMallocNext:
    inx
    bne pcPoolMallocLp
    // libraries (dynamic kernel libraries)
pcPoolLibLp:
    ldx #0
pcPoolLibScan:
    cpx #MAX_LIBS
    bcs pcPoolPageNext
    lda libStartPage,x
    cmp #$ff
    beq pcPoolLibNext           // not loaded
    txa
    ldy #PLP_ID; sta (dataPtr),y   // PLP_ID = lib id
    lda libStartPage,x
    ldy #PLP_PG; sta (dataPtr),y
    jsr pcPoolIsCur
    bne pcPoolLibNext
    lda libPages,x
    ldy #PLP_LEN; sta (dataPtr),y
    ldy #PLP_M; lda #2; sta (dataPtr),y   // type 2 = lib
    jsr pcPoolAdd
    txa
    pha                          // save lib id (pcRegLib clobbers X)
    jsr pcRegLib
    pla
    tax
pcPoolLibNext:
    inx
    bne pcPoolLibScan
pcPoolPageNext:
    ldy #PLP_CUR
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y
    cmp #POOL_PAGES
    bcs pcPoolDone
    jmp pcPoolPage
pcPoolDone:
    // bottom totals -- accumulated from the rows above
    jsr kNewline
    jsr kNewline
    ldy #PLP_SUM
    lda (dataPtr),y
    jsr pcDecA
    :poolMsg(plS_USED)
    ldy #PLP_SUM
    lda (dataPtr),y
    sta kArg+6
    lda #POOL_PAGES
    sec
    sbc kArg+6
    jsr pcDecA
    :poolMsg(plS_FREE)
    jsr kNewline
    jsr kNewline
    rts

// --- pcPoolIsCur -- Z=1 when the row's start page (PLP_PG) is this pass's ---
//  PLP_CUR: the row prints in this pass. Clobbers A, Y; X is kept.
pcPoolIsCur:
    ldy #PLP_PG
    lda (dataPtr),y
    ldy #PLP_CUR
    cmp (dataPtr),y
    rts

// --- pcPoolAdd -- accumulate the row's page count (PLP_LEN) into PLP_SUM ---
//  Clobbers A, Y.
pcPoolAdd:
    ldy #PLP_LEN
    lda (dataPtr),y
    ldy #PLP_SUM
    clc
    adc (dataPtr),y
    sta (dataPtr),y
    rts

// --- pcRegLine -- print one pool region row: "pg len type   owner (id)" ---
//  PLP_PG = start page, PLP_LEN = page count, PLP_ID = owner task id,
//  PLP_M = 0 (task) / 1 (malloc). Clobbers A, X, Y, kPtr.
pcRegLine:
    ldy #PLP_PG
    lda (dataPtr),y
    jsr pcDec3Z                 // pg (zero-padded 3 -- see pcDec3Z)
    lda #$20; jsr kPrintChar
    ldy #PLP_LEN
    lda (dataPtr),y
    jsr pcDec3                  // len (right-aligned 3)
    lda #$20; jsr kPrintChar
    ldy #PLP_M
    lda (dataPtr),y
    bne pcRegMalloc
    :poolMsg(plS_TASK)             // "task   "
    jmp pcRegName
pcRegMalloc:
    :poolMsg(plS_MALLOC)           // "malloc "
pcRegName:
    ldy #PLP_ID
    lda (dataPtr),y
    tax
    jsr kGetTaskName            // kPtr = name ptr (X preserved)
    lda kPtr
    ora kPtr+1
    beq pcRegParen              // null name -- just "(id)"
    jsr kPrintString
pcRegParen:
    lda #$20; jsr kPrintChar
    lda #'('; jsr kPrintChar
    ldy #PLP_ID
    lda (dataPtr),y
    jsr pcDecA                  // id (no padding)
    lda #')'; jsr kPrintChar
    jsr kNewline
    rts

// --- pcRegLib -- print one library row: "pg len lib   <name> (ref N)" ---
//  PLP_PG/PLP_LEN/PLP_ID as usual; PLP_ID = lib id (NOT a task slot).
//  Clobbers A, X, Y, kPtr.
pcRegLib:
    ldy #PLP_PG
    lda (dataPtr),y
    jsr pcDec3Z                 // pg (zero-padded 3 -- see pcDec3Z)
    lda #$20; jsr kPrintChar
    ldy #PLP_LEN
    lda (dataPtr),y
    jsr pcDec3                  // len (right-aligned 3)
    lda #$20; jsr kPrintChar
    :poolMsg(plS_LIB)              // "lib    "
    ldy #PLP_ID
    lda (dataPtr),y
    tax                         // X = lib id
    lda libNameLo,x; sta kPtr
    lda libNameHi,x; sta kPtr+1
    ldy #PLP_PG
    lda #0
    sta (dataPtr),y             // PLP_PG = name index (pg display done)
pcRegLibName:
    ldy #PLP_PG
    lda (dataPtr),y             // index
    tay
    lda (kPtr),y                // name char
    beq pcRegLibNameDone        // null -> done
    cmp #'.'                    // '.' -> strip the ".lib" extension
    beq pcRegLibNameDone
    jsr kPrintChar              // clobbers A/X/Y/kPtr
    ldy #PLP_ID
    lda (dataPtr),y             // lib id
    tax
    lda libNameLo,x; sta kPtr   // re-point kPtr
    lda libNameHi,x; sta kPtr+1
    ldy #PLP_PG
    lda (dataPtr),y             // index
    clc; adc #1
    sta (dataPtr),y             // index++
    jmp pcRegLibName
pcRegLibNameDone:
    lda #$20; jsr kPrintChar
    lda #'('; jsr kPrintChar
    lda #'r'; jsr kPrintChar
    lda #'e'; jsr kPrintChar
    lda #'f'; jsr kPrintChar
    lda #$20; jsr kPrintChar
    ldy #PLP_ID
    lda (dataPtr),y
    tax
    lda libRefCount,x
    jsr pcDecA                  // refcount (no padding)
    lda #')'; jsr kPrintChar
    jsr kNewline
    rts

// --- pcDecA -- print A as decimal (no padding) ---
//  Clobbers A, X, Y, kPtr.
pcDecA:
    pha
    lda #PLP_DEC
    jsr plpScrPtr                  // kPtr = dataPtr + PLP_DEC
    pla
    jsr kByteToDec              // Y = length
    lda #0; sta (kPtr),y
    jsr kPrintString
    rts

// --- pcDec3Z -- print A as decimal, ZERO-padded to 3 chars (pool `pg`) ---
//  A page number is 0-108, so a space-padded 2-char field would print three
//  digits from 100 up and push the rest of the row -- and the `owner` header
//  above it -- one column to the right. A fixed-width zero-padded field keeps
//  every row and the header aligned whatever the pages are.
//  Clobbers A, X, Y, kPtr (via pcDecA).
pcDec3Z:
    cmp #100
    bcs pcDecA                  // 3 digits -- nothing to pad
    pha
    lda #'0'; jsr kPrintChar
    pla
    cmp #10
    bcs pcDecA                  // 2 digits -- one pad
    pha
    lda #'0'; jsr kPrintChar
    pla
    jmp pcDecA

// --- pcDec3 -- print A as decimal, space-padded to 3 chars ---
pcDec3:
    cmp #100
    bcs pcDec3Go
    pha
    lda #$20; jsr kPrintChar
    pla
    cmp #10
    bcs pcDec3Go
    pha
    lda #$20; jsr kPrintChar
    pla
pcDec3Go:
    jmp pcDecA


plpScrPtr:
    clc
    adc dataPtr
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    rts

poolDyHex:
    ldy #PLP_DEC
    sta (dataPtr),y
    lda #PLP_DEC
    jsr plpScrPtr
    ldy #PLP_DEC
    lda (dataPtr),y
    jsr kByteToHex
    lda #0
    ldy #2
    sta (kPtr),y
    jmp kPrintString

.encoding "screencode_mixed"
plS_PAGES:  .text " pages"; .byte 0
plS_HDR:    .text "pg  len type   owner"; .byte 0
plS_SEP:    .text "------------------------------"; .byte 0
plS_TASK:   .text "task   "; .byte 0
plS_MALLOC: .text "malloc "; .byte 0
plS_LIB:    .text "lib    "; .byte 0
plS_USED:   .text " used, "; .byte 0
plS_FREE:   .text " free"; .byte 0
