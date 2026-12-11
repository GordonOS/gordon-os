// ==========================================
//  cursor-find.inc -- dlFindMaster, the loader's file find (see cursor-helpers.inc)
// ==========================================
//  In init.inc's tail, below the fine-scroll tables ($0AA0).

// --- dlFindMaster -- find a file and make it the loader's cursor ---
//  Input: kArg/kArg+1 = name. Output: C=0 found / C=1 not found.
//  reuFsPtr is left as reuFindFile set it (the file start) -- that is what a
//  header-page DMA needs immediately afterwards. Clobbers A, Y, kArg.
dlFindMaster:
    jsr reuFindFile
    bcs dlFmRts
    :FSCopy(reuFsPtr, dlFsSave)
dlFmRts:
    rts
.label cursorFindEnd = *
