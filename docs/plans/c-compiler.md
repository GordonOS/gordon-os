# A C compiler for GordonOS — implementation plan

> Item §11 of [future-improvements.md](../future-improvements.md) (rank 10 in its *Recommended
> order*). Every figure here is read from the built tree at `d3fc57e` unless it is marked
> *estimate*; Phase 0 replaces the estimates with measured ones.
>
> This plan is a working document ([development.md](../development.md)); it is retired to
> `Documents/GordonOSPlans/` once the work lands.

## Contents

- [Why](#why)
- [The design in one page](#the-design-in-one-page)
- [What the investigation established](#what-the-investigation-established)
- [The compiler](#the-compiler)
- [Could the compiler run on the C64?](#could-the-compiler-run-on-the-c64)
- [The runtime](#the-runtime)
- [The charset: ASCII inside, screen codes at the edge](#the-charset-ascii-inside-screen-codes-at-the-edge)
- [The machine side: sources, font, editor](#the-machine-side-sources-font-editor)
- [The toolchain and the build](#the-toolchain-and-the-build)
- [Pool budget](#pool-budget)
- [Phases](#phases)
- [Tests](#tests)
- [Decisions to make](#decisions-to-make)
- [Risks and non-goals](#risks-and-non-goals)

---

## Why

The image ships two high-level languages and both are interpreters — EhBASIC and
GordonProlog — and everything else is 6502 assembly. The tasks that are painful to write that
way are the ones that want a compiler: parsers, number formatting, anything with a table or a
struct. A C task would be a third way to write something that fits the pool, calls the same
kernel API, and lives in the same relocatable binary format as every other task.

What it does **not** buy: speed (a C task is ordinary 6502 code, calling the same kernel
entries an assembly task calls), and it does not put a compiler on the C64 — the toolchain is
host-side, exactly as KickAssembler is.

**Acceptance.**

- `hello.c` builds to a relocatable task, `run hello` loads it into the pool at whatever page
  is free, it prints, it exits.
- A real program — a `hexdump` command is the candidate — fits the pool with room to spare and
  exercises argv, `fsread.lib`, `printf` and a struct.
- `run edit hello.c` opens the source in a font that can draw what C writes
  (`{ } [ ] | \ _ @ ^`).
- The C-built binary passes the existing `check-task-headers.py` and `check-pool-budget.ps1`
  and is seeded in the REU image like any other task.
- **No kernel change, no `TASK_ABI` bump, no new jump-table entry.** The one kernel *table*
  the plan touches is the keyboard's (the `~` key), and that replaces an unused slot.

---

## The design in one page

1. **Host-side toolchain.** cc65 (`ca65` + `ld65`) compiles and links on the PC, the way
   KickAssembler assembles the kernel. There is no compiler on the C64 and none is planned.
2. **A C task is an ordinary task binary**: 256-byte header, code body at file offset 256, the
   high-byte fixup table after it. The loader, the ABI and the syscalls are untouched.
3. **Fixups are derived the way they already are**: link the program three times, at `origin`,
   `origin+$100` and `origin+$200`; every byte whose value moved by 1 between the first two is
   a fixup; the third link is the check pass, and any disagreement fails the build.
4. **The runtime is ca65 assembly in `src/clib/`**: `crt0` (surface, argv, `main`, exit), the
   kernel bindings (jump table + syscalls), a minimal libc, and the ASCII↔screen-code table.
5. **Memory.** cc65's `zeropage` segment is placed in the task's own ZP window
   (`zp_base`/`zp_len`, saved per task by the scheduler); the C software stack lives in the
   instance buffer (`data_size`), so it costs no pool page; anything larger is `kMalloc`ed.
6. **Strings are ASCII inside the program**; the runtime converts at the boundary
   (`putchar`, `getchar`, …). A `.c` file on the machine is screen codes, like every other text
   file in the REU filesystem.
7. **A `.c` file is edited in `edit` with its own font**: `charsets/c.fnt` (gordon.fnt plus the
   punctuation the C64 lacks) and a `c c` line in `charsets/fonts.map`.
8. **`tools/tasks.json` gains a C entry**: `build-tasks.ps1` runs `tools/cc-build.py` for it,
   the assembler pipeline for everything else; the binary goes through the same header check,
   pool budget check and REU seeding.

---

## What the investigation established

Everything a retarget needs on this side already exists; these are the numbers that bound the
design.

| Fact | Value | Source |
|---|---|---|
| Task slots / pool | 20 slots; **115 pages** = 29,440 B, contiguous runs only | `pool.inc`, [writing-relocatable-tasks.md](../writing-relocatable-tasks.md) §14 |
| Header | 256 B: magic, flags, origin, code size, **data size (1 byte)**, zp base/len, libMask (16-bit), name, fixup count/offset, `TASK_ABI` = 9 at byte 255 | [task-header.inc](../../src/kernel/task-header.inc) |
| Code body | file offset 256, runs at `origin + 256`, entry = its first byte | §2 of the guide |
| Fixups | 16-bit offsets to the **high** byte of in-image addresses; one byte delta each; `$FFFF` sentinel; table after the body | §2.1, §3, [check-task-headers.py](../../tools/check-task-headers.py) |
| Fixup derivation | three assemblies at `origin`, `+$100`, `+$200`; the diff of base↔shift yields the table, the check link validates it | §2.1 |
| Hardware stack | the 6502 page `$0100-$01FF`, one 256-byte image per task in REU; **initial SP = `$F7`** → 247 bytes; the IRQ handler and every syscall run on it | `initTCB_ptr` in [init.inc](../../src/kernel/init.inc), [irq.inc](../../src/kernel/irq.inc) |
| Zero page | per-task window `zp_base`/`zp_len`, `base + len ≤ $F0`, zeroed at spawn, DMA'd each switch; a **64-byte** window costs **+288 cycles per switch** (1121 → 1409, measured) | §4, [measure-cycles.py](../../tools/measure-cycles.py) |
| Instance buffer | `data_size` is **one byte** (≤ 255); the heap is `$1D40-$2000` = **704 bytes total** shared by every task (`shell` takes 105) | [init.inc](../../src/kernel/init.inc), `syscall.inc` |
| `kMalloc` | A = pages (1..64), the block returned in `kPtr`; page-granular; **may evict** another task when the pool is full | [kernel.md](../kernel.md) `kMalloc` |
| Per-task REU workspace | 4 KB per slot, zeroed at spawn, **no kernel call** (slot × 4096 + base) | §15 of the guide |
| Kernel API | `$E000` jump table (110 entries), 14 syscalls (8 and 9 inert), **14 libraries** (ids 0-13 → 2 `libMask` bits free) | [jumptable.inc](../../src/kernel/jumptable.inc), [syscall.md](../syscall.md), task-header.inc |
| Pool margins today | `prolog` 112/115 (margin 3), `musedit` 107, `basic` 105, `edit` 75, `shell` 24 | [check-pool-budget.ps1](../../tools/check-pool-budget.ps1) |
| Smallest tasks | `sidrst` 58 B of code (332 B file), `clock` 68, `blink` 76, `maze` 121 — the 256 B header is most of a small file | `tasks-out/*.bin` |
| Fonts | `gordon.fnt` has `[` `]` `^` `|` (a 2-px bar at `$5D`) but **no `_` `\` `{` `}` `@`**; `prolog.fnt` adds `_ $60`, `\ $A0`, `{ $74`, `} $6A`, `@ $DE` | `charsets/`, [seed-font.ps1](../../tools/seed-font.ps1) |
| Text encoding | screen codes; a-z `$01-$1A`, A-Z `$41-$5A`, and `_ $60`, `\ $A0`, `| $5D`, `[ $1B`, `] $1D`, `^ $1E`, `{ $74`, `} $6A`, `@ $DE`; `~` (`$7E`) and backtick have no code and **no key** | [build-reu.ps1](../../tools/build-reu.ps1) (`$plExtra`), [keyboard.inc](../../src/kernel/keyboard.inc) |
| `fonts.map` | one line today (`pl prolog`); `edit` reads the first 96 bytes and installs that font for the document's extension | [fonts.map](../../charsets/fonts.map), [edit.md](../edit.md) |

---

## The compiler

| Candidate | Licence | 6502 output | `float` | Fit here |
|---|---|---|---|---|
| **cc65** | zlib | `ca65` + `ld65`, small code | none | the roadmap's candidate: adds no licence obligation to a GPL-2.0-or-later tree; a mature 6502 C with a real assembler for the runtime; code size suits the pool |
| llvm-mos | Apache-2.0 (LLVM exception) | LLVM 6502 backend, best optimiser | yes (soft float) | most capable, by far the largest runtime; needs its "imaginary register" zero-page layout, another fixed ZP cost |
| Oscar64 | GPL-3.0 | own assembler | yes | fast and small, but a GPL-3 runtime makes every C task GPL-3 |
| vbcc | free, not open source | 6502 backend is a legacy port | yes | licence and backend both weak here |
| SubC | BSD-style | small 6502 backend | none | tiny, but a language subset of its own |

**Recommendation: cc65.** It is the only candidate whose licence adds nothing, whose code size
fits a 115-page pool, and whose assembler (ca65) is ordinary 6502 assembly the runtime can be
written in. Its lack of `float` is not the loss it would be on another OS: `fp.lib` is this
system's float engine, so a C `float` later means bindings to `fp.lib` (Phase 5), not a second
soft-float.

⚠️ **Verify in Phase 0, do not assume**: the licence statement, that `float`/`double` are
refused, the size of the `zeropage` segment the runtime needs, that `ld65` places segments at
absolute addresses in a custom config, that two links differing only in origin differ only in
address high bytes, and which `crt0`/`initlib` hooks the cc65 runtime calls.

---

## Could the compiler run on the C64?

Not a hardware impossibility — a cost. What the machine already has:

| Resource | On the machine | Source |
|---|---|---|
| Pool | **91 of 115 pages free at boot** (23,296 B, contiguous runs only) with the shell resident | `pool` at the shell prompt |
| Precedent | `basic` (an *interpreter*) is **62 code pages** (15,872 B), `prolog` 47 (12,032 B), `musedit` 64 (16,384 B) | `check-pool-budget.ps1` |
| Code room beyond the pool | 16 MB REU with **overlays**: code stays in the REU and swaps through a 2 KB window (`musedit`'s five overlays) — so code size is not the wall | [writing-relocatable-tasks.md](../writing-relocatable-tasks.md) §16 |
| Output path | the REU FS is **writable** (`fswrite.lib`: create/writeAt/save; `edit`, `musedit` and `copy` prove it), so a compiled `.tsk` can be saved from the machine | [lib-filesys.md](../lib-filesys.md) |
| Data room | `kMalloc` up to 64 pages (16 KB) per owner; instance heap 704 B; per-task REU workspace 4 KB | [kernel.md](../kernel.md), §15 of the guide |

What is missing is **a second compiler, and a linker for the runtime**:

1. **A C compiler is bigger than an interpreter of the same language.** A one-pass subset
   compiler written in 6502 assembly is *estimated* at 15-25 KB of code (60-100 pages) plus a
   symbol table, an input buffer and an output buffer — the size class of `basic`'s or
   `musedit`'s whole task, in assembly. Overlays put the code in the REU and make it *fit*,
   but the size is the work, and its bugs are a second set of C semantics to keep in step
   with cc65's.
2. **The machine has no assembler.** The C runtime (`src/clib`) is ca65 assembly, so an
   on-machine compiler would need it as **pre-built relocatable blobs** — assembled on the
   host by ca65, carrying their own fixup tables, which is the format the loader already
   uses — and a small linker to append them and apply the fixups. Another format and another
   tool, on the machine.
3. **Speed.** 1 MHz, and a compiler does more work per source line than an interpreter reading
   it once; a simple one-pass compiler on a few-hundred-line file is seconds to tens of
   seconds — acceptable, not the blocker, but no reason to pay for it twice.

The easy part is the one that sounds hard: the compiler knows its own fixups as it emits
them, so the header, the fixup table and the FS save are a write, not a derivation.

**When the answer flips.** If the aim were a *C-like language on the machine* rather than
this compiler: a C **interpreter** is an interpreter — the `basic`/`prolog` size class — and
gives an on-machine language without a code generator, a linker or a second semantics. Or a
deliberately tiny C subset compiler with the code in REU overlays and the runtime as a
pre-linked blob. Either is a plan of its own, and Phases 1-3 here (runtime, charset, font,
`.c` files on the machine) are common to both.

---

## The runtime

New directory `src/clib/`, ca65 syntax (`ca65` objects linked by `ld65` with the task's config).
Sizes are *estimates* until Phase 0.

| File | Holds | *estimate* |
|---|---|---|
| `crt0.s` | entry (`origin+256`): read `dataPtr`, set the software stack, parse `argv`, call `main`, exit | ~80 B |
| `zp.s` | the `zeropage` segment: cc65's runtime variables (`sp`, `sreg`, `ptr1..4`, `tmp1..4`, `regsave`) placed in the task's window | 0 B of code; **25-40 B of ZP** |
| `gos.s` | the kernel bindings: one small wrapper per call in the table below | ~5-15 B each |
| `stdio.s` | `putchar`, `puts`, `getchar`, `gets`, `printf` (a small `%d %u %x %c %s` formatter) | ~700-1,000 B |
| `string.s` | `memcpy`, `memset`, `memmove`, `strlen`, `strcmp`, `strncmp`, `strcpy`, `strchr`, `atoi`, `strtol` | ~350-500 B |
| `stdlib.s` | `malloc`/`free` over `kMalloc`/`kFree` (pages), `exit` over `SYS_EXIT` | ~60 B |
| `charset.s` | the ASCII↔screen-code table and the two converters | ~200 B |
| `include/gordonos.h` | prototypes and constants — one header, no libc headers to fight | — |

### `crt0` — the entry contract

```
1.  ld a kind (the .tsk / .com distinction is a manifest byte the build patches in)
    .com: kShareScreen (X = the parent shell)        -- no own surface
    .tsk: kAllocScreen (A = mode, kArg = colours)    -- its own, as every task does
2.  kEnableCursor (a terminal task wants its cursor), scroll region = the full screen
3.  __INSTBUF := dataPtr                             -- so C sees the instance buffer
    the software stack sits at dataPtr + 64 .. dataPtr + data_size
    (under KF_TAKES_ARGS the loader copies up to 64 argument bytes to the buffer's start)
4.  argv: split the buffer's argument string on spaces into a small pointer array;
    argc/argv are passed by the cc65 `none` target's convention (decision 4)
5.  jsr _main                                        -- after the runtime's own init
6.  exit(r): kFreeScreen (a .tsk that owns one), then SYS_EXIT
```

### The two stacks

| Stack | Where | Size | Bound |
|---|---|---|---|
| hardware (`$0100-$01FF`) | the task's 256-byte REU image, saved per task | **247 bytes** from SP = `$F7` | return addresses (2 B per `jsr`) **plus** the kernel's IRQ/syscall frames, which land on the same stack: ~25-30 B |
| software (cc65 locals, arguments, spills) | inside the instance buffer, above the 64 argument bytes | `data_size - 64`, e.g. 128 B | the manifest's `data_size`; `kMalloc` for a bigger one |

The hardware stack is the hard limit and it is a **language-subset rule**, not a bug to fix: the
6502 cannot move its stack out of page 1. A C program may not recurse deeply, and the runtime
must keep call depth low (`printf` is the worst case). Phase 0 measures the real frame cost of a
C call (cc65 pushes registers on the hardware stack too), and the guide states the depth.

### The kernel bindings (`gos.s`), first set

| C prototype | Kernel call | Notes |
|---|---|---|
| `void g_putch(int c)` | `kPrintChar` | ASCII → screen code first |
| `void g_puts(const char *s)` | `kPrintString` | `kPtr = s`; the codes converted on the way out |
| `int g_getch(void)` | `kReadKey` | screen code → ASCII; 0 = none |
| `int g_gets(char *buf, int max, int mode)` | `kReadString` | `kPtr`, `X` = mode and length flags as the shell passes them |
| `int g_waitkey(void)` | `kWaitKey` | |
| `void *g_alloc(int pages)` / `void g_free(void *p)` | `kMalloc` / `kFree` | `A` = pages; `kPtr` = block |
| `void g_exit(int code)` | `SYS_EXIT` | frees the surface and the malloc blocks |
| `void g_yield(void)` / `void g_sleep(int ticks)` | `SYS_YIELD` / `SYS_SLEEP` | |
| `int g_tid(void)` | `SYS_GETTID` | the slot number, for the 4 KB workspace address |
| `void g_newline(void)` / `void g_cls(void)` | `kNewline` / `kClearScreen` | |
| `void g_setscroll(int top, int bottom)` | `kSetScrollRegion` | |
| `void g_textcolor(int c)` | `kSetTextColor` | |
| `unsigned char g_charat(int col, int row)` | `kCharAt` | needs the task's char shadow armed |
| `void g_reu(void *buf, unsigned long addr, int len, int dir)` | `kReuToC64` / `kReuFromC64` | the 4 KB workspace, the filesystem streams |
| `int g_open(const char *name)` / `int g_read(int fd, void *buf, int len)` | `fsread.lib` | a library call: **the manifest's `libMask`** must carry `LIB_FSREAD` |

⚠️ **The library mask is not visible to the source gates.** `check-lib-declares.py` reads the
assembler sources' call sites; a C task's calls are in `src/clib/gos.s` (ca65 syntax) and its
`libMask` is a manifest field. Either that gate learns to scan `src/clib/*.s`, or a small
`tools/check-clib-declares.py` pairs the runtime's kernel calls with the manifest's `libMask`;
the plan needs one of them, or a call can ship with a library nobody declared.

### The libc subset (stage 1)

`stdio.h` (`printf` limited to `%d %u %x %s %c %%`, `puts`, `putchar`, `getchar`, `gets`),
`string.h` (the list above), `stdlib.h` (`malloc`/`free` in **pages** with a note, `exit`,
`atoi`), `gordonos.h` (the bindings). No `float` (decision 2). No `FILE *`: `fsread.lib`'s
record is an opaque struct plus `g_open`/`g_read`.

---

## The charset: ASCII inside, screen codes at the edge

C source is written in ASCII on the PC; a C64 screen is screen codes. They must meet somewhere,
and the plan puts the boundary in **the runtime**, not the source:

- **Inside the program everything is ASCII** — string literals, `printf`'s format string,
  `strcmp`, `toupper`, everything a C programmer expects. No clever rewriting of literals.
- **At the I/O edge the runtime converts**: `putchar` maps ASCII → screen code, `getchar` and
  `gets` map screen code → ASCII, through one 96-byte table in `charset.s`.

The table is the one `tools/build-reu.ps1` already uses to seed `.pl` files (`$plExtra` there),
and it is what the C64 keyboard produces:

| Character | Code | Character | Code | Character | Code |
|---|---|---|---|---|---|
| `a`-`z` | `$01`-`$1A` | `A`-`Z` | `$41`-`$5A` | space - `?` | ASCII as-is (`$20`-`$3F`) |
| `_` | `$60` | `\` | `$A0` | `|` | `$5D` |
| `[` | `$1B` | `]` | `$1D` | `^` | `$1E` |
| `{` | `$74` | `}` | `$6A` | `@` | `$DE` |

**Two characters C wants and the C64 cannot type or draw:** `~` and the backtick. The seed
script refuses both today (`no screen code for '~'`). The backtick is not needed; `~` is:
decision 3 offers it a key (the `C=` key's slot in `keyTableShift` produces `$00` today, which
nothing uses, and screen code `$7E` is a free glyph in `c.fnt`), or C without `~`.

---

## The machine side: sources, font, editor

**Sources.** `src/c/*.c` in the repo, in ASCII, compiled on the host. The copy seeded into the
image is screen codes, so `edit`, `type` and `dir` treat it like every other text file — written
by `build-reu.ps1` with the same table as `.pl`, and the two should share one script-side copy
of the map rather than keep two.

**The round trip.** Editing on the C64 changes the screen-code copy; compiling reads the host
`.c`. A `reufs.py` round trip converts back (the `$plExtra` table in reverse), documented in the
guide. Compiling on the C64 is a **non-goal** (see Risks).

**The font.** `charsets/c.fnt`, built by `tools/seed-font.ps1` from `gordon.fnt` exactly as
`prolog.fnt` is, so the two stay related:

| Code | Glyph | `gordon.fnt` today |
|---|---|---|
| `$60` | `_` | blank |
| `$A0` | `\` | solid block |
| `$74` | `{` | duplicate of `$65` |
| `$6A` | `}` | duplicate of `$67` |
| `$DE` | `@` | duplicate of `$66` |
| `$5D` | `|` (optional redraw: a 1-px bar) | a 2-px bar, usable as it is |
| `$7E` | `~` (only if decision 3 adds the key) | C64 graphics |

`[` `]` `^` need no change: `gordon.fnt` draws them from the PET set.

**The editor's map.** `charsets/fonts.map` gains one line:

```
c c
```

so `run edit hello.c` installs `c.fnt` while it runs and puts the previous font back when it
quits — the mechanism `prolog.fnt` already uses ([edit.md](../edit.md) *Fonts*). `edit.md` says
"that line is the only one today"; that sentence and the `build-reu.ps1` asset list follow.

---

## The toolchain and the build

New tool: `tools/cc-build.py` (host, Python — the gates are Python and the task build is
PowerShell, which calls it).

1. Read the `tools/tasks.json` entry (`kind: "c"`): source, `origin`, `fsName`, `dataSize`,
   `zpBase`/`zpLen`, `flags`, `libMask`, and the kind byte (`.tsk` or `.com`).
2. `ca65` the C output: `cl65 -t none -c` (or `cc65` + `ca65`), flags from the entry.
3. `ld65` three times with the task's linker config, at `origin`, `origin+$100` and
   `origin+$200`, each producing a raw image of the body (code + read-only data + a zero-filled
   `.bss`).
4. **Diff base against shift**: every offset whose byte moved by `+1` is a fixup. **Verify with
   the check link**: each listed byte must be `+2` there, and no other byte may differ. A byte
   that disagrees is a non-relocatable construct (or a false positive) and fails the build with
   the offset named — the contract the assembler pipeline already enforces.
5. Write `tasks-out/<name>.bin`: the 256-byte header (magic, flags, origin, code size =
   `len(body)`, data size, zp base/len, libMask, name, fixup count, fixup offset, `TASK_ABI`),
   the body, the fixup table, the `$FFFF` sentinel.
6. `check-task-headers.py` validates it with every other task (`build-tasks.ps1`).
7. `tools/check-pool-budget.ps1` gains the C tasks' rows (code pages from the file, libraries
   from the manifest).

`tools/gen-task-asm.ps1` must **skip** `kind: "c"` entries: it generates `assemble-tasks.asm`
and `gen-fixups.asm` for the KickAssembler pipeline, and neither can assemble a `.c` file.

**CI.** `ca65`/`ld65` are not in the tree, as KickAssembler is not: `build.yml` (and `vice.yml`,
which builds the tree too) gains an install step that **pins** a cc65 release by hash the way
KickAssembler is pinned, and fails with a sentence naming what is missing when the tools are
absent. No extra gate is needed — the build itself fails.

---

## Pool budget

Targets, *estimate* until Phase 0 measures them:

| Piece | Pages *estimate* | Note |
|---|---|---|
| `crt0` + `gos` + `charset` + the C code of `hello` | 2-3 | 512-768 B |
| `stdio` with `printf` | +2-4 | linked only when used: an archive member is pulled only for a symbol something references (verify in Phase 0) |
| `string`, `stdlib` | +1-2 | same rule |
| the C software stack | **0** | the instance buffer (`data_size`), not pool pages |
| `kMalloc` buffers | by need | a page or more; may evict another task when the pool is full |

So a `hello` should land at **≤ 4 pages** and `hexdump` at **≤ 8**, against the tightest
neighbours (`prolog` margin 3, `musedit` margin 8). If `hello` measures above 6 pages, Phase 0
says so and the runtime is trimmed (a `none`-target runtime with no scan, a smaller `printf`)
before anything else is built.

---

## Phases

### Phase 0 — the spike, no repository change

- [ ] Implemented and tested.

- Install cc65; compile `hello.c` and a struct-and-loop probe with the `none` target; record
  code+data bytes, the `zeropage` segment's size, the `ld65` map, the hardware stack bytes a C
  call costs, and how deep `printf` goes.
- Prove the three-link fixup derivation on the linked images (step 4 above) before anything is
  built on it.
- Replace every *estimate* here with the measured figure; settle [the compiler](#the-compiler).

### Phase 1 — the build pipeline

- [ ] Implemented and tested.

- `tools/cc-build.py`: manifest entry → three links → fixups → header → `tasks-out/<name>.bin`.
- `tasks.json` `kind: "c"`, `gen-task-asm.ps1` skipping it, `build-tasks.ps1` calling it, the
  build stamp covering `src/c/*.c` and `src/clib/*`.
- A `c` task in the manifest (`hello`) that builds and passes `check-task-headers.py`.
- CI: a pinned cc65 install in `build.yml` and `vice.yml`.

### Phase 2 — the runtime

- [ ] Implemented and tested.

- `src/clib/`: `crt0.s`, `zp.s`, `gos.s`, `stdio.s`, `string.s`, `stdlib.s`, `charset.s`,
  `include/gordonos.h`; the `.tsk`/`.com` startup split; `argv`; the exit path.
- The `libMask` check for the ca65 side (see the warning in [The runtime](#the-runtime)).
- `hello` prints and exits.

### Phase 3 — the font and the editor

- [ ] Implemented and tested.

- `charsets/c.fnt` in `seed-font.ps1` (the table in [The machine side](#the-machine-side-sources-font-editor));
  `charsets/fonts.map` gains `c c`; `build-reu.ps1` seeds both; `.c` sources seed as screen codes.
- If decision 3 says yes: `keyTableShift`'s `C=` slot → `$7E` (`~`) — replaces an unused `$00`
  entry, so no size change and no `TASK_ABI` bump.
- `edit` opens a `.c` file in `c.fnt`; the glyph bytes are checked against the table.

### Phase 4 — a real program

- [ ] Implemented and tested.

- `hexdump.c` (a `.com`): argv, `fsread.lib` through `gos.s`, `printf("%02x ")`, a loop and a
  struct — the proof that the pool budget and the runtime hold for real code.
- Its pool budget row, its REU seed and its `limitations.md`/`quick-start.md` entries.

### Phase 5 — float, if wanted

- [ ] Implemented and tested.

- Bindings over `fp.lib`'s `kFpCall` with its five-byte value as an opaque
  `typedef struct { unsigned char b[5]; } gos_float;` and `gos_fp_add`/`_sub`/`_mul`/`_div`/
  `_cmp`/`_to_int`/`_from_int` — `fp.lib` is 8 eager pages, so only a task that names `LIB_FP`
  pays for it.

### Phase 6 — documentation and the lists

- [ ] Implemented and tested.

- A new `docs/c.md`: the language subset, the runtime, the stacks, the charset, the round trip,
  the toolchain commands.
- `writing-relocatable-tasks.md`: a C section pointing at it (and what it asks of the header).
- `development.md`: the pipeline step, the CI install, this plan retired to
  `Documents/GordonOSPlans/`.
- `limitations.md` §11 row, `future-improvements.md` §11 status, `features.md`, `edit.md`'s
  `fonts.map` paragraph, `quick-start.md` if the example ships.

---

## Tests

| Test | What it proves |
|---|---|
| `tools/cc-build.py --selftest` | the fixup derivation rejects a non-relocatable construct (a byte that is not a fixup is injected and must fail) and accepts a good one |
| `check-task-headers.py` (build) | the C-built header is well-formed: magic, size identity, trailer offsets, fixups in range and increasing, `$FFFF`, `TASK_ABI` at 255, origin aligned |
| `tests/py65/c_task_load.py` | the C binary loads at a pool page other than its origin under py65 and runs: globals and literals relocate, `putchar` reaches the screen, exit returns to the shell |
| `tests/py65/c_charset.py` | the ASCII↔screen-code table is the one the keyboard and the seed script use; every character it names has a glyph in `c.fnt`, and `c.fnt`'s bytes are `gordon.fnt`'s outside the overridden codes |
| VICE, `hello` and `hexdump` | a compiled task on the machine: `run hello` prints and exits; `hexdump` reads a file; the cursor and the screen are left as a task leaves them |
| VICE, `edit hello.c` | the document opens in `c.fnt` and `{ } [ ] | \ _ @` render |
| `measure-cycles.py` | a switch with the C ZP window (the 64-byte figure is already pinned) and the `crt0` startup cost, with ceilings |
| `check-pool-budget.ps1` | `hello` and `hexdump` rows: the targets in [Pool budget](#pool-budget) |

---

## Decisions to make

1. **The compiler.** *Recommended:* cc65, with its facts verified in Phase 0.
2. **Float.** *Recommended:* none in stage 1; `fp.lib` bindings in Phase 5 as explicit functions
   over a five-byte struct, not a language `float`. The alternative is a compiler with its own
   float, paid for in size and licence.
3. **`~`.** *Recommended:* add it — `keyTableShift`'s unused `C=` slot → `$7E`, a glyph at `$7E`
   in `c.fnt`, one row in the charset table. C without `~` is a subset nobody enjoys. The
   alternative is to document `~` as unavailable.
4. **`main`'s signature.** *Recommended:* `int main(int argc, char **argv)` with `argv`
   pointers into the instance buffer; the argument passing follows whatever the cc65 `none`
   target's startup expects.
5. **The C stack's home.** *Recommended:* inside the instance buffer (`data_size`, above the
   argument bytes) — no pool page, no `kMalloc`. `kMalloc` stays the answer for a bigger stack
   or a big buffer, with the eviction caveat stated.
6. **Static libc or a `LIB_CLIB`.** *Recommended for stage 1:* static (linked by `ld65`);
   `libMask` has two free bits (ids 14, 15) if a shared, lazy libc ever earns its pages.
7. **Reentrancy.** *Recommended:* a C task is single-instance and ordinary (`KF_RELOCATABLE`
   only); its globals live in the image, so eviction restores it cold (documented). A reentrant
   C task would mean no globals — out of scope.
8. **The charset boundary.** *Recommended:* ASCII inside, screen codes at the I/O edge in the
   runtime (this document's design). The alternative — screen-code string literals — forces
   every format string and `strcmp` in the program to know the table.

---

## Risks and non-goals

- **The hardware stack, 247 bytes.** A C call costs at least 2 bytes of it, and the kernel's IRQ
  frames take ~25-30 more. Deep recursion and deep `printf` chains are out; the guide must say
  so with the measured numbers.
- **Two assemblers in one tree.** KickAssembler for the kernel and the asm tasks, ca65 for the C
  runtime: two dialects, two tool installs, two things to pin in CI.
- **The pool.** A C task pays for its runtime before it pays for its program. The archive
  linker's reference-only pull is what keeps a `hello` cheap; Phase 0's measurement is the gate
  on the whole project.
- **Compiling on the C64 is out of scope** — not because the machine could not do it
  ([Could the compiler run on the C64?](#could-the-compiler-run-on-the-c64) has the numbers and
  what it would take), but because it means a second compiler in assembly. Editing `.c` on the
  C64 works because the file is a plain text file in the REU FS, and the round trip back to the
  host is documented (Phase 3).
- **Rebuild on an ABI bump.** A C-built binary carries `TASK_ABI` like any other; the task build
  regenerates it, and `? built for another gordonOS` is the same message.
- **False fixups.** The three-link diff finds every byte that moved by 1; a *data* byte that
  happens to differ that way between links is a false positive the check pass catches. The
  assembler pipeline lives with the same rule today.
