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

- [ ] **Shared C runtime dynamic library.** Move pure/reentrant runtime code (`printf`,
  `sprintf`, `puts`, `atoi`, `charset`, `write`, `heap`) into a refcounted dynamic
  library loaded through the existing library call rows. Requires a fixed C runtime
  zero-page block (the runtime uses 36 B plus 31 B formatter state; `$0B-$4D` is free of
  `sid.lib`'s `$02-$0A` and `fp.lib`'s `$90-$C5` and fits the existing `$02/$50` window),
  with aliases in `gos.s` and a new library id/call rows in the kernel. Expected gain:
  about 25 KB across the 17 `printf` users, plus REU file savings and shared pool pages.
- [ ] **Split the shared library sensibly** (for example `stdio` vs `sprintf`) so a task
  using only `printf` does not carry the larger formatter.
- [ ] **Optional `printf` lite/full variants.** A core formatter for the common
  conversions (`%d %u %s %c %x`, width/zero pad) with the full formatter kept as an
  opt-in variant. Expected gain: about 600-700 B per task using the lite variant (about
  9-10 KB total).

## Tier 3 - container and header changes

- [ ] **Strip BSS zero bytes from task files.** Add a header/loader distinction between
  initialized bytes and memory footprint; the loader allocates and zero-fills the tail.
  Expected gain: about 5,046 B of task bytes across the C tasks and less DMA on load.
  Requires a `TASK_ABI` bump and kernel/loader/checker updates.
- [ ] **Compress the fixup table.** Delta or bitmap encoding of the 16-bit fixup offsets
  in the loader and both pipelines. Expected gain: roughly 40-50% of the 9,982 B of C
  fixup tables (and the same class of saving for assembly tasks). Requires a `TASK_ABI`
  bump and kernel loader changes.
- [ ] **Further archive granularity** for remaining multi-export runtime modules
  (`thread.s` was reviewed and is not split because its functions share state).
