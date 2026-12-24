// ==========================================
//  GordonOS -- REU Filesystem
//  Flat root-directory namespace
// ==========================================
//  Implements kReuSave, kReuLoad, kReuDelete, kReuRename,
//  kReuDirEntry, kReuFormat, and internal helpers.
//
//  Parts of the file/directory lookup and the entry format are adapted from
//  Lee Davison's 6502 ROM filesystem (reference/filesys.asm), which is free
//  for non-commercial use only. See NOTICE and docs/LICENSE.md.

// --- reuDetectSize -- refuse an REU smaller than 16 MB, then set up the FS ---
//  Called once, from init. On a 16 MB REU it falls into reuFsInitBoot below (so it
//  returns as that does); on a smaller one it writes "needs a 16mb reu" into the text
//  matrix at $0400 and halts.
//  The test: an REU of N banks (a power of two) ignores the bank bits above N-1, so
//  for every N up to 128 banks 255 and 127 are the same physical bank. Save the $FFF0
//  byte of both, write the complement of bank 255's to bank 255, read bank 127 back:
//  unchanged means two banks, changed means one. Bank 255's byte is then written back,
//  which on a small REU is bank 127's too, so the probe leaves every REU as it was.
//  Five one-byte transfers, through reuDirBuf (reuFsInitBoot reads page 0 over it
//  next). Every transfer is immediate, so it has finished when its trigger store
//  retires; nothing polls $DF00 (see NO STATUS POLL in scheduler.inc).
//  The message is screen codes in the text matrix because the font lives in the
//  REU filesystem: at this point in init VIC still shows the matrix at $0400 in
//  text mode with the character ROM, and kPrintString has no font to draw with.
//  reuTotalBanks keeps its assembled 256, which reuFsInitBoot's constants are for.
//  Clobbers: A, X, Y (and what reuFsInitBoot clobbers)
//  rdsSmall is also init's refusal when there is no REU at all (noReu jumps here):
//  it needs nothing from the REU and touches only X, A and $0400.
.encoding "screencode_mixed"
rdsSmall:
    ldx #RDS_MSG_LEN - 1
rdsShow:
    lda rdsMsg,x
    sta $0400,x
    dex
    bpl rdsShow
rdsHalt:
    bmi rdsHalt                 // N = 1 from the dex: stays here
rdsMsg:
    .text "needs a 16mb reu"
.label RDS_MSG_LEN = * - rdsMsg

// rdsWrite: A = the byte, X = bank. rdsRead: X = bank; returns A = the byte.
// Both transfer one byte between reuDirBuf and X:$FFF0, and return X = $FF,
// which is bank 255: the callers below rely on it.
rdsWrite:
    sta reuDirBuf
    ldy #REU_EXEC | REU_CMD_C64_TO_REU
    .byte $2c                   // bit abs: skips the ldy below
rdsRead:
    ldy #REU_EXEC | REU_CMD_REU_TO_C64
    stx rdsTbl + 4              // the bank, $DF06
    ldx #8
rdsRegs:
    lda rdsTbl,x                // $DF02-$DF0A: C64 address, REU address, length,
    sta $df02,x                 // IRQ mask (off) and address control (both increment)
    dex
    bpl rdsRegs
    sty $df01                   // go
    lda reuDirBuf
    rts
rdsTbl:
    .byte <REU_DIR_BUF, >REU_DIR_BUF, $f0, $ff, 0, 1, 0, 0, REU_CTRL_INC

reuDetectSize:
    ldx #127
    jsr rdsRead
    pha                         // bank 127's byte
    jsr rdsRead                 // X = $FF: bank 255
    pha                         // bank 255's byte
    eor #$ff
    jsr rdsWrite                // bank 255 := its complement
    ldx #127
    jsr rdsRead
    sta reuDirBuf + 1           // bank 127 now
    pla
    jsr rdsWrite                // bank 255 := its own byte again
    pla
    eor reuDirBuf + 1           // bank 127 moved with bank 255: one bank
    bne rdsSmall
    // falls into reuFsInitBoot
.assert "reuDetectSize: the size check fills the 100 B it was given", * - rdsSmall, 100

// --- reuFsInitBoot -- compute FS directory base, data base, capacity ---
//  Sets reuFsDirBase*, reuFsDataBase*, reuFsCapacity*, reuFsEnabled.
//  Clobbers: A
//  The capacity is a constant: reuDetectSize above refuses any REU under 256 banks
//  and reuTotalBanks is its assembled 256 (main.asm), so the data region runs from
//  bank 5 $D000 to the end of bank 247 -- $3000 in bank 5 and 242 full banks
//  (6..247). Banks 248-249 are the per-task REU workspace (REU_WS_BASE), bank 250
//  the IPC buffer and bank 251 grpaint's undo ring.
//  tools/build-reu.ps1's $cap computes the same figure for the host image, and the
//  two MUST agree (docs/memory-map.md).
//  WARNING: A ROUTINE THAT SETS reuTotalBanks, OR LETS AN REU UNDER 16 MB BOOT, MUST
//  BRING BACK THE CAPACITY CALCULATION: these constants hold for 256 banks only.
.const RIF_CAP_BANKS = 247 - REU_FS_BANK    // full banks after bank 5: 6..247
.assert "reuFsInitBoot: 242 full data banks (banks 6..247)", RIF_CAP_BANKS, 242
reuFsInitBoot:
    lda #<REU_FS_OFFSET
    sta reuFsDirBaseLo
    lda #>REU_FS_OFFSET
    sta reuFsDirBaseHi
    lda #REU_FS_BANK
    sta reuFsDirBaseBank
    sta reuFsDataBaseBank       // data base = dir base + the directory, same bank
    lda #<(REU_FS_OFFSET + REU_DIR_TOTAL_SIZE)
    sta reuFsDataBaseLo
    lda #>(REU_FS_OFFSET + REU_DIR_TOTAL_SIZE)
    sta reuFsDataBaseHi
    lda #<REU_FS_BANK5_CAP
    sta reuFsCapacityLo
    lda #>REU_FS_BANK5_CAP
    sta reuFsCapacityHi
    lda #RIF_CAP_BANKS
    sta reuFsCapacity2

    // --- DMA directory page 0 -> reuDirBuf ---
    lda #0
    clc                         // C=0 -> REU->C64 (read)
    jsr reuDirPageDma

    // The signature at slot 0, byte 1 turns the FS on. Without it (first boot) the
    // FS stays off: boot does NOT auto-format, the user types 'format' at the shell.
    // The boot-computed capacity above is authoritative over the directory's copy.
    lda reuDirBuf+1
    cmp #REU_FS_SIGNATURE
    beq rifOn                   // A = REU_FS_SIGNATURE: the value to store
    lda #0
rifOn:
    sta reuFsEnabled
    rts

// ==========================================
//  kReuLoad -- load named block from REU to C64
// ==========================================
//  Input:  kPtr/kPtr+1 = C64 destination
//          kArg/kArg+1 = name pointer (null-term screen codes)
//  Output: C=0 success (kArg+2/kArg+3 = size)
//          C=1 not found or FS disabled
// ==========================================
//  reuFindFile -- locate a file, return FS offset + size (no DMA)
// ==========================================
//  Input:  kArg/kArg+1 = name pointer (null-term screen codes)
//  Output: C=0 found -- reuFsPtr/reuFsPtr+1 = FS offset,
//                      reuFsRemain/reuFsRemain+1 = size,
//                      A = page, X = entry index, Y = the entry's
//                      offset in the page (X x 32), with the page still in
//                      reuDirBuf (a caller under SEI can change the entry there
//                      and write the page back with kReuDirPageDma)
//                      (entry location -- kReuRename captures these)
//          C=1 not found or FS disabled
//  Clobbers: A, X, Y, reuFsFlags, reuFsName and srcPtr (reuCmpName compares through it)
//  NOTE: preserves the caller's interrupt flag (php/sei ... plp). The
//  loader calls this SEI'd with no alive task to run the scheduler;
//  a hard CLI here would let a pending 60 Hz IRQ warm-reboot mid-restore.
reuFindFile:
    php
    sei
    lda reuFsEnabled; cmp #REU_FS_SIGNATURE
    beq rffFsOk
    plp; sec; rts
rffFsOk:
    // Save name pointer to reuFsName (ZP-safe via reuCmpName which uses srcPtr)
    lda kArg; sta reuFsName
    lda kArg+1; sta reuFsName+1
    // Scan all 64 pages (512 entries)
    lda #0; sta reuFsFlags
rffPageLoop:
    lda reuFsFlags; cmp #64
    bcc rffDoPage
    plp; sec; rts               // not found
rffDoPage:
    lda reuFsFlags; clc; jsr reuDirPageDma
    lda #0; sta kArg+6          // entry index (0..7)
rffEntryLoop:
    lda kArg+6; cmp #8; bcs rffPageNext
    lda kArg+6; asl; asl; asl; asl; asl; tay   // entry * 32
    // Check not empty and not deleted (size field +20/+21)
    lda reuDirBuf+20,y; bne rffChkDel
    lda reuDirBuf+21,y; beq rffEntryNext
rffChkDel:
    lda reuDirBuf,y; and #$80; bne rffEntryNext
    // Compare name (name field at +1..+16, 11-char compare)
    tya; clc; adc #1; tay
    jsr reuCmpName
    bne rffEntryNext
    // found -- save offset (3 bytes) and size (2 bytes)
    lda kArg+6; asl; asl; asl; asl; asl; tay
    lda reuDirBuf+17,y; sta reuFsPtr
    lda reuDirBuf+18,y; sta reuFsPtr+1
    lda reuDirBuf+19,y; sta reuFsPtr+2
    lda reuDirBuf+20,y; sta reuFsRemain
    lda reuDirBuf+21,y; sta reuFsRemain+1
    lda reuFsFlags               // page (A) -- kReuRename output
    ldx kArg+6                   // entry index (X) -- kReuRename output
    plp; clc; rts
rffEntryNext:
    inc kArg+6; jmp rffEntryLoop
rffPageNext:
    inc reuFsFlags; jmp rffPageLoop

// ==========================================
//  reuDmaRange -- DMA a byte range of the FS data area to C64
// ==========================================
//  Input:  reuFsPtr/reuFsPtr+1/reuFsPtr+2 = FS offset (24-bit, 0-based)
//          kArg+6/kArg+7       = length
//          kPtr/kPtr+1         = C64 destination
//  Output: kPtr restored; reuFsPtr (3B) / reuFsRemain / kArg+6/+7
//          unchanged. Multi-bank (banks 5..251) handled by a chunked loop.
//  Clobbers: A, Y, kArg..kArg+5, reuFsFile, reuFsLen, reuFsFlags
reuDmaRange:
    php                         // save caller's I flag (loader runs SEI'd)
    sei
    lda kPtr; pha                  // save dest lo
    lda kPtr+1; pha                // save dest hi
    // Absolute position = data base (bank 5 $D000) + offset:
    //   addr = (O + $5D000) & $FFFF;  bank = (O + $5D000) >> 16
    :FSToReuAddr(reuFsPtr, reuFsFile, reuFsFile+1, reuFsFlags)
    lda kArg+6
    sta reuFsLen                // remaining lo
    lda kArg+7
    sta reuFsLen+1              // remaining hi

rdrLoop:
    lda reuFsLen
    ora reuFsLen+1
    bne rdrGo
    jmp rdrDone                 // remaining == 0
rdrGo:
    // addr == 0 -> single DMA of the whole remainder, done
    lda reuFsFile
    ora reuFsFile+1
    bne rdrSplit
    lda reuFsLen; sta kArg+3
    lda reuFsLen+1; sta kArg+4
    jsr rdrDma
    jmp rdrDone
rdrSplit:
    // chunk = $10000 - addr (fills to the end of this bank)
    sec
    lda #0
    sbc reuFsFile               // chunk lo
    sta kArg+3
    lda #0
    sbc reuFsFile+1             // chunk hi
    sta kArg+4
    // if remaining < chunk -> DMA the remainder and stop
    lda reuFsLen+1
    cmp kArg+4
    bcc rdrLast
    bne rdrFull
    lda reuFsLen
    cmp kArg+3
    bcc rdrLast
rdrFull:
    // remaining >= chunk: DMA chunk bytes at addr/bank
    jsr rdrDma
    // advance the C64 destination by the chunk length (kArg+3/+4)
    lda kPtr
    clc
    adc kArg+3
    sta kPtr
    lda kPtr+1
    adc kArg+4
    sta kPtr+1
    // remaining -= chunk
    sec
    lda reuFsLen
    sbc kArg+3
    sta reuFsLen
    lda reuFsLen+1
    sbc kArg+4
    sta reuFsLen+1
    // advance to next bank: addr = 0, bank++
    lda #0; sta reuFsFile; sta reuFsFile+1
    inc reuFsFlags
    jmp rdrLoop
rdrLast:
    // remaining < chunk: DMA the remainder at addr/bank, done
    lda reuFsLen; sta kArg+3
    lda reuFsLen+1; sta kArg+4
    jsr rdrDma
rdrDone:
    // Restore C64 dest from stack
    pla; sta kPtr+1
    pla; sta kPtr
    plp                         // restore caller's I flag
    rts

// --- rdrDma -- set the DMA block from the current position, then run it ---
//  In:  reuFsFile/reuFsFile+1 = offset within the bank, reuFsFlags = bank,
//       kArg+3/kArg+4 = length (the caller has already chosen it)
//  Tail-jumps into kReuToC64, so its rts returns to reuDmaRange's caller.
//  Clobbers: A
rdrDma:
    lda reuFsFile; sta kArg
    lda reuFsFile+1; sta kArg+1
    lda reuFsFlags; sta kArg+2
    lda #0; sta kArg+5
    jmp kReuToC64

// ==========================================
//  reuLoad -- load a whole file to C64 (used by `load` command)
// ==========================================
//  Input:  kPtr/kPtr+1 = C64 destination
//          kArg/kArg+1 = name pointer (null-term screen codes)
//  Output: C=0 success (kArg+2/kArg+3 = size)
//          C=1 not found or FS disabled
reuLoad:
    jsr reuFindFile
    bcc rlGo
    sec
    rts
rlGo:
    lda reuFsRemain; sta kArg+6
    lda reuFsRemain+1; sta kArg+7
    jsr reuDmaRange
    lda kArg+6; sta kArg+2      // return size
    lda kArg+7; sta kArg+3
    clc
    rts

// ==========================================
//  reuLoadAtomic -- atomic kReuLoad wrapper
// ==========================================
//  kReuLoad jumps here; runs the find->dma sequence with interrupts
//  disabled so a concurrent FS user cannot clobber reuFsPtr/reuFsRemain
//  between the two helpers (concurrency section 10.2). Preserves the caller's I
//  flag and the C result: callerSR on stack, SEI, jsr reuLoad, capture
//  result C in A bit0, restore callerSR via plp, move C back with lsr.
reuLoadAtomic:
    php                         // caller SR (I flag) on stack
    sei
    jsr reuLoad                 // returns C=0/1 with I still set
    php                         // result SR (C in bit0) on stack
    pla                         // A = result SR
    plp                         // restore caller's SR (I; C discarded)
    lsr                         // C = A bit0 = result carry
    rts
.label reuFsCodeEnd = *

// ==========================================
//  clearSlotWorkspace -- zero the REU workspace a recycled slot would hand down
// ==========================================
//  The workspace is per SLOT (REU_WS_BASE + slot x REU_WS_SIZE) and only ever
//  written by the task that owns it, so it OUTLIVES that task. Without this,
//  a task spawned into a used slot starts with the previous occupant's bytes --
//  the same per-slot-stale shape the ZP shadow and the kArg shadow have, and the
//  same answer: zeros are the only value that is not another task's data.
//
//  This is the one per-slot REU block that is not tiny -- 4KB per spawn -- so it
//  is the most expensive clear on the path. It is still one DMA fill: kReuFillReu
//  reads a fixed C64 address and writes the REU, so there is no loop here.
//
//  Sits in this file's own tail run because the FS code ends here and spawnCore
//  begins at $1796; anything longer needs a different run.
//
//  Called from scSetAlive (syscall.inc) with X = the new task's slot, after the
//  sprite state's clear. Runs SEI'd, as the whole spawn path does.
//  Clobbers: A, kArg..kArg+5 (kReuFillReu stages its fill byte at kArg+5).
//  X is preserved, so the caller's slot is still live.
clearSlotWorkspace:
    lda #0
    sta kArg                    // REU addr lo: REU_WS_BASE is page-aligned
    sta kArg+3                  // length lo: REU_WS_SIZE's low byte is 0
    txa
    asl
    asl
    asl
    asl                         // slot x 16 IS the hi byte of slot x REU_WS_SIZE
    sta kArg+1
    lda #REU_WS_BANK
    adc #0                      // the shift's carry: slots past 15 are in the next bank
    sta kArg+2
    lda #>REU_WS_SIZE
    sta kArg+4                  // length hi
    lda #0                      // the fill byte, as well as having set the lo lengths
    jsr kReuFillReu
    rts
.label clearSlotWorkspaceEnd = *

.assert "REU_WS_SIZE is 4KB, which the slot shift in clearSlotWorkspace assumes",
        (REU_WS_SIZE == $1000) ? 1 : 0, 1
.assert "REU_WS_BASE has no low-16 offset to lose when its bank is taken",
        (REU_WS_BASE & $FFFF) == 0 ? 1 : 0, 1
.assert "REU_WS_BANK is the bank of REU_WS_BASE, not bits 8-15 of it (which are 0)",
        REU_WS_BANK, $F8
.assert "the workspace fits the banks the FS gives up for it",
        (MAX_TASKS * REU_WS_SIZE) <= $20000 ? 1 : 0, 1
.assert "clearSlotWorkspace fits the run before spawnCore",
        (clearSlotWorkspaceEnd <= $1796) ? 1 : 0, 1
