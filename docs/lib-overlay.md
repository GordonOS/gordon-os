# `overlay.lib` — task overlays

Loads a task's **overlays**: code the task keeps in the REU, in overlay files beside its
task file, and brings into a window inside its code image one overlay at a time. It is lib
id 13, **lazy** (a task's first `kOvInit` loads it), and one shared copy serves every task
that uses overlays. How a task is set up to use them — the manifest, the window, the stubs,
the rules — is [writing-relocatable-tasks.md §16](writing-relocatable-tasks.md#16-overlays);
the design and its reasoning are in the overlays plan, which lives outside this repository
(`Documents/GordonOSPlans/overlays-plan.md`). This page is the library's own reference.

| | |
|---|---|
| Library | `overlay.lib` — lib id 13 (`LIB_OVERLAY`), `libMask` bit 13 (`$2000`), lazy |
| Source | `src/libs/overlay.asm`; the task side and the constants in `src/tasks/overlay.inc` |
| Size | 1,048 bytes of code — 5 pool pages |
| Entries | `kOvInit` at `$CCFA` (call index 54), `kOvChange` at `$CCFD` (call index 55) |
| Consumers | `ovltest` (the facility's self-test), `prolog` (ten pieces in `prolog.ovl`), `musedit` (five pieces in `musedit.ovl`), `covl` (two C overlays in `covl.ovl` and `covl.ov1`) |

An assembly task does not call the entries directly: the `OvManager` macro in
`src/tasks/overlay.inc` assembles the task's glue (`init`, `ensure`, `reset`), its control
block, the overlay files' names and its window, and the `OvEntry` stubs call `ensure`.
A C task uses the same file format and library through the generated `gos_ov_*` glue
(`gos_ov_init`, `gos_ov_enter`/`gos_ov_leave`, `gos_ov_change`) and `gos_ov_window`;
`tools/cc-build.py` compiles its C overlay sources and writes the files (see
[writing-relocatable-tasks.md §16](writing-relocatable-tasks.md#16-overlays) and
[c.md](c.md)). `ensure` answers the common case — the overlay is already in the window —
in the task, with one compare, and calls `kOvChange` only for a change.

**GordonProlog is what the facility makes possible.** The interpreter
([prolog.md](prolog.md)) is far larger than the pool could hold whole. Its resident core
(the solver, unification, the heap, the built-in dispatch: 47 pages) stays in the image,
and 17 KB of colder code is ten pieces in `prolog.ovl` taking turns in one 2 KB window:
the reader; the writer; assert, abolish and retract's unlink; the compaction with the
file streams; the sorting built-ins; the term and character built-ins; the prelude's
text; the garbage collector; the console's line reading with its font check, the
program files and `read/1`'s input; and the start-up with the font switch and the
grammar translator. A console line costs at most three changes (the line reading, the
reader, then the writer for the answer), and
nothing changes once per inference, so the
whole system runs in 112 of the pool's 115 pages at the speed of its resident core.

**`musedit` is the other user.** The editor ([musedit.md](musedit.md)) keeps its resident
core (the walk, the drawing, the undo stack, the image primitives and its 64 code pages)
in the image and five pieces in `musedit.ovl` (6,137 B; the largest is 2,279 B, leaving
25 B of the window for the next piece) behind one 2,304-byte window: the
note edits, the row deletes and armed duration, the command picker with its bar prompt and
link, startup and the tune file, and playback with its dots. Editing and playback need not
be resident together, the idle pass calls only resident code (the playback tick enters its
piece on a displayed frame), and each overlay keeps its own state in the task's instance
buffer and zero page, so nothing in the window is written to.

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

The two `no`s are the build's. `tools/gen-task-asm.ps1` and `tools/cc-build.py` refuse an
`overlays` object on a `kind: "lib"` entry, and `tools/check-task-headers.py` refuses
overlay files beside a library binary and beside a task whose built header carries
`KF_REENTRANT` — the flag lives in the task's own header, not in the manifest, so that half
is checked on the assembled binary. What a thread child may reach is the task author's to
keep: the task guide's [§16](writing-relocatable-tasks.md#16-overlays) has the rules an
overlay entry follows.

## The overlay files

A task's overlays live in **one to ten files**: `<stem>.ovl`, then `<stem>.ov1` ..
`<stem>.ov9`, where `<stem>` is the task's FS name before the dot (`ovltest.com` →
`ovltest.ovl`, `ovltest.ov1`). Each file is at most **64 KB** — a filesystem file's size is
16-bit — so a task can keep up to ~640 KB of overlay code; there are at most 31 overlays,
each at most the window's size (up to 4 KB). The build writes the files from the manifest
(`tools/gen-task-asm.ps1` for assembly tasks, `tools/cc-build.py` for C tasks) and seeds
them beside the task (`tools/build-reu.ps1`).

**`<stem>.ovl`** starts with the directory:

| Bytes | Field |
|---|---|
| 2 | `'O','V'` |
| 2 | the build stamp — the same 16-bit value is in the task's code |
| 1 | the overlay count, 1-31 |
| 2 | the window's size |
| 1 | the file count, 1-10 |
| 9 per overlay | its file (0 = this one), body offset, body length, fixup-table offset, fixup count — offsets within that file |

**Every further file** starts `'O','V'` + the stamp (4 bytes). After the heads, each file
holds its overlays' bodies, each followed by its fixup table (16-bit offsets into the body)
and `$FFFF`. Overlays are numbered across the files in order.

## The control block

Each task has one, in its own code image, laid out by the `OVB_*` constants in
`overlay.inc`; every call passes its address in `X` (low) and `Y` (high).

| Offset | Constant | Size | What |
|---:|---|---:|---|
| 0 | `OVB_RES` | 1 | the overlay in the window; `$FF` = none |
| 1 | `OVB_DEPTH` | 1 | overlay entries on the stack — the stubs count it, the task's `reset` clears it |
| 2 | `OVB_OK` | 1 | 1 once `kOvInit` has found and checked every file |
| 3 | `OVB_DELTA` | 1 | the task's page delta: the page its code was loaded at, less `$51` |
| 4 | `OVB_WANT` | 1 | the overlay a change is loading |
| 5 | `OVB_WIN` | 2 | the window's address |
| 7 | `OVB_NAMES` | 2 | the files' FS names, NUL-terminated, in file order |
| 9 | `OVB_HEAD` | 8 | the directory head this build expects (stamp `OVB_STAMP`, count `OVB_COUNT`, window size `OVB_WINSIZE`, file count `OVB_FILES`) |
| 17 | `OVB_FILE` | 5 per file | each file's REU address (3) and size (2), set by `kOvInit` |

## `kOvInit` — `$CCFA`

| In | Out |
|---|---|
| `X`/`Y` = the control block | `C` = 0: overlays are available — `OVB_OK` = 1, `OVB_DELTA` and every file's address and size set |
| | `C` = 1: no overlays — a file is missing, or the set is another build's (the stamp, the count, the window size or the file count differ), or a further file's head does not match; `OVB_OK` = 0 |

It finds each file with the resident `kReuFindFile` and compares `<stem>.ovl`'s directory
head and every further file's head with the control block. The delta comes from `taskHi`
for the calling task's slot. Running it again is harmless. Clobbers `A`, `X`, `Y`, `kArg` and
`kArg+1`; `kPtr` and `srcPtr` come back as they were.

## `kOvChange` — `$CCFD`

| In | Out |
|---|---|
| `A` = the overlay, `X`/`Y` = the control block | `C` = 0: the overlay is in the window, relocated; `OVB_RES` = the overlay |
| | `C` = 1, `A` = `OV_ERR_NOFILE` (1): `kOvInit` failed or was not called |
| | `C` = 1, `A` = `OV_ERR_BUSY` (2): `OVB_DEPTH` is not 0 — an overlay is on the stack, and the window is left alone |
| | `C` = 1, `A` = `OV_ERR_RANGE` (3): no such overlay |
| | `C` = 1, `A` = `OV_ERR_READ` (4): the entry is bad (a file the task does not have, a body longer than the window, an offset outside its body) or a read would pass the end of its file; `OVB_RES` = `$FF`, so the next change loads afresh |

It reads the overlay's directory entry from `<stem>.ovl`, then its body into the window and
its fixup table from the overlay's own file, 32 fixups at a time, adding `OVB_DELTA` to each
byte the table names. Clobbers `A`, `X`, `Y` and `kArg`..`kArg+7`; `kPtr` and `srcPtr` come
back as they were.

## Shared and reentrant

Every task that uses overlays calls the same copy, and a task can be preempted in the
middle of a change while another starts its own. So:

- **What a call carries from one step to the next is the task's**: its control block, its
  `kArg` block (the overlay's file, the body's length, the table position, the fixups left)
  and its `kPtr`/`srcPtr` — the scheduler saves the last two families per task.
- **The library's own bytes** — the 64-byte buffer and a read's scratch — are used only with
  interrupts off, from the set-up of a read to the end of what uses its result. A change
  keeps interrupts off while it reads a directory entry and moves the body (the REU holds the
  CPU for the body anyway), and for each buffer of 32 fixups.
- **A kernel call may use `srcPtr`** — `kReuFindFile`'s name compare and the syscall dispatch
  both do — so the library keeps the block's pointer on the stack across each one.

`tests/py65/overlay_load.py` checks it: one task is stopped in the middle of a change, with
interrupts on, while a second copy of the task makes its own change through the library;
both windows come out right.

## The REU

The files are read with the library's own REU transfers, programmed as the kernel programs
them ([c64_1750_REU_programming_guide.md](c64_1750_REU_programming_guide.md)): an immediate
REU-to-C64 transfer, during which the REU holds the CPU, so nothing polls.

- **The bank is never read back** from `$DF06`, which reads wrong on a REU larger than
  512 KB; the library keeps its own copy.
- **A read that crosses the end of a 64 KB bank is two transfers**, the second at the next
  bank's start with the bank written whole: one transfer across a 512 KB step would land
  512 KB lower (bug #244's trap). The test places a file across the step to prove it.
- **A read never passes the end of its file** — up to 64 KB, a carry out of 16 bits included:
  it is refused instead.

## Costs

| | Cycles |
|---|---:|
| `ensure` with the overlay resident (in the task, no library call) | 14 |
| a change: 29 B and 4 fixups | 1,471 |
| a change: 363 B and 48 fixups | 4,438 |

`measure-cycles.py --only overlay` measures these on `ovltest.com`, with the REU's
transfers modelled byte for byte (`tools/py65overlay.py`); `tools/cycle-ceilings.json` holds
them. The library holds its 5 pool pages while any task that has called it is alive
(`check-pool-budget.ps1` counts it in the task's `$LiveLazy` row). A task that uses overlays
carries its glue, a 17-byte control block plus 5 bytes per file, the files' names, a 27-byte
stub per entry point and its window.

Declare it in the header: `(1 << LIB_OVERLAY)` in `libMask`.
