# cc65GordonOS compiler optimisation guide

This guide explains how the GordonOS cc65 fork (`GordonOS/cc65GordonOS`) optimises C
and which compiler options to use, or not use, for a task. The C language and runtime
guides are [c.md](c.md) and [c-reference.md](c-reference.md); measured C-versus-assembly
results are in [c-vs-assembly.md](c-vs-assembly.md).

## Where the compiler spends its effort

A C task is compiled in stages:

1. **Parse and constant folding.** cc65 parses the translation unit, folds constant
   expressions, builds literals and static data, and with `--whole-program` removes
   unreferenced file-scope static data.
2. **Code generation.** `cc65` turns each function into a virtual 6502 instruction
   sequence (the cc65 "code segment"). It already chooses short sequences for common
   operations: shifts and powers of two, small multipliers, address arithmetic,
   register variables, and standard functions (`-Os`).
3. **Optimizer passes.** The code segment is rewritten by cc65's optimizer before any
   assembly text is written. The passes run in groups: pattern translation, register
   decoupling, repeated simplification/peepholes, 65C02-only passes, stack-index
   selection, and a final group for code-size, branch distance, RTS/JMP cleanup and the
   fork's GordonOS passes. The optimizer tracks register values and flag liveness, so
   many decisions depend on what an instruction actually needs afterwards.
4. **Assembly and link.** `ca65` and `ld65 -t gos` produce the task, library or overlay
   binary directly, including the 256-byte header and high-byte fixup table.

Options can change any of these stages. An option that shrinks code can also change
cycle counts (and, by moving a branch across a page boundary, occasionally change a
cycle count by a few cycles without changing the instruction sequence).

## Default task flags

`tools/cc-build.py` compiles every C source with:

```
-O -Oi -Os -Or --register-space 16
```

plus the per-entry `ccOpt` list in `tools/tasks.json`. All current C entries use:

```json
"ccOpt": ["whole-program", "gos-stack-opt", "gos-peephole"]
```

The shared flags are not arbitrary; the GordonOS runtime and ABI assume them:

- `-O` enables the optimizer. Without it type selection, deadlines and constant
  expressions are already fixed, but the optimizer is off; do not use `-O` off for
  shipped tasks.
- `-Oi` raises cc65's code-size factor to 200. It allows inlining of the `ldaxysp`
  stack load, shift/carry helpers and similar small expansions. It is a speed choice
  that usually also saves code on the current tasks; see `--codesize` below if a task
  is page-borderline.
- `-Os` enables `--inline-stdfuncs` (the standard functions already known to cc65:
  `memcpy`, `memset`, `strcmp`, `strcpy`, `strlen`), when their patterns fit the
  library's constraints. It also enables the whole-program standard-helper inlining
  described below when combined with `--whole-program` and `--gos-peephole`.
- `-Or` enables `register` variables in the 16-byte zero-page `regbank`.
- `--register-space 16` must match the 16-byte `regbank` in `src/clib/zeropage.s`.
  Do not change it without updating the fixed `CRT_ZP` layout, the manifest
  `crtZpReserved`, every library's `zpReserved` and the task windows. The fixed 67-byte
  `CRT_ZP` block (36 B compiler/runtime + 31 B formatter state) is part of the task ABI.

Do not add `-j` (signed plain `char`), `-mm` memory-model changes,
`--writable-strings`, `-g` or `--add-source`/`-T` to shipped task builds:
GordonOS assumes the default unsigned plain `char`, near model and read-only literals;
debug/source-comment options only help during an investigation.

## Standard cc65 options worth knowing

| Option | Use it for | Do not use it for |
|---|---|---|
| `-O` | Every shipped task. | Disabling optimizer work globally to work around one pattern; use `--disable-opt NAME` for a narrow bisect instead. |
| `-Oi` | Keeping speed with compact helper inlining; normally part of the shared flags. | A task whose pool-page budget is tight and whose hot code does not need inline `ldaxysp`: measure with `--codesize 100` first (below). |
| `-Os` / `--inline-stdfuncs` | Standard string/memory calls in ordinary C tasks; part of the shared flags. | Assuming every call is inlined: dynamic sizes and general arguments still call the library routine. |
| `-Or` | Hot local variables and loop indices, as in `csprdm2`. | Taking addresses of `register` variables or expecting it to help cold/rarely used locals; it is limited by the 16-byte bank. |
| `--register-space 16` | The fixed GordonOS layout. | Running without the matching `zeropage.s` or changing the value casually (ABI and ZP gates will fail). |
| `--codesize N` | Measuring a size-mode experiment: `100` prefers helper calls and smaller shifts; `200` is `-Oi`; values above 200 trade size for more speed. | Assuming `100` is a free size win: it replaces inline shifts/stack loads with calls and can add cycles in hot loops. Use `tools/measure-codegen.py` before changing it. |
| `--eagerly-inline-funcs` | Targeted experiments where code size is not the concern. | Shipped tasks; it can inline generic loops aggressively and grow several pages. |
| `-Cl` / `--static-locals` | Rarely for a task that wants local variables in static storage instead of the stack. | Reentrant tasks or tasks whose stack budget relies on the normal frame; it changes where locals live and can increase BSS/live pages. |
| `--disable-opt NAME`, `--enable-opt NAME`, `--list-opt-steps` | Bisecting one optimizer step while investigating a regression. | As permanent per-task flags; prefer a small fork pass or a task source change. |
| `-T` / `--add-source`, `--debug-opt-output`, `--debug-opt NAME` | Reading generated code with source comments or inspecting optimizer steps (write `.opt` files in the working directory). | Committed task builds; they add noise/time and are debugging aids. |

`--codesize 100` deserves a special note. With the same source and flags it changes
many instruction choices to out-of-line runtime helpers (`jsr ldaxysp`,
`jsr leaaxsp`, shift helpers, and so on). On the current C task assembly this is
roughly a 16% size reduction in instruction bytes, but it costs cycles in hot code;
it is a size-mode experiment for the measurement workflow, not the default.

## Fork options and passes

### `--whole-program`

`cc65 --whole-program` (or `cc-build.py --whole-program`) drops unreferenced
`static` BSS tentative definitions and unreferenced initialized static `DATA`/`RODATA`
blocks after parsing. References are tracked per translation unit, which matches the
GordonOS task model (one task source plus runtime/library code linked as needed). It
does not remove exported/non-static symbols, functions, runtime helpers or shared
library calls. It is safe for ordinary GordonOS tasks and is enabled for every C
entry in `tools/tasks.json`.

Limitations: there is no cross-unit LTO, interprocedural constant propagation or
general user-function inlining; a static object referenced only from inline assembly
or a linker-written symbol may look unreferenced to the C front end, so avoid
`--whole-program` for a task that reaches C statics from inline `asm` (or mark them
non-static). An initialized pointer to a string keeps the string alive even if the
pointer itself is removed.

### `--gos-stack-opt`

`cc65 --gos-stack-opt` shortens the fastcall parameter reload immediately after the
function-entry `jsr pusha`/`jsr pushax`. Those helpers preserve A/X and leave Y = 0, so
the compiler's uniform stack reloads

```
ldy #$00; lda (c_sp),y
```

and

```
ldy #$01; lda (c_sp),y; tax; dey; lda (c_sp),y
```

become `ora #$00` (preserving A/X/Y and the N/Z flags) or disappear entirely when the
flags are dead. It is enabled for every current C entry. It assumes the GordonOS target
stack helpers in `gos.lib` (do not use it with a non-`gos` target or an incompatible
runtime build). It does not change the calling convention, the stack pointer, `CRT_ZP`
or the register bank; a full stackless/leaf calling convention is not implemented.

### `--gos-peephole`

`cc65 --gos-peephole` enables the fork's optimizer pass group. It is off by default in
the compiler itself so output stays identical unless requested, and it is enabled for
every C entry through `ccOpt` (`whole-program`, `gos-stack-opt`, `gos-peephole`).
`cc-build.py --gos-peephole` force-adds it for experiments; `measure-codegen.py
--gos-peephole` builds the benchmarks with it as well (benchmarks follow the manifest's
`ccOpt` list). The option belongs to the GordonOS cc65 fork; stock cc65 does not
recognise it.

The group combines these independent mechanisms:

1. **Known helper results.** The register-value tracker is told what the GordonOS stack
   helpers leave in registers: `pusha`/`pushax` leave Y = 0, constant pushes leave known
   A/X/Y (`push0`, `push1`..`push7`, `pusha0`, `pushc0`..`pushc2`), `staxysp`/`stax0sp`
   and `ldaxysp`/`ldax0sp`/`ldeaxysp`/`ldeax0sp` leave known Y values, `incsp2`..`incsp8`
   and `subysp` preserve or set Y, and `staspidx` preserves A/X/Y. Existing size and
   duplicate-load passes then produce shorter code: `ldy #$01` after `pusha` becomes
   `iny`, `lda #$00` becomes `tya` when Y is zero, `ldx #$FF` after a zeroed X becomes
   `dex`, and redundant `ldy #$00` loads disappear.
2. **Late cleanup.** Duplicate-load, unused-load, transfer and store passes are rerun
   after the code-size passes, because those passes create new opportunities.
3. **Dead flag and transfer peepholes.** A dead `ora #$00` is removed when A's N/Z flags
   are overwritten before use; a `sta X; lda X` pair drops the load or becomes
   `ora #$00` when the flags are needed; `ldx/ldy #imm; txa/tya` becomes `lda #imm` when
   the source register is dead.
4. **Constant multiply strength reduction.** For `CF_CHAR`/`CF_INT` constants in
   11..255 whose non-adjacent form has at most three signed digits, `x * C` is emitted
   as a shift/add/subtract sequence instead of pushing the operand and calling
   `tosmula0`/`tosmulax`. Examples: `x * 15` is `(x << 4) - x`, `x * 60` is
   `((x << 4) - x) << 2`, `x * 123` is built from two subtractions and shifts. Powers of
   two, the existing small-constant helpers (`3, 5, 6, 7, 9, 10`), negative multipliers,
   `long` and `float` are unchanged. This trades no extra stack traffic and removes the
   generic multiply helper from tasks that only used it for constants; `csprm` is the
   current task example.
5. **Constant modulo folding.** `x % 1` and signed `x % -1` become zero instead of a
   call to the modulo helper.
6. **Whole-program standard helper inlining.** When `--whole-program` and `-Os` are
   also active, `strlen` with any pointer argument, `strcpy` with a computed destination
   and constant source, and `memcpy`/`memset` with any pointer arguments and a constant
   size of 1..129 are emitted inline. Argument evaluation and its side effects stay in
   place; pushed arguments are popped into pointer temporaries and the copy/fill becomes
   a counted loop. Larger or non-constant sizes, or arguments with side effects, keep
   the library call. This mainly speeds up benchmarks and text tasks that copy/fill
   small buffers; it is not a general interprocedural inliner.
7. **Unused parameter frames and wrapper returns.** If a function body never touches the
   C stack (no `c_sp` operands and no stack-helper calls), its entry parameter pushes
   are removed and every `jmp incspN` exit is reduced to `jmp incsp(N-pushed)` or
   `rts`. A follow-up `OptRTS` + dead-code cleanup turns a wrapper's
   `jsr target; rts` into `jmp target`. Caller-pushed arguments are still popped by
   the reduced `incsp`. This is a narrow return-sequence optimization, not a general
   tail-call or calling-convention change.
8. **Local initialisation helpers.** Repeated `ldy #0; tya; sta (c_sp),y; iny;
   sta (c_sp),y` zero-int initialisations and `ldx #0; lda #1; jsr addeqysp/addeq0sp`
   increment idioms become calls to `zero2sp`, `inceqysp` or `inceq0sp` (added to
   `gos.lib`) only when a function has enough sites to exceed the helper's own code
   size (at least two zero2 sites or three increment sites).
9. **Pointer stack stores.** An immediate pointer stored into two stack bytes
   (`lda #<sym; ldy #off; sta (c_sp),y; iny; lda #>sym; sta (c_sp),y`) becomes
   `lda #<sym; ldx #>sym; ldy #off; jsr staxysp` when the original final A, X and N/Z
   flags are dead afterwards.
10. **Unsigned constant division and modulo.** Under `--gos-peephole`, unsigned
    `int`/`long` division and remainder by constants 2..255 use compact
    `udiv16by8c`/`umod16by8c`/`udiv32by8c`/`umod32by8c` helpers (divided one byte at
    a time through the shared `gos_div8` loop, with a remainder-only `gos_mod8`).
    Powers of two keep the shift/AND paths. For 16-bit modulo/division where
    `256 = Q*d + R` has a simple `R`, the compiler emits the base-256 decomposition
    (`R*H + L`, one 8-bit step, then `Q*H`) instead of two byte divisions.
    The decomposition applies to any remainder R with a compact NAF
    (`R == 0` or `GosMulConstOk(R, 4)`).
11. **Signed constant division and modulo.** Positive signed constants 2..255 (and
    negative constants by negating a positive division, leaving remainder sign
    correct) use `sdiv16by8c`/`smod16by8c`/`sdiv32by8c`/`smod32by8c` with
    truncation-towards-zero semantics.
12. **Constant local stack arithmetic.** `x += C` and `x -= C` on a stack local
    (`CF_INT`, constant non-zero) are emitted directly as 16-bit in-place updates
    instead of loading AX and calling `addeqysp`/`subeqysp`; the AX result and N/Z
    flags follow the helper contract.
13. **Stack-helper site peepholes.** `ldy #0; jsr addeqysp/subeqysp/staxysp`,
    `ldy #1; jsr ldaxysp` and `ldy #3; jsr pushwysp` use the fixed-offset runtime
    entries (`addeq0sp`, `subeq0sp`, `stax0sp`, `ldax0sp`, `pushw0sp`), removing a
    2-byte LDY. `ldx #0; lda #imm; jsr pushax` becomes `lda #imm; jsr pusha0`
    (same registers/flags, 2 bytes shorter). `addeqysp`/`subeqysp` also report their
    known Y result to the optimizer.

14. **Multiply helper loop unrolling.** The 16x16 `mul.s` loop is fully
    unrolled (with long branches for the entry paths) and the 8x16/8x8
    `mul8.s` loops are four-way unrolled, cutting per-bit loop overhead in
    dynamic multiplies; `mul8x16a` entry callers use the matching two-group
    count.
15. **16/32-bit constant multiply strength reduction.** Under `--gos-peephole`,
    unsigned/signed-positive `int` constants (not just 11..255) with a compact
    NAF (<=4 signed digits, top digit +1, no bit-16 carry digit) use the same
    shift/add/subtract sequence in `GosMulConst`; `mul300`, `mul1000` etc.
    `long` constants with a compact NAF (<=5 signed digits, top digit +1, no
    bit-32 carry) use `GosMulConstLong` keeping the operand in `ptr1`/`ptr2`
    and building the 32-bit result with shift/add/subtract sequences.
16. **Basic-block stack/ZP dataflow peepholes.** `OptGosPeephole` forwards a
    stack-local or zero-page store to a later same-location load when A is
    untouched between and controls/stack accesses/calls do not intervene
    (replacing the load with `ora #$00` when its flags are needed), and drops
    a stack store overwritten by another store to the same slot before any
    read; scans stop at labels, branches and calls to preserve CFG joins.
17. **32-bit constant division leading-zero skip.** `gos_div32core` skips
    leading zero bytes of the dividend, so 8/16/24-bit unsigned long values
    avoid unnecessary byte division steps.
18. **Branch folding and tail-return cleanup.** Under `--gos-peephole`,
    conditional branches whose flags are statically known from an immediately
    preceding comparison/flag instruction (`CLC`/`SEC`/`CLV`,
    `LDA/LDX/LDY #imm`, `CMP/CPX/CPY #imm` with known register) become `JMP`
    or are removed; the flag source may be separated from the branch by
    flag-preserving instructions or come from CFG-merged register/flag
    tracking at branch joins. Unreachable blocks after branch folding are
    removed (`OptGosDeadBlocks`). A `jsr target; jmp incspN` function exit
    with no body stack-push helpers and an exact prologue frame is rewritten
    to `ldy #N; jsr addysp; jmp target`, returning directly to the caller.

On the current 29-task C corpus the `gos-peephole` build totals **102,804 B**
binaries / **82,808 B** code / 6,257 fixups / 334 code pages (with per-routine
dead stripping). The fork's `test/gos/check-peephole.py` covers the assembly
shapes and sim65 runtime results of these passes (26 checks).

### Per-routine dead stripping (`ca65`/`ld65`, `-t gos`)

The GordonOS target uses automatic per-routine code granularity from the
fork's `ca65` and `ld65`. It is not a `cc65` peephole switch and needs no
per-task option.

- **Per-routine segments in `ca65`.** On `-t gos`, every named `.proc` routine
  is assembled into its own qualified segment, `BASE__routine` (for example
  `CODE___main`, `BSS___function_static`), and its entry label is defined in
  that segment. A new segment is started only where control cannot fall
  through from the previous code: after a `.segment` directive, or after an
  unconditional control transfer (`RTS`/`RTI`/`JMP`/`BRA`). Fallthrough
  chains keep their routines in the same segment, and `.ENDPROC` restores the
  base segment when the preceding instruction terminates.
- **Segment deduplication in `ld65`.** For `-t gos`, `ld65` runs a
  reachability pass before layout. Unqualified segments (startup code, fixed
  `CRT_ZP`/`ZEROPAGE`, global `DATA`/`RODATA`/`BSS` and hand-written runtime
  code) are roots. References found in section fragments and export
  expressions (including aliases) mark the segments they point at. Every
  qualified routine segment that is not reached is deactivated before memory
  placement and output, so uncalled C functions, unused C runtime library
  routines and their local data are not linked into the task or library.
- **Explicit roots.** `ld65 --gc-root SYMBOL` adds an exported symbol as a
  root. `tools/cc-build.py` passes the overlay entry symbol for each C overlay
  link and roots resident symbols imported by overlays in the task link (the
  overlay source's `.import` list is scanned). A link with a custom entry point
  can use the same option; ordinary tasks and libraries need no extra flag.
- **Qualified segment placement.** A `BASE__routine` segment inherits the
  configured `BASE` segment descriptor (memory area, type, fill/alignment) and
  is placed next to the base segment in the order discovered from the input
  objects; the base `CODE` descriptor is still used for hand-written
  unqualified code.
- **Hand-written runtime modules.** `tools/cc-build.py` continues to split
  independent multi-export assembly sources into one archive member per
  export. Runtime sources with shared internals use explicit `.proc` scopes
  for their public entries (`mathhelpers.s`, `fphelpers.s`, `sprintf.s`'s four
  formatter wrappers, and `thread.s`'s public helpers), letting the same
  linker pass drop unused entry points. Fallthrough/ABI-coupled entry groups
  (`push0`/`pusha0`/`pushax`, `incsp2`/`popax`, `addeqsp`, and the shared
  thread spawn core/tables) stay grouped where splitting would change
  behaviour.
- **C stdio/path hooks.** The flat and path file hooks (`file_open.c`,
  `file_read.c`, `file_write.c`, `file_lseek.c`, `file_close.c`,
  `file_sized*.c`, `file_open_path.c`, `file_fopen_path.c`,
  `file_path_util.c`, `file_remove.c`, `file_rename.c`, `file_mkdir.c`,
  `file_rmdir.c`, `file_chdir.c`, `file_getcwd.c`) are separate task-local
  archive members, and the sized/path wrappers keep distinct members for
  write-only versus read/write variants. A flat read-only task links only
  its read hooks and `LIB_FSREAD`; a write-only `fopen_sized*` task links
  only the write handler and `LIB_FSWRITE`; `LIB_DIR` and the path/mutation
  members are pulled only when path APIs or directory/mutation functions
  are used. The console `_read` hook's fd dispatch vector is the one small
  cost shared with console-only input tasks (see the plan record for the
  measured `cgets` delta).

On the current 29-task C corpus, the task binaries total **102,804 B**
(82,808 code bytes, 6,257 fixups, 334 code pages). Notable current task sizes
include `sum` 2,156 B / 7 code pages, `hex` 3,991 B / 14 pages, `cfp`
4,378 B / 14 pages, `grchess` 33,053 B / 108 pages, `grep` 3,613 B / 12
pages and `wc` 3,030 B / 10 pages. `stdio.lib` is unchanged. Segment ordering
can move branch distances and cycle counts by a few cycles; measure with
`tools/measure-codegen.py` and refresh `tools/codegen-baseline.json`
deliberately. `test/gos` covers these passes and the differential fuzz checks;
overlay, loader, ABI and restore tests cover the link/runtime behaviour.

Use `.proc` for new hand-written runtime routines that should be droppable;
do not rely on unreachable code being retained (for example constructors or
address-taken routines must be referenced or explicitly rooted with
`--gc-root`), and keep fallthrough entry chains in one `.proc` or one source
module. `--gc-root` is intended for custom-entry links such as overlays, not
as a per-task list.

### `float-printf` (build option, not a cc65 flag)

`float-printf` is a per-task `ccOpt` name implemented by `tools/cc-build.py`; it is not
a `cc65` command-line switch. It compiles the task-local `printf`/`sprintf` with
`FLOAT_PRINTF` and links the float formatter/helpers, allowing `%f` on native `float`
values. Shared `stdio.lib` stays integer-only so tasks that never print floats do not
pay for `LIB_FP`, the `$90-$C5` ZP window, or the eager 8-page library cost. Use it only
for a task that actually prints `%f`; `cfp` is the example and pays about six extra code
pages for the local formatter and helpers. `%e`/`%g` are not implemented, `%f`
truncates, and output magnitudes are clamped to 32767.

## Choosing options for a task

- **Ordinary shipped C task:** keep the shared flags and
  `["whole-program", "gos-stack-opt", "gos-peephole"]`. Let
  `tools/build-tasks.ps1` and `tools/build-reu.ps1` do the build so the header, ZP,
  library and pool gates run.
- **Speed-critical frame/animation task:** start with source structure (8-bit
  arithmetic, arrays, cached locals) and `register`; use `--codesize 100` only as a
  size experiment and check the cycle basket. `--eagerly-inline-funcs` is not a default
  tuning knob. Keep `gos-stack-opt` and `gos-peephole`; their fastcall and local
  helper cleanup is already enabled by the default `ccOpt` list.
- **Size/page-critical task:** run `tools/measure-codegen.py` to compare code pages and
  live pool pages with the baseline; measure `--codesize 100` before adopting it, because
  it is a deliberate size-versus-cycles trade.
- **Task printing floats:** add `"float-printf"` only to that entry and make sure its
  task ZP window covers `LIB_FP` at `$90-$C5` (the build refuses it otherwise).
- **Code that uses inline `asm`:** inline `asm` disables optimizer work on the
  containing function, so peephole flags do not change that function. Do not enable
  `--whole-program` if the inline assembly refers to C static data that the C front
  end cannot see.
- **Overlays and C libraries:** build through `tools/cc-build.py` with the same flags;
  overlays retain the generated overlay config and C libraries must not contain
  writable `DATA`/`BSS`. Do not change `--register-space` or fixed ZP claims to make a
  single task smaller.

## Inspecting and measuring

- `python tools/cc-build.py --selftest` checks build metadata and ZP/library gates.
- `python tools/measure-codegen.py --sizes-only` rebuilds and compares all C entry
  sizes, code pages, fixups and pool pages against `tools/codegen-baseline.json`.
- `python tools/measure-codegen.py --cycles-only` runs the C task cycle basket and the
  synthetic benchmarks in `tests/bench/`; `--gos-peephole` and `--whole-program` pass
  the corresponding compiler flags through to the benchmark rebuild.
- `python tests/run_py65.py` runs the py65 suite; focused C tests are listed in
  [development.md](development.md). `verify-all.ps1 -SkipPy65 -SkipVice` is the fast
  source/build/REU/cycle gate, and VICE suites are run only when explicitly requested.
- Only update `tools/codegen-baseline.json`, `tools/hardening-baseline.json`, generated
  doc facts, smoke goldens or tracked REU images after confirming behaviour is equal.
  A compiler change that grows a task or benchmark must be explained and measured, not
  silently re-baselined.

For the fork's implementation notes and known limitations (cross-unit LTO/user
inlining, tail calls, signed modulo, 32-bit strength reduction, page-aware layout), see
the fork's [README](https://github.com/GordonOS/cc65GordonOS/blob/main/README.md).
