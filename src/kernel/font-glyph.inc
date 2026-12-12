// ==========================================
//  font-glyph.inc -- fontGlyph, the font helpers' one call that keeps a scratch copy
// ==========================================
//  Part of the REU font support (font-help.inc), in its own file so it can sit in
//  the run after reu-fs.inc's clearSlotWorkspace, below spawnCore ($1796).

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
.label fontGlyphEnd = *
