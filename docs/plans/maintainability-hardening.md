# GordonOS maintainability and hardening plan

Goal: make the feature-complete OS easier to trust and maintain without removing
features, changing observable behaviour, changing the task/library/REU ABI, or changing
C program syntax and APIs. The kernel is feature complete: this plan is about making its
existing invariants easier to verify and keeping the system from becoming harder to
change.

Current pressure points from the post-Tier-3 review:

- the resident kernel has **273 bytes free across 34 pockets** (largest pocket 62 B);
- `stdio.lib` is **1,530 bytes on a 1,536-byte sixth page** (6 bytes of headroom);
- repeated facts (counts, addresses, sizes, limits) are written in many docs and
  build scripts;
- the complete verification suite is very strong, but most of it runs against a Python
  model of the kernel, while VICE/real-hardware coverage is nightly or manual;
- the build depends on several host tools whose versions can differ between machines.

## Non-negotiable constraints

- **No feature loss:** keep all tasks, commands, libraries, C demos, overlays, BASIC,
  Prolog, the REU filesystem, the shell, the sprite/graphics stack and the C toolchain.
- **No behaviour change:** a step may add checks, tests, generated documentation or
  refactored host tooling, but must not change task output, syscall results, screen
  behaviour, file formats, error codes or timing contracts.
- **No ABI change:** keep `TASK_ABI = 9`, `ver` = `v1.2pr` until a normal release bump,
  the task/library header format, the REU-FS layout, kernel jump-table entry numbers,
  library ids and library call-index order.
- **No C source/API change:** C tasks keep their includes, prototypes, calling
  conventions, `libMask` derivation and runtime semantics.
- **No new resident kernel bytes:** the kernel free-space baseline is a ratchet; do not
  spend the remaining 273 B on this work. Any accidental growth must be reverted or
  deliberately re-baselined in its own reviewed change.
- **Do not grow `stdio.lib` casually:** it has 6 bytes of page headroom. If a future
  feature genuinely needs another entry, decide between a deliberate seventh page or a
  separate lazy library in its own change, not as a side effect.
- **Every step is independently testable:** existing gates, all C tests and the full
  py65 suite must stay green after each step. Failure-path tests may uncover bugs; fix
  those minimally, with a regression test, and record any unavoidable size change against
  the baseline.

## Phase 0 - Baseline, measurement and budget ratchets

- [ ] **0.1 Create one machine-readable measurement report.**
  Add `tools/report-sizes.py` (stdlib Python) that derives, from the existing build
  sources and `tasks-out/`:
  - kernel free bytes, pocket count, largest pockets and pinned layout facts
    (reusing the same parser as `tools/verify-map.ps1`, or by adding a `-Json` output
    to that script rather than writing a second map parser);
  - per-library code size, pages, page headroom, fixups and entry count;
  - per-C-task binary size, code size/pages, fixups and live pool footprint (from
    `tools/check-pool-budget.ps1` or the same shared facts module);
  - toolchain versions and hashes (KickAssembler jar, cc65/ca65/ld65, Python, pwsh,
    py65).
  Print a human-readable delta table and optionally emit JSON for CI summaries. This
  becomes the single place size measurements are read, not copied into prose by hand.
  Verify it reproduces the known Tier 3 figures exactly.

- [ ] **0.2 Add a committed budget baseline and gate.**
  Add `tools/hardening-baseline.json` with the measured baseline (kernel free B and
  pockets, each library's pages/code/fixups/headroom, C task totals and fixups).
  Add `tools/check-budgets.py` that fails when:
  - kernel free bytes fall below the baseline, or a new pocket appears;
  - a library crosses a page boundary or its headroom falls below the baseline
    (keeping `stdio.lib`'s current 6-byte exception explicit until a deliberate split);
  - a C task grows unexpectedly beyond a configurable tolerance, or fixup totals jump;
  - `TASK_ABI`, library ids or call-index ordering changed without the baseline being
    updated.
  Updating the baseline is a deliberate, reviewed change. Run this gate in `gates.yml`
  and after local task builds. Do not make the gate block normal, explicitly measured
  optimisations; make it make accidental growth visible.

- [ ] **0.3 Add a single local verification entry point.**
  Add a small wrapper (`tools/verify-all.ps1` or extend the existing build tasks) that
  runs the same ordered checks as CI: source/doc gates, kernel + tasks + REU, layout
  and budget checks, C tests, full py65 suite (with `--shard` support), cycle ceilings and
  VICE quick smoke. It must not replace existing scripts; it only prevents contributors
  from omitting a gate. Keep all existing entry points working unchanged.

## Phase 1 - One source of truth for layout, facts and parsers

- [ ] **1.1 Extract shared kernel-facts parsing into Python.**
  Create `tools/gordon_facts.py` with tested parsers for the authoritative sources:
  `jumptable.inc`, `task-header.inc`, `main.asm` (`libEntryCount`, `libJumpLo/Hi`,
  library descriptor/name tables), `src/clib/gos.spec`, `src/clib/libc.spec` and
  `tools/tasks.json`. It must expose:
  - kernel entry names/addresses and alias relationships;
  - header constants, library ids/counts/call bases and call rows;
  - manifest entries and generated library/entry order.
  Add a stdlib `unittest` suite (run in `gates.yml`) that checks representative values
  and rejects malformed inputs. Then migrate `tools/gen-clib.py`, `tools/cc-build.py`,
  `tools/py65c.py` (and any new Python tool) to it one at a time, proving each migration
  is byte-for-byte compatible: `gen-clib.py -Check` must pass and `tasks-out` binaries
  must not change. Keep PowerShell scripts as consumers or add a small JSON bridge; do
  not rewrite working host scripts wholesale.

- [ ] **1.2 Centralize the fixed-address contract.**
  Inventory every fixed address shared across languages and files: jump-table entries,
  library stubs, task-header fields, published kernel data (`taskParent`, `kArg`, `kPtr`,
  `dataPtr`, frame state, `libJump` tables), fixed CRT zero page and gfx sprite scratch.
  Add `tools/check-layout-consistency.py` to scan explicit `$XXXX` literals and
  `HDR_*`/`LIB_*` constants in task/library sources, tests, tools and docs against
  `jumptable.inc`, `task-header.inc` and `build/main.sym` (or the kernel map); report
  stale copies and fail on contradictions. Where a kernel constant is currently copied
  into a task-facing `.inc`, document the task-facing copy as generated or add a gate
  that proves the two files agree. The `.assert`s in `main.asm` and the build remain the
  final authority for addresses; do not replace them with a new weak parser.

- [ ] **1.3 Generate or verify repeated facts in the docs.**
  Add `tools/gen-doc-facts.py` (with `-Check`) and mark generated blocks in the docs
  that repeat changing numbers: kernel free bytes/pockets, jump-table and library entry
  counts, library sizes/headroom, C task totals and the `LIB_CALLS` table. Start with
  the docs that actually drifted during Tier 2/3 (`memory-map.md`, `limitations.md`,
  `kernel-fragmentation.md`, `features.md`, `dynamic-libraries.md`, `c.md`,
  `c-reference.md`). Replace hand-written counts with generated blocks or with prose
  that does not restate the number; leave architectural explanation hand-written.
  Add `-Check` to `gates.yml` and `build-kernel.ps1`. Do not generate release history;
  `CHANGELOG.md` remains historical and checked by `check-version.py`.

- [ ] **1.4 Reduce document duplication only where it is safe.**
  Keep the existing high-value guides short of duplicate tables: prefer one authoritative
  table plus links, and remove repeated floating facts that no generator owns. Do not
  collapse distinct reference contracts (kernel clobbers, library entry semantics,
  hardware lifecycle rules) just to shorten docs. Run `check-links.py`,
  `verify-jumptable-docs.ps1`, `verify-inventory-docs.ps1` and `gen-call-inventory.ps1
  -Check` after every edit.

## Phase 2 - Reproducible toolchain and measurements

- [ ] **2.1 Pin and report the host toolchain.**
  Add `tools/check-toolchain.py` (or a mode of `report-sizes.py`) that prints and
  validates:
  - KickAssembler jar version/hash (the CI-pinned archive);
  - cc65/ca65/ld65 version (target: pinned V2.19; fail clearly on a different version
    when running release/measurement checks, warn in ordinary local builds);
  - Python, PowerShell, py65 versions;
  - required `none.lib` location.
  Call it at the start of `build-kernel.ps1`, `build-tasks.ps1` and CI jobs. Provide a
  documented `tools/bootstrap-toolchain.ps1` (or equivalent host-side script) that
  fetches the same pinned tools and checks their hashes for a fresh checkout, without
  changing the kernel or task build logic.

- [ ] **2.2 Make documented sizes toolchain-tagged.**
  Have `report-sizes.py` include the validated toolchain identifier. Do not hand-edit
  exact C binary sizes in prose unless they come from a generated report for the pinned
  toolchain. A local build with a non-pinned compiler must still work, but its report
  is labelled as non-canonical. This resolves the observed V2.18/V2.19 size-table drift
  without forcing every developer onto a container.

- [ ] **2.3 Prove reproducibility in CI.**
  In `build.yml`, run the build twice (or compare the build output to the checked-in
  REU/task artifacts only where appropriate) and print a checksum/size report. Keep the
  release workflow deterministic: the published `gordon-os.prg` and REU images must
  come from the pinned tools and the recorded task manifest. Do not compare raw bytes
  across different cc65 versions as a failure unless the version check says they are the
  same pinned version.

## Phase 3 - Failure-path and robustness tests (behaviour must stay unchanged)

- [ ] **3.1 Add a kernel fault-injection suite under `tests/py65/`.**
  Build deterministic scenarios against the real built kernel/loader, not only Python
  traps. Suggested tests (split into files if one becomes slow):
  - **Library failures:** missing `.lib`, truncated/corrupt header, wrong `TASK_ABI`,
    bad fixup table, bad entry count/table, pool exhaustion during load, lazy load from
    a task, failed load while another task holds a library, `kLibHold` sequencing.
    Assert error codes, no leaked pool pages/refcounts, jump entries restored to the
    cold stub, no corrupted task state and clean task exit/rollback.
  - **Eviction/restore stress:** tasks holding lazy/eager libraries, `kMalloc` blocks,
    overlays, thread children and `kLibHold`; force eviction and restore repeatedly;
    check stack/ZP/memory restoration, malloc shadows, screen/display ownership and
    pool bitmap accounting. Include the known fragmentation case; ensure failure is a
    clean error, never corruption.
  - **Malformed payloads:** task headers with wrong magic/flags/origin/size/name length/
    fixup count/offset/order/overflow; malformed overlay headers/stamps/entry tables;
    truncated or corrupt REU-FS directory entries and files; bad `kDynLoad` command
    buffers. Every path must return the documented error or refuse cleanly, with no
    out-of-bounds DMA/read and no hang.
  - **Interrupt/concurrency edges:** timer/preemption during REU DMA, scrolling, sprite
    commit, `kArg` staging, C runtime call sequences and library load; spawn/kill/sleep/
    yield races; task exit with live libraries, children and malloc blocks. Drive the
    real kernel IRQ path where feasible, not just a single-threaded trap.
  - **C runtime shared-library failures:** missing/corrupt `tasks-out/stdio.bin`, bad
    entry table/order, lazy-load failure on first `printf`/`puts`/`malloc`/`gos_sys`/
    converter call; verify `libLazy` preserves the C ABI state and returns through the
    documented failure path.

  Add each test to `tests/run_py65.py` (with a reasonable weight) so shards stay
  balanced. If a test finds a real bug, fix it minimally, add the regression case and
  record any size delta against the Phase 0 baseline.

- [ ] **3.2 Add host-side fuzz/property checks.**
  Add deterministic fuzz scripts for the file/header parsers used by `tools/` and tests:
  task header/fixup validator, overlay packer/reader, `reufs.py` directory parser,
  `check-task-headers.py`, and `cc-build.py` manifest parsing. Seed with valid fixtures
  and mutate lengths/counts/offsets/names; assert bounded time/memory and no uncaught
  exceptions. Run a small fixed-seed batch in `gates.yml` and a larger optional run
  from `workflow_dispatch` or nightly.

- [ ] **3.3 Add explicit ABI/entry-table invariant tests.**
  Add a py65 or host test that inspects every built library and generated task:
  manifest `entries` order equals body entry table, entry pointers are inside the body
  and relocated by fixups, no writable DATA/BSS exists in a library, every `libc.spec`
  binding points to its kernel stub/library entry, every C task's derived `libMask`
  matches its manifest imports, and every kernel `kCrt*` stub address/order matches
  `libjump` tables. This catches generated-file drift that a successful demo run might
  accidentally mask.

- [ ] **3.4 Preserve every feature while fixing findings.**
  Each bug fix must add a regression test and rerun the full suite, C demos, REU images,
  pool budget and cycle ceilings. Never remove a feature or weaken an error check to
  make a test pass; if a feature legitimately costs resident bytes, present that as a
  separate budget re-baseline.

## Phase 4 - VICE quick smoke and real-hardware confidence

- [ ] **4.1 Add a fast VICE smoke profile.**
  Create a short deterministic session (`tests/vice/smoke-quick.py` or a profile of the
  existing smoke driver plus a golden file) that boots a freshly built PRG/REU image,
  waits for the shell prompt, and checks a representative subset:
  - boot banner/version and shell prompt;
  - a filesystem operation (`dir` and one save/load or file listing);
  - one C `.com` demo (`hello a b`) and one C `.tsk` or overlay demo;
  - one graphics/sprite operation and one library-backed operation;
  - clean shutdown/reboot or exit back to the shell.
  Keep the full nightly `tests/vice/golden/smoke.txt` session unchanged. Add a separate
  CI job/workflow (`.github/workflows/vice-quick.yml`) triggered on `main` push and
  release tags, with `workflow_dispatch`; consider PR runs if its duration stays small.
  Use the same pinned toolchain and build scripts as `build.yml`; upload the screen log
  and build report on failure.

- [ ] **4.2 Document a real-hardware smoke checklist.**
  Add `docs/hardware-smoke.md` (or a section in `docs/development.md`) listing manual
  checks on a C64 Ultimate and, where available, VICE: boot banner/version, shell and
  filesystem, C `.com`/`.tsk`, overlay, BASIC, Prolog, sprite/multiplexer, SID pair,
  1351 mouse, REU-heavy tasks and warm boot. Record firmware/revision and known
  hardware-dependent caveats. Keep this distinct from emulator golden files.

- [ ] **4.3 Wire the smoke gates together.**
  Ensure `check-smoke-golden.py` checks the fast golden's `dir` facts too (or add an
  equivalent check for the quick session), and keep nightly full VICE smoke running.
  A failure in either must be visible in CI status and must not block unrelated pull
  requests unless it is the quick smoke's own job.

## Phase 5 - Consolidation, documentation hygiene and final verification

- [ ] **5.1 Consolidate duplicated host-tool logic opportunistically.**
  Replace remaining duplicate parsers of kernel headers/tables in Python tools with
  `tools/gordon_facts.py`; where a PowerShell script must stay, have it consume a small
  generated JSON view instead of reimplementing a different regex. Each consolidation
  must be output-identical (check generated files and task hashes) and covered by the
  Phase 1 unit tests. Do not build a new framework or rewrite the build pipeline.

- [ ] **5.2 Retire stale duplicated prose.**
  Once generated facts cover the changing numbers, remove repeated hand-maintained
  copies from current-state docs. Keep `CHANGELOG.md` as the only historical narrative;
  keep `docs/limitations.md` as the user-facing constraint summary (with generated
  figures where useful); keep design rationale and invariants where they belong. Run
  `tools/scan-history.py` as a reminder, not as a reason to remove useful present-tense
  explanation.

- [ ] **5.3 Final verification and acceptance.**
  Run from a clean checkout/toolchain:
  - `verify-map.ps1`, `build-kernel.ps1`, `build-tasks.ps1`, `build-reu.ps1`;
  - `check-reu-fs.ps1`, `check-reu-current.ps1`, `check-smoke-golden.py`,
    `check-pool-budget.ps1`, `check-task-headers.py`;
  - `check-budgets.py`, `gen-doc-facts.py -Check`, `gordon_facts` unit tests,
    `check-toolchain.py`, `check-layout-consistency.py`;
  - all source/doc gates (`gen-clib`, inventories, headers, links, version,
    jumptable docs, call args/declares, ASCII, scan-history);
  - all C tests and the complete three-shard `py65` suite (including new fault tests);
  - VICE quick smoke and the nightly full smoke;
  - `measure-cycles.py --max tools/cycle-ceilings.json`.

  Acceptance criteria: every existing feature and demo still works; `TASK_ABI` and
  binary/REU formats are unchanged; kernel resident bytes and `stdio.lib` size are at
  or below the Phase 0 baseline (unless an explicitly reviewed re-baseline is
  committed); CI is green on `main` and release tags; and a fresh checkout can
  reproduce the canonical build with the pinned tools.

## Suggested order and effort

1. **Phase 0** first: a measurement report and budget gate are small, low-risk, and
   prevent all later work from accidentally spending the final kernel/library
   headroom.
2. **Phase 1** next: one parser/facts source and generated doc blocks remove the
   largest day-to-day maintenance trap without touching OS behaviour.
3. **Phase 2** in parallel with Phase 1: toolchain pinning makes every subsequent size
   and test result trustworthy.
4. **Phase 3** after the facts/baseline exist: failure-path tests are where real bug
   fixes are likely to appear; keep each fix isolated.
5. **Phase 4** when CI time allows: quick VICE smoke adds the missing emulator/display
   dimension; the real-hardware checklist can be written before CI wiring.
6. **Phase 5** last: consolidate only after new parsers and tests have proved
   compatibility; retire this plan to `Documents/GordonOSPlans/` once all boxes are
   ticked and the final verification is green.
