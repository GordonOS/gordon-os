# ABI v10 -- 24 libraries with 24-bit masks: investigation plan

Status: implemented through Phase 4; Phase 5 fork release and pin done, GordonOS preview release pending.
Branch: `abi-v10-libs-plan`. Date: 2026-12-27.

## Goal

Option 4 from the library-limits discussion, scoped to the agreed target:
widen the library namespace from 16 ids / 16-bit `libMask` to **24 ids with
3-byte (24-bit) masks** under **`TASK_ABI = 10`**. This project only makes the
ABI and kernel capable of 24 libraries; **no new libraries are added and no
existing library is split here**. Ids 16-23 remain free for a later plan or
project. Options 1-3 (reuse/fold a low-use id, merge tiny libraries,
task-local/overlay splits) are explicitly out of scope.

The work must answer three questions before implementation:

1. Where do the expanded kernel tables and mask storage live, given only
   143 B free in 34 small pockets (largest 13 B) and several pinned addresses?
2. How do the task header, the cc65GordonOS `gos` output writer, the loader,
   the shell/commands and the C tooling change together without leaving a
   half-migrated binary format?
3. What are the new contracts for `kLibHold` and the call-index reserve now
   that a task mask can carry bits 16-23?

## What is true today (measured from the current main build)

### The 16-library ceiling

- `MAX_LIBS = 16`, `LIB_COUNT = 16`, and all 16 ids 0-15 are used
  (`LIB_TIME` ... `LIB_DIR`); `LIB_COUNT` is positional, so inserting an id in
  the middle renumbers every id after it and changes every task binary.
- Header field `HDR_LIBMASK` at +10/+11 is a 2-byte little-endian mask.
  `dynParseHeader` reads exactly those two bytes into `dlLibMask`/
  `dlLibMaskHi`; `HDR_NAME_LEN` is at +12 and the name starts at +13.
- Per-dyn-slot ownership is `dynTaskLibMaskLo` / `dynTaskLibMaskHi`
  (`$CD4C` / `$CD54`, 8 bytes each for `MAX_DYN_TASKS = 8`).
- `kLibHold` (`$FFE6`, routine at `$1D16-$1D3F`, 42 B) takes an 8-bit keep
  mask in `A`; it releases every other library and then clears
  `dynTaskLibMaskHi` unconditionally. High-half libraries cannot be kept.

### The call-index ceiling is separate

- `LIB_CALLS = 84`, `LIB_CALLS_USED = 73`; indices 73-83 are free (11 slots).
- `libJumpLo`/`libJumpHi` are 84 bytes each in the pinned run
  `$18CF-$1976`, ending exactly at `gfxRowLutLo` (`$1977`), which is
  hard-coded in `gfx.asm`, `kernel.inc` and `kernel-data.inc`.
- A library's call indices are contiguous from `sum(libEntryCount[0..id-1])`.
  Splitting an existing library and moving its existing routines between the
  two halves keeps the total number of calls at 73, so it does **not** consume
  new call indices. New public routines do.
- A library has no `libMask` and cannot call another library
  (`check-lib-declares.py` enforces this); a split must keep both halves
  self-contained or duplicate shared helpers.

### Current layout and pinned neighbours

| Address | Size | Contents |
|---|---:|---|
| `$1897-$189E` | 8 B | free pocket immediately before the library tables |
| `$189F-$18AE` | 16 B | `libStartPage` |
| `$18AF-$18BE` | 16 B | `libPages` |
| `$18BF-$18CE` | 16 B | `libRefCount` |
| `$18CF-$1922` | 84 B | `libJumpLo` |
| `$1923-$1976` | 84 B | `libJumpHi` |
| `$1977` | pinned | `gfxRowLutLo` and the rest of the static-data block; cannot move without changing gfx/kernel aliases |
| `$CD0C-$CD1B` | 16 B | `libNameLo` |
| `$CD1C-$CD2B` | 16 B | `libNameHi` |
| `$CD2C-$CD3B` | 16 B | `libEntryCount` |
| `$CD3C-$CD4B` | 16 B | `libEager` |
| `$CD4C-$CD53` | 8 B | `dynTaskLibMaskLo` |
| `$CD54-$CD5B` | 8 B | `dynTaskLibMaskHi` |
| `$CD5C-$CD64` | 9 B | `gfxSurfPrep` (head; its tail is at `$FFE9`) |
| `$CD65-$CD6C` | 8 B | free pocket before `taskScrollTop` |
| `$CD6D` | pinned | `taskScrollTop`/`taskScrollBottom` |

Kernel free space today is **143 B across 34 pockets**, largest 13 B
(`$ECCF-$ECDB`), then 9 B (`$CA62-$CA6A`) and six 8 B pockets
(`$1A13-$1A1A`, `$CD97-$CD9E`, `$1897-$189E`, `$CD65-$CD6C`,
`$0AC8-$0ACF`, `$0A98-$0A9F`). There is no long free run.

### Every producer/consumer of the header and mask

| Area | Files / sites | What assumes 16 ids / 2-byte masks |
|---|---|---|
| ABI constants | `src/kernel/task-header.inc` | `HDR_LIBMASK = 10`, `HDR_NAME_LEN = 12`, `TASK_ABI = 9`, `LIB_*`, `LIB_COUNT = 16`, `HeaderTail` |
| Assembly task/library headers | 73 files with `HDR_MAGIC`/`HeaderTail` (`src/tasks/...`, `src/libs/...`); 57 files containing `LIB_*` masks | `.word (1 << LIB_*)` at +10; one-word mask layout |
| Assembly header reconstruction | `tools/gen-task-asm.ps1` and generated `tools/gen-fixups.asm` | copies bytes 2..12+name (`fill 11 + NameLen`), writes trailer at `17 + NameLen`, pads to byte 255; `NameLen = Base.get(12)` |
| C task header writer | `cc65GordonOS/src/ld65/gos.c` | `GOS_HDR_LIBMASK`, `GOS_HDR_NAME_LEN`, `GosPut16(Hdr, ..., LibMask)`, `LibMask <= 0xFFFF`; `GOS_HDR_ABI` at 255 |
| C task build | `tools/cc-build.py` | passes `-D __GOS_HDR_LIBMASK__=$%04X`, masks `& 0xFFFF`; derives `LIB_*` bits from `gos.spec`/`libc.spec` |
| Header validator/tools | `tools/check-task-headers.py`, `tools/report-sizes.py`, `tests/py65/abi_invariants.py`, `tests/py65/header_abi.py` | `struct.unpack_from("<H", ..., HDR_LIBMASK)`, `range(16)` when printing masks |
| Header readers in the kernel | `src/kernel/dynload.inc` (`dynParseHeader`, `dlLoadCore`, `dlPeekLibPages`, `dlReLibs`); `src/tasks/dynamic/shell.inc` (`TSKHDR` 12-byte header copy; `rfSidBusy`) | +10/+11 mask, name length at +12, name start +13; shell stores only 12 header bytes "through libMask hi byte" |
| Kernel mask/array code | `src/kernel/dynload.inc`, `src/kernel/lib.inc`, `src/kernel/libstubs.inc`, `src/kernel/lib-hold.inc`, `src/kernel/poolevict.inc`, `src/kernel/pool-top.inc`, `src/kernel/kernel.asm` | `MAX_LIBS` loops, `dlLibMask`/`dlLibMaskHi`, `dlRollMask`/`dlRollMaskHi`, `dleBitSet`, `dlLibEagerLoad`, `dlLibRelease`, `dlScLibs`, `dlEagerLibPages`, `dynTaskLibMask`, `libHold` 8-bit keep mask and high-half clear |
| Library table definitions | `src/main.asm` ($189F block and $CD0C block), `src/tasks/kernel-data.inc` ($CD0C/$CD4C aliases), `src/main.asm` asserts | `.fill MAX_LIBS`, positional 16-entry lists, exact-address asserts |
| Task-facing monitors | `src/tasks/cmd/pool.inc`, `src/tasks/cmd/poolaudit.inc` (`cpx #MAX_LIBS`), `src/tasks/cmd/kill.inc` (`LIB_MASK_SID` reads `dynTaskLibMaskLo` bit 5), `src/tasks/dynamic/shell.inc` | 16-bit mask and `MAX_LIBS` loop; `kill` checks SID declaration |
| C bindings and generated docs | `src/clib/gos.spec`, `src/clib/libc.spec`, `src/clib/include/gordonos.h`, `src/clib/gos.s`, `tools/gen-clib.py`, `tools/gordon_facts.py`, `tools/check-lib-ids.ps1` | generated `LIB_*` constants, `kLibHold(unsigned char keepMask)`, `lib_ids`/`lib_names`/`entry_counts` parsers |
| Tests and fixtures | `tests/py65/libhold_masks.py`, `eviction_stress.py`, `restore_stress.py`, `interrupt_edges.py`, `loader_failure.py`, `loader_pending_error.py`, `abi_invariants.py`, `header_abi.py`, `tools/measure-cycles.py` | 16-bit mask pokes, `MAX_LIBS` assumptions, 2-byte header fields |

### The C toolchain is a second producer

C task headers are not assembled from the `.asm` sources: `ld65` with the
`gos` target writes them from `__GOS_*` symbols. Widening the header therefore
requires a new `cc65GordonOS` release (header writer and validation in
`src/ld65/gos.c`), a new pinned toolchain in `tools/cc65-binaries.json`/CI, and
a full rebuild of all C tasks and libraries plus the REU images. A GordonOS-only
change cannot produce valid C binaries for ABI v10.

## Feasibility analysis

### 24 libraries with 3-byte masks (chosen scope)

The target is fixed: `MAX_LIBS = 24`, `LIB_COUNT = 24`, and a **3-byte
`libMask` (24 bits, ids 0-23)**. A 3-byte mask is the minimum storage for 24
ids; bit extraction for the third byte is a new branch/case in the loader
and `kLibHold`. Wider masks (4-byte/32-bit) and 32 ids are not part of this
project; their cost is noted under *Rejected* below.

Data-table cost for 24 ids:

| Item | Current | 24 ids | Delta |
|---|---:|---:|---:|
| `libStartPage`/`libPages`/`libRefCount` | 3 x 16 = 48 B | 3 x 24 = 72 B | +24 B |
| `libNameLo`/`Hi`/`libEntryCount`/`libEager` | 4 x 16 = 64 B | 4 x 24 = 96 B | +32 B |
| `dynTaskLibMask` per dyn slot | 2 x 8 = 16 B | 3 x 8 = 24 B | +8 B |
| Header page | 16-bit at +10/+11 | 3 bytes; name/trailer shift in a new header layout | page stays 256 B; every binary rebuilt |
| Loader mask scratch (`dlLibMask`, `dlRollMask`, etc.) | 2 bytes per mask | 3 bytes | a few bytes in the loader band |

**Total new table/mask RAM: +64 B**, before any new code. The 143 B free
budget is large enough in raw bytes only if the tables are repacked and the
new code is kept very small. No code growth can be assumed without a
relocation step.

#### Chosen 24-id layout (Option B, prototyped in Phase 1)

1. **Low block (`$186F-$1976`, 264 B):** move `taskLo`/`taskHi` (40 B) from
   `$186F-$1896` into the existing 55 B band spare at `$E1C8-$E1FE`, then
   start the expanded `libStartPage`/`libPages`/`libRefCount` at `$186F`.
   The 24-byte arrays take 72 B and `libJumpLo`/`libJumpHi` keep the full
   `LIB_CALLS = 84` (168 B): `72 + 168 = 240 B`, ending at `$195F`. That
   leaves a fresh **24 B free pocket at `$195F-$1976`** before the pinned
   `gfxRowLutLo` at `$1977`. `gfxRowLutLo` is anchored at `$1977`, so the
   entire static/LUT/font/taskShadow block keeps its addresses and
   `gfx.asm`/`string.lib`/font constants do not move.

   The two rejected alternatives for the same block:

   | Start | `LIB_CALLS` | Arrays + jumps | Fits before `$1977`? | Free call indices |
   |---|---:|---:|---|---|
   | `$1897` (current free pocket only) | 84 | 72 + 168 = 240 | no (16 B over 224 B) | 11 |
   | `$1897` (current free pocket only) | 76 | 72 + 152 = 224 | yes, exact | 3 (73-75) |
   | **`$186F` (`taskLo/Hi` moved to band spare)** | **84** | **72 + 168 = 240** | **yes, 24 B pocket left** | **11 (73-83)** |

   `taskLo`/`taskHi` are 40 B of the 55 B band spare at `$E1C8-$E1FE`, leaving
   15 B at `$E1F0-$E1FE` (plus the other 14 B of band spares); band spares fall
   from 69 B to 29 B. The spare follows `MAX_TASKS` (`taskSleepPad`), so this
   placement carries the explicit rule that `taskLo`/`taskHi` move before any
   future `MAX_TASKS` increase.
2. **Descriptor block (`$CD0C-$CD6C`):** the four 24-byte arrays fit exactly
   from `$CD0C` to `$CD6B`, before pinned `taskScrollTop` at `$CD6D`. This
   consumes the old `dynTaskLibMask` (16 B), `gfxSurfPrep` head (9 B) and the
   `$CD65-$CD6C` free pocket. Those must move:
   - `dynTaskLibMaskLo/Mid/Hi` are independent 8-byte arrays (dyn slot
     indexed 0-7); the three fit in three existing 8-byte pockets (for example
     `$CD97-$CD9E`, `$1A13-$1A1A`, `$0AC8-$0ACF`; `$0A98-$0A9F` remains for
     other use). Their published constants in `kernel-data.inc` and asserts
     must move; `kill`/`pool`/`poolaudit` and tests follow.
   - `gfxSurfPrep` head (9 B) fits the 9-byte pocket at `$CA62-$CA6A` (or the
     13-byte `$ECCF-$ECDB` pocket); its tail stays at `$FFE9` with the existing
     `jmp`.
3. **Call capacity:** Option B keeps **`LIB_CALLS = 84`** with all **11 free
   call indices (73-83)**; no call-index reclamation or relocation is needed
   for this ABI project. A future library project still has those 11 slots
   and can use the usual dispatcher-collapse lever if it needs more.

**Memory verdict for 24 ids:** feasible with the Option B layout. The
prototyped variant measured **119 B free across 30 pockets** (up from 95 B /
29 pockets for the `LIB_CALLS=76` variant) with band spares at 29 B; the new
24 B pocket at `$195F-$1976` is the largest free run after the 13 B `$ECCF`
pocket. Phase 1's relocation plan places the estimated 3-byte mask code
within that budget and leaves a projected **92 B free across 30 pockets plus
29 B of band spares**.

### Rejected: 32 ids / 4-byte masks

- Tables cost +112 B (`7 x 16` extra), per-dyn masks +16 B, total +128 B
  before loader scratch/code -- only 15 B of the current 143 B free remains
  even if placement were otherwise solved. It is not realistically achievable
  without freeing/relocating a large kernel block or reducing other tables.
- 24 libraries was chosen as enough; 32 ids and 4-byte masks are out of scope
  for this plan and for this ABI version.

### Header format (chosen: 24-bit mask, `TASK_ABI = 10`)

The 256-byte page has 13 variable/trailer bytes before padding; there is room
but the existing field offsets are fixed in every producer and consumer.

- Put the 3-byte mask at `+10..+12`; move `name_len` from +12 to +13; the
  name starts at +14 instead of +13; the fixup trailer follows the name.
- `HeaderTail` still pads to byte 254 and writes `TASK_ABI = 10` at +255.
- Update every assembly header source, both generated fixup/rebuild scripts,
  `dynParseHeader`, `tools/check-task-headers.py`, `tools/report-sizes.py`,
  `tests/py65/abi_invariants.py`, and `cc65GordonOS/src/ld65/gos.c`.
- Because the ABI version byte changes 9 -> 10, old binaries are refused
  with error 14 (`? built for another gordonOS`) rather than silently
  mis-parsed. All tasks, libraries and REU images are rebuilt with the new
  toolchain and header.

Keeping +10/+11 as low 16 bits and adding high bytes in a reserved padding
area was considered but is more complex (variable/reserved header bytes, every
writer/validator still changes) with no compatibility benefit, since
`TASK_ABI` must still change.

### Kernel mask/loader changes (code surface)

A 24-bit/3-byte mask changes these routines (each currently assumes two mask
bytes and `cpx #8`/`cpx #16` boundaries):

- `dynParseHeader` / `dynLoad` / `dlLoadCore`: read 3 bytes at the new offset,
  copy the mask into `dlLibMask` (3 bytes), `dlRollMask`, and the dyn slot;
  preserve the correct register widths in `dlLoadCore`'s header peek.
- `dleBitSet`, `dlLibEagerLoad`, `dlLibRelease`, `dlScLibs`,
  `dlEagerLibPages`, `dlRegUnwind` and `dlRestore`/`dlReLibs`: select mask
  byte by `id < 16` / `id < 8` rather than only low/high; loop to `MAX_LIBS`
  (24); update `dynTaskLibMask` third byte writes/OR checks and all-zero tests.
- `libHold`: Phase 1 keeps the current 8-bit `unsigned char keepMask`
  contract unchanged: bits 0-7 are keepable and ids 8-23 are always released;
  the routine additionally clears `dynTaskLibMaskTop`. Update its comment
  (`jumptable.inc`, `lib-hold.inc`, `docs/kernel.md`) and ABI tests; a full
  24-bit keep mask would be a later API extension if ever needed.
- `libLoad`/`libFree`/`libEntryBase`: table lookups use expanded arrays; id
  values 16-23 remain bytes; `libEntryBase`/`libLazy` loops already count
  dynamically but must stop at `MAX_LIBS`. `LIB_CALLS` stays 84, so the
  call-table widths and `libLazy`/library entry loops are unchanged.
- `kill.inc`: `LIB_MASK_SID` byte access for id 5 stays low, but any generic
  mask printing/checks must walk all mask bytes; `pool`/`poolaudit` list 24
  libraries and any table/LUT index assumptions.

### C/tooling changes

- `cc65GordonOS/src/ld65/gos.c`: new header offsets/widths (3-byte mask at
  +10..+12, `name_len` at +13), emit 3 mask bytes, range check up to
  `0xFFFFFF`, new `GOS_HDR_ABI` value.
  Release a new fork version (e.g. `v2.19-gos12`), update
  `tools/cc65-binaries.json`, CI source/cache keys, bootstrap/check scripts,
  docs and `NOTICE`; pin it before GordonOS builds C tasks with ABI 10.
- `tools/cc-build.py`: emit `__GOS_HDR_LIBMASK__` as a 24-bit value (the
  `-D` format and `& 0xFFFF` mask must change), update `libmask` derivation
  and selftests.
- `tools/gen-task-asm.ps1` and generated `tools/gen-fixups.asm`: header copy
  offsets (`11 + NameLen` -> new fixed field span), `NameLen` offset, trailer
  offset (`17 + NameLen` -> new), header overflow check. Regenerate and stage
  both generated files.
- `tools/check-task-headers.py`, `tools/report-sizes.py`,
  `tests/py65/abi_invariants.py`, `header_abi.py`, `loader_failure.py`,
  `loader_pending_error.py`, `eviction_stress.py`, `restore_stress.py`,
  `libhold_masks.py`, `interrupt_edges.py`, `measure-cycles.py`: parse and
  print 3-byte masks; add tests that set bits 16+ and verify load, refcount,
  eager/lazy, release, `kLibHold` high ids, eviction/restore.
- `tools/gordon_facts.py`, `gen-clib.py`, `check-lib-ids.ps1`: `LIB_COUNT=24`
  tables, `LIB_*` constants, generated C header and call rows; `check-budgets`,
  ABI baselines.
- Docs and generated facts: `dynamic-libraries.md`, `kernel.md`,
  `programmers-guide.md`, `memory-map.md`, `kernel-fragmentation.md`,
  `limitations.md`, `c*.md`, `future-improvements.md` §12, `CHANGELOG.md`.

## Follow-on project (out of scope here)

Adding new libraries or splitting an existing library is deliberately deferred
to a separate plan/project. Once ABI v10 ships, that follow-on will be able to
use ids 16-23 without touching the header format or `MAX_LIBS` again. Its
work will include: moving a self-contained group of routines into a new `.lib`
with its own entry table and `libEntryCount`; regrouping call-index ranges
(which keeps the total near 73 when routines are only moved, so it need not
grow `LIB_CALLS`); setting the new `LIB_*` bit in the tasks that call moved
routines; updating `gos.spec`/C masks; and respecting the no-library-to-library
call rule by duplicating or co-locating helpers. None of that is done in this
project; ids 16-23 stay unused after ABI v10 lands.

## Phase 1 prototype results and decisions

Prototype layout builds were made on this branch (temporary local source edits,
reverted afterwards; no ABI/runtime change committed) for both the
`LIB_CALLS=76` variant and the chosen **Option B** (`taskLo`/`taskHi` moved to
the band spare, `LIB_CALLS=84`). Option B built with all assertions passing
(349 asserts with the two old band-spare asserts temporarily collapsed into
one) and the measured result below.

### Addresses after the chosen Option B layout

| Symbol | Old | Prototype |
|---|---:|---:|
| `taskLo` / `taskHi` | `$186F` / `$1883` | `$E1C8` / `$E1DC` (40 B of the `$E1C8-$E1FE` spare; `$E1F0-$E1FE` 15 B left) |
| `libStartPage` | `$189F` | `$186F` |
| `libPages` | `$18AF` | `$1887` |
| `libRefCount` | `$18BF` | `$189F` |
| `libJumpLo` | `$18CF` | `$18B7` (84 B: `$18B7-$190A`) |
| `libJumpHi` | `$1923` | `$190B` (84 B: `$190B-$195E`) |
| `libThunkTablesEnd` | `$1977` | `$195F` (24 B free pocket `$195F-$1976`) |
| `gfxRowLutLo` and the static block | `$1977` | `$1977` (anchored, unchanged) |
| `libNameLo` / `libNameHi` | `$CD0C` / `$CD1C` | `$CD0C` / `$CD24` |
| `libEntryCount` / `libEager` | `$CD2C` / `$CD3C` | `$CD3C` / `$CD54` |
| end of descriptors | `$CD4C` | `$CD6C` (before `$CD6D` `taskScrollTop`) |
| `dynTaskLibMaskLo` | `$CD4C` | `$CD97` (8 B: `$CD97-$CD9E`) |
| `dynTaskLibMaskHi` | `$CD54` | `$1A13` (8 B: `$1A13-$1A1A`) |
| `dynTaskLibMaskTop` | -- | `$0AC8` (8 B: `$0AC8-$0ACF`) |
| `gfxSurfPrep` head | `$CD5C` | `$CA62` (9 B: `$CA62-$CA6A`; tail stays `$FFE9`) |

The prototype's free-pocket total was **119 B across 30 pockets** (down from
143 B across 34). The new `$195F-$1976` 24 B pocket is free beside the
`$ECCF-$ECDB` 13 B pocket; band spares are 29 B (was 69 B: 40 B is the
`taskLo`/`taskHi` relocation). The static block from `$1977` onward — gfx
row/cell LUTs, font record, task shadows — did **not** move.

### Decisions

1. **Option B adopted:** move `taskLo`/`taskHi` (`$E1C8`/`$E1DC`, 40 B into the
   55 B band spare), start the library low block at `$186F`, keep
   **`LIB_CALLS = 84`** and all **11 free call indices 73-83**. The static
   `gfxRowLutLo` block stays at `$1977`; no gfx/string/font/taskShadow alias
   changes are needed. The 24 B gap at `$195F-$1976` is a deliberate free
   pocket (anchor `gfxRowLutLo` at `$1977`).
2. **`kLibHold` keeps its current 8-bit contract** (`unsigned char keepMask` in
   A; C signature unchanged). Bits 0-7 can be kept; ids 8-23 are always released
   by `kLibHold`, including the new `dynTaskLibMaskTop` byte (clear it where the
   routine currently clears Hi). This adds 3 B inside the 42 B `$1D16` pocket
   (38 B code + 3 B clear = 41 B, leaving the existing padding as the slack).
   A full 24-bit keep mask would need A/X/Y or a pointer contract and more code;
   it is not needed for this ABI-only project and can be a future extension.
3. **Relocation/shrink plan for the 3-byte mask code** (estimated byte deltas,
   to be verified in Phase 2 against real assembly):

   | Site | Delta |
   |---|---:|
   | `dynParseHeader` read 3rd mask byte + name offset change | +6 B |
   | `drFound` store mask byte 2 into dyn slot | +6 B |
   | `dlSizeOk` stash 3rd mask byte into `dlRollMaskTop` | +6 B |
   | zero-mask OR checks (`dynFree`, `dlRegister`, `dlRegUnwind`, `dlEvLibs`) | +12 B (4 x 3) |
   | `dlReLibs` copy 3rd dyn mask byte | +6 B |
   | `dleBitSet` select the 3rd mask byte | +7 B |
   | `dlLibRelease` rewritten to call `dleBitSet` (drops duplicate low/high select) | -29 B |
   | `dlEagerLibPages` 3-byte select via `dlPickRollByte` helper | -10 B inline + 18 B helper elsewhere |
   | `dlPreEvict` zero-mask check includes top byte | +3 B |
   | new variables `dlLibMaskTop` / `dlRollMaskTop` (data) | +2 B |
   | `libHold` clear top byte (uses existing 4 B pad) | +3 B (no block growth) |

   Net block placement (after the Option B layout's 119 B):
   - `dynload` block: +16 B before relocation. Move `dynNameBuf` (12 B) into the
     `$ECCF-$ECDB` 13 B pocket (leaving 1 B there); the block then needs only
     +4 B, using 4 of its existing 5 B tail at `$5299-$529D` (1 B remains).
     `dynLoad` references `dynNameBuf` by label, so no code size change.
   - `poolevict`/chain tail: the `dlEagerLibPages` inline select shrinks by
     10 B (3 B `jsr dlPickRollByte` instead of the 13 B select) and
     `dlPreEvict` grows by 3 B => **-7 B**, growing the chained tail's free
     run from 3 B to 10 B. Put the 18 B `dlPickRollByte` helper in the new
     24 B free pocket at `$195F-$1976` (leaving 6 B there). This avoids
     touching the pinned chain tail at `$FC3F`.
   - `libHold` consumes 3 of its 4 B NOP pad (block stays 42 B).
   - Projected post-implementation free space: **92 B across 30 pockets** plus
     **29 B of band spares** (the band spare is 40 B smaller because it holds
     `taskLo`/`taskHi`). No pinned static-block endpoint moves beyond the
     library table/mask addresses listed above; `verify-map.ps1` expectations,
     `kernel-data.inc` aliases and `main.asm` asserts are updated deliberately.

## Phases and checkpoints

### Phase 0 -- Investigation baseline (this document)
- [x] Inventory `libMask`, `MAX_LIBS`, `LIB_CALLS`, header producers/consumers,
  table addresses, pinned neighbours and free pockets.
- [x] Identify the C fork header writer as a required toolchain change.
- [x] Evaluate 24 vs 32 ids and 3- vs 4-byte masks; selected **24 libraries
  with 3-byte masks**. New libraries and split libraries are deferred to a
  follow-on plan.

### Phase 1 -- Layout and format prototype (no public ABI break yet) -- DONE
- [x] Prototype a 24-id/3-byte-mask layout in a scratch assembler/layout script:
  Option B moves `taskLo`/`taskHi` into the band spare, starts the library low
  block at `$186F`, keeps `LIB_CALLS=84`, and relocates `dynTaskLibMask` third
  byte and `gfxSurfPrep`; it built with all asserts passing and measured
  **119 B free across 30 pockets** (24 B pocket `$195F-$1976`, 29 B band
  spares), with the static block still anchored at `$1977`. Temporary edits
  were reverted (no ABI change committed).
- [x] Decide `kLibHold` new call contract and its C signature for 3-byte masks:
  keep the current 8-bit `unsigned char keepMask` C/assembly contract; ids 0-7
  keepable, ids 8-23 always released; clear `dynTaskLibMaskTop` too.
- [x] Decide call-index reserve: **keep `LIB_CALLS=84` and all 11 free call
  indices (73-83)** via Option B (`taskLo`/`taskHi` move), rather than accept
  3 free indices with `LIB_CALLS=76`.
- [x] Estimate code bytes for the widened mask/loader loops and find a
  relocation/shrink plan that keeps `verify-map.ps1` green: estimated net
  placement plan recorded above (dynload +16 B offset by moving `dynNameBuf`
  12 B to `$ECCF`; poolevict -7 B and the 18 B `dlPickRollByte` helper in the
  new `$195F-$1976` pocket; `libHold` inside its pad; projected 92 B free
  across 30 pockets plus 29 B band spares).

### Phase 2 -- Header and toolchain plumbing -- DONE (local fork; release in Phase 5)
- [x] Change `src/kernel/task-header.inc` (`HDR_LIBMASK`/`HDR_NAME_LEN`,
  `TASK_ABI=10`) and update `HeaderTail`/header sources. `LIB_COUNT=24` and
  the new `LIB_*` constants moved to Phase 3 with the descriptor tables;
  existing ids 0-15 are unchanged and their mask high byte is 0.
- [x] Update `tools/gen-task-asm.ps1` and regenerate `tools/gen-fixups.asm`
  and `tools/assemble-tasks.asm`; update `check-task-headers.py`,
  `check-pool-budget.ps1`, `report-sizes.py`, `cc-build.py`, `fuzz_host.py`,
  py65 tools and header tests for the 3-byte mask and moved name offset.
- [x] Update `cc65GordonOS/src/ld65/gos.c` header writer (3-byte mask at
  +10..+12, `name_len` at +13, `LibMask <= 0xFFFFFF`), build the local fork
  bin/lib, and extend `test/gos/run.py` (9 checks pass). The fork commit is
  on local branch `abi-v10-header`; the formal fork release/pin is Phase 5.
- [x] Update `dynParseHeader` (`dlLibMaskTop`, name at +14), `dlLibMaskTop`
  storage, shell `TSKHDR`/`MSGREC`/`MSGBUF`/`PNAME` layout, `rfSidBusy` read
  count, and C `cc-build.py` mask emission (`$%06X`). No `gos.spec`/generated
  C binding change is needed for ABI-only plumbing.
- [x] Rebuild every task/library with the new fork and `TASK_ABI=10`;
  `check-task-headers.py` validates 103 binaries, and `header_abi.py`,
  `abi_invariants.py`, `loader_failure.py`, `loader_pending_error.py`,
  `spawn_buffer_reuse.py`, `loader_fuzz.py`, `c_task_load.py`, focused C
  tests, `fuzz_host.py --quick`, quick VICE smoke and
  `verify-all.ps1 -SkipPy65 -SkipVice` pass. Temporary kernel placement
  adjustment: `dynNameBuf` moved to the `$ECCF-$ECDA` pocket (free total
  135 B / 34 pockets); Phase 3's Option B layout supersedes the final map.

### Phase 3 -- Kernel library manager widening and Option B layout -- DONE
- [x] Apply Option B layout: move `taskLo`/`taskHi` to `$E1C8`/`$E1DC` in
  `kernel-vars.inc` (40B of the 55B spare; `$E1F0-$E1FE` 15B remains), remove
  the old `$186F` tasks.inc placement, start the library low block at `$186F`,
  anchor `gfxRowLutLo` at `$1977`, relocate `dynTaskLibMaskLo/Hi/Top` to
  `$CD97`/`$1A13`/`$0AC8`, `gfxSurfPrep` to `$CA62`, and update
  `kernel-data.inc`, `main.asm` asserts, `verify-map.ps1` and docs.
- [x] Expand `MAX_LIBS`/`LIB_COUNT` to 24 with the reserved `LIB_RESERVED16`-
  `LIB_RESERVED23` ids (no `.lib` files, entry count 0, eager 0, placeholder
  descriptors sharing a 6B `"r.lib"` string), expand descriptor arrays and
  per-dyn-slot masks to 3 bytes; convert every mask loop/bit test and
  `libHold` (8-bit keep contract; clears `dynTaskLibMaskTop`); update
  `kill`/`pool`/`poolaudit`, `check-pool-budget.ps1` and generated C bindings.
- [x] Verify bits 16-23 with the synthetic fixture `tests/py65/loader_mask24.py`
  (header parse, eager refcount, release, re-acquire, evict, `kLibHold` top
  clear); no new shipped library added.
- [x] Re-run `verify-map` (**83 B free across 29 pockets**, 353 asserts; band
  spares 29 B), `verify-all.ps1 -SkipPy65 -SkipVice`, focused py65 tests
  (including `loader_mask24`, `libhold_masks`, `abi_invariants`, `c_libmask`,
  `c_overlay`) and quick VICE smoke (golden matches). `dlEvict` cycle ceilings
  updated 1996 -> 2007 and 5078 -> 5089 for the 3-byte mask checks.

### Phase 4 -- Validation, docs and baselines -- DONE
- [x] Update docs, generated facts, baselines, ABI invariant docs, ABI
  version/changelog and tests/README; confirm no new `.lib` entries or task
  libMask changes are required for this ABI-only project.
- [x] Full release validation: all py65 tests, VICE smoke, cycle/size
  budgets, `gen-doc-facts -Check`, `gen-file-tree -Check`, REU images.
  Result: C py65 tests and all non-Prolog py65 tests pass (including
  `loader_mask24`, `libhold_masks`, `abi_invariants`, `c_libmask`, eviction,
  restore and overlay); earlier Prolog tests through `prolog_db` pass and the
  remaining slow Prolog tests were not awaited per user direction. VICE quick
  smoke matches the golden; `verify-all.ps1 -SkipPy65 -SkipVice` passes;
  cycle ceilings 42/42; kernel 353 asserts; free space 83 B / 29 pockets;
  REU images rebuilt. CHANGELOG preview release 33 entry drafted.

### Phase 5 -- Release
- [x] The C `gos` writer changed: released `cc65GordonOS` **`v2.19-gos12`**
  (commit `98f549566`), pinned it in `tools/cc65-binaries.json`, CI
  cache/keys, `NOTICE`, README/docs (macOS arm64 left as source fallback).
- [ ] Draft/push the GordonOS preview release and publish binaries (pending
  user request; CHANGELOG entry is drafted locally).

## Open questions / decision points

Fixed by scope and Phase 1: **24 libraries, 3-byte masks, `TASK_ABI=10`;
Option B layout; `LIB_CALLS=84` with 11 free indices; 8-bit `kLibHold`;
no new libraries or library splits in this project**. Remaining decisions:

1. Confirm no external header format consumer expects `name_len` at +12 (the
   only known consumers are in this repo and the cc65 fork).
2. Keep the `taskLo`/`taskHi` band-spare placement rule documented in
   `kernel-vars.inc`: they move before any future `MAX_TASKS` increase.
3. Validated: final real build is **83 B free across 29 pockets** and **29 B
   of band spares** (353 asserts); the earlier 92 B estimate was superseded.

## Verification checklist for the eventual implementation

- [x] `verify-map.ps1` passes with the final Option B figures (83 B free across
  29 pockets, band spares 29 B) and all pinned address asserts; `gfxRowLutLo`
  stays `$1977`, `taskLo`/`taskHi` are `$E1C8`/`$E1DC`, low block starts
  `$186F`.
- [x] `check-layout-consistency.py`, `check-lib-ids.ps1`, `gen-clib.py
  -Check`, `check-task-headers.py`, `gen-file-tree.py -Check`,
  `gen-doc-facts.py -Check` pass.
- [x] `check-budgets.py` and `check-pool-budget.ps1` pass for every task and
  library; GRCHESS stays inside its exact 115-page pool or its budget is
  deliberately re-baselined.
- [x] C py65 tests and the full non-Prolog py65 suite pass (including high-id
  mask/refcount/`kLibHold` fixture tests); Prolog tests run through `prolog_db`
  pass, and the remaining slow Prolog tests were not awaited per user
  direction. Focused VICE smoke matches the golden; all C task builds pass
  with the new toolchain.
- [x] All task and library binaries report `TASK_ABI=10`; an old ABI 9
  binary is refused with error 14.
- [x] No new `.lib` library is shipped and no existing task `libMask` changes
  because of this project; ids 16-23 are defined constants/table capacity
  only, ready for the follow-on plan.
- [x] Both REU images rebuilt; docs/size/ABI baselines updated; no stale
  16-bit mask/`range(16)` assumptions remain in `tools/`, `tests/`, `src/`.
