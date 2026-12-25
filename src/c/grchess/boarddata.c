/*
 * boarddata.c -- resident writable state for board.c (which is overlay code).
 */

#include "types.h"

char gMoveTiles[MAX_PIECE_MOVES];
char gNumMoveTiles;
char grBoardScratch[16];
