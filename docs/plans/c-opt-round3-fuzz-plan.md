# C optimisation round 3 — differential fuzzing and next passes

Status: in progress (Phase 1 complete; Phase 2 started). Branch work: `cc65GordonOS` `diff-fuzz-harness` and
GordonOS `c-opt-round3-fuzz`. Plan/measurement/docs live on the GordonOS
branch; compiler and harness work live on the fork branch.

## Baseline (after round 2 / `v2.19-gos9`)

- C tasks: 29 entries, 105,567 B binaries / 85,345 code / 6,370 fixups /
  344 code pages; `grchess` 108 code pages / 115 live pages (exact pool).
- Benchmarks vs pre-round-2 baseline: `bench_long` 706,633 (-51.1%),
  `bench_int` 1,734,663 (-26.9%), `bench_ctrl` 309,026 (-17.5%),
  `bench_calls` 179,384 (-3.1%), `bench_mem` 43,841 (-5.6%).
- Fork tests: `test/gos` 22/22 checks; `measure-codegen.py` no regressions.
- Known constraint: the optimiser has accumulated many flag/register/stack
  transformations; differential testing against the non-peephole build is now
  the first priority before adding more aggressive passes.

## Phase 1 — differential fuzz/regression harness (start here)

- [x] Add `cc65GordonOS/test/gos/check-fuzz.py`: deterministic seeded random C
  program generator (unsigned 8/16/32-bit arithmetic, signed templates,
  constants including divisors 2..255 and negative constants, comparisons,
  shifts, loops, local arrays, function calls). Compile each generated program
  twice with the fork (`sim6502` target) with `--gos-stack-opt --whole-program`
  and compare the baseline output against the same flags plus
  `--gos-peephole`; run both under `sim65` and compare stdout + exit status.
- [x] Keep the harness fast and reproducible for CI: default deterministic
  case count and seed, CLI options for `--cases`, `--seed`, `--keep`, clear
  failure artifacts (source, both assembly files, outputs) and a nonzero exit
  on mismatch/compile failure/timeout.
- [x] Wire it into `test/gos/Makefile` and document the harness in fork README/
  test notes; run it locally and with the existing `test/gos` suite. Add fixed
  regression seeds (`20261242`, `20261249`, `20261304`) run on every harness
  invocation.
- [x] Record any real mismatches and fix the responsible pass; keep the fixed
  seeds as permanent fuzz regression cases.

### Phase 1 results

- `check-fuzz.py` generates deterministic C programs with unsigned 8/16/32-bit
  expression trees (including constant division/modulo by 2..255, shifts,
  comparisons, ternaries and stack locals), signed 16/32-bit templates, bounded
  loops and local byte arrays; compiles each three ways under `sim6502`
  (unoptimized reference, `--gos-stack-opt --whole-program` baseline, and that
  baseline plus `--gos-peephole`), runs under `sim65` and compares stdout and
  exit status. Default: 25 cases + 3 fixed seeds, ~3 s; options `--cases`,
  `--seed`, `--keep`, `--strict-baseline`, `--verbose`. Seeds where the
  baseline `-O` itself differs from the unoptimized reference are skipped by
  default and reported (about 19% of generated programs hit pre-existing
  baseline optimizer bugs; `--strict-baseline` fails on them).
- The harness immediately found and fixed three real optimiser bugs:
  1. `AdjustStackOffset` (codeoptutil.c) reloaded the old *input* Y value after
     relative-Y helpers (`ldaxysp`/`staxysp`/`addeqysp` etc.) when adjusting
     stack offsets; it now uses the known helper output Y (`Out.RegY`) for
     relative helpers (constant pushes keep the historical reload).
  2. `OptCmp3` (coptcmp.c) removed `cmp #$00` after a load/shift even when the
     fallthrough branch (`jcs`/`bcs`) used the carry flag set by `cmp`; it now
     checks both the branch target and the fallthrough instruction for carry
     use.
  3. The `ldx #0; lda #imm; jsr pushax -> jsr pusha0` peephole in `coptgos.c`
     must not fire when the `pushax` entry carries a label, because other
     predecessors can supply a nonzero X; it now requires an unlabelled
     `pushax`.
- Validation: `make -C test/gos` passes (including 26 default fuzz cases:
  22 passed, 4 baseline-divergence skipped; all 3 fixed regression seeds
  pass); 100-case and 300-case runs also pass after the fixes (81/19 and
  243/57 passed/skipped).

## Phase 2 — CFG/dataflow peephole pass

- [ ] Conservative branch-join value/flag/register tracking: dead stack-local
  and ZP stores/loads, redundant flag ops, unreachable code, tail-return/call
  cleanup.
- [ ] Broaden constant arithmetic coverage (constants >255, 32-bit
  decomposition variants) and shift/compare/branch folding.
- [x] Measure every change with `docs/cc65-optimizations.md` and baselines;
  keep default output unchanged when `--gos-peephole` is off.

### Phase 2 progress (in `c-opt-round3-work` / `copt-round3-cfg`)

- [x] Conservative basic-block stack/ZP store-load forwarding and dead
  stack-store elimination added to `OptGosPeephole` in `coptgos.c` (scan stops
  at labels, branches, calls and other stack accesses; A/flags preserved).
- [x] Constant arithmetic coverage extended: 16-bit `int` constant multiply NAF
  strength reduction (`GosMulConst`, constants <=0x7FFF with no bit-16 carry
  digit), with assembly/runtime tests (`mul300`, `mul1000`); 32-bit division
  core now skips leading zero dividend bytes (`gosdiv32.s`).
- [x] Frame optimization now preserves explicit `ldy #0` when the body relies
  on the push side effect instead of dropping it; fuzz seed `2009` added as a
  fixed regression.
- [x] `AdjustStackOffset` now moves labels onto inserted Y loads when a stack
  access with a label needs an offset adjustment (previously a branch target
  could skip the inserted load); fuzz seed `3044` added as a fixed regression.
- [x] 32-bit `long` constant multiply NAF strength reduction (`GosMulConstLong`,
  <=7 signed digits, no bit-32 carry) with `mul12345l`/`mul54321l`/`mul10l`/
  `mul67sl` runtime and assembly checks.
- [x] `AdjustStackOffset` now preserves N/Z flags around its Y reload with
  PHP/LDY/PLP (always correct even before a conditional branch); fuzz seed
  `4044` added as a fixed regression.
- [x] Constant division/modulo 16-bit decomposition broadened from a fixed
  simple-R set to `R == 0` or any R with a compact NAF (`GosMulConstOk(R,4)`),
  covering more divisors through `umod8r`/`udiv8r`; tests still pass with no
  task/benchmark regressions.
- [x] Branch folding after known flag-setting instructions: `CLC`/`SEC`/`CLV`,
  `LDA/LDX/LDY #imm`, and `CMP/CPX/CPY #imm` with known register fold an
  adjacent unlabelled conditional branch to `JMP` or delete it; fuzz-validated.
- [x] Tail-return cleanup (`OptGosTailReturn`): `jsr target; jmp incspN` at a
  function exit becomes `ldy #N; jsr addysp; jmp target` when the body has no
  stack-push/adjust helpers and the exit frame equals the prologue frame,
  otherwise skipped. Runtime and assembly tests cover one/two-argument
  targets and branch-selected tails.
- [x] `grchess` quit confirmation uses `Yes`/`No` (user request) and the
  promotion prompt was shortened to keep the task inside its 108-code-page /
  115-live-page exact pool; `grchess` is now 27,626 code bytes / 108 pages.
- [x] Branch folding now scans backward across flag-preserving instructions
  and uses CFG-merged RegInfo flag states for branches after joins;
  `OptGosDeadBlocks` removes blocks unreachable from the function entry after
  branch folding. Fixed stack/ZP store-load forwarding replacement that
  deleted the following branch (found by fuzz seed `10047`; now a fixed
  regression). Check-peephole 26/26, fixed-seed/156-case fuzz and full
  measurement pass.
- Measurements: `bench_long` 624,558 -> **606,123** (-18,435, -3.0%; total
  -58.1% vs pre-round baseline); all other tasks/benchmarks unchanged;
  `measure-codegen.py` no regressions; baselines updated (29 C tasks 105,547 B
  / 85,325 code / 6,370 fixups / 344 pages; `grchess` 27,626 B / 108 code /
  115 live pages, exact pool). `check-peephole.py` 24/24, fixed-seed fuzz
  (6 seeds) and 105-case fuzz run pass.
- Remaining Phase 2 work: branch-join value/flag/register dataflow beyond
  straight-line blocks, redundant flag/branch folding, tail-return cleanup,
  further constants >255 division/decomposition and shift/compare folding.

## Phase 3 — mid-end and runtime opportunities

- [ ] Small static-function inlining/cost model, local copy/constant
  propagation, dead static function removal, leaf/fastcall experiments only
  after the fuzz harness gives confidence.
- [ ] Profile real tasks (`hello`, `cstring`, `csprdm1`, `csprdm2`, text
  utilities, `grchess`) and tune runtime/library paths (stdio output,
  multiply/divide helpers, stack helpers) where measurements justify it.
- [ ] Expand benchmarks with real-task workloads; avoid silent code growth on
  `grchess` (pool margin 0) and page-boundary tasks.

## Phase 4 — validation, release and docs

- [ ] Run the full fork test suites, fuzz harness, GordonOS `verify-all`,
  focused py65 tests and `measure-codegen.py`; refresh baselines, REU images
  and generated facts.
- [ ] Update `docs/cc65-optimizations.md`, `docs/c.md`, `docs/c-vs-assembly.md`,
  `docs/future-improvements.md`, release notes/toolchain pins as appropriate.

## Phase 5 — generic runtime/library slimming (do this last)

Goal: make the C runtime and shared libraries **automatically pay only for what
each program uses**, for any future task or source file — not with per-task
special cases, task-name lists or hand-maintained exclusions. The current 29
tasks are the measurement corpus, not the target list.

- [ ] **Audit the current linked/unlinked reality generically** from linker
  maps and archive metadata: `clib.lib`, `gos.lib`, the runtime sources in
  `src/clib/`, always-linked startup/fixed-ZP objects (`crt0.s`,
  `zeropage.s`, `fmtvars.s`), and the whole `stdio.lib` image loaded whenever
  any `LIB_STDIO` entry is referenced. Quantify unneeded code in minimal
  synthetic programs (empty `main`, `printf` only, `malloc` only, `fgets` only,
  one math helper, etc.) as well as the existing tasks.
- [ ] **Make static archive membership symbol-granular automatically.** Add a
  generic build/link step that splits runtime modules (both C sources and
  multi-export assembly files in `clib.lib`/`gos.lib`) into minimal archive
  members per exported function/entry, using generated/dependency-aware chunks
  so linker reference resolution drops uncalled functions for every future
  program. Keep shared internals and required ABI/fixed-ZP companions together;
  no task-specific rules. Extend `cc-build.py`/`Makefile` generation rather
  than hand-splitting only today's files.
- [ ] **Design a generic shared-library granularity solution.** Today using one
  `stdio.lib` entry forces the entire 6-page image (`printf`, `puts`, `heap`,
  `charset`, `gossys`, `conv_common`) into the pool. Evaluate and implement a
  generic loading/layout mechanism that lets a program request only the
  entries/libraries it references — e.g. generated sub-libraries/library-file
  families, a generic loader entry table, or another ABI-compatible partition —
  and generate the symbol-to-library map (`libc.spec`/`gos.spec`, kernel
  library table, task header `libmask`) from one source of truth. If ABI or
  kernel-table limits truly prohibit a clean split, shrink the shared image and
  document the exact generic constraint and fallback.
- [ ] **Keep ABI and build contracts intact.** Public C APIs, fixed ZP layout,
  published kernel/library addresses/asserts, task headers, REU seeding,
  `LIB_*` bits and loaders must remain consistent; all generated files and
  documentation must follow from the generic mechanism. Keep only measured
  byte/pool-page wins and verify no `grchess` pool-margin regression.
- [ ] Validate with the full fork suites, fuzz harness, GordonOS `verify-all`,
  focused py65 tests, minimal-program size probes and `measure-codegen.py`;
  refresh baselines, REU images, generated facts and docs; remove this plan
  when the round is complete.

**Done when:** the differential harness is part of the fork's regular test
suite, it passes on all implemented passes, new optimisations are gated and
measured, default `--gos-peephole`-off output is unchanged, the generic runtime/library
slimming mechanism recovers all realistic unreferenced runtime code for future
programs or documents why a piece must remain, and GordonOS validation remains green.
