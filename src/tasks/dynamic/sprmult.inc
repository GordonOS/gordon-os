// ==========================================
//  GordonOS -- sprmult: 16 virtual sprites on the eight hardware slots
// ==========================================
//  Sixteen coloured balls -- twice the VIC's eight sprites -- bouncing
//  off the walls of the display window and running forever: q exits, and the
//  shell can kill the task like any other. They share one image (ball.spr, the
//  disc sprdemo draws) and differ by colour, because virtual sprites share the
//  eight 64-byte image slots: a slot's pixels are whatever frame was last
//  DMA'd into it.
//
//  WHAT IT PROVES, in continuous motion: that the multiplexer schedules more
//  sprites than slots (16 on 8), that its reuse rule holds as they crowd, and
//  that a chained task hook is called at every event -- sprmHook counts the
//  events, so the count advancing is the chain running.
//
//  THE BALLS RUN LOOSE: they bounce off all four walls, off each other, and are
//  free to fill the whole play area in two dimensions. Two virtual sprites can
//  share a hardware slot only if their y differ by the reuse distance --
//  SPRM_MARGIN (3) + the sprite's 21 + the band's publish (14) = 38 lines -- so a
//  plan exists only while at most EIGHT balls lie within any 38-line window, and
//  a ninth is dropped for that frame (it is back the next one). Collisions keep
//  the pit spread, so a drop is rare rather than routine: the balls cannot gather
//  into one band without first pushing through each other.
//
//  BALLS BOUNCE OFF EACH OTHER: an equal-mass elastic collision, resolved on the
//  axis of least penetration -- so a ball dropped onto another bounces up, and two
//  side by side bounce apart -- with the pair then moved apart by the full
//  overlap, whether or not they are still closing (a nudge that depended on the
//  velocity would leave two balls that met head-on at equal speeds overlapped for
//  ever, and they would slide across each other). Every ball has the same mass,
//  so the response is a velocity exchange: no multiply, no divide, no square root.
//
//  THE PAIR WALK IS IN Y ORDER. Only balls whose y is within a ball's height can
//  meet, so the demo keeps its own id list sorted by y -- one bubble pass a frame
//  -- and stops the walk at the first row a ball lower. That is about 30 tests
//  instead of 120, which is what the frame can afford. The order is the previous
//  frame's, hence SPRM_SLOP.
//
//  DETERMINISTIC ON PURPOSE. Positions and velocities come from the ball's own
//  index, not from kRandom, so a bench run is reproducible: "the same 16 balls
//  are on screen" is then a check rather than an impression. sprdemo seeds the
//  RNG instead, because a demo that looks identical every run is duller -- this
//  one is the test.
//
//  PHYSICS IS FIXED POINT, never fp.lib, and the same arithmetic sprdemo uses:
//  x is three bytes (integer high, integer low, fraction) because x runs 24..320,
//  y is two (52..229 never leaves one byte), velocities are signed, so
//  integrating is an `adc` chain and a bounce is a two's-complement negation.
//  Nothing multiplies, divides or takes a square root.
//
//  ONE UPDATE PER DISPLAYED FRAME, gated on frameCount -- the tick runs at
//  59.2 Hz and the display samples at 50.1 Hz, so a per-tick animation is
//  sampled 1.18 times per frame and stutters however good the speed arithmetic.
//  The velocities are sized for the rate this actually achieves (about 1..2 px
//  per update): sixteen virtual sprites cost more than one frame's cycles, so
//  the pit runs at the frame rate it can hold, not at a stutter.
//
//  Every iteration yields (Rule 13), so the shell stays usable while it runs.
// ==========================================

.const SPRM_BALLS  = 16          // virtual sprites: two per hardware slot
.const SPRM_BXMIN  = 24          // the display window's left edge in sprite x
.const SPRM_BXMAX  = 320         // 344 minus the ball's own 24 px
.const SPRM_BXHI   = SPRM_BXMAX - 256  // 64: an integer x above this is past the edge
.const SPRM_BYMIN  = 52          // the first y the multiplexer will schedule
.const SPRM_BYMAX  = 229         // last y that keeps a 21-line ball on screen
.const SPRM_BW     = 24          // a ball's own box, for the collision test ...
.const SPRM_BH     = 21          // ... which is all the VIC ever draws of one
.const SPRM_REUSE  = 38          // SPRM_MARGIN 3 + SPRM_BH 21 + a band's publish 14:
                                 //   the y distance two balls must keep to share a
                                 //   slot. Nine inside this window cannot be drawn.
.const SPRM_SLOP   = 2           // lines of slack in the pair walk: the sorted
                                 //   order is the previous frame's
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
    //  Two rows of eight, 36 apart in x and 92 apart in y: a lattice with no
    //  pair closer than a ball's own box, so nothing starts interpenetrated and
    //  the first frame is already a legal picture. The second row is staggered
    //  by half a step, so the pack never travels in step.
    txa
    and #$07
    tay
    lda sprmXTab,y               // 30 + 36*(i&7)
    ldx SPRM_BI
    cpx #8
    bcc sprmLNoStag
    clc
    adc #18                      // the staggered row, 48..300
sprmLNoStag:
    sta sprmXL,x
    lda #0
    sta sprmXH,x
    sta sprmXF,x
    ldy SPRM_BI
    lda sprmYTab,y               // 64 for the top row, 156 for the bottom one
    sta sprmYI,x
    lda #0
    sta sprmYF,x
    lda SPRM_BI                  // the y-sorted order starts as the identity: the
    sta sprmOrd,x                //   lattice below is already in y order
    //  velocity: an integer part and a fraction from two eight-entry tables, the
    //  sign from the index, so neighbours never move in step. 1..2 px per update
    //  with every angle between 25 and 60 degrees.
    txa
    and #$07
    tay
    lda sprmVyTab,y
    sta sprmVyF,x
    lda sprmVyITab,y
    sta sprmVyI,x
    lda sprmVxTab,y
    sta sprmVxF,x
    lda sprmVxITab,y
    sta sprmVxL,x
    lda #0
    sta sprmVxH,x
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
    and #$0f                     // 16 palette entries, one per ball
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
//  sprmTick -- integrate, bounce, collide, place every ball
// ==========================================
//  Called once per DISPLAYED frame, which is what the velocities are expressed
//  in. One frame = 50.1 Hz, so 1.0 px/frame is about 50 px/s.
//  Three passes, because the collision test needs every ball in its new place:
//  integrate, resolve the pairs, then place. Placing first would leave a ball at
//  a position its neighbour has moved into.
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
    inc SPRM_BI
    lda SPRM_BI
    cmp #SPRM_BALLS
    bcc sprmTMove
    jsr sprmCollide              // balls that met this frame bounce off each other
    lda #0
    sta SPRM_BI
sprmTPut:
    ldx SPRM_BI
    jsr sprmPut                  // show it where it is
    inc SPRM_BI
    lda SPRM_BI
    cmp #SPRM_BALLS
    bcc sprmTPut
    rts

// ==========================================
//  sprmBounce -- keep the ball inside the display window
// ==========================================
//  X = ball index. The window is sprite x 24..320 and y SPRM_BYMIN..SPRM_BYMAX:
//  left of 24 and past 320 the ball hangs over the border, above 52 it would be
//  in the part of the picture the multiplexer will not schedule, and the last y
//  that keeps a 21-line ball on screen is 229.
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
    jsr sprmNegVX                // ... then still do the y test below: a wall
    jmp sprmBxOk                 //   bounce must not cost a frame of the y clamp
sprmBxHigh:
    lda sprmXL,x
    cmp #SPRM_BXHI+1             // above 64 means x > 320
    bcc sprmBxOk
    lda #SPRM_BXHI
    sta sprmXL,x
    lda #0
    sta sprmXF,x
    jsr sprmNegVX
sprmBxOk:
    lda sprmYI,x
    cmp #SPRM_BYMIN
    bcs sprmByHigh
    lda #SPRM_BYMIN              // pin to the top and turn around
    sta sprmYI,x
    lda #0
    sta sprmYF,x
    jmp sprmNegVY                // the tail of this routine: rts from there
sprmByHigh:
    lda sprmYI,x
    cmp #SPRM_BYMAX+1
    bcc sprmBDone
    lda #SPRM_BYMAX
    sta sprmYI,x
    lda #0
    sta sprmYF,x
    jmp sprmNegVY
sprmBDone:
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
//  sprmCollide -- the pairs that can touch, found through the y-sorted order
// ==========================================
//  All 120 pairs is the wrong shape: a ball can be anywhere, but only the ones
//  whose y is within a ball's height can meet, and the sorted order puts exactly
//  those next to each other. So one bubble pass keeps `sprmOrd` (the ball ids in
//  y order) right -- a ball moves a pixel or two a frame, so an order that was
//  right is at most one exchange away -- and the pair walk then stops at the
//  first row that is a full ball lower. That is about 30 tests instead of 120.
//  The pass runs on this frame's own y values, but one bubble pass only fixes an
//  order that is nearly right -- which it is, because a ball moves a couple of
//  pixels an update. The walk keeps SPRM_SLOP of slack for the frame an inversion
//  survives.
sprmCollide:
    jsr sprmSort
    lda #0
    sta sprmRw
sprmCi:
    ldx sprmRw
    lda sprmOrd,x
    sta sprmUp                   // the upper ball of this row
    lda sprmRw
    clc
    adc #1
    sta sprmDn                   // the first row below it
sprmCiJ:
    ldx sprmDn
    cpx #SPRM_BALLS
    bcs sprmCNext
    lda sprmOrd,x
    sta sprmLo
    tay
    lda sprmYI,y                 // the lower ball's y
    ldx sprmUp
    sec
    sbc sprmYI,x                 // dy = y_lower - y_upper, either sign (the order
    bcs sprmCDy                  //   is a frame old, so it can be inverted)
    eor #$ff
    sec
    adc #0
sprmCDy:
    cmp #SPRM_BH+SPRM_SLOP
    bcs sprmCNext                // everything below is further away still
    ldx sprmUp
    stx sprmI
    ldx sprmLo
    stx sprmJ
    jsr sprmHit
    inc sprmDn
    jmp sprmCiJ
sprmCNext:
    inc sprmRw
    lda sprmRw
    cmp #SPRM_BALLS-1
    bcc sprmCi
    rts

//  One bubble pass over sprmOrd. Clobbers A, X, Y, sprmUp/sprmLo/sprmRw.
sprmSort:
    lda #0
    sta sprmRw
sprmSoLp:
    ldx sprmRw
    lda sprmOrd,x
    sta sprmUp
    lda sprmOrd+1,x
    sta sprmLo
    tay
    lda sprmYI,y
    ldy sprmUp
    sec
    sbc sprmYI,y                 // y_below - y_this
    bpl sprmSoNext               // in order (equal y keeps the order)
    ldx sprmRw
    lda sprmLo
    sta sprmOrd,x
    lda sprmUp
    sta sprmOrd+1,x
sprmSoNext:
    inc sprmRw
    lda sprmRw
    cmp #SPRM_BALLS-1
    bcc sprmSoLp
    rts

//  sprmHit -- separate balls sprmI and sprmJ if their boxes overlap, and swap
//  their velocities on that axis if they are closing.
//  Clobbers A, X, Y, SPRM_T0, sprmDx*/sprmDy*/sprmADy/sprmPen/sprmS1..3.
//  The velocity is signed fixed point -- vxF:vxL:vxH in x (fraction, integer,
//  sign extension), vyF:vyI in y -- so a relative velocity is one `sbc` chain
//  over the same bytes, and its sign is the top bit of the last one.
sprmHit:
    ldy sprmJ
    ldx sprmI
    lda sprmYI,x                 // dy = y_i - y_j, and its magnitude
    sec
    sbc sprmYI,y
    sta sprmDySgn                // the sign: which way they met in y
    bpl sprmHitDyPos
    eor #$ff
    sec
    adc #0
sprmHitDyPos:
    cmp #SPRM_BH
    bcc sprmHitDyOk              // within a ball's height
    rts                          // (sprmHitOut is out of branch range from here)
sprmHitDyOk:
    sta sprmADy
    lda sprmXL,x                 // dx = x_i - x_j, as 16 bits
    sec
    sbc sprmXL,y
    sta sprmDxLo
    lda sprmXH,x
    sbc sprmXH,y
    sta sprmDxHi
    sta sprmDxSgn                // the sign of the ORIGINAL difference: the
    bpl sprmHitAbs               //   negate below would lose it, and both the
                                 //   axis choice and the separation need it
    lda #0                       // negative: negate the 16-bit difference
    sec
    sbc sprmDxLo
    sta sprmDxLo
    lda #0
    sbc sprmDxHi
    sta sprmDxHi
sprmHitAbs:
    lda sprmDxHi                 // |dx| >= 256 cannot touch a 24-pixel box
    bne sprmHitOut
    lda sprmDxLo
    cmp #SPRM_BW
    bcs sprmHitOut
    //  Which axis did they meet on? The one they overlap LEAST on is the one
    //  that carried them together: 21-|dy| under 24-|dx| is |dx| < |dy|+3.
    lda sprmADy
    clc
    adc #SPRM_BW-SPRM_BH         // 3
    cmp sprmDxLo
    bcs sprmHitVert              // |dy|+3 >= |dx|: the y overlap is the smaller
    //  --- horizontal: pen = 24 - |dx| ---
    lda #SPRM_BW
    sec
    sbc sprmDxLo
    sta sprmPen
    //  closing? sign(dx) against sign(vx_i - vx_j): opposite signs close
    lda sprmVxF,x
    sec
    sbc sprmVxF,y
    lda sprmVxL,x
    sbc sprmVxL,y
    lda sprmVxH,x
    sbc sprmVxH,y
    eor sprmDxSgn
    bpl sprmHitSepX              // separating: separate, but do not swap
    jsr sprmSwapX
sprmHitSepX:
    lda sprmPen
    jsr sprmSplit                // sprmPenA = away from I, sprmPenB = away from J
    ldx sprmI
    lda sprmDxSgn                // bit 7 set -> ball I is the LEFT one
    bmi sprmHitSepXIL
    jsr sprmShlI                 // I is the right one: it goes right
    ldx sprmJ
    jmp sprmShrJ                 // ... and J goes left
sprmHitSepXIL:
    jsr sprmShrI
    ldx sprmJ
    jmp sprmShlJ
sprmHitOut:
    rts
sprmHitVert:
    lda #SPRM_BH                 // pen = 21 - |dy|
    sec
    sbc sprmADy
    sta sprmPen
    lda sprmVyF,x                // the same closing test in y
    sec
    sbc sprmVyF,y
    lda sprmVyI,x
    sbc sprmVyI,y
    eor sprmDySgn
    bpl sprmHitSepY
    jsr sprmSwapY
sprmHitSepY:
    lda sprmPen
    jsr sprmSplit
    ldx sprmI
    lda sprmDySgn                // bit 7 set -> ball I is the UPPER one
    bmi sprmHitSepYIU
    jsr sprmShdI                 // I is the lower one: it goes down
    ldx sprmJ
    jmp sprmShuJ                 // ... and J goes up
sprmHitSepYIU:
    jsr sprmShuI
    ldx sprmJ
    jmp sprmShdJ

//  The separation is the whole overlap plus one pixel of clearance, split
//  between the two balls. A ball pushed past a wall is put back by the next
//  frame's clamp, which also turns it round.
sprmSplit:
    clc
    adc #1
    sta sprmPenB
    lsr                          // half goes to I ...
    sta sprmPenA
    lda sprmPenB
    sec
    sbc sprmPenA
    sta sprmPenB                 // ... the rest to J
    rts

//  Move X's x (16-bit) right by sprmPenA (Shl: adds) / left (Shr: subtracts) ...
sprmShlI:
    lda sprmXL,x
    clc
    adc sprmPenA
    sta sprmXL,x
    lda sprmXH,x
    adc #0
    sta sprmXH,x
    rts
sprmShrI:
    lda sprmXL,x
    sec
    sbc sprmPenA
    sta sprmXL,x
    lda sprmXH,x
    sbc #0
    sta sprmXH,x
    rts
//  ... and J by sprmPenB.
sprmShlJ:
    lda sprmXL,x
    clc
    adc sprmPenB
    sta sprmXL,x
    lda sprmXH,x
    adc #0
    sta sprmXH,x
    rts
sprmShrJ:
    lda sprmXL,x
    sec
    sbc sprmPenB
    sta sprmXL,x
    lda sprmXH,x
    sbc #0
    sta sprmXH,x
    rts
//  y is one byte, so a separation is a plain add or subtract. It cannot leave
//  the play area by more than the overlap, and the next frame clamps it.
sprmShuI:
    lda sprmYI,x
    sec
    sbc sprmPenA
    sta sprmYI,x
    rts
sprmShdI:
    lda sprmYI,x
    clc
    adc sprmPenA
    sta sprmYI,x
    rts
sprmShuJ:
    lda sprmYI,x
    sec
    sbc sprmPenB
    sta sprmYI,x
    rts
sprmShdJ:
    lda sprmYI,x
    clc
    adc sprmPenB
    sta sprmYI,x
    rts

//  Exchange the x velocity of balls sprmI and sprmJ -- the exact elastic result
//  for two equal masses. The same in y for sprmSwapY.
sprmSwapX:
    ldx sprmI
    ldy sprmJ
    lda sprmVxF,x
    sta sprmS1
    lda sprmVxL,x
    sta sprmS2
    lda sprmVxH,x
    sta sprmS3
    lda sprmVxF,y
    sta sprmVxF,x
    lda sprmVxL,y
    sta sprmVxL,x
    lda sprmVxH,y
    sta sprmVxH,x
    lda sprmS1
    sta sprmVxF,y
    lda sprmS2
    sta sprmVxL,y
    lda sprmS3
    sta sprmVxH,y
    rts
sprmSwapY:
    ldx sprmI
    ldy sprmJ
    lda sprmVyF,x
    sta sprmS1
    lda sprmVyI,x
    sta sprmS2
    lda sprmVyF,y
    sta sprmVyF,x
    lda sprmVyI,y
    sta sprmVyI,x
    lda sprmS1
    sta sprmVyF,y
    lda sprmS2
    sta sprmVyI,y
    rts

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

sprmI:     .byte 0               // the collision loops' ball indices
sprmJ:     .byte 0
sprmDxLo:  .byte 0               // |x_i - x_j|, and the sign of the difference
sprmDxHi:  .byte 0
sprmDxSgn: .byte 0
sprmDySgn: .byte 0               // the sign of y_i - y_j ...
sprmADy:   .byte 0               // ... and its magnitude
sprmPen:   .byte 0               // a collision's overlap on the axis they met on
sprmPenA:  .byte 0               // ... split: how far ball I backs off ...
sprmPenB:  .byte 0               // ... and how far ball J does
sprmOrd:   .fill SPRM_BALLS, 0   // the ball ids in y order, for the pair walk
sprmUp:    .byte 0               // the pair walk's two balls ...
sprmLo:    .byte 0
sprmDn:    .byte 0               // ... and its row cursors
sprmRw:    .byte 0
sprmS1:    .byte 0               // the swap's parked velocity bytes
sprmS2:    .byte 0
sprmS3:    .byte 0

sprmHkCnt: .byte 0

//  The starting lattice: two rows of eight, 36 apart in x and 92 apart in y, the
//  lower row staggered half a step. No pair is closer than a ball's box, so the
//  first picture is legal and no collision has to be resolved at t=0. The
//  velocities below come from the ball's index, so no two move in step.
sprmXTab: .byte 30, 66, 102, 138, 174, 210, 246, 282
sprmYTab: .byte 64, 64, 64, 64, 64, 64, 64, 64
          .byte 156, 156, 156, 156, 156, 156, 156, 156

sprmVxTab:  .byte $30, $80, $C0, $60, $A0, $30, $C0, $60
sprmVxITab: .byte 2, 1, 1, 2, 1, 1, 2, 2
sprmVyTab:  .byte $50, $30, $90, $30, $60, $A0, $48, $88
sprmVyITab: .byte 1, 2, 2, 1, 2, 1, 1, 2

sprmPal: .byte 1, 7, 3, 10, 13, 5, 8, 15, 2, 14, 4, 6, 9, 11, 12, 1

sprmSheetName: .text "ball.spr"
               .byte 0
