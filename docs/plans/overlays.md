# Overlays for `basic` and `musedit` — implementation plan

> Item P1 of [future-improvements.md](../future-improvements.md) (14 in its *Recommended
> order*). Every figure here is read from the built tree on the `o1-scratchbuf-pool` branch:
> code sizes from `tools/assemble-tasks.sym` and `tasks-out/*.bin`, pool figures from
> `tools/check-pool-budget.ps1`. Figures marked *estimate* are worked out, not measured, and
> Phase 0 replaces them with measured ones.

## Contents

- [Why](#why)
- [The design in one page](#the-design-in-one-page)
- [What the investigation established](#what-the-investigation-established)
- [File format](#file-format)
- [The overlay manager (task side)](#the-overlay-manager-task-side)
- [Entering an overlay](#entering-an-overlay)
- [Build pipeline](#build-pipeline)
- [Rules an overlay must follow](#rules-an-overlay-must-follow)
- [Candidates and expected gains](#candidates-and-expected-gains)
- [Phases](#phases)
- [Tests](#tests)
- [Decisions to make](#decisions-to-make)
- [Risks](#risks)

---

## Why

The two big tasks gate the pool, and neither can grow:

| Task | Code | Pages | Before another page | Pool footprint |
|---|---:|---:|---:|---|
| `basic` | 16,525 B | 65 | 115 B | 109 of 115 (code + `gfx.lib`, `fp.lib`, `fsread.lib`, `fswrite.lib`) |
| `musedit` | 18,234 B | 72 | 198 B | 110 of 115 (code + `sid.lib`, `sprite.lib`, `mouse.lib`, the file libraries, 9 `kMalloc` pages) |

A feature of any size in either task costs a page that is not there, and `basic` needs 65
*contiguous* pages for its code alone. An overlay keeps code that runs rarely in the REU and
copies it into a window inside the task when it is needed: the task's code image shrinks by
the size of its overlays minus the window.

## The design in one page

1. **Overlays live at the end of the task's own `.tsk` file**, after the fixup table. The
   loader reads the header, the code and exactly *fixup count* fixups; it never checks the
   file's length, so the bytes after the table are invisible to it. The file stays one file,
   built in one pass, and it cannot drift from the code it belongs to.
2. **The window is part of the task's code image**: a block of `WIN_SIZE` bytes inside the
   image, assembled holding overlay 0. It needs no alignment of its own: it moves with the image
   by whole pages, which is all its fixups assume. The loader loads it like any other code,
   so after a load (or a cold restart from eviction) overlay 0 is resident with no extra work.
3. **The task loads its own overlays** through `fsread.lib`, which both tasks already declare:
   `kReuOpen` on its own name once at startup (a 5-byte file record), then `kReuReadAt` for an
   overlay's bytes and its fixups. **No kernel call, no kernel bytes, no `TASK_ABI` change.**
4. **Relocation uses the task's own page delta.** The window sits at a fixed offset in the
   image, so an overlay is relocated by exactly the delta the loader applied to the task. The
   task works it out at run time from one relocated byte (see
   [The overlay manager](#the-overlay-manager-task-side)); an overlay's fixups use the format
   the loader already uses — 16-bit offsets, here relative to the window.
5. **Entry goes through resident stubs.** A stub makes sure the right overlay is in the window
   (one compare when it is) and jumps into it. A one-byte guard refuses to replace an overlay
   that is on the stack.

What P1's first sketch had and this design drops: the `KF_OVERLAYS` header flag, and the kernel
call `kOverlay` with its ~100 B of resident code. Neither is needed once the task loads its own
segments, and the kernel has no room for the second.

## What the investigation established

- **The loader ignores trailing bytes.** `dynParseHeader` checks the magic, the ABI byte and
  that the fixup table starts at `256 + code_size`; the code DMA and the fixup walk are bounded
  by the code size and the fixup count. Nothing compares against the file's size
  ([dynload.inc](../../src/kernel/dynload.inc)).
- **Eviction is a cold restart.** A swapped task is reloaded from its file and restarted at its
  entry point, its state gone ([writing-relocatable-tasks.md](../writing-relocatable-tasks.md),
  *Pool*). So a window never has to be restored after a swap: the reload puts overlay 0 back,
  and the "which overlay is resident" byte, kept in the code image, is reset with it.
- **Neither task shares its code.** `basic` is `KF_RELOCATABLE` only; `musedit` is
  `KF_RELOCATABLE | KF_TAKES_ARGS | KF_NOT_EVICTABLE`. P1's trap about one window shared by
  several instances does not arise. `musedit` does run a **thread child**,
  `muMusicThread`, on the parent's code pages: it must never enter a window (see the rules).
- **`compact` cannot move the file under a running task.** Its Pass 0 refuses while any task
  other than the shell is alive, so the file record a task opens at startup stays valid for
  its life.
- **Both tasks already hold `fsread.lib`.** `basic`'s `libMask` has `LIB_FSREAD`; so does
  `musedit`'s. `kReuReadAt` takes a 16-bit position and length, and both files are under
  64 KB with room to spare.
- **The fixup machinery extends directly.** `gen-fixups.asm` finds a task's fixups by diffing
  the base and shift assemblies and checks them against the third; an overlay assembled with
  `.pseudopc` at the window's address moves with the image in each variant, so the same diff
  finds its fixups and the same check guards them.
- **`basic`'s graphics statements dispatch through one table.** `lab_1609` (ehbasic.asm) turns
  a graphics token into an index into `lab_gxctbl` and "returns" into the handler through the
  stack after `lab_igby` has fetched the next character — one place to put a stub.

## File format

The `.tsk` file today:

```
0      header page (256 B)
256    code body (code_size B)        <- includes the window, holding overlay 0
...    fixup table (count x 2 B) + $FFFF
```

With overlays, the build appends:

```
OVD    overlay directory: count (1 B), then per overlay 1..n:
           file offset of its body (2 B), body length (2 B),
           file offset of its fixups (2 B), fixup count (2 B)
...    overlay 1 body, overlay 1 fixups (code-relative to the WINDOW), $FFFF
...    overlay 2 body, ...
```

- `OVD`'s file offset goes in header bytes **+251/+252** (little-endian). `HeaderTail` zero-pads
  the header to byte 254, so these bytes are 0 in every file today and the loader never reads
  them; 0 means "no overlays". No `TASK_ABI` bump: nothing the kernel reads changes.
- Overlay 0 has no directory body of its own: it is the window's content in the code body, and
  its fixups are ordinary task fixups. The directory still lists it (offset = the window's file
  offset, fixups = 0), so loading overlay 0 again works like any other.
- Every overlay body is at most `WIN_SIZE` bytes; the build checks it.

## The overlay manager (task side)

One shared source, `src/tasks/overlay.inc`, imported by each task that uses overlays, with the
task supplying `WIN_START`, `WIN_SIZE`, its file name and a 5-byte record buffer.

**State** (in the code image, which both tasks already use for single-instance state):

| Byte(s) | Meaning |
|---|---|
| `ovRes` | the overlay in the window; assembled as 0, so a load or a cold restart starts right |
| `ovDepth` | how many overlay entries are on the stack (the guard) |
| `ovDelta` | the task's page delta, set by `ovInit` |
| `ovRec` (5 B) | the task file's record from `kReuOpen` |

**`ovInit`** (once, at startup):

- `kReuOpen` on the task's own FS name into `ovRec`; on failure the task runs without its
  overlays (each stub then reports an error rather than jumping into stale code).
- `ovDelta = >WIN_START − WIN_PAGE_BASE`, where `>WIN_START` is a relocated immediate (a
  fixup) and `WIN_PAGE_BASE` is the window's high byte in the *base* assembly, written as a
  constant expression of the header's origin so it is the same byte in all three variants
  (the position-independence check would refuse anything else).
- Read the overlay directory (header +251/+252, then the directory) into a small resident
  table, or keep only its file offset and read an entry on demand (smaller; one extra
  `kReuReadAt` per load). *Phase 2 picks one by measuring.*

**`ovEnsure`** (A = the overlay wanted; preserves A, X, Y and the flags):

```
    cmp ovRes
    beq done                  ; the common case: one compare and a branch
    ldx ovDepth
    bne refuse                ; an overlay is on the stack: replacing it would
                              ;   return into the wrong code (rule 1)
    save kPtr, srcPtr, kArg..kArg+7    ; fsread.lib clobbers them
    kReuReadAt: body -> WIN_START, len from the directory
    loop over the fixup list in chunks (kReuReadAt into a small buffer):
        bounds-check the offset against the body length
        add ovDelta to WIN_START + offset
    ovRes = A
    restore kPtr, srcPtr, kArg..kArg+7
done:
```

- It runs **with interrupts enabled**. The window is private to the task and only the task's
  own main thread ever runs it, so nothing can execute half-relocated code; each DMA is
  `sei`'d inside `fsread.lib`. A whole-task load holds `sei` throughout; an overlay load must
  not, or `musedit`'s music would hiccup on every panel open.
- *Estimate:* a 1.3 KB body with ~150 fixups costs ~1,300 cycles of DMA, ~150 × ~40 cycles of
  fixup loop and a few `kReuReadAt` set-ups — about 10 ms, paid only when the overlay changes.
- *Estimate:* ~120-160 B of resident code per task, plus ~10 B of state.

**The fixup buffer.** `basic` has `fioBuf` (256 B, its file I/O buffer); `ovEnsure` runs only at
an overlay entry, never in the middle of a file operation, so it can borrow it. `musedit` needs
a buffer of its own or a 64-byte chunk on its stack; Phase 4 decides.

## Entering an overlay

Each entry point an overlay exports gets a resident stub:

```
plotStub:                     ; what lab_gxctbl (or a jsr) points at
    php
    pha
    lda #OV_GX
    jsr ovEnsure              ; preserves X, Y; A is the overlay id here
    pla
    plp
    inc ovDepth
    jsr gxDoPlot              ; in the window
    dec ovDepth
    rts
```

- **Stubs preserve A and the flags**, because EhBASIC's dispatch enters a handler with the next
  character in A and `chrget`'s flags set (`lab_igby` "returns" into the vector).
- **One stub per overlay, not per entry, where a dispatch table allows it.** `basic`'s 25
  graphics statements share `lab_gxctbl`: the dispatch can push one trampoline address for every
  graphics token and keep the index in Y, and the trampoline ensures `OV_GX` then jumps through a
  table *inside the window* (relocated with it). That is ~20 B resident instead of 25 stubs.
- `ovDepth` brackets the call, so a stub for an entry that is a tail `jmp` today must become a
  `jsr`/`rts` pair (one extra stack frame).

## Build pipeline

The manifest names a task's overlays:

```json
{ "name": "basic", "source": "src/tasks/dynamic/basic.asm", "origin": "$5000",
  "fsName": "basic.tsk", "kind": "tsk",
  "overlays": [ { "id": 1, "segment": "basicOvFile" }, { "id": 2, "segment": "basicOvEdit" } ] }
```

- **Source.** The task source puts overlay 0's code inline at `WIN_START` (it is the window's
  assembled content) and each further overlay in its own segment:

  ```
  .segment basicOvFile [outBin="../tasks-out/temp/basic.ov1." + variant + ".bin"]
  .pseudopc WIN_START {
      ... overlay 1 ...
  }
  ```

  All of a task's segments are one assembly, so resident code and overlays see each other's
  labels; an overlay's absolute references (to its own code, to resident code) become fixups.
- **`gen-task-asm.ps1`** emits the overlay segments into `tools/assemble-tasks.asm` (three
  variants, as today) and, for each overlay, a derivation block in `tools/gen-fixups.asm`: the
  base/shift diff finds its fixups, the base/check comparison verifies them and proves every
  other byte position-independent — the same three checks a task gets.
- **`gen-fixups.asm`** writes the final file: today's header + code + fixups + `$FFFF`, then the
  directory, the overlay bodies and their fixup tables, and the directory's offset into header
  +251/+252. It refuses an overlay longer than the window.
- **Asserts in the task source** pin `WIN_SIZE` against every overlay,
  and the resident entry stubs' targets inside the window.
- `build-reu.ps1` and the FS need nothing: the overlays are part of `basic.tsk`.
- `check-pool-budget.ps1` reads the header's code size, which includes the window: correct as it
  is.

## Rules an overlay must follow

1. **Never replace an overlay that is on the stack.** While overlay A runs, nothing it calls —
   directly or through resident code — may enter overlay B. `ovDepth` refuses it at run time;
   the design avoids it:
   - *`basic`:* a statement's argument evaluation runs resident EhBASIC code, which can call any
     **function**. So every function reachable from an expression stays resident — `GETPIXEL`
     included, even though it belongs to the graphics group — or `SAVE "x"+STR$(GETPIXEL(1,1))`
     would enter the graphics overlay from inside the file overlay.
   - *`musedit`:* a key handler in the window must not call a resident routine that opens
     another overlay (a message routine that pulls in a panel, say). Phase 0's cross-reference
     report lists every call out of each candidate group.
2. **An overlay holds no state.** It is reloaded from the file every time it comes back, so a
   variable, a buffer or self-modified code inside it is reset without warning. `basic`'s
   `gxGlyphs` (`GDEF`'s 16 custom glyphs, 128 B) and the `gx*` pen and character colours stay
   resident; so do `musedit`'s history tables (`muHistOpt`/`RLo`/`RHi`, 288 B).
3. **Nothing outside the main thread enters a window.** `musedit`'s `muMusicThread` and every
   frame hook, NMI or IRQ path stay resident. A thread child runs the parent's pages
   concurrently, and a window can change under it.
4. **No address into the window is stored**, except the resident stubs' and the in-window jump
   tables, which relocate with the overlay. A pointer kept across calls into overlay code points
   at whatever overlay is there next.
5. **Hot paths stay resident.** An overlay pays ~10 ms when it changes. A statement used inside
   a program's inner loop is fine in an overlay only if nothing in the same loop needs another
   overlay.

## Candidates and expected gains

Sizes are the code regions of each group's routines in the current build
(`tools/assemble-tasks.sym`); state inside them still has to be separated out (rule 2), so the
movable figure is lower than the gross one.

**`basic`**

| Overlay | Gross | What it is | Notes |
|---|---:|---|---|
| graphics statements (`gx*`) | 1,355 B | `PLOT`, `LINE`, `BOX`, `FILLBOX`, `CIRCLE`, `ELLIPSE`, `FLOOD`, `GCHAR`, `GTEXT`, `PRINTAT`, `GDEF`, `SCROLLBY`, ... | minus `gxGlyphs` (128 B, state) and `GETPIXEL` (a function: rule 1) |
| files | ~850 B | `SAVE`/`LOAD`/copy (`bs*`, 657 B) and `DIR` (187 B) | evaluates its filename resident, then enters |
| line editor | 1,156 B | `basicedit.inc`: the full-screen line input | swaps on every typed line in direct mode and on every `INPUT`; ~10 ms each |

*Estimate:* with graphics and files as overlays behind a 5-page window (1,280 B), the resident
code loses ~2.0 KB of overlay code and gains ~1.3 KB of window and ~0.2 KB of manager and stubs:
**~2 pages**. With the line editor too (window unchanged): **~6-7 pages**. Moving the data
buffers in the code image (`fioBuf` 256 B, `ibuffs` 128 B, `eb2Block` 141 B) out to the
instance buffer or a `kMalloc` block is a separate lever (P2) worth ~2 more.

**`musedit`**

| Overlay | Gross | What it is | Notes |
|---|---:|---|---|
| command panel (`mq*`) | 1,012 B | entering and editing a command | interactive; opened by a key |
| files | ~470 B | save (`muSv*`, 261 B) and load/open (`muLd*`, 213 B) | load also runs at startup: make it overlay 0 |
| splits and inserts | ~400 B | `muSplit*`, `muNcSplit`, `muIv*` | key-driven edits |
| phrases, links, bar prompt, find | ~530 B | `muPh*`, `muLink*`, `muBar*`, `muFind*` | key-driven; check the calls out of each |

*Estimate:* a 4-page window (1,024 B) holding any one of these, ~2.4 KB moved: **~4-5 pages**.
The line producer, the simulator, the pointer, the dots and the player-side code are on the
per-frame or per-row paths and stay resident.

## Phases

### Phase 0 — measure and map the candidates

- [ ] Implemented and tested.

- `tools/overlay-report.py`: from `tools/assemble-tasks.sym` and the sources, the size of each
  candidate group, the **state** inside it (labels written by `sta`/`stx`/`sty`/`inc`/`dec`), and
  every **call or jump out of the group** and **into it** from outside — the evidence rules 1-3
  are checked against.
- Replace every *estimate* in this document with the report's figures, and fix the overlay
  sets: what moves, what stays resident, what moves out of the groups first.

### Phase 1 — the build pipeline and the file format

- [ ] Implemented and tested.

- The manifest field, the generator changes and the file format above.
- A small test task with two overlays (`ovltest.com`) to prove the derivation: its overlays
  reference resident code and their own labels, so both kinds of fixup are exercised.
- `gen-fixups.asm` refuses an overlay larger than the window and an overlay byte that is not
  position-independent, exactly as it does for a task body.

### Phase 2 — the overlay manager

- [ ] Implemented and tested.

- `src/tasks/overlay.inc`: `ovInit`, `ovEnsure`, the guard, the stub macro.
- A py65 test that loads `ovltest.com`'s overlays at a non-origin address and checks every
  byte against the check assembly (see [Tests](#tests)).
- Measure an overlay load and add a `measure-cycles.py` row with a ceiling.

### Phase 3 — `basic`

- [ ] Implemented and tested.

- Move `gxGlyphs` and the `gx*` state out of the graphics group; keep `GETPIXEL` resident.
- The graphics trampoline in `lab_1609`'s dispatch, the files overlay, and — if decision 2 says
  so — the line editor.
- Reach at least two pages of margin; `check-pool-budget.ps1` and `ps` agree.

### Phase 4 — `musedit`

- [ ] Implemented and tested.

- The command panel and the file paths first (the largest and the coldest), then the edit tools
  if Phase 0's cross-references allow.
- `muMusicThread` and everything it reaches stay resident; the frame-hook and pointer paths too.
- Reach at least two pages of margin.

### Phase 5 — documentation

- [ ] Implemented and tested.

- An *Overlays* section in [writing-relocatable-tasks.md](../writing-relocatable-tasks.md): the
  format, the manager, the rules and the stub pattern.
- P1 in [future-improvements.md](../future-improvements.md) points here and is ticked;
  [gordonbasic.md](../gordonbasic.md) and [musedit.md](../musedit.md) note any statement or key
  whose first use now costs a load.

## Tests

| Test | What it proves |
|---|---|
| `gen-fixups.asm`'s own checks (build) | every overlay's fixups are right and every other byte is position-independent, in all three variants |
| `tests/py65/overlay_load.py` | `ovEnsure` on the built test task, loaded at a non-origin page: each overlay's window equals the check assembly relocated by the same delta; a second `ovEnsure` of the same overlay makes no DMA; `ovDepth` refuses a swap under a live overlay; A, X, Y, the flags and `kPtr`/`kArg` survive |
| `tests/py65/overlay_format.py` | the directory in `basic.tsk` and `musedit.tsk` agrees with their headers (+251/+252), every overlay is within the file and the window, and everything before the directory is what the loader would read from a file without overlays |
| VICE, `basic` | a graphics program (every `gx` statement), `SAVE`/`LOAD`/`DIR` interleaved with graphics, `SAVE "x"+STR$(GETPIXEL(...))`, `INPUT` in a graphics loop, and an eviction-and-restart while an overlay is resident |
| VICE, `musedit` | open the panel, edit, save, load, play a song while opening the panel (the music must not stall) |
| `measure-cycles.py` | an overlay load's cost, with a ceiling |

## Decisions to make

1. **Where the overlays live.** *Recommended:* appended to the `.tsk` file, as above — one file,
   one build, and the loader is untouched. The alternative, a `basic.ovl` file beside it, avoids
   the header bytes but adds a file that can drift from the code it belongs to.
2. **Whether `basic`'s line editor becomes an overlay.** It is the biggest single win (~4-5
   pages more), at ~10 ms on every typed line and every `INPUT` while a program uses graphics.
   *Recommended:* yes, after Phase 3 has measured the real load cost.
3. **What the guard does when it fires.** A swap under a live overlay is a bug in the task, not
   a user error. *Recommended:* `basic` reports `?overlay error` and returns to the prompt;
   `musedit` shows its fatal message and exits — never jump into the wrong code.

## Risks

- **A missed call path breaks rule 1** and the window changes under a live return address.
  Mitigations: Phase 0's cross-reference report, the run-time guard, and the VICE sessions that
  mix overlays on purpose.
- **State left in an overlay** resets silently. Mitigation: the report lists every store into an
  overlay's own labels; the build can assert that an overlay segment has none.
- **A slower first use.** A statement or key that loads an overlay takes ~10 ms the first time
  after another overlay. Below a frame on `musedit`, and invisible at `basic`'s prompt; the
  `measure-cycles.py` ceiling keeps it honest.
- **Pipeline complexity.** The generator and `gen-fixups.asm` grow a second kind of segment.
  Phase 1 proves it on a small task before either big task depends on it.
