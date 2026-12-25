/* ovboard.c -- grchess board/log/message drawing, overlay 0. */

#include <gos.h>
#include "types.h"
#include "globals.h"
#include "undo.h"
#include "frontend.h"
#include "grdefs.h"

void ovBoardEntry (void);

static void drawSquareCells (unsigned char tile, unsigned char color,
                             unsigned char highlight);
static void drawAttackDigits (unsigned char tile);
static void drawSquare (unsigned char position);
static void drawBoard (unsigned char clearLog);
static void highlight (unsigned char position, unsigned char color);
static void showSide (unsigned char side);
static void showMessage (const char *str);
static void clearMessage (void);
static void addLogWin (void);

void ovBoardEntry (void)
{
    switch (grOvOp) {
        case OP_DRAW_BOARD:  drawBoard (grOvA); break;
        case OP_DRAW_SQUARE: drawSquare (grOvA); break;
        case OP_HIGHLIGHT:   highlight (grOvA, grOvB); break;
        case OP_SIDE_LABEL:  showSide (grOvA); break;
        case OP_SHOW_MSG:    showMessage (grOvStr); break;
        case OP_CLEAR_MSG:   clearMessage (); break;
        case OP_ADD_LOG:     addLogWin (); break;
        default: break;
    }
}

#include "pieces.c"

static void drawSquareCells (unsigned char tile, unsigned char color,
                             unsigned char highlight)
{
    unsigned char y = tile >> 3;
    unsigned char x = tile & 7;
    unsigned char blackWhite = (unsigned char)!((x & 1) ^ (y & 1));
    unsigned char piece = gChessBoard[y][x];
    unsigned char pcolor = piece & PIECE_WHITE;
    unsigned char index = 1;
    unsigned char baseIndex = 0;
    unsigned char cell = 0;
    const unsigned char *src = 0;
    unsigned char lr, lc, i;
    unsigned char buf[8];

    piece &= PIECE_DATA;
    if (piece) {
        if ((pcolor && blackWhite) || (!pcolor && !blackWhite))
            index = 0;
        baseIndex = (unsigned char)(((piece - 1) * 2 + index) * 12);
    }
    for (lr = 0; lr < BOARD_CELL_H; ++lr) {
        for (lc = 0; lc < BOARD_CELL_W; ++lc) {
            unsigned char fg = C_WHITE;
            unsigned char inv = 0;
            if (piece)
                src = &piecesGlyphs[(unsigned short)piecesIndex[baseIndex + cell] * 8];
            for (i = 0; i < 8; ++i) {
                unsigned char b = blackWhite ? 0xFF : 0x00;
                if (piece)
                    b ^= src[i];
                buf[i] = b;
            }
            ++cell;
            if (highlight && (lc == 0 || lc == BOARD_CELL_W - 1)) {
                fg = color;
                inv = (unsigned char)!blackWhite;
            }
            if (inv)
                for (i = 0; i < 8; ++i)
                    buf[i] = (unsigned char)~buf[i];
            grPenColor = fg;
            putGlyph ((unsigned char)(BOARD_LEFT + x * BOARD_CELL_W + lc),
                      (unsigned char)(BOARD_TOP + y * BOARD_CELL_H + lr), buf);
        }
    }
}

static void drawAttackDigits (unsigned char tile)
{
    unsigned char y = tile >> 3, x = tile & 7;
    unsigned char piece = gChessBoard[y][x];
    unsigned char piece_value = piece & 0x0F;
    unsigned char piece_color = (piece & PIECE_WHITE) >> 7;
    unsigned char col = (unsigned char)(BOARD_LEFT + x * BOARD_CELL_W);
    unsigned char row = (unsigned char)((y + 1) * BOARD_CELL_H);

    grPenColor = piece_color ? C_RED : C_GREEN;
    putNumAt (col, row, (unsigned char)gpAttackBoard[giAttackBoardOffset[tile][0]]);
    grPenColor = !piece_color ? C_RED : C_GREEN;
    putNumAt ((unsigned char)(col + 3), row,
              (unsigned char)gpAttackBoard[giAttackBoardOffset[tile][1]]);
    grPenColor = C_PURPLE;
    putChar (col, (unsigned char)(1 + y * BOARD_CELL_H),
             (unsigned char)('0' + piece_value));
    grPenColor = piece_color ? C_WHITE : C_GRAY1;
    putChar ((unsigned char)(col + 3), (unsigned char)(1 + y * BOARD_CELL_H),
             (unsigned char)('0' + piece_color));
}

static void drawSquare (unsigned char position)
{
    unsigned char tile = position;
    if (tile >= 64)
        return;
    drawSquareCells (tile, C_WHITE, 0);
    if (gShowAttackBoard)
        drawAttackDigits (tile);
}

static void drawBoard (unsigned char clearLog)
{
    unsigned char i;
    if (clearLog)
        clearCells (33, 0, 7, SCREEN_HEIGHT);
    for (i = 0; i < 64; ++i)
        drawSquare (i);
    for (i = 0; i < 8; ++i) {
        grPenColor = C_LIGHTGREEN;
        putChar ((unsigned char)(2 + i * BOARD_CELL_W), 0,
                 (unsigned char)('A' + i));
        putChar (0, (unsigned char)(2 + i * BOARD_CELL_H),
                 (unsigned char)('8' - i));
    }
}

static void showSide (unsigned char side)
{
    grPenColor = C_BLACK;
    putText (LOG_LEFT, 0, "      ");
    grPenColor = side ? C_WHITE : C_GRAY2;
    putText (LOG_LEFT, 0, gszSideLabel[side]);
}

static void highlight (unsigned char tile, unsigned char color)
{
    if (tile >= 64)
        return;
    drawSquareCells (tile, color, 1);
    if (gShowAttackBoard)
        drawAttackDigits (tile);
}

static void showMessage (const char *str)
{
    unsigned char i;
    clearCells (MSG_LEFT, MSG_ROW, 7, 1);
    grPenColor = C_RED;
    for (i = 0; i < 7 && str[i]; ++i)
        putChar ((unsigned char)(MSG_LEFT + i), MSG_ROW,
                 (unsigned char)str[i]);
}

static void clearMessage (void)
{
    clearCells (MSG_LEFT, MSG_ROW, 7, 1);
}

static void addLogWin (void)
{
    unsigned char y, bot = 22;
    for (y = 1; y <= bot; ++y) {
        if (undo_FindUndoLine ((char)(bot - y))) {
            frontend_FormatLogString ();
            grPenColor = gColor[0] ? C_WHITE : C_GRAY2;
            putFixed (LOG_LEFT, y, gLogStrBuffer, 6);
        } else {
            clearCells (LOG_LEFT, y, 6, 1);
        }
    }
}
