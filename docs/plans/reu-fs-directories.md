# REU Filesystem Directories - Implementation Plan

Status: research and design plan. No implementation has started.

## 1. Goal and design decision

Add real nested directories to the REU filesystem so the root directory can be
compartmentalised without changing how existing tasks take file names.

**Existing tasks that load/save files do not have to parse paths.** They keep
taking bare names (`edit notes`, `sidplay commodo`, `basic`, `prolog`, `dir`,
etc.). Path handling is central: the filesystem resolves bare names through a
current working directory and a search path, so existing tasks can be run from
anywhere and their files can live in organised folders.

Target user-visible model:

- `.com`/`.tsk` tasks, libraries, overlays and system message files can live in
  a `/gordonos/` folder that is on the path; commands and `run` find them from
  any current directory.
- Music files (`*.mus`, `*.str`) can live in `/music/`; pictures in `/pics/`;
  fonts in `/fonts/`; animation in `/anim/`; Prolog/BASIC samples in
  `/prolog/`, `/basic/`; manuals in `/docs/`.
- A user can `cd /music` and run `sidplay commodo` or stand in root and do the
  same, because bare-name lookup checks the current directory first and then
  the path directories. Existing tasks keep passing `commodo` to
  `kReuOpen`/`kReuFindFile`; they do not implement path parsing.
- Shell file-management commands explicitly accept path operands (`cd`, `pwd`,
  `mkdir`, `rmdir`, `dir`, `attrib`, `del`, `copy`, `rename`, `type`, `more`,
  `hex`, `grep`, `wc`, `sum`, and optionally a future `mv`); ordinary apps and
  editors continue to use single names. The exact mutation contract is in
  section 4.2.

Why this shape:

- It keeps all current task binaries, BASIC/Prolog file commands, editors and
  asset loaders working with their existing single-name arguments.
- It avoids duplicating path parsers across 30+ tasks and libraries.
- It turns `gordonos/`, `music/`, `pics/`, etc. into path directories rather
  than requiring each task to know fixed folder names.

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
  - everything else in slot 0 is unused today
- Entry 1..511:
  - `+0` flags: bit 7 deleted (tombstone), bit 6 read-only, bit 5 hidden
  - `+1..+16` name (screen codes, space padded, currently at most 11 chars)
  - `+17..+19` data offset (24-bit)
  - `+20..+21` size (16-bit)
  - `+22..+31` untouched by the OS; host tools zero them today
- At most 65,535 bytes per file; a zero-length file cannot exist because
  `size == 0` means "empty slot".
- A name is 1-11 characters; `/` and `$00` are already rejected/treated as
  special by host tools, but the kernel itself has no directory/path syntax.
- Delete is a tombstone: bit 7 is set and the name blanked; offset and size
  stay for `compact`. No slot or data is reclaimed until `compact`.
- `compact` (`src/tasks/cmd/compact.inc`) repacks data offsets only; directory
  slot numbers are stable.
- Host tools mirror the format in `tools/reufs.py`, `tools/reufs-gui.py`,
  `tools/build-reu.ps1`, `tools/check-reu-fs.ps1` and
  `tools/check-reu-current.ps1`.
- The current image holds about 212 seeded files (~4.08 MB used), with the root
  directory visibly large in `dir`.

### 2.2 Current APIs and consumers

Kernel/library entry points:

- `kReuDirPageDma` (resident) DMA one 256-byte directory page.
- `kReuFindFile` (resident) scans all 64 directory pages, compares an 11-char
  flat name, returns offset/size plus page/entry location.
- `kReuCmpName`, `kReuLoad`, `kReuLoadAtomic` (resident).
- `fsread.lib`: `kReuOpen`, `kReuReadAt`, `kReuDirEntry` (3 entries).
- `fswrite.lib`: `kReuFormat`, `kReuSave`, `kReuDelete`, `kReuRename`,
  `kReuCreate`, `kReuWriteAt` (6 entries).
- Library call rows are global indices in `src/main.asm`; adding entries to an
  existing library can shift later rows and requires rebuilding all tasks (and
  a `TASK_ABI` decision). A new library id (the last free id is 15) with rows
  appended after existing rows is the low-impact extension point if new
  directory-specific entries are needed.

Consumers:

- Shell: command dispatch, `run` (appends `.tsk`), external `.com` dispatch,
  `runbatch` (appends `.bat`), completion scans directory entries, startup loads
  `shell.tsk` and `shell.msg`.
- Commands: `dir`, `attrib`, `del`, `copy`, `rename`, `type`, `fsinfo`,
  `compact`, `format`, `fstest`, `setfont`, `banner`, `more`/`manual`/`hex`/
  `grep`/`wc`/`sum`, `alias` (`shell.cfg` root).
- Apps/tasks: `edit`, `basic`/`ehbasic` (file commands + work file), `prolog`
  (`prolog.db`/`prolog.out`), `musedit` (+ hidden `.wrk`/`.wrs` companions),
  `grpaint`, `grview`, `granim`, `grknoid`, `gortris`, `godzi`, `bchdemo`,
  `hnydemo`, `pan`, `ticker`, `sidplay`, and resource loaders in
  `sprite.lib`, `gfx.lib`, `overlay.lib`, `sid.lib`.
- Many tasks call resident `kReuFindFile` directly (71 call sites) and most of
  those look up fixed system assets by bare name. Others call `kReuOpen`/
  `kReuCreate`/`kReuDelete` through the FS libraries.

Existing resident `kReuFindFile` callers keep working in v1 because that lookup
scans all entries and skips size-0 directory entries: files inside directories
are still found by globally unique bare basename. Explicit path resolution for
file-management commands lives in an on-demand directory library/commands, not
in the resident kernel. A full central cwd/PATH resolver for every caller is
deferred until kernel/ABI space is deliberately reworked; per-task path parsing
is not the right layer.

### 2.3 Hard constraints found

- Kernel free code: **273 B across 34 pockets, largest 62 B**. A resident path
  walker plus search-path logic cannot simply be dropped in; it needs a size
  measurement and likely kernel relocation/pocket work if it must be resident.
- `fsread.lib`: 413 B / 2 pages (99 B headroom); `fswrite.lib`: 2,046 B /
  8 pages (2 B headroom). Duplicating a path walker in both libraries is not
  viable without growing them.
- **Prolog's 39-page contiguous allocation is exactly full**: shell code 17 +
  Prolog code 47 + top libraries (`string.lib` 5, `fsread.lib` 2,
  `overlay.lib` 5) = 39 pages free of 115. Growing `fsread.lib` by even one
  page breaks Prolog unless the budget is deliberately reworked.
- Foreground command arguments use the fixed 38-byte `cmdArgsBuf`
  (`$4276-$429B`), so shell command args and any remaining path operands are
  limited by that buffer.
- The directory has only 511 entry slots total (slot 0 is header); directories
  share that budget. Compartmentalisation improves organisation, not directory
  capacity. A larger directory is a separate project.
- There is no current-directory or search-path state in the kernel today; it
  must be added or derived.

## 2.4 Constraint mitigations

The constraints above shape a staged approach rather than a single central
kernel rewrite:

1. **Kernel code space (273 B / 34 pockets).** Do not put a path walker in the
   resident kernel in v1. The existing resident `kReuFindFile` already scans
   all 512 entries and skips size-0 entries, so with directory entries using
   `size = 0` it continues to find files inside directories by bare basename.
   Keep that flat compatibility lookup and put explicit-path parsing,
   `mkdir`, `rmdir`, `cd`/`pwd` helpers in an on-demand library (id 15) or
   directory commands. Only the small kernel call stubs/name for the new
   library consume the existing free pocket (23 B; see Step 1.3). If strict PATH
   precedence or duplicate basenames in different folders become mandatory,
   that is a separate kernel/ABI relocation project.
2. **Global unique basenames for v1.** Because existing tasks/libraries call
   resident `kReuFindFile` flat, v1 should enforce unique basenames across the
   tree (the existing `fswrite` duplicate check already does this). Paths still
   organise files into folders and directory commands resolve explicit paths;
   per-directory duplicate names wait for a path-aware resident resolver.
3. **`fsread`/`fswrite` headroom.** Keep `fsread.lib` at 2 pages: only the
   small `kReuDirEntry` change (returning `DIR` and parent) belongs there; it
   must fit the 99-byte headroom. In `fswrite.lib`, guard empty-slot/duplicate
   scans against `DIR` entries; measure the resulting page count against
   Prolog's margin and move directory creation/path code into the on-demand
   directory library rather than growing `fswrite` beyond its margin.
4. **Prolog's exact 39-page window.** Do not grow `fsread`, `string`, or
   `overlay` or shell code pages. The directory library id 15 is lazy and held
   only by commands that use it, never by the shell or Prolog; verify Prolog
   start in full smoke after every library/code change. Any necessary growth
   in a top library is a stop-and-redesign signal.
5. **38-byte `cmdArgsBuf`.** Keep v1 single-path limit at 31 characters and
   enforce the 36-character combined limit for two-path commands (`copy`,
   `rename`). Typical paths (`music/commodo.mus`, `docs/manual.txt`) fit. A
   longer argument transport is a separate shell/ABI project.
6. **511 directory slots.** Folders share the existing slot budget; `compact`
   already purges tombstones and releases their slots, keeping capacity
   reusable. With ~212 seeded files and a handful of path folders there are
   roughly 290 slots left for user files. A larger directory (directory blocks
   or moved data base) is a separate capacity project, not part of this work.

## 3. Format v2: directories in existing entries

Extend the existing 32-byte entries in place using their unused bytes; do not
introduce directory blocks or change the data-area layout in this project.

### 3.1 Entry layout

| Byte | Meaning |
|---|---|
| `+0` | flags: bit 7 deleted, bit 6 read-only, bit 5 hidden, bit 4 `DIR`; bits 0-3 reserved (zero) |
| `+1..+16` | component name, screen codes, space padded, 1-11 chars |
| `+17..+19` | file data offset (24-bit); directory entry uses 0 |
| `+20..+21` | file size; directory entry uses 0 |
| `+22..+23` | parent directory slot: `0` = root, `1..511` = directory entry |
| `+24..+31` | reserved, must be zero in v2 |

- Root is virtual slot 0 (the FS header). Root children have `parent = 0`.
- Directory entries have `DIR` set, `offset = 0`, `size = 0`, and a valid parent
  (or 0). They occupy one slot and cannot be opened as files.
- Empty-slot tests change from `size == 0` to:
  `not deleted && (DIR set || size != 0)`. All current `size == 0` checks in
  kernel `reuFindFile`, `fsread`, `fswrite`, `compact`, host tools and
  `check-reu-fs.ps1` must be audited and updated.
- The search path is not stored on directory entries. It is a plain ASCII
  environment file `path.cfg` in the root directory, one directory path per
  line (blank lines and `#` comments ignored, leading `/` accepted, paths
  relative to root otherwise). The root directory is always checked first via
  the current directory. A missing or empty `path.cfg` means only the current
  directory/root is searched; `build-reu.ps1` seeds the default list.
- A name component remains 1-11 chars; `/`, `$00`, `.` and `..` are reserved
  path syntax and cannot be stored as component names in new entries.
- No change to file data offsets, capacity, `nextFreeOffset`, 65,535-byte cap,
  tombstones or directory slot stability across `compact`.

### 3.2 Version and compatibility

Use slot 0 byte `+0` for `REU_FS_VERSION`:

- `0`/absent = legacy flat format; all existing entries have bytes `+22..`
  zero, which reads as `parent = 0`.
- `2` = directory format; new images written by `build-reu.ps1` and
  `kReuFormat` set 2.
- Keep signature `$A5` initially so existing images remain readable. Document
  that old kernels do not understand directories and must not be used on v2
  images. If strict old-kernel rejection is preferred, bump signature to `$A6`
  and ship a host `reufs.py migrate` command; decide at Phase 0.

## 4. Path, current directory and search path

### 4.1 Resolution rules

- Path syntax: `/` separator, components 1-11 chars, explicit paths may be
  relative to the current directory or rooted with a leading `/` for root.
- **Bare name (no `/`)** for an existing read/open/execute lookup:
  1. current directory;
  2. directories listed in the root `path.cfg` environment file, in file
     order (for example `/gordonos`, `/music`, `/pics`, `/fonts`, `/anim`,
     `/prolog`, `/basic`, `/docs`). Entries that are missing, not directories
     or duplicated are ignored safely.
- **Creating a new file** with a bare name goes to the current directory (so a
  user saving from `/music` does not accidentally write into a system path
  directory). Saving into an already-open record keeps its existing location.
- **Mutation commands (`del`, `rename`, `copy` destination)** resolve operands
  relative to the current directory or from an explicit `/` path only; they do
  not search `PATH` directories implicitly, so a bare pattern cannot delete or
  overwrite a system file in `/gordonos`. Read-only/system entries remain
  protected by their read-only flag.
- **Task/command lookup**: shell and loader use the same bare-name path search
  for `<word>.com`, `<word>.tsk`, `<word>.bat`, and task companion files
  (`.ovl`, `.lib`). A task loaded from `/gordonos` resolves its overlays and
  resources through the path; system library files can also live in
  `/gordonos`.
- `RUN`/`.TSK` task lookup and `sidplay commodo` / `grview hires` / `edit
  notes` all keep taking bare names; the resolver finds `/music/commodo.mus`,
  `/pics/hires.pic`, etc. without task-side path parsing.
- Explicit path arguments are needed by shell file-management commands
  (`cd`, `pwd`, `mkdir`, `rmdir`, `dir`, `attrib`, `del`, `copy`, `rename`,
  `type`, `more`, `hex`, `grep`, `wc`, `sum`), not by existing apps.
- Proposed single-path limit: **31 characters** (fits existing command buffers
  for one operand); two-path commands must fit the existing 38-byte
  `cmdArgsBuf` or be rejected with a clear error. Long-term extension of
  command argument transport is a separate shell project.

### 4.2 File-management command path contract

- `dir [path] [-w|-h|-p]`: lists the named directory, cwd by default; wildcards
  match only the final component; directory entries print as `DIR` rather than
  a byte size.
- `type`, `more`, `hex`, `grep`, `wc`, `sum`: accept an explicit path or a bare
  name resolved through cwd then PATH for reading.
- `del <path-or-pattern>`: explicit path or cwd-relative name; wildcards allowed
  only in the last component; directories are refused (`rmdir` removes empty
  ones); no PATH search.
- `copy <src-path> <dst-path>`: source may be an explicit path or a bare name
  resolved for reading through cwd/PATH; destination is an explicit path or
  cwd-relative name, whose parent directory must already exist. No implicit
  recursive create and no overwrite without a delete/force rule.
- `rename <old-path> <new-path>`: both operands are explicit or cwd-relative.
  A different destination parent moves a file (duplicate checked per parent,
  cycle check for a moved directory, read-only refused). Same-directory rename
  is the common case.
- `attrib`: accepts paths and wildcards in the final component, and applies the
  read-only/hidden flags to files and directories.
- `mkdir <path>` creates one directory under an existing parent; `rmdir <path>`
  removes only an empty directory. `cd` and `pwd` use the same explicit path
  syntax.

### 4.3 Current directory and path state

- Current directory: per-task directory slot (2 bytes, `0 = root`) in
  `taskCwdLo`/`taskCwdHi`; each shell has its own cwd, and spawned tasks
  inherit a snapshot of the parent's cwd at launch. Changing directory in one
  shell never retargets another shell, an open file, or a running task.
- Search path: stored in the root ASCII file `path.cfg` (one directory path
  per line), so changing PATH needs no directory metadata changes and supports
  ordering, nested directories and user editing. The `setpath` command (Step
  2.7) is the on-machine editor for this file; bare-name read/execute lookup
  must then honor the entries in file order (Step 2.8). Directory-aware
  commands read/cache it per command; the resolver library may cache it in its
  own scratch, not in kernel data. Resolved entries are canonical rooted paths
  (`/music`), one per line; a missing or empty file means root/cwd only. Example
  default layout seeded by build-reu:
  - `/gordonos/` — tasks `.com`/`.tsk`, `.lib`, overlays, system messages
    (`shell.msg`, `basic.msg`, fonts map).
  - `/music/` — `.mus`/`.str`.
  - `/pics/` — `.pic`.
  - `/fonts/` — `.fnt` and map.
  - `/anim/` — `.anm`/`.inf`.
  - `/prolog/`, `/basic/`, `/docs/` — samples/manual.
  `path.cfg` default lists the relevant folders in this order.
- `cd`/`pwd` commands (or shell built-ins) update/show the global cwd; `cd`
  without a path returns root; `cd /music` sets the directory slot; `pwd`
  prints the path.
- Internal hidden work files (`basicwrk`, `prolog.db`, `prolog.out`, `edit`'s
  `ed<slot>` files, musedit companions): define a single rule before moving
  assets — either keep them in cwd or pin them to a hidden system directory
  (`/gordonos`). Do not let first run in `/music` silently scatter system work
  files across user directories.

### 4.4 Entry-return/API implications

- Keep existing flat APIs accepting bare names. Extend `kReuDirEntry` output
  with parent slot and `DIR` flag (using available result bytes) so `dir`,
  `attrib`, completion and host tools can list/filter directories; do not shift
  existing library call rows unless a deliberate ABI update is chosen.
- New directory operations needed by commands: resolve path/parent, make
  directory, remove empty directory, maybe directory-aware listing. Prefer
  `mkdir.com`/`rmdir.com` and command-side path parsing using a small new
  library API rather than growing every app.
- If a new library is needed, library id 15 is the only free id; appended call
  rows avoid moving existing rows. This consumes the last library id and pages
  from the top while a command using it is alive; update budgets/ABI tests.
- **Resolver placement decision (v1).** Do not add a resident path walker in
  v1: keep existing resident flat lookup for globally unique bare names and put
  explicit path parsing/`mkdir`/`rmdir`/`cd` helpers in an on-demand directory
  library (last free library id 15) used by directory-aware commands. This
  leaves kernel bytes and `fsread`/`fswrite` page counts unchanged. A strict
  resident cwd/PATH resolver (if per-directory duplicates or exact PATH
  precedence become mandatory) is a later explicit kernel/ABI relocation
  project, not a silent library growth.

## 5. Consumer matrix

Because resolution is central, most existing tasks need **no path parsing**;
they only need their bare-name lookups to go through the shared resolver.

| Consumer | Required change |
|---|---|
| Shell dispatch/`run`/`runbatch`/completion | Use path search for `.com`/`.tsk`/`.bat`; path-aware completion; display cwd/path |
| Kernel loader/`kDynLoad`/overlay/library loaders | Resolve bare `.tsk`, `.lib`, `.ovl` and system message lookups through path; preserve task directory/companion lookup rules |
| `dir`, `attrib`, `del`, `copy`, `rename` | Accept explicit paths and cwd-relative operands; directory rows/type; duplicate check per parent (v1 globally unique); source read lookup may use PATH; mutations never search PATH; optional directory move/copy rules |
| `mkdir`, `rmdir` (new) | Directory create/remove commands; manifest, REU, pool budget, tests |
| `setpath` (new) | List/replace/add/remove/clear entries in the root `path.cfg` search path; canonicalize and validate existing directories; manifest, REU, pool budget, tests |
| `type`, `more`, `manual`, `hex`, `grep`, `wc`, `sum` | Existing bare names keep working via resolver; path operands optional if shell/file commands need them |
| `compact`, `format`, `fsinfo`, `fstest` | Preserve/validate directory entries, parent fields, DIR tombstones; count directories; update goldens |
| `edit`, `basic`, `prolog`, `musedit` | Keep bare-name arguments; use shared resolver for open/save; settle internal work-file location rule; update hidden companion placement if moved. **BASIC decision for v1:** `LOAD`/`SAVE` assume a `/basic` subfolder and read/write there (creating it if needed); BASIC's `DIR` statement keeps its existing listing behaviour for now, to be expanded later. |
| `grview`, `granim`, `grpaint`, `sidplay`, games, `pan`, `ticker` | Keep bare names and suffix appending (`hires`→`hires.pic`, `commodo`→`commodo.mus`); resolver finds `/pics`, `/music`, etc.; only path-aware argument commands need changes |
| `sprite.lib`, `gfx.lib`, `overlay.lib`, `sid.lib`, `banner`, `setfont`, `musedit` resources | Bare resource names resolved through PATH; task-adjacent overlay files resolved from task's directory/PATH |
| `tools/build-reu.ps1` | Seed path names/directories, auto-create parent dirs, seed root `path.cfg`, validate 11-char components and path length |
| `tools/reufs.py`, `reufs-gui.py` | Parent/is_dir/PATH model, path resolution, mkdir/rmdir, path-aware ls/get/put/rm/import/export, recursive host-tree import/export, selftests |
| `tools/check-reu-fs.ps1`, `check-reu-current.ps1` | Validate version, parent graph/cycles, DIR flags, reserved bytes, path extraction and `path.cfg` entries |
| Tests | Format/image tests, path/search/cwd tests, command/app regression, host tool selftests, VICE goldens |

## 6. Phased implementation plan

### Phase 0 - Format contract and host tooling

- [x] Finalize format v2: version byte, `REU_FS_F_DIR`, parent bytes
  `+22..+23`, reserved bytes, root rules, path grammar, single-path limit and
  root `path.cfg` search-path format in `src/kernel/kernel-shared.inc` and docs.
- [x] Update `tools/reufs.py`: `Entry.parent`, `is_dir`, version
  handling, path resolution, mkdir/rmdir, path-aware ls/get/put/rm/export/
  import; legacy flat image acceptance and selftests.
- [x] Update `tools/build-reu.ps1` seeding for path names, automatic parent
  directories and the default root `path.cfg`; update `check-reu-fs.ps1` and
  `check-reu-current.ps1` validators and extract by path.
- [x] Keep all existing root-flat names working; add a test image with nested
  directories and a root `path.cfg`; update golden image/tests.
- [x] Acceptance: legacy image still reads/writes as root; host tools create/
  list/delete nested paths atomically; malformed parent graphs rejected.

### Phase 1 - Directory API, cwd and search-path compatibility

- [ ] Implement explicit path resolution and directory operations in the
  on-demand directory library (id 15, appended call rows) and command tasks;
  keep resident flat `kReuFindFile` compatibility for globally unique bare
  names.
- [ ] Add `kReuDirEntry` DIR/parent return and minimal `fswrite` directory
  guards without exceeding `fsread` headroom or Prolog's 39-page margin.
- [ ] Add global cwd state (FS header slot bytes or a small kernel-data word)
  and `cd`/`pwd`; define lookup rules for read/open/execute/create/delete/
  rename and task companion files; v1 prefers unique basenames globally.
- [ ] Acceptance: path/resolver unit tests cover cwd, PATH ordering for
  directory commands, missing dirs, reserved characters, read-only/hidden
  dirs, legacy images; budget, Prolog full-smoke and no kernel growth gates pass.

### Phase 2 - Shell and directory-aware commands

- [ ] Shell command dispatch/`run`/`runbatch`/completion use PATH; `cd`/`pwd`
  work; shell displays/uses current directory; `shell.cfg` alias config remains
  root-based on PATH.
- [ ] Add `mkdir.com`/`rmdir.com`; update `dir`, `attrib`, `del`, `copy`,
  `rename`, `type`, `more`, `hex`, `grep`, `wc`, `sum`, `compact`, `format`,
  `fsinfo`, `fstest` for directories, path operands and `DIR`/`PATH` flags,
  including cross-directory copy/rename and the no-PATH-search mutation rule.
- [ ] Update `compact`/`dir`/`fsinfo` counts, output and smoke goldens.
- [ ] Add `setpath.com` to inspect and modify the root `path.cfg` search path,
  and make bare-name read/execute lookup honor `path.cfg` in order (cwd first).
- [ ] Acceptance: commands work from root and nested cwd; root-flat scripts and
  `boot.bat` unchanged; all core tests pass.

### Phase 3 - Apps and resource migration

- [ ] Keep existing app arguments bare; verify and test `edit`, `basic`,
  `prolog`, `musedit`, `grview`, `granim`, `sidplay`, games, `setfont`,
  `banner`, `grpaint`, `pan`, `ticker` through the central resolver from
  different cwds.
- [ ] Define and enforce internal hidden work-file placement and `.wrk/.wrs`
  companion behavior.
- [ ] Move seeded content into target folders one group at a time
  (`/gordonos` binaries/libs/messages, `/music`, `/pics`, `/fonts`, `/anim`,
  `/prolog`, `/basic`, `/docs`), updating `build-reu.ps1`, task resource names
  only where they intentionally include a folder, and goldens.
- [ ] Update host GUI/CLI for recursive folder import/export and path display.
- [ ] Acceptance: every shipped task runs from anywhere via PATH; every asset
  group is in its folder; full VICE smoke and host checks pass.

### Phase 4 - Optional follow-ons

- [ ] Cross-directory move/rename of directories with cycle checks, recursive
  copy, `dir /s`.
- [ ] Larger directory capacity than 511 slots (directory blocks or moved data
  base) as a separate filesystem-layout/ABI project.
- [ ] Long names beyond 11 chars per component, timestamps/permissions.

## 6.1 Step-by-step execution checkboxes

Each item is ticked only after its listed validation passes on the
`reu-fs-directories` branch. Keep the working tree green between steps.

### Step 0 - Format contract and host tools

- [x] 0.1 Add `REU_FS_VERSION`, `REU_FS_F_DIR`, parent/reserved offsets, path
  limits and the root `path.cfg` search-path format to
  `src/kernel/kernel-shared.inc`; document in `docs/lib-filesys.md`.
  - Validation: source/doc gates; format constants checked by tests.
- [x] 0.2 Extend `tools/reufs.py` with directory flags, parent fields, explicit
  path resolution, `mkdir`, `rmdir`, `path.cfg` read/write helpers, validation,
  recursive export/import and path-aware `ls/get/put/rm`.
  - Validation: `python tools/reufs.py selftest`; new directory selftests;
  `tools/fuzz_host.py --quick`.
- [x] 0.3 Extend `tools/build-reu.ps1` seeding for path names, automatic parent
  directories, root `path.cfg` and version 2 while keeping all seeded root names
  unchanged.
  - Validation: `pwsh tools/build-reu.ps1`; `check-reu-fs.ps1` (including
  `-Strict` if applicable); rebuild images are byte-valid and existing tests
  pass.
- [x] 0.4 Update `tools/check-reu-fs.ps1` and `tools/check-reu-current.ps1` for
  version, parent graph/cycles, DIR flags, reserved bytes, `path.cfg` and path
  extraction.
  - Validation: valid image passes; synthetic malformed parent/cycle/flags
  fixtures fail with clear errors; `-Extract` path test passes.
- [x] 0.5 Add a nested-directory fixture/selftest and prove legacy flat images
  still read/write as root; update docs and generated facts/goldens.
  - Validation: host selftests + `verify-all.ps1` source/doc gates.

### Step 1 - On-machine FS support and directory library

- [x] 1.1 Update `fsread.lib` `kReuDirEntry` to return directory entries
  (`DIR` flag and parent slot) while staying within 2 pages / 99-byte headroom.
  - Validation: assembly build; fsread size/page assertion; unit test
    directories and files returned correctly.
- [x] 1.2 Update `fswrite.lib` empty-slot and duplicate scans not to treat DIR
  entries as free/ordinary files; keep directory entries safe on save/create.
  - Validation: build; `check-pool-budget.ps1`; Prolog margin/full-smoke gate.
- [x] 1.3 Implement the on-demand directory library (last free id 15,
  appended call rows) for explicit path resolution, `mkdir`, `rmdir` and
  cwd/PATH helpers; add generated bindings/tests if C needs it.
  - Validation: library build; ABI/row tests (`abi_invariants.py`,
    `check-lib-declares.py`), budget baseline update, Prolog smoke.
- [x] 1.4 Add v1 flat compatibility: existing `kReuFindFile`/`kReuOpen`/save
  paths keep working for globally unique bare names in folders; document the
  unique-basename constraint.
  - Validation: py65 test opening/saving nested file by bare name; legacy tests.
- [x] 1.5 Verify existing kernel code is unchanged (only the new dir.lib call
  stubs + name use 23 B of the existing free pocket), fsread stays 2 pages,
  and Prolog still starts after all Step 1 changes.
  - Validation: `verify-map.ps1`, `check-budgets.py`, full VICE smoke.

### Implementation progress notes (keep current)

- Done and committed on `reu-fs-directories`:
  - Step 0 host v2 format/tools: `03a46d4`
  - Step 1 fsread/fswrite dir entries + lazy `dir.lib` (id 15, 5 calls 64-68): `e55ab99`
  - Step 2.1/2.2 `mkdir`/`rmdir`/`cd`/`pwd`, REU smoke goldens updated: `7e4c5d3`
  - Per-shell cwd + per-task launch snapshots (`taskCwdLo` 0x0F72, `taskCwdHi` 0x176F), `cd` updates parent shell, `rmdir` refuses any task cwd, `manual.txt` updated: `456cd92`
  - `dir [path]` path resolution, parent filtering, `d` marker: `b3cb678`
  - VICE suite `tests/vice/directory-commands.py` passes: `f7e0157`
  - Shell message move to `shell.msg`: `bb24fe3`; shell code 4183 B, 17 pages, 169 B headroom
  - Shell prompt cwd prefix (`/>`, `/music>`) with ZP-windowed history/completion state (shell ZP $02-$12, 17 bytes) and string.lib line-editor start-column support (readStrMode low bits); shell code 4325 B / 17 pages / 27 B headroom; string.lib 1189 B / 5 pages / 91 B headroom; prompt checks added to `tests/vice/directory-commands.py`, shell-history updated, smoke goldens refreshed; Prolog smoke/query verified.
- Step 2.3 done: `dir.lib` gained `kDirSplit`/`kDirOpenPath`/`kDirCreatePath`/`kDirRenamePath` (rows 69-72, new stubs in the `$1783` pocket; 2668 B / 11 pages), with parent-aware create/rename, cycle/read-only/duplicate checks; `attrib`/`del` filter children of the split parent (directories refused by `del`, listed/settable by `attrib`), `copy` uses open/create path and cleans up partial destinations, `rename` maps the new error codes; `dir` defaults to the cwd. `tests/py65/fs_dirs_ops.py` and the extended VICE directory suite pass; quick/full smoke and Prolog smoke match. `mkdir`/`rmdir`/`cd` now declare a 1-byte instance buffer so spawning them after a data-bearing command keeps the slot's buffer capacity instead of leaking it (the directory suite had reached `? instance heap full`).
- Step 2.4 done: `type` uses `kDirOpenPath` (with a 31-char path token) and drops `fsread.lib`; `more`/`hex`/`grep`/`wc`/`sum`/`manual` use a new C `kDirOpenPath` shim (`_gos_scrpath` 31-char screen-code buffer) through `textutil.h`, so explicit paths and bare cwd/flat fallback work. Added `.`/`..` path semantics in `dirResolve`, `dirSplitInt` (parent components) and `dirMkdirInt`, plus virtual `.`/`..` rows in `dir` listings for non-root directories (not counted as files); fixed `dir` directory rows being hidden by the old hidden-flag test. `tests/py65/fs_dirs_ops.py`, `tests/py65/fs_dirs_path.py`, `tests/py65/textutils.py`, and the extended VICE directory suite pass; quick/full smoke and Prolog smoke match.
- Step 2.5 done: `compact` counts live directories in the file count, validates directory extents are zero, counts directory tombstones as dead and purges them in Pass 2, and skips data movement for live directory entries while preserving their parent fields. `format` resets every task cwd to root after `kReuFormat` (the old slots are gone). `fsinfo` now prints a `files:N dirs:N deleted:N` line from a direct directory scan. `fstest` adds `dirs` parent/extent validation and a `paths` check that resolves path.cfg lines (missing directories allowed) via dir.lib; fstest adds LIB_DIR. `tests/vice/shell-fscheck.py`, `tests/vice/shell-compact.py` and the extended VICE directory suite cover directories, directory tombstones, fsinfo counts, fstest, and format resetting the cwd (the VICE session uses an image copy). Smoke goldens updated for the fsinfo line.
- Step 2.6 docs updated: `docs/shell.md`, `docs/quick-start.md`, `docs/lib-filesys.md`, `docs/lib-dir.md` and `assets/manual.txt` cover paths, cwd, `.`/`..`, directory commands, text-utility paths, `setpath`, PATH rules and `path.cfg` padding.
- Step 2.7 `setpath.com` implemented as a C task (`src/c/setpath.c`): lists/replaces/adds/removes/clears root `path.cfg`; entries are validated/canonicalized with `kDirResolve` + `kReuDirEntry` parent links; `path.cfg` is seeded/host-padded to 128 bytes with spaces so setpath updates in place (recreates when absent/short). C shims gained `kDirResolve` and `gos_dir_entry.parent`; host `reufs.py`/`build-reu.ps1` pad `path.cfg`, and `check-reu-fs.ps1` validates entries.
- Step 2.8 `kDirOpenPath` checks cwd, then root `path.cfg` directories in file order (relative entries rooted, lowercase ASCII converted to screen codes, missing/bad entries skipped), then the flat unique-basename fallback. Shell/task loaders keep the flat unique-name lookup (v1 unique basenames; no dir.lib in shell to protect Prolog's window) and mutations stay cwd/explicit-only. Py65 synthetic duplicate-basename tests verify PATH ordering; VICE directory suite covers setpath.
- Still pending:
  - Step 3 apps/folders/host tools
- Kernel free space is 185 B / 34 pockets; `fsread.lib` 436 B/2 pages; `fswrite.lib` 2046 B/8 pages; `dir.lib` 3292 B/13 pages (36 B headroom); `string.lib` 1189 B/5 pages. C task baseline is 28 tasks / 64,924 B / 3,528 fixups. Do not break Prolog 39-page window.

### Step 2 - Shell and directory/file commands

- [x] 2.1 Add `mkdir.com` and `rmdir.com` using the directory library; manifest,
  REU seeding, pool budget and tests.
  - Validation: py65/VICE commands create/remove/list nested dirs; errors for
  existing/non-empty/missing.
- [x] 2.2 Add cwd state and `cd`/`pwd`; update shell dispatch/`run`/`runbatch`/
  completion shadow to use unique-name/PATH lookup.
  - Validation: shell-config/shell-history VICE tests; `cd`/`pwd` scenarios.
- [x] 2.3 Update `dir`, `attrib`, `del`, `copy`, `rename` for explicit/cwd
  paths, directory rows/type, directory rules and no PATH search on mutations.
  - Validation: tests for cross-directory copy/rename, move/cycle, empty/non-empty
  rmdir, wildcards, duplicate refusal; VICE goldens updated deliberately.
- [x] 2.4 Update `type`, `more`, `hex`, `grep`, `wc`, `sum` for path operands
  and reading through cwd/PATH; keep existing bare names working.
  - Validation: textutils/VICE tests from root and nested cwd.
- [x] 2.5 Update `compact`, `format`, `fsinfo`, `fstest` for directory entries,
  parent fields, tombstones and `path.cfg` counts.
  - Validation: compact/fscheck VICE tests, golden rebuild, host validators.
- [x] 2.6 Update documentation (`shell.md`, quick-start, lib-filesys) for paths,
  cwd, mkdir/rmdir and command path rules.
  - Validation: source/doc gates, `verify-all.ps1` excluding optional VICE.
- [x] 2.7 Add `setpath.com` to inspect and modify the root `path.cfg` search path.
  - Commands: `setpath` lists the current entries (one per line; empty when the
    file is absent or clear); `setpath <dir> [<dir> ...]` replaces the list;
    `setpath + <dir>` appends one entry; `setpath - <dir>` removes one;
    `setpath clear` empties the list. Because `cmdArgsBuf` is 38 bytes, a replace
    call with several entries is limited by the existing shell argument buffer;
    use `+` to build longer lists.
  - Entry rules: resolve each `<dir>` with the directory path rules (cwd-relative
    or rooted, `.`/`..` allowed) and canonicalize it to a rooted path (`/music`)
    by walking parents; require the target to exist (`? not found` otherwise);
    ignore duplicate entries on add/replace; reject wildcards and over-long
    paths with `? bad path`. Missing entries already present in a hand-edited
    `path.cfg` are left alone by `+`/`-` and ignored by lookup.
  - Storage: root ASCII `path.cfg`, one rooted path per line, LF-terminated,
    writable; rewrite via `fswrite.lib` without disturbing other root files;
    enforce a documented size limit (128 bytes, enough for the 57-byte seeded
    default) and report `? path full`; `? no fs` when FS is disabled; `clear`
    writes an empty (or comment-only) file. Convert command screen-code arguments
    and directory names to ASCII on write, and display ASCII back to screen codes.
  - Wiring/docs/tests: add the command to `tools/tasks.json`, `assets/manual.txt`,
    REU seeding/build, `tools/check-pool-budget.ps1` (`$LiveLazy`: `dir.lib` plus
    the file/string/screen libraries it uses), docs, and
    `tests/vice/directory-commands.py` (list/replace/add/remove/clear,
    canonicalization, missing dir, duplicate, path-full, format clears the file).
  - Validation: VICE directory suite, py65 command tests, `verify-all.ps1
    -SkipPy65 -SkipVice`, host `check-reu-fs.ps1` path.cfg checks, smoke goldens
    if any output changes.
- [x] 2.8 Make bare-name read/execute lookup honor `path.cfg` in order.
  - Resolution: check the cwd child first, then each `path.cfg` directory in
    file order; skip missing, non-directory or duplicate entries; a missing or
    empty `path.cfg` falls back to root/cwd only. `kDirOpenPath`/shell
    dispatch/task-and-resource loaders use this read resolver while keeping
    flat unique-basename compatibility for legacy images; mutations (`del`,
    `rename`, `copy` destination, `attrib`) remain cwd/explicit-only and never
    search PATH.
  - Validation: py65/VICE tests with PATH-only files, ordering and duplicate
    basenames, plus legacy-root image regression and Prolog smoke.

### Step 3 - Applications and resource folders

- [ ] 3.1 BASIC: `LOAD`/`SAVE` use `/basic` folder (create/read/write there),
  while `DIR` keeps existing behaviour for now; add tests/docs.
  - Validation: BASIC VICE/py65 file tests; existing BASIC corpus/error tests.
- [ ] 3.2 Keep `edit`, `prolog`, `musedit`, `grview`, `granim`, `grpaint`,
  `sidplay`, games and resource libraries working with bare names through the
  resolver; settle hidden work-file/companion placement rule.
  - Validation: full non-Prolog py65, VICE smoke sessions for each consumer.
- [ ] 3.3 Move seeded asset groups into target folders one at a time
  (`/gordonos`, `/music`, `/pics`, `/fonts`, `/anim`, `/prolog`, `/basic`,
  `/docs`), updating `build-reu.ps1` and each affected lookup/golden.
  - Validation: after each group, `check-reu-fs.ps1`, `check-reu-current.ps1`,
    smoke-quick/full, and budget gates pass.
- [ ] 3.4 Update `reufs-gui.py` and host tool docs for folders, navigation,
  recursive import/export and path display.
  - Validation: GUI syntax/import smoke; `reufs.py selftest`; host path tests.
- [ ] 3.5 Final full validation: `verify-all.ps1`, C tests, full non-Prolog
  py65, VICE quick/full goldens, budgets and Prolog smoke.
  - Validation: all green; only then tick final acceptance boxes.

## 7. Verification checklist for every phase

- [ ] `tools/verify-all.ps1` passes, including source/doc gates, builds, REU
  checks, generated facts, budgets and cycle ceilings.
- [ ] `tools/check-budgets.py`, `check-pool-budget.ps1` and Prolog's 39-page
  assertion pass; any new library page is accounted for.
- [ ] `tests/py65`, C tests and `tests/vice` directory/path/cwd tests pass;
  VICE quick/full goldens updated only deliberately.
- [ ] Host tools round-trip flat and nested images, including legacy v0 images,
  read-only/hidden entries, PATH directories, tombstones and compaction.
- [ ] `check-reu-fs.ps1`/`check-reu-current.ps1` reject malformed parents,
  cycles, invalid DIR flags, reserved bytes and `path.cfg`.
- [ ] Documentation describes final format, path/search rules and limits; no
  historical narration in code comments or docs.

## 8. Open decisions before coding

1. Keep signature `$A5` with version byte at slot 0 (recommended for smooth
   existing-image compatibility) or bump to `$A6` with an explicit host
   migration command? The v1 recommendation is `$A5` + version byte.
2. Confirm v1 defers a resident path walker to an on-demand id-15 directory
   library and keeps globally unique basenames; per-directory duplicates and
   strict PATH precedence would be a later kernel/ABI project.
3. Global current directory vs per-shell/per-task cwd; exact `cd`/`pwd`
   commands and persistence across reboot.
4. Confirm the search path lives in the root ASCII environment file
   `path.cfg` (one directory path per line), not in directory flag bits; this is
   the chosen v1 design for ordering, nested directories and user editing.
5. Internal hidden work-file location rule (cwd vs pinned system directory).
6. Exact single-path maximum (proposed 31 chars) and whether two-path commands
   reject over the existing 38-byte `cmdArgsBuf`.
7. Whether directory-management commands accept explicit paths in v1 while all
   existing apps remain bare-name only; `run`/`runbatch` path support is
   optional once PATH search works.


## 9. Working-session findings and next-session checklist

### Branch and verified state

- Work branch: `reu-fs-directories` (plan exists only on this branch; `main` has no `docs/plans` directory).
- Commits already on branch:
  - `03a46d4` Step 0 host format/tools and REU seed `path.cfg`.
  - `e55ab99` Step 1: `fsread`/`fswrite` directory support + lazy `dir.lib` (id 15; calls 64-68); `docs/lib-dir.md`.
  - `7e4c5d3` Step 2.1/2.2: `mkdir.com`, `rmdir.com`, `cd.com`, `pwd.com`, REU images and VICE smoke goldens.
  - `456cd92` per-shell cwd/task snapshots: `taskCwdLo=$0F72`, `taskCwdHi=$176F`; `cd` updates parent shell; `rmdir` refuses any task cwd; `manual.txt` updated.
  - `b3cb678` `dir [path]` with parent filter and `d` directory marker.
  - `f7e0157` VICE suite `tests/vice/directory-commands.py` (passes).
  - `bb24fe3` moved shell `? no screens available` / `? not found` to `shell.msg`; shell code 4183 B / 17 pages / 169 B headroom.
  - `5dd0380` progress notes in this plan.
- Current budgets: kernel **197 B free / 34 pockets**; `fsread.lib` 436 B / 2 pages; `fswrite.lib` 2046 B / 8 pages; `dir.lib` 1105 B / 5 pages; `stdio.lib` remains 1530 B / 6 pages.
- C task baseline totals unchanged: 57,125 B, 3,079 fixups.
- Prolog needs its contiguous 39-page window; shell code must stay 17 pages (4,352 B max). Never grow `fsread`/`string`/`overlay` or shell code pages casually.

### Findings: why remaining work is pending

1. **Shell prompt cwd prefix (`/>`, `/music>`) -- implemented**
   - Shell ZP window now holds history/completion state and prompt scratch; the prompt walks `taskCwdLo/Hi` parents with `kReuDirEntry`, builds into `MSGBUF` (cap 30 chars, `/` fallback), and `shLineOut`/`shRowFix` redraw prefix + line across wraps. `string.lib` saves the entry cursor column in `readStrMode` bits 0-5 so HOME/DEL/mid-line redraw start after the prompt prefix.
   - Shell remains 17 pages (4325 B code, 27 B headroom); do **not** grow to 18 pages (breaks Prolog). Further shell changes need more ZP conversion or moving resident text/code to the REU.

2. **ZP conversion for shell**
   - Shell header currently `.byte 0, 0` for ZP base/len (`shell.asm`). To use scheduler-saved ZP, declare a window (e.g. base `$02`, length enough for chosen fields) and update header; verify scheduler saves/restores shell ZP like C task windows.
   - Safe candidates: history/completion fields `HISTSCAN`, `HISTNEXT`, `HISTCNT`, `HWSLOT`, `HWSBANK`, `HSTART`, `HTMPV`, `HMATCHC`, `HMATCHL` (2), `HDIRI` (2), `POOLCUR`, and possibly `CFG_BUF` (64 bytes) if window fits.
   - **Do not use blind regex conversion**: many routines use `Y` as offset for one instance field while loading/storing another field through `(dataPtr),y`. Convert each routine as a unit, then build/run shell VICE tests and smoke goldens. A previous automated attempt corrupted `shPrev`/`shNext`/completion mixed-field accesses and was reverted.
   - ZP direct labels save 2 bytes per converted `ldy #FIELD; lda/sta (dataPtr),y` pair; ~29 simple access sites identified (potential ~58 B) but mixed-field routines need manual work.

3. **Step 2.3 commands (`attrib`, `del`, `copy`, `rename`) -- implemented**
   - `dir.lib` now has rows 69-72 (`kDirSplit`/`kDirOpenPath`/`kDirCreatePath`/`kDirRenamePath`), with stubs in the `$1783` pocket; `fswrite.lib` stayed 8 pages. Commands resolve paths through `dir.lib`, mutations are cwd/explicit only, `del` refuses directories, `rename` checks cycles/read-only/duplicates, and `copy` creates parent-aware destinations and removes partial entries on failure.
   - `tests/py65/fs_dirs_ops.py` covers the new library entries; `tests/vice/directory-commands.py` covers the command rules end to end. Kernel free space is now 185 B / 34 pockets.

4. **New shell commands/tasks**
   - Every new command must be added to `assets/manual.txt` as well as manifest/docs/tests; keep `tools/check-smoke-golden.py` figures current when REU entries change.
   - Separate VICE directory suite lives at `tests/vice/directory-commands.py`; extend it for every new directory command/path rule.

### Next-session order

1. Read this plan section and `git log --oneline -8`; check `git status`.
2. Continue Step 3; tick checkboxes only after each validation.

### Standard validation commands

```bash
pwsh -NoProfile -File tools/build-tasks.ps1
pwsh -NoProfile -File tools/build-kernel.ps1
pwsh -NoProfile -File tools/build-reu.ps1
pwsh -NoProfile -File tools/verify-map.ps1
.venv/bin/python tools/report-sizes.py --baseline tools/hardening-baseline.json
python3 tools/check-budgets.py
python3 tools/gen-doc-facts.py
pwsh -NoProfile -File tools/verify-all.ps1 -SkipPy65 -SkipVice
.venv/bin/python tests/py65/fs_dirs_lib.py
.venv/bin/python tests/py65/fs_dirs_path.py
.venv/bin/python tests/py65/dir_commands.py
.venv/bin/python tests/vice/directory-commands.py --image reu/REU.bin
.venv/bin/python tests/vice/smoke-quick.py --image reu/REU.bin
```

If VICE tests fail with address-in-use or hang, kill lingering `x64sc -config .../temp/vicetest/vice.ini` processes before rerunning.
