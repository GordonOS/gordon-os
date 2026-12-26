# C runtime/library slimming plan (generic)

Status: deferred until after C optimisation round 3 (Phases 1-4) is merged
and released as the next toolchain/preview release. This plan will be
scrutinised and refined further before implementation; it is intentionally
not part of the round-3 implementation branch scope.

## Phase 5 — generic runtime/library slimming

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

**Done when:** the generic runtime/library slimming mechanism recovers all
realistic unreferenced runtime code for future programs or documents why a
piece must remain, with ABI/headers/REU/docs/baselines validated and no
`grchess` pool-margin regression.
