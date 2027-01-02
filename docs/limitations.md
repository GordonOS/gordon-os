# GordonOS — Limitations

> What GordonOS cannot do, why, and what to do instead. These are the limits of
> the design: some are the C64's, some are deliberate trades.
>
> The honest summary: on a 1 MHz 6502 with 64 KB of RAM the system is **full**.
> Everything a first release needs is there and working — but the room to add
> more *resident* features is gone, so new capability goes into libraries, into
> the REU, or into the task rather than the kernel. Every limit below has a
> documented way around it, and most of them are already used by the tasks that
> ship in the image.

---

## 1. The kernel has no room left — and it is complete

| | |
|---|---|
| Free space in the kernel's address space | **<!-- BEGIN GENERATED:kernel.free_summary -->83 bytes across 29 pockets<!-- END GENERATED:kernel.free_summary -->** |
| The kernel core's growth headroom | **7 bytes** (`$13CD-$13D3`, `kernelCoreEnd` to `reuDirBuf`) |
| Largest free pocket that can hold kernel code | **8 bytes** (`$0A98-$0A9F`), then 7 (`$178F-$1795`, `$CF9C-$CFA2`) and 6 (`$52FA-$52FF`, `$FC39-$FC3E`) |
| The `$ECDC-$FC3E` code chain's growth room | **6 bytes** (`$FC39-$FC3E`) |
| The `$FF7E` block at the top of RAM | **zero slack** — any growth in the code band collides with it and fails the build |
| Spare jump-table entries | **none** — `kMouseCall` took the last one (`$E0F6-$E0F8`) |

The space is spent on features, not on waste: **<!-- BEGIN GENERATED:jump.entries -->129<!-- END GENERATED:jump.entries --> jump-table entries**, **<!-- BEGIN GENERATED:documented.addresses -->255<!-- END GENERATED:documented.addresses -->
documented call addresses**, <!-- BEGIN GENERATED:lib.count_word -->sixteen<!-- END GENERATED:lib.count_word --> libraries, 14 syscalls, a dynamic loader,
malloc, a filesystem, per-task screens, sprites and a sprite hand-over, all
inside a core that is about 2.9 KB of code between `$0801` and `$13D4`.

Two constraints make the last bytes especially awkward:

- **The `$E000` band's labels are ABI.** `keyrpt` pokes addresses inside it and
  `gfx.lib` hardcodes scratch addresses that sit above it, so changing its
  size means updating 17 asserts in `main.asm` and every external consumer in the
  same commit — or giving the bytes back as an inert `.fill n, $ea` sled.
- **A growth pocket is not storage.** Parking a routine at the bottom of the
  core's 7 bytes leaves the whole core band with no room, and the next change
  fails the build with a block overlap.

**Working with it.** New capability belongs in a **library** — that is what the
lazy-loading, refcounted, evictable library system is for — or in a task, not in
the kernel. Before adding anything resident, check whether an existing call does
the job, and whether it can be expressed with the calls that already exist. When
resident code really is the answer, [kernel-fragmentation.md](kernel-fragmentation.md)
lists every free run and [development.md](development.md) §6 lists the gates that
will tell you if the layout broke; a genuine growth change is a planned
relocation, not an edit. The flip side is stability: the build's own asserts (a
few hundred of them, added as guards over the years) plus the layout gates
protect this surface, so what is there does not drift.

---

## 2. The task pool is 28.75 KB

The pool is **115 pages of 256 bytes, `$5300-$C5FF`** (configurable in
`src/kernel/pool.inc`). Everything a task needs from C64 RAM comes out of it —
task code, program RAM, `kMalloc` blocks and libraries — and it is boxed:

- `$2000-$3FFF` beneath it is the **live framebuffer**;
- `$C600` above it is `scratchBuf`;
- below it, the loader's band leaves 17 bytes — nowhere near a page.

So it cannot simply be made bigger: a page more for the pool is 256 bytes less for
the kernel, which has 312 free. What that means in practice:

- **A task's footprint is its code rounded up to pages, plus its data.** A task
  whose code crosses a page boundary costs a page more, so keeping code off the
  next boundary is worth the effort.
- **Only eight task slots have a malloc shadow.** `kMalloc` and program RAM are
  preserved across eviction by a 32 KB REU block per slot in banks 252-255 — four
  banks, **eight slots**. Each of those slots caps at **64 pages (16 KB) of
  `kMalloc`** plus 16 KB of program RAM: half the shadow each.
- **The big tasks dominate.** `basic` needs **107 of the 115** pages and only
  loads after the shell is evicted; `edit` needs **78 of the 115** — 53 pages of code, its
  9-page record cache and 16 of the libraries it declares — and is pinned, so those pages
  stay held for its whole life; `musedit` needs **107 of the 115** — 64 pages of code
  (five overlays share a 2,304-byte window in the image), the libraries it declares
  (including `overlay.lib`) and its REU read windows — which is why it is pinned and
  refused while the pool cannot hold it.
- **`prolog` is the largest and is pinned.** The Prolog interpreter holds **112 of
  the 115 pages** while it runs -- 47 of code (ten overlays of about 17 KB share
  one 2 KB window in the image), 18 of libraries (`string.lib`, `overlay.lib`,
  `fswrite.lib`) and 47 in three `kMalloc` blocks (a 3,328-cell heap, the
  predicate table and the environment stack); its clauses live in the 64 KB REU
  file `prolog.db`, outside the pool. In practice it runs alone: everything else
  that does not fit in the 3 pages left is swapped out while it runs. Its own
  ceilings -- 255 atoms, 256 trail entries, 128 environment frames, 32 choice
  points, a 127-character line -- are listed in [prolog.md](prolog.md).
- **`? already running` is per-task, and a second copy costs the full
  footprint** unless the task is *reentrant*, in which case several instances
  share one set of code pages and only the instance data is per-copy.

**Working with it.** The image's own tasks show the techniques: keep code tight
(a 6502 project's normal discipline); make a task **reentrant** rather than
re-runnable when several copies at once make sense; put **bulk data in the REU**
— `basic` keeps its whole program, variables and strings in a 64 KB REU working
  file, and `edit` keeps its document, line index, clipboard and undo history in
  hidden REU files behind a 9-page record cache ([edit.md](edit.md)); use one `kMalloc`
  block for the data a task must hold rather than several; prefer
  **single-shot tasks that exit** over

---

## 3. Fragmentation: the pool deals in adjacent pages, not free pages

The pool is **page-granular, first-fit and contiguous-only**: a load needs *N
adjacent* free pages, not *N* free pages. `? no space in pool` (loader error 4)
therefore means "there is no single run of N pages", not "the pool is full".

A real field report is the canonical picture:

```
 0- 18  shell                        (19 pages)
19- 70  free                         (52)   <- the shell's own libs + gfxdemo's freed 25-page gfx.lib
71- 72  gfxdemo code                 ( 2)
73- 98  free                         (26)
99-108  libraries parked at the top
        -> a 64-page load (basic's code) has no 64-page run, although 78 pages are free
```

**`pool` cannot show you this.** Its rows and its `used`/`free` totals come from
the *tables* (`pcPool`: dyn tasks, program RAM, malloc, libs), never from the
allocation bitmap — so a healthy-looking listing coexists with a failing load.
It also lists only what is **in memory at that moment**: a swapped-out task has
no row, and a library has one only while a task that declares it is alive — so a
library nothing currently holds is absent by design, not missing.
The fragmentation shows in the **`pg` column**: compare it against a fresh boot
(`shell 0` with the libraries at the top) and a different pattern tells you an
earlier load/free cycle moved things.

What already limits the damage: the **bottom/top split** (task code, program RAM
and `kMalloc` grow up; libraries come down from the top, so a library can never
land above a task and split the task region); **eviction and restore re-place
code**, because the restore path goes through the normal first-fit walk, so the
region repacks itself every time something is evicted and restored; **data
outlives code** (stack, ZP window, instance buffer and `kMalloc` blocks all
survive eviction), so freeing code pages is always safe.

What is still a limitation: **nothing relocates a live block**, so a hole left by
a small task is unusable by a bigger one until something of that size — or a
neighbour's eviction — reclaims it.

**A worked case is the music player.** `sid.lib` is 17 pages and has to load as
*one run*, so a play from `musedit` succeeds only in space nothing else holds: the
editor is **107 of the pool's 115 pages with the library loaded**, and the 17-page run
comes from what the shell's eviction leaves free — libraries take the top of the pool,
the editor's code and its window block the bottom, so the middle stays one hole. A pair
also costs **six** windows here, three for each player stream, rather than sharing one
set of three: six separate windows mean a swap between the streams needs no page fetch.

**Working with it.** Treat `? no space in pool` as a *placement* problem: `kill`
what you do not need, or reboot to reset the bitmap. Prefer tasks that exit.
Keep large tasks out of the way of large loads. And note the other two
fragmentations in the system: the **REU data area** fragments as files are
deleted (deletion tombstones an entry, `compact` reclaims the space, and
`build-reu.ps1` deliberately leaves one gap for the `fscross.bin` bank-crossing
test), and the **kernel's** 312 free bytes are pockets rather than a region
(section 1).

**A play that cannot place `sid.lib` is silent.** A lazy library load that cannot
find its pages **exits the calling task**, so `musedit`'s music child dies on its
first call and the editor -- which reports only a missing child slot, `? no
player` -- says nothing: `SPACE` simply does nothing, with no music and no
message. There is no liveness check on the child. So read "SPACE did nothing" as a
placement failure and look at the pool, not at the tune.

**Why we stop here.** Defragmenting the pool at runtime would have to relocate
*live* tasks — code (re-applying the hi-byte fixups), ZP, stack, instance data,
surfaces and `kMalloc` blocks — with the fixup machinery existing only at load
time, so every task would have to be frozen and cold-restarted, losing its data,
and a pinned task could not be moved at all. Non-contiguous allocation (a page
list per task) turns every task address computation indirect and rewrites
`allocFromPool`, `kMalloc` and the loader. Both cost more than the fragmentation
they repair. `programmers-guide.md` § *Pool fragmentation* has the full
trade-off table.

---

## 4. Sprites: eight slots, and the display is the unit

- **Eight sprites is the VIC's ceiling, and none is reserved.** `kSprite*` calls
  reject slot 8+, so the whole budget is yours — but it is the whole budget.
- **A frame is 64 bytes and the art can only live in pages 2 and 3.** The slots
  are fixed hardware addresses (`$0200-$03FF`, slot N at `$0200` + 64 × N), and
  nothing else in VIC bank 0 can hold art: `$0400-$07FF` is the matrix,
  `$0800-$0FFF` the kernel core, `$1000-$1FFF` is char ROM to the VIC (sprite
  fetches included), `$2000-$3FFF` is the framebuffer.
- **One colour per sprite** (its own register, plus the two global multicolour
  colours, which are per-task in effect because they are published from the
  shadow, but shared across that task's eight sprites). Expansion is X/Y only —
  it doubles pixels, it does not add resolution.
- **`kSpriteSheet` costs ~1,000-3,000 cycles and runs `SEI`'d** (the FS find and
  the record copy share `reuFsPtr`, so they must be atomic). **Resolve once at
  startup, never in a frame loop.** A sheet is a flat file of 64-byte frames with
  no frame count and no cache.
- **Collision gives masks, not pairs.** `$D01E`/`$D01F` say "this sprite touched
  *someone*", so identifying the pair is a heuristic unless exactly two sprites
  are enabled. There is no geometry, the latches accumulate until read, and a
  disabled sprite cannot collide.
- **The commit is once per frame, below the picture.** It runs from the NMI, so
  printing, scrolling and loading do not delay it; a frame whose NMI an REU
  transfer held past its window, or in which `kSpritePos` is mid-write, publishes
  nothing — a one-frame hold, not a lost update.
- **Sprite state is per task and swapped with the display.** That is what lets
  several sprite tasks coexist, but it also means **a task drives sprites only
  while its surface is displayed**: every setter returns `C=1` having written
  nothing when the caller is not the display owner. A hand-over costs two DMAs
  plus up to eight 64-byte frame DMAs.

**Working with it.** One display owner at a time — that is the model, and it is
what the kernel guarantees rather than limits. For anything needing more colours,
more objects or finer shapes than eight 24×21 sprites, draw in the bitmap
instead: `gfx.lib` has the primitives, and text is already a glyph layer over the
same surface. Animate on `frameCount`, never on the scheduler tick. Call
`kSwitchView` before any sprite call, and remember the cost of `kSpriteSheet` is
paid once per sprite, not once per frame.

---

## 5. Libraries: the call-index space is the ceiling (<!-- BEGIN GENERATED:lib.calls_free -->11<!-- END GENERATED:lib.calls_free --> of <!-- BEGIN GENERATED:lib.calls_capacity -->84<!-- END GENERATED:lib.calls_capacity --> free)

| | |
|---|---|
| Library **ids** available | **<!-- BEGIN GENERATED:lib.max_ids -->24<!-- END GENERATED:lib.max_ids -->** (`MAX_LIBS`), ids <!-- BEGIN GENERATED:lib.ids_range -->0-15<!-- END GENERATED:lib.ids_range --> shipped; ids 16-23 reserved (ABI v10) |
| Library **call indices** available | **<!-- BEGIN GENERATED:lib.calls_capacity -->84<!-- END GENERATED:lib.calls_capacity -->** (`LIB_CALLS`), **<!-- BEGIN GENERATED:lib.calls_used -->73<!-- END GENERATED:lib.calls_used --> in use** (<!-- BEGIN GENERATED:lib.calls_used_range -->0-72<!-- END GENERATED:lib.calls_used_range -->) — the tables end flush against the first pinned address below them, and indices <!-- BEGIN GENERATED:lib.calls_free_range -->73-83<!-- END GENERATED:lib.calls_free_range --> are the `.fill` inside them |
| Cost of one more index | **2 bytes** (one byte in each of the two scan tables) and nothing moves — there are <!-- BEGIN GENERATED:lib.calls_free -->11<!-- END GENERATED:lib.calls_free --> free |
| The `$E000` jump table | **full** — the last entry-sized run went to `kMouseCall`; only the single byte `$E119` remains |
| `libstubs.inc` (the lazy cold path) | occupies `$1A1B-$1BC2`, with `libStubsEnd` asserted `<= $1C58` (`screen.lib`'s name takes `$1C58-$1C62`, `kJoyCall`'s entry and name `$1C63-$1C6D`) — the tail `$1BC3-$1C57` is **149 bytes**, a large free run a new kernel helper can live in |

The cap counts **calls**, not libraries, and it is independent of eager vs lazy:
`libEager` only decides *when* a library loads, while an index is consumed per
call either way. The **ids** are not the constraint — <!-- BEGIN GENERATED:lib.max_ids -->24<!-- END GENERATED:lib.max_ids --> exist, ids <!-- BEGIN GENERATED:lib.ids_range -->0-15<!-- END GENERATED:lib.ids_range --> are shipped and 16-23 are reserved,
so a library can be declared long before its calls fit.

Related limits that follow from the same squeeze:

- **A lazy call needs an entry and a table row, not a stub.** One routine
  (`libLazy`) serves every lazy call, so the entries do not live in the `$E000`
  table at all: the five `kSprite*` entries sit in the `$CDDE` pocket and the
  `sid.lib` and `ipc.lib` ones in the free block at `$FF7E` — which is opened
  with `.pc` and must stay the last thing assembled.
- **A library cannot declare a library**, so a library calls no library entry.
  A `.lib` has no scheduler slot and carries `libMask = 0`; a call into another
  library would load it with no owner, and its pages could never be freed. Code a
  library needs from another (a strlen, a hex digit) is duplicated locally;
  `tools/check-lib-declares.py` enforces it.
- **An eager library has no cold path.** Handing one back with `kLibHold` loses
  its calls for good (they fall to `jmp libTrap` and return `C=1`) until another
  task loads it — which is why `sprite.lib`'s bit must stay in the keep mask.
- **A failed lazy load ends the calling task.** That is deliberate: `C=1` is also
  an ordinary result (an empty directory slot, a failed compare), so a caller
  could not tell a missing library from data. The shell is the exception — it is
  re-entered at its own entry with a fresh stack, so the command is abandoned and
  the prompt returns.
- **Libraries share the 28.75 KB pool** and are freed only when their refcount
  reaches 0. Eviction can release them, which is what lets `run basic` fit — but
  the reload can then fail on a fragmented or starved pool (`fswrite.lib` needs 8
  contiguous pages).

**Working with it.** Use a **dispatcher entry** instead of an index per call —
`fp.lib` is the pattern: one call index (`kFpCall`) with an opcode in `A` selects
among 26 operations. Keep the resident kernel calls for hot paths; that is what
they are for. Declare libraries honestly in `libMask` and keep the ones you still
need in `kLibHold`'s mask. [dynamic-libraries.md](dynamic-libraries.md) §4 has
the index map and the full accounting.

---

## 6. The display: one screen at a time, and it is all bitmap

- **There is one VIC, so exactly one surface is displayed.** 28 REU bitmap slots
  can exist, and eight are reachable from the keyboard (F1, F3, F5 and F7, each
  with SHIFT for the second of its pair), but switching is a 10 KB save plus a
  10 KB load — not free.
- **"Text" is a glyph layer over the bitmap.** The VIC-II stays in hires bitmap
  mode permanently, which is what lets text and graphics mix on one surface — but
  it also means **there is no character cell to read back cheaply**. `kCharAt`
  decodes a cell, and a task can opt in to a 1 KB **char shadow** per surface (20
  available) if it needs to know what is on a surface it is not displaying.
- **There is no RAM font.** Glyphs are DMA'd from the REU filesystem on demand,
  so a character costs pixel work every time it is drawn.
- **Never write the last cell of the last row of a scroll region.** `kPrintChar`
  advances and then wraps, and the wrap scrolls the region as it writes that
  cell — no repositioning afterwards brings the top row back. (This is why
  `gortris` draws its whole frame — row 24 included — through `kPrintGlyphAt`,
  the fixed-cell writer: it wraps and scrolls nothing. See
  [gortris.md](gortris.md).)
- **The blink cursor is drawn into pixels**, so a task taking the display must
  un-draw it first or the cell is baked into the outgoing surface and comes back
  as a phantom block: `kBlinkReset` under `SEI` before `kSwitchView`, with no
  syscall inside that window — the recipe is in programmers-guide.md, under
  *Bitmap Graphics → Switching views*.
- **Smooth scrolling and per-frame code follow the display.** Each task has its own
  frame state -- fine scroll (24 rows / 38 columns, the 0-7 pixel offsets) and a frame
  hook (a short routine the NMI runs once per frame) -- and only the displayed task's
  applies; any number of tasks can scroll at once. The hook runs in NMI context: VIC
  registers and its own bytes only -- no kernel calls, zero page, REU or CIA, at most
  4 bytes of stack and about 300 cycles
  ([kernel.md](kernel.md#frame-state--fine-scroll-and-frame-hook)). The coarse step
  (moving the bitmap a cell every 8 pixels) is the task's own: there is no second
  bitmap to flip to, so it copies in place, chasing the beam (`ticker`, `pan`).
- **Raster splits are at least 8 lines apart, on lines 0-255.** The hook can ask to
  be called again at lines further down the frame (colour bars, a status band that
  does not scroll); each call lands within about a line of the one asked for,
  whatever the other tasks do, but only if the next split it asks for is at least 8
  lines further on: a closer one runs late. Lines 256-299 (PAL's lower border) cannot be asked for, nor 0-13 on
  NTSC, and each split costs the NMI ~120 cycles, so dozens a frame take a visible
  share of the CPU. There is no sprite multiplexing: the sprite commit runs once per
  frame.

**Working with it.** Structure a task as "own the display and drive it" — that is
the model the kernel enforces, and it is why `kSwitchView` exists. Use scroll
regions for panels and HUDs instead of redrawing the screen. Use `kPrintGlyph`
when your art is 8-byte glyphs. From the shell, `view <id>` and the F-keys let
you look at any task's surface without changing its code.

---

## 7. The filesystem: directories, bounded, and on the REU only

- **512 entries × 32 bytes, shared by files and directories.** Names are 1-11
  characters, held as screen codes, and basenames are globally unique in v1.
  Directories carry a parent slot and flag bit 4; paths are `/`-separated up to
  31 characters with `.`/`..`, a per-task cwd and a `path.cfg` search path.
  Directories organise the fixed table; they do not enlarge it.
- **A file's size is a 16-bit field**, so a single file is at most **65,535
  bytes**, and the data region is fixed at `$3000 + 242 × $10000` (bank 5 `$D000`
  to the end of bank 247). **The REU must be 16 MB**: boot stops with "needs a 16mb
  reu" on a smaller one, because the kernel's own banks (248-255) would wrap onto
  the low banks.
- **Deletion tombstones an entry**; the space is reclaimed by `compact`.
- **There is no directory handle.** `kReuDirEntry` reads entry *n* by index and
  every consumer loops `n = 1, 2, …` until it returns `C=1`, which makes every
  caller a directory scanner; parent filtering happens in the caller.
- **It is an REU image.** Files live in the image, so moving one to another
  machine means moving bytes in or out of it. `tools/reufs.py` does that from the
  host (`ls`/`get`/`put`/`rm`/`export`/`import`, exact-name, atomic) and
  `tools/reufs-gui.py` is a two-pane file manager over the same library.
  `tools/build-reu.ps1` is the other shape: it formats a *fresh* image from the
  tree. A change is refused while a VICE process is running, because the
  emulator memory-maps the image on every platform and, on Linux and macOS, a
  write would succeed and leave the emulator on the old copy — a file a task
  saved is recovered by reading the image, which needs no lock.
- **The FS is the only filesystem.** There is no IEC/disk support; the KERNAL ROM
  is banked out, so a 1541 or 1581 implementation would be from scratch
  ([future-improvements.md](future-improvements.md) §5).
- **App saves and folders.** Applications keep taking bare names through the
  flat unique-name lookup (no cwd or `path.cfg` search). `kReuCreate`/`kReuSave`
  create at the root and `kReuRename` preserves an existing parent; the saving
  apps patch a newly created/recreated entry's parent to their task cwd (the
  shell's cwd at launch), so a file written in place stays in its folder and a
  growing save, write-as or recreate lands in the folder the shell was in when
  the app started (`edit`, `musedit`, `grpaint`, Prolog output, hi-score saves;
  `basic` patches `.bas` saves into `/basic`). Start the app from the file's
  folder to keep the file there.

**Working with it.** Use the **in-place I/O set** (`kReuCreate`/`kReuOpen`/
`kReuReadAt`/`kReuWriteAt`) for fixed-size records instead of reloading whole
files — that is what the hi-score tables and BASIC's working file do. `compact`
after a batch of deletions. Keep a file's size in mind when designing a format:
one file, one 64 KB ceiling.

---

## 8. Memory safety: no MMU, so no protection

**There is no MMU, and that is the source of this section.** Without one there is no
way to give a task its own address space, so every task sees the same flat 64 KB: a
stray store can hit the kernel, another task's data, the video matrix or the
framebuffer, and there is no fault — the machine simply misbehaves.

**One fault *is* covered: `BRK`, the only one a 6510 can report.** `irqHandler` tests the
B flag in the status the CPU pushed, and the NMI does the same for a `BRK` it took over
(an NMI that arrives mid-`BRK` gets the NMI vector with B set, and its `rti` would
otherwise return *past* the instruction). Either path lands in `irqBrk`, which records the
slot in `crashSlot` and the `BRK`'s address in `crashPcLo/Hi`, then kills the task through
`sysKill`: its surface, its thread children, its pool pages and its malloc blocks are all
reclaimed, and the shell prints `task N crashed at $XXXX` after the next command. Running
into zeroed memory is the usual way to execute one, so "the task ran off the end of its
code" is diagnosed instead of hanging the machine.

**What is left is what no 6502 lets a kernel see.** A wild `JMP`, a stray store or a
stack overflow writes somewhere legal and simply corrupts it — reading a rogue pointer
never faults here, and the damage surfaces later, in whatever it landed on. There is no
MMU (§ below) and no guard page. A task that hangs can still be broken with
**RUN/STOP+RESTORE** (the NMI), even with interrupts off, unless it hung inside kernel
code with interrupts disabled, which nothing can preempt.

**GordonOS is in good company, and this is the point of the section.** The
Commodore Amiga — the multitasking machine of the era, and the usual yardstick for
an OS like this one — had exactly the same hole: its 68000 has no MMU, and AmigaOS
has **no built-in memory protection**, so any task could write over any other and a
bad pointer gave you a Guru Meditation and a reboot rather than one dead task. Its
kernel even counted the single address space as an *advantage*, because message
passing between tasks then needs no copying between address spaces. Later Amigas
shipped an MMU on the CPU and ran the same unprotected OS.

So the missing protection is the ceiling of the hardware generation, not a
shortfall in the implementation. What a 6502 OS *can* afford to isolate, this one
does — the stack, the zero page, `kArg`, and per-task instance data are all private
— and the rest is covered by being strict about the ABI. What *is* isolated, and
what is not:

| Isolated per task | Not isolated |
|---|---|
| the 256-byte stack (REU-swapped on every switch) | any pointer a task chooses to write through |
| the zero page, if the task declares a window (`zp_base`/`zp_len`, `$02-$EF`) | the framebuffer, video matrix and colour RAM |
| the `kArg`/`kResult` block (8 bytes, per-task shadow) | kernel data and other tasks' instance buffers |
| instance data (`dataPtr`) and `kMalloc` blocks | the VIC's registers — a direct write to `$D000-$D02E` disturbs whatever is displayed |

Smaller API facts that follow from the design, and that task code has to respect:

- **`kArg` is 8 bytes and is clobbered by any task's kernel call** — it is
  documented scratch, never state to hold across a call, a `yield` or a sleep.
- **Zero page `$F0-$FF` is not a task's.** `$F0` is the kernel's blink interval;
  `$FB-$FF` belong to the scheduler and the keyboard IRQ. `$00-$01` are the 6510
  port. A task's window is `$02-$EF`, and preserving it **costs an REU DMA on
  every context switch** — which is why it is opt-in and why declaring a narrow
  window is better than declaring all of it.
- **The stack is 256 bytes.** Deep recursion, a large local buffer or an
  unbalanced push/pop overflows into whatever follows.
- **Blocking calls clobber registers.** `SYS_SLEEP` returns with `X = curTask`,
  `SYS_YIELD` returns `A = 0`, and a routine that blocks must re-derive its
  register inputs afterwards (the kernel's own `kIpcPost` parks its values on the
  task stack for exactly this reason).
- **`kReadKey` cannot report "empty"** — a queue drain reads all 16 slots, because
  a key *release* is queued as a byte too.

**Working with it.** This is the normal condition of a 6502 system, and the
mitigations are at build time rather than run time: the build's `.assert`s pin the
layouts and addresses, a wrapper makes a failed assert fail the build, three
linters catch offset arithmetic no assert can see, and the clobber table in
[kernel.md](kernel.md) is the contract every call documents. A task that follows
its declared ZP window, keeps `kArg` as scratch and keeps its stack shallow is a
well-behaved citizen — the isolation it needs is the isolation it declares.

---

## 9. Concurrency: 20 slots, 4 semaphores, no signals

- **20 task slots** (`MAX_TASKS`, a build-time constant — changing it resizes
  every per-task array and the REU layout). Slot 0 is boot-only. The practical
  limit is usually the pool, not the slots.
- **Four semaphores.** Index 0 is the screen lock every kernel output routine
  takes; **1-3 are free for tasks** (C tasks reach them through `gos_sem_init` /
  `gos_sem_wait` / `gos_sem_signal`; the wrappers ignore index 0 and out-of-range
  indices). They are owner-tracked and released when the owner dies, but the pool
  itself is kernel-owned — a library cannot offer a semaphore, because a task
  dying while holding a library semaphore would leave it locked and the kernel's
  death scan only knows its own pool.
- **C threads share the task image and the C library.** A C thread child has its
  own slot, ZP window and 128-byte software stack, but shares globals/BSS with the
  parent; stdio, `printf`, `malloc`/`free`, `errno` and the runtime are not
  thread-safe, so synchronise shared state with `gos_sem_*` or keep library calls
  in the parent. There is no TLS, timeout or try-wait semaphore operation.
- **No signals.** There is no asynchronous notification, so a task learns about an
  event by polling; a parent cannot be told its child exited.
- **Blocking calls cannot be interrupted or timed out.** `kReadString` and
  `semWait` block until they complete — there is no timeout and no cancellation
  ([future-improvements.md](future-improvements.md) §2).
- **IPC has four byte channels and four block channels**, fixed in number (a 128-byte ring per byte channel or 64 REU frames per block channel): **single-producer / single-consumer**. Cooperative ownership (`IPC_CTL_CLAIM/RELEASE/OWNER`, C `ipc_claim`/`ipc_release`/`ipc_owner`) records and enforces producer/consumer roles and supports a cooperative mailbox 0/1 convention; cleanup is explicit/cooperative (a killed owner needs a partner's force-release). There is no automatic death cleanup or library-resident semaphore. `kIpcPost` blocks while a ring is full; **`kIpcPick` never blocks on purpose** unless the `$40` wait flag is set (a dead producer must not strand a consumer), so a polling consumer has up to a jiffy of latency per byte; the waiting pick is a yield loop.
- **No blocking I/O and no device layer.** A task waiting for a device polls or
  sleeps; there is no `BLOCKED` state
  ([future-improvements.md](future-improvements.md) §4).
- **No CPU accounting.** Priorities are 0-5 with 0 meaning paused, and every
  running task gets its time slice — but nothing measures or caps how much of the
  single CPU a task uses.

**Working with it.** `SYS_SLEEP` instead of a spin loop; `SYS_YIELD` to hand the
slice over deliberately; semaphores for mutual exclusion between two tasks; and a
**thread child** for a second activity inside one task — that is how the games
play music while the game runs (the child owns the tune, the parent owns the
display). For larger IPC, a task can DMA to any REU address the kernel knows
about with `kReuToC64`/`kReuFromC64`, which is enough for a private scratch region
or a hand-rolled queue.

---

## 10. Timing: one tick, two clocks

- **The scheduler tick is CIA #1 timer A at 59.2 Hz** (called ~60 Hz). Sleep is in
  ticks (1-255), so the finest delay is about 17 ms.
- **The display frame is a different clock** — 50.1 Hz on PAL, 59.8 Hz on NTSC.
  The tick is sampled about 1.18 times per frame, so **animating per tick
  stutters**; anything animated is paced on `frameCount`, one increment per
  displayed frame, compared for *change*.
- **The two clocks drift against each other by design.** Music is jiffy-based and
  compensated; games are frame-based and therefore naturally standard-independent
  once paced on `frameCount`.
- **The CIA time-of-day clock is the clock**, at 1/10 s resolution, and it loses
  time under heavy REU load because the TOD is frozen while the REU has the bus
  ([lib-time.md](lib-time.md)).
- **Speed is declared, not measured.** `speed <percent>` tells the system what the
  whole machine is doing, and the blink/key-repeat ticks and `sid.lib`'s pitch and
  tempo compensate for it. Above 200% is not recommended: the SID would need more
  than one octave down.

**Working with it.** `frameCount` for anything animated or game-paced; ticks for
timeouts and rates; `speed` once, at boot, from the image's `boot.bat`. If a task
must be real-time on both PAL and NTSC, pace it on frames and let the frame rate
be what it is.

---

## 11. Not built yet

These are designed or planned, not present. Each is documented in
[future-improvements.md](future-improvements.md), which carries the design, the cost
and the order they are worth doing in.

**What a program cannot do yet.**

| Missing | Consequence today |
|---|---|
| **Signals** (§2) | blocking calls are uncancellable; a parent polls `ps` to learn a child exited |
| **SEND/RECEIVE IPC** (§1) | cooperative channel ownership, mailbox convention and C wrappers ship; missing automatic death cleanup, a library semaphore, and true blocking receive (waiting pick is a yield loop) |
| **Stream abstraction** (§3) | no stdin/stdout abstraction, no shell pipelines |
| **Blocking I/O and device drivers** (§4) | no `BLOCKED` task state; waiting is polling or sleeping |
| **IEC / disk filesystem** (§5) | the REU filesystem is the only filesystem |
| **RAM disk / sector cache** (§7) | depends on the disk filesystem |
| **Char cache for text surfaces** (§8) | a hidden surface keeps its scrollback now — it scrolls its own slot — but that scroll is 46 202 cycles (~46 ms) with interrupts off, bulk output still pays a font DMA per glyph (~2 s per 100 lines), and the char shadow is opt-in: a task that wants exact read-back arms it with `kSetCharShadow` and pays 101 cycles a character |
| **Editor undo history** (§9) | `edit`'s undo history is 32 KB: a bigger step (a paste of more than about 650 lines) starts it again, and clear cannot be undone ([edit.md](edit.md) → *Limits*) |
| **REU FS directory enhancements** (§10) | v1 has directories and paths; the entry table stays 512 shared slots, names are unique across the image, and there is no open/read/close directory handle |

C task development is not on that list either: C tasks ship (host cc65, `src/clib/`, every
kernel entry and library bound — [c.md](c.md) and [c-reference.md](c-reference.md)), with
their own limits: native `float`/`double` are 4-byte `fp.lib` values with about 7
decimal digits, 16-bit `int`/`unsigned int` conversions only and no `long` conversions, no deep recursion (247 bytes of hardware stack),
single-instance globals, and `.c` files stay on the host.

Crash protection is not on that list: the reachable half — a task that executes `BRK`
dies, is reported and is torn down — shipped, and the rest cannot exist without an MMU
(§8). What remains open there is the checks build, R5 below.

Overlays (P1) are not on that list either: the facility ships — `overlay.lib` (lib 13) and
the build support, [lib-overlay.md](lib-overlay.md), task-guide §16 — but no shipped task
uses it yet, and a task that uses it holds 5 pool pages for the library, so a lone task
gains only once more than five pages of its code can move out.

**What the platform and the toolchain do not have yet.** These are the items the
Performance and Space plan closed without starting that are still open.

| Missing | Consequence today |
|---|---|
| **R5. A build with runtime checks** | kernel invariants are checked at assembly time only, so a stack about to wrap, a corrupted kernel zero-page byte or a bitmap that disagrees with the residency tables is found later, as a misbehaviour |
| **F2. Persistence and clock on the Ultimate** | REU contents are lost at power-off unless saved from the Ultimate's own menu, and there is no real-time clock, so `time` is set by hand |

---

## 12. The summary

| Limitation | The way around it |
|---|---|
| Kernel address space tight (<!-- BEGIN GENERATED:kernel.free_bytes -->83<!-- END GENERATED:kernel.free_bytes -->B / <!-- BEGIN GENERATED:kernel.pockets -->29<!-- END GENERATED:kernel.pockets --> pockets) | put new capability in a library; reuse the calls that exist (<!-- BEGIN GENERATED:published.entries -->129<!-- END GENERATED:published.entries --> published entries, <!-- BEGIN GENERATED:published.library -->73<!-- END GENERATED:published.library --> of them library calls); a resident addition is a planned relocation |
| Pool is 28.75 KB, page-granular | reentrant tasks share code; data goes to the REU; single-shot tasks that exit; pin only what must not move |
| Pool needs *adjacent* pages | treat `? no space in pool` as placement — kill what you do not need, or reboot; prefer small re-runnable tasks |
| `pool` cannot show fragmentation | read the `pg` column against a fresh boot |
| 8 sprite slots, one 512-byte art run, one colour each | draw in the bitmap when you need more; one display owner at a time; resolve sheets once |
| Sprite/bitmap work only while displayed | `kSwitchView` first; the kernel swaps per-task state for you |
| Call-index space <!-- BEGIN GENERATED:lib.calls_used -->73<!-- END GENERATED:lib.calls_used --> of <!-- BEGIN GENERATED:lib.calls_capacity -->84<!-- END GENERATED:lib.calls_capacity --> used | a new call costs one byte in each table; a multi-call library can still use a dispatcher entry (`kFpCall` pattern) |
| Library load can fail on a starved pool | keep the libraries you need held (`kLibHold` mask); keep hot paths on resident calls |
| No memory protection; `BRK` is the one fault caught | follow the declared ZP window; keep `kArg` as scratch; the build's asserts and gates catch layout errors before they reach the machine |
| 4 semaphores, no signals, blocking calls stick | sleep instead of spinning; semaphores for mutexes; a thread child for a second activity |
| IPC is 4 fixed byte + 4 fixed block channels with cooperative ownership | bytes/frames through the channels, claim roles cooperatively, or DMA a private REU region for bulk |
| 20 slots, no CPU accounting | the pool is the real ceiling; pace work on `frameCount` |
| FS flat, 512 entries, 11-char names, 64 KB files | in-place fixed-size I/O; `compact` after deletions; one file per record set |
| One screen displayed, all-bitmap text | scroll regions, glyphs and `view <id>`; opt in to a char shadow if a task must read its own surface |
| A second SID needs a page-aligned base, and **not `$DF00`** | `$DE00` is the SID Symphony address (and what `-sid2address` names); `$DF00` is the REU's own register block, so a mirror or pair base of `$DFxx` is refused |
| A pair's two streams are ticked one after the other inside a jiffy | use **mirror** (`kSidPlay` `A = 3`, or `run sidplay <tune> 1 0 0 5`) when the *same* tune should be on both chips; a pair is for two *different* halves of a tune, where the few hundred cycles between the two writes mean nothing |
| PAL/NTSC and emulator speed differ | pace on `frameCount`; declare the machine with `speed` |

---

## Where to go next

| Topic | Document |
|---|---|
| What is planned | [future-improvements.md](future-improvements.md) |
| Where kernel code can live | [kernel-fragmentation.md](kernel-fragmentation.md) |
| The pool and its placement rules | [programmers-guide.md](programmers-guide.md) § *Pool fragmentation* |
| The whole address space | [memory-map.md](memory-map.md) |
| Library mechanics | [dynamic-libraries.md](dynamic-libraries.md) |
| Building, and the gates that guard all of this | [development.md](development.md) |
