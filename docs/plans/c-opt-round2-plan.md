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

- [x] Characterise `g_div`/`g_mod` flag values for `CF_CHAR`, `CF_INT`,
  `CF_LONG`, signed/unsigned and `CF_FORCECHAR`; keep power-of-two and `/1`,
  `%1`, `%-1` fast paths intact.
- [x] **Round 2.1 (first step): compact unsigned 8-bit round helpers.**
  Added `gos_div8` (shared 8-bit restoring step) and the separate archive
  members `udiv16by8c`, `umod16by8c`, `udiv32by8c`, `umod32by8c` under
  `libsrc/runtime/`. `GosDivConst` in `codegen.c` intercepts unsigned
  `CF_INT`/`CF_LONG` division/modulo by constants `2..255` under
  `--gos-peephole`, emits `ldy #d; jsr <helper>` with the dividend in AX/EAX
  (no stack push/pop), and `codeinfo.c` declares the Y/register dependencies.
  Powers of two, signed division and constants outside 2..255 keep their
  existing paths.
  - Measured: `bench_long` **1,446,371 -> 755,795 cycles (-47.8%)**;
    `bench_int` **2,373,806 -> 2,055,086 (-13.4%)**; `bench_ctrl`
    **374,724 -> 364,644 (-2.7%)**; `bench_calls`/`bench_mem` unchanged.
  - Size: all C tasks 105,039 -> 104,997 B (code 84,585 -> 84,545; fixups
    6,486 -> 6,485); `grchess` 27,638 -> 27,598 B, still 108 code / 115 live
    pages (pool margin 0).
  - Tests: `test/gos/check-peephole.py` 20 checks pass (assembly checks for
    all four helpers and sim65 runtime checks for quotients/remainders across
    unsigned int/long edge values); `measure-codegen.py` reports no
    regressions.
- [x] **Round 2.2: improve the 16-bit path.**
  - Unrolled `gos_div8` and `gos_mod8` 4x per loop iteration (the per-call
    loop overhead dropped; code remains compact enough for `grchess`).
  - Added `gos_mod8`/`umod8r` (remainder-only, no quotient-bit store) and
    `udiv8r` (initial remainder + low byte entry) helpers.
  - `GosDivConst` now uses base-256 decomposition for 16-bit unsigned
    `x % d` when `R = 256 % d` is simple (achieved with one remainder-only
    8-bit step after `R*H + L`), and for `x / d` when `R` is simple and
    `Q = 256 / d` has a compact shift-add decomposition.
  - Further work still open: constants >255 remain on the existing generic
    path; broader reciprocal/magic sequences and 32-bit quotient/modulus
    decomposition can be added later.
- [x] **Round 2.3: signed constant division/modulo.**
  Added `sdiv16by8c`, `smod16by8c`, `sdiv32by8c` and `smod32by8c` over the
  unsigned helpers, with sign correction for negative dividends and negative
  constants (division negates the result for a negative divisor; remainder
  follows the dividend sign). `GosDivConst` routes signed positive/negative
  constants `2..255` under `--gos-peephole`; truncation and remainder signs
  are covered in `check-peephole.py`.

Current measured result (baseline `e962d43` -> this branch):

| Benchmark | Baseline | Current | Change |
|---|---:|---:|---:|
| `bench_long` | 1,446,371 | 712,595 | **-50.7%** |
| `bench_int` | 2,373,806 | 1,821,134 | **-23.3%** |
| `bench_ctrl` | 374,724 | 354,309 | **-5.5%** |
| `bench_calls` | 185,091 | 185,091 | unchanged |
| `bench_mem` | 46,435 | 46,435 | unchanged |

Size: 29 C tasks **105,039 -> 105,036 B**, code **84,585 -> 84,584 B**,
fixups **6,486 -> 6,485**; `grchess` 27,638 -> 27,637 B (108 code / 115 live
pages, pool exactly full).

- [x] Refresh `tools/codegen-baseline.json` deliberately when the phase is
  accepted; update `docs/cc65-optimizations.md` and related docs, and record
  final results here.

## Phase 2 — stack/call helper overhead

Targets from the profile: `addeqysp`, `subeqysp`, `staxysp`, `pushax`,
`pushwysp`, `popptr1`, `incsp*`, `decsp*`, `addysp`, `subysp`, `aslax*`.

- [x] Catalogue call sites the compiler emits for each helper in the
  benchmarks and tasks; classify inlineable/specialisable sequences.
- [x] Add peepholes/inline sequences for the highest-value patterns: constant
  local `+=`/`-=` stack-slot arithmetic, canonical zero-offset helper
  entries, zero-extended `pushax` constants and helper Y-result tracking.
- [x] Measure per benchmark/task and verify the whole regression suite.

## Phase 2 results

- [x] **Constant local `+=`/`-=` inlining (Round 2.4).** `g_addeqlocal` and
  `g_subeqlocal` now emit the 16-bit update directly for constant `int` values
  under `--gos-peephole` (all non-zero addends; value 1 is included). It
  preserves the AX/low-byte flags contract and skips the helper call and
  `pha`/`pla`.
- [x] **Canonical zero-offset stack helper peephole.** `ldy #0; jsr
  addeqysp/subeqysp/staxysp`, `ldy #1; jsr ldaxysp` and `ldy #3; jsr
  pushwysp` now use the fixed-offset runtime entries, removing a 2-byte LDY
  at the site.
- [x] **Zero-extended constant push peephole.** `ldx #0; lda #imm; jsr
  pushax` becomes `lda #imm; jsr pusha0`, saving 2 bytes per site.
- [x] **Helper result tracking.** `addeqysp`/`subeqysp`/`addeq0sp`/`subeq0sp`
  now record the known high-byte Y result (`Y+1`/`1`) for the optimizer.
- Measured result (baseline `e962d43` -> this branch):

| Benchmark | Baseline | Current | Change |
|---|---:|---:|---:|
| `bench_long` | 1,446,371 | 706,633 | **-51.1%** |
| `bench_int` | 2,373,806 | 1,790,655 | **-24.6%** |
| `bench_ctrl` | 374,724 | 309,026 | **-17.5%** |
| `bench_calls` | 185,091 | 179,384 | **-3.1%** |
| `bench_mem` | 46,435 | 43,841 | **-5.6%** |

Size trade-off: 29 C tasks **105,180 B** binaries / **84,962 B** code / 6,368
fixups / 343 code pages; `alias` and `setpath` each gained one code page and
`grchess` is 27,646 B (108 code / 115 live pages, exact pool). The scroller
text was shortened by removing the year to keep `grchess` at 108 pages.
Tests: `check-peephole.py` 22/22 pass; focused py65 `grchess`, `c_libmask`
and `c_runtime` pass; `verify-all.ps1 -SkipPy65 -SkipVice` passes.
`hex`/`setpath` cycle counters moved by +2/+1 cycles from layout and are
recorded in the deliberately refreshed `tools/codegen-baseline.json`.

## Phase 3 — remaining arithmetic/codegen opportunities

- [x] **Multiply helper loop unrolling.** The 16x16 `mul.s` loop is fully
  unrolled (16 copies, with long entry branches for `@L3`/`@L4`) and the
  8x16/8x8 `mul8.s` loops are four-way unrolled, removing per-bit
  `dey`/`bne` overhead while preserving every entry path (`mul8x16a` callers
  updated to the 2-group count). `bench_int` improves **55,992 cycles** in
  this pass (`1,790,655 -> 1,734,663`, now **-26.9%** vs the original
  baseline). `check-peephole.py` dynamic multiply tests still pass (22/22).
  Size trade-off: `hex` links the larger multiply helper and grows 140 bytes
  for the 4x pass (16 -> 17 code pages) and 243 bytes for the full 16x pass
  (still 17 code pages); totals are 105,567 B binaries / 85,345 B code /
  6,370 fixups / 344 code pages; refreshed baseline recorded.
- [ ] Further arithmetic/codegen ideas evaluated but not adopted now: the
  32-bit `lmul` loop has only 15 multiplies in `bench_long` (unrolling/tightening
  saves <0.4% at large code cost); shift/compare helper inlining grows every
  call site by 10-15 bytes and pushes tasks across page budgets; real tasks
  (`csprdm2`, `hello`, `cstring`) are dominated by library/stdio and kernel
  trap paths rather than these arithmetic helpers. Re-profile after any new
  workload justifies them.

## Phase 4 — release and docs

- [ ] Tag a new cc65GordonOS release, update its release workflow hashes and
  `tools/cc65-binaries.json`, refresh GordonOS baselines/REU images and docs.
- [ ] Update `docs/cc65-optimizations.md`, `docs/c.md`,
  `docs/c-vs-assembly.md`, `docs/future-improvements.md` and remove this plan
  when all phases are complete.

**Done when:** each implemented pass is gated, tested, measured and documented;
default output stays unchanged when `--gos-peephole` is off; all fork and
GordonOS validation suites pass.
