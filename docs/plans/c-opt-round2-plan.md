# C optimisation round 2 — plan

Status: in progress. Baseline profiled on 2026-12-26 and committed in
`tools/codegen-baseline.json` (`e962d43`). Compiler work is on the
`cc65GordonOS` branch `const-div-opt`; plan/measurement/docs work is on the
GordonOS branch `c-opt-round2`.

## Baseline profile

Current measured baseline (all C manifest entries rebuild with
`whole-program`, `gos-stack-opt`, `gos-peephole`; `grchess` also uses
`codesize-100`):

- **29 C tasks:** 105,039 B binaries, **84,585 B code**, 6,486 fixups,
  341 code pages. `grchess` is 108 code pages / 115 live pages (pool margin 0).
- **`stdio.lib`:** 2,024 B binary, 1,530 B code, 6 pages, 8 entries.
- **Cycle benchmarks:** `bench_int` 2,373,806; `bench_long` 1,446,371;
  `bench_ctrl` 374,724; `bench_calls` 185,091; `bench_mem` 46,435.
- **Real tasks:** `csprdm1` 4,078,249; `csprdm2` 803,825; `hello` 111,928;
  `cstring` 104,039; `cthread` 45,072; `ctsk` 31,672.

`py65c` counts compiled C + linked cc65 runtime/stdio instructions; kernel
trap calls themselves contribute 0 cycles. Synthetic benchmarks are the
compiler-focused signal.

### Function-level hotspots

- `bench_long`: **`udiv32` 63.4%** (constant `/ 7UL`, `% 13UL`); stack helpers
  ~19.6% (`pusheax`, `ldeaxysp`, `addysp`, `laddeqysp`, ...); `tosumuleax`
  3.8%.
- `bench_int`: **`udiv16by8a` 35.1%** (constant `/ 3u`, `% 7u`);
  `tosumulax` 13.9%; stack helpers 24.0% (`pushwysp`, `addeqysp`, `staxysp`,
  `popptr1`, `incsp2`, `subeqysp`).
- `bench_ctrl`: `_classify` 52.6%, **`addeqysp` 19.5%**, `udiv16by8a` 6.7%
  (`% 9u`), `subeqysp` 3.6%, `staxysp` 3.4%.
- `bench_calls`: application ~49.4%, stack/call helpers 46.8% (`pushax`
  18.2%, `addeqysp` 8.4%, `subeqysp` 6.3%, `staxysp` 3.8%, `addysp` 3.7%).
- `bench_mem`: `_main` 35.9%, stack helpers 42.6% (`addeqysp` 17.9%,
  `subysp` 17.0%, `aslax4` 7.6%, `pushax` 4.0%), `_walk` 8.6%.

## Rules for every optimisation

- All new codegen/peephole changes stay behind `--gos-peephole` (existing
  opt-in used by all C task entries); flag-off output must stay byte-identical
  and the default baseline behaviour must not regress.
- Correctness before speed: add focused assembly/sim65/regression tests for
  edge values (0, 1, powers of two, max values, signed/unsigned min/max) and
  run `make -C test/gos`, the fork regression suites, `tests/py65` focused C
  tests and `verify-all.ps1 -SkipPy65 -SkipVice`.
- Measure every step with `tools/measure-codegen.py`, `tools/report-sizes.py`
  and `tools/measure-cycles.py`; record wins and any size/page trade-offs.
- Keep the fork toolchain release pin/update path in mind: a released fork
  build (`v2.19-gos*`), `tools/cc65-binaries.json` hashes and GordonOS docs
  must be updated when the compiler change is promoted.

## Phase 1 — constant unsigned division/modulo strength reduction

Goal: remove the dominant `udiv16by8a` / `udiv32` cost for constant divisors
(the `/ 3u`, `% 7u`, `% 9u`, `/ 7UL`, `% 13UL` cases in the benchmarks and
equivalent task code).

Steps:

- [ ] Characterise `g_div`/`g_mod` flag values for `CF_CHAR`, `CF_INT`,
  `CF_LONG`, signed/unsigned and `CF_FORCECHAR`; keep power-of-two and `/1`,
  `%1`, `%-1` fast paths intact.
- [ ] Design the constant-division code sequences on the 6502:
  - 16-bit unsigned `x / d`, `x % d` for small constants (e.g. 3, 5, 7, 9,
    10, 11, 13, ...) using reciprocal multiply/shift or shift-add sequences;
  - 32-bit unsigned `x / d`, `x % d` for constants such as 7 and 13, using
    available 32-bit helpers or generated shift-add reciprocals;
  - decide between inline code and new small runtime helpers based on measured
    cycles **and** code bytes; avoid per-site bloat in small tasks.
- [ ] Implement `GosDivConst` / `GosModConst` (or equivalent) in
  `src/cc65/codegen.c`, gated by `GosPeephole`; reuse/refactor the
  `GosMulConst` machinery where useful.
- [ ] Add `test/gos` checks (assembly + sim65 runtime) covering all supported
  constants and edge values, including `% d` remainder and unsigned wrap.
- [ ] Measure benchmarks and all C task sizes; confirm flag-off byte-identical
  output, update baselines/docs and record results here.
- [ ] Extend to signed constant division/modulo if the unsigned design is
  sound and beneficial.

## Phase 2 — stack/call helper overhead

Targets from the profile: `addeqysp`, `subeqysp`, `staxysp`, `pushax`,
`pushwysp`, `popptr1`, `incsp*`, `decsp*`, `addysp`, `subysp`, `aslax*`.

- [ ] Catalogue call sites the compiler emits for each helper in the
  benchmarks and tasks; classify inlineable/specialisable sequences.
- [ ] Add peepholes/inline sequences for the highest-value patterns (e.g.
  `addeqysp` stack-slot arithmetic, `pushax` argument pushes, small frame
  adjustments), respecting liveness and size trade-offs.
- [ ] Measure per benchmark/task and verify the whole regression suite.

## Phase 3 — remaining arithmetic/codegen opportunities

- [ ] `tosumulax` signed multiply (13.9% of `bench_int`): inspect sign
  correction and helper paths; optimise where correct.
- [ ] Other constant folding/peepholes surfaced by profiles (`aslax*`,
  `mul8x8`, `tosudivax`/`tosumodax`, compare helpers, etc.).
- [ ] Re-profile real tasks (`csprdm2`, `hello`, `cstring`) with the updated
  toolchain; decide whether library/output paths need separate work.

## Phase 4 — release and docs

- [ ] Tag a new cc65GordonOS release, update its release workflow hashes and
  `tools/cc65-binaries.json`, refresh GordonOS baselines/REU images and docs.
- [ ] Update `docs/cc65-optimizations.md`, `docs/c.md`,
  `docs/c-vs-assembly.md`, `docs/future-improvements.md` and remove this plan
  when all phases are complete.

**Done when:** each implemented pass is gated, tested, measured and documented;
default output stays unchanged when `--gos-peephole` is off; all fork and
GordonOS validation suites pass.
