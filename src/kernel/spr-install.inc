// ==========================================
//  spr-install.inc -- part of the sprite support (sprite.inc), in its own file
//  so it can sit in one of kernel.asm's code chains (no .pc of its own).
// ==========================================

// ==========================================
//  sprInstall -- band tail (kernel.asm, after scroll-slot.inc)
// ==========================================
//  THE HAND-OVER. All eight slots are shared by NUMBER, so the register set can
//  describe exactly one task at a time -- the task whose surface is DISPLAYED.
//  Each task's sprite state waits in its own REU block (sprBlkAddr), and this
//  is what moves it in and out:
//
//      save the live state into the OLD owner's block   (one DMA)
//      load the NEW owner's block into the live state   (one DMA)
//      re-DMA the frames its sheet records name         (up to eight DMAs)
//
//  The live state holds the sheet records, the shadow and the frame indices in
//  the block's own order, so the two DMAs are one routine.
//
//  WHO CALLS IT, AND WHY BOTH:
//    * the scheduler's restore path (switchTask/reschedule, i.e. the timer tick
//      and every yield/sleep/exit/kill) -- so a display change made inside an
//      interrupt (an F-key screen switch) is honoured with no task involved, and
//      so an owner that dies without touching a sprite setter stops being
//      published. That is also the ONE place where clobbering kPtr/kArg is free:
//      the scheduler has just saved the outgoing task's copies and reloads the
//      incoming task's a few instructions later, so the swap must NOT be called
//      anywhere earlier in the tick.
//    * sprite.lib, at the top of every setter -- so a write can never land in
//      the PREVIOUS owner's live state: the new owner's first call installs its
//      own block first, well before the next switch would.
//
//  Idempotent, and cheap when nothing changed (a compare and an rts), which is
//  the common case for both callers.
//
//  `sprPubMask` is maintained here rather than by the commit: the commit ANDs
//  it into the $D015 publish and stays byte-identical, and $00 is what keeps a
//  stale live state off the screen when there is no display owner at all
//  (kbFocus = $FF, a blanked display -- sprites draw over the border, so
//  "nothing is displayed" must mean nothing is published).
//
//  Clobbers A, X, Y, kArg..kArg+7, kPtr, reuFsPtr and the FS scratch
//  sprFrameDma uses (reuFsFile/reuFsLen/reuFsFlags). A CALLER THAT NEEDS kPtr
//  KEEPS ITS OWN COPY -- kSpriteSheet's filename pointer is the one case.
sprInstall:
    lda kbFocus
    cmp sprLiveOwner
    beq sprInsDone              // nothing changed: the common case
    php
    sei                         // the swap is up to ten DMAs, and a second
                                //   install must not interleave with it
    lda #0                      // nothing published while the live state is
    sta sprPubMask              //   half one owner's, half the other's: the NMI
                                //   commit ignores sei (a frame without sprites
                                //   during a display switch, which is blanked)
    lda $d01e                   // the collision latches are evidence about the
    lda $d01f                   //   old owner's sprites: read away (it clears them)
    lda sprLiveOwner
    bmi sprInsLoad              // $FF: nothing installed, nothing to save
    jsr sprStateMove            // save: live state -> the old owner's block
sprInsLoad:
    lda kbFocus
    sta sprLiveOwner
    bmi sprInsNone              // no display owner: publish nothing
    jsr sprStateLoad
    jsr sprRestoreFrames
    lda #$ff
    sta sprPubMask
    plp
    rts
sprInsNone:
    lda #0
    sta sprPubMask
    plp
sprInsDone:
    rts

// --- the two halves of the swap -----------------------------------------
//  Input: A = task slot.
//  The live state and a task's block are the SAME layout, which is what makes
//  each half a single DMA: kArg..kArg+2 is the block (sprBlkAddr), kArg+3/+4 the
//  length, and kPtr the live end.
//  Clobbers A, X, Y, kArg..kArg+4, kPtr, reuFsPtr.
sprStateMove:
    jsr sprBlkAddr
    jsr sprDmaSetup
    jmp kReuFromC64             // C64 -> REU
sprStateLoad:
    jsr sprBlkAddr
    jsr sprDmaSetup
    jmp kReuToC64               // REU -> C64
sprDmaSetup:
    lda #SPR_BLK_LEN
    sta kArg+3
    lda #0
    sta kArg+4
    lda #<sprLiveState
    sta kPtr
    lda #>sprLiveState
    sta kPtr+1
    rts
.label sprInstallEnd = *

