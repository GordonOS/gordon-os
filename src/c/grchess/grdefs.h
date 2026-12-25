/* grdefs.h -- shared constants and resident globals for the grchess UI overlays. */
#ifndef GRDEFS_H
#define GRDEFS_H

#define C_BLACK      0
#define C_WHITE      1
#define C_RED        2
#define C_CYAN       3
#define C_PURPLE     4
#define C_GREEN      5
#define C_BLUE       6
#define C_YELLOW     7
#define C_GRAY1      11
#define C_GRAY2      12
#define C_LIGHTGREEN 13

#define SCREEN_WIDTH   40
#define SCREEN_HEIGHT  25
#define BOARD_CELL_W   4
#define BOARD_CELL_H   3
#define BOARD_LEFT     1
#define BOARD_TOP      1
#define LOG_LEFT       34
#define MSG_LEFT       33
#define MSG_ROW        24

#define OV_BOARD    0
#define OV_MENU     1
#define OV_BOARDMOD 2

#define OP_DRAW_BOARD  1
#define OP_DRAW_SQUARE 2
#define OP_HIGHLIGHT   3
#define OP_SIDE_LABEL  4
#define OP_SHOW_MSG    5
#define OP_CLEAR_MSG   6
#define OP_ADD_LOG     7
#define OP_MENU        8
#define OP_INIT        9

#define OP_BOARD_INIT     10
#define OP_BOARD_SYNC     11
#define OP_BOARD_ATTACK   12
#define OP_BOARD_LEGAL    13
#define OP_BOARD_PROMO    14
#define OP_BOARD_FIND     15
#define OP_BOARD_APPLY    16
#define OP_BOARD_INLIST   17

/* Resident platform globals the overlays read and write. */
extern unsigned char grPenColor;
extern unsigned char grShownColor;
extern unsigned char grOvOp;
extern unsigned char grOvA;
extern unsigned char grOvB;
extern unsigned char grOvC;
extern unsigned char grOvRet;
extern char *grOvStr;
extern char **grMenuItems;
extern char grMenuHeight;
extern char *grMenuScroller;
extern char grMenuResult;
extern unsigned char grMouseCol;
extern unsigned char grMouseRow;
extern unsigned char grMouseSeq;
extern unsigned char grInputMouse;

/* Resident cell helpers (the overlays call these instead of carrying code). */
void grSetPen (unsigned char color);
void grPutGlyph (unsigned char col, unsigned char row,
                 const unsigned char *glyph);
void grPutChar (unsigned char col, unsigned char row, unsigned char ch);
void grPutFixed (unsigned char col, unsigned char row, const char *s,
                 unsigned char width);
void grPutText (unsigned char col, unsigned char row, const char *s);
unsigned char grStrLen (const char *s);
void grPutNumAt (unsigned char col, unsigned char row, unsigned char value);
void grClearCells (unsigned char col, unsigned char row,
                   unsigned char w, unsigned char h);
#define setPen      grSetPen
#define putGlyph    grPutGlyph
#define putChar     grPutChar
#define putFixed    grPutFixed
#define putText     grPutText
#define slen        grStrLen
#define putNumAt    grPutNumAt
#define clearCells  grClearCells

#endif /* GRDEFS_H */
