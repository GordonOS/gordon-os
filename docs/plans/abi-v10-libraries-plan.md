# ABI v10 -- 24 libraries with 24-bit masks: investigation plan

Status: investigation and plan only; no ABI or runtime change is implemented yet.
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

#### Candidate 24-id layout (to prototype in Phase 1)

1. **Low block (`$1897-$1976`, 224 B):** start the expanded
   `libStartPage`/`libPages`/`libRefCount` at the free `$1897` pocket instead
   of `$189F`, making all three 24-byte arrays (72 B total). Together with a
   shrunk `libJumpLo`/`libJumpHi` this fills the block up to the pinned
   `gfxRowLutLo` at `$1977`:

   | `LIB_CALLS` | Low arrays | Jump tables | Total | Fits $1897-$1976? | Free call indices |
   |---:|---:|---:|---:|---|---|
   | 84 (today) | 72 | 168 | 240 | **no, 16 B over** | 11 |
   | 76 | 72 | 152 | 224 | yes, exact | 3 (73-75) |
   | 73 (used only) | 72 | 146 | 218 | yes, 6 B spare at `$1971-$1976` | 0 |

   So 24 ids and the current 84-call capacity cannot both keep this block in
   place without relocating `gfxRowLut` or another pinned block. The first
   prototype should decide between keeping a small reserve (76 calls) and a
   separate relocation/call-reclamation project.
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
3. **Call capacity:** with 24 ids in the packed low block, `LIB_CALLS = 76`
   leaves only 3 free call indices. If more than 3 new public calls are needed
   at the same time, either reduce existing entries through dispatcher
   collapsing or relocate `gfxRowLut`/static data; that is a Phase 1 decision,
   not something to discover during implementation.

**Memory verdict for 24 ids:** feasible on paper with the layout above. The
prototype measured **95 B free across 29 pockets** after the table and
`LIB_CALLS` changes (the +64 B of tables is offset by 16 B recovered from the
11 unused jump-table rows when `LIB_CALLS` drops 84 -> 76). Phase 1's
relocation plan places the estimated 3-byte mask code within that budget and
leaves a projected 86 B free across 29 pockets plus 51 B of band spares.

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
  dynamically but must stop at `MAX_LIBS`; `LIB_CALLS` width follows the Phase
  1 decision.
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

A prototype layout build was made on this branch (temporary local source edits,
reverted afterwards; no ABI/runtime change committed) with `MAX_LIBS=24`,
`LIB_CALLS=76`, the 3-byte mask storage layout and the promoted addresses.
It built with **350 asserts, 0 failed**. The measured result:

### Addresses after the prototype layout

| Symbol | Old | Prototype |
|---|---:|---:|
| `libStartPage` | `$189F` | `$1897` |
| `libPages` | `$18AF` | `$18AF` (24 B: `$18AF-$18C6`) |
| `libRefCount` | `$18BF` | `$18C7` (24 B: `$18C7-$18DE`) |
| `libJumpLo` | `$18CF` | `$18DF` (76 B: `$18DF-$192A`) |
| `libJumpHi` | `$1923` | `$192B` (76 B: `$192B-$1976`) |
| `libThunkTablesEnd` / `gfxRowLutLo` | `$1977` | `$1977` (unchanged, exact) |
| `libNameLo` / `libNameHi` | `$CD0C` / `$CD1C` | `$CD0C` / `$CD24` |
| `libEntryCount` / `libEager` | `$CD2C` / `$CD3C` | `$CD3C` / `$CD54` |
| end of descriptors | `$CD4C` | `$CD6C` (before `$CD6D` `taskScrollTop`) |
| `dynTaskLibMaskLo` | `$CD4C` | `$CD97` (8 B: `$CD97-$CD9E`) |
| `dynTaskLibMaskHi` | `$CD54` | `$1A13` (8 B: `$1A13-$1A1A`) |
| `dynTaskLibMaskTop` | -- | `$0AC8` (8 B: `$0AC8-$0ACF`) |
| `gfxSurfPrep` head | `$CD5C` | `$CA62` (9 B: `$CA62-$CA6A`; tail stays `$FFE9`) |

The prototype's free-pocket total was **95 B across 29 pockets** (down from
143 B across 34): the 48 B loss is the +24 B low tables, +32 B descriptor
tables and +8 B third dyn mask, minus 16 B recovered by shrinking
`LIB_CALLS` 84 -> 76. Largest remaining pockets: `$ECCF-$ECDB` 13 B,
`$0A98-$0A9F` 8 B, `$178F-$1795` 7 B, `$CF9C-$CFA2` 7 B, `$52FA-$52FF`
6 B, `$5299-$529D` 5 B.

### Decisions

1. **`LIB_CALLS = 76`** (3 free call indices 73-75). Keeping 84 would need
   16 B more in the `$1897-$1976` low block (no room without moving the pinned
   `gfxRowLut`/static data); 73 would give zero free call indices. The 3-slot
   reserve is accepted for the follow-on library work; any need for more calls
   is a separate call-reclamation/relocation decision.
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

   Net block placement:
   - `dynload` block: +16 B before relocation. Move `dynNameBuf` (12 B) into the
     `$ECCF-$ECDB` 13 B pocket; the block then needs only +4 B, using 4 of its
     existing 5 B tail at `$5299-$529D` (1 B remains). `dynLoad` references
     `dynNameBuf` by label, so no code size change.
   - `poolevict`/chain tail: the `dlEagerLibPages` inline select shrinks by
     10 B (3 B `jsr dlPickRollByte` instead of the 13 B select) and
     `dlPreEvict` grows by 3 B => **-7 B**, growing the chained tail's free
     run from 3 B to 10 B. Put the 18 B `dlPickRollByte` helper in the
     existing 23 B band spare at `$E1E8-$E1FE` (or the 55 B `$E1C8-$E1FE`
     run), leaving 5 B of that spare. This avoids touching the pinned chain
     tail at `$FC3F`.
   - `libHold` consumes 3 of its 4 B NOP pad (block stays 42 B).
   - Projected post-implementation free space: **86 B across 29 pockets** plus
     51 B of band spares (was 69 B). No pinned endpoint moves beyond the
     table/mask addresses listed above; `verify-map.ps1` expectations and
     `kernel-data.inc` aliases are updated deliberately.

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
  move `libStartPage/Pages/RefCount` to `$1897`; choose `LIB_CALLS` 73/76/84;
  place `dynTaskLibMask` third byte and relocated `gfxSurfPrep`; verify every
  pinned endpoint and `verify-map` pocket count/total. Prototype built with
  350 asserts, 0 failed; measured **95 B free across 29 pockets**; addresses
  recorded above. Temporary edits were reverted (no ABI change committed).
- [x] Decide `kLibHold` new call contract and its C signature for 3-byte masks:
  keep the current 8-bit `unsigned char keepMask` C/assembly contract; ids 0-7
  keepable, ids 8-23 always released; clear `dynTaskLibMaskTop` too.
- [x] Decide whether to accept 3 free call indices (`LIB_CALLS=76`) or
  relocate/repack to preserve the current 11: **accept `LIB_CALLS=76`** with
  3 free indices 73-75; preserving 84 needs 16 B and a separate relocation.
- [x] Estimate code bytes for the widened mask/loader loops and find a
  relocation/shrink plan that keeps `verify-map.ps1` green: estimated net
  placement plan recorded above (dynload +16 B offset by moving `dynNameBuf`
  12 B to `$ECCF`; poolevict -7 B with an 18 B `dlPickRollByte` helper in the
  `$E1E8` band spare; `libHold` inside its pad; projected 86 B free across
  29 pockets plus 51 B band spares).

### Phase 2 -- Header and toolchain plumbing
- [ ] Change `src/kernel/task-header.inc` (`HDR_LIBMASK`, `HDR_NAME_LEN`,
  `TASK_ABI=10`, `LIB_COUNT=24`, new `LIB_*` constants) and update
  `HeaderTail`/header sources.
- [ ] Update `tools/gen-task-asm.ps1` and regenerate `tools/gen-fixups.asm`;
  update `check-task-headers.py`, `check-lib-ids.ps1`, `report-sizes.py`.
- [ ] Update `cc65GordonOS/src/ld65/gos.c` header writer, build and release a
  new fork version; pin it in GordonOS.
- [ ] Update `dynParseHeader`, `dlPeekLibPages`, shell header copy/`rfSidBusy`,
  C `cc-build.py` mask emission and `gos.spec`/generated C bindings.
- [ ] Rebuild every task/library (all now rejected unless `TASK_ABI=10`) and
  confirm `check-task-headers` / `header_abi` / fuzz gates.

### Phase 3 -- Kernel library manager widening
- [ ] Expand `MAX_LIBS` tables and per-dyn-slot masks to 24 ids / 3 bytes;
  convert every mask loop/bit test and `libHold`; update `kill`/`pool`/
  `poolaudit` and published `kernel-data.inc` constants.
- [ ] Verify bits 16-23 with a test-only synthetic fixture (or a dedicated
  test library not shipped in the REU image): header mask parse, load,
  lazy/eager refcount, release, eviction/restore, `kLibHold` high ids under
  py65. No new shipped library is added in this project.
- [ ] Re-run `verify-map`, `verify-all -SkipPy65 -SkipVice`, focused py65
  loader/eviction/restore/task tests, and VICE smoke.

### Phase 4 -- Validation, docs and baselines
- [ ] Update docs, generated facts, baselines, ABI invariant docs, ABI
  version/changelog and tests/README; confirm no new `.lib` entries or task
  libMask changes are required for this ABI-only project.
- [ ] Full release validation: all py65 tests, VICE smoke, cycle/size
  budgets, `gen-doc-facts -Check`, `gen-file-tree -Check`, REU images.

### Phase 5 -- Release
- [ ] The C `gos` writer must change, so release a new `cc65GordonOS`
  version first, pin the archive, update `tools/cc65-binaries.json`, CI
  cache/keys, `NOTICE`, README/docs; then draft the GordonOS preview release
  and publish binaries.

## Open questions / decision points

Fixed by scope: **24 libraries, 3-byte masks, `TASK_ABI=10`; no new libraries
or library splits in this project**. Remaining decisions:

1. `LIB_CALLS` capacity: accept 3 free indices (`LIB_CALLS=76`) or relocate a
   pinned block to preserve the current 11 for future library work; no new
   calls are added here, so this is about reserve.
2. `kLibHold` API: A/X/Y register mask vs pointer vs low-only limitation.
3. Exact relocation of `dynTaskLibMask` and `gfxSurfPrep`, and whether any
   other code must move to fit 3-byte mask loops in 143 B free space.
4. Confirm no external header format consumer expects `name_len` at +12 (the
   only known consumers are in this repo and the cc65 fork).

## Verification checklist for the eventual implementation

- [ ] `verify-map.ps1` passes with updated expected free total/pockets and
  all pinned address asserts.
- [ ] `check-layout-consistency.py`, `check-lib-ids.ps1`, `gen-clib.py
  -Check`, `check-task-headers.py`, `gen-file-tree.py -Check`,
  `gen-doc-facts.py -Check` pass.
- [ ] `check-budgets.py` and `check-pool-budget.ps1` pass for every task and
  library; GRCHESS stays inside its exact 115-page pool or its budget is
  deliberately re-baselined.
- [ ] `tests/run_py65.py` passes (including high-id mask/refcount/`kLibHold`
  fixture tests); focused VICE smoke passes; all C task builds pass with the
  new toolchain.
- [ ] All task and library binaries report `TASK_ABI=10`; an old ABI 9
  binary is refused with error 14.
- [ ] No new `.lib` library is shipped and no existing task `libMask` changes
  because of this project; ids 16-23 are defined constants/table capacity
  only, ready for the follow-on plan.
- [ ] Both REU images rebuilt; docs/size/ABI baselines updated; no stale
  16-bit mask/`range(16)` assumptions remain in `tools/`, `tests/`, `src/`.
