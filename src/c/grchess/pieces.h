/*
 * pieces.h -- GordonChess piece glyphs (from cc65 Chess dataC64.h)
 *
 * The upstream 6 pieces x 2 variants x 12 cells are stored as 8-byte
 * glyphs, deduplicated: piecesIndex selects a glyph from piecesGlyphs.
 * Public domain (Unlicense); see LICENSE and UPSTREAM.md.
 */

#ifndef _PIECES_H_
#define _PIECES_H_

extern const unsigned char piecesGlyphs[];   /* 84 unique 8-byte glyphs */
extern const unsigned char piecesIndex[];    /* 144 cell -> glyph indices */

#endif /* _PIECES_H_ */
