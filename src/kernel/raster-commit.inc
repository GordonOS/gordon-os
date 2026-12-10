// ==========================================
//  raster-commit.inc -- part of the sprite support (sprite.inc), in its own file
//  so it can sit in one of kernel.asm's code chains (no .pc of its own).
// ==========================================

// ==========================================
//  rasterCommit -- chain tail (kernel.asm, after dphAbiCheck)
// ==========================================
//  Called once per frame from irqHandler when the VIC raster flag is set. The
//  raster compare is at line 0, which is in the vertical blank on BOTH PAL and
//  NTSC, and before the earliest line a sprite can be visible (PAL Y=31, NTSC
//  ~Y=20) -- so the whole sprite register set changes between frames and a
//  task's update is never half-applied. This is what makes every sprite
//  setter a plain store with no timing rule.
//
//  HARD RULES. This code runs with I=1 and can preempt ANY
//  task or kernel code, including the dynamic loader's CLI windows:
//    * no CLI -- re-enabling interrupts would let a pending timer tick switch
//      tasks INSIDE the commit, leaving the shadow half-copied
//    * no kernel calls, no kernel ZP, no kArg/kPtr/srcPtr
//    * no REU use at all -- the commit moves no data
//  It touches only A, X, Y, its own state block, and the VIC. Y is free: the
//  only caller, irqHandler, has already pushed A/X/Y and irqRet restores them --
//  and the $D010 loop needs it to read a flag without destroying it.
rasterCommit:
    //  FRAME COUNTER -- the one thing here that is not about sprites. It ticks
    //  once per frame, BEFORE the margin test, because a frame is a frame even
    //  when the commit skips. Tasks use it to update once per FRAME instead of
    //  once per scheduler tick: the tick runs at 59.2 Hz and the display samples
    //  at 50.1 Hz, so a per-tick animation is sampled unevenly (two updates land
    //  in one frame, none in the next), while a per-frame one is sampled exactly.
    //  Wrapping is 8-bit and deliberate -- a task only compares it for CHANGE.
    inc sprFrameCount
    //  DEADLINE GUARD. The
    //  commit has a hard deadline: it must finish before the first sprite line is
    //  reached, or a sprite's X changes part-way DOWN it and the sprite is split
    //  into two positions. That tear is real and visible -- `sprdemo` mode 7 shows
    //  it (~8% per provoked ~9,200-cycle burst) -- so a late commit now does
    //  NOTHING instead: the sprite holds its previous position for that one frame
    //  and the next frame's on-time commit publishes the accumulated movement. A
    //  stutter, not a split.
    //
    //  WARNING: This is not a "skip if late" that can starve: the test is against a
    //  FIXED deadline, not against the sprites in use, so only a burst that
    //  actually straddles line 0 and runs past line 30 is affected. Normally the
    //  compare fires at line 0 and this code runs a few dozen cycles later -- the
    //  guard's 7 cycles are the whole cost on a normal frame.
    //
    //  Skipping the collision latch below loses nothing: $D01E/$D01F are cleared
    //  by READING, so they accumulate until the next commit reads them.
    lda $d012
    cmp #SPR_COMMIT_DEADLINE
    bcc rcGo                    // in time -- commit as normal
    rts                         // too late -- leave it all to the next frame
rcGo:
    //  NOTHING TO PUBLISH. $D015 is `sprShEnable & sprPubMask` -- the display
    //  owner's sprite mask, gated on there being an owner at all. When it is 0
    //  no sprite can be visible, so every register below it is invisible state
    //  and this frame's ~560 cycles of copying buy nothing: the 16-byte shadow
    //  copy, the $D010 assembly, the eight colours, the six register pairs and
    //  the eight pointer bytes all belong to a picture that cannot be drawn.
    //  That is the state of every task that never enables a sprite.
    //
    //  The collision latch is skipped with them, which loses nothing: $D01E and
    //  $D01F are cleared by READING and accumulate until the next commit reads
    //  them, and a machine with every sprite disabled cannot set either one.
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
    //  Collision latch. $D01E/$D01F are read-only and READING CLEARS THEM, so
    //  this is their only reader (section 5.4): a task cannot steal another task's
    //  evidence by reading early, and a task that polls every Nth frame still
    //  sees every collision because the latch survives between polls.
    lda $d01e
    ora sprCollSs
    sta sprCollSs
    lda $d01f
    ora sprCollBg
    sta sprCollBg
    rts
.label rasterCommitEnd = *

