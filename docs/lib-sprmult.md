# `sprmult.lib` — Library Reference

Sprite **multiplexing**: more virtual sprites than the VIC's eight hardware
sprites, drawn by moving the hardware slots down the screen behind the beam.

| | |
|---|---|
| Library id | 12 (`LIB_SPRMULT`) |
| Loaded | **eagerly**, at spawn — `libEager[12] = 1` in `src/main.asm` (see below) |
| Calls | 49-53 (`kSpriteVPos`, `kSpriteVLook`, `kSpriteVHide`, `kSpriteVUpdate`, `kSpriteVOff`) |
| Entries | `$429C`, `$429F`, `$42A2`, `$42A5`, `$42A8` (`jmp libTrap`, patched at spawn; `src/main.asm`) |
| Pairs with | [`sprite.lib`](lib-sprite.md) — the sheets, frames and art |

## The model, in one paragraph

A hardware sprite can be reused lower down the screen once its previous use has
been drawn, and the kernel's raster splits (`docs/kernel.md`, *Frame state*)
already run code at chosen lines. So a task registers up to 16 **virtual**
sprites, and once a frame the library sorts them by `y` and gives each one the
lowest hardware slot that is free by the split line of the band it lands in —
free meaning its previous occupant's 21 lines plus `SPRM_MARGIN` (3) have
passed. A band's split line is **chosen, not fixed**: the earliest line that is
at least `SPRM_PUB` (16) below the band above it and at least `SPRM_MARGIN` (3)
below the last use of the slot its first sprite takes, and never less than
`SPRM_MIN_LEAD` (14) above that sprite — a publish writes `$D000-$D00F`,
`$D010`, `$D027-$D02E` and `$07F8-$07FF` for the whole band, and the beam must
not reach the sprite while it does. The first band of a frame has no band above
it and uses `y - SPRM_LEAD` (20), the room a publish needs with nothing else
competing for the line. No two bands are closer than `SPRM_PUB`, because two
publishes cannot overlap: the second one's writes would land after the sprites
they serve. A publish writes to the VIC directly, so every band — the top one
included — reaches it without using the sprite shadow at all.

**Eight on a line is the hardware limit**, so a sprite that no slot can take is
simply not drawn that frame — a dense cluster shows the eight lowest, and the
rest come back as they spread out. Up to 16 bands a frame; the count follows
from the positions.

### Guaranteeing that nothing is dropped

A game that must never lose a sprite has to respect one number: two virtual
sprites can share a hardware slot only if their `y` differ by the reuse distance
— `SPRM_MIN_LEAD` (14) above the lower sprite, plus its 21 lines, plus
`SPRM_MARGIN` (3), **38 lines**. So **at most eight sprites may lie within any
38-line window**. A ninth cannot be drawn by any plan, because it would need a
ninth slot: this is the pigeonhole, not a limitation of the planner.

The planner does not insist on a fixed lead. It takes the earliest line that
clears the band above and finds a slot free for the band's first sprite, so the
worst *legal* layout — eight sprites at `y` and eight at `y+38` — is drawn in
full; a fixed lead cannot place the second band at all, because at that line all
eight slots are still busy.

That leaves the constraint on the task's *motion*. Measured on `sprmult`'s
original full-screen motion, replaying 30,000 frames through the planner: **18%
of frames had a sprite that no slot could take**, the worst instant with 11
sprites inside one 38-line window — the ball positions were the problem, not the
plan.

**Collisions are what make sixteen loose sprites drawable.** Balls that bounce
off each other cannot gather into one band without first pushing through each
other, which is exactly what the window rule forbids. With the demo's elastic
collisions, four different pits of sixteen balls ran **100,000 frames each with
zero dropped sprites**.

That is the demo's whole strategy: it keeps the balls apart with collisions and
accepts the occasional frame where one of them cannot be placed — a sprite
missing for a single frame is invisible next to motion, and it is back as soon as
the pit shifts. A game that must never lose a sprite at all should either keep
fewer of them loose (six or seven over the whole play area) or bound the motion
so the window rule holds by construction; the arithmetic above is all it needs.

If a sprite is dropped anyway, it is one frame of that sprite missing, not a
crash and not a torn band: the plan is published whole (see *Two plan banks*).

## Before you call

- **Declare both libraries, and expect this one to be loaded at spawn.** It is
  **eager** — `libEager` in `src/main.asm` has a `1` for `LIB_SPRMULT`, so the
  loader loads it, once, when a task whose `libMask` names it is spawned; there is
  no cold path, and its five entries in the kernel are `jmp libTrap` stubs that
  the loader patches in place. Eager for a hard reason: a library is relocatable
  and `dlLibCore` gives it the highest fit at load time, so a *lazy* library could
  be released and reloaded at a different pool address — and the frame hook the
  task registers (`sprVHook`, stored into `taskHookLo/Hi`) is an absolute address
  the NMI jumps to. Loaded once at spawn, nothing can move it. The cost is that its
  pages are part of the spawn pre-need sum, so a task that declares it needs
  room for it up front; the `check-pool-budget.ps1` row shows that.
- **Declare both libraries.** `sprite.lib` for `kSpriteSheet`/`kSpriteFrame`,
  this one for the positions. A library may not call a library, so the task does
  both.
- **Be the displayed task.** Every call is focus-guarded like `sprite.lib`'s:
  if `curTask` is not the task whose surface is displayed the call returns `C=1`
  and changes nothing. Sprites belong to the picture, and the picture belongs to
  one task at a time.
- **One multiplexing task at a time.** The virtual sprites, the schedule and the
  chain are one copy in the library's pages, not per task. Two tasks that both
  multiplex share the sprites, so the second one's `kSpriteVPos` calls move the
  first one's sprites. Only the owner's `kSpriteVOff` clears them.
- **Call `kSpriteVUpdate` once a frame**, with the task's own hook address in
  `kPtr` (or 0). It is what builds the schedule and takes the frame hook; a task
  that stops calling it keeps its last schedule and keeps drawing from it, and a
  task that loses the display stops drawing entirely until it calls again after
  getting the display back.
- **The four control bytes and the two MC colours are shared and per hardware
  slot.** `$D017`/`$D01B`/`$D01C`/`$D01D` come from the task's own sprite shadow
  (`kSpriteReg`), so they apply to all eight slots and to every virtual sprite
  that passes through a slot: keep hires and multicolour virtual sprites in
  different slot columns, and set priority/expansion once.
- **Never release this library while it multiplexes.** The frame hook is an
  address inside its pages; `kLibHold`'ing it (or letting every task that
  declares it die while the hook is registered) leaves the NMI jumping into
  whatever the pool hands those pages to next. Call `kSpriteVOff` first. Being
  eager, a release cannot reload it behind the hook's back — the entries fall
  back to `jmp libTrap` and the calls return `C=1` — but the hook itself is
  still stale, so this is a rule, not a safety net.

## `kSpriteVPos` — place a virtual sprite

| Input | Description |
|---|---|
| X | Virtual sprite, 0-15 (16+ returns `C=1`) |
| A | X position, low byte |
| Y | Y position (`SPRM_YMIN` 52 to 249; a sprite above 52 is not scheduled) |
| C | X position, high bit (x ≥ 256) |

Output: `C=0` applied, `C=1` rejected (out of range, or not the display owner).

Turning a sprite on is placing it: a placed virtual sprite is drawn. The
register shape is `kSpritePos`'s, so moving a game from hardware sprites to
virtual ones changes the call name and nothing else. Nothing reaches the VIC
here — the sprite appears at the next frame whose schedule includes it.

Why 64 rather than the VIC's first sprite line (51): the top band is published
by the frame call, which runs in the border at about line 47, and a band's
writes take up to 14 lines, so a sprite has to start below the point where they
finish.

Clobbers A, X and Y (all three are inputs).

## `kSpriteVLook` — a virtual sprite's colour and image

| Input | Description |
|---|---|
| A | Virtual sprite, 0-15 |
| X | Colour, 0-15 |
| Y | Image slot, 0-7 — one of the eight 64-byte frames the task loaded |

Output: `C=0` applied, `C=1` rejected (an argument out of range, or not the
display owner).

Several virtual sprites may share one image slot, and one image slot carries a
different pixel pattern from another only if the task loaded them differently
(`kSpriteFrame`). The colour is the sprite's own (`$D027+n`), so a reused slot
changes colour with the sprite that takes it over — at a split line that is
clear of the sprite being replaced, which is what `SPRM_MARGIN` and the
`SPRM_PUB` band spacing are for.

Clobbers nothing a caller can hold.

## `kSpriteVHide` — stop drawing a virtual sprite

| Input | Description |
|---|---|
| A | Virtual sprite, 0-15 |

Output: `C=0` applied, `C=1` rejected (out of range, or not the display owner).

The position, colour and image are kept, so `kSpriteVPos` brings it back where it
was; a hidden sprite frees its hardware slot on the next update.

Clobbers A, X, Y.

## `kSpriteVUpdate` — build the schedule and take the frame hook

| Input | Description |
|---|---|
| `kPtr`/`kPtr+1` | The task's own frame hook, or 0 for none. **Pass the same value every frame** — a call that changes it holds the rest of that frame's bands (see *What it costs*) |

Output: `C=0` applied, `C=1` rejected (not the display owner).

Call once a frame — after `frameCount` changes, or from the chained hook's frame
call. It costs several thousand cycles (the sort and the slot assignment are the
bulk of it).

What it does, in order: records the chain pointer (only when it changes, see
below), makes the task's sprite state the live one (`sprInstall`), stamps the
schedule with the calling slot, builds the schedule, **publishes it into the plan
bank the hook is not reading and flips that bank in one store**, then registers
this library's hook in `taskHookLo/Hi` for the calling slot.

**The chain is published only when it changes.** It is a two-byte word that the NMI
composes at every event, and the hook is what asks for the split that arms the next
band — so taking the hook out to make that store atomic costs the rest of the
frame's bands, not one publish. An idle call therefore writes nothing at all, which
is the normal case: this entry runs once a frame with the same chain. On a call
that does change it, the hook is taken out (`taskHookHi` = 0) across the store and
registered again at the end, so no frame can jump through half the new address;
the cost is that one frame's remaining bands are held.

**Two plan banks.** The build runs in task context and `sei` does not mask the
sprite NMI, so the arrays it is writing must never be the ones a split reads: a
half-written plan puts sprites from one band in another band's slots, and a
split count that no longer matches the lines already armed. The build therefore
writes its result into the *inactive* bank and flips `sprVBank` as its last
store — the frame call latches that byte once, and every band of that frame
reads the same bank. Two consequences are worth knowing: a frame always
publishes the newest **complete** plan (never a stale one, however long the
build took), and no copy is needed at the frame call, where there is no time for
one.

**One build per frame call.** A second call before the next frame call would
write the bank this picture's splits are reading, so it skips the build and
returns `C=0`: the plan already waiting is the one the next frame shows, and the
next call after that frame call builds. A task that calls more than once a frame
loses nothing but the extra builds.

**Every band, band 0 included, is published by the hook**, from the frame call
down. The kernel's sprite commit is not involved: it publishes this task's empty
shadow (`$D015` = 0) and the frame call turns the slots back on in the border,
long before the first sprite can show. That is what keeps the whole picture off
one plan, written in one context.

**The chain.** This library owns the task's frame hook, and calls the task's hook
from it at *every* event: `X = 0` at the frame call, then `1, 2, …` at each
split. Two rules for a chained hook:

- it must **not** write `splitLineLo`/`splitLineHi` — the multiplexer asks for
  its next split after the chained hook returns, so a request written there is
  lost;
- it may use **2 stack bytes** (the library's own call takes the other two), and
  it must not touch the sprite registers, which the multiplexer is writing.

Clobbers A, X, Y, `kArg..kArg+7`, `kPtr` and `reuFsPtr` (through `sprInstall`),
which is why the chain pointer is parked on the caller's stack.

## `kSpriteVOff` — stop multiplexing

Output: `C=0` always. It is never refused, so a task can always clear its own
hook.

Takes the calling task's frame hook out first (so no NMI can run into a schedule
being torn down). Then, if the calling task owns the multiplexer (it built the
schedule) or nobody does, it forgets every virtual sprite, the chain and the
schedule stamp, and empties both plan banks; the slots go dark at the next
commit, which publishes the empty enable mask. A call from any other task takes
out only its own hook: the multiplexer's state is one copy, and it belongs to
the task drawing with it.

Clobbers A, X, Y.

## What it costs

- **Library pages:** 6 (the virtual sprites, two plan banks of 16 entries per
  field, and the schedule). Only tasks that declare `sprmult.lib` pay them.
- **Per frame, task context:** several thousand cycles for 16 virtual sprites in
  `kSpriteVUpdate`; a few dozen for each position change.
- **Per band, NMI:** about 14 raster lines for a full band of eight, which is
  what `SPRM_PUB` (16) and `SPRM_MIN_LEAD` (14) are sized from — measured, not
  guessed: `sprVTr` (the line the event ran on) to `sprVTr2` (the line its
  publish finished on).
- **Changing the chain:** one frame's remaining bands are held. The chain is a
  two-byte word the NMI composes at every event, so a call that changes it takes the
  frame hook out across the store (a half-written word would be an indirect jump to
  nowhere) — and the hook is what asks for the split that arms the next band.
  **Passing the same hook every frame costs nothing**: an idle call writes neither
  the chain nor the hook.
- **Kernel:** none. The splits, the commit and the per-task hook were already
  there; the library only uses them.

## Writing an image for it

The image slots are the same eight the rest of the sprite system uses
(`$0200-$03FF`, 64 bytes each, `sprite-shadow.inc`'s `SPR_SLOT0`…`SPR_SLOT7`), so
art is loaded with `kSpriteSheet`/`kSpriteFrame` exactly as for a hardware
sprite, and `kSpriteVLook`'s image slot decides which block a virtual sprite
uses — in every band, the top one included. `sprmult` (the demo) reuses
`sprdemo`'s `ball.spr`.

## See also

- [lib-sprite.md](lib-sprite.md) — the per-task sprite API this builds on
- [kernel.md](kernel.md) — *Frame state*, the hook and raster-split contract
- [programmers-guide.md](programmers-guide.md) — the sprite chapters
