# REU Filesystem Directories - Implementation Plan

Status: research and design plan. No implementation has started.

## 1. Goal and recommendation

Add real nested directories to the REU filesystem so the flat root namespace can
be compartmentalised (system assets, user files, work files) without changing
file contents or breaking existing flat paths.

Recommendation: extend the existing 32-byte directory-entry format in place
using its unused bytes, keep the single 512-entry directory, and add a
parent-directory field plus a `DIR` flag. Do **not** introduce directory blocks
or a larger directory in this project; those are a separate capacity project.
This gives the maximum compatibility with the current FS, loader, compaction
and host tools for the smallest format change.

The hard constraint discovered during research is not the format itself but
**pool and code space**:

- The kernel has 273 B free across 34 pockets, largest pocket 62 B, so a
  path-walking routine cannot simply be dropped into the resident kernel.
- `fsread.lib` is 413 B in 2 pages (99 B headroom) and `fswrite.lib` is 2,046 B
  in 8 pages (2 B headroom). Both have almost no room for a full path walker.
- Prolog needs a contiguous 39-page block between its code and `overlay.lib`.
  Today that window is exactly 39 pages: shell code 17 + Prolog code 47 +
  top libraries (`string.lib` 5, `fsread.lib` 2, `overlay.lib` 5) = 39 free
  pages left out of 115. Growing `fsread.lib` by one page breaks Prolog unless
  the budget is deliberately reworked.
- Foreground command arguments arrive through the fixed 38-byte `cmdArgsBuf`
  (`$4276-$429B`). Paths must fit that existing limit unless command argument
  transport is reworked too.

Therefore the plan separates **format + host tooling** from **on-machine path
resolution**, and makes the API/placement decision an explicit gate before
writing the resolver.

## 2. Current filesystem research

### 2.1 Storage layout

- 512 directory entries x 32 bytes at REU bank 5 offset `$9000` (`$4000` bytes).
- File data begins at bank 5 offset `$D000`; entry offsets are 24-bit and
  relative to that data base (`image byte = offset + $5D000`).
- Capacity is `$3000 + 242 * $10000` (15.87 MB on a 16 MB REU).
- Slot 0 is the filesystem header:
  - `+1` signature `$A5`
  - `+17..+19` `nextFreeOffset` (24-bit)
  - `+20..+22` capacity (24-bit)
- Entry 1..511:
  - `+0` flags: bit 7 deleted (tombstone), bit 6 read-only, bit 5 hidden
  - `+1..+16` name (screen codes, space padded, currently at most 11 chars)
  - `+17..+19` data offset (24-bit)
  - `+20..+21` size (16-bit)
  - `+22..+31` untouched by the OS; host tools zero them today
- At most 65,535 bytes per file; a zero-length file cannot exist because
  `size == 0` means "empty slot".
- A name is 1-11 characters; `/` and `$00` are already rejected/treated as
  special by host tools (`tools/reufs.py`), but the kernel itself has no
  directory or path syntax.
- Delete is a tombstone: bit 7 is set and the name blanked; offset and size
  stay for `compact`. No slot or data is reclaimed until `compact`.
- `compact` runs in `src/tasks/cmd/compact.inc` and repacks data offsets only;
  directory slot numbers are stable.
- Host tools mirror the format in `tools/reufs.py`, `tools/reufs-gui.py`,
  `tools/build-reu.ps1`, `tools/check-reu-fs.ps1` and
  `tools/check-reu-current.ps1`.
- The image currently holds about 212 seeded files, using ~4.08 MB of the
  format capacity, with the root directory visibly large in `dir`.

### 2.2 Current APIs and consumers

Kernel/library entry points:

- `kReuDirPageDma` (resident) DMA one 256-byte directory page.
- `kReuFindFile` (resident) scans all 64 directory pages, compares an 11-char
  flat name, and returns offset/size plus the directory page/entry location.
- `kReuCmpName`, `kReuLoad`, `kReuLoadAtomic` (resident).
- `fsread.lib`: `kReuOpen`, `kReuReadAt`, `kReuDirEntry` (3 entries).
- `fswrite.lib`: `kReuFormat`, `kReuSave`, `kReuDelete`, `kReuRename`,
  `kReuCreate`, `kReuWriteAt` (6 entries).
- Library call rows are global indices in `src/main.asm`; `LIB_CALLS` has 20
  free indices, but library entry rows are grouped by library id. Changing an
  existing library's entry count can shift later rows and requires rebuilding
  every task binary (and likely a `TASK_ABI` decision). A new library id 15
  with appended rows is the low-impact extension point if a new library is
  needed.

Direct consumers found in the tree (counts are API call sites):

- Commands: `dir` (35 total FS call sites across cmd, 6 its own), `attrib`,
  `del`, `copy`, `rename`, `type`, `fsinfo`, `compact`, `format`, `fstest`,
  `setfont`, `banner`, `more`/`manual`/`hex`/`grep`/`wc`/`sum`, `alias`
  (`shell.cfg` root), `crash`/`poolchk` unrelated to FS.
- Shell: command dispatch (`run` appends `.tsk`), `runbatch` appends `.bat`,
  completion scans directory entries, startup loader opens `shell.tsk` and
  `shell.msg`.
- Apps/tasks: `edit` (27 sites), `basic`/`ehbasic` (file commands + work file),
  `prolog` (16+ sites, `prolog.db`/`prolog.out`), `musedit` (34 sites + hidden
  work companions), `grpaint` (32), `grview` (10), `granim` (6), `grknoid` (8),
  `gortris` (7), `godzi` (4), `bchdemo`, `hnydemo`, `pan`, `ticker`, `sidplay`,
  resource loaders in `sprite.lib`, `gfx.lib`, `overlay.lib`, `sid.lib`.
- Libraries: `fsread`, `fswrite`, `overlay`, `sprite`, `sid`, `gfx`.
- Host: `reufs.py`, `reufs-gui.py`, `build-reu.ps1`, `check-reu-fs.ps1`,
  `check-reu-current.ps1`, `tools/reufs.py selftest`, `tests/vice` FS tests.

A large group of tasks call resident `kReuFindFile` directly for fixed system
assets (sprites, fonts, tunes, overlays, message files). Those lookups are
root-flat today. They must either keep working against root names or be
explicitly updated if assets move under directories.

## 3. Format v2 design

### 3.1 Entry layout

Use bytes `+22..+23` for the parent directory slot and reserve the rest of the
unused bytes:

| Byte | Meaning |
|---|---|
| `+0` | flags: bit 7 deleted, bit 6 read-only, bit 5 hidden, bit 4 `REU_FS_F_DIR` |
| `+1..+16` | component name, screen codes, space padded, 1-11 chars |
| `+17..+19` | file data offset (24-bit); directory entry uses 0 |
| `+20..+21` | file size; directory entry uses 0 |
| `+22..+23` | parent directory slot: `0` = root, `1..511` = directory entry |
| `+24..+31` | reserved, must be zero in v2 |

- Root is virtual slot 0 (the FS header). A root child has `parent = 0`.
- A directory entry is a normal 32-byte entry with `REU_FS_F_DIR` set,
  `offset = 0`, `size = 0`, and `parent` pointing at its parent directory
  (root 0 or another directory slot).
- Directory entries have no file data. They occupy one of the 511 slots.
- Empty-slot logic must change from `size == 0` to:
  `flags` is neither deleted nor `DIR`, and `size != 0` (or equivalently live
  if `(flags & DIR) || size != 0`, with deleted checked first).
- Directory entries cannot be opened as files, saved over, or returned by
  `kReuOpen`; `kReuDirEntry` returns the `DIR` bit in flags and must also
  return the parent slot (use a currently clobbered output byte such as
  `kArg+6` or add a documented return field).
- Names remain 1-11 characters per component. `/`, `$00`, `.` and `..` are
  reserved path syntax and cannot be stored as component names in new entries.
  File names in the root keep their current meaning.
- No change to data offsets, capacity, `nextFreeOffset`, 65,535-byte file cap,
  or tombstone/compact semantics.

### 3.2 Format version and compatibility

Use slot 0 byte `+0` (currently unused/zero) as `REU_FS_VERSION`:

- `0` (or absent) = legacy flat format; all existing entries have bytes
  `+22..` zero, which reads as `parent = 0` (root). An existing `$A5` image is
  therefore valid as a root-only v2 image.
- `2` = directory-capable format (`REU_FS_VERSION = 2`). New images written by
  `build-reu.ps1` and `kReuFormat` set version 2.
- Keep signature `$A5` initially so existing images and old host tools do not
  reject them; document that old kernels do not understand directories and
  must not be used on v2 images. If strict old-kernel rejection is preferred,
  use signature `$A6` and a host `reufs.py migrate` command instead; decide
  this at Phase 0 gate.
- Host tools must validate version and reserved bytes; `reufs.py` gets
  `migrate`/`check` support either way.

### 3.3 Path syntax and limits

- Separator `/`; components 1-11 screen-coded chars; no trailing slash except
  directories; leading `/` means root; relative paths start at root until a
  shell cwd exists; `.` and `..` optional (design them in, implement after the
  basic walker).
- Proposed v1 path limit: **31 characters** for a single path. Two-path
  commands (`copy`, `rename`) must fit the existing 38-byte `cmdArgsBuf`
  (36 chars plus NUL); document/reject longer arguments rather than silently
  truncate.
- Resolution algorithm: split on `/`, validate each component, walk from the
  root or supplied parent; for every component scan directory entries for
  `(parent == current_dir && name == component && !deleted)`. For `kReuDirEntry`
  listing, return each live entry with its parent and `DIR` flag; callers filter
  by the resolved directory slot.
- Keep root-flat names working unchanged: simple `foo.bin` resolves to
  `parent = 0` with the same result as today.

### 3.4 Directory operations semantics

- `mkdir path`: create one directory under an existing parent (no implicit
  recursive create in v1); fail with a clear code for duplicate/not-found/parent
  is a file/directory full.
- `rmdir path`: remove only an empty directory. Refuse non-empty directories.
- `del`: refuse directories (use `rmdir`) or require an explicit empty-dir
  rule; do not tombstone a directory that still has children.
- `rename`: within the same parent initially; moving across directories can
  be added after path walker tests by updating `parent` with a cycle check.
- `copy`: file-to-file copy with source and destination paths; directory copy
  is a later optional command.
- `attrib`: read-only/hidden flags on files and directories; hidden directories
  are skipped by `dir` unless `/h`.
- `format`: resets version/flags/directories exactly as today.
- `compact`: skip directory entries for data movement; preserve flags, names,
  parent fields and directory tombstones; count directories separately in
  `compact check`.
- `fsinfo`: include directory entries in live counts and keep free-space
  calculation unchanged.

## 4. API and code placement decision

This is the main implementation risk. The path walker and directory creation
must be callable by all relevant tasks without growing Prolog's window.

Options evaluated:

1. **Resident kernel `kReuFindFile` rewrite.** Best reach: every existing caller
   gets path support. Worst space: kernel has 273 B free in 34 fragmented
   pockets (largest 62 B); a full path walker plus directory operations does not
   fit without relocating existing kernel code and budget surgery. Treat as a
   stop/go measurement in Phase 1 rather than assuming.
2. **Add a path-aware layer in `fsread.lib`/`fswrite.lib`.** Libraries cannot call
   libraries, so the walker must be duplicated (or compiled from one shared
   source include) in both. Space: `fsread` has 99 B headroom and `fswrite` 2 B;
   any growth in `fsread` reduces Prolog's 39-page window immediately. Not
   acceptable without a Prolog/budget plan.
3. **New library id 15 (`fsdir.lib` / path+directory API).** Uses the last free
   library id and free call indices appended after existing rows, so existing
   task call addresses do not move. It can hold path resolution, mkdir/rmdir and
   directory listing helpers. Existing `fsread`/`fswrite` flat calls remain
   unchanged for root names; commands/tasks that accept paths call the new
   library first or use its path-aware wrappers. Cost: one more library (pages
   allocated from the top only while a path-using task is alive), new entries
   in `jumptable.inc`/task build/generator, and explicit library declarations in
   affected tasks.
4. **Kernel ABI v10 relocation project.** Reserve contiguous kernel bytes by
   moving/relocating a kernel region and bump `TASK_ABI`; gives resident path
   support but is a larger, riskier project than directory format work.

Recommended approach at Phase 1 gate:

- First prototype the path walker size in `fsread`/`fswrite` and in a new
  library; measure `check-pool-budget` and Prolog's 39-page assertion.
- Prefer **option 3 (new id-15 path/directory library)** unless the resident
  walker fits in existing kernel free space without moving pinned tables. Keep
  existing root-flat `kReuFindFile` semantics intact for internal resource
  loaders; update user-facing commands and apps to path-aware APIs. If the
  new library consumes id 15, record that no library id remains and update
  `check-lib-declares`, `abi_invariants`, `cc-build`/`gen-clib`, docs and
  budget baselines deliberately.
- Extend `kReuDirEntry` output with parent/flags, and add directory-aware
  open/list/create/delete entry points in the new API. Do not shift existing
  library call-row order; append any new rows after current rows to keep old
  binaries valid.

If a new library id is unacceptable, the fallback is an explicit kernel/pool
relocation project with a `TASK_ABI` bump; that decision belongs at the Phase 1
gate, not in a rushed implementation.

## 5. Consumer matrix

| Consumer | Required change |
|---|---|
| Shell dispatch/completion | Path-aware completion; `run`/`runbatch` names remain root-based initially; command args still limited by 38-byte `cmdArgsBuf`; document `run` path support separately |
| `pool`, `poolchk`, `crash`, `alias` | `alias` keeps `shell.cfg` at root; no path change |
| `dir` | `dir [path]`, wildcard per component, `<DIR>` rows, `/w /h /p`; filter by parent; update count/footer |
| `attrib`, `del` | Path/wildcard resolution; refuse or define directory deletion via `del`; flags on dirs |
| `copy`, `rename` | Path operands; duplicate test per parent; cycle check for directory move if enabled |
| `type`, `more`, `manual`, `hex`, `grep`, `wc`, `sum` | Path operands through path-aware open; enlarge 11-char scratch buffers to path limit |
| New `mkdir`, `rmdir` | `.com` commands using new directory API; manifest, REU seeding, pool budget |
| `compact`, `format`, `fsinfo`, `fstest` | Preserve/skip directories correctly; validate parent links; updates tests and goldens |
| `edit`, `basic`, `prolog`, `musedit` | User filenames path-aware; internal work files stay hidden root unless explicitly moved; companion/temp file directory rules documented and tested |
| `grview`, `granim`, `grpaint`, `sidplay`, games, `pan`, `ticker` | Asset paths updated if seeded assets move into folders; otherwise continue root lookups; add path support where arguments already accept names |
| `sprite.lib`, `gfx.lib`, `overlay.lib`, `sid.lib` | Resource lookups use root names or path-aware open; overlay/lib files remain beside task files |
| `tools/build-reu.ps1` | Path-aware seeding; auto-create parent directories in manifest/assets; validate per-component 11-char and path length; write parent fields/version 2 |
| `tools/reufs.py`, `reufs-gui.py` | Entry parent/is_dir; path resolution, mkdir/rmdir, ls/get/put/rm with paths, recursive import/export, path validation, selftests |
| `tools/check-reu-fs.ps1`, `check-reu-current.ps1` | Decode/validate version, parent links, dir entries, reserved bytes, uniqueness per parent; path extraction checks |
| `tests/vice` and `tests/py65` | Directory format/image checks, path command tests, compaction/FSTest, host tool selftests, golden updates |

## 6. Phased implementation plan

### Phase 0 - Format contract, version and host tooling

- [ ] Finalize `REU_FS_VERSION=2`, `REU_FS_F_DIR=$10`, parent bytes `+22..+23`,
  reserved bytes and root rules in `src/kernel/kernel-shared.inc` and docs.
- [ ] Update `tools/reufs.py` model: `Entry.parent`, `is_dir`, version handling,
  path parsing/validation, `find`/`get`/`put`/`delete` by path, `mkdir`,
  `rmdir`, path-aware `ls`; add selftests for flat legacy images and directories.
- [ ] Update `tools/build-reu.ps1` `Seed-File` for path names and implicit
  parent directories; update host image checks `check-reu-fs.ps1` and
  `check-reu-current.ps1` for parent links/version/reserved bytes.
- [ ] Keep all existing root paths working; add a v2 image with a small test
  directory tree; update generated image/tests.
- [ ] Acceptance: flat image remains byte-valid and readable; host tools
  create/list/delete nested paths atomically; `reufs.py selftest` and image
  validation pass.

### Phase 1 - Path resolver and directory API placement gate

- [ ] Implement a prototype path parser/walker and measure code size in the
  candidate placements (fsread/fswrite shared source, new library id 15, or
  resident kernel). Record exact byte/pool effects and Prolog's 39-page window.
- [ ] Make the placement decision: preferred new id-15 path/directory library
  with appended call rows; fallback documented kernel/ABI project.
- [ ] Add directory-aware APIs: resolve path, list directory entries with
  parent/type, create/remove directory, flat-compatible open/create/write/delete
  for root names. Preserve existing call rows/ABI where possible.
- [ ] Update task build, `check-lib-declares`, `abi_invariants`, generated C
  bindings if C callers need the API, budgets and `TASK_ABI` only if the
  placement requires it.
- [ ] Acceptance: kernel/library budget gates pass; Prolog still starts in a
  full smoke; unit tests cover resolution, duplicate names per parent, reserved
  path characters and error codes.

### Phase 2 - Core on-machine commands and image format

- [ ] Update `dir`, `attrib`, `del`, `copy`, `rename`, `type`, `more`, `hex`,
  `grep`, `wc`, `sum`, `compact`, `format`, `fsinfo`, `fstest` to use path-aware
  APIs and directory-aware listing/validation.
- [ ] Add `mkdir.com` and `rmdir.com`; add manifest entries, REU seeding, pool
  budgets and py65/VICE tests.
- [ ] Update `compact` to skip directory entries/data, preserve parent fields,
  and count directories; update `fsinfo`/`dir` output and smoke goldens.
- [ ] Add path tests for missing directories, file/dir name conflicts, empty
  directory rules, read-only/hidden directories, tombstones and full directory.
- [ ] Acceptance: all core commands work in root and nested paths; flat behavior
  unchanged for existing scripts; full smoke golden updated deliberately.

### Phase 3 - User applications and shell integration

- [ ] Update `edit`, `basic`, `prolog`, `musedit` user file operations and
  working/companion-file placement rules; update `grview`, `granim`, `grpaint`,
  `sidplay`, games and resource libraries if paths/assets move.
- [ ] Make shell completion path-aware (directory names and `/` components);
  define whether `run`/`runbatch` accept paths or remain root-only; keep alias
  `shell.cfg` and overlay/lib files at root.
- [ ] Add optional `cd`/cwd only if shell instance/workspace storage and code
  budget allow; document its absence for v1 path syntax.
- [ ] Acceptance: each app opens/saves nested paths, work files remain hidden
  root files with clear rules, all C/assembly tests and full smoke pass.

### Phase 4 - Asset compartmentalisation and host workflow

- [ ] Choose target directories for seeded content (for example `music/`,
  `pics/`, `fonts/`, `anim/`, `prolog/`, `basic/`, `docs/`) and move one group
  at a time after its consumers are path-aware.
- [ ] Update `build-reu.ps1`, manifest `fsName`/path conventions, all task
  resource lookups and goldens; validate component 11-char and path 31-char
  limits.
- [ ] Extend `reufs.py`/`reufs-gui.py` with directory creation/navigation,
  recursive export/import and path reporting; update documentation
  (`lib-filesys.md`, `quick-start.md`, `shell.md`, host tool docs).
- [ ] Acceptance: `check-reu-fs.ps1`, `check-reu-current.ps1`, golden VICE
  smokes and host selftests pass with the final asset tree; no task loses
  required pool margin.

### Phase 5 - Optional follow-ons (separate decisions)

- [ ] `copy`/`rename` directory trees, `dir /s`, cross-directory move.
- [ ] Larger directory capacity (more than 511 entries) via directory blocks or
  a moved data base; requires a separate filesystem-layout/ABI project.
- [ ] Permissions, timestamps, long names beyond 11 chars per component.

## 7. Verification checklist for every phase

- [ ] `tools/verify-all.ps1` passes, including source/doc gates, builds, REU
  checks, generated facts, budgets and cycle ceilings.
- [ ] `tools/check-budgets.py`, `check-pool-budget.ps1` and Prolog's 39-page
  assertion pass; any new library page is accounted for.
- [ ] `tests/py65`, C tests and `tests/vice` path/directory tests pass; VICE
  quick/full goldens updated only deliberately.
- [ ] Host tools round-trip flat and nested images, including legacy v0 images,
  read-only/hidden entries, tombstones and compaction.
- [ ] `check-reu-fs.ps1`/`check-reu-current.ps1` reject malformed parents,
  cycles, invalid flags and reserved bytes.
- [ ] Documentation describes the final format and path limits; no historical
  narration in code comments or docs.

## 8. Open decisions to settle before coding

1. Keep signature `$A5` with version byte at slot 0 (recommended for smooth
   existing-image compatibility) or bump to `$A6` with an explicit host
   migration tool?
2. Where the path walker lives: new library id 15 (recommended after size
   measurement) vs resident kernel relocation/ABI v10.
3. Exact single-path maximum: 31 characters, and whether two-path commands
   reject over the existing 38-byte `cmdArgsBuf`.
4. Whether `run`/`runbatch` and system resource loaders remain root-only in v1;
   asset movement waits until every consumer is updated.
5. Whether shell `cd`/cwd is in v1 or a later shell task (shell is 17 code pages
   and its instance buffer is 255 bytes, so this needs an explicit budget).
