# Overlays for relocatable tasks — implementation plan

> Item P1 of [future-improvements.md](../future-improvements.md). A general facility: any
> relocatable task can keep code it runs rarely in the REU and bring it into a window in its
> own image when it is needed. The facility is built and tested on `ovltest.com`; how to use
> it is §16 of [writing-relocatable-tasks.md](../writing-relocatable-tasks.md). This plan keeps
> the reasoning, the internals, the measurements and the work left. It converts no existing
> task: `basic` and `musedit`, the two tasks that gate the pool, are worked through as
> examples of what adopting it would gain.
>
> Figures are read from the built tree: code sizes and fixup counts from `tasks-out/*.bin`,
> group sizes from `tools/assemble-tasks.sym` against each task's own sources, pool figures
> from `tools/check-pool-budget.ps1`, cycles from `tools/measure-cycles.py --only overlay`.

## Contents

- [What an overlay buys, and what it does not](#what-an-overlay-buys-and-what-it-does-not)
- [The options](#the-options)
- [The design in one page](#the-design-in-one-page)
- [Which tasks can use overlays](#which-tasks-can-use-overlays)
- [What the investigation established](#what-the-investigation-established)
- [File format](#file-format)
- [The manager](#the-manager)
- [Entering and leaving an overlay](#entering-and-leaving-an-overlay)
- [Build pipeline](#build-pipeline)
- [Costs](#costs)
- [Worked examples: `basic` and `musedit`](#worked-examples-basic-and-musedit)
- [Phases](#phases)
- [Tests](#tests)
- [Decisions](#decisions)
- [Risks](#risks)

---

## What an overlay buys, and what it does not

The pool is 115 pages. While a task is alive it holds its code pages, its eager libraries, every
lazy library its code has called and its `kMalloc` blocks. Whatever the task holds is gone for
every other task, and a task whose code needs one more page needs it as part of one contiguous
run.

An overlay is the only mechanism in the system that lowers a task's **peak** footprint: code
that runs rarely stays in the REU and is copied into a *window* inside the task's code image
when it is needed, so the image shrinks by the overlays' size less the window's and the
manager's. The other levers do not lower the peak:

| Lever | Why it does not lower the peak |
|---|---|
| Making a library lazy | A lazy library is loaded at its first call and then **held until the task dies** (`check-pool-budget.ps1` counts it as live). A task that uses it needs its pages either way. |
| Moving a buffer to the instance buffer | Instance buffers come from the **data heap** at `$1D40-$1FFF`: 704 B shared by every running task (`musedit` alone takes 255). It is not room a task can take pages from. |
| Moving a buffer to `kMalloc` | A `kMalloc` block is pool pages. The code image shrinks and the footprint does not. |
| Shaving bytes | Worth doing first (O7), but bounded: a task's code is what it is. |

So the facility is for any task whose code is bigger than what it runs at any one time: an
editor with rarely used dialogs, a game with separate title, play and score code, an
interpreter with statements most programs never reach. Today the two biggest tasks are within
their margin (`basic` ten pages, `musedit` six), so nothing is blocked; the facility is headroom.

## The options

| | A. Task-side, appended to the `.tsk` | B. Task-side, a separate `.ovl` file | C. Kernel-side `kOverlay` | D. Fixup-free overlays |
|---|---|---|---|---|
| Where overlays live | after the task file's fixup table | a file beside the task | either | either |
| Who loads them | the task: `kReuFindFile` once, then its own REU transfers | the same | a kernel call | the task |
| Kernel bytes | **0** | **0** | ~100 B resident, plus a call index | 0 |
| `TASK_ABI`, header page | unchanged | unchanged | unchanged, plus a flag | unchanged |
| Can drift from the code | no: one file, one build | **yes**: two files that `copy`, `del` and `rename` can separate | as A or B | as A or B |
| What a task writes | stubs, a window and the manager macro | the same | stubs only | every absolute reference in an overlay through a resident vector |
| Per-task resident cost | the manager, 576 B | the same | ~60 B of stubs and state | the manager, and slower calls |

**A is built.** It costs no kernel byte, needs no header field, and an overlay cannot drift from
the code it was assembled against.

- **B** gives the same machine with a second file per task that the user and the file commands
  can separate. Its one advantage, an unchanged `.tsk` layout, A also has: the loader and the
  header never see the appended part.
- **C** is rejected: the kernel has no ~100 B run free in the bands that would hold it.
- **D** is rejected: 6502 code is written with absolute `jsr`/`jmp`/`lda` into itself and its
  task; rewriting every such reference as an indirect call costs bytes and cycles in exactly the
  code being moved.

**The manager reads the REU itself.** It finds the task's file once with the kernel's resident
`kReuFindFile` and then programs the REU's transfers as the kernel does, so it needs no
library: no `LIB_FSREAD` in the task's `libMask`, none of `kReuReadAt`'s argument set-up, and
none of the kernel scratch (`kArg`, `srcPtr`) to save around a change. It is a macro assembled
into each task (A1); with no library dependency left, it can also become a library of its own
(A2), one copy for every task.

## The design in one page

1. **Overlays live at the end of the task's own file**, after the fixup table's `$FFFF`
   sentinel. The loader reads the header, the code and exactly *fixup count* fixups; it never
   looks at the file's length, so the bytes after the sentinel are invisible to it.
2. **The window is part of the task's code image**, `size` bytes the manager reserves right
   after its own code. It is **assembled holding `init`**, which runs once before the first
   overlay arrives; every overlay, overlay 0 included, lives in the appended part and is loaded
   on its first entry. After a cold restart from eviction the window holds `init` again and the
   manager's state, in the image, is reset with it.
3. **The task loads its own overlays**: `kReuFindFile` on its own file name once, at `init`,
   for the file's REU address and size; then its own REU transfers for an overlay's directory
   entry, body and fixups.
4. **Relocation uses the task's own page delta**: the kernel's `taskHi` (the page the loader
   put the code at) less the code's assembled page. An overlay's fixups are 16-bit offsets
   relative to the window.
5. **Entry goes through resident stubs** (`OvEntry`). A stub makes sure the right overlay is in
   the window (one compare when it is) and calls into it. A depth byte refuses to replace an
   overlay that is on the stack; the task's stack-reset paths call `reset`, so a non-returning
   exit cannot leave it set.
6. **A build stamp guards the file.** The directory and the task's code carry the same stamp; a
   task that finds another file under its name runs without its overlays instead of loading the
   wrong bytes.
7. **One manifest object turns it on.** The build derives each overlay's fixups with the same
   three-assembly check a task gets, appends the overlays, and refuses an overlay that does not
   fit the window or a window that is not the size the manifest says.

## Which tasks can use overlays

| Task | Overlays | Why |
|---|---|---|
| `.tsk` and `.com`, `KF_RELOCATABLE` | **yes** | the facility's case |
| `KF_RE_RUNNABLE` | **yes** | every run loads its own copy, so every run has its own window |
| `KF_NOT_EVICTABLE` | **yes** | never swapped, so nothing changes |
| evictable | **yes** | eviction is a cold restart from the file: the window comes back empty and loads on the next entry |
| `KF_REENTRANT` (shared code) | **no** | its instances share one code copy and so one window |
| a task with **thread children** | yes, with care | a child runs the parent's pages concurrently; nothing a child reaches may be in an overlay |
| a library | **no** | a library is shared by every task that loads it; the generator refuses `overlays` on a `kind: "lib"` entry |

An overlay task needs **no library** for its overlays.

## What the investigation established

- **The loader ignores trailing bytes.** `dynParseHeader` checks the magic, the ABI byte and
  that the fixup table starts at `256 + code_size`; the code DMA and the fixup walk are bounded
  by the code size and the fixup count ([dynload.inc](../../src/kernel/dynload.inc),
  `dlLoadCore`'s `dlcFixLoop`). Nothing compares against the file's size.
- **The build's header check compared it.** `tools/check-task-headers.py` requires
  `size == 256 + code_size + 2 × fixup_count + 2` and a header page that is zero from the end of
  the fixup trailer to byte 254. It now accepts a longer file only when the bytes after the
  sentinel are a well-formed overlay directory; the header page is not touched.
- **Eviction is a cold restart.** A swapped task is reloaded from its file and restarted at its
  entry ([writing-relocatable-tasks.md](../writing-relocatable-tasks.md), *Pool*); nothing in
  the window survives a swap, and nothing has to.
- **A task can find its own page.** `taskHi` (`$1883`, one byte per slot, in
  [kernel-data.inc](../../src/tasks/kernel-data.inc)) is the page of the task's code; the loader
  writes it at spawn and `libFailExit` already reads it. With the slot from `SYS_GETTID`, the
  delta is `taskHi[slot] − $51`, the code's page for the `$5000` origin every task uses.
- **The file record stays valid.** `compact`, the only command that moves files, refuses while
  any task other than the shell is alive (its Pass 0). A file *deleted or replaced* while its
  task runs is not covered; see the risks.
- **`kReuFindFile`** (`$E0BA`) is resident: given a name in `kArg`, it leaves the file's
  24-bit FS offset in `reuFsPtr` and its size in `reuFsRemain`; the FS data base is in
  `reuFsDataBaseLo/Hi/Bank`. All four are in [kernel-data.inc](../../src/tasks/kernel-data.inc)
  behind asserted aliases, so a task's REU address for its file is offset + base.
- **Two REU rules** ([c64_1750_REU_programming_guide.md](../c64_1750_REU_programming_guide.md)):
  `$DF06` reads back wrong on a REU larger than 512 KB, so the bank is never read back; and a
  transfer that runs past `$FFFF` carries into the next bank except out of bank 7, 15, 23, ...,
  where the rest lands 512 KB lower (bug #244), so a read that crosses a bank's end is split.
- **A task's file name is not in its header.** The header holds the task's name (`mousetest`);
  the FS name is the manifest's `fsName` (`mtest.com`). The generator emits the FS name as
  `<name>OvFsName` for the task's source.
- **The fixup machinery extends directly.** `gen-fixups.asm` finds a task's fixups by diffing
  the base and shift assemblies and checks them against the third; an overlay assembled with
  `.pseudopc` at the window's address moves with the image in each variant, so the same diff
  finds its fixups and the same check guards them.
- **A macro call's labels are not in the symbol file**, so the build learns where the window,
  the stamp and the manager's entry points are from a small *meta* segment the task's assembly
  writes.
- **Fixup density** is ~118 per KB of code in both big tasks (1,824 in `basic`, 2,037 in
  `musedit`): a 1 KB overlay carries ~120 fixups.

## File format

```
0       header page (256 B)                    unchanged
256     code body (code_size B)                unchanged; includes the window, assembled holding init
256+C   fixup table (count x 2 B), $FFFF       unchanged
OVD     overlay directory                      appended
        overlay 0 body, its fixups, $FFFF      appended
        overlay 1 body, its fixups, $FFFF      appended
        ...
```

**Where the directory is.** At `OVD = 256 + code_size + 2 × fixup_count + 2`, the byte after
the sentinel. `init` computes it from the task's own header, read with one transfer.

**The directory:**

| Bytes | Field |
|---|---|
| 2 | magic `'O','V'` |
| 2 | build stamp |
| 1 | overlay count, 1-31 |
| 2 | the window's size |
| count × 8 | per overlay: body offset, body length, fixup-table offset, fixup count — 16-bit each, file offsets |

The bodies follow the directory in order, each followed by its fixup table and `$FFFF`; the last
table ends the file.

**The stamp** is a 16-bit rotate-and-add `gen-fixups.asm` computes over the task's code (with
the stamp word at zero) and every overlay body. It writes the value into the directory and into
the manager's `stamp` word in the code. Any rebuild that changes the task or an overlay changes
it. If the sum comes out 0 it is 1, so a zero word is never a match by accident.

**Limits the build enforces:** every overlay body ≤ the window; the window exactly the
manifest's size; 1-31 overlays; the whole file < 32 KB (`init` and `ensure` work in 16-bit file
positions).

## The manager

`src/tasks/overlay.inc` holds macros only and is imported once, globally, by
`tools/assemble-tasks.asm`. A task calls `OvManager` once, with a label; the label's scope holds
the routines and the state.

| Label | What it is |
|---|---|
| `<m>.init` | opens the task's file, finds and checks the directory, sets the delta; C=1 when overlays are unavailable |
| `<m>.ensure` | A = the overlay: C=0 resident, C=1 refused with A = `OV_ERR_*` |
| `<m>.reset` | clears the depth; every stack-reset path calls it |
| `<m>.res` | the overlay in the window, `$FF` for none (assembled `$FF`) |
| `<m>.depth` | overlay entries on the stack |
| `<m>.ok`, `<m>.delta`, `<m>.stamp` | `init`'s result, the page delta, the build stamp |

**`init`:** `kReuFindFile` on the FS name; the file's REU address is its FS offset plus the
FS data base, and its size bounds every read; read the header's first
17 + name-length bytes; `OVD = 256 + code + 2 × fixups + 2`; read the directory's 7-byte head;
check the magic, the stamp, the count and the window size against the values the task was
built with; `SYS_GETTID`, then `delta = taskHi[slot] − $51`.

**`ensure`**, when the overlay is not resident: refuse while `ok` is 0, while the depth is
non-zero, or for a number out of range; push `kPtr` (the only caller register it uses); set `res` to
`$FF`; read the overlay's directory entry; refuse a body longer than the window before reading
it; read the body into the window; then read the fixup table a buffer at a time and add the
delta to each byte it names, refusing an offset outside the body; set `res`; call the hook;
pull `kPtr`. A read that would pass the end of the file is refused and leaves `res = $FF`, so
the next entry loads again rather than trusting a half-written window.

**A read** checks that its end is inside the file, then programs the REU's C64 address,
REU address, bank and length and triggers an immediate REU-to-C64 transfer, all under `sei`; in
immediate mode the REU holds the CPU until the last byte has moved, so nothing polls. When the
read runs past the end of its 64 KB bank it is two transfers, the second at the next bank's
start with the bank written whole.

**Interrupts stay enabled** between transfers: the window belongs to the task's main thread
alone, and each transfer's register set-up runs under `sei`.

## Entering and leaving an overlay

**A stub per entry point** (`OvEntry`): `php`/`pha`, `ensure`, then `pla`/`plp`, `inc depth`,
`jsr target`, `php`, `dec depth`, `plp`, `rts`. A and the flags reach the target as the caller
had them and come back as the target left them; X and Y do not survive a change. A refused entry
jumps to the task's failure routine with the error in A and the stub's pushes dropped.

**One trampoline for a dispatch table.** Where a task dispatches many entries through one table
(a token table, a key table), every row can point at one resident trampoline that keeps the
index in a byte, makes the overlay resident and jumps through a copy of the table that lives
in the window and relocates with it: ~35 B resident for the whole table, against 27 B a stub.
Not built yet; `ovltest` uses stubs.

**Leaving without returning.** An error handler that resets the stack, a warm start, an abort:
the stub's `dec depth` never runs, so every such path calls `reset`. After a stack reset nothing
on the stack can belong to an overlay. The window keeps its overlay, and `res` still names it.

## Build pipeline

**The manifest:**

```json
"overlays": { "size": 512, "manager": "ovtOvm",
              "sources": [ "src/tasks/cmd/ovltest-ov0.inc", "src/tasks/cmd/ovltest-ov1.inc",
                           "src/tasks/cmd/ovltest-ov2.inc" ] }
```

**`gen-task-asm.ps1`**, for an entry with `overlays`:

- refuses it on a library, and checks the fields, the count (1-31) and the size (1-4,096);
- before the task's import: `.const <name>OvWinSize`, `.const <name>OvCount`,
  `.var <name>OvFsName` (from `fsName`);
- after it, in all three variants: one segment per overlay, `.pseudopc <window>` around the
  overlay's source, with an `.assert` that it fits; and the **meta** segment, ten words of code
  offsets the same in every variant — the window, the stamp word, the size, the manager's
  `init`, `ensure`, `reset`, `res`, `depth`, `ok`, `delta` — and the window's end;
- in `gen-fixups.asm`: reads the meta; checks the window's reserved size against the manifest,
  the window inside the code and the stamp outside the window; derives and verifies each
  overlay's fixups (base/shift diff, check assembly, every other byte position-independent);
  computes the stamp; writes the code with the stamp patched in, the task's fixups, then the
  directory, bodies and tables; refuses a file of 32 KB or more.

**`check-task-headers.py`** validates the appended directory and lists the overlay count.

**Unchanged:** the loader; `build-reu.ps1`; `check-pool-budget.ps1` (it reads the header's code
size, which includes the window);
`tasks-stamp.ps1`.

## Costs

**Cycles** (`measure-cycles.py --only overlay`, `ovltest` at page `$70`: everything, the
manager's REU programming included, and one stall cycle per byte moved):

| | Cycles | Ceiling |
|---|---:|---|
| a change: 29 B, 4 fixups (3 transfers) | 1,074 | in `cycle-ceilings.json` |
| a change: 363 B, 48 fixups (5 transfers) | 4,141 | in `cycle-ceilings.json` |
| `ensure` with the overlay resident | 14 | in `cycle-ceilings.json` |
| a stub around a resident overlay | ~70 | worked out |

Per fixup the loop costs ~48 cycles, bounds check included; a transfer's set-up is ~90 cycles.
A 1 KB overlay with ~120 fixups and a 64-byte buffer makes ~6 transfers.

**Bytes**, resident in each task that uses overlays:

| | Bytes |
|---|---:|
| the manager (`OvManager`: resident code and state; `init` runs from the window) | 576 |
| a stub (`OvEntry`) | 27 |
| the fixup buffer | 17 + name length, at least 16 |
| the window | the largest overlay |

**What a task saves:** `Σ overlays − window − 576 − 27 × entries − buffer`, rounded to pages.
The facility pays once the overlays outside the window come to more than ~700 B: the
manager, the stubs and the slack before a code page.

## Worked examples: `basic` and `musedit`

Neither is converted. They are the two tasks that gate the pool; working them through shows
what an adoption involves and gains.

**`basic`** — 15,854 B, 1,824 fixups, 62 code pages, 18 B before a 63rd; live footprint 105 of
115 (code 62, `gfx.lib` 25, `fp.lib` 8, `fsread.lib` 2, `fswrite.lib` 8).

| Candidate | Group | Movable | Stays resident |
|---|---:|---:|---|
| the 25 graphics statements (`lab_gxctbl`) | 1,206 B | ~1,090 B with the 50 B table | `gxGlyphs` (128 B, state), `GETPIXEL` (43 B, a function), the pen colours, `gxBoxJmp` (a self-modified operand) |
| `SAVE`/`LOAD`/copy and `DIR` | 729 B | ~700 B | the working file's record |
| the line editor (`basicedit.inc`) | 1,137 B | ~950 B | `elBuf` and the scan variables |

What adopting it involves:

- **The dispatch.** `lab_1609` pushes a graphics token's vector from `lab_gxctbl` and jumps to
  `lab_igby`, which returns into the handler with the next character in A. A dispatch
  trampoline replaces every row, the real table moves into the window, and the index is kept
  in a byte rather than in Y across `lab_igby`.
- **Functions stay resident.** A statement's arguments are evaluated by resident EhBASIC code,
  which can call any function and any `FN`: with `GETPIXEL` in the graphics overlay,
  `SAVE "x"+STR$(GETPIXEL(1,1))` would enter it from inside the file overlay.
- **Errors leave by `jmp`.** An error goes to `lab_xerr`; it, STOP, `RUN`, `CLEAR`/`NEW` and every
  entered line flush the stack in `lab_1491`, which already ends `lda #$00` / `sta sufnxf`: one
  more `sta <m>.depth` (3 B) is the reset.
- **The fixup buffer.** `fioBuf` (256 B) is the file-I/O bounce buffer and the cache of the
  program line being executed. It can be lent to the manager with the hook emptying the cache
  (`lnLenZ = 0`); the rest of that line is then read byte by byte, and the next line refills it.

With graphics and files behind a ~1,090 B window: 1,790 moved − 1,090 window − ~705 of manager,
trampoline and stubs ≈ 0 B, **no page**. Graphics split into two ~550 B halves (window
~700 B): ≈ 355 B, **1 page**. With the line editor as a further overlay (window ~950 B):
2,740 − 950 − ~765 ≈ 1,025 B, **4 pages**, at a change on every typed line and every `INPUT`
that follows a graphics or file statement.

**`musedit`** — 18,147 B, 2,037 fixups, 71 code pages, 29 B before a 72nd; live footprint 109
(code 71, `sprite.lib` 1, `mouse.lib` 1, `fsread.lib` 2, `fswrite.lib` 8, `sid.lib` 17, 9
`kMalloc` pages).

| Candidate | Group | Notes |
|---|---:|---|
| command panel (`mq*`) | 1,010 B | opened by a key; the largest, so it sets the window |
| files: save (`muSv*`) and load (`muLd*`) | 444 B | load also runs at startup |
| splits and inserts (`muSplit*`, `muNcSplit`, `muIv*`) | 402 B | key-driven edits |
| phrases, links, bar prompt, find (`muPh*`, `muLink*`, `muBar*`, `muFind*`) | 528 B | key-driven |

`muMusicThread`, the player child, and everything it reaches stay resident, as do the frame
hook and the pointer; the history tables (`muHist*`, 329 B) are state. 2,384 moved − 1,010
window − ~735 of manager and stubs ≈ 640 B, **2 pages**; with the panel split in two (window
~530 B), ≈ 1,085 B, **4 pages**. (`musedit` and `basic` already hold `fsread.lib`, so the
manager's own reads save them no pages.)

**What changes these figures most** is how evenly a task's rarely run code splits: the window
is paid in full, so overlays of similar sizes save the most.

## Phases

### Phase 0 — the overlay report

- [ ] Implemented and tested.

- `tools/overlay-report.py <task> <label-pattern>...`: from `tools/assemble-tasks.sym` and the
  task's sources, per candidate group: its size; the **state** inside it (labels written by
  `sta`/`stx`/`sty`/`inc`/`dec`/`rol`/`ror`/`asl`/`lsr`, and self-modified operands); every
  **call and jump out** of the group, marked returning or not; every **reference into** it from
  outside. Any task, any grouping. Not built.

### Phase 1 — the build pipeline and the file format

- [x] Implemented and tested.

**Status:** done. The manifest's `overlays` object; `gen-task-asm.ps1`'s overlay segments, meta
segment and derivation; `gen-fixups.asm`'s checks, stamp and appended directory;
`check-task-headers.py`'s directory check; `ovltest.com` with three overlays (24 B / 3 fixups,
29 B / 4, 363 B / 48 — the last past offset 256 and with 40 address words, so several fixup
reads). A window reserving 256 bytes against a manifest's 512 fails the build with
"the window reserves 256 bytes, not the manifest's 512".

### Phase 2 — the manager

- [x] Implemented and tested.

**Status:** done. `src/tasks/overlay.inc` (`OvManager`, `OvEntry`);
`tests/py65/overlay_load.py` (22 checks); `measure-cycles.py --only overlay` with three
ceilings; `ovltest` in VICE: 9 of 9, twice in a row, and beside `ticker`.

### Phase 2b — a smaller manager

- [x] Implemented and tested.

**Status:** done: 747 → 491 B resident with `fsread.lib`, then 576 B reading the REU itself
(below); every change faster at each step (the ceilings went down).
`init`'s work runs from the window, which holds nothing until the first overlay; one read
routine takes a request (position and length, kept in the state) and checks for a short
read; the directory head is compared with a loop against the 7 bytes the build expects; the
refusals share one exit; the fixup loop indexes its buffer with X instead of stepping a
pointer (~48 cycles a fixup, from ~70), which more than pays for the read routine's call;
the read position is not advanced after the last buffer; the window's state needs no byte of
its own (`res = $FE`: `init` is there). Save and restore stay unrolled: one exchange loop for
both is ~20 B smaller and ~400 cycles a change slower. `overlay_load.py` gained a check
that `init` refuses once an overlay has replaced it.

The manager then stopped going through `fsread.lib`: `init` finds the file with the resident
`kReuFindFile`, and each read programs the REU itself, split at a bank's end so that a file
across a 512 KB step reads correctly. That removed the `LIB_FSREAD` requirement and the
save/restore of `kArg` and `srcPtr`, and made every change faster again (1,074 and 4,141
cycles, with nothing left uncounted); the bank checks and their split cost 85 B over the
`fsread.lib` version. `overlay_load.py`'s REU model wraps at a 512 KB step as VICE does, and two
checks put the step and a plain bank boundary inside overlay 2: the unsplit read fails the
first.

### Phase 3 — the tools and the documentation

- [ ] Partly implemented and tested — see below.

**Status:** §16 of [writing-relocatable-tasks.md](../writing-relocatable-tasks.md) documents the
facility; the manifest's readme names the field. Still open:
`tools/new-task.ps1 -Overlays <n>` to scaffold a task with a window, the manager and one stub
per overlay, and the dispatch-trampoline macro.

## Tests

| Test | What it proves |
|---|---|
| `gen-fixups.asm`'s own checks (build) | every overlay's fixups are right and every other byte is position-independent, in all three variants; each overlay fits; the window is the manifest's size; the file is under 32 KB |
| `check-task-headers.py` (build) | the part after the sentinel is a well-formed directory, and everything before it is exactly a task without overlays |
| `tests/py65/overlay_load.py` | on `ovltest.com` placed and relocated at pages `$53` and `$70` (`tools/py65overlay.py` serves the file): `init` finds the directory and the delta; each `ensure` leaves the window equal to the check assembly (delta 2) or to the base bytes with every fixup moved (delta `$1F`); the resident overlay costs no read; a change with the depth set is refused with the window untouched; `reset` clears the depth; out of range is refused; `kPtr`, `srcPtr` and `kArg` survive; a wrong stamp, a file without overlays and a missing file leave `ok` 0; a file cut inside an overlay gives `OV_ERR_READ` and `res = $FF`, and the next entry loads cleanly |
| `measure-cycles.py --only overlay` | the cost of two changes and of a resident `ensure`, with ceilings |
| `ovltest` in VICE | nine checks in the running system — every overlay, a reload, a nested entry refused, a non-returning exit and the reset, a number out of range, the depth back at 0 — twice in a row and beside an animating task |

## Decisions

1. **Option A with the manager as a macro** — built.
2. **The stamp's scope**: checked once, at `init`. A file replaced after `init` is not seen (see
   the risks).
3. **A refused entry** goes to the task's failure routine with the reason in A; the task
   decides whether to report and carry on or to exit. Never into the window.
4. **The buffer's size** is the task's: 16-256 bytes, even, at least the header's 17 + name
   length. `ovltest` uses 32 B, so its 48-fixup overlay takes three reads.

## Risks

- **A missed call path breaks rule 1** (an overlay replaced while on the stack). The run-time
  guard refuses rather than corrupts; the overlay report (Phase 0) is the design-time check.
- **A missed stack reset** leaves the depth set and every later change refused: a loud failure.
- **State left in an overlay** resets silently when it is reloaded. The report (Phase 0) will
  list stores into an overlay's own labels.
- **The task's file changes under it** after `init` (deleted, or another copied over it). The
  stamp catches it at the next start only.
- **The manager's size** decides whether adopting the facility pays (see the worked
  examples); Phase 2b is the remedy.
