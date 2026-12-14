// ==========================================
//  pool-top.inc -- library pool placement
// ==========================================
//  Lives in the band tail (kernel.asm, after spr-install.inc) -- deliberately
//  NOT in the pool: the pool keeps all its pages available to tasks and
//  libraries alike.
//
//  Why: `allocFromPool` is first-fit from the bottom, so a library that is
//  RE-loaded (libFree -> libLoad -- what happens when a big load self-evicts the
//  shell and releases its lazy libs) would land in the lowest hole, which can
//  be BETWEEN the shell and the tail. That splits the pool permanently: the
//  free pages end up in runs too small for the next big task, `pool` still
//  reports them as free (its rows come from the tables, not the bitmap), and
//  killing tasks cannot heal it -- only a reboot can.
//
//  Fix: libraries allocate from the TOP of the pool. Task code / program RAM /
//  kMalloc keep growing up from the bottom, so an exiting task's pages always
//  rejoin one contiguous task region, and a library can never split it. Both
//  directions run the SAME exhaustive candidate walk, so the fit test is
//  byte-for-byte the same decision -- nothing is reserved for libs and no page
//  becomes unusable for tasks.


// --- dlLibCore -- dlLoadCore for a LIBRARY (highest-fit pool placement) ---
//  Input / output / contract: identical to dlLoadCore (C = result). Extra
//  guarantee: dlAllocHi is set before the load and ALWAYS cleared after, so
//  the direction can never leak into a later task load even when this one
//  fails or bails out early.
//  Clobbers: whatever dlLoadCore clobbers; dlAllocHi always returns 0.
dlLibCore:
    lda #1
    sta dlAllocHi
    jsr dlLoadCore
    php                         // preserve the result carry
    lda #0
    sta dlAllocHi
    plp
    rts

// --- allocFromPoolTop -- highest-fit entry into allocFromPool ---
//  Input:  X = pages. Output: C=0, A = startPage; C=1 if no run of `pages`
//  exists anywhere (the same decision the lowest-fit search would make).
//  Sets the direction and re-enters the shared search, so the
//  `pages > POOL_PAGES` bound check and the bit-set loop are the same code.
allocFromPoolTop:
    lda #1
    sta dlAllocHi
    jmp allocFromPool

// --- dlAllocCode -- allocate a binary's code block in the right direction ---
//  Input:  X = pages -> Output: C=0, A = startPage; C=1 = pool full.
//  dlAllocHi = 1 (a lib load) -> highest fit, and the flag is CONSUMED on
//  success so the task's own program-RAM block -- allocated later inside
//  dlLoadCore with a plain `jsr allocFromPool` -- still grows up from the
//  bottom. On failure the flag is deliberately LEFT SET: dlLoadCore's
//  evict-and-retry loop must retry with the same placement.
//  Clobbers: A, X, Y, kArg+4..+6 (allocFromPool's own clobbers -- X included).
dlAllocCode:
    lda dlAllocHi
    beq dlAcLow
    jsr allocFromPoolTop
    bcs dlAcRts                 // no room -- keep the flag for the retry
    pha                         // save startPage (pha/pla do not touch C)
    lda #0
    sta dlAllocHi               // consumed -- the next allocation is a task again
    pla
dlAcRts:
    rts
dlAcLow:
    jmp allocFromPool

// ==========================================
//  The caller's evictable pages
// ==========================================
//  Evicting a task frees its code block (or the shared reentrant block all its
//  instances run) and, through dlEvLibs -> dlLibRelease, every declared library
//  that nothing else holds (libRefCount == 1). dlSelfEvictOk asks whether that
//  would let a load fit, and the answer is a matter of PLACEMENT: the pages have to
//  join a free run as long as the whole request. So it clears them in poolBitmap,
//  probes, and sets them again -- dlSeCaller walks the ranges, both ways.

// --- dlSeCaller -- the pages evicting the caller frees, cleared or set again ---
//  Input: A = 0 to clear them in poolBitmap, else to set them back (dlSeRange).
//  The code block is here; the libraries follow in dlScLibs (dynload.inc).
//  Clobbers A, X, Y, kArg+4, kArg+6, dlLibTmp, dlLibTmp2.
dlSeCaller:
    sta dlSeMode
    lda curTask
    jsr dynFindByTaskId         // C=0 -> A = dyn slot
    bcs dlScRts                 // no entry: nothing of its own to free
    tay
    sty dlLibTmp2               // dleBitSet's slot, for dlScLibs
    lda dynTaskResidency,y
    cmp #$FF
    beq dlScOwn
    tay                         // shared reentrant code: the record's block
    ldx resStartPage,y
    lda resPageCount,y
    jmp dlScCode
dlScOwn:
    ldx dynTaskStartPage,y
    lda dynTaskPageCount,y
dlScCode:
    tay
    jsr dlSeRange               // X = start, Y = pages
    jmp dlScLibs
dlScRts:
    rts
.label poolTopEnd = *
