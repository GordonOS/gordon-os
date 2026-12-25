/* ovmenu.c -- grchess welcome and menu, overlay 1. */

#include <gos.h>
#include "types.h"
#include "globals.h"
#include "plat.h"
#include "grdefs.h"

void ovMenuEntry (void);

static void initScreen (void);
static char menu (char **menuItems, char *scroller);

void ovMenuEntry (void)
{
    if (grOvOp == OP_INIT)
        initScreen ();
    else if (grOvOp == OP_MENU)
        grMenuResult = menu (grMenuItems, grMenuScroller);
}


static void initScreen (void)
{
    kClearScreen ();
    kDisableCursor ();
    grPenColor = C_WHITE;
    putText (8, 8, "GordonChess");
    grPenColor = C_CYAN;
    putText (8, 10, "based on cc65 Chess");
    putText (8, 11, "by Stefan Wessels");
    grPenColor = C_YELLOW;
    putText (8, 13, "press a key or click");
    plat_ReadKeys (1);
}

static char menu (char **menuItems, char *scroller)
{
    unsigned char numItems = 0, maxLen = 0, i, len;
    unsigned char sx, selected = 1;
    unsigned char titleRow = 8, itemRow = 9, scrollRow;
    unsigned char offset = 0, lastOffset = 0xFF, lastFrame, hoverSeq;
    int keyMask;

    clearCells (4, 6, 32, 12);

    for (i = 0; menuItems[i]; ++i) {
        len = slen (menuItems[i]);
        if (len > maxLen)
            maxLen = len;
        ++numItems;
    }
    if (maxLen > 30)
        maxLen = 30;
    sx = (unsigned char)((SCREEN_WIDTH - maxLen) / 2);
    scrollRow = (unsigned char)(itemRow + numItems + 1);
    lastFrame = *GOS_FRAME_COUNT;
    hoverSeq = grMouseSeq;

    grPenColor = C_YELLOW;
    putFixed (sx, titleRow, menuItems[0], maxLen);
    for (i = 1; i < numItems; ++i) {
        grPenColor = (unsigned char)(i == selected ? C_WHITE : C_GRAY2);
        putFixed (sx, (unsigned char)(itemRow + i), menuItems[i], maxLen);
    }
    grPenColor = C_WHITE;
    putChar ((unsigned char)(sx - 1), (unsigned char)(itemRow + selected),
             (unsigned char)'>');

    for (;;) {
        keyMask = plat_ReadKeys (0);

        if (grMouseSeq != hoverSeq) {
            hoverSeq = grMouseSeq;
            if (grInputMouse)
                keyMask &= ~INPUT_MOTION;
            if (grMouseRow > itemRow && grMouseRow < itemRow + numItems) {
                unsigned char hov = (unsigned char)(grMouseRow - itemRow);
                if (hov != selected) {
                    grPenColor = C_BLACK;
                    putChar ((unsigned char)(sx - 1),
                             (unsigned char)(itemRow + selected),
                             (unsigned char)' ');
                    grPenColor = C_GRAY2;
                    putFixed (sx, (unsigned char)(itemRow + selected),
                              menuItems[selected], maxLen);
                    selected = hov;
                    grPenColor = C_WHITE;
                    putFixed (sx, (unsigned char)(itemRow + selected),
                              menuItems[selected], maxLen);
                    putChar ((unsigned char)(sx - 1),
                             (unsigned char)(itemRow + selected),
                             (unsigned char)'>');
                }
            }
        }

        if (keyMask & INPUT_MOTION) {
            grPenColor = C_BLACK;
            putChar ((unsigned char)(sx - 1), (unsigned char)(itemRow + selected),
                     (unsigned char)' ');
            grPenColor = C_GRAY2;
            putFixed (sx, (unsigned char)(itemRow + selected), menuItems[selected],
                      maxLen);
            switch (keyMask & INPUT_MOTION) {
                case INPUT_UP:
                    if (--selected == 0)
                        selected = (unsigned char)(numItems - 1);
                    break;
                case INPUT_DOWN:
                    if (++selected == numItems)
                        selected = 1;
                    break;
            }
            grPenColor = C_WHITE;
            putFixed (sx, (unsigned char)(itemRow + selected), menuItems[selected],
                      maxLen);
            putChar ((unsigned char)(sx - 1), (unsigned char)(itemRow + selected),
                     (unsigned char)'>');
        }

        keyMask &= (INPUT_SELECT | INPUT_BACKUP);
        if (keyMask)
            break;

        if ((unsigned char)(*GOS_FRAME_COUNT - lastFrame) >= 20) {
            lastFrame = *GOS_FRAME_COUNT;
            ++offset;
        }
        if (offset != lastOffset) {
            len = slen (scroller);
            for (i = 0; i < maxLen; ++i) {
                unsigned char p = len ? (unsigned char)(offset + i) : 0;
                while (len && p >= len)
                    p -= len;
                grPenColor = C_CYAN;
                putChar ((unsigned char)(sx + i), scrollRow,
                         (unsigned char)(len ? scroller[p] : ' '));
            }
            lastOffset = offset;
        }
        gos_sys (SYS_YIELD);
    }

    if (keyMask & INPUT_BACKUP)
        return 0;
    return (char)selected;
}
