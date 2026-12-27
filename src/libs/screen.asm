// ==========================================
//  screen.asm -- dynamic library "screen.lib" (lib 11, 5 entries)
// ==========================================
//  Surface sharing and the screen calls nothing resident needs:
//      kShareScreen          call 44 -- X = target task: attach curTask to its surface
//      kTakeScreenOwnership  call 45 -- X = source task: move its surface to curTask
//      kViewScreen           call 46 -- X = task: display its surface, focus unchanged
//      kGetScrollRegion      call 47 -- -> A = top, X = bottom of curTask's region
//      kSetCursorColor       call 48 -- A = colour: curTask's cursor colour
//  Contracts are the kernel calls' own (docs/kernel.md); the routines moved here
//  from the resident kernel unchanged. They work on the kernel's per-task surface
//  tables, which src/tasks/kernel-data.inc publishes for them (asserted in main.asm).
//
//  LAZY: the shell's commands call kShareScreen at start-up and declare LIB_SCREEN;
//  the first call loads the library. Labels are prefixed scr* (one global namespace).

.encoding "screencode_mixed"

// (kernel aliases are imported globally by tools/assemble-tasks.asm)

.const SCR_CURSOR_COL_FB = $07E8    // GFX_MATRIX_BASE + GFX_CURSOR_COL: the displayed
.const SCR_CURSOR_ROW_FB = $07E9    //   surface's saved cursor, in the matrix tail

screenLibBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE         // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word screenLibEnd - screenLibCode // +5: code size
    .byte 0, 0, 0                // +7:  data size, ZP base, ZP len (libs: none)
    .word 0                      // +10: reserved (libs consume no libMask)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte screenLibNameEnd - screenLibName  // +13: name len
screenLibName:
    .text "screen"
screenLibNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(screenLibBinStart)

screenLibCode:
    .word scrShare, scrTake, scrView, scrGetRegion, scrSetCursorColor  // entry table

// --- shareScreen -- attach curTask to target X's surface ---
//  Input:  X = target task (must have a surface)
//  Output: C=1 if target has no surface
//  Clobbers: A, Y. X preserved (the target slot) -- a caller holding a
//  task index across this call keeps it.
scrShare:
    sei
    lda screenAlloc,x
    beq scrFail                 // the target has no surface
    ldy curTask
    jsr scrDropOwn              // curTask owns a surface already: free its slot
    txa; sta screenOwner,y      // curTask shares target
    jsr scrCopySurface          // X's surface fields -> Y (and screenAlloc,y = 1)
    // Seed the global cursor from the framebuffer tail if the shared
    // surface is displayed -- prevents stale cursor from the previous
    // task corrupting the first svCurSave for this sharer.
    cpx kbFocus                 // the target on the display? (ps sharing the shell)
    bne scrOk
    lda SCR_CURSOR_COL_FB; sta cursorCol
    lda SCR_CURSOR_ROW_FB; sta cursorRow
scrOk:
    clc; cli; rts

// --- takeScreenOwnership -- transfer source X's surface to curTask ---
//  Input:  X = source task (must own: screenAlloc=1, screenOwner=$FF)
//  Output: C=1 if source has no owned surface
//  Clobbers: A, Y. X preserved (the source slot)
scrTake:
    sei
    lda taskState,x
    bne scrFail                 // the source must be DEAD (its surface left behind)
    lda screenAlloc,x
    beq scrFail
    lda screenOwner,x
    cmp #$ff
    bne scrFail                 // source doesn't own -- fail
    ldy curTask
    jsr scrDropOwn              // the taker owns a surface already: free its slot
    jsr scrCopySurface          // X's surface fields -> Y (and screenAlloc,y = 1)
    lda #$ff; sta screenOwner,y
    lda #0; sta screenAlloc,x
    sta screenOwner,x
    sta screenKind,x
    sta taskGfxReuLo,x
    sta taskGfxReuHi,x
    sta taskGfxReuBank,x
    beq scrOk                   // always (A = 0)
scrFail:
    sec; cli; rts

// --- scrDropOwn -- free task Y's surface slot if Y owns one ---
//  X and Y preserved; A clobbered.
scrDropOwn:
    lda screenAlloc,y; beq scrDoRts
    lda screenOwner,y; cmp #$ff; bne scrDoRts
    tya; pha                    // save Y (the owner)
    txa; pha                    // save X
    tya; tax                    // X = owner
    jsr surfFreeSlot
    pla; tax                    // restore X
    pla; tay                    // restore Y
scrDoRts:
    rts

// --- scrCopySurface -- copy task X's surface fields to task Y ---
//  Marks Y as having a surface, copies the REU slot, mode, colours and scroll
//  region, and clears Y's char-shadow flag (the surface changed under it, so the
//  shadow is stale). A clobbered.
scrCopySurface:
    lda #1; sta screenAlloc,y
    lda taskGfxReuLo,x; sta taskGfxReuLo,y
    lda taskGfxReuHi,x; sta taskGfxReuHi,y
    lda taskGfxReuBank,x; sta taskGfxReuBank,y
    lda screenKind,x; sta screenKind,y
    lda taskGfxBorder,x; sta taskGfxBorder,y
    lda taskGfxBg0,x; sta taskGfxBg0,y
    lda taskGfxBg1,x; sta taskGfxBg1,y
    lda taskGfxBg2,x; sta taskGfxBg2,y
    lda taskTextColor,x; sta taskTextColor,y
    lda taskCursorColor,x; sta taskCursorColor,y
    lda taskScrollTop,x; sta taskScrollTop,y
    lda taskScrollBottom,x; sta taskScrollBottom,y
    lda #0; sta taskShadowFlag,y
    rts

// --- viewScreen -- switch VIC display to X's surface (kbFocus unchanged) ---
//  Input: X = task index (preserved)
scrView:
    lda kbFocus; sta kArg       // fromTask = current focus
    txa; pha                    // save toTask
    jsr doGfxSwitch             // unified surface switch
    pla; tax                    // restore X (toTask)
    clc; rts

// --- getScrollRegion -- kGetScrollRegion ---
//  Output: A = top, X = bottom, C=0. Y preserved.
scrGetRegion:
    ldx curTask
    lda taskScrollTop,x
    pha
    lda taskScrollBottom,x
    tax
    pla
    clc
    rts

// --- setCursorColor -- set current surface's cursor color (stored; the
//  XOR block cursor ignores it for now) ---
//  Input: A = color (0-15)
//  Clobbers: A, X (X = curTask)
scrSetCursorColor:
    ldx curTask
    sta taskCursorColor,x
    rts

.label screenLibEnd = *
.assert "screen.lib fits 1 page", ((screenLibEnd - screenLibCode) <= 256) ? 1 : 0, 1
