// ==========================================
//  sprite-commit.inc -- part of the sprite support (sprite.inc), in its own file
//  so it can sit in one of kernel.asm's code chains (no .pc of its own).
// ==========================================

// ==========================================
//  spriteCommit -- chain tail (kernel.asm, after dphAbiCheck)
// ==========================================
//  Called once per frame by the NMI frame service (nmi.inc), in the frame's
//  invisible lines (PAL line 300, NTSC line 13) and only when the NMI is on time,
//  after the colours. The border covers sprites, so the whole sprite register set
//  changes before the first line one can show (51) and a task's update is never
//  half-applied: every sprite setter is a plain store with no timing rule. The
//  NMI is not held off by `sei`, so the commit is exact while tasks print and
//  scroll; a frame an REU transfer held the NMI past its window is skipped, and
//  the next commits the accumulated state.
//
//  HARD RULES. This code runs in the NMI and can interrupt ANY task or kernel
//  code, including an IRQ handler and an REU transfer between its pieces:
//    * no kernel calls, no kernel ZP, no kArg/kPtr/srcPtr
//    * no REU use at all -- the commit moves no data
//    * the shadow may be mid-write: kSpritePos raises sprBusy around its three
//      stores, and the commit skips that frame; sprInstall clears sprPubMask
//      while it swaps the live state, so such a frame publishes no sprites.
//  It touches only A, X, Y, its own state block, and the VIC. The NMI handler
//  has pushed A/X/Y, and the $D010 loop needs Y to read a flag without
//  destroying it.
spriteCommit:
    lda sprBusy
    bne rcOut                   // a position half written: the next frame
    //  NOTHING TO PUBLISH. $D015 is `sprShEnable & sprPubMask` -- the display
    //  owner's sprite mask, gated on there being an owner at all. When it is 0
    //  no sprite can be visible, so every register below it is invisible state
    //  and this frame's ~560 cycles of copying buy nothing: the 16-byte shadow
    //  copy, the $D010 assembly, the eight colours, the six register pairs and
    //  the eight pointer bytes all belong to a picture that cannot be drawn.
    //  That is the state of every task that never enables a sprite.
    //  The sprite pointers and $D010 heal on the first enabled frame -- the
    //  commit rewrites all of them before the first visible line.
    lda sprShEnable
    and sprPubMask              // only the DISPLAY OWNER's sprites are published
    sta $d015                   // WARNING: no `and #SPR_ENABLE_MASK` term: at 8 slots
                                // it is $FF, because every channel has a slot
                                // behind it.
                                // Re-add it if a slot is ever dropped -- the assert
                                // "enable mask is $FF at eight slots" is the tripwire.
    bne rcPub
rcOut:
    rts
rcPub:
    ldx #15                     // $D000-$D00F as ONE 16-byte copy: the shadow
rcPos:                          // mirrors $D000 interleaved (X0,Y0,...,X7,Y7) so
    lda sprShReg,x              // this is a loop, not 8 unrolled register pairs
    sta $d000,x
    dex
    bpl rcPos
    //  $D010 (the X high bits) is ASSEMBLED from the per-sprite flags rather
    //  than mirrored, so kSpritePos can stay a plain store (section 5.2). bitMasks is
    //  the existing 1<<n table from dynload.inc -- no second copy of it.
    //
    //  WARNING: THE FLAGS ARE STATE, NOT A LATCH -- read them, never shift them.
    //  `lsr sprShXHi,x` is a read-modify-write on MEMORY: it zeroes the flag and
    //  puts bit 0 in the carry, so the commit would consume what it had just
    //  published. A sprite at x >= 256 then loses its $D010 bit on the very next
    //  frame and is drawn at x-256 until the task happens to call kSpritePos
    //  again. It is invisible while every x stays under 256, where all eight
    //  flags are 0 and destroying them is a no-op. The flag byte is 0 or 1
    //  (kSpritePos stores the plain carry), so `beq` is the exact test -- and it
    //  costs nothing: ldy+beq is the same 5 bytes as lsr+bcc. Do not "optimise"
    //  this back to a shift.
    lda #0
    ldx #7
rcXhi:
    ldy sprShXHi,x
    beq rcXhiNext
    ora bitMasks,x
rcXhiNext:
    dex
    bpl rcXhi
    sta $d010
    ldx #7
rcCol:
    lda sprShColour,x
    sta $d027,x
    dex
    bpl rcCol
    lda sprShYExp;     sta $d017
    lda sprShPriority; sta $d01b
    lda sprShMc;       sta $d01c
    lda sprShXExp;     sta $d01d
    lda sprShMc0;      sta $d025
    lda sprShMc1;      sta $d026
    //  $07F8-$07FF -- the VIC sprite data pointers (slot address / 64). That
    //  page is INSIDE the per-surface matrix ($0400-$07FF), which surfLoad
    //  DMAs on every view switch, so the pointers are re-applied here every
    //  frame rather than hooked into gfx.inc (section 3.3). This also self-heals
    //  after any surface DMA: whichever surface becomes visible picks up the
    //  current pointers at once.
    ldx #7
rcPtr:
    lda sprPtrBytes,x
    sta $07f8,x
    dex
    bpl rcPtr
    rts
.label spriteCommitEnd = *

