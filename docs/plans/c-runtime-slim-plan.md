# C runtime/library slimming plan (generic)

Status: implemented and validated on branch `c-runtime-slim` (GordonOS) and
`runtime-slim` (cc65GordonOS); awaiting review, merge and release. Hand-written
fallthrough/ABI-coupled entry aliases and the shared thread spawn core remain
grouped where splitting would change behaviour (documented below).

## Scope (after scrutiny)

The target is **the cc65-derived C runtime** (`src/clib/*.s` compiled into the
task's `clib.lib`, the C-facing `gos.lib` support and `stdio.lib`). The native
GordonOS hardware/system shared libraries are **out of scope**: `time.lib`,
`fsread.lib`, `fswrite.lib`, `gfx.lib`, `fp.lib`, `string.lib`, `sid.lib`,
`ipc.lib`, `sprite.lib`, `mouse.lib`, `joy.lib`, `screen.lib`, `sprmult.lib`,
`overlay.lib` and `dir.lib` are single-purpose ABI libraries with fixed kernel
call entries and (for `sid`/`ipc`) shared state. All 16 library ids
(`LIB_TIME`..`LIB_DIR`, ids 0-15) are allocated, so adding sub-libraries or
splitting those images is not a viable generic slimming mechanism without an
ABI/table redesign. Do not attempt to split them.

The original generic "split shared libraries into sub-libraries" bullet is
withdrawn/replaced by the `stdio.lib` decision below. This is a **generic**
plan: every mechanism and decision applies to any future program/task and any
set of referenced symbols; existing tasks are only measurement examples and
must never be used as allow-lists, task-name rules or thresholds.

## Phase 5 — generic runtime/library slimming

Goal: make the C runtime automatically pay only for what each program uses,
for any future task or source file — no per-task names, special cases or
hand-maintained exclusions. Existing tasks are only a measurement corpus;
new/probe programs and future tasks are equally in scope.

- [x] **Audit the linked/unlinked reality generically** from linker maps and
  archive metadata: the task-local `clib.lib` build (`src/clib/*.s` and C
  runtime objects), `gos.lib`, startup/fixed-ZP helpers (`crt0.s`,
  `zeropage.s`, `fmtvars.s`) and the whole `stdio.lib` image. Findings:
  cc65 C objects and cc65 runtime archive members bundle multiple routines;
  hand-written runtime `.s` modules have independent and coupled exports;
  `stdio.lib` is a 6-page 1,530 B whole-image bundle. Minimal probes show
  task-local unused routines are removable only at object/section granularity
  (instrumented `multi.c`, `bench_text` and task maps).
- [x] **Make static archive membership symbol-granular automatically.**
  Implemented in `cc65GordonOS` (target `gos`):
  - `ca65` (`src/ca65/pseudo.c`, `segment.c/.h`, `instr.c`) places each `.proc`
    routine (and its local data) in a qualified segment `BASE__routine`, with
    fallthrough protection (`SegFresh` tracks segment directives and
    terminating control transfers; fallthrough proc chains stay contiguous).
  - `ld65` (`src/ld65/gc.c/.h`, `segments.c/.h`, `config.c/.h`, `main.c`) runs
    reachability GC for the `gos` target: unqualified segments
    (startup/fixed/runtime data) are roots, `--gc-root symbol` adds explicit
    roots, references from fragments/export expressions mark target segments,
    and unreferenced qualified routine segments are deactivated before layout.
    Dynamic `BASE__routine` names inherit the base config descriptor.
  - `gos.lib` is rebuilt with per-routine segments; C functions in task
    objects, C runtime sources and `.proc` runtime helpers are dropped when
    uncalled.
  - GordonOS `tools/cc-build.py` retains the generic assembly splitter for
    multi-export hand-written modules and passes overlay entry/resident
    imports as `--gc-root` to task/overlay links.
  - Measured current C tasks: 105,547 -> **102,721 B** binaries, 85,325 ->
    **82,745 B** code, 6,370 -> **6,247** fixups, 344 -> **334** code pages;
    `sum` -1,148 B / 4 pages, `hex` -1,020 B / 3 pages, `cfp` -175 B /
    1 page, `grchess` -265 B, `grep`/`wc` -107 B each.
    Benchmarks cycle baseline shifts are small layout effects (bench_int
    +0.3%, csprdm1 +0.01%, cthread +1 cycle) and were refreshed deliberately.
  - Hand-written runtime modules were tightened too: `mathhelpers.s` /
    `fphelpers.s` entry stubs, `sprintf.s` four formatter wrappers and
    `thread.s` public helpers now use per-routine `.proc` scopes; shared
    internals stay in base CODE. `cfp` drops the unused math entry stubs
    (15 -> 14 pages). Fallthrough coupled entry-point aliases in cc65
    runtime (`pushax`/`push0`/`pusha0`, `incsp2`/`popax`, `addeqsp`), and
    the unqualified shared thread spawn core/entry tables in `thread.s`, are
    kept together where fallthrough/ABI coupling makes splitting unsafe.
- [x] **Decide the future of `stdio.lib` after Phase 5 scrutiny.** Decision:
  keep `stdio.lib` unchanged as the shared C runtime library (candidate 3).
  The local-runtime prototype was measured (task binaries +39.8 KB, code
  +34.1 KB, live pool sum -31 pages) and reverted because growing every
  `printf` task by ~1.4 KB outweighs the pool effect; splitting lib 14 is
  blocked by all 16 library ids and fixed kernel entries. No change to
  `stdio.lib` ABI. Facts:
  `stdio.lib` is lib id 14 (`LIB_STDIO`) and bundles six unrelated C runtime
  modules (`printf.s`, `puts.s`, `heap.s`, `charset.s`, `gossys.s`,
  `conv_common.s`) as eight `kCrt*` entries in a 2,024 B binary / 1,530 B code
  image (6 pool pages, 6 B headroom). Any reference loads all 6 pages; 28 of
  29 C tasks (all except `grchess`) currently declare `LIB_STDIO`. It is
  therefore effectively "the C runtime shared library", not a single hardware
  service. Evaluate these candidates with measurements and pick one:
  1. **Retire `stdio.lib`** and link the C runtime from symbol-granular
     `clib.lib` members (the generic model): every task pays only for used
     entries, no `LIB_STDIO` load/bit, but `printf` code is duplicated per
     task and task binaries/REU/load time grow. Measure pool/live pages, REU
     bytes and load time across probes, existing tasks and representative
     future-style programs.
  2. **Keep lib 14 as a printf-only shared library** if shared `printf` reuse
     still pays, and link the small helpers (`puts`, `heap`, `charset`,
     `gossys`, `conv_common`) statically through symbol-granular `clib.lib`.
     Check whether this requires new library ids or kernel stub/jump-table
     changes; keep call entries/ABI compatible or document an approved ABI
     change. Do not add per-task exceptions.
  3. **Keep `stdio.lib` unchanged** only if measured shared-reuse/pool savings
     beat candidates 1-2 and the 6-page load cost for small consumers is
     justified; record the measurements either way.
- [x] **Keep ABI and build contracts intact.** Public C APIs, fixed ZP layout,
  published kernel/library addresses/asserts, task headers, REU seeding,
  `LIB_*` bits and loaders remain consistent; `stdio.lib` unchanged; task
  headers/libmask unchanged; `grchess` remains 108 code pages / 115 live pages
  exact pool; refreshed baselines/REU/generated facts. Generic mechanisms use
  only `.proc` segment qualification, linkage references and `--gc-root`
  roots; no per-task rules.
- [x] Validate with the full fork suites, fuzz harness, GordonOS `verify-all`,
  focused py65 tests, minimal-program size probes and `measure-codegen.py`;
  refresh baselines, REU images, generated facts and docs; remove this plan
  when the round is complete.
  - Progress: `cc65GordonOS` `test/gos` passes (26 checks + fuzz); all focused
    C py65 tests pass (`c_charset`, `c_demos`, `c_float`, `c_fp`, `c_fsres`,
    `c_libmask`, `c_overlay`, `c_runtime`, `c_sprdem`, `c_task_load`,
    `c_thread`, `c_zp`, `grchess`), overlay roots verified, baselines and REU
    refreshed. Remaining before closing: hand-written coupled runtime modules,
    full fork suite/build CI validation, docs finalization and release.

**Done when:** the generic runtime/library slimming mechanism recovers all
realistic unreferenced C runtime code for future programs, the `stdio.lib`
decision is recorded with measurements and implemented or explicitly rejected,
and ABI/headers/REU/docs/baselines are validated with no pool-budget regression
for any task (existing or future).
