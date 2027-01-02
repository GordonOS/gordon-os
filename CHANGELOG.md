# Changelog

One version string ships in the kernel — `VERSION` in
[`src/kernel/kernel.inc`](src/kernel/kernel.inc), printed by the boot banner and by
`ver` — and every heading below names the string that machine prints. The release
rules (why the string is exactly six characters, how a tag is named, what has to be
in this file) are in
[development.md §5](docs/development.md#the-version-string-tags-and-the-changelog);
[`tools/check-version.py`](tools/check-version.py) is the gate that keeps this file,
the two READMEs and the kernel agreeing.

Latest release: `v1.2pr` — the thirty-seventh preview.

---

## v1.2pr — 2027-01-02 (preview release 37)

Documentation refresh and full-smoke timing fix. No kernel, ABI, C runtime,
library, REU-image or task binary behaviour changes; `ver` still prints
`v1.2pr`, `TASK_ABI` is **10**, kernel free space is **83 B across 29
pockets**, and the release-36 code/binary statistics remain current.

- **Documentation refresh (PR #48):** corrected stale C task and library sizes
  and counts across `README.md`, `docs/` and the binaries quick-start/README;
  updated IPC cooperative ownership/mailbox/C-wrapper descriptions, malloc/stdio
  descriptions, `hello`/C demo code-page rows, optimisation/roadmap figures and
  library call inventory (including the missing `dir.lib` section: 73 entries,
  378 call sites).
- **Smoke test timing (PR #47):** the full VICE smoke test now waits for the
  `GordonProlog` banner and the `X = 14.` answer instead of using fixed pauses,
  fixing the nightly failure on slower runners where query keys arrived while
  Prolog was still loading.
- **Validation:** `gen-doc-facts -Check`, `check-links`, `check-ascii`,
  `gen-file-tree -Check`, `check-version`, `verify-inventory-docs` and the
  smoke selfcheck pass.

## v1.2pr — 2026-12-28 (preview release 36)

Cooperative SEND/RECEIVE IPC in `ipc.lib`: channel ownership control sub-ops,
role enforcement, cooperative mailbox 0/1 convention and C wrappers. No
kernel, ABI, REU-format or `cc65GordonOS` change. `ver` still prints `v1.2pr`,
`TASK_ABI` is **10**, kernel free space is **83 B across 29 pockets**,
`ipc.lib` is **1,433 B / 6 pool pages / 58 fixups** (103 B page headroom), and
the 29 C task binaries total **103,783 B** (83,651 code, 6,325 fixups; 337
code pages). Only `cipc` changed among the shipped C tasks (**1,736 B / 1,300
code / 6 code pages / 89 fixups / 19 live pages**).

- **Ownership control sub-ops on `kIpcPost`:** `X = $E0 + code` claim,
  `$E8 + code` release (role 2 force-releases both roles), `$F0 + code` query
  owner pair into `kPtr` (codes 0-3 byte channels, 4-7 block channels; `$FF` =
  unclaimed). Claims are cooperative: explicit release before exit, or partner
  force-release after a peer is gone; no kernel death hook.
- **Role enforcement:** once a channel has a recorded producer/consumer, a
  wrong-role/task post or pick is refused (`C=1`, including a waiting pick
  immediately); unclaimed channels keep the original open behaviour.
- **Mailbox 0/1 convention:** block channel pairs (0,1)/(2,3) with client/server
  role claims and a 2-byte opcode/sequence header; cooperative release/reclaim.
- **C support:** `<gos.h>` adds `ipc_claim`, `ipc_release`, `ipc_owner` over the
  control sub-ops (task-local archive members, linked only when called);
  `<gordonos_extra.h>` adds channel/role/control constants and helper macros;
  `cipc` demonstrates claim/owner/release around its byte channel.
- **Tests/docs:** added `tests/py65/ipc_coop.py`; updated `docs/lib-ipc.md`,
  `docs/c-reference.md`, `docs/c.md`, `docs/features.md`, `tests/README.md`,
  generated memory-map facts and hardening/codegen baselines; trimmed
  `docs/future-improvements.md` §1 to the remaining kernel-side automatic
  cleanup / library semaphore / `SYS_RECV` work.

## v1.2pr — 2026-12-28 (preview release 35)

C `malloc`/`free` now suballocate small blocks from 256-byte `kMalloc` slabs
instead of consuming a whole page per call. `ver` still prints `v1.2pr`,
`TASK_ABI` is **10**, kernel free space is **83 B across 29 pockets**,
`stdio.lib` is unchanged at **1,530 B / 6 pool pages / 118 fixups**, and the
29 C task binaries total **103,320 B** (83,254 code, 6,292 fixups; 335 code
pages). Only `hello` changed among the shipped C tasks (`hello` now links the
task-local allocator: **1,943 B / 6 code pages / 103 fixups / 13 live pages**);
all other 28 C tasks are unchanged.

- **Slab suballocator**: requests of 1–253 bytes come from 254-byte block areas
  in 256-byte pages obtained from `kMalloc` one page at a time. A per-task
  first-fit free list reuses freed blocks and split remainders (minimum block 3
  bytes); `kMalloc(1)` is called only when no free block fits. Larger requests
  (254–65535 bytes) keep the page-granular `kMalloc`/`kFree` path (max 64
  pages).
- **Task-local runtime**: `src/clib/heap.s` is split into
  `rt_heap_malloc.o`/`rt_heap_free.o` in `clib.lib` and linked only when
  called, with 4 B task BSS in `heapvars.s`. Tasks that never call
  `malloc`/`free` carry none of it. The shared `stdio.lib` `kCrtMalloc`/
  `kCrtFree` entries remain unchanged as page-granular wrappers and are no
  longer C-bound (`src/clib/libc.spec` dropped `_malloc`/`_free`).
- **Tests**: added `tests/py65/c_malloc.py` and `c_malloc_probe.c` covering
  slab packing (10/20/50/150-byte allocations share one page), tiny
  `malloc(1)` free-list safety, reuse at the same address without `kMalloc`,
  250/253-byte slab requests, 254/600-byte page fallback, data integrity and
  kFree call boundaries.
- **Docs and baselines**: updated C docs/reference, stdio/library docs, test
  docs, generated facts, hardening size baseline and codegen cycle baseline.

## v1.2pr — 2026-12-27 (preview release 34)

C file I/O over the REU filesystem: task-local stdio hooks in `src/clib`
(no kernel, ABI, REU-format or `cc65GordonOS` change). `ver` still prints
`v1.2pr`, `TASK_ABI` is **10**, kernel free space is **83 B across 29
pockets**, and the 29 C task binaries total **102,804 B** (82,808 code,
6,257 fixups; 334 code pages; `grchess` 108 code pages / 115 live pool pages).

**Read-only flat stdio (Phase 1)**

- Connected cc65's `fopen(name, "r")`, `fread`, `fgets`, `fgetc`, `fseek`,
  `ftell`, `rewind`, `fclose`, and direct `open(name, O_RDONLY)`, `read`,
  `lseek`, `close` to `fsread.lib` for flat ASCII names of 1-11 characters
  (converted to screen codes at the shim boundary).
- Task-local fd table for fds 3..7 (`FOPEN_MAX = 8` including stdin/stdout/
  stderr), 5-byte `gos_file_record`, 16-bit position, mode flags. Missing
  files map to `ENOENT`, invalid names to `EINVAL`, no free fd to `EMFILE`,
  bad fd to `EBADF`.
- Console `_read`/`_write` preserve fds 0..2 and dispatch file fds through
  task-local handlers; a task that never links a file hook pulls no file code
  or FS libraries. The console-input task `cgets` carries the small `_read`
  dispatch branch (+63 code B, +10 fixups, same mask/pages).

**Fixed-size writes and sized extensions (Phase 2)**

- `fopen(name, "r+")` and direct `open(..., O_WRONLY|O_RDWR)` update an
  existing file in place within its fixed size via `fswrite.lib` `kReuWriteAt`;
  writes past capacity are all-or-nothing `ENOSPC`; read-only fd writes are
  `EBADF`.
- `<gosstdio.h>` extensions: `fopen_sized` (write-only create),
  `fopen_sized_rw` (sized `w+`), `fopen_sized_append` and
  `fopen_sized_append_rw` (fixed-capacity append with an explicit logical
  length `used`; creates or opens a matching physical size; append writes
  advance the logical end; reads/`SEEK_END` use it in `_rw`; reopen must pass
  the logical length again). Writes remain bounded by capacity; no truncate
  or resize.
- POSIX `"w"`/`"w+"`/`"a"`/`"a+"` through `fopen` are explicitly rejected with
  `EINVAL`; no delete/recreate or whole-file buffering.
- Write-only sized/append tasks derive only `LIB_FSWRITE` (record via resident
  `kReuFindFile`); `_rw` variants derive `LIB_FSREAD`+`LIB_FSWRITE`.

**Paths, mutations and directories (Phase 3)**

- Path-aware `<gosstdio.h>` extensions: `fopen_path`, `open_path` and
  `fopen_sized_path` / `fopen_sized_rw_path` / `fopen_sized_append_path` /
  `fopen_sized_append_rw_path` over `dir.lib` (`kDirOpenPath`,
  `kDirCreatePath`; components 1-11 chars, total path 31 chars). Flat hooks
  remain slash-rejecting so flat tasks keep lean masks.
- Standard `remove`, `rename` (flat names through `fswrite.lib`, path forms
  through `dir.lib`), `mkdir`, `rmdir`, `chdir`, `getcwd` (parent walk via
  `kReuDirEntry`, root `/`). Errors map dir/fswrite detail codes to `errno`.
- `LIB_DIR`/`LIB_FSWRITE`/`LIB_FSREAD` masks are derived automatically and
  loaded lazily.

**Tests, docs and cleanup (Phase 4)**

- Added `tests/py65/c_stdio.py`, `c_stdio_write.py`, `c_stdio_path.py` with
  C probes covering read-only streams, direct hooks, fixed-size sized/w+/append
  writes, path streams, mutations/directories, error cases and derived masks.
- Documented the APIs, mode-deviation table (`r`, `r+`, `w`, `w+`, `a`, `a+`),
  error mapping, naming/path rules, fd limits and per-function archive-member
  split in `docs/c.md`, `docs/c-reference.md` and `docs/cc65-optimizations.md`;
  refreshed C totals in `docs/c-vs-assembly.md`; removed the completed roadmap
  and plan entries.
- Updated `README.md` C feature summary to state native C `float`/`double`
  support and the GordonOS-optimised compiler flags/passes.
- Fixed all cc65 compile warnings and removed unnecessary prototype-only
  includes from the new C hook modules.

Validation: `c_stdio`, `c_stdio_write`, `c_stdio_path`, `c_task_load`,
`c_libmask`, `c_fsres`, `c_runtime` pass; `verify-all.ps1 -SkipPy65
-SkipVice` passes; VICE quick smoke matches the golden (78 lines); 42/42 cycle
ceilings; REU images and baselines refreshed.

---

## v1.2pr — 2026-12-27 (preview release 33)

ABI v10: the dynamic-library id space widens to 24 libraries with 3-byte
(24-bit) task masks. No new libraries and no split libraries ship in this
release: ids 0-15 are the existing libraries and ids 16-23 are reserved
descriptor slots for future work. `ver` still prints `v1.2pr`, `TASK_ABI` is
now **10**, kernel free space is **83 B across 29 pockets**, and the 29 C task
binaries remain **102,721 B** (82,745 code, 6,247 fixups; 334 code pages;
`grchess` is 108 code pages / 115 live pool pages).

**Toolchain pin**

- Released `cc65GordonOS` **`v2.19-gos12`** (commit `98f549566`) and pinned it
  in `tools/cc65-binaries.json`, CI source/cache keys, build/bootstrap scripts,
  `NOTICE`, README and C docs. Linux x64, Windows x64 and macOS x64 release
  archives are pinned; macOS arm64 remains the pinned-source fallback.
- The fork's `ld65 -t gos` linker output now writes the ABI v10 header:
  3-byte libMask at `+10..+12`, `name_len` at `+13`, name at `+14`, and
  `TASK_ABI` 10 at byte 255. All GOS containers are validated against the new
  layout by `test/gos/run.py` and `tools/check-task-headers.py`.

**ABI v10 header and toolchain plumbing**

- Task/library headers use the 3-byte little-endian `libMask` at `+10..+12`
  with `name_len` at `+13` and the name at `+14`; the fixup trailer is at
  `+14+name_len`. `TASK_ABI` is 10, so ABI 9 binaries are refused with loader
  error 14 (`? built for another gordonOS`).
- Updated all 73 assembly task/library headers, `gen-task-asm.ps1` and its
  generated fixup/assemble files, `dynParseHeader`/shell header copy, the C
  `ld65 -t gos` writer, `check-task-headers.py`, `check-pool-budget.ps1`,
  `report-sizes.py`, `cc-build.py`, `fuzz_host.py`, py65 tools and the
  header-sensitive test fixtures.
- `libMask` declarations, descriptor tables, generated C bindings
  (`LIB_RESERVED16`..`LIB_RESERVED23`) and docs now describe 24 ids; a task may
  declare bits 0-23 and the loader rejects/checks all three bytes.

**Kernel library manager**

- `MAX_LIBS` and `LIB_COUNT` are **24**; descriptor arrays are 24 bytes each
  at `$CD0C-$CD6B` and low runtime arrays start at `$186F`. To keep
  `LIB_CALLS = 84` (all 11 free call indices 73-83 intact), `taskLo`/`taskHi`
  moved into the `$E1C8` band spare, `dlPickRollByte` and `libNameReserved`
  occupy the new `$195F-$1976` pocket, and `gfxRowLutLo` stays anchored at
  `$1977` (all static LUT/font/taskShadow addresses unchanged).
- Loader masks are 3 bytes throughout (`dynTaskLibMaskLo/Hi/Top` at
  `$CD97/$1A13/$0AC8`): parse, ownership checks, registration/unwind, role
  release/retention, eager release/eviction, pre-evict roll masks and the
  release walk all handle the top byte. `dlLibRelease` reuses the existing
  `dleBitSet` helper. `kLibHold` keeps its 8-bit C/assembly contract: bits
  0-7 keep those libraries, ids 8-23 are always released and the stored mask
  bytes clear.
- Cycle ceilings for `dlEvict` were re-baselined (1996 -> 2007, 5078 -> 5089)
  for the extra mask byte.
- Note: `LIB_CALLS` remains the practical constraint (11 free indices); the
  new ids 16-23 are for a later library/split project.

**Tests, docs and images**

- Added `tests/py65/loader_mask24.py` covering a synthetic ABI v10 header with
  mask bits in the top byte, eager reference counts for ids 16/18, release,
  top-byte reload/evict handling and `kLibHold` top clear. Header tests,
  `abi_invariants`, `c_libmask`, `loader_fuzz`, `libhold_masks`, eviction,
  restore, C runtime and overlay tests pass.
- Updated memory map, kernel fragmentation, limitations, dynamic-libraries,
  kernel, architecture, relocatable-task and future-improvements docs;
  regenerated memory-map facts, README file tree and both REU images.
- Removed the completed ABI v10 plan from the repository.

---

## v1.2pr — 2026-12-27 (preview release 32)

Dynamic-loader and task-spawn fixes for the instance heap. `ver` still prints
`v1.2pr`, `TASK_ABI` is still **9**, kernel free space is **143 B across 34
pockets**, and the 29 C task binaries remain **102,721 B** (82,745 code, 6,247
fixups; 334 code pages; `grchess` is 108 code pages / 115 live pool pages).

**Loader error reporting**

- `dlSelfEvictedExit` now parks the loader error and caller task slot in the
  published `dlPendingErr`/`dlPendingSlot` before `dlRestore`. A load that
  evicts the shell and then fails (for example `spawnCore` instance heap full)
  used to restore the shell silently after `dlRestore` destroyed `kArg`; the
  shell's cold-restart path now reports and clears the pending error through
  `rfErr`, so `? instance heap full` and the other loader errors reach the
  screen. Added `tests/py65/loader_pending_error.py` and the VICE regression
  `tests/vice/loader-error.py` (fragmented heap with `run grchess` and
  `run prolog`).

**Instance buffer recycling**

- A zero-dataSize task (`gortris`) spawning into a slot that held a buffer
  (`grchess`, 255 bytes) used to clear the slot's data record without returning
  the buffer to the orphan free-list; the next large spawn then reported
  `? instance heap full` while the pool itself was unchanged. Zero-request
  spawns now route through `scPush`, with `scAfterPush` dispatching request 0
  to `scNoBuf` and nonzero requests to `scScan`. Added
  `tests/py65/spawn_buffer_reuse.py` covering the exact
  grchess -> gortris -> grchess allocator sequence.

**Other**

- `launch-vice.ps1` no longer forces `-sounddev dx`, so a normal VICE launch
  keeps the user's sound configuration.
- Updated the memory map, layout checks, hardening baseline, bug archive
  (#261, #262), programmer's guide and tests README; refreshed both REU images.

---

## v1.2pr — 2026-12-26 (preview release 31)

C runtime slimming (Phase 5) on `cc65GordonOS` **`v2.19-gos11`**: per-routine
dead stripping and runtime granularity. `ver` still prints `v1.2pr`, `TASK_ABI`
is still **9**, kernel free space is **167 B across 34 pockets**, and the 29 C
task binaries total **102,721 B** (82,745 code, 6,247 fixups; 334 code pages;
`grchess` is 108 code pages / 115 live pool pages, exactly filling the pool
with its 7 library pages).

**Toolchain pin**

- Released `cc65GordonOS` `v2.19-gos11` (commit `8f628578f`, binaries report
  `V2.19 - Git d8260a3a6`) and pinned it in `tools/cc65-binaries.json`, CI
  source/cache keys, build/bootstrap scripts, `NOTICE`, README and C docs.
  Linux x64, Windows x64 and macOS x64 release archives are pinned; macOS
  arm64 falls back to the pinned source archive until its archive is published.

**Runtime slimming**

- `ca65` places each `.proc` routine in a qualified `BASE__routine` segment for
  the `gos` target with fallthrough-safe switching; `ld65` adds segment
  reachability GC (`--gc-root SYMBOL` roots, overlay entry/import roots from
  `cc-build.py`) and drops unreachable routine segments before layout.
- Rebuilt `gos.lib` with per-routine segments; generic multi-export assembly
  splitting retained in `tools/cc-build.py`; hand-written `mathhelpers.s`,
  `fphelpers.s`, `sprintf.s` wrappers and `thread.s` public helpers use `.proc`
  scopes so unused entries are dropped.
- Current C task totals: **105,547 -> 102,721 B** binaries, **85,325 -> 82,745 B**
  code, **6,370 -> 6,247** fixups, **344 -> 334** code pages. Notable tasks:
  `sum` -1,148 B / 4 pages, `hex` -1,020 B / 3 pages, `cfp` -175 B / 1 page,
  `grchess` -265 B, `grep`/`wc` -107 B each. `stdio.lib` unchanged.
- Docs: `docs/cc65-optimizations.md` documents per-routine GC and current state
  without historical narrative; `docs/c-vs-assembly.md` numbers refreshed;
  `docs/future-improvements.md` O10 records ABI-gated future granularity work
  (including `stdio.lib` splitting); completed runtime-slim plan removed.
- Validation: focused C py65 tests, overlay/loader/ABI/restore tests,
  `verify-all.ps1 -SkipPy65 -SkipVice`, fork suites and fuzz harness pass.

---

## v1.2pr — 2026-12-26 (preview release 30)

C compiler/runtime optimisation round 3 on `cc65GordonOS` **`v2.19-gos10`**.
`ver` still prints `v1.2pr`, `TASK_ABI` is still **9**, kernel free space is
**167 B across 34 pockets**, and the 29 C task binaries total **105,547 B**
(85,325 code, 6,370 fixups; 344 code pages; `grchess` is 108 code pages / 115
live pool pages, exactly filling the pool with its 7 library pages).

**Toolchain pin**

- Released `cc65GordonOS` `v2.19-gos10` (commit `7bd5ca7a9`, binaries report
  `V2.19 - Git d8260a3a6`) and pinned it in `tools/cc65-binaries.json`, CI
  source/cache keys, build/bootstrap scripts, `NOTICE`, README and C docs.
  Linux x64, Windows x64 and macOS x64 release archives are pinned; macOS
  arm64 falls back to the pinned source archive until its archive is published.
- `--gos-peephole` remains off by default in the compiler; default code paths
  are unchanged.

**Optimiser and tests**

- Differential fuzz/regression harness (`test/gos/check-fuzz.py`) wired into
  `test/gos`, with fixed regression seeds and fixes for stack/ZP store-load
  forwarding (`10047`), flag-safe `AdjustStackOffset` (`4044`), label moves
  (`3044`) and frame-opt push side effects (`2009`).
- Conservative stack/ZP store-load forwarding and dead stack-store
  elimination; 16-bit and 32-bit constant multiply NAF strength reduction;
  broadened constant division/modulo decomposition and 32-bit division
  leading-zero skip; CFG-aware branch folding, unreachable-block elimination
  (`OptGosDeadBlocks`), and tail-return cleanup (`OptGosTailReturn`).
- `check-peephole.py` expanded to **26/26** checks; `check-whole-program.py`
  **6/6**; fixed-seed/random fuzz runs pass; fork suites
  `asm`/`ref`/`err`/`standard`/`standard_err`/`misc`/`todo`/`gos` pass.
- Added `tests/bench/bench_text.c` (decimal conversion, string length/compare/
  hash) to `measure-codegen.py`; refreshed baselines and REU images.

**Documentation**

- Updated `docs/cc65-optimizations.md`, `docs/development.md`,
  `docs/future-improvements.md`, README, `NOTICE` and generated doc facts;
  removed the completed round-3 plan and kept the deferred generic
  runtime/library slimming plan in `docs/plans/c-runtime-slim-plan.md`.

---

## v1.2pr — 2026-12-26 (preview release 29)

C compiler/runtime optimisation round 2 on `cc65GordonOS` **`v2.19-gos9`**.
`ver` still prints `v1.2pr`, `TASK_ABI` is still **9**, kernel free space is
**167 B across 34 pockets**, and the 29 C task binaries total **105,567 B**
(85,345 code, 6,370 fixups; 344 code pages; `grchess` is 108 code pages / 115
live pool pages, exactly filling the pool with its 7 library pages).

**Toolchain pin**

- Released `cc65GordonOS` `v2.19-gos9` (commit `c057c1837`, binaries report
  `V2.19 - Git d8260a3a6`) and pinned it in `tools/cc65-binaries.json`, CI
  source/cache keys, build/bootstrap scripts, `NOTICE`, README and C docs.
  Linux x64 and Windows x64 release archives are pinned; macOS x64/arm64 jobs
  timed out in the release runner queue and fall back to the pinned source
  archive until their archives are published.
- `--gos-peephole` remains off by default in the compiler; default code paths
  are unchanged.

**Optimisations**

- **Constant division and modulo strength reduction** for unsigned and signed
  constants 2..255: byte-wise unrolled `gos_div8`/`gos_mod8`/`udiv*`/`umod*`
  and `sdiv*`/`smod*` helpers, remainder-only 16-bit decomposition and compact
  16-bit `Q*H + floor((R*H+L)/d)` sequences.
- **Stack/call helper work:** inline constant local `+=`/`-=` updates under
  `--gos-peephole`, zero/fixed-offset stack-helper peepholes (`addeq0sp`,
  `subeq0sp`, `stax0sp`, `ldax0sp`, `pushw0sp`), zero-extended `pushax` ->
  `pusha0`, and known Y results for `addeq`/`subeq` helpers.
- **Multiply helpers:** fully unrolled 16x16 `mul.s` loop and four-way
  unrolled 8x16/8x8 `mul8.s` loops; `mul8x16a` callers use the matching
  two-group count.
- **Measured benchmark gains** vs baseline: `bench_long` 1,446,371 ->
  **706,633** (-51.1%), `bench_int` 2,373,806 -> **1,734,663** (-26.9%),
  `bench_ctrl` 374,724 -> **309,026** (-17.5%), `bench_calls` 185,091 ->
  **179,384** (-3.1%), `bench_mem` 46,435 -> **43,841** (-5.6%). Sprite demos
  (`csprdm1`/`csprdm2`) are unchanged.
- **Tests:** `check-peephole.py` expanded to 22 checks (constant/signed/negative
  division and modulo, stack arithmetic, dynamic multiply), all pass on sim65;
  `measure-codegen.py` reports no regressions; `verify-all.ps1 -SkipPy65
  -SkipVice` and focused py65 C tests pass.

**Documentation and baselines**

- Updated `docs/cc65-optimizations.md`, `docs/c.md`, `docs/c-reference.md`,
  `docs/c-vs-assembly.md`, `docs/future-improvements.md` (refreshed O10
  roadmap), README and generated doc facts; removed the completed round-2
  plan; refreshed codegen/hardening baselines and both REU images. `grchess`
  scroller credit line shortened to keep its 108-page budget.

---



## v1.2pr — 2026-12-25 (preview release 28)

**GordonChess** (`grchess`): a port of the public-domain `cc65-Chess` engine
(Stefan Wessels; Unlicense) to the GordonOS custom-glyph text layer. `ver`
still prints `v1.2pr`, `TASK_ABI` is still **9**, kernel free space is **167 B
across 34 pockets**, and the 29 C task binaries total **105,039 B** (84,585
code, 6,486 fixups; `grchess` is 108 code pages / 115 live pool pages, exactly
filling the pool with its 7 library pages).

**GordonChess task**

- Added `grchess.tsk`: an 8x8 board drawn as 4x3 blocks of 8-byte cell glyphs
  through `kPrintGlyphAt` (84 deduplicated piece glyphs in `pieces.c`), menus,
  labels and move log through `kPrintCharAt`/`kSetTextColor`; no `gfx.lib`
  and no `stdio.lib` (local `_gos_sys`/`grSpriteSheet` shims in `gosshim.s`).
- Split the UI/board logic into three REU overlays in `grchess.ovl` through
  `overlay.lib` (board/log/messages, welcome/menu, board logic) with a
  2,304-byte window; the 128-entry undo/redo ring lives in the task's 4 KB REU
  workspace (`kReuToC64`/`kReuFromC64`).
- Added Commodore 1351 mouse play with a two-sprite `pointer.spr` arrow
  (`sprite.lib`/`mouse.lib`, VIC window offset 24/50), pixel-based pointer
  tracking, menu hover selection, left-click select/move and right-click =
  RUN/STOP; keyboard play remains complete and no joystick is used.
- Four AI levels (Very Easy 3/400, Easy 4/1,200, Harder 5/18,000, Very Hard
  6/65,000), iterative-deepening alpha-beta with quiescence and opening book.
- Search runs on a 1 KB alternate C stack in the idle tail of the overlay
  window (`_grRunSearchOnAltStack`) because the 255-byte instance stack was
  measured at 224/255 B at Very Easy; the overwritten overlay bytes are saved
  to and restored from REU workspace offset 2048. Search polls the UI every
  node (mouse hardware read stays frame-throttled) for a smooth pointer.
- Escape/right-click during the AI turn returns to the menu; Resume continues
  the AI's interrupted search (fixed the terminal-outcome test that clobbered
  `gUserMode` to both human, and Resume no longer asks for a skill level).
  Confirmed Quit exits on the first attempt; the menu scroller runs at 20
  frames per character.
- Added `docs/grchess.md` and real VICE screenshots `docs/img/grchess-menu.png`
  and `grchess-play.png`; linked from README, features, games and quick-start;
  added the NOTICE acknowledgement and upstream provenance/licence files.
- Added `tests/py65/grchess.py` (12 checks: glyph board, keyboard and mouse
  games, pointer sprite, menu hover, right-click menu, first-attempt quit, AI
  resume, REU undo ring, Very Easy reply) and refreshed py65 harness support,
  baselines, generated doc facts/file tree and both REU images.
- Validation: focused C py65 tests (`grchess`, `c_libmask`, `c_overlay`,
  `c_task_load`, `c_runtime`) and `verify-all.ps1 -SkipPy65 -SkipVice` pass;
  keyboard, mouse, menus, interrupt/resume and quit were playtested in VICE.

---

## v1.2pr — 2026-12-25 (preview release 27)

C thread and semaphore helpers (option 1): the lightweight C-level API over the
kernel's existing thread and semaphore primitives, without claiming POSIX
`pthread.h`/`semaphore.h` compatibility. `ver` still prints `v1.2pr`,
`TASK_ABI` is still **9**, kernel free space is **167 B across 34 pockets**,
and the 28 C task binaries total **71,703 B** (56,947 code, 3,766 fixups;
`cthread` 6 -> 8 code pages).

**C runtime and documentation**

- Added `gos_thread_spawn_arg(int (*fn)(void *), void *arg)`: one pointer
  argument in `A/X`, with the child's 16-bit result returned by
  `gos_thread_join` (`0` for `gos_thread_spawn` or invalid/already-reaped
  handles). `gos_thread_self()` returns the calling child's handle `0..3`, or
  `-1` in the parent; each entry stub records its own task slot.
- Added `src/clib/sem.s` with `gos_sem_init`, `gos_sem_wait` and
  `gos_sem_signal` over `SYS_SEMWAIT`/`SYS_SEMSIGNAL` (syscalls 10/11),
  guarding indices `1..3` so index `0` (the screen lock) is never touched;
  blocking wait has no timeout or try-wait.
- Refactored `thread.s` entry/finish stubs into shared trampolines and added
  new tests in `cthread` / `tests/py65/c_thread.py` for argument/return,
  `gos_thread_self`, semaphore wait/signal and out-of-range guards at pages
  `$60` and `$70`; `tools/py65c.py` now emulates semaphores with blocking
  `semWait` retry/yield and `semCount`/`semOwner`.
- Documented the helpers and the explicit thread-safety rule (stdio,
  `printf`/`sprintf`, `malloc`/`free` and `errno` are not thread-safe; lock
  shared state with `gos_sem_*` or keep it in the parent) in `docs/c.md`,
  `docs/c-reference.md`, `docs/c-vs-assembly.md`, `docs/limitations.md` and
  `README.md`; refreshed baselines, generated doc facts, file tree and both
  REU images.
- Defined `__fastcall__=` in `.vscode/c_cpp_properties.json` for IntelliSense,
  removing the spurious `expected a ';'` header diagnostics from the IDE
  C/C++ parser (cc65 itself accepts the keyword).
- Validation: `verify-all.ps1 -SkipPy65 -SkipVice` and focused C py65 tests
  (`c_thread`, `c_demos`, `c_runtime`, `c_task_load`, `c_libmask`) pass; full
  non-Prolog py65 suite and VICE were not run.

---

## v1.2pr — 2026-12-25 (preview release 26)

cc65GordonOS `v2.19-gos8` and the Step 16 optimizer/layout pass: the fork's
`--gos-peephole` group is now enabled for all 29 C manifest entries. `ver`
still prints `v1.2pr`, `TASK_ABI` is still **9**, kernel free space is **167 B
across 34 pockets**, and the 28 C task binaries total **70,989 B** (56,363 code,
3,701 fixups; 231 code pages, 4 fewer live pool pages).

**Fork and compiler**

- Released `cc65GordonOS` `v2.19-gos8` (commit `a2e4da4bf`, binaries report
  `V2.19 - Git d8260a3a6`) with prebuilt Linux x64, Windows x64 and macOS x64
  archives (macOS arm64 remains unbuilt/fallback); updated
  `tools/cc65-binaries.json`, CI source pins, bootstrap, toolchain checks and
  docs. `gos.lib` now has 402 members (861,678 B), adding `zero2sp` and
  `inceqsp`.
- Added the `--gos-peephole` optimizer group: helper register-result tracking,
  late duplicate/unused/transfer/store cleanup, dead `ora #$00`, store-load,
  dead-transfer, constant multiply NAF strength reduction and `% +/-1`
  folding, whole-program `strlen`/`strcpy`/`memcpy`/`memset` inlining, unused
  parameter-frame/wrapper tail-return cleanup, local zero-init/`+= 1` helper
  calls (`zero2sp`, `inceqysp`, `inceq0sp`) and immediate pointer stack stores
  via `staxysp`.
- Page-aware layout measurement showed all segments are alignment-1 and
  contiguous (including zero-filled BSS), so reordering/alignment cannot lower
  `ceil(code_size/256)`; targeted byte reduction crossed four page boundaries:
  `csprm` 8 -> 7 code pages, `alias` 18 -> 17, `cfs` 14 -> 13 and `setpath`
  26 -> 25 (4 live pool pages saved). Largest task reductions: `alias` -96 B,
  `setpath` -81 B, `csprm` -53 B, `csprdm1` -36 B, `hello` -33 B, `cfs`
  -24 B. Cycles improve in `hello` (-824) and `csprdm1` (-2,525); synthetic
  benchmarks also improve (`bench_calls` -482, `bench_ctrl` -9,369, `bench_int`
  -16,442, `bench_mem` -23,444; `bench_long` unchanged).
- Added the `docs/cc65-optimizations.md` guide (linked from `c.md`,
  `c-reference.md`, `c-vs-assembly.md` and the README docs table); refreshed
  `tools/codegen-baseline.json`, `tools/hardening-baseline.json`, generated doc
  facts, `tools/measure-codegen.py` (benchmarks follow default `ccOpt`),
  the smoke golden and both REU images.
- Validation: fork `test/gos` passes 18/18 peephole checks (including sim65
  runtime tests) and the other retained suites pass (`test/val` retains the
  pre-existing `float-const-convert.c` failure from native float); all 13
  focused C py65 tests pass on the new default build; verify-all (non-VICE)
  and the broader non-Prolog py65 suite pass; VICE suites remain opt-in.

---

## v1.2pr — 2026-12-25 (preview release 25)

cc65 fork integration: the C toolchain now builds on the stripped
`GordonOS/cc65GordonOS` fork (release `v2.19-gos7`, commit `b37fbc255`;
binaries report `V2.19 - Git d8260a3a6`), with direct GOS output, optimizer
options and native C `float`/`double`. `ver` still prints `v1.2pr`,
`TASK_ABI` is still **9**, kernel free space is **167 B across 34 pockets**,
and the C runtime totals **71,360 B** across 28 tasks; `stdio.lib` remains
1,530 B / 6 pages / 118 fixups.

**cc65 fork and build**

- Added the stripped GordonOS cc65 fork target support: `-t gos` with
  `cfg/gos.cfg`, owned `libsrc/gos` / `lib/gos.lib` (pruned from 506 to 400
  archive members, 859,303 B), and the `ld65 -t gos` direct 256-byte GOS output
  format for tasks, C libraries and C overlays. Removed the legacy three-link
  map-packing derivation; all C manifest entries build directly with identical
  output to the former oracle.
- Toolchain bootstrap and pins now use prebuilt `cc65GordonOS` release archives
  (`v2.19-gos7`, Linux x64 and Windows x64 published; macOS x64/arm64 build in
  the release workflow when available, with source fallback), including
  `tools/cc65-binaries.json`, CI source pins and cross-platform docs.
- Per-task `ccOpt` in `tools/tasks.json` selects `whole-program` dead static
  data elimination and `gos-stack-opt` fastcall stack-reload elimination for all
  29 C entries; C binaries were 70,078 B before native float and are 71,360 B
  after `cfp`'s task-local formatter, with code/fixup totals re-baselined.
- Native C `float`/`double` now work over `fp.lib`'s 4-byte EhBASIC format
  (about 7 decimal digits; `double` aliases `float`): literals, static/global
  initializers, arrays/structs/pointers, `+ - * /`, comparisons, int/unsigned
  casts, compound assignment, `++`/`--`, `?:`, `&&`/`||`, and function
  arguments/returns. Added `<math.h>` (`fabs`, `floor`, `ceil`, `trunc`, `round`,
  `fmod`, `sqrt`, `exp`, `log`, `log10`, `pow`, `sin`, `cos`, `tan`, `asin`,
  `acos`, `atan`, `atan2`, `sinh`, `cosh`, `tanh`) and compiler runtime helpers
  (`fphelpers.s`, `mathhelpers.s`, `math.c`, `fp_ftoa.c`); `LIB_FP` and the
  `$90-$C5` ZP window are derived/checked automatically.
- Task-local opt-in `%f` formatting (`"float-printf"` in `ccOpt`) for
  `printf`/`sprintf`/`snprintf`, with `- + space 0` flags, width and precision
  (default 6, truncated, capped at 20); shared `stdio.lib` stays integer-only.
  `cfp` migrated to native `float` + `%f` (4,553 B / 15 code pages / 30 live
  pages) with identical output; the public `gos_float`/`gos_fp_*` API and its
  `fp.s`/`fpstr.s` wrappers were removed.
- Added broad codegen size/cycle measurement (`tools/measure-codegen.py`,
  `tools/codegen-baseline.json`, `tests/bench/`), updated hardening baseline,
  generated docs facts, README source tree and `docs/features.md`.
- Tests: added `tests/py65/c_float.py` / `c_float_probe.c` (arithmetic, signs,
  comparisons, conversions, aggregates, functions, math, unsigned casts, `%f`
  edge cases and build-cost/ZP gates); updated `c_fp.py`, `c_runtime.py`,
  `c_libdecls`/docs and the stale `restore_stress.py` `ctsk` 3-page fixture;
  VS Code IntelliSense include paths include `../cc65GordonOS/include` and
  `asminc`. Both REU images re-seeded.

---

## v1.2pr — 2026-12-24 (preview release 24)

Text handling across the shell, editor and C utilities. `ver` still prints
`v1.2pr`, `TASK_ABI` is still **9**, kernel free space is **167 B across 34
pockets**, and the C runtime totals **71,965 B** across 28 tasks.

**Editor and text commands**

- `edit` detects plain ASCII LF text and screen-coded CR+NUL text from the
  contents, edits both as screen codes, and saves back in the detected format.
  An optional second argument (`edit notes ascii`) starts a new file in ASCII
  mode; existing files keep their detected format. The status size accounts for
  the active terminator, ASCII in-place saves space-fill the tail, the filename
  field is cleared after the first argument, and paste-size checks use the
  format's line terminator. The editor is 13,339 B / 53 code pages (78 pool
  pages, margin 37).
- `type` detects both text formats and prints ASCII lower-case and LF correctly;
  RUN/STOP stops a long output.
- `more`, `manual`, `grep` and `wc` use the shared C text decoder for ASCII and
  screen-coded text (`wc` reports decoded lines/words and raw file bytes).
  `sum` and `hex` operate on raw bytes. `hex` dumps 8 bytes per 39-column line,
  pauses every 22 lines with `-- more --`, advances on space and exits on
  `q`/RUN/STOP.
- `dir` stops single, wide and paged listings on RUN/STOP; `type` checks
  RUN/STOP during output.
- New C runtime helpers in `src/clib/waitkey.s` (`gos_wait_any_key` and
  `gos_poll_break`) read the keyboard ring for command tasks that do not own
  keyboard focus; `more`/`manual` paging keys work as a result.
- `shell.cfg` is seeded space-padded to its fixed 64 bytes so `type shell.cfg`
  shows the aliases without trailing blank lines.
- Tests `tests/vice/edit-ascii.py` and `tests/vice/type-ascii.py`, updated py65
  text-utility tests, refreshed documentation, generated facts and baseline,
  and re-seeded REU images.

---

## v1.2pr — 2026-12-24 (preview release 23)

Everything since `v1.2-preview-20`: a directory filesystem with paths, per-task
working directories, a `path.cfg` search path, folder-aware shell commands and
applications, and folder tools on the host. `ver` still prints `v1.2pr`,
`TASK_ABI` is still **9**, kernel free space is **167 B across 34 pockets**,
and `dir.lib` (15) is 3,292 B / 13 pages.

**REU filesystem v2 and directory library**

- Directory entries use flags bit 4 (`DIR`), parent slots at bytes `+22/+23`,
  and version byte 2 at slot 0; root stays slot 0 and the v1 unique-basename rule
  remains.
- Lazy `dir.lib` (id 15, 13 pages) provides path resolving, `mkdir`/`rmdir`,
  per-task cwd, path split/open/create/rename and ordered `path.cfg` lookup;
  the kernel keeps all nine directory entries bound for C tasks.
- Root `path.cfg` lists the search folders (`/gordonos`, `/music`, `/pics`,
  `/fonts`, `/anim`, `/prolog`, `/basic`, `/docs`); `setpath` lists, replaces,
  adds, removes or clears entries. Read lookups check cwd, `path.cfg` in order,
  then the flat unique-name fallback; mutations never search PATH.
- `compact`, `format`, `fsinfo` and `fstest` understand directory entries,
  parent links, directory tombstones and `path.cfg`; `format` resets every task
  cwd to root.

**Shell and commands**

- New `.com` commands: `mkdir`, `rmdir`, `cd`, `pwd` and `setpath`; the prompt
  shows the cwd (`/>`, `/music>`), and each shell has its own cwd while spawned
  tasks inherit a snapshot (thread children included through `spawnCore`).
- `dir` defaults to the cwd, shows virtual `.`/`..` rows and `d` directory rows;
  `.` and `..` resolve in all path operands. `attrib`, `del`, `copy`, `rename`,
  `type`, `more`, `hex`, `grep`, `wc`, `sum` and `manual` accept paths; `del`
  refuses directories and `rename` moves files/directories with cycle checks.
- Seeded assets move into folders: tasks, libraries, overlays, messages and
  batches in `/gordonos`; music in `/music`; pictures/sprites/banners/UI in
  `/pics`; fonts and `fonts.map` in `/fonts`; animation in `/anim`; samples in
  `/prolog` and `/basic`; the manual in `/docs`. Root keeps `path.cfg`,
  `shell.cfg`, `buildid` and hidden program work files.
- BASIC saves `.bas` programs under `/basic` (created if missing); hidden work
  files stay at the root. Saving apps (`edit`, `musedit`, `grpaint`, Prolog
  output/`save`, `gortris`/`grknoid` hi scores) create new/recreated files in
  the task cwd, so starting from the file's folder keeps a growing save there.

**Editor and host tools**

- `edit`: a full line at the 65,535-byte limit now refuses the key with cursor,
  undo history and document unchanged; cascades pre-append new lines; failed
  clipboard growth clears its capacity and deletes half-made files. `edit` is
  12,931 B / 51 code pages (76 pool pages, margin 39).
- `reufs.py` and `reufs-gui.py`: folder navigation, path display, new folder,
  recursive import/export, all nine directory C bindings documented, and
  automatic `.pl` conversion between host ASCII and Prolog screen-code text
  (mapped font glyphs and CR+NUL lines) on transfer; CLI `put --name` keeps
  directory paths.
- Documentation, manual, README file tree and shell-visible screenshots
  refreshed for folders, paths and saving; shell-visible screenshots use CRT
  emulation off.

**Verification**

- `verify-all.ps1 -SkipPy65 -SkipVice`, budget ratchet, generated facts/tree,
  call inventories, cycle ceilings, `reufs.py selftest` (89 checks), the
  non-Prolog py65 suite, VICE directory/basic-folder/edit-folder/shell-config
  suites and the quick/full VICE smoke goldens pass.

---

## v1.2pr — 2026-12-23 (preview release 22)

Everything since `v1.2-preview-19`: roadmap phases 0-3 merged, including
diagnostics tasks, C text utilities and shell improvements. `ver` still prints
`v1.2pr`, `TASK_ABI` is still **9**, kernel free space remains 273 B across 34
pockets, and `stdio.lib` remains 1,530 B / 6 pages.

**Diagnostics and text utilities**

- `crash.com` shows and consumes the pending BRK crash record; `poolchk.com`
  audits `poolBitmap` against task, program-RAM, malloc and library tables and
  reports mismatches and free-run fragmentation.
- `more.com`, `manual.com`, `hex.com`, `grep.com`, `wc.com` and `sum.com` are
  C `.com` utilities; `manual.txt` is seeded in the REU image.
- C task count is now 27, total 57,125 B; budgets, generated facts and docs
  track the new tasks.

**Shell and roadmap**

- `pool`, `fsinfo` and `alias` are `.com` command tasks; the shell stays at
  17 code pages so Prolog's 39-page contiguous allocation fits.
- `shell.cfg` is writable ASCII in the REU filesystem; the shell scans it
  directly from its 64-byte config buffer with no fixed alias-count limit.
  Defaults are `ls=dir`, `lsh=dir -h` and `ll=dir /w`; `dir` accepts `-h`
  as well as `/h`.
- `alias.com` lists, adds and updates aliases on the fly; changes apply at the
  next prompt.
- `runbatch` supports two arguments via `$1` and `$2`; `args.bat` is seeded
  as an example.
- [`docs/shell.md`](docs/shell.md) documents the shell in detail.
- Prolog init-overlay allocation failures print `? no memory - press a key`
  instead of exiting silently.
- The roadmap plan now contains only remaining work, renumbered Phases 1-4.

**Verification**

- `verify-all.ps1 -SkipPy65 -SkipVice`, budget ratchet, generated facts/tree,
  call inventories, cycle ceilings and the focused py65 tests pass.
- Quick and full VICE smoke goldens were refreshed; Prolog starts, answers
  `X is 2 + 3 * 4.` with `X = 14.`, and halts in the full smoke.

---

## v1.2pr — 2026-12-23 (preview release 21)

Everything since `v1.2-preview-18`: the EhBASIC REU bank-start fix, the future
feature roadmap plan, and the generated README source layout and file tree.
`ver` still prints `v1.2pr`, `TASK_ABI` is still **9**, kernel free space remains
273 B across 34 pockets, and `stdio.lib` remains 1,530 B.

**EhBASIC REU fix**

- `fillBlock` now handles a fill beginning at an exact REU bank start (`$0000`):
  the 16-bit bank-remain calculation previously produced zero, causing
  `kReuFillReu` to treat the length as 64 KB and `fillBlock` to loop forever.
  The zero-room case now means a full 64 KB bank and the fill completes across
  normal bank ends and the >512 KB bank 7-to-8 step.
- `tests/py65/basic_fill_block.py` covers bank starts, 64 KB crossings, the
  >512 KB step and multi-chunk fills; the REU programming guide and build
  documentation were updated; both REU images were re-seeded. `basic` code is
  now 15,868 B (4 B before a 63rd page), still 62 code pages.
- task build, REU checks, source/doc gates, cycle ceilings and the local
  verification wrapper pass.

**Roadmap and documentation**

- `docs/plans/future-features.md` records the phased, kernel-safe feature
  roadmap, linked from `docs/development.md`.
- `tools/gen-file-tree.py` maintains README's generated Source Layout table and
  tracked directory tree; its `-Check` gate runs in `gates.yml` (Ubuntu and
  Windows), `tools/verify-all.ps1` and the VS Code test adapter.
- Roadmap correction: shell up/down history and left-arrow completion already
  ship and are documented as existing behavior.

---

## v1.2pr — 2026-12-23 (preview release 20)

Everything since `v1.2-preview-17`: maintainability and hardening work across the build,
documentation, tests and developer tooling, plus a `kLibHold` mask correction. The OS
remains feature-complete and backwards compatible: `ver` still prints `v1.2pr`,
`TASK_ABI` is still **9**, `stdio.lib` remains 1,530 B, kernel free runs remain 273 B
across 34 pockets, and the 20 C task binaries remain 37,128 B total.

**Maintainability and hardening**

- **Measurement and guardrails:** `tools/report-sizes.py` emits a deterministic
  size/layout/ABI/toolchain report; `tools/hardening-baseline.json` and
  `tools/check-budgets.py` ratchet kernel free space, pool geometry, library sizes,
  C-task totals and ABI facts. `tools/verify-all.ps1` is the local verification wrapper.
- **Shared facts and fixed-address checks:** `tools/gordon_facts.py` is the single
  parser for `jumptable.inc`, `task-header.inc`, `main.asm` library tables,
  `gos.spec`, `libc.spec` and `tasks.json`, with a JSON view consumed by the PowerShell
  gates. `tools/check-layout-consistency.py` checks task-facing constants, jump entries,
  C runtime addresses, generated headers and libc exports against `build/main.sym`.
- **Generated documentation:** `tools/gen-doc-facts.py` maintains generated facts and
  blocks (library pool table, free-run table, manifest/asset counts and other measured
  figures); `tools/gen-file-tree.py` maintains README's Source Layout table and tracked
  file tree. Stale copies were removed and the manuals no longer label C support as
  experimental.
- **Reproducible toolchain:** `tools/check-toolchain.py` validates the pinned cc65
  V2.19 and KickAssembler 5.25 jar (with canonical/non-canonical reporting) and
  `tools/bootstrap-toolchain.ps1` fetches the hash-verified tools. CI checks task-build
  reproducibility and includes a manual-dispatch fresh-toolchain smoke job.
- **Failure and invariant tests:** added `tests/py65/loader_failure.py`,
  `abi_invariants.py`, `loader_fuzz.py`, `libhold_masks.py`, `eviction_stress.py`,
  `restore_stress.py` and `interrupt_edges.py`; `tools/fuzz_host.py` adds host-side
  parser fuzzing. The 50 non-Prolog py65 tests pass.
- **`kLibHold` mask correction:** high-half library bits (ids 8-15 cannot be expressed
  in the 8-bit keep mask) are released and cleared from the stored slot mask; the
  existing inert `$ea` sled absorbs the code change with no free-space movement.
- **VICE and hardware confidence:** added the quick VICE smoke session and golden
  (`tests/vice/smoke-quick.py`, `.github/workflows/vice-quick.yml`), aligned scripted
  VICE sessions with the F5 launch settings (including the scratch `ConfigVersion`),
  and added `docs/hardware-smoke.md` with a results-record template.
- **VS Code integration:** the Testing sidebar discovers `tests/test_project.py`
  through Python unittest discovery (build, source gates, C/py65 tests and optional
  VICE quick smoke); `tests/__init__.py` makes the test package importable.
  `.vscode/c_cpp_properties.json` adds the cc65 and `src/clib/include` paths.
- **CI and tooling fixes:** added `gates-windows` (Windows PowerShell 5.1) and the
  manual `bootstrap-toolchain` job; shared JSON facts and the pinned cc65 V2.19 source
  version (`V2.18 - Git <rev>`) are recognized in toolchain checks.

---

## v1.2pr — 2026-12-22 (preview release 19)

Everything since `v1.2-preview-16`: Tier 3 of the C runtime size work — more runtime
helpers shared through `stdio.lib`, a compact assembly task startup, and smaller
single-task runtime state. C syntax and program behaviour are unchanged; `ver` still
prints `v1.2pr`, `TASK_ABI` is still **9**, and both REU images are re-seeded.

**C runtime size (Tier 3)**

- the 20 C task binaries shrink from **40,485 B to 37,128 B (-3,357 B, 8.3%)**; from
  the original baseline **78,701 B -> 37,128 B (-41,573 B, 52.8%)**. Code bodies fall
  from 30,707 B to 27,808 B and fixup tables with sentinels from 4,658 B to 4,200 B
  (2,309 -> 2,080 fixups)
- `stdio.lib` grows to **1,530 B / 6 pool pages / 118 fixups / 8 entries**: the charset
  converters (`kCrtToScreen`, `kCrtToAscii`), the syscall wrapper (`kCrtSys`) and the
  shared screen-name converter (`kCrtScrCommon`) join `printf`, `puts`, `malloc` and
  `free`; all 20 C tasks declare `LIB_STDIO`, and `libc.spec`/`libc.s` route their C
  names to the library stubs at `$0A76-$0A97`
- `gos_data` moves to its own archive member (`gosdata.s`), `start.c` becomes
  hand-written `start.s` with direct resident screen setup for `.tsk` tasks and a
  tail-called exit path in `crt0.s`; `args.s` drops its duplicate argv separator test,
  and `thread.s` stores each child's function pointer in a contiguous `thFn` table
  instead of copying through `thJump`/`thFnLo`/`thFnHi`
- the kernel gains two `stdio.lib` call rows (`kCrtSys` at `$0A92` and `kCrtScrCommon`
  at `$0A95`, indices 62-63); `LIB_CALLS_USED` is 64, `gos.spec` covers 122 kernel
  entries (8 unbound), and kernel free runs are 273 B across 34 pockets
- `src/clib/conv_common.s` and `src/clib/gossys.s` are new library sources; the
  charset/name conversion helpers and `gos_sys` are no longer linked into individual C
  task bodies

**Tests, tools and documentation**

- all 11 C py65 tests passed after each step; `tests/py65/c_libmask.py`,
  `c_charset.py`, `c_task_load.py`, `c_thread.py` and `c_demos.py` exercise the shared
  helpers and startup changes; the complete three-shard py65 suite passed
- `tools/cc-build.py --selftest` now runs 30 checks (including all shared libc bindings
  and runtime-member imports); `gen-clib.py -Check` reports 122 kernel entries and 8
  libc bindings
- C guides, references, library docs/inventory, memory map, limits, pool-budget rows
  and kernel tables updated; both REU images re-seeded

---

## v1.2pr — 2026-12-22 (preview release 18)

Everything since `v1.2-preview-15`: Tier 2 of the C runtime size work — the output and
heap runtime is shared through a lazy dynamic library, with a generic fixed-ZP layout
and a C-source library build path. C program syntax and behaviour are unchanged; `ver`
still prints `v1.2pr`, `TASK_ABI` is still **9**, and both REU images are re-seeded.

**C runtime size (Tier 2)**

- the 20 C task binaries shrink from **66,726 B to 40,485 B (-26,241 B, 39.3%)**;
  code bodies fall from 53,152 B to 30,707 B and fixup tables with sentinels from
  8,454 B to 4,658 B (4,207 -> 2,309 fixups). From the original baseline: **78,701 B
  to 40,485 B (-48.6%)**
- new lazy shared library **`stdio.lib`** (lib 14/`LIB_STDIO`, 1,489 B = 6 pool pages,
  113 fixups) carries four C-ABI entries: `kCrtPrintf` (`$0A76`, call index 56),
  `kCrtPuts` (`$0A79`, 57), `kCrtMalloc` (`$0A7C`, 58) and `kCrtFree` (`$0A7F`, 59),
  with `jsr libLazy` stubs in the init tail at `$0A76-$0A8B`. It holds `printf.s`,
  `puts.s`, `heap.s`, a private `charset.s` and the fixed `CRT_ZP` runtime, and makes
  no library-to-library calls; `printf`/`puts` use the task's active `CRT_ZP` window,
  and `malloc`/`free` call the resident `kMalloc`/`kFree`
- the manifest gains a generic fixed-ZP allocator: `crtZpReserved` claims the C runtime
  block (`$0B-$4D` with today's reservations) and each library's `zpReserved` declares
  fixed or build-allocated ranges; overlaps and out-of-range claims are refused. C tasks
  and C-built libraries consume the same layout, and task-private `ZEROPAGE` stays in
  the lowest free run of the declared window
- `cc-build.py` builds C-source dynamic libraries (`kind: "lib"`, `lang: "c"`): selected
  `src/clib` modules plus fixed `CRT_ZP` objects, a generated entry table, the same
  three-link fixup derivation, DATA/BSS refused, and the normal library header
- new `src/clib/libc.spec` binds `_printf`, `_puts`, `_malloc` and `_free` to the
  `stdio.lib` entries; `gen-clib.py` generates the absolute aliases in `src/clib/libc.s`,
  and `cc-build.py` derives `LIB_STDIO` in task headers from the linked imports. `atoi`,
  `sprintf` and the charset converters stay task-local; the printf lite/full variant was
  assessed and not built
- the kernel gains `LIB_STDIO` (id 14, 4 call rows, lazy) and the `kCrt*` jump-table
  constants; `gos.spec` covers 118 kernel entries (4 unbound) and the library inventory
  15 libraries/60 call entries; kernel free runs are 285 B across 34 pockets

**Tests, tools and documentation**

- `tools/py65c.py` loads `tasks-out/stdio.bin` at `$C000` when a task's `libMask`
  declares `LIB_STDIO`, applies its fixups and routes each `kCrt*` call row to its
  relocated entry-table address
- updated `c_libmask.py` (expected `STDIO` bits), `c_charset.py` (converters from the
  relocated `stdio.bin`), `check-pool-budget.ps1` (`stdio.lib` in the `$LiveLazy` rows)
  and `cc-build.py --selftest` (25 checks, including the binding table and mask
  derivation)
- new [docs/lib-stdio.md](docs/lib-stdio.md); C guides, reference, library inventories,
  memory map, limits, call-index counts and REU instructions updated; both REU images
  re-seeded

---

## v1.2pr — 2026-12-22 (preview release 17)

Everything since `v1.2-preview-14`: Tier 1 of the C runtime size work — every C task
binary is smaller, with no change to C program behaviour. The kernel is unchanged:
`ver` still prints `v1.2pr`, `TASK_ABI` is still **9**, and both REU images are re-seeded.

**C runtime size (Tier 1)**

- the 20 C task binaries shrink from **78,701 B to 66,726 B (-11,975 B, 15.2%)**;
  code bodies fall from 63,599 B to 53,152 B and fixup tables from 9,982 B to 8,454 B
- argument setup is opt-in per task: `"args": true` in `tools/tasks.json` links `args.s`
  for `hello` and `ctsk` (the only two with a parameterised `main`), while `main (void)`
  tasks no longer carry the argv splitter. `cc-build.py` checks the preprocessed source
  and refuses a `main` with parameters without the flag; the runtime calls `main`
  directly and exposes `gos_argc`/`gos_argv` in `<gos.h>` (with `__argc`/`__argv`
  aliases kept for compatibility)
- `conv.s`, `charset.s` and `fp.s` are split into per-`.export` archive members, so a
  task pulls only the converters, helpers and wrappers it calls; `fp.s`'s five shared
  helpers stay in one member
- the `zerobss` pass is gone: the linker writes the BSS zeros into the body and the
  loader DMAs the whole body
- the filesystem shims' repeated success/failure tails move into `src/clib/fsres.s`;
  the `kReuDirEntry` shim no longer clobbers the entry-index low byte before the kernel call
- `cc-build.py` parses the comments in `.vscode/settings.json` when finding cc65

**Tests and documentation**

- new `tests/py65/c_fsres.py` covers the filesystem shim result tails on success and
  failure, and `tests/py65/c_demos.py` executes the remaining C demos (`ctime`, `cscreen`,
  `cfs`, `cvol`, `cgfx`, `csid`, `cipc`, `cmouse`, `cjoy`, `cspr`, `csprm`), so all 20
  C demos now have execution tests
- the C guides carry the `args` flag and `GOS_ARGS` define; the stack-budget figures and
  `fp.s` split description are current, and [docs/c-vs-assembly.md](docs/c-vs-assembly.md)
  has refreshed measurements

---

## v1.2pr — 2026-12-22 (preview release 16)

Everything since `v1.2-preview-13`: the build scripts and the setup documentation now
work on Linux and macOS as well as Windows, and a GordonOS-specific 6502 assembly
skill ships for Copilot. The kernel is unchanged: `ver` still prints `v1.2pr`,
`TASK_ABI` is still **9**, and both REU images are re-seeded.

**Linux/macOS build portability**

- `tools/build-kernel.ps1` and `tools/build-tasks.ps1` call the `$PythonExe` resolved by
  `tools/host.ps1` instead of a bare `python` (which does not exist on Linux), and fail
  early with a clear message when no Python 3 is found
- the setup docs cover the Linux traps: cc65's `none.lib` must sit beside the tools
  (`lib/none.lib` or `../lib/none.lib`), so a Debian/Ubuntu `cc65` package needs a
  source build or a `bin/`+`lib/` shim folder; recent Debian/Ubuntu Python ships no
  `pip` outside a venv (the `python3-venv` package is needed for `python3 -m venv`);
  `.venv` creation and py65's role (the py65 test suite, `measure-cycles.py` and the
  disassembler cross-check) are spelled out
- `docs/quick-start.md`, `docs/development.md`, `docs/c.md`, `README.md`,
  `CONTRIBUTING.md` and `tests/README.md` gain the per-OS commands and Linux fixes:
  the `VICE_ARGS` / `CC65_DIR` / `NINJA_EXE` overrides, the corrected `.venv/bin` test
  paths and the nightly headless VICE smoke session's `xvfb-run` run
- `.vscode/settings.json.sample` describes the cc65 `none.lib` layout and corrects the
  VICE requirement to 3.9+ (which accepts `-reusize`)
- `docs/development.md` troubleshooting gains rows for the `cc-build` (cc65 not found /
  `none.lib` not beside it) and Python (`No module named pip` / `No module named py65`)
  failures
- both REU images are re-seeded

**Copilot skill**

- new `.github/skills/gordonos-6502-assembly/SKILL.md`: a GordonOS-specific 6502/6510
  skill indexing the repository's authoritative rules (ZP ownership, kernel clobbers,
  IRQ/display, decimal mode, task ABI, loader and build gates), the NMOS 6502/6510
  limits, and an optimisation and verification checklist

---

## v1.2pr — 2026-12-21 (preview release 15)

Everything since `v1.2-preview-12`: the C clone of `sprdemo` lands in two forms, the
straight `csprdm1` and the tuned `csprdm2`, with the cc65 optimisation flags now used by
every C source, a 16-byte zero-page register bank allocated by the runtime, a C zero-page
layout compatible with cc65 V2.19 and newer builds, documented and validated C task modes,
and a general C-versus-assembly optimisation guide. The kernel is unchanged: `ver` still
prints `v1.2pr`, `TASK_ABI` is still **9**, and both REU images are re-seeded. **20 C demos
ship.**

**C performance, size and the sprite case study**

- `csprdm1.c` (straight layout: called `tick()`, parallel byte arrays, byte-at-a-time
  carries) and `csprdm2.c` (per-frame update in `main`, 16-byte register bank hot locals,
  byte carry arithmetic, compact collision prefilter) are the C clones of `sprdemo`;
  `tests/py65/c_sprdem.py` checks that both make exactly the same sprite calls as the
  assembly demo over 120 frames — launch RNG, colours, wall bounces and ellipse collisions —
  and the earlier single `csprdem` is replaced by the pair
- `tools/cc-build.py` now compiles **every** C source — task sources, the `src/clib/`
  runtime and C overlays — with `CC_OPT` = `-O -Oi -Os -Or --register-space 16`; the default
  build, `tools/build-tasks.ps1` and the F5 *fresh REU* flow all use these flags
- `src/clib/zeropage.s` allocates the fixed C zero page with a 16-byte `regbank` (cc65's
  `none.lib` reserves only six) and exports both `sp` (cc65 V2.19) and `c_sp` (newer cc65);
  `cc-build.py` checks the full `ZEROPAGE` footprint against the window, whose usual C form
  is now `$02/$50` (80 bytes). The runtime shrinks (`start.c` 84 -> 66 B, `errno.c` 19 -> 13
  B), the C demos shrink or hold across the board, and the optimiser, `-Oi`/`-Os` and the
  register bank are measured on `csprdm1` in the guide
- measured results in [docs/c-vs-assembly.md](docs/c-vs-assembly.md): 120 frames of
  `sprdemo` 442,538 cycles / 985 B / 4 code pages; `csprdm1` 4,155,316 cycles / 3,856 B / 16
  pages; `csprdm2` 814,747 cycles / 3,175 B / 13 pages. `csprdm2` is 5.1x faster and 3 pages
  smaller than `csprdm1`, and 1.84x the assembly cycle count at 3.2x its code size; on the
  PAL frame budget (19,656 cycles) `csprdm2` takes about 35% and `csprdm1` 176%
- the C `.tsk` startup disables the cursor after `kAllocScreen` and before `kSwitchView`, so
  a fresh C surface never shows the seeded cursor, matching `sprdemo`; the py65 trace test
  checks that order for both clones
- `tests/py65/c_runtime.py` places `fp.lib` after the (larger, optimised) probe code;
  `tests/py65/c_zp.py` checks the 16-byte register bank sits before the formatter ZP state
  and inside the window; `tools/cc-build.py --selftest` now checks the task-flag derivation
- the sprite clones' `neg_vx`/`neg_vy` use `x ^ 0xFF` instead of `(unsigned char)~x`:
  cc65 V2.19's `~` codegen leaves the promoted high byte set, which shifted the first-frame
  velocities of both clones by one pixel in a V2.19 build; documented in
  [c-reference.md](docs/c-reference.md) and [c-vs-assembly.md](docs/c-vs-assembly.md)

**The C-versus-assembly guide and C task modes**

- new [docs/c-vs-assembly.md](docs/c-vs-assembly.md): the optimisation tradeoff and the four
  budgets (frame, pool, ZP/stack, clarity), choosing C versus assembly, how cc65 compiles
  and optimises 6502 code, what kinds of code benefit from what, the GordonOS cc65 build
  flags and ZP layout, a practical optimisation checklist, and the measured sprite-demo
  case study; linked from [c.md](docs/c.md), [c-reference.md](docs/c-reference.md),
  [features.md](docs/features.md), [development.md](docs/development.md) and the README, with
  the cc65 Users Guide linked from the C docs
- C task modes are documented and enforced: single-instance is the default; `"rerunnable":
  true` sets `KF_RE_RUNNABLE` (fresh code copy, private globals/statics/BSS/stack/ZP);
  `"notEvictable": true` sets `KF_NOT_EVICTABLE` (pinned); `.tsk` gets `KF_TAKES_ARGS`
  automatically. `KF_REENTRANT` is refused for C tasks — `cc-build.py` rejects
  `"reentrant": true` and `check-task-headers.py` refuses a C binary carrying it — because C
  globals, statics and the runtime's `argv`/stdio/error buffers live in the code image that
  reentrant instances would share; both refusals have selftest cases
- removed the redundant `__fastcall__` on `csprdm2.c`'s helpers (cc65 defaults to fastcall
  for non-variadic functions; the binary is unchanged)
- fixed the README `musedit` table row formatting
- `NOTICE`, [docs/LICENSE.md](docs/LICENSE.md) and the README record cc65's zlib licence:
  compiled C task binaries link its `none.lib` runtime, while the toolchain itself remains
  a host prerequisite

---

## v1.2pr — 2026-12-21 (preview release 14)

Everything since `v1.2-preview-11`: the rest of the C toolchain lands — the formatting,
conversion and floating-point runtime is hand-written 6502, C sources compile their own
overlays, C tasks have threads and library-safe zero-page placement, and the C reference is
complete through every keyword, standard function, GordonOS library and raster hook. The
kernel is unchanged: `ver` still prints `v1.2pr`, `TASK_ABI` is still **9**, the kernel's
free runs are 307 B across 34 pockets, and both REU images are re-seeded (205 entries,
4,079,642 bytes, `$b3efe6` free).

**C runtime, overlays, threads and zero-page safety**

- hand-written 6502 runtime modules replace the cc65-backed `printf`, `sprintf`/`snprintf`/
  `vsprintf`/`vsnprintf`, `puts`, `atoi`/`atol` and `fp.lib` wrappers, with `fp.s`/`fpstr.s`/
  `fmtvars.s` and `errno.c`; the C library's formatting, conversion and floating-point paths
  keep cc65's calling convention and semantics without shadowing a cc65 function with a
  subset
- C overlays: `tools/cc-build.py` compiles overlay C sources through `overlay.lib` into the
  `.ovl`/`.ov1` files the loader expects; `covl` is written in C (`covl.c`, `covl_ov0.c`,
  `covl_ov1.c`), and `tests/py65/c_overlay.py` checks load, call and overlay change
- library fixed zero-page ranges are declared as `zpReserved` in `tools/tasks.json`:
  `sid.lib` reserves `$02-$0A` and `fp.lib` `$90-$C5`; `cc-build.py` finds the ranges of the
  libraries a task links, requires the task's ZP window to cover them, and places cc65's
  `ZEROPAGE` in the lowest free run — Bug #259 ([docs/bugs-archive.md](docs/bugs-archive.md));
  `csid` uses `$02/$50` with C ZP starting at `$0B`, `cfp` uses `$02/$C4`
- C threads: `src/clib/thread.s` implements `gos_thread_spawn`, `gos_thread_join` and
  `gos_thread_kill` with four 128-byte C software stacks; `cthread` is the demo and
  `tests/py65/c_thread.py` covers worker sums and a killed spinner. A thread child shares its
  parent's code and globals, must be joined or killed before the parent exits, and must not
  enter an overlay
- **18 C demos ship**, adding `cthread` and the C overlay build to the existing set; the
  full task build passes `check-task-headers.py` (82 binaries, 784 code pages) and
  `check-pool-budget.ps1`, and the C py65 tests (`c_charset`, `c_fp`, `c_libmask`,
  `c_overlay`, `c_runtime`, `c_task_load`, `c_thread`, `c_zp`, `gfx_string`) report zero
  failures

**The complete C reference**

- [docs/c-reference.md](docs/c-reference.md) gains Appendix A (every C keyword and cc65
  extension), Appendix B (every supported standard C library declaration and its GordonOS
  note), Appendix C (all 14 GordonOS libraries, ids, load modes, entries and zero-page
  reservations), the frame-hook/raster-split contract and the `extraSources`/header rules;
  [docs/c.md](docs/c.md), [docs/writing-relocatable-tasks.md](docs/writing-relocatable-tasks.md)
  and [docs/development.md](docs/development.md) carry the matching guides
- the standing rule that every new kernel entry or library call row needs both a C binding
  and C documentation is recorded in `.github/copilot-instructions.md` Rule 10 and
  `docs/development.md`, with `gen-clib.py -Check` as the gate

**Fonts, REU and the smoke golden**

- **Bug #260**: `Seed-File -noSplit` now aligns `.fnt` files to the next bank boundary in
  absolute REU address space, not in FS-relative offsets whose base is `$3000` into bank 5.
  `gordon.fnt` starts at `$0A0000`, no glyph crosses a REU bank, and `printString, 30
  characters` measures 18015 cycles against its 18015 ceiling regardless of task-binary
  sizes; `tools/check-reu-fs.ps1` fails if any `.fnt` straddles a bank
- both REU images are re-seeded with `cthread.com`: 205 entries, highest extent 4,079,642
  bytes, `$b3efe6` free; `tests/vice/golden/smoke.txt` records the `dir *.com` count of 40
  files for the new demo

---

## v1.2pr — 2026-12-21 (preview release 13)

Everything since `v1.2-preview-10`: **C task development**, an experimental host-compiled
toolchain for the C64 — cc65 V2.19 on the PC compiles C into the same relocatable task
binary an assembly task uses, and every kernel entry, syscall and library is callable from
C. The release also carries the day's housekeeping: the VICE smoke golden's `dir` figures
are checked against the tracked image in `gates`, the golden is re-recorded for the two
Bach tunes, and VICE sessions delete their copied image when they close. `ver` still
prints `v1.2pr`, `TASK_ABI` is still **9**, the kernel's free runs are 307 B across 34
pockets, and both REU images are re-seeded (202 files, 4,079,642 bytes).

**C task development** ([docs/c.md](docs/c.md), [docs/c-reference.md](docs/c-reference.md))

- `tools/cc-build.py` compiles `src/c/*.c` with cc65 V2.19 and packages the output as a task
  header, a position-independent body at +256, the derived high-byte fixup table and the
  derived `libMask` — the same ABI, loader, syscall layer, pool budget and eviction as
  assembly tasks; there is no compiler on the C64
- a `.com` is run by its bare name and shares the shell's screen; a `.tsk` takes its own
  surface and is run with `run <name>`; `tools/tasks.json` entries carry `"lang": "c"`, and
  `tools/build-tasks.ps1` / `tools/build-reu.ps1` build and seed them
- `src/clib/` runtime: `crt0.s`, `args.s` (argv splitter), `start.c`, `write.s`, `read.s`
  (the keyboard/line-editor `_read` hook), `charset.s` (ASCII/screen-code tables, 96 B),
  `conv.s`, `heap.s`, `printf.s`, `fphook.s`/`fp.c`/`fpstr.c`; cc65's `none.lib` supplies the
  rest of the C library, with `_write`/`_read`/`malloc`/`free`/`initmainargs`/`printf`
  replaced only because a task cannot inherit the C64 KERNAL's
- `src/clib/gos.spec` binds every one of the **114 kernel entries and 12 syscalls** — 26
  absolute `alias` rows and 88 `shim` rows, 0 unbound — plus all **56 library call rows**;
  `tools/gen-clib.py` generates `gos.s`, `shims.s` and `include/gordonos.h`, and `-Check`
  runs in `gates` and `build-kernel.ps1`
- the floating-point register hooks live in `fphook.s`: cl65 names its intermediate
  assembler file `<stem>.s` beside the C source on Unix, so a sibling `fp.s` would have
  been overwritten and deleted when `fp.c` compiled; `cc-build.py` now refuses a `.c`
  whose stem collides with a `.s`, and the build works on Linux and macOS as well as
  Windows
- the runtime imports cc65 V2.19's C stack-pointer symbol `sp` (newer Git builds keep
  `sp` as the compatibility alias of `c_sp`), so the pinned V2.19 tarball links as well
  as current builds
- the hand-written 6502 `printf` is 1,255 B (against about 1.7 KB for cc65's chain) and
  keeps `hello` at **2,807 B = 11 code pages** (12 with lazy `screen.lib`); `read.s` is
  236 B and `cgets` is 12 code pages; the software stack is 128 B in the instance buffer
  and the ZP window `$02/$40` (64 B; `cfp` uses `$02/$C4`, 196 B), with both switch-cost
  ceilings pinned in `tools/cycle-ceilings.json`
- cc65 has no `float`: `gos_float` (a five-byte value) and `gos_fp_*` wrap `fp.lib`'s
  `kFpCall`, and `gos_fp_to_str` formats a value to decimal (`cfp` proves it)
- **17 C demos ship**: `hello`, `cgets`, `ctsk`, `cstring`, `ctime`, `cscreen`, `cfs`,
  `cvol`, `cgfx`, `cfp`, `csid`, `cipc`, `cmouse`, `cjoy`, `cspr`, `csprm`, `covl` — one per
  library, plus the `.tsk` and two-overlay paths; the tightest is `cfs` at 34 of 115 pages
- F5 builds C tasks through the VS64 task with cc65 found from `vs64.cc65InstallDir` or
  `CC65_DIR` (Windows/Linux/macOS); CI builds pinned cc65 V2.19 and runs the C selftest,
  py65 tests and gates; `publish-binaries.ps1` ships `c.md` and `c-reference.md` as guides
- **Bug #258**: `gfx.lib`'s `gxString` saves and restores `dataPtr`, so printing a string
  no longer leaves the task's instance-buffer record pointing into its own code
  ([docs/bugs-archive.md](docs/bugs-archive.md))
- the shell re-enables the shared cursor after a `.com` command (`pcFgDone`), because a
  keyboard-taking child can switch out with cursor-on 0
- tests: `tests/py65/c_task_load.py`, `c_charset.py`, `c_libmask.py`, `c_fp.py`,
  `gfx_string.py`; `tools/py65c.py` serves the jump table and records the deepest SP
- docs: new [docs/c.md](docs/c.md) guide and [docs/c-reference.md](docs/c-reference.md)
  reference; README, binaries README, `features.md`, `quick-start.md`, `development.md`,
  `limitations.md`, `tutorial.md`, `writing-relocatable-tasks.md` and `CONTRIBUTING.md`
  point at them; `docs/future-improvements.md` retires the C-compiler item and renumbers
  the sections after it

**Tests, CI and housekeeping**

- CI builds cc65's binaries **and** `none.lib` (`make bin lib`) instead of `make bin`, so
  the task build finds the library the C link needs
- `tools/check-smoke-golden.py` derives the smoke golden's `dir` counts and free-space
  figure from the tracked REU image and runs in `gates`, so a seeded or dropped file is
  caught on the push instead of in the nightly `vice` run
- `tests/vice/golden/smoke.txt` re-recorded for the two Bach tunes (`dir *.mus` now 18
  files)
- VICE sessions delete their copied `temp/vicetest/run-<port>.bin` on close (and keep it,
  printing the path, when the smoke screens differ from the golden); 97 stale copies had
  accumulated in the clone

---

## v1.2pr — 2026-12-20 (preview release 12)

Everything since `v1.2-preview-9`: a surface that is not displayed now scrolls its own REU
slot, so a task printing in the background keeps its scrollback (a shell command such as
`dir` still fills the shell you switched away from); the opt-in char mirror is armed by
`maze` and `basic`; a shell that printed in the background came back without its cursor
(Bug #257); and the README's screenshot table lays both columns out at the same width.
`ver` still prints `v1.2pr`, `TASK_ABI` is still **9**, the kernel's free runs are 307 B
across 34 pockets (was 312) and both REU images are re-seeded (185 files, 4,014,106 bytes).

**A surface that is not displayed scrolls** ([docs/kernel.md](docs/kernel.md),
[docs/features.md](docs/features.md))

- `wrapClamp` no longer asks `surfDisplayed`: `scrollScreen` already routes a background
  surface to `scrollScreenSlot`, so a task whose surface is not on the VIC keeps its
  scrollback instead of overwriting row 24 for ever. A 25-row slot scroll moves the rows
  one at a time through `scratchBuf` (24 × 320 B of pixels and 24 × 40 B of video matrix)
  and blanks the row the content vacated
- a shell command runs to its end in a shell you switched away from: `dir` in a second
  shell, `view` the first, and the whole screenful is there on the way back
- the displayed 25-row scroll is 57 cycles cheaper than before (21 371 → 21 314), because
  the display is resolved once; the hidden one costs 46 202 cycles (58 248 with the char
  mirror armed)
- this is stage 1 of roadmap §8 ([docs/future-improvements.md](docs/future-improvements.md)):
  the scroll is still a byte move, not a rotation, and there is no dirty mask or rasteriser

**The char mirror stays opt in, armed by `maze` and `basic`**

- `kSetCharShadow` (A=1/0) is unchanged: off until a task arms it, 101 cycles on every
  printed character (869 against 768 for `kPrintChar`), 1 KB per surface in bank 0
- `maze` arms it at start-up; `kPrintGlyph` mirrors a space a cell, so a maze surface reads
  back as blanks
- `basic` arms it at start-up and `SHADOW 0|1` turns it off and on: its line editor reads
  its rows back through `kReadRow`
- [docs/kernel.md](docs/kernel.md), [docs/programmers-guide.md](docs/programmers-guide.md)
  and [docs/gordonbasic.md](docs/gordonbasic.md) now say when in a task to arm it, that a
  sharer arms its own copy, that a task restored from eviction must re-arm, and that
  `kBlitChar`/`kBlitCharRev` are not mirrored

**Bug #257 — a shell that printed in the background came back without its cursor**
([docs/bugs-archive.md](docs/bugs-archive.md))

- the cursor's ON byte lives in the surface's matrix tail, and the owner and a sharer both
  wrote it: the spawn path's `kEnableCursor` (in the slot tail, the shell hidden) was
  overwritten by the child's next switch-out, which wrote its own stale `cursorOn = 0`
- `svSaveCurOn` now persists the ON byte only for the task that owns the surface
  (`screenOwner = $FF`), 5 bytes; the position stays shared — one surface, one cursor
- the core's growth run goes 29 B at `$0F6D-$0F89` → 24 B at `$0F72-$0F89`, and the free
  total 312 B → 307 B across 34 pockets (`tools/verify-map.ps1` pins updated with the docs)

**Screenshots** (README.md, [tools/README.binaries.md](tools/README.binaries.md))

- the `bchdemo` row moved to the end of the table, `docs/img/hnydemo.png` is 640×400 like
  the others, and the captions are balanced word for word so both columns lay out at the
  same width; [docs/development.md](docs/development.md) §5 states the rule

**Documentation**

- [docs/kernel.md](docs/kernel.md): the char mirror's opt-in contract and the shared cursor
  record in `kShareScreen`; [docs/future-improvements.md](docs/future-improvements.md) §8
  rewritten around what ships now; [docs/memory-map.md](docs/memory-map.md),
  [docs/kernel-fragmentation.md](docs/kernel-fragmentation.md),
  [docs/limitations.md](docs/limitations.md), [docs/features.md](docs/features.md),
  [docs/kernel-call-inventory.md](docs/kernel-call-inventory.md) and
  [docs/development.md](docs/development.md) follow the new numbers

---

## v1.2pr — 2026-12-19 (preview release 11)

Everything since `v1.2-preview-8`: two more two-chip Bach transcriptions (`cpcts12`,
Contrapunctus XII rectus, and `cpcts04`, Contrapunctus IV from *The Art of Fugue*), and
**`bchdemo`** — a task that plays `cpcts04` on both SID chips and draws it as a
four-lane roll driven by what the player itself publishes, with a caption line the tune
writes itself through the `FLG` command. `ver` still prints `v1.2pr`, `TASK_ABI` is
still **9** and the kernel is unchanged; `bchdemo.tsk` is new, the two transcriptions
ship in `music/`, and both REU images re-seeded (176 files, 4,014,106 bytes).

**The tunes** (`run sidplay cpcts12` / `run sidplay cpcts04`, [docs/sidplay.md](docs/sidplay.md))

- **`cpcts12`** — *Contrapunctus XII rectus a 4*, 56 bars, `TEM $C0`, transcribed from
  the four-staff score and arranged for two SID chips the way `sidplay` reads a pair:
  voices 1 and 2 play on both halves, voice 3 in the `.mus` (left chip), voice 4 in
  the `.str` (right chip)
- **`cpcts04`** — *Contrapunctus IV a 4* from *The Art of Fugue*, 138 bars, `TEM $48`
  (an eighth is 9 jiffies); the upper pair is shared and coloured per chip — the
  right-hand soprano detuned a hair sharp (`DTN 40`, about +9 cents at A4) and the
  left-hand alto with a gentle vibrato (`VRT 5` / `VDP 7`, 5 Hz) — and the bass is a
  saw+pulse (`WAV 6`, `P-W $800`); 21 `FLG` commands mark the landmarks of the fugue
- the REU filesystem carries both pairs with their `.str` right channels

**`bchdemo`** (`run bchdemo`, [docs/quick-start.md](docs/quick-start.md)) — 3,142 bytes
of code, 363 fixups, **58 of the pool's 115 pages** (code 13 + `gfx.lib` 25 + `sid.lib`
17 lazy + 3 `kMalloc`)

- the roll: four lanes (soprano, alto, tenor, bass), **40 one-pixel pitch lines each**
  drawn with nine 8-byte glyphs through `kPrintGlyphAt`; one column is an eighth, 40
  columns (five bars) a wrap, and each wrap wipes the columns ahead of the sweep, one a
  frame
- the clock is the player's own: the sweep advances on `SID_POS_TICK`, the bar and beat
  come from `sidMeasure`, and a 138-bar progress ruler sits under the roll
- the caption line (row 24) is the tune talking: `bchdemo` follows `sidFlag` (the
  `.mus` half) and `sidFlag2` (the bass's `.str` half) and prints the caption of each
  `FLG` code in that voice's own colour, white for an episode or a chord
- the four parts are walked out of the two tune files as the sweep reaches them
  (`kReuDmaRange`) — a pair's per-voice playhead offsets cannot be used, because the
  two streams tick in turn and overwrite the published block every jiffy
- the tune plays once: the last screen is held three seconds after the player child
  exits, and the demo leaves by itself (`q` leaves at once)
- the bar, beat and progress marker have their own colour (`BCH_BARCOL`, light green)

**Documentation**

- [docs/quick-start.md](docs/quick-start.md) and both READMEs: the two new tunes and
  `bchdemo`, with a screenshot ([docs/img/bchdemo.png](docs/img/bchdemo.png)) and what
  it showcases
- [docs/lib-sid.md](docs/lib-sid.md): the `FLG` channel's worked example
- [NOTICE](NOTICE): `cpcts04`'s structural analysis
  ([teoria.com](https://www.teoria.com/en/articles/kdf/IV/index.php), Jose Rodriguez
  Alvira), which the `FLG` landmarks follow
- [docs/architecture.md](docs/architecture.md), [docs/development.md](docs/development.md),
  [docs/features.md](docs/features.md),
  [docs/dynamic-libraries.md](docs/dynamic-libraries.md) and both binaries files carry
  the new task and the two transcriptions; the call inventories were regenerated

---

## v1.2pr — 2026-12-19 (preview release 10)

Everything since `v1.2-preview-7`: `musedit`'s mnemonic step is a popup list window
that the pointer works too, the editor's code is split into five overlays sharing one
2,304-byte window in its image, and its signed operands and transposes are typed and
shown as the numbers they mean. `ver` still prints `v1.2pr`, `TASK_ABI` is still **9**
and the kernel is unchanged; `musedit.tsk` and its `musedit.ovl` were rebuilt and both
REU images re-seeded.

**`musedit`** (`run musedit <tune>`, [docs/musedit.md](docs/musedit.md))

- **the mnemonic step is a popup list**: `C` opens all 49 commands at once, three
  columns of seventeen in the format's own order, the selection a reversed bar.
  `CRSR` up and down walk the list, left and right jump to the same row of the
  neighbouring column, and `RETURN` takes the entry and moves on to its value. The
  pointer works the list as well: hovering an entry moves the bar there and a click
  takes it, and the hover acts only when the pointer moves to another entry, so a
  pointer left resting over the list never fights the cursor keys
- **five overlays share one 2,304-byte window**: the note edits, the row deletes and
  armed duration, the command picker with its bar prompt and the link, startup and the
  tune file, and playback with its dots live in `musedit.ovl` (6,137 B; the largest is
  2,279 B) and are brought in one at a time through `overlay.lib`. `musedit` goes from
  71 to **64 code pages** (18,171 -> 16,308 B) and from 109 to **107 of the pool's 115
  pages** with `sid.lib` loaded (margin 8); its `libMask` gains `overlay.lib`
- **signed operands**: `P-S`, `F-S`, `AUT`, `SCA` and `DTN` take a leading `-` in the
  prompt and are drawn signed on the grid, so the `AUT` a file holds as 246 reads
  `AUT -10`; a value past its range's end clamps to it (`SCA` -7 to 7, `DTN` -2048 to
  2047, a signed byte -128 to 127)
- **`TPS` and `RTP` are typed and shown as semitones**: `TPS 2` is two semitones up and
  `TPS -1` one down (range -95 to 95), `RTP 3` moves three semitones from the
  transpose in force (-47 to 68) and `RTP 0` goes back to the last `TPS`; the editor
  packs the byte the player reads for them, and a tune's `TPS 46` draws `TPS 2`
- the `REL` command is decoded as `REL`, not `DCY`, so opening a line that carries one
  no longer rewrites it as `DCY` (Bug #256)

**Documentation**

- [docs/musedit.md](docs/musedit.md): the command picker and its pointer, the signed
  operands, a new *`TPS` and `RTP`* section (one sets the key, the other moves from
  where you are, with its comparison table and a worked example) and the appendix's
  instrument rows written in the values the grid draws
- [docs/lib-overlay.md](docs/lib-overlay.md), the architecture notes and the task
  notes carry `musedit`'s five pieces and the window's sizes; the source layout and
  `tests/README.md` list the overlay sources and the new tests

**Tests**

- three new py65 tests: `musedit_decode.py` (the assembled `muLnDec` against
  `gen-mus.py`'s decoder, all 256 options of the `$01` family included),
  `musedit_picker_mouse.py` (the picker's pointer hit test and click edge) and
  `musedit_transpose.py` (the transpose pack and unpack over every value the prompt
  accepts)

---

## v1.2pr — 2026-12-18 (preview release 9)

Everything since `v1.2-preview-6`: `edit` keeps its document in the REU, opens
files up to 64 KB and has undo and redo, the clock shows AM and PM the right way round and can be set to
midnight, `time` takes 24-hour times, and the text adventure has its own guide. `ver`
still prints `v1.2pr`, `TASK_ABI` is still **9** and the kernel is unchanged;
`edit.tsk`, `gortris.tsk`, `time.com` and `time.lib` were rebuilt and both REU images
re-seeded.

**Editor** (`run edit <file>`, [docs/edit.md](docs/edit.md))

- documents up to **4,096 lines** and a **65,535-byte** file (192 lines before). The
  lines, a line index and the clipboard live in hidden REU working files
  (`ed<slot>i`, `ed<slot>0`-`3`, `ed<slot>c`), deleted when the editor exits; the code
  works on them through a 32-record cache in one 9-page pool block
- the line index is a gap buffer, so a load, a paste or a cut stays fast however long
  the document is; a deleted line's record is reused
- `edit` needs at most 75 pool pages (84 before) and one `kMalloc` block (up to 9
  before, of the system's 8), so a long document no longer starves other tasks'
  allocations or refuses a copy
- the status bar shows the line as `l:NNNN`; the INS/OVR and size fields move one
  column right
- a cut or a paste that carries the cursor out of the window moves the window to it.
  Before, the cursor was left off the screen and its blink inverted 8 bytes of
  whatever memory that row's address hit, which could hang the machine (Bug #255)
- a 63 KB, 2,300-line file loads in about 30 seconds and saves in about 20 on a C64;
  typing, moving and scrolling cost the same at any size. The filename field reads
  `loading...` until the file is in
- a document's extension picks its font: `fonts.map`, a hidden read-only file built
  from `charsets/fonts.map`, pairs `pl` with `prolog`, so a `.pl` file opens in
  `prolog.fnt` without `setfont`, and the font before it comes back on quit
- **undo and redo**: STOP+U undoes the last change and STOP+R redoes it, with the
  cursor back at the change. A run of typing, a run of backspaces, a RETURN, a paste and
  a cut are one step each; a copy is not a step, and the clipboard stays outside the
  history. The document store logs the lines a step changes to two hidden 32 KB REU
  stacks (`ed<slot>u`, `ed<slot>r`); a step bigger than that starts the history again,
  and clear cannot be undone. `no undo` / `no redo` when there is nothing left
- a paste that would take the file past 65,535 bytes is refused whole (`too big`),
  and one that only runs out of room partway, because the text wraps a full line onto a
  new one, is taken back through the undo history. Before, it stopped where the room ran
  out and kept what it had pasted
- a selection cannot grow past 65,535 bytes, the clipboard's limit: in mark mode the
  cursor stops. Before, a selection of a file whose long lines had wrapped on loading
  could pass it, and the copy wrapped its 16-bit size and wrote past the clipboard file
  into the REU filesystem

**Tasks**

- `gortris` is 36 bytes smaller (5,875 B) and drops a pool page (52): its move and
  turn routines share one tail jump to the piece draw

**Clock** (`time`, `run clock`, [docs/lib-time.md](docs/lib-time.md))

- `time` and `clock` showed every hour with AM and PM swapped: `printTime` read the
  TOD's hours bit 7 as AM, where the 6526 datasheet, the TOD and the `time` command
  all have it as PM (Bug #254)
- `kSetTime` reaches 12 o'clock by rollover from 11:59:59.9, because a written hour 12
  does not keep its flag (VICE stores 12 PM for both), so `time 120000am` sets
  midnight rather than noon; it now preserves X and Y
- `time hhmmss` without a suffix is 24-hour (00-23); with `am`/`pm` it is 12-hour
  (01-12), and a space before the suffix is accepted. Out-of-range hours, minutes or
  seconds print the usage line instead of setting a value the TOD cannot hold
- `time.lib` stays one pool page (234 bytes of code)

**Documentation**

- [docs/dungeon.md](docs/dungeon.md), a guide to the `dungeon.pl` adventure (commands,
  the world and its map, a walkthrough, how it works, the port's provenance), shipped
  with the binaries; the Prolog guide links to it, and the READMEs pair its screenshot
  with Prolog's
- the hidden flag (directory entry bit 5), `attrib`, `dir /h` and `ovltest` are
  described everywhere the filesystem attributes and commands are listed, and
  `kReuFindFile`'s Y output is documented
- the `time` syntax reads `hhmmss [am|pm]` throughout, and the `kSetTime` example
  uses BCD
- `docs/bugs.md` lists the open bugs and `docs/bugs-archive.md` the fixed ones; the
  README's source tree moved to `docs/development.md` § *Source layout*
- `docs/future-improvements.md` §9 (editor undo/redo) is reduced to what is left: a
  deeper history and an undoable clear
- `docs/future-improvements.md` F2 plans Ultimate persistence (`sync`) and setting the
  clock from the Ultimate (`time ult`) over the Ultimate Command Interface, with the
  assumptions a C64 Ultimate run has to confirm
- the pool-footprint figures for `edit` (75 pages) and `gortris` (52) are corrected
  wherever they were quoted, `docs/development.md` § *Source layout* lists the files it
  was missing (the Prolog sources, `overlay.asm`, `edit-store.inc`, `fonts.map`, the
  newer tools and the workflows), and `lib-overlay.md` joins the README and features
  documentation tables

**Tests**

- new VICE test `tests/vice/time-ampm.py`: 13 settings, 7 refused arguments and both
  rollovers from 11:59:59, each checked on the stored hours and on what `time` prints
- new VICE test `tests/vice/edit-behaviour.py`: a scripted editing session whose saved
  files must match from build to build, and with `--big` a 63 KB file edited at its top,
  middle and end
- new VICE test `tests/vice/edit-undo.py`: undoing every step of an edit gives the
  original file back and redoing them gives the edit back; the 64 KB paste refusals and
  the selection limit, on a file 13 bytes short of it
- new VICE test `tests/vice/gortris-moves.py`: every move, turn and drop, read from the
  bitmap, through to the hi-score entry
- `tools/shots.py` captures without VICE's CRT emulation; `docs/img/edit.png` was
  re-shot
- `tests/run_py65.py --shard I/N` runs one of N shares of the py65 tests, balanced by
  running time, and each test's line shows its time. CI's `build` workflow runs three
  shares as parallel jobs, which keeps each job well inside its 25-minute limit.

---

## v1.2pr — 2026-12-17 (preview release 8)

Everything since `v1.2-preview-5`: GordonProlog gains file streams, strings and block
comments, `dir` shows each file's access and hides hidden files, a reader can wait for
a message in `ipc.lib`, and the sixth sample program is a text adventure. `ver` still
prints `v1.2pr`, `TASK_ABI` is still **9** and the kernel keeps its size, so a binary
built for the previous preview keeps its job; the task binaries were rebuilt and the
REU image re-seeded.

**Prolog** (`run prolog [program]`, [docs/prolog.md](docs/prolog.md))

- Edinburgh file streams: `see/1`, `seen/0`, `seeing/1`, `tell/1`, `told/0`,
  `telling/1` and `append/1`. `read/1` and `get_char/1` read the input file;
  `write/1`, `writeq/1`, `print/1`, `nl/0`, `tab/1`, `put_char/1` and `listing` write
  to the output file. Output collects in `prolog.out`, and `told/0` makes the file at
  exactly its size; a read-only file is refused, and `save`, `load` and `consult` wait
  for `told`
- double-quoted strings: `"..."` reads as the list of character codes, at most 63
  characters; `write/1` prints the text, `writeq`, `print`, `listing` and `save` quote
  it, and `""` is `[]`
- `/* ... */` block comments over lines, outside quotes, on the console and in files
- `get_char/1` gives `del` for the DEL key, and `put_char(del)` rubs out the character
  before the cursor (across a row's start too) and writes nothing to a file
- `dungeon.pl`, a sixth sample: a port of BENNAYM's adventure-game-prolog (MIT; credit
  and licence in the file and in `NOTICE`), with its map in
  [docs/img/dungeon-map.svg](docs/img/dungeon-map.svg) and a capture in
  [docs/img/prolog-dungeon.png](docs/img/prolog-dungeon.png)
- Prolog stays at 112 pool pages; resident code is 12,022 B (10 free in 47 pages), and
  the heap, stacks, name pool and predicate table keep their sizes

**Files**

- `dir` shows each file's access, `r` read-only or `w` writable, between its name and
  size, and BASIC's `DIR` does the same; both leave hidden files out, and `dir /h`
  lists them with an `h`
- `attrib +h`/`-h` sets and clears the hidden flag (directory entry bit 5);
  `tools/check-reu-fs.ps1` and `tools/reufs.py` know the bit
- the work files are hidden by the programs that create or open them: `basicwrk`,
  `musedit`'s `.wrk` and `.wrs`, `prolog.db` and `prolog.out`

**IPC**

- `kIpcPick` with X = channel + `$40` (`$40-$43` byte, `$C0-$C3` block) waits for a
  message, retrying the pick after `SYS_YIELD` with the channel parked on the task's
  own stack; a channel out of range is refused at once. Without the flag a pick never
  blocks
- `ipc.lib` stays 5 pool pages, with no kernel bytes and no semaphores

**Fixes**

- `consult` of a file with grammar rules answered `?`: the translation's internal
  request code stayed in `PL_S_ERR`
- in a file, a `/*` after a `%` opened a block comment
- the lines of an open `/* */` comment counted towards the clause's 127 characters
- `? syntax error, line N` wrapped at 256: the file's line counters and the error's
  line are 16-bit, printed by `plPrWord`

**Tests**

- new py65 tests `prolog_streams.py`, `prolog_strings.py` and `prolog_dungeon.py` (the
  whole walkthrough, checked on everything printed); `prolog_comments.py`,
  `prolog_dcg.py`, `prolog_files.py`, `prolog_io.py` and `ipctest` check 7 extended
- the VICE smoke golden follows `ipctest.com`'s size, the free-space lines and the new
  file; the four `dir` screenshots were re-recorded
- `docs/future-improvements.md` section 12 measures floating point in GordonProlog

---

## v1.2pr — 2026-12-16 (preview release 7)

**GordonProlog** — the OS's crowning achievement: a serious programming language,
written from scratch for the 6502 and built on everything the OS offers. `ver` still
prints `v1.2pr` and `TASK_ABI` is still **9**; the kernel changes five key-table values
and nothing else.

**The language** (`run prolog [program]`, [docs/prolog.md](docs/prolog.md))

- Edinburgh syntax and a fixed standard operator table; unification, backtracking, `!`,
  `->`, `;`, `\+`, `call/1`, `once/1`
- the type tests, `functor/3`, `arg/3`, `=../2`, `copy_term/2`, `term_variables/2`,
  `==`, `compare/3` and the standard order's `@<` `@>` `@=<` `@>=`
- `findall/3`, `bagof/3`, `setof/3`; `sort/2`, `msort/2`, `keysort/2`; a list library
  (`append`, `member`, `length`, `reverse`, `nth0`, `nth1`, `last`, `select`,
  `sum_list`, `max_list`, `between`)
- 32-bit integer arithmetic: `is/2`, `+ - * / // mod abs sign`, the six comparisons
- grammar rules: `-->` with terminals, `{Goal}`, `!`, `\+`, `;`, `->`, run by
  `phrase/2,3`
- `assert`, `asserta`, `retract`, `retractall`, `abolish`, `clause/2`
- `read/1`, `get_char/1`, `put_char/1`, `write/1`, `writeq/1`, `print/1`, `nl/0`, `tab/1`
- `consult`, `load`, `save` and `listing` of `.pl` text files; five sample programs in
  the image (`family`, `hanoi`, `lists`, `maths`, `queens`)

**How it fits**

- the interpreter's 15 KB of cold code is ten overlay pieces in `prolog.ovl`, taking
  turns in one 2 KB window through `overlay.lib`: the whole system runs in 112 of the
  pool's 115 pages
- clauses are compiled into records in `prolog.db`, a 64 KB REU file, fetched by first
  argument when a call could match them and compacted when the file fills: 1,500 facts
  and 400 rules fit together
- a sliding garbage collector frees what a running query no longer uses; the heap holds
  3,328 cells, the environment stack 128 frames, the predicate table 95 user predicates
- `prolog.fnt` (`gordon.fnt` plus five glyphs) is installed while Prolog runs, and
  SHIFT with `-`, `=`, `*`, up-arrow and `@` types `_`, `\`, `{`, `}` and `@` in every
  task; `setfont prolog` shows them in `edit` and `type`

**Fixes**

- a long session could not start `prolog`: the 704-byte instance heap still held dead
  buffers (the shell's own commands, `basic` and a `musedit` pair leave sizes nothing
  asks for again), and the spawn scavenge matched them on exact size. A dead slot's
  buffer or an orphan free-list entry now serves any request its capacity covers, so
  `run prolog` starts at the end of the smoke session (its entry is in
  [docs/bugs-archive.md](docs/bugs-archive.md))

**Tests**

- seventeen py65 tests cover the reader, unification, the solver, the built-ins, the
  arithmetic, the console, the collector, the files, the limits, the database file,
  grammar rules, input and the font, and a corpus of programs checks every answer against reference answers
- the VICE smoke session ends with `run prolog` (the banner, `X is 2 + 3 * 4.` answered
  `X = 14.`, `halt.` back at the shell), `tests/py65/prolog_bench.py` times a benchmark
  corpus — about 40 to 50 logical inferences a second — and `docs/prolog.md` records
  the measurements

---

## v1.2pr — 2026-12-15 (preview release 6)

Everything since `v1.2-preview-3`: a task can keep code it runs rarely in overlay files
and bring it into a window inside its own image, `basic` gains a pool page, and five
faults are fixed. `ver` still prints `v1.2pr` and `TASK_ABI` is still **9**, so a binary
built for the previous preview keeps its job; the kernel and the task binaries were
rebuilt and the REU image re-seeded.

**Overlays**

- `overlay.lib` (lib 13, lazy, 5 pool pages, shared and reentrant) loads a task's
  overlays: `<stem>.ovl` holds the directory and `<stem>.ov1`..`<stem>.ov9` the code —
  files of up to 64 KB, at most 31 overlays, each no bigger than a window of up to 4 KB
  inside the task's own image
- the build assembles each overlay at the window's address and derives its fixups
  exactly as a task body's; `overlay.lib` adds the task's page delta to each one, so the
  loader and the task's own file are untouched — no header field, no `TASK_ABI` change
- `ovltest.com` is the shipped example: three overlays in two files (`ovltest.ovl`,
  `ovltest.ov1`)
- `tools/check-task-headers.py` refuses an overlay set beside a `KF_REENTRANT` task (its
  instances share one code copy and so one window) and beside a library; the generator
  refuses `overlays` on a `kind: "lib"` entry
- `docs/lib-overlay.md` is the library's reference and task-guide §16 the task side;
  `tests/py65/overlay_load.py` (33 checks) and `tools/py65overlay.py` cover the
  directory, the load and the relocation

**Space**

- `basic` 63 -> **62** code pages (16,095 -> 15,854 B): its footprint is 105 pool pages
  with a margin of 10, where it was 105 with a margin of 9. `musedit` is unchanged at 71
  code pages, margin 6
- `fp.lib` 70 B smaller: `fpExec` saves the stack pointer on entry and every error
  restores it, so an error raised at any depth reaches the caller

**Fixes** (each has its entry in `docs/bugs-archive.md`)

- `TAN` returned the right magnitude with a sign that depended on the argument's low
  bits (#248)
- a function defined with `DEF FN` was "undefined", or returned 0 (#249)
- `basic` could die silently while program lines were being typed (#250)
- `fp.lib` lost errors raised below a handler's own level, so `print exp(200*log(2))`
  printed `200` and `POW` could hang (#251)
- a deep GOSUB/FOR recursion in `basic` overran its stack page and killed the task, or a
  neighbour: EhBASIC's stack floor is now 80 bytes, the depth the kernel's IRQ and
  library calls need (#252)

**Tooling and gates**

- `tools/new-task.ps1` scaffolds a task, a command or an overlay set
- `tools/gen-vice-labels.py` writes the kernel's labels for the VICE monitor
- `measure-cycles.py` gains named cycle groups for the frame NMI, the loader and
  `printString`, and the ceilings follow the paths they measure
- the smoke session adds BASIC errors, a load refused for room and a second `musedit`
  pair; the golden is 192 lines

**Also**

- the shell's built-in screen clear is `cls` (BASIC's spelling) instead of `clear`
- **14** libraries, **26** commands and 56 library call entries in the image
- the overlays plan is implemented, so it retires out of the repo to
  `Documents/GordonOSPlans/` and `docs/future-improvements.md` loses what shipped

---

## v1.2pr — 2026-12-15 (preview release 5)

Everything since `v1.2-preview-2`: the whole machine gets a regression net. Nothing
in the kernel, a task, a library or the REU image changed — the binaries and the image
are the ones the last preview shipped, `ver` still prints `v1.2pr` and `TASK_ABI` is
still **9**.

**The smoke session**

- `tests/vice/smoke.py` boots the image, types one fixed script — boot, `ver`, `help`,
  `ps`, `dir *.com`, `dir *.mus`, `attrib`, a refused `del`, `fsinfo`, `run basic`
  with its `DIR` and `exit`, a task with the display switched away and back and a
  `kill`, then `pool` — records the screen after each step and compares the whole log
  with `tests/vice/golden/smoke.txt` (136 lines); a difference is a unified diff and
  exit 1
- `--update` rewrites the golden, `--selfcheck` proves the comparison catches a
  changed line and a missing one without an emulator
- the screen is the character matrix decoded through `charsets/gordon.fnt`; the block
  cursor's own cell is blanked by position (the video matrix's tail, `$07E8`/`$07E9`)
  so an idle screen settles, and each step waits for the screen to stop changing
  instead of sleeping a fixed time

**Run by CI**

- `.github/workflows/vice.yml` builds the tree, installs VICE and `xvfb`, runs the
  session under `xvfb-run` nightly at 03:41 UTC and on request, then the selfcheck
- Ubuntu's `vice` package ships no C64 ROMs, so the workflow unpacks the three it
  needs (`kernal-901227-03.bin`, `basic-901226-01.bin`, `chargen-901225-01.bin`) from
  the repository secret `C64_ROMS_B64` and says exactly what to add when it is absent
- `docs/future-improvements.md` loses C3 — the last item of the closed plan's tail that
  was still open — and `tests/README.md` and `docs/development.md` describe the session,
  its golden and the secret
- the figures a release changes are corrected in `docs/memory-map.md`,
  `docs/architecture.md`, `docs/plans/overlays.md` and the plan: `basic` 16,095 code
  bytes (33 B before a 64th page), `fswrite.lib` 2,046 B, 25 commands in the image

---

## v1.2pr — 2026-12-14 (preview release 4)

Everything since `v1.2-preview-1`: the filesystem gains a read-only flag, a new
`attrib` command toggles it, and `del`, `rename`, `dir` and BASIC's `DIR` honour it.
`ver` still prints `v1.2pr` — the stage has not changed — and `TASK_ABI` is still
**9**, so a binary built for the previous preview keeps its job.

**Read-only files**

- every file `tools/build-reu.ps1` seeds carries a read-only bit
  (directory entry flags bit 6) except the tunes, which `musedit` saves over
- `kReuDelete` and `kReuRename` refuse a flagged entry with code 8, so a system file
  cannot be deleted or renamed by accident. `del` prints `? <name> is read-only`,
  `rename` prints `? read-only`, and `dir` marks the entry with `*` after its size —
  as does BASIC's `DIR`
- the new `attrib` command lists the bit and toggles it (`attrib`,
  `attrib +r <pattern>`, `attrib -r <pattern>`); it edits the directory page under
  `SEI`, the same read-modify-write window `compact` uses
- `tools/reufs.py` shows the bit in `ls`, takes it on `put --readonly`, refuses to
  replace or delete one unless `--force`, and the window marks it with `*`;
  `check-reu-fs.ps1` validates the flag byte and counts the read-only entries
- `basic` 16,127 -> **16,095** code bytes and still **63** pages: `DIR`'s two pad
  loops are one routine and its size pad a four-threshold table walk
- `tests/py65/fs_readonly.py` covers the refusal and duplicate rules (15 checks)

---

## v1.2pr — 2026-12-14 (preview release 3)

Everything since `v1.1pr`: the pool grew by two pages and both big tasks shed some,
BASIC's printed text moved to the REU filesystem, and the surface cursor record is
kept in step. `ver` prints `v1.2pr`; `TASK_ABI` is still **9**, so a binary built for
the previous preview keeps its job, and the binaries and the image keep their names.

**Space**

- the task pool is **115 pages** (was 113): the 1 KB loader/scroll scratch is 512 B at
  `$C600-$C7FF`, and `pcShadowScroll` copies the shadow row by row
- `gfx.lib` 26 -> **25** pages with no routine slower; `mouse.lib` 2 -> **1** (293 ->
  251 B, on a 3-byte per-task record)
- `basic` 65 -> **63** code pages: every string it printed is a REU file, `basic.msg`
  (32-byte slots, ASCII for EhBASIC's own text and screen codes for `kPrintString`'s),
  read one slot at a time into the instance buffer
- `musedit` 72 -> **71** code pages; a pair keeps its own window set, so `sid.lib`
  stops refilling it
- `string.lib`: a cheaper `strcmp` (wildcard walk, exact-suffix fast paths), then 47 B
  taken back off it
- the loader drops `markPagesUsed`, folds `reuFsInitBoot`'s capacity into constants,
  names the band spares and sheds five redundant `sei`
- the filesystem tags a directory page, so a 512-slot walk makes 64 page DMAs instead
  of 512, and `kReuDirEntry` does less work per entry

**Machine safety**

- the kernel refuses to boot on an REU smaller than 16 MB, and says so on screen
- the self-evict sufficiency test is a trial on the bitmap, not a page count
- `compact` clamps its chunks at the bank edge

**Displays**

- a surface's cursor record is kept in step as its owner prints (`curSyncTail`), and
  every display hand-over un-draws the outgoing blink block, so `run basic` then
  `exit` returns the shell at the right cell with no phantom block

**Also**

- the shell's `pool` lists its rows in page order
- `docs/plans/overlays.md` — the plan for overlaying `basic` and `musedit`

---

## v1.1pr — 2026-12-13 (preview release 2)

Everything since `v1.0-preview-1`: the two-chip player, the editor's pairs, and the
holiday demo with its tune. `ver` prints `v1.1pr`, because the task interface moved
(`TASK_ABI` 4 to 9) and a binary built for the first preview is refused; the binaries
and the image keep their names.

**Two SID chips**

- `sid.lib` plays a `<name>.mus` and its `<name>.str` as a **pair**, one half per chip,
  each with its own play clock (`$4048` for the second), its own `FLG` and its own `MS#`
- one stream is resident and the other waits in a per-stream REU shadow, swapped in for
  its own tick, so both halves stay in step and no task-visible state doubles
- the chip a stream writes is a base it carries, so `$D400` and `$DE00` are the same
  player; `$DF00` is refused, because that is the REU's own register block
- `kSidPlay` takes the mode in `A`: `0` a `.mus` image in RAM, `1` streamed from the REU,
  `2` a **pair** on two chips (a 20-byte config), `3` **mirror** (one stream written to
  both chips), `4` one stream on the second chip alone
- a running pair publishes the second chip's base at `$401E/$401F`, so `kSidHush`,
  `sidrst` and `kill` silence a chip whose player is gone
- a pair may name the **same three windows for both streams**: the player records which
  stream filled each, so a shared set plays identically and costs three pages, not six

**`sidplay`**

- modes `3` (a pair), `4` (the left channel alone), `5` (mirror) and `6` (the right half
  on the second chip), with `? no .str` / `? no sid2` when the machine or the filesystem
  cannot give it what it asked for
- new guide, [`docs/sidplay.md`](docs/sidplay.md), with every argument and mode

**`musedit` on a pair**

- `run musedit <name> 2` opens a tune as a pair, and a `<name>.str` beside a `.mus` makes
  the pair on the next run
- `V` trades halves and keeps the row, so switching and switching back does not lose the
  place; the half on screen is the one the head marks, the one `SPACE` plays and the one
  a save starts from
- one `SHIFT`+`S` writes both halves, a quit warns about both, and undo/redo is per half
- a pair names one three-page window set for the editor, so a play still fits with the
  editor up — the play evicts the shell and takes its 17 pages for `sid.lib`

**The holiday demo, and a new tune**

- `run hnydemo`: a multicolour tree revealed a row a frame, colour-changing lights,
  asterisk snowfall drawn through `kGfxChar` under the kernel's XOR pixel op, and
  "Season's Greetings" across the bottom two rows
- it plays `fuguegm` — J. S. Bach's Fugue in G minor (BWV 578), six voices, SID by
  James E. Grant — as a pair, one half per chip, from a thread child
- `music/fuguegm.mus` and `.str` join the image, credited in `NOTICE`; sixteen tunes
  ship now, three of them pairs

**Tools, tests and the build**

- `tools/sid-trace.py`: a tick-aligned register trace, the oracle the mono output is
  compared against
- `tests/vice/sidstereo.py` (the two-chip player) and `tests/vice/musedit-pair.py` (the
  editor on a pair, seventeen checks), both exiting non-zero on a failure
- `tools/build-kernel.ps1` rewrites the call-count numbers and verifies again, so a new
  call site can never stop a local build; CI's own gate still fails a push that skipped it
- `hnydemo` is single-instance, because it holds `sid.lib`

---

## v1.0pr — 2026-12-12 (preview release)

Everything since `v1.0-beta9`: the Performance and Space plan landed whole, then sprite
multiplexing and the read-only filesystem check on top of it. Package and run as before
— the binaries are the same names, the image is the same shape.

**Scheduler and speed**

- a task that switches to itself is no longer saved and restored
- any-key waits check for a key before scanning the keyboard
- no status poll after the scheduler's fixed-size REU transfers
- glyphs are DMA'd straight from the font into the screen
- input waits and key waits block instead of polling
- `BRK` kills the faulting task, and RUN/STOP+RESTORE breaks the focused task

**Libraries**

- the twenty-three cold stubs are one generic stub, which frees 42 call slots
- `filesys.lib` splits into `fsread.lib` (read half) and `fswrite.lib` (write half),
  so a task that only reads does not hold the write half
- `joy.lib` (either control port) and `screen.lib` (the surface calls a command needs)
- the interactive line editor moves into `string.lib`

**Space and the pool**

- twenty task slots instead of twenty-four
- the per-task `readStr` state moves into the kArg DMA shadow; `taskStackReuLo/Hi`
  is gone
- the shell's own messages move into the REU as a file (`shell.msg`), a slot at a
  time
- the eight sprite slots consolidate into one run at `$0200-$03FF`
- the kernel layout is repacked, and the REU address space is re-partitioned

**Display**

- a per-task frame hook: a task's own code, run from the NMI once per displayed frame
  and again at each raster line it asks for
- raster splits through a CIA #2 timer B, with the line converted to a count against
  the beam's own position
- the sprite commit and the frame counter move into the NMI
- **sprite multiplexing** — `sprmult.lib`: sixteen virtual sprites on the VIC's eight
  hardware slots, sorted, split into parts and re-parked down the screen at scheduled
  splits; demo `run sprmult`
- sprite state (shadow, sheet records, frame indices) is per task and handed over with
  the display, so two sprite tasks coexist
- a per-task fine scroll, applied below the picture once a frame; demos `run ticker`
  and `run pan`
- colour-bar demo `run bars`, from 17 splits a frame

**Loader and tasks**

- `TASK_ABI`: the task header carries an interface version, and a task built for
  another version is refused with error 14 (`? built for another gordonOS`)
- `compact check`: a read-only filesystem walk that reports the file and deleted-slot
  counts and the bytes `compact` would reclaim, naming the bad slot if the directory
  is inconsistent

**Fixed**

- `compact` keeps the font record valid, so `setfont` still works after a compaction
- a newly loaded task can no longer be woken before the loader has finished with it
- drawing to a background surface no longer corrupts it
- `granim` and `grview` stop loading `gfx.lib` without calling it
- `edit` declares the `string.lib` it calls
- a half-typed shell line no longer survives switching screens

**Tests, CI and docs**

- CI builds the kernel and the tasks, and runs the source-only gates on every push
- py65 functional tests of the kernel's routines, and a VICE suite driven over the
  binary monitor
- the architecture reference, the library references, the programmer's guide,
  `limitations.md` and `writing-relocatable-tasks.md` are checked against the built
  tree

---

## Release history

The betas all printed the same string, `v1.0bt`, so the tag is what told one beta from
another. From `v1.0-preview-1` on, the string the machine prints carries the stage too,
so the tag and the banner agree.

| Tag | Date | What it was |
|---|---|---|
| `v1.0-beta` | 2026-10-17 | the first tagged build — `GordonOS v1.0 beta` |
| `v1.0-beta2` | 2026-11-14 | the editor's stream, and the tune-corpus work |
| `v1.0-beta3` | 2026-11-15 | the flood fill tests its surface once per call, not once per pixel |
| `v1.0-beta4` | 2026-11-22 | musedit, optimised |
| `v1.0-beta5` | 2026-11-22 | a per-task REU workspace, and a block IPC path in `ipc.lib` |
| `v1.0-beta6` | 2026-11-22 | a voice's `HLT` is a boundary, so commands can be written there |
| `v1.0-beta7` | 2026-11-22 | dotted lengths, note entry and the 64th's mark |
| `v1.0-beta8` | 2026-11-22 | a freshly seeded REU image |
| `v1.0-beta9` | 2026-11-26 | a freshly seeded REU image |
| `v1.0-preview-1` | 2026-12-12 | the first preview: the Performance and Space plan, sprite multiplexing, the frame service and `compact check`; `ver` prints `v1.0pr` |
| `v1.1-preview-1` | 2026-12-13 | the two-chip player (`sid.lib` pairs, `sidplay` modes, `musedit` on a pair) and the holiday demo with `fuguegm`; `ver` prints `v1.1pr` |
| `v1.2-preview-1` | 2026-12-14 | the 115-page pool, `gfx.lib` at 25 pages and `mouse.lib` at 1, BASIC's text in `basic.msg` (63 code pages) and `musedit` at 71, the directory page tag, the 16 MB REU check, the cursor record kept in step; `ver` prints `v1.2pr` |
| `v1.2-preview-2` | 2026-12-14 | read-only files, the `attrib` command, the `*` read-only marker in `dir` and BASIC's `DIR`; `ver` prints `v1.2pr` |
| `v1.2-preview-3` | 2026-12-15 | the headless VICE smoke session, its golden log and the nightly `vice` workflow; `ver` prints `v1.2pr` |
| `v1.2-preview-4` | 2026-12-15 | task overlays (`overlay.lib`, `ovltest`), `basic` at 62 code pages, five fixes, the shell's `cls`, `new-task.ps1` and the VICE labels; `ver` prints `v1.2pr` |
| `v1.2-preview-5` | 2026-12-16 | **GordonProlog**: a Prolog interpreter task in 112 pool pages -- ten overlay pieces, a 64 KB REU clause database, a sliding collector, `prolog.fnt` and five shifted keys -- and the instance buffer adopted by capacity instead of exact size; `ver` prints `v1.2pr` |
| `v1.2-preview-6` | 2026-12-17 | Prolog file streams, strings, block comments and `dungeon.pl`; `dir` access letters and hidden files, `attrib +h/-h`; a waiting `kIpcPick` in `ipc.lib`; `ver` prints `v1.2pr` |
| `v1.2-preview-7` | 2026-12-18 | the editor's document, line index, clipboard and undo history in hidden REU working files (4,096 lines, 64 KB), undo and redo, a font per extension (`fonts.map`); the clock's AM/PM fix and 24-hour `time`; `gortris` a pool page lighter (52); the build's three py65 shares; the REU images re-seeded; `ver` prints `v1.2pr` |
| `v1.2-preview-8` | 2026-12-19 | `musedit` in five overlays sharing a 2,304-byte window (64 code pages, 107 pool pages), the command picker as a popup list worked by keyboard or pointer, signed operands, `TPS`/`RTP` as semitone counts; `REL` decoded as `REL` (Bug #256); three new py65 tests; the REU images re-seeded; `ver` prints `v1.2pr` |
| `v1.2-preview-9` | 2026-12-19 | two more two-chip Bach transcriptions (`cpcts12` Contrapunctus XII rectus, 56 bars; `cpcts04` Contrapunctus IV from *The Art of Fugue*, 138 bars, 21 `FLG` landmarks) and **`bchdemo`** (58 pool pages): the tune drawn from the player's own published clock as a four-lane, 40-line roll, with a caption line the tune drives through `FLG`; both REU images re-seeded; `ver` prints `v1.2pr` |
| `v1.2-preview-10` | 2026-12-20 | a surface that is not displayed scrolls its own REU slot, so a background task (a shell running `dir`) keeps its scrollback; the opt-in char mirror armed by `maze` and `basic`; a sharer no longer overwrites the surface's cursor ON byte (Bug #257); the screenshot table's two columns balanced; the REU images re-seeded; `ver` prints `v1.2pr` |
| `v1.2-preview-11` | 2026-12-21 | **C task development** (experimental): host cc65 V2.19 compiles C into relocatable `.com`/`.tsk` tasks with all 114 kernel entries, 12 syscalls and 56 library call rows bound; the `src/clib/` runtime, hand-written 6502 `printf`, `gos_float`/`gos_fp_*` over `fp.lib`, 17 demos, `c.md`/`c-reference.md`, F5/cross-platform cc65 setup and Bug #258 (`gxString` preserves `dataPtr`); the smoke golden's dir figures checked in gates and re-recorded for the two Bach tunes; VICE session image copies cleaned up; both REU images re-seeded; `ver` prints `v1.2pr` |
| `v1.2-preview-12` | 2026-12-21 | the rest of the C toolchain (experimental): hand-written 6502 `printf`/`sprintf`/`puts`/`atoi`/`fp.lib` wrappers, C overlays through `overlay.lib`, generic `zpReserved` layout (Bug #259), C threads and `cthread`, the complete C reference with keyword/stdlib/library appendices, raster hooks and `extraSources`, and font files aligned to real REU bank boundaries (Bug #260); 18 C demos; both REU images re-seeded; `ver` prints `v1.2pr` |
| `v1.2-preview-13` | 2026-12-21 | the C sprite clone pair `csprdm1`/`csprdm2` and the C-versus-assembly optimisation guide; cc65 `CC_OPT` flags (`-O -Oi -Os -Or --register-space 16`) for every C source, the 16-byte `zeropage.s` register bank with `sp`/`c_sp` compatibility and `$02/$50` C windows, C task-mode flags and validation (`rerunnable`, `notEvictable`, `KF_REENTRANT` refused), the cursor-order fix for C `.tsk`s; 20 C demos; both REU images re-seeded; `ver` prints `v1.2pr` |
| `v1.2-preview-14` | 2026-12-22 | Linux/macOS build portability (`$PythonExe` in the build scripts, cc65's `none.lib` layout, the Python venv/pip path and py65's role in the docs); the GordonOS 6502 assembly Copilot skill; both REU images re-seeded; `ver` prints `v1.2pr` |
| `v1.2-preview-15` | 2026-12-22 | Tier 1 C runtime size reduction: every C task binary smaller (78,701 -> 66,726 B, 15.2%); args opt-in and direct `main`, `conv`/`charset`/`fp` archive splits, `zerobss` removal, FS shim tail helper and `kReuDirEntry` fix; all 20 C demos execution-tested (`c_demos.py`/`c_fsres.py`); refreshed benchmark docs; both REU images re-seeded; `ver` prints `v1.2pr` |
| `v1.2-preview-16` | 2026-12-22 | Tier 2 C runtime size reduction: lazy shared `stdio.lib` (`printf`/`puts`/`malloc`/`free`, lib 14), generic fixed-ZP allocator, C-source library build path, `libc.spec` aliases and derived `LIB_STDIO` masks, py65 stdio loading, updated docs/tests/inventories and both REU images re-seeded; 20 C task binaries 66,726 -> 40,485 B (-39.3%, -48.6% from baseline); `ver` prints `v1.2pr` |
| `v1.2-preview-17` | 2026-12-22 | Tier 3 C runtime size reduction: shared charset/syscall/name helpers in `stdio.lib` (1,530 B, 8 entries), compact assembly startup, thread/argv/exit compaction, updated docs/tests/inventories and both REU images re-seeded; 20 C task binaries 40,485 -> 37,128 B (-8.3%, -52.8% from baseline); `ver` prints `v1.2pr` |
| `v1.2-preview-18` | 2026-12-23 | maintainability and hardening: size/budget ratchet, shared `gordon_facts` parser and JSON view, layout consistency checks, generated doc facts and README file tree, pinned-toolchain validation/bootstrap, loader/ABI/fuzz/eviction/restore/interrupt tests, quick VICE smoke and F5-aligned VICE sessions, hardware checklist, Windows CI gates, VS Code Testing/IntelliSense integration, `kLibHold` high-mask cleanup and documentation sweep; `ver` prints `v1.2pr` |
| `v1.2-preview-19` | 2026-12-23 | EhBASIC `fillBlock` REU bank-start fix and `basic_fill_block.py` regression; future-features roadmap plan; corrected roadmap history note; generated README source-layout/file tree; both REU images re-seeded; `ver` prints `v1.2pr` |
| `v1.2-preview-20` | 2026-12-23 | Roadmap phases 0-3: `crash`/`poolchk` diagnostics; `more`/`manual`/`hex`/`grep`/`wc`/`sum` text utilities; shell `pool`/`fsinfo`/`alias` moved to `.com`, `shell.cfg` alias scanning with no four-entry limit, `ls`/`lsh`/`ll` defaults, `alias.com`, `runbatch` `$1`/`$2`, `docs/shell.md`, Prolog out-of-memory message, refreshed VICE goldens; `ver` prints `v1.2pr` |
| `v1.2-preview-21` | 2026-12-24 | REU filesystem directories: format v2 (`DIR`, parents, version 2), `dir.lib`, `mkdir`/`rmdir`/`cd`/`pwd`/`setpath`, `.`/`..`, `path.cfg`; path operands for shell commands; seeded folders `/gordonos`-`/docs`; BASIC `/basic` and task-cwd saves; Prolog `.pl` transfer conversion; folder-aware `reufs.py`/`reufs-gui.py`; C directory bindings; `edit` limit/cascade fixes; `ver` prints `v1.2pr` |
| `v1.2-preview-22` | 2026-12-24 | Dual-format ASCII/screen-code text in `edit` (second-arg ASCII mode), `type`, `more`, `manual`, `grep` and `wc`; `hex` 8-byte/39-column paged output; RUN/STOP stopping `dir`, `type` and `hex`; C runtime `waitkey.s` ring helpers; `shell.cfg` space-padded; updated docs/tests/baseline and REU images; `ver` prints `v1.2pr` |
| `v1.2-preview-27` | 2026-12-26 | `cc65GordonOS` `v2.19-gos9` and C optimisation round 2: constant unsigned/signed division and modulo strength reduction, inline constant stack add/sub and helper peepholes, fully/4-way unrolled 16x16 and 8x16/8x8 multiply loops, 22 `check-peephole.py` checks, benchmarks -51.1% long / -26.9% int / -17.5% ctrl; 29 C tasks 105,567 B / 85,345 code / 6,370 fixups / 344 pages; toolchain pin/docs/roadmap/baselines/REU refreshed; `ver` prints `v1.2pr` |
| `v1.2-preview-26` | 2026-12-25 | **GordonChess** (`grchess`): custom-glyph cc65-Chess port with three REU overlays, 1351 mouse pointer/hover/right-click STOP, four AI levels, REU undo ring, 1 KB alternate C stack for search saved/restored via REU, smoother search mouse polling and AI interrupt/resume fixes, `docs/grchess.md` + VICE screenshots, `tests/py65/grchess.py`; 29 C tasks 105,039 B / 84,585 code / 6,486 fixups, `grchess` 108 code pages / 115 live; `ver` prints `v1.2pr` |
| `v1.2-preview-25` | 2026-12-25 | C thread/semaphore helpers: `gos_thread_spawn_arg` + join result, `gos_thread_self`, `gos_sem_init`/`wait`/`signal` over syscalls 10/11 with 1-3 guards, py65c semaphore emulation, expanded `cthread`/`c_thread.py`, thread-safety docs, `__fastcall__=` IntelliSense define, refreshed baselines/doc facts/REU images; `ver` prints `v1.2pr` |
| `v1.2-preview-24` | 2026-12-25 | cc65GordonOS `v2.19-gos8` and Step 16: `--gos-peephole` enabled for all 29 C entries, helper result tracking, strength reduction/inlining/frame/local-helper/pointer-store passes, 4 code pages and 4 live pool pages saved, C tasks 70,989 B / 56,363 code / 3,701 fixups, macOS x64 toolchain asset added, `docs/cc65-optimizations.md`, refreshed baselines/goldens/REU images; `ver` prints `v1.2pr` |
| `v1.2-preview-23` | 2026-12-25 | cc65GordonOS `v2.19-gos7` integration: stripped fork `gos` target, direct `ld65` GOS output, per-task `ccOpt` (`whole-program`, `gos-stack-opt`), owned `gos.lib` pruning, native C `float`/`double` + `<math.h>` + task-local `%f`, `cfp` migration and removal of `gos_float`/`gos_fp_*`, broad measurement baseline and REU image refresh; `ver` prints `v1.2pr` |

Before `v1.0-beta` the project carried no tags.
