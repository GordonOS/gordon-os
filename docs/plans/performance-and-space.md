# Plan — Performance and Space Without Losing Features

> **Status:** proposed, nothing implemented. Written 2026-12-09 from a review of the tree at
> commit `4d09378`, with cycle counts measured under py65 (see [Measurements](#measurements)).
> Each item is meant to be picked up on its own in a later session: it says what is wrong,
> what fixing it buys, where the code is, how to change it, what can go wrong, and how to
> prove it worked. Line numbers are as of `4d09378`; search for the label if they have
> drifted.

## Contents

- [Progress](#progress)
- [How to work on any item](#how-to-work-on-any-item)
- [Overview and order](#overview-and-order)
- [Pool budget: `basic` and `musedit` keep fitting](#pool-budget-basic-and-musedit-keep-fitting)
- Fixes: [L2](#l2-granim-and-grview-load-gfxlib-and-never-call-it) ·
  [L6](#l6-edit-calls-stringlib-without-declaring-it) ·
  [B1](#b1-compact-moves-the-font-file-but-never-updates-fontrec) ·
  [B2](#b2-a-newly-loaded-task-can-be-woken-before-the-loader-has-finished-with-it) ·
  [B3](#b3-background-drawing-corrupts-the-surface-bugs-230-and-231)
- Speed: [4](#4-dont-save-and-restore-a-task-that-is-switching-to-itself) ·
  [5](#5-check-for-any-key-before-scanning-the-keyboard) ·
  [3](#3-fetch-glyphs-straight-from-the-font-into-the-screen) ·
  [6](#6-drop-the-status-poll-after-the-schedulers-fixed-size-reu-transfers) ·
  [7](#7-skip-the-sleep-loop-when-nothing-is-asleep)
- Libraries: [L1](#l1-replace-the-23-cold-stubs-with-one-generic-stub) ·
  [L3](#l3-split-filesyslib-into-a-read-half-and-a-write-half) ·
  [L4](#l4-split-gfxlibs-shapes-out) · [L5](#l5-dispatchers-for-the-existing-libraries)
- Space: [1](#1-remove-taskstackreulohi) · [2](#2-move-the-per-task-readstr-state-out-of-c64-ram)
- [Measurements](#measurements) · [Where the tree's own notes disagree](#where-the-trees-own-notes-disagree)
- [Considered and not worth doing](#considered-and-not-worth-doing)
- [Further improvements (lower priority, optional)](#further-improvements-lower-priority-optional)

---

## Progress

**The gate.** One item at a time, **in this exact order**. A box is ticked
**only after the user has tested that item and said so**; the next item is not
started until then. Every item carries the same box at its own heading, so tick
both in the same edit and the list and the record cannot drift apart.

The order is [the suggested one](#overview-and-order), with two orderings forced
by the code: B1 before 3 (a stale `fontRec` hides a regression in the new glyph
path), and item 1 before any further core-part-1 item (R2/R3/R4/V1 all want the
same core part 1 run — see [the shared budget](#how-to-work-on-any-item)). Items 1,
R2 and R3 have landed, so that second ordering no longer binds.

**Main line**

- [x] [L2](#l2-granim-and-grview-load-gfxlib-and-never-call-it) — `granim` and `grview` stop loading `gfx.lib`
- [x] [L6](#l6-edit-calls-stringlib-without-declaring-it) — `edit` declares the `string.lib` it calls
- [x] [B1](#b1-compact-moves-the-font-file-but-never-updates-fontrec) — `compact` keeps the font record valid (reproduce first)
- [x] [B2](#b2-a-newly-loaded-task-can-be-woken-before-the-loader-has-finished-with-it) — spawn resets the sleep counter (reproduce first)
- [x] [4](#4-dont-save-and-restore-a-task-that-is-switching-to-itself) — skip the switch when the task stays
- [x] [5](#5-check-for-any-key-before-scanning-the-keyboard) — any-key check before the keyboard scan
- [x] [3](#3-fetch-glyphs-straight-from-the-font-into-the-screen) — glyph DMA straight to the screen (after B1)
- [x] [L1](#l1-replace-the-23-cold-stubs-with-one-generic-stub) — one generic lazy stub, 42 free call slots
- [x] [L3](#l3-split-filesyslib-into-a-read-half-and-a-write-half) — `filesys.lib` splits into `fsread.lib` + `fswrite.lib`
- [x] [6](#6-drop-the-status-poll-after-the-schedulers-fixed-size-reu-transfers) — no status poll after the scheduler's DMAs (VICE-verified; untested on a C64 Ultimate)
- [x] [1](#1-remove-taskstackreulohi) — drop `taskStackReuLo/Hi`
- [x] [2](#2-move-the-per-task-readstr-state-out-of-c64-ram) — move the per-task `readStr` state into the kArg DMA
- [x] [B3](#b3-background-drawing-corrupts-the-surface-bugs-230-and-231) — background drawing no longer corrupts the surface (bugs #230/#231, found after K2)
- [x] Bug #229 — a half-typed shell line survives switching screens (found while testing 2; fix rides on its switch block, see [bugs.md](../bugs.md) and [2](#2-move-the-per-task-readstr-state-out-of-c64-ram))

**Further improvements** — lower priority. Done ones first, then the open ones **in the
recommended order** (decided 2026-12-10, after a review of the tree once J2 was in; the
reasons are under [Recommended order](#recommended-order-for-the-open-items)).

- [x] [R1](#r1-input-waits-yield-the-cpu) — input waits yield the CPU
- [x] [R2](#r2-brk-kills-the-faulting-task) — `BRK` kills the faulting task
- [x] [R3](#r3-runstoprestore-breaks-the-focused-task) — RUN/STOP+RESTORE breaks the focused task
- [x] [J2](#j2-joystick-input-in-its-own-joylib) — joystick input in its own `joy.lib`

Open, in order:

1. [x] [C1](#c1-ci-builds-the-kernel-and-tasks) — CI builds the kernel and tasks
2. [x] [K2](#k2-key-waits-block-instead-of-polling) — key waits block instead of polling
3. [x] [K1](#k1-move-the-line-editor-into-stringlib) — the line editor moves into `string.lib`
4. [x] [K5](#k5-screen-calls-move-into-screenlib) — `kShareScreen` and four unused screen calls move into a new `screen.lib` (decided 2026-12-10: before K3)
5. [x] [K3](#k3-one-shared-helper-for-reu-transfer-setup) — one shared helper for REU transfer setup
6. [x] [R6](#r6-interface-version-in-task-headers) — interface version in task headers
7. [x] [K4](#k4-consolidate-the-kernel-layout) — consolidate the kernel layout (decided 2026-12-10: a one-time repack, no address restrictions; the pool grows by 4 pages, leaving kernel space for V1, V2, R4 and R5)
8. [x] [K6](#k6-sprite-art-in-one-run) — the eight sprite slots move into one run at `$0200-$03FF`; EhBASIC's page-2 block moves into `basic` (decided 2026-12-10: before S1)
9. [x] [S1](#s1-the-shells-messages-move-to-a-file-in-the-reu) — the shell's messages move to a file in the REU (decided 2026-12-10: after K4)
10. [x] [C2](#c2-py65-functional-tests-of-kernel-routines) — py65 tests of kernel routines
11. [x] [F1](#f1-shell-history-and-completion) — shell history and completion
12. [x] [V1](#v1-a-vertical-blank-callback-for-the-display-owner) — vertical-blank callback
13. [x] [V2](#v2-raster-splits-through-a-cia-2-nmi) — raster splits through a CIA #2 NMI
14. [x] [V3](#v3-the-sprite-commit-from-the-nmi) — the sprite commit and the frame counter from the NMI (decided 2026-12-11: after V2's chunked transfers)
15. [x] [S3](#s3-twenty-task-slots-instead-of-twenty-four) — twenty task slots instead of twenty-four (decided 2026-12-11: before S2, to fund the kernel space S2 and later items will want)
16. [x] [S2](#s2-sprite-multiplexing-in-spritelib-on-raster-splits) — sprite multiplexing on V2's raster splits (`sprmult.lib` and the `sprmult` demo)
17. [ ] [R7](#r7-compact-check-a-read-only-filesystem-check) — `compact check`
18. [ ] [R5](#r5-a-build-with-runtime-checks) — a build with runtime checks
19. [ ] [C3](#c3-headless-vice-smoke-test) — headless VICE smoke test
20. [ ] [P2](#p2-move-constant-tables-out-of-the-two-big-tasks) — move constant tables out of the two big tasks
21. [ ] [P1](#p1-overlays-for-basic-and-musedit) — overlays for `basic` and `musedit`
22. [ ] [F2](#f2-persistence-and-clock-on-the-ultimate) — Ultimate persistence and clock
23. [ ] [D1](#d1-kernel-symbols-in-the-vice-monitor) — kernel symbols in the VICE monitor
24. [ ] [D2](#d2-new-task-scaffold) — new-task scaffold
25. [ ] [R4](#r4-refuse-to-boot-on-an-reu-smaller-than-16-mb) — refuse to boot on a small REU (only if space is left after the rest)
26. [ ] [D3](#d3-docs-housekeeping) — docs housekeeping

**Not steps, no box:** [7](#7-skip-the-sleep-loop-when-nothing-is-asleep) and
[L4](#l4-split-gfxlibs-shapes-out) are not recommended;
[L5](#l5-dispatchers-for-the-existing-libraries) is not recommended for existing
libraries but is the right pattern for new ones.

---

## How to work on any item

**One item at a time.** [Progress](#progress) is the gate: an item is started only
when the one before it is ticked, and a tick means the user has tested it.

**Build and check.** The build scripts call bare `python` for some checks, so put the repo
venv first on the PATH (it has `py65`; `docs/development.md` lists the other packages):

```powershell
$env:PATH = "$PWD\.venv\Scripts;$env:PATH"
powershell -NoProfile -ExecutionPolicy Bypass -File tools/build-kernel.ps1   # kernel + asserts
powershell -NoProfile -ExecutionPolicy Bypass -File tools/build-tasks.ps1    # tasks + libraries
powershell -NoProfile -ExecutionPolicy Bypass -File tools/build-reu.ps1      # seed reu/REU.bin
powershell -NoProfile -ExecutionPolicy Bypass -File tools/verify-map.ps1     # layout gate
powershell -NoProfile -ExecutionPolicy Bypass -File tools/check-pool-budget.ps1
```

**The layout rules that bite.**

- The kernel is laid out in chains of code with `.pc` pins between them, and many
  addresses are ABI: tasks and `gfx.lib` hard-code them, and `main.asm` asserts them.
  `tools/verify-map.ps1` rebuilds the kernel and checks every free pocket. It expects
  **263 B across 35 pockets** today. A change that is meant to move those figures passes
  `-ExpectTotal`/`-ExpectPockets` and updates [memory-map.md](../memory-map.md) in the same
  commit.
- **Kernel core part 1** (`$0810-$0EBF`: `init`, scheduler, IRQ, the syscall dispatcher and
  its `syscallTbl` at `$0E43`, then `kbAnyKey` and `reuDma8`) is one chain. Its growth room
  is the **224 B run `$0EC0-$0F9F`** -- the largest run in the kernel -- and
  `clearKArgShadow` takes the top of that run at `$0FA0-$0FBF`, growing *downward* into it.
  **One thing inside core part 1 is published:** `osName`/`osVersion`, which the shell reads
  at `$0AD0`/`$0AD9` (asserted). They are pinned with `.pc = $0AD0`, so `init` can change
  size freely (its spare room is the 62 B run `$0A92-$0ACF` just below them); code after
  the strings (scheduler, IRQ, dispatcher) can grow or shrink, limited by `.assert
  "syscall: table ends below the sprite band"`. The sprite slots are pages 2-3
  (`$0200-$03FF`), below the kernel.
- **Kernel core part 2** (`$0FCC-$13C9`: `spawnCore`, syscalls) has only **7 B** of
  headroom before `reuDirBuf` (`kernelCoreEnd <= $13D4`).
- The **`$E11A` band** (`kernel-vars.inc`, `screen-io.inc`, `keyboard.inc`, ...) is pinned:
  `keyrpt.com` pokes `keybRepeatLda`, and gfx.lib's scratch aliases sit above it. A size
  change there must be paid back with a NOP/`.fill` sled so later addresses do not move.
- `src/tasks/kernel-data.inc` is the task-facing copy of kernel addresses. It is **not**
  covered by the kernel's asserts, so a moved address that it names breaks tasks silently.

**The kernel's free space is a shared budget.** [verify-map.ps1](../../tools/verify-map.ps1)
reports **263 B across 35 pockets** today, and the largest runs are: **77 B** at
`$42B7-$4303` (after `sprmult.lib`'s entries, below the dynamic task tables), **29 B** at
`$0F6D-$0F89` (after `reu-run.inc` in core part 1, the core's growth room), **18 B** at
`$CCFA-$CD0B` (after `frame-scroll.inc`, below the pinned `libNameLo`), **17 B** at
`$52EF-$52FF` (the loader's headroom), **16 B** at `$FFD6-$FFE5` (between the frame state
and `kLibHold`) and **9 B** at `$CA62-$CA6A`. Everything else is 8 B or smaller; the `$ECDC`
code chain's growth room is **2 B** at `$FC3D-$FC3E`, below the `$FC3F` scratch anchor.

The items below still want kernel code:

| item | code | home |
|---|---|---|
| R4 -- refuse a small REU | ~60 B | `init` code: the `$0A92` run, or the core run |
| V1 -- vertical-blank callback | ~55 B (dispatch + `vblForget`) + 3 B data | the core run |
| V2 -- NMI raster splits | ~4 B in `stackDma`; the rest in `$FFA5`, `init` and the `$1BC3` run | the stub-band tail |
| R5 -- a build with runtime checks | wraps existing routines, so a chain and not a pocket | -- |
| **total** | **~120 B against 224 B** | |

So those items fit the core run with ~100 B to spare. R1/R2/R3 are already in
(`scanOrYield` in the boot-tail run at `$CC7D`, the BRK path in the IRQ, the break request
in the scheduler), item 2's `clearKArgShadow` is the 32 B at the top of the run, and R6
spent the loader band's headroom (36 B left below `$52DC`). A routine that grows takes bytes
from a *free run*, never from a pinned band.

**verify-map pins named checks, not just totals.** A size change in a band fails the gate
through a *specific* check, and `-ExpectTotal`/`-ExpectPockets` do not cover them:

| check | value today | moves when |
|---|---|---|
| `free total` / `pocket count` | 705 / 30 | any pocket changes |
| `core run 0EC0` | 224 B | core part 1 or `clearKArgShadow` grows |
| `chain tail` (room below `$FC3F`) | 13 B | anything in the `$ECDC-$FC3E` chain grows |
| `core headroom` (after `kernelCoreEnd` `$13CD`) | 7 B | any core part 2 growth |
| `stub tail 1BC3` (before `screen.lib`'s name `$1C58`) | 149 B | the stubs or the library names |
| `loader headroom` (after `dlProbeFit`, below `$5300`) | 36 B | the loader band |
| `boot tail CCC3` / `init tail 0A92` | 73 B / 62 B | `readstr-resume.inc` / `init` |
| `lib entries FF7E` | 39 B | `sid.lib`/`ipc.lib`/`fsread.lib` entries or their names |

**Measuring.** `.venv/Scripts/python tools/measure-cycles.py` (Linux/macOS:
`.venv/bin/python`) runs the built kernel under py65 and prints the table in
[Measurements](#measurements). It loads `build/gordon-os.prg` and `build/main.sym`,
emulates an REU that really performs each transfer against a copy of `reu/REU.bin` and
charges one stall cycle per byte, makes `$DC01` read `$FF` (no key), sets the kernel state
each path needs by hand, and counts cycles from entry to return. `--only
switch|irq|text|reu` runs one group. Run it before and after every speed item and record
the result in that item's section. If an item renames a label the tool uses, or adds
state a path depends on (item 4's `stPrev`/`stNext`, for instance), update the tool in the
same change.

**The pool budget is a hard rule.** Every item must leave `basic` at 108 and `musedit` at
103 of the pool's 109 pages, or lower; see
[Pool budget](#pool-budget-basic-and-musedit-keep-fitting).

**Docs to keep in step.** [memory-map.md](../memory-map.md) (any address change),
[kernel.md](../kernel.md), [dynamic-libraries.md](../dynamic-libraries.md) and
[limitations.md](../limitations.md) §5 (library items), [bugs.md](../bugs.md) (each
confirmed bug gets the next number), and the generated call inventories
(`tools/gen-call-inventory.ps1`, checked by `verify-inventory-docs.ps1` in CI).

---

## Overview and order

| # | Item | Kind | Gain | Effort / risk | Depends on |
|---|---|---|---|---|---|
| L2 | `granim`/`grview` stop loading `gfx.lib` | fix | 26 pool pages per run | one line each, low | — |
| L6 | `edit` declares `string.lib` | fix | removes a stranded-library path | one line, low | — |
| B1 | `compact` keeps the font record valid | bug | correct text after `compact` | small, low (task code only) | confirm first |
| B2 | spawn resets the sleep counter | bug | removes a rare early wake | 3 B in core part 2, low | confirm first |
| 4 | skip the switch when the task stays | speed | ~900 cycles/tick when the focused task is alone (~5.5% CPU) | medium | — |
| 5 | any-key check before the scan | speed | ~340 cycles/tick with no key (~2% CPU) | small, low | — |
| 3 | glyph DMA straight to the screen | speed | 503 of 1,218 cycles per character (41%); costs bytes in three bands (see the item) | medium | B1 |
| L1 | one generic lazy stub | space + slots | **268 B** kernel (free total 291 → 559), call slots 42 → 84 | medium | — |
| L3 | split `filesys.lib` read/write | pool | **8 pages** free at an idle shell (29 → 21); `sidplay`/`godzi` lost a declaration they never used | medium | L1 helps, not required |
| 6 | no status poll after scheduler DMAs | speed | 36–144 cycles/switch | small, needs C64U test | — |
| 1 | drop `taskStackReuLo/Hi` | space | 48 B data pocket + 54 B code | small, low | — |
| 2 | merge `readStr` save into the kArg DMA | space + speed | 144 B + 70 B, ~100 cycles/switch | medium | 1 |
| 7 | skip the sleep loop | speed | 20 cycles per slot | fragile | **not recommended** |
| L4 | split `gfx.lib` shapes | pool | only demos benefit | — | **not recommended** |
| L5 | dispatchers for existing libraries | slots | ≤ 9 slots, costs cycles | — | **not recommended** |

**Suggested order:** L2 and L6 (trivial), confirm B1/B2 and fix them, then 4 and 5 (the
biggest CPU wins, both small), then 3, then L1 (if new library calls are needed soon, do L1
first: it is what lifts the call-slot ceiling), then L3, then 6, 1 and 2.

⚠️ **Two orderings are forced on top of the list above.** B1 must come before 3 (a stale
`fontRec` makes a regression in the new glyph path look identical to the old bug). Item 1
had to come before the lower-priority core items: it returns 54 B to the core part 1 run
they all draw on. Item 1, R2 and R3 have landed and that run is 224 B today, so the
remaining items have room — see [the shared budget](#how-to-work-on-any-item).

---

## Pool budget: `basic` and `musedit` keep fitting

`basic` and `musedit` are the two tasks with almost no room left in the 109-page task pool
(`$5700-$C3FF`, `POOL_BASE`/`POOL_SIZE` in [pool.inc](../../src/kernel/pool.inc)). Their
live footprint, from `tools/check-pool-budget.ps1` on `4d09378`; the code-slack column is
that task's header code size (+5/+6 in `tasks-out/*.bin`) against its next 256-byte page:

| Task | Code | Libraries | `kMalloc` | Total | Margin | Code bytes left before its next page |
|---|---:|---|---:|---:|---:|---:|
| `basic` | 64 | gfx 26 + fp 8 + filesys 10 | — | **108** | 1 | 7 B |
| `musedit` | 69 | sprite 1 + mouse 2 + filesys 10 + sid 15 | 6 | **103** | 6 | 2 B |

**What the plan changes for them: nothing.** Item by item:

- **Kernel-only items** (1, 2, 3, 4, 5, 6, B2, L1): the kernel is outside the pool. None of
  them may touch `POOL_BASE`, `POOL_SIZE` or the `$5700-$C3FF` range; all the space they
  need comes from the free pockets listed in each item. The band just below the pool
  (`rasterCommit` ends at `$56FD`) is not used by any item.
- **Items that change other tasks** (L2 `granim`/`grview`, L6 `edit`, B1 `compact`): neither
  `basic` nor `musedit` is touched, and the touched tasks keep wide margins (`edit` goes from
  78 to 80 pages with L6; `compact` has 235 B of code slack for B1's ~40 B).
- **L3 (the `filesys` split) is the only item that touches both**, because both load
  `filesys.lib`. It was **built as a prototype** (a throwaway worktree, read routines moved
  unchanged into `fsread.asm`) to check this rather than estimate it:

  | Library | Code | Pages | Bytes left before another page |
  |---|---:|---:|---:|
  | `filesys.lib` today | 2,438 B | 10 | 122 B |
  | `filesys.lib` write half | 1,994 B | 8 | 54 B |
  | `fsread.lib` read half | 444 B | 2 | 68 B |

  `basic` and `musedit` call both halves, so they hold 8 + 2 = 10 pages: **108 and 103,
  unchanged**. Their own binaries came out byte-identical in size (20,315 and 21,832 B).
  Placement cannot get harder either: libraries are placed as contiguous runs from the top
  of the pool, and any free run that holds 10 pages also holds an 8-page run and a 2-page
  run. Walking the usual case, `run basic` from an idle shell: the shell is evicted, its
  `string.lib` (placed just below the shell's filesystem library) frees into the run below
  it, `basic`'s code goes to the bottom, `gfx` and `fp` come down from the top, and the
  8-page write half later fits the 9 pages left between them, leaving the same 1 page spare.

**How it stays that way while the plan is implemented.**
1. `tools/build-tasks.ps1` already runs `check-pool-budget.ps1`, which fails the build if
   any task's live footprint exceeds 109 pages.
2. Before and after every item, compare the `basic` and `musedit` lines of
   `check-pool-budget.ps1`. Any increase is a regression, even if it still fits.
3. L3 adds size asserts to both halves (see L3) so neither can silently gain a page.
4. Run `run basic` (with a program that uses the working file) and `run musedit <tune>`
   from a freshly booted shell after L3 and after any loader change; `pool` must show the
   same totals as before.

---

## Fixes

### L2. `granim` and `grview` load `gfx.lib` and never call it

- [x] Implemented and tested.

**Problem.** Both tasks declare `(1 << LIB_GFX)` in their header libMask
([granim.asm:44](../../src/tasks/dynamic/granim.asm#L44),
[grview.asm:26](../../src/tasks/dynamic/grview.asm#L26)). `gfx.lib` is an **eager**
library (`libEager` in `main.asm`), so the loader brings in all 26 pages (6.5 KB) when either
task starts. Neither task calls any of its 13 entries: their only library calls are
`kReuOpen`/`kReuReadAt` (`filesys.lib`). `kSetGfxMode`, which both do call, is resident
kernel code ([kernel.asm:197](../../src/kernel/kernel.asm#L197)), and nothing in the kernel
calls into `gfx.lib`.

**What it solves.** `granim` drops from 41 to 15 pool pages and `grview` from 39 to 13
(`check-pool-budget.ps1`), and each start skips a 6.5 KB library load. On a busy system
that is the difference between loading next to other tasks and evicting them.

**How to implement.**
1. In both files change the libMask word to `(1 << LIB_FILESYS)`.
2. Rebuild tasks and REU.

**Traps.** None known. If a hidden dependency exists, the symptom would be a call through
an unpatched `jmp libTrap` entry, which returns `C=1` and does nothing; look for a blank
picture or a missing frame.

**Verify.** `run grview mc`, `run grview hires`, `run granim llama` (play to the end, press a
key, F-key away and back during playback). `pool` while each runs must show no `gfx` row.
`check-pool-budget.ps1` shows the new totals.

**Done when** both tasks run as before and `pool` shows no `gfx.lib` while they run.

### L6. `edit` calls `string.lib` without declaring it

- [x] Implemented and tested.

**Problem.** [edit.inc:3480](../../src/tasks/dynamic/edit.inc#L3480) calls `kByteToHex`,
a `string.lib` entry, but `edit`'s libMask
([edit.asm:18](../../src/tasks/dynamic/edit.asm#L18)) is `(1 << LIB_FILESYS)` only. The
system's rule is "the declaration is the ownership" ([dynamic-libraries.md](../dynamic-libraries.md)
§1, `kLibHold`): a library loaded by an undeclared call has refcount 0, cannot be freed, and
strands its pages until a reboot.

**What it solves.** Today it works only because the shell holds `string.lib` (ref 1). If the
shell has been evicted (`run basic` does that) or exits, `edit`'s call would load
`string.lib` with no owner and strand 2 pages for the rest of the session.

**How to implement.**
1. `edit.asm:18`: `.word (1 << LIB_FILESYS) | (1 << LIB_STRING)`.
2. **`tools/check-pool-budget.ps1`**: `edit`'s `$LiveLazy` row must gain `'string.lib'`. The
   tool derives a task's lazy loaders from that table, never from the header, so without the
   row the footprint stays at 78 and **under-counts by the 2 pages the fix makes it own** —
   which is exactly the under-count the tool's own comment says the gate exists to prevent.
   With the row: `edit` 78 → **80** pages, margin 29.
3. Optional but recommended: a build check so this cannot recur. Map each library's entry
   names (`libJumpLo` rows in `main.asm`) to its id, scan each task's sources (comments
   stripped; `basic.asm` includes `ehbasic.asm`) for references, and fail if a referenced
   library is not in the task's libMask. Wire it into `build-tasks.ps1` next to
   `check-lib-call-args.py`, into `.github/workflows/gates.yml`, and into the gate table in
   `development.md` — it reads the tree only, so it belongs in CI too.
   A scan that flags **used and undeclared** only is not tripped by the two cases that look
   like false positives: `mouse.com` writes `mouseKind` (a kernel byte) and calls no entry,
   and an unused **lazy** declaration costs nothing at run time (`godzi`/`sidplay` declare
   `filesys` but `sid.lib` reads files through resident `kReuFindFile`/`kReuDmaRange`). No
   whitelist is needed.

**Verify.** `run edit`, open a file, check the title/status area that prints the task id
(the hex at `ED_TASKID`). `pool` shows `string (ref 2)` while the shell is also running.

**Done when** `edit` declares what it calls, and (if done) the build check passes on the tree.

### B1. `compact` moves the font file but never updates `fontRec*`

- [x] Implemented and tested.

**Status: confirmed and fixed 2026-12-09** — reproduced in VICE, then fixed; see
*Reproduced* below.

**Problem.** The text font is found once at boot: `bootFontResolve`
([font-help.inc:19](../../src/kernel/font-help.inc#L19)) stores the font's FS data offset in
`fontRecLo/Mid/Hi` (`$19DB-$19DD`, published to tasks as `FONT_REC_*`). `fontGlyph` and
`gfx.lib`'s `gxChar` read it on every glyph, and `setfont.com` rewrites it. `compact.com`
moves each live file's data down over freed space and re-points the file's directory entry
([compact.inc:796-830](../../src/tasks/cmd/compact.inc#L796), the `cmpP2Move` block), but
nothing there touches `FONT_REC_*`. `gordon.fnt` sits at FS offset 134,158 with many files
before it, so deleting any of them and compacting should move the font's data while the
record still points at the old offset.

**Reproduced in VICE (2026-12-09).** 50 files sit below the font; `mtest.com` (1,917 B) was
deleted and `compact` run:

| step | `FONT_REC` | screen |
|---|---|---|
| boot | `$0E $0C $02` = 134,158 (== the font's directory offset) | correct |
| `del mtest.com`, `compact` (`reclaim $00db44`) | **unchanged** 134,158 | rows already drawn stay correct; everything drawn after decodes as `?` |
| `setfont gordon` | `$91 $04 $02` = **132,241** (= 134,158 − 1,917) | `font set` prints correctly at once |

The `setfont` step is the proof: nothing else changed, and correcting the record fixes the
text. `frameCount` advanced throughout, so the machine was never hung.

**What it solves.** Correct text after the documented way of reclaiming FS space.

**How to implement** (task code only: `compact` adds no kernel bytes, by its own rule in its
header).
1. In `cmpP2Move`, inside the existing SEI window that re-points the entry (after the final
   `jsr kReuDirPageDma` that writes the entry back, before `cli`), compare the 3-byte
   **`CMP_OFF`** with `FONT_REC_LO/MID/HI` (use the file's `:ldC`/`:cpC` instance macros).
   ⚠️ **`CMP_OFF`, not `CMP_MSRC`**: `cmpMove` advances `MSRC` and `MDST` as it copies, so
   after the move `MSRC` holds `src + len`. `OFF` and `DEST` are the untouched originals,
   which is why the entry re-point already reads `CMP_DEST`.
2. If all three match, store `CMP_DEST`'s three bytes into `FONT_REC_LO/MID/HI` while still
   SEI'd, so no glyph fetch sees two of three bytes updated. 48 B; `compact` stays at 12 pages.
3. The window is already SEI'd and nothing else can print during the move (Pass 0 refuses to
   run while any task other than `compact` and its shell is alive or sleeping), so no
   further locking is needed.
4. **Deferred:** if the current font's own entry is a **tombstone** (its file was deleted while
   in use), its data is about to be overwritten and `setfont` becomes the only cure. Guarding
   it means either a Pass 1 refusal or leaving the tombstone unreclaimed — and Pass 2 advances
   `CMP_DEST` per entry, so *that* would have to honour the same rule. Deliberately left out
   of the first fix: it is a separate, self-inflicted case and a second testable change.

**Also check.** Sprite sheets store resolved FS offsets too (`spriteSheetLo/Mid/Hi`,
[sprite.inc](../../src/kernel/sprite.inc), per task in REU blocks). Pass 0 refuses to run while
any task other than `compact` and its shell is alive **or sleeping**, so nothing can be
resolving a sheet during a compact; and a swapped task's pages are freed and it is
cold-restarted from its entry when it comes back, so it resolves its sheets again. Neither
path needed a change.

**Verify.** The repro above shows correct text after the fix — and it was re-run on the reseeded
image: `compact.com` grew 48 B, so `gordon.fnt` moved to **134,206**; `del mtest.com` + `compact` then
left `FONT_REC` at **132,289** (exactly −1,917), and `compact`'s own trailing status lines, `ver` and a
full `dir` all printed correctly, where before the fix every one of them drew `?`. `bugs.md` #227 has
the run.

**Done when** text is correct after `del` + `compact` with the font moved, and bugs.md
records it.

### B2. A newly loaded task can be woken before the loader has finished with it

- [x] Implemented and tested.

**Status: confirmed and fixed 2026-12-09.** The wake is demonstrated deterministically
under py65 (below); the window and the stale counter follow from the code. Not raced in VICE.

**Problem.** While the loader registers a new task it parks it in `TA_SLEEPING` as a
"hold", so the scheduler will not run it and eviction will not pick it
([dynload.inc:775](../../src/kernel/dynload.inc#L775) in `rnSpawnOk`,
[dynload.inc:873](../../src/kernel/dynload.inc#L873) in `rlSpawnOk`). It sets `TA_ALIVE` at
`dlRegNoEager` ([dynload.inc:1820](../../src/kernel/dynload.inc#L1820)) once registration
and the eager library loads are done. But:

- the IRQ's sleep loop ([irq.inc:42-57](../../src/kernel/irq.inc#L42)) decrements
  `taskSleepTicks` for **every** `TA_SLEEPING` slot and sets it `TA_ALIVE` when the count
  reaches 0;
- `taskSleepTicks` is written only by `sysSleep`
  ([syscall.inc:806](../../src/kernel/syscall.inc#L806)); spawn never resets it, so a slot
  whose previous task was killed mid-sleep keeps its leftover count;
- interrupts are not off for the whole hold: `reuFindFile` and `reuDmaRange` return with
  interrupts enabled (see the comments at dynload.inc ~526/533), and the eager library
  load (`dlLibEagerLoad`) goes through them.

So with a small leftover count (1 is the worst case) and a tick during the eager load, the
task becomes `TA_ALIVE` and can run before its registration finishes and before its
libraries are resident. With a leftover of 0 the counter wraps to `$FF`, which gives 255
ticks (~4.3 s) of margin; that is why this would be rare.

**What it solves.** A rare, timing-dependent crash or wrong behaviour of a task whose first
instructions run before its library entries are patched (they would hit `libTrap` and get
`C=1`) or before its residency record exists.

**How to confirm.** In VICE: start a task that sleeps for long periods, `kill` it mid-sleep,
then `run` a task with an eager library (e.g. `gfxdemo`) so it lands in the same slot. Set
a breakpoint on the `sta taskState,x` in `irqSleepLp` (the wake) and check whether it fires
while `dlNewTask` (`$5093`) equals that slot.

**Confirmed deterministically instead (2026-12-09, py65).** Racing a real tick is a lottery,
so the wake itself was run as a unit: `task_state` with slot 1 running, slot 2 `TA_SLEEPING`
(the loader's hold) and `irqHandler` run once up to `switchTask`:

```
taskSleepTicks[2] = 1  ->  taskState[2] = 1 (ALIVE)   the hold did not survive one tick
taskSleepTicks[2] = 0  ->  taskState[2] = 3 (SLEEPING), counter 255
```

So one tick is enough, and the counter alone decides. The other two facts are read off the
code: `taskSleepTicks` has exactly one writer, `sysSleep` (`irq.inc` only decrements), and
the hold spans `dlRegister`, whose FS and DMA calls return with interrupts enabled (the
loader re-SEIs after each, see `dynload.inc` ~526/533). What remains is the lottery: a tick
must land in one of those short CLI'd windows while the count is small.

**How to implement.**
1. In `scSetAlive` ([syscall.inc:331](../../src/kernel/syscall.inc#L331)), A is 0 at the
   top for the `screenAlloc`/`screenOwner`/`taskShadowFlag` clears, so one more
   `sta taskSleepTicks,x` rides there. That is 3 bytes in core part 2, which had 10 B of
   headroom: `kernelCoreEnd` moved `$13CA` → `$13CD`, `verify-map.ps1`'s `core headroom`
   check now pins 7, and the free total went 443 → **440** (28 pockets). `scSetAlive` is the
   spawn syscall's slot initialiser, which runs **before** `rnSpawnOk` sets the hold, so the
   clear lands in time.
   If V1 (the vertical-blank callback) is planned too, it also needs a slot-reuse clear
   here: put one `jsr slotReset` in `scSetAlive` instead and do both clears in that routine
   in the core part 1 run (see V1, step 3).
2. Alternative if core part 2 is needed for something else: zero it in the loader right
   where the `TA_SLEEPING` hold is set (both sites), which is in the loader band (9 B of
   headroom).
3. Stronger (optional): stop the IRQ loop from counting a hold at all, e.g. a distinct
   `TA_HELD` state that `findNextAlive` skips and the sleep loop ignores. More bytes and more
   places to update (`ps` shows states, `compact` counts `TA_SLEEPING` as a blocker); only
   worth it if 255 ticks of margin is not enough.

**Verify.** Unit-checked under py65: `scSetAlive` with X = 2 and `taskSleepTicks[2] = 9` now
leaves 0 (state ALIVE, `screenAlloc` cleared as before). At run time in VICE, slot 2 was given
a leftover of **7** and then spawned into: `taskSleepTicks[2]` went **7 → 0** with
`taskState = 1` and `totalTasks` 2 → 3, and `gfxdemo` ran. `verify-map.ps1` green at 440 B /
28 pockets with the 7-byte core run at `$13CD-$13D3`, 241 asserts. `bugs.md` #228 records it.

**Done when** a spawned slot always starts with `taskSleepTicks = 0`, and bugs.md records it.

---

### B3. Background drawing corrupts the surface (bugs #230 and #231)

- [x] Implemented and tested.

**Problem.** Found after K2, reported by the user: run `fpdemo`, switch to the shell while
it draws, switch back, and the top of its picture is corrupt -- stray pixels in the top four
text rows and part of the sine curve missing. Present on the kernel before K2 too; it is
`gfx.lib`, not the scheduler. Two independent bugs in how `gfx.lib` addresses a surface's REU
slot when the surface is not displayed:
- **#230:** `kPlot`'s colour write for a background surface (`gxPiMatrixReu`) handed
  `gxReuFetch` the address `$2000 + cell`; `gxReuFetch` maps `A` to slot + (`A` - `$2000`),
  so the read-modify-write landed on the **bitmap's** byte *cell* instead of the slot's
  matrix at slot + `$2000`. Every background `kPlot` OR'd its colour nibble into one of the
  bitmap's first 1,000 bytes, and the real matrix byte never got its colour. Introduced by
  `979c0d9` (2026-11-15).
- **#231:** five copies of the slot-address arithmetic (`gxPlot`'s REU pixel, `gxReuFetch`,
  three multicolour paths) let the high byte's `sbc` run on the low byte's *add* carry; slots
  are page-aligned, so for the first 256 bytes of the bitmap (text row 0, x 0-255) the result
  was one page low. Writes there missed the slot and landed 256 bytes below it (the colour
  RAM tail of the next lower slot); reads (`kGetPixel`, flood fill) saw the wrong byte.
  Present since `GordonOS v1.0 beta`.

**What it solves.** A task that draws while its screen is not displayed -- any `fpdemo`,
`spirog`, `basic` program or `grpaint` session the user switches away from -- keeps exactly
the picture it drew, and no longer damages the slot below its own.

**How it was fixed.** #230: pass `$4000 + cell` (the fetch base plus the slot matrix's
`$2000`); same size. #231: compute the page offset first with its own `sec`, then add the
slot base so the carries flow low -> high -> bank; all five sites, +4 B each.

**Space.** `gfx.lib` 6,482 -> 6,502 B, still 26 pages: `basic` 108 and `musedit` 103
unchanged. No kernel change.

**Result.**
- **Verified in VICE**, same image before and after: `fpdemo` drawn fully on screen as the
  reference, then with the display on the shell for 4 s and for 12 s, bitmap and matrix
  dumped. Before: ~100 bytes of the first 1 KB differ (#230, the extra bits all `$10`) and 13
  bytes of row 0 (#231). After both fixes: **0** differences in both runs; the reference
  itself is byte-identical to the one before the fix.
- **Not exercised:** the three multicolour paths carry the same #231 fix, but no test draws
  in multicolour in the background.
- Details and root causes: [bugs.md](../bugs.md) #230 and #231.

## Speed

### 4. Don't save and restore a task that is switching to itself

- [x] Implemented and tested.

**Problem.** `switchTask` ([scheduler.inc:14](../../src/kernel/scheduler.inc#L14)) runs on
every timer tick (59.2 Hz) from `irqHandler`, and from `sysYield` and `sysSleep`. It saves
the whole context first, then decides what to run:

1. save SP, `kPtr`/`srcPtr`, `kArg` (8-byte DMA), clear `gfxOp`, save `dataPtr`, ZP window
   (DMA, if declared), stack (DMA), `readStr` state (6 copies), cursor (copies or 2 DMAs);
2. `jmp kbScreenGate` → `svNoReq` (line 103): `dec taskSliceLeft,x`; if slices remain,
   `svSameTask` → `restoreStack` (DMA the stack back in);
3. otherwise reload the slice, `jsr findNextAlive`, then the full restore at `svRestore`.

When `findNextAlive` returns the same task, the save has been made for nothing, and so has
whatever follows — but **how much follows depends on the priority**, and the measurements
below show it:

- at **priority 1** the slice is always 1, so every tick runs out of slices and takes
  `svNoReq` → `findNextAlive` → `svRestore`: the full save **and** the full restore, for
  nothing (the 1,055-cycle row);
- at **priority 2-5** with slices left the tick takes `svSameTask` → `restoreStack`, which
  restores the **stack only** — 3 DMAs against the priority-1 path's 4, because the kArg
  transfer on the restore side does not happen (the 612-cycle row).

The fast path removes the save half in both cases; only the priority-1 case also loses a
full restore. Do not describe today's stay path as "a full save and a full restore" in
general — reading it that way doubles the expected gain at priority 2+.

**Measured** (see [Measurements](#measurements)): a task switching to itself costs **1,055
cycles per tick, 6.3% of a PAL C64**; with a 64-byte ZP window 1,379. The priority-2
"slice left" case costs 612.

**What it solves.** About **900 cycles per tick (~5.5% CPU)** back for the running task
whenever it is alone **and focused** — the fast path needs `curTask == kbFocus`, so a
background task that is the only runnable one gains nothing (it stays on the full path,
which is the conservative choice, but it is not the case the percentage describes). It also
stops `gfxOp` being cleared on ticks where no other task ran (the comment at
scheduler.inc:31-41 describes the half-XOR artefact this clearing causes when a band is cut
mid-draw).

**How to implement.** Add a fast path at the very top of `switchTask`. Everything the save
half writes is only read back when this task is restored, so if no other task runs, nothing
needs saving, and `switchTask` can simply `rts`: its caller is `irqHandler`'s `jsr
switchTask` (returns to `irqResume` → `irqRet`), `sysYield`'s `jsr switchTask` (followed by
`jmp irqRet`) or `sysSleep`'s (whose code after the `jsr` is the documented resume point).
All three are exactly where `restoreStack`'s `rts` lands today.

⚠️ **That last point is a contract, not a coincidence.** On the slow path the `rts` lands
at the same address because the *stack* is saved and restored, so the frame each caller set
up is still there; on the fast path nothing touches the stack, so the frame is still there
for the same reason. `sysYield` in particular only works because the fake IRQ frame it
builds is still on the stack when `jmp irqRet` pops it — if that frame ever goes away, the
fast path resumes a task at a stale PC with no crash to point at it. Write it into
`sysYield`'s header comment when this item lands.

```asm
switchTask:
    lda kbScreenReq             // $FF = no screen switch pending
    bpl stFull                  //   pending -> the full path applies it
    ldx curTask
    cpx kbFocus                 // blink reads the matrix-tail cursor when the
    bne stFull                  //   running task is NOT the focus owner (keyboard.inc:169-212)
    cpx sprLiveOwner            // sprite hand-over pending? (sprInstall would act)
    bne stFull
    dec taskSliceLeft,x
    bne stStay                  // slices left (priority > 1): keep running
    lda taskPriority,x
    sta taskSliceLeft,x         // reload, as svNoReq does
    stx stPrev
    jsr findNextAlive           // curTask = next runnable (may be this one again)
    lda curTask
    cmp stPrev
    beq stStay                  // nobody else: keep running
    sta stNext                  // someone else: do the full save for the OLD task
    lda stPrev
    sta curTask
    jmp stFullDecided
stStay:
    rts                         // nothing saved, nothing to restore
stFull:
    lda #$ff
    sta stNext                  // "not decided yet"
stFullDecided:
    // ... the existing save half, unchanged ...
```

and at `svNoReq` (scheduler.inc:103), before the existing slice logic:

```asm
svNoReq:
    lda stNext
    bmi svDecide                // $FF: decide as today
    sta curTask                 // the fast path already chose the next task
    lda #$ff
    sta stNext
    jmp svRestore
svDecide:
    // existing: ldx curTask / dec taskSliceLeft,x / ...
```

Notes on the sketch:
- `stPrev`/`stNext` are two kernel bytes. The fast path runs with interrupts off (IRQ
  context, or SEI'd syscall paths), so plain globals are safe. Put them in a free pocket.
- The `curTask == kbFocus` condition matters: when the running task's surface is displayed
  but it is not the focus owner (screen sharing), the cursor blink reads the cursor
  position from the matrix tail (keyboard.inc:175-212), and only the save half refreshes
  that tail. Such tasks take the full path, which stays correct.
- `sprLiveOwner == kbFocus` (checked above via `curTask`) means `sprInstall` would do
  nothing. `sprInstall` cannot be called on the fast path because it clobbers `kPtr`/`kArg`
  before anything is saved.
- `sysYield` and `sysSleep` set `taskSliceLeft = 1` so the decrement reaches 0. A sleeping
  caller is no longer `TA_ALIVE`, so `findNextAlive` will not return it: the fast path
  falls through to the full save, as it must.
- `findNextAlive` itself is unchanged. It walks every slot up to `totalTasks` (measured 97
  cycles with 2 slots, **421 with one task alive among 11**), so the saving shrinks when many
  dead slots sit below the live one. Tightening `totalTasks` on exit is a separate, optional
  improvement.

**Space.** ~45–55 B of code plus 2 bytes of data. `switchTask` is in core part 1, which has
the 43 B free run `$0EB8-$0EE2` after it, so it fits without relocating anything — but see
[the shared budget](#how-to-work-on-any-item): it takes about a quarter of that run, and it
is the *first* of six items that want it.

**Implemented — 75 B (73 code + 2 data).** The run went to `$0E57-$0EE2` (**140 B**), the free
total 440 → **365** across the same 28 pockets, `-ExpectTotal` re-pinned, 241 asserts
green, `core headroom` still 7 B at `$13CD-$13D3` (nothing in core part 2 moved). Item 5 has
since taken 14 B of the same run — it is `$0E65-$0EE2` (**126 B**) and the free total 351.

Measured with `measure-cycles.py --only switch`:

| path | before | after |
|---|---|---|
| one task alive, focused (the stay) | 1,055 | **162** (−893, 6.3% → 1.0% of a PAL C64) |
| priority 2, slice left | 612 | **38** (−574) |
| two tasks, focused → background (a real switch) | 1,208 | **1,268** (+60) |

The stay case with a 64-byte ZP window went 1,379 → 162 as well (the window's two DMAs are
part of the save half). The +60 on a real switch is the gate plus carrying the decision
through `stNext`; a system where every tick is a real switch therefore pays 0.3% more, which
is the price of the 4.5% the solo/idle case gets back.

Two things the sketch above got right and the first implementation got wrong, both found by
the measurement rather than by reading:

- **`stFull` must clear `stNext` on a separate label from `stBody`.** Moving the clear to
  `stBody` (so that one instruction served both entries) also wiped the decision the fast
  path had just stored, and `svNoReq` then re-decided: at priority 2 it decremented an
  already-reloaded slice, took `svSameTask`, and **never switched at all** — the other task
  was starved for ever. The cost showed up as +82 cycles on the switch row; nothing else
  did. Keep the two labels.
- **The priority-2 stay costs 38 cycles, not "the save half".** The `Verify` bullet below
  said otherwise; the fast path returns before the save half in *both* stay cases, which is
  the point of the item. What is dropped at priority 2 is the stack restore only, so the
  gain there is 574 cycles, not 443.

Checked under py65 (`switchTask` run on the stack `irqHandler` leaves, then the task table
inspected — not committed, it is a session artifact):

```
A. one task, focused        -> savedSP/taskKPtrLo/taskDataPtrLo untouched, 0 REU transfers
B. two tasks, focused       -> saved, curTask moved, stNext back to $ff
C. two tasks, focus elsewhere -> gate refuses, save half ran
D. stNext pre-loaded with 5 -> curTask is the next ALIVE slot, not 5; stNext cleared
E. priority 2, slice left   -> 0 REU transfers, taskKPtrLo untouched
F. sprLiveOwner = $ff       -> gate refuses, save half ran, sprInstall took the owner
G. priority 2, two tasks    -> curTask per tick = 1, 2, 1, 1 (switch on tick 2, as designed)
```

**Traps.**
- Readers of the per-task arrays the save half writes (`taskDataPtrLo/Hi` is read by
  `dynload.inc`, `malloc.inc`, `libstubs.inc`, `syscall.inc`, `warm-boot-reset.inc`;
  `taskKPtr*`/`taskSrcPtr*` only by the scheduler). Check each one assumes "the value at
  the last real switch", not "refreshed every tick". The ones checked so far read it for
  *other* tasks or at spawn/exit, which is fine.
- `savedSP[curTask]` stops being refreshed on a tick that stays. That is safe because its
  only readers are `restoreStack` (on some task's switch-in, and the save half has run for
  that task by then) and `initTCB_ptr` (at boot) — but say so in the comment, because
  "rewritten on every context switch" is exactly what a future reader will assume.
- `gfxOp` is no longer cleared while the task stays. That is the intended improvement, but
  confirm `gfx.lib`'s XOR band preview in `grpaint` still erases cleanly.
- **Two comments become false and are not in the docs list above:** `irq.inc:60`'s
  "context switch (does NOT return)" and `irq.inc`'s header ("The scheduler never returns to
  this invocation"). With the fast path it does return, into `irqResume`. Fix both, and
  `switchTask`'s own header, in the same commit.

**Verify.**
- Measure `switchTask` for: one task alone (expect ~120–150 cycles instead of 1,055 → 162), two
  tasks at priority 1 (a real switch, so +60 cycles), priority-2 task with a slice left (38
  cycles — the fast path returns before the save half here too).
- ⚠️ **The same task at priority 2 must still reach the other one.** Run tick after tick with
  two tasks and `prio 1 2`: `curTask` must read 1, 2, 1, 1 — a fast path that also re-decides
  on the full path starves the other task for ever (see the `stFull` note above).
- Confirm the fast path is *not* taken when it should not be: a background-only task (focus
  elsewhere) must still take the full path, and `measure-cycles.py` should show it unchanged.
- In VICE: `run basic` and a `FOR` loop timing test before/after; `musedit` playback (no
  audible change); F-key switching between two tasks (screen switch still applies on the
  next tick); `grpaint` XOR previews; `sprdemo` + another sprite task, switching displays;
  `ps`/`kill`/`pause` with several tasks; a task that `sleep`s and one that yields in a loop
  (`semWait`).

**Verified in VICE** (200% speed, `-reuimagerw`, driven through the binary monitor only —
`kbScreenReq` is poked to ask for a screen, which is exactly what an F-key records):

| what was driven | what the registers/screen said |
|---|---|
| the idle prompt | `curTask = kbFocus = sprLiveOwner = 1`, `kbScreenReq = $FF` — the fast path's own state — and the shell echoes and runs commands (`ps`, `dir`, `kill`) |
| `run gortris`, then play | two ALIVE tasks plus its SLEEPING music thread (`gortris.0`), frame-to-frame framebuffer delta of 56 cells: the game animates at speed, so the real-switch path saves and restores correctly |
| `kbScreenReq = 0` (screen 0) | the shell's screen came back byte-for-byte as it was — banner, `ps` output, typed line, cursor cell |
| `ps` / `pause 2` / `resume 2` / `kill 2` | states read back 1 → 2 → 1 → 0, and `kill` cascaded: slots 2 **and** 3 DEAD, `totalTasks` 4 → 2 |
| `ipctest` | `ipc PASS` — the `semWait` busy path (`syscall` → `sysYield` → `switchTask`), the `SYS_SLEEP` channel recovery and two thread producers, all through the fast path's file |
| `run sprdemo` | `D015 = $FF`, `sprLiveOwner = curTask = kbFocus = 2`, balls moving between reads. Switch to the shell: `sprLiveOwner = 1` and **`D015 = $00`** — the gate refused the fast path, so `sprInstall` unpublished the old owner. Back to screen 1: `$FF` again |
| `run basic` | `for i=1 to 5: print i*i;: next i` → `1 4 9 16 25`. The shell was evicted to make room (slot 1 `TA_SWAPPED`), and BASIC's `exit` swapped it back in (slot 1 ALIVE, screen history intact) |
| `run musedit tetris` | the whole UI drew correctly (head, three lanes, ten grid rows with their notes, control bar) — its 224 declared ZP bytes are untouched by a stay that skips the ZP DMA; a key changed one cell (2 framebuffer bytes) and `q` returned to the shell |

Not driven: `grpaint`'s rubber-band preview (no way to drive the drag over the monitor) and
`musedit` playback (the editor was opened, edited and quit instead). The `gfxOp` change those
would exercise is one-directional — a stay now *keeps* the op instead of clearing it — and
`sprdemo`/`gortris`/`musedit` all render through the same writers with it set.

**Done when** the solo-task tick is under ~200 cycles (it is 162), all of the above behave as
before, and the gates pass.

### 5. Check for any key before scanning the keyboard

- [x] Implemented and tested.

**Problem.** `kbPoll` ([keyboard.inc:6](../../src/kernel/keyboard.inc#L6)) runs on every tick.
It probes both shift keys (lines 15-22) and then `scanKeyboardHw`
([keyboard.inc:363](../../src/kernel/keyboard.inc#L363)) drives each of the 8 columns and
reads the rows. **Measured:** `kbPoll` costs **434 cycles** with nothing pressed, of which
the scan is 321 and the shift probes ~42.

**What it solves.** About **340 cycles per tick (~2% CPU)** whenever no key is down, which is
nearly always.

**How to implement.** Driving all 8 columns low at once and reading `$DC01` answers "is any
key down?" in one read: `$FF` means nothing is pressed.

1. Put the check in a free pocket (it cannot live inline, see Space):
   ```asm
   kbAnyKey:                   // Z=1 (A=$FF) iff no key is down
       lda #$00
       sta $dc00               // all columns low
       lda $dc01
       lda $dc01               // the second read, as scanKeyboardHw does (settle)
       cmp #$ff
       rts
   ```
2. In `kbPoll`, right after `lda #0; sta keybShift` (line 15), insert:
   ```asm
       jsr kbAnyKey
       beq kbNotMod            // A = $FF: the "no key" path (release, repeat reset)
   ```
   `kbNotMod` ($E536) is within branch range. With A = `$FF` it compares against
   `keybLast` and handles a release exactly as today's scan result `$FF` does.
3. Leave everything else as is: with a key down, the existing shift probes and scan run
   and rewrite `$DC00` themselves.

**Space.** `kbPoll` is in the pinned `$E11A` band. The insert is 5 B; the band has a 7-byte
`$EA` sled at [keyboard.inc:78](../../src/kernel/keyboard.inc#L78) (`.fill 7, $ea`, kept
exactly for this) — shrink it to `.fill 2, $ea` so nothing after it moves. `kbAnyKey`
(14 B) goes at the head of core part 1's growth run, which the plan's budget counts.

**Implemented — 14 B in the growth run, 0 B net in the band.** `kbAnyKey` is emitted straight
after `syscallTbl`, so it lands at `$0E57` and the run becomes `$0E65-$0EE2` (**126 B**); the
free total 365 → **351**, `-ExpectTotal` re-pinned to 351, 241 asserts green. The sled is
`.fill 2, $ea` and every pinned label in the band kept its address —
`keybRepeatLda $E549`, `keybInitialLda $E55E`, `kbNotMod $E536`, `scanKeyboardHw $E6EC`
(only `kbShDone` and `kbMaybeFKey`, which sit between the call site and the sled, moved by
the 5 bytes the sled gave back).

Measured with `measure-cycles.py --only irq`:

| path | before | after |
|---|---|---|
| `kbPoll`, no key pressed | 434 | **97** |
| `irqHandler` up to `jsr switchTask`, `totalTasks` 2 / 5 / 11 | 531 / 591 / 711 | **197 / 260 / 386** |

With item 4 as well, a quiet tick (one task, no key, no sleepers) is 197 + 162 ≈ **359
cycles, ~2.2%** — it was ~1,600 (9.6%) before item 4.

⚠️ The `beq` after `jsr kbAnyKey` reads the flags the callee left: `rts` does not touch them,
and `kbAnyKey`'s `cmp #$ff` leaves both Z and A = `$FF`, which is exactly what `kbNotMod`'s
release/idle path expects. If a later edit puts anything between the `jsr` and the `beq`, the
test silently becomes "whatever that instruction left" — do not insert there.

**Checked under py65** (`$DC01` is a read hook in `measure-cycles.py`'s machine, so a key can
be "down" and the `$DC00` writes show which path ran):

```
A. $DC01 = $FF  -> exactly one $DC00 write (value 0), no scan, no event, < 120 cycles
B. $DC01 = $00  -> writes 0, $FD, $BF, $7F: the gate, then both shift probes, then a column
C. $DC01 = $FF after a key -> the $FF release is pushed, keybHeld and keybLast cleared
D. already released -> no event, keybTimer untouched
E. a key found -> the key the matrix yields (col 7, row 7 = `1`) is pushed as before
```

**Verified in VICE.** The binary monitor cannot press a matrix key (`key()` pokes the key
*ring*, downstream of the scan), so the gate itself was driven from the other side — with
`DDRB = $FF` and `ORB = $00`, reads of `$DC01` return `$00`, i.e. "a key is always down":

| what was driven | what the machine said |
|---|---|
| idle after boot | `$DC00 = $00` — the gate is running (before this item the idle loop left the last column mask there) |
| `DDRB=$FF`, `ORB=$00` | the gate fell through, the probes and the scan ran, and the **shell echoed a line of `!`**: `keybLast = $21`, `keybHeld = $21`, `keybTimer` running. `$21` is the *shifted* code for `1`, which is also proof the shift probes ran (`$DC01 = $00` looks like shift held) |
| DDRB back to `$00` | `$DC01` returned to `$FF`, and `keybLast`/`keybHeld` went back to `$FF` with `keybCount = 0` — the release event fired and cleared the state |
| `ps` | the task table printed normally |
| `run gortris` + play | 56 framebuffer cells changed in one second with two ALIVE tasks and the sleeping music thread |
| `run basic`, `for i=1 to 5: print i*i;: next i` | `1 4 9 16 25`; `exit` returned to the shell |

Not driven, and not drivable over the binary monitor: **key repeat** (needs a key physically
held across ticks), the **F-keys** and **RUN/STOP** (both matrix-only), and the **mouse** /
**joystick** (`mouseKind` is 0 on this machine and no joystick is configured). All of those sit
downstream of the scan, which is unchanged and was shown above to still run whenever a key is
down.

**Traps.**
- A joystick in **port 1** shares `$DC01`; pushing it makes the check fall through to the
  full scan, which is today's behaviour. Port 2 is on `$DC00` and does not matter here.
- `$DC00` is now left at `$00` instead of the last column mask when nothing is pressed.
  `mouse.lib` ([mouse.asm:160-188](../../src/libs/mouse.asm#L160)) and `mtest` save, set and
  restore `$DC00`/`$DC02` themselves, and the SID's POT select only needs a *change*, which
  `mouse.lib` makes itself. Test anyway.

**Verify.** Measure `kbPoll` with no key (expect ~95). In VICE: typing, key repeat (hold a
key), shifted characters, F-keys and shifted F-keys, RUN/STOP in BASIC, `mtest` with the
1351, `grpaint` with the mouse, a joystick game if one is configured.

**Done when** `kbPoll` is under ~100 cycles with no key down and all input behaves as before
— it is **97**, and both of the gate's outcomes were confirmed on the machine.

### 3. Fetch glyphs straight from the font into the screen

- [x] Implemented and tested.

**Problem.** Printing one character on the displayed screen goes `printChar`
([screen-io.inc:108](../../src/kernel/screen-io.inc#L108)) → `blitChar`
([text-blit.inc:18](../../src/kernel/text-blit.inc#L18)) → `fontGlyph`
([font-help.inc:42](../../src/kernel/font-help.inc#L42)), which:

- saves four `kArg` bytes to `FONT_C2/C3/C6/C7`, computes `char × 8`, adds it to the 24-bit
  `fontRec` offset into `reuFsPtr` (`FSAdd16`);
- calls `reuDmaRange` ([reu-fs.inc:220](../../src/kernel/reu-fs.inc#L220)), the general file
  reader: `php`/`sei`, pushes, FS-offset → REU address conversion, the bank-splitting loop's
  tests, `rdrDma` → `kReuToC64` → `reuSetup` → `reuWait`, to DMA 8 bytes into
  `FONT_GLYPHS` (`$19E2`);
- restores the four bytes and points `srcPtr` at `FONT_GLYPHS`;

then `blitFbCommon` computes the cell address and copies the 8 bytes with the CPU.

**Measured:** `printChar` **1,218 cycles**; `blitChar` 739 of it (`fontGlyph` 524, address +
copy 208).

**What it solves.** A prototype that computes the REU address itself and DMAs the 8 bytes
straight into the screen cell costs **168–173 cycles** (without / with the bank-boundary
guard; `tools/measure-cycles.py` runs the former) and writes byte-for-byte the same glyph
(checked against `reu/REU.bin`). Everything that prints (`dir`, `type`, `edit`, BASIC
`LIST`, the shell) gets faster per character.

Two figures to keep straight, because CI (C1) will compare against the tool's: the tool
prints "**saves 571** per character" (739 − 168, `blitChar` only), while this item's 566
is the `printChar`-level saving and allows ~5 cycles for the thin `fontGlyph` wrapper that
replaces the current one (1,218 − 566 ≈ 650). Use the tool's row for the target, not this
paragraph.

**What it does not fix: scrolling.** `scrollScreen` does not refetch glyphs — it moves whole
rows, and the displayed half (`scrollScreenFocused`) moves all R rows in **one** transfer
(R × 320 B through `REU_BOUNCE`) plus an R × 40 matrix move. So a full-screen listing spends
its scroll time in two large DMAs that this item leaves alone: `dir` and `LIST` gain only
the 40 characters of the line being written, not the scroll. Two consequences:

- the item helps typing and short output far more than it helps a long listing;
- the raster-jitter argument in [V2](#v2-raster-splits-through-a-cia-2-nmi)
  leans on `printChar`'s interrupts-off window, and `scrollScreen` holds `sei` across a
  transfer of up to ~6 KB. That window is unmeasured and is almost certainly the larger of
  the two, so **item 3 does not shrink the worst `sei` window** and should not be sold as
  doing so. Measure `scrollScreen` before deciding anything that depends on interrupt
  latency (V1 in particular).

**How to implement.**
1. Write one routine that DMAs glyph A to a C64 address and **replaces `fontGlyph`**
   (`blitCharSlot` still needs a glyph in `FONT_GLYPHS`, so keep one routine with a
   destination parameter, not two). Sketch (KickAssembler):
   ```asm
   // fontDmaTo -- glyph A (screen code) from the REU font to C64 (X = lo, Y = hi)
   //  The REU address is computed from FONT_REC_* on every call: setfont.com writes
   //  the record directly, so a cached address would go stale.
   //  Clobbers A, X, Y. Leaves kArg untouched (callers rely on kArg+2/+3/+6/+7).
   fontDmaTo:
       php
       sei                         // the REU registers are shared with the scheduler
       stx $df02
       sty $df03
       pha
       lsr; lsr; lsr; lsr; lsr     // char >> 5 = (char*8) hi
       sta fontChar                // existing scratch byte ($19EA)
       pla
       asl; asl; asl               // (char*8) lo
       clc
       adc FONT_REC_LO
       sta $df04                   // REU lo = O.lo
       lda fontChar
       adc FONT_REC_MID
       tax                         // O.mid (carry kept for O.hi)
       lda FONT_REC_HI
       adc #0
       tay                         // O.hi
       txa
       clc
       adc #$D0                    // data area starts at $05:D000 (FSToReuAddr)
       sta $df05
       tya
       adc #5
       sta $df06
       lda #8;  sta $df07
       lda #0;  sta $df08; sta $df0a
       lda #$91; sta $df01         // REU -> C64, execute now
       plp
       rts
   ```
   - `blitChar` keeps its contract (in: A char, X col, Y row; out: X preserved,
     `kArg+2/+3` = col/row, because `scroll-region.inc:334` reads them afterwards). It
     stores col/row to `kArg+2/+3` as today, computes the cell address
     (`gfxRowLutLo/Hi[row] + col*8`, as `blitFbCommon` does) into X/Y, calls `fontDmaTo`,
     reloads X = col.
   - `fontGlyph` becomes: `ldx #<FONT_GLYPHS; ldy #>FONT_GLYPHS; jsr fontDmaTo`, then
     `srcPtr = FONT_GLYPHS`, preserving whatever registers its callers expect
     (`blitCharSlot` at text-blit.inc:85 relies on X = curTask surviving).
   - `blitGlyphFb` (custom glyphs from C64 RAM) keeps using the CPU copy in `blitFbCommon`.
2. **Bank boundary.** The existing reader splits transfers at 64 KB banks on purpose. The
   font is 2 KB, so a glyph crosses a bank only if the font file straddles one, which a
   `compact` or a `setfont` to another file could cause. Handle it: if `$df05 = $FF` and
   `$df04 > $F8`, do two transfers (`$10000 - addr` bytes, then the rest at bank+1,
   address 0). Do not rely on the REU carrying into the bank register unless VICE **and**
   the C64 Ultimate are both shown to do it.
3. Reverse video and hidden surfaces keep the scratch path (`blitCharSlot` must bounce
   through C64 RAM because the REU cannot copy REU to REU).

**Space — three bands, not one.** This item spends bytes in *all* of the bands it touches.

1. **`font-help.inc`** (`$5340`) runs straight into the pinned `$5457` band: **no slack**.
   `fontGlyph` was 134 B; the new `fontDmaTo` (66 B) plus the thin `fontGlyph` wrapper
   (33 B) came to **99 B**, so the band got **35 B shorter**.
2. **The code chain** (`chain tail`, 95 B) had to absorb `blitChar`'s new shape and the new
   `cellAddr` routine: **12 B** (the address code is *shared*, not duplicated —
   `blitFbCommon` calls `cellAddr` too, which is why this is 12 B rather than ~39). The tail
   is now 83 B, and `verify-map.ps1`'s `chain tail` check pins the new range and size.
3. **The core part 1 run** holds `reuDma8`, the bank-split the guard needs: **83 B**, taking
   that run from 126 B to **43 B**.

**Implemented — the real numbers.**

- `fontDmaTo` (`$536C`, **66 B**) replaces the old `fontGlyph`: it computes the REU address
  from `FONT_REC_*` and hands the transfer to `reuDma8`. The four `kArg` save/restore pairs
  the old routine needed (it went through `reuDmaRange`) are gone, which is what pays for
  the new code: `fontGlyph` is now a **33 B** wrapper that points `kPtr` at `FONT_GLYPHS`.
- `blitChar` (**24 B**) computes the cell with `cellAddr` (**22 B**, shared with
  `blitFbCommon`, which lost its own 32 B copy and now calls it) and DMAs the glyph straight
  into the cell. It no longer clobbers `kArg` or `srcPtr` at all.
- `reuDma8` (**83 B**, at the head of the core part 1 run) does the 8-byte transfer and
  splits it at a bank top when the source would cross one.

Measured with `measure-cycles.py --only text`:

| path | before | after |
|---|---|---|
| `printChar` (one character, displayed surface) | 1,218 | **715** |
| — `blitChar` | 739 | **236** |
| — `fontGlyph` (the slot blitters' path) | 524 | 214 |
| prototype direct fetch (the target) | 168 | 168 |

So one printed character is **503 cycles cheaper (-41%)**. The plan's ~650 estimate was
optimistic: it allowed ~5 cycles of wrapper, and the two shared helpers (`cellAddr`,
`reuDma8`) cost ~65 between them — that is the price of not duplicating the address code in
the chain and not inlining the bank split in the font band, and both were worth it.

**Two things the tests caught.**

- **The REC advances its own registers** (1750 guide, section 15), so the split must *not*
  add the first transfer's length to `$DF02/$DF03` again — the first version wrote the
  second chunk one chunk too far along. Worse, the first version *also* fell back on
  "the bank carried into the next bank", which is **not** documented: the surviving code
  captures `$DF06` in Y before the first transfer and writes bank+1 explicitly, so it is
  right whether or not the hardware carries.
- **`rts` preserves the flags.** `blitChar` relies on nothing, but `kbAnyKey`'s item-5
  caller does, which is why the glyph code keeps its `php`/`plp` pairs.

**Traps.**
- **Fix B1 first**, or test on a freshly built image: with a stale `fontRec`, both the old
  and new paths draw garbage, which hides regressions.
- `blitChar` is called with interrupts on from `keyboard.inc:669` (the erase in
  `kReadString`), so the `php`/`sei` inside `fontDmaTo` is required.
- `printGlyphAt` joins `printChar`'s tail (`paNibble`, gfx.inc:404) after its own glyph is
  written; it still lines up — `blitChar` writes the same cell and clobbers a subset of what
  it used to.

**Verify.** Measured `printChar` **715** and `blitChar` **236**. Checked under py65 (15
assertions): the glyph `fontDmaTo` writes is byte-identical to what the old `fontGlyph` put
in `FONT_GLYPHS`, and with the font pointed at `$5FFF1` (safe), `$5FFF9`, `$5FFFB` and
`$5FFFF` (crossing by 7, 5 and 1 bytes) the 8 bytes written match `reu/REU.bin` exactly —
one transfer for the safe start, two for each crossing one. `blitGlyphFb` (the C64-glyph
path) is unchanged and still copies with the CPU.

**Verified in VICE** (200% speed, binary monitor only):

| what was driven | what the screen showed |
|---|---|
| `dir` (146 files) | every line of ~150 right, including the scrolling — that is ~6,000 glyph DMAs |
| `type boot.bat` | the file's lines, correct |
| `setfont c64uppr` then `setfont gordon` | the glyphs changed (1,497 framebuffer bytes) and changed back, and the text was right after the switch — the record is re-read per glyph, so `compact`/`setfont` cannot leave a cached address |
| `run edit boot.bat` | the file drawn, the blink block over the cursor cell, the reverse-video status bar (`boot.bat l:2 c:0 INS 81`), a scroll, then STOP+Q back to a shell whose screen was intact |
| `run gortris` + play | the board frame and labels through `kPrintGlyphAt` (the `paNibble` join), and **56 cells changed while the game was switched away** — i.e. it kept drawing into its own REU slot through `blitCharSlot`/`fontGlyph`, and the surface came back correct |
| `run basic`, `list`, `exit` | the banner, the typed lines and the listing all rendered, and `exit` returned to the shell |

**Done when** text output is visibly identical, `printChar` measures ≤ ~700 cycles (it is
715 — see the estimate note above), and the font helpers still fit before `$5457` (they end
at `$53CF`, 35 B earlier than before).

### 6. Drop the status poll after the scheduler's fixed-size REU transfers

- [x] Implemented and tested **in VICE only**. There is no C64 Ultimate available to test
  on, so the done-when's second machine is waived, and the risk stays open (see below).

**Status.** The four helpers end in `rts` after the trigger, with the reasoning in a
`NO STATUS POLL` block above `kArgDma`. Checked before the change: nothing writes `$DF09`
(REU interrupts stay off, so an unread status cannot hold the IRQ line); no transfer here is
a verify; no caller of the four reads A or the flags they return; and bugs.md already records
that removing the scheduler's stack-transfer waits changed nothing ("REU DMA halts the CPU
(bus takeover)"). `reuDma8` (item 3) has relied on the same behaviour since it landed. The
REU guide gained a "When a poll is not needed" section and a correction to its "Waiting for
DMA" advice.

**Measured** (`tools/measure-cycles.py`, before → after on this branch): two tasks,
focused → background **1,268 → 1,196** cycles (−72, four transfers × 18); with a 64-byte ZP
window **1,592 → 1,484** (−108, six transfers). A task switching to itself is unchanged at
162: item 4's fast path does no transfer. Kernel free space 516 → **524 B** (each
`jmp reuWait` became a one-byte `rts`).

**Verified in VICE** (200%, a scratch image built with `build-reu.ps1 -Out temp/...`, driven
through the binary monitor): `ipctest` → `ipc PASS` (threads, byte channels and 64 block
frames through REU bank 250); `fstest` → `fstest: ok`; `spirog` drawing on a background
screen while the shell ran `ps`, `dir *.lib` and `time` (all output correct), then display
switches through `kbScreenReq` both ways; and `run sidplay tetris` alongside both, its
published song clock advancing +59 to +61 jiffies every wall-clock second (the 2:1 against
`tickCount` that `-speed 200` compensation gives) with all three tasks alive.

**Not tested on a C64 Ultimate** (no hardware available). Its REU is FPGA logic, so "an
immediate transfer holds the CPU until it ends" is assumed there, not shown. If the Ultimate
ever misbehaves after a task switch (a task resuming with wrong `kArg`, zero-page or cursor
state), this item is the first suspect: put `jmp reuWait` back in the four helpers.

**Problem.** `kArgDma`, `zpDma`, `curRowDma`, `curOnDma`
([scheduler.inc:247-325](../../src/kernel/scheduler.inc#L247)) each end in `jmp reuWait`,
which reads `$DF00` until end-of-block is set. An immediate REU transfer (execute bit set,
`$FF00` trigger off) halts the CPU until it finishes, so the first read always succeeds:
**measured 21 cycles** of `reuWait` per transfer for nothing.

**What it solves.** ~18 cycles per transfer; the measured switches do 3–8 of them, so 36–144
cycles per switch. Small; do it after 4 and 5.

**How to implement.** Replace each `jmp reuWait` with `rts`. Keep `reuWait` everywhere the
status byte is actually used (verify/compare, fault checks). `stackDma` polls inline for its
own reasons (it is standing on the stack it restores); leave it alone.

**Traps.** This relies on REU hardware behaviour, not on anything this repo documents (its
[REU guide](../c64_1750_REU_programming_guide.md) only shows polling). **The guide must be
updated in the same change**, with the evidence, or the next reader has a guide that
contradicts the kernel (Rule 9). The status flags stay set until the next read, which is
harmless for the following transfers. Test on VICE **and** on the C64 Ultimate
(`reu/REU-C64U.bin`), including a long session with many switches — the Ultimate's REU is
FPGA logic, and "immediate transfer halts the CPU" has to be shown there rather than assumed.

**Done when** both machines run a multi-task session (F-key switching, `musedit` playback,
`basic`) without corruption.

### 7. Skip the sleep loop when nothing is asleep

**Not recommended.** `irqSleepLp` ([irq.inc:42](../../src/kernel/irq.inc#L42)) costs **20
cycles per slot** up to `totalTasks` every tick (the IRQ prologue at `totalTasks` 2 / 5 / 11
measures 197 / 260 / 386 cycles after items 4 and 5 — the 63- and 126-cycle differences are
this loop). A sleeper count would have to follow **every**
write of `TA_SLEEPING`, including the loader's hold (B2) and kill/exit of a sleeping task; a
missed path leaves a task asleep forever. Revisit only if a profile shows many dead slots
below `totalTasks` in normal use, and then prefer shrinking `totalTasks` on exit (which also
helps `findNextAlive`, item 4) over a counter.

---

## Libraries

**How they work today** ([dynamic-libraries.md](../dynamic-libraries.md)). Every library call
has a fixed 3-byte **jump entry** that tasks `jsr` to (mostly in the `$E000` table in
[kernel.asm](../../src/kernel/kernel.asm); `sid`/`ipc` in the `$FF7E` block at the end of
[main.asm](../../src/main.asm); `sprite` at `$CDDE`) and one **call index**. The index owns
one byte in each of four `LIB_CALLS`-wide tables in `main.asm`: `libJumpLo/Hi` (where the
entry is) and `libInitLo/Hi` (what to write back into it when the library is freed). A
library's indices are a contiguous block starting at `sum(libEntryCount[0..id-1])`.

- `libLoad` ([lib.inc](../../src/kernel/lib.inc), `$FA79`) patches each of the library's
  entries to `jmp <routine>` (it writes the `$4C` opcode too, lib.inc:125).
- `libFree` (lib.inc ~193-210) writes `$4C` + `libInitLo/Hi[index]` back.
- An **eager** library's entries start as `jmp libTrap` (`sec; rts`) and are patched at spawn.
- A **lazy** library's entries start as `jmp libStub<Name>`, a 16-byte cold stub in
  [libstubs.inc](../../src/kernel/libstubs.inc) (19 B in the `$FF7E` block):
  `jsr libColdSave / lda #id / jsr libLoad / jsr libColdRestore / bcs fail / jmp entry`.

The four tables run `$18CF-$1976`, flush against the pinned `gfxRowLutLo` at `$1977`, so
**all 42 call indices are spent**, and a 43rd would move pinned addresses.

### L1. Replace the 23 cold stubs with one generic stub

- [x] Implemented and tested.

**Problem.** Every lazy call costs the kernel 23 bytes (4 B of tables, a 3-byte entry, a
16-byte stub), the call-index tables are full, and there is no room to add a library call
without moving pinned addresses. This is what blocks new libraries today. The 23 stubs
(`time` 3, `filesys` 9, `string` 7 in `libstubs.inc`; `sid` 2, `ipc` 2 in the `$FF7E` block)
are identical except for the library id and the entry they jump back to.

**What it solves.**

| Resource | Today | After L1 |
|---|---|---|
| Call indices (`LIB_CALLS`) | 42 of 42 used; a 43rd moves pinned addresses | **84** in the same `$18CF-$1976` span, so **42 free** |
| Library ids (`MAX_LIBS`, 16-bit task `libMask`) | 9 of 16 used | unchanged |
| Fixed jump-entry addresses | `$E000` table full (1 byte left) | ~395 B of freed stub space can hold new 3-byte entries |
| Kernel bytes per new call | lazy 23 B; eager 7 B (and no table room either way) | **5 B** (2 B table + 3 B entry), lazy or eager |

**Measured: 268 B of kernel freed** — `verify-map.ps1`'s free total went 291 → **559 B**
across 29 → **30** pockets (removed ~479 B: 319 B of stubs and fail trampolines in
`libstubs.inc`, 76 B in the `$FF7E` block, 168 B of `libInitLo/Hi`; added ~84 B of
`libLazy`, ~37 B of `libPickCold` and 3 B of `libColdOp/Lo/Hi`, plus 42 B of table width
that the old 42-wide tables did not have). Warm calls are unchanged (still a patched
3-cycle `jmp`); the first call of a lazy library costs a table scan, next to a library load
from the REU. The three bands moved as: stub block `$1A1B-$1BA3` (203 B free to `sysExit`),
the `$FF7E` block down to 28 B with 76 B free above `kLibHold` (`$FFE6`, still pinned), and
the code chain's growth room 83 → 76 B (libFree gained a 3-byte `jsr libPickCold`, whose
37 B sit in the stub band rather than the chain).

**How to implement.**

1. **One stub for all lazy entries.** Assemble every lazy entry as `jsr libLazy` instead of
   `jmp libStubX` (same 3 bytes). When a task calls the entry, the stack holds the task's
   return address (if it used `jsr`) and, on top, the entry's address + 2. `libLazy` uses
   that to find which call it is:
   ```asm
   libLazy:                    // entered by `jsr libLazy` from lazy entry E
       php                     // stack: P, (E+2).lo, (E+2).hi
       sei
       jsr libColdSave         // A/X/Y + kArg[0..7] + kPtr + dataPtr + srcPtr
       tsx                     // $0101,x = P, $0102,x = lo, $0103,x = hi
       sec                     // turn E+2 into E, in place
       lda $0102,x
       sbc #2
       sta $0102,x
       bcs !+
       dec $0103,x
   !:  ldy #LIB_CALLS-1        // find the call index whose entry is E
   lzScan:
       lda libJumpLo,y
       cmp $0102,x
       bne lzNext
       lda libJumpHi,y
       cmp $0103,x
       beq lzFound
   lzNext:
       dey
       bpl lzScan
       jmp libLoadFail         // not a lazy entry: a build error, report it
   lzFound:
       tya                     // A = call index -> library id
       ldy #0
   lzId:
       cmp libEntryCount,y
       bcc lzGotId             // index < this library's count: found
       sbc libEntryCount,y     // C = 1 here
       iny
       bne lzId
   lzGotId:
       tya
       jsr libLoad             // C=0 loaded (entry E now `jmp <routine>`), C=1 failed
       bcs lzFail              //   (libLoad stores dlLibId for libLoadFail)
       tsx                     // E -> E-1 in place, so `rts` lands on E
       lda $0102,x
       bne !+
       dec $0103,x
   !:  dec $0102,x
       jsr libColdRestore      // A/X/Y and the pointers, as the caller left them
       plp                     // the caller's flags (I and C) back
       rts                     // -> E, now `jmp <routine>`; the task's own return
                               //    address is still on the stack below
   lzFail:
       jmp libLoadFail
   ```
   - The entry address stays on the stack, so there are no shared globals beyond
     `libSaveBuf`, which the current stubs already share.
   - Restoring the caller's full P is more faithful than today: the current stubs enter
     the routine with `C=0`, forced by `libLoad`.
   - A tail call (`jmp kReuOpen`) works the same way: only the entry's `jsr` pushes.
2. **`libFree`** (lib.inc ~193-210): before the loop, read `libEager[dlLibId]`. In the loop,
   write `$4C` + `<libTrap`/`>libTrap` for an eager library, or `$20` + `<libLazy`/`>libLazy`
   for a lazy one, instead of `$4C` + `libInitLo/Hi,x`. These are the tables' only readers
   (`grep libInit`).
3. **Delete** `libInitLo/Hi` and their asserts (main.asm:322-356, 899-900), all
   `libStub*` routines and `libFailTramp*` in `libstubs.inc` (keep `libColdSave`,
   `libColdRestore`, `libSaveBuf`, `libLoadFail`, `libFailExit`, `msgLibLoadFail`), and the
   four stubs in the `$FF7E` block (main.asm ~1022-1061). Change the lazy entries in
   `kernel.asm` (lines 77-123, 176-187) and `main.asm` (1017-1020) to `jsr libLazy`.
   **Keep every entry at its current address** (tasks call them; several are asserted).
4. **Reserve the room for growth.** Lay out `libJumpLo` (`LIB_CALLS` bytes), `libJumpHi`
   (`LIB_CALLS`), then `.fill 168 - 2*LIB_CALLS, 0`, and assert that `gfxRowLutLo` is still
   `$1977`. Raising `LIB_CALLS` is then a one-constant change up to 84.
5. **Free space.** The stub block at `$1A1B` keeps its start; whatever it no longer needs
   becomes a free run before `sysExit` (`$1C6E`). The `$FF7E` block keeps its four entries
   and the two name strings; the freed bytes go to the run before `$FFF6`. Update
   `verify-map.ps1` (`lib entries FF7E`, `stub tail 1C6A`, totals) and memory-map.md.
6. **Tools and docs.** `libStub`/`libInit` are named in **three** scripts, not two:
   `tools/gen-call-inventory.ps1`, `tools/verify-map.ps1` **and `tools/check-lib-ids.ps1`**.
   Update all three (the named checks in step 5 included). Then rewrite
   dynamic-libraries.md §2/§4/§7 (the "adding a library" recipe becomes: entry +
   `libJumpLo/Hi` row + `libEntryCount`; no stub) and limitations.md §5.

**Traps.**
- `libColdSave` stores A first: `php` before it does not change A, so the order above is
  fine, but do not move `tsx` before `jsr libColdSave` (its own `jsr` moves SP).
- The scan assumes every entry address appears once in `libJumpLo/Hi`. It does today;
  keep it true when adding calls.
- `libLoadFail` prints with `kPrintString`, which ends with `cli`; that is today's
  behaviour too.
- This does **not** change the ownership rules: a library reloaded after `kLibHold`, or
  through an undeclared call (L6), still ends up with no owner.

**Verified.** 241 asserts, `verify-map` 559 B / 30 pockets, `check-lib-ids` green (it now also
checks that `sum(libEntryCount)` equals `LIB_CALLS_USED` and the `libJumpLo` row count, because
that walk IS how `libLazy` derives the id). py65: every lazy call index derives its own
library's id (first and last index of each), the 19 eager entries stay `jmp libTrap`, the
caller's A/X/Y/`kArg`/`kPtr`/`dataPtr`/`srcPtr` and flags survive to the routine's entry, the
entry ends as `jmp <routine>` and the second call is warm, and `libPickCold` picks correctly
for all 9 ids. In VICE, from one boot: `time` (cold time.lib + string.lib, `01:00:00 PM`),
`dir` (cold filesys.lib), `ipctest` (`ipc PASS` — the `$FF7E` entries), `run sidplay tetris`,
then `dir` again **after sidplay's `kLibHold` released `filesys.lib`** (reload at refcount 0),
`run basic` + a `for` loop + `exit` (eager gfx/fp), `ipctest` a second time (a cold reload of
the ipc entries, `ipc PASS`), and a forced failure by deleting `sid.lib` from the FS:
`run sidplay tetris` ended the command silently while the shell survived, and `kSidPlay` still
read `jsr libLazy` afterwards — the entry is only patched by a successful load. `pool` after
every step showed the freed libraries' entries back at `jsr libLazy`, i.e. `libPickCold`'s lazy
branch.

**Done when** no per-call stubs remain, `LIB_CALLS` can be raised to 84 by changing one
constant, all lazy libraries load on first use, and the gates pass.

### L3. Split `filesys.lib` into a read half and a write half

- [x] Implemented and tested.

**Problem.** The shell declares `filesys.lib` and calls `kReuDirEntry` while running
`boot.bat` (the `runbatch` scan, shell.inc ~1470), so the library loads at boot and stays
resident for the whole session, owned by the shell. The repo's own
[pool screenshot](../img/pool.png) shows `filesys (ref 1)`: 10 of the 31 pages in use at an
idle prompt. The shell only ever **reads** (`DirEntry`, `Open`, `ReadAt`).

**What it solves.** The read calls are self-contained: they use only resident kernel
routines (`kReuFindFile`, `kReuDmaRange`, `kReuDirPageDma`) and their own local labels, and
no write routine calls them. Exact sizes from the task build's symbols:

| Call | Bytes | Half | Used by |
|---|---:|---|---|
| `Open` (`fsxOpen`) | 48 | read | shell, copy, fstest, basic, edit, grpaint, musedit, granim, grview |
| `ReadAt` (`fsxReadAt`) | 166 | read | same as `Open` |
| `DirEntry` (`fsxDirEntry`) | 224 | read | shell, banner, del, dir, type, basic, musedit |
| `Save` | 787 | write | gortris, grknoid |
| `Create` | 617 | write | copy, basic, edit, grpaint, musedit |
| `WriteAt` | 142 | write | copy, fstest, basic, edit, grpaint, musedit |
| `Delete` | 158 | write | del, basic, edit, gortris, grknoid, grpaint, musedit |
| `Rename` | 190 | write | rename, edit, musedit |
| `Format` | 88 | write | format |

The read half is 438 B of code plus a 6-byte entry table: **2 pages**. The write half is
about 2,000 B: 8 pages. A prototype build confirmed it: `fsread.lib` 444 B (2 pages, 68 B
spare), `filesys.lib` 1,994 B (8 pages, 54 B spare); see
[Pool budget](#pool-budget-basic-and-musedit-keep-fitting). An idle shell then holds 2 pages instead of 10, so **8 pages
return to the pool** for the whole session. Read-only tasks (`type`, `dir`, `banner`,
`grview`, `granim`) also load 2 pages instead of 10. Tasks that need both halves load the
same 10 pages as today.

**Measured** (`check-pool-budget.ps1`, and `pool` in VICE): shell **29 → 21** pages
(80 → 88 free at an idle prompt), `gortris` 52 → 50, `grknoid` 48 → 46, and two tasks
lost a `libMask` bit they never used — `sidplay` 31 → 21 and `godzi` 34 → 24 — because
the tune find/load are **kernel** entries (`kReuFindFile`/`kReuLoad`). `basic` 108 and
`musedit` 103 are unchanged, as predicted: both write.

**How to implement.**
1. **New library** `src/libs/fsread.asm` (id 9, `LIB_FSREAD`, lazy), following
   dynamic-libraries.md §7: header copied from `filesys.asm`, entry table
   `.word fsxOpen, fsxReadAt, fsxDirEntry`, then move those three routines (and their local
   labels and strings, e.g. `fsxdeFreeStr`) out of `filesys.asm` unchanged. Label names
   stay unique because KickAssembler shares one namespace across the task build.
2. **`filesys.asm`**: entry table becomes `fsxFormat, fsxSave, fsxDelete, fsxRename,
   fsxCreate, fsxWriteAt` (6).
3. **Call indices** (no new indices needed): in `main.asm` reorder the `libJumpLo/Hi` (and,
   if L1 is not done yet, `libInitLo/Hi`) rows so `filesys`'s block holds its 6 calls and
   the 3 read calls move to the end, after `kMouseCall`: indices 39-41. `libEntryCount`
   becomes `3, 6, 13, 1, 7, 2, 2, 4, 1, 3`. Jump-entry **addresses do not change**, so no
   task's code changes, only libMasks.
4. **Descriptors**: `LIB_FSREAD = 9` and `LIB_COUNT = 10` in
   [task-header.inc](../../src/kernel/task-header.inc); `libNameLo/Hi`, `libEager` (0) in
   `main.asm`; the name string `"fsread.lib"` in a free pocket (11 B).
5. **Build**: add the library to `tools/tasks.json` (kind `lib`, out `fsreadlib.bin`,
   fsName `fsread.lib`), then run `tools/gen-task-asm.ps1` to regenerate
   `assemble-tasks.asm`/`gen-fixups.asm`; `build-reu.ps1` seeds it from `tasks.json`.
6. **libMasks**: read-only tasks declare `LIB_FSREAD` instead of `LIB_FILESYS`: shell
   ([shell.asm:51](../../src/tasks/dynamic/shell.asm#L51)), type, dir, banner, grview,
   granim. Tasks that write declare both: copy, fstest, basic, edit, grpaint, musedit, del
   (uses `DirEntry` + `Delete`). Write-only tasks keep `LIB_FILESYS`: format, rename,
   gortris, grknoid (`Save`, `Delete`). Let L6's build check confirm every mask.
7. **Budget tool**: update `$LiveLazy` in
   [check-pool-budget.ps1](../../tools/check-pool-budget.ps1) (the task → lazy-libraries
   map), and drop `filesys.lib` from `godzi`/`sidplay` there while at it (they never call
   it).
8. **Size asserts**, so a half cannot silently gain a page and push `basic` over:
   `.assert "fsread.lib fits 2 pages", (fsreadEnd - fsreadCode) <= 512 ? 1 : 0, 1` at the
   end of `fsread.asm`, and the same with `2048` (8 pages) in `filesys.asm`.
9. **Docs**: lib-filesys.md (which calls live where), dynamic-libraries.md §4 index map,
   limitations.md §5.

**Traps.**
- A library cannot declare a library. Neither half calls the other, and that must stay
  true; anything shared should be duplicated rather than called across.
- The order of `libJumpLo/Hi` rows **is** the index assignment; the library's own entry
  table must list its routines in the same order as its block.
- `filesys.lib` is the documented example in several docs and the `kLibHold` text
  (`sidplay` releases it). Re-read those passages.

**Verified.** `pool` at an idle prompt: `fsread` 2 pages, no `fswrite`, 21 used / 88 free.
`dir` and `type boot.bat` then load nothing (the read half is already the shell's).
`rename buildid buildidx` cold-loads `fswrite` (8 pages) and releases it on exit; the
rename back works. `run basic`: the library table read over the monitor shows `fsread` 2
+ `fswrite` 8 + `gfx` 26 + `fp` 8 + 64 code = **108**, the budget exactly. `copy buildid
copyid` → `copied` and `dir` shows it (`Create`+`Open`+`ReadAt`+`WriteAt`, both halves),
`del copyid` → `deleted`. `run sidplay tetris` shows sidplay's code, its window block and
`sid` — **no filesystem library at all**. `run gortris` then `q` exits clean. The two
halves' size asserts hold (444 B ≤ 512, 1,994 B ≤ 2,048) and `check-lib-declares.py`
proves every call site's library is in its task's mask.

**Done when** the idle shell holds 2 pages of filesystem code and every file operation
above works. — *Done: the shell holds `fsread.lib` (2 pages) and every operation above
ran in VICE.*

### L4. Split `gfx.lib`'s shapes out

**Not recommended.** `gxCircle` (1,014 B), `gxEllipse` (1,492 B) and `gxFloodFill` (478 B)
are about 3 KB, ~12 of `gfx.lib`'s 26 pages. Only `basic` and `grpaint` call them, and both
need them, so a split helps only `gfxdemo`, `spirog` and `fpdemo`, which are not short of
pool. Making them **lazy for `basic`** (108 of 109 pages today) would save ~12 pages for
programs that never draw a circle, but a lazy load that fails **ends the task**
([limitations.md](../limitations.md) §5), so a BASIC program reaching `CIRCLE` on a full pool
would die mid-run. Revisit only if that failure behaviour changes.

### L5. Dispatchers for the existing libraries

**Not recommended for existing libraries; the right pattern for new ones.** A dispatcher
(`fp.lib`, `mouse.lib`: one entry, opcode in A) needs A free for the opcode:

- **A is free:** 8 of 9 `filesys` calls (not `kReuDirEntry`: A/X = index) and all 3 `time`
  calls. That is 9 indices at most.
- **A is an input:** `gfx` (colour or fill byte), `string` (`kByteToHex`, `kHexDigit`,
  `kNibbleToHex`), `sid` (mode), `ipc` (byte), `sprite` (sprite number or value).

Converting `filesys` and `time` would free 9 indices, which L1 makes unnecessary. It would
also change every caller (`lda #op` adds 2 B per call site, in pool memory) or need resident
shims at the old addresses, and add ~30 cycles per call (`fp`'s push-and-`rts` trampoline).
For a **new** library with many rarely used operations, a dispatcher still saves the one
resource L1 does not create: fixed jump-entry addresses.

---

## Space

> Correction to earlier drafts of this plan: the free run after kernel core part 1 is
> **43 B** (`$0EB8-$0EE2`), not ~10 B (that figure is core part 2's headroom). Item 4 fits
> without these items, so 1 and 2 are worth doing for their own gains — but item 1 also
> **returns 54 B to the run that every later core item needs**, so if more than one of
> R2/R3/R4/V1 is ever wanted, item 1 is the thing that makes them fit. See
> [the shared budget](#how-to-work-on-any-item).

### 1. Remove `taskStackReuLo/Hi`

- [x] Implemented and tested.

**Result.** `stackDma` and `initTCB_ptr` compute the address (`lda saveSP` / `lda #$F8` for
the low byte, `txa` for the high byte); the boot fill loop is gone; `main.asm` leaves
`$4020-$404F` unassembled and asserts `REU_STACK_BASE == 0`.
- **The plan was wrong about one thing:** removing `init`'s bytes moved `osName`/`osVersion`,
  which the shell reads at fixed addresses (`$0AD0`/`$0AD9`, asserted). They are now pinned
  with `.pc = $0AD0`, so `init`'s 46 freed bytes became the pocket **`$0AA2-$0ACF`** (a good
  home for boot-time code such as R4's REU size probe) instead of reaching the core run.
- **Space:** free total 524 → **626 B across 32 pockets** (+102 B): the data gap
  `$4020-$404F` (48 B), the init pocket (46 B), and the core run `$0EA8-$0EE2` 51 → 59 B
  (`stackDma`'s 8 B). `verify-map.ps1` pins both new pockets by name.
- **Speed** (`tools/measure-cycles.py`): two-task switch 1,196 → **1,176** cycles; with a
  64-byte ZP window 1,484 → **1,464** (−20, two stack transfers × 10).
- **Verified:** under py65, `initTCB_ptr` writes the right 8-byte frame at `$00:(slot)F8`
  with `savedSP = $F7` and no stray writes for all 24 slots, and `stackDma` saves and
  restores correctly for all 24 slots at four stack depths (192 checks). In VICE (scratch
  image, kernel bytes confirmed against the build): boot, `ipctest` → `ipc PASS`, `fstest`
  → `fstest: ok`, three resident tasks spawned, two killed and respawned into the freed
  slots (`ps` correct), and `sidplay tetris` keeping time (+59/+60 jiffies a second) with
  four other tasks runnable.

**Problem.** Two 24-byte tables in kernel data
([main.asm:532-536](../../src/main.asm#L532), `$4020-$404F`) hold each task's REU stack
address. With `REU_STACK_BASE = $0000` ([kernel.inc:21](../../src/kernel/kernel.inc#L21)) the
init loop ([init.inc:155-168](../../src/kernel/init.inc#L155)) fills the low table with 0
and the high table with the task number, so they store nothing that cannot be computed.
They are read in `stackDma` ([scheduler.inc:209-215](../../src/kernel/scheduler.inc#L209))
and in the init frame DMA ([init.inc:375-378](../../src/kernel/init.inc#L375)), nowhere else.

**What it solves.** Nothing gets smaller: `taskState` is pinned at `$4050` (asserted, and
published to tasks), so the 48 bytes become a **free data pocket at `$4020-$404F`** that item
2 uses. The removed code (init loop 38 B, two address setups 8 B each) frees **54 B** in core
part 1's run. `stackDma` gets ~10 cycles faster per transfer (~20 per switch).

**How to implement.**
1. `stackDma`: replace
   ```asm
       lda taskStackReuLo,x / clc / adc saveSP / sta $df04
       lda taskStackReuHi,x / adc #$00 / sta $df05
   ```
   with
   ```asm
       lda saveSP / sta $df04          // REU lo = base lo (0) + saveSP
       txa / sta $df05                 // REU hi = task (base hi 0, no carry possible)
   ```
   (X is `curTask`, loaded just above.)
2. Init frame DMA: `lda #$F8 / sta $df04 / txa / sta $df05` (X = `initTaskX`, reloaded
   just above).
3. Delete `reuStackLp` and its setup (init.inc:155-168).
4. `main.asm`: replace the two tables with `.fill 48, 0` (or with item 2's `savedSP`), and
   add `.assert "REU_STACK_BASE is $0000", REU_STACK_BASE, 0`.
5. `verify-map.ps1 -ExpectTotal <new> -ExpectPockets <new>`; update memory-map.md (the
   `$4008-$404F` rows and the core part 1 rows).

**Verify.** Build green; boot; switch tasks; `kill`/`run` several times.

**Done when** the tables are gone, the gates pass with the new free totals, and the docs say so.

### 2. Move the per-task `readStr` state out of C64 RAM

- [x] Implemented and tested.

**Result.** `kReadString`'s six bytes now sit at `$4008-$400D`, right after `kArg`/`kResult`,
forming a 14-byte **switch block** that `kArgDma` saves and restores per task
(`KARG_BLOCK_LEN` = 14, `KARG_STRIDE` = 16, shadow `$9700-$987F`). The six `taskReadStr*`
arrays and both copy blocks in `switchTask` are gone; `savedSP` moved to `$4020`; the
`$E11A` band keeps its size with a 6-byte `$EA` sled; `clearKArgShadow` (now 32 B at
`$0EE0`) clears the whole block.
- **Pinned along the way:** the boot task moved down when the arrays went, taking
  `libNameLo`/`libEager` (published at `$CD0C`) with it; they are now pinned with
  `.pc = $CD0C`, so the 144 B became a pocket below them.
- **Space:** free total 626 → **834 B across 34 pockets** (+208 B): `$CC7C-$CD0B` (144 B),
  the core run `$0E5F-$0EDF` 59 → **129 B**, and the data area now `$400E-$401F` (18 B) +
  `$4038-$404F` (24 B). `verify-map.ps1` pins all three by name.
- **Speed** (`tools/measure-cycles.py`): two-task switch 1,176 → **1,087** cycles; with a
  64-byte ZP window 1,464 → **1,375** (−89 each).
- **Follow-up, bug #229** (found in review; it predates this item): a half-typed shell
  line was lost when the display switched away. Fixed on top of the switch block: a 15th
  byte, `readStrLost`, marks a line left unfinished, and the next `kReadString` call with the
  same buffer resumes it (`src/kernel/readstr-resume.inc`, 101 B of the 144 B pocket;
  `initTCB_ptr` clears a slot's saved block on spawn and cold restore). Free total after
  both: **729 B across 34 pockets**; two-task switch **1,089** cycles (+2 for the extra
  byte). See [bugs.md](../bugs.md) #229.
- **Correction:** the "clean start on spawn" listed below is not a real gain —
  `kReadString` initialises all six bytes on entry, so stale values never mattered.
- **Verified under py65:** `kArgDma` saves and restores the 14 bytes for all 24 slots in
  both directions with no stray REU writes and X preserved; `clearKArgShadow` zeroes exactly
  one slot's 14 bytes for all 24 slots; a real `switchTask` from task 1 to task 2 saves
  task 1's `readStr` bytes and brings task 2's back. Item 1's `stackDma` (192 checks) and
  `initTCB_ptr` (24 slots) checks still pass with `savedSP` at `$4020`.
- **Verified in VICE** (scratch image, kernel bytes confirmed against the build):
  `ipc PASS`, `fstest: ok`; with a second shell, `spirog` and `sidplay` running, keys sent one
  at a time 0.2 s apart (~24 ticks, many switches, between keystrokes): `dir *.libx`, DEL,
  four LEFTs, four RIGHTs, RETURN ran `dir *.lib` correctly; `tme`, two LEFTs, `i` gave
  `tie` (the documented overwrite at position 1, so the cursor position and length survived
  the switches exactly); the second shell took `pss`, DEL, RETURN as `ps` with its own
  state; back in the first shell `tome`, three LEFTs, `i` ran `time`; and the tune kept time
  (+60/+61 jiffies a second) under that load.

**Problem.** `kReadString` keeps six bytes of state in kernel variables (`readStrBuf` (2),
`readStrLen`, `readStrMax`, `readStrPos`, `readStrStartRow`,
[kernel-vars.inc:40-49](../../src/kernel/kernel-vars.inc#L40), contiguous, in the pinned
`$E11A` band). Because a task can be preempted mid-read, `switchTask` copies them to and from
six 24-entry arrays (`taskReadStr*`, [main.asm:181-186](../../src/main.asm#L181), 144 B in
the `$CA99` block): 12 `lda`/`sta abs,x` pairs each way (~54 cycles per direction, ~72 B of
code). Only the scheduler uses those arrays.

**What it solves.** ~100 cycles per switch, a **144 B free pocket** below `$CD0C`, and ~70 B
of code out of core part 1. It also gives `readStr` state a clean start on spawn, which it
does not get today.

**How to implement** (preferred: one DMA for `kArg` and `readStr` together; needs item 1).
1. **C64 layout of the `$4000` block** (all of it is kernel-internal except `kArg`/`kResult`
   at `$4000` and the arrays from `$4050`, which stay put):
   - `$4000-$4007` `kArg`/`kResult` (unchanged)
   - `$4008-$400D` the six `readStr` bytes (moved here from `kernel-vars.inc`)
   - `$4020-$4037` `savedSP` (moved from `$4008`, into item 1's hole)
   - free: `$400E-$401F` and `$4038-$404F`
2. In `kernel-vars.inc`, replace the six bytes with `.fill 6, 0` so the `$E11A` band does
   not move; keep `readStrChar` where it is.
3. **REU shadow**: 16 bytes per task at `REU_KARG_BASE + task × 16` = `$9700-$987F`
   (REU bank 0; memory-map.md shows `$97C0-$9FFF` free, so this fits).
4. **`kArgDma`** ([scheduler.inc:247](../../src/kernel/scheduler.inc#L247)): length 14
   instead of 8, and the address with a carry, since `task × 16` crosses a page:
   ```asm
       txa; asl; asl; asl; asl        // A = (task*16) lo; C = (task*16) hi (task < 32)
       sta $df04
       lda #>REU_KARG_BASE
       adc #0
       sta $df05
   ```
   Change the assert "kArg shadow base is page-aligned" (main.asm:775) and the
   `MAX_TASKS × 8 <= 256` assert to match.
5. **`switchTask`**: delete the `readStr` save (lines 61-67) and restore (lines 127-134)
   copies.
6. **`clearKArgShadow`** ([slot-shadow.inc:103](../../src/kernel/slot-shadow.inc#L103), at
   `$0EE3`): stride 16, length 14. It sits at the top of the 43 B run, so it may grow
   downward; adjust its `.pc = $0F00 - 29` to the new size.
7. **`main.asm`**: delete the six `taskReadStr*` arrays. The boot task and the descriptors
   after them are not pinned until `libNameLo` at `$CD0C`, so they move down and the 144 B
   gap opens just below `$CD0C`.
8. Search for anything else that DMAs the `$4000` block with a hard-coded length of 8, or
   that reads another task's kArg shadow (today only `kArgDma` and `clearKArgShadow` use
   `REU_KARG_BASE`).
9. **This changes the `$4008` contract, so fix the three places that state it.** `savedSP`
   moving off `$4008` is what makes "never touch `kArg+8`" true today. The statements that
   would become wrong: `main.asm:523`'s `$4000` block summary ("`savedSP=24B,
   taskStackReu*=48B`"), `lib.inc:18` ("never use `kArg+8` (aliases savedSP)"), and the
   `$4008` paragraph in `.github/copilot-instructions.md` ("`$4008` is `savedSP[0]` …
   never use `kArg+8` or higher"). After the move `kArg+8..+13` holds `readStr` state
   (still not a caller scratch) and only `$400E+` is genuinely free, so the rule survives in
   spirit but not in form; say which path was taken where the contract is written.
   (`kernel.inc:6-18` and `main.asm:63-64` describe the stack *image*'s layout, not this
   address, so they stay as they are.) **The fallback below keeps `savedSP` at `$4008`**,
   in which case none of this applies.

**Fallback** (if the merge proves impractical): a separate 6-byte DMA per direction for
`readStr`. Same space saving, but ~120 cycles per switch **slower** than the copies.

**Traps.** `kReadString` keeps running across preemption, so test with two tasks reading
input at once (two shells on two screens, typing in both, switching mid-line).

**Verify.** Measure `switchTask` (expect ~100 fewer cycles). In VICE: two shells, mid-line
switching, cursor keys/HOME/backspace in both, `edit` and BASIC input.

**Done when** the arrays are gone, the switch is faster, and line input survives switching.

---

## Measurements

Reproduce with `tools/measure-cycles.py` (the guarded prototype row was measured once by
hand). Taken 2026-12-09 with py65 1.2.0 on the committed `build/gordon-os.prg` and
`build/main.sym` (commit `4d09378`). The REU model performs each transfer against
`reu/REU.bin` (types 00/01/10, address registers written back when autoload is off) and
charges 1 stall cycle per byte (2 for a swap). `$DC01` reads `$FF` (no key), `$D019` reads
0. Each path starts from hand-set kernel state: task 1 alive, focused and displayed,
priority 1, no sleepers, `kbScreenReq = $FF`, `sprLiveOwner = kbFocus`. Cycles are counted
from the routine's entry to its return; for `switchTask`, to its return into `irqResume`.

**Re-verified 2026-12-09 on `2bedb91`** (the plan's own commit): every row below reproduces
to the cycle with the same command, so the table is a usable baseline for the items that
quote it. The gate figures quoted elsewhere in this document were re-checked at the same
time — `free total` 440 across 28 pockets, `chain tail` 95, `core headroom` 7,
`loader headroom` 9, `stub tail 1C6A` 4, and the pool at `basic` 108 / `musedit` 103. (Item 4
has since moved the `switchTask` rows and the free total: see its own block — every other row
here still reproduces.) Note
that some of the *reference* material contradicts these and is stale: see
[Where the tree's own notes disagree](#where-the-trees-own-notes-disagree).

| Path | CPU | DMA stall | Total |
|---|---:|---:|---:|
| `switchTask`, one task alive, switches to itself | 1,021 | 34 | **1,055** |
| — same, 64-byte ZP window | 1,217 | 162 | 1,379 |
| — priority 2, slice left (`svSameTask`) | 586 | 26 | 612 |
| — two tasks, focused → background | 1,170 | 38 | 1,208 |
| — two tasks, 64-byte ZP window | 1,366 | 166 | 1,532 |
| `irqHandler` up to `jsr switchTask`, `totalTasks` = 2 / 5 / 11 | | | 531 / 591 / 711 |
| `kbPoll`, no key | | | **434** |
| — of which `scanKeyboardHw` | | | 321 |
| `findNextAlive`: 1 of 2 slots / 3 of 4 / 10 of 11 / **1 of 11** | | | 97 / 57 / 57 / **421** |
| `printChar`, displayed screen, no wrap | 1,210 | 8 | **1,218** |
| — `blitChar` | 731 | 8 | 739 |
| — — `fontGlyph` | 516 | 8 | 524 |
| — — `blitGlyphFb` (address + 8-byte copy) | 208 | 0 | 208 |
| Prototype direct fetch, no bank guard (104 B, same glyph bytes) | 160 | 8 | **168** |
| — with the bank-boundary guard (115 B) | 165 | 8 | 173 |
| `reuWait` on a finished transfer | | | 21 |

**What a quiet tick costs today** (one task, no key, no sleepers): about 531 + 1,055 ≈
**1,600 cycles, ~9.6% of the CPU**. Items 4 and 5 together would take about 1,240 of that
away — item 4's share only when the lone task is also the focus owner.

**After item 4** the `switchTask` rows of the table above read **162 / 162 / 38 / 1,268 /
1,592** (and the 64-byte-window stay is 162 as well, not 1,379). Nothing else in the table
moved — the fast path is the only path that changed.

**After item 5** the two keyboard rows read `irqHandler` up to `jsr switchTask`: **197 / 260 /
386** for `totalTasks` 2 / 5 / 11, and `kbPoll` **97** (of which the scan is still 321 — it
is simply not run when nothing is down). `scanKeyboardHw` and every other row are unchanged.

**After item 3** the text rows read `printChar` **715** (was 1,218), `blitChar` **236** (739)
and `fontGlyph` **214** (524). `blitGlyphFb` (217) and the prototype (168) are unchanged.

A quiet tick (one task, no key, no sleepers) is therefore **197 + 162 ≈ 359 cycles, ~2.2%**,
against ~1,600 (9.6%) before item 4. The +60 on a real switch is item 4's gate, and it is
charged only on ticks that really switch.

Pool figures are from `tools/check-pool-budget.ps1` on the same tree; library routine sizes
from `tools/assemble-tasks.sym` after `build-tasks.ps1`.

**Not measured yet, and needed.** `scrollScreen` — it holds `sei` across two DMAs of up to
R × 320 B (R ≤ 19) plus the matrix move, so its interrupts-off window is likely several
times `printChar`'s 715 cycles and it happens on every line that reaches the bottom of
the band. `measure-cycles.py` has no group for it; add one (`--only scroll`) before any
item that depends on interrupt latency is judged — item 3's jitter claim and V1's late-frame
handling both do.

---

## Where the tree's own notes disagree

Four figures in [`.github/copilot-instructions.md`](../../.github/copilot-instructions.md)
were stated differently from what the gate scripts report. **They have been corrected** to
the values below, which are the scripts' own (they read the built artefacts). The table is
kept as a warning: this is exactly the kind of figure that drifts, and a stale one is worse
than none — a 16 B core budget lets a change be attempted in a 10 B run, and a 6 B chain
budget rules out item 3's `blitChar` before it is designed. Re-check against
`verify-map.ps1` and `check-pool-budget.ps1` rather than trusting any document, this one
included.

| note says | measured today | where |
|---|---|---|
| `basic` is "64 code + 27 gfx + 8 fp + 10 filesys = 109 of 109, margin zero" | **108, margin 1** (`gfx.lib` is 26 pages) | `check-pool-budget.ps1` |
| core headroom "16B `$13C4-$13D3`", and elsewhere "`$13C7-$13D3`, 13B" | **7 B after `$13CD`** (B2 took 3) | `verify-map.ps1` `core headroom` |
| the code chain "has 6 B of growth room (`$FC39-$FC3E`)" | **95 B** | `verify-map.ps1` `chain tail` |
| "Free total is 493B across 28 pockets" | **351 B** across 28 (B2 took 3, item 4 75, item 5 14) | `verify-map.ps1` |

---

## Considered and not worth doing

- **Compressing the relocation tables** (2 B per fixup today). They are read from the REU in
  128-entry chunks into the header page and never take up task memory. Applying `musedit`'s
  1,956 fixups costs roughly 0.1 s at load (estimate).
- **The kernel's own messages to the REU** (measured 2026-12-10). The kernel carries only 175 B of
  text in 17 strings: `"reu required"` (must stay -- it prints when there is no REU),
  `"gordonOS"`/`"boot"` (read in place), 12 library names (130 B: the loader needs each to find its
  file, and `pool` reads them through `libNameLo/Hi`) and two messages, `"could not load "` and
  `"bad library entry"` (34 B). Fetching from the REU needs a known home for the strings (a fixed
  REU address written by the image build, or a file resolved at boot, ~40 B) and a fetch-and-print
  routine (~20-25 B) plus ~10 B per call site: for the two messages that is a net loss, for the
  names perhaps 60-80 B at the cost of a copy before every library load and a change to every
  `libNameLo/Hi` reader. The shell's messages are the worthwhile case: [S1](#s1-the-shells-messages-move-to-a-file-in-the-reu).
- **Merging the small `.com` commands into the shell.** It would make the resident shell
  bigger in task memory to save REU space, which is plentiful.
- **Raster splits through the raster IRQ** -- moved: the analysis and the NMI route that
  replaces it are item [V2](#v2-raster-splits-through-a-cia-2-nmi), which is now planned.
- **Running the scheduler tick on the raster IRQ in the vertical blank** (considered
  2026-12-11) instead of CIA #1's 59.2 Hz timer.
  - *Gains:* one interrupt source in a fixed order (the sprite commit always first, never
    delayed by a tick that lands just before line 0); preemptive switches, with their `sei`
    time and REU transfers, move off the visible picture; `tickCount` becomes the frame count,
    so per-tick updates are per-frame updates.
  - *Costs:* **the music.** The SID player plays one jiffy and then `SYS_SLEEP`s N ticks
    (`sidLoop` in `sid.asm`) with no catch-up, so its tempo IS the tick rate: at 50 Hz every
    tune plays 15% slower and `musedit`'s tempo-to-row arithmetic (59.2 Hz jiffies) breaks.
    Fixing that means a catch-up player (right tempo, notes on a 20 ms grid) or a player
    stepped from its own interrupt (a redesign of sid.lib). Also: since R1 most switches come
    from yields, sleeps and key waits, not the tick, so only the preemptive ones would move;
    the tick rate would differ between PAL (50) and NTSC (60), changing sleeps, key repeat,
    `blink` and the `speed` scaling; and the raster IRQ is masked by `sei` exactly like the
    CIA's, so the tick's jitter under load is unchanged.
  - *A middle ground, if wanted later:* keep the CIA tick for `tickCount`, sleeps and the
    music, and move only slice expiry (preempting a task that has not yielded) to a raster
    IRQ in the bottom border. Busy-task preemptions then land in the border; the catch is
    that a sleeper woken by the CIA tick still needs a switch to run, so either the CIA tick
    keeps waking and switching (mostly for the SID player) or wakes wait for the border and
    the music problem returns.

---

## Further improvements (lower priority, optional)

These came out of a final review of the tree. They are **lower priority than everything
above**, and each can be taken or left on its own. The rules in
[How to work on any item](#how-to-work-on-any-item) apply unchanged, including the
[pool budget](#pool-budget-basic-and-musedit-keep-fitting): every item below either
changes kernel code only, or changes tasks other than `basic` and `musedit`, or says
explicitly how it keeps them at 108 and 103 pages.

| # | Item | Area | Effort | Depends on |
|---|---|---|---|---|
| R1 | input waits yield the CPU | speed | small | — |
| R2 | `BRK` kills the faulting task | robustness | small | — |
| R3 | RUN/STOP+RESTORE breaks the focused task | robustness | small–medium | R1 (shell loop) |
| R4 | refuse to boot on an REU smaller than 16 MB | robustness | small | — |
| J2 | joystick input in its own `joy.lib` | input | medium | L1 (done: a call slot) |
| R5 | a build with runtime checks | robustness | medium | L1 (space) |
| R6 | interface version in task headers | robustness | small–medium | — |
| R7 | `compact check`: read-only filesystem check | robustness | small | — |
| C1 | CI builds the kernel and tasks | testing | medium | — |
| C2 | py65 functional tests of kernel routines | testing | medium | C1 |
| C3 | headless VICE smoke test | testing | medium–large | — |
| D1 | kernel symbols in the VICE monitor | tooling | small | — |
| D2 | new-task scaffold | tooling | small | — |
| D3 | docs housekeeping | docs | small | — |
| P1 | overlays for `basic` and `musedit` | pool | large | L1 (space, a call slot) |
| P2 | move constant tables out of the two big tasks | pool | medium | — |
| F1 | shell history and completion | feature | medium | R1 |
| F2 | persistence and clock on the Ultimate | feature | investigate first | — |
| V1 | vertical-blank callback for the display owner | display | small–medium | — (shares a helper with B2) |
| V2 | raster splits at visible lines through a CIA #2 NMI | display | medium | — (independent of V1; shares its ownership rules) |
| V3 | the sprite commit and the frame counter from the NMI | display | small-medium | V2 parts 1-2 |
| K1 | the line editor moves into `string.lib` (+686 B kernel) | space | medium | K2 (recommended first) |
| K2 | key waits block instead of polling (done: +18% `fpdemo` throughput) | speed | small | R1 (done) |
| K3 | one shared helper for REU transfer setup (done: +84 B with the poll removal) | space | small–medium | K1 (some sites move) |
| K5 | `kShareScreen` + four unused screen calls move into a new `screen.lib` (~340 B kernel) | space | small | K1 (done) |
| S1 | the shell's messages move to a file in the REU (~2-3 pool pages) | pool | medium | K4 (recommended first) |
| K6 | the sprite slots in one run at `$0200-$03FF`; EhBASIC's page-2 block inside `basic` | space / layout | small | K4; bumps `TASK_ABI` |
| K4 | consolidate the kernel layout; the pool grows 109 -> 113 pages | space / layout | small (no ABI change) to large (repack) | K1, K3; R6 before a repack |

### Recommended order for the open items

Decided 2026-12-10 after a review of the tree with J2 in. The checklist in
[Progress](#progress) follows it.

1. **C1 first.** Every later item changes kernel code; a CI build (kernel, tasks, the
   gates, `verify-map`, `check-pool-budget`) catches a broken tree on push instead of in
   the next session.
2. **K2, then K1.** K2 is small and changes how `scanOrYield` waits; K1 then moves the
   line editor that calls it. Doing K2 first keeps K2's change in the kernel, where the
   scheduler states live.
3. **K1 before everything that needs kernel space.** It returns 686 B -- more than the
   whole kernel has free today (492 B after K2) -- and V1, V2, R5 and R4 all want space.
4. **K3 after K1**, because two of its sites (`zeroSwitchShadow`, the editor's own DMA)
   move or change in K1.
5. **R6 before K4.** If K4 becomes a full repack that changes published addresses, the
   interface version is what makes an old task refuse to run instead of crashing.
6. **K4 after K1/K3**, which reshape the layout it consolidates.
   **K6 right after K4**: it frees the kernel core's run that V1, V2 and R4 draw on.
7. **C2** once the kernel has settled, so its tests are written against the final layout.
8. **F1 after K1**: history and completion extend the line editor, which by then lives in
   `string.lib` and costs pool pages instead of kernel bytes.
9. **V1, V2** -- both have open questions in their sections; answer them first.
10. **R7, R5, C3** -- robustness and testing that do not change the layout.
11. **P2, P1** -- pool work for the two big tasks; P1 is large.
12. **F2** -- investigate first.
13. **D1, D2** -- tooling.
14. **R4** -- only if kernel space is left after everything above (the user's call).
15. **D3 last**, so the docs housekeeping covers everything else.

### K1. Move the line editor into `string.lib`

- [x] Implemented and tested.

**Result.**
- **Kernel: 492 -> 1,178 B free** (+686 B), as predicted. The band's unpinned tail
  (`blinkReset`, `scroll-region.inc`'s first fragment) slid down 640 B, so the space is
  **one 643 B run at `$EA59-$ECDB`**; the readstr-resume block lost 46 B and its run below
  the lib descriptors is now **59 B** (`$CCD1-$CD0B`). Still 33 pockets.
- `kReadString` keeps `$E060`, now a lazy entry (`jsr libLazy`), call **30** -- `string`'s
  8th entry; `sid`..`joy` moved up one index each (31-43), `LIB_CALLS_USED` 44. `format`
  declares `LIB_STRING`.
- **`string.lib` 335 -> 1,006 B, 4 pages** (18 B under the edge). It first came out at 1,032 B
  (5 pages); trimmed inside the moved code: a `jmp` to the next instruction, two reloads of
  a zero `A`, two `bne`/`jmp` pairs that could branch, and five copies of "reset the blink,
  next key" sent to the one that already existed. **Pool:** shell 21 -> 23, `edit` 80 -> 82,
  `del` 14 -> 16, `dir` 8 -> 10, `ps` 4 -> 6, `format` 9 -> 13; **`basic` 108 and `musedit`
  103 unchanged.**
- The editor's kernel internals are published in `src/tasks/kernel-data.inc` (`blitChar`,
  `pcShadowChar`, `scanOrYield`, the cursor bytes, `blinkTick`, `taskTextColor`, the matrix
  row LUT, the `readStr*` state) and each is asserted in `main.asm` (271 asserts). `csrBoth`
  goes through its existing entry `kCsrBoth`; `blinkReset` (two stores) is copied into the
  library. `gfx.lib`'s own copies of the matrix-row LUT addresses now come from
  `kernel-data.inc`.
- **Bug #232 found and fixed** while testing (pre-existing, see `bugs.md`): a mid-line DEL
  redrew the rest of the line with the index instead of the characters, one column late.
- **Verified in VICE:** boot to the shell prompt (the first `kReadString` loads
  `string.lib`, `$E060` becomes `jmp $BF51`); `pool` shows `string` at 4 pages; HOME,
  cursor left/right, DEL at the end and mid-line all show and run the right line; `format`'s
  prompt answers `n` -> "cancelled"; an empty RETURN gives a new prompt; the #229 scenario
  (half a line in shell 1, `fsinfo` in shell 2, finish in shell 1) runs `fsinfo`.
- py65 regression checks pass (K2, R1/R2, R3, switch block, stack DMA, `initTCB_ptr`);
  `check_resume.py` tested the resume helpers as kernel routines and does not apply any
  more -- the #229 VICE scenario covers them.

**Problem.** `readString` -- the shell's line editor, behind `kReadString` (`$E060`) -- is
resident kernel code: **640 B at `$E7DA-$EA59`** in `keyboard.inc`, plus its resume helpers
`rsEnter`/`rsLostKeep`, **46 B at `$CC8B-$CCB8`** in `readstr-resume.inc`. Only two programs
call it: the shell and `format` (`gortris`, `basic` and `edit` have their own input loops).
The kernel has 492 B free in 33 pockets (after K2), so the editor alone is bigger than all
the free space the kernel has.

**What it gains, in concrete terms.**
- **Kernel: +686 B free, 492 -> ~1,178 B** (after K2). Nothing published follows the editor in the
  `$E11A` band (checked: no `kernel-data.inc` or `jumptable.inc` address lies in
  `$E7DA-$ECDB`), so `blinkReset` (23 B) and `scroll-region.inc`'s first fragment
  (`$EA71-$ECD8`, unpinned, `.pc = *`) slide down by 640 B and the space collects at the
  top as **one run of ~643 B** (`~$EA59-$ECDB`, joining the 3 B pocket at `$ECD9`).
  `zeroSwitchShadow` slides down over the 46 B and joins the 28 B at `$CCF0`: **one 74 B run.**
- That run is big enough for every remaining space-hungry item at once: V1 (~55 B), V2
  (~50 B), R4 (~60 B), R5's checks, and K2 -- with ~400 B still free.
- **Pool:** `string.lib` grows from 335 B to about **1,023 B** (335 + 686 + a 2 B entry):
  **4 pages if it stays at or under 1,024 B, 5 if it grows at all** (check the build's
  `bytes of code` line). Holders: shell 21 -> 23 (or 24), `edit` 80 -> 82 (83), `del`
  14 -> 16, `dir` 8 -> 10, `ps` 4 -> 6 -- all far inside the 109-page pool.
  **`basic` (108) and `musedit` (103) are unchanged**: neither declares `string.lib`.
- **Speed:** the shell already holds `string.lib` for its whole life, so the editor is
  loaded with it; after the first call, `kReadString` is a patched `jmp` like any library
  call (3 cycles more than today's resident `jmp`).

**How to implement.**
1. Move `readString` (with its `rs*` labels) and `rsEnter`/`rsLostKeep` into
   `src/libs/string.asm`. `kReadString` becomes `string.lib`'s 8th call: the `$E060`
   jump-table slot keeps its address and becomes a lazy entry (`jsr libLazy`); add the row
   to `libJumpLo/Hi` (a new call index, L1 left 41 free) -- careful: call indices are
   contiguous per library, so `string`'s new index means inserting at the end of its range
   and shifting `sid`..`joy` by one (update the tables and the call-index list in
   `dynamic-libraries.md`); `libEntryCount[LIB_STRING]` 7 -> 8.
2. Keep in the kernel what the scheduler and other paths need: the state in the `$4000`
   switch block (`readStrBuf`..`readStrLost`), `zeroSwitchShadow` (slot reuse),
   `scanOrYield` (`waitKey` uses it too, and K2 changes it), `blinkReset`.
3. `format` declares `LIB_STRING` (the shell already does); `check-lib-declares` will flag
   any other caller.
4. The editor calls kernel routines that have no jump-table entry -- `blitChar`,
   `pcShadowChar`, `scanOrYield` -- and some that do (`kPrintChar`, `kSetCursor`,
   `kGetCursor`, `blinkReset`/`kBlinkReset`, `csrBoth`). Libraries are assembled against
   the kernel's symbols and rebuilt with it, so internal calls work, but they tie
   `string.lib` to internal addresses: either route them through jump-table entries
   (`kBlinkReset` exists; `blitChar`/`pcShadowChar` would need entries, 3 B each in a
   pocket) or document the dependency next to the `.import`.
5. Slide the band's tail down (step "What it gains"), and the readstr-resume block.
6. Update `check-pool-budget.ps1` (the `string.lib` page count follows the build),
   `verify-map.ps1` (the new runs and totals), the call inventories, `lib-string.md`,
   `kernel.md` (`kReadString` is now a library call), `memory-map.md`,
   `kernel-fragmentation.md`.

**Traps.**
- Bug #229's resume moves with the editor (`rsEnter`/`rsLostKeep`), while the flag and the
  switch-block state stay in the kernel. Re-run the #229 scenario exactly (half a line,
  switch, type in the other shell, switch back, finish the word).
- The editor waits with interrupts on and yields; library code is preemptible like task
  code, so nothing changes -- but its one `sei` window (`rsDelErase`) must still pair with
  its `cli` after the move.
- The 1,024 B page edge: if the lib lands at 1,025 B it costs a fifth page for every
  holder. Measure before deciding whether to trim (e.g. drop a duplicate redraw loop).
- A task that calls `kReadString` without declaring `LIB_STRING` now gets the
  "bad library entry"/load failure path instead of working by accident.

**Verify.** The shell's editing (insert, delete at start/middle/end, cursor left/right,
home, a full-width line, RETURN, an empty RETURN); `format`'s confirmation prompt; the #229
scenario; `pool` shows `string` at the new size; `check-pool-budget` shows `basic` 108 and
`musedit` 103; `verify-map` shows the ~643 B and 74 B runs.

**Done when** the editor runs from `string.lib`, the shell and `format` behave exactly as
before, and the kernel's free total is ~1,178 B.

### K5. Screen calls move into `screen.lib`

- [x] Implemented and tested (parts A and B).

**Result.**
- **Kernel: 1,178 -> 1,520 B free (+342 B)**, still 33 pockets. The four routines in
  `screen-mgmt.inc` (340 B) leave the code chain, so its tail run grows **76 -> 416 B**
  (`$FA9F-$FC3E`); `getScrollRegion` (13 B) leaves the band's scroll fragment, so the band
  tail grows **643 -> 656 B** (`$EA4C-$ECDB`); the name string takes 11 B of the stub tail
  (160 -> 149 B, `libNameScreen` pinned at `$1C58`).
- `screen.lib` is lib 11, lazy, **247 B, 1 page**, calls 44-48 (`kShareScreen`,
  `kTakeScreenOwnership`, `kViewScreen`, `kGetScrollRegion`, `kSetCursorColor`);
  `LIB_COUNT` 12, `LIB_CALLS_USED` 49. The five entries keep their `$E0xx` addresses as lazy
  entries. It first came out at 284 B; brought under the page by sharing the surface-field
  copy and the "free the caller's own surface first" step between share and take, one
  failure exit, and a simpler cursor-seed test in share (the target *is* the owner it
  re-read, and cannot be `$FF`).
- **23 tasks declare `LIB_SCREEN`** (every command that shares the shell's screen, `clock`,
  `edit`); `check-pool-budget` lists `screen.lib` for each. Pool: +1 page each while they
  run (`kill` 2 -> 3, `dir` 10 -> 11, `edit` 82 -> 83 ...); **`basic` 108 and `musedit` 103
  unchanged.**
- Published for the library and asserted in `main.asm`: `screenOwner`, `taskCursorColor`,
  `taskScrollTop`/`Bottom`, `taskGfxBg0`-`2`, `doGfxSwitch`, `surfFreeSlot` (281 asserts).
- **Verified under py65** (19 checks on the built library with the kernel tables in memory
  and recording stubs for `surfFreeSlot`/`doGfxSwitch`): share copies the fields, sets the
  owner, clears the shadow flag, seeds the cursor only when the target is displayed, frees
  an owned surface first and refuses a target without one; take moves the surface, clears
  the source and refuses a live or sharing source; view calls `doGfxSwitch` with the focus
  as the from-task; the scroll region and the cursor colour.
- **Verified in VICE:** `ver`, `ps`, `time`, `ws`, `speed`, `prio`, `type`, `dir` run and
  print on the shell's screen; `screen.lib` is resident (1 page, ref 1, `kShareScreen`
  patched to `jmp $BD0A`) while `clock` runs and freed after each command.
- Kernel py65 regression checks pass (K2, R1/R2, R3, switch block, stack DMA,
  `initTCB_ptr`). Docs: `docs/lib-screen.md`, the calls' notes in `kernel.md`, the command
  prologue in `tutorial.md`/`writing-relocatable-tasks.md`, the library tables, the call
  inventories, the memory map.

**Problem.** After K1, a survey of every resident jump-table call (who calls it, whether
the kernel itself calls it, its size) found that almost nothing else can leave the kernel:
- **the kernel calls it itself:** `kDynFree`, `kReuFindFile`, `kReuDmaRange`,
  `kSurfDisplayed`, `kReuFillC64` (11 internal callers), `kGetTaskName`, `kScanKeyboard`,
  `kScrollScreen`, `kReuToC64`/`kReuFromC64`, `kSyscall`;
- **`basic` or `musedit` calls it** (1 and 6 spare pool pages, so they cannot take on a
  library): `kMalloc`, `kAllocScreen`, `kFreeScreen`, the print calls, `kClearScreen`,
  `kReadRow`, `kSetGfxMode`, `kFillColorRam`, `kSetCharShadow`/`kCharAt`, `kBlitChar`/
  `kBlitCharRev`, `kSetScrollRegion`, the math calls, the cursor and key calls;
- **`kDynLoad`** (~290 B): the boot task loads the shell with it and libraries are loaded
  by the loader, and it leans on dozens of loader internals;
- **`kCursorAddr`** (26 B, unused) sits in `screen-io.inc` just before `keyboard.inc`'s
  published, asserted data (`mouseKind` `$E530`, `keybRepeatLda` ...), so removing it would
  need a pad of the same size: no gain;
- the rest are a few bytes each.

What can go: four calls **nothing in the tree uses** -- `kTakeScreenOwnership` (167 B),
`kViewScreen` (15), `kGetScrollRegion` (13), `kSetCursorColor` (6): **201 B** of resident
code kept for API completeness.

**What it gains.** ~190 B of kernel (201 B minus the new library's 11-byte name; its table
rows fit the reserved `.fill`). No pool or runtime cost today -- no task loads it; a future
task that calls one of the four loads `screen.lib` (1 page). The calls keep their
jump-table addresses, so nothing a task sees changes.

**How to implement.**
1. `src/libs/screen.asm`, lib 11 `screen.lib`, lazy, 4 entries in this order:
   `takeScreenOwnership`, `viewScreen`, `getScrollRegion`, `setCursorColor`.
2. Kernel: remove the four routines (`screen-mgmt.inc`, `scroll-region.inc`); their
   `$E0xx` entries become `jsr libLazy`; `LIB_SCREEN = 11`, `LIB_COUNT = 12`; the name
   string pinned just below `kJoyCall`'s block (`$1C58`); call indices 44-47,
   `LIB_CALLS_USED` 48.
3. Publish what the moved code uses in `kernel-data.inc`, asserted in `main.asm`:
   `screenOwner`, `taskCursorColor`, `taskScrollTop`/`Bottom`, `taskGfxBg0`-`2`,
   `doGfxSwitch` (`viewScreen`), `surfFreeSlot` (`takeScreenOwnership`).
4. Docs: `kernel.md` notes the four as `screen.lib` calls (declare `LIB_SCREEN`); the call
   inventories move them; library tables; memory map.

**Second part (B, decided 2026-12-10: do it with A):** `kShareScreen` (152 B) joins it.
23 commands call it at start-up (`banner`, `clock`, `compact`, `copy`, `del`, `dir`, ...), so
each declares `LIB_SCREEN` and loads the library when it runs: +1 page per command (all have
wide margins; `basic` and `musedit` do not call it), and one extra REU load per command run.
Total kernel gain with B: **~340 B**.

**Verify.** Build and gates; `verify-map` shows the chain tail and the band tail grown by
the removed bytes; py65: call each moved routine through the loaded library (a small
harness) or, in VICE, a scratch task that calls `kViewScreen`, `kGetScrollRegion`,
`kSetCursorColor` and `kTakeScreenOwnership` and checks the results; `pool` shows
`screen.lib` loaded only while that task runs.

**Done when** the four calls work from `screen.lib` and the kernel has the bytes back.

### K6. Sprite art in one run

- [x] Implemented and tested.

**Done (2026-12-10).**
- The slots are `$0200 + 64N` (`SPRITE_SLOT0..7`, `SPR_SLOT0..7`; pointers `$08-$0F`).
  EhBASIC's page-2 variables are `eb2Block` at the end of `basic`'s image: the input
  buffer first (it starts a page when it would cross one; 7 bytes of padding today),
  then `ccflag`..`vec_sv`; `basic.asm` sets the vectors by name. The boot task's name
  buffer is the kernel's `nameBuf`. `clearKArgShadow` is at `$0FA0`, so `$0EC0-$0F9F`
  (**224 B**) is one run beside the core. `TASK_ABI` is 3.
- **Kernel: 562 -> 705 B free, 30 pockets**, and all of it can hold code (the 49 B below
  `$0801` are gone). `basic` is 16,525 bytes, 65 code pages; pool budget 109 of 113
  (margin 4).
- Tests, now kept in the tree ([tests/README.md](../../tests/README.md)): the py65
  suite (`tests/run_py65.py --base` against the K4 build: every check passes, including
  the 67-check differential and the new slot test -- each frame lands in its slot and
  nothing else in `$0200-$0FFF` is written, the commit publishes `$08-$0F`); VICE:
  the broad session (sprites move and are published only while `sprdemo` is displayed,
  the background scroll, `sidplay`, the games), `musedit` plays, and `basic` takes
  INPUT and breaks on RUN/STOP.

**Problem.** The eight sprite slots are in two bands: slots 0-4 at `$02C0-$03FF` and slots
5-7 at `$0F00-$0FBF`. A frame must be a 64-byte-aligned block the VIC can see in bank 0
(`$0000-$3FFF`), and most of that bank is taken: zero page and the stack, EhBASIC's
page-2 block (`$0200-$02A0`: the Ctrl-C bytes, the I/O vectors and the 127-byte input
buffer), the video matrix (`$0400-$07FF`), the kernel core (`$0800-$0FFF`), the character
ROM the VIC sees at `$1000-$1FFF`, and the framebuffer (`$2000-$3FFF`, saved per surface).

**What it gains, in concrete terms.**
- Pages 2 and 3 (`$0200-$03FF`) are exactly eight slots. With EhBASIC's block inside
  `basic`'s own image, all eight slots sit in one run, and `$0F00-$0FBF` (192 B) returns
  to the kernel next to the core's free run at `$0EC0`: one run of about **224 B** beside
  the core (with `clearKArgShadow` at the top of it), which is the run V1's dispatch,
  V2's and R4's init code compete for.
- Costs: `basic` grows from 64 to 65 code pages (footprint 108 -> 109 of 113, margin 4);
  the free crumbs at `$020D` (18 B) and `$02A1` (31 B), which are below `$0801` and can
  only ever hold data, are gone.

**How to implement.**
1. EhBASIC's page-2 variables (`ccflag`..`vec_sv`, `ibuffs`..`ibuffe`) become labels in
   `basic`'s image, relocated like the rest of it. The input buffer must not cross a page:
   it is aligned to 128 bytes.
2. `SPRITE_SLOT0..7` (`sprite.inc`) and `SPR_SLOT0..7` (`sprite-shadow.inc`) are
   `$0200 + 64n`; `sprPtrBytes` follows (`$08 + n`).
3. `clearKArgShadow` moves to the top of the freed run, below `libNameMouse` (`$0FC0`).
4. Bump `TASK_ABI` (the slot addresses are published, and a task may write a slot's
   pixels directly); rebuild everything; update the asserts, `verify-map` and the docs.

**Verify.** The build and gates; `check-pool-budget` (`basic` at 109); py65: the sprite
install and commit against the K4 kernel, and EhBASIC's input path; VICE: `sprdemo`,
`grknoid` and `grpaint` (the pointer) show their sprites, `basic` runs a program and
takes input, Ctrl-C/RUN/STOP still breaks a BASIC program.

**Not done here: eight more frames.** Another 512 B of VIC-visible RAM would have to come
out of the kernel core (2 pool pages back plus a core relocation), and the VIC still
shows only eight sprites; it pays off only with a multiplexer, after V2. The
framebuffer's unused tail (`$3F40-$3FFF`, three blocks that travel with each surface) is
the cheaper option if a few cached frames are wanted sooner.

### S1. The shell's messages move to a file in the REU

- [x] Implemented and tested.

**Problem.** The shell is resident almost all the time and is 18 pages since R6. It carries
**796 bytes of message text in 55 strings** (`shell.inc`'s `.text`s: errors, usage lines,
help) -- nearly three of those pages -- and its last page uses only 28 B.

**What it gains.** ~2-3 pool pages for as long as a shell is resident (18 -> ~15-16): more
room for whatever runs beside it. `basic` and `musedit` are not affected either way (they
run with the shell evicted).

**How to implement (sketch).**
1. The build writes the messages to a file in the REU filesystem (e.g. `shell.msg`): the
   strings, NUL-terminated, in a fixed order, plus an offset table -- generated from the same
   source so the shell and the file cannot drift (a build check compares them).
2. The shell resolves the file once at start (`kReuOpen`, `fsread.lib`, which it holds
   anyway) and keeps its record; printing message N reads it with `kReuReadAt` into a small
   buffer (the longest message, ~40 B) and prints that.
3. The command-name table stays in the shell: it is needed to parse every line.

**Traps.** A message must print even when the filesystem is the thing that failed (`? no fs`
and the load errors): keep those few in the shell, or fall back to a number. The buffer is
per instance (the shell is re-entrant). `compact` moves files: re-resolve after it, as the
font record is (B1).

**Verify.** Every message the shell prints, before and after, identical (a scripted VICE
session through each error path); the shell's page count; `check-pool-budget`.

**Done when** the shell is ~15-16 pages and every message reads as before.

**Implemented.** The shell's text is the REU file `shell.msg`: 37 messages,
`assets/ui/shell-msgs.txt` → `tools/gen-shell-msgs.py` → `assets/ui/shell-msgs.bin`
(seeded by `$assets` in `build-reu.ps1`) and `src/tasks/dynamic/shell-msgs.inc` (one
`S_*` index each). The records are 32-byte slots, so a message's file offset is
`index * 32` and there is no offset table; `shellMsg` sets `kArg`/`kPtr`, calls
`kReuReadAt` for one slot into `MSGBUF` (a 32-byte field in the instance buffer) and
prints that. `S_HELP1..3` are one printed line split at a space.

**Bigger than planned, because the addressing left with the text.** An old
`printMsg(block + offset)` site was 19 bytes; `printMsg(S_X)` is 5 (`lda #idx` /
`jsr shellMsg`), so ~40 sites gave back ~350 bytes as well as the 796 of text. The
shell is **14 code pages, 20 live** (14 code + 2 `fsread` + 4 `string`) against 18 and
24, and `pool` on the machine prints it: 18 → 14 pages, `24 used` → `20 used`.

**The traps, all covered.** The messages that describe a filesystem failure stay IN
the task (`? no screens available`, `? no fs or not found`, `? not found`, `no fs`)
plus a `? no msgs` fallback, printed through a second tail (`shellRes`, one immediate
offset + one call, 5 bytes) — verified on an image with `shell.msg` deleted
(`tests/vice/shell-nofile.py`). The buffer is per instance (the shell is
re-entrant). `compact` moves files, so `shellMsgOpen` resolves the record at every
start, the cold-restart path included. `SHELL_DATA_SIZE` went 124 → 161 (the 5-byte
record + the 32-byte buffer) and the assert beside the offset block pins it.

⚠️ **The four message routines sit AFTER `shell:`**, not with the other helpers:
the header's code size is `end - entry`, so a routine placed before the entry falls
outside the declared size and the loader rejects the file (this item's first build
failed exactly there, with `fixup_offset 3801 != 256 + code_size`).

**Verified.** Every message identical to a pre-S1 build, from a scripted session
(`tests/vice/shell.py`, run against both a baseline worktree at `5271671` and this
build: the only differences in the two logs are the pool rows — 18/24 → 14/20 — and
where a snapshot window happened to fall). The degraded image starts, prints
`? no msgs` for a message it cannot read, and still reports `? no fs or not found`
from its own text. `check-reu-current` and `check-reu-fs` pass on the rebuilt image
(150 entries); `check-pool-budget`, `verify-map`, the py65 suite and every gate are
green; `gen-shell-msgs.py -Check` runs in `build-tasks.ps1` and in `gates.yml`.

### K2. Key waits block instead of polling

- [x] Implemented and tested.

**Result.** Built differently from the sketch below: **a per-task flag, not a new task
state.** A new `TA_KEYWAIT` would have broken every place that treats "alive" as exactly
`TA_ALIVE` -- eviction (`dlEvict` takes only ALIVE/PAUSED, and `basic` needs the shell
evicted), `transferFocusAway` (the display would blank when a game exits with every shell
waiting), sharer inheritance, `childGate`'s `cmp #TA_SWAPPED / bcs`, the shell's spawn
check, `pause`'s `cmp #1`. With a flag the task stays `TA_ALIVE` and none of them change.
- `taskKeyWait` (24 B, `$4038-$404F`, the gap below `taskState`) is set by `scanOrYield`
  around its yield and cleared when the task runs again; `zeroSwitchShadow` clears it for
  a slot (spawn, cold restore, boot).
- `findNextAlive` skips a flagged task unless it owns the display and the key ring holds
  a key, or it is RUN/STOP+RESTORE's target. No wake code is needed anywhere: a key, a
  display switch or a break request makes it eligible at the next scheduling decision. If
  nothing else can run, the last flagged task skipped (`fnaWaiter`, `$4013`) runs anyway --
  that is the idle loop, and it is what stops an all-idle machine from rebooting through
  `findNextAlive`'s "no alive tasks" path.
- **Space: 76 B**, not ~20 (the flag table is 24 B, `fnaWaiter` 1, code ~51 of which ~36 in
  `findNextAlive`). Free total 568 -> **492 B** in 33 pockets; the core part 1 run at `$0EC0`
  is now 32 B (was 68) and the boot tail at `$CCFF` 13 B (was 28). K1 returns far more.
- **Cost:** +12 cycles per scheduling decision (a two-task switch 1,089 -> 1,101).
- **Measured in VICE** (R1's method, fresh boots, same image; `run fpdemo`, display back to
  the idle shell, 4 s): before **371 / 369** bytes drawn (`fpdemo` in 89-93% of samples),
  after **438 / 435** (97-100%): **+18%**. `fpdemo` yields after every pixel, which caps
  it; a task that does not yield gains more.
- **Verified under py65** (9 checks): a busy task keeps running past two parked shells; a
  queued key runs the focused shell; a focus change runs the other; a break target runs; an
  all-parked machine falls back instead of rebooting; an unflagged shell is scheduled as
  before; a paused task stays skipped; `zeroSwitchShadow` clears only its slot. The earlier
  regression checks (R1/R2, R3, #229 resume, switch block, stack DMA, `initTCB_ptr`) pass.
- **Verified in VICE:** `ps` typed with `fpdemo` running behind answers at once; `grview
  nosuch` parks in `kWaitKey` and SPACE ends it; a break request on the parked `grview`
  kills it and clears the request.

**Problem.** Since R1, a task waiting for a key runs `scanOrYield`
([readstr-resume.inc](../../src/kernel/readstr-resume.inc), `$CC7C`): scan the ring, find
nothing, `SYS_YIELD`, and scan again on its next turn. So an idle shell is still scheduled
on every round: switched in (~1,100 cycles, interrupts off), scans (~30 cycles), yields,
switched out (~1,100 cycles). A shell that does not own the display can never receive a key
-- keys only go to `kbFocus` -- yet it is scheduled just the same.

**What it gains, in concrete terms.**
- **CPU for busy tasks.** R1 measured `fpdemo` behind one idle shell at **90%** (from 53%).
  The remaining ~10% is essentially the shell's polling round (~2,300 cycles per round
  against a ~16,640-cycle tick on PAL). With K2 the shell is never scheduled while it
  waits, so `fpdemo` keeps everything except the tick's own overhead (~373 cycles per tick
  with one task, ~2%): **expected ~98%**. Each additional idle shell (one per screen the
  user opened) costs another ~2,300 cycles per round today and **nothing** after K2.
- **Fewer interrupts-off windows.** Every polling round is two ~1,100-cycle `sei` switches.
  Removing them is the single biggest cut in `sei` time available without touching the
  print path -- which matters for V2's NMI (fewer stack-switch windows) and for the sprite
  commit's deadline.
- **Input latency unchanged:** `kbPoll` wakes the focused waiter in the same tick that
  queues the key, so it runs on the next scheduling decision, as today.

**How to implement.**
1. A new task state `TA_KEYWAIT = 5` (`kernel-shared.inc`). `findNextAlive` already picks
   only `TA_ALIVE`, so the new state is skipped without a change there -- confirm.
2. `scanOrYield`: when the scan finds nothing, set `taskState[curTask] = TA_KEYWAIT` under
   `sei`, then yield; when it runs again, scan again (a wake is a hint, not a promise).
3. `kbPoll`, when it queues a key: `ldx kbFocus / lda taskState,x / cmp #TA_KEYWAIT /
   bne + / lda #TA_ALIVE / sta taskState,x` (~12 B).
4. A display switch (`kbSwitchToScreen` / `switchView`) wakes the new focus owner the same
   way, so it rescans: keys typed before the switch may already be in the ring.
5. Audit every reader and writer of task states: the sleep loop (only `TA_SLEEPING`),
   `sysKill`, pause/resume (resume must leave a key-waiter ALIVE -- a spurious wake only
   rescans), swap-out (`TA_SWAPPED` overwrites it; restore cold-starts), `ps`'s state
   names, the shell's `kill`/`pause` messages, and every task that reads `taskState`
   (published at `$4050`) -- grep `taskState` under `src/tasks`.

**Space.** ~20 B kernel (the wake in `kbPoll`, the wake on a display switch, the state
write in `scanOrYield`). No pool change.

**Traps.**
- R3's break request kills its target "on a tick when it is the task running": a task
  parked in `TA_KEYWAIT` never runs, so RUN/STOP+RESTORE on a waiting task must also
  accept it while waiting (or the tick must wake it). Check `irqSleepDone`'s test.
- A task paused while key-waiting must come back in a state that rescans.
- `kReadKey`/`kScanKeyboard` polled in a task's own loop do not go through `scanOrYield`
  and are unaffected (they never block); R1's audit list of such loops still applies.
- The boot task and anything that waits for a key with interrupts off must not call it.

**Verify.** In VICE with R1's method: `fpdemo`'s share behind one and behind two idle
shells (expect ~98% for both); typing in a shell echoes immediately; a background shell
with a half-typed line resumes (#229); `ps` names the new state; RUN/STOP+RESTORE still
breaks a task waiting at a `kWaitKey` prompt (`grview nosuch`).

**Done when** idle key-waiters are never scheduled, input latency is unchanged, and a busy
task behind idle shells gets ~98% of the CPU.

### K3. One shared helper for REU transfer setup

- [x] Implemented and tested (option C: the helper and the poll removal).

**Result.** A careful survey before coding showed the estimate below was too high: most
sites compute their C64 address, length or command, so only six fit a shared helper, and the
helper costs ~70 B. Implemented as two parts (the user chose both):
- **`reuGo`** (`src/kernel/reu-go.inc`, 71 B at `$FA7C`): the caller sets the REU address,
  bank and address control, then `jsr reuGo` followed by 5 inline bytes (C64 address, length,
  command); execution continues after them. Preserves X, Y and the caller's I flag; uses
  `tmpPtr` under its own SEI (the only other user is the IRQ's blink code, which never calls
  these routines). Used by `charAt`, `csrSyncTail`, `getTaskName`, `initTCB_ptr`,
  `zeroSwitchShadow` and `reuFillC64`'s bounce write.
- **Status polls dropped** where nothing needs them, on the same reasoning as item 6 (every
  command in the tree is immediate -- checked for kernel, libraries and tasks -- so a transfer
  has finished when its trigger store retires, and a stale end-of-block bit cannot mislead
  any later poll): `charAt`, `csrSyncTail`, `readRow`, `getTaskName`, `initTCB_ptr`,
  `reuDirPageDma` and the four in `rdsProbe`. Kept: the public `kReuToC64`/`kReuFromC64`/
  `kReuFillReu`/`kReuFillC64` (they return the status in A) and the scheduler's `stackDma`.
- **Kernel: 1,520 -> 1,604 B free (+84 B)**, 34 pockets (one new run, `$C9FC-$CA1A` 31 B,
  after `reu.inc`). Init tail 36 -> 62 B, `reu-fs` tail 5 -> 33 B, boot tail 59 -> 74 B, the
  run below the tune flag 13 -> 33 B; the chain tail 416 -> 380 B (it holds the helper).
  `blitChar` and `surfFreeSlot` moved down 21 B; their `kernel-data.inc` aliases and asserts
  follow, and `string.lib`/`screen.lib` are rebuilt against them.
- **Speed:** hot paths unchanged (`printChar` 715, a task switch 174 cycles). A converted call
  costs ~100-180 cycles more (`initTCB_ptr` 252 -> 432, once per task start); every site
  without the helper is a little faster.
- **Verified under py65, differentially:** each converted routine run on the K5 kernel and on
  the new one from the same RAM + REU state -- `charAt` (shadow on/off), `csrSyncTail`
  (background/displayed), `readRow`, `getTaskName` (thread name), `initTCB_ptr`,
  `zeroSwitchShadow`, `reuFillC64`, `reuDirPageDma` (read/write), `reuDetectSize` (16 MB) --
  comparing every C64 byte written, the whole 16 MB REU, the REU registers and the contract
  outputs: identical (the one register that differs holds `zsZero`'s address, which moved,
  and is compared relative to it). `reuGo` unit-tested with interrupts on and off (inline
  skip, X/Y/I/SP kept, the data moved). The regression checks (K2, R1/R2, R3, switch block,
  stack DMA, `initTCB_ptr`, `screen.lib`) pass.
- **Verified in VICE:** the same scripted session on both kernels gives the same screens:
  boot (256 REU banks detected), `ver`, `ps`, `dir`, `copy`/`dir`/`del`, a line edited with
  DEL, `time`, `gortris` with its music thread listed by `ps` (`gortris.0`) and killed,
  `basic` with lines entered, listed and run.

**Problem.** The kernel programs the REU in 26 places, and most of them inline the whole
register setup: C64 address (2 B), REU address and bank (3 B), length (2 B), address
control, command. Counted from the source, each full setup is **44-53 B**. The existing
`reuSetup` ([reu.inc](../../src/kernel/reu.inc)) takes its arguments in `kArg` and
`kPtr`, which most of these sites must not clobber (they run inside other calls whose
arguments are in `kArg`), so they all inline it.

| site | file | full setup today | hot? |
|---|---|---:|---|
| `pcShadowChar` | char-shadow.inc | ~48 B | per printed char with the shadow on -- keep inline |
| `charAt` | char-shadow.inc | ~48 B | no |
| `csrSyncTail` | gfx.inc | ~49 B | no |
| `readRow` | gfx.inc | ~50 B | no |
| `initTCB_ptr` | init.inc | ~47 B | no (spawn) |
| `zeroSwitchShadow` | readstr-resume.inc | ~44 B | no (spawn) |
| `rdsProbe` | reu-fs.inc | ~41 B | no (boot) |
| `reuFillC64` (2 transfers) | reu.inc | ~51 + ~48 B | no |
| `reuFillReu` | reu.inc | ~53 B | no |
| `reuDirPageDma` | reu.inc | ~53 B | no |
| `getTaskName` | task-util.inc | ~49 B | no |
| `stackDma`, `kArgDma`, `zpDma`, `curRowDma`, `curOnDma` | scheduler.inc | 47-53 B each | **yes -- every switch; keep inline** |
| `reuDma8` | syscall.inc | 39-44 B | yes -- the glyph path; keep inline |

**What it gains, in concrete terms.** About **150-200 B of kernel** (estimate; measure per
site): ten non-hot sites at ~48 B each are ~480 B of setup. With the helper, a site keeps
only its dynamic stores (typically 2-3 values at ~6 B each) plus a 3 B `jsr` and its
constant fields as inline data (~3-5 B): ~20-25 B, saving ~25 B a site, minus ~35 B for
the helper. Cost: ~60-80 cycles more per transfer at those sites, none of which runs per
character or per switch.

**How to implement.**
1. `reuGo`: the caller first stores its **dynamic** fields straight into the REU registers
   (`$DF02-$DF08` hold what is written), then `jsr reuGo` followed by inline data: a mask
   byte saying which of `$DF02-$DF08` to fill, the constant bytes for those, then the
   command. `reuGo` pulls its return address, walks the data, writes the masked registers
   and `$DF0A` = 0, triggers, and returns past the data.
2. Convert one site at a time, rebuild, and keep the old code wherever the bytes do not
   shrink.
3. Leave every hot site inline (the table's "keep inline" rows).

**Traps.**
- The helper must not be used from interrupt context while task-context code is halfway
  through filling registers (the IRQ's own transfers would overwrite them): every caller
  either holds `sei` across its stores and the `jsr`, or is interrupt-context itself.
  Most sites already run under `sei`; check each.
- Inline data after a `jsr` must stay in the same `.pc` block as the call.

**Verify.** `verify-map`'s free total rises by the measured amount; per converted site:
char-shadow read-back (`kCharAt`), cursor sync across a screen switch, `ps` task names,
spawn into a reused slot (#229 shadow clear), a filesystem `dir`, boot.

**Done when** the converted sites behave as before and the bytes are back.

### K4. Consolidate the kernel layout

- [x] Implemented and tested.

**Done (2026-12-10).**
- The pool is `$5300-$C3FF`, **113 pages** (109 before). `scroll-slot.inc`, `sprInstall`
  (now `spr-install.inc`) and `pool-top.inc` fill the band tail after `scroll-region.inc`
  (`$EA4C-$ECD6`, 5 B left); `rasterCommit` (now `raster-commit.inc`), `font-help.inc`,
  `cursor-helpers.inc` and `slot-shadow.inc` fill the chain tail after `dphAbiCheck`
  (`$FAD7-$FC31`, 13 B left). `SID_POS_BLOCK` and `tickCount` are at `$4014-$401C`
  (`kernel-shared.inc` publishes both; `sid.asm` and `musedit` use the constant). The
  pool bitmap is 15 bytes, so the malloc tables and the data after them moved up one
  byte (`kernel-data.inc` and its asserts follow). `sprInstall`'s alias was not asserted;
  it is now. `TASK_ABI` is 2.
- **Kernel: 1,587 -> 562 B free, 32 pockets.** Pool budget: `basic` 108 of 113 (margin
  1 -> 5), `musedit` 103 (margin 6 -> 10).
- Tests: build, `verify-map` and every gate green; every `kernel-data.inc` and jump-table
  alias checked against `main.sym` (212); the py65 regression checks; a py65 differential
  of every relocated routine against the R6 kernel (67 checks: `clearSlotShadows`,
  `sprInstall` x4, `rasterCommit` x3, `fontDmaTo`, `fontGlyph`, `dlInstallCursor`,
  `scrollScreenSlot` x2, `scrollRegionDown`, top-down placement relative to the pool, the
  113-page bound). VICE, the same session on both kernels (every library, `fstest`, `ws`,
  `sprdemo` with focus changes and a `dir` scrolling behind it, `sidplay`, `gortris`,
  `grknoid`, `fpdemo`, `grview`, `musedit`, `basic`): identical apart from the pool
  addresses. **`musedit commodo` now plays**: on the 109-page pool `SPACE` could not load
  `sid.lib` beside it (the block stayed zero), on 113 pages the player's block advances and
  stops on `SPACE`.

**Problem.** Free space is **568 B in 34 pockets**: the nine largest hold 476 B, and the
other **25 pockets are 1-7 B each, 92 B in total**, too small for anything. The
fragmentation is mostly a byproduct of **55 `.pc` pins** that keep published addresses
fixed (~105 jump-table entries and 93 data labels in
[`src/tasks/kernel-data.inc`](../../src/tasks/kernel-data.inc)). Related things are
scattered:
- library **name strings** in five places: `libNameMouse` `$0FC0` (10 B), `sprite.lib`'s
  `$1839` (11 B), `libNameSid`/`Ipc`/`Fsread` in the `$FF7E` block (27 B), `libNameJoy`
  `$1C66` (8 B), and the rest in `lib.inc`;
- library **call entries** in four: the `$E000` table, `$FF7E` (4 sid/ipc entries),
  `$CDDE` (sprite), `$1C63` (joy).

**What it gains, in concrete terms.**
- *Level 1 (no published address moves):*
  - moving the three stray name blocks (48 B) into the `$1BC3` run turns crumbs into usable
    runs: `$0FC0-$0FCB` becomes **12 B**, `$1837-$1843` **13 B**, and with `nmiHandler`
    (63 B, reached only through the `$FFFA` vector) slid down over the freed 27 B, the top
    of memory gains **one 29 B run** (`$FFC9-$FFE5`, joining the 2 B at `$FFE4`). The
    `$1BC3` run drops from 160 B to 112 B. Total free unchanged; **6 crumbs become 3
    usable runs**.
  - after K1, its 643 B run is already one piece (K1 slides the band's tail).
  - all names in one block also lets `lib.inc`'s descriptor comments say where they are,
    instead of the "odd ones out" warnings it carries now.
- *Level 2 (a one-time repack):* if nothing outside this repo is built against the
  published addresses, every pin except the hardware ones (vectors, VIC sprite slots, the
  stack, `$0801` loader) can go. The free space would end up in **2-4 runs** (low RAM, the
  `$C800` band, the high band) instead of 34 pockets, and the next feature would not need a
  hunt for a hole. It changes every published address, so every task and the REU image are
  rebuilt (they are anyway) and R6 must be in first.

**How to implement.**
- *Level 1:* move the name strings (they are reached only through `libNameLo/Hi`, so only
  those tables change); let `nmiHandler` follow the freed space; update the `verify-map`
  pocket checks, `memory-map.md` and `kernel-fragmentation.md`.
- *Level 2:* define the target layout as a table first (region -> contents), then move one
  region per commit with the build and `verify-map` green after each; drop the
  corresponding asserts and pins; bump R6's interface version once at the end.

**Questions to answer before implementing.**
1. Is anything outside this repo built against the published addresses (an external
   program, old REU images, a C64 Ultimate copy kept apart)?
2. Level 1 only, or the repack?
3. For a repack: which addresses stay fixed regardless (`taskState $4050`, `osName $0AD0`,
   the jump table at `$E000`)?

**Decided 2026-12-10: the repack also grows the pool, by 4 pages, not by the 5 that
would fit.** The repack can turn the blocks between the loader and the pool (`$52DC-$56FF`)
into pool pages. The kernel space the open items still need sets how far to go:

| Item | Kernel bytes |
| --- | --- |
| V1 vertical-blank callback | ~60 |
| V2 raster splits (dispatch, init, `stackDma`, data; a line table ~80) | ~55-100 |
| R4 REU size check at boot | ~60 |
| R5 runtime checks (debug build; can also take the release build's free space) | ~150-200 |
| **Total** | **~325-420** |

- **4 pages** (pool `$5300-$C3FF`, 109 -> 113 pages): move `$52DC-$56FF` (1,007 B) into the
  band tail at `$EA4C` and the chain tail at `$FAD7`. Kernel free **1,587 -> ~563 B**, enough
  for every item above plus ~140 B of headroom for fixes.
- **5 pages** (pool `$5200`) would also move the loader's last 237 B (`dlCopyArgs` to the end)
  and leave **~307 B**, which is short of the items above.

**The pool and the kernel can trade pages later.** Each page is 256 B, and moving the
boundary costs one `POOL_BASE` change, the R6 interface bump and the `check-pool-budget`
run:

- once V1, V2, R4 and R5 are in, whatever kernel space is left (at least ~140 B, plus the
  36 B left below `$5300`) can be **reclaimed for the pool**: a 5th page needs the loader's
  tail moved (`$5200-$529A` plus the blocks at `$529E-$52DB`, ~215 B in all);
- if an item needs more kernel space than is left, a pool page can be given back the same
  way, as long as `basic` (108 pages) and `musedit` (103) still fit.

**Verify.** `verify-map`'s pocket list (the target counts above); the full build and
gates; a VICE boot and the regression checks (`check_*.py`); for a repack, every task run
once and the call inventories regenerated.

**Done when** the free space sits in a few named runs and `verify-map`'s pocket list fits
on one screen.

### R1. Input waits yield the CPU

- [x] Implemented and tested.

**Result.** `scanOrYield` (15 B, `src/kernel/readstr-resume.inc`) returns the next key,
or `$FF` after one `SYS_YIELD`; `rsLoop` and `waitKey` call it in place of their scan (same
3-byte `jsr`, so the `$E11A` band does not move).
- **Measured in VICE** (fresh boots, same steps): `run fpdemo`, display straight back to the
  idle shell, 4 s. Before: the shell ran in 47% of samples, `fpdemo` 53%, and `fpdemo` had
  drawn 228 framebuffer bytes. After: shell **7%**, `fpdemo` **90%**, **358 bytes** (+57%;
  `fpdemo` yields after every pixel, which caps it — a task that does not yield gets closer
  to 2×).
- **Verified:** py65 — with no key `scanOrYield` calls `syscall` with `A = SYS_YIELD`; with a
  key it returns it without yielding. VICE — typing and editing at the prompt unchanged;
  `grview` on a missing file waits in `kWaitKey` and exits on SPACE; `gfxdemo` quits on `q`.

**Problem.** `readString` ([keyboard.inc:482](../../src/kernel/keyboard.inc#L482)) waits for
a key by looping `jsr kScanKeyboard / cmp #$ff / beq rsLoop` (lines 496-503), and
`waitKey` ([keyboard.inc:356](../../src/kernel/keyboard.inc#L356)) does the same with
`scanKeyboard`. Neither yields. The shell waits at its prompt inside `kReadString`
([shell.inc:141](../../src/tasks/dynamic/shell.inc#L141)), so an idle, focused shell keeps
its full share of the CPU. With one background job (a BASIC program, `musedit` playing, a
long `copy`) the job gets about half the machine instead of nearly all of it. Six tasks
call `kWaitKey` too.

**What it solves.** Roughly doubles background throughput while a shell sits at its prompt.
The shell stays runnable, so each tick still pays for two switches (worker → shell, which
yields at once → worker), about 2,300 cycles. The complete fix is a blocking key wait that
makes the waiting task not runnable at all ([future-improvements.md](../future-improvements.md)
§4), which would also let item 4's fast path apply.

**How to implement.**
1. Add a helper in a free pocket (the core part 1 run is fine):
   ```asm
   // scanOrYield -- A = next key, or $FF after giving the CPU away once
   //  Clobbers A, X, Y (the syscall does).
   scanOrYield:
       jsr scanKeyboard
       cmp #$ff
       bne soyRts
       lda #SYS_YIELD
       jsr syscall
       lda #$ff
   soyRts:
       rts
   ```
2. In `rsLoop`, replace `jsr kScanKeyboard` with `jsr scanOrYield`. In `waitKey`, replace
   `jsr scanKeyboard` with `jsr scanOrYield`. Both are 3-byte calls, so the pinned `$E11A`
   band does not change size.
3. Check that nothing in `rsLoop` keeps a value in X or Y across that call: the loop
   reloads Y (`ldy curTask`) at its top, and the maximum length lives in `readStrMax`.
   `kWaitKey` already documents A, X and Y as clobbered.
4. Audit tasks that poll `kReadKey`/`kScanKeyboard` in their own loops without yielding
   (`grep -n "jsr kReadKey\|jsr kScanKeyboard" src/tasks`) and add a yield where the loop
   only waits. Games that animate between reads must not yield on every empty read; they
   pace themselves already.

**Traps.** The per-task `readStr` save in `switchTask` is what makes yielding mid-line safe;
item 2 changes how that state is saved, so re-test R1 after item 2. A yield returns with
`A = 0`; the helper reloads `$FF`.

**Verify.** On screen 2 run a timed BASIC loop (`T=TI:FOR I=1 TO 3000:NEXT:PRINT TI-T`),
switch to the shell on screen 1 while it runs, and compare before and after (expect about
half the time). Typing, editing keys and the cursor blink at the prompt must be unchanged.

**Done when** a background task runs about twice as fast while a shell waits at its prompt.

### R2. `BRK` kills the faulting task

- [x] Implemented and tested.

**Result.** `irqHandler` tests the pushed B flag (`tsx / lda $0104,x / and #$10`,
~10 cycles per interrupt); `irqBrk` records `crashPcLo/Hi` (the `BRK`'s address) and
`crashSlot` (`$400F-$4011`, published in `kernel-data.inc`, `$FF` = none, reset at boot), then
`ldx curTask / jmp sysKill` — `sysKill` handles a self-kill (`jmp reschedule`) and frees the
surface, threads, pages and semaphores, so no kill request through the shell was needed.
The shell's `shCrashReport` prints `task N crashed at $XXXX` after each command (never into a
half-typed line); the shell stays 17 pages (12 B spare). Kernel free space 729 → **672 B**.
- **Verified:** py65 — a `BRK` frame in slots 1 and 2 records the right slot and address and
  reaches `sysKill` with `X = curTask`; a timer interrupt still reaches `switchTask` and leaves
  `crashSlot` alone. VICE — `spirog` and `sidplay` running, `spirog`'s code overwritten with
  `$00` through the monitor: `spirog` killed at once (slot 2 dead, `crashPc $6BC2`, inside its
  code), the tune kept exact time (+60 jiffies a second), `ver` was followed by
  `task 2 crashed at $6bc2`, and `ps` no longer listed it.

**Problem.** Already described in [future-improvements.md](../future-improvements.md) §6.
`irqHandler` ([irq.inc:15](../../src/kernel/irq.inc#L15)) never tests the B flag, so a task
that runs into zeroed memory (`$00` is `BRK`) is resumed past each `BRK` and keeps running
wild, corrupting whatever it writes.

**What it solves.** A crashed task dies cleanly (slot, surfaces, pages and child threads
reclaimed by the normal teardown) and the user is told where it crashed. It also gives
assembly tasks an assert/panic instruction.

**How to implement.**
1. At the top of `irqHandler`, after `cld` and the three pushes:
   ```asm
       tsx
       lda $0104,x             // the pushed status register (Y, X, A are $0101-$0103)
       and #$10                // B: set only by BRK (and PHP)
       bne irqBrk
   ```
   (~10 cycles per interrupt.)
2. `irqBrk`: store `curTask` in a new kernel byte `crashSlot` and the stacked PC minus 2
   (`$0105,x`/`$0106,x`) in `crashPc`, then end the task through the existing exit teardown.
   **Confirm first** that `sysExit` can be entered from the IRQ path: it ends in `jmp
   reschedule`, which abandons the current stack, but check it reads nothing the syscall
   dispatcher sets up. If it does, set a kill request instead and let the shell perform it
   (as in R3). Never fall through to the timer path: a task that `BRK`s in a loop would
   double the tick rate.
3. The shell, in its prompt loop, checks `crashSlot` (published through `kernel-data.inc`):
   if it is not `$FF`, print `task N crashed at $xxxx` and reset it to `$FF`.

**Space.** ~40 B kernel in the 43 B core part 1 run, 3 B of data, ~30 B of shell code (pool;
the shell has 162 B of slack in its last page, and is not `basic` or `musedit`).

**Traps.** A `BRK` inside kernel code (a kernel bug) also kills the current task, which is
the best available outcome. The register dump is the only clue whether a `BRK` was meant or
was executed data.

**Verify.** A test command that executes `brk`; a task that jumps into zeroed memory. The
shell reports both, `ps` no longer lists them, `pool` shows their pages freed, and a
running `musedit` on another screen is unaffected.

**Done when** both tests end only the faulting task and print where it died.

### R3. RUN/STOP+RESTORE breaks the focused task

- [x] Implemented and tested, including the real keypress in VICE (tested by hand).

**Result.** Built differently from the sketch below, so it needs no shell:
- `nmiHandler` (63 B, in the `$FF7E` band beside the vectors) reads RUN/STOP off the matrix
  (column 7, row 7) and puts `$DC00` back; with it held it records the display owner in
  `breakReq` (`$4012`), unless that is a shell (parent = the boot slot); and when the
  interrupted code is in the task pool with I set, it clears I in the saved status so the
  task can be preempted. Kernel code is never changed that way. RESTORE alone does nothing.
- The **timer tick** (27 B at `irqSleepDone`) kills `breakReq`'s task through `sysKill` on a
  tick when it is the task running, and drops a request whose task has died. Doing the kill
  in the kernel means it also works when no shell is resident (`basic` running alone).
- No message is printed: the user pressed the keys, and the display returns to a shell.
- Space: 92 B of kernel (63 + 27 + 1 data + the boot reset), 1 B back from `nmiNull`. Free
  total 672 → **579 B**; 251 asserts.
- **Verified under py65:** RESTORE alone records nothing; RUN/STOP+RESTORE records the
  display owner, clears I only for a pool PC, never targets a shell or an empty display,
  and puts `$DC00` back; the tick kills the target only when it is running, keeps a pending
  request otherwise, and drops one whose task is dead.
- **Verified in VICE** (doing what the handler does, since the keys cannot be pressed from
  the monitor): A — `spirog` overwritten with a NOP loop kept spinning while the tune
  played; with `breakReq` set it was killed on its next turn, the display returned to the
  shell and the tune kept time. B — `spirog` overwritten with `SEI` + a tight loop froze the
  whole machine (the tune moved 0 jiffies); with `breakReq` set and I cleared in the CPU
  status (what the handler's RTI produces), it was killed and the tune resumed at full speed.
- **Verified by hand in VICE:** RUN/STOP+RESTORE (**Esc** + **Page Up**) on a running task
  works as described — the keypress path the monitor could not drive.

**Problem.** The NMI vector points at `nmiNull` (an `RTI`, set in
[init.inc:30-33](../../src/kernel/init.inc#L30)), so RESTORE does nothing. The NMI is the only
interrupt a task cannot disable, so it is the only way out of a task that has done `sei` and
hung, or that simply ignores input. Today the only remedy is a reset.

**What it solves.** A standard C64 escape hatch: hold RUN/STOP, press RESTORE, and the task
that owns the display is killed and the shell takes over.

**How to implement.**
1. `nmiHandler` (replaces `nmiNull`): save A/X, save `$DC00`, write `$7F` (column 7) and
   read `$DC01`; bit 7 = 0 means RUN/STOP is held. Restore `$DC00`. Without RUN/STOP,
   return (RESTORE alone stays harmless).
2. With RUN/STOP: set `breakReq = kbFocus` (a new byte, published to tasks). If the stacked
   status has I set **and** the stacked PC is in the task pool (`$5700-$C3FF`), clear I in
   the stacked status, so the hung task becomes preemptible after the `RTI`. Never do that
   for a PC in kernel code: clearing I there would break a kernel critical section.
3. The shell's prompt loop (which runs again because the hung task is now preemptible, and
   yields per R1) sees `breakReq`, kills that slot with `SYS_KILL` (the same path as
   `kill`, which cascades to threads), prints `break`, and resets `breakReq`. If the
   focused task is a shell, ignore the request.

**Space.** ~45 B kernel (core part 1 run), 1 B data, ~25 B shell.

**Traps.** The NMI can land anywhere, including inside `kbPoll`'s scan, so it must restore
`$DC00`. RESTORE bounces; the request is idempotent. A hang with interrupts disabled inside
kernel code cannot be broken this way; document that.

**Verify.** A test task that does `sei` and loops; one that loops without `sei`; RESTORE
alone; RUN/STOP+RESTORE with the shell focused. Only the two test tasks are killed.

**Done when** both hung test tasks can be broken without a reset.

### R4. Refuse to boot on an REU smaller than 16 MB

- [ ] Implemented and tested.

**Problem.** The size probe is skipped ([init.inc:198-202](../../src/kernel/init.inc#L198):
"16MB REU default is correct, and the probe … can corrupt REU data on warm reboot"). The
kernel uses banks up to 250 (per-task workspace in 248-249, IPC frames in 250) and the
filesystem spans the rest. On a smaller REU (a real 1750/1764, or VICE without
`-reusize 16384`) those addresses wrap onto low banks and silently overwrite task stacks and
files.

**What it solves.** A clear "needs a 16 MB REU" message instead of silent corruption.

**How to implement** (non-destructive, in the `reuFound` path before `reuFsInitBoot`):
1. For bank `b = 255` down to `0`: DMA one byte from REU `b:$FFF0` into `scratchBuf + b`
   (`$C400`, free at boot) to save it.
2. For `b = 255` down to `0`: write the value `b` to `b:$FFF0`.
3. Read back `255:$FFF0`. On a 16 MB REU it holds 255. On an REU with N banks, every bank
   number aliases to `b mod N`, and the last write to each physical bank was its lowest
   alias, so the byte read is `255 mod N`, which is not 255.
4. Restore: for `b = 255` down to `0`, write `scratchBuf + b` back. Going downward makes the
   last write to each physical bank the one that belongs to it, so a small REU's real
   contents are restored too.
5. If the check failed, print "needs a 16 MB REU" and halt, like `noReu`.

**Space.** ~60 B in `init` (core part 1 run). Boot time: 768 one-byte DMAs, a few ms.

**Verify.** VICE with `-reusize 16384` boots as before (files and a warm reboot intact).
With `-reusize 512` and `2048` it stops with the message.

**Done when** smaller REUs are refused and a 16 MB REU's contents survive boots and warm
reboots byte for byte (`reufs.py ls` before and after).

### J2. Joystick input in its own `joy.lib`

- [x] Implemented and tested, including a held stick in VICE (a keyset on port 2, tested by
  hand: VICE 3.8's monitor `JOYPORT SET` does not reach the CIA, so no script can press it).

**Result.**
- `joy.lib` is lib 10, lazy, 99 B of code (1 pool page), call index 42. `JOY_READ` with X =
  port returns the five bits active-high, with Z/N following A (the restored `plp` would
  otherwise hand back the caller's flags, and the games `beq` on the result); 0 with C = 0
  for a task that is not `kbFocus`; C = 1 for a bad port or opcode. X and Y are kept.
- `kJoyCall` (`jsr libLazy`) and the name string are pinned together at `$1C63-$1C6D`, against
  `sysExit`, so the entry's address does not depend on libstubs' tail; `libStubsEnd` is now
  asserted `<= $1C63`. Free total 579 → **568 B** (the 171 B run is 160 B); 253 asserts.
- `gortris` and `grknoid` call it (port 2) and lost their own readers; the games go to **51**
  and **47** pages. `basic` 108 and `musedit` 103 are unchanged.
- **Verified under py65** (`joyExec` with a simulated CIA): both ports, a key held in column 0
  not read as a port-1 direction, `$DC00`/`$DC02` restored, X/Y kept, Z from the result, the
  caller's I kept, the focus gate, the bad port and bad opcode.
- **Verified in VICE:** `gortris` loads the library on its first frame (`kJoyCall` becomes a
  `jmp`, ref 1); the focused read runs every frame and an idle port reads 0; with the game
  on a background screen the read stops (a seeded result byte is left alone) and resumes
  when it comes back; quitting frees it (ref 0, the entry back to `jsr libLazy`). `grknoid`
  the same, and its keyboard paddle and `q` still work. By hand, with a keyset on port 2:
  RIGHT reads `$08` and runs the paddle 45 → 227, LEFT reads `$04` and runs it back to 32,
  FIRE serves.
- Docs: `docs/lib-joy.md`, the library tables and counts, the programmers' guide's joystick
  section (now a `kJoyCall` call), and the call inventories regenerated.

**Problem.** There is no kernel or library call for the joystick. `gortris` and `grknoid`
each carry their own port-2 reader ([gortris.inc:526](../../src/tasks/dynamic/gortris.inc#L526),
`gtReadJoy`, marked UNTESTED; `grknoid.inc` ~line 700). Neither checks that it owns the
display, so a game running in the background still reacts to the stick. Port 1 is not read
at all.

**What it solves.** One tested reader for both ports, in a library of its own that a task
declares only when it uses the stick, and that returns nothing to a task that does not own
the display. Keeping it out of `mouse.lib` means `musedit` (which loads `mouse.lib`) never
carries joystick code, and joystick features (autofire, a second button, paddles, port
detection) can grow without touching the mouse path.

**Depends on L1** (done): a library call needs a call slot, and L1 raised the ceiling from
42 to 84.

**How to implement.**
1. **The library**, `src/libs/joy.asm` (header copied from `mouse.asm`) with one entry,
   `joyExec`, dispatching on the opcode in A, and `src/libs/joy.inc` for the opcodes:
   - `JOY_READ = $00`. Input: X = port (1 or 2). Output: A = active-high bits (bit 0 up,
     1 down, 2 left, 3 right, 4 fire), C = 0; A = 0 if `curTask != kbFocus` (the display
     owner alone reads the stick); C = 1 for a bad port. Reserve later opcodes.
   - Port 2: inside `php/sei`, save `$DC02`, set it to 0 (inputs), read `$DC00`, restore
     `$DC02` (the method `gtReadJoy` documents: the kernel's keyboard scan drives `$DC00`,
     so a plain read returns the last column, not the stick). Port 1: inside `php/sei`, save
     `$DC00`, write `$FF` (no keyboard column driven), read `$DC01`, restore `$DC00`.
     Invert and mask to 5 bits.
   - `.assert` that it fits 1 page.
2. **Register it** ([dynamic-libraries.md](../dynamic-libraries.md) §7, as simplified by L1):
   - `LIB_JOY = 10` and `LIB_COUNT = 11` in [task-header.inc](../../src/kernel/task-header.inc)
     (ids 0-9 are taken; `MAX_LIBS` is 16);
   - `libNameLo/Hi`, `libEager` (0: lazy -- a game reads the stick every frame, so the first
     read loads it), `libEntryCount` (1) and one `libJumpLo/Hi` row in `main.asm`;
   - the name string `"joy.lib"` in a free pocket;
   - one 3-byte jump entry `kJoyCall` (`jsr libLazy`) at a fixed address in a free pocket,
     asserted and named in [jumptable.inc](../../src/kernel/jumptable.inc) and
     `kernel-data.inc`;
   - the library in `tools/tasks.json`, then `tools/gen-task-asm.ps1`.
3. **The games**: `gortris` and `grknoid` declare `LIB_JOY`, call `kJoyCall` with `JOY_READ`
   (X = 2, the port they read today), and delete their own readers. Add them to `$LiveLazy`
   in `check-pool-budget.ps1` (`joy.lib`, 1 page).
4. **Docs**: a new `docs/lib-joy.md`, and the library lists in dynamic-libraries.md and
   limitations.md.

**Pool.** `gortris` and `grknoid` each hold 1 page of `joy.lib` (52 → 53 and 48 → 49, well
inside the pool). `basic` and `musedit` do not declare it and are unchanged at 108 and 103.

**Verify.** VICE with a joystick mapped to port 2, then port 1: both games respond; with the
game on a background screen, the stick does nothing. `pool` while a game runs shows
`joy (ref 1)`; the first stick read after a cold boot loads the library. `mtest` and
`grpaint` (`mouse.lib`) unchanged. `check-pool-budget.ps1`: `basic` 108, `musedit` 103.

**Done when** both games read the stick through `joy.lib` on a real or emulated stick, and
background games ignore it.

### R5. A build with runtime checks

- [ ] Implemented and tested.

**Problem.** Kernel invariants are checked only at assembly time. A stack about to wrap, a
corrupted kernel zero-page byte or a pool bitmap that disagrees with the residency tables is
found only when something later misbehaves.

**What it solves.** Faster diagnosis during development, at no cost to the release build.

**How to implement.**
1. Use a new symbol, **not** `DEBUG`: the VS64-generated build already passes `-define
   DEBUG`. For example `GORDON_CHECKS`, passed by a `-Checks` switch on
   `tools/build-kernel.ps1`.
2. Under `.if (GORDON_CHECKS)`:
   - in `switchTask`'s save half: if the saved SP is below `$20`, report the task through
     R2's crash path ("stack nearly full");
   - on each tick: `curTask < totalTasks <= MAX_TASKS`, and `kbFocus` is `$FF` or a live
     slot; otherwise halt with a code in the border colour;
   - after every `dynFree`: the pool bitmap matches the residency and library tables (the
     same comparison `vsf-pool-audit.py` makes from a snapshot).
3. `verify-map.ps1` runs the release build only; the checks build is for running, not for
   layout gating.

**Space.** The checks need ~150-200 B that the release kernel does not have. Do this after
L1 (which frees ~390 B), or put the checks code in the space the release build leaves free.

**Done when** a checks build boots, runs the usual session, and trips on a deliberately
broken invariant.

### R6. Interface version in task headers

- [x] Implemented and tested.

**Result.**
- `TASK_ABI = 1` and `HDR_ABI = 255` in `src/kernel/task-header.inc` (imported by both builds),
  with the rule for bumping it. A `HeaderTail(<binStart>)` macro pads the header page and
  writes `TASK_ABI` in byte 255; all 53 task and library wrappers use it.
- The task build re-emits every header from its fields (`gen-task-asm.ps1`) and used to
  zero-pad to 256, which dropped the byte: it now pads to 254 and copies byte 255.
- `dynParseHeader`'s first instruction is `jsr dphAbiCheck` (20 B in the code chain): a
  mismatch drops the parser's return address and returns to ITS caller with C=1, kArg = 14.
  Task loads, restores after eviction and library loads all go through it. **The loader block
  had no room** (`$4310-$529D`, then `warmSpriteReset` pinned at `$529E`; the plan's "9 B of
  headroom" was another block's), so the check is out of line, and the fixup-trailer error
  became a `jmp` to `dphBadMagic` instead of its own copy -- the block is 3 B smaller.
- The shell prints error 14 as `? built for another gordonOS`; a library from another build
  gives `could not load <name>`.
- `check-task-headers.py` now requires zero padding to byte 254 and `TASK_ABI` in byte 255
  (negative-tested: a cleared byte 255 and a stray padding byte both fail);
  `check-header-offsets.ps1` accepts exactly `HDR_ABI` at 255.
- **Costs:** kernel 1,604 -> 1,587 B free (35 pockets: the loader's new 3 B tail); **the shell
  grows 17 -> 18 pages** (its last page had 12 B spare; the message and dispatch are ~40 B).
  `basic` 108 and `musedit` 103 unchanged.
- **Verified under py65** (23 checks): five real headers (a command, the shell, two libraries,
  `basic`) parse as before; byte 255 = 0, 2 or 255 gives C=1, kArg = 14, back at the caller
  with the stack balanced; bad magic and a misplaced fixup table still give error 1. The
  regression checks pass.
- **Verified in VICE** (scratch image with a `pso.com` and a `time.lib` whose byte 255 is 0):
  `pso` -> `? built for another gordonOS`; `time` -> `could not load time.lib`; every other
  library and a spread of tasks load -- `ps`, `dir`, `copy`, `del`, `ipctest` (PASS), `fpdemo`
  (gfx + fp), `gortris` (sid + joy, its music thread in `ps`), `sprdemo` (sprite), `mtest`
  (mouse), `basic`.

**Problem.** Tasks call the kernel at fixed addresses and read published kernel variables
(`kernel-data.inc`). Binaries travel between builds through `reufs.py`, `reufs-gui.py` and
the binaries repo, but the header ([task-header.inc](../../src/kernel/task-header.inc)) has
no interface version, so a binary built against another kernel runs and fails in arbitrary
ways.

**What it solves.** A mismatched binary is refused at load with a message.

**How to implement.**
1. A `TASK_ABI` constant in `kernel-shared.inc` (start at 1). Bump it whenever a published
   address or a call's contract in `jumptable.inc` or `kernel-data.inc` changes.
2. Every task and library header puts `TASK_ABI` in the last byte of its 256-byte header
   page (offset 255, zero padding today): change each header's
   `.fill 256 - (* - xBinStart), 0` to stop one byte short and add `.byte TASK_ABI`
   (a shared macro keeps the ~50 headers in step).
3. `dynParseHeader` compares the staged header's byte 255 (`scratchBuf + 255`) with
   `TASK_ABI` and fails the load with a new error code; the shell prints "built for another
   GordonOS". `libLoad` goes through `dynParseHeader`, so libraries are covered too.
4. Update `tools/check-task-headers.py` (it requires zero padding) and
   [writing-relocatable-tasks.md](../writing-relocatable-tasks.md) §4 (the header table).

**Space.** ~8-10 B in the loader band, which has 9 B of headroom (`loader headroom` in
`verify-map.ps1`). If it does not fit, move a small routine out of the band first.

**Done when** a binary from an older build is refused with a message, and every in-tree
binary loads.

### V3. The sprite commit from the NMI

- [x] Implemented and tested.

**Problem.** `rasterCommit` (the sprite shadow to `$D000-$D02E`, the pointers, the collision
latch, `sprFrameCount`) runs from the raster IRQ at line 0, and every `sei` window holds that
IRQ off. Measured (V1, VICE at 100%): while a task prints and scrolls text, **~13% of frames
miss the commit's deadline** and 1-2% of raster interrupts are lost outright, so sprites stall
for a frame and `sprFrameCount` -- the clock every frame-paced task runs on (`gortris`,
`grknoid`, `godzi`, `granim`, `sprdemo`, ...) -- loses counts.

**What it solves.** The CIA #2 frame timer (V2 part 1) fires once per frame on a fixed line
that no `sei` delays, and with V2's chunked transfers (part 2) no transfer holds it past the
invisible lines. Committing the sprites and counting frames there makes both exact under any
text output.

**How to implement (sketch).**
1. Call the commit from `frameService` (nmi.inc) instead of the raster branch, in the invisible
   lines (PAL 300, NTSC 13: before the first line a sprite can show), and count `sprFrameCount`
   there. The deadline test becomes the timer's on-time test.
2. **The shadow must never be committed half-written.** `sprite.lib`'s setters write
   multi-byte state (a position's low byte and its X high flag, a sheet record) under `sei`,
   and `sprInstall` moves the whole live state in two transfers. An NMI ignores `sei`, so it
   could publish a torn position for one frame. Either a busy byte the setters and
   `sprInstall` raise around their writes (the NMI skips the commit while it is set, and the
   next frame commits), or a staging copy the setters fill and the commit swaps in. The busy
   byte is a few bytes per writer; count the writers first (`sprite.lib`'s setters,
   `sprInstall`, `warmSpriteReset`, `clearSlotSprite`).
3. With nothing left in it, the raster interrupt can be switched off (`$D01A` = 0), leaving the
   CIA #1 tick as the only IRQ source and removing its test from every tick.
4. The commit is ~560 cycles at most; with the colour apply it must still finish inside the
   invisible lines (~1,700 cycles on PAL after the on-time test).

**Questions.** Busy byte or staging copy? Keep the raster IRQ as a fallback, or switch it off?

**Verify.** py65: the commit from the NMI publishes the shadow, skips while the busy byte is
set, and counts frames; VICE: the late-frame measurement (sprites and `sprFrameCount`) while
BASIC prints and scrolls -- 0 missed commits -- and the games and `sprdemo` unchanged to watch.

**Done (2026-12-11).** Decided: a busy byte (only one setter needed it), and the raster
interrupt switched off.
- `frameService` (nmi.inc) counts `frameCount` first, every frame, late or not; then, on time,
  the colours, `spriteCommit` (`sprite-commit.inc`, renamed from `rasterCommit`, 105 B at
  `$FAC8`), then `frameScroll`. The border covers sprites until line 51, so the commit only has
  to finish before the picture; the colours stay first because the border itself shows.
- Torn state: of the writers counted, only `kSpritePos` writes several published bytes. It
  raises `sprBusy` (`$CFFD`, published for `sprite.lib`) around its three stores and the
  commit skips that frame. `sprInstall` clears `sprPubMask` while it swaps the live state, so
  such a frame publishes no sprites (the display switch is blanked anyway). `kSpriteReg`,
  `warmSpriteReset` and `clearSlotSprite` write single bytes.
- The collision latch moved to the hardware: `kSpriteCollide` reads `$D01E`/`$D01F` directly
  (they collect until read and clear on reading), and `sprInstall` reads them away at a
  hand-over. That removed the commit's read-modify-write of two kernel bytes, which an NMI
  could have raced with `kSpriteCollide`'s clear.
- `$D01A = 0`: `irqHandler` has no VIC branch, and the CIA #1 tick is its only source.
  `frameCount` stays pinned at `$CFFF`; `$CFFE` is free.
- `frameCount` now changes at the fire line (PAL 300, NTSC 13), below the picture.
  `ticker` and `pan`'s beam chase treat PAL lines 300-311 as the coming frame's lead-in.
- **Found with it: the beam's line must be read as one value.** The demos read `$D011` bit 7
  and then `$D012`; a wrap from line 311 to 0 between the two reads gives line 256. With the
  lead-in test that read as "below the picture", so a copy could start before the beam had
  drawn the rows it replaced: visible tearing at the top of `ticker` with `pan v` running
  behind it (5-7 of ~27 steps late), and none with each read consistent (`tkBeam`/`pnBeam`:
  `$D012`, `$D011`, `$D012` again, repeat if it moved). kernel.md's *Frame state* states the
  rule for any task that reads the line.
- **Measured** (VICE at 200%, a counting build: `inc` at the publish): `sprdemo` displayed
  with BASIC printing and scrolling non-stop behind it -- the raster-IRQ build missed **31 of
  1,037** commits (3.0%; its `frameCount` also lost the frames whose interrupt was dropped),
  the NMI build **0 of 1,040**. Alone, both 0.
- Kernel free 253 -> 295 B, 30 pockets (the IRQ branch 13, init's raster set-up 5, the
  commit's collision part and deadline 24, `kSpriteCollide` 8; the NMI +6, `sprInstall` +3).
  The hook's worst-case budget is now ~300 cycles: the commit runs before it. `TASK_ABI` 8
  (`sprBusy` is new in `kernel-data.inc`).
- Tests: `tests/py65/frame_service.py` (frameCount on time and late, the commit publishing,
  skipped late and while `sprBusy` is set, no VIC branch in `irqHandler`), `sprite_slots.py`,
  the py65 suite; VICE: `frame-hook.py`, `fine-scroll.py` (the demos on the new frame
  boundary), the measurement above.

### S3. Twenty task slots instead of twenty-four

- [x] Implemented and tested.

**Problem.** Every per-task array is `MAX_TASKS` bytes long and there are **38** of them,
so the block at `$4050` is 912 B at 24 slots. Four slots that no session has ever used cost
**152 B**, and the kernel was down to 101 B free in 26 pockets — none bigger than 17 B,
none able to hold a routine.

**What it solves.** **160 B** (measured: the free total goes 101 B in 26 pockets to 261 B in
32). The bulk of it lands as **one contiguous run**, `$429C-$4303` (104 B): the per-task
arrays end just before `cmdArgsBuf`, so shrinking them opens a single block there, the largest
pocket in the kernel and the only one that could hold code. The rest is smaller: 8 B at
`$4048-$404F` where `savedSP` and `taskKeyWait` no longer fill the gap up to `taskState`
(`$4050`, published, does not move), 8 B in the task lookup tables' run, 8 B above the
fine-scroll tables, 8 B after the static data block, 8 B in the `$CC` band, and the pocket
below `kLibHold` grows from 8 B to 16 B.

**The one place the space does NOT come back.** Eight of the per-task arrays
(`screenLockKPtrLo/Hi/KArg`, `taskKPtrLo/Hi`, `taskSrcPtrLo/Hi`, `taskSleepTicks`) live in
the `$E11A` band, whose published addresses `keyrpt` pokes and `kernel-data.inc` names. Their
total is therefore ABI: `kernel-vars.inc` pads the 32 B they no longer use with
`taskSleepPad` (`.fill KVAR_TASK_ARRAYS * (KVAR_SLOT_ALLOWANCE - MAX_TASKS)`), so the band
stands still and 32 B of the theoretical 152 B is spent on that stability instead.

**Why 20 and not 16.** 16 would free 304 B *and* drop the per-task REU workspace under one
bank (16 × 4 KB = 64 KB = bank 248 alone), which is what could give the filesystem a bank
back. 20 frees **no REU at all**: the FS data region is pinned to end at `$F7FFFF` with banks
248-249 reserved for the workspace, and 20 × 4 KB still needs both. So this is a RAM item
only; the REU regions shrink (kArg shadows 384 → 320 B, thread names 384 → 320 B, sprite
blocks 3072 → 2560 B, ZP shadows 5760 → 4800 B, stack pages and workspaces 4 slots each) and
the space simply goes unused. 16 stays on the table as a later step if a bank is ever worth
more than four slots.

**What it costs.** Four concurrent task slots. Nothing else measured: every bound is
`cpx #MAX_TASKS`, every array is `.fill MAX_TASKS`, and the REU strides are asserted `<=` a
limit rather than pinned.

**What changes.**
1. `MAX_TASKS` 24 → 20 in `kernel-shared.inc`; the 38 arrays and every bound follow.
2. **The one hardcoded stride, removed rather than retuned.** `gxSetGfxColor` (`gfx.asm`)
   computed its selector's byte as `taskGfxBorder + selector*24 + curTask` with a shift chain
   that had 24 baked into the instruction sequence (`asl` x3, `asl`, `adc`), so a slot-count
   change would have gone wrong silently. It now adds `MAX_TASKS` once per selector
   (`ldy gfxCol` / `adc #MAX_TASKS` / `dey` / `bne`), one byte shorter than the chain and
   derived; a new `main.asm` assert ties the code to the data by requiring
   `taskGfxBg0 - taskGfxBorder == MAX_TASKS`. The four published addresses move to
   `$420D/$4221/$4235/$4249` and are asserted there. Every other reader indexes the labels
   (`,x`), so it is stride-agnostic.
3. `cmdArgsBuf` moves down to `$4276` and its assert with it; the 104 B it leaves above
   (`$429C-$4303`) is this item's payoff.
4. The `$4020` block: `taskKeyWait` now ends at `$4048` and the 8 B below it are free; the
   assert says so, and `verify-map` gains a check for the gap.
5. An assert that `MAX_TASKS * 128` — `warmSpriteReset`'s fill length, written as
   `#>MAX_TASKS*128` — is a whole number of pages. 20 × 128 = 2560 is;
   an odd `MAX_TASKS` would silently truncate the fill.
6. Docs: memory-map (per-task rows, REU rows, free runs), kernel.md and architecture.md (the
   slot count), limitations.md, programmers-guide.md's resources table,
   kernel-fragmentation.md's block list, and the plan's own free-space figures.
7. Tests: the py65 scripts and `tests/vice/vicetest.py` derived the slot count instead of
   restating it — a new `slots(sym)` in `tools/py65kernel.py` (and a `slots`
   property in `vicetest.py`) reads `totalTasks - taskState`, so the table's own extent is
   the authority; `workspace_bank`'s `(0, 1, 15, 16, 23)` became `(0, 1, 15, 16, last)`.

**Verified so far.** Build green (298 asserts), `verify-map` green (261 B in 32 pockets, the
largest run `$429C-$4303`), `build-tasks` green with the pool budget unchanged (`basic` 109),
the whole py65 suite, `measure-cycles` 22 ceilings 0 over, and every `gates` step.

**VICE.** The whole scripted suite ran against a fresh image on this build: `frame-hook`,
`raster-split`, `fine-scroll`, `shell-compact` and `shell-history` all report *all correct*,
and the log sessions (`session`, `shell`, `shell-nofile`, `basic`, `musedit`, `shot`) ran to
the end with every `--` probe reading True. Every task-state probe printed 20 entries, a
spawn into the high slots (from `sprdemo`, `grtris`, `basic`) works, and `sprdemo`'s eight
balls render from the per-slot sprite blocks.

**Done when** 20 is the count everywhere it is published, the freed space shows as the
104 B run plus the smaller pockets in `verify-map`, and nothing reads or writes past slot 19.

### S2. Sprite multiplexing in `sprite.lib`, on raster splits

- [x] Implemented and tested.

**Decided (2026-12-11):** implement next; the multiplexer goes in `sprite.lib`, so any task
gets it through the library rather than writing its own.

**Problem.** The VIC has 8 hardware sprites, and the kernel publishes exactly 8 (the
shadow, committed once per frame). A game with more moving objects (enemies, bullets)
has no way to show them.

**The idea.** The VIC draws each sprite from wherever its registers say when the beam
reaches it. Once a sprite's last line (Y + 21) has been drawn, its registers are free to
use again lower down. V2's raster splits run code at chosen lines, so the hardware sprites
can be moved down the screen behind the beam: more "virtual" sprites than 8.

**How it works.**
1. **Every frame, in task context** (the library, not the NMI): sort the virtual sprites
   by Y. The top 8 go into the shadow as now, so the kernel's sprite commit publishes them
   at the top of the frame. The rest become a schedule: at line L, hardware sprite n
   becomes virtual sprite k (X, Y, colour, pointer).
2. **The frame call** of the frame hook (X = 0) asks for the schedule's first split.
3. **At each split** the hook writes the reused sprites' registers -- `$D000-$D00F` X/Y,
   `$D010`'s X high bits (read-modify-write: the commit assembles `$D010` from the
   per-sprite flags), `$D027-$D02E` colours and the pointers `$07F8-$07FF` -- and asks for
   the next line. One split can move several sprites.
4. **Below the picture** the kernel's commit puts the shadow back for the next frame's
   top, so the multiplexer's frame reset is free.

**The limits** (from V2's measurements).
- **Spacing.** A hardware sprite can be reused only once its previous use has been drawn
  (21 lines), plus a margin for a split's one-line jitter; and splits are on time only 8
  lines apart, so reuses are grouped into splits at least 8 lines apart, each moving every
  sprite that has come free.
- **At most 8 sprites on one raster line** -- the VIC's own limit.
- **Time.** Each split costs the NMI ~250 cycles plus ~30-40 per sprite moved. A reused
  sprite's registers must be written before the beam reaches its new Y; for registers
  still visible above the split line (the colour or pointer of a sprite still being
  drawn), the split must sit between the old use's last line and the new use's first.
- **Art.** The 8 slots at `$0200-$03FF` are the only sprite memory: virtual sprites share
  those 8 frames (24 sprites on 8 images -- fine for enemies and bullets of a few kinds).
- **Collisions.** `$D01E`/`$D01F` latch per hardware sprite, so a collision on a reused
  sprite does not say which use it was: the library reads the latches at each split and
  attributes them, or games test overlaps in software.

**What changes.**
- **The hook contract** (kernel.md, *Frame state*): it says a hook must not write sprite
  registers because the commit rewrites them. For multiplexing that is the point -- the
  commit restores the frame's top -- so the rule becomes: a hook may write sprite registers
  after the frame call; the commit restores the shadow's values for the next frame.
- **`sprite.lib`** gains the virtual-sprite calls (set a virtual sprite's position,
  colour and frame; enable; the multiplexer's per-frame sort and schedule) and supplies
  the frame hook. The library must stay loaded while its hook is registered: the hook
  address points into it, so the task holds the library (`kLibHold`) for as long as it
  multiplexes, and the hook is taken out before the library can go.
- **No kernel code** is expected (the kernel has 261 B free): the splits, the commit and
  the per-task hook are all in place.
- **A demo task:** e.g. 24 bouncing balls in three bands of 8, each band reusing the 8
  hardware sprites; then measure how many hold up under load (the split test's BASIC
  printing case).

**Questions to answer before implementing.**
1. The call interface: new `sprite.lib` entries, or the existing calls with sprite numbers
   8 and up meaning virtual sprites?
2. How many virtual sprites (a fixed table: 16, 24, 32)?
3. Sorting every frame (an insertion sort on nearly-sorted Y is cheap) or a fixed band
   layout the game chooses?
4. Collisions: per-split latch reads in the hook, or software overlap tests in the library?
5. A task that also wants its own frame hook (fine scroll, splits): does the library chain
   to it, or is it one or the other?

**Verify.** py65: the schedule builder (sort, grouping into splits 8+ lines apart, the
8-per-line limit). VICE: the demo's sprites at their virtual positions (screenshots), no
tearing or flicker at the reuse lines, with BASIC printing behind; `sprdemo` and the games
unchanged.

#### S2 state at the end of the 2026-12-11 session

The multiplexer is **built and in the tree, uncommitted**. The demo draws its virtual
sprites from 8 hardware slots, but it is **not** clean: it still flickers, and some
virtual sprites appear as garbage, so the "no flicker / 15-16 of 16" claim this section
made earlier is wrong. That, not the font, is what blocks sign-off now. The missing `e`
glyph was a kernel font bug and is **fixed** (see *Resolved* below). The S2 box is
deliberately **not ticked**.

**Decisions taken (all confirmed with the user, superseding the questions above).**

1. Separate new calls `kSpriteVPos/Look/Hide/Update/Off` -- not sprite numbers 8+.
2. 16 virtual sprites in the shipped demo (the library supports 32: `SPRM_VCOUNT`); the
   demo was cut to 16 because "I just want to see multiplexing work first".
3. Sorted schedule, not fixed bands: an insertion sort by Y plus a greedy slot first-fit.
   Fixed `byY` bands were rejected on paper: a slot can only be reused once the previous
   use has finished drawing, and adjacent bands can be 1 line apart, so no split line
   exists between them.
4. **No collision support** in the multiplexer (the user deferred it). `kSpriteCollide`
   still reports the raw `$D01E`/`$D01F` masks and cannot attribute them to a virtual
   sprite.
5. The library **chains** to the task's own frame hook (`sprVChain`).
6. A separate **`sprmult.lib`** (lib id 12) rather than adding to `sprite.lib`, so a task
   that never multiplexes pays nothing for it. The demo (`sprmult`, 7 chars, the maximum
   for a task name) reuses `sprdemo`'s `ball.spr` art.

**Library id 12 is EAGER, and that is not a preference.** A library's code is relocatable
and `dlLibCore` gives it the highest fit at load time, so a *lazy* library can be released
and reloaded at a **different address** -- which would strand the **absolute hook address**
the task registers in `taskHookLo/Hi` and the NMI jumps to. Eager is loaded once at spawn,
nothing reloads it elsewhere, and a release puts the five entries back to `jmp libTrap`.
This was got wrong twice in this session (first `jmp libTrap` declared lazy, then lazy with
`jsr libLazy`); `docs/lib-sprmult.md` records the reasoning.

**What landed (all building; nothing committed).**

| File | What it is |
|---|---|
| `src/kernel/task-header.inc` | `LIB_SPRMULT = 12` (5 entries, eager), `LIB_COUNT = 13` |
| `src/main.asm` | `$429C` block: five `jmp libTrap` stubs + `libNameSprmult`; descriptor rows; `LIB_CALLS_USED = 54`; five `libJumpLo/Hi` rows at 49-53; assert `sprmultEntriesEnd <= $4304` |
| `src/kernel/jumptable.inc` | `kSpriteVPos/Look/Hide/Update/Off = $429C/$429F/$42A2/$42A5/$42A8` |
| `src/libs/sprmult.asm` | the multiplexer, 2041 B file / code size 1355 = **6 pages** |
| `src/tasks/dynamic/sprmult.asm` + `sprmult.inc` | the demo: code 1180 = **5 pages**, + 1 sprite page + 6 lib pages = **12 pool pages** |
| `tools/tasks.json` | `sprmultlib` (library) and `sprmult` (task) -- 58 entries |
| `tests/py65/sprmult_lib.py` | schedule/publish model test, loads the lib at `$5000`, stubs `sprInstall` with `rts` -- **0 fails** |
| `tests/vice/shot.py` | a `sprmult` scene |
| `docs/lib-sprmult.md` | the five calls, the model, the eager rationale, the chain rules, costs |

**How the shipped implementation works (this is the part a new session must not
re-derive).**

- **Model**: per-sprite arrays `sprVXLo/XHi/VY/VCol/VSlot/VOn` (16 entries).
- **`sprVBuild`** (task context, interrupts off): collect enabled sprites with `y >=
  SPRM_YMIN`; insertion sort by y into `sprVOrder`; then a greedy that walks the sorted
  list and, for each sprite, takes the **first slot whose previous use is finished before
  the band's split line**: `sprVReady[slot] + SPRM_MARGIN <= band line`, where
  `sprVReady` holds `y + SPRM_SPR_H` (the line the slot's sprite stops being drawn on).
  If no slot qualifies it opens a **new band** at `line = y - SPRM_LEAD` and retries
  against that line; if that also fails it drops the sprite for the frame (and rolls the
  empty band back).
- **Band 0 goes into the shadow** (`sprVShadow`, task context): X lo, Y, ninth-x flag and
  colour for its members, staged in `sprVSh*` and copied into `sprShadow` under
  `inc sprBusy`/`dec sprBusy`, with the band's enable mask as the last store. The kernel's
  commit publishes the shadow at line 0, which is why the top of the screen is reachable at
  all -- a split cannot be served before the frame service ends (measured at line ~47).
  The commit's `$07F8-$07FF` bytes come from the fixed `sprPtrBytes`, so band 0 shows the
  image loaded in each hardware slot's own block.
- **The hook** (`sprVHookCode`, NMI): checks `sprVOwner == kbFocus`; at event 0 it takes
  the pending plan (`sprVSwap`) and seeds `sprVMsk` from `sprVShMsk`; at event *k* it
  publishes **band k**; then asks for the split of band *k+1* (`splitLineLo`/`Hi`).
- **`sprVPublish`** writes colours/pointers indexed by slot, then x/y + `$D010`, then
  `$D015 |= this band's slots`. `$D010` is **masked per slot** (`sprVMsk`), never OR-ed
  across bands: a slot reused lower down must not inherit the ninth-x bit of the use above
  it (that was the "sprites look slanted to the right" bug).
- **The plan is double-buffered with a busy flag**: `sprVBuild` sets `sprVBusy`, and
  `sprVSwap` refuses a plan while it is set. Without it the NMI copied a half-built plan
  (`nsplit=1` with 16 entries) and published every band as one, rewriting slots while the
  sprites above were still being drawn -- that was the "flicker in the middle".
- **Constants, all measured on VICE**: `SPRM_LEAD = 34` (a band's publish costs ~2 lines
  per sprite + ~10 for the event), `SPRM_SPR_H = 21`, `SPRM_MARGIN = 3`, `SPRM_SPLITS =
  16`, `SPRM_YMIN = 52`, `SPRM_VCOUNT = 16`.

**How it was verified (and how to verify it again).**

- `tools/build-tasks.ps1` (prints `sprmult 10 pages margin 103`), `tools/build-kernel.ps1`
  (299 asserts at the time of writing), `tools/build-reu.ps1 -Out temp/vice-reu.bin`.
- **Symbols for a task/lib build**: `tools/kick.ps1 -cp $KickAssJar kickass.KickAssembler
  -afo -libdir src -symbolfile tools/assemble-tasks.asm :shift=0` writes
  `tools/assemble-tasks.sym` (the `-symbolfile` value is the *input* name; the file lands
  next to the source). That gives exact addresses of `sprVLNSplit`, `sprVLSLine`,
  `sprVOrder`, `sprVY`, `sprmHkCnt`, &c, and the library's base is `$5300 +
  libStartPage[12]*256` -- do **not** assume the nominal `$5000`.
- **Reading a plan at runtime**: read the whole module in ONE `mem_get` (each read resumes
  the machine, so per-field reads give a torn picture).
- **Late-write metric**: `sprVPublish` counts a sprite written after the beam passed it
  (`sprVMissLo/Hi`) and flags the band (`sprVLate`). At the end of this session it reads
  **0 late writes** and 15-16 of 16 drawn.
- The VICE harness needed a fix: `tests/vice/vicetest.py` wrote `ConfigVersion=3.8` into its
  scratch ini, which makes VICE 3.10 raise a settings dialog. It now derives the version
  (user's `vice.ini`, else the install directory name).
- **Never judge the demo by ONE screenshot**: a capture shows the registers latched at that
  instant, so re-used slots appear as a single band. Read the plan arrays and the
  `$D000-$D00F` dump across frames instead.

**Bugs found and fixed in this session (all in `sprmult.asm` unless noted).**

1. The demo read its velocities from `sprmVxF/sprmVyF` (the zero-filled destination
   arrays) instead of `sprmVxTab/sprmVyTab` -- nothing ever moved.
2. `sprShadow + SPR_SHD_ENABLE` was set to `$FF`, so the commit published eight phantom
   sprites at (0,0) every frame -- the "cluster in the top-left corner". It is 0 now: the
   bands alone turn slots on.
3. `$D010` was OR-accumulated across bands, so a slot reused lower down inherited the ninth
   x bit -- "sprites look slanted to the right".
4. The plan was rebuilt in task context while the NMI published from it (fixed by the
   busy-flagged swap described above).
5. Bands were placed by a fixed reuse margin, so a band's publish often finished after the
   beam had passed its own sprites (measured: up to 26 lines late). Replaced by the
   band-line slot rule.
6. The `bgSlot` carry test originally abandoned all slots on `ready+REUSE` overflow
   ("loses the bottom of a full column"), and `cpx #SPRM_VCOUNT` destroyed the carry that
   *is* the ninth x bit -- both found by the py65 test.
7. Two KickAssembler label collisions inside one namespace (`slBad`, `svOut`), and two
   Rule 4 branch-range failures (`jmp` stubs needed).

**Resolved -- the missing `e` (was the sign-off blocker).**

*Symptom*: on some builds the shell prompt read `sh=ll`/`sh ll` instead of `shell`; every
`e` on screen was missing, including a typed `e` echo.

*Measurement (the one this section said to take)*: the framebuffer cell at row 10, col 2
(the line located by matching the `s`, `h` and `l` glyph patterns, not by assuming the
row) held `00 00 3C 42 7E 40 00 00` -- the glyph's first **six** bytes correct, the last
two zero. `FONT_REC` was `$22FD2`, so the glyph sits at REU `$07FFFA` and its last two
bytes come from `$080000` (bank 8). The first transfer (6 bytes, bank 7) ran; the second
(2 bytes) did not deliver.

*Root cause*: **`$DF06` cannot be read back on a REU larger than 512 KB.** The bank
latch's upper five bits read as 1s ("on actual REUs that were modded to contain more
memory the upper bits can not be read from the latch", VICE `reu.c` `reu_io2_read`), so on
a 16 MB machine `$DF06` reads `bank|$F8` -- `$FF` for bank 7. `reuDma8` learned the bank
with `ldy $df06`, so `tya/clc/adc #1` produced **0**, and the second transfer read bank 0
offset 0 (the per-slot stack images: zeros) instead of bank 8. Bank 0 offset 0 being
`$00 $00` is why the last two glyph bytes were zeros, and why every experiment in the
table below "changed nothing": none of them touched the captured bank value.
Probes that settled it: inside `r8Cross`, `$DF06` read `$FF` at entry while a monitor
peek (which does not apply the `|$F8`) read `$07`.

*Fix*: the bank is **passed in a register, never read back**. `fontDmaTo` already leaves
the bank in A, and `reuDma8` keeps it there through its tests (they run in X) and moves it
to Y only on the crossing path. The second transfer gets its REU address (`$0000`) and
bank (`Y+1`) written whole; its C64 address is the one the first transfer left in
`$DF02/$DF03`, the same advance `reuRun`'s pieces are built on. No `$DF06` read and no wait
between the transfers (the REU holds the CPU off the bus). `tests/py65/reu_dma8.py` reads
every start `$FFF0-$FFFF` in banks 0-8 on an REU whose `$DF06` reads `bank|$F8` and whose
address wraps inside its bank. Verified: the prompt renders `shell` and the cell holds
`00 00 3C 42 7E 40 3C 00`.

*What was DISPROVEN earlier, and why none of it could work* (kept as a warning: the
diagnosis must start from the measurement, not from a plausible mechanism):

| Hypothesis | Experiment | Result |
|---|---|---|
| REU busy when the second transfer is issued | added `jsr reuWait` between the two transfers in `reuDma8` | no change |
| Second transfer's destination wrong | computed it explicitly (and fixed a LIFO push-order bug: pushing lo first makes it pop last) | no change |
| Two transfers are unsound at all | replaced the split with eight 1-byte transfers | no change |
| The bank-crossing split is the cause | **bypassed the split entirely** -- `jmp r8One` so one 8-byte transfer runs across the boundary | **no change** |

All four were reverted before the fix; `syscall.inc` now differs only by the `tay` and the
sled, and the split lives in its own file.

**Resolved -- the demo itself (`sprmult`).** Four defects, all confirmed from the running
machine (VICE, library at `libStartPage[12]*256`; read the plan arrays in one `mem_get` so
one stopped CPU gives one consistent picture, and randomise the delay before each read --
a fixed phase samples the same instant in every frame and reports it as "always"). All four
are fixed and re-measured:

1. **The published plan was stale (the colour-change-halfway and the drop-outs).** The plan
   the splits publish was copied at the frame call *only when the build was not in flight*
   (`sprVPend` + `sprVBusy`), and the build covers 60-90 % of the demo's CPU: measured
   `busy = 1` in **238 of 400** random samples. So the bands were published from a plan
   several frames old while the X/Y written into the registers were read **live**, and a
   slot whose split line was computed for an older `y` was rewritten while the sprite it was
   still drawing went past — the ball's lower half took the next sprite's colour — or the
   sprite had no slot left in the stale list and vanished for a frame.
   **Fix (final):** the plan is **double-buffered**. The build writes its result into the
   inactive bank (`sprVLOrder`/`sprVLHw`/`sprVLSLine`/`sprVLSFirst`, 16 entries per bank,
   one bias of 0 or 16 selects a bank in either array) and flips `sprVBank` as its **last
   store**, so the frame call latches a bank that was complete before the frame began and
   every band of that frame reads it. No copy at the frame call at all — a 90-byte copy is
   11 raster lines, and there is no time for it before the first sprite.
   **Measured after:** live plan == published plan in every idle sample; the demo's drop-outs
   fell from "13-16 of 16 drawn, constantly" to **16 of 16** in most plans.
2. **Band 0 was written into the kernel shadow from task context.** The NMI commit publishes
   that shadow in the border, so a commit landing inside the write published a half-written
   band — and the copy's clear-all-ninth-x-flags loop made up to eight balls lose their
   `$D010` bit for that frame, i.e. **drawn 256 pixels to the left** (the "x jumps"). Measured
   mid-copy samples held `sprShXHi = 0` while the plan wanted three bits.
   **Fix (final):** the multiplexer does not use the shadow at all. **Every band, band 0
   included, is published by the hook**, from the frame call down, off the one latched plan.
   The commit publishes this task's empty shadow (`$D015 = 0`) and the frame call turns the
   slots back on in the border where no sprite can show.
3. **Two publishes could overlap.** A band is written at `y - SPRM_LEAD`, and nothing stopped
   two bands from being planned 10 lines apart: the second band's writes then landed after
   the sprites they served, and the first band's slots were rewritten while it was drawn --
   the residual flip/flicker. Measured cost of one publish: **14 raster lines** for a full
   band of eight (`sprVTr` = the line the event ran on, `sprVTr2` = the line its publish
   finished on). **Fix:** `SPRM_PUB = 16` and the greedy refuses a new band closer than that
   to the last one (the sprite is dropped for that frame instead). The py65 model asserts the
   invariant.
4. **The lead was three times what it needed.** `SPRM_LEAD` was 34; every line of lead is a
   line a slot cannot be reused across, so it sets how many virtual sprites fit. It is now
   **20** (the measured 14 plus slack), and `SPRM_YMIN` moved **52 -> 64** because band 0 is
   written at the frame call (about line 47) rather than by the commit at line 0.

Three earlier attempts are recorded here so they are not repeated: an `inc sprBusy`-guarded
copy makes the commit *skip* (1 frame in 40 with the top band missing); publishing at the
frame call from a staged band stalled because it gated on `sprVBusy`, which is in flight most
of the time; and writing band 0 straight into the shadow from task context tears against the
commit (defect 2).

**Fixed during sign-off, in the kernel: bug #233.** With `pan` and the demo both running, switching the displayed screen a few times crashed one of them at `$02fe`. The cause was S2's own `splitGate`: `kReuToC64`/`kReuFromC64` set the REU registers and *then* waited, `sei` does not mask the CIA #2 NMI, so a task switched away inside the wait resumed and triggered a transfer with the *scheduler's* addresses -- a DMA aimed at `$0100` that overwrote the stack, the sprite blocks and the saved stack images. `sprmult` made it frequent by arming a split every band, which is what `splitGate` spins on. The gate now runs before the set-up, and the change is size-neutral (the map and every assert are unchanged). `reuRun`'s pieces past 1 KB are still exposed -- see the bug entry for what closing that costs.

**Measured after the final design** (60-100 captures each): 0 frames with a band missing;
1 blob in 1404 moved more than 8 px between captures, and it moved exactly 8; no ±256
jumps; plan == published every sample.

**The demo, reworked (no flicker by construction, and collisions).** The residual
"a ball flips or flickers now and then" was not a race: it was **geometry**. Two
virtual sprites can share a slot only if their `y` differ by the whole reuse
distance (`SPRM_MIN_LEAD` 14 + 21 + `SPRM_MARGIN` 3 = 38), so a plan exists only
while **at most eight sprites lie inside any 38-line window** -- a ninth needs a
ninth slot. Replaying the demo's exact fixed-point physics through the planner
model for 30,000 frames: **18% of frames had a sprite no slot could take**, with up
to 11 sprites in one window at the worst instant. No planner can fix that (it is
pigeonhole), so the motion had to change.

Two things make sixteen loose balls drawable, and the first one also fills the
picture the way a ball pit should:

- **Balls bounce off each other.** All 120 pairs: `|dy| < 21` rejects almost every
  one in a dozen cycles, and a pair that overlaps is resolved on the **axis of
  least penetration** (a ball dropped onto another bounces up, two side by side
  bounce apart) with a 1-pixel nudge, because the velocity exchange alone
  separates them only at the difference of their speeds. Collisions are what keeps
  the pit spread -- balls cannot gather into one band without first pushing
  through each other. Measured with no other help: **0 dropped sprites in 100,000
  frames on four different pits**. `kSpriteCollide` cannot help here: it reports
  hardware slots, and a slot carries several virtual sprites down the screen.
- **A crowd guard makes that a guarantee.** Before placing, the demo counts, for
  each ball, how many others lie within 38 lines of it; eight others means nine in
  one window, which no plan can draw, so the frame's `y` values revert to the
  previous frame's copy (`sprmYSnap`) and only `x` moves. The placed frame is
  legal by induction, a sprite is never lost, and the revert is invisible: 0.09%
  of frames at worst, 0 on the calmest pit.
- **`SPRM_YMIN` back to 52.** It had been raised to 64 on a misread `$D012`: the
  frame call runs from the frame timer in the **bottom** border (PAL raster 300,
  which `$D012` reports as 44, and the hook sees ~47), so band 0's fourteen lines
  of writes finish long before line 51 of the next frame, where the first sprite
  can show.
- **The planner chooses a band's line instead of fixing it.** The demo's measure
  turned up a layout it could not draw although it is legal: eight sprites at `y`
  and eight at `y+38`. At `y - SPRM_LEAD` every slot is still busy (the eight below
  are 20 lines away, inside the 38-line reuse distance), so the second band was
  refused. `bgMake` now takes the earliest line that clears the band above
  (`SPRM_PUB` 16) *and* has a slot free for the band's first sprite, and only then
  checks it is at least `SPRM_MIN_LEAD` (14) above that sprite. The first band of
  a frame still uses `y - SPRM_LEAD`.
  Library code 1432 B = 6 pages, demo code 1180 B = 5 pages, task total 12 pool
  pages (margin 101).

The py65 test's case 5 now covers the demo's launch lattice plus both limit
layouts (8 and 8 forty lines apart, and exactly one window apart), and the
"band 1's split" expectation compares against the adaptive line rather than
`y - LEAD` (42 checks).

**Still to do before S2 can be ticked.**

1. ~~Fix the demo's flicker and garbage sprites~~ -- done, re-measured (`$D015 = $FF` at
   line 0, 16 of 16 drawn, `sprVMiss = 0`, all eight blocks carry the art). Awaiting the
   user's eye on the running VICE session.
2. `tools/verify-map.ps1` is **updated**: `sprmult lib 429C` (27 B), `reu split 42B7`
   (59 B, `r8Cross`) and `pocket 42F2` (18 B), free total **175**. It passes.
3. Documentation updates that S2 implies and that are **not yet written**:
   `docs/kernel.md` (*Frame state* hook contract -- a hook **may** write sprite registers
   after the frame call; the commit restores the shadow -- and the `reuDma8`/`$DF06`
   note are done), `docs/memory-map.md` and `docs/kernel-fragmentation.md` (the `$429C`
   block, `r8Cross`, `sprmult.lib`/`sprmult` sizes -- done), `docs/dynamic-libraries.md`
   (done), `docs/features.md`, `docs/quick-start.md`, `docs/programmers-guide.md`,
   `README.md` (docs table), and the call-inventory counts (done: 54 entries, 292 call
   sites).
4. Full sweep, which the user has asked for: kernel build, `verify-map`, `build-tasks` +
   pool budget, the whole py65 suite (17 scripts including the new one), `measure-cycles`,
   all `gates` steps, then the **full VICE suite** plus a `sprmult` session.
5. Rebuild `reu/REU.bin`, commit, and only then tick the S2 box.

**Gallery of the numbers** (useful when re-measuring): library code 1432 B = 6 pages, task
code 1180 B = 5 pages, task total 12 pool pages, `basic` still 109 pages / margin 4,
`LIB_CALLS_USED = 54`, `LIB_COUNT = 13`, free kernel space **175 B across 32 pockets**
(261 before S2): the `$429C` run is now sprmult.lib's entries + name (27 B) and `r8Cross`
(59 B), with 18 B left above `freeList`.

**Latest state: the ball-pit demo is built and signed off, and its hand-over crash is fixed.**

The demo is no longer a lane bench. The balls run loose over the whole play area with 2D elastic
collisions (all pairs, resolved on the axis of least penetration, the pair separated by the full
overlap whether or not it is still closing, which is what stopped balls sliding through each
other), the crowd guard is gone, and the pair walk is ordered by y through one bubble pass so it
costs about 30 tests instead of 120. Velocities carry an integer part, so the pit moves 1-2 px an
update instead of under one. The library changes with it: each band's line is now chosen
adaptively -- the earliest line that clears the band above and has a slot free for the band's
first sprite, never less than `SPRM_MIN_LEAD` above that sprite -- so the worst legal layout
(eight sprites at `y` and eight at `y+38`) is drawn in full. Library code 1459 B = 6 pages, demo
code 1424 B = 6 pages, task total 13 pool pages (margin 100). `tests/py65/sprmult_lib.py` models
the adaptive rule and is green (49 checks), `tests/py65/sprmult_collide.py` covers the collisions
(9), and the py65 harness that loads the demo and the real library together runs 2,000 ticks
without a fault.

**The hand-over crash (bug #235, fixed).** Switching screens with `sprmult` and a second
task alive killed a task at a varying PC. `splitArm` armed timer B to fire 8 cycles on for a
line already reached, so a second NMI started inside the first; during a task switch-in the NMI
runs on the 16 bytes `stackDma` parks SP in, and the second frame wrapped onto the incoming
task's saved PC. `splitArm` now never arms under `SA_MIN` (128 cycles). Under a bench task
asking for screens 0/1/2 every 40 frames, the old kernel died at 5 s and the fixed one ran
150 s and 196 s clean. #233 and #234 were the same fault; `doGfxSwitch`'s NMI muting is
removed.

**Review of `sprmult.lib` (sign-off).** Three faults fixed: a sprite drawn past line 255
wrapped its slot's busy line and freed the slot at once (clamped to `$FF`); `kSpriteVOff` from a
task that does not own the multiplexer wiped the owner's plan (it now takes out only its own
hook); and a second `kSpriteVUpdate` before a frame call wrote the bank that picture's splits
read (it now skips the build until a frame call takes the waiting plan, `sprVLatch`). The
library stays 6 pages; `tests/py65/sprmult_lib.py` covers all three (49 checks). Left as they
are: the build runs under `sei` (several thousand cycles a frame), which is what keeps a
second task out of the shared arrays mid-build; positions are published live from
`sprVY`/`sprVXLo`, so a `kSpriteVPos` after the update moves a sprite inside its old band
rather than rebanding it until the next update.

**The demo's ball-against-ball collisions.** Three faults in `sprmult.inc`: the pair walk
measured `dy` from the lower ball's id rather than its y, so it almost never reached `sprmHit`;
the axis test was inverted (side-by-side balls were resolved in y); and the closing test
subtracted the position fractions instead of the velocities' and left out `sprmVxH`.
`tests/py65/sprmult_collide.py` runs the demo's own code: four pair cases, the
velocity-not-position closing test, and 3,000 frames from the start lattice with no pair
overlapped for more than two frames in a row. The physics step costs about 9,100 cycles a frame
(median).

**`reuDma8`'s bank crossing is inline again.** The bank still arrives in A and is never
read back from `$DF06`; the crossing half is back inside `reuDma8` (the core run after it
grows to 29 B) and `$42B7-$4303` is one 77 B run. `tests/py65/reu_dma8.py` reads every start
`$FFF0-$FFFF` in banks 0-8 on an REU whose `$DF06` reads `bank|$F8` and whose address wraps
inside its bank.

**Near splits run from the same NMI.** For a line under `SA_MIN` cycles away, or already
reached, `splitArm` arms no timer: it waits in the NMI for the line before it in `$D012` and
calls the hook with the next event there; on line 256 and on such a line ends the frame's
chain. A delayed chain of splits catches up at once: `bars`' lower bars ask for lines under
128 cycles away most frames, and a 128-cycle refire left each later split about 1.5 lines
late. `bars` and `ticker` ask two lines early, so a bad line during the NMI's entry no longer
carries the hook into its own line: four VICE screenshots of `bars` show all 17 edges clean.
`frame-split.inc` is 178 B; the map holds 263 B across 35 pockets.


### R7. `compact check`: a read-only filesystem check

- [ ] Implemented, awaiting the user's test.

**Problem.** The host has `check-reu-fs.ps1`; on the machine there is no way to check the
filesystem short of running `compact`, which rewrites it.

**What it solves.** A safe on-device check after a crash or before a `compact`.

**How to implement.** `compact`'s Pass 1 ([compact.inc](../../src/tasks/cmd/compact.inc),
`cmpMeasure` ~line 419) is already a read-only verify-and-measure. Add an argument: with
`check`, `compact` runs Pass 0's guard and Pass 1, prints "fs ok: N files, M deleted, K bytes
reclaimable" or Pass 1's corruption report, and exits before Pass 2. Parse it from
`cmdArgsBuf` like other commands do, and set `KF_TAKES_ARGS` if it is not already set.

**Pool.** `compact` has 235 B of slack in its last page, shared with B1's change; keep the
two under it, or accept a 13th page, which is fine for a command.

**Done when** `compact check` reports on a healthy image and on a deliberately corrupted one
(`reufs.py` can make one) without changing either.

**Implemented.** `cmpParseArgs` reads one optional word from `cmdArgsBuf`, the channel every
`.com` uses, and sets `CMP_CHK`; `cmpM1Done` tests it before the no-op compare and branches to
`cmpChkOk`, so nothing between the entry and the report writes to the REU. `KF_TAKES_ARGS` is
deliberately **not** set: that flag copies the command line into the instance buffer's first 64
bytes, which is `compact`'s bounce buffer, and it is not what feeds a `.com`'s arguments. Pass
0's guard still runs — Pass 1 DMAs the directory through `reuDirBuf`, which a library lookup
also uses, so another live task would corrupt what it reads.

The report is two lines rather than one, because the one-line wording wraps mid-figure at the
shell's 40 columns:

```
fs ok: 155 files, 1 deleted
reclaimable: $00795d
```

`files` and `deleted` are what Pass 1 counted, and `reclaimable` is `nextFreeOffset` minus the
packed size — exactly the shift a compaction makes, so it equals `reclaim` and `free - was`
in `compact`'s own report. The two reports share `cmpCounts` and `cmpReclaim`, and the
pre-flight now calls them too, so they cannot diverge; that refactor paid for the addition:
`compact.com` is 3040 B, 12 code pages, task total 13 pages with 100 free — the 13th page
the note above allowed.

**Verified in VICE** (`tests/vice/shell-fscheck.py`). A copy of the seeded image with
`basic.tsk` deleted printed `fs ok: 155 files, 1 deleted` / `reclaimable: $00795d`, which are
the two figures a real `compact` printed on that same image (`compact: 155 files, 1 dead
slots` / `reclaim $00795d`). A second copy, with `buildid`'s data offset moved to 0 through
`reufs.py`'s new `corrupt_offset`, printed `? fs corrupt at slot 156` / `off $000000 <
$3ac69b`. In both runs the filesystem half of the image VICE wrote back (directory page plus
the declared capacity, which stops at the start of the task-workspace banks) was byte-identical
to the image it booted, so the check wrote nothing at all. `tests/vice/shell-compact.py` still
passes against the refactored pre-flight.

### C1. CI builds the kernel and tasks

- [x] Implemented and tested.

**Problem.** CI runs only the source-level gates
([gates.yml](../../.github/workflows/gates.yml) says so in its header). Layout breaks,
pool-budget overruns and broken task builds are caught only on a developer's machine. The
blocker is that `tools/build-kernel.ps1` requires VS64's generated `build/build.ninja`.

**What it solves.** Every push checks the build, `verify-map`, the task build's own checks
(`check-task-headers.py`, `check-mus-pitch.py`, `check-pool-budget.ps1`) and, with
thresholds, `measure-cycles.py`.

**How to implement.**
1. `build-kernel.ps1`: when `build/build.ninja` is missing, run KickAssembler directly with
   the arguments VS64's rule uses:
   `java -jar KickAss.jar -odir build -asminfofile build/gordon-os.info -debugdump
   -asminfo "files|errors" -debug -libdir . -libdir build -define DEBUG -define __kick__
   -o build/gordon-os.prg src/main.asm`, through `tools/kick.ps1` so failed asserts fail
   the build, as the Ninja path does.
2. CI job (ubuntu; pwsh is preinstalled): `actions/setup-java` (Temurin 21), download a
   pinned KickAssembler release (check that its licence allows automated download; cache
   it), `pip install py65 Pillow imageio-ffmpeg`, and either write `.vscode/settings.json`
   from the sample or set `KICKASS_JAR`/`JAVA_EXE` (`toolpaths.ps1` honours them).
3. Steps: `build-kernel.ps1`, `verify-map.ps1`, `build-tasks.ps1`, `build-reu.ps1` then
   `check-reu-fs.ps1` on the fresh image, `measure-cycles.py`.
4. Give `measure-cycles.py` an optional `--max` file of per-path cycle ceilings so a speed
   regression fails CI.

**Implemented.** `tools/build-kernel.ps1` grew a second route: with no
`build/build.ninja` it assembles `src/main.asm` directly with the flags the generated
`asm` rule uses (`-odir build`, `-asminfofile build/gordon-os.info`, `-debugdump`,
`-asminfo "files|errors"`, `-debug`, `-libdir <root>`, `-libdir build`), through
`tools/kick.ps1`, after clearing `build/`'s outputs. It produces the same
`gordon-os.prg` and `main.sym` as the Ninja route, and it fails the build on a failed
`.assert` both ways one can fail: KickAssembler exiting non-zero, and the exit-0 with
`Made N asserts, M FAILED!` that only `kick.ps1` sees. The `-define DEBUG -define
__kick__` in the note above are *not* passed: the generated rule does not use its
`$defs`, and no source reads them, so the fallback passes exactly what the real build
passes.

`.github/workflows/build.yml` is the job: checkout, `setup-java` (Temurin 21),
`setup-python` (3.12) and `cache`, each pinned to a commit; KickAssembler 5.25 from
the author's own URL with the archive's SHA-256 pinned and the download cached (that
archive's `KickAss.jar` is byte-identical to the one `.vscode/settings.json` names
locally, so CI assembles the same bytes); `pip install py65`; then `verify-map.ps1`
(the kernel build *and* the layout gate), `build-tasks.ps1` (with the gates it runs),
`build-reu.ps1`, `check-reu-fs.ps1`, `measure-cycles.py --max` and
`tests/run_py65.py`. `tools/toolpaths.ps1` no longer warns about a missing
`.vscode/settings.json` when `KICKASS_JAR` is set, which is how CI builds without one.
`gates.yml` keeps the source-only half and its header now points here for the rest.

`tools/cycle-ceilings.json` holds the ceilings: every measured row's total from this
build, exact rather than a percentage — py65 is deterministic, so a number that moves
has a cause, and the plan's own wins are single-digit cycles. `--max` fails on a row
over its ceiling and on a ceiling that matches no row (a renamed case cannot lose its
guard in silence); under `--only` an unmatched key is skipped, since the other groups
were not measured.

Local proof: in a copy of the tree with no `build/` and no `.vscode/settings.json`, the
fallback produced a byte-identical `gordon-os.prg`, a deliberately failed `.assert`
failed the build (both ways a failed assert can present), and a ceiling set below a
measured path's total failed `--max`; on the untouched tree every step passes, and
`py65`'s differential and library tests still pass.

**In CI.** Both workflows are green on Linux: `gates` (the source-only half) and `build`,
which spends about 45 s and reports the same figures as a Windows build — 273 asserts,
705 B across 30 pockets, `layout OK: 149 entries`, `ceilings: 19 checked, 0 over` with
identical cycle counts, and every py65 test passing. The first run paid for the workflow
on its own: it failed on `check-zp-map.py`'s `Path.read_text(newline=...)`, an API that
only exists from Python 3.13 while the job pins 3.12, so a local `.venv` newer than CI's
no longer hides a stdlib call the floor does not have.

**Done when** a pull request that breaks a pinned address, overflows the pool or slows a hot
path fails CI — which it does: the job stops at the first failing step, as the first run
showed.

### C2. py65 functional tests of kernel routines

- [x] Implemented and tested.

**Problem.** Most of the 225 bugs in [bugs.md](../bugs.md) were found at run time. Many are
in routines that can run on their own under py65: allocator bookkeeping, FS offset
arithmetic, the glyph `printChar` writes, scheduler state.

**What it solves.** Regressions in those routines caught in seconds, in CI.

**How to implement.** Move `Machine` and the state helpers out of `tools/measure-cycles.py`
into a shared module (e.g. `tools/py65kernel.py`), then write `tools/test-kernel.py` with
cases such as: `allocFromPool`/`freeFromPool` and `kMalloc`/`kFree` against the pool bitmap;
`reuDmaRange` across a bank boundary; the bytes `printChar` writes for every screen code,
against the font; `findNextAlive` skipping `TA_SWAPPED`, `TA_SLEEPING` and held thread
children; after item 4, that a solo switch leaves every saved array untouched. Run it in C1.

**Done when** the suite runs in CI and fails when one of those routines is broken on purpose.

**Implemented.** The machine is [tools/py65kernel.py](../../tools/py65kernel.py) —
`Machine` (PRG + REU + symbols, the REU register model, DMA stall accounting), the
`task_state`/`font_state` helpers and `load_symbols` — and `measure-cycles.py` imports
it, so a cycle figure and a test describe the same emulated hardware. The tests live
where the suite already is, `tests/py65/`, one file per area, and `tests/run_py65.py`
picks them up (so CI's "py65 kernel tests" step runs them with no workflow change):

| file | what it pins |
|---|---|
| `allocator.py` | `allocFromPool`/`freeFromPool` and `kMalloc`/`kFree`/`freeMallocBlocks` against the bitmap: first fit, a hole reused, a free clearing only its own run, the refused requests, top-down placement, the block's table entry and page count, and one owner's blocks freed while another owner's stay |
| `reu_banks.py` | `reuDmaRange` across a bank boundary: bytes in order, one DMA per bank, `kPtr`/`reuFsPtr`/`reuFsRemain`/the length unchanged, a range ending on a boundary, two bytes straddling it, a 16 KB remainder, a range starting on a boundary, and zero length |
| `find_alive.py` | `findNextAlive`: `TA_PAUSED`/`TA_SLEEPING`/`TA_DEAD`/`TA_SWAPPED` skipped; a thread child run under an alive, paused or sleeping parent and held under a dead, swapped, `$FF` or `$FE` one; a `kDynLoad`ed child of a dead spawner still runs |
| `solo_switch.py` | a switch that stays on the task leaves every per-task array, kArg and the whole REU shadow identical; the priority-2 shortcut moves only `taskSliceLeft` and runs no DMA; with two tasks the ZP window travels both ways through each task's own shadow |

The three cases C2 listed that were already covered stay where they were: `printChar`
against the font is `measure-cycles.py`'s text group (it fails the build on a
mismatch), and the key-wait and one-task-to-task switch cases are `key_wait.py` and
`switch_block.py`.

**Every constant is derived, not restated** — the pool's page count from the largest
request an empty pool grants, `POOL_BASE` from the `kPtr` a block at page 0 returns,
the block table's size from the gap between `mallocOwner` and `mallocStartPage`, the
per-owner cap from 64 pages fitting and 65 not — so a change to `pool.inc` fails a
test rather than silently moving the goalposts. Two facts came out of writing them:
`zpDma` copies to **bank 0** at the slot's own 16-bit shadow address (all 24 shadows are
a page apart in one bank, not a 24-bit base), and a `reuDmaRange` of more than 64 KB
cannot have a RAM destination at all, so the chunk loop is exercised by a range whose
*remainder* after the split is large rather than by crossing two banks.

**Fails when broken** (the machine's PRG patched in memory, then restored): `freeFromPool`
→ `RTS` fails 9 checks, `childGate` forced to "always run" fails 5, `zpDma` → `RTS` fails
4, `reuDmaRange` → `RTS` fails 13.

### C3. Headless VICE smoke test

- [ ] Implemented and tested.

**Problem.** Behaviour across the whole system (boot, the shell, commands, display switches)
is checked by hand.

**What it solves.** An end-to-end regression check that can run nightly.

**How to implement.** Build on `tools/vice-drive.py` (binary monitor, typing) and
`tools/shots.py` (captures): boot a fresh image, wait for the prompt, run a script of
commands (`ver`, `ps`, `dir`, `run sprdemo`, F-key switches, `kill`), capture each screen
and compare with golden images (turn the cursor blink off first, or mask its cell). On
Linux CI, run VICE under `xvfb-run`.

**Done when** a scripted session passes against goldens and a deliberately broken command
fails it.

### D1. Kernel symbols in the VICE monitor

- [ ] Implemented and tested.

**Problem.** Debugging in VICE's monitor shows addresses only; nothing loads `main.sym`.

**What it solves.** Breakpoints and disassembly by name.

**How to implement.** Add KickAssembler's `-vicesymbols` to the kernel build (both the Ninja
rule that `build-kernel.ps1` already rewrites and C1's direct path), and pass
`-moncommands build/gordon-os.vs` from `tools/launch-vice.ps1` and the launch
configurations. Tasks load at a run-time address, so for them a small helper could turn a
task's labels into a VICE label file at the address `ps` shows.

**Done when** `break switchTask` works in a freshly launched VICE.

### D2. New-task scaffold

- [ ] Implemented and tested.

**Problem.** Adding a task means a header, an entry, a `tasks.json` row, regenerating the
pipeline and, for libraries it loads lazily, a `check-pool-budget.ps1` row. It is a recipe
spread over several docs.

**How to implement.** `tools/new-task.ps1 -Name x -Kind tsk|com [-Libs filesys,string]`:
copy a minimal template (header, entry, exit), add the `tasks.json` row, run
`gen-task-asm.ps1`, and print the remaining steps (`build-tasks`, `build-reu`, budget row).

**Done when** a new "hello" task builds, seeds and runs using only the script and the steps
it prints.

### D3. Docs housekeeping

- [ ] Implemented and tested.

- **bugs.md** is 9,221 lines, nearly all of them fixed bugs. Move fixed entries to
  `docs/bugs-archive.md`, keeping numbers and anchors, and fix the links into it
  (`grep -rn "bugs.md#" docs README.md`); `check-links.py` must pass.
- **CHANGELOG.md**: the tags `v1.0-beta` to `v1.0-beta9` exist, but there is no changelog.
  Start one from the tag history.
- **README.md** (920 lines): keep the tour and the quick start, and link out for the rest.

### P1. Overlays for `basic` and `musedit`

- [ ] Implemented and tested.

**Problem.** `basic` has 1 free pool page and 7 B before its code needs another; `musedit`
has 6 pages and 2 B. Neither can grow, and nothing else in this plan gives them room.

**What it solves.** Code that is rarely used is kept in the REU and copied into a small
window inside the task when needed. A 1 KB copy takes about 1 ms. Moving, say, 4 KB of cold
code behind a 1 KB window frees 12 pages for that task.

**How to implement** (an outline; it needs its own design document first):
1. A header flag (e.g. `KF_OVERLAYS`) and an overlay table after the fixup list: per
   overlay, its file offset, its length and its own fixup list.
2. The task declares a window at the end of its code. A call into overlay code goes through
   a stub that checks which overlay is resident and, if needed, asks the kernel to load it.
3. A kernel call `kOverlay` (A = overlay number) DMAs the segment from the task's file into
   the window and applies its fixups relative to the task's load address. It needs a call
   slot and loader space, so it comes after L1.
4. The loader keeps the file's FS offset for the task's lifetime; `compact` already refuses
   to run while the task is alive.
5. Candidates: in `basic`, rarely used statements (graphics wrappers, `LOAD`/`SAVE`, error
   texts); in `musedit`, the command panel and the save path.

**Traps.** Re-entrant tasks share code between instances, so a shared window needs either
one window per instance or serialised use. Code in the window must never be on the stack
(a return address into it) when another overlay is loaded.

**Done when** `basic` or `musedit` gains at least a few pages of margin with no visible
slowdown.

### P2. Move constant tables out of the two big tasks

- [ ] Implemented and tested.

**Problem and solution.** A cheaper step towards the room P1 would give: find constant
tables and strings in `basic` and `musedit` that are not on hot paths and move them to REU
files, read with `kReuOpen`/`kReuReadAt` when needed (`musedit` already does this for its
messages, `musedit-msgs.bin`). Tables used on every keystroke or every token (BASIC's
tokenizer and keyword tables) must stay.

**How to start.** List data blocks by size from `tools/assemble-tasks.sym` (gaps between
labels that hold only data), then check each one's readers.

**Done when** at least one page is freed in each task without a measurable slowdown.

### F1. Shell history and completion

- [x] Implemented and tested.

**Problem.** The shell has no command history and no file-name completion.

**How to implement.**
1. `readString` gains an opt-in mode (e.g. bit 7 of the maximum length in X) in which
   cursor up/down return immediately with a status code instead of moving the cursor.
   Existing callers (`format.com`) do not set it.
2. The shell keeps a ring of recent lines (e.g. 16 × 80 B) in its own 4 KB REU workspace
   (`REU_WS_BASE + slot × 4 KB`) and fills the line buffer on up/down.
3. Completion: a key (the C64 has no Tab; the left-arrow key, for example) completes the
   current word from the directory using `kReuDirEntry` and `kStrcmp`'s wildcard mode.

**Pool.** The shell grows by ~250-350 B (it has 162 B of slack, so it may take an 18th
page). That does not affect `basic` or `musedit`, which evict the shell when they need the
room.

**Done when** up/down recall the last commands across `run`s and completion fills a unique
file name.

**Implemented.** Three pieces.

1. **`kReadString` has the opt-in mode**: bit 7 of the max length in X. With it set,
   up-arrow (`$84`), down-arrow (`$85`) and the left-arrow key (`$1F`) return at once with
   `C=1` and A = 1 (next older line), 2 (next newer) or 3 (complete). The line is **kept**
   — length, cursor position and buffer intact, terminated at its length — so the caller
   rewrites the buffer, redraws the row and calls again with the same buffer, which resumes
   the line through the editor's existing unfinished-line path. The mode is one byte,
   `readStrMode` (`$400F`), which grew the switch block (`KARG_BLOCK_LEN`) from 15 to 16
   — so `kArgDma` saves it per task with the rest of the line state — and moved the crash
   record, `breakReq`, `fnaWaiter`, `SID_POS_BLOCK` and `tickCount` one byte up
   (`$4010`/`$4013`/`$4014`/`$4015-$401C`/`$401D`); the free run there went from 3 B to 2 B.
   Callers that do not set bit 7 are unchanged (`format` relies on up/down being no-ops).
2. **The shell's ring**: 16 lines of 80 bytes, one per 256-byte page of the slot's own
   **REU workspace** (`REU_WS_BASE + slot × 4 KB`), so it costs the task no pool page, no
   file and no allocation; the workspace is zeroed at spawn. Up/down copy an entry into
   `LINEBUF`, wipe the cells the previous line occupied and print the new one; down past
   the newest gives the empty line again.
3. **Completion**: the left arrow completes the line's **last word** from the REU directory,
   and only when exactly one entry starts with it (a wildcard `word*` compare through
   `kStrcmp`). The extension the shell itself supplies is dropped — `.tsk`, `.com`, `.bat` —
   so completing `run gort` leaves `run gortris`, not `gortris.tsk.tsk`.

⚠️ **CTRL cannot be the key**, contrary to the sketch above: `keyTable` gives the CTRL and
C= matrix positions `$00` (`src/kernel/keyboard.inc`), so the scan never reports CTRL — CTRL+R
arrives as the plain screen code for `r`, and an early build swallowed every `r`. The
left-arrow key is the one position the editor does not otherwise use. Making CTRL work would
mean scanning it as a level and composing it with the letter, which changes what every
other reader sees.

The shell's code went 14 → 17 pages (24 pages live, margin 89) and its instance buffer
161 → 173 bytes. The two `>REU_WS_BASE` sites that had always addressed **bank 0** were
fixed in the same pass (`>` selects bits 8-15, which are 0 for `$F80000`); the workspace
bank now comes from a named `REU_WS_BANK`. Verified by
[tests/vice/shell-history.py](../../tests/vice/shell-history.py) — nine checks on the
framebuffer, from a boot: the two recalled lines, the oldest/newest bounds and both
completion outcomes.

### F2. Persistence and clock on the Ultimate

- [ ] Implemented and tested.

**Problem.** On the Ultimate, REU contents are lost at power-off unless the user saves the
REU from the Ultimate menu ([README "Persistence"](../../README.md)). There is also no
real-time clock: `time` has to be set by hand.

**Investigate first.** The Ultimate's Command Interface (registers at `$DF1C-$DF1F` when
enabled) offers file access and, on some firmware, the real-time clock. Confirm what the C64
Ultimate supports, whether it coexists with the REU's registers at `$DF00-$DF0A`, and
whether a saved file can replace the 16 MB preload image (writing only the used part would
need the preload to accept a shorter file).

**If it works.** A `sync` command that writes the REU image to USB, and setting the TOD
clock from the RTC at boot (in the boot batch).

### V1. A vertical-blank callback for the display owner

- [x] Implemented and tested (B1, B2 and A).

**Problem.** A task that changes a VIC register which affects the whole picture (fine
scroll in `$D016`/`$D011` bits 0-2, border or background colour, the multicolour
registers) needs to change it while the screen is not being drawn, or the frame shows the
old value above some line and the new one below it. Tasks can see when a frame starts
(`sprFrameCount`, bumped by `rasterCommit` at line 0), but they poll it from task code, so
preemption can put the write anywhere in the frame. The kernel owns the raster interrupt
(`$D012` = line 0, [init.inc:312-317](../../src/kernel/init.inc#L312)), so a task cannot
install its own.

**What it solves.** One short routine of the display owner's is called once per frame, at
line 0, right after the sprite commit, so its register writes land before the visible
picture starts: tear-free fine scrolling and colour changes, and frame-exact pacing without
polling. General raster splits at visible lines are **not** offered; see
[V2](#v2-raster-splits-through-a-cia-2-nmi) for why the raster IRQ cannot do them, and for the
NMI route that can.

**How to implement (the original sketch).** The records further down say what shipped; steps
1-3 are the parts that changed. The registration became four published per-slot tables
instead of one address plus a slot, and the frame-start work runs from V2's NMI in the
bottom border instead of at line 0. Steps 4-5 -- the hand-over values and the documentation
-- are what the sketch asked for, and what the tree has.
1. **Published state**: `vblAddrLo/Hi` in `$401E-$401F`, the one 2-byte hole left in the
   `$4000` block (finding 7: `Hi = 0` means "nobody"; the owner is `curTask` at
   registration, kept by the handler). Registration goes through `SYS_VBLHOOK` = 14
   (finding 13), whose `sei` makes the pair atomic and which takes the slot from `curTask`;
   direct byte writes are the smaller alternative (question 2).
2. **Dispatch** (`irq.inc`, core part 1 run), right after `jsr rasterCommit` in
   `irqHandler` (line 30):
   ```asm
       ldx vblOwner
       bmi vblNone                 // $FF: nobody registered
       cpx kbFocus
       bne vblNone                 // only the display owner's callback runs
       lda taskState,x
       cmp #TA_ALIVE
       beq vblGo
       cmp #TA_SLEEPING
       bne vblNone                 // narrowed to ALIVE/SLEEPING; PAUSED keeps its code too
   vblGo:
       lda $d012
       cmp #VBL_DEADLINE           // late frame (a long DMA or SEI window): skip,
       bcs vblNone                 //   exactly as rasterCommit skips its commit
       lda vblAddrLo
       sta vblJmp+1
       lda vblAddrHi
       sta vblJmp+2
   vblJmp:
       jsr $0000                   // patched above; the callback ends in rts
   vblNone:
   ```
   (The self-modified `jsr` runs with interrupts off, so nothing can interleave; an
   indirect `jmp` through a stub would work as well.) `VBL_DEADLINE` around line 40 keeps
   the callback's writes ahead of the first visible line (51 on PAL).
3. **Clearing a stale registration**, through one helper `vblForget` (X = slot: if the
   registration is that slot's, clear `vblAddrHi`), at three places:
   - **slot reuse:** inside `clearKArgShadow` ([slot-shadow.inc](../../src/kernel/slot-shadow.inc),
     `$0FA0`), which already runs from `scSetAlive` for every recycled slot with X = the slot
     (finding 3). It is mandatory: a thread child frees nothing, so its registration
     outlives it (finding 9).
   - **eviction:** in `dlEvFreeSingle` **before** `freeFromPool`
     ([dynload.inc:1273](../../src/kernel/dynload.inc#L1273)), not at the later
     `TA_SWAPPED` store, because the state still reads ALIVE while the pages are already
     free (finding 8). Kill and exit store `taskState = 0` before anything is freed.
   - **warm reboot:** from `warmBootReset`, through a `jsr` to another run (finding 10).
   Dead, paused and swapped slots are also skipped by the state test in step 2.
4. **Display hand-over.** When the owner loses the display, its callback stops running, but
   any fine-scroll or 38-column/24-row bits it left in `$D011`/`$D016` would carry over to the
   next owner. Clear bits 0-3 of both registers in the mode switch's existing
   read-modify-writes ([gfx.inc:222-235](../../src/kernel/gfx.inc#L222)), ~8 B across four
   sites (finding 11).
5. Document the contract in [kernel.md](../kernel.md) and limitations.md §4 (sprites and
   the display).

**The callback's contract.**
- It runs in interrupt context with interrupts off, on whichever task's stack is current,
  with that task's zero page. So: no kernel or library calls, no zero page, no `kArg`, at
  most a few bytes of stack, and it must end with `rts`. A, X and Y are saved by
  `irqHandler`; decimal mode is off (`cld` at entry).
- Short: a budget of ~300 cycles (about 5 lines), so the commit and the callback finish
  well before line 51 even when `rasterCommit` runs a full commit.
- Read-modify-write any shared VIC register: `$D011` bit 7 must stay 0 (the kernel's line-0
  compare), bit 5 (bitmap mode) and `$D016` bit 4 (multicolour) belong to the kernel's
  surface mode, and `$D000-$D02E`/`$07F8-$07FF` are written only by `rasterCommit`.
- It may be skipped on a late frame, so the task must not count calls to measure time;
  use `sprFrameCount` for that.

**Space** (the sketch's estimate; the *actual* numbers are with each record below). ~40 B
dispatch and ~15 B `vblForget` in the core run, ~22 B for `SYS_VBLHOOK`, 2 B of data in
`$401E-$401F`, a few bytes at the three clear sites and ~8 B for the hand-over reset. No
pool cost: tasks that do not register pay nothing, and `basic`/`musedit` are unchanged. What
shipped instead: the four tables (96 B + 2), `frameScroll` (`frame-scroll.inc`, 63 B at
`$CCC3`, with `splitGate`), `fineReset` (19 B) and the frame timer / `reuRun` in the core
run; `$401E-$401F` is still free.

**Traps.**
- A callback in a re-entrant task's shared code is fine, but its data must not live in the
  instance buffer (`dataPtr` is the *current* task's, not the owner's): use fixed bytes in
  the task's own code page or a table indexed by slot.
- The callback runs for the display owner even when another task is the one running; that
  is the point, but it means the owner's code must be resident (step 2's state test) and
  its data consistent at any instant (write multi-byte values the callback reads inside
  `sei`/`cli`).

**Verify.** See *Verification, whichever option is chosen* at the end of this item — the list
below the findings supersedes the sketch's own.

**Done when**, per option shipped: **B1** — a `kSetGfxColor` border or background change
never tears; **B2** — a fine-scroll offset never tears and never leaks to the next owner;
**A** — no slot reuse, kill, eviction, warm reboot or display switch can run a stale callback.
All of them: frames skipped under load are counted (finding 14), never torn.

**Findings from a re-check against the current tree.** The thirteen corrections and the three
additions below are what the implementation had to answer; the questions at the end of the
item record how each was settled.

*Corrections to the design above:*
1. **A `BRK` inside the callback kills the wrong task.** The callback runs inside
   `irqHandler`, so R2's B-flag test sends it to `irqBrk`, which kills `curTask` -- whichever
   task was interrupted, not the display owner whose callback crashed. Either set a flag
   around the `jsr` and have `irqBrk` kill `vblOwner` (and clear the registration) when it is
   set, or document that a crashing callback takes down the running task.
2. **RUN/STOP+RESTORE can corrupt the kernel.** R3's `nmiHandler` clears I in the saved
   status when the interrupted PC is in the task pool. A callback's code IS in the pool but
   runs in interrupt context, so a callback stuck in a loop would get I cleared, and the next
   timer tick would enter the scheduler nested inside `irqHandler`. `nmiHandler` must not
   clear I while a callback runs (the same flag as point 1 serves). That alone leaves a
   looping callback hanging the machine, and the deadline test cannot help because it runs
   before the `jsr`. So `nmiHandler` should also drop the registration (`vblOwner = $FF`)
   when it sees the flag, and get the loop abandoned -- for example by replacing the saved
   PC with the dispatch's return point, so the RTI leaves the callback.
3. **The slot-reuse clear needs no new helper.** `clearKArgShadow`
   ([slot-shadow.inc](../../src/kernel/slot-shadow.inc), `$0FA0`) already runs for every
   recycled slot from `scSetAlive` with X = the slot, so `vblForget` belongs inside it
   (step 3). The eviction clear is a separate site: see item 8.
4. **Paths and numbers.** The task-facing data file is
   [`src/tasks/kernel-data.inc`](../../src/tasks/kernel-data.inc). The callback's deadline must
   lie after the sprite commit's own (`SPR_COMMIT_DEADLINE` = line 30,
   [sprite.inc](../../src/kernel/sprite.inc)) and before line 51.
5. **Space is not the blocker, but the numbers have moved.** ~55 B of code fits the **224 B**
   run beside the core, `$0EC0-$0F9F` (`verify-map`'s `core run 0EC0` check), which is also
   R4's most likely home, so decide between them (or put one of them in the 149 B `$1BC3`
   run or the 73 B boot tail at `$CCC3`). The **published data has no 3-byte home left**:
   `$401E-$401F` is the only hole in the `$4000` block and it is 2 bytes. It is enough — see
   item 7.
6. **No task uses it today.** No task writes `$D011`/`$D016` fine scroll, and no task pokes a
   colour register directly — `kSetGfxColor` is the only path that reaches `$D020-$D023`, and
   only `basic` uses it (the border, once). The tasks that pace to the frame (`edit`, `godzi`,
   `ipctest`, `mtest`) poll `sprFrameCount` and work. So the callback option pays off only with a
   new consumer; the fine scroll is the one worth building, and the colour path (item 12) is
   already live.
7. **Two published bytes are enough, and `Hi = 0` is a safe "nobody".** No task's code can
   live below `$0100` (the pool is `$5300-$C3FF`, a fixed task origin is `$0800` or above,
   and a callback cannot be ZP), so `vblAddrHi == 0` unambiguously means "not registered".
   That fits `$401E-$401F` exactly, with the same write discipline the sketch describes
   (`Lo`, then `Hi`; unregister by clearing `Hi`). Per-task `taskVblLo/Hi` arrays would be
   architecturally cleaner still — they would kill the slot-reuse hazard outright — but the
   per-task array block has **no slack**: arrays end at `$42DD`, then `cmdArgsBuf`
   (`$42DE-$4303`) and `freeList` (`$4304-$430F`), and `dynload` is `.pc`-anchored at
   `$4310`. Two 24-byte arrays would push the loader band: a relocation for a feature that
   needs two bytes.
8. **The eviction path frees the code *before* it says so.** The sketch clears at the
   `TA_SWAPPED` store, but `dlEvFreeSingle` calls `freeFromPool` at
   [dynload.inc:1273](../../src/kernel/dynload.inc#L1273), then `dlEvLibs`, then
   `dlSwapMalloc` (a multi-DMA operation), and only then does `dlEvSwapOrKill` store
   `TA_SWAPPED` at [dynload.inc:1332](../../src/kernel/dynload.inc#L1332). For that whole
   stretch `taskState` still reads ALIVE with the pages already free, so `vblForget` has to
   run **before the free**, not at the state store. (Kill and exit are already safe in this
   respect: `sysKill` stores `taskState = 0` at
   [syscall.inc:547](../../src/kernel/syscall.inc#L547), before `dynFree` frees anything in
   the cascade.)
9. **A thread child frees nothing, so the `scSetAlive` clear is mandatory.** A thread child
   has no dyn entry, so `dynFree` returns through `dfNotFound` (`sec`/`rts`) and releases no
   pages; its registration therefore outlives its death untouched. Without the clear in
   `clearKArgShadow`, a recycled slot would start ALIVE holding the previous occupant's
   address.
10. **A warm reboot must clear it too.** `start:` leaves kernel data alone, so a stale
    `vblAddr` would point into a pool the fresh bitmap calls free — the same shape as the
    library-table and instance-buffer resets. `warmBootReset`
    ([warm-boot-reset.inc](../../src/kernel/warm-boot-reset.inc)) is the place, next to
    `warmSpriteReset`, and its own run at `$181D` is full, so the clear has to be a `jsr` to
    another run exactly as `warmClearBufRecs` already is.
11. **Colours do not leak between owners; the mode and fine-scroll bits do.** Every switch
    already re-applies the incoming task's `taskGfxBorder`/`Bg0/1/2` and the surface's mode
    bits ([gfx.inc:222-235](../../src/kernel/gfx.inc#L222)), and re-asserts `$D018`. But
    **nothing in the tree ever writes bits 0-3 of `$D011` or `$D016`** — the fine scroll *or*
    the 38-column / 24-row bits a scroller would use to hide the ragged edge. So whatever a
    callback or shadow leaves in those bits survives into the next owner's picture,
    permanently, because nothing resets it. The reset is cheaper folded into the
    read-modify-writes already there than as a new block: `and #$f0` before the `$D011`
    `ora #$30` (+2 B), `and #$e0` before the `$D016` MC `ora #$10` (+2 B), the standard path's
    `and #$ef` becomes `and #$e0` (+0 B, and it now clears CSEL too), and the blank path takes
    both (+4 B) — **~8 B across four sites**, against 16 B for one block at `dgsDone`. ⚠️
    Clearing bit 3 as well is deliberate: `RSEL`/`CSEL` are 0 on every surface today, so a
    scroller's 38-column setting must not outlive it.
12. **The colour half of the problem has no consumer state to add at all.**
    `kSetGfxColor` already stores the per-task colour byte *and* writes `$D020,x` immediately
    when the caller owns the display
    ([gfx.asm:2637-2642](../../src/libs/gfx.asm#L2637)) — so a colour change **tears today**,
    in the one thing tasks actually do with these registers. The retained "what should be
    displayed" value is already the per-task array the switch re-applies. See option B1.
13. **Registering through a call is cheaper to get right than it looks.** `SYS_VBLHOOK = 14`
    is the next free number after `SYS_SLEEP` (13), so nothing shifts: `SYSCALL_COUNT` 14 →
    15 and one `.word` in `syscallTbl`. The dispatcher opens with `sei`, so the `Lo`/`Hi` pair
    is atomic and no ordering rule reaches task authors; the handler takes the slot from
    `curTask`, so a task cannot register for another or validate its way past the display
    check. Cost: 2 B of table plus ~20 B of handler, against 0 B for direct writes that move
    the ordering rule into every caller and validate nothing. (The inert syscall slots 8 and
    9 are spoken for as ABI placeholders — do not reuse them.)
14. **Line 0 is not on time either.** The kernel's raster IRQ is masked by the same `sei`
    windows V2 lists: `printChar` holds interrupts off for its whole 715 cycles, and its
    scroll for an estimated 15-20k cycles -- most of a frame. While any task prints and
    scrolls, the line-0 dispatch arrives late, the deadline skips it, and the frame keeps
    the previous values. Skipping keeps every option tear-free, but B2's fine scroll (and
    A's callback) **stutter whenever anything prints**; B1 only delays a colour change by a
    frame. The skip rate under load has to be measured (question 11), and a scroller that
    prints its own status text will see it.
15. **B1 and B2 could run from V2's NMI instead.** They only copy bytes into VIC registers --
    no kernel state, no calls -- so they are safe in NMI context. Timed in the bottom border
    (lines ~251-311), they would apply on time through every `sei` window, with a longer safe
    window than "after line 0, before 51"; only REU transfers (CPU halted) would still delay
    them. That makes V2's frame timer the frame-boundary service, with the raster IRQ keeping
    the sprite commit alone -- and it reverses the order of the work (V2's timer first). The
    callback (A) gains nothing from it: its NMI-context rules would be stricter still.
16. **B2's shadow covers bit 3 as well.** A scroller hides the ragged edge with the
    38-column (`$D016` bit 3) and 24-row (`$D011` bit 3) settings, so the shadow carries bits
    0-3, and item 11's hand-over reset clears the same four bits.

*Three ways to deliver it* (they share the same dispatch point — inside the raster branch of
`irqHandler`, after `jsr rasterCommit`, with `I=1` — and differ in what the frame boundary
applies):

**A. A callback** (the design above). The task registers a code address; the IRQ `jsr`s it.

**B1. Apply the colours the kernel already keeps.** No registration, no new data: at line 0
the IRQ re-applies `taskGfxBorder`/`Bg0/1/2[kbFocus]` to `$D020-$D023`, ~24 B. Every
`kSetGfxColor` becomes tear-free with **no task change and no ABI**, and the immediate
`sta $D020,x` in `gfx.lib` can then go (it becomes redundant one frame later). ⚠️ It changes
one contract: a task that pokes `$D020` directly would be overridden 50 times a second. No
task in the tree does (only `kSetGfxColor` paths), and the kernel already owns these
registers on every switch, so documenting "the kernel owns `$D020-$D023`" is consistent —
but it is a behaviour change and belongs in `limitations.md`.

**B2. A fine-scroll shadow.** Two published bytes — `vblD011`/`vblD016`, the fine-scroll
and 38-column/24-row values the owner wants — applied to bits 0-3 at line 0 (finding 16), ~30 B. No code execution, so the
whole stale-pointer class of hazards (items 1, 2, 8, 9, 10) simply does not exist; the worst
a stale value can do is shift the picture by up to 7 pixels for one frame. It still needs the
hand-over reset of item 11, and the shadow must be cleared with it.

| | A. callback | B1. colours | B2. fine scroll |
|---|---|---|---|
| New published data | 2 B (`vblAddr`) | none | 2 B (`vblD016`/`vblD011`) |
| New code | ~8 B inline gate + ~40 B dispatch + ~15 B forget | ~24 B | ~30 B + clear |
| Can execute freed code | **yes, if any clear is missed** | no | no |
| Clear sites | 3 + warm reboot + the free-ordering fix (items 8-10) | none | 1 (with item 11's reset) |
| Interacts with `BRK` and RUN/STOP+RESTORE (items 1-2) | yes, both need new flags | no | no |
| Covers colour tearing | yes | **yes** | no |
| Covers fine scroll | yes | no | **yes** |
| Covers arbitrary work in vblank (band hide, DMA, player step) | **yes** | no | no |
| Per-frame cost | ~30 gate + up to ~300, and +4 when nobody registered | ~30 every frame with a display owner, +4 with none | ~15 with a shadow set, +4 with none |
| Needs a new consumer built | yes | no | yes |

**Recommendation.** B1 first: it is the smallest, it has no ABI and no hazard, and it fixes a
tear that exists today. B2 second: same shape, covers the reason V1 was filed. A only if a
real consumer needs to *run code* in the blank — and by then the two B halves will have proved
the dispatch point and the hand-over reset. Note that names should follow the choice: if B1
and B2 are what ships, this item stops being "a callback" and becomes "a frame-boundary
service for the display owner".

*Smooth scrolling, the consumer V1 would be built for:*
- The VIC shifts the whole picture by 0-7 pixels (`$D016` bits 0-2 horizontally, `$D011`
  bits 0-2 vertically). That **fine** part is V1's job: one write per frame in the vertical
  blank, never torn. Every 8 pixels a **coarse step** moves the bitmap (8,000 B) and the
  colour matrix (1,000 B) by one cell and resets the fine offset. The coarse step is the hard
  part.
- **No double buffer in the current layout.** The VIC shows bank 0 (bitmap `$2000`, matrix
  `$0400`); the only other bitmap position in that bank is `$0000`, which is zero page and the
  stack. Drawing into a second buffer and flipping would mean moving the display to another
  VIC bank -- which is the task pool -- and the kernel's sprite slots would vanish. So the
  step has to be done in place.
- **An in-place step through the REU** is two transfers of 8,000 B (out and back), ~16k
  cycles or ~250 of the frame's 312 lines, plus the matrix. Racing the beam from the bottom
  border just about fits, but the kernel's only raster interrupt is at line 0, and any task's
  `sei` window or REU transfer delays the start. Doing the step inside the callback would
  keep interrupts off for most of a frame and stall the tick (and the music).
- **Options, cheapest first:**
  1. *Accept an occasional torn frame.* V1 does the fine scroll; the task does the coarse
     step itself every 8 frames, in its own context, timed from `sprFrameCount`. Most steps land
     cleanly; a delayed one tears for one frame. Needs only V1 -- the obvious first demo,
     and it measures how often a step lands late.
  2. *A REU "camera".* Keep a picture (or text) larger than the screen in the REU and DMA the
     visible window in at the new offset on each coarse step. Same cost as option 1, but the
     task scrolls over a world bigger than the screen -- what a scrolling game wants.
  3. *Part of the screen only* (a ticker, a game field). Needs a split at a visible line,
     which the raster IRQ cannot time. [V2](#v2-raster-splits-through-a-cia-2-nmi)'s NMI
     splits can, so a fixed status line over a scrolling field becomes possible once V2 is
     in.
- **Kernel work any option needs, besides V1 and the corrections above:** deciding the rule for
  the 38-column / 24-row bits (`$D016` bit 3, `$D011` bit 3) that hide the ragged edge while
  scrolling -- the kernel owns these surface bits today (they are 0 everywhere), so a scroller
  may either leave them to the kernel or own them through V1; and resetting bits 0-3 of both
  registers on a display switch (item 11 prices it at ~8 B folded into the read-modify-writes
  already there), so another screen never inherits the offset.

*Verification, whichever option is chosen:*
- **py65** (`tests/py65/`): the dispatch is testable without VICE. Poke `kbFocus`, the
  registration and `taskState`, point `vblAddr` at a hand-built stub in the machine's RAM
  that bumps a counter and `rts`, set `$D012`/`$D019`/`$DC0D`, `jsr irqHandler`, and assert
  the stub ran — then that it does **not** run with `Hi = 0`, with `kbFocus` on another slot,
  with the owner `TA_DEAD`/`TA_SWAPPED`, or with `$D012` past the deadline. For B1/B2 the
  same harness checks the bytes written to `$D020-$D023` / `$D011-$D016`. Add the
  `vblForget` cases: a recycled slot, an eviction, a thread child's slot, and a warm reboot.
- **cycles** (`tools/measure-cycles.py --only irq`): two ceilings, "line-0 path, nothing
  registered" (must stay within a few cycles of today) and "line-0 path, registration live",
  plus the `--only scroll` window the questions below ask for.
- **skip rate** (finding 14): count applied frames against `sprFrameCount` over a few seconds
  while another task prints continuously, so the stutter under load is a number, not a guess.
- **VICE** (`tests/vice/`): a tear is not measurable from one framebuffer read, so check
  *behaviour* instead — a callback or an applied shadow should advance a counter at **~50/s,
  not ~59/s** (the tick's 59.2 against the display's 50.1 is the discriminator); a
  before/after framebuffer diff proves the register was applied; and a post-`exit` /
  post-F-key screen compared against a baseline proves the bits were handed back. That last
  one is the check that catches item 11. Two scenes are worth the run: the demo task (a
  callback stepping `$D016` bits 0-2 to scroll a pattern, with a second task printing and a
  `granim` film in the background — frames may skip, never tear) and a `kSetGfxColor` border
  change, which tears today.

*First part, done (2026-12-11): B1, the hand-over values and the measurements.*
- **B1, applied on change.** `kSetGfxColor` stores the colour and sets `gfxColorPending`
  (`$0FCA`, published); the frame service (`nmi.inc`) writes the display owner's four colours
  before the picture and clears the flag, and a late frame keeps it. A direct `$D020` write
  (BASIC's `POKE 53280`) stays until the next colour call or display switch. `gfx.lib`'s
  immediate write is gone (questions 1 and 10).
- **Finding 11 was wrong on one point.** The kernel never writes bits 0-3 of `$D011`/`$D016`,
  so they hold the KERNAL's values -- `$D011 = $3B`, `$D016 = $C8` in VICE: 25 rows (RSEL),
  40 columns (CSEL), Y fine scroll **3** -- not 0. Clearing them would have shrunk and
  shifted the picture. The mode switch now writes `$3B` and `$08`/`$18` whole
  (`VIC_D011_BITMAP`, `VIC_D016_HIRES`/`_MC`), which also saved 15 B.
- **A raster bug, fixed.** `irqHandler` tested `lda $d019 / beq`, and bits 4-6 of `$D019`
  always read 1, so the raster branch ran on every interrupt: every 59.2 Hz CIA tick also ran
  `rasterCommit` (mid-frame) and bumped `sprFrameCount`, which counted ~109 a second instead
  of 50. It now tests bit 0 and acknowledges with `$01` (+2 B, +2 cycles on the tick path;
  the ceilings say why). Every `frameCount` user was written for a true 50.1 Hz frame and
  now runs at its designed speed; checked in VICE at 200% with `speed 200` (`sprdemo`,
  `godzi`, `gortris`, `grknoid`, `granim`, `musedit`).
- **The measurements** (question 11, finding 14). `measure-cycles.py --only scroll`:
  `printChar` wrapping off the last row keeps interrupts off for **20,006 cycles** with a
  full-screen region (2,356 CPU + 17,650 REU), more than a whole PAL frame (19,656); 11,366
  for 13 rows, 3,446 for 2. In VICE at 100%, with the fix, over 4 s: idle shell -- 0 late
  frames; BASIC printing and scrolling non-stop -- **~13% of frames late** for the sprite
  commit (past line 30), 1-2% of raster interrupts lost outright, and **3-6% of CIA ticks
  lost** (one scroll covers more than a tick period, so the music slows slightly while text
  scrolls).
- Kernel free: 704 -> 661 B (30 pockets): the colour apply 47 (now inside `frameService`),
  the IRQ test 8 + 2, the flag 1, less the 15 the mode switch saved. `TASK_ABI` 5 (`gfx.lib`
  needs `gfxColorPending`).
- Tests: `tests/py65/frame_service.py` (15 checks; fails with the old `$D019` test), the
  broad VICE session (frame counter 0.85 per tick, hand-over values after a switch with
  scroll bits set), `tests/vice/basic.py` (`PEN0` reaches `$D021`, a `POKE 53280` stays).

*Second part, done (2026-12-11): B2, built as [V2](#v2-raster-splits-through-a-cia-2-nmi)'s
part 3.* The fine scroll runs from V2's NMI, not at line 0 (question 12); published bytes, not
a syscall; both directions (question 4); two demos, a text scroller and a bitmap picture
(question 5); the coarse step is demo code (question 7).

*Third part, done (2026-12-11): A, the frame hook, with every task's frame state its own.*
B2's fine scroll and A's hook are per task: four published tables, one byte per slot, and
the NMI applies the **displayed** task's. Any number of tasks scroll at once, and switching
screens brings each one's own state with it.
- `frame-state.inc`: `taskFineD011` `$0AA0` and `taskFineD016` `$0AB8` (pinned below
  `osName`), `taskHookLo` `$FFA5` and `taskHookHi` `$FFBD` (0 = no hook), and `fscVec`.
  A task writes its own entries at any time; the hook as Hi = 0, Lo, Hi (question 2: direct
  writes, no syscall).
- `frameScroll` (`frame-scroll.inc`, 72 B at `$CCC3`): the displayed task's fine bits (the
  standard ones with nothing displayed), then, if it is ALIVE, PAUSED or SLEEPING (question 3:
  paused tasks keep their hook, their code is resident) and has a hook, `cld` and a jump
  through `fscVec`. `frameService` writes the colours first and jumps to `frameScroll` last,
  so a hook never delays the kernel's writes. The merges into `$D011`/`$D016` use an `eor`
  mask (no scratch byte), clearing `$D011` bit 7 after it.
- Stale state: `fineReset` puts a slot back to the standard values and no hook when a task is
  spawned into it (`clearKArgShadow`) and when eviction swaps or kills it (`dlEvSwapOrKill`,
  through `fineResetEv`: a restored task starts again elsewhere). Exit and `kill` move the
  display before freeing code, and the state test skips dead and swapped tasks, so no path
  calls into freed pages.
- The tables could not live in the REU: the NMI reads them every frame and must not touch
  the REU (it can land inside a transfer's set-up or between its pieces). Keeping only the
  displayed task's copy resident would need a syscall for every change.
- A crashing hook kills whichever task was interrupted, and a looping one hangs the machine
  (question 8: documented, no guard -- the smaller dispatch).
- The contract (kernel.md, *Frame state*): VIC registers and its own bytes; no kernel calls,
  zero page, `kArg`, REU or CIA; at most 4 bytes of stack; about 500 cycles; skipped on frames
  the screen is elsewhere or the NMI was late.
- Found on the way: `syscall.inc` asserted `frame-timer.inc` and `reu-run.inc` against `$0FA0`
  after `clearKArgShadow` had moved down; they now assert against its label.
- Kernel free 374 -> 253 B, 29 pockets (the tables 96 + 2, `frameScroll` +14, `fineReset` 19,
  the loader block's last 3 bytes for the eviction reset). `TASK_ABI` 7.
- Tests: `tests/py65/frame_service.py` (50 checks: the displayed task's bits and hook only,
  the five task states, a late frame, decimal mode, the resets leaving other slots alone,
  every slot standard at load; without the `cld` and the state test the matching checks
  fail), `tests/vice/frame-hook.py` (the shell's and `spirog`'s hooks, each counting every
  frame while its task is displayed and none while the other's is), `fine-scroll.py` (the
  demos, and `ticker` and `pan v` scrolling at once, each keeping its own state across
  switches), `verify-map`, the alias check, the py65 suite, the cycle ceilings.

*Questions to answer before implementing, and how each was settled:*
1. **A, B1, B2, or a combination** (B1 + B2, with A later if a consumer needs code)?
   **Answered: all three, in the order the item planned them** -- B1 first, then B2 and A (the
   second and third parts).
2. If A: **syscall** (`SYS_VBLHOOK` = 14, `SYSCALL_COUNT` 14 → 15; the dispatcher's `sei`
   makes the `Lo`/`Hi` write atomic and the kernel can take the slot from `curTask`) or the
   sketch's **direct byte writes** (smaller, but the ordering rule is the task author's
   problem and nothing validates the writer)? **Answered: direct writes**, to the task's own
   entry in the per-slot tables; the tables made a registration call unnecessary.
3. **Paused owners**: a paused task keeps its code, so its callback is safe to run — should it
   (`sysPause` does not free pages, and the picture is still on screen), or only ALIVE and
   SLEEPING as the sketch says? **Answered: it should** -- ALIVE, PAUSED and SLEEPING all
   run; only dead and swapped-out slots are skipped (`hookRun`, `and #%00000011`).
4. Horizontal, vertical, or both? (B2's two bytes suggest both.) **Answered: both** --
   `taskFineD011` and `taskFineD016`, and `ticker`/`pan` each demo one axis and both.
5. The first demo: a whole-screen text scroller (e.g. horizontal, in 38-column mode), or a
   bitmap picture? **Answered: both, and more** -- `ticker` (horizontal, then vertical with
   `v`), `pan` (a 640 × 400 bitmap), and `bars` for splits alone.
6. Is an occasional torn frame acceptable for the first version (option 1), or must it never
   tear? **Answered: accepted for the coarse step, and counted** -- the fine scroll and the
   colours never tear; a coarse step writes each row behind the beam and the demos count the
   steps that still lose the race (`TK_LATE`, `PN_LATE`).
7. Should the REU camera (option 2 in the smooth-scrolling list above) be a kernel/library
   service, or code in the demo task? **Answered: demo code** -- `pan` reads its own file
   through `kReuDmaRange`.
8. A crashing or hung callback: kill the display owner (needs the flags in items 1-2), or
   document it and keep the dispatch smaller? **Answered: documented**, no guard -- a `BRK`
   in a hook kills whichever task was interrupted and a looping hook hangs the machine
   (kernel.md, *Frame state*).
9. Core part 1 run (`$0EC0-$0F9F`, 224 B): V1 or R4 — which one gets it, and where does the
   other go (`$1BC3`'s 149 B, or the `$CCC3` boot tail's 73 B)? **Answered: neither** -- the
   tables took `$0AA0` and the `$FFA5` band, `frameScroll` took `$CCC3`, and the core run
   itself went to the frame timer and `reuRun`.
10. For B1: is overriding a direct `$D020` poke acceptable (the kernel owns the four colour
    registers, tasks use `kSetGfxColor`), and should the now-redundant immediate write in
    `gfx.lib` be dropped in the same change? **Answered: apply on change (a POKE stays), and
    the immediate write is dropped.**
11. Before starting: add `--only scroll` to `measure-cycles.py`, so the scroll's interrupts-off
    window is measured rather than estimated -- it sets the skip rate of finding 14.
    **Done: 20,006 cycles for a full-screen scroll; ~13% of frames late while text scrolls.**
12. Where should B1/B2 run: at line 0 in the raster IRQ (V1 alone, skips frames under
    printing), or from V2's NMI in the bottom border (finding 15: on time, but V2's timer
    comes first)? With the measurements: at line 0, a fine scroll stutters on about one
    frame in eight while any task scrolls text, and is clean otherwise. **Answered: from the
    NMI** -- B2 and A were built after V2 part 1, and B1's colour apply moved there with them.

### V2. Raster splits through a CIA #2 NMI

- [x] Implemented and tested.

**Problem.** A task cannot change a VIC register at a chosen **visible** line -- a colour
bar, a status line in another colour, a fixed band over a scrolling field. The kernel owns
the raster IRQ at line 0, and running further raster IRQs for tasks does not help: an IRQ is
blocked by every `sei` in the kernel, and those windows are long and frequent. The analysis,
kept from when this was filed under "not worth doing":

**Raster interrupts for tasks at visible lines** (colour splits, mode splits, sprite
multiplexing). Wiring them up is easy: the kernel owns the raster interrupt and could run
a table of (line, routine) pairs for the display owner for ~80 B. What cannot be had is
running them **on time**. On PAL a line is 63 cycles, and three things delay interrupts:
- the timer tick (IRQ prologue plus `switchTask`, measured 197 + 162-1,268 cycles):
  ~6 lines on a tick that stays on the same task, ~23 on one that really switches, on
  about 1 frame in 10, because 59.2 ticks drift against 50.1 frames;
- kernel calls that run with interrupts off, e.g. `printChar` for its whole 715 cycles:
  up to ~11 lines per character, continuously while any task prints;
- REU transfers, which halt the CPU so no interrupt is taken: ~32 lines for `granim`'s
  2,000-byte chunks, ~160 for a 10 KB screen switch.

A split would jump by 20-30 lines several times a second; cycle-exact effects are out of
the question. Moving context switches into the vertical blank (keeping the CIA only for
counting) would remove the first source but break music: the SID player is a task woken
on every 59.2 Hz tick, and it would get the CPU at most 50 times a second under load.
Items 3-5 only shrink these delays. The one variant that works is a callback in the
vertical blank, where lateness does not show: [V1](#v1-a-vertical-blank-callback-for-the-display-owner).

**Re-checked after items 6, 1, 2, R1-R3 and J2** (the verdict stands, and is stronger):
- a two-task switch is now 1,089 cycles, so a tick that switches still costs ~20 lines;
- `printChar` holds `sei` from its first instruction to its last, **including
  `wrapClamp`'s scroll**: two REU transfers of up to ~6 KB each plus the colour-matrix move,
  an estimated 15-20k cycles (not yet measured), which is most of a 312-line frame. Any
  task that prints and scrolls would make a split miss a whole frame, not wobble by a few
  lines;
- REU transfers from tasks (`granim`, file reads) still halt the CPU.

Making splits work would mean letting the raster interrupt nest inside the tick handler
(the tick DMAs the stack page, so nesting is only safe in chosen windows), shortening every
`sei` section in the print and scroll paths, and splitting long REU transfers. That is a
rework of the scheduler and the screen code, not an item. With the raster IRQ, only
**whole-screen** effects timed from the vertical blank are realistic (V1); the NMI below
sidesteps the `sei` windows instead of shrinking them.

**The keyboard and `sei`, looked at separately** (`measure-cycles.py` on the current tree):

| in the timer tick, interrupts off throughout | cycles | lines |
|---|---:|---:|
| `irqHandler` up to `jsr switchTask`, 2 tasks (includes `kbPoll`) | 211 | ~3 |
| `kbPoll`, no key down (item 5's any-key check) | 97 | ~1.5 |
| `kbPoll`, a key held (plus `scanKeyboardHw`'s 321) | ~420 | ~7 |
| `switchTask`, two tasks, a real switch | 1,089 | ~17 |

- **The keyboard is not the problem.** A `cli` around `kbPoll` and the sleep loop would win
  a few lines at most; the switch cannot run with interrupts on because it swaps the stack
  page.
- **`sei` is the kernel's locking scheme.** About 59 sites in the kernel and 33 in the
  libraries. Most are rare (task load, spawn, `kMalloc`, screen allocation, library load).
  The continuous ones are text output (`printChar`, `printGlyph`, `printCharAt`, `newline`
  and the scroll), the REU copy helpers, `fontGlyph` -- and **every syscall**. They exist
  because kernel code is not re-entrant: `kPtr`, `srcPtr`, the font scratch and the cursor
  are shared by all tasks. Shrinking the windows means a re-entrant kernel, a different
  project.
- **New since R1:** `syscall` sets `sei` on entry and keeps it through the switch, and since
  R1 every idle shell and key wait yields continuously. So the CPU switches far more often
  than once per tick, and with a few idle tasks much of each frame is spent in ~1,100-cycle
  interrupts-off switches. The "~20 lines on about 1 frame in 10" above assumes only the
  tick switches; it now understates the delay.

**What it solves.** Splits at visible lines that stay on their line while tasks print,
yield and switch -- which no raster IRQ can do in this kernel. Independent of V1 (whole-screen
updates in the vertical blank); together they allow smooth scrolling of a field under a fixed
status line.

**The idea.** `sei` masks IRQs only. CIA #2 drives the **NMI** line, which `sei` cannot
block. Its timer A, set to one frame (PAL 63 x 312 = 19,656 cycles) and started once at a
known raster line, then fires at that line every frame whatever the kernel is doing.

**Findings from a first look (to confirm when this is picked up).**
1. **CIA #2 is free.** `init.inc` only disables its interrupts (`$DD0D`, lines 278-279);
   nothing writes `$DD00` (the VIC stays in bank 0) or uses its timers, and there is no
   disk or serial code. Both timers are available.
2. **No drift.** CIA #2 counts the CPU's own clock, so a timer locked once stays on its line.
   The lock is a short `sei` wait on `$D012` at boot, then starting the timer.
3. **Several splits from one timer.** The handler reloads the latch with the period to the
   next event, the periods summing to one frame ("change at line 120, restore at line 250" is
   two events). Timer B is spare as well.
4. **One kernel window to close: `stackDma`'s switch-in half**
   ([scheduler.inc:271-282](../../src/kernel/scheduler.inc#L271)). After the transfer that
   brings the new task's stack in, the code polls the REU and then does `ldx saveSP / txs`
   -- ~15 cycles in which SP still points into the OLD stack, so an NMI pushes 3 bytes inside
   the new task's live stack. Fix: before the switch-in transfer, park SP low (e.g. `$0F`),
   so a push lands in bytes no task uses and the transfer does not cover; ~4 B. The other
   two `txs` (`init.inc` at boot, `lfeRestart` in `libstubs.inc`) are harmless. This also
   removes the same, rarer risk R3's RESTORE has today.
5. **The NMI line is edge-triggered.** If CIA #2's interrupt is not acknowledged by reading
   `$DD0D`, the line stays low and RESTORE goes dead (no new edge). So the handler reads
   `$DD0D` first, on every NMI: the timer bit means a split; no bit means RESTORE, and only
   then does R3's RUN/STOP check run.
6. **Jitter is up to most of a line.** The NMI waits for the current instruction, and on a
   bad line the VIC holds the CPU for 40-43 cycles. A colour split's edge can therefore move
   by up to one line: fine for a band that changes in the border or between text rows, not
   for cycle-exact effects (those need the usual double-interrupt tricks).
7. **REU transfers still delay it -- the `sei` windows do not.** The NMI ignores `sei`, so a
   context switch's ~1,100 interrupts-off cycles cost a split nothing; only the CPU halt of
   an REU transfer does (the REU holds the bus, and the NMI waits with everything else).
   - *The switch's own transfers are small:* the used part of the stack page, the 16-byte
     switch block, the task's declared ZP window (`zpDma`, up to ~240 B -- `basic` declares
     `$04-$EF`) and two single bytes. At about a byte a cycle that is at most ~4 lines, and
     only when a switch straddles the split's line.
   - *The large ones are the problem:* a screen switch (8 KB bitmap + 1 KB matrix, ~160
     lines), a text scroll (`scrollScreenFocused`: R x 320 B out to the REU bounce buffer and
     back, up to ~7.7 KB each way, ~120 lines each, plus R x 40 for the matrix), and task
     streams (`granim`'s 2 KB chunks, ~32 lines; file reads and task loads). A split that
     falls inside one lands up to 100+ lines late, mid-picture. Step 6 below removes them.
8. **No PAL/NTSC detection today.** The kernel assumes PAL (comments only). The usual test
   (does the raster reach line 311?) is a few bytes of init; NTSC periods are 17,095 cycles
   (65 x 263), or 16,768 on old NTSC machines (64 x 262).
9. **Register rules are stricter than V1's.** A split runs mid-frame while the kernel may be
   changing `$D011`/`$D016`/`$D018` (a screen-mode switch). A split writes only registers the
   kernel never writes (border, background, the multicolour registers) -- or, if it changes
   a kernel-owned one, restores the kernel's value in a later event of the same frame.

**How to implement (sketch).**
1. **Boot:** detect PAL/NTSC, then lock CIA #2 timer A to the frame (wait for the raster line
   under `sei`, load the latch, start the timer continuous) and enable its NMI (`$DD0D` =
   `$81`). Init code: ~30 B, in the 62 B init tail at `$0A92-$0ACF`, which R4 also wants.
2. **NMI dispatch**, in front of R3's handler: read `$DD0D`; timer bit set -> run the display
   owner's split routine (if registered, the owner resident, as V1's state test) and reload
   the latch for the next event; otherwise fall into R3's RESTORE code. ~15 B; the pinned
   `$FFA5` block has 2 B free, so part of R3's code moves to the `$1BC3` run behind a `jmp`.
3. **`stackDma`:** park SP before the switch-in transfer (finding 4).
4. **Registration:** a split table (line/period and routine) owned by one slot, cleared on
   slot reuse (`clearKArgShadow`), on eviction **before** the pages are freed (V1 finding 8:
   `taskState` still reads ALIVE while `dlEvFreeSingle` frees them) and on a warm reboot, and
   inactive while its owner does not hold the display -- the same rules as V1.
5. **Display switch:** restore every register a split may touch when the display changes
   hands.
6. **Transfers that never straddle a split.** Every large transfer goes through a handful of
   kernel primitives -- `reuToC64`, `reuFromC64`, `reuFillC64`, `reuFillReu`, `reuGo` and
   `reuDmaRange`'s transfer step -- and the libraries start none of their own (the only task
   that writes `$DF01` is the boot task). So one shared helper (~35-45 B, replacing each
   primitive's `sta $df01 / jsr reuWait` tail) can issue a long transfer as chunks:
   - **Why it is cheap.** With auto-reload off (the kernel's setting) the REU leaves its C64
     and REU address registers just past the last byte, so a further chunk is only a new
     length and a trigger, ~10-15 cycles. 256-byte chunks add ~750 cycles to a 7.7 KB scroll
     transfer (~5%) and cap a single halt at ~256 cycles (~4 lines, a little more across bad
     lines).
   - **Sized by the time to the next split.** CIA #2's timer A counts down the cycles to the
     next split, and its counter (`$DD04/$DD05`) can be read at any time. Before each chunk the
     helper reads it: far from a split, a full chunk; close to one, a chunk shortened to end
     before it (with a margin for bad lines), or a wait until the NMI has fired. No transfer
     ever overlaps a split, so the transfers add no jitter at all -- what is left is the NMI's
     own wait for the current instruction (at most a line). ~20 B more than fixed chunks.
   - **Off without splits.** One flag, set while a split table is registered: with none the
     helper issues a single transfer exactly as today, so the 5% is paid only while splits are
     live.
   - **What it does not change.** The scroll still runs inside `printChar`'s `sei`, so the
     raster IRQ (V1 at line 0) gains nothing; the chunking serves the NMI -- V2's splits, and
     V1's B1/B2 if they run from the NMI (V1 finding 15).
   - **The switch's own transfers are left alone:** they are short (finding 7).

**The split routine's contract** (as V1's callback, stricter): runs in NMI context, possibly
inside any kernel code including an interrupt handler; touches only VIC registers and its
own bytes; no kernel calls, no zero page, no `kArg`, no REU registers (an NMI can now arrive
between the chunks of a transfer, with the REU registers half set up); a few bytes of stack;
ends with `rts`; short (a few lines' worth of cycles).

**Space.** ~15 B dispatch, ~30 B init, ~4 B `stackDma`, ~55-65 B for the split-aware transfer
helper (step 6), a few bytes of data and the registration clear. The helper fits the 224 B
core run or the `$1BC3` run (149 B).

**Part 1, done (2026-12-11): the frame timer and the NMI frame service.** Decided: the
frame-start work runs from this NMI rather than at line 0 (V1 question 12), PAL and NTSC are
both detected, task splits come later, and B2 gets two demos (a text ticker and a bitmap
pan).
- `frame-timer.inc` (`frmTimerInit`, 99 B at the end of core part 1, `$0EC9`): measures the
  last raster line (PAL 311, NTSC 262, the first NTSC VIC 261), loads CIA #2 timer A with the
  frame less one (19,655 / 17,094 / 16,767), starts it continuous on the fire line (PAL 300,
  NTSC 13 -- the start of the lines no screen shows) and enables its NMI. Measured in VICE:
  the timer stays locked to its line.
- `nmi.inc` (139 B at `$1BC3`, replacing the `$FFA5` handler): reads `$DD0D` once; the
  timer runs `frameService` (B1's colour apply, moved from line 0, on time while the timer's
  high byte is at least `frmOnTimeHi`); RESTORE keeps R3's behaviour; a pushed status with B
  set goes to `irqBrk` (the swallowed-`BRK` trap). It builds `irqHandler`'s stack frame.
- `stackDma` parks SP at `$0F` before the switch-in transfer (finding 4; +13 cycles on a full
  switch, ceilings raised).
- Kernel free: 661 -> 539 B (the `$FFA5` block's 65 B are free again).
- **Late NMIs measured** (temporary counting build, VICE at 100%, 4 s): idle 0%; BASIC
  printing and scrolling non-stop **10-11%** (against 13% for line 0). The REU transfers hold
  the CPU for most of each scrolling frame, which is what step 6 is for.
- Tests: `tests/py65/frame_service.py` (29 checks: the timer on three VICs, the frame
  service's on-time test, the NMI's three paths, the raster test, the SP park); the VICE
  session and `basic.py` (colours through the NMI) pass.

**Part 2, done (2026-12-11): long transfers in pieces (step 6, fixed size).**
- Decided: **fixed 1 KB pieces** (`REU_CHUNK`), not sized from the timer. The frame service is
  on time if the NMI runs within ~1,480 cycles of firing; a 1 KB piece halts the CPU for
  ~1,024 cycles (~1,100 across bad lines), so no piece can make it late. Sizing pieces from
  CIA #2's countdown matters only for task splits at visible lines, and comes with them. An
  F-key screen switch may tear: it hands the display from one task to another, and nobody
  watches that frame.
- `reu-run.inc` (`reuRun`/`reuRunArg`, 77 B in the core run): a transfer of 1 KB or more goes
  as pieces of at most 1 KB, relying on the REU leaving its addresses just past each piece.
  `reuToC64` and `reuFromC64` (the scroll, the screen switch, file reads through
  `reuDmaRange`) trigger anything shorter directly; the fills always go through `reuRun`.
  X and Y are kept, as the primitives' callers expect.
- Cost: a full-screen scroll 20,006 -> 20,832 cycles (+4%: ~40 cycles a piece plus the fills'
  set-up), a 2-row scroll 3,446 -> 3,594. Kernel free 539 -> 450 B.
- **Late NMIs measured** (the same counting build, VICE at 100%, 4 s): idle 0%; BASIC printing
  and scrolling non-stop **0%** (10-11% before).
- Tests: `tests/py65/reu_chunks.py` (108 checks: four primitives at nine lengths -- data,
  pieces, X/Y), `reu_banks.py` (a 16 KB range now 17 transfers), the whole py65 suite; VICE:
  the session, `basic.py`, `musedit.py`, `shell-compact.py`, `shell-history.py`, and `granim`
  streaming its film.
- **To check on the C64 Ultimate:** the pieces rely on the REU advancing its addresses between
  transfers (VICE and the 1750 do). A scroll and a screen switch looking right there confirms
  it; if not, `reuRun` reloads the addresses per piece (~20 cycles more each).

**Part 3, done (2026-12-11): B2's fine scroll and two demos.** Decided: published bytes rather
than a syscall; both demos, a text ticker and a bitmap pan; a generated test pattern; coarse-step
tearing accepted and measured (step 7 below decides whether to do more).
- `frameScroll` (`frame-scroll.inc`), from `frameService` when the NMI is on time: the
  displayed task's low bits of `$D011`/`$D016` from its own entries in the published
  per-slot tables (V1's third part), the standard ones (25 rows, 40 columns, Y 3, X 0) with
  nothing displayed, keeping the rest of each register.
- **The coarse step chases the beam.** The first versions copied the shifted picture at the
  start of the next frame, racing ahead of the beam. Pan's 25 `kReuDmaRange` rows could not
  keep up: the beam overtook the copy on **every** step, at row 4 at the latest. Ticker's
  single 7,992 B transfer kept up alone but tore on 22% of steps beside `spirog`, which delays
  the start. Both demos now copy in the frame that still shows the last fine value, each char
  row only after the beam has drawn it, so the next frame shows the new cells and the new fine
  value (set below the picture by the NMI) together. Each row then has almost a whole frame
  to arrive. Ticker moves its 8,000 B save to the slot into the frame before the step, where
  nothing on screen changes.
- **Writes only while displayed.** The demos write the framebuffer directly, so each row
  tests `kbFocus` with the write under `sei`. Without that, a display switch during a copy put
  rows on the shell's screen (reproduced: the VICE test fails with the guard removed). A
  stopped copy redraws the whole picture once the screen is back.
- **The demos.** `ticker` (horizontal, 38 columns; column 39 is always hidden, so the new
  column is printed there four rows a frame) and `ticker v` (vertical, 24 rows; row 24 is
  hidden only under Y scroll 7, so the new line is built off screen from `gordon.fnt` glyphs,
  six a frame, and copied in at the step). `pan` scrolls a 640 x 400 pattern (`pan.wid`,
  `tools/gen-pan-pattern.py`, 32,000 B) diagonally, bouncing off the edges; `pan h` / `pan v`
  keep to one axis. At an edge an axis holds for one frame, which keeps both axes stepping in
  the same frame: without the hold, the first bounce put the X and Y steps on different
  frames, copies ran back to back and the diagonal tore beside `spirog`. The patterns are
  white on black, so the colour matrix never moves (pan prints a space in every cell first:
  `kClearScreen` leaves the matrix at bg0, black on black).
- **Measured** (`tests/vice/fine-scroll.py`, VICE at 200%, 10 s each): every demo **0 late
  coarse steps** alone and beside `spirog` (about 12 steps a second, so ~120 each).
- Kernel free 450 -> 374 B (30 pockets): `frame-scroll.inc` 58, `clearKArgShadow` +10,
  `frmTimerInit` +5, `nmi.inc` +3.
- Tests: `tests/py65/frame_service.py` (39 checks: the owner's bits while displayed, display
  enable kept off when blanked, the standard bits for another screen or no owner, nothing when
  late, the slot-reuse and boot clears); `tests/vice/fine-scroll.py` (five runs: border modes,
  late steps alone and beside `spirog`, 8 switches to the shell and back with its screen
  intact, the hand-over and exit); `verify-map` (374 B), the alias check, the cycle ceilings,
  the py65 suite, the source gates.
- **Step 7 (provisional): decide whether coarse-step tearing is worth more work.** With the
  chase, a step tears only when the demo is held off the CPU for most of a frame mid-copy;
  measured 0% beside a busy task. Keep as is unless a real scroller shows torn frames. The
  options if it does: a kernel copy helper that chases the beam itself (no task switch
  mid-copy), or copying while preemption is held off.

**Part 4, done (2026-12-11): raster splits for tasks.** Decided: the frame hook is called
again at the lines it asks for (no table, no second address); the line is converted in the
kernel; transfer pieces wait for a near split (step 6, sized by the timer); two demos, colour
bars and a status band under `ticker`; a split's register changes are the task's to undo.
- **The interface.** The hook runs with X = the event (0 at the frame call, then 1, 2, ...).
  To ask for the next split it stores the line (0-255; NTSC 14-255) in `splitLineLo`/`Hi`
  (`$FFD7`/`$FFD8`, published); `splitArm` takes the request back as it reads it, and a line
  already passed asks for nothing. Splits run only for the displayed task, and stop if the
  display changes hands mid-frame.
- **Timing.** CIA #2 timer B, one-shot. The line becomes a count through timer A, which counts
  the frame down from the fire line: count = A_now - T0 + L x cycles-per-line (a shift-and-add
  multiply; T0 and the cycles per standard, in `frame-timer.inc`). The frame NMI stays on
  timer A untouched, so a bad request can never cost the frame its sprites, colours or
  `frameCount`. T0 carries the NMI's measured lead (4 lines less 40 cycles), so the hook
  starts at the beginning of its line.
- **Transfers.** `splitGate` (in `reuRun` and the primitives' short path): while timer B runs,
  a piece waits if the split is under 1,280 cycles away. ~21 cycles a piece with no split
  armed; the scroll ceilings rose by that (a full-screen scroll 20,832 -> 21,316, +2%).
- **Space: one 160-byte block, by moving four small routines into pockets that fit them
  exactly** -- `fontGlyph` to `$1775`, `clearSlotShadows` to `$CF82`, `dlFindMaster` to
  `$0A88`, `dlInstallCursor` to `$52DC` -- so `frame-split.inc` (`timerNmi`, `hookRun`,
  `splitArm`) fills `$FB9F-$FC3E` up to the gfx scratch pin. `frameScroll` lost its hook
  code to `hookRun`, which made room for `splitGate` beside it. Kernel free 295 -> 101 B in
  26 pockets; the chain tail has no growth room left. `TASK_ABI` 9.
- **Measured** (VICE, `tests/vice/raster-split.py`): splits asked for at lines 60, 100, 150,
  200 and 240 reach the hook on that line or the one before, on the idle shell and on BASIC
  printing and scrolling non-stop. With `splitGate` disabled, about one split in ten under
  BASIC lands 2-16 lines late.
- **Splits are on time 8 lines apart or more.** Timer B fires ~4 lines ahead (the NMI's
  entry and dispatch) and `splitArm`'s multiply takes ~2 more after the hook, so a split
  asked for closer than ~8 lines to the current one is already due. At first such a line
  counted as passed and ended the frame's chain (13 splits 8 lines apart a frame, but at 7
  or less only one; and under BASIC's printing a split delayed by a short, ungated
  transfer ended the chain on ~1 frame in 10). Now a line already due fires at once
  (timer B 8), late, and the chain goes on: 13 of 13 every frame under BASIC. The 4 bytes
  came from letting `timerNmi` fall into `splitArm`.
- **Demos.** `bars`: a multicolour screen that is all background, 17 splits a frame recolour
  it and the border in 10-line bands that bounce; each split is asked for a line early and
  the hook waits for `$D012` to reach its line, so the colour changes in the left border
  (written as soon as the hook ran, it changed part-way across the line and flickered). `ticker`'s bottom three rows are a status
  band: a split at row 22 sets 40 columns and X scroll 0, and the NMI restores the fine
  scroll for the next frame's top.
- **Found with it: pan's copy had no margin under load.** Beside `spirog`, a scheduler tick
  during a coarse step's copy handed spirog a whole tick, and the bottom rows finished right
  at their deadline; `splitGate`'s ~12-21 cycles a row tipped them over (25-40% late). `pan`
  and `ticker` now run at priority 5 (`SYS_SETPRIO`), so a tick during their copy keeps them
  on the CPU; every frame's work still ends in a yield. 0 late beside spirog again.
- `splitGate` is called for transfers of 256 bytes and more only: shorter ones hold the CPU
  for under 4 lines, like a task switch's own.
- Tests: `tests/py65/frame_service.py` (the count on three standards, passed and missing
  requests, the timer B NMI and its owner check, the frame hook's request, `splitGate`),
  `tests/vice/raster-split.py`, `frame-hook.py` (its hooks moved to `$FF00`), `fine-scroll.py`
  (reads `$D016` in the scrolling part, above ticker's band), `verify-map`, the alias check,
  the py65 suite, the cycle ceilings.

**Effort.** The timer, dispatch and registration as sketched; step 6 is about a day on top
for the helper and the six call sites with fixed chunks, and half a day more to size the
chunks from the timer. Build it inside V2, timer first, so the chunking never ships without
its consumer.

**Traps.**
- An NMI can land anywhere, including inside R2/R3's own handlers and the IRQ handler: the
  routine must not assume any kernel state.
- A crashing split routine (`BRK` in NMI context) and a looping one need the same handling
  V1's findings describe -- a "split running" flag consulted by `irqBrk` and the RESTORE path.
- The RESTORE path must keep working with the timer running (finding 5).
- **The REU's address carry-on must be confirmed on the C64 Ultimate** before step 6 relies on
  it, not only in VICE. The fallback is to reload the addresses per chunk (~20 cycles more
  each).
- **An NMI can swallow a `BRK`.** If the NMI arrives during a `BRK`'s interrupt sequence, the
  6502 takes the NMI vector with B set in the pushed status, and the handler's `RTI` returns
  past the `BRK`: R2's crash kill never runs and the task carries on into whatever follows.
  With 50 NMIs a second it is rare but real; the NMI handler can detect it (B set in the
  pushed status) and hand over to `irqBrk`. An IRQ hijacked the same way re-fires, because
  the IRQ line is level-triggered.
- **The two NMI sources nest.** A split can interrupt the RESTORE handler and the RESTORE edge
  can interrupt a split. That is safe as long as each reads `$DD0D` once and the two touch
  disjoint state (VIC registers against `breakReq` and the keyboard matrix).

**Questions to answer before implementing.**
1. Which first use: a colour bar demo, or a status line over V1's scrolling field?
2. How many events per frame to support (a fixed small table, or one routine that reloads
   the latch itself)?
3. Registration: published bytes, a new syscall (the next free number after V1's
   `SYS_VBLHOOK`; the inert slots 8 and 9 stay ABI placeholders, V1 finding 13), or a
   library entry?
4. NTSC: detect and support both, or PAL only with a refusal on NTSC?
5. Who restores split registers on a display switch: the kernel (a fixed register list) or
   the owner? (With V1's B1 in, the four colour registers are re-applied from the per-task
   colours at every frame start already, which covers the colour half.)
6. Init space: V2's ~30 B or R4 in the `$0A92` tail (62 B), and where does the other go?

**Verify.**
- A demo task with two splits (background colour at two visible lines): steady, edge wobble
  of at most one line, while another task prints continuously and two idle shells yield.
- RESTORE+RUN/STOP still breaks a task with the timer running; RESTORE alone does nothing.
- F-key away and back: the split stops and resumes; the other screen shows no leftover
  colour. `kill` the task, `run` another into the slot: nothing stale runs.
- A stress run of task switches with the timer running: no stack corruption (finding 4).
- **Chunked transfers (step 6), py65:** each primitive gives byte-identical results chunked and
  whole (C64 to REU, REU to C64, both fills, a bank crossing in `reuDmaRange`), and the
  longest single halt per primitive is measured (`measure-cycles.py`), with ceilings.
- **Chunked transfers, VICE:** the two splits hold their line while another task scrolls text
  past the bottom of the screen and `granim` streams a film, and an F-key screen switch does
  not move them.

**Done when** a registered task gets splits at visible lines that hold while other tasks
print and switch, RESTORE still works, and no slot reuse, kill, eviction or display switch
can run a stale split.
