# Writing a game on GordonOS

![sprmult: sixteen sprite balls on the VIC's eight hardware slots](img/sprmult.png)

This is the game developer's guide: what the machine offers you, what each option
costs, and how to put them together into something that plays well. It assumes you
can already build a task — if not, [tutorial.md](tutorial.md) takes you through your
first one, and [programmers-guide.md](programmers-guide.md) is the reference for every
call. This document is about *choices*: which of the facilities to reach for, in what
order, and where the machine will fight you.

Contents:

- [1. What you are working with](#1-what-you-are-working-with)
- [2. The kit, by what a game needs](#2-the-kit-by-what-a-game-needs)
- [3. Take a screen](#3-take-a-screen)
- [4. The loop](#4-the-loop)
- [5. Input](#5-input)
- [6. Moving things: the eight hardware sprites](#6-moving-things-the-eight-hardware-sprites)
- [7. More than eight: sprite multiplexing](#7-more-than-eight-sprite-multiplexing)
- [8. The frame hook: status bars, split screens, colour effects](#8-the-frame-hook-status-bars-split-screens-colour-effects)
- [9. Scrolling playfields](#9-scrolling-playfields)
- [10. Drawing the world](#10-drawing-the-world)
- [11. Text and the HUD](#11-text-and-the-hud)
- [12. Sound](#12-sound)
- [13. Data: levels, art, music, hi scores](#13-data-levels-art-music-hi-scores)
- [14. The frame budget](#14-the-frame-budget)
- [15. The pool budget](#15-the-pool-budget)
- [16. A skeleton to start from](#16-a-skeleton-to-start-from)
- [17. Patterns already solved in the tree](#17-patterns-already-solved-in-the-tree)
- [18. Traps that bite games](#18-traps-that-bite-games)
- [19. Before you ship](#19-before-you-ship)
- [20. See also](#20-see-also)

---

## 1. What you are working with

A 1 MHz 6510 with both ROMs banked out (all 64 KB is RAM), a 16 MB REU, one SID (a
second one optional, at `$DE00`), one VIC-II, and no disk — the REU image *is* the disk.
The kernel is preemptive and
round-robin: **your game is one task among twenty**, and it does not own the CPU, the
screen or the sprites — it borrows them while it is on screen.

Four properties shape every design decision:

- **The display is all bitmap.** The VIC stays in bitmap mode permanently; there is no
  character mode and no per-surface charset. Text is a glyph layer blitted over a
  bitmap, so "text" and "graphics" are the same surface and can be mixed freely. Hires
  is 320×200 with 8×8 cells; multicolour is 160×200 with double-width pixels and four
  colours per cell.
- **The screen is a REU surface, not memory.** Each task gets its own 10 KB surface
  (pixels + matrix), and the kernel blits the display owner's surface into the
  framebuffer when the display changes hands. **28 surfaces exist** and each task may
  hold up to 8. So a game can keep a title screen, the play area and a map screen
  loaded and flip between them at no drawing cost.
- **Sprites are a swapped resource.** Eight hardware slots, one register set — and the
  kernel keeps exactly one task's sprite state live: the displayed one. Yours travels
  with the display, so it comes back exactly as you left it.
- **The frame is the clock.** The display refreshes at 50.1 Hz (PAL) while the
  scheduler ticks at 59.2 Hz. Everything you animate must be driven by the frame
  counter, not the tick, or it will stutter no matter what you do.

---

## 2. The kit, by what a game needs

| A game needs | Use | Cost | Documented in |
|---|---|---|---|
| A screen of its own | `kAllocScreen` (mode + 4 colours), `kSwitchView` | 1 of 28 surfaces (10 KB of REU), ~1 frame to switch | [kernel.md](kernel.md) → *Screen Management* |
| Hires or multicolour play area | mode 0 / mode 1, `kSetGfxMode` to swap in place | none | [kernel.md](kernel.md), [lib-gfx.md](lib-gfx.md) |
| An overlay on the shell's screen (score, clock) | `kShareScreen`, `kTakeScreenOwnership` | none — shares the owner's surface | [lib-screen.md](lib-screen.md) |
| Up to 8 moving objects | `sprite.lib`: sheet, frame, position, the shadow | 1 pool page, per-call ~30–60 cycles | [lib-sprite.md](lib-sprite.md) |
| 9–16 moving objects | `sprmult.lib` on top of `sprite.lib` | 6 pool pages, several thousand cycles a frame | [lib-sprmult.md](lib-sprmult.md) |
| Collision detection | `kSpriteCollide` (per-pixel, hardware-latched) | ~20 cycles | [lib-sprite.md](lib-sprite.md) |
| A status bar, a split screen, a colour gradient | the frame hook + raster splits | ~300 cycles of hook, ~120 per split | [kernel.md](kernel.md) → *Frame state* |
| A scrolling playfield | per-task fine scroll + a coarse step behind the beam | ~0 in the kernel; your copy pass costs | [kernel.md](kernel.md) → *Frame state* |
| Drawing the world | `gfx.lib`: plot, line, box, fill, circle, ellipse, flood, glyphs | **a cell ≈ 550–700 cycles; a `kLine` holds SEI for its whole loop** | [lib-gfx.md](lib-gfx.md) |
| Text and numbers on screen | `kPrintCharAt` / `kPrintGlyphAt` (fixed cell), `kBlitChar` | ~550–700 cycles a cell | [kernel.md](kernel.md) → *Screen I/O* |
| A title screen | a `.bnr` custom-glyph banner, `banner <file> <row> <col>` | drawn once | [quick-start.md](quick-start.md) |
| Keyboard | `kReadKey` (edge), `keybHeld` (level), `kReadString` | cheap — but see the drain rule | [programmers-guide.md](programmers-guide.md) → *Keyboard Input* |
| Joystick | `joy.lib` — `kJoyCall`, `X` = port | 1 pool page, 99 bytes | [lib-joy.md](lib-joy.md) |
| A mouse pointer | `mouse.lib` (1351) — see `grpaint` | 1 pool page | [lib-mouse.md](lib-mouse.md) |
| Music | `sid.lib` — `kSidPlay` (blocking), `kSidHush` | 17 pool pages | [lib-sid.md](lib-sid.md) |
| Sound effects | voice 3 of a `.mus` tune, left HLT, driven by the game | none | §12 below |
| Level data, tile sets, long tunes | the REU filesystem (whole-file or fixed-size in place) | pool pages only for the buffers you hold | [kernel.md](kernel.md) → *REU Filesystem* |
| A scratch buffer | `kMalloc` / `kFree`, or the per-slot 4 KB REU workspace | pages; 4 KB of REU per slot, free | [kernel.md](kernel.md) → *kMalloc*, [memory-map.md](memory-map.md) |
| Hi scores that survive a reboot | a fixed-size record in the REU filesystem | 1 slot | [lib-filesys.md](lib-filesys.md) |
| A random number | `kRandom` | ~20 cycles | [kernel.md](kernel.md) → *Math* |
| Inter-task messages | `ipc.lib` byte and block channels, cooperative ownership, semaphores | 6 pool pages | [lib-ipc.md](lib-ipc.md) |

Everything on that list is available to an ordinary relocatable task. Nothing here is
a "system program only" facility.

---

## 3. Take a screen

A game owns a surface, draws into it, and takes the display with `kSwitchView`. The
prologue is short and every game starts with it — this is [bars.inc](../src/tasks/dynamic/bars.inc)'s:

```asm
game:
    lda #1                  ; 1 = multicolour, 0 = hires
    ldx #0                  ; border, bg0, bg1, bg2 -- the surface's palette
    stx kArg                ;   (in MC: bg0 = $D021, bg1/bg2 are matrix nibbles,
    stx kArg+1              ;    and colour RAM is the fourth colour)
    stx kArg+2
    stx kArg+3
    jsr kAllocScreen        ; C=1 = all 28 surfaces are in use
    bcs gameIdle            ; the polite failure: idle, don't die

    jsr kDisableCursor      ; a blinking cursor on a game screen is a bug
    lda #SYS_GETTID
    jsr syscall
    sta mySlot
    tax                     ; X = my slot, for the switch below

    php                     ; the live blink block is drawn INTO the
    sei                     ; framebuffer: erase it before the switch or it
    txa                     ; is baked into the shell's saved surface
    pha
    jsr kBlinkReset
    pla
    tax
    jsr kSwitchView         ; show my surface and take the display
    plp
```

Three rules that come from that prologue:

- **`kAllocScreen` can fail**, and a game that `jmp`ed into a busy loop without a
  screen would be invisible. Idle on `SYS_YIELD` instead (as `bars` does), so the
  shell stays alive and the player can `kill` you.
- **`kBlinkReset` before `kSwitchView`, inside `SEI`.** The block cursor is drawn into
  the framebuffer pixels, and the switch saves the framebuffer verbatim. Skip it and a
  phantom cursor comes back where the shell's was.
- **Exit, and you are done.** `SYS_EXIT` hands the display to another owner while your
  surface still exists and *then* releases it, so a game cannot leak one of the 28
  slots — and there is nothing to free on the way out. Do not call `kFreeScreen` at
  exit: freeing the surface while it is the displayed one leaves the display pointing
  at a slot that has gone back to the bitmap. A task that must free one early — to
  take a different screen — `kSwitchView`s away from it first.

**One surface or several?** A game that changes between title, play and map screens can
allocate up to 8 surfaces for itself and redraw nothing on a change — but each is
10 KB of REU and only 28 exist system-wide, so two screens (play + title) is the
comfortable budget, and a third only if the game really needs it. `grpaint` keeps one.

**Hires or multicolour?** Hires gives sharp 1-pixel detail and is monochrome *per
cell* (8×8 pixels share one ink and one paper); multicolour gives four colours a cell
but only 160 pixels across. For a puzzle or a text-heavy game, hires; for a
shoot-'em-up, MC. `kSetGfxMode` swaps a live surface between them, keeping the pixels
and the colours, which is how `grpaint` implements its MODE tile.

---

## 4. The loop

The whole performance contract is in these twelve lines:

```asm
gameLoop:
    lda frameCount          ; 8-bit and it WRAPS: compare for CHANGE only
    cmp lastFrame
    beq loopInput           ; not a new frame yet -- do nothing heavy
    sta lastFrame
    jsr gameUpdate          ; exactly once per displayed frame

loopInput:
    jsr gameReadInput       ; input is cheap and wants to be current
    jsr gameDrawHud         ; if it must be redrawn, share the frame's start
    lda #SYS_YIELD
    jsr syscall             ; keep yielding: gating on the counter is NOT
    jmp gameLoop            ;   a licence to spin on $D012
```

Why this shape:

- **`frameCount` is the display's clock**, incremented once per frame in the NMI
  below the picture. The scheduler tick is 59.2 Hz against a 50.1 Hz display, so a
  per-tick animation is sampled 1.18 times a frame: some frames show two steps, the
  next none. That is visible stutter, and no amount of speed arithmetic removes it.
- **Update once per frame, and integrate a fractional position** if objects move slower
  than 1 pixel a frame. Sampling at the frame rate fixes *unevenness*; a sub-pixel
  accumulator fixes *quantisation*. Smooth needs both.
- **Yield at the end of every pass.** The kernel is preemptive, but a task that spins
  on `$D012` without yielding still burns the whole machine whenever it is scheduled.
  `SYS_YIELD` costs a context switch (1,115–1,403 cycles; a task that stays costs
  38–174) and keeps the shell, the clock
  and any background task alive.
- **Do the expensive work early in the frame.** The frame service runs below the
  picture (raster 300 on PAL), so a task woken by a `frameCount` change has roughly
  250 rasters — 16 ms — before the bottom row is scanned. A HUD that takes a few
  hundred cells needs that runway; do it first, not last.

**State lives in your instance buffer, not in `kArg`.** `kArg` is a calling-convention
scratch: every kernel call writes it, it is per task, and it is saved and restored
across switches — so it survives a `yield`, but not any other call. Keep the game's
variables in the data area the loader copies for you (header field `+7` = data size)
and address it through `dataPtr`.

---

## 5. Input

### Keyboard

Two different questions, two different mechanisms:

- **"Is this key down right now?"** Read `keybHeld` (`$E214`, published in
  `src/tasks/kernel-data.inc`), a **level** the IRQ maintains: the current key's screen
  code, or `$FF` for none. There is nothing to drain and nothing to miss — but it only
  answers for the key that is held, so it cannot see two keys at once.
- **"What was pressed?"** Read the queue with `kReadKey`. It returns 0 when the queue
  is empty, which is the trap: **`kScanKeyboard` returns `$FF` for both an empty queue
  and a key-UP byte**, so a drain written as `loop: jsr kReadKey / beq done` stops at
  the first release and leaves every newer press behind it. Drain by **capacity — 16
  unconditional reads** (the ring holds 16, and every read consumes what it pops).

A typed key is a **screen code**, not PETSCII: the letters are `$01-$1A`, shifted
letters `$41-$5A`, and `'q'` in a `.text` string under `.encoding "screencode_mixed"`
is the same byte the key produces. So `cmp #'q'` is correct.

### Joystick

`joy.lib` (lazy, 1 page): `A` = `JOY_READ`, `X` = port (1 or 2) → `A` = the held
directions and fire, **1 = pressed**; `C=1` for a bad port or opcode. `X` and `Y` are
preserved.

```asm
    lda #JOY_READ
    ldx #2
    jsr kJoyCall
    tax                     ; keep the bits
    and #JOY_FIRE
    bne firePressed
```

**Only the display owner gets the stick** — a game running in the background reads 0,
which is exactly what you want (it cannot steer itself while the player is in the
shell).

### Mouse

`mouse.lib` reads a Commodore 1351 on control port 2 and returns signed deltas and the
two buttons; the machine's pointer device must be declared first (`mouse 1351`, which
the shipped images' `boot.bat` does). `grpaint` is the worked example: two sprites
stamping one arrow, position followed per displayed frame off `frameCount`.

---

## 6. Moving things: the eight hardware sprites

Eight is the hardware maximum, and all eight are yours — nothing is reserved. The
flow, once per game, is: **resolve the sheet, load a frame, set the colour, place it**.
After that a sprite moves by being placed again.

```asm
    ; once, at start-up -- NOT in the frame loop (1,000-3,000 cycles, SEI'd)
    lda #<sheetName         ; a file of consecutive 64-byte frames
    sta kPtr
    lda #>sheetName
    sta kPtr+1
    lda #0                  ; sprite 0
    jsr kSpriteSheet        ; C=1: not found / not the display owner
    lda #0
    ldx #3                  ; frame 3
    jsr kSpriteFrame        ; C=1: no sheet, or not the display owner
    sprColour(0, WHITE)     ; the macro writes the shadow through kSpriteReg
    sprOn(%00000001)        ; enable sprite 0  ($D015)

    ; every frame -- place it
    ldx #0                  ; sprite
    lda xLo                 ; x low byte
    ldy yPix
    clc                     ; C = x high bit: SEC when x >= 256
    jsr kSpritePos
```

Six facts that decide how you use them:

1. **You write a shadow; the kernel publishes it once a frame** in the vertical blank,
   below the picture. There is no bad moment to call `kSpritePos` and nothing to wait
   for — but the effect appears at the next frame boundary, so there is up to one frame
   of latency. Do not poll `$D012` to "hit" the frame.
2. **The commit rewrites `$D000-$D02E` every frame.** A task that pokes the sprite
   registers itself gets them overwritten; the shadow is the only interface.
3. **Coordinates are display-window coordinates**: the 40-column window's left edge is
   sprite x = **24** and the right edge 344, so a 24-pixel sprite lives in x = 24…320.
   Vertical needs no offset — y = 50 is the window's first line. Y is 8-bit; X has a
   ninth bit carried in the **carry** of `kSpritePos`.
4. **Animation is by frame index or by position.** `kSpriteFrame` writes a slot wherever
   the beam is, so rewriting a *visible* sprite's frame can split it for one line of the
   frame. Position animation (moving, mirroring by a `kSpriteReg`/frame swap at a
   boundary) is always safe; frame-per-frame loading is the one thing here that can
   visibly tear. A game that animates through frames should do it at the frame
   boundary, and can pre-load the next frame into a spare slot.
5. **Collision is per-pixel and hardware-latched.** `kSpriteCollide` returns A =
   sprite-sprite mask (`$D01E`), X = sprite-background mask (`$D01F`), and **clears
   both**, so a collision is reported to exactly one reader. A shaped sprite collides
   where it is *drawn* (a ball's empty corners do not collide). What the register cannot
   give you is **the pair** — with more than two sprites enabled, `maskA & maskB` is a
   heuristic — and it gives no geometry, so a game that needs to know *which* two hit
   tests its own boxes for the pair once the mask says something happened.
6. **The five control bytes are bitmasks over all eight slots**, one byte each: enable,
   y-expand, priority, MC mode, x-expand — plus the two MC colours. Use the macros
   (`sprOn`, `sprPriority`, `sprMode`, `sprXExpand`, `sprYExpand`, `sprMcColour`), pass
   the mask you want, and keep it: the shadow is a sink and nothing reads it back.
   `grknoid`'s paddle is `sprXExpand` — a 24-pixel sprite stretched to 48.

**Two sprite tasks can coexist**, because state is saved and restored with the display;
a task that is not displayed is simply not installed, and comes back to the art it
left. Nothing to claim, nothing to re-assert.

---

## 7. More than eight: sprite multiplexing

`sprmult.lib` (lib 12, **eager**, 6 pool pages) draws **up to 16 virtual sprites on the
eight hardware slots**: it sorts them by y, splits the ones that overlap into parts,
and re-parks the slots down the screen behind the beam at raster splits it schedules
from your frame hook. The art still comes from `sprite.lib` — declare both.

```asm
    ; set-up: art through sprite.lib, as above
    ; per virtual sprite: place, colour, image slot
    ldx #0                  ; virtual sprite 0-15
    lda xLo
    ldy yPix                ; 52..249 -- above 52 it is not scheduled
    clc
    jsr kSpriteVPos         ; C=1: out of range, or not the display owner

    lda #0                  ; virtual sprite
    ldx #WHITE              ; colour
    ldy #3                  ; image slot 0-7 (one of the frames you loaded)
    jsr kSpriteVLook

    ; once a frame, after moving them
    lda #<myHook            ; your own frame hook, or 0 for none
    sta kPtr
    lda #>myHook
    sta kPtr+1
    jsr kSpriteVUpdate      ; C=1: not the display owner

    ; on the way out
    jsr kSpriteVOff         ; ALWAYS -- never exit with the hook registered
```

The one number that matters is the **reuse window**: two virtual sprites can share a
hardware slot only if their y differ by **38 lines**. So **at most eight may lie within
any 38-line window** — a ninth cannot be drawn by any plan, because it would need a
ninth slot. That is the pigeonhole, not a planner weakness. Measured on the demo's
original motion, 18% of frames had a sprite that no slot could take; with elastic
collisions (which keep the balls apart) four runs of 16 balls went 100,000 frames each
with zero dropped sprites.

So the design rules for a multiplexed game:

- **Keep the movers apart.** Collision, repulsion or a spawn rule that keeps at most
  seven or eight inside any band is what makes 16 drawable. A game that cannot
  guarantee it should use six or seven objects, or expect an occasional one-frame
  dropout — which is invisible next to motion and is back as soon as the group spreads.
- **A dropped sprite is one frame missing**, never a crash or a torn band: the plan is
  published into a second bank and flipped whole.
- **One multiplexing task at a time.** The virtual sprites and the schedule are one copy
  in the library, not per task; a second multiplexer moves the first one's sprites.
- **Keep hires and MC virtual sprites in different slot columns**: the MC-mode,
  priority and expansion bytes are per hardware slot, so they follow the sprite that
  passes through, not the virtual sprite.
- **`kSpriteVUpdate` costs several thousand cycles** — it is the frame's single biggest
  cost. Call it once per frame, not twice (a second call in the same frame is skipped),
  and pass the **same chain pointer** every time: the multiplexer publishes it only when
  it changes, and a change holds the rest of that frame's bands.
- **A chained hook** (yours, called by the multiplexer at every event) must not write
  `splitLineLo/Hi`, must not touch the sprite registers, and has only 2 bytes of stack
  left.

If you need eight or fewer, use `sprite.lib` alone: the multiplexer's six pages and per-
frame sort buy nothing.

---

## 8. The frame hook: status bars, split screens, colour effects

A task's **frame hook** is its own code, run from the NMI: once per displayed frame
(`X = 0`, below the picture) and again at every raster line it asks for (`X = 1, 2, …`).
It is the only way a task can write VIC registers itself, and it is what makes a
status bar, a split screen or a per-scanline gradient possible.

```asm
    ; register it (once) -- high byte 0 FIRST so the NMI never sees half an address
    ldx mySlot
    lda #0
    sta taskHookHi,x
    lda #<myHook
    sta taskHookLo,x
    lda #>myHook
    sta taskHookHi,x

myHook:                     ; X = the event, in NMI context
    cpx #0
    bne split
    lda #BLACK              ; the frame: colours for the top of the picture
    sta $d020
    sta $d021
    lda #120                ; and ask for a split at line 120
    sta splitLineLo
    lda #0
    sta splitLineHi
    rts
split:
    lda #RED                ; a split: change the border, ask for nothing more
    sta $d020
    rts
```

What a hook may do, and what it may not:

- **VIC registers and your own bytes only.** The fine scroll registers `$D011`/`$D016`,
  `$D020-$D026`, and — at a **split** — the sprite registers. No kernel call, no
  library, no zero page (it belongs to whichever task was interrupted), no `kArg`, no
  REU registers, no CIA.
- **About 300 cycles and 4 bytes of stack** per call. The kernel cannot stop a hook that
  loops; a hook that overruns eats the machine.
- **Lines 0–255 (PAL), 14–255 on NTSC**, each below the one before, and **consecutive
  splits at least 8 lines apart** to be timed. A line the kernel cannot arm in time is
  called from the same NMI instead of being dropped, so a chain of near splits catches
  up — but ask for lines in order down the frame.
- **Ask two lines early and wait for `$D012`** if you need a clean edge: a split's NMI
  starts within a few cycles of its line, but a bad line in the entry costs 40 cycles,
  so a write made as soon as the hook runs lands part-way across the line at a
  different place every frame — a ragged edge. `bars` and `ticker` both ask early and
  spin on `$D012` inside the hook for exactly this reason.
- **A split's writes are yours to undo**: a later split puts them back, or the frame
  call sets the values for the top of the next frame.

Costs: each split is ~120 cycles of NMI plus ~130 for `splitArm`, plus your hook.
Twenty splits a frame is fine; a hundred is not. `bars` draws 17 bands a frame
(`run bars`), and `ticker` uses one split to turn the fine scroll off for its status
band.

**The frame hook is also the cheapest way to get frame-exact pacing** for something
that must happen at the same moment of every frame — an animation step, a colour cycle,
your own sound driver — without waking the task at all.

---

## 9. Scrolling playfields

There is no hardware scroll, and you do not need one: the kernel applies each task's
own **fine scroll** bits to `$D011`/`$D016` once a frame, and a coarse step (moving the
picture a whole cell) is a copy you do behind the beam.

```asm
    ; the fine scroll: a task writes its own entry in the published table
    ldx mySlot
    lda xFine               ; 0-7
    sta taskFineD016,x      ; bits 0-2 = X scroll, bit 3 = 40 columns
    lda yFine
    sta taskFineD011,x      ; bits 0-2 = Y scroll, bit 3 = 25 rows
```

Two demos are the templates:

- **`ticker`** (`run ticker`, `run ticker v`) — a long message scrolling a pixel a
  frame across the whole screen, shifting the picture one cell every eighth frame, with
  a raster split turning the fine scroll off for its status band.
- **`pan`** (`run pan`, `run pan h`, `run pan v`) — a 640×400 picture in the REU
  filesystem, with the screen a window on it that moves a pixel a frame and bounces off
  the edges.

Both do the coarse step the same way: **wait until the beam has passed the row you are
about to write**, and re-test that the display is still yours under `SEI` before
writing. The picture is never moved while it is being scanned.

For a character-cell game the alternative is to scroll by redrawing — if the playfield
is a matrix of glyph cells, a full-screen redraw is 1,000 cells and cannot fit in a
frame. Scroll a *band* instead, or pre-render the map into a surface and blit it.

---

## 10. Drawing the world

`gfx.lib` (eager, declare `libMask` bit 2) is the drawing kit: `kPlot`, `kLine`,
`kBox`, `kFillBox`, `kCircle`, `kEllipse`, `kFloodFill`, `kGetPixel`, `kClearBitmap`,
`kSetGfxColor`, and pixel-positioned glyphs (`kGfxChar`/`kGfxString`). It always acts on
the **calling task's own surface**, displayed or not — drawing to a background surface
lands in its REU slot and appears when you switch to it.

What decides your art style:

- **A pixel's colour is its CELL's colour, not the pixel's.** In hires a cell shares one
  ink and one paper nibble, and the shapes — `kLine`, `kBox`, `kFillBox`, `kCircle`,
  `kEllipse`, `kFloodFill`, the glyph calls — write **pixels only**: a line drawn in
  colour 5 shows in whatever ink its cells already carry. So pre-fill the matrix
  (`kFillMatrix`) with the palette each region should use, and draw inside it.
  `kPlot` is the one exception: a hires *set* also writes the cell's ink nibble as
  `(colour << 4) | paper`, so plotting in a new colour recolours that 8×8 cell (a
  clear touches pixels only). In multicolour the pixel's 2-bit value selects one of
  four sources — `$D021`, matrix high nibble, matrix low nibble, colour RAM — and
  `kPlot` writes the pixel alone, so a game that wants a mark in a *new* MC colour
  claims the cell's nibble itself (`grpaint`'s `gpClaim` is the worked example).
- **Pre-fill the matrix and colour RAM once** (`kFillMatrix` with a packed
  `(v1<<4)|v2` byte, `kFillColorRam` with the fourth colour) and keep the palette of
  each cell stable; then drawing is plotting.
- **Cost is per pixel and SEI-bound.** `kLine`/`kBox` walk pixel by pixel with
  interrupts disabled for the whole loop, so a long line stalls the scheduler — and on
  a *background* surface every pixel is a read-modify-write DMA. Draw in short runs,
  and do the heavy pass while the game is not on screen if you can.
  `kFillBox` is the exception: on a **displayed hires** surface it fills whole bytes,
  so a full-screen clear is milliseconds rather than seconds.
- **Clip regions yourself.** A single pixel off the canvas is dropped safely, but a
  routine that names a *region* of pixels (a brush blob, a glyph box, a sprite-shaped
  stamp) must clip its own coordinates: off-canvas arithmetic is not a kernel concern.
- **XOR is the preview trick.** `kSetGfxColor` selector 4 sets a mode byte the pixel
  writers honour: with it non-zero, a shape drawn twice comes off the picture again, so
  a live preview needs no copy of the surface. It is kernel state — set it, draw, clear
  it — not per task.
- **Keep the model in RAM, not on the screen.** `gortris` keeps its 10×20 board in the
  task image and treats it as the authority; collision is a board lookup, not a screen
  read. Reading pixels back costs `kGetPixel`; reading *cells* back needs the per-
  surface char shadow (`kSetCharShadow`, then `kCharAt`/`kReadRow`).

---

## 11. Text and the HUD

Text is a glyph layer: `kPrintChar`/`kPrintString` at the cursor, and the **fixed-cell**
writers (`kPrintCharAt`, `kPrintGlyphAt`, `kBlitChar`, `kBlitCharRev`) which write one
cell and do not advance, wrap or scroll — safe at `(39,24)`, the last cell of the last
row, where a cursor-carrying writer would scroll the picture a row.

Three costs and rules that shape a HUD:

- **A cell costs ~550–700 cycles** — `kBlitChar` fetches the glyph from the REU font
  (an 8-byte DMA plus 24-bit offset arithmetic) every time. **About 30 cells is a whole
  PAL frame.** Merge small fields, and never redraw a field that did not change.
- **Draw fields at fixed width with space padding**, never clear-then-draw. A clear pass
  is a visible image: a cell row is scanned on known rasters, so erasing a bar shows an
  empty bar while the digits go in.
- **A cursor-carrying write into the last cell of the last row scrolls the surface.**
  Use `kPrintCharAt`/`kPrintGlyphAt` for anything at row 24.

The design consequences:

- **Prefer a raster split to a redraw** for anything that changes often (see §8): a
  status bar that is drawn once and split-shifted costs nothing per frame.
- **Prefer pre-rendered `.bnr` banners** for title screens: a custom-glyph banner is
  drawn once from a file.
- **Keep numeric fields short and local.** A score that changes every frame wants a
  fixed 6-digit field rewritten in place, not a line re-printed.
- **`kSetScrollRegion`** narrows what scrolls, which is how a text-mode game keeps a
  fixed header/footer while its log scrolls. Remember the last-cell rule still applies
  inside the region.

---

## 12. Sound

`sid.lib` is the whole music story: `kSidPlay` plays a COMPUTE!'s Enhanced Sidplayer
`.mus` tune, `kSidHush` silences it, and **one tune at a time owns the SID**.

- **`kSidPlay` blocks** — politely: it sleeps `delay` scheduler ticks per jiffy, so the
  game keeps running. That means a game plays music from a **thread child**, not its
  main loop: spawn the child with `SYS_THREADSPAWN`, give it its own ZP window
  (`kArg+6`/`kArg+7` = base and length — the 9-byte window `sidplay.tsk` declares), and
  let it call `kSidPlay`. `gortris`, `grknoid` and `godzi` all do exactly this.
- **Set every input byte on every call.** `kArg` = delay (1 = the tune's written tempo,
  scaled by the machine's speed), `+1` = repeats (0 = forever), `+2` = octaves
  (**+1 is one octave *down***), `+3` = semitones (keep within ±12), `+4/+5` = jiffies
  to fast-forward silently. Unset bytes are whatever the last kernel call left there.
- **Hush before you die.** `kill` silences the SID for a task that declared `sid.lib`,
  but a game that exits normally should `kSidHush` (or let the child's `kSidPlay`
  return) so nothing drones over the shell. Reap the child before you exit.
- **Transposing for a game's mood is `kArg+2`.** `+1` there is one octave down; the
  library has already compensated for the machine's speed, so pass 0 for "as written".

### Sound effects, and the third voice

A `.mus` tune plays three voices; a game wants a fourth for effects. **The way to get
one is to leave the tune's third voice unused — HLT it from its first row.** The
player keeps a per-voice status byte (`SID_STATUS`), and a halted voice's bit is
cleared and its registers are then skipped for the rest of the pass, so voice 3's
oscillator, pulse width, envelope and gate (`$D40E-$D414`) are never written and are
yours. Two bundled tunes already ship that way — `syncmod` and `thetune` — and
`python tools/gen-mus.py --decode music/syncmod.mus` shows the shape: voice 3 is a
single `HLTx1` pair.

**`3-O` looks like the command for this and is not.** It exists ([musedit](musedit.md)
offers it as the `3-O` mnemonic; the file format calls it *Voice 3 Off*, opcode `$01`
with the pattern `c011`), but it does one thing: it sets or clears **bit 7 of
`$D418`**, the SID's *voice-3 disconnect*. It does not halt the voice and it does not
free its registers. So the two are opposites of what they look like:

- `3-O 0` (the default) leaves voice 3 **connected to the mixer** — what you want for
  audible effects on that voice.
- `3-O 1` **disconnects** voice 3 from the output entirely, whatever the game writes to
  it. Its real use is the classic 4-bit digi trick, where the game drives `$D418`'s
  volume nibble as a sample — and that is not available while a tune plays, because
  the player rewrites `$D418` from its own byte on **every tick** (masked to volume 0
  during a fast-forward). A digi player needs the tune hushed first.

So: keep the third voice HLT, keep `3-O` off, and drive voice 3 from your game.

- **Never fight the player for `$D418`** (volume, filter select, voice-3 disconnect) or
  for voices 1–2: the player owns them while it plays.
- **Set every voice-3 register you use**, every effect: `$D40E`/`$D40F` frequency,
  `$D410`/`$D411` pulse width, `$D412` control (gate/waveform), `$D413`/`$D414` ADSR.
  Gate a short note by writing control with the gate on, then off a few frames later
  — or run the gate from the frame hook, which costs no task time at all.
- **Expect a hush to silence it.** `kSidHush` — and killing a task that declared
  `sid.lib` — writes 0 to all three voices' **control** registers (gate off) and to
  their frequency high bytes, so whatever the game was sounding on voice 3 goes quiet;
  the ADSR, pulse width and frequency low bytes it set are left alone. Re-gate the
  effect on the next SFX. The `sidrst` command is the heavier one: it zeroes all 25
  writable SID registers (`$D400-$D418`).
- **Keep the effect short.** Voice 3 shares the SID's single filter with the music; a
  loud low effect will take the filter with it.
- **`FLG` is the sync hook**: a tune can publish a flag byte the task reads
  ([lib-sid.md](lib-sid.md) → *The tune's flag*), which is how an effect can land on
  a beat without the game counting frames.

A software sample player (a 4-bit digi) is the one thing that cannot coexist with a
tune, for the `$D418` reason above; it is a `kSidHush`-then-own-the-chip design, and
the frame hook is the only place it can run at a fixed rate.

---

## 13. Data: levels, art, music, hi scores

The REU filesystem is the disk. Two shapes, and picking the right one matters:

| Shape | Use for | Calls |
|---|---|---|
| **Whole file** | tile art, level files read once, tunes loaded into RAM | `kReuFindFile` → `kReuLoad`; write with `kReuDelete` + `kReuSave` |
| **Fixed-size record, read/written in place** | hi scores, save games, a level edited and written back | `kReuCreate` once, then `kReuOpen` (a 5-byte record) + `kReuReadAt`/`kReuWriteAt` |

Rules that save you a debugging session:

- **Names are 1–11 characters including the extension**, stored as screen codes and case
  sensitive. A game's own files want a short base name (`gt.hi`, `lev1.dat`). v1 basenames
  are globally unique and task file calls take **bare names** using the flat unique-name
  lookup (first live match in directory slot order; cwd and `path.cfg` are not consulted).
  `kReuCreate`/`kReuSave` create at the filesystem **root** and `kReuRename` preserves an
  existing entry's parent. Apps that save files patch the created entry's parent to their
  task cwd (the shell's cwd at launch), so a new/recreated file lands in the folder the
  shell was in when the app was started; writing a fixed-size file in place keeps it in
  whatever folder it already occupies.
- **A zero-length file cannot exist**, and **`del` only tombstones** — the space comes
  back when `compact` runs. A game that saves repeatedly should write **in place**
  (`kReuWriteAt`) rather than delete-and-save, or it will grind the filesystem into
  tombstones.
- **A write past EOF is rejected** (code 7); read clamps at EOF. Check the carry.
- **Data the game does not want in a file** — a tile map it generates, a scratch buffer
  — can go in `kMalloc` (page-granular, preserved across eviction) or in the
  **per-slot 4 KB REU workspace** at `REU_WS_BASE ($F80000) + slot × $1000`, which is
  zeroed when your slot is spawned and needs no call at all: compute the address from
  your own tid.
- **Sprite sheets and the font are files too.** `ball.spr` is a flat run of 64-byte
  frames; `gordon.fnt` is the machine's font, loaded by `boot`.

For sound, prefer `mulib`'s streaming config (mode 1) over loading a whole tune if the
tune is large: a RAM buffer costs `ceil(size/256)` pool pages, and the config pages the
file in from the FS three 256-byte windows at a time.

---

## 14. The frame budget

A PAL frame is 19,656 cycles, 50.1 times a second. Here is what the kit takes out of it,
with the numbers this tree measured or documented:

| Work | Cycles | Note |
|---|---|---|
| A context switch | 1,115–1,403 | a yield, or the tick switching away; a task that stays costs 38–174 |
| `irqHandler` up to the switch | 214–394 | every tick, whatever the task is doing |
| Sprite commit (8 sprites) | small, in the NMI | below the picture, hard deadline at line 30 |
| Each raster split | ~120 + ~130 + your hook | the hook itself must stay under ~300 |
| `kSpriteVUpdate` (16 virtual sprites) | several thousand | once a frame; the single biggest item |
| One glyph cell (`kPrintChar`) | **715** | of which `kBlitChar` 236, and 214 for the font's 8-byte DMA |
| `kPlot` (displayed) | ~100 | each pixel; MC is similar |
| `kLine`/`kBox`, displayed | ~120 a pixel, **SEI held** | a 100-pixel line stalls the scheduler |
| `kFillBox`, displayed hires | a row per byte-write | the fast way to clear |
| A background-surface draw | a read-modify-write DMA per pixel | avoid in the frame loop |
| `kSpriteSheet` | 1,000–3,000 | at start-up only |
| `kReuToC64`/`kReuFromC64` | the CPU is halted for the transfer | sent in 1 KB pieces, so no piece holds the NMI past the frame's invisible lines |

The budget is the reason for the order of work in §4: **update the model (cheap), place
the sprites (cheap), then draw** — and draw as little as the design allows.

`tools/measure-cycles.py` measures a kernel path under py65 and compares it against
`tools/cycle-ceilings.json`; if you add a hot path to the kernel, that is where its
number goes.

---

## 15. The pool budget

The pool is **115 pages** (`$5300-$C5FF`, 256 bytes each) and it holds everything:
task code, library code, `kMalloc` blocks. Libraries load from the top down, tasks
from the bottom up.

A game's live footprint is its **code plus the libraries it holds while alive** — the
eager ones its `libMask` names, and any lazy one its own code calls early. That is what
`tools/check-pool-budget.ps1` checks, and it is worth knowing what the tree's own
programs cost:

| Task | Pages | What it holds |
|---|---|---|
| `grpaint` | 68 | 31 code + `gfx.lib` 25 + `sprite.lib` 1 + `mouse.lib` 1 + the filesystem halves (2 + 8) |
| `sprmult` | 13 | 6 code + `sprite.lib` 1 + `sprmult.lib` 6 |
| `ticker` | 7 | 7 code, no library |
| `pan` | 3 | 3 code, no library |
| `basic` | 107 | 64 code + eager libraries + a working file — **8 pages of margin** |
| `musedit` | 107 | — 8 pages of margin |

So a game with `gfx.lib` (25), the filesystem halves (10), `sprite.lib` (1) and
`sprmult.lib` (6) has spent **42 pages before writing a line of its own** — leaving
~73 for code, which is a large game by C64 standards but not unlimited. Three levers:

- **`gfx.lib` is the expensive one.** A game that only needs sprites and text can skip
  it entirely (that is what `sprmult` and the games' HUDs do — the kernel's glyph layer
  is resident).
- **Code page boundaries matter**: a task's footprint jumps a page when its code crosses
  256 bytes, so keep a task clear of a boundary when the page is not affordable.
- **Overlays** take a game past the pool entirely: code it does not run all the time stays
  in the REU and comes in when it is reached (below).

### Bigger than the pool: overlays

A game rarely runs all of its code at once. The title screen, each level's logic, the
cut scenes, the hi-score entry and a level editor take turns, and an
[overlay](writing-relocatable-tasks.md#16-overlays) lets each of them live in the REU
until it is reached. The game reserves one **window** inside its own code, the size of its
largest overlay, and `overlay.lib` ([lib-overlay.md](lib-overlay.md)) copies an overlay into
it — relocated, ready to run — when an entry stub asks for it. The game's footprint is then
its resident code, the window, and `overlay.lib`'s 5 pages, however much code the overlays
hold in total.

How big that can be: up to **ten overlay files of 64 KB each** (`<game>.ovl`,
`<game>.ov1` .. `<game>.ov9`), up to 31 overlays, each up to 4 KB (the window). A game
that keeps a 4 KB window and ~6 KB of resident engine can carry ~120 KB of level and screen
code — about six times the ~73 pages its libraries leave in the pool for code.

How to cut a game into overlays:

| Resident (never in an overlay) | In overlays |
|---|---|
| the main loop and everything it calls every frame | the title and attract screens |
| the frame hook, the raster-split hooks, the music child and anything a thread child reaches | each level's set-up, its special enemies, its scripted events |
| the state the overlays share: scores, lives, the player, the sprite tables | cut scenes, the game-over and hi-score screens, the name entry |
| the entry stubs and the overlay manager's glue | a level editor, a settings screen, a help screen |

- **A change costs a few thousand cycles** — ~4,400 for a 363-byte overlay with 48 fixups —
  so change at a screen or a level change, never inside the play loop. Two overlays a game
  alternates between every frame is the wrong cut.
- **An overlay keeps no state.** It is reloaded from its file every time it comes back, so a
  level's counters live in resident code or in the REU workspace, not in the overlay.
- **Nothing outside the main thread enters an overlay**, so the music child and every hook
  stay resident.
- **Level data is not code**: a level's map, graphics and tunes already stream from the
  filesystem or wait in the REU workspace (sections 13 and 15). Overlays are for the code
  that handles them.

`ovltest.com` is the working example (three overlays in two files); §16 of the task guide
walks through the manifest, the manager and the stubs.

`kMalloc` blocks and the per-slot 4 KB REU workspace are the answers to "where does this
buffer live" — a big work area belongs in REU, not in the pool.

---

## 16. A skeleton to start from

An annotated starting point that assembles into a real task: header, screen, sprites,
frame hook, input, exit. It follows `bars.asm`/`bars.inc`'s shape, which is the smallest
complete example in the tree.

```asm
// ==========================================
//  mygame.asm -- a game task
// ==========================================
.encoding "screencode_mixed"

.const MG_ZP_BASE = $02           // the ZP your task declares (never $F0 or above)
.const MG_ME      = MG_ZP_BASE+0  // this task's slot
.const MG_LAST    = MG_ZP_BASE+1  // frameCount when we last updated
.const MG_ZP_LEN  = 2

mgBinStart:
    .word HDR_MAGIC               // +0  magic -- ALWAYS via the constant
    .byte KF_RELOCATABLE          // +2  flags (add KF_TAKES_ARGS for a command line)
    .word $5000                   // +3  nominal origin, page aligned
    .word mgEnd - mg              // +5  code size (the entry label FIRST in the body)
    .byte 8, MG_ZP_BASE, MG_ZP_LEN// +7  data size, ZP base, ZP len
    .word (1<<LIB_SPRITE)|(1<<LIB_GFX)  // +10 libMask: eager libs loaded at spawn
    .byte 0                       // +12 libMask high byte
    .byte mgNameEnd - mgName      // +13 name length
mgName:
    .text "mygame"
mgNameEnd:
    .word 0                       // fixup_count   (the build writes these)
    .word 0                       // fixup_offset
    HeaderTail(mgBinStart)

.import source "mygame.inc"
.label mgEnd = *
```

```asm
// mygame.inc -- the game itself
mg:
    lda #0                        // hires
    ldx #0                        // border, bg0, bg1, bg2
    stx kArg
    stx kArg+1
    stx kArg+2
    stx kArg+3
    jsr kAllocScreen
    bcc mgHave
mgIdle:
    lda #SYS_YIELD                // no surface: idle, stay killable
    jsr syscall
    jmp mgIdle
mgHave:
    jsr kDisableCursor
    lda #SYS_GETTID
    jsr syscall
    sta MG_ME
    tax
    php
    sei
    txa
    pha
    jsr kBlinkReset               // erase the live cursor block first
    pla
    tax
    jsr kSwitchView               // show my surface, take the display
    plp

    jsr mgLoadArt                 // kSpriteSheet + kSpriteFrame, once
    jsr mgInstallHook             // taskHookLo/Hi = mgHook
    lda frameCount
    sta MG_LAST

mgLoop:
    jsr mgInput                   // cheap, every pass
    lda frameCount
    cmp MG_LAST
    beq mgYield
    sta MG_LAST
    jsr mgUpdate                  // the model, once per frame
    jsr mgPlace                   // sprite shadow / kSpriteVPos
    jsr mgDraw                    // as little as possible
mgYield:
    lda #SYS_YIELD
    jsr syscall
    jmp mgLoop

mgQuit:
    ldx MG_ME
    lda #0
    sta taskHookHi,x              // no hook while we tear down
    ; multiplexing?  jsr kSpriteVOff here -- and declare sprmult.lib to call it
    lda #SYS_EXIT
    jsr syscall                   // never returns: the kernel hands the display on
                                  // and releases the surface

mgInput:
    lda keybHeld                  // a LEVEL: the key down right now
    cmp #'q'
    beq mgQuit
    rts
```

The rest of a game is `mgUpdate` (integrate positions in 8.8 fixed point), `mgPlace`
(write the shadow), `mgDraw` (draw only what changed), and `mgHook` if you want splits.
The bundled games are the reference for each: `gortris` for a board + hi scores +
music thread, `grknoid` for sprites + a glyph wall + attract screens, `godzi` for
composing a sprite out of two slots, `sprmult` for the multiplexer, `ticker`/`pan` for
scrolling, `bars` for splits, `grpaint` for pixel work and XOR preview.

---

## 17. Patterns already solved in the tree

| Pattern | Read | What to lift |
|---|---|---|
| Board game with a fixed grid | `gortris` ([guide](gortris.md)) | model-in-RAM board, rotation tables, line scoring, hi-score entry under the cursor |
| Breakout/Arkanoid | `grknoid` ([guide](grknoid.md)) | sprite paddle with X-expand, a wall of glyph cells, 8.8 fixed-point ball, attract screens |
| Two-slot sprite composition | `godzi` | one 24×21 sprite made of two hardware sprites, priority to decide who wins |
| 16 objects on 8 slots | `sprmult` | the schedule, the 38-line rule, collisions that keep sprites apart |
| Smooth text scroll | `ticker` | fine scroll + coarse step behind the beam + a split status band |
| Picture panning | `pan` | a large picture in the REU as a window on the screen |
| Colour bands / split screen | `bars` | the frame hook, 17 splits a frame, the ask-early-then-wait recipe |
| Paint program with tools | `grpaint` ([guide](gordonpaint.md)) | pixel marking, XOR preview, undo ring, `.pic` I/O |
| Music in a game | `gortris` | thread child + `kSidPlay`, hushed when the display is lost |
| Hi scores | `gortris` | a 30-byte fixed-size record, written in place |

---

## 18. Traps that bite games

1. **You only own the machine while you are displayed.** Every sprite call, the joystick
   and the frame hook return nothing / are inert for a background task. A game that is
   F-keyed away must pause cleanly (or keep its model running and draw on return) rather
   than assume it is being drawn.
2. **Never poke `$D000-$D02E`.** The commit rewrites them every frame from the shadow.
   The one exception is inside a **raster split**, which is how multiplexing works.
3. **Never call the kernel from a frame hook.** No `kArg`, no ZP, no REU registers, 4
   bytes of stack, ~300 cycles. A hook that calls out is a machine hang.
4. **`kArg` is not your state.** Every kernel call writes it. Keep game variables in your
   instance buffer, indexed through `dataPtr`.
5. **Zero page is a contract.** `$02-$EF` is yours if you declare the region in your
   header; `$F0` is the kernel's; `$F1-$FF` belongs to the scheduler and the IRQ. Declare
   `zp_base`/`zp_len` and the scheduler saves and restores it for you.
6. **Animation must be driven by `frameCount`, never by the tick** — and never by
   spinning on `$D012` without yielding.
7. **A typed key is a screen code**, and a key drain must read all 16 slots or it stops
   at the first key release.
8. **`kSpriteFrame` can tear a visible sprite.** Load frames at a boundary, animate by
   position, or accept the one-line artifact.
9. **Freeing the screen while you own the display blanks it.** Exit instead: the exit
   hands the display over first and then frees the surface. A free you make yourself is
   the case that needs `kSwitchView` away from the surface first.
10. **`kill` and `pause` exist, and eviction is real.** A game worth keeping on screen
    can declare `KF_NOT_EVICTABLE` (`gortris`, `grknoid`, `godzi` do) — but pinned means
    the pool must always hold it, so only pin what you must.
11. **A `BRK` kills whatever task is running**, not the one that caused it. A crash in
    your game is your game dying; nothing else is protected.
12. **A thread child must be reaped before you exit**, and a thread child runs *your*
    code pages — it must not outlive them.
13. **`kLibHold` is one-way.** Releasing `sprite.lib` with it freezes your sprites for
    good (eager libraries have no reload path); releasing `sid.lib` while a hook or a
    child is inside it is worse. Release only what you are finished with, and never the
    multiplexer while it is multiplexing.

---

## 19. Before you ship

- `tools/build-tasks.ps1` passes, including `check-pool-budget.ps1` (footprint) and
  `check-lib-declares.py` (every library entry you call is in your `libMask`).
- The header is honest: `TASK_ABI` comes from the build, `KF_RE_RUNNABLE` only if two
  copies fit in the pool, `KF_TAKES_ARGS` if you parse a command line, and every field
  the startup path does not set is explicitly zeroed (an argument byte is left in your
  instance buffer's first 64 bytes when `KF_TAKES_ARGS` is set).
- **Play it on the machine**, not just in your head: start it, F-key away and back, let
  the shell run something else, `ps` it, `kill` it, run it twice (if re-runnable), and
  check the music stops.
- Check the frame: if the game stutters, look for per-tick animation, a background-
  surface draw in the loop, or more than ~30 HUD cells a frame.
- Cheap wins before you ship: pre-resolve every sprite sheet at start-up, pre-fill the
  matrix and colour RAM, draw fields at fixed width, and put your big buffers in the REU.

---

## 20. See also

- [programmers-guide.md](programmers-guide.md) — the reference: tasks, syscalls,
  sprites, the frame hook, music, persistence, debugging
- [kernel.md](kernel.md) — every call's contract and clobbers (*Sprites*, *Frame state*,
  *Screen Management*, *Graphics*)
- [architecture.md](architecture.md) — how the kernel is put together, with the NMI and
  raster-split diagrams
- [lib-sprite.md](lib-sprite.md), [lib-sprmult.md](lib-sprmult.md), [lib-gfx.md](lib-gfx.md),
  [lib-joy.md](lib-joy.md), [lib-sid.md](lib-sid.md), [lib-screen.md](lib-screen.md),
  [lib-mouse.md](lib-mouse.md), [lib-overlay.md](lib-overlay.md) — the library references
- [writing-relocatable-tasks.md](writing-relocatable-tasks.md) — the header, the fixup
  table and what makes a task relocatable
- [limitations.md](limitations.md) — what the machine cannot do, and why
- [tutorial.md](tutorial.md) — a step-by-step first task, ending in a small game
- The bundled games' own guides: [gortris.md](gortris.md), [grknoid.md](grknoid.md), [grchess.md](grchess.md),
  [gordonpaint.md](gordonpaint.md), [musedit.md](musedit.md)
