# Overlays for relocatable tasks — implementation plan

> Item P1 of [future-improvements.md](../future-improvements.md). A general facility: any
> relocatable task can keep code it runs rarely in the REU and bring it into a window in its
> own image when it is needed. It is built and tested on `ovltest.com`: the library is
> [lib-overlay.md](../lib-overlay.md), how a task uses it is §16 of
> [writing-relocatable-tasks.md](../writing-relocatable-tasks.md). This plan is done; it keeps the
> reasoning and the measurements, and names three optional tools that are not built. It converts no existing task: `basic` and
> `musedit`, the two tasks that gate the pool, are worked through as examples.
>
> Figures are read from the built tree: code sizes and fixup counts from `tasks-out/*.bin`,
> group sizes from `tools/assemble-tasks.sym` against each task's own sources, pool figures
> from `tools/check-pool-budget.ps1`, cycles from `tools/measure-cycles.py --only overlay`.

## Contents

- [What an overlay buys, and what it does not](#what-an-overlay-buys-and-what-it-does-not)
- [The choices](#the-choices)
- [The design in one page](#the-design-in-one-page)
- [Which tasks can use overlays](#which-tasks-can-use-overlays)
- [What the investigation established](#what-the-investigation-established)
- [Build pipeline](#build-pipeline)
- [Costs](#costs)
- [Worked examples: `basic` and `musedit`](#worked-examples-basic-and-musedit)
- [Phases](#phases)
- [Tests](#tests)
- [Risks](#risks)

---

## What an overlay buys, and what it does not

The pool is 115 pages. While a task is alive it holds its code pages, its eager libraries, every
lazy library its code has called and its `kMalloc` blocks. Whatever the task holds is gone for
every other task, and a task whose code needs one more page needs it as part of one contiguous
run.

An overlay is the only mechanism in the system that lowers a task's **peak** footprint: code
that runs rarely stays in the REU, in overlay files, and is copied into a *window* inside the
task's code image when it is needed. The other levers do not lower the peak:

| Lever | Why it does not lower the peak |
|---|---|
| Making a library lazy | A lazy library is loaded at its first call and then **held until the task dies** (`check-pool-budget.ps1` counts it as live). A task that uses it needs its pages either way. |
| Moving a buffer to the instance buffer | Instance buffers come from the **data heap** at `$1D40-$1FFF`: 704 B shared by every running task (`musedit` alone takes 255). |
| Moving a buffer to `kMalloc` | A `kMalloc` block is pool pages. The code image shrinks and the footprint does not. |
| Shaving bytes | Worth doing first (O7), but bounded: a task's code is what it is. |

And it does more than lower a peak: with up to ten overlay files of 64 KB each, a task's code
can be many times what the pool could ever hold at once — a game with a title screen, levels,
cut scenes and an editor, each loaded when it is reached.

## The choices

**Where the overlays live: separate overlay files.** `<stem>.ovl` holds the directory, and up
to nine more files `<stem>.ov1` .. `<stem>.ov9` hold more overlays, each file up to 64 KB (a
filesystem file's size is 16-bit). Appending the overlays to the task's own file would keep
one file per task, but would cap a task's code and overlays together at that file's 64 KB;
separate files allow ~640 KB of overlays. The cost of separate files — a set that `copy`, `del`
or `rename` can break up — is caught by a **build stamp**: every file carries it, the task's
code carries it, and `init` refuses a set in which any file is missing or another build's, so
the failure is "no overlays", never wrong bytes.

**Who loads them: one shared library.** `overlay.lib` (lib 13, lazy) serves every task that
uses overlays; the task keeps only a small glue, a control block and its window. The library
reads the REU itself (the file is found with the resident `kReuFindFile`), so it needs no
other library. The alternatives, and why they are not built:

| | Why not |
|---|---|
| The manager assembled into each task | ~576 B in every task that uses overlays; the library holds one copy for all, at 5 pool pages while any user is alive. |
| A kernel call (`kOverlay`) | ~100 B of resident kernel that has no run of that size free. |
| Fixup-free overlays | Every absolute reference in an overlay through a resident vector: a rewrite of the code being moved, and slower. |

**What the library costs a single task** is the honest part: its 5 pages are added to the
footprint of the first task that uses it. A task with a few KB of overlays can come out worse
than without them (see the worked examples); the library pays when several tasks share it, and
when a task's overlays are much larger than any window — the case it is built for.

## The design in one page

1. **Overlays live in overlay files** beside the task's file: the directory in `<stem>.ovl`,
   further overlays in `<stem>.ov1` ..; the task's own file is a normal task file.
2. **The window is part of the task's code image**, `size` bytes the task's `OvManager`
   reserves, **assembled empty**: the first entry loads its overlay. It moves with the image by
   whole pages, which is all a fixup assumes; after a cold restart from eviction the window is
   empty again and the control block, in the image, is reset with it.
3. **`overlay.lib` loads them**: `kOvInit` finds every file with `kReuFindFile` and checks its
   head; `kOvChange` reads an overlay's directory entry, its body and its fixups with REU
   transfers it programs itself, and adds the task's page delta (`taskHi` less `$51`) to each
   fixup.
4. **Entry goes through resident stubs** in the task. A stub's `ensure` answers "already
   resident" in the task with one compare; only a change calls the library. A depth byte
   refuses to replace an overlay that is on the stack, and the task's stack-reset paths clear
   it.
5. **Reentrant**: what a change carries from step to step lives in the calling task's control
   block, `kArg` and `kPtr`/`srcPtr`, all saved per task; the library's own buffer and scratch
   are used only with interrupts off.
6. **The REU rules hold**: the bank is never read back from `$DF06`, a read that crosses a
   64 KB bank's end is two transfers (a 512 KB step would otherwise wrap), and a read never
   passes the end of its file.
7. **One manifest object turns it on**, and the build derives each overlay's fixups with the
   same three-assembly check a task body gets.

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

[lib-overlay.md](../lib-overlay.md#which-tasks-can-use-overlays) carries the same table in the
library's own reference.

## What the investigation established

- **The loader is untouched.** Overlays are not in the task's file, so nothing the loader or
  `dynParseHeader` reads changes; `check-task-headers.py` keeps its exact-size rule for task
  files and validates overlay files on their own.
- **Eviction is a cold restart.** A swapped task is reloaded from its file and restarted at its
  entry ([writing-relocatable-tasks.md](../writing-relocatable-tasks.md), *Pool*); nothing in
  the window survives a swap, and nothing has to.
- **A task can find its own page.** `taskHi` (`$1883`, one byte per slot, in
  [kernel-data.inc](../../src/tasks/kernel-data.inc)) is the page of the task's code; with the
  slot from `SYS_GETTID`, the delta is `taskHi[slot] − $51`.
- **`kReuFindFile`** (`$E0BA`) is resident: given a name in `kArg`, it leaves the file's 24-bit
  FS offset in `reuFsPtr` and its size in `reuFsRemain`; the FS data base is in
  `reuFsDataBaseLo/Hi/Bank`, all behind asserted aliases in `kernel-data.inc`. **It overwrites
  `srcPtr`** (its name compare goes through it), and so does the syscall dispatch (`jmp
  (srcPtr)`): a caller that keeps a pointer there keeps it on the stack across both.
- **The file record stays valid.** `compact`, the only command that moves files, refuses while
  any task other than the shell is alive (its Pass 0). A file deleted or replaced while its
  task runs is not covered; see the risks.
- **Two REU rules** ([c64_1750_REU_programming_guide.md](../c64_1750_REU_programming_guide.md)):
  `$DF06` reads back wrong on a REU larger than 512 KB, and a transfer that runs past `$FFFF`
  carries into the next bank except out of bank 7, 15, 23, ..., where the rest lands 512 KB
  lower (bug #244).
- **A task's file name is not in its header**: the generator derives the overlay files' names
  from the manifest's `fsName` and emits them for the task's source.
- **The fixup machinery extends directly**: an overlay assembled with `.pseudopc` at the
  window's address moves with the image in each variant, so the base/shift diff finds its
  fixups and the check assembly guards them.
- **Fixup density** is ~118 per KB of code in both big tasks: a 1 KB overlay carries ~120
  fixups.

## Build pipeline

**The manifest** (`ovltest`'s):

```json
"overlays": { "size": 512, "manager": "ovtOvm",
              "files": [ [ "src/tasks/cmd/ovltest-ov0.inc", "src/tasks/cmd/ovltest-ov1.inc" ],
                         [ "src/tasks/cmd/ovltest-ov2.inc" ] ] }
```

**`gen-task-asm.ps1`**: refuses `overlays` on a library, checks the fields, the counts (1-10
files, 1-31 overlays) and the window (1-4,096 bytes), and the files' FS names (at most 11
characters). Before the task's import it defines `<name>OvWinSize`, `<name>OvCount` and
`<name>OvNames`; after it, in all three variants, one segment per overlay at
`<manager>.win` with an `.assert` that it fits, and the **meta** segment — the window, the
stamp word and the manager's labels as code offsets, for the build and the tests (a macro
call's labels are not in the symbol file). In `gen-fixups.asm`: the window's reserved size
against the manifest, each overlay's fixups derived and verified, the stamp computed and
patched into the task's code, and the overlay files written: the directory, every file's head
and its overlays' bodies and tables, each file at most 64 KB.

**`build-reu.ps1`** seeds the overlay files beside the task; **`build-tasks.ps1`** clears old
ones with the old binaries; **`check-task-headers.py`** validates every set.

## Costs

**Cycles** (`measure-cycles.py --only overlay`, `ovltest` at page `$70`, everything included):

| | Cycles |
|---|---:|
| `ensure` with the overlay resident (in the task) | 14 |
| a stub around a resident overlay | ~70 |
| a change: 29 B, 4 fixups | 1,471 |
| a change: 363 B, 48 fixups | 4,438 |

**Bytes and pages:**

| | |
|---|---|
| `overlay.lib` | 1,048 B of code, **5 pool pages**, shared, held while any user is alive |
| per task: glue (`init`, `ensure`, `reset`) | ~25 B |
| per task: control block | 17 B + 5 B per overlay file |
| per task: the files' names | ~12 B per file |
| per entry point: a stub (`OvEntry`) | 27 B |
| per task: the window | the largest overlay |

**What a task saves:** `Σ overlays − window − (glue, block, names, stubs)`, rounded to pages,
**less 5 pages for the library** when no other task holds it.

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

The figures, with the library's 5 pages counted:

| Overlays | Window | Code saved | Pages | With the library |
|---|---:|---:|---:|---:|
| graphics + files | ~1,090 B | ~520 B | 2 | **3 worse** |
| graphics in two halves + files | ~700 B | ~880 B | 3 | **2 worse** |
| + the line editor | ~950 B | ~1,580 B | 6 | **1 better** |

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
hook and the pointer; the history tables (`muHist*`, 329 B) are state. All four behind a
~1,010 B window: ~1,170 B saved, 4 pages, **1 worse** with the library; with the panel in two
(window ~530 B): ~1,650 B, 6 pages, **1 better**.

**So for these two the facility is a wash**: their rarely run code is a few KB, and the
library's 5 pages take most of the saving. It pays for a task whose rarely run code is many
times a window — tens of KB of levels, screens or tools — and once two such tasks share the
library.

## Phases

### Phase 0 — the overlay report (optional, not built)

- [x] Not needed for the facility: a task's author finds an overlay's state, calls and
  references by hand, and the run-time guard refuses a change under a live overlay.

- `tools/overlay-report.py <task> <label-pattern>...`: from `tools/assemble-tasks.sym` and the
  task's sources, per candidate group: its size; the **state** inside it (labels written by
  `sta`/`stx`/`sty`/`inc`/`dec`/`rol`/`ror`/`asl`/`lsr`, and self-modified operands); every
  **call and jump out** of the group, marked returning or not; every **reference into** it from
  outside. Any task, any grouping.

### Phase 1 — the build pipeline and the file format

- [x] Implemented and tested.

**Status:** done. The manifest's `overlays` object (`files` or `sources`); the generator's
overlay segments, meta segment, derivation and overlay files; `check-task-headers.py`'s check
of every set; `build-reu.ps1` seeding the files. `ovltest.com` has three overlays in two files
(24 B / 3 fixups and 29 B / 4 in `ovltest.ovl`, 363 B / 48 — past offset 256, with 40 address
words — in `ovltest.ov1`). A window reserving 256 bytes against a manifest's 512 fails the
build.

### Phase 2 — the loader

- [x] Implemented and tested.

**Status:** done, as `overlay.lib` (lib 13, lazy, calls 54-55, its entries and name in the
18 bytes at `$CCFA` below the lib descriptors) and the task side in `src/tasks/overlay.inc`
(`OvManager`, `OvEntry`). `tests/py65/overlay_load.py` (33 checks, through
`tools/py65overlay.py`, whose REU model wraps at a 512 KB step as VICE does); three
`measure-cycles.py` ceilings; `ovltest` 9 of 9 in VICE, beside `ticker`. The harness
models the two kernel facts the library depends on: `kReuFindFile` and the syscall dispatch
overwrite `srcPtr`.

### Phase 3 — the tools and the documentation

- [x] Implemented and tested.

**Status:** done. [lib-overlay.md](../lib-overlay.md), §16 of
[writing-relocatable-tasks.md](../writing-relocatable-tasks.md) and the games guide document
it; the manifest's readme names the field. Optional, not built: the `-Overlays <n>` option of
`tools/new-task.ps1` — which scaffolds a plain task or command — to write a task with a manager
and one stub per overlay, and a dispatch-trampoline macro for tasks that enter many overlay
routines through one table.

## Tests

| Test | What it proves |
|---|---|
| `gen-fixups.asm`'s own checks (build) | every overlay's fixups are right and every other byte is position-independent, in all three variants; each overlay fits; the window is the manifest's size; each file is at most 64 KB |
| `check-task-headers.py` (build) | task files keep their exact size; every set of overlay files is well-formed |
| `tests/py65/overlay_load.py` | the task's glue and `overlay.lib` as built: the files' heads; every overlay at pages `$53` (against the check assembly) and `$70` (against the base bytes and fixups); a resident overlay costs no transfer; a change under a live overlay refused and `reset`; out of range refused; `kPtr`/`srcPtr` kept; a wrong stamp in either file, a missing second file and no files at all refused; a file cut short; overlay 2 across a 512 KB step and a bank boundary; an overlay 40 KB into a file; a read past 64 KB refused; task A stopped mid-change while task B changes through the same library |
| `measure-cycles.py --only overlay` | the cost of two changes and of a resident `ensure`, with ceilings |
| `ovltest` in VICE | nine checks in the running system, twice in a row and beside an animating task |

## Risks

- **A missed call path breaks rule 1** (an overlay replaced while on the stack). The run-time
  guard refuses rather than corrupts; the overlay report (Phase 0, not built) would be the design-time check.
- **A missed stack reset** leaves the depth set and every later change refused: a loud failure.
- **State left in an overlay** resets silently when it is reloaded.
- **An overlay file changes under a running task** (deleted, or another copied over it). The
  stamp catches it at the task's next start only.
- **The library's 5 pages** decide whether adopting overlays pays for a small task (see the
  worked examples).
- **A lazy load that fails** (the pool too full for the library at the first `kOvInit`) ends
  the task through the kernel's standard path, as for any lazy library; the task cannot carry
  on without overlays. `check-pool-budget.ps1` counts the library in the task's footprint, so
  a plan that cannot fit fails the build first.
