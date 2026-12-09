// ==========================================
//  font-help.inc -- REU-only font helpers
// ==========================================
//  Pinned by main.asm in the $5340-$54AA loader-headroom pocket (between
//  the loader's band end at $533F and scrollScreenSlot at $54AB). The
//  font lives in the REU FS (256 glyphs x 8 bytes, screencode order);
//  bootFontResolve records its FS data-area offset in fontRecLo/Mid/Hi
//  and fontGlyph DMA's one glyph into FONT_GLYPHS on demand.
//  The seeder (tools/build-reu.ps1) bank-aligns .fnt files, but both
//  paths use reuDmaRange/reuFindFile, which are multi-bank safe anyway.

// --- bootFontResolve -- resolve gordon.fnt, store the record ---
//  Input:  bootFontName (global label, boot.inc)
//  Output: C=0 -> fontRecLo/Mid/Hi = 24-bit FS data-area offset
//          C=1 -> not found or < 2048 bytes
//  Clobbers: A, X, Y, kArg..kArg+1, reuFsPtr/reuFsRemain (kernel globals)
//  NOTE: called by the boot task before any other task exists, so the
//  3-byte record write needs no SEI (no task can blit mid-write).
bootFontResolve:
    lda #<bootFontName; sta kArg
    lda #>bootFontName; sta kArg+1
    jsr kReuFindFile            // C=0: reuFsPtr(3B) = offset, reuFsRemain = size
    bcs bootFontBad             // not found -> fail (C=1)
    lda reuFsRemain+1
    cmp #8                      // size >= 2048 (2KB font)?
    bcc bootFontBad             // too short -> fail (C=1)
    :FSCopy(reuFsPtr, fontRecLo)   // the 3-byte record -- never 2 of 3
    clc                         // success -> C=0
    rts
bootFontBad:
    sec                         // fail -> C=1
    rts

// --- fontDmaTo -- DMA the 8-byte glyph for char A to a C64 address ---
//  Input:  A = char (screencode), kPtr/kPtr+1 = C64 destination (8 bytes)
//  Output: the glyph's 8 bytes at (kPtr)
//  Clobbers: A, X, Y, $DF00-$DF0A
//  Preserves: kArg..kArg+7, kPtr, srcPtr, and the caller's I flag
//  The REU address is recomputed from FONT_REC_* on every call: setfont writes
//  the record and compact moves the data it names, so a cached address would
//  go stale. reuDma8 then does the transfer, splitting it if the source would
//  cross a bank (a font need not start on a bank boundary).
//  Atomic: php/sei wraps the address computation and the DMA -- callers that
//  run with IRQs enabled (rsDelErase) must not race another task's glyph.
fontDmaTo:
    php                         // save caller flags (incl. I)
    sei                         // make the address computation + DMA atomic
    sta fontChar                // stash the char
    lda kPtr; sta $df02         // C64 destination lo
    lda kPtr+1; sta $df03       // C64 destination hi
    lda fontChar
    lsr; lsr; lsr; lsr; lsr     // (char*8) >> 8
    tax
    lda fontChar
    asl; asl; asl               // (char*8) & $FF, C = its carry into the mid byte
    clc
    adc FONT_REC_LO
    sta $df04                   // REU addr lo
    txa
    adc FONT_REC_MID
    tax                         // O.mid, C = its carry into O.hi
    lda FONT_REC_HI
    adc #0
    tay                         // O.hi
    txa
    clc
    adc #$d0                    // $05D000 is the FS data area (FSToReuAddr)
    sta $df05                   // REU addr hi
    tya
    adc #5
    sta $df06                   // REU bank
    jsr reuDma8                 // 8 bytes, split at a bank top if it crosses one
    plp                         // restore caller flags (incl. I)
    rts

// --- fontGlyph -- DMA the 8-byte glyph for char A into FONT_GLYPHS ---
//  Input:  A = char (screencode)
//  Output: srcPtr = FONT_GLYPHS (glyph bytes)
//  Clobbers: A, Y, kPtr
//  Preserves: X, kArg..kArg+7, and the caller's flags
//  (blitCharSlot relies on X = curTask and on its matrix cell in kArg+6/+4
//  surviving, and on its own kArg+6 = length not being consumed: nothing here
//  touches kArg at all)
fontGlyph:
    php                         // save caller flags (incl. I)
    sei                         // fontChar below is not the caller's stack
    sta fontChar                // char
    txa
    pha                         // save X
    lda #<FONT_GLYPHS; sta kPtr
    lda #>FONT_GLYPHS; sta kPtr+1
    lda fontChar
    jsr fontDmaTo
    lda #<FONT_GLYPHS; sta srcPtr
    lda #>FONT_GLYPHS; sta srcPtr+1
    pla
    tax                         // restore X
    plp                         // restore caller flags (incl. I)
    rts

.label fontHelpEnd = *
