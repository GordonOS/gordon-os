// ==========================================
//  nmi.inc -- the NMI: CIA #2's frame timer, and RUN/STOP+RESTORE
// ==========================================
//  Two things pull the NMI line, the one interrupt `sei` cannot mask:
//    * CIA #2 timer A, locked at boot to one frame (frame-timer.inc), so it fires on
//      the same raster line every frame -- in the invisible part of the frame -- and
//      frameService applies the display owner's frame-start state there. No `sei`
//      window in the kernel can delay it; only an REU transfer (the CPU is halted)
//      can, and frameService checks the timer for that.
//    * RESTORE: with RUN/STOP held, the display owner is marked for the tick to break.
//  $DD0D is read exactly once per NMI: the read acknowledges the timer, and an
//  unacknowledged timer would hold the line low, so RESTORE would raise no new edge.
//  Assembled right after libstubs.inc (main.asm), in the run below screen.lib's name
//  at $1C58. The NMI vector is set at boot (init.inc), so the address is free.
//
//  The handler builds the frame irqHandler builds -- A, X, Y over the P, PCL, PCH the
//  CPU pushed -- because of one 6502 trait: an NMI that arrives while a BRK is being
//  taken takes the NMI vector with B set in the pushed status, and its RTI would
//  return past the BRK. B set here therefore means a swallowed BRK, and irqBrk, which
//  expects exactly this frame, kills the task as irqHandler would have.
//
//  It touches the VIC, CIA #1's port (RESTORE only, put back), its own bytes and
//  breakReq/gfxColorPending -- never the REU, kernel zero page or kArg: an NMI can
//  land anywhere, including inside irqHandler and between the chunks of a transfer.
nmiHandler:
    pha
    txa
    pha
    tya
    pha                         // $0101 Y, $0102 X, $0103 A, $0104 P, $0105 PCL, $0106 PCH
    lda $dd0d                   // read once: acknowledges timer A (bit 0) and B (bit 1)
    and #%00000011
    beq nmiRestore              // no timer flag: RESTORE raised it
    jsr timerNmi                // the frame and the splits (frame-split.inc)
nmiBrkCheck:
    tsx
    lda $0104,x                 // the status the NMI pushed
    and #$10
    beq nmiOut
    jmp irqBrk                  // B set: a BRK the NMI took over -- kill its task
nmiOut:
    pla
    tay
    pla
    tax
    pla
    rti

// --- RUN/STOP+RESTORE: break the task that owns the display ---
//  RESTORE alone does nothing: RUN/STOP must be held (column 7, row 7 of the
//  matrix). Only breakReq is recorded; the timer tick kills that task, through
//  sysKill, when it is the one running (irq.inc, irqSleepDone). $DC00 is put back
//  for a keyboard scan this may have interrupted. A task that hung with interrupts
//  off would never see a tick, so if the interrupted code is in the task pool, I is
//  cleared in its saved status: the RTI returns with interrupts on and the tick can
//  reach it. Kernel code keeps its I: clearing it could break a critical section.
//  A shell (its parent is the boot slot) is never broken.
nmiRestore:
    lda $dc00
    pha                         // the column select a keyboard scan may be using
    lda #$7f
    sta $dc00                   // column 7
    lda $dc01
    lda $dc01                   // the second read, as the scan does (settle)
    tax
    pla
    sta $dc00                   // put the scan's column back
    txa
    bmi nmiBrkCheck             // row 7 high: RUN/STOP is not held -- RESTORE alone
    ldx kbFocus
    bmi nmiBrkCheck             // nobody owns the display
    lda taskParent,x
    beq nmiBrkCheck             // a shell: never broken
    stx breakReq
    tsx
    lda $0106,x                 // the interrupted PC, high byte
    cmp #>POOL_BASE
    bcc nmiBrkCheck             // interrupted in the kernel: leave its I alone
    cmp #>POOL_END
    bcs nmiBrkCheck
    lda $0104,x
    and #%11111011              // clear I: the tick can reach a task hung under SEI
    sta $0104,x
    jmp nmiBrkCheck

// --- frameService -- the display owner's frame-start state, in the invisible lines ---
//  The timer fires on frmLine (frame-timer.inc): PAL line 300, NTSC line 13, the
//  start of the lines no screen shows. A colour change waiting (gfxColorPending,
//  set by gfx.lib's kSetGfxColor) is written there: the display owner's
//  taskGfxBorder/Bg0/Bg1/Bg2 to $D020-$D023, so no visible line shows the old colour
//  and the next the new one.
//  The colours go first: the border is visible from the top border on. Then the
//  sprite commit (spriteCommit, sprite-commit.inc: the border covers sprites until
//  the picture starts), then the displayed task's fine scroll and frame hook
//  (frameScroll, frame-scroll.inc), last, so a hook's time never delays the
//  kernel's writes.
//  frameCount counts every frame, first, late or not: a frame is a frame.
//  The timer counts down the frame, so its high byte says how long ago the NMI was
//  due: below frmOnTimeHi, an REU transfer held the CPU past the safe window, and
//  nothing is written that frame (a waiting colour keeps its flag, the sprites
//  hold their positions for a frame). With no display owner the colour flag is
//  cleared.
//  Clobbers A, X, Y.
frameService:
    inc sprFrameCount           // frameCount: one per frame (sprite.inc)
    lda $dd05                   // timer A, high byte: the rest of this frame
    cmp frmOnTimeHi
    bcc frsDone                 // late: the next frame applies it all
    lda gfxColorPending
    beq frsScroll               // no colour waiting: the common case
    ldx kbFocus
    bmi frsClear                // no display owner
    lda taskGfxBorder,x; sta $d020
    lda taskGfxBg0,x;    sta $d021
    lda taskGfxBg1,x;    sta $d022
    lda taskGfxBg2,x;    sta $d023
frsClear:
    lda #0
    sta gfxColorPending
frsScroll:
    jsr spriteCommit            // the sprite shadow -> $D000-$D02E, $07F8-$07FF
    jmp frameScroll             // the fine scroll (or the standard bits), the hook
frsDone:
    rts

frmOnTimeHi:    .byte $ff       // set at boot (frame-timer.inc): $FF = never on time
.label nmiEnd = *
