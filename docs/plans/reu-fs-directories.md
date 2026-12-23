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

Because a central resolver must serve both resident `kReuFindFile` callers and
library-based `kReuOpen`/write callers, path/search resolution should be a
single shared mechanism; per-task path parsing would be the wrong layer.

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
   directory commands. This adds no resident kernel bytes. If strict PATH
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
| `+0` | flags: bit 7 deleted, bit 6 read-only, bit 5 hidden, bit 4 `DIR`, bit 3 `PATH` (directory is on the search path) |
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
- `REU_FS_F_PATH` on a directory entry means "search here for bare names";
  only valid on directories, ignored/rejected on files. Root itself is always
  checked first via the current directory.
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
  2. each directory entry carrying `REU_FS_F_PATH`, in directory-slot order
     (for example `/gordonos`, `/music`, `/pics`, `/fonts`, `/anim`, `/prolog`,
     `/basic`, `/docs`).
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
  read-only/hidden/PATH flags to files and directories.
- `mkdir <path>` creates one directory under an existing parent; `rmdir <path>`
  removes only an empty directory. `cd` and `pwd` use the same explicit path
  syntax.

### 4.3 Current directory and path state

- Current directory: a global directory slot (2 bytes, `0 = root`) is the
  simplest fit because existing tasks have no cwd field and most paths are
  resolved by a resident/shared helper; all tasks spawned by a shell inherit
  the global cwd. If independent per-shell cwd is required later, move it to
  per-task state with an explicit shell/task API.
- Search path: marked by `REU_FS_F_PATH` on root directories; no separate
  config parser is needed in the resolver. Example layout:
  - `/gordonos/` — tasks `.com`/`.tsk`, `.lib`, overlays, system messages
    (`shell.msg`, `basic.msg`, fonts map), marked PATH.
  - `/music/` — `.mus`/`.str`, PATH.
  - `/pics/` — `.pic`, PATH.
  - `/fonts/` — `.fnt` and map, PATH.
  - `/anim/` — `.anm`/`.inf`, PATH.
  - `/prolog/`, `/basic/`, `/docs/` — samples/manual, PATH.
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
- **Resolver placement is Phase 1's main gate.** Options:
  1. Put path/current-dir/search-path resolution in resident kernel
     `kReuFindFile` (and helpers) so every direct caller and library gets it
     automatically. Best reach, but 273 B fragmented free code is tight; may
     require relocating kernel code and an explicit budget/ABI decision.
  2. Put it in `fsread.lib`/`fswrite.lib` shared source: impossible for direct
     `kReuFindFile` callers without rewriting them, and `fsread.lib` growth
     breaks Prolog's exact 39-page window.
  3. New id-15 path library used by tasks: requires every task/resource
     lookup to call it and does not cover libraries that cannot call libraries
     unless their callers resolve first; less transparent than a resident
     resolver.
  Measure a resident resolver first; if it cannot fit, the plan must explicitly
  allocate/relocate kernel bytes and re-baseline rather than silently grow a
  library.

## 5. Consumer matrix

Because resolution is central, most existing tasks need **no path parsing**;
they only need their bare-name lookups to go through the shared resolver.

| Consumer | Required change |
|---|---|
| Shell dispatch/`run`/`runbatch`/completion | Use path search for `.com`/`.tsk`/`.bat`; path-aware completion; display cwd/path |
| Kernel loader/`kDynLoad`/overlay/library loaders | Resolve bare `.tsk`, `.lib`, `.ovl` and system message lookups through path; preserve task directory/companion lookup rules |
| `dir`, `attrib`, `del`, `copy`, `rename` | Accept explicit paths and cwd-relative operands; directory rows/type; duplicate per parent; source read lookup may use PATH; mutations never search PATH; optional directory move/copy rules |
| `mkdir`, `rmdir` (new) | Directory create/remove commands; manifest, REU, pool budget, tests |
| `type`, `more`, `manual`, `hex`, `grep`, `wc`, `sum` | Existing bare names keep working via resolver; path operands optional if shell/file commands need them |
| `compact`, `format`, `fsinfo`, `fstest` | Preserve/validate directory entries, parent fields, PATH flags, DIR tombstones; count directories; update goldens |
| `edit`, `basic`, `prolog`, `musedit` | Keep bare-name arguments; use shared resolver for open/save; settle internal work-file location rule; update hidden companion placement if moved |
| `grview`, `granim`, `grpaint`, `sidplay`, games, `pan`, `ticker` | Keep bare names and suffix appending (`hires`→`hires.pic`, `commodo`→`commodo.mus`); resolver finds `/pics`, `/music`, etc.; only path-aware argument commands need changes |
| `sprite.lib`, `gfx.lib`, `overlay.lib`, `sid.lib`, `banner`, `setfont`, `musedit` resources | Bare resource names resolved through PATH; task-adjacent overlay files resolved from task's directory/PATH |
| `tools/build-reu.ps1` | Seed path names/directories, set DIR/PATH flags, auto-create parent dirs, validate 11-char components and path length |
| `tools/reufs.py`, `reufs-gui.py` | Parent/is_dir/PATH model, path resolution, mkdir/rmdir, path-aware ls/get/put/rm/import/export, recursive host-tree import/export, selftests |
| `tools/check-reu-fs.ps1`, `check-reu-current.ps1` | Validate version, parent graph/cycles, DIR/PATH flags, reserved bytes, path extraction |
| Tests | Format/image tests, path/search/cwd tests, command/app regression, host tool selftests, VICE goldens |

## 6. Phased implementation plan

### Phase 0 - Format contract and host tooling

- [ ] Finalize format v2: version byte, `REU_FS_F_DIR`, `REU_FS_F_PATH`,
  parent bytes `+22..+23`, reserved bytes, root rules, path grammar and
  single-path limit in `src/kernel/kernel-shared.inc` and docs.
- [ ] Update `tools/reufs.py`: `Entry.parent`, `is_dir`, `is_path`, version
  handling, path resolution, mkdir/rmdir, path-aware ls/get/put/rm/export/
  import; legacy flat image acceptance and selftests.
- [ ] Update `tools/build-reu.ps1` seeding for path names, automatic parent
  directories and DIR/PATH flags; update `check-reu-fs.ps1` and
  `check-reu-current.ps1` validators and extract by path.
- [ ] Keep all existing root-flat names working; add a test image with nested
  directories and PATH flags; update golden image/tests.
- [ ] Acceptance: legacy image still reads/writes as root; host tools create/
  list/delete nested paths atomically; malformed parent graphs rejected.

### Phase 1 - Central resolver, cwd and search path placement gate

- [ ] Prototype the shared resolver (bare-name search: cwd then PATH-flagged
  directories; explicit paths optional) and measure resident kernel size,
  libraries and Prolog's 39-page window.
- [ ] Choose and document placement (preferred resident kernel resolver if it
  fits after measured relocation; otherwise explicit kernel/ABI plan; never
  silently grow `fsread.lib` into Prolog's window).
- [ ] Add global cwd state and `cd`/`pwd`; define lookup rules for read/open/
  execute/create/delete/rename and task companion files.
- [ ] Update `kReuFindFile`/`kReuDirEntry`/`fsread`/`fswrite` internals to
  handle parent links and directory entries while preserving flat callers;
  add directory creation/removal/list helpers (new id-15 library only if the
  decision requires it).
- [ ] Acceptance: path/resolver unit tests cover cwd, PATH precedence, duplicate
  names in different directories, missing dirs, reserved characters, read-only/
  hidden dirs, legacy images; budget and Prolog gates pass.

### Phase 2 - Shell and directory-aware commands

- [ ] Shell command dispatch/`run`/`runbatch`/completion use PATH; `cd`/`pwd`
  work; shell displays/uses current directory; `shell.cfg` alias config remains
  root-based on PATH.
- [ ] Add `mkdir.com`/`rmdir.com`; update `dir`, `attrib`, `del`, `copy`,
  `rename`, `type`, `more`, `hex`, `grep`, `wc`, `sum`, `compact`, `format`,
  `fsinfo`, `fstest` for directories, path operands and `DIR`/`PATH` flags,
  including cross-directory copy/rename and the no-PATH-search mutation rule.
- [ ] Update `compact`/`dir`/`fsinfo` counts, output and smoke goldens.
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
  cycles, invalid DIR/PATH flags and reserved bytes.
- [ ] Documentation describes final format, path/search rules and limits; no
  historical narration in code comments or docs.

## 8. Open decisions before coding

1. Keep signature `$A5` with version byte at slot 0 (recommended for smooth
   existing-image compatibility) or bump to `$A6` with an explicit host
   migration command?
2. Resolver placement after measurement: resident kernel path walker with
   relocation vs a kernel/ABI project vs a new id-15 path library with task
   integration.
3. Global current directory vs per-shell/per-task cwd; exact `cd`/`pwd`
   commands and persistence across reboot.
4. Whether PATH membership is a directory flag (`REU_FS_F_PATH`, recommended)
   or a root path configuration file.
5. Internal hidden work-file location rule (cwd vs pinned system directory).
6. Exact single-path maximum (proposed 31 chars) and whether two-path commands
   reject over the existing 38-byte `cmdArgsBuf`.
7. Whether directory-management commands accept explicit paths in v1 while all
   existing apps remain bare-name only; `run`/`runbatch` path support is
   optional once PATH search works.
