# Overlays for relocatable tasks — implementation plan

> Item P1 of [future-improvements.md](../future-improvements.md). A general facility: any
> relocatable task can keep code it runs rarely in the REU and bring it into a window in its
> own image when it is needed. This plan builds the facility, proves it on a test task and
> documents it; it does **not** convert an existing task. `basic` and `musedit`, the two tasks
> that gate the pool, are worked through as examples of what adopting it would gain.
>
> Every figure is read from the built tree: code sizes and fixup counts from `tasks-out/*.bin`,
> group sizes from `tools/assemble-tasks.sym` against each task's own sources, pool figures from
> `tools/check-pool-budget.ps1`, cycle costs from `tools/measure-cycles.py`. Figures marked
> *estimate* are worked out, not measured; Phase 2 measures them.

## Contents

- [What an overlay buys, and what it does not](#what-an-overlay-buys-and-what-it-does-not)
- [The options](#the-options)
- [The design in one page](#the-design-in-one-page)
- [Which tasks can use overlays](#which-tasks-can-use-overlays)
- [What the investigation established](#what-the-investigation-established)
- [File format](#file-format)
- [The overlay manager](#the-overlay-manager)
- [Entering an overlay](#entering-an-overlay)
- [Leaving an overlay without returning](#leaving-an-overlay-without-returning)
- [Build pipeline](#build-pipeline)
- [Rules an overlay must follow](#rules-an-overlay-must-follow)
- [Cost model](#cost-model)
- [Worked examples: `basic` and `musedit`](#worked-examples-basic-and-musedit)
- [Phases](#phases)
- [Tests](#tests)
- [Decisions to make](#decisions-to-make)
- [Risks](#risks)

---

## What an overlay buys, and what it does not

The pool is 115 pages. While a task is alive it holds its code pages, its eager libraries, every
lazy library its code has called and its `kMalloc` blocks. Whatever the task holds is gone for
every other task, and a task whose code needs one more page needs it as part of one contiguous
run.

An overlay is the only mechanism in the system that lowers a task's **peak** footprint: code
that runs rarely stays in the REU and is copied into a *window* inside the task's code image
when it is needed, so the image shrinks by the overlays' size less the window's. The other
levers do not lower the peak:

| Lever | Why it does not lower the peak |
|---|---|
| Making a library lazy | A lazy library is loaded at its first call and then **held until the task dies** (`check-pool-budget.ps1` counts it as live). A task that uses it needs its pages either way. |
| Moving a buffer to the instance buffer | Instance buffers come from the **data heap** at `$1D40-$1FFF`: 704 B shared by every running task (`musedit` alone takes 255). It is not room a task can take pages from. |
| Moving a buffer to `kMalloc` | A `kMalloc` block is pool pages. The code image shrinks and the footprint does not. |
| Shaving bytes | Worth doing first (O7), but bounded: a task's code is what it is. |

So the facility is for any task whose code is bigger than what it runs at any one time: an
editor with rarely used dialogs, a game with separate title, play and score code, an
interpreter with statements most programs never reach. Today the two biggest tasks are within
their margin (`basic` ten pages, `musedit` six), so nothing is blocked; the facility is headroom,
built and proven before a task needs it.

## The options

| | A. Task-side, appended to the `.tsk` | B. Task-side, a separate `.ovl` file | C. Kernel-side `kOverlay` | D. Fixup-free overlays |
|---|---|---|---|---|
| Where overlays live | after the task file's fixup table | a file beside the task | either | either |
| Who loads them | the task, through `fsread.lib` | the task, through `fsread.lib` | a kernel call | the task |
| Kernel bytes | **0** | **0** | ~100 B resident, plus a call index | 0 |
| `TASK_ABI`, header page | unchanged | unchanged | unchanged, plus a flag | unchanged |
| Can drift from the code | no: one file, one build | **yes**: two files that `copy`, `del` and `rename` can separate | as A or B | as A or B |
| What a task writes | stubs and one include | the same | stubs only | every absolute reference in an overlay through a resident vector |
| Per-task resident cost | ~230 B of manager | ~230 B | ~60 B of stubs and state | ~230 B, and slower calls |

**A is the recommendation.** It costs no kernel byte, needs no header field, and an overlay
cannot drift from the code it was assembled against. Everything it needs exists: `kReuOpen` and
`kReuReadAt` in `fsread.lib`, the three-assembly fixup derivation, and the task's load page in
`taskHi`.

- **B** gives the same machine with a second file per task that the user and the file commands
  can separate. Its one advantage, an unchanged `.tsk` layout, A also has: the loader and the
  header never see the appended part.
- **C** is rejected: the kernel has no ~100 B run free in the bands that would hold it, and it
  saves each task only its ~230 B of manager.
- **D** is rejected: 6502 code is written with absolute `jsr`/`jmp`/`lda` into itself and its
  task; rewriting every such reference as an indirect call costs bytes and cycles in exactly the
  code being moved.

**Where the manager lives** is a second choice inside A:

| | A1. A shared include, assembled into each task | A2. A lazy library, `overlay.lib` |
|---|---|---|
| Resident cost | ~230 B in each task that uses it | 1 pool page while any user is alive, ~30 B of call set-up per task |
| Per-task state | in the task's image | in a block the task passes by pointer (a library has no per-task data) |
| REU access | `fsread.lib`'s `kReuReadAt` | **none allowed**: a library may not call another library's entries (`check-lib-declares.py` fails the build), and the kernel keeps no resident partial-file read |
| Kernel bytes | 0 | a library id, its descriptor rows, a `LIB_CALLS` index |

**A1 is the recommendation.** A2 would need its own REU reader, and saves bytes only once
three or more tasks use overlays at the same time.

## The design in one page

1. **Overlays live at the end of the task's own `.tsk` file**, after the fixup table's `$FFFF`
   sentinel. The loader reads the header, the code and exactly *fixup count* fixups; it never
   looks at the file's length, so the bytes after the sentinel are invisible to it.
2. **The window is part of the task's code image**: `WIN_SIZE` bytes at a fixed offset in the
   image, assembled holding overlay 0. It moves with the image by whole pages, which is all a
   fixup assumes, so the loader relocates it like any other code. After a load, or a cold
   restart from eviction, overlay 0 is resident with no extra work.
3. **The task loads its own overlays** through `fsread.lib`, from `src/tasks/overlay.inc`:
   `kReuOpen` on its own file name once at startup (a 5-byte record), then `kReuReadAt` for an
   overlay's body and fixups.
4. **Relocation uses the task's own page delta**: the kernel's `taskHi` (the page the loader
   put the code at) less the code's assembled page. An overlay's fixups use the loader's
   format, 16-bit offsets, here relative to the window.
5. **Entry goes through resident stubs.** A stub makes sure the right overlay is in the window
   (one compare when it is) and enters it. A depth byte refuses to replace an overlay that is on
   the stack; the task's own stack-reset paths clear it, so a non-returning exit cannot leave it
   set.
6. **A build stamp guards the file.** The directory carries a stamp the resident code also
   holds; a task that finds another file under its name runs without its overlays instead of
   jumping into the wrong bytes.
7. **One manifest field turns it on.** The build derives each overlay's fixups with the same
   three-assembly check a task gets, appends the overlays, and refuses an overlay that does not
   fit the window.

## Which tasks can use overlays

| Task | Overlays | Why |
|---|---|---|
| `.tsk` and `.com`, `KF_RELOCATABLE` | **yes** | the facility's case |
| `KF_RE_RUNNABLE` | **yes** | every run loads its own copy, so every run has its own window |
| `KF_NOT_EVICTABLE` | **yes** | never swapped, so nothing changes |
| evictable | **yes** | eviction is a cold restart from the file: the window comes back holding overlay 0, and the manager's state, in the image, comes back reset |
| `KF_REENTRANT` (shared code) | **no** | its instances share one code copy and so one window; one instance changing it under another breaks both. The build refuses the flag with overlays. |
| a task with **thread children** | yes, with rule 3 | a child runs the parent's pages concurrently; nothing a child reaches may be in an overlay |
| a library | **no** | a library is shared by every task that loads it; the build refuses `overlays` on a `kind: "lib"` entry |

An overlay task **declares `LIB_FSREAD`**. A task that does not already use it pays its 2 pages
while alive (it is lazy, loaded by `ovInit`), so overlays are worth it only for a task saving
more than that.

## What the investigation established

- **The loader ignores trailing bytes.** `dynParseHeader` checks the magic, the ABI byte and
  that the fixup table starts at `256 + code_size`; the code DMA and the fixup walk are bounded
  by the code size and the fixup count ([dynload.inc](../../src/kernel/dynload.inc),
  `dlLoadCore`'s `dlcFixLoop`). Nothing compares against the file's size.
- **The build's header check does compare it.** `tools/check-task-headers.py` requires
  `size == 256 + code_size + 2 × fixup_count + 2` and a header page that is zero from the end of
  the fixup trailer to byte 254. An appended part fails the first rule as it stands, and any
  pointer in the header's padding would fail the second. The check learns the appended part
  (Phase 1); the header page is not touched.
- **Eviction is a cold restart.** A swapped task is reloaded from its file and restarted at its
  entry ([writing-relocatable-tasks.md](../writing-relocatable-tasks.md), *Pool*); nothing in
  the window survives a swap, and nothing has to.
- **A task can find its own page.** `taskHi` (`$1883`, one byte per slot, in
  [kernel-data.inc](../../src/tasks/kernel-data.inc)) is the page of the task's code; the loader
  writes it at spawn and `libFailExit` already reads it. With the slot from `SYS_GETTID`, the
  delta is `taskHi[slot] − (code page in the base assembly)`: the origin's page plus one, `$51`
  for the `$5000` origin every task uses.
- **The file record stays valid.** `compact`, the only command that moves files, refuses while
  any task other than the shell is alive (its Pass 0). A file *deleted or replaced* while its
  task runs is not covered by this; the stamp and the risk list are.
- **`kReuReadAt`** takes a record pointer, a 16-bit position and length and a destination;
  returns the bytes read (fewer at end of file, 0 past it); clobbers A, X, Y, `kArg+0..7`,
  `srcPtr` and the kernel's `reuFs*` state ([lib-filesys.md](../lib-filesys.md)).
- **A task's file name is not in its header.** The header holds the task's name (`mousetest`);
  the FS name is the manifest's `fsName` (`mtest.com`). The generator knows both and emits the
  FS name for the task's source (see [Build pipeline](#build-pipeline)).
- **The fixup machinery extends directly.** `gen-fixups.asm` finds a task's fixups by diffing
  the base and shift assemblies and checks them against the third; an overlay assembled with
  `.pseudopc` at the window's address moves with the image in each variant, so the same diff
  finds its fixups and the same check guards them.
- **Fixup density** is ~118 per KB of code in both big tasks (1,824 in `basic`, 2,037 in
  `musedit`): a 1 KB overlay carries ~120 fixups, a 240 B table.

## File format

The `.tsk` (or `.com`) file today, and what the build appends:

```
0       header page (256 B)                    unchanged
256     code body (code_size B)                unchanged; includes the window holding overlay 0
256+C   fixup table (count x 2 B), $FFFF       unchanged
OVD     overlay directory                      appended
        overlay 0 body, its fixups, $FFFF      appended
        overlay 1 body, its fixups, $FFFF      appended
        ...
```

**Where the directory is.** At `OVD = 256 + code_size + 2 × fixup_count + 2`, the byte after the
sentinel. The task computes it at startup from its own header, read with one `kReuReadAt` (code
size at +5/+6, the fixup count in the trailer at +13+name length). No header byte carries it.

**The directory:**

| Bytes | Field |
|---|---|
| 2 | magic `'O','V'`; anything else means "no overlays" |
| 2 | build stamp |
| 1 | overlay count *n*, overlay 0 included (1-255) |
| 2 | `WIN_SIZE`, checked against the manager's own constant |
| *n* × 8 | per overlay: body offset, body length, fixup-table offset, fixup count — 16-bit each, offsets from the start of the file |

**Overlay 0 is stored like the others.** Its bytes are also in the code body, where the loader
relocated them, but reloading it from there would need the slice of the task's fixup table that
falls inside the window, rebased to it. The build writes overlay 0's body and window-relative
fixups again after the directory: the file grows by the window's size, and every overlay loads
through one path.

**The stamp** is a 16-bit value `gen-fixups.asm` computes from the task's code bytes as
assembled. The source declares `ovStamp: .word 0` in the resident code; `gen-fixups.asm` writes
the stamp there and into the directory, the way it writes the header's fixup words today. Any
rebuild that changes the code changes the stamp.

**Limits the build enforces:** every overlay body ≤ `WIN_SIZE`; every fixup offset < its body's
length; the whole file < 32 KB, so the manager's positions are 16-bit and a short read is an
error, not a wrap.

## The overlay manager

`src/tasks/overlay.inc`, assembled into each task that uses overlays. Every label is in a
`.namespace ov` block, so two tasks importing it cannot collide in the one global namespace all
tasks are assembled in. The task provides:

| Symbol | What it is |
|---|---|
| `WIN_START`, `WIN_SIZE` | the window: a label in the resident code and its size |
| `OV_FSNAME` | the task's FS name, emitted by the generator from the manifest |
| `OV_BUF`, `OV_BUF_SIZE` | a buffer for the fixup table, at least 16 B; a chunk is `OV_BUF_SIZE / 2` fixups |
| `OV_HOOK` | *(optional)* a routine `ovEnsure` calls after every change, for task-specific invalidation |

**State**, in the code image, so a load or a cold restart resets it:

| Label | Size | Meaning |
|---|---:|---|
| `ov.res` | 1 | the overlay in the window; assembled as 0; `$FF` = none complete |
| `ov.depth` | 1 | overlay entries on the stack; the guard |
| `ov.delta` | 1 | the task's page delta |
| `ov.ok` | 1 | 0 until `ov.init` has verified the file; every entry refuses while 0 |
| `ov.rec` | 5 | the task file's `kReuOpen` record |
| `ov.dir` | 2 | the directory's file offset |
| `ov.save` | 12 | `kPtr`, `srcPtr`, `kArg+0..7` while a load runs |

**`ov.init`** (once, at startup):

1. `kReuOpen` on `OV_FSNAME` into `ov.rec`. Failure: return with `ov.ok = 0`.
2. `kReuReadAt` the header's first 16 + name-length bytes into `OV_BUF` (the name length is a
   constant of the task's source); `ov.dir = 256 + code_size + 2 × fixup_count + 2`.
3. `kReuReadAt` the directory's first 7 bytes; check the magic, the stamp against `ovStamp` and
   the window size against `WIN_SIZE`. Any mismatch: `ov.ok = 0`.
4. `SYS_GETTID`; `ov.delta = taskHi[slot] − $51`.
5. `ov.ok = 1`. Returns C = 0, or C = 1 when overlays are unavailable, so the task can say so.

*Estimate:* ~90 B, three `kReuReadAt` calls, once per start.

**`ov.ensure`** (A = the overlay wanted; returns C = 0 resident, C = 1 refused or failed; A, X, Y
not preserved — the stub keeps what it needs):

```
ov.ensure:
    cmp ov.res
    beq hit                   ; the common case: 2 instructions
    ldx ov.ok
    beq refuse                ; no verified file
    ldx ov.depth
    bne refuse                ; an overlay is on the stack (rule 1)
    sta want
    save kPtr, srcPtr, kArg..kArg+7 into ov.save
    lda #$ff : sta ov.res     ; from here the window is not a complete overlay
    read the 8-byte directory entry for `want` (kReuReadAt into OV_BUF)
    kReuReadAt: body -> WIN_START; a short read -> fail
    for each chunk of the fixup table (OV_BUF_SIZE / 2 offsets, kReuReadAt):
        for each offset:
            offset >= body length -> fail
            WIN_START[offset] += ov.delta
    ov.res = want
    jsr OV_HOOK (if the task gave one)
    restore ov.save
hit:
    clc
    rts
fail:
    restore ov.save
refuse:
    sec
    rts
```

- **The fixup loop** keeps the window's base in a zero-page pointer and the delta in A's reach:
  the offset's high byte is added to the pointer's high byte, its low byte goes in Y, and the
  byte is `lda (ptr),y` / `clc` / `adc delta` / `sta (ptr),y`. *Estimate:* ~45 cycles a fixup,
  against the kernel loader's ~90 (`dlLoadCore` measures 37,762 cycles for 4 KB and 256 fixups,
  4,592 of them DMA). The pointer is a zero-page pair the task already saves across calls
  (`kPtr`, saved in `ov.save`).
- **Interrupts stay enabled.** The window is private to the task and only its main thread runs
  it, so nothing can execute half-loaded code; each DMA inside `fsread.lib` is atomic on its own.
  A whole-task load holds `sei` throughout; an overlay load must not, or a task's music or
  animation would stall for its length.
- **`ov.res = $FF` while the window is being written**, so a failure or a kill mid-load leaves an
  entry that reloads instead of one that trusts the half-written window.
- **`OV_HOOK`** is for a task whose own state depends on what `OV_BUF` held. A task that lends a
  cache buffer to the manager empties that cache there (see the `basic` example).

*Estimate:* `ov.ensure` ~110 B; the whole include with `ov.init` and state ~230 B.

## Entering an overlay

**A stub per entry point**, from the include's macro `:ovEntry(id, target)`:

```
panelStub:                    ; what the caller or the dispatch table points at
    php
    pha
    lda #OV_PANEL
    jsr ov.ensure
    bcs ovStubFail            ; the task's own failure routine
    pla
    plp
    inc ov.depth
    jsr panelOpen             ; in the window
    dec ov.depth
    rts
```

- A stub **preserves A and the flags** on the way in: a handler may be entered with a character
  or a key in A and the flags of the test that dispatched it. It does not preserve X and Y
  (`ov.ensure` clobbers them on a change); a stub that must, saves them on the stack around the
  call.
- An entry that is a tail `jmp` becomes a `jsr`/`rts` in the stub, one more stack frame, so
  `ov.depth` brackets the call.
- *Estimate:* ~16 B per stub. `ovStubFail` is the task's: report and recover, or report and exit.

**One trampoline for a dispatch table.** Where a task dispatches many entries through one table
(a token table, a key table), every row can point at one resident trampoline, the real table can
move into the window (it relocates with its overlay), and the index is kept in a byte for the
trampoline. The window's first routine, `ovDispatch`, pushes the handler's address from the
in-window table and `rts`es into it. *Estimate:* ~35 B resident for the whole table, against
~16 B a row.

**Calling resident code from an overlay** is an ordinary `jsr`: the reference is a fixup in the
overlay's table. Calling **another overlay** from an overlay is what rule 1 forbids; the guard
refuses it at run time.

## Leaving an overlay without returning

A task can leave an overlay without passing back through its stub: an error that jumps to a
handler, a break key, a warm start that resets the stack. Then the stub's `dec ov.depth` never
runs, `ov.depth` stays set, and every later change is refused.

**The rule:** every path that resets the task's stack also clears `ov.depth` — `lda #0` /
`sta ov.depth`, or `jsr ov.reset`. After a stack reset nothing on the stack can belong to an
overlay, so the reset is exact. The window's content is left as it is: it is a complete overlay,
and `ov.res` still names it.

A task that cannot reach such a path from an overlay (its overlays only ever return) needs
nothing. The overlay report (Phase 0) lists every `jmp` out of a group to a target that does not
return, so a task author can see which paths need it.

## Build pipeline

**The manifest** turns overlays on for an entry:

```json
{ "name": "demo", "source": "src/tasks/dynamic/demo.asm", "origin": "$5000",
  "fsName": "demo.tsk", "kind": "tsk",
  "overlays": [ { "id": 0, "source": "src/tasks/dynamic/demo-ov-title.inc" },
                { "id": 1, "source": "src/tasks/dynamic/demo-ov-score.inc" } ] }
```

**`gen-task-asm.ps1`** emits, for an entry with `overlays`:

- before the task's import, `.var OV_FSNAME = "demo.tsk"` from `fsName`, so the source names its
  own file and the manifest stays the single source of truth;
- each overlay's source in its own segment, in all three variants, assembled at the window:

  ```
  .segment demoOv1 [outBin="../tasks-out/temp/demo.ov1." + variant + ".bin"]
  .pseudopc WIN_START {
      .import source "src/tasks/dynamic/demo-ov-score.inc"
  }
  ```

- a derivation block per overlay in `tools/gen-fixups.asm`.

It refuses `overlays` on a `kind: "lib"` entry, and the task build refuses them on a header with
`KF_REENTRANT` (an `.assert` in `overlay.inc`).

**The window in the source.** The task places the window where it wants it in its resident
code, assembled holding overlay 0:

```
WIN_START:
    .import source "demo-ov-title.inc"     // overlay 0, as assembled in the image
    .fill WIN_SIZE - (* - WIN_START), 0     // the rest of the window
```

All of a task's segments are one assembly, so resident code and overlays see each other's
labels; an overlay's absolute references, to itself or to resident code, become its fixups.
Overlay 0 is the same source imported twice — inline and in its segment — and `gen-fixups.asm`
checks the two are byte-identical.

**`gen-fixups.asm`**, per overlay: the base/shift diff for its fixups; the check assembly for
every fixup and for every other byte's position independence. Then it writes the file: today's
header, code, fixups and `$FFFF`; the directory; the bodies and their tables; the stamp into the
directory and into `ovStamp`. It refuses an overlay longer than the window, an inline window
that differs from overlay 0, and a file of 32 KB or more.

**`check-task-headers.py`** accepts a file longer than `256 + code + 2n + 2` only when the bytes
after the sentinel are a well-formed directory (magic, count, every entry inside the file, every
body within `WIN_SIZE`, every table `$FFFF`-terminated), and lists the overlays in its report.

**`tools/new-task.ps1 -Overlays <n>`** scaffolds a task with a window, `n` overlays, the include
and one stub per overlay, ready to build.

**Unchanged:** the loader; `build-reu.ps1` (the overlays are part of the task's file);
`check-pool-budget.ps1` (it reads the header's code size, which includes the window, and
`fsread.lib` is in the task's `$LiveLazy` row like any lazy library); `tasks-stamp.ps1`.

## Rules an overlay must follow

1. **Never replace an overlay that is on the stack.** While overlay A runs, nothing it calls —
   directly or through resident code — may enter overlay B. `ov.depth` refuses it at run time;
   the overlay sets are chosen so it cannot happen. The trap is resident code that is called
   *from* an overlay and itself enters one: an interpreter's expression evaluator that calls a
   function kept in an overlay, a message routine that opens a dialog.
2. **An overlay holds no state.** It is reloaded from the file every time it comes back, so a
   variable, a buffer or a self-modified operand inside it resets without warning. State lives in
   resident code, the instance buffer or zero page. The build asserts it: `gen-fixups.asm`
   reports a label inside an overlay that the task stores to.
3. **Nothing outside the main thread enters a window.** A thread child, a frame hook, every NMI
   and IRQ path stay resident: a child runs the parent's pages concurrently, and the window can
   change under it.
4. **No address into the window is kept**, except the stubs' targets and the in-window tables,
   which relocate with their overlay.
5. **Hot paths stay resident.** An overlay change costs ~8 ms (see [Cost model](#cost-model)).
   Code in a loop is fine in an overlay only if nothing else in the same loop needs a different
   one.
6. **Every stack reset clears `ov.depth`** (see the section above).
7. **The window holds the largest overlay**, and its size is the price paid back. Overlays of
   similar sizes save the most; one large and several small save little, and the large one is
   worth splitting.

## Cost model

| Step | Cycles | Source |
|---|---:|---|
| a stub, overlay resident | ~30 | `php`/`pha`, `cmp`/`beq`, `pla`/`plp`, `inc`/`jsr`/`dec`/`rts` |
| a `kReuReadAt` set-up (lazy-call trampoline, record, `FSToReuAddr`) | *estimate* ~400 | Phase 2 measures it |
| a 1 KB body | ~1,024 of DMA | one cycle a byte while the REU holds the CPU |
| ~120 fixups | *estimate* ~5,400 | ~45 a fixup |
| the fixup table, 240 B | ~240 of DMA and one set-up (two with a 128 B buffer) | |
| **an overlay change, 1 KB** | ***estimate* ~8,000 (~8 ms)** | Phase 2 adds a `measure-cycles.py` row and a ceiling |

At ~8 ms a change is half a frame. Interrupts stay on throughout, so a task's own music and the
system's tick carry on.

**What a task saves:** `Σ overlays − WIN_SIZE − ~230 B of manager − ~16 B a stub`, rounded down
to pages. With overlays that fill the window evenly, every overlay after the first saves its
whole size.

## Worked examples: `basic` and `musedit`

Neither is converted by this plan. They are the two tasks that gate the pool, and working them
through shows what a real adoption involves and gains.

**`basic`** — 15,854 B, 1,824 fixups, 62 code pages, 18 B before a 63rd; live footprint 105 of
115 (code 62, `gfx.lib` 25, `fp.lib` 8, `fsread.lib` 2, `fswrite.lib` 8).

| Candidate | Group | Movable | Stays resident |
|---|---:|---:|---|
| the 25 graphics statements (`lab_gxctbl`) | 1,206 B | ~1,090 B with the 50 B table | `gxGlyphs` (128 B, state), `GETPIXEL` (43 B, a function: rule 1), the pen colours, `gxBoxJmp` (a self-modified operand) |
| `SAVE`/`LOAD`/copy and `DIR` | 729 B | ~700 B | the working file's record |
| the line editor (`basicedit.inc`) | 1,137 B | *estimate* ~950 B | `elBuf` and the scan variables |

What adopting it involves:

- **The dispatch.** `lab_1609` pushes a graphics token's vector from `lab_gxctbl` and jumps to
  `lab_igby`, which returns into the handler with the next character in A. Every row becomes the
  one trampoline, the real table moves into the window, and the index goes in a byte rather
  than in Y across `lab_igby`.
- **Functions stay resident.** A statement's arguments are evaluated by resident EhBASIC code,
  which can call any function and any `FN`: with `GETPIXEL` in the graphics overlay,
  `SAVE "x"+STR$(GETPIXEL(1,1))` would enter it from inside the file overlay.
- **Errors leave by `jmp`.** An error goes to `lab_xerr`; it, STOP, `RUN`, `CLEAR`/`NEW` and every
  entered line flush the stack in `lab_1491`, which already ends `lda #$00` / `sta sufnxf`: one
  more `sta ov.depth` (3 B) is the reset.
- **The fixup buffer.** `fioBuf` (256 B) is the file-I/O bounce buffer and the cache of the
  program line being executed: in file mode every program byte is read through it, and a miss
  falls back to a one-byte REU read. It can be lent to the manager with `OV_HOOK` emptying the
  cache (`lnLenZ = 0`); the rest of that line is then read byte by byte, and the next line
  refills the cache.

*Estimate* with graphics and files behind a ~1,090 B window: 1,790 − 1,090 − ~290 = ~410 B net,
**1 page**. Split graphics into drawing (`PLOT`…`FLOOD`) and text and settings (`GCHAR`…`PEN3`),
~550 B each, and the window shrinks to ~700 B: ~800 B net, **3 pages**. The line editor as a
fourth overlay (window ~950 B): ~1,500 B net, **6 pages**, at a change on every typed line and
every `INPUT` that follows a graphics or file statement.

**`musedit`** — 18,147 B, 2,037 fixups, 71 code pages, 29 B before a 72nd; live footprint 109
(code 71, `sprite.lib` 1, `mouse.lib` 1, `fsread.lib` 2, `fswrite.lib` 8, `sid.lib` 17, 9
`kMalloc` pages).

| Candidate | Group | Notes |
|---|---:|---|
| command panel (`mq*`) | 1,010 B | opened by a key; the largest, so it sets the window |
| files: save (`muSv*`) and load (`muLd*`) | 444 B | load also runs at startup: overlay 0, so the first panel open is the first change |
| splits and inserts (`muSplit*`, `muNcSplit`, `muIv*`) | 402 B | key-driven edits |
| phrases, links, bar prompt, find (`muPh*`, `muLink*`, `muBar*`, `muFind*`) | 528 B | key-driven |

What adopting it involves: `muMusicThread`, the player child, and everything it reaches stay
resident (rule 3), as do the frame hook and the pointer; the history tables (`muHist*`, 329 B)
are state (rule 2); the fixup buffer is 64 B of its own or a borrowed editor read window, which
the hook then invalidates. *Estimate:* 2,384 B moved, a 1,010 B window, ~260 B of manager and
stubs: ~1,110 B net, **4 pages**; with the panel split in two, **6**.

## Phases

### Phase 0 — the overlay report

- [ ] Implemented and tested.

- `tools/overlay-report.py <task> <label-pattern>...`: from `tools/assemble-tasks.sym` and the
  task's sources, per candidate group: its size; the **state** inside it (labels written by
  `sta`/`stx`/`sty`/`inc`/`dec`/`rol`/`ror`/`asl`/`lsr`, and self-modified operands); every
  **call and jump out** of the group, marked returning or not; every **reference into** it from
  outside, with the referencing label. General: any task, any grouping.
- Run it on `basic` and `musedit` to replace the worked examples' *estimates* with measured
  figures, as evidence the report answers the questions an adopter has.

### Phase 1 — the build pipeline and the file format

- [ ] Implemented and tested.

- The manifest field; `gen-task-asm.ps1`'s overlay segments, `OV_FSNAME` and derivation blocks;
  `gen-fixups.asm`'s overlay derivation, file writer and stamp; `check-task-headers.py`'s
  directory check; the refusals (`kind: "lib"`, `KF_REENTRANT`, an overlay larger than the
  window, a mismatched inline window, a file of 32 KB or more).
- A test command, `ovltest.com`, with a window and three overlays: they reference resident code
  and their own labels (both kinds of fixup); one tries to enter another (the guard); one leaves
  by a non-returning path that resets (the reset).

### Phase 2 — the overlay manager

- [ ] Implemented and tested.

- `src/tasks/overlay.inc`: `ov.init`, `ov.ensure`, `ov.reset`, the `:ovEntry` stub macro, the
  dispatch trampoline macro, the `KF_REENTRANT` assert.
- `tests/py65/overlay_load.py` on `ovltest.com` (see [Tests](#tests)).
- `measure-cycles.py --only overlay`: a 1 KB change and a resident entry, each with a ceiling;
  the *estimates* in this document replaced by the figures.
- `ovltest.com` in VICE.

### Phase 3 — the tools and the documentation

- [ ] Implemented and tested.

- `tools/new-task.ps1 -Overlays <n>`.
- An *Overlays* section in [writing-relocatable-tasks.md](../writing-relocatable-tasks.md): which
  tasks can use them, the format, the manager, the rules, the stub and trampoline patterns, the
  reset, the report, and how to choose overlay sets (rule 7).
- P1 comes out of [future-improvements.md](../future-improvements.md) and
  [limitations.md](../limitations.md); converting `basic` or `musedit` becomes its own item,
  pointing at the worked examples, when one of them needs the room.

## Tests

| Test | What it proves |
|---|---|
| `gen-fixups.asm`'s own checks (build) | every overlay's fixups are right and every other byte is position-independent, in all three variants; the inline window equals overlay 0; the refusals fire |
| `check-task-headers.py` (build) | the part after the sentinel is a well-formed directory; everything before it is exactly a task without overlays |
| `tests/py65/overlay_load.py` | on `ovltest.com` loaded at a non-origin page: each `ov.ensure` leaves the window equal to the check assembly relocated by the same delta; the same overlay again makes no DMA; `ov.depth` refuses a nested change and `ov.reset` clears it; a wrong stamp, a missing magic and a short file each leave `ov.ok = 0`; a failed load leaves `ov.res = $FF` and the next entry reloads; `kPtr`, `srcPtr` and `kArg` survive a change; the stub preserves A and the flags |
| `measure-cycles.py --only overlay` | the cost of a change and of a resident entry, with ceilings |
| VICE, `ovltest.com` | every overlay entered in turn and back; a nested entry refused and reported; the reset path; the command run twice in a row (the window starts at overlay 0 each time); run beside a task that animates, which must not stall during a change |
| VICE, a renamed or replaced file | `ovltest.com` copied to another name and the original replaced by a different build: the copy runs without overlays and says so |

## Decisions to make

1. **Option A with the include (A1).** *Recommended:* yes, as above.
2. **The stamp's scope.** Checked once at `ov.init` (cheap; a file replaced afterwards is not
   seen) or with every change (one more 2-byte read, ~400 cycles). *Recommended:* at `ov.init`,
   and `del` refusing a running task's file if it does not already (Phase 1 checks).
3. **What a refused entry does by default.** It is a bug in the task, never a user error.
   *Recommended:* the stub macro calls the task's `ovStubFail`, and the scaffold's default reports
   and exits — never jumps into the window.
4. **`OV_BUF`'s default size.** 16 B is the floor (8 fixups a read); 128 B is 64 fixups a read,
   about one `kReuReadAt` per 1 KB overlay. *Recommended:* the scaffold uses 64 B and the
   documentation shows the trade.

## Risks

- **A missed call path breaks rule 1**, and the window changes under a live return address.
  Mitigations: the report's call map, the run-time guard (which refuses rather than corrupts),
  and the test task's deliberate nested entry.
- **A missed stack reset** leaves `ov.depth` set and every later change refused: a loud failure,
  not a silent one. Mitigation: the report's list of non-returning exits, and the rule in the
  documentation.
- **State left in an overlay** resets silently. Mitigation: `gen-fixups.asm` reports stores into
  an overlay's own labels.
- **The task's file changes under it.** Mitigation: the stamp at `ov.init`; decision 2 for after.
- **A slower first use.** A change costs ~8 ms; the `measure-cycles.py` ceiling keeps it there.
- **Pipeline complexity.** The generator and `gen-fixups.asm` grow a second kind of segment and a
  second output section. Phase 1 proves it on the test task, which no shipped task depends on.
