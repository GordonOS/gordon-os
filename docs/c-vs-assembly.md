# C versus assembly on GordonOS: optimising cc65 C for speed and size

This is a general guide to choosing between cc65 C and hand-written 6502 assembly on
GordonOS, and to writing C that fits a task's speed and memory budget. It opens with the
general rules, how cc65 generates and optimises code, and what kinds of programs benefit
from what; it ends with a measured case study of three programs that do the same job:
the assembly demo `sprdemo`, the straight C clone `csprdm1` and the tuned C clone
`csprdm2`. The guides are [c.md](c.md) and [c-reference.md](c-reference.md); the
compiler's own documentation is the [cc65 Users Guide](https://cc65.github.io/doc/cc65.html).
The complete compiler option and fork pass guide is [cc65-optimizations.md](cc65-optimizations.md).

## The optimisation tradeoff

Optimising is a budget exercise, not a goal in itself. A task has four budgets:

- **Displayed frame time.** A PAL frame is 312 raster lines × 63 cycles = **19,656
  cycles**. A task that updates once per frame has to fit its work, the kernel calls it
  makes and the scheduler's share inside that budget. If it does not fit, it misses
  frames and the program visibly slows down; the frame rate drops in steps, it does not
  degrade smoothly.
- **Code size.** A code page is 256 bytes and comes out of the 115-page shared pool
  together with every library the task holds.
- **Zero page and the C software stack.** A C task declares a ZP window (`zpBase`/`zpLen`,
  usually `$02/$50` = 80 bytes) and an instance buffer (`dataSize`, usually 128 bytes)
  that is both its globals and its C stack.
- **Development time and clarity.** Code that is easy to read and change is easier to get
  right, and most of a task's life is spent being read and modified.

The default should be the clearest code that fits the budgets. Every optimisation is a
tradeoff: the source usually gets longer or less obvious, or the compiler is allowed to
grow the code. Some useful facts soften that tradeoff:

- **Speed and size often move together.** The optimizer (`-O`) usually makes cc65 code
  both smaller and faster. Replacing 16-bit arithmetic with byte arithmetic, removing a
  call from an inner loop, and avoiding library helper calls usually win on both axes.
- **Some changes trade one for the other.** `-Oi` allows the compiler to inline more and
  can grow the code (it is `-O --codesize 200`); unrolling a loop saves a few cycles and
  costs many bytes; a function that uses register variables pays a fixed prologue and
  epilogue; a `struct` pointer can read better but may generate more code than parallel
  arrays.
- **The largest wins are structural.** Data layout, function granularity, avoiding slow
  library calls and knowing the frame budget matter more than instruction-level tricks.
- **Measure before and after.** A change that looks faster can be slower in the generated
  code; a change that looks smaller can add a library page. Use the py65 harness (below)
  for cycles and `tools/cc-build.py`/`tools/check-pool-budget.ps1` for size and pool
  cost.

## Choosing between C and assembly

| Use C when... | Use assembly when... | Use a mixture when... |
|---|---|---|
| the task is an ordinary application, command, editor, file tool or full-screen demo that fits its frame and pool budgets | the code is the kernel, an interrupt handler, a raster hook or anything that must meet exact cycle timing | a C task has one inner loop that still misses its budget after structural tuning |
| the code is arithmetic, text, filesystem logic, a state machine or a library client — areas where cc65's optimizer and the C runtime already do the heavy lifting | the binary must be tiny: assembly has no C runtime, no 50+ byte ZP layout and no instance buffer | you need a small assembly routine called through the kernel call table or the C binding table |
| the code must be maintained or moved between tasks; C is far easier to read, extend and test | you need direct control of ZP, registers, DMA or the exact instruction sequence (e.g. a sprite, audio or RASTER effect) | a C task wants a hand-written routine for the hot path and C for setup, I/O and state |
| a C library binding already exists for the operation | the task must be a few hundred bytes or use a ZP window smaller than the C runtime's `$02/$50` | the C runtime's `printf` and I/O hooks are themselves hand-written assembly for this reason |

The C runtime has a fixed floor that pure assembly does not pay: the 67-byte fixed ZP
block (36-byte cc65 layout including the 16-byte register bank, plus 31 bytes of
formatter state), an 80-byte ZP window, a 128-byte instance buffer and the linked
library pages. On the other side, C gives arrays, structs, `for`
and `if`, the standard C library and the whole kernel/library binding surface, and the
cc65 optimizer can usually cut a naive C draft substantially. In the case study,
optimised C is 2.05x slower and 2.8x the code size of assembly for the same physics —
useful numbers for deciding when the gap matters. Often it does not: a task using 38% of
a frame is just as fast on screen as one using 19%.

## How cc65 compiles C for the 6502

cc65 is a static compiler with an optimizer, targeting the 6502 through a software-stack
and zero-page model. Understanding that model explains most of the performance rules in
this guide.

- **The 6502 has three 8-bit registers, a stack page and little else.** cc65 does not
  keep ordinary C locals in A/X/Y; it keeps them on a **software stack** (`sp`, 16-bit,
  in ZP) addressed by `(sp),y`, uses four ZP pointer pairs (`ptr1..4`) for indirect
  access and four ZP scratch bytes (`tmp1..4`) plus `sreg` for 16-bit/long arithmetic.
  Globals and `static` data live in the task's DATA/BSS segment (the instance buffer).
- **Functions use cc65's fastcall convention by default.** The rightmost argument is
  passed in `A` (8-bit) or `A/X` (16-bit); earlier arguments go on the software stack.
  Variadic functions are `__cdecl__` and put everything on the stack. A call sets up a
  stack frame and tears it down, which is why removing a call from a per-frame loop
  matters.
- **The optimizer is largely per translation unit.** `-O` runs constant folding,
  dead-code and branch simplification, local rewriting and so on. `-Oi` is the same as
  `-O --codesize 200`: it allows the compiler to inline more small functions and helper
  snippets, accepting code growth. `-Os` inlines some standard library functions. The
  GordonOS fork adds passes exposed through per-task `ccOpt` in `tools/tasks.json`:
  `whole-program` removes unreferenced static data (BSS and initialized DATA/RODATA)
  from the translation unit, `gos-stack-opt` replaces redundant fastcall-parameter
  stack reloads after `pusha`/`pushax` with `ora #$00`, and `gos-peephole` enables the
  fork's helper result tracking, peepholes, constant-multiply strength reduction,
  whole-program standard-helper inlining and local/frame cleanup.
  There is still no cross-unit inlining, LTO IR, interprocedural constant propagation,
  or automatic loop unrolling/vectorisation; calls to other `.c` files and shared
  libraries remain calls.
- **`-Or` enables the `register` storage class.** cc65 allocates `register` locals in
  the zero-page **register bank** on a first-come, first-served basis. Only function
  top-level declarations are candidates; declarations in interior blocks are silently
  treated as `auto`. The bank is saved and restored by any function that uses it, about
  20 bytes of overhead per variable per function, so a few hot variables in a loop
  owner win and a scattering of register declarations loses. The bank size is chosen
  with `--register-space` and must match the space the linker actually reserves.
- **cc65 does not unroll loops or vectorise, and the fork's whole-program pass only
  eliminates dead static data rather than inlining arbitrary functions.** The C code's
  own shape — loop structure, array layout, byte vs 16-bit arithmetic, function
  granularity — remains the main lever after the compiler flags.

Some common C constructs and what they cost on this model:

| C construct | What cc65 generates | Rule of thumb |
|---|---|---|
| `a[i]` on a global `unsigned char` array | `ldy index` / `lda a,y` (or `sta`), often reloading the index for each array access | keep the index in a register variable; cache values in locals across repeated accesses |
| `unsigned int t = a + b;` | a 16-bit value in `A/X` or on the software stack, often through `pushax`/`stax0sp` helpers; expressions with arrays can add `ptr1` work | for byte-sized data use byte arithmetic with an explicit carry byte (`if (dx < t) carry = 1`) |
| `unsigned char c = (a < b);` | a call to the `boolult` helper | use `if (a < b) ...` and a byte flag; avoid storing comparisons in variables in hot code |
| `(unsigned char)~x` in a 16-bit expression | cc65 lowers `~` to `complax` and can leave the promoted high byte set | write `x ^ 0xFF` (or `255 - x`) when complementing a byte; this matters in a carry chain such as `neg_vx` |
| `p->field` through a struct pointer | the pointer is copied into a ZP pointer (`ptr1`) before the indirect access on each use | a register struct pointer helps when a field is used three or more times (per the cc65 manual), but parallel byte arrays were faster and smaller in the sprite benchmark; measure |
| a small helper function called in a loop | full call/return and software-stack frame, plus register-bank save/restore if the helper uses registers | hoist or inline it, or keep it `__fastcall__` and call it once per element, not per field |
| `a * b`, `a / b`, `%` | runtime helpers or library calls; 16-bit division is especially expensive | use shifts, masks and additions where possible; keep division out of per-frame work |
| `printf`, `puts`, `sprintf`, string functions | calls into the hand-written shared `stdio.lib` entries, task-local `sprintf.s` or cc65's library; `-Os` can inline some small standard functions | batch output; avoid formatting inside a per-pixel or per-element loop; `%f` is opt-in per task via `ccOpt` `"float-printf"` and costs a task-local formatter |
| `float`/`double` | native 4-byte `fp.lib` values with runtime helper calls for every operation (8-page eager `LIB_FP`) | use 8.8/16.8 fixed point in hot code unless real floating point is required |
| `switch`, chains of `if` | compare/branch chains; the optimizer can simplify branches but the chain stays code | a `const` lookup table is usually cheaper than a long condition chain when it fits the code/rodata budget |
| `volatile` or inline `asm` | `volatile` has little effect on cc65; `asm` disables optimizer work on the containing function | use inline `asm` only for a short hardware sequence, not as a substitute for a readable routine |

## What kinds of code benefit from what

Different tasks have different bottlenecks. Match the tuning to the budget that is
actually tight:

| Kind of code | What usually limits it | Best first moves | When to use assembly |
|---|---|---|---|
| One-shot commands and small tools (`hello`, `cgets`, `cfs`, `time`) | code pages, pool pages, startup cost; clarity | keep the per-task `ccOpt` defaults (`whole-program`, `gos-stack-opt`, `gos-peephole`); use the runtime; do not pull in libraries you do not call | almost never — C is smaller in development time and the runtime already exists |
| Text and `printf`-heavy programs (`cstring`) | kernel screen output and the shared formatter, not C logic | batch writes; avoid formatting per cell; use `puts`/buffer formatters where possible | the shared formatter itself is already hand-written assembly |
| Per-frame animation and games (`csprdm2`, `cgfx`, `cspr`, `gortris`) | the 19,656-cycle frame budget | keep the update in one function; register hot locals; 8-bit fixed-point math; compact loops; one kernel call per object; leave `gos-stack-opt` on | extract the hottest inner loop if it still misses the frame after structural tuning |
| Tight numeric or collision loops | cycles per element, helper calls, array reloads | parallel `unsigned char` arrays; byte carry arithmetic; cached locals; table lookups; no function calls inside the element loop; check `measure-codegen.py` and `gos-stack-opt` | usually the first candidate for a hand-written 6502 routine |
| Filesystem, REU DMA and loader work (`cfs`, `cvol`) | syscalls, DMA and pool placement | choose the read-only or write half of the FS; keep buffers small; count pool pages; correctness first | not needed; the overhead is in the kernel/DMA, not C |
| Interrupts, raster hooks and exact hardware timing | exact cycles, ISR constraints, no C runtime in an interrupt | do not put C there; use the kernel's hook/raster interface from an assembly task | yes — this is assembly territory |
| Overlays and size-critical tasks (`covl`, `musedit`, `prolog`) | overlay window size and resident code/pool pages | put cold code in overlays; keep writable state resident; watch the window bytes and relocation fixups | only if the overlay window is too tight for C |
| Thread children (`cthread`) | shared code pages, separate stacks, shared globals | children share globals and the C library is not thread-safe; use `gos_thread_spawn_arg`/`gos_thread_self` for args/identity and `gos_sem_*` (indices 1-3) to synchronise; C threads are fine | not usually; threads have their own stack slot but the C runtime is shared; keep stdio/malloc in the parent or locked |
| Memory-tight tasks | the 115-page pool, ZP windows, library pages | split FS libraries (`fsread.lib` vs `fswrite.lib`); release one with `kLibHold` last; size `dataSize` to the stack you need | if the C runtime floor itself is the problem |

## The GordonOS cc65 build

The full option-by-option guide (including the fork's `--gos-peephole` passes and when to
use or avoid them) is [cc65-optimizations.md](cc65-optimizations.md).

The build options live in `CC_OPT` in [`tools/cc-build.py`](../tools/cc-build.py) and are
applied to **every** C source: task sources, the `src/clib/` runtime and C overlays.
Each `lang: "c"` entry in `tools/tasks.json` may add an allowlisted `ccOpt` list; the
default build, `tools/build-tasks.ps1` and the F5 *Build & Launch with fresh REU* flow
all go through `tools/cc-build.py`, so they all use the same flags:

`-O -Oi -Os -Or --register-space 16` plus the task's `ccOpt` options.

All current C entries use:

```json
"ccOpt": ["whole-program", "gos-stack-opt", "gos-peephole"]
```

- `-O -Oi -Os` runs the optimizer, allows more inlining and inlines some standard
  functions. `-Oi` can grow code; check the code pages after a change.
- `-Or --register-space 16` enables `register` and tells the compiler 16 ZP bytes are
  available for its register bank.
- `whole-program` (`cc65 --whole-program`) removes unreferenced static data from the
  task translation unit: unused static BSS and initialized static DATA/RODATA blocks.
  It saves 64 B each in `grep`, `hex`, `manual`, `more` and `wc` on the current corpus.
- `gos-stack-opt` (`cc65 --gos-stack-opt`) removes redundant fastcall parameter reloads
  after `pusha`/`pushax`, preserving A/X/Y and flags. It shrinks 12 tasks by 78 B in
  total and saves cycles in `hello` (-1,208), `csprdm1` (-7,181) and `csprdm2` (-167).
- `gos-peephole` (`cc65 --gos-peephole`) enables the fork's optimiser group (helper
  result tracking, dead/transfer/store-load peepholes, constant multiply strength
  reduction and modulo folding, whole-program standard-helper inlining, unused-frame
  return cleanup, local initialisation helpers and pointer stack stores). It is off by
  default in the compiler and enabled for all C entries since release `v2.19-gos8`; see
  [cc65-optimizations.md](cc65-optimizations.md) for details and measurements.
- Combined, the default options (with `cfp`'s task-local `float-printf` formatter) give
  29 C task binaries totaling 105,039 B / 84,585 code bytes / 6,486 fixups, 340 code
  pages (the 29th is `grchess`, the 108-code-page GordonChess port, which raises the
  totals; the other 28 tasks keep the `gos-peephole` savings, with 231 code pages
  before `grchess`). The `gos-peephole` pass alone accounted for 70,989 B from 71,360 B
  and the four-page drop in `csprm`, `alias`, `cfs` and `setpath`. CLI switches `--whole-program`,
  `--gos-stack-opt` and `--gos-peephole` force-add an option for experiments; unknown
  `ccOpt` names fail the build.
- [`src/clib/zeropage.s`](../src/clib/zeropage.s) supplies the fixed ZP layout with a
  16-byte `regbank`. cc65's runtime sources reserve only six bytes, so without this
  module the compiler would use addresses the linker had not reserved. `zeropage.s`
  exports both `sp` and `c_sp` (master emits `c_sp`; the fork's assembler keeps the
  compatibility alias) so the same module works with
  both toolchain layouts.
- The fixed C runtime ZP block (`CRT_ZP` in `zeropage.s` + `fmtvars.s`, 36 + 31 = 67
  bytes) is allocated once from the manifest's fixed claims (`crtZpReserved` plus each
  library's `zpReserved`) and is at the same address in every task and shared runtime
  library. The task window (`zpBase`/`zpLen`, usually `$02/$50`, 80 bytes) must cover
  that block and the linked libraries' fixed ranges; task-private `ZEROPAGE` sits in a
  free run inside the window. Do not raise `--register-space` without updating the fixed
  layout and the window. None of `whole-program`, `gos-stack-opt` or `gos-peephole`
  changes the fixed ZP layout, regbank, stack pointer or library ABI.

`python tools/measure-codegen.py` is the broad regression check for compiler changes:
it rebuilds every C entry with `cc-build.py`, compares all C task/`stdio.lib` sizes and
pages against `tools/codegen-baseline.json`, and measures cycles across the runnable C
tasks plus the synthetic `tests/bench/` benchmarks. `--update-baseline` is deliberate
and only used after behaviour is confirmed equal.

## A practical optimisation checklist

1. **Write the clearest correct version first.** Get the same observable behaviour as
   the task you are porting or the specification you are implementing. For a clone of an
   assembly task, assert exact kernel/sprite call trace equality (see
   [`tests/py65/c_sprdem.py`](../tests/py65/c_sprdem.py)).
2. **Measure the baseline.** Run `python tools/measure-codegen.py` (rebuilds all C
   tasks and compares size, pages, fixups and broad cycles with
   `tools/codegen-baseline.json`), or for one task use `tools/cc-build.py --only <task>`
   and a fixed-key/fixed-frame `tools/py65c.py` harness. Check which budget is actually
   tight: frame cycles, pool pages, code size, ZP or stack.
3. **Use the standard flags and per-task options, then check the runtime footprint.**
   The base flags are in `tools/cc-build.py`; `tools/tasks.json` `ccOpt` selects the
   fork's per-task passes (currently `whole-program`, `gos-stack-opt` and
   `gos-peephole`).
   `tools/check-pool-budget.ps1` reports code pages and live pool pages; `--keep` leaves
   the linker maps so you can see where code and ZP went. Add a new option name to
   `cc-build.py`'s allowlist before using it in `ccOpt`.
4. **Profile the loops, not the whole program.** Disable one loop at a time (or instrument
   a counter) to find the dominant pass; a frame update is usually one or two loops, not
   the whole task.
5. **Restructure hot code before micro-optimising.** Keep the hot frame update in one
   function; move invariant loads out of loops; cache array elements in locals; use one
   kernel call per object rather than one per field.
6. **Use the right machine types and idioms.** `unsigned char`/`signed char` and 8-bit
   arithmetic beat 16-bit expressions; avoid assigning comparisons to variables; use
   `const` tables instead of long condition chains; do not compute division or call
   `printf` in an inner loop.
7. **Spend the register bank on the hottest locals.** At most 16 bytes, top-level
   function declarations only, and remember the prologue/epilogue cost. Measure with and
   without `register`; the compiler silently drops extras to `auto`.
8. **Keep loops compact instead of unrolling.** In the case study, unrolling the move
   loop or the collision loop gave a modest cycle gain and a large code-size cost; the
   same lesson applies to any 6502 code: one extra page costs 256 pool bytes.
9. **Only then drop into assembly.** Extract the single hottest routine, give it a clean
   interface through the call table or a binding, and keep the rest in C. The existing
   `printf.s` and I/O hooks are the model: C where it helps, hand-written 6502 where the
   cycle or byte budget demands it.
10. **Re-verify after every optimisation.** Run the trace/semantic tests and rebuild the
    REU images; a valid optimisation does not change what the task draws or returns.

## Case study: sprdemo, csprdm1 and csprdm2

All three programs draw eight fixed-point balls on the eight VIC-II sprite slots, bounce
them off the walls and each other with the same ellipse contact table, and update once per
displayed frame. `csprdm1` and `csprdm2` make exactly the same sprite calls as `sprdemo`
over 120 frames (checked by `tests/py65/c_sprdem.py`).

| Task | Source | Code bytes | Code pages | Live pool pages | Cycles / 120 frames | Cycles / frame | Relative to `sprdemo` |
|---|---|---|---|---|---|---|---|
| `sprdemo` | assembly (`sprdemo.inc`) | 985 | 4 | 5 (4 + `sprite.lib`) | 442,538 | 3,688 | 1.00x |
| `csprdm1` | C, straight layout (`csprdm1.c`) | 2,913 | 12 | 19 (12 + `sprite.lib` + `stdio.lib`) | 4,078,249 | 33,985 | 9.22x |
| `csprdm2` | C, tuned (`csprdm2.c`) | 2,254 | 9 | 16 (9 + `sprite.lib` + `stdio.lib`) | 803,825 | 6,699 | 1.82x |

These numbers use the current per-task `ccOpt` (`whole-program`, `gos-stack-opt`,
`gos-peephole`) and
the Section 12 measurement harness. On the PAL machine a displayed frame is 312 raster
lines × 63 cycles = **19,656 cycles**. That makes the speed result a frame-budget
question, not just a ratio:

- `sprdemo` uses about **19%** of a frame in task-side cycles.
- `csprdm2` uses about **34%** of a frame and fits with room for the kernel's sprite
  writes and the scheduler.
- `csprdm1` uses about **173%** of a frame, so its update cannot finish inside one
  displayed frame and it advances on alternate frames — the "half speed" effect seen at
  the keyboard.

`csprdm2` is **5.07x faster** than `csprdm1` and **659 B / 3 code pages smaller**, at
1.82x the assembly demo's cycle count and 2.29x its code size. The tuned C version is
large enough to see the assembly cost of the language, but small and fast enough to hit
the frame rate comfortably. The C figures are with the default per-task flags; without
them the same code is slightly larger and slower (for example `csprdm1` was 2,965 B /
12 pages / 4,087,955 cycles before the Step 14 stack option).

## The three programs

- [`sprdemo.inc`](../src/tasks/dynamic/sprdemo.inc) is the assembly reference: fixed-point
  x (`fraction`, low, high) and y (`fraction`, integer), signed two's-complement
  velocities, wall clamps, and the 24-entry ellipse `hitT` table. It is a `.tsk` with
  `dataSize = 0`, a 7-byte ZP window (`$02/$07`) and 985 bytes of code.
- [`csprdm1.c`](../src/c/csprdm1.c) is the straight C layout: ten parallel byte arrays,
  a separate `tick()` function called once per frame, no register variables and no
  hand-tuned arithmetic. It is the version kept for comparison.
- [`csprdm2.c`](../src/c/csprdm2.c) is the same physics rearranged for cc65: the per-frame
  update is in `main`, the hot locals are `register` variables, the fixed-point carries
  use byte arithmetic, and the collision prefilter stays a compact loop. It emits the
  same sprite calls as `sprdemo` frame by frame.

Both C tasks are relocatable `.tsk`s, re-runnable (`KF_RE_RUNNABLE`), use `LIB_SPRITE`
(one eager page) and declare the usual C window `$02/$50` (80 bytes). They have a
128-byte instance buffer for the C software stack and globals.

## Measurement method

The numbers come from the py65 harness in [`tools/py65c.py`](../tools/py65c.py), the same
harness that runs the C and kernel py65 suites; the broader compiler baseline is
[`tools/measure-codegen.py`](../tools/measure-codegen.py) / [`tools/codegen-baseline.json`](../tools/codegen-baseline.json), which covers all C manifest entries, runnable C tasks and synthetic benchmarks:

- all three tasks start at the same pool page (`$60`) with the same kernel RNG seed, the
  same frame clock and the same scripted key list: 120 zero keys, then `q`;
- `kSpriteSheet`, `kSpriteFrame`, `kSpritePos`, `kSpriteReg`, `kRandom`, the cursor and
  the frame clock are traps in `py65c.py`, so the cycle count is the **task's own 6502
  code**; the kernel routine bodies are not charged (both versions pay those in the real
  machine, so the comparison is like-for-like);
- the trace test [`tests/py65/c_sprdem.py`](../tests/py65/c_sprdem.py) asserts that
  `csprdm1` and `csprdm2` make identical sprite calls to `sprdemo` over those 120 frames,
  including wall bounces and ball-ball contacts.

Code sizes are the `cc-build.py` code-body sizes (CODE/RODATA/DATA/BSS; the 256-byte
header and fixup table are not included); live pool pages are from
`tools/check-pool-budget.ps1`, which adds the eager `LIB_SPRITE` page.

## Size and memory comparison

| Measure | `sprdemo` (asm) | `csprdm1` (C straight) | `csprdm2` (C tuned) |
|---|---|---|---|
| Code body | 985 B | 3,003 B | 2,514 B |
| Code pages | 4 | 12 | 10 |
| Live pool footprint | 5 pages | 19 pages | 17 pages |
| Instance data (`dataSize`) | 0 B | 128 B | 128 B |
| ZP window | `$02/$07` | `$02/$50` | `$02/$50` |
| Cycles / frame | 3,688 | 41,643 | 7,552 |

The C runtime costs a fixed floor before any user code: the `zeropage.s` runtime layout
uses 36 bytes (including the 16-byte register bank), the formatter state adds 31 bytes in
the fixed `CRT_ZP` block, and the 128-byte instance buffer is the C software stack. The code-size gap is mostly cc65's code generation — byte arrays
are indexed with `ldy index / lda array,y` reloads, 16-bit operations go through runtime
helpers, and every call has a software-stack frame. The tuned C source closes part of
that gap (489 B, 2 pages) without changing the algorithm.

## How the straight C version was optimised

### 1. Compiler flags

The single biggest easy win is to compile with the optimiser. `csprdm1` with the same
source, built with different flags:

| Flags | Cycles / 120 frames | Cycles / frame | Code bytes | Code pages |
|---|---|---|---|---|
| none | 8,306,918 | 69,224 | 4,571 | 18 |
| `-O` | 5,097,540 | 42,480 | 3,015 | 12 |
| `-O -Oi -Os` | 4,997,175 | 41,643 | 3,003 | 12 |
| `-O -Oi -Os -Or --register-space 16` | 4,997,175 | 41,643 | 3,003 | 12 |

- `-O` alone cuts cycles by about 39% and shrinks the body by about 1.5 KB.
- `-Oi` (same as `-O --codesize 200`) allows more inlining; `-Os` inlines some standard
  functions. Together they save a little more on speed (5,097,540 to 4,997,175 cycles
  over 120 frames) at 12 bytes of code on this source.
- `-Or` has no effect on `csprdm1` because it declares no `register` variables; it is
  crucial for `csprdm2`, whose hot locals use the register bank.

These flags are not optional extras in the tree: `CC_OPT` in
[`tools/cc-build.py`](../tools/cc-build.py) is
`-O -Oi -Os -Or --register-space 16` and is applied to every C source — task sources,
the `src/clib/` runtime and C overlays — so the default build, `build-tasks.ps1` and
the F5 *Build & Launch with fresh REU* flow all use them.

`--register-space 16` needs matching zero-page storage. cc65's runtime sources reserve
only six bytes for `regbank`; [`src/clib/zeropage.s`](../src/clib/zeropage.s) replaces
that layout with a 16-byte `regbank` in the fixed 67-byte `CRT_ZP` block, and
`cc-build.py` checks the layout (including the 31-byte formatter state) against the
task window. The usual C window is therefore `$02/$50` (80 bytes). Do not raise
`--register-space` without updating the fixed block and checking the window.

### 2. Source-level wins in `csprdm2`

Going from `csprdm1` to `csprdm2` at the same compiler flags saved **4.09 million cycles
(82% of the straight version's cycles)** and 2 pages:

- **Put the per-frame update in `main`.** cc65 saves and restores the register bank at
  the entry and exit of every function that uses register variables. In an earlier
  compact variant, moving the same update out of a called `tick()` and into `main`
  removed about 60,000 cycles over 120 frames (~500 cycles per frame) and 80 bytes.
  Keep the hot frame loop in one function.
- **Use `register` for the hot locals.** `csprdm2` puts the loop counters and the fixed-
  point scratch bytes in the register bank (11 variables fit in the 16-byte bank). The
  [cc65 Users Guide](https://cc65.github.io/doc/cc65.html) is explicit that register variables cost about 20 bytes of save/restore
  per variable per function, so use them for hot locals in a function that already owns
  the loop; declarations in interior blocks are silently treated as `auto`.
- **Use byte carries instead of 16-bit expressions.** The fixed-point add is a chain of
  8-bit `adc` operations with an explicit carry byte (`if (dx < t) carry = 1`), not a
  16-bit sum or a `bool` variable. cc65 turns 16-bit temporaries into `pushax`/`ptr1`
  sequences and turns `x = (a < b)` into calls to the `boolult` helper; both are larger
  and slower in a per-frame loop.
- **Keep the collision prefilter compact and un-unrolled.** The 28 pair tests per frame
  reject most pairs on the first `dx >= 24` test; keeping that as a normal `for` loop
  gives the best size/speed compromise. Tuning experiments with unrolled loops were
  rejected: unrolling the move loop reached about 0.80M cycles but grew an 11-page
  version to 19 pages, and unrolling the collision loop reached about 0.71M cycles but
  grew it to 56 pages.
- **Do not replace the parallel byte arrays with a struct pointer.** cc65 copies a
  pointer variable into its zero-page indirect pointer on every field access; an
  earlier struct-pointer rewrite of this benchmark measured about 1.6M cycles against
  0.88M for the compact array version, and was larger. Parallel `unsigned char` arrays
  indexed by a register counter are the better cc65 layout here.
- **Call the kernel once per ball, not once per field.** `csprdm2` calls `kSpritePos`
  once at the end of each ball's update with the new `x`/`y`; it does not position the
  ball before and after a bounce.

The `csprdm2` breakdown (one loop removed at a time, same build) shows where the
remaining cycles go:

| Configuration (one loop removed at a time) | Cycles / 120 frames | Cycles / frame |
|---|---|---|
| Full `csprdm2` | 906,201 | 7,552 |
| Frame update removed (main/seed/launch/yield only) | 41,516 | 346 |
| Collision loop removed (move pass + `kSpritePos`) | 513,636 | 4,280 |
| Move loop removed (collision pass only) | 316,925 | 2,641 |

Subtracting the 41.5k baseline, the move/position pass costs about 472k cycles (~52% of
the full run) and the collision pass about 275k (~30%); the remaining ~117k (~13%) is
the interaction between the two passes and code layout. The collision-only figure uses the
launch positions for every frame, so it is an estimate. The useful result is that the
**move pass dominates**. The next speed work, if any, belongs there: fewer array
accesses per ball, or a hand-written 6502 inner loop.

### 3. What this says about C versus assembly

- Assembly wins on peak speed and size: `sprdemo` is 2.05x faster in task-side cycles
  than `csprdm2` and about 2.6x smaller in code size. It has no C runtime, a 7-byte
  ZP window and no instance data buffer.
- Optimised C is fast enough for ordinary full-screen tasks: `csprdm2` fits in well under
  half a PAL frame, so the displayed frame rate is the same as the assembly demo's.
- The crossing point is a **frame budget**, not an abstract ratio. Any version whose
  task-side work passes ~19,656 cycles per update will skip displayed frames; measure the
  per-frame count before assuming a C task is fast enough.
- Assembly remains the right choice for the kernel, interrupt handlers, raster hooks,
  tiny startup code, and inner loops that must fit a strict cycle/size budget. C is the
  right choice for ordinary tasks, commands and demos where the task can be written and
  maintained as C and still fits its frame and pool budget.

## Recommendations for C size and speed on GordonOS

1. **Build with the standard flags.** Do not override `CC_OPT` in `tools/cc-build.py`; a
   local `cl65` invocation that drops `-O` or the register bank gives away most of the
   win (see the flag table above).
2. **Measure with py65 before and after a change.** Use the `CTask` harness with a fixed
   frame count and key list, and compare the task's cycle count and code size. For a
   clone of an assembly task, also assert exact sprite/kernel call trace equality (as
   `tests/py65/c_sprdem.py` does).
3. **Keep the frame loop in one function.** Avoid calling a small `tick()` from `main`
   when the function uses register variables; either inline the update or keep it in
   `main`.
4. **Spend the register bank on the hottest locals.** At most 16 bytes are available in
   the task's window; use `register` for counters and the few scratch bytes in the
   innermost loop, and remember that a function which uses them pays a save/restore
   prologue and epilogue. Declare them at function top level, not in an inner block.
5. **Use 8-bit arithmetic wherever the algorithm allows.** Break 16-bit sums into a
   carry byte; avoid `unsigned int` lvalues and 16-bit arrays in loops; do not assign a
   comparison to a variable (`bool` results call helpers) — use an `if` and a byte.
6. **Prefer parallel arrays and a compact loop.** A struct pointer costs a pointer copy
   per field access; an unrolled loop trades a large size increase for a small cycle
   gain. Keep the prefilter early-exit form and accept a slight cycle cost for a large
   code-size saving.
7. **Watch the fixed costs.** A C task pays for the 67-byte fixed `CRT_ZP` block, the
   80-byte ZP window, the 128-byte instance stack and the linked library pages (including
   `stdio.lib`'s 6 pages for output or heap). Count
   them in the pool budget (`tools/check-pool-budget.ps1`), not just the code pages.
8. **Move the inner loop to assembly if the numbers demand it.** The kernel boundary is
   already open: an assembly routine can be called from C through the binding table, and
   a C task can keep its screen and state while a hand-written routine handles the hot
   loop. The `printf` formatter and the runtime's assembly hooks are the existing
   examples of this split.

## Reproducing the measurements

Build the tree and the two C clones, then check the exact-trace test:

```sh
python tools/cc-build.py --only csprdm1
python tools/cc-build.py --only csprdm2
python tests/py65/c_sprdem.py
```

To time a task, run it through `tools/py65c.CTask` with `frame_clock=True` and 120 zero
keys followed by `to_screen ("q")[0]`, and subtract `mpu.processorCycles` before and
after. The same harness is used by the `tests/py65` suite; the cycle numbers above are
from that measurement, with the `csprdm2` breakdown taken by rebuilding one copy with
one loop removed at a time.

