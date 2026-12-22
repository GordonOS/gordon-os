# C runtime binary size plan

Goal: shrink the C runtime carried inside each C task binary in `tasks-out/`, without
changing any observable behaviour (program output, syscalls, stack/zero-page contract,
relocations, library masks, file formats). Every step is measured and tested before its
checkbox is ticked.

Measurements are from the 20 `lang: "c"` tasks in `tools/tasks.json` at the start of
this work (baseline: 78,701 B total binaries; 63,599 B code bodies; 4,971 fixups).

| Baseline item | Size in the task binary | Tasks |
|---|---:|---:|
| `printf.s` | 1,257 code + 104 fixups = 1,465 | 17 |
| `args.s` | 224 code + 112 BSS + 19 fixups = 374 | 20 |
| `conv.s` | 179 code + 114 BSS + 22 fixups = 337 | 11 |
| `charset.s` | 135 code/table + 2 fixups = 139 | 20 |
| `crt0.s` + `start.c` | 33 + 66/72 | 20 |
| `zerobss` + `callmain` (none.lib) | 35 + 27 | 20 |
| shims (per task) | 4-102 each; `cfs` 936 total | varies |
| BSS zero bytes stored in the image | 5,046 total | 20 |
| fixup table | 9,982 total | 20 |

## Tier 1 - mechanical, no ABI change

- [x] **0. Branch and baseline.** Create branch `c-runtime-tier1`, record per-task
  baseline sizes, confirm the existing build and C tests pass.
- [x] **1. Argument setup opt-in and direct `main` call.** Only `hello` and `ctsk` use
  `argc`/`argv` (18 of 20 tasks are `main (void)`). Add `"args": true` for those two in
  `tools/tasks.json`, define `GOS_ARGS`, skip `gos_args()` and omit `args_s.o` for the
  other 18, and call `_main` directly from the runtime instead of through cc65's
  `callmain`/`initmainargs`. `cc-build.py` refuses a source whose `main` takes
  parameters without `"args": true`. Measured gain: **-7,525 B** total (419 B on each of
  the 18 no-argument tasks; `hello` and `ctsk` grew 15/2 B in this step and fell again
  after the later steps). Tests passed: all C py65 tests, `cc-build.py --selftest`, full
  build and source gates.
- [x] **2. Split `conv.s` into per-symbol objects.** Split it the same way `shims.s` is
  split by `cc-build.py`: `_gos_scr1`, `_gos_scr2` (with a shared `_gos_scr_common`),
  `_gos_asc_inplace`, `_gos_dynbuf` (with its 81-byte BSS), and `_gos_err` (1-byte BSS)
  as separate archive members. Measured gain: **-2,953 B** total across the 11 tasks that
  link any of them (`cfp`/`covl` only need `_gos_err`; `cgfx`/`cspr*` only
  `_gos_scr1`; `cstring` only `_gos_asc_inplace`; `cvol` only `_gos_dynbuf`). Tests
  passed: C py65 suite, build and source gates.
- [x] **3. Drop `zerobss`.** The linker already writes the BSS zeros into the task body
  and the loader copies the whole body including them, so the C runtime's `zerobss`
  pass is redundant. Remove the `jsr zerobss` from `crt0.s`. Measured gain: **-840 B**
  total (about 42 B per task where the none.lib helper and fixups drop). Verified the
  BSS range is zero in the built bodies; C py65 tests passed.
- [x] **4. Split `charset.s` converters.** Keep the 96-byte table (an algorithmic
  rewrite was measured and is not smaller overall because the reverse map needs its own
  code) but put `_gos_to_screen`, `_gos_to_ascii` and the shared table in separate
  archive members, so a task needing only one direction omits the other converter.
  Measured gain: **-330 B** total (20 B on each single-direction task). Tests passed:
  `c_charset.py` (every byte round-trip) and the C py65 suite.
- [x] **5. Split `fp.s` wrappers.** Put the shared `fpLoad1`/`fpLoad2`/`fpSave1`/`fpBin`/
  `fpUn` helpers in one archive member and each `gos_fp_*` wrapper in its own, so a
  task pays only for the wrappers it calls. `thread.s` stays whole because its four
  entry stubs share one table and stack block. Measured gain: **-206 B** in `cfp`
  (the only shipped wrapper user); larger for future tasks using only a few wrappers.
  `c_fp.py`, `c_runtime.py` (all wrappers) and `c_libmask.py` passed.
- [x] **6. Factor filesystem shim result tails.** The READ and WRITE families repeat the
  same 21-byte success/failure tail (clear/set `gos_err`, return 0/1 in A/X) in every
  FS shim. Move it to one shared helper and call it, keeping the carry and register
  contract identical. The six simple tails plus `kReuDirEntry`/`kReuReadAt` use it;
  `kReuLoad`/`kReuFindFile` keep their inline tails because a single-use task would
  grow by more than the helper costs. Measured gain: **-121 B** total, all in `cfs`.
  Added `tests/py65/c_fsres.py`, which exercises the shims whose result tail changed
  (plus `kReuLoad` and `kReuFindFile`) on success and failure; build and C tests passed.
- [x] **7. Tier 1 verification.** Full rebuild (`verify-map.ps1`, `build-tasks.ps1`,
  `build-reu.ps1` to a scratch image and the tracked images), all source gates,
  `check-reu-fs.ps1`, `check-reu-current.ps1`, `check-smoke-golden.py`,
  `measure-cycles.py --max`, and the complete `tests/run_py65.py` suite (three shards).
  All passed. Record the final per-task and total byte reduction in this document and
  tick the checkboxes. The VICE end-to-end smoke run was skipped by request. The C task
  suite now includes `c_demos.py` (every remaining C demo: `ctime`, `cscreen`, `cfs`,
  `cvol`, `cgfx`, `csid`, `cipc`, `cmouse`, `cjoy`, `cspr`, `csprm`); that test caught
  and fixed the `kReuDirEntry` shim overwriting its A argument (the index low byte)
  before the kernel call.

Tier 1 total: **78,701 B -> 66,726 B (-11,975 B, 15.2%)**, with all 20 C task binaries
smaller (code 63,599 -> 53,152 B; fixup tables 9,982 -> 8,454 B).

| Task | Before | After | Saved | Code body before -> after |
|---|---:|---:|---:|---:|
| `hello` | 3,276 | 3,249 | 27 | 2,614 -> 2,595 |
| `cgets` | 3,711 | 3,250 | 461 | 2,983 -> 2,580 |
| `ctsk` | 2,967 | 2,927 | 40 | 2,359 -> 2,327 |
| `cstring` | 4,507 | 3,734 | 773 | 3,667 -> 2,994 |
| `ctime` | 2,865 | 2,382 | 483 | 2,247 -> 1,824 |
| `cscreen` | 2,941 | 2,458 | 483 | 2,329 -> 1,906 |
| `cfs` | 6,688 | 5,894 | 794 | 5,504 -> 4,808 |
| `cvol` | 3,371 | 2,768 | 603 | 2,701 -> 2,168 |
| `cgfx` | 2,630 | 1,874 | 756 | 2,066 -> 1,408 |
| `cfp` | 5,606 | 4,581 | 1,025 | 4,574 -> 3,683 |
| `csid` | 3,975 | 3,220 | 755 | 3,281 -> 2,624 |
| `cipc` | 3,434 | 2,951 | 483 | 2,756 -> 2,333 |
| `cmouse` | 3,148 | 2,665 | 483 | 2,506 -> 2,083 |
| `cjoy` | 2,903 | 2,420 | 483 | 2,293 -> 1,870 |
| `cspr` | 4,109 | 3,353 | 756 | 3,379 -> 2,721 |
| `csprm` | 4,824 | 4,068 | 756 | 4,024 -> 3,366 |
| `csprdm1` | 4,886 | 4,130 | 756 | 3,894 -> 3,236 |
| `csprdm2` | 4,259 | 3,503 | 756 | 3,405 -> 2,747 |
| `covl` | 4,457 | 3,638 | 819 | 3,651 -> 2,936 |
| `cthread` | 4,144 | 3,661 | 483 | 3,366 -> 2,943 |

Notes after analysis (kept out of Tier 1 because they would change behaviour or break
the no-ABI-change constraint):

- Replacing cc65's `fgets`/`fgetc`/`_file` chain for `cgets` would change the libc
  replacement surface, so it is deferred rather than included in the behaviour-identical
  Tier 1.
- Replacing the charset table with branch logic was measured: the forward map saves
  table bytes but the reverse map needs code that offsets most of the gain, so the split
  above is used instead.

## Tier 2 - shared runtime and deeper format work

Goal: move the pure, reentrant runtime (starting with `printf`) into a lazy shared
dynamic library so tasks stop carrying it, without changing the C ABI or behaviour.
Work is ordered so each step is independently testable before the next one depends on it.

- [x] **2.1 Generic fixed-ZP reservation and placement.** Do not hard-code the C runtime
  block to `$0B-$4D` and do not special-case the current libraries. Extend the existing
  `tools/tasks.json` `zpReserved` mechanism so every fixed-ZP owner declares its need in
  one place: the C runtime's fixed layout (36 B `zeropage.s` + 31 B formatter state,
  growing if `sprintf`'s ZP joins it), `sid.lib`'s `$02-$0A`, `fp.lib`'s `$90-$C5`, and
  any future library that needs fixed ZP (a `zpReserved` entry with an explicit
  `{base, len}` for existing hard-coded assembly libraries, or `{len}` for the build to
  allocate a base and pass it to a C-built library). `cc-build.py` computes one
  deterministic, non-overlapping global allocation in `$02-$EF` from all manifest
  reservations; the computed C runtime block happens to be `$0B-$4D` with today's
  libraries, but moves automatically if another library reserves part of it. Both the
  task link and a shared library build consume that same layout (generated defines /
  fixed `CRT_ZP` segment), link the fixed block into every C task, and put task-private
  `ZEROPAGE` in the remaining free run inside the task window (a task with locals widens
  its window). Add a gate/selftest proving no two fixed claims overlap, all are inside
  `$02-$EF`, every task window covers the fixed claims of its linked libraries, and a
  synthetic conflicting `zpReserved` shifts the allocation correctly. Update `c_zp.py`
  and the C docs; verify task and library links resolve the same symbols to the same
  addresses.
- [x] **2.2 C-source dynamic library build path in `cc-build.py`.** Add a `kind: "lib"`,
  `lang: "c"` path: assemble/compile the selected `src/clib/` modules with the same
  `CC_OPT` and the shared fixed-ZP layout from 2.1, prepend a generated `.word` entry
  table to the body, link at `origin + 256` with the same three-link fixup derivation,
  refuse writable `DATA`/`BSS` in the library, and write the normal library header
  (`libMask 0`, `dataSize 0`, name, `TASK_ABI`). A C-built library that declares a
  `zpReserved` request receives its allocated base through the same layout, so a future
  library with fixed-ZP state works without changing `cc-build.py`.
  `gen-task-asm`/`build-tasks`/`build-reu` seed the binary as `<name>.lib`.
  Tested with a synthetic assembly library (entry table/fixup reuse, 1394-byte printf
  library), a synthetic C library (62 bytes, 3 fixups), and a library with its own
  allocated `zpReserved` range (ZEROPAGE placed at the allocated base).
- [x] **2.3 Kernel binding for one lazy library (`stdio.lib`, id 14).** Its
  `jsr libLazy` call entries and name string sit in the init tail at
  `$0A76-$0A8B` (`kCrtPrintf` `$0A76`, `kCrtPuts` `$0A79`, `kCrtMalloc` `$0A7C`,
  `kCrtFree` `$0A7F`); `LIB_STDIO`, descriptor rows and `libJumpLo/Hi` call rows
  are in the kernel. `src/clib/libc.spec` binds the C names to those entries;
  `tools/gen-clib.py` emits the absolute aliases in `src/clib/libc.s`, and
  `cc-build.py`'s `libMask` derivation follows the binding table. Kernel docs,
  ids, inventories and gate expectations are updated.
- [x] **2.4 Share `printf`.** `stdio.lib` is built from `printf.s`, `puts.s`,
  `heap.s`, a private copy of the `charset.s` converter/table and the fixed
  `CRT_ZP` objects. It calls only resident kernel entries (`kPrintChar`,
  `kNewline`, `kMalloc`, `kFree`), holds no DATA/BSS, and uses the task's active
  `CRT_ZP` window. `printf_s.o`, `puts_s.o` and `heap_s.o` are removed from task
  links; `libc.s` routes `printf`, `puts`, `malloc` and `free` through `LIB_STDIO`.
  Measured: `stdio.bin` is **1,489 B = 6 pool pages, 113 fixups, 4 entries**.
  Every C task using output or `malloc` shrinks by 1,471-1,606 B (the three that
  use none are unchanged); the 20-task total falls by **26,241 B**.
- [x] **2.5 Test harness and gates.** `tools/py65c.py` loads
  `tasks-out/stdio.bin` at the top of the emulated pool (`$C000`) when the task's
  header declares `LIB_STDIO`, applies its fixups, reads its entry table and
  routes every `kCrt*` call row to its relocated routine. `c_libmask.py` expects
  `STDIO` in the derived masks, `check-pool-budget.ps1` includes `stdio.lib` in
  the `$LiveLazy` rows, `c_charset.py` runs the converters from the relocated
  library, and the REU images, task headers and remaining C/kernel tests pass.
- [x] **2.6 Other pure runtime pieces.** `puts` and `malloc`/`free` joined
  `stdio.lib` because their one shipped C user per entry (`cstring`, `hello`)
  already loads the library; `stdio.lib` stays 6 pages. `atoi.s` (203 B, no
  shipped C task calls it) and `sprintf.s` stay task-local so a printf-only task
  does not pay for them or push the library to a 7th page; the charset
  converters stay task-local because the kernel-call shims and non-stdio C tasks
  use them (the library keeps its private copy).
- [x] **2.7 Optional `printf` lite/full variant — assessed, not built.** With the
  formatter shared in a 6-page library, per-task binary size does not pay for
  it; a second library entry and variant would add library pages and test
  surface for no task currently constrained by the 115-page pool (the tightest C
  tasks are `cfs` and `cgfx` at 31 pages).

Tier 2 total (20 C task binaries, not counting the shared `stdio.bin`):
**66,726 B -> 40,485 B (-26,241 B, 39.3%)**; from the original baseline
**78,701 B -> 40,485 B (-38,216 B, 48.6%)**. Code bodies 53,152 -> 30,707 B;
fixup tables and sentinels 8,454 -> 4,658 B (4,207 -> 2,309 fixups). The shared
`stdio.lib` is 1,489 B / 6 pages and
`hello` is 1,263 code bytes (5 code pages, 12 live pool pages including screen
and stdio).

| Task | Tier 1 | Tier 2 | Saved | Code body after |
|---|---:|---:|---:|---:|
| `hello` | 3,249 | 1,687 | 1,562 | 1,263 |
| `cgets` | 3,250 | 1,758 | 1,492 | 1,304 |
| `ctsk` | 2,927 | 1,433 | 1,494 | 1,051 |
| `cstring` | 3,734 | 2,192 | 1,542 | 1,694 |
| `ctime` | 2,382 | 794 | 1,588 | 452 |
| `cscreen` | 2,458 | 868 | 1,590 | 534 |
| `cfs` | 5,894 | 4,403 | 1,491 | 3,551 |
| `cvol` | 2,768 | 1,293 | 1,475 | 911 |
| `cgfx` | 1,874 | 1,874 | 0 | 1,408 |
| `cfp` | 4,581 | 2,975 | 1,606 | 2,311 |
| `csid` | 3,220 | 1,743 | 1,477 | 1,367 |
| `cipc` | 2,951 | 1,353 | 1,598 | 961 |
| `cmouse` | 2,665 | 1,071 | 1,594 | 711 |
| `cjoy` | 2,420 | 830 | 1,590 | 498 |
| `cspr` | 3,353 | 1,882 | 1,471 | 1,464 |
| `csprm` | 4,068 | 2,597 | 1,471 | 2,109 |
| `csprdm1` | 4,130 | 4,130 | 0 | 3,236 |
| `csprdm2` | 3,503 | 3,503 | 0 | 2,747 |
| `covl` | 3,638 | 2,032 | 1,606 | 1,564 |
| `cthread` | 3,661 | 2,067 | 1,594 | 1,571 |

## Tier 3 - remaining task-local runtime and archive work

The container keeps its current format (BSS stripping and fixup compression were
dropped): the 256-byte header, high-byte fixup table and `$FFFF` sentinel stay as the
loader expects. The remaining task-binary bytes are the 30,707 B of code bodies (which
still include their declared BSS zeros) plus 4,618 B of fixups. The useful work is
therefore moving or shrinking the runtime pieces still linked into individual tasks.

- [x] **3.1 Share the charset converters in `stdio.lib`.** `stdio.lib` now exports
  `kCrtToScreen` (`$0A8C`, call index 60) and `kCrtToAscii` (`$0A8F`, 61) as C-ABI
  entries (`_gos_to_screen`/`_gos_to_ascii` in `libc.spec`), with the library size at
  **1,493 B / 6 pages / 115 fixups / 6 entries**. Twelve C tasks stopped carrying
  `charset.s`: the 20 task binaries fall from **40,485 B to 38,992 B (-1,493 B)**;
  code bodies 30,707 -> 29,284 B and fixups 2,309 -> 2,274. `cgfx`, `csprdm1` and
  `csprdm2` join the other C tasks in declaring `LIB_STDIO` (+6 live pages each; 37,
  20 and 18 pages, all well under 115). Verified with `c_charset.py`, `c_libmask.py`,
  `c_zp.py`, all C demo/runtime tests, pool budget, kernel/map and doc gates.
- [x] **3.2 Compact the always-linked startup.** `gos_data` moved to its own archive
  member (`gosdata.s`, 5 B, linked only when called); `start.c` became hand-written
  `start.s` (40 B `.com` without arguments, 72-73 B with arguments, 41 B `.tsk`),
  calling the resident screen entries directly for `.tsk` and omitting the unlock path
  there, while `crt0.s` tail-jumps `gos_sys` on exit (25 B). Measured:
  **38,992 B -> 37,766 B (-1,226 B)**; code bodies 29,284 -> 28,246 B, fixups
  2,274 -> 2,180. Verified with all C tests, pool budget and the full gate set.
- [x] **3.3 Share the always-used helper shims and audit helper BSS.** The shim audit
  found no net win from factoring repeated tails under the per-call fixup cost, so the
  two stateless helpers every task or name path reaches moved into `stdio.lib` instead:
  `gos_sys` (`kCrtSys`, `$0A92`, 6 B) and the shared screen-code name loop
  (`kCrtScrCommon`, `$0A95`, 27 B, `conv_common.s`). The library is 1,530 B / 6 pages /
  118 fixups / 8 entries; measured **37,766 B -> 37,329 B (-437 B)**, code bodies
  28,246 -> 27,937 B and fixups 2,180 -> 2,116. The remaining BSS buffers
  (`_gos_dynbuf` 81 B, the 16 B name buffers, `args.s` 116 B, `read.s` 68 B) were left
  untouched because shrinking any changes a documented input limit; thread state was
  tightened in 3.4.
- [x] **3.4 Single-user runtime helpers.** `thread.s` now stores each child's function
  pointer directly in the contiguous `thFn` table, removing `thJump`, `thFnLo/Hi` and
  the four copy-and-indirect sequences (298 B code + 528 B BSS, -41 B code / -8 B BSS);
  `args.s`'s argv splitter drops its duplicate skip test (213 B code, -10 B in each of
  `hello`/`ctsk`); `crt0.s` tail-jumps `gos_sys` on exit (-3 B per task). Measured:
  **37,329 B -> 37,128 B (-201 B)**; code bodies 27,937 -> 27,808 B and fixups
  2,116 -> 2,080. `fpstr.s` and `read.s` were reviewed and left unchanged: their loops
  are already tight, and the only remaining moves change memory or input limits for one
  task each.
- [x] **3.5 Optional shared runtime modules — assessed, not built.** `sprintf` (1,581 B),
  `atoi` (203 B) and the stream hooks still have no shipped C task using them (only the
  runtime probe), and `stdio.lib` is at 1,530 B with only 6 bytes of its 6th page left;
  a second library would add pool pages and REU files for no shipped gain. Revisit if
  several tasks start using one of them.
- [x] **3.6 Tier 3 verification.** C tests and the relevant kernel/doc gates after
  each measured step; final full rebuild, REU/golden checks, all source/doc gates and
  the complete three-shard py65 suite.

Tier 3 total (20 C task binaries, excluding the shared `stdio.bin`): **40,485 B ->
37,128 B (-3,357 B, 8.3%)**; from the original baseline **78,701 B -> 37,128 B
(-41,573 B, 52.8%)**. Code bodies 30,707 -> 27,808 B; fixup tables and sentinels
4,658 -> 4,200 B (2,309 -> 2,080 fixups). `stdio.lib` is 1,530 B / 6 pages / 8 entries;
the 20-task live footprints stay far below the 115-page pool (tightest: `cfs` 31,
`cgfx` 36).
