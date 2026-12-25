# cc65 Fork, Strip and GordonOS Custom Target - Implementation Plan

Status: first-target base, Step 10 (direct GOS output format, overlays and
legacy removal), Step 11 (owned `gos.lib` and runtime pruning/tuning), Step 12
(broad codegen measurement foundation), Step 13 whole-program dead-static-data
mode, Step 14 reduced-fastcall-stack mode and Step 17 native C float/double
(with `<math.h>`, task-local `%f`, `cfp` migration and removal of the old
`gos_float` API) are complete, and Step 15 (`--gos-peephole`) and Step 16
(page-aware measurement, default optimizer integration and release) are
implemented on fork `main` `a2e4da4bf` / release `v2.19-gos8` and enabled for
all 29 C `tasks.json` entries (`whole-program`, `gos-stack-opt`,
`gos-peephole`). Cross-unit inlining/LTO IR/interprocedural constant
propagation and full stackless/tail-call ABI work are deferred until needed.
The latest prebuilt toolchain release is `v2.19-gos8` (Linux x64, Windows x64
and macOS x64; macOS arm64 pending/cancelled fallback). Setup, strip (Section 4),
`gos` target config
(Section 5.2), `cc-build.py` switch (Section 6.3), runtime/ABI checks
(Section 6.2), GordonOS wiring/pins/CI/docs (Section 7) and validation
(Section 8) are done, with focused C py65 tests and verify-all (non-py65/VICE)
passing; VICE and the full non-C py65 suite were not run. Step 10 now emits
tasks, C libraries and their headers directly from `ld65 -t gos`; all 29 C
manifest entries are byte-identical to the three-link oracle and all focused
C py65 tests pass. GordonOS branch `cc65-fork` stays local until a releasable
step is ready for a PR; fork work is on pushed branch `strip-toolchain` (fork
`main` still has only the notices). Fork repo is `GordonOS/cc65GordonOS`,
cloned at `/home/gordon/gordonOS/cc65GordonOS`.

Checklist convention: tick an item only after it is implemented and tested.

## Current handoff (brand-new session starting point)

**As of 2026-12-25.** Read this section first, then the detailed steps below.

### Repositories and current branches

- **GordonOS:** `/home/gordon/gordonOS/gordon-os`, GitHub `GordonOS/gordon-os`
  - `main` is clean at `d01b527` (preview release draft); PR #33 (branch
    `cc65-fork`) was merged at `4aafc7f` and then the preview release commit
    `d01b527` was pushed to `main`. The older local/remote `cc65-fork` branch
    remains at `2afcb28` (pushed; already merged).
  - Step 15/16 work was merged through PR #34 at `446cda6`; all 29 C
    `tools/tasks.json` entries use `whole-program`, `gos-stack-opt` and
    `gos-peephole`; pins, workflows, baselines, doc facts, REU images and docs
    are updated for `v2.19-gos8`; `docs/cc65-optimizations.md` was added.
  - Preview release 26 is published as tag/GitHub release `v1.2-preview-24`
    on `446cda6`.
  - Current work: branch `thread-helpers` (off `446cda6`) implements Section
    18 option 1 thread/semaphore helpers (`src/clib/thread.s`,
    `src/clib/sem.s`, `<gos.h>`, `tools/py65c.py`, `cthread` +
    `tests/py65/c_thread.py`); implemented and tested (not yet committed).
  - Local binaries-repo clone: `/home/gordon/gordonOS/gordon-os-binaries`,
    published at `1ad8eac` (`GordonOS v1.2-preview-24 (preview release 26)`).
- **cc65 fork:** `/home/gordon/gordonOS/cc65GordonOS`, GitHub
    `GordonOS/cc65GordonOS`
  - `main` is clean at `a2e4da4bf4259495a248d488cdeb5e41b5eab593` (merge of
    PR #2 from `step15-peephole`, tagged `v2.19-gos8`); `lib/gos.lib` has 402
    members (861,678 B). Steps 15/16 added `src/cc65/coptgos.c/.h`, helper
    result tracking in `codeent.c`/`codeinfo.c`, late cleanup/local-helper/
    pointer-store/frame passes and option wiring in `codeopt.c`/`global.c`/
    `main.c`, extended `OptGosStackReload` in `coptmisc.c`, strength reduction
    and modulo folding in `codegen.c`, whole-program standard-helper inlining
    in `stdfunc.c`, `libsrc/runtime/zero2sp.s`/`inceqsp.s`, and the expanded
    `test/gos/check-peephole.py` (18 checks including sim65 runtime tests).
  - Releases/labels are built from `main` tags `v2.19-gos*` via
    `.github/workflows/release.yml`.

### Releases and pins

- **cc65 fork release:** `v2.19-gos8` points at merged `main`
  (`a2e4da4bf`); binaries report `V2.19 - Git d8260a3a6` from `VERSION`.
  - Source archive SHA-256 `99e491e2069300ae24b46a75e8c842817172c785790826e8dc889d2ef17556a8`
  - Linux x64 `cc65GordonOS-v2.19-gos8-linux-x64.tar.gz`:
    `53abf92de5a9beae32319c71d1ec7cc047bc4339ebe8d915f846b0123b7c082a`
  - Windows x64 `cc65GordonOS-v2.19-gos8-windows-x64.zip`:
    `733275f339a7d36c7ba8c24f5e22036371a8d68b96ac971dfb1d26e734518d57`
  - macOS x64 `cc65GordonOS-v2.19-gos8-macos-x64.tar.gz`:
    `4c9747f3246d15ed08e09b233b4833684f5af831d4f61d1a6c9e135af153493e`
  - macOS arm64 job (`macos-15`) remains pending/cancelled with an empty hash
    in `tools/cc65-binaries.json`, so macOS arm64 bootstrap falls back to
    `-FromSource`.
- **GordonOS preview release:** `v1.2-preview-24` (preview release 26) at
  `446cda6`, pushed along with tag; GitHub release created and marked Latest.
- **Binaries repo:** `besimatalay/gordon-os-binaries` commit `1ad8eac`;
  `publish-binaries.ps1` was run from `main` and pushes the PRG, both REU
  images, docs and host tools.

### What is implemented (Steps 10-14 and 17 are complete)

- Fork stripped to the GordonOS toolchain; `gos` target, `cfg/gos.cfg`,
  owned `libsrc/gos`/`lib/gos.lib` (400 members, 859,303 B).
- Direct `ld65 -t gos` GOS output (`BINFMT_GOS`) for tasks, C libraries and C
  overlays; legacy three-link/map-packing derivation removed.
- Per-task `ccOpt` in `tools/tasks.json` selects `whole-program`,
  `gos-stack-opt` and `gos-peephole` (all 29 C manifest entries).
- Native C `float`/`double` over `fp.lib` 4-byte EhBASIC values with
  `fphelpers.s`, `mathhelpers.s`/`math.c`, `<math.h>`, task-local opt-in `%f`
  (`"float-printf"` in `ccOpt`, using `fp_ftoa.c`), `cfp` migrated to native
  float + `%f`, and public `gos_float`/`gos_fp_*` API (`src/clib/fp.s`,
  `fpstr.s`) removed.
- Broad measurement foundation: `tools/measure-codegen.py`,
  `tools/codegen-baseline.json`, `tests/bench/`; hardening baseline and docs
  facts refreshed. Current totals: **28 C tasks, 70,989 B binary / 56,363 B
  code / 3,701 fixups** (231 code pages, 4 fewer live pool pages); `stdio.lib`
  1,530 B / 6 pages / 118 fixups; `cfp` 4,553 B / 15 code pages / 30 live
  pages. `measure-codegen` does not cycle-benchmark `cfp` because its default
  py65c traps do not load `fp.lib`.
- Tests: `tests/py65/c_float.py` + `c_float_probe.c` + `c_float_min_probe.c`,
  updated `c_fp.py`, `c_runtime.py`/probe, and fixed stale
  `restore_stress.py` `ctsk` page expectation (now 3 pages, 757 code bytes).

### Useful commands and caveats

- Fork host rebuild: `cd /home/gordon/gordonOS/cc65GordonOS && make -j8 bin lib`
  (tools in `bin/`; `lib/gos.lib` built from `libsrc/gos`).
- C task build: `cd /home/gordon/gordonOS/gordon-os && python tools/cc-build.py --cc65 /home/gordon/gordonOS/cc65GordonOS/bin`
  (or `pwsh tools/build-tasks.ps1`; add `--cc65` only for ad-hoc runs).
- Fast checks: `python tools/cc-build.py --selftest`,
  `python tools/measure-codegen.py --sizes-only --no-build`,
  `python tools/gen-doc-facts.py -Check`, `python tools/check-budgets.py`,
  `python tools/check-ascii.py`, `python tools/check-links.py`,
  `python tools/gen-file-tree.py -Check`, `python tools/check-version.py`.
- Full validation: `pwsh -NoProfile -File tools/verify-all.ps1` is slow because
  the Prolog py65 suite is heavy (`prolog_dbfile.py` ~9 min,
  `prolog_dungeon.py` ~7 min, `prolog_bench.py` ~3 min; use
  `tests/run_py65.py --shard I/N` if needed). `pwsh -NoProfile -File
  tools/verify-all.ps1 -SkipPy65` runs all source/build/REU/cycle/VICE-quick
  gates in a few minutes and is green. VICE quick smoke is included unless
  `-SkipVice`; lingering `x64sc` processes should be killed before reruns.
- If the fork commit advances: bump/tag `v2.19-gos*` on fork `main`, wait for
  release assets, update `tools/cc65-binaries.json` hashes/source commit/asset
  names, CI source/cache pins, docs and `tools/check-toolchain.py` /
  `report-sizes.py` labels; then re-run checks. Main is protected: land
  GordonOS changes through a PR branch (e.g. `cc65-fork`).

### Recommended next work

1. **Step 16 is implemented** (see Step 16 results below): page-aware layout
   measurement concluded segment reordering/alignment cannot reduce code pages
   (all segments align=1 and contiguous, including zero-filled BSS); local
   helper/pointer-store peepholes and the already-released `--gos-peephole`
   passes crossed four page boundaries (`csprm` 8->7, `alias` 18->17, `cfs`
   14->13, `setpath` 26->25; 4 live pool pages saved). `v2.19-gos8` is released
   and `tasks.json` enables `gos-peephole` for all 29 C entries; baselines,
   docs facts, REU images and pins are refreshed. Remaining: run the full
   validation matrix and commit the GordonOS branch (unpushed).
2. **Deferred optimizer work:** cross-unit inlining/LTO IR, interprocedural
   constant propagation/cross-unit string pooling (Section 13), tail-call/
   argument convention improvements (Section 14).
3. **Native float follow-ups (optional):** `long`/`unsigned long` conversions
   are currently compile-time diagnostics; `%f` truncates and clamps to 32767
   (precision capped 20, no `%e`/`%g`); evaluate task-local printf/helper
   inlining cost (`cfp` pays ~6 extra code pages); publish a macOS arm64
   release archive when the GitHub runner completes.

## 0. Suggested execution order

1. **Compatibility probe (Section 6.1):** build the unmodified fork and run
   `cc-build.py` against representative C tasks; record every failure.
2. **Strip the fork (Sections 4.1-4.3):** prune tools, targets, configs,
   headers and docs; build only `gos.lib`; re-run the probe to separate
   strip-induced changes from master-induced ones.
3. **Custom `gos` target base (Sections 5.1-5.3):** register `TGT_GOS`,
   `__GOS__`, `cfg/gos.cfg` and `lib/gos.lib`.
4. **Integrate and fix compatibility (Sections 6.2-6.3):** runtime/ABI fixes
   and `cc-build.py` target/library switch.
5. **GordonOS wiring, pins, CI and docs (Section 7).**
6. **Regenerate derived outputs and run full validation (Section 8).**
7. **Check acceptance criteria (Section 9).**

## 1. Goal and decisions

Build a GordonOS-owned cc65 fork whose primary goal is faster and smaller C
tasks, starting with a stripped toolchain and a first-class `gos` target.

Decisions taken:

- **Separate fork repo, not vendored.** `GordonOS/cc65GordonOS` is a GitHub fork of
  `cc65/cc65`. The GordonOS repo consumes only the built binaries
  (`bin/`, `lib/`, `cfg/`, `include/`, `asminc/`); no cc65 source is copied into
  `gordon-os`.
- **Start from upstream `master`, not V2.19.** Fork point is upstream commit
  `568b49d4794efd9e65b376452a2ea2883dde4363` (2026-12-18), about 3,988 commits
  ahead of the V2.19 tag (2020). This keeps upstream bug fixes and `c_sp`
  support for free before diverging.
- **Diverge freely.** Staying mergeable with upstream is not a goal. Upstream
  `master` remains available through the `upstream` remote for reference; work
  goes on the fork's `main` branch (the default branch).
- **First target is the base, not optimisation yet:** stripped fork, custom
  `gos` target (config + library), latest forked cc65 building and passing the
  full GordonOS C toolchain. Optimiser work follows in later targets.
- **Licence.** cc65 is zlib-licensed: keep `LICENSE`, preserve notices, mark
  the fork and modified sources as modified, and keep the GordonOS `NOTICE` /
  docs attribution truthful.

Non-goals for this first target (explicitly deferred):

- New compiler optimiser passes, whole-program/LTO work, ABI/calling-convention
  changes, and shrinking `CRT_ZP` or widening the ZP window.
- A direct ld65 GordonOS binary output format (`BINFMT_GOS`, header + fixup
  table from relocation records). The base keeps the proven three-link fixup
  derivation; direct output is the next target after this base works.
- Replacing `none.lib` contents with a GordonOS-written helper library. The
  base's `gos.lib` mirrors `none.lib`; pruning/replacing it comes later.

## 2. Branch and workspace layout

- GordonOS branch: `cc65-fork` off `main`. Keep changes scoped to the
  toolchain path (`tools/cc-build.py`, `tools/check-toolchain.py`,
  `tools/report-sizes.py`, `tools/bootstrap-toolchain.ps1`, workflows,
  docs, tests/goldens, generated facts). Do not touch kernel/task behaviour
  unless a C-runtime compatibility fix needs it.
- Fork repo: `https://github.com/GordonOS/cc65GordonOS`, local clone
  `/home/gordon/gordonOS/cc65GordonOS` (already cloned, `origin` = fork,
  `upstream` = `cc65/cc65`). Work branch: `main`.
- VS Code: user adds both `/home/gordon/gordonOS/gordon-os` and
  `/home/gordon/gordonOS/cc65GordonOS` to the workspace; no workspace file is committed.
- Push policy: keep `cc65-fork` local. Do not push it until a releasable step
  is ready to open a PR. Intermediate work stays committed locally.
- Keep-current policy: fetch `origin` and keep `cc65-fork` rebased on the
  latest `main` while it is local. Prefer regenerating build-derived
  files/goldens/REU images after a rebase instead of merging binary conflicts.
- Do not commit cc65 binaries into `gordon-os`. Local builds point
  `CC65_DIR` / `vs64.cc65InstallDir` at the fork's build tree; CI builds the
  fork from its pinned commit into `.tools/cc65`.

Checklist:

- [x] `GordonOS/cc65GordonOS` forked from `cc65/cc65` at `568b49d47`
- [x] Fork cloned at `/home/gordon/gordonOS/cc65GordonOS` with `origin` and `upstream` remotes
- [x] GordonOS branch `cc65-fork` created off `main`
- [x] Fork branch renamed to `main` and set as the fork's default branch
- [x] Fork GitHub branches pruned to `main` only
- [x] Fork `README.md` fork notice and `NOTICE` committed and pushed (`7f4ff9c6c`)
- [x] Both repos added to the VS Code workspace
- [x] Plan file created at `docs/plans/cc65-fork-plan.md` and committed (`b19f028`)
- [x] `cc65-fork` based on current `main` (`18a461c`) at plan commit time
- [x] Confirm the working tree stays clean and changes stay scoped on `cc65-fork` through the first target (historical; merged in PR #33)
- [x] Keep `cc65-fork` rebased on the latest `main` while local; regenerate derived outputs after rebasing (historical; superseded by PR #33 merge)
- [x] Do not push `cc65-fork` until a releasable step is ready to open a PR (satisfied when PR #33 was opened)

## 3. Baseline research

### 3.1 Current GordonOS cc65 integration

- `tools/cc-build.py` compiles every `"lang": "c"` manifest entry with
  `cl65 -t none -c` and `CC_OPT = -O -Oi -Os -Or --register-space 16`.
- It generates an ld65 config per link, links three times at
  `origin + 256`, `+$100`, `+$200`, trims bodies from the map, and diffs the
  images to derive the high-byte fixup table (`derive_fixups`).
- `libMask` comes from the ld65 map's `Imports list` plus `src/clib/libc.spec`
  aliases via `referenced_libs()`.
- Runtime sources live in `src/clib/` and replace most of cc65's runtime:
  `crt0.s`, `start.s`, `zeropage.s` (`CRT_ZP`), `printf.s`, `puts.s`,
  `sprintf.s`, `heap.s`, `atoi.s`, `read.s`/`write.s`, `args.s`, `thread.s`,
  `fp.s`, `fpstr.s`, `shims.s` (split per export), `conv.s`, `fsres.s`,
  `errno.c`, `waitkey.s`, `charset.s`, `gossys.s`, `conv_common.s`.
- Fixed ZP layout is 67 bytes: `zeropage.s` (36 B, including 16-byte `regbank`,
  exporting both `sp` and `c_sp`) + `fmtvars.s` (31 B). It is allocated by
  `fixed_zp_layout()` from `crtZpReserved` and library `zpReserved`; task
  private `ZEROPAGE` uses the lowest free run of `zpBase`/`zpLen` (usually
  `$02/$50`).
- `cc-build.py` links `clib.lib` and cc65's `none.lib` twice each
  (`clib, none, clib, none`) because ld65 scans archives once and the runtime
  and `none.lib` import from each other.
- It builds C libraries (`kind: "lib"`, with generated entry table) and C
  overlays (`overlays`, entry at window start, three-link fixups, stamp).
- Toolchain discovery: `CC65_DIR` / `CC65_BIN` / `.vscode/settings.json`
  `vs64.cc65InstallDir`; `none.lib` is looked for beside `bin` or in
  `<cc65>/lib` (`pathlib.Path(cc65).parent / "lib" / "none.lib"`).
- Pins and tooling:
  - `tools/report-sizes.py`: `PINNED_CC65_VERSION = "V2.19"`,
    `PINNED_CC65_REPORTS = ("V2.19", "V2.18 - Git")` (V2.19's own version
    string still says V2.18).
  - `tools/check-toolchain.py` uses those pins and warns (or fails with
    `--strict`) on mismatch.
  - `tools/bootstrap-toolchain.ps1` downloads upstream `V2.19.tar.gz` with a
    pinned sha256 and runs `make bin lib`.
  - `.github/workflows/{build,vice,vice-quick}.yml` build the same tarball
    into `.tools/cc65`; `gates.yml` checks the toolchain strictly.
  - Local `/home/gordon/tools/cc65` is a shim over Ubuntu's 2.18/2.19 package;
    it reports `V2.18 - Ubuntu 2.19-2build1` and currently gets a pin warning.
- Current C footprint to watch when codegen changes: 28 C tasks total 71,965 B
  (57,079 B code, 3,831 fixups), `stdio.lib` 1,530 B / 6 pages (6 B page
  headroom), task pool 115 pages with `musedit`/`basic` at 107-page margins.
- Generated/ratcheted artifacts that codegen changes will move: task binaries,
  `tasks-out/*.lbl`, tracked `reu/*.bin`, size report/budgets, generated doc
  facts (`c.md`, `future-improvements.md`, README counts), smoke goldens,
  py65 test expectations, cycle ceilings and `tools/check-pool-budget.ps1` rows.

### 3.2 Upstream cc65 master (at `568b49d47`)

Tree: `src/` (tools + `common`), `libsrc/` (per-target runtime sources +
shared `common`/`runtime`/helpers), `cfg/`, `include/`, `asminc/`, `doc/`,
`test/`, `targettest/`, `samples/`, `util/`.

- Tools built by `make bin`: `ar65 ca65 cc65 chrcvt65 cl65 co65 da65 grc65
  ld65 od65 sim65 sp65`. `make lib` builds every target in `libsrc/Makefile`
  (`TARGETS` list, ~30 targets) and copies/include/cfg output dirs.
- Generic target is `none`: `cfg/none.cfg`, `libsrc/none/` (`crt0.s`,
  `ctype.s`) plus `libsrc/common`, `runtime`, etc. -> `lib/none.lib`.
  `cfg/none.cfg` has `ZP`/`MAIN` memory areas, the standard segments
  (`ZEROPAGE STARTUP LOWCODE ONCE CODE RODATA DATA BSS`), and CONDES
  constructor/destructor/interruptor features (master added interruptor).
- Target registration:
  - `src/common/target.h`: `target_t` enum (`TGT_NONE`, ... `TGT_COUNT`).
  - `src/common/target.c`: `TargetMap[]` name -> id (must stay alphabetically
    sorted for `bsearch`), `PropertyTable[TGT_COUNT]` (name, default CPU,
    binary format, charset map; index must match enum).
  - `src/cc65/main.c` and `src/ca65/main.c` `SetSys()`: target-specific
    predefined macros/symbols (`__C64__`, etc.).
  - `src/cl65/main.c`: `-t` target passes to cc65/ca65/ld65; default target
    is `c64`; target library is `<target>.lib`, added to ld65 unless
    `--no-target-lib`.
  - `src/ld65/main.c` `OptTarget()`: loads `<target>.cfg` from config search
    path (`--cfg-path`, `LD65_CFG`, `CC65_HOME/cfg`, bin-relative `cfg/`);
    `DefaultBinFmt` comes from target properties.
  - `libsrc/Makefile`: `TARGETS` list; per-target `SRCDIR = $(TARGET)` (with
    special cases like `apple2enh -> apple2`), output `lib/<TARGET>.lib`;
    `make bin lib` builds all targets, so pruning `TARGETS`/`src/PROGS` is the
    main build-time win.
- Runtime differences from V2.19 relevant here:
  - C stack pointer symbol is `c_sp` in runtime/compiler; `sp` remains a
    compatibility alias in `asminc/zeropage.inc` with a warning. GordonOS's
    `src/clib/zeropage.s` already exports both `sp` and `c_sp` at the same
    address.
  - `libsrc/runtime/zeropage.s` is in `.zeropage` / `ZEROPAGE`, 26 B base
    (`c_sp, sreg, regsave, ptr1..4, tmp1..4`) + 6 B default `regbank`;
    GordonOS supplies its own 36 B `CRT_ZP` layout (16 B regbank) and does not
    link cc65's `zeropage.o`.
  - `libsrc/none/crt0.s` is replaced by GordonOS `src/clib/crt0.s`;
    `initmainargs`, `_exit`, `__STARTUP__` symbols are supplied by GordonOS.
  - ld65 output formats are `BINFMT_*` in `src/common/target.h` /
    `src/common/target.c` / `src/ld65/binfmt.c`; config files select them with
    `%O: format = ...;` parsed in `src/ld65/config.c`; `o65.c` and `xex.c` are
    the existing custom-format precedents.
  - ld65 `-D sym=val` defines linker symbols usable from config expressions;
    this may let a static `cfg/gos.cfg` replace per-task generated configs.

### 3.3 Licence obligations (cc65 zlib)

Keep the upstream `LICENSE` file intact; mark altered source versions as
altered (fork README + per-file notes where practical); do not remove or alter
notices; do not present the fork as upstream cc65. Update GordonOS
`NOTICE`/docs to name the fork and source repository.

## 4. Fork strip plan

### 4.1 Keep

- Tools: `src/cc65`, `src/ca65`, `src/ld65`, `src/ar65`, `src/cl65`,
  `src/common`, and their Makefiles. Optionally `src/sim65` only if the
  compiler regression tests stay (see below).
- Runtime sources for the one target: `libsrc/none` (or new `libsrc/gos`
  mapped to the same sources), `libsrc/common`, `libsrc/runtime`, and the
  other shared source dirs the `gos.lib` build needs. Initially `gos.lib`
  mirrors `none.lib` exactly to avoid changing linked helper/standard-library
  behaviour.
- `cfg/gos.cfg` (new), and `cfg/none.cfg` only while transitioning.
- `include/` standard C headers required by `gos.lib`; `asminc/` headers used
  by runtime/`clib` (especially `zeropage.inc`).
- `doc/` core tool documents only if useful locally (cc65, ca65, ld65, cl65,
  ar65, library, customizing, coding); drop other target documents or point
  README at cc65.github.io.
- `test/` + `sim65` recommended to keep as host-side compiler regression
  tests for future optimiser work (not shipped to GordonOS, not built by
  `make bin lib` by default). Drop `targettest/`, `samples/`, non-test
  util/tool sources.

Checklist:

- [x] Keep `test/` + `src/sim65` and the test-only `none`/`sim6502`/`sim65c02` targets for compiler regression testing
- [x] Keep `src/{cc65,ca65,ld65,ar65,cl65,sim65,common}` and their Makefiles
- [x] Keep only the `none`/`gos`, `common`, `runtime` and shared `libsrc/` sources needed for `gos.lib`
- [x] Keep standard `include/` and required `asminc/` headers after dependency check
- [x] Keep core tool docs only and point fork README at cc65.github.io for upstream docs

### 4.2 Drop / prune

- Remove target source dirs under `libsrc/` other than the one needed by
  `gos` (atari, apple2*, c64, c128, c16, cbm*, cx16, mega65, nes, pce, lynx,
  gamate, geos-*, etc.).
- Remove target configs under `cfg/` other than `gos.cfg` (and temporary
  `none.cfg` if needed).
- Remove target-specific headers under `include/` and `asminc/` that are not
  needed by `gos.lib`/GordonOS (`c64.h`, `cbm.h`, `conio.h`, target drivers,
  etc. - verify include dependencies first).
- Remove unneeded tool sources: `da65`, `sp65`, `od65`, `grc65`, `chrcvt65`,
  `co65` and their `PROGS` entries; adjust `src/Makefile`.
- Edit `libsrc/Makefile`: `TARGETS = gos` (and only targettest/sim targets if
  the test suite is kept); add `gos -> SRCDIR none` mapping until a real
  `libsrc/gos` exists; build `lib/gos.lib`.
- Trim `Makefile`/`src/Makefile`/`libsrc/Makefile` targets so `make bin lib`
  builds only the required binaries and `gos.lib`; keep `make`/`clean` usable.
- Update fork `README.md` to describe the GordonOS fork, stripped scope, build
  command, upstream origin, license; keep `LICENSE` unchanged.

Checklist:

- [x] Remove all non-`gos` target source directories under `libsrc/` (test-only `none`/`sim6502` retained)
- [x] Remove all non-`gos` configs under `cfg/` (test-only `none`/`sim6502`/`sim65c02` retained)
- [x] Remove target-specific `include/` and `asminc/` headers after dependency check
- [x] Remove unneeded tool sources (`da65`, `sp65`, `od65`, `grc65`, `chrcvt65`, `co65`) and their `PROGS` entries
- [x] Update `src/Makefile` for the reduced tool set
- [x] Update `libsrc/Makefile` to `TARGETS = gos` with the `none` source mapping and test-only `TARGETTEST`
- [x] Trim top-level and `libsrc` Makefiles so `make bin lib` builds only required binaries and `gos.lib`; fix bin-before-lib ordering
- [x] Keep `make`/`clean` usable on the stripped tree
- [x] Update fork `README.md` (GordonOS fork scope, build command, upstream origin, licence)
- [x] Verify `LICENSE` is unchanged and modified-source markers are present (`README.md`, `NOTICE`, Makefiles, modified C sources)
- [x] Prune the compiler target table to `gos` + `none`/`module`/`sim6502`/`sim65c02` and make `gos` the `cl65` default target
- [x] Test a clean fork build with `make bin lib` (`gos.lib` only) and `make libtest` (test libraries)
- [x] Verify stripped build outputs only the required files and `lib/gos.lib`
- [x] Test the retained upstream test harness (`make -C test/standard` passes)

### 4.3 Fork build outputs

The build tree must provide the layout GordonOS expects:

- `bin/{cc65,ca65,ld65,ar65,cl65}` (Windows `.exe` variants preserved by
  upstream Makefiles).
- `lib/gos.lib` (and `lib/none.lib` only if still needed during transition).
- `cfg/gos.cfg`.
- `include/` and `asminc/` for compiler/assembler includes.

`cc-build.py` currently derives the library from `<dir>/lib` or
`<dir>/../lib`; with fork `CC65_DIR` pointing at the build tree's `bin`
folder, `../lib/gos.lib` resolves as before.

Checklist:

- [x] `bin/{cc65,ca65,ld65,ar65,cl65,sim65}` produced by `make bin`
- [x] `lib/gos.lib` produced by `make lib` (and test libraries by `make libtest`)
- [x] `cfg/`, `include/` and `asminc/` present in the build tree layout (`cfg/gos.cfg` is Section 5.2)
- [x] Test `CC65_DIR=<fork>/bin` resolves `../lib/*.lib` from `cc-build.py` (`none.lib` via `libtest`; `gos.lib` switch is Section 6.3)

## 5. Custom `gos` target base

### 5.1 Target registration

- Add `TGT_GOS` to `src/common/target.h` (append before `TGT_COUNT` or place
  consistently; keep enum and `PropertyTable` aligned).
- Add `{ "gos", TGT_GOS }` to `TargetMap[]` in `src/common/target.c` in
  sorted position (after the `geos-*` names, before `kim1`) so `bsearch` works.
- Add `PropertyTable` entry: name `"gos"`, `CPU_6502`, `BINFMT_BINARY`
  initially (later `BINFMT_GOS`), charmap `CTNone` (ASCII/raw bytes, matching
  current `-t none` behaviour; screen-code conversion stays in GordonOS shims).
- Add `case TGT_GOS:` in `src/cc65/main.c` and `src/ca65/main.c` `SetSys()` to
  define `__GOS__` (numeric macro in C, symbol in assembly). Do not add
  target-level `GOS_COM`/`GOS_ARGS`; those remain manifest compile defines.

Checklist:

- [x] Add `TGT_GOS` to `target_t` enum in `src/common/target.h`
- [x] Add `{ "gos", TGT_GOS }` to `TargetMap[]` in sorted order
- [x] Add `PropertyTable` entry (`"gos"`, `CPU_6502`, `BINFMT_BINARY`, `CTNone`)
- [x] Add `TGT_GOS` cases to `SetSys()` in `cc65` and `ca65` defining `__GOS__`
- [x] Make `gos` the default `cl65` target
- [x] Prune the other target map/property entries (retain `none`, `module`, `sim6502`, `sim65c02`, `gos`)
- [x] Test `cl65 --list-targets` lists `gos` (and only the retained targets)
- [x] Test `cc65 -t gos` and `ca65 -t gos` define `__GOS__`
- [x] Test target enum/table ordering and `bsearch` behavior

### 5.2 `cfg/gos.cfg`

Model on the current generated `linker_config()` in `tools/cc-build.py`:

- `MEMORY`: `CRTZP` (`start`/`size` from fixed ZP layout; no output file),
  `ZP` (`start`/`size` task window; no output file), `MAIN` (`file = %O`,
  `start = origin + 256`, `size = $C600 - start`, `fill = yes`,
  `fillval = $00`).
- `SEGMENTS`: `CRT_ZP` -> `CRTZP` (`type = zp`), `ZEROPAGE` -> `ZP`
  (`type = zp`), `STARTUP`/`LOWCODE`/`ONCE` -> `MAIN` (`type = ro`,
  optional), `CODE`/`RODATA`/`DATA` -> `MAIN` (`type = rw`), `BSS` -> `MAIN`
  (`type = bss`, `define = yes`).
- `FEATURES`: CONDES constructor (label `__CONSTRUCTOR_TABLE__`,
  count `__CONSTRUCTOR_COUNT__`, segment `ONCE`) and destructor (same pattern
  in `RODATA`). Compare against master `cfg/none.cfg`; only add interruptor if
  the GordonOS runtime/compiler actually needs it (it currently does not).
- Parameterisation: try `-D` symbols for `GOS_ORIGIN`, `GOS_CRT_ZP_BASE`,
  `GOS_CRT_ZP_LEN`, `GOS_ZP_BASE`, `GOS_ZP_LEN`, `GOS_MAIN_LIMIT` so one
  static `cfg/gos.cfg` serves every task and every three-link variant. If ld65
  config expressions cannot express the required values cleanly, keep the
  generated per-task configs as a fallback and record the limitation in the
  fork README/plan.
- Confirm `ld65 -t gos` (no `-C`) loads `cfg/gos.cfg` from the fork layout and
  `cl65 -t gos` adds `lib/gos.lib` automatically; GordonOS `cc-build.py` uses
  explicit `ld65` invocations, so pass `-t gos` and the library path
  explicitly.

Result: `cfg/gos.cfg` uses weak linker symbols (`__GOS_START__`,
`__GOS_CRT_ZP_BASE__`/`__GOS_CRT_ZP_LEN__`, `__GOS_ZP_BASE__`/`__GOS_ZP_LEN__`,
`__GOS_MAIN_LIMIT__`) overridden with `ld65 -D`. A `hello` link using the
static config is byte-identical to the same link with the old generated config.
Task and library links use `-t gos` + the static config; overlay links still
use the generated `overlay_config()` because they place the same segments in
one OVL window.

Checklist:

- [x] Create `cfg/gos.cfg` with `CRTZP`, `ZP`, `MAIN` memory areas
- [x] Configure `CRT_ZP`, `ZEROPAGE`, `STARTUP`, `LOWCODE`, `ONCE`, `CODE`, `RODATA`, `DATA`, `BSS` segments
- [x] Add constructor/destructor CONDES features; confirm interruptor is unnecessary
- [x] Test `-D` symbol parameterisation of origin/ZP/CRT sizes with ld65
- [x] Decide static `cfg/gos.cfg` vs generated config fallback and document the result (static for tasks/libraries; generated config retained for overlays)
- [x] Test `ld65 -t gos` loads `cfg/gos.cfg` and `cl65 -t gos` adds `lib/gos.lib` (standalone generic link needs a stack symbol; GordonOS supplies its own crt0)
- [x] Verify a link using `gos.cfg` produces the expected segment addresses/sizes (byte-identical to generated-config link)

### 5.3 `gos.lib`

- Add `gos` to `libsrc/Makefile` `TARGETS`; make it compile the current
  `none` + shared runtime/common sources into `lib/gos.lib` initially (same
  members/symbols as `none.lib`; `gos` is a rename of the generic runtime
  until later replacement).
- Verify archive contents and symbol resolution against the current
  `none.lib`; all C tasks must link identically at first.
- Later targets take ownership of `gos.lib` (prune unused members, replace
  performance-critical helpers); do not change its contents in the base beyond
  what compatibility requires.

Checklist:

- [x] Add `gos` to `libsrc/Makefile` `TARGETS` and map it to the `none` runtime sources
- [x] Build `lib/gos.lib`
- [x] Compare `gos.lib` members against `none.lib` (506 identical member names; object metadata differs by target/debug info)
- [x] Verify representative C tasks link with `gos.lib` (`hello` and `csprdm2` link with generated configs; `cc-build.py` target switch is Section 6.3)

## 6. Making latest forked cc65 work with GordonOS

Run this as a compatibility probe **before** and **after** stripping so
strip-induced changes and master-induced changes stay distinguishable.

### 6.1 Build and probe the unmodified fork

- Build upstream master fork (`make bin` then `make -C libsrc none` for a
  fast probe, or `make bin lib` for a full build).
- Run `python tools/cc-build.py --cc65 /home/gordon/gordonOS/cc65GordonOS/bin --only
  <task>` for representative tasks (`hello`, `cgets`, `ctsk`, `cstring`,
  `cfs`, `cfp`, `csprdm2`, `covl`, `cthread`, and the C text utilities) to
  capture compile/link failures.
- Check map/label outputs still parse (`Segment list`, `Imports list`,
  `-Ln` label format) and `derive_fixups()` still accepts generated bodies.

Probe result (unmodified fork at `7f4ff9c6c`): `make bin` and
`make -C libsrc none` succeed; `cc-build.py --selftest` passes 30/30; `hello`
and all 29 C manifest entries (tasks, `stdio` library, overlays) build with
`--cc65 <fork>/bin`, including map/label parsing and `derive_fixups()`. No
compile, link, map-format or fixup failures were found. Task binaries were
written to `tasks-out/` for probing (untracked); runtime behaviour tests have
not been run against the master-built binaries yet.

Checklist:

- [x] Build the unmodified fork with `make bin` and `make -C libsrc none`
- [x] Run `cc-build.py` probe on `hello`, `cgets`, `ctsk`, `cstring`
- [x] Run `cc-build.py` probe on `cfs`, `cfp`, `csprdm2`, `covl`, `cthread`
- [x] Run `cc-build.py` probe on the C text utilities
- [x] Run `cc-build.py` probe on all remaining C manifest entries (tasks, `stdio` lib)
- [x] Record all compile/link/linker-map incompatibilities found (none)
- [x] Verify map/label parsing and `derive_fixups()` on every probed task

### 6.2 Runtime / ABI compatibility

- **`sp` vs `c_sp`:** `src/clib/zeropage.s` exports both at the same address;
  verify master compiler emits `c_sp` references and all GordonOS assembly
  runtime imports resolve (update internal clib references to `c_sp` only if
  needed to avoid compatibility warnings; keep `sp` export while anything
  needs it).
- **`none.lib`/`gos.lib` contents:** master runtime modules now use `c_sp`;
  check for new helper symbols, `__CALLIRQ__`/CONDES expectations, and
  `initmainargs`/`__STARTUP__`/`_exit` symbol expectations vs GordonOS
  `src/clib/crt0.s` and `start.s`. Remember GordonOS's own `zeropage.o`,
  `crt0.o`, `printf`, `puts`, `sprintf`, `heap`, `atoi`, `read`/`write` must
  shadow the library copies; confirm none are pulled from the archive first.
- **Linker config features:** compare master `cfg/none.cfg` with generated
  config; add missing segments/FEATURES only as required (master's
  `interruptor` CONDES/`__CALLIRQ__` may be optional).
- **Compiler flags:** verify `-O -Oi -Os -Or --register-space 16` still exist
  and behave; confirm 16-byte `regbank` layout in `zeropage.s` matches the
  compiler's `--register-space 16` expectations (master's default is 6).
- **Generated code relocation:** master codegen fixes may change which bytes
  move; `derive_fixups`/three-link check must still pass for every C task,
  overlay and C library.
- **C library and overlay paths:** `build_lib()` and `build_c_overlays()`
  use generated configs, entry tables, symbols and stamps; test `covl`,
  `stdio.lib` and any other `lang: c` `lib` entries.

Result: `c_sp` and `sp` both resolve at `$0B` in link maps (master compiler
emits `c_sp`; GordonOS `zeropage.s` still exports `sp` for its own runtime
assembly), with no deprecation warning because the archive's `sp-compat.o` is
not pulled. Master `none.cfg`'s interruptor CONDES/`__CALLIRQ__` is not needed
by the GordonOS runtime; `gos.cfg` keeps the required segments/FEATURES.
`CC_OPT` (`-O -Oi -Os -Or --register-space 16`) and the 16-byte `regbank` work
unchanged.

One compatibility fix was required in GordonOS: master compiler now assumes
an `unsigned char` return value has its promoted high byte valid in X when
passed/pushed (`pushax` instead of V2.19's `pusha0`). The `kSyscall` binding
was an absolute alias to the kernel dispatcher (which preserves X), so it was
changed to a shim that does `ldx #0` after the call; `gos.spec`/generated
files were regenerated. All other unsigned-char-returning shims already zero X
or return through `fsres.s`.

Validation: all 29 C manifest entries rebuild cleanly with `cc-build.py`
(overlays and `stdio.lib` included); all C py65 tests pass:
`c_task_load`, `c_charset`, `c_libmask`, `c_sprdem`, `c_fp`, `c_runtime`,
`c_overlay`, `c_fsres`, `c_zp`, `c_thread`, `textutils`, `c_demos`.

Checklist:

- [x] Verify `sp`/`c_sp` symbol resolution and any compatibility warnings
- [x] Update clib references to `c_sp` only if required by master toolchain (not required; `sp` retained in `zeropage.s`)
- [x] Audit new runtime helper/CONDES/`initmainargs` symbol expectations against `src/clib`
- [x] Confirm GordonOS `zeropage.o`/`crt0.o`/formatters/heap override library copies
- [x] Compare master `cfg/none.cfg` and add only required segments/FEATURES (interruptor not needed)
- [x] Verify `CC_OPT` flags and 16-byte `regbank` layout with master
- [x] Verify three-link relocation/fixup derivation on every C task, overlay and C library
- [x] Test C library build path (`stdio.lib` and other `lang: c` `lib` entries)
- [x] Test C overlay path (`covl` and overlay stamp/fixup checks)
- [x] Run C runtime tests after compatibility fixes (all C py65 tests pass; `kSyscall` shim zero-extends X)

### 6.3 Change cc-build.py to target `gos`

- Replace hard-coded `-t none` with `-t gos` for `cl65`/`ca65`/`ld65` calls.
- Replace `none.lib` lookup with `gos.lib` lookup (same `<dir>/../lib` and
  `<dir>/lib` search), including C library and overlay link paths.
- Use `cfg/gos.cfg` (static `-t gos` or `-C <fork>/cfg/gos.cfg`) and
  `-D` parameters if supported; otherwise retain generated configs while
  using the `gos` target identity/lib.
- Keep the three-link fixup derivation, `libMask` derivation and all existing
  validation messages/exit behaviour intact.

Result: `cc-build.py` now compiles with `-t gos`, finds `gos.lib`, and links
tasks/libraries through `ld65 -t gos` with `cfg/gos.cfg` and `-D` values; C
library/overlay paths are covered. All 29 C manifest entries build with the
same sizes/fixups as before (including `covl` overlays and `stdio.lib`).

Checklist:

- [x] Switch `cl65`/`ca65`/`ld65` invocations in `cc-build.py` from `-t none` to `-t gos` (overlay ld65 keeps its generated `-C` config)
- [x] Replace `none.lib` path lookup with `gos.lib` in task, library and overlay builds
- [x] Wire static `cfg/gos.cfg` and `-D` parameters (generated overlay config documented above)
- [x] Preserve three-link fixup derivation, `libMask` derivation and validation behavior
- [x] Run `python tools/cc-build.py --selftest`
- [x] Build all C tasks with `python tools/cc-build.py`

## 7. GordonOS repo wiring, pins, CI and docs

- **Toolchain detection / pins:**
  - Decide fork version string (build from fork commit; update
    `PINNED_CC65_VERSION` and `PINNED_CC65_REPORTS` in `tools/report-sizes.py`
    and any baseline metadata). Prefer deriving/reporting a fork-specific
    version (e.g. `V2.19 - Git <fork>` or a `GOS` tag) so `check-toolchain.py
    --strict` distinguishes the fork from Ubuntu's package.
  - `tools/bootstrap-toolchain.ps1`: fetch/build `GordonOS/cc65GordonOS` at a pinned
    commit into `.tools/cc65` (or use a local sibling clone when developing),
    run the stripped `make bin lib`, verify `bin/cl65` and `lib/gos.lib`.
  - Workflows `build.yml`, `vice.yml`, `vice-quick.yml`: replace V2.19 tarball
    URL/hash/cache key with pinned fork commit fetch/build; keep cache layout
    compatible with `CC65_DIR=${{ github.workspace }}/.tools/cc65/bin`.
  - `gates.yml`: keep `check-toolchain.py --strict` against the fork pin.
- **Docs/config:**
  - Update `README.md`, `CONTRIBUTING.md`, `docs/quick-start.md`,
    `docs/development.md`, `docs/c.md`, `docs/c-reference.md`,
    `docs/c-vs-assembly.md`, `docs/limitations.md`, `NOTICE`,
    `docs/LICENSE.md` where they name cc65 V2.19, the source tarball, the
    `none.lib` layout or the toolchain install steps. Point to the fork repo
    and licence attribution.
  - `.vscode/settings.json.sample` / `c_cpp_properties.json`: update cc65
    install/header path notes if layout/version changes; local
    `.vscode/settings.json` is machine-local (point at fork build tree).
  - `tools/README.binaries.md` / `tools/quickstart.binaries.md`: update only
    if they quote cc65 version/toolchain requirements.
  - Keep all code comments/docs ASCII per repo rules; docs describe current
    state, except this `docs/plans/cc65-fork-plan.md` plan document.
- **Do not** add fork source to the GordonOS repo.

Result: pin is `GordonOS cc65 fork d8260a3a6` (`PINNED_CC65_REPORTS =
("V2.19 - Git d8260a3a6",)`); bootstrap and all three CI build workflows fetch
the pinned fork archive (`d407ed8b...40c139`, SHA-256 verified) and build
`bin` + `lib/gos.lib` into `.tools/cc65`; `gates.yml` checks
`lib/gos.lib`. `check-toolchain.py --strict` passes locally against the fork;
`bootstrap-toolchain.ps1 -Force` was exercised into `temp/bootstrap-test`,
built `gos.lib` and was removed. Docs and attribution updated; no cc65 source
is vendored.

Checklist:

- [x] Decide fork version string and update `tools/report-sizes.py` pins
- [x] Update `tools/check-toolchain.py` expectations for the fork
- [x] Update `tools/bootstrap-toolchain.ps1` to fetch/build pinned fork at `.tools/cc65`
- [x] Update `build.yml`, `vice.yml`, `vice-quick.yml` fork fetch/cache steps
- [x] Update `gates.yml` strict toolchain check against fork pin
- [x] Update `README.md`, `CONTRIBUTING.md`, `docs/quick-start.md`, `docs/development.md`
- [x] Update `docs/c.md`, `docs/c-reference.md`, `docs/c-vs-assembly.md` (and `docs/limitations.md` had no stale cc65 references)
- [x] Update `NOTICE` / `docs/LICENSE.md` fork attribution
- [x] Update `.vscode/settings.json.sample` / `c_cpp_properties.json` path notes (local `.vscode/settings.json` points at the fork build tree)
- [x] Update `tools/README.binaries.md` / `tools/quickstart.binaries.md` if needed (quickstart binaries had no cc65 version reference)
- [x] Verify `python tools/check-links.py` and `python3 tools/check-ascii.py`
- [x] Run `python tools/check-toolchain.py --strict` against the fork
- [x] Confirm no cc65 source is added to the GordonOS repo

Prebuilt binaries for GordonOS developers (no fork clone, no host compiler):
`tools/cc65-binaries.json` pins the cc65GordonOS release tag `v2.19-gos1` and the
per-platform archive names/checksums; `tools/bootstrap-toolchain.ps1` downloads
the archive for the current OS/arch (Linux x64, Windows x64, macOS
x64/arm64) or accepts `-Cc65Archive`, falling back to `-FromSource`. A release
workflow was added to the fork (local commit `0af746824`) to build and attach
those archives from the pinned base commit. Publishing the workflow/tag and
filling the manifest SHA-256 values awaits approval.

- [x] Push the fork release workflow, tag `v2.19-gos1`, publish the prebuilt Linux x64 and Windows x64 archives and fill `tools/cc65-binaries.json` hashes
- [x] Windows x64 and Linux x64 release archives verified/extracted; bootstrap prebuilt download tested locally
- [ ] Publish the macOS arm64 release archive (`v2.19-gos8` now publishes Linux x64, Windows x64 and macOS x64 assets; the macOS arm64 job remains pending/cancelled with an empty hash in `tools/cc65-binaries.json`, so arm64 bootstrap falls back to source)
- [x] Bootstrap supports prebuilt archives per OS/arch, local archive and `-FromSource` fallback (verified locally; macOS arm64 falls back to source until its archive is published)

## 8. Regenerate checks, budgets and goldens

Master codegen changes alter binaries, sizes, fixups and possibly cycles. Only
update expected values after confirming behavioural equivalence.

- Rebuild: `pwsh tools/build-kernel.ps1`, `pwsh tools/build-tasks.ps1`,
  `pwsh tools/build-reu.ps1`.
- Size/budget: `python tools/report-sizes.py ...`,
  `python tools/check-budgets.py`, `tools/check-pool-budget.ps1`.
- Generated docs/facts: `python tools/gen-doc-facts.py`,
  `python tools/gen-clib.py -Check`, file tree checks as needed.
- Goldens/expectations: update py65 test expectations and smoke goldens; check
  `tests/py65/*` C tests (`c_task_load`, `c_charset`, `c_libmask`, `c_sprdem`,
  `c_fp`, `c_runtime`, `c_overlay`, `c_fsres`, `c_zp`, `c_thread`,
  `textutils`, `c_demos`) and expected size/cycle files.
- Cycle ceilings: `python tools/measure-cycles.py --max
  tools/cycle-ceilings.json`; if master codegen changes hot-path cycles,
  re-baseline only with evidence and update `tools/cycle-ceilings.json`.
- REU images: rebuild and verify `pwsh tools/check-reu-fs.ps1`; commit updated
  tracked `reu/*.bin` on this branch when ready.
- Reproducibility: two consecutive `build-tasks.ps1` runs produce identical
  `tasks-out/*.bin` hashes (CI gate).
- Local/CI validation commands (from repo habits):
  - `python tools/cc-build.py --selftest`
  - `pwsh tools/build-tasks.ps1` (includes `gen-clib.py -Check` and
    `cc-build.py`)
  - `pwsh tools/build-reu.ps1`
  - `pwsh tools/verify-map.ps1`
  - `pwsh tools/verify-all.ps1 -SkipPy65 -SkipVice` (or full, then py65
    suite)
  - `python tools/gen-doc-facts.py -Check --report build/size-report.json`
  - `python tests/run_py65.py` / focused C py65 tests
  - optional VICE suites when the user asks/approves launching VICE.

Result: kernel `verify-map` OK (167 B / 34 pockets); all tasks/REU build;
C totals fell from 71,965 B (57,079 code, 3,831 fixups) to **70,079 B**
(55,761 code, 3,547 fixups), with `stdio.lib` unchanged at 1,530 B / 6 pages /
118 fixups; `tools/hardening-baseline.json` updated for the new C task
footprints (`cfs` +1 B code, `cgets` +6 fixups, several tasks one live page
smaller). `gen-doc-facts.py` updated `docs/c.md` and `docs/development.md`;
`gen-file-tree.py --update` refreshed README. REU images rebuilt and verified
(218 files, 4,145,178 B); both smoke goldens match the image; 42 cycle
ceilings all pass; all 12 focused C py65 tests pass; two consecutive
`build-tasks.ps1` runs produce identical `tasks-out/*.bin` hashes;
`verify-all.ps1 -SkipPy65 -SkipVice` passes. VICE and the full non-C py65
suite were not run (VICE needs explicit approval).

Checklist:

- [x] Rebuild kernel with `pwsh tools/build-kernel.ps1`
- [x] Rebuild tasks with `pwsh tools/build-tasks.ps1`
- [x] Rebuild REU images with `pwsh tools/build-reu.ps1`
- [x] Run `pwsh tools/verify-map.ps1`
- [x] Run `python tools/report-sizes.py` and `python tools/check-budgets.py`
- [x] Run `tools/check-pool-budget.ps1`
- [x] Run `python tools/gen-clib.py -Check`
- [x] Run `python tools/gen-doc-facts.py -Check --report build/size-report.json`
- [x] Update/verify generated doc facts and README counts
- [x] Update/verify py65 test expectations and C tests (`c_task_load`, `c_charset`, `c_libmask`, `c_sprdem`, `c_fp`, `c_runtime`, `c_overlay`, `c_fsres`, `c_zp`, `c_thread`, `textutils`, `c_demos`)
- [x] Update/verify smoke goldens (both still match; no golden edits needed)
- [x] Run `python tools/measure-cycles.py --max tools/cycle-ceilings.json` and re-baseline with evidence if needed (42 checked, 0 over)
- [x] Run `pwsh tools/check-reu-fs.ps1` and commit updated tracked `reu/*.bin` when ready
- [x] Verify two consecutive `build-tasks.ps1` runs produce identical `tasks-out/*.bin` hashes
- [x] Run `pwsh tools/verify-all.ps1 -SkipPy65 -SkipVice`
- [x] Run `python tests/run_py65.py` / focused C py65 tests (focused C tests; full non-C suite not run)
- [ ] Run optional VICE suites only when user asks/approves (not run; VICE quick smoke passed in Step 17 validation, full suites remain opt-in)

## 9. First-target acceptance criteria

- [x] `GordonOS/cc65GordonOS` exists and is cloned at `/home/gordon/gordonOS/cc65GordonOS`;
      fork README/licence/modification notices are in place.
- [x] Fork `strip-toolchain` branch stripped; clean bootstrap/archive build + `make bin lib` builds
      `bin/{cc65,ca65,ld65,ar65,cl65,sim65}`, `lib/gos.lib`, `cfg/gos.cfg`,
      `include/`, `asminc/` without building other targets (not yet merged to fork `main`).
- [x] `-t gos` is listed by `cl65 --list-targets`, selects `gos.cfg` and
      `gos.lib`, and defines `__GOS__` in both C and assembly.
- [x] Latest forked cc65 compiles and links every GordonOS C task, C library
      and C overlay with `tools/cc-build.py`; fixup derivation succeeds
      everywhere.
- [x] GordonOS runtime compatibility fixes (if any) are minimal and covered by
      existing C tests; no kernel/ABI/task behaviour changes.
- [x] GordonOS tooling/CI/bootstrap/pins/docs are updated to the fork; no cc65
      source is vendored in `gordon-os`.
- [x] All source/doc gates, builds, C runtime tests, py65 C tests, budgets,
      doc facts, REU checks, cycle ceilings and reproducibility checks pass;
      tracked goldens/REU images are regenerated cleanly.
- [x] Baseline size/cycle numbers for fork-based build are recorded against
      V2.19 in the branch/plan notes for the next optimisation target
      (C tasks 70,079 B / 55,761 code / 3,547 fixups; cycles unchanged).

## 10. Direct GordonOS output format in ld65

**Goal:** emit the complete GordonOS task/library binary from one ld65 link,
using the linker's own relocation records instead of the three-link body diff
and map-driven header/fixup packer. Keep the existing three-link path as a
comparison oracle while this lands.

**Design direction:**

- Add `BINFMT_GOS` to the output-format enum/config parser (`src/common/target.h`,
  `src/common/target.c`, `src/ld65/binfmt.c`, `src/ld65/config.c`) and a
  `src/ld65/gos.c`/`gos.h` writer, modelled on the `o65.c`/`xex.c` output modules.
  `cfg/gos.cfg` selects it with `%O: format = gos;` (and/or the `gos` target
  default), so `ld65 -t gos` emits the task format directly.
- Pass the manifest metadata (`origin`, `dataSize`, `zpBase`, `zpLen`, flags,
  `libMask`, task ABI, screen-code name bytes) into the link with numeric
  linker symbols (`-D __GOS_NAME0__..__`, `__GOS_FLAGS__`, ...), with the output
  module computing `codeSize`, `fixupCount`, `fixupOffset` and the trailer.
- Derive the fixup table from ld65's relocation data: emit one 2-byte offset for
  every high byte of an absolute address that belongs to a movable segment
  (`STARTUP`/`CODE`/`RODATA`/`DATA`/`BSS`), while fixed addresses (kernel jump
  entries, CRT_ZP, absolute constants) emit none. Deduplicate, sort and end with
  `$FFFF`, matching the current fixup contract exactly.
- Keep the map/import parsing for `libMask` in the first pass (the map still has
  the import list); consider an ld65 sidecar metadata file later if it removes
  the last map dependency.
- Support `kind: "lib"` through the same output module (library header, generated
  entry table, no writable DATA/BSS). C overlays may keep the generated overlay
  config until the task/library path is proven, then move to a direct overlay
  format or leave them documented as the one three-link exception.

**Milestones:**

- [x] Decide the output-module API and metadata symbol naming; document it in the fork
- [x] Add `BINFMT_GOS` and wire `cfg/gos.cfg` / `ld65 -t gos` to the writer
- [x] Implement header/body/trim/fixup/sentinel emission for tasks
- [x] Match the three-link output byte-for-byte for every C task (body, header, fixups, sentinel)
- [x] Add negative tests for non-relocatable/non-high-byte expressions and fixed absolute symbols
- [x] Support C libraries (`stdio.lib` and any future `lang: "c"` lib) with the library header
- [x] Switch `tools/cc-build.py` task/library paths to one direct link (keep three-link oracle behind a flag during transition)
- [x] Test `covl` and C overlay output; migrate overlays or document the retained exception
- [x] Run all C py65 tests and compare generated binaries with `--keep` oracle builds
- [x] Update fork NOTICE/README and GordonOS docs for the direct format
- [x] Remove obsolete three-link/map-packing code once equivalence is proven

**Results (Step 10):** ld65 gained `BINFMT_GOS` (`src/common/target.h`,
`target.c`, `src/ld65/binfmt.c`, `config.c`, `scanner.h`) and the GOS writer
(`src/ld65/gos.c`/`gos.h`); `cfg/gos.cfg` (tasks/libraries) and `cfg/gos-ovl.cfg`
(C overlays) select `FILES { %O: format = gos; }`, and the fork `VERSION` file
pins the reported build id `Git d8260a3a6`. `tools/cc-build.py` now has no
three-link/map-packing path: tasks and C libraries link once with `ld65 -t gos`
and header metadata `__GOS_HDR_*` symbols, deriving `libMask` from the map.
C overlays link with `cfg/gos-ovl.cfg` through the same GOS writer; resident
task symbols in the body range are exported relative to the OVL memory area's
`__OVL_START__` so the writer shifts them while fixed addresses stay absolute,
and `cc-build.py` extracts the body/fixup table from the GOS container. All 29
C manifest entries (including `stdio.lib` and `covl.ovl`/`covl.ov1`) are
byte-identical to the previous direct/oracle outputs; `cc-build.py --selftest`
is 27/27; the 12 focused C py65 tests pass. Fork `test/gos/run.py` adds 8
contract/negative checks (fixed absolute symbols produce no fixup, movable
words fix up only the high byte, non-PI expressions and "moves by 1 but not 2"
are refused, missing metadata is refused). `--three-link`, `derive_fixups`,
`NotRelocatable`, `linker_config`, `overlay_config`, `body_length` and
`task_bytes` are removed.

**Release/CI pin:** fork `strip-toolchain` was pushed through `b37fbc255`
(Step 14 stack-opt commit; earlier `4a5006bb4` whole-program, `7dffb7d07`
dasm cleanup, `3cfa37653` Step 11, `7a2c2dcfe` overlays, `1c3559a31` release
workflow and `b1b262d29` GOS writer). Releases `v2.19-gos2` through
`v2.19-gos4` covered the base, overlays and owned `gos.lib`; `v2.19-gos7`
adds the whole-program and `gos-stack-opt` compiler modes. Linux x64, Windows x64 and macOS x64
archives are published for `v2.19-gos7`; both macOS jobs were cancelled without publishing assets, so
the manifest keeps its hash empty.
`tools/cc65-binaries.json` pins tag `v2.19-gos7`, source commit
`b37fbc2556e3a08dbdd2e9651e5f0137656263f4`, source archive SHA-256
`09539f254d21...` and the Linux/Windows/macOS x64 asset hashes (`0d1749...` /
`7a6f27...` / macOS x64 pending); the released Linux toolchain reports `V2.19 - Git d8260a3a6`
(the source `VERSION` file) and supports both new options. The three CI
workflows fetch the `b37fbc255` source archive with its new SHA-256 and cache
key. Per-task `ccOpt` in `tools/tasks.json` drives the default C build; all 29
C entries use `["whole-program", "gos-stack-opt"]`, reducing total C binaries
from 70,078 B to 69,680 B (-398 B; code 55,362 B, fixups unchanged) with
`manual` at 10 code pages / 32 live pool pages and `csprdm2` at 9 code pages /
16 live pool pages; the hardening and codegen baselines and docs facts were
refreshed deliberately for the new default.

**Done when:** one `ld65 -t gos` link produces the same task and library binaries
as the current pipeline for every C manifest entry, with no reliance on three
temporary links for fixups, and all gates/tests pass.

## 11. Own the target runtime library (`gos.lib`) and helper ABI

**Goal:** turn `gos.lib` from a renamed copy of cc65's generic `none.lib` into
the GordonOS target runtime: prune unused members and optimize the compiler
helper routines that every C task pays for.

**Design direction:**

- Audit the 506 archive members against the C manifest's actual imports and the
  shared `stdio.lib` entries. Keep the C standard library surface GordonOS
  tasks use (`string.h`, `ctype.h`, `stdlib.h`, `stdio.h` hooks, `stdarg.h`,
  limits/types) and the cc65 pieces needed by GordonOS's own libraries. GordonOS
  already has libraries for mouse, joystick, screen, graphics, sprites, SID, IPC,
  filesystem, time, overlays and more: those capabilities stay reachable from C
  through the `src/clib/gos.spec` bindings (`kMouseCall`/`kJoyCall`, etc.), and
  `gos.lib` pruning must not drop support for them. Features without a GordonOS
  library today may gain one later, so prefer pruning only members proven
  unreachable and unrelated to the library roadmap; keep the generic/shared C
  library and header surface extensible for future libraries and their bindings.
- Give `gos` its own `libsrc/gos` source set instead of the `SRCDIR = none`
  mapping; keep the upstream test-only `none`/`sim6502`/`sim65c02` targets
  separate and unshipped.
- Replace or tune the hot compiler runtime helpers first (`pushax`, `popax`,
  `tosaddax`/`tossubax`, multiply/divide/long/shift runtime, `ldaxysp`,
  `staxsp`, `incsp*`/`decsp*`). They keep the exact cc65 symbol contracts and
  calling convention so the compiler and `none.lib` ABI stay valid, but their
  6502 instruction sequences can be measured and shortened.
- Keep the fixed CRT_ZP block (36 B cc65 + 31 B formatter state) and the
  exported `sp`/`c_sp` aliases intact during this step; any change to the fixed
  ZP layout belongs in Section 14, with a full manifest/ABI re-baseline.
- Measure each replacement on code bytes, pool pages, fixups and per-task
  cycles; keep only changes proven by the C tests and `c_sprdem` trace.

**Milestones:**

- [x] Inventory `gos.lib` members and map each to manifest/runtime usage
- [x] Cross-check retained modules against the GordonOS library list (mouse, joystick, screen, gfx, sprite, sid, ipc, files, time, overlay, ...), including C bindings in `gos.spec`
- [x] Decide which cc65 target-driver modules stay for existing/future GordonOS libraries and which generic/shared C modules remain extensible
- [x] List the retained standard-library routines and headers; delete only proven-unreachable modules
- [x] Create `libsrc/gos` with the retained sources and a clean `make lib` output
- [x] Add a `gos.lib` size/member check to the fork build or GordonOS validation notes
- [x] Add/refresh bindings and docs for any library capability that needs C support now or in planned libraries
- [x] Replace/tune `pushax`/`popax` and stack/argument helpers; measure size and cycles
- [x] Replace/tune 16/32-bit arithmetic, shift and long helpers used by C tasks
- [x] Review and replace the most-used standard-library functions (string/ctype/stdlib hooks)
- [x] Keep `stdio.lib` entries and libc aliases stable (or regenerate them with `gen-clib.py`)
- [x] Verify all C tasks and C libraries build, pass py65 C tests and keep pool budgets
- [x] Document the owned `gos.lib` contents and helper ABI in the fork README/NOTICE
- [x] Record before/after total C bytes, fixups, pages and cycles in the plan notes

**Results (Step 11):**

- Inventory: the old `gos.lib` had 506 archive members (1,380,516 bytes).
  The C manifest's 28 tasks, `stdio.lib` and C overlays actually pulled 54
  `gos.lib` members; the rest is retained C standard-library/compiler surface
  for future C code and libraries. All 16 `LIB_*` ids in `task-header.inc` are
  bound in `src/clib/gos.spec` (`gen-clib.py -Check` passes: 131 kernel
  entries, 12 syscalls, 25 alias, 98 shim, 8 unbound, 8 libc bindings).
- Pruning: `libsrc/gos/` now holds the target `crt0.s`/`ctype.s` (copied from
  `libsrc/none` and marked as fork files); `libsrc/Makefile` builds `gos.lib`
  from `gos`, `common`, `runtime` and `zlib` only, while test-only libraries
  keep `conio` and `none`/`sim6502` sources. Removed `libsrc/{dbg,em,joystick,
  mouse,serial,tgi}`, `libsrc/common/tgi_colors.s`, their headers and asminc
  files; `conio` is excluded from `gos.lib` (kept only for the test suite).
  `gos.lib` is now 400 members / 859,303 bytes (-106 members, -521,213 B;
  about -38%). `test/gos/check-lib.py` enforces required compiler/stdlib
  members, the absence of target-driver members, and prints the count/size;
  `make -C test/gos` runs it with the link-format tests.
- Helper/ABI work: reviewed the hot cc65 contracts against
  `src/cc65/codeinfo.c`; `sub.s` now drops TOS with `incsp2` instead of
  `addysp1` (A/X result and clobbers unchanged), and `fgets.s` lost one unused
  BSS byte. `pushax`/`popax`/stack/argument helpers and the other arithmetic,
  shift and 32-bit helpers were reviewed and retained: the upstream 6502
  sequences are already tight for their documented clobber contracts; no safe
  shortening was found in this pass. The fixed `CRT_ZP` block, `sp`/`c_sp`
  aliases and ZP layout are unchanged; `stdio.lib` entries and libc aliases
  are unchanged.
- Measurements: total C binaries 70,079 -> 70,078 B (code 55,761 -> 55,760,
  fixups 3,547 unchanged); `cgets` 1,409 -> 1,408 B (code 957 -> 956 B;
  fixups 97 unchanged); `csprdm1` py65 CTask cycles 4,145,787 -> 4,087,955
  (-57,832, -1.39%) over the same 120-frame trace; `hello`, `cstring` and
  `csprdm2` cycles unchanged; all 28 C tasks/libraries and `stdio.lib` build,
  the 12 focused C py65 tests pass, `check-budgets.py` passes (updated
  `hardening-baseline.json` for `cgets` and totals), `cc-build.py --selftest`
  is 27/27, and `test/gos` is 8/8 plus `check-lib: OK`. Fork `libtest` still
  builds the three test libraries.

**Done when:** `gos.lib` contains only GordonOS-relevant members, has a
documented retained API/helper set, and measured helper changes reduce size or
cycles without behavioural regressions.

## 12. Optimizer foundation: baseline, harness and regression workflow

**Goal:** make optimisation work measurable and safe before changing code
generation. Every later compiler change must be judged on per-task speed and
code size without breaking the C runtime or ABI.

**Design direction:**

- Record a formal baseline for **every** `lang: "c"` entry in `tools/tasks.json`
  (tasks and C libraries, auto-discovered) and the shared `stdio.lib`:
  binary/code/fixup bytes, code pages, live pool pages and aggregate totals.
  Future C tasks are picked up automatically; a new or removed task is flagged
  until the baseline is deliberately updated. Do not judge codegen changes only
  on `csprdm1`/`csprdm2`: sizes and page/fixup/live-pool costs cover all C
  tasks, and cycle measurement is a broad basket spanning task categories and
  compiler constructs (`csprdm1`/`csprdm2` are one pair inside it, not the
  suite). The cycle basket includes the real C tasks runnable under py65c's
  default traps plus deterministic synthetic benchmarks in `tests/bench/`
  (int/long arithmetic, calls/recursion/locals, switch/branches, arrays/
  structs/pointers/strings/stdlib). Tasks whose kernel traps are not present
  in py65c are reported as skipped with a reason and stay covered by the
  all-task size baseline; new tasks default-attempt the cycle runner and a new
  benchmark or scenario is added when a category needs stronger coverage.
- Containerise the measurement commands in `tools/measure-codegen.py`
  (`tools/codegen-baseline.json`): by default it rebuilds all C tasks with
  `cc-build.py`, measures all sizes through `report-sizes.py --json`, runs the
  broad cycle basket, and compares against the baseline; `--sizes-only`,
  `--cycles-only --no-build`, `--baseline FILE` and `--update-baseline` give
  the fast baseline-vs-candidate modes for bisecting regressions. Keep
  generated reports out of commits unless a deliberate baseline update is
  needed.
- Define the correctness ladder for every optimizer change:
  1. fork's `make libtest` and compiler regression tests;
  2. `python tools/cc-build.py --selftest` and all C task/library builds;
  3. focused C py65 tests;
  4. `verify-all.ps1 -SkipPy65 -SkipVice` (gates, size/budget, REU, cycles);
  5. optional VICE suites when explicitly approved.
- Decide how optimizer flags/passes are toggled (`-O` variants, fork-specific
  flags) and how `tools/cc-build.py` exposes them; keep a fast "baseline vs
  candidate" build mode for bisecting regressions.
- Establish the golden/re-baseline rule: only update `tools/hardening-baseline.json`,
  generated docs, smoke goldens and REU images after behaviour is confirmed equal.

**Milestones:**

- [x] Capture the per-task and `csprdm`/`sprdemo` baseline numbers in a reviewed notes/JSON file
- [x] Add/record a single command that builds all C tasks and prints size/page/fixup deltas
- [x] Add/record a fast cycle measurement path for representative C tasks
- [x] Verify the stripped fork's upstream compiler regression suite can be run on demand
- [x] Document the full validation ladder and baseline-update policy in the plan/README
- [x] Add a baseline-vs-candidate switch (or document `--keep` diff procedure) for compiler changes
- [x] Confirm baseline numbers reproduce twice in a row

**Results (Step 12):** `tools/measure-codegen.py` rebuilds all 28 C manifest
tasks + `stdio.lib` via `cc-build.py`, takes size metrics from
`report-sizes.py --json` (all C entries, code/fixup bytes, code pages, live pool
pages, totals) and writes/compares `tools/codegen-baseline.json`. The baseline
covers 28 C tasks + `stdio.lib` sizes (70,078 B total, 55,760 code, 3,547
fixups), 13 real C tasks under py65c (`hello`, `cgets`, `ctsk`, `cstring`,
`csprdm1`, `csprdm2`, `cthread`, `setpath`, `more`, `hex`, `grep`, `wc`, `sum`)
and five synthetic benchmarks (`bench_int`, `bench_long`, `bench_calls`,
`bench_ctrl`, `bench_mem`); 15 tasks are reported skipped only for missing
py65c kernel traps/scenarios and remain covered by the all-task size baseline.
New/removed C tasks require a deliberate `--update-baseline`; any per-task or
total size growth or cycle growth makes the comparison exit 1. A second
`--update-baseline` to a temp file and a compare run reproduced the same
numbers with no regressions. The fork test suite can be run on demand after
removing `test/dasm` (da65 was stripped): the complete `make -C test` suite
passes (including `test/gos`'s 8 format checks and `check-lib: OK`). The validation ladder and baseline-update policy are
recorded in `docs/development.md` and this plan: only update
`hardening-baseline.json`, `codegen-baseline.json`, generated docs, smoke
goldens and REU images after behaviour is confirmed equal; VICE suites remain
opt-in.

**Done when:** any compiler/codegen change can be evaluated with a repeatable
size + cycle + correctness report, with a clear rule for deliberate re-baselining.

## 13. Whole-program / interprocedural optimisation

**Goal:** exploit the fact that each GordonOS C task is a whole program (task
sources + runtime + selected `gos.lib` helpers) to eliminate code and calls
across translation-unit boundaries.

**Design direction:**

- Start with a design spike comparing two routes: (a) an amalgamated
  whole-program C compilation for the task's own units (with safe static-name
  renaming/visibility handling), and (b) a real LTO IR/object path in the fork
  so separate compilation and library sources can participate. Choose based on
  expected wins, implementation cost and testability.
- Whole-program passes to prioritise: cross-unit inlining of small functions,
  dead function/data elimination (including unused runtime helpers and string
  tables), interprocedural constant propagation, string-literal pooling and
  duplicate-constant merging.
- Decide the boundary with shared `stdio.lib`: kernel-bound/shared entries stay
  library calls; task-local operations and compiler helpers are candidates for
  whole-program optimisation.
- Keep a deterministic build and reproducible output; preserve map/label files
  used by py65 tests (`tasks-out/<name>.lbl`).
- Validate each pass against the Section 12 ladder; record size and cycle deltas
  per task.

**Milestones:**

- [x] Write the whole-program/LTO design spike and choose the implementation route
- [x] Add a fork flag/mode for whole-program compilation without changing default output
- [x] Implement dead function/data elimination (unreferenced static functions are not emitted by cc65; unreferenced static data is dropped by `--whole-program`)
- [ ] Implement cross-unit inlining (deferred; no current multi-source C task; needs an LTO/inlining design)
- [x] Implement string/constant pooling within a translation unit (cc65 literal pool; cross-unit pooling remains deferred)
- [ ] Implement interprocedural constant propagation and cross-unit string/constant pooling (deferred)
- [x] Wire the mode into `tools/cc-build.py` for task builds (opt-in first)
- [x] Handle runtime and `gos.lib` helper sources/interfaces safely
- [x] Verify deterministic output, map/label files and fixup derivation
- [x] Build and test all C tasks; compare against the Section 12 baseline
- [x] Document the mode, flags and limitations in fork README / GordonOS docs

**Design spike (chosen route):** Route (a) source amalgamation gives no win for
the current task corpus: each C task is a single C source (the only multi-file
C entry is the `stdio.lib` assembly runtime), and concatenating future units
would need static-name collision handling. Route (b) a real LTO IR/object path
is much larger than this step's payoff. Chosen: a conservative whole-program
mode inside `cc65` that uses the complete translation-unit parse (the whole
task C program) to eliminate dead static data after reference marking, with the
existing literal pool for duplicate read-only literals. The shared `stdio.lib`,
`gos.lib` and kernel bindings remain library/kernel calls; only task C sources
(and C runtime sources compiled from C) see the flag. True cross-unit inlining,
an LTO IR and interprocedural constant propagation remain deferred until there
are multi-unit C programs or measured need.

**Results (Step 13):** fork `cc65 --whole-program` (and
`cl65 -Wc --whole-program`, `tools/cc-build.py --whole-program`,
`tools/measure-codegen.py --whole-program`) drops unreferenced static
tentative BSS definitions and unreferenced initialized static DATA/RODATA blocks
after parsing. Default output is unchanged when the flag is off. On the C
corpus, the opt-in mode reduces the five text utilities by 64 B each (`grep`
3790->3726 B, `hex` 4685->4621, `manual` 3117->3053, `more` 3185->3121, `wc`
3219->3155): total C binaries 70,078 -> 69,758 B (-320 B), fixups unchanged,
`manual` code pages 11 -> 10 and live pool pages 33 -> 32. The 12 focused C
py65 tests, `cc-build.py --selftest` (27/27), `check-task-headers`
(102 binaries, 828 code pages), `check-budgets.py` (after allowing
live-pages decreases to ratchet), and the fork `test/gos` suite including
`check-whole-program.py` pass; two consecutive whole-program builds are
byte-identical, and `measure-codegen.py` reports no regressions in either
default or whole-program mode. String/constant pooling is already done by
cc65's literal pool within a translation unit; cross-unit inlining and
interprocedural constant propagation are tracked as remaining milestones for a
later optimization pass. Limitations: static-object reachability is per
translation unit, a literal referenced only by a removed initialized pointer
may stay emitted, and references from unreachable static functions
conservatively keep static data alive.

**Done when:** a whole-program-enabled build measurably reduces code size or
cycles on representative tasks with identical behaviour and green validation.

## 14. Calling convention, zero-page allocation and stackless codegen

**Goal:** reduce the largest structural cost in cc65 code on GordonOS: software
stack traffic and zero-page/register-bank overhead.

**Design direction:**

- Measure where cycles and bytes go in `csprdm2`/`csprdm1`/other hot C tasks:
  argument moves, prologue/epilogue, register-bank save/restore, software-stack
  spills, helper call density.
- Evaluate an ABI/codegen change to keep more values in A/X/Y and the register
  bank: wider/more effective register variables, leaf/stackless functions,
  callee-saved conventions, tail-call elimination, fewer pushes around calls.
- Tie any ZP change to GordonOS's real constraints: the 67-byte fixed `CRT_ZP`
  (36 B base incl. 16 B regbank + 31 B formatter state), the `$02/$50` window
  (only 13 bytes task-private today), shared `stdio.lib` fixed addresses, and
  the 64 B / 196 B switch-cost cycle ceilings. If the fixed layout changes,
  update the manifest (`crtZpReserved`/`zpReserved`), ABI baseline, docs,
  tests and `cycle-ceilings.json` in one deliberate change.
- Keep the fork's generated-code contract compatible with runtime assembly
  (`sp`/`c_sp`, `regbank`, helpers) and regenerate `libc.s`/`gos.s` bindings
  only where the C ABI boundary changes.
- Add/gate tests for the new convention (especially char/pointer/struct-return
  cases, variadic calls and shims) before making it the default.

**Milestones:**

- [x] Profile stack/register/ZP costs on representative C tasks and record findings
- [x] Prototype a leaf/stackless or reduced-frame function codegen path behind a flag
- [x] Evaluate register-bank size/usage and fixed ZP impact with measured switch costs
- [ ] Prototype argument/return convention improvements (including tail calls) (Step 15 `--gos-peephole` covers wrapper tail-return and unused-frame removal; general argument/return convention and tail-call ABI work remains deferred)
- [x] Add focused ABI regression tests and update C reference/calling docs if adopted
- [x] Re-baseline manifest ZP layout, budgets, cycle ceilings and generated files if needed
- [x] Run the full Section 12 validation ladder and record size/cycle deltas

**Results (Step 14):** profiling generated `csprdm2` showed 20
`pusha`/`pushax` fastcall setup calls and, across all C task sources, 28
`pusha; ldy #0; lda (c_sp),y` and 3
`pushax; ldy #1; lda (c_sp),y; tax; dey; lda (c_sp),y` redundant parameter
reloads after function-entry pushes. The new opt-in fork pass
`cc65 --gos-stack-opt` (`-Wc --gos-stack-opt` via cl65,
`tools/cc-build.py --gos-stack-opt`, `tools/measure-codegen.py
--gos-stack-opt`) replaces those reloads with `ora #$00`, preserving A/X/Y
and the N/Z flags since `pusha`/`pushax` preserve A/X and leave Y=0. Default
output is unchanged when the flag is off. Measured opt-in deltas vs the
Section 12 baseline: 12 C tasks shrink by 78 B total (70,078 -> 70,000 B;
combined with `--whole-program`: 69,680 B, -398 B); fixups and code/live pages
unchanged; cycles `hello` 113,960 -> 112,752 (-1,208), `csprdm1` 4,087,955 ->
4,080,774 (-7,181), `csprdm2` 804,552 -> 804,385 (-167), others unchanged.
The fixed `CRT_ZP` layout (67 B, 16-byte regbank), task-private `$02/$50`
window (13 free bytes) and switch-cost ceilings were evaluated and left
unchanged; no manifest ZP/budget/cycle-ceiling re-baseline was needed. All 12
focused C py65 tests pass with the opt-in build, `cc-build.py --selftest` is
27/27, `check-task-headers` (102 binaries, 829 code pages) and `check-budgets`
pass, whole-program and stack-opt builds are byte-deterministic, and the fork
`test/gos` suite passes including `check-stack-opt.py` (3/3). Full stackless
leaf codegen and tail-call/argument-return convention changes remain deferred
for a later pass; the opt-in flags compose and can become defaults after
further review.

**Done when:** measured codegen wins are obtained without violating the fixed-ZP
contract, task switching ceilings or C runtime/test behaviour.

## 15. 6502 peephole, strength-reduction and code-size passes

**Goal:** add the targeted optimizer passes that produce the biggest byte/cycle
wins after the structural work, keeping them individually measurable and
reversible.

**Design direction:**

- Audit the existing cc65 optimizer/codegen for GordonOS-relevant misses and
  prioritize by frequency in the C task suite: redundant loads/stores,
  dead moves, unnecessary register saves, inefficient byte-vs-word arithmetic,
  compare/branch patterns, shift/multiply/divide by constants, pointer/index
  addressing, function-call setup for small helpers.
- Candidate passes: constant folding/strength reduction, redundant
  load/store and push/pop elimination, compare/branch simplification, inline
  small library helpers (`memcpy`/`memset`/`strcpy` for constant sizes),
  tail-call/return-sequence simplification, small-function inlining, byte
  carry-chain improvements, better `~`/promotion codegen.
- Keep each pass as a separate, toggleable change with a focused test and a
  measured delta; avoid pass interactions that hide regressions. Prefer
  conservative peepholes that preserve every relocation/fixup.
- Use upstream cc65's regression suite plus GordonOS py65 tests to catch
  semantic errors; add focused compiler test cases for every new pattern.

**Milestones:**

- [x] Build a frequency-weighted list of missed optimizations from the C task code
- [x] Implement and measure the first high-frequency peephole pass
- [x] Implement strength reduction/constant folding improvements
- [x] Implement redundant load/store/push/pop and return-sequence passes
- [x] Inline selected small runtime/standard helpers in whole-program mode
- [x] Add regression tests for each pass and compare cycle/size deltas (first pass; add tests with later passes)
- [x] Run the full validation ladder; keep passes behind flags until proven (first pass: fork gos/asm/ref/err/standard/standard_err/misc/todo suites, all C builds, focused C py65 tests, verify-all.ps1 -SkipPy65 -SkipVice; fork test/val has the pre-existing float-const-convert failure; VICE not run)
- [x] Document accepted passes and flags in c-vs-assembly / plan notes (new `docs/cc65-optimizations.md` plus links from the C guides)

**Done when:** each enabled pass has a measured win, a dedicated regression
check and no semantics or relocation regressions.

**Audit and first-pass results (in progress, 2026-12-25):**

Frequency-weighted findings from emitting assembly for all 28 C task sources
with the current flags (`-O -Oi -Os -Or --register-space 16 --whole-program
--gos-stack-opt`, before the new pass):

- 848 `ldy #N; lda (c_sp),y` stack byte loads and 392 word-load tails
  (`tax; dey; lda (c_sp),y`); 337 of those are complete inline `ldaxysp`
  expansions (8 B vs 3 B for `jsr ldaxysp`, which costs ~10 cycles per load).
  This is the largest single size opportunity and belongs to a deliberate
  size-vs-cycles mode (see `--codesize 100` below).
- 75 `+= 1` local-integer sites (`ldx #$00; lda #$01; jsr addeqysp/addeq0sp`,
  55 + 20): a specialized `inceqysp` helper would save 4 B/site, but the new
  archive member (+~20 B per task) outweighs the win for tasks with one site
  (and tasks that also use generic `addeqysp`); deferred.
- 31 `ora #$00` produced by `--gos-stack-opt`: 19 have flags overwritten before
  use (removed by the new pass), 12 are followed by `beq` that uses the flags
  (kept).
- 48 `ldx #$00; txa` pairs: all have live X afterwards (int return 0 or fastcall
  argument), so the dead-source transfer peephole does not fire on this corpus.
- 30 `cmp #$00` after a load: the equality checks mostly rely on the carry set
  by `cmp` on the fallthrough/branch path (16-bit unsigned compares), so they
  are not safely removable.
- 155 `_printf` calls, 299 `pushax`, 111 `pusha`, 77 `pusha0`, 62 `pushwysp`
  (varargs/argument setup is the next large non-stack opportunity).
- Building with `--codesize 100` (same source/flags) changes instruction
  selection to out-of-line helpers and estimates about -4,994 B (-16.5%) on
  the C task assembly, at a cycle cost (`jsr ldaxysp`, `jsr leaaxsp`, etc.);
  evaluate as a Step 16 size-mode knob.

First pass (`cc65 --gos-peephole`, fork `step15-peephole` `997200986`, off by
default): `GosKnownCallOutputs` records known register results of the GordonOS
stack helpers (pusha/pushax/pusha0/push0..7/pushc0..2, staxysp/stax0sp,
ldaxysp/ldax0sp, ldeaxysp/ldeax0sp, incsp2..8, subysp, staspidx; gated on
the flag so default output is byte-identical). The existing size/duplicate
load passes use them (`ldy #$01` -> `iny`, `lda #$00` -> `tya`, `ldx #$FF` ->
`dex`, dead `ldy #$00` after `staspidx`). Group 7 reruns duplicate-load,
unused-load and transfer cleanup after the size passes and adds
`OptGosPeephole`: remove dead `ora #$00` (`!LoadFlagsUsed`), shorten
`ldx/ldy #imm; txa/tya` to `lda #imm` when X/Y is dead. `OptGosStackReload`
also matches the shortened `iny` and Y=0 reload forms. `test/gos/check-peephole.py`
adds 7 checks (all pass); `make -C test/gos`, fork `asm/ref/err/standard/
standard_err/misc/todo/gos` suites pass; fork `test/val` still fails only
`float-const-convert.c` (pre-existing Step 17 float issue). GordonOS: all 13
focused C py65 tests pass on peephole-built tasks; C totals 71,360 -> 71,235 B
(code 56,782 -> 56,657; fixups 3,677 unchanged; `stdio.lib` unchanged);
`csprdm1` -36 B, `csprdm2` -20 B, `setpath` -11 B, `sum` -8 B, `hex` -7 B;
cycles `hello` 112,752 -> 112,025, `csprdm1` 4,080,774 -> 4,078,252,
`csprdm2` 804,385 -> 803,828, `cstring` -2, `cthread` +4 (layout branch page
cross), all benchmarks unchanged. `tools/cc-build.py` and
`tools/measure-codegen.py` accept `--gos-peephole`; no `tasks.json` entry
opts in yet, pending the remaining Step 15 milestones and a fork release.
`verify-all.ps1 -SkipPy65 -SkipVice` passed with the default build (budgets,
hardening baseline, docs facts, REU layout and 42 cycle ceilings all green;
the rebuilt REU images differed only in their embedded build timestamp and
were restored); VICE was not run.

Three further passes landed on `step15-peephole` (`435110931`, HEAD `60fb41fcc` after a README cleanup):
`GosMulConst` emits constant `CF_CHAR`/`CF_INT` multiplies (11..255, at most
three NAF signed digits) as shift/add/subtract sequences instead of
`tosmula0`/`tosmulax` (removes the generic multiply helper from `csprm`,
which shrinks 1835 -> 1785 B, 8 -> 7 code pages and 83 -> 75 fixups);
`g_mod` folds `x % 1` and signed `x % -1` to zero; `OptGosPeephole` also
handles `sta X; lda X` (drop load or `ora #$00`) and `OptGosFrameOpt`
removes unused parameter frames from functions whose body never touches the
C stack, reducing `jmp incspN` exits and letting `OptRTS`/dead-code turn
`jsr target; rts` wrappers into `jmp target`. Under `--gos-peephole` +
`--whole-program` + `-Os`, `stdfunc.c` gives whole-program inline paths for
`strlen` (any pointer), `strcpy` (computed destination, constant source),
and `memcpy`/`memset` (any pointer arguments, constant size 1..129), keeping
argument evaluation and popping pushed arguments into pointer temporaries
before the counted copy/fill loop. `test/gos/check-peephole.py` now has 16
checks including sim65 runtime checks for multiply/modulo, memory/string
inlining and wrapper/ignored-argument frames; all pass (plus existing
`test/gos`, `asm`, `ref`, `err`, `standard`, `standard_err`, `misc`, `todo`;
`test/val` still has the pre-existing `float-const-convert.c` failure from
Step 17). Final measured results with `--gos-peephole --whole-program` on the
C tasks: totals 71,122 B binary / 56,566 code / 3,666 fixups (`csprm` -50 B,
`csprdm1` -36, `hello` -33, `csprdm2` -20, `cspr`/`setpath` -11 each);
cycles `hello` 112,752 -> 111,928, `csprdm1` 4,080,774 -> 4,078,249,
`csprdm2` 804,385 -> 803,825, `cstring` -2, `cthread` +4 (layout), and
benchmarks `bench_calls` 185,573 -> 185,091, `bench_ctrl` 384,093 ->
374,724, `bench_int` 2,390,248 -> 2,373,806, `bench_mem` 69,879 -> 46,435,
`bench_long` unchanged. All 13 focused C py65 tests pass on peephole-built
tasks; default output with the flag off was rechecked byte-identical to the
pre-Step-15 compiler across all 28 task sources. No `tasks.json` entry opts
in yet, so pinned `v2.19-gos7` builds and gates are unchanged.

## 16. Page-aware code/data layout and final optimisation validation

**Goal:** turn byte-level wins into pool-page wins, finish the optimizer
integration and prepare the fork for regular use.

**Design direction:**

- Because GordonOS charges 256-byte code/data pages from the shared pool,
  optimize layout against page count: function/segment ordering, hot/cold
  splitting, page-boundary padding avoidance, RODATA/string placement and
  duplicate data merging. Evaluate whether ld65 needs per-function segment
  granularity or a compiler-generated layout hint.
- Measure per-task binary size, code pages, live pool pages, fixups, live lazy
  libraries and cycle counts; compare against both the V2.19 baseline
  (71,965 B total C binaries) and the master-fork base (70,079 B).
- Decide which optimizer features become default in the fork and which stay
  opt-in; update `tools/cc-build.py` flags, cl65 defaults and docs.
- Refresh the release workflow artifacts and `tools/cc65-binaries.json`
  hashes/version pins if the fork commit advances, and update docs,
  generated facts, budgets, goldens and REU images deliberately.
- Run the complete validation matrix before presenting the optimizer branch:
  fork compiler tests, all C builds, focused C py65 + full non-Prolog py65
  suites, `verify-all`, cycle ceilings, REU checks, reproducibility, and VICE
  suites only with explicit approval.

**Milestones:**

- [x] Measure page waste and evaluate layout/ordering improvements
- [x] Implement/validate page-aware layout changes in cc65/ld65 if worthwhile (evaluated: no reordering/alignment gain possible; targeted byte/page peepholes implemented instead)
- [x] Decide default vs opt-in optimizer flags and update cc65 build options (`gos-peephole` enabled for all 29 C entries)
- [x] Update docs, generated facts, baselines, goldens, REU images and release metadata
- [x] Rebuild prebuilt Linux/Windows (and macOS when published) archives if the fork commit advances (`v2.19-gos8`: Linux x64, Windows x64, macOS x64 published; macOS arm64 pending)
- [x] Run full validation matrix and record final baseline deltas and limitations (verify-all, full non-Prolog py65, focused C py65, reproducibility, smoke/REU/cycles; VICE remains opt-in/unrun)
- [x] Review/commit the fork and GordonOS integration as a releasable step (fork merged/released as `v2.19-gos8`; GordonOS commit on local unpushed branch `cc65-step15`)

**Results (Step 16):**

- **Page-waste audit:** before Step 16 the 28 C tasks used 235 code pages
  (code bytes 56,782) with 3,378 B of last-page headroom; to drop a page a task
  must save `code_bytes mod 256` bytes (for example `setpath` 13 B before
  `gos-peephole`, `cfs` 18 B, `csprm` 43 B, `alias` 52 B). Every segment in
  `cfg/gos.cfg` has alignment 1 and the GOS body is contiguous including
  zero-filled BSS, so function/segment ordering, hot/cold splitting or page
  padding cannot change `ceil(code_size/256)`; only byte reductions that cross
  a boundary save pages. This is recorded as the reason no ld65 per-function
  segment granularity or compiler layout hint was added.
- **Page-targeted passes:** `OptGosLocalHelpers` replaces repeated zero-int
  and `+= 1` local idioms with `zero2sp`/`inceqysp`/`inceq0sp` calls when a
  function has enough sites; `OptGosPointerStore` turns immediate pointer
  stores into `lda/ldx/ldy + jsr staxysp` when the original A/X/NZ results are
  dead. `libsrc/runtime/zero2sp.s` and `inceqsp.s` were added to `gos.lib`
  (now 402 members, 861,678 B) with `codeinfo.c` contracts and sim65 runtime
  tests.
- **Combined `--gos-peephole` result (now default):** C tasks 71,360 ->
  70,989 B (-371), code 56,782 -> 56,363 B (-419), fixups 3,677 -> 3,701
  (+24); code pages 235 -> 231 (-4: `csprm` 8->7, `alias` 18->17, `cfs`
  14->13, `setpath` 26->25) and 4 live pool pages saved (`csprm` 21->20,
  `alias` 35->34, `cfs` 31->30, `setpath` 56->55). Largest task reductions:
  `alias` -96 B, `setpath` -81 B, `csprm` -53 B, `csprdm1` -36 B, `hello`
  -33 B, `cfs` -24 B. Cycles: `hello` 112,752 -> 111,928 (-824), `csprdm1`
  4,080,774 -> 4,078,249 (-2,525), `csprdm2` 804,385 -> 803,825 (-560),
  `cstring` 104,041 -> 104,039, `cthread` 20,685 -> 20,689 (+4 layout),
  `grep` 8,024 -> 8,023, `setpath` 8,721 -> 8,722 (+1 layout); benchmarks
  `bench_calls` 185,573 -> 185,091, `bench_ctrl` 384,093 -> 374,724,
  `bench_int` 2,390,248 -> 2,373,806, `bench_mem` 69,879 -> 46,435,
  `bench_long` unchanged.
- **Release and integration:** fork PR #2 merged into `main` at `a2e4da4bf`,
  tagged `v2.19-gos8`; Linux x64, Windows x64 and macOS x64 archives
  published and hashed in `tools/cc65-binaries.json` (macOS arm64 pending);
  CI source/cache pins, bootstrap/check-toolchain/report-sizes/gen-doc-facts
  labels, docs, NOTICE/CHANGELOG and `tools/tasks.json` updated;
  `tools/codegen-baseline.json` (benchmarks now follow default `ccOpt`),
  `tools/hardening-baseline.json`, generated `docs/c.md` facts, smoke golden
  check and both tracked REU images refreshed. `docs/cc65-optimizations.md`
  explains the optimizer and option usage and links from the C guides.
- **Validation:** fork `test/gos` passes 18/18 (including sim65 runtime
  checks) and the retained suites pass (`test/val` has the pre-existing
  `float-const-convert.c` failure); all 13 focused C py65 tests pass;
  `verify-all.ps1 -SkipPy65 -SkipVice` passes (42 cycle ceilings, smoke
  goldens, REU layout/identity, budgets, docs facts, generated tree);
  the full non-Prolog py65 suite (60 tests: 59 run, `diff_relocated` skipped without `--base`) passes; two consecutive
  `build-tasks.ps1` runs produce identical `tasks-out/*.bin` hashes;
  `measure-codegen.py` reports no size or cycle regressions against the
  refreshed baseline; VICE suites remain opt-in and were not run.
- **Remaining limitations:** page count still rounds each task's contiguous
  body up to 256 B (3338 B of last-page headroom remains across the 28 tasks;
  ordering/alignment cannot reduce it); `--codesize 100` remains a
  size-versus-cycles experiment rather than a default; cross-unit
  inlining/LTO, interprocedural constant propagation, general tail-call/ABI
  changes, macOS arm64 release asset and optional float follow-ups remain
  deferred.

**Done when:** the optimized fork is reproducible, documented, passes the full
validation matrix, and its size/cycle gains are recorded against the V2.19 and
master-fork baselines.

## 17. Native C `float`/`double` support using `fp.lib` (deferred feature)

**Status:** implemented and released in `v2.19-gos7` (see Implementation results
below). Originally deferred until after sections 11, 12 and 14 established the
helper ABI and measurement/calling-convention base.

**Goal:** make C `float` a first-class compiler type whose runtime is backed by
`fp.lib` (`kFpCall`) instead of requiring explicit `gos_float`/`gos_fp_*`
calls, for a documented C subset using the EhBASIC floating-point format.

**Findings and design direction:**

- cc65 already has dormant floating-point scaffolding: the scanner recognizes
  `float`/`double` and floating literals, `T_FLOAT`/`T_DOUBLE` type nodes exist,
  `src/common/fp.c` implements constants with the host's IEEE `float`/`double`
  (and warns that it must match the target), and `sizeofarg(CF_FLOAT)` exists.
  Runtime support is deliberately disabled: `codegen.c` raises
  `Fatal("Floating point type is currently unsupported")`, `ArithmeticConvert`
  reports `"Floating point arithmetic not supported."`, and assignment,
  conversion, calls, comparisons and codegen assume integer/pointer types.
- `fp.lib` contract: 5-byte internal floats in ZP (`fac1` at `$AC-$B0`,
  `fac2` at `$B3-$B7`), 4-byte external format via `FLOAD`/`FSTORE`; one entry
  `kFpCall` with opcode in A; binary ops use `fac2 = left`, `fac1 = right`,
  result in `fac1`; `FP_CMP` mutates `fac2`; `FP_F2FX` returns only a 16-bit
  floor; errors return `C=1` with code in A; the library is eager (8 pages)
  and requires the task to declare `LIB_FP` and cover ZP `$90-$C5` (for example
  `cfp` uses `zpBase "$02"`, `zpLen "$C4"`). Its precision is EhBASIC's
  ~24-bit mantissa / about 7 decimal digits, not IEEE-754.
- Representation decision: the implementation chose the 4-byte external EhBASIC
  format (`[exp, signed m1, m2, m3]`, carried in EAX like `long`) with
  `sizeof(float) == sizeof(double) == 4`; `double` aliases `float`. The 5-byte
  internal `fac1` representation was rejected to save a byte per value and keep
  the `long`-style stack/register ABI; NaN/Inf/rounding-mode semantics are not
  available from `fp.lib`.
- Constant folding must use target-format software arithmetic in
  `src/common/fp.c` (or avoid folding where it cannot match), otherwise
  compile-time and runtime expressions can disagree.
- `fp.lib` has no 32-bit float-to-long conversion and `stdio.lib`/`sprintf`
  have no `%f` today; `gos_fp_to_str` is the initial formatting path. `%f` is
  included in this step as a task-local/gated formatter milestone (below):
  shared `stdio.lib`/`printf.s` stays integer-only unless a task opts into the
  float formatter, so tasks that never print floats do not pay LIB_FP, its
  `$90-$C5` ZP window or the eager 8-page library cost. The formatter must
  consume the 4-byte native float argument from the cdecl varargs stack,
  support flags/width/precision/sign for `%f` (truncated, not rounded),
  document fp.lib range/precision/no-NaN-Inf limitations, and defer `%e`/`%g`.

**Milestones:**

- [x] Decide and document the C float representation and ABI: 5-byte internal vs 4-byte external, `sizeof(float)`, `double` alias or rejection, argument/return/stack layout, and error semantics (`gos_err`, ignore, or abort)
- [x] Implement target-format arithmetic/conversion in `src/common/fp.c`/`fp.h` matching EhBASIC (size, encode/decode, add/sub/mul/div, compare, integer conversions) and use it for scanner literals/constant folding
- [x] Update front-end type rules (`datatype.c`, `assignment.c`, `expr.c`, `typeconv.c`): usual arithmetic conversions, mixed int/float promotions, casts, comparisons returning int, unary ops, compound assignment and `++`/`--`, and diagnostics for invalid `%`, bitwise, shifts, `switch` on float, etc.
- [x] Implement codegen for float constants, locals, static/global variables, arrays/struct fields, indirect pointers and static initialization (`initdata.c`)
- [x] Implement float expression generation: stack/temp spills because `fac1`/`fac2` are single shared scratch, helper calls for arithmetic, comparisons, conversions and boolean tests, and branch/conditional handling
- [x] Define and implement float function arguments and return values, nested/recursive calls, the calling-convention changes in `function.c`/calls and `sizeofarg`/stack pop
- [x] Add the compiler-callable runtime helper layer over `kFpCall`/FAC1/FAC2 (in `src/clib` and/or `gos.lib`, split into archive members) while temporarily keeping `gos_float` working as the reference/oracle; ensure helpers pull `LIB_FP` into `libMask` and validate the `$90-$C5` ZP window plus eager 8-page pool budget in `tools/cc-build.py`
- [x] Handle fp.lib limitations explicitly: divide-by-zero/overflow/domain error policy, floor-only `FP_F2FX` and long/unsigned conversion helpers, no IEEE NaN/Inf, `double` policy, no varargs initially, and `%f`/`gos_fp_to_str` formatting decision
- [x] Add tests for literals, rounding/edge/error cases, mixed conversions, nested expressions, locals/globals/arrays/structs/pointers, function args/returns/recursion, and static init against `fp.lib`/`gos_fp_*` reference results; include py65 runs and size/cycle/pool-budget measurements
- [x] Implement task-local, gated `%f` support in the C formatter (`printf`/`sprintf`/`snprintf`): consume a native 5-byte float vararg (with promotion policy), convert via fp.lib helpers, support flags/width/precision/sign/rounding and document range/error limitations; keep shared `stdio.lib` integer-only by default so non-float tasks do not inherit LIB_FP/ZP-window costs, and add a manifest/ccOpt or libraries gate for tasks that use it
- [x] Add `%f` tests for zero/negative/rounding/precision/width/overflow and ensure LIB_FP libMask plus `$90-$C5` ZP-window/pool budgets are charged only to float-formatting tasks
- [x] Migrate `src/c/cfp.c` (the only C task using `gos_float`) to native `float` with identical output and update `tests/py65/c_fp.py`
- [x] Retire the public `gos_float` / `gos_fp_*` API once native `float` is proven: remove the type from `gordonos_extra.h`, delete or internalise the `src/clib/fp.s`/`fpstr.s` wrappers, keep only the compiler runtime helpers (and a decimal formatting helper such as `gos_fp_to_str` adapted for native floats, or `%f` support if added), and check no C source, test or doc still references `gos_float`
- [x] Update `c.md`, `c-reference.md`, `c-vs-assembly.md`, `limitations.md`, `lib-fp.md`, `gordonos_extra.h` and fork `README.md`/`NOTICE`; refresh release pins/binaries if the fork commit advances
- [x] Measure code size/cycle cost, evaluate optimizer/helper inlining opportunities, and decide whether native float becomes default or opt-in

**Implementation results (done in Step 17):**

- Chosen representation: **4-byte external EhBASIC format** `[exp, signed m1, m2, m3]`
  (carried in EAX like `long`), not 5-byte internal. `float` and `double` are both 4
  bytes and alias; `sizeof(float) == sizeof(double) == 4`. Compile-time literals are
  emitted as raw literal-pool bytes; runtime helpers in the GordonOS repo
  (`src/clib/fphelpers.s`, `mathhelpers.s`, `math.c`, `fp_ftoa.c`) bridge to `fp.lib` via
  `_gos_kFpCall` and force `LIB_FP` into `libMask`.
- Implemented: literal/static/global/array/struct/pointer values, negative literals and
  negative integer constants to float, `+ - * /`, comparisons, mixed int/float arithmetic,
  `(int)` casts truncating toward zero, int/unsigned-int to float, compound assignment,
  `++`/`--`, `?:`, `&&`/`||`, function arguments/returns, and `<math.h>` (`fabs`, `floor`,
  `ceil`, `trunc`, `round`, `fmod`, `sqrt`, `exp`, `log`, `log10`, `pow`, `sin`, `cos`,
  `tan`, `asin`, `acos`, `atan`, `atan2`, `sinh`, `cosh`, `tanh`, constants).
- Explicit limitations documented: no `long`/`unsigned long` float conversions (compile
  diagnostic), no bitwise/shift/`%` on float (compile diagnostic), no NaN/Inf, `fp.lib`
  error codes are not propagated, `(int)` is limited to the 16-bit `FP_F2FX` range.
- `%f` implemented as task-local opt-in (`"float-printf"` in `tasks.json` `ccOpt`):
  task-local `printf.s`/`sprintf.s` compile with `FLOAT_PRINTF`, the task's `libc.s`
  omits the shared `_printf` alias, and `fp_ftoa.c` formats the magnitude; flags
  `- + space 0`, width and precision (default 6, truncated, capped at 20) work;
  `%e`/`%g` are not implemented and magnitudes clamp to 32767. Shared `stdio.lib` stays
  integer-only and unchanged.
- Migrated `cfp` to native `float` + `%f` with identical output (`15 pages` vs 9 before;
  task-local formatter + helper layer cost), updated `tests/py65/c_fp.py`,
  `tests/py65/c_runtime.py`/`c_runtime_probe.c`, and added `tests/py65/c_float.py` +
  `c_float_probe.c` covering arithmetic, signs, comparisons, conversions, arrays,
  structs, pointers, functions, compound/inc/dec, logic/ternary, `math.h`,
  `sprintf`/`snprintf` `%f`.
- Retired the public `gos_float`/`gos_fp_*` API: removed from `gordonos_extra.h`, deleted
  `src/clib/fp.s` and `src/clib/fpstr.s` and their `cc-build.py` entries; docs
  (`c.md`, `c-reference.md`, `lib-fp.md`, `limitations.md`, `c-vs-assembly.md`) and fork
  `README.md`/`NOTICE` updated.
- Release and pins: fork `strip-toolchain` pushed at `b37fbc255` and **`v2.19-gos7`**
  published (Linux x64, Windows x64; macOS x64/arm64 jobs cancelled/not published); source archive
  `09539f25...`, assets `0d1749...` / `7a6f27...` / macOS x64 pending pinned in
  `tools/cc65-binaries.json`, CI workflows and docs.
- Measurements and decisions: `tools/codegen-baseline.json` was deliberately
  re-baselined for the intended `cfp` growth (2,873 -> 4,553 B, 9 -> 15 code pages,
  24 -> 30 live pages) and C totals (69,680 -> 71,360 B; 55,362 -> 56,782 code bytes;
  3,547 -> 3,677 fixups). `measure-codegen.py` also refreshed the 13 task and 5 synthetic
  benchmark cycle baselines (unchanged); `cfp` cycles are not measured there because the
  default py65c trap set does not load fp.lib (covered by `tests/py65/c_fp.py`).
  Decision: native `float`/`double` are always available in the language when used;
  `%f` remains task-local opt-in via `float-printf`; `%f` formatting intentionally
  truncates (matching the old `gos_fp_to_str`) rather than rounding; `long`/`unsigned
  long` float conversions remain rejected with a compile diagnostic while 16-bit
  `unsigned int` conversions are supported and tested. Task-local `%f` adds about 6
  code pages for `cfp` (local printf copy + helper); no optimizer/inlining change was
  attempted in Step 17.
- Added `%f` edge-case and cost checks in `tests/py65/c_float.py` (zero, precision 0,
  truncation, clamp, space/zero flags, precision cap, float vararg, unsigned casts,
  minimal float task keeps LIB_FP without `float-printf` and small, and a ZP window
  missing `$90-$C5` is refused); refreshed README source tree and `docs/features.md`.
- Final validation: C py65 tests (including `c_float.py` and `c_fp.py`) pass; full py65
  suite passes after updating the stale `tests/py65/restore_stress.py` ctsk fixture
  expectation (ctsk is now 757 code bytes / 3 pages, was 4 pages); all source gates,
  kernel/task/REU builds, budget ratchet, generated docs facts, smoke golden, cycle
  ceilings (42 checked, 0 over) and VICE quick smoke pass (`verify-all -SkipPy65` green;
  full run had only that fixed fixture assertion).

**Done when:** the documented C subset using `float` compiles and runs on the
`gos` target through `fp.lib` (arithmetic, comparisons, conversions,
variables, functions) with passing tests, documented limitations and measured
size/cycle/ZP/pool costs; `double`, varargs and `printf("%f")` have explicit
status (with `%f` implemented for the documented task-local/gated path and
`%e`/`%g` either implemented or documented as deferred); `cfp` uses native
`float`; and the public `gos_float`/`gos_fp_*` API has been removed (or reduced
to the internal compiler runtime helper layer).


## 18. C thread and semaphore helpers (option 1)

Status: in progress on branch `thread-helpers` (GordonOS only; no fork
changes). This is the chosen lightweight option 1 from the threading review,
not POSIX `pthread.h`/`semaphore.h` compatibility: keep the existing
`gos_thread_*` runtime and add the missing C-level helpers over the kernel's
existing thread and semaphore primitives.

### Design

- Keep `gos_thread_spawn(void (*fn)(void))`, `gos_thread_join` and
  `gos_thread_kill`; children share the parent's code pages and globals, use
  four fixed 128-byte C stacks and have no TLS.
- Add `gos_thread_spawn_arg(int (*fn)(void *), void *arg)`: passes one
  pointer argument in `A/X` (cc65's single fastcall argument), returns a
  handle; the child's 16-bit return value is captured by the finish
  trampoline and returned by `gos_thread_join`. `gos_thread_spawn` children
  have no argument and join returns 0 for them.
- Add `gos_thread_self(void)`: returns the calling child's thread-table
  handle (0..3), or `-1` in the parent. Each entry stub records its own task
  slot (`SYS_GETTID`) before running the child so self is valid even if the
  child runs before the parent stores the spawned slot.
- Add C semaphore wrappers in `src/clib/sem.s` over syscalls 10/11:
  `gos_sem_init(index, count)` (plain atomic store to published `semCount` +
  clears `semOwner`), `gos_sem_wait(index)` and `gos_sem_signal(index)`. The
  wrappers reject indices outside 1..3 so index 0 (kernel screen lock) and
  out-of-range indices are never touched; wait has no timeout/try-wait, and
  counting/mutex semantics follow the kernel.
- Document explicitly that libc/stdio/malloc and the C runtime are not
  thread-safe: children must not call stdio, `malloc`/`free`, `exit`, or run
  overlays; shared mutable state must be owned by one thread or protected by
  a `gos_sem_*` semaphore. Keep the parent responsible for join/kill before
  `main` returns.
- Test coverage: extend `cthread` and `tests/py65/c_thread.py` (argument +
  return value, self in child and parent, semaphore wait/signal and guard
  indices), and teach `tools/py65c.py` syscalls 10/11 plus `semCount`/
  `semOwner` so the py65 tests exercise real blocking/yield behavior.

### Milestones

- [x] Add `gos_thread_spawn_arg`, `gos_thread_join` return value and
  `gos_thread_self` to `src/clib/thread.s` and `<gos.h>`; ensure finish stubs
  capture `A/X` and entry stubs record their task slot.
- [x] Add `src/clib/sem.s` wrappers and `<gos.h>` declarations; add `sem.s`
  to `tools/cc-build.py` `CLIB_SRCS`.
- [x] Emulate syscalls 10/11 in `tools/py65c.py` with blocking `semWait`
  retry/yield and published `semCount`/`semOwner` storage.
- [x] Extend `src/c/cthread.c` and `tests/py65/c_thread.py` for the new APIs
  and guards; verify at pages `$60` and `$70`.
- [x] Update `docs/c.md`, `docs/c-reference.md`, `docs/c-vs-assembly.md`,
  `docs/limitations.md`, README, generated doc facts, codegen/hardening
  baselines and REU images (`cthread` 6 -> 8 code pages, +584 code bytes;
  totals 70,989 -> 71,703 B; fixups 3,701 -> 3,766).
- [x] Run focused C py65 tests (`c_thread`, `c_demos`, `c_runtime`,
  `c_task_load`, `c_libmask`) and `verify-all.ps1 -SkipPy65 -SkipVice`;
  full non-Prolog suite and VICE not run. Commit on `thread-helpers` and open
  a PR.

**Done when:** C tasks can spawn a child with one pointer argument and read
its 16-bit result through `gos_thread_join`, query `gos_thread_self`, and
synchronise with `gos_sem_init`/`gos_sem_wait`/`gos_sem_signal`; guards keep
the screen lock untouched; py65 tests exercise the behavior; and the docs
clearly state the thread-safety and stdio/malloc limits of the runtime.
