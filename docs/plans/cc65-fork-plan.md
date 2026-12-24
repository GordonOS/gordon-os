# cc65 Fork, Strip and GordonOS Custom Target - Implementation Plan

Status: first-target base complete. Setup, strip (Section 4), `gos` target
config (Section 5.2), `cc-build.py` switch (Section 6.3), runtime/ABI checks
(Section 6.2), GordonOS wiring/pins/CI/docs (Section 7) and validation
(Section 8) are done, with focused C py65 tests and verify-all (non-py65/VICE)
passing; VICE and the full non-C py65 suite were not run. GordonOS branch
`cc65-fork` stays local until a releasable step is ready for a PR; fork work is
on pushed branch `strip-toolchain` (fork `main` still has only the notices).
Fork repo is `GordonOS/cc65GordonOS`, cloned at
`/home/gordon/gordonOS/cc65GordonOS`.

Checklist convention: tick an item only after it is implemented and tested.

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
- [ ] Confirm the working tree stays clean and changes stay scoped on `cc65-fork` through the first target
- [ ] Keep `cc65-fork` rebased on the latest `main` while local; regenerate derived outputs after rebasing
- [ ] Do not push `cc65-fork` until a releasable step is ready to open a PR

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
- [ ] Publish the macOS x64/arm64 release archives (workflow uses current `macos-15-intel`/`macos-15` labels; left for a later run)
- [x] Bootstrap supports prebuilt archives per OS/arch, local archive and `-FromSource` fallback (verified locally; macOS path falls back to source until its archive is published)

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
- [ ] Run optional VICE suites only when user asks/approves (not run)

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

## 10. After the base (next targets, not in scope here)

- [ ] **Direct GordonOS output format in ld65:** add `BINFMT_GOS` (`%O: format =
      gos`), emit the 256-byte task header, body, fixup table and sentinel from
      ld65's relocation data; remove three-link diff and image parsing; carry
      manifest metadata via config/defines or a small post-link packer.
- [ ] **Own the target runtime library:** prune `gos.lib` to what GordonOS uses
      and replace hot helpers/standard-library routines with GordonOS-optimised
      versions; align fixed ZP/runtime ABI with compiler work.
- [ ] **Optimiser target (speed + code size):** whole-program optimisation
      (cross-unit inlining, dead code/data elimination, constant propagation,
      string pooling), targeted 6502 passes/peepholes, calling-convention and
      zero-page usage improvements; measure each change on the C task suite and
      the `csprdm1`/`csprdm2` benchmarks.
