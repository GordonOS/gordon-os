# A C compiler for GordonOS — implementation plan

> Item §11 of [future-improvements.md](../future-improvements.md) (rank 10 in its *Recommended
> order*). Figures are read from the built tree at `d3fc57e` unless marked **Phase 0** — those
> were measured with cc65 V2.19 while this plan was written.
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
- [The bindings: every kernel entry, every library](#the-bindings-every-kernel-entry-every-library)
- [The charset: ASCII inside, screen codes at the edge](#the-charset-ascii-inside-screen-codes-at-the-edge)
- [Sources and the build pipeline](#sources-and-the-build-pipeline)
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
host-side, exactly as KickAssembler is. C is a *host* language in the other sense too: a `.c`
file lives in `src/c/` and is compiled on the PC, is not seeded into the REU filesystem, and is
not edited in `edit`. A C source is full of `{ } [ ] \ _ @`, glyphs `gordon.fnt` cannot draw,
and there is no C font (see [The charset](#the-charset-ascii-inside-screen-codes-at-the-edge)).

**Acceptance.**

- `hello.c` builds to a relocatable task; `run hello` loads it into the pool at whatever page
  is free, it prints, it exits.
- **Every kernel entry, every library call row and every syscall is callable from C**, and a
  gate fails the build when the kernel gains an entry the binding table does not cover.
- A real program — a `hexdump` command is the candidate — fits the pool with room to spare and
  exercises argv, `fsread.lib`, `printf` and a struct.
- The C-built binary is an ordinary task binary: it passes `check-task-headers.py` and
  `check-pool-budget.ps1`, it is seeded in the REU image like every other task, and
  `? built for another gordonOS` on an ABI bump.
- **No kernel change, no `TASK_ABI` bump, no new jump-table entry, no keyboard change, no
  font.**

---

## The design in one page

1. **Host-side toolchain.** cc65 (`cl65`/`ca65`/`ld65`) compiles and links on the PC, the way
   KickAssembler assembles the kernel. There is no compiler on the C64 and none is planned; and
   no `.c` file goes on the C64 either.
2. **A C task is an ordinary task binary**: 256-byte header, code body at file offset 256, the
   high-byte fixup table after it. The loader, the ABI and the syscalls are untouched.
3. **Fixups are derived the way they already are**: link the program three times, at
   `origin + 256`, `+$100` and `+$200`; every byte whose value moved by 1 between the first two
   is a fixup, and the third link is the check pass. The base is `origin + 256` because that is
   where the body runs and the loader's delta is `load_page - (origin_page + 1)`
   ([dynload.inc](../../src/kernel/dynload.inc)).
4. **cc65's own library is the libc.** `stdio.h`, `string.h`, `stdlib.h`, `ctype.h` come from
   `none.lib` unchanged; the platform supplies only the hooks cc65 leaves undefined — `_write`
   and `_read` — and replaces the empty heap with `malloc`/`free` over `kMalloc`/`kFree`. So
   `printf`, `sprintf`, `strcmp`, `atoi`, `toupper` and the rest work with no second C library
   to write or to keep in step.
5. **The bindings are generated and complete.** One spec table names, per kernel entry, its C
   prototype and register contract; `tools/gen-clib.py` emits `include/gordonos.h` and
   `gos.s` from it; a `-Check` gate proves every `k*` of `jumptable.inc`, every row of
   `libJumpLo/Hi` and every `SYS_*` has a binding; and the task's `libMask` is **derived from
   the link** (the map says which bindings the program referenced), never declared by hand.
6. **Memory.** cc65's `zeropage` segment sits in the task's own ZP window (`zp_base`/`zp_len`,
   DMA'd per switch) — **26 bytes, measured**; the C software stack sits in the instance buffer
   (`data_size`), so it costs no pool page; anything larger is `kMalloc`ed.
7. **Strings are ASCII inside the program**; the runtime converts at the I/O boundary
   (`_write`, `_read`).
8. **`tools/tasks.json` gains `lang: "c"`**: `build-tasks.ps1` runs `tools/cc-build.py` for it
   and the KickAssembler pipeline for everything else; `gen-task-asm.ps1` skips it; the binary
   goes through the same header check, pool budget check and REU seeding.
9. **Nothing below `$E000` moves**: same header, same loader, same ABI, same call entries.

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
| Fixup delta | `load_page - (origin_page + 1)` — so the image the fixups are derived from is the one linked at `origin + 256` | [dynload.inc](../../src/kernel/dynload.inc) (`dlDelta`) |
| Hardware stack | the 6502 page `$0100-$01FF`, one 256-byte image per task in REU; **initial SP = `$F7`** → 247 bytes; the IRQ handler and every syscall run on it | `initTCB_ptr` in [init.inc](../../src/kernel/init.inc), [irq.inc](../../src/kernel/irq.inc) |
| Zero page | per-task window `zp_base`/`zp_len`, `base + len ≤ $F0`, zeroed at spawn, DMA'd each switch; a **64-byte** window costs **+288 cycles per switch** (1121 → 1409, measured) | §4, [measure-cycles.py](../../tools/measure-cycles.py) |
| Instance buffer | `data_size` is **one byte** (≤ 255); the heap is `$1D40-$2000` = **704 bytes total** shared by every task (`shell` takes 105) | [init.inc](../../src/kernel/init.inc), `syscall.inc` |
| `kMalloc` | A = pages (1..64), the block returned in `kPtr`; page-granular; **may evict** another task when the pool is full | [kernel.md](../kernel.md) `kMalloc` |
| Per-task REU workspace | 4 KB per slot, zeroed at spawn, **no kernel call** (slot × 4096 + base) | §15 of the guide |
| Kernel API | `$E000` jump table (91 slots, full), **114 `k*` names** in all (two of them aliases), **12 syscalls** numbered 0-13 (8 and 9 inert), **14 libraries** (ids 0-13, **56 call rows**; 2 `libMask` bits free) | [jumptable.inc](../../src/kernel/jumptable.inc), [syscalls.inc](../../src/kernel/syscalls.inc), [syscall.md](../syscall.md), `libJumpLo/Hi` in [main.asm](../../src/main.asm) |
| Pool margins today | `prolog` 112/115 (margin 3), `musedit` 107, `basic` 105, `edit` 75, `shell` 24 | [check-pool-budget.ps1](../../tools/check-pool-budget.ps1) |
| Smallest tasks | `sidrst` 58 B of code (332 B file), `clock` 68, `blink` 76, `maze` 121 — the 256 B header is most of a small file | `tasks-out/*.bin` |
| Text encoding | screen codes; a-z `$01-$1A`, A-Z `$41-$5A`, `_ $60`, `\ $A0`, `| $5D`, `[ $1B`, `] $1D`, `^ $1E`, `{ $74`, `} $6A`, `@ $DE`; `~` (`$7E`) and backtick have no code | [build-reu.ps1](../../tools/build-reu.ps1) (`$plExtra`), [keyboard.inc](../../src/kernel/keyboard.inc) |

### Measured in the Phase 0 spike

cc65 V2.19, `-t none`, a custom `ld65` config; nothing of the spike is in the tree.

| Measurement | Value |
|---|---|
| `hello` — fib, a 3-entry pointer table, a 16-byte buffer | body **576 B = 3 pages**: CODE 455, RODATA 33, DATA 37, BSS 16, STARTUP 23, ONCE 12 |
| `printf` + `puts` + a `_write` hook | body **2,584 B = 11 pages**: CODE 2,246, RODATA 176, DATA 79, BSS 48, STARTUP 23, ONCE 12 |
| `printf` + `sprintf` + `malloc` + `getchar`/`gets` + `string.h` + `ctype.h` | body **4,395 B = 18 pages**: CODE 3,945, RODATA 188, DATA 89, BSS 120, STARTUP 23, ONCE 30 |
| cc65's zero page | **26 bytes**: `c_sp`, `sreg`, `regsave` (+1), `ptr1..4`, `tmp1..4`, `regbank`; the `none` config reserves `$1F` |
| the fixup derivation on `hello` | **55 fixups**; base → shift is +1 at exactly those and no other byte changed; the check link is +2 at exactly those 55 and nothing else |
| an absolute-address binding | `.export _kPrintChar := $E000` makes the C call `jsr $E000` — 3 bytes, no wrapper code — and it is **not** a fixup (the address is the same in all three links) |
| which bindings a program used | the ld65 map's *Imports list* names every symbol the program references with its definer (`_kPrintChar (gos.o):`), and omits unreferenced exports — so the `libMask` can be derived from the link |
| `ld65` `fill = yes` | pads the file to the MEMORY area's whole `size` (40,960 B for `$A000`), so the body is trimmed to the map's highest segment end (`max End - start + 1`) |
| the built `hello.com` | **3,034 B = 12 pages**, **308 fixups**, ZP `$02`/`$20`, `dataSize` 255, `libMask` derived = `LIB_SCREEN` (from `kShareScreen` alone) - 256 + 3,034 + 2x308 + 2 = 3,908 B on disk |
| `hello` on the machine | `hello` at the shell prompt printed `hello from C (2 bytes of three)` then `fib(0)`..`fib(9)` (recursion through the C stack in the instance buffer), exited, and `ps` worked afterwards - `ps` showed the shell at `$5300`, so the task was loaded at a page that is not its `$5100` origin and the 308 fixups did their work |
| `hello` with argv and `malloc` | **5,140 B = 21 pages**, 592 fixups (printf 2.3 KB of it); `cgets` (stdio input) **4,927 B = 20 pages**, 558 |
| what the runtime costs | `start.c` 766 B (the argv splitter - cc65's pointer-loop code is verbose), `read.c` 347, `charset.c` 298 (96 of them the table), `heap.c` 133, `write.c` 123, `args.s` 2, `crt0.s` 33 - ~1.7 KB, against the 3,034 B of the first `hello` (12 pages) |
| what the 12 pages are | cc65's `printf` chain ~2.3 KB (`_printf` 933, `ltoa` 149, `ctype` 139, `fwrite` 123, `vfprintf` 105, ...), the task 251, `hook.c` 313 (96 of them the charset table), the runtime 73 + 23 |
| the startup module | `__STARTUP__` is what pulls a module's STARTUP segment into the link; our own `crt0.o`, listed before `none.lib`, replaces the library's. `none.lib` then supplies `zerobss`, `condes` (`initlib`/`donelib`), `_heap` and the runtime helpers |
| the stdio hook | `fwrite.s` and `none/puts.s` import **`_write`** and nothing else; the whole-libc probe leaves **`_read`** as the only other. `none.lib` supplies neither |
| `main(argc, argv)` | the compiler emits `.forceimport initmainargs`; cc65's own `callmain` (23 B) pushes `__argv`/`__argc` and `jsr _main`. Both are ours to supply (`none.lib` has neither) |
| the vendor drop | the Windows snapshot (`bin`, `include`, `lib`, `cfg`, `asminc`, `html`, `samples`, `target`) sits at `C:\tools\c64\cc65`; there is **no** `libsrc`, so cc65's own sources are reference-only |

---

## The compiler

| Candidate | Licence | 6502 output | `float` | Fit here |
|---|---|---|---|---|
| **cc65** | zlib | `ca65` + `ld65`, small code | none | the roadmap's candidate: adds no licence obligation to a GPL-2.0-or-later tree; a mature 6502 C with a real assembler for the runtime; code size suits the pool |
| llvm-mos | Apache-2.0 (LLVM exception) | LLVM 6502 backend, best optimiser | yes (soft float) | most capable, by far the largest runtime; needs its "imaginary register" zero-page layout, another fixed ZP cost |
| Oscar64 | GPL-3.0 | own assembler | yes | fast and small, but a GPL-3 runtime makes every C task GPL-3 |
| vbcc | free, not open source | 6502 backend is a legacy port | yes | licence and backend both weak here |
| SubC | BSD-style | small 6502 backend | none | tiny, but a language subset of its own |

**Recommendation: cc65**, confirmed by Phase 0: the target (`-t none`), a custom `ld65`
config, the three-link fixup derivation and a bare `_write` hook all work, and the code sizes
land where the pool needs them. Its lack of `float` is not the loss it would be on another OS:
`fp.lib` is this system's float engine, so a C `float` later means bindings to `fp.lib`
(Phase 4), not a second soft-float.

Remaining to verify in Phase 1: the licence statement as shipped, and that `float`/`double` are
refused (a compile error) rather than silently mis-compiled.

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
3. **The source itself.** A C source is written with `{ } [ ] \ _ @ ^ |`, and on this machine
   the text is screen codes with no glyph for most of those in `gordon.fnt`; a C editor on the
   C64 would need a font's worth of new art before the first keystroke.

The easy part is the one that sounds hard: the compiler knows its own fixups as it emits
them, so the header, the fixup table and the FS save are a write, not a derivation.

**Decision: the compiler stays on the host.** This plan's runtime, bindings and build pipeline
are common to both, so an on-machine compiler would add to this work, not replace it. **When
the answer flips:** if the aim were a *C-like language on the machine* rather than this
compiler, a C **interpreter** is an interpreter — the `basic`/`prolog` size class — and gives
an on-machine language without a code generator, a linker or a second semantics.

---

## The runtime

New directory `src/clib/`, ca65 syntax (`ca65` objects linked by `ld65` with the task's
config). Sizes are the **Phase 0** measurements, plus *estimates* where none was taken.

| File | Holds | Size |
|---|---|---|
| `crt0.s` | the `STARTUP` segment: read `dataPtr`, point `c_sp` at the instance buffer, `jsr zerobss`, `jsr callmain`, exit through `SYS_EXIT` | 23 B (cc65's own is 23 B, measured) |
| `gos.s` | **generated** from `gos.spec`: one absolute alias per binding, plus the shims | 0 B for the aliases (measured); *estimate* 300-400 B of shims |
| `gos.spec` | the binding table — the input to `tools/gen-clib.py` | — |
| `args.c` | `initmainargs` + `callmain`: split the instance buffer's argument string into `__argc`/`__argv`, push them, call `_main` | *estimate* 60 B |
| `hook.c` | `_write` (ASCII → screen code → `kPrintChar`) and `_read` (keyboard → ASCII): the two hooks cc65's stdio calls | *estimate* 60 B |
| `heap.c` | `malloc`/`free`/`calloc`/`realloc` over `kMalloc`/`kFree` (pages) | *estimate* 150 B |
| `charset.s` | the ASCII → screen-code table and the reverse, 96 bytes each | *estimate* 220 B of data + 30 B of code |
| `include/gordonos.h` | **generated**: every binding's prototype, the `SYS_*` and `LIB_*` constants, the charset helpers | — |
| `include/gordonos_extra.h` | the hand-written parts: structs (a file record, the float value) and macros | — |

There is **no** `stdio.s`, `string.s` or `stdlib.s`: cc65's `none.lib` is the libc (Phase 0).

### `crt0` — the entry contract

```
1.  c_sp := dataPtr + 64          -- the C software stack, above the argument bytes
2.  jsr zerobss                   -- cc65's: zero the BSS segment in the code body
3.  jsr callmain                  -- args.c: fills __argc/__argv, pushes them, jsr _main
4.  on return from _main: run the destructors, then SYS_EXIT (A = the return code)
```

- The `.tsk`/`.com` distinction is an assembly task's: a `.com` takes the shell's display
  (`kShareScreen`), a `.tsk` allocates its own (`kAllocScreen`). The manifest's `kind` says
  which, and the startup branches on it - settled in Phase 2.
- `kEnableCursor`, the scroll region, and the exit path (`kFreeScreen` before the display is
  handed back) follow the task-writing guide's rules; a C task is an ordinary task.

### The two stacks

| Stack | Where | Size | Bound |
|---|---|---|---|
| hardware (`$0100-$01FF`) | the task's 256-byte REU image, saved per task | **247 bytes** from SP = `$F7` | return addresses (2 B per `jsr`) **plus** the kernel's IRQ/syscall frames, which land on the same stack: ~25-30 B |
| software (cc65 locals, arguments, spills) | inside the instance buffer, above the 64 argument bytes | `data_size - 64`, e.g. 128 B | the manifest's `data_size` (≤ 255); `kMalloc` for a bigger one |

The hardware stack is the hard limit and it is a **language-subset rule**, not a bug to fix: the
6502 cannot move its stack out of page 1. A C program may not recurse deeply, and the runtime
must keep call depth low (`printf` is the worst case). Phase 2 measures the real frame cost of
a C call (cc65 pushes registers on the hardware stack too) under py65, and the guide states the
depth.

### The libc

cc65's `none.lib` supplies everything except the hooks, so the runtime has no C library of its
own to write:

- `stdio.h` — `printf`/`sprintf`/`snprintf`/`puts`/`putchar`/`getchar`/`gets`/`fwrite`, over
  the two hooks `_write` and `_read`;
- `string.h`, `stddef.h`, `ctype.h`, `limits.h` — as cc65 implements them;
- `stdlib.h` — `atoi`, `strtol`, `rand`, `qsort`, ... are cc65's; **`malloc`/`free` are
  replaced** (`heap.c`), because cc65's heap comes from a linker `HEAP` area that a task binary
  does not have and its `_heap.o` leaves the heap empty.

**Compatibility is the rule for every one of these: a runtime function may not shadow a cc65
one with a subset.** A program is ordinary cc65 C, and a standard function it calls must behave
as C says it does — including `printf`'s flags, width, precision and `l` modifier. So a
replacement has to be *better* than cc65's, never merely smaller:

- **A C `printf` is not the way to shrink it.** A faithful one written in cc65 C (`%d %i %u %o
  %x %X %c %s %p` with flags/width/precision/`l`, no division — a power-of-ten subtraction table
  and shifts) measured **6,816 B / 27 pages** for `hello`, against **4,723 B / 19 pages** with
  cc65's own stdio: the `unsigned long` conversions pull the long arithmetic helpers, and the
  field logic is far more code than cc65's assembly `vfprintf` (933 B) + `ltoa` (149) +
  `fwrite` (123) + `ctype` (139). **The printf win has to be hand-written 6502**, and until it
  exists cc65's stdio is what ships — a bigger image, not a different behaviour.
- What *did* pay, and is in: the runtime objects are archived into `clib.lib` (ld65 pulls only
  what the link needs) and the link lists both libraries twice (`clib, none, clib, none`) so the
  runtime's own imports are resolved — `hello` 5,414 → 4,723 B (22 → 19 pages), `cgets` 5,201 →
  5,041 B (21 → 20 pages).

---

## The bindings: every kernel entry, every library

The requirement is that **anything an assembly task can call, a C task can call**: the `$E000`
jump table, the pinned stubs that are not table entries (`kScrollRegionDown`, `kSprite*` at
`$CDDE`, `kSpriteV*`, `kOv*`, `kSid*`, `kIpc*`, `kLibHold`, `kJoyCall`, `kMouseCall`), the 56
library call rows, and the 12 syscalls.

### Three shapes, one binding each

1. **An alias — zero bytes of code.** A kernel entry has a constant address, so ca65 can give
   it a symbol: `.export _kPrintChar := $E000`. cc65 then compiles `kPrintChar(c)` to
   `jsr $E000` — the same three bytes an assembly task writes, with no wrapper in between. The
   register contract rides on cc65's `__fastcall__` rule (the last parameter of an 8-bit
   function arrives in A, a 16-bit one in A/X):

   ```c
   void __fastcall__ kPrintChar(unsigned char c);      /* A = c  -> jsr $E000 */
   unsigned char __fastcall__ kReadKey(void);          /* A = key <- jsr $E018 */
   ```

   Phase 0 confirmed the emitted code, and that the absolute address is **not** picked up as a
   fixup.

2. **A shim — a few bytes of asm.** A call whose arguments are in X/Y (or in `kArg`, or through
   a pointer in `kPtr`) gets a wrapper in `gos.s` that pops its arguments from the cc65 software
   stack and loads the registers the kernel documents:

   ```c
   void kSetCursor(unsigned char col, unsigned char row);   /* X = col, Y = row */
   void kReuToC64(const void *buf, unsigned long reu, unsigned len);  /* kPtr = buf, kArg+4 = len */
   ```

   The wrapper also has to respect the kernel's documented clobbers — in particular a routine
   that may switch away (`kMalloc` evicting, `SYS_SLEEP`) returns with X = `curTask` broken.
   That class stays in asm, where the park is visible.

3. **A decision to not bind — named in the spec, never silent.** Some entries cannot be given a
   C signature without inventing a type: `kSyscall` (the bindings replace it), `kFpCall` (a
   five-byte value), `kOvInit`/`kOvChange` (a control block), `kDynLoad` (the loader's own
   interface), `kSpriteVUpdate` (a task hook address). Each is a spec row with `unbound` and
   the reason; the completeness gate requires *every* entry to have a row, so an entry cannot
   be forgotten — it can only be declined on the record.

### The spec, and what generates from it

`src/clib/gos.spec` holds one row per entry: the kernel name, the shape (`alias`/`shim`/
`unbound`), the register contract, the library and the C prototype. `tools/gen-clib.py` reads
it and writes:

- `src/clib/include/gordonos.h` — the prototypes, `SYS_*` from
  [syscalls.inc](../../src/kernel/syscalls.inc), `LIB_*` from [main.asm](../../src/main.asm)'s
  library order, the task-header flags from [task-header.inc](../../src/kernel/task-header.inc);
- `src/clib/gos.s` — the aliases and the shims.

The library of a call is **not** hand-written for a library entry: `gen-clib.py` derives it from
`libEntryCount` + `libJumpLo`/`libJumpHi` in `src/main.asm`, the one authority
`check-lib-ids.ps1` already guards. Only the non-table stubs (`kSpriteVPos` → sprmult, `kOvInit`
→ overlay, ...) carry a hand-written library tag.

### The completeness gate

`tools/gen-clib.py -Check` (in `gates.yml`, and called by `build-kernel.ps1` beside the three
document gates) parses `src/kernel/jumptable.inc` (every `.const k*`), `src/main.asm`'s
`libJumpLo`/`libJumpHi` rows and `src/kernel/syscalls.inc`, and fails when:

- a kernel entry, library call row or syscall has no row in the spec;
- a spec row names a `k*` that is not a kernel entry, or a library id that does not own that
  call row;
- the generated `gordonos.h` or `gos.s` is not what the spec produces;
- a generated prototype collides with a name cc65's own headers declare.

So a new jump-table entry cannot land without either a C binding or a recorded `unbound`.

### `libMask` is derived from the link

A C task's header needs the library bits of everything it calls: eager libraries load at spawn
from the mask, lazy ones on the first call to their entry, and a lazy library's entry reloads
through `libLazy` — all transparent, because the binding *is* the call entry.

`check-lib-declares.py` derives that mask for an assembly task by scanning its `.asm` sources;
it cannot see a `.c` file. It does not need to: after the three links the ld65 map's *Imports
list* names every binding the program referenced (`_kPlot (gos.o): ...`), `cc-build.py` maps
each to its library through the spec, and ORs the bits into the header. A mismatch against a
manifest-declared list, where the manifest has one, fails the build naming the call. `check-pool-
budget.ps1` then reads the mask from the header as it does for every task, and gets its
`$LiveLazy` row for a C task from the same derivation — the build writes the lazy set beside the
binary (`tasks-out/<name>.lazy`) and the script reads it when it is there.

---

## The charset: ASCII inside, screen codes at the edge

C source is written in ASCII on the PC; a C64 screen is screen codes. They must meet somewhere,
and the plan puts the boundary in **the runtime**, not in the source:

- **Inside the program everything is ASCII** — string literals, `printf`'s format string,
  `strcmp`, `toupper`, everything a C programmer expects. No clever rewriting of literals.
- **At the I/O edge the runtime converts**: `_write` maps ASCII → screen code, `_read` maps
  screen code → ASCII, through the two tables in `charset.s`.

The table is the one `tools/build-reu.ps1` already uses to seed `.pl` files (`$plExtra` there),
and it is what the C64 keyboard produces:

| Character | Code | Character | Code | Character | Code |
|---|---|---|---|---|---|
| `a`-`z` | `$01`-`$1A` | `A`-`Z` | `$41`-`$5A` | space - `?` | ASCII as-is (`$20`-`$3F`) |
| `_` | `$60` | `\` | `$A0` | `|` | `$5D` |
| `[` | `$1B` | `]` | `$1D` | `^` | `$1E` |
| `{` | `$74` | `}` | `$6A` | `@` | `$DE` |

**Two characters have no screen code at all: `~` and the backtick.** Both are legal in C string
literals and neither can be printed or typed on this machine, so both reach the screen as the
substitute the table gives for an unknown character — Phase 2 settles what (the honest answer is
`?`). C itself needs neither: `~` is not required (`!=`, `&&`, `||`, `!` are what ordinary code
uses) and the backtick only ever appears in literals. That is a documented limitation, not a
work item: no new font, no new key.

**What this costs elsewhere:** a `.c` file is **not** seeded into the REU filesystem and not
edited on the machine. `gordon.fnt` has no glyph for `_ \ { } @`, so `edit` would draw five of
the program's punctuation characters as something else, and there is no C font in this plan. The
source of truth is the host file in `src/c/`.

---

## Sources and the build pipeline

**Sources.** `src/c/*.c` in the repo, in ASCII, compiled on the host. Nothing is seeded from
`src/c/` into the image: the compiled task is, the source is not. One consequence to state in
the guide: a C task's *file* is `fsName` in `tools/tasks.json`, exactly as an assembly task's
is.

**New tool: `tools/cc-build.py`** (host, Python — the gates are Python and the task build is
PowerShell, which calls it).

1. Read the `tools/tasks.json` entry: `name`, `source` (a `.c` file), `origin`, `fsName`,
   `kind`, `dataSize`, `zpBase`/`zpLen`, `flags`, `lang: "c"`, and an optional `libraries`.
2. `cl65 -t none -c` each source, then `ld65` three times with the generated task config, at
   `origin + 256`, `+$100` and `+$200`, each producing the raw body (code + read-only data +
   data + zero-filled BSS).
3. Trim each image to the map's highest segment end (`max End - start + 1`) — with `fill = yes`
   ld65 writes the whole MEMORY area, 40,960 B for a `$A000` area (Phase 0).
4. **Diff base against shift**: every offset whose byte moved by `+1` is a fixup. **Verify with
   the check link**: each listed byte must be `+2` there and no other byte may differ. A byte
   that disagrees is a non-relocatable construct, and the build fails naming the offset — the
   contract the assembler pipeline already enforces.
5. Derive the `libMask` from the map's imports (see above).
6. Write `tasks-out/<name>.bin`: the 256-byte header (magic, flags, origin, code size =
   `len(body)`, data size, zp base/len, libMask, name, fixup count, fixup offset, `TASK_ABI`),
   the body, the fixup table, the `$FFFF` sentinel.
7. `check-task-headers.py` then validates it with every other task, `check-pool-budget.ps1`
   counts its pages, and `build-reu.ps1` seeds it.

**The linker config** is generated per task (under `temp/`): the task's `origin + 256` as the
`MAIN` start, a `size` of the pool's largest possible run (`$C600 - start`), `fill = yes`, the ZP
area at the task's `zp_base` with `zp_len` as its size, and the segments
`ZEROPAGE/STARTUP/LOWCODE/ONCE/CODE/RODATA/DATA/BSS` — the order `ld65`'s `none.cfg` uses.
`__STACKSTART__`/`__STACKSIZE__` are not used (the C stack is set by `crt0`), and the `CONDES`
features stay so that cc65's `initlib`/`donelib` constructors work.

**`gen-task-asm.ps1` must skip `lang: "c"` entries** — it generates `assemble-tasks.asm` and
`gen-fixups.asm` for the KickAssembler pipeline, and neither can assemble a `.c` file.

**The build stamp** covers `src/c/*.c`, `src/clib/*` and the spec, so a runtime edit rebuilds
every C task.

**Tools and CI.** `tools/toolpaths.ps1` resolves the cc65 directory from `.vscode/settings.json`
(gitignored; the sample gains `vs64.cc65InstallDir`) with an environment override (`CC65_DIR`),
and `cc-build.py` fails with a sentence naming the missing tool. CI has no cc65: `build.yml`
(and `vice.yml`, which builds the tree) gains an install step that **pins** the cc65 V2.19
source tarball by sha256 (`https://github.com/cc65/cc65/archive/refs/tags/V2.19.tar.gz`, built
with the runner's `make`, cached in `.tools` like KickAssembler) — cc65's GitHub releases carry
no binary assets (checked).

---

## Pool budget

The Phase 0 measurements replace the earlier estimates:

| Piece | Pages | Note |
|---|---|---|
| `crt0` + `args` + `hook` + `charset` + the C code of `hello` | **3** | measured: 576 B with cc65's own printf-free runtime; *estimate* ~900 B with our `crt0`, `hook`, `charset` |
| `printf` + `puts` + `_write` | **11** | measured: 2,584 B — cc65's `vfprintf` is 2.2 KB of it |
| `printf` + `sprintf` + `malloc` + `getchar`/`gets` + `string.h` + `ctype.h` | **18** | measured: 4,395 B — the "everything" case |
| cc65's zero page | 26 B of the window | measured; a 26-byte window's switch cost is below the 64-byte figure already pinned (+288 cycles) |
| the C software stack | **0** | the instance buffer (`data_size`), not pool pages |
| `kMalloc` buffers | by need | a page or more; may evict another task when the pool is full |

So a `printf`-using `hello` lands at **about 9-11 pages** and `hexdump` in that range or a
little above, against the tightest neighbours (`prolog` margin 3, `musedit` margin 8). A `hello`
with no `printf` is 3 pages. The gate: if a `hello` that prints lands above 12 pages, the
runtime is trimmed before anything else is built — cc65's `printf` is the first candidate (a
small formatter of our own would cost ~700 B against `vfprintf`'s 2.2 KB).

---

## Phases

### Phase 0 — the spike (done)

- [x] Implemented and tested. (Nowhere in the tree; the tools are at `C:\tools\c64\cc65`.)

- cc65 installed; `hello.c`, a `printf` program and a whole-libc probe compiled with `-t none`;
  code+data bytes, the `zeropage` segment, the map and the hooks recorded in
  [Measured in the Phase 0 spike](#measured-in-the-phase-0-spike).
- the three-link fixup derivation proved on the linked images (55 fixups, check pass clean), and
  the absolute-address alias proved to reach `jsr $E000` without a fixup.

### Phase 1 — the build pipeline

- [x] Implemented and tested (except the CI install step).

- `tools/cc-build.py`: manifest entry → compile → three links → trim → fixups → derived
  `libMask` → header → `tasks-out/<name>.bin`. The `--selftest` and the CI cc65 install are
  still to do.
- `src/clib/`: `crt0.s`, `start.c`, `hook.c` (`_write`), `gos.s` + `shims.s` generated from
  `gos.spec`, `include/gordonos.h`.
- `tasks.json` `lang: "c"` (`hello`), `gen-task-asm.ps1` skipping it, `build-tasks.ps1` calling
  `cc-build.py`, the stamp covering `src/**/*.{c,h,s,spec}`.
- `hello` builds and passes `check-task-headers.py` and `check-pool-budget.ps1` (12 pages,
  margin 103), and **runs on the machine**: `hello` at the shell prompt prints and exits, the
  screen is unlocked and the shell answers the next command.
- `tools/toolpaths.ps1` + the sample setting + `CC65_DIR`; CI: both `build.yml` and `vice.yml`
  build cc65 V2.19 from the pinned source tarball (`157b8051...`, cached, `make bin`) and export
  `CC65_DIR`.

### Phase 2 — the runtime and the bindings

- [ ] Started, and **run on the machine**: `hello a b` prints `argc=3 [hello] [a] [b]` and
  `malloc'd 300 bytes`; `cgets` echoes a typed line, rubs out with DEL and hands back
  `abcdef` to `fgets`.
  - Three things the run found, each fixed: a C declaration `__argc` is the asm symbol
    `___argc` (cc65 adds one underscore) while `none.lib`'s callmain pushes `__argc`, so the
    C-side names are `_argc`/`_argv`; a shim that passes a slot to a kernel entry wanting X
    must `tax` (`kGetTaskName` returned the wrong task's name); and `_read` must buffer -
    cc65's `fgets` asks for ONE byte at a time, so a per-call line editor had nothing to
    delete and never delivered the newline.
  - `argv[0]` is the task's own name (`kGetTaskName`, screen codes converted); a `.com`'s
    arguments come from the shell's `cmdArgsBuf`, a `.tsk`'s from the instance buffer
    (`KF_TAKES_ARGS`, set for every non-`.com` C task).
  - `none.lib` supplies `callmain` itself (it pushes `__argc`/`__argv` and `jmp`s to `_main`, so
    crt0's `jsr callmain` returns through its `RTS`); the only symbol it lacks is
    `initmainargs`, which `args.s` gives a 1-byte `rts`.
  - `tools/gen-clib.py` and `src/clib/gos.spec`: 114 kernel entries, **26 bound as an alias and
    29 as a shim, 59 still `unbound`** with the reason on the record (the gfx, sprite,
    sprmult, mouse, joy, sid, ipc, overlay, float and FS block entries, whose C signatures
    need the library docs). The string, math and time entries (byte to hex/dec, strcpy/strcmp,
    mul16/div16, get/set time, read row, print glyph at, cursor address) are bound: a shim reads
    a 2-byte argument with `ldy #$01 / jsr ldaxysp / jsr incsp2` and a 1-byte one with `jsr popa`,
    and a pointer is put LAST so it rides in A/X.
  - ⚠️ **A shim that takes an argument off the stack is `__fastcall__`.** cc65 emits no
    stack cleanup after a fastcall call — the callee pops (that is what `jsr popa` in the shim
    is for); a `__cdecl__` shim that popped would double-pop with the caller's own `incsp`.
    The spec's shim rows therefore carry `__fastcall__` wherever the shim pops.
  - ⚠️ ld65 scans a library **once**, in the order given, and the runtime and `none.lib` import
    from each other (cc65's `fwrite.o` imports our `_write`; our modules import `pushax` and
    `subeqysp`). So the runtime modules stay explicit objects, and only the shims - whose sole
    import is `popa` from `none.lib`, scanned after them - are an archive.

- `src/clib/`: `crt0.s`, `args.c`, `hook.c`, `heap.c`, `charset.s`, the spec, the generator.
- `tools/gen-clib.py` and `gen-clib.py -Check`, in `gates.yml` and `build-kernel.ps1`: every
  kernel entry, library call row and syscall has a binding or a recorded `unbound`.
- the `.tsk`/`.com` startup split, `argv` through `initmainargs`/`callmain`, the exit path.
- `hello` prints and exits; the `libMask` derived from the link; the `$LiveLazy` derivation for
  `check-pool-budget.ps1`.

### Phase 3 — a real program

- [ ] Implemented and tested.

- `hexdump.c` (a `.com`): argv, an `fsread.lib` binding, `printf("%02x ")`, a loop and a
  struct — the proof that the pool budget and the runtime hold for real code. A second, smaller
  C task exercises an eager library (`gfx.lib`) and a lazy one (`screen.lib`), so both paths are
  proved from C.
- its pool budget row, its REU seed, and `limitations.md`/`quick-start.md` entries.

### Phase 4 — float, if wanted

- [ ] Implemented and tested.

- Bindings over `fp.lib`'s `kFpCall` with its five-byte value as an opaque
  `typedef struct { unsigned char b[5]; } gos_float;` and `gos_fp_add`/`_sub`/`_mul`/`_div`/
  `_cmp`/`_to_int`/`_from_int` — `fp.lib` is 8 eager pages, so only a task whose `libMask` names
  `LIB_FP` pays for it.

### Phase 5 — documentation and the lists

- [ ] Implemented and tested.

- A new `docs/c.md`: the language subset (no float in stage 1, the stack-depth rule), the
  runtime, the two stacks, the charset and the two characters that have no screen code, the
  bindings and their generator, the toolchain commands.
- `writing-relocatable-tasks.md`: a C section pointing at it (and what it asks of the header).
- `development.md`: the pipeline step, the CI install, this plan retired to
  `Documents/GordonOSPlans/`.
- `limitations.md` §11 row, `future-improvements.md` §11 status, `features.md`,
  `quick-start.md` if the example ships.

---

## Tests

| Test | What it proves |
|---|---|
| `tools/cc-build.py --selftest` | the fixup derivation rejects a non-relocatable construct (a byte that is not a fixup is injected and must fail) and accepts a good one; the trim matches the map |
| `tools/gen-clib.py -Check` | the binding table covers every kernel entry, library call row and syscall; the generated header and source are what the spec produces |
| `check-task-headers.py` (build) | the C-built header is well-formed: magic, size identity, trailer offsets, fixups in range and increasing, `$FFFF`, `TASK_ABI` at 255, origin aligned |
| `tests/py65/c_task_load.py` | the C binary loads at a pool page other than its origin under py65 and runs: globals and literals relocate, `_write` reaches the screen, exit returns to the shell; the deepest SP a `printf` costs the hardware stack is recorded |
| `tests/py65/c_charset.py` | the ASCII ↔ screen-code table is the one the keyboard and the seed script use; the two characters with no code (`~`, backtick) map to the substitute |
| `tests/py65/c_libmask.py` | a program that calls one lazy library entry carries exactly that library's bit in its header, derived from the link |
| VICE, `hello` and `hexdump` | a compiled task on the machine: `run hello` prints and exits; `hexdump` reads a file; the cursor and the screen are left as a task leaves them |
| `measure-cycles.py` | a switch with the C ZP window (the 26-byte figure) and the `crt0` startup cost, with ceilings |
| `check-pool-budget.ps1` | `hello` and `hexdump` rows: the targets in [Pool budget](#pool-budget) |

---

## Decisions to make

1. **The compiler.** cc65 — settled by Phase 0.
2. **Float.** *Recommended:* none in stage 1; `fp.lib` bindings in Phase 4 as explicit functions
   over a five-byte struct, not a language `float`. The alternative is a compiler with its own
   float, paid for in size and licence.
3. **`main`'s signature.** *Recommended:* `int main(int argc, char **argv)` with `argv`
   pointers into the instance buffer, filled by our `initmainargs` and pushed by our `callmain` in
   cc65's own order.
4. **The C stack's home.** *Recommended:* inside the instance buffer (`data_size`, above the
   argument bytes) — no pool page, no `kMalloc`. `kMalloc` stays the answer for a bigger stack or
   a big buffer, with the eviction caveat stated.
5. **The binding layer.** *Recommended:* a generated layer — absolute aliases for the A-only
   entries (zero bytes) and asm shims for the rest, from one spec table with a completeness
   gate. The alternative is a hand-written `gordonos.h` plus wrappers per call, which no gate
   can keep complete.
6. **`libMask`.** *Recommended:* derived from the link, not declared in the manifest; the
   manifest's `libraries` field, if kept, is checked against it.
7. **Reentrancy.** *Recommended:* a C task is single-instance and ordinary (`KF_RELOCATABLE`
   only); its globals live in the image, so eviction restores it cold (documented). A reentrant
   C task would mean no globals — out of scope.
8. **The charset boundary.** *Recommended:* ASCII inside, screen codes at the I/O edge in the
   runtime (this document's design). The alternative — screen-code string literals — forces
   every format string and `strcmp` in the program to know the table.
9. **`printf`.** *Recommended:* cc65's (measured 11 pages for a printing `hello`, 18 with the
   whole libc). If the pool margin says otherwise, a 700 B formatter of our own is the fallback
   — cc65's costs no code of ours.

---

## Risks and non-goals

- **The hardware stack, 247 bytes.** A C call costs at least 2 bytes of it, and the kernel's IRQ
  frames take ~25-30 more. Deep recursion and deep `printf` chains are out; the guide must say
  so with the measured numbers.
- **Two assemblers in one tree.** KickAssembler for the kernel and the asm tasks, ca65 for the C
  runtime: two dialects, two tool installs, two things to pin in CI.
- **The pool.** A C task pays for its runtime before it pays for its program. cc65's `printf` is
  2.2 KB of that; the archive linker's reference-only pull is what keeps a `hello` cheap.
- **The binding surface is large** (114 `k*` names, 56 library call rows, 12 syscalls). The
  generator and its gate are what make that a table rather than a maintenance debt; without them
  the layer would rot on the first new jump-table entry.
- **No C on the machine.** Sources stay host files; `.c` files are not seeded, and there is no C
  font ([Could the compiler run on the C64?](#could-the-compiler-run-on-the-c64) has the numbers
  for what a compiler on the machine would take). Editing C on the C64 is a non-goal with a
  prerequisite — a font — that this plan does not build.
- **Rebuild on an ABI bump.** A C-built binary carries `TASK_ABI` like any other; the task build
  regenerates it, and `? built for another gordonOS` is the same message.
- **False fixups.** The three-link diff finds every byte that moved by 1; a *data* byte that
  happens to differ that way between links is a false positive the check pass catches. The
  assembler pipeline lives with the same rule today.

---

## Next session — what is left

State of the tree (branch `c-compiler-plan`, nothing pushed):

| item | value |
|---|---|
| `python tools/gen-clib.py -Check` | 114 kernel entries, 12 syscalls — 26 alias, 29 shim, 59 unbound |
| `hello` | 4,723 B = 19 pages, 530 fixups, zp $02/32, data 255, libs LIB_SCREEN |
| `cgets` | 5,041 B = 20 pages, 567 fixups |
| build | `$env:CC65_DIR='C:\tools\c64\cc65'; python tools\cc-build.py` (`tools\build-tasks.ps1` for the whole tree) |
| VICE | `python -X utf8 tools\vice-drive.py launch` / `text` / `type "..."`; a `.com` runs by bare name, `run` is for `.tsk`; `m.quit()` closes the user's window |

### 1. The bindings — the gate on retiring this plan

Every library GordonOS offers must be reachable from C, so 59 `unbound` rows have to become
`alias` or `shim` rows. Round 1 is the 27 entries `kReadString kSkipSpaces kAllocBitmap
kFreeBitmap kTakeScreenOwnership kSetGfxMode kFillColorRam kSurfDisplayed kReuToC64 kReuFromC64
kReuFillC64 kReuFillReu kReuDirEntry kReuSave kReuLoad kReuDelete kReuRename kReuCreate kReuOpen
kReuReadAt kReuWriteAt kReuDirPageDma kReuCmpName kReuFindFile kReuDmaRange kDynLoad kSyscall
kLibHold`, bound together with a C demo task and a `.tsk` demo task — **check `python
tools/gen-clib.py -Check` and `git status` first**; if it landed, the counts will show fewer
`unbound` rows and the demo tasks will be in `src/c/` and `tools/tasks.json`.

Round 1 was delegated to a background agent that stopped before reporting and left the tree
untouched — `git status` is clean and the counts are still 26 alias / 29 shim / 59 unbound — so
all 27 entries above are still to do. Treat the six files named here as the ones a binding round
edits: `src/clib/gos.spec` (rows), `src/clib/shims.s` (wrappers), `src/c/` (demos) and
`tools/tasks.json` (task entries), plus the generated `src/clib/gos.s` and
`src/clib/include/gordonos.h` — regenerate those with `python tools/gen-clib.py` and never hand-
edit them.

Round 2 is the rest:

- **gfx** (13): `kPlot kLine kBox kFillBox kCircle kEllipse kFloodFill kGetPixel kClearBitmap
  kSetGfxColor kGfxChar kGfxString kFillMatrix` — `docs/lib-gfx.md`.
- **sprite** (5): `kSpriteSheet kSpriteFrame kSpritePos kSpriteCollide kSpriteReg` —
  `docs/lib-sprite.md`.
- **sprmult** (5): `kSpriteVPos kSpriteVLook kSpriteVHide kSpriteVUpdate kSpriteVOff`.
- **sid** (2) `kSidPlay` + the other row, **ipc** (2) `kIpcPost kIpcPick`, **overlay** (2)
  `kOvInit kOvChange`, **mouse** (1) `kMouseCall`, **joy** (1) `kJoyCall`, **fp** (1) `kFpCall`.
  A `*Call` entry dispatches on a selector, so its shim forwards a selector plus an argument
  block or the documented registers — read `docs/kernel.md` for each.

Shapes: `alias` only when the entry reads its one 8-bit argument from A (cc65's `__fastcall__`
puts it there); otherwise a shim in `src/clib/shims.s`, satisfying the same `__fastcall__`
contract (a shim that pops stack arguments is declared `__fastcall__`). Do not guess a signature:
`docs/kernel.md` has the inputs and clobbers of every entry. A kernel string argument is a
screen-code buffer, so the shim converts with `gos_to_screen` and says so in the row.

### 2. `.tsk` support

`tools/cc-build.py` already branches on `kind`: a `com` gets `-DGOS_COM=1` and shares the shell's
screen, anything else takes `kAllocScreen` + `kSwitchView` in `start.c` and its argv from the
instance buffer under `KF_TAKES_ARGS`. What is missing is proof: a `.tsk` C demo task in
`tools/tasks.json`. If the runtime has a gap on that path, fix the runtime, not the task.

### 3. Size, without breaking compatibility

The rule (*The libc* above): a C program is ordinary cc65 C, and no runtime function may shadow
a cc65 one with a subset. cc65's stdio therefore ships, and the wins left are:

- **A hand-written 6502 `printf`** — cc65's chain is `_printf` 933 + `ltoa` 149 + `ctype` 139 +
  `fwrite` 123 + `vfprintf` 105 + `puts` 105, about 1.7 KB. A C version measured 27 pages for
  `hello`, so this one has to be assembly, and it must be faithful: `%d %i %u %o %x %X %c %s %p
  %%`, flags `- + space 0 #`, width and precision (including `*`), and the `l` modifier. Output
  through `kPrintChar` + `gos_to_screen`, `\n` through `kNewline`.
- **The argv splitter in `start.c`** (766 B) into assembly (about 100 B); it needs the
  ASCII → screen-code conversion `charset.c` already does.
- **`charset.c`** (298 B) into the 96-byte table plus two converters in assembly (about 60 B) —
  `gos_to_ascii`'s 96-iteration scan is the expensive half.
- Then `write.c` (123 B), `heap.c` (133 B), `read.c` (~350 B) if still worth it.

### 4. Proof: a demo per library

This plan is not retired until every library has a binding *and* a C demo that proves it runs in
VICE. Keep each demo a real program with visible output — a filesystem walk, a gfx drawing, a
sprite bounce, an ipc ping, a sid tune — not a stub.

### 5. Gates and housekeeping

- `tools/check-pool-budget.ps1` sizes a task from its header `libMask` plus its live lazy
  libraries; a C task's lazy libraries need a `$LiveLazy` row (or a `tasks-out/<name>.lazy`
  file). Make the new demos pass honestly — do not silence the gate.
- Add `python tools/gen-clib.py -Check` to `.github/workflows/gates.yml` (`build.yml` already
  installs cc65).
- Tests still to write: `tests/py65/c_task_load.py` (header, fixups, relocation),
  `c_charset.py`, `c_libmask.py`, a `tools/cc-build.py --selftest`, a `measure-cycles` case for
  the ZP window.
- Docs: `docs/c.md`, a C section in `docs/writing-relocatable-tasks.md`, `docs/development.md`,
  the C row in `docs/limitations.md` / `docs/future-improvements.md` §11; then retire this plan
  and move its reference material into `docs/c.md`.
- **Do not push until all of the above is done.**
- A running VICE rewrites `reu/REU*.bin`: close it before `tools\build-reu.ps1`, and
  `git checkout -- reu/*.bin` after a play session.

