// ==========================================
//  fsread.asm -- dynamic library "fsread.lib" (lib 9, 3 entries)
// ==========================================
//  The READ half of the REU filesystem: open/readAt/dirEntry. Every routine
//  here only reads, so a task that never writes to the REU needs nothing else
//  (an idle shell holds 2 pages instead of the whole library's 10).
//  Entry order = call-index order: open(0), readAt(1), dirEntry(2).
//  The routines call the resident FS helpers through fixed jump-table entries
//  (kReuFindFile/kReuDmaRange/kReuDirPageDma) and read/write kernel FS state
//  (reuFs* / reuDirBuf) at fixed addresses.
//  A library cannot declare a library, so this half must never call
//  fswrite.lib: the three routines share no helper with the write paths.
//  All labels are prefixed fsx* to avoid the global namespace shared with
//  the task sources (kernel-data.inc aliases reuFs* are NOT re-declared).

.encoding "screencode_mixed"

// REU_FS_SIGNATURE now comes from src/kernel/kernel-shared.inc, imported
// globally via src/tasks/kernel-data.inc.

fsreadBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE        // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word fsreadEnd - fsreadCode // +5:  code size
    .byte 0, 0, 0                // +7:  data size, ZP base, ZP len
    .word 0                      // +10: reserved (libs consume no libMask)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte fsreadNameEnd - fsreadName    // +13: name len
fsreadName:
    .text "fsread"
fsreadNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(fsreadBinStart)

fsreadCode:
    .word fsxOpen, fsxReadAt, fsxDirEntry   // entry table (3 entries)

// ==========================================
//  fsxOpen -- kReuOpen (resolve name -> 5-byte file record)
// ==========================================
//  Input:  kArg/kArg+1 = name ptr, kPtr/kPtr+1 = 5-byte record buffer
//  Output: C=0 -- record [size lo,size hi,base lo,base mid,base hi];
//          C=1 -- code 6 not found / FS disabled
fsxOpen:
    sei
    jsr kReuFindFile            // C=0: reuFsPtr(3B)=base, reuFsRemain(2B)=size
    bcc fsxoFound
    lda #6; sta kArg+6
    sec; cli; rts
fsxoFound:
    ldy #0
    lda reuFsRemain; sta (kPtr),y     // size lo
    iny
    lda reuFsRemain+1; sta (kPtr),y   // size hi
    iny
    lda reuFsPtr; sta (kPtr),y        // base lo
    iny
    lda reuFsPtr+1; sta (kPtr),y      // base mid
    iny
    lda reuFsPtr+2; sta (kPtr),y      // base hi
    clc; cli; rts

// ==========================================
//  fsxReadAt -- kReuReadAt (read len bytes at pos, EOF-clamped)
// ==========================================
//  Input:  kArg/kArg+1 = record ptr, kArg+2/+3 = pos (16-bit),
//          kArg+6/+7 = len (16-bit), kPtr/kPtr+1 = C64 destination
//  Output: C=0 -- kArg+6/+7 = actual bytes read (0 = EOF, < len = clamped)
//          C=1 -- code 6 (FS disabled)
fsxReadAt:
    sei
    lda reuFsEnabled; cmp #REU_FS_SIGNATURE
    beq fsxraFsOk
    jmp fsxraFail
fsxraFsOk:
    lda kArg; sta srcPtr
    lda kArg+1; sta srcPtr+1
    ldy #0
    lda (srcPtr),y; sta reuFsRemain      // size lo
    iny
    lda (srcPtr),y; sta reuFsRemain+1    // size hi
    iny
    lda (srcPtr),y; sta reuFsPtr         // base lo
    iny
    lda (srcPtr),y; sta reuFsPtr+1       // base mid
    iny
    lda (srcPtr),y; sta reuFsPtr+2       // base hi

    // remaining = size - pos (16-bit)
    sec
    lda reuFsRemain; sbc kArg+2; sta reuFsFile     // rem lo
    lda reuFsRemain+1; sbc kArg+3; sta reuFsFile+1 // rem hi
    bcc fsxraEof                 // pos > size -> EOF (count 0)

    // count = min(len, remaining)
    lda kArg+7; cmp reuFsFile+1
    bcc fsxraGo                  // len hi < rem hi -> use len
    bne fsxraUseRem              // len hi > rem hi -> use rem
    lda kArg+6; cmp reuFsFile
    bcc fsxraGo                  // len lo < rem lo -> use len
fsxraUseRem:
    lda reuFsFile; sta kArg+6
    lda reuFsFile+1; sta kArg+7
fsxraGo:
    lda kArg+6; ora kArg+7
    bne fsxraDma
    clc; cli; rts                // count 0 (len was 0)
fsxraDma:
    clc
    lda reuFsPtr; adc kArg+2; sta reuFsPtr
    lda reuFsPtr+1; adc kArg+3; sta reuFsPtr+1
    lda reuFsPtr+2; adc #0; sta reuFsPtr+2
    jsr kReuDmaRange             // preserves reuFsPtr/reuFsRemain/kArg+6/7
    clc; cli; rts
fsxraEof:
    lda #0; sta kArg+6; sta kArg+7
    clc; cli; rts
fsxraFail:
    lda #6; sta kArg+6
    sec; cli; rts



// ==========================================
//  fsxDirEntry -- kReuDirEntry (read a single directory entry)
// ==========================================
//  Input:  A = entry index lo, X = entry index hi (0/1)
//          kPtr/kPtr+1 = C64 buffer for name (12 bytes: 11 chars + null)
//  Output: C=0 success (buffer filled, kArg/kArg+1 = size, kArg+2 = flags,
//                      kArg+3/kArg+4/kArg+5 = data offset lo/mid/hi --
//                      file entries; slot 0 returns nextFreeOffset there,
//                      kArg+6/kArg+7 = parent directory slot)
//                      Directory entries have REU_FS_F_DIR set, size 0 and
//                      offset 0; their parent is returned in kArg+6/+7.
//          C=1 empty/deleted slot, entry >= 512, or FS disabled
//  Clobbers: A, X, Y, kArg+2..kArg+7
//  Eight entries share a page: when reuDirPage (kernel, $404F) already names the
//  page, the buffer holds it and the DMA is skipped, so a walk of all 512 slots
//  makes 64 page transfers. The test and the reads run under one SEI.
fsxDirEntry:
    sei
    stx kArg+7                  // entry hi (0/1)
    sta kArg+6                  // entry lo

    lda reuFsEnabled; cmp #REU_FS_SIGNATURE
    beq fsxdeOk
    jmp fsxdeFail
fsxdeOk:
    // out of range (entry >= 512)? X still holds the entry hi
    cpx #2
    bcc fsxdeInRange            // hi < 2 -> 0..511
    jmp fsxdeSkip
fsxdeInRange:
    txa
    bne fsxdeNormal             // hi == 1 -> entries 256..511
    lda kArg+6
    bne fsxdeNormal             // lo != 0

    // --- Slot 0: return the allocator's nextFreeOffset (24-bit) ---
    lda #0; clc; jsr kReuDirPageDma
    lda reuDirBuf+17; sta kArg+3    // nextFreeOffset lo
    lda reuDirBuf+18; sta kArg+4    // mid
    lda reuDirBuf+19; sta kArg+5    // hi
    ldy #0
fsxdeFreeLp:
    lda fsxdeFreeStr,y; sta (kPtr),y
    beq fsxdeFreeDone
    iny
    bne fsxdeFreeLp
fsxdeFreeDone:
    lda #0; sta kArg+2          // flags = 0
    sta kArg+6; sta kArg+7      // parent = root
    clc; cli; rts

fsxdeNormal:
    // page = (entryHi << 5) | (entryLo >> 3); X still holds the hi (0 or 1)
    lda kArg+6
    lsr; lsr; lsr               // lo >> 3 (0..31)
    cpx #0
    beq fsxdePage
    ora #32                     // hi = 1: pages 32..63
fsxdePage:
    cmp reuDirPage
    beq fsxdeHavePage           // the buffer holds it already (SEI held since entry)
    clc; jsr kReuDirPageDma
fsxdeHavePage:
    // in-page offset = (entryLo & 7) << 5: the five shifts drop lo's top bits
    lda kArg+6
    asl; asl; asl; asl; asl
    tay                         // Y = offset in reuDirBuf, for every read below

    // Live entries: files have size != 0; directories have DIR set and size 0
    lda reuDirBuf,y             // flags; b7 = deleted
    bmi fsxdeSkip               // deleted -> treat as empty
    and #REU_FS_F_DIR
    bne fsxdeDirEntry
    lda reuDirBuf+20,y; ora reuDirBuf+21,y
    bne fsxdeDirEntry
fsxdeSkip:
    sec; cli; rts
fsxdeDirEntry:
    lda reuDirBuf,y             // recover flags
fsxdeHasEntry:
    // Flags, parent, size and 24-bit data offset, while Y is the offset
    sta kArg+2                  // flags
    lda reuDirBuf+22,y; sta kArg+6 // parent slot lo
    lda reuDirBuf+23,y; sta kArg+7 // parent slot hi
    lda reuDirBuf+20,y; sta kArg   // size lo
    lda reuDirBuf+21,y; sta kArg+1 // size hi
    lda reuDirBuf+17,y; sta kArg+3 // data offset lo
    lda reuDirBuf+18,y; sta kArg+4 // data offset mid
    lda reuDirBuf+19,y; sta kArg+5 // data offset hi

    // Copy name (11 bytes from offset+1, space-trimmed -> null-term).
    // Y starts at 0, under the bound, so the bound is tested after each byte.
    tya
    tax                         // X = offset; the name starts at reuDirBuf+1,x
    ldy #0
fsxdeNameLp:
    lda reuDirBuf+1,x
    cmp #$20; beq fsxdeNameDone // stop at first space
    sta (kPtr),y
    inx; iny
    cpy #11
    bne fsxdeNameLp
fsxdeNameDone:
    lda #0; sta (kPtr),y        // null-terminate
    clc; cli; rts

fsxdeFail:
    sec; cli; rts

fsxdeFreeStr:
    .text "(free)"
    .byte 0

.label fsreadEnd = *

//  A size assert, so the read half cannot silently become 3 pages: it is the
//  whole point of the split that an idle shell holds 2.
.assert "fsread.lib fits 2 pages", (fsreadEnd - fsreadCode) <= 512 ? 1 : 0, 1
