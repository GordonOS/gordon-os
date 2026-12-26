# C runtime/library slimming plan (generic)

Status: deferred until after C optimisation round 3 (Phases 1-4) is merged
and released. This plan has been scrutinised and refined once; implement the
decisions below only after further review/approval.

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

- [ ] **Audit the linked/unlinked reality generically** from linker maps and
  archive metadata: the task-local `clib.lib` build (`src/clib/*.s` and C
  runtime objects), `gos.lib`, startup/fixed-ZP helpers (`crt0.s`,
  `zeropage.s`, `fmtvars.s`) and the whole `stdio.lib` image. Quantify
  unreferenced code with minimal synthetic programs (empty `main`,
  `gos_sys` only, `malloc` only, `gos_to_screen` only, `puts` only,
  `printf` only, one math/string helper) and representative tasks.
- [ ] **Make static archive membership symbol-granular automatically.** Add a
  generic build/link step that splits multi-export runtime modules (both C
  sources and multi-export assembly files in `clib.lib`/`gos.lib`) into
  minimal archive members per exported function/entry, using
  generated/dependency-aware chunks, so ld65 drops uncalled functions for
  every future program. Keep shared internals and required ABI/fixed-ZP
  companions together; no task-specific rules. Extend `cc-build.py`/Makefile
  generation rather than hand-splitting only today's files.
- [ ] **Decide the future of `stdio.lib` after Phase 5 scrutiny.** Facts:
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
- [ ] **Keep ABI and build contracts intact.** Public C APIs, fixed ZP layout,
  published kernel/library addresses/asserts, task headers, REU seeding,
  `LIB_*` bits and loaders must remain consistent; all generated files and
  documentation must follow from the generic mechanism. Keep only measured
  byte/pool-page wins and verify no task—existing or future—exceeds its pool
  budget (including any task that fills the pool exactly).
- [ ] Validate with the full fork suites, fuzz harness, GordonOS `verify-all`,
  focused py65 tests, minimal-program size probes and `measure-codegen.py`;
  refresh baselines, REU images, generated facts and docs; remove this plan
  when the round is complete.

**Done when:** the generic runtime/library slimming mechanism recovers all
realistic unreferenced C runtime code for future programs, the `stdio.lib`
decision is recorded with measurements and implemented or explicitly rejected,
and ABI/headers/REU/docs/baselines are validated with no pool-budget regression
for any task (existing or future).
