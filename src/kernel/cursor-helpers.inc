// ==========================================
//  cursor-helpers.inc -- load-cursor helpers
// ==========================================
//  dlInstallCursor sits after dlProbeFit in the loader band ($52CD, kernel.asm);
//  dlFindMaster, its partner, in init.inc's tail (cursor-find.inc).
//
//  WHY THESE EXIST -- `reuFsPtr` is a SHARED register: filesys.lib (~30
//  references) and gfx.lib use it as their working offset too, and anything
//  nested inside a load can clobber it. The lib-header peek in `dlPreEvict`
//  does exactly that -- it can re-find a lib and leave a stale bank byte
//  behind, after which the task's own fixup table is read one bank high.
//
//  So a load keeps its offset in its own variable (`dlFsSave`) and installs
//  it into `reuFsPtr` immediately before each DMA it issues. A nested
//  operation can still clobber `reuFsPtr`, but the clobber cannot survive to
//  the next transfer, and no caller has to save/restore anything.
//
//  The rules for new code:
//    - treat `reuFsPtr` as an argument register: set it, then call the DMA.
//    - never assume it still holds what you set once you call anything that
//      touches the filesystem (a find, a lib call, a font glyph).
//    - hold a long-lived offset in your own variable and use
//      `dlInstallCursor` (or the macro) before each use.

// --- dlInstallCursor -- reuFsPtr = the loader's cursor ---
//  Call immediately before every DMA the loader issues. Clobbers A.
dlInstallCursor:
    :FSCopy(dlFsSave, reuFsPtr)
    rts

.label cursorHelpEnd = *
