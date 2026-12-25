/*
 * platGordon.c -- grchess resident platform layer for GordonOS
 *
 * Board/menu drawing lives in two REU overlays (ovboard.c and ovmenu.c);
 * this resident half holds the 1351 mouse pointer sprite, keyboard polling
 * and the small wrappers that load the overlays.  No gfx.lib and no
 * stdio.lib are linked.
 */

#include <gos.h>
#include "types.h"
#include "globals.h"
#include "plat.h"
#include "board.h"
#include "grdefs.h"
#include "search.h"

#define MOUSE_LEFT_MASK  0x10
#define MOUSE_RIGHT_MASK 0x01

/* sprite shadow offsets (src/tasks/sprite-shadow.inc) for the pointer */
#define SPR_SHD_COLOUR   24
#define SPR_SHD_ENABLE   32
#define SPR_SHD_PRIORITY 34
#define SPR_SLOT_FILL    0
#define SPR_SLOT_OUT     1

extern unsigned char __fastcall__ grSpriteSheet (unsigned char sprite,
                                                 const unsigned char *screenName);
/* "pointer.spr" in C64 screen codes (lowercase letters are $01-$1A). */
static const unsigned char pointerName[] =
    {0x10, 0x0F, 0x09, 0x0E, 0x14, 0x05, 0x12, 0x2E, 0x13, 0x10, 0x12, 0};

/* resident globals shared with the overlays */
unsigned char grPenColor;
unsigned char grShownColor;
unsigned char grOvOp;
unsigned char grOvA;
unsigned char grOvB;
unsigned char grOvC;
unsigned char grOvRet;
unsigned char grMouseCol;
unsigned char grMouseRow;
unsigned char grMouseSeq;
unsigned char grInputMouse;
char *grOvStr;
char **grMenuItems;
char grMenuHeight;
char *grMenuScroller;
char grMenuResult;

/* Mouse state: screen pointer pixels (tip at 0..319/0..199) and its tile. */
static int mousePx;
static int mousePy;
static unsigned char mouseLastTile;
static unsigned char mousePrevButtons;
static unsigned char mouseEnabled;
static unsigned char mouseFrame;
static unsigned char spriteOk;
static unsigned char ovReady;
static int pendingClick;

static void pointerPlace (void)
{
    if (spriteOk) {
        /* VIC sprite coordinates: the 320x200 display window starts at
         * sprite x = 24, y = 50 (docs/lib-sprite.md). */
        unsigned x = (unsigned)(24 + mousePx);
        unsigned char y = (unsigned char)(50 + mousePy);
        kSpritePos (SPR_SLOT_FILL, x, y);
        kSpritePos (SPR_SLOT_OUT, x, y);
    }
}

static void pointerInit (void)
{
    kSpriteReg (SPR_SHD_COLOUR + SPR_SLOT_FILL, C_BLACK);
    kSpriteReg (SPR_SHD_COLOUR + SPR_SLOT_OUT, C_WHITE);
    kSpriteReg (SPR_SHD_PRIORITY, 0);
    if (grSpriteSheet (SPR_SLOT_FILL, pointerName))
        return;
    if (grSpriteSheet (SPR_SLOT_OUT, pointerName))
        return;
    if (kSpriteFrame (SPR_SLOT_FILL, 0))
        return;
    if (kSpriteFrame (SPR_SLOT_OUT, 1))
        return;
    kSpriteReg (SPR_SHD_ENABLE, 0x03);
    spriteOk = 1;
    pointerPlace ();
}

static const unsigned char blankGlyph[8] = {0, 0, 0, 0, 0, 0, 0, 0};

static unsigned char asciiScreen (unsigned char c)
{
    if (c >= 'a' && c <= 'z')
        return (unsigned char)(c - 0x60);
    return c;
}

void grSetPen (unsigned char color)
{
    if (color != grShownColor) {
        grShownColor = color;
        kSetTextColor (color);
    }
}

void grPutGlyph (unsigned char col, unsigned char row,
                 const unsigned char *glyph)
{
    grSetPen (grPenColor);
    kPrintGlyphAt (col, row, glyph);
}

void grPutChar (unsigned char col, unsigned char row, unsigned char ch)
{
    grSetPen (grPenColor);
    kPrintCharAt (asciiScreen (ch), col, row);
}

void grPutFixed (unsigned char col, unsigned char row, const char *s,
                 unsigned char width)
{
    unsigned char i;
    for (i = 0; i < width; ++i) {
        unsigned char ch = (s && *s) ? (unsigned char)*s++ : (unsigned char)' ';
        grPutChar ((unsigned char)(col + i), row, ch);
    }
}

void grPutText (unsigned char col, unsigned char row, const char *s)
{
    while (*s && col < SCREEN_WIDTH) {
        grPutChar (col, row, (unsigned char)*s);
        ++col;
        ++s;
    }
}

unsigned char grStrLen (const char *s)
{
    unsigned char n = 0;
    while (s[n])
        ++n;
    return n;
}

void grPutNumAt (unsigned char col, unsigned char row, unsigned char value)
{
    unsigned char digits = 0;
    while (value >= 10) {
        value -= 10;
        ++digits;
    }
    if (digits)
        grPutChar (col++, row, (unsigned char)('0' + digits));
    grPutChar (col, row, (unsigned char)('0' + value));
}

void grClearCells (unsigned char col, unsigned char row,
                   unsigned char w, unsigned char h)
{
    unsigned char x, y;
    grPenColor = C_BLACK;
    for (y = 0; y < h; ++y)
        for (x = 0; x < w; ++x)
            if (col + x < SCREEN_WIDTH && row + y < SCREEN_HEIGHT)
                grPutGlyph ((unsigned char)(col + x), (unsigned char)(row + y),
                            blankGlyph);
}

static void ovCall (unsigned char slot, unsigned char op)
{
    if (!ovReady)
        return;
    grOvOp = op;
    if (gos_ov_enter (slot) == 0) {
        ((void (*)(void))gos_ov_window) ();
        gos_ov_leave ();
    }
}


/* Search runs with a 1 KB C stack carved from the tail of the overlay window,
 * which is idle while resident search code is executing.  The overlay bytes it
 * overwrites are saved to this task's REU workspace first and restored after,
 * so the loaded overlay stays intact.  The normal 255-byte instance stack is
 * already ~224 bytes deep at Very Easy and cannot hold deeper levels. */
#define GR_OV_WIN_SIZE      2304
#define GR_ALT_STACK_SIZE   1024
#define GR_ALT_SAVE_OFFSET  2048

extern void grRunSearchOnAltStack (void);

unsigned int grAltStackTop;
unsigned int grSavedStack;
static char grSearchSide;
static char grSearchDepth;
static unsigned int grSearchBudget;
static t_searchResult *grSearchResultPtr;

void grSearchBody (void)
{
    search_Best (grSearchSide, grSearchDepth, grSearchBudget, grSearchResultPtr);
}

static void grOvTailDma (unsigned char toC64)
{
    unsigned char slot = (unsigned char)gos_sys (SYS_GETTID);
    unsigned int reuAddr = ((unsigned int)(slot & 15) << 12) + GR_ALT_SAVE_OFFSET;
    unsigned char bank = (unsigned char)(0xF8 + (slot >> 4));
    void *tail = gos_ov_window + (GR_OV_WIN_SIZE - GR_ALT_STACK_SIZE);

    if (toC64)
        kReuToC64 (tail, reuAddr, bank, GR_ALT_STACK_SIZE);
    else
        kReuFromC64 (tail, reuAddr, bank, GR_ALT_STACK_SIZE);
}

void grSearchWithAltStack (char side, char depth, unsigned int budget,
                           t_searchResult *result)
{
    grSearchSide = side;
    grSearchDepth = depth;
    grSearchBudget = budget;
    grSearchResultPtr = result;
    grAltStackTop = (unsigned int)(gos_ov_window + GR_OV_WIN_SIZE);
    grOvTailDma (0);
    grRunSearchOnAltStack ();
    grOvTailDma (1);
}

void plat_Init (void)
{
    gReturnToOS = 1;
    grShownColor = 0xFF;
    mousePx = 152;
    mousePy = 116;
    mouseLastTile = 36;
    grMouseCol = (unsigned char)(mousePx >> 3);
    grMouseRow = (unsigned char)(mousePy >> 3);
    grMouseSeq = 0;
    grInputMouse = 0;
    mousePrevButtons = 0xFF;
    pendingClick = 0;

    kDisableCursor ();
    kMouseCall (MOUSE_ENABLE, 0);
    mouseEnabled = 1;
    pointerInit ();

    if (gos_ov_init () == 0)
        ovReady = 1;
    ovCall (OV_MENU, OP_INIT);
}

void plat_UpdateScreen (void)
{
}

void plat_Shutdown (void)
{
    if (spriteOk) {
        kSpriteReg (SPR_SHD_ENABLE, 0);
        spriteOk = 0;
    }
    if (mouseEnabled) {
        kMouseCall (MOUSE_DISABLE, 0);
        mouseEnabled = 0;
    }
}

void plat_DrawSquare (char position)
{
    grOvA = (unsigned char)position;
    ovCall (OV_BOARD, OP_DRAW_SQUARE);
}

void plat_DrawBoard (char clearLog)
{
    grOvA = (unsigned char)clearLog;
    ovCall (OV_BOARD, OP_DRAW_BOARD);
}

void plat_ShowSideToGoLabel (char side)
{
    grOvA = (unsigned char)side;
    ovCall (OV_BOARD, OP_SIDE_LABEL);
}

void plat_Highlight (char position, char color, char cursor)
{
    (void)cursor;
    grOvA = (unsigned char)position;
    grOvB = (unsigned char)color;
    ovCall (OV_BOARD, OP_HIGHLIGHT);
}

void plat_ShowMessage (char *str, char color)
{
    grOvStr = str;
    grOvA = (unsigned char)color;
    ovCall (OV_BOARD, OP_SHOW_MSG);
}

void plat_ClearMessage (void)
{
    ovCall (OV_BOARD, OP_CLEAR_MSG);
}

void plat_AddToLogWin (void)
{
    ovCall (OV_BOARD, OP_ADD_LOG);
}

void plat_AddToLogWinTop (void)
{
    ovCall (OV_BOARD, OP_ADD_LOG);
}

char plat_Menu (char **menuItems, char height, char *scroller)
{
    grMenuItems = menuItems;
    grMenuHeight = height;
    grMenuScroller = scroller;
    grMenuResult = 0;
    ovCall (OV_MENU, OP_MENU);
    return grMenuResult;
}

/* board.c lives in overlay 2; these wrappers keep the resident callers off it. */
void board_Init (void)
{
    ovCall (OV_BOARDMOD, OP_BOARD_INIT);
}

void board_SyncDisplay (void)
{
    ovCall (OV_BOARDMOD, OP_BOARD_SYNC);
}

char board_AttackersOf (char tile, char side, char *tiles)
{
    grOvA = (unsigned char)tile;
    grOvB = (unsigned char)side;
    grOvStr = tiles;
    ovCall (OV_BOARDMOD, OP_BOARD_ATTACK);
    return (char)grOvRet;
}

void board_LegalMovesFrom (char tile)
{
    grOvA = (unsigned char)tile;
    ovCall (OV_BOARDMOD, OP_BOARD_LEGAL);
}

char board_IsPromotion (char fromTile, char toTile)
{
    grOvA = (unsigned char)fromTile;
    grOvB = (unsigned char)toTile;
    ovCall (OV_BOARDMOD, OP_BOARD_PROMO);
    return (char)grOvRet;
}

char board_FindMove (char fromTile, char toTile, char promote, t_engMove *move)
{
    grOvA = (unsigned char)fromTile;
    grOvB = (unsigned char)toTile;
    grOvC = (unsigned char)promote;
    grOvStr = (char *)move;
    ovCall (OV_BOARDMOD, OP_BOARD_FIND);
    return (char)grOvRet;
}

char board_ApplyMove (const t_engMove *move, char side)
{
    grOvB = (unsigned char)side;
    grOvStr = (char *)move;
    ovCall (OV_BOARDMOD, OP_BOARD_APPLY);
    return (char)grOvRet;
}

char board_findInList (char *list, char numElements, char number)
{
    grOvStr = list;
    grOvA = (unsigned char)numElements;
    grOvB = (unsigned char)number;
    ovCall (OV_BOARDMOD, OP_BOARD_INLIST);
    return (char)grOvRet;
}

/* ----------------------------------------------------------------------- */
/* Input: keyboard and 1351 mouse                                           */
/* ----------------------------------------------------------------------- */

static int mapKey (unsigned char k)
{
    if (k >= 0x01 && k <= 0x1A)
        k = (unsigned char)('A' + k - 1);
    else if (k >= 0x41 && k <= 0x5A)
        k = (unsigned char)('A' + k - 0x41);

    switch (k) {
        case 0x81: return INPUT_SELECT;        /* RETURN */
        case 0x83: return INPUT_BACKUP;        /* RUN/STOP */
        case 0x84: return INPUT_DOWN;
        case 0x85: return INPUT_UP;
        case 0x86: return INPUT_RIGHT;
        case 0x87: return INPUT_LEFT;
        case 'A': return INPUT_TOGGLE_A;
        case 'B': return INPUT_TOGGLE_B;
        case 'D': return INPUT_TOGGLE_D;
        case 'M': return INPUT_MENU;
        case 'R': return INPUT_REDO;
        case 'U': return INPUT_UNDO;
    }
    return 0;
}

static int readMouse (unsigned char force)
{
    unsigned char frame = *GOS_FRAME_COUNT;
    gos_mouse m;
    int b;
    unsigned char buttons, pressed;
    int mask = 0;

    if (!mouseEnabled || (!force && frame == mouseFrame))
        return 0;
    mouseFrame = frame;

    b = kMouseCall (MOUSE_READ, &m);
    if (b < 0)
        return 0;
    buttons = (unsigned char)b;

    if (m.dx || m.dy) {
        int nx = mousePx + (signed char)m.dx;
        int ny = mousePy - (signed char)m.dy;
        unsigned char tile = 0xFF;

        if (nx < 0)
            nx = 0;
        if (nx > 296)
            nx = 296;
        if (ny < 0)
            ny = 0;
        if (ny > 178)
            ny = 178;
        mousePx = nx;
        mousePy = ny;
        grMouseCol = (unsigned char)(nx >> 3);
        grMouseRow = (unsigned char)(ny >> 3);
        ++grMouseSeq;
        if (nx >= 8 && nx < 264 && ny >= 8 && ny < 200) {
            unsigned char tx = (unsigned char)((nx - 8) >> 5);
            unsigned char rem = (unsigned char)(ny - 8);
            unsigned char ty = 0;
            while (rem >= 24) {
                rem -= 24;
                ++ty;
            }
            if (tx < 8 && ty < 8)
                tile = (unsigned char)(ty * 8 + tx);
        }
        if (tile != 0xFF && tile != mouseLastTile) {
            mouseLastTile = tile;
            gGotoTile = tile;
            mask |= INPUT_MOTION;
        }
        pointerPlace ();
    }

    pressed = (unsigned char)((unsigned char)~buttons & mousePrevButtons);
    mousePrevButtons = buttons;
    if (pressed & MOUSE_LEFT_MASK)
        mask |= INPUT_SELECT;
    if (pressed & MOUSE_RIGHT_MASK)
        mask |= INPUT_BACKUP;
    return mask;
}

int plat_ReadKeys (char blocking)
{
    int mask = 0;
    unsigned char k;

    for (;;) {
        mask = 0;
        grInputMouse = 0;
        k = kScanKeyboard ();
        if (k != 0xFF)
            mask |= mapKey (k);
        if (!mask) {
            mask |= readMouse ((unsigned char)blocking);
            if (mask)
                grInputMouse = 1;
        }

        if (pendingClick) {
            if (!(mask & INPUT_MOTION)) {
                mask |= pendingClick;
                pendingClick = 0;
            }
        }
        if ((mask & INPUT_MOTION) && (mask & (INPUT_SELECT | INPUT_BACKUP))) {
            pendingClick = mask & (INPUT_SELECT | INPUT_BACKUP);
            mask &= ~(INPUT_SELECT | INPUT_BACKUP);
        }

        if (mask || !blocking)
            return mask;
        gos_sys (SYS_YIELD);
    }
}

char plat_GetSeed (void)
{
    return (char)(kRandom () ^ *GOS_FRAME_COUNT);
}
