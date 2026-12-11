// ==========================================
//  GordonOS -- sprmult: 32 virtual sprites on the eight hardware slots
// ==========================================
//  Sixteen coloured balls -- twice the VIC's eight sprites -- bouncing
//  off the walls of the display window and running forever: q exits, and the
//  shell can kill the task like any other. They share one image (ball.spr, the
//  disc sprdemo draws) and differ by colour, because virtual sprites share the
//  eight 64-byte image slots: a slot's pixels are whatever frame was last
//  DMA'd into it.
//
//  WHAT IT PROVES, in continuous motion: that the multiplexer schedules more
//  sprites than slots (16 on 8), that its reuse rule holds as they crowd (a
//  sprite no slot can take is dropped for that frame and comes back as the pack
//  spreads), and that a chained task hook is called at every event -- sprmHook
//  counts the events, so the count advancing is the chain running.
//
//  DETERMINISTIC ON PURPOSE. Positions and velocities come from the ball's own
//  index, not from kRandom, so a bench run is reproducible: "the same 16 balls
//  are on screen" is then a check rather than an impression. sprdemo seeds the
//  RNG instead, because a demo that looks identical every run is duller -- this
//  one is the test.
//
//  PHYSICS IS FIXED POINT, never fp.lib, and the same arithmetic sprdemo uses:
//  x is three bytes (integer high, integer low, fraction) because x runs 24..320,
//  y is two (64..229 never leaves one byte), velocities are signed, so
//  integrating is an `adc` chain and a bounce is a two's-complement negation.
//  Nothing multiplies, divides or takes a square root.
//
//  ONE UPDATE PER DISPLAYED FRAME, gated on frameCount -- the tick runs at
//  59.2 Hz and the display samples at 50.1 Hz, so a per-tick animation is
//  sampled 1.18 times per frame and stutters however good the speed arithmetic.
//
//  Every iteration yields (Rule 13), so the shell stays usable while it runs.
// ==========================================

.const SPRM_BALLS  = 16          // virtual sprites: two per hardware slot
.const SPRM_BXMIN  = 24          // the display window's left edge in sprite x
.const SPRM_BXMAX  = 320         // 344 minus the ball's own 24 px
.const SPRM_BXHI   = SPRM_BXMAX - 256  // 64: an integer x above this is past the edge
.const SPRM_BYMIN  = 64          // the first y the multiplexer will schedule
.const SPRM_BYMAX  = 229         // last y that keeps a 21-line ball on screen
.const SPRM_IMG    = 0           // the image slot every virtual sprite shows
.const SPRM_SLOTS  = 8           // hardware slots: the art goes into every one -
                                 //   one would do, but eight costs nothing at
                                 //   startup and cannot be wrong

sprmult:
    //  Take a surface AND the display: the sprite API is focus-owner-only, so
    //  nothing -- not even the sheet -- would be accepted before kSwitchView.
    lda #0
    ldx #$0b; stx kArg           // border: dark grey
    ldx #0;   stx kArg+1         // bg0: BLACK
    stx kArg+2; stx kArg+3       // bg1/bg2: black
    //  WARNING: both colours are set EXPLICITLY -- a ball whose colour matches
    //  the background is drawn perfectly and is completely invisible.
    jsr kAllocScreen
    bcs sprmNoScreen
    jmp sprmScreen
sprmNoScreen:
    lda #SYS_YIELD; jsr syscall  // no screens: idle forever
    jmp *-3

sprmScreen:
    jsr kDisableCursor           // a graphics surface: no cursor, no text
    lda #SYS_GETTID
    jsr syscall
    tax
    //  TAKE THE DISPLAY WITHOUT TAKING THE OUTGOING CURSOR BLOCK WITH IT: the
    //  blink cursor is drawn into the framebuffer pixels, and kSwitchView copies
    //  the framebuffer into the outgoing surface's REU slot, so a block drawn at
    //  this instant is baked in for good. kBlinkReset un-draws it, and the SEI
    //  stops an IRQ tick drawing it straight back. X survives the call; no
    //  syscall inside the window (the dispatcher re-enables IRQs).
    php
    sei
    txa
    pha
    jsr kBlinkReset
    pla
    tax
    jsr kSwitchView
    plp

    //  --- the art: one sheet, frame 0, into EVERY hardware slot ---
    //  kSpriteSheet/kSpriteFrame are sprite.lib's pair and they name a HARDWARE
    //  slot to DMA into. Every virtual sprite points at image slot 0 (the image
    //  argument of kSpriteVLook), and each band sets its slots' pointer bytes to
    //  whatever image slot its sprites asked for, so one block would do. All
    //  eight are loaded anyway: eight DMAs once, and the display is right
    //  whatever order the virtual sprites are handed to slots in.
    lda #0
    sta SPRM_BI
sprmArt:
    lda #<sprmSheetName
    sta kPtr                    // reloaded every pass: kSpriteSheet consumes it
    lda #>sprmSheetName
    sta kPtr+1
    lda SPRM_BI
    jsr kSpriteSheet
    bcs sprmLaunch               // no art: the balls are simply never visible
    lda SPRM_BI
    ldx #0
    jsr kSpriteFrame
    inc SPRM_BI
    lda SPRM_BI
    cmp #SPRM_SLOTS
    bcc sprmArt

    //  --- launch: colour, position and velocity from the ball's index ---
sprmLaunch:
    lda #0
    sta SPRM_BI
sprmLaunch1:
    ldx SPRM_BI
    //  x = 24 + 16*i (24..264), y = sprmYTab (64 + 10*i): a lattice, so the
    //  balls start spread over the window and no two begin on top of each other.
    txa
    asl
    asl
    asl
    asl                          // 16*i
    clc
    adc #SPRM_BXMIN
    sta sprmXL,x
    lda #0
    sta sprmXH,x
    sta sprmXF,x
    lda sprmYTab,x               // 64 + 10*i: the picture from its top down,
    sta sprmYI,x                 //   one row of sprites every ten lines
    lda #0
    sta sprmYF,x
    //  velocity: a table of eight fractions, the sign from the index, so
    //  neighbours never move in step.
    txa
    and #$07
    tay
    lda sprmVyTab,y
    sta sprmVyF,x
    lda sprmVxTab,y
    sta sprmVxF,x
    lda #0
    sta sprmVxL,x
    sta sprmVyI,x
    txa
    and #$01
    beq sprmLSignY
    ldx SPRM_BI
    jsr sprmNegVX                // odd columns go left
sprmLSignY:
    lda SPRM_BI
    and #$02
    beq sprmLLook
    ldx SPRM_BI
    jsr sprmNegVY                // every other pair of rows goes up
sprmLLook:
    ldx SPRM_BI
    txa
    and #$0f                     // 16 palette entries, 32 balls
    tay
    lda sprmPal,y
    sta SPRM_T0                  // the colour
    //  kSpriteVLook: A = virtual sprite, X = colour, Y = image slot
    lda SPRM_BI
    ldx SPRM_T0
    ldy #SPRM_IMG
    jsr kSpriteVLook
    jsr sprmPut                  // show it where it starts
    inc SPRM_BI
    lda SPRM_BI
    cmp #SPRM_BALLS
    bcs sprmLoop
    jmp sprmLaunch1

// ==========================================
//  the main loop
// ==========================================
sprmLoop:
    jsr kReadKey                 // non-blocking: 0 = no key
    cmp #'q'
    beq sprmExit
    lda frameCount
    cmp SPRM_LAST
    beq sprmNoStep               // same frame as last time
    sta SPRM_LAST
    jsr sprmTick
    jsr sprmUpdate
sprmNoStep:
    lda #SYS_YIELD
    jsr syscall                  // never starve the scheduler
    jmp sprmLoop
sprmExit:
    jsr kSpriteVOff              // hand the frame hook back before we go
    lda #SYS_EXIT
    jsr syscall

// ==========================================
//  sprmUpdate -- rebuild this frame's schedule and take the hook
// ==========================================
//  kPtr = the task's own hook (sprmHook), which the library calls at every
//  event: 0 at the frame call, 1.. at each split. Once per frame, before the
//  frame's splits run.
sprmUpdate:
    lda #<sprmHook
    sta kPtr
    lda #>sprmHook
    sta kPtr+1
    jmp kSpriteVUpdate

// ==========================================
//  sprmTick -- integrate, bounce, place every ball
// ==========================================
//  Called once per DISPLAYED frame, which is what the velocities are expressed
//  in. One frame = 50.1 Hz, so 1.0 px/frame is about 50 px/s.
sprmTick:
    lda #0
    sta SPRM_BI
sprmTMove:
    ldx SPRM_BI
    lda sprmXF,x                 // x += vx: fraction, integer low, then the
    clc                          //   integer high carrying the velocity's sign
    adc sprmVxF,x
    sta sprmXF,x
    lda sprmXL,x
    adc sprmVxL,x
    sta sprmXL,x
    lda sprmXH,x
    adc sprmVxH,x
    sta sprmXH,x
    lda sprmYF,x                 // y += vy: two bytes, y never leaves one
    clc
    adc sprmVyF,x
    sta sprmYF,x
    lda sprmYI,x
    adc sprmVyI,x
    sta sprmYI,x
    jsr sprmBounce               // clamp at a wall, reversing that component
    jsr sprmPut                  // then show it there
    inc SPRM_BI
    lda SPRM_BI
    cmp #SPRM_BALLS
    bcc sprmTMove
    rts

// ==========================================
//  sprmBounce -- keep the ball inside the display window
// ==========================================
//  X = ball index. The window is sprite x 24..320 and y SPRM_BYMIN..229: left
//  of 24 and past 320 the ball hangs over the border, and the last y that keeps
//  a 21-line ball on screen is 229.
sprmBounce:
    lda sprmXH,x
    bne sprmBxHigh
    lda sprmXL,x
    cmp #SPRM_BXMIN
    bcs sprmBxOk                 // 24..255: inside
    lda #SPRM_BXMIN              // pin to the left edge and turn around
    sta sprmXL,x
    lda #0
    sta sprmXF,x
    sta sprmXH,x
    jmp sprmNegVXBack
sprmBxHigh:
    lda sprmXL,x
    cmp #SPRM_BXHI+1             // above 64 means x > 320
    bcc sprmBxOk
    lda #SPRM_BXHI
    sta sprmXL,x
    lda #0
    sta sprmXF,x
    jmp sprmNegVXBack
sprmBxOk:
    lda sprmYI,x
    cmp #SPRM_BYMIN
    bcs sprmByHigh
    lda #SPRM_BYMIN              // pin to the top and turn around
    sta sprmYI,x
    lda #0
    sta sprmYF,x
    jmp sprmNegVYBack
sprmByHigh:
    lda sprmYI,x
    cmp #SPRM_BYMAX+1
    bcc sprmBDone
    lda #SPRM_BYMAX
    sta sprmYI,x
    lda #0
    sta sprmYF,x
    jmp sprmNegVYBack
sprmBDone:
    rts
sprmNegVXBack:
    jsr sprmNegVX
    rts
sprmNegVYBack:
    jsr sprmNegVY
    rts

//  Reverse one velocity component: an exact two's-complement negation, so the
//  ball keeps its speed either side of a bounce and nothing drifts. X = ball.
sprmNegVX:
    lda sprmVxF,x
    eor #$ff
    clc
    adc #1
    sta sprmVxF,x
    lda sprmVxL,x
    eor #$ff
    adc #0
    sta sprmVxL,x
    lda sprmVxH,x
    eor #$ff
    adc #0
    sta sprmVxH,x
    rts
sprmNegVY:
    lda sprmVyF,x
    eor #$ff
    clc
    adc #1
    sta sprmVyF,x
    lda sprmVyI,x
    eor #$ff
    adc #0
    sta sprmVyI,x
    rts

// ==========================================
//  sprmPut -- place ball X as a virtual sprite
// ==========================================
//  kSpriteVPos takes the sprite in X (the ball index IS the virtual sprite), x
//  low in A, y in Y and the x high bit in C -- the same register shape as
//  kSpritePos, so this is sprdemo's placement with one call renamed.
sprmPut:
    lda sprmXH,x
    lsr                          // C = the x high bit (A is discarded)
    lda sprmXL,x                 // lda leaves C alone
    ldy sprmYI,x
    jmp kSpriteVPos              // X = ball = virtual sprite

// ==========================================
//  sprmHook -- the chained frame hook
// ==========================================
//  NMI CONTEXT. The multiplexer calls it at every event: X = 0 at the frame
//  call, then 1, 2, ... at each split. It must not write splitLineLo/Hi (the
//  library asks for the next split after this returns) and must not touch the
//  sprite registers, which the library is writing.
//  It counts events and nothing else: a hook that painted the border would be
//  overwritten by the frame service's own colour write every frame, so the
//  colour would alternate -- the counter is the chain made visible without
//  fighting the kernel for a register.
//  Its counter lives in this image (a fixed address), never in ZP -- ZP belongs
//  to whichever task was interrupted.
sprmHook:
    inc sprmHkCnt
    rts

// ==========================================
//  data
// ==========================================
sprmXH:  .fill SPRM_BALLS, 0
sprmXL:  .fill SPRM_BALLS, 0
sprmXF:  .fill SPRM_BALLS, 0
sprmYI:  .fill SPRM_BALLS, 0
sprmYF:  .fill SPRM_BALLS, 0
sprmVxH: .fill SPRM_BALLS, 0
sprmVxL: .fill SPRM_BALLS, 0
sprmVxF: .fill SPRM_BALLS, 0
sprmVyI: .fill SPRM_BALLS, 0
sprmVyF: .fill SPRM_BALLS, 0

sprmHkCnt: .byte 0

//  Eight 8.8 velocity fractions: $40 is 0.25 px/frame, $D0 is 0.8125. All of
//  them are below 1.0 so a ball cannot cross a wall between two frames.
//  y = 64 + 10*i, so 16 sprites fill y 64..214 -- from the top of the picture
//  down, ten lines apart.
sprmYTab: .byte 64, 74, 84, 94, 104, 114, 124, 134
          .byte 144, 154, 164, 174, 184, 194, 204, 214

sprmVxTab: .byte $40, $80, $C0, $60, $A0, $30, $D0, $70
sprmVyTab: .byte $50, $90, $30, $B0, $60, $A0, $48, $88

sprmPal: .byte 1, 7, 3, 10, 13, 5, 8, 15, 2, 14, 4, 6, 9, 11, 12, 1

sprmSheetName: .text "ball.spr"
               .byte 0
