# GordonOS Feature Roadmap Plan

> A practical, phased plan for adding user-facing capabilities to a
> feature-complete GordonOS without expanding the resident kernel or breaking the
> 6502 ABI. It complements [future-improvements.md](../future-improvements.md),
> which keeps the larger architectural ideas and measurements.

## Goals and constraints

The kernel is complete and its fixed address space is nearly full. New work
should add capability at the task, library-call or content level first.

Non-negotiable for every phase:

- No loss of existing features, commands, libraries, demos, Prolog/BASIC
  behaviour or REU filesystem behaviour.
- No `TASK_ABI` bump, no binary/REU filesystem format change and no C API change
  unless a phase explicitly says it is an ABI project and gets a separate budget
  re-baseline.
- No resident kernel growth by default: keep the 273 B / 34-pocket free-space
  baseline and its largest 62 B run intact. Any unavoidable kernel change must
  be measured, reviewed and re-baselined.
- Keep library and task budgets inside `tools/check-budgets.py`; do not grow
  `stdio.lib` casually (6 B of page headroom). Use the 20 free library call
  indices or dispatcher entries before adding call rows, and remember only one
  library id (15) remains.
- Every change keeps `tools/verify-all.ps1`, the source/doc gates, C tests,
  non-Prolog `py65` tests, generated documentation, budgets, REU checks and
  cycle ceilings green. Add focused tests for each new capability.
- Code comments stay pure ASCII and describe the present rule, not its history.
- Hardware-specific changes are documented against
  [hardware-smoke.md](../hardware-smoke.md); a C64 Ultimate is optional for
  development and the checklist result is recorded when hardware is available.

## Current capacity snapshot

- Kernel free runs: **273 B across 34 pockets**; largest run **62 B** at
  `$1758-$1795`.
- Libraries: **15 ids in use of 16** (`MAX_LIBS`), **64 of 84** library call
  indices used (20 free), total library budget checked by `check-pool-budget`.
- C runtime: `stdio.lib` is **1,530 B / 6 pages**, 20 C tasks total **37,128 B**.
- Task pool: 115 pages; `basic` is the tightest shipped task at 105 pages
  (margin 10), `musedit` 107 pages (margin 8).
- Existing reusable infrastructure: `string.lib` (wildcard compare, hex, line
  editor), `fsread.lib`/`fswrite.lib`, `gfx.lib`, `screen.lib`, `sprite.lib`,
  `sprmult.lib`, `fp.lib`, `sid.lib`, `ipc.lib`, `joy.lib`, `mouse.lib`,
  `time.lib`, `overlay.lib`, kernel semaphores and threads.

## Phase 0 - Baseline and order of work

- [x] Confirm `main` release CI (`gates`, `gates-windows`, `build`,
  `vice-quick`) is green and regenerate `build/size-report.json` against
  `tools/hardening-baseline.json`.
- [x] Record the current REU image and task manifest as the starting point for
  each phase; run `check-reu-current.ps1` and `check-smoke-golden.py` after
  merging.
- [x] Keep `docs/plans/future-features.md` updated as steps land, and retire the
  plan only after all chosen phases are complete.

## Already covered by existing commands

These capabilities ship today and the roadmap must not duplicate them:

- `pool` — pool pages used/free, task/library/malloc rows and totals;
- `ps` — task slots, priorities and states; `ver`, `help`, `me`;
- `fsinfo`, `dir` (including wildcard filenames), `type` (streams a file to the
  screen), `attrib`, `copy`, `rename`, `del`, `format`, `compact`;
- `run`, `runbatch`, `kill`, `pause`, `resume`, `prio`, `view`, `exit`, `wait`;
- shell up/down history (`16` lines in the slot's REU workspace) and left-arrow
  completion, covered by `tests/vice/shell-history.py`;
- `ipc.lib` byte/block channels, `kIpcPost` blocking on a full ring and
  `kIpcPick` with `X+$40` waiting for a message; kernel semaphores and threads.

New work below fills concrete gaps rather than re-reporting these views.

## Phase 1 - Crash and consistency diagnostics (highest priority, low risk)

Add small `.com` diagnostics using the existing kernel-data aliases and
jump-table calls. Do not duplicate `pool`, `ps` or `fsinfo`; those remain the
normal user-facing reports. No resident kernel changes.

- [x] Add a `crash` command/view over the kernel crash record (`crashSlot`,
  `crashPcLo`, `crashPcHi`, task name when available) so a BRK leaves a readable
  report rather than unexplained bytes; it consumes the record so the shell's
  automatic report does not repeat it.
- [x] Add `poolchk.com` (the command was named `poolchk` to fit the 11-character
  REU filename cap): recompute used pages from the task, program-RAM, malloc and
  library tables and compare with `poolBitmap`; report mismatches and fragmented
  runs. This is an invariant/audit tool, not a replacement for `pool`'s normal
  listing.
- [ ] If a single `sysinfo` overview is still useful, implement it as a shell
  command that calls the existing reports/commands rather than re-reading the
  kernel tables; do not add another pool/task/FS reporter beside `pool`/`ps`/
  `fsinfo`.
- [x] Cover the new command(s) in `tests/py65/` with deterministic kernel state
  (empty, loaded libraries, swapped task, malloc block and mismatched bitmap
  fixture) and add manifest/REU entries.
- [x] Check each command stays inside its pool budget and does not push any
  existing task's margin below `check-pool-budget` thresholds; `poolchk` is
  4 pages (margin 111), `crash` 7 pages (margin 108).

**Acceptance:** `crash` and `poolchk` work from the shell, are covered by
py65 tests, report no false mismatches on a fresh boot, do not duplicate
`pool`/`ps`/`fsinfo`, and add zero resident kernel bytes.

## Phase 2 - Filesystem and text utilities

Add `.com` commands over `fsread.lib`/`fswrite.lib`, `string.lib` and the screen
calls. Prefer one small `.com` per tool so each has its own pool footprint and
can be omitted from constrained builds if needed.

Existing `type` streams a text file to the screen without pausing, and `dir`
already matches wildcard filenames; add only the missing capabilities below.

- [ ] Add paging to text viewing: either a paged mode/flag for `type` or
  `more.com` over the same streaming path, with a clear continue/quit prompt.
- [ ] `hex.com`: hex dump with address, bytes and ASCII columns; support a file
  name and optional range.
- [ ] `grep.com`: search text-file contents using the existing string routines;
  report name, match line or "not found" clearly. Do not add a filename-only
  `find` command beside `dir`.
- [ ] `wc.com` and/or `sum.com`: count lines/bytes and compute a simple checksum
  for a file. Keep the checksum algorithm documented and deterministic.
- [ ] Add paged `help` topics or a `manual.com` viewer backed by text files in
  the REU filesystem; add the text files through `build-reu.ps1`.
- [ ] Optional: `calc.tsk` - a full-screen calculator task with its own surface
  and keyboard UI over `fp.lib` (a `.tsk`, not a `.com`; BASIC already
  evaluates expressions, so this is convenience rather than a capability gap).
- [ ] For every utility: add manifest entry, REU seeding, output/edge-case
  tests, pool-budget check and a VICE quick-smoke step where deterministic.

**Acceptance:** each utility adds a capability not already provided by `type`,
`dir` or BASIC, reports missing files and bad arguments cleanly, survives a
pool with other tasks loaded, and has no resident kernel changes.

## Phase 3 - Shell quality-of-life improvements

Keep work inside the shell task and its message/data files; do not add kernel
calls unless a specific gap cannot be solved in the shell. Up/down command
history (16 lines in this slot's REU workspace) and left-arrow completion
already ship and are covered by `tests/vice/shell-history.py`; extend them only
where a concrete gap remains.

- [ ] Add shell aliases or variables with a small on-machine configuration file
  in the REU filesystem; keep `boot.bat` compatible.
- [ ] Extend `runbatch` scripting with useful deterministic constructs
  (arguments, conditions, waits or subroutines) while preserving existing batch
  files and `boot.bat`.
- [ ] Improve argument/wildcard handling for commands where the shell currently
  leaves ambiguity; keep quoting and screen-code semantics documented.
- [ ] Test every shell change through the scripted VICE shell sessions and add
  py65 shell-path tests where the shell exposes deterministic routines.

**Acceptance:** existing shell scripts and `boot.bat` behave unchanged; new
features are documented in `docs/quick-start.md`/`docs/features.md` and covered
by VICE goldens or focused tests.

## Phase 4 - IPC and synchronization services

Build on existing `ipc.lib`, its blocking post / `X+$40` waiting pick, the
kernel semaphores (`SYS_SEMWAIT`/`SYS_SEMSIGNAL`) and threads rather than adding
duplicate primitives.

- [ ] Provide a small mailbox/message-service task or protocol around the four
  byte and four block channels with request/reply conventions and documented
  channel ownership.
- [ ] Add task-side ownership and cleanup conventions for a pair that claims a
  channel, including what happens when the producer or consumer dies. Leave a
  library-resident semaphore or scheduler-visible `SYS_RECV` as a separate
  future-improvements decision because it needs kernel bytes.
- [ ] Add mutex/event usage examples and tests for producer-consumer pairs using
  the existing blocking post and wait-pick paths, including killed
  consumer/owner cleanup and channel full/empty paths.
- [ ] If a helper needs a new library call, use the 20 free call indices or a
  dispatcher entry such as `kFpCall`; do not grow existing libraries beyond
  their pool-page margins and do not change the 16-bit `libMask` contract.

**Acceptance:** examples and tests show no lost wakeups or leaked semaphore
counts, channel ownership conventions are documented, pool usage stays inside
budget and library call-index capacity remains within 84.

## Phase 5 - Last shared-library id (only if reuse is demonstrated)

Library id 15 is the only free id in the 16-bit `libMask` model. Add a library
only when at least two shipped tasks need the same non-trivial code and a
resident/task-local copy would be worse.

- [ ] Choose a bounded reusable capability: compression/decompression,
  checksum/hash, text wrapping/formatting or a small numeric helper set.
- [ ] Design a small entry set using existing free call indices and a dispatcher
  entry if more than a few operations are needed.
- [ ] Add the library source, manifest entry, REU seed, pool budget, ABI
  invariants test, loader-failure coverage and C bindings if C-callable.
- [ ] Keep total libraries at 16 and do not alter `LIB_CALLS`/pinned table
  addresses. Re-measure pool impact on `basic`, `musedit`, `prolog` and `shell`.

**Acceptance:** two or more real consumers use it, `check-budgets.py` and
`abi_invariants.py` pass, and no existing task loses required pool margin.

## Phase 6 - Larger architectural projects (separate ABI/format work)

Treat these as standalone projects with explicit design notes and budgets; do
not mix them into the incremental phases above.

- [ ] **REU filesystem directories**: nested paths, path walker and consumer
  updates across shell tasks, host tools and tests. Requires filesystem format
  and tooling work.
- [ ] **IEC/disk filesystem and devices**: real 1541 compatibility and
  blocking-I/O semantics; may require pausing multitasking around serial-bus
  operations.
- [ ] **Signals, blocking I/O and device drivers**: task notifications and
  interrupt-driven wakeups above the current scheduler/IPC layer.
- [ ] **ABI v10 / 24-bit library masks (24 libraries)**: widen header/slot masks,
  `kLibHold`, loader loops and table layout; full task/REU rebuild and budget
  re-baseline. Only pursue when >16 distinct libraries are genuinely needed.

## Phase 7 - Content, demos, BASIC/Prolog and assets

Low-risk additions that do not touch the OS kernel:

- [ ] Add games/graphics/sprite-multiplexer demos and SID pair samples.
- [ ] Add BASIC sample programs and Prolog sample programs/libraries; keep
  existing `tests/prolog` corpora and expected output green.
- [ ] Add sprite sheets, pictures, fonts, music and animation assets through
  `build-reu.ps1`; update `check-smoke-golden` and VICE goldens deliberately.
- [ ] Add C demos only when they exercise a new library or API clearly; keep C
  runtime size and `stdio.lib` budgets ratcheted.

## Recommended order and effort

1. **Phase 1 diagnostics** - small, high user value, no kernel risk.
2. **Phase 2 filesystem/text utilities** - practical additions on existing
   libraries; each tool is independently testable.
3. **Phase 3 shell quality of life** - add the remaining gaps (aliases/variables,
   runbatch constructs, argument/wildcard handling); history and completion
   already ship. Moderate test work in VICE.
4. **Phase 4 IPC/synchronization services** - useful for multi-task programs;
   requires careful cleanup tests.
5. **Phase 5 last library id** - only after a concrete reuse case exists.
6. **Phase 7 content/demos** - safe parallel work when capacity allows.
7. **Phase 6 architectural projects** - deliberate future decisions, never
   opportunistic additions.

## Verification checklist for every phase

- [ ] `tools/verify-all.ps1` passes, including source/doc gates, builds, REU
  checks, size report, budget ratchet, generated doc facts and cycle ceilings.
- [ ] New tests pass in `tests/py65` and all C tests stay green.
- [ ] VICE quick smoke passes; full smoke/goldens are updated only deliberately.
- [ ] `tools/gen-doc-facts.py -Check` and `tools/gen-file-tree.py -Check` pass.
- [ ] `tools/check-budgets.py` shows no unreviewed size/layout/ABI regression.
- [ ] Documentation describes only current state; no historical narration in
  code comments or docs.
