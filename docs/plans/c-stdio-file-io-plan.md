# Standard C stdio file I/O over the REU filesystem -- implementation plan

Status: all phases implemented and validated.
Branch: `c-stdio-file-io-plan`. Roadmap item: [future-improvements.md](../future-improvements.md) §13.

## Goal

Make the cc65 standard C file API work from GordonOS C tasks over the
existing REU filesystem dynamic libraries (`fsread.lib`, `fswrite.lib`, and
optionally `dir.lib`), with explicit, documented deviations where the
fixed-size REU filesystem cannot provide POSIX create/truncate/append
semantics.

The work is task-local C runtime work in this repository only. It does not
change the REU filesystem format, the kernel, the syscall ABI, or the
`cc65GordonOS` compiler/linker/libraries.

## Scope

In scope:

- Read-only streams: `fopen(name, "r")`, `fread`, `fgets`, `fgetc`, `fseek`,
  `ftell`, `rewind`, `fclose` over `fsread.lib`.
- Fixed-size update/create streams with documented deviations from POSIX:
  in-place writes within an existing file's size, and an explicit sized-create
  entry point that maps to `kReuCreate`/`kReuWriteAt` over `fswrite.lib`.
- Standard mutation helpers where they map naturally: `remove`/`rename` over
  `fswrite.lib`; `mkdir`/`rmdir`/`chdir`/`getcwd` over `dir.lib` if path-aware
  streams are enabled.
- Target-hook plumbing, fd/record state, name conversion, error mapping,
  library-mask derivation, tests and documentation.

Out of scope:

- Changes to the REU filesystem format or new file size/truncate/append
  operations. Real POSIX `"w"`/`"w+"`/`"a"` semantics are not implemented.
- Kernel entries, syscalls, `TASK_ABI`, shared library IDs or the dynamic
  library loader.
- `cc65GordonOS` changes. `lib/gos.lib` already carries cc65's `fopen`,
  `fread`, `fwrite`, `fgets`, `fgetc`, `fputc`, `fseek`, `ftell`, `fclose`,
  `remove`, `rename` etc.; the missing target hooks belong in this repository's
  task-local C runtime.
- Putting the adapter in shared `stdio.lib`: a dynamic library cannot call
  another dynamic library.
- `uname`/`strerror`/`stroserr` unless a separate target-error-table decision
  is made; they are not REU filesystem calls.

## Current state (measured / confirmed)

- cc65's file layer calls target hooks:
  - `_open(name, flags, ...)`, `_close(fd)`, `_lseek(fd, offset, whence)`;
  - `_read(fd, buf, count)`, `_write(fd, buf, count)`;
  - `remove`/`rename` call `__sysremove`/`__sysrename`; directory helpers use
    `__syschdir`, `__sysmkdir`, `__sysrmdir`; `uname`/`strerror` have their own
    target tables.
- `src/clib/read.s` and `src/clib/write.s` currently implement `_read` and
  `_write` for fds 0/1/2 as console/keyboard hooks and ignore the fd argument.
  There are no `_open`, `_close` or `_lseek` implementations in `src/clib`.
- `lib/gos.lib` already contains the standard implementation members. With
  hooks supplied by the task-local `clib.lib`, cc65's `fopen`/`fread`/`fwrite`
  chain can resolve without changing `cc65GordonOS`.
- `include/stdio.h` defines `FOPEN_MAX = 8`: fds 0/1/2 are stdin/stdout/stderr
  and at most five task file slots are available through the standard `FILE`
  table. `FILE.f_fd` is a byte.
- The REU FS library contracts are fixed:
  - `fsread.lib` (2 pool pages, lazy): `kReuOpen(name, record)` writes a 5-byte
    record `[size lo, size hi, base lo, base mid, base hi]`;
    `kReuReadAt(record, pos, len, dest, &actual)` reads EOF-clamped.
  - `fswrite.lib` (8 pool pages, lazy): `kReuCreate(name, size)` requires the
    final size up front and zero-fills it; `kReuWriteAt(record, pos, len, src)`
    rejects writes past EOF all-or-nothing; there is no truncate, append or
    resize; delete is a tombstone and reclaims no space.
  - `dir.lib`: path-aware `kDirOpenPath`, `kDirCreatePath`, `kDirRenamePath`,
    `kDirMkdir`, `kDirRmdir`, `kDirGetCwd`, `kDirSetCwd`; path components are
    1-11 characters, combined path limit 31 characters.
  - FS names are screen codes (ASCII input must be converted); `kReuOpen` /
    `kReuCreate` are flat bare-name lookups unless `dir.lib` is used.
  - Lazy library calls clobber `kArg`, `kPtr`, `srcPtr` and scratch ZP.
- C tasks are built by `tools/cc-build.py` with `clib.lib` listed before and
  after `gos.lib`; `referenced_libs()` derives the task `libMask` only from
  task objects and adapters with a recognized prefix (`shim_`, `rt_`, `fp_`
  today). New file-adapter members must be included in that derivation.

## Design decisions

1. **Task-local runtime placement.** All hooks live in `src/clib` archive
   members linked into `clib.lib`; no shared dynamic library is involved.
   Console fds 0/1/2 keep their current behavior.
2. **Per-function optimisation is mandatory.** Every public hook/wrapper is
   its own archive member (one `.export` per assembly module, or `.proc`
   qualified segments under the `gos` target); shared state/helpers live in
   their own module only pulled when a file hook is used. Do not bundle all
   hooks into one object, do not disable segment GC, and verify linker maps
   show only referenced file functions in file-free tasks. Existing
   `gos.lib` per-routine GC stays unchanged.
3. **fd table.** A small task-local table for fds 3..7 (at most five entries)
   holds the 5-byte `gos_file_record`, current 16-bit position, and mode/state
   flags. No kernel fd table or syscall is added. Table storage is task BSS or
   another task-private location only when a file hook is linked.
4. **Names and paths.** C strings are ASCII; convert to screen codes before
   the FS calls (1-11 character component names). Phase 1 supports flat bare
   names through `kReuOpen`. Path support is a later phase using `dir.lib`
   and its 31-character limit; do not emit partial path support.
5. **Read-only first.** Phase 1 implemented `O_RDONLY`; Phase 2 extends the
   same hooks to `O_WRONLY`/`O_RDWR` existing files and the sized-create
   extension. `_lseek` tracks positions in the fd table
   (`SEEK_SET`/`SEEK_CUR`/`SEEK_END`, clamped to the fixed record size), so no
   kernel seek is needed.
6. **Writes deviate from POSIX explicitly.** `"r+"` opens an existing file
   for in-place read/write within its existing size. `"w"`/`"w+"` and `"a"`/
   `"a+"` are not silently emulated by delete/recreate or whole-file buffering.
   The explicit sized extension in `<gosstdio.h>` is:
   `fopen_sized(name, size)` (write-only create), `fopen_sized_rw(name, size)`
   (sized `w+` : zero-filled capacity, read/write; physical size is `size`),
   and `fopen_sized_append(name, size, used)` / `_rw(name, size, used)`
   (fixed-capacity append; `used` is the explicit logical end, 0..size; the
   file is created if absent or opened when its physical size matches; writes
   append at the logical end, reads/`SEEK_END` use it in `_rw`; reopening must
   supply the logical length again). Writes are all-or-nothing `ENOSPC` past
   capacity; no truncate or resize. Replacing a file with a different size
   remains an `fswrite`/host workflow.
7. **Error mapping.** Return the cc65-expected `-1`/short counts and set
   `errno`/`__oserror` consistently for missing files, read-only entries,
   invalid names, disabled FS, directory-as-file, no space and capacity/range
   errors. `_write`/`fwrite` must preserve cc65's count-vs-error contract;
   `_read` must return 0 for EOF and `-1` for error as `fgetc`/`fread` expect.
8. **Library declarations.** File hooks reference the kernel library entries
   through `src/clib/gos.s` aliases; `cc-build.py` must recognize the new
   adapter module names in `referenced_libs()` (prefix list or explicit
   adapter classification) so a task using a file function gets
   `LIB_FSREAD`/`LIB_FSWRITE` (and `LIB_DIR` when path-aware) in its header
   mask automatically. Tasks that link no file hook keep their mask, code and
   pool pages; the one console-input task (`cgets`, which uses `fgets(stdin)`)
   carries the small `_read` fd-dispatch branch: measured +63 code B / +10
   fixups, same mask and pages. Other 28 C tasks are byte-for-byte unchanged.

## Phase 0 -- Inventory and baseline (this plan)

- [x] Inventory cc65's file layer hooks and calling conventions
  (`_fopen`/`_open`, `_fclose`/`_close`, `fseek`/`_lseek`, `fread`/`_write`,
  `fgetc`/`_read`, `remove`/`rename`, directory helpers).
- [x] Confirm the standard implementation lives in `lib/gos.lib` and no
  `cc65GordonOS` change is required for the hooks.
- [x] Record the REU FS fixed-size semantics, record layout, name encoding
  and library pool/lazy costs.
- [x] Identify the task-local runtime and `cc-build.py`/`check-lib-declares.py`
  integration points.
- [x] Capture baseline C task sizes, masks, pool pages and cycle ceilings
  before any source changes (hardening and codegen baselines refreshed for the
  deliberate `cgets` dispatch growth: +63 code B, +10 fixups, same pages/mask;
  the other 28 C tasks are byte-for-byte unchanged).

## Phase 1 -- Read-only flat stdio over `fsread.lib`

- [x] Add the task-local file state module (fd table, helpers, constants) and
  descriptors/hooks as separate functions/members.
- [x] Implement ASCII-to-screen-code filename conversion with the 1-11
  character limit and error result for invalid/long/empty names.
- [x] Implement `_open` for `O_RDONLY`: call `kReuOpen` with a caller-owned
  record, allocate fd 3..7, store record/position/flags; reject unsupported
  flags and directories with mapped errors.
- [x] Implement `_close` to release the fd slot; implement `_lseek` from the
  table (`SEEK_SET`, `SEEK_CUR`, `SEEK_END`, 16-bit clamped).
- [x] Implement `_read` fd dispatch: preserve fds 0/1/2 console behavior;
  for fd >= 3 call `kReuReadAt` and return actual bytes, 0 at EOF, -1 on
  error. Implement `_write` fd dispatch for console preservation (file
  writes are Phase 2, but fd >= 3 should return a clean error).
- [x] Wire the new adapter symbols into `cc-build.py` library-reference
  derivation and verify `LIB_FSREAD` appears only on tasks that pull the file
  hooks; add a non-file regression check (mask, size, pages unchanged).
- [x] Add a C probe/fixture that opens, reads, seeks, reads to EOF and closes
  a file from a built REU image; cover `fread`, `fgets`, `fgetc`, `fseek`,
  `ftell`, `rewind`, `fclose` and missing/invalid-name errors.
- [x] Pair with the per-routine GC check: inspect maps for unused file hooks
  absent and ensure `gos.lib`/`clib.lib` sizes and budgets do not regress.

## Phase 2 -- Fixed-size writes with explicit deviations

- [x] Decide and document the sized-create API name, header location
  (`src/clib/include`), prototype and mode semantics (`fopen_sized` or
  equivalent); keep it a GordonOS extension, not a POSIX change.
  Chosen: `FILE *fopen_sized(const char *name, unsigned size)` in
  `<gosstdio.h>` (write-only, zero-filled fixed size 1..65535, `kReuCreate`
  + resident `kReuFindFile` record + `fdopen`; refuses existing names), plus
  `fopen_sized_rw` (`w+`), `fopen_sized_append` and `fopen_sized_append_rw`
  (fixed-capacity append with an explicit logical length `used`).
- [x] Implement `_open` for existing files with `O_RDWR`/write modes and
  `O_WRONLY` into the fixed-size record; add `kReuWriteAt`-backed `_write`
  for fd >= 3 with all-or-nothing error/short-count mapping and read-only
  handling.
- [x] Implement sized create: create a new file with `kReuCreate(name, size)`,
  obtain its record with resident `kReuFindFile` (so a write-only task needs
  no `LIB_FSREAD`), zero-filled size, position 0; reject zero size, duplicates,
  no space, directory full, long names using mapped errors.
- [x] Keep standard `"w"`/`"w+"`/`"a"` explicitly unsupported (documented
  `EINVAL`); never delete/recreate or buffer whole files as a hidden fallback.
  `"r+"` supports in-place read/write within an existing size.
- [x] Implement `_lseek` bounds for write records, capacity checks
  (all-or-nothing `ENOSPC`), clear/close behavior; no truncate/resize.
- [x] Add write tests: in-place update, create-new/sized capacity, write past
  capacity error, read-only entry refusal, duplicate/missing/no-space errors,
  re-read written bytes and `LIB_FSWRITE` mask derivation
  (`tests/py65/c_stdio_write_probe.c` / `c_stdio_write.py`).
- [x] Extended the sized extension with `fopen_sized_rw` (sized `w+`) and
  `fopen_sized_append`/`fopen_sized_append_rw` (fixed-capacity append with an
  explicit logical length `used`); reads/SEEK_END use the logical end for
  append files, append writes always go to the logical end and advance it,
  and `fopen_sized_append` opens an existing file only when its physical size
  matches `size`.
- [x] Verify per-function granularity and task/pool budgets for file-using vs
  file-free C tasks; no existing task may grow a library mask or page
  footprint. (`fopen_sized`/`fopen_sized_append` + `fwrite` write-only task
  derives only `LIB_FSWRITE`; `fopen_sized_rw`/`fopen_sized_append_rw` and
  `"r+"` + read derive both; write-free read-only task stays `LIB_FSREAD`
  only; the 29 existing tasks keep their Phase 1 sizes/masks.)

## Phase 3 -- Mutations, directories and paths -- DONE

- [x] Map `remove`/`rename` to `fswrite.lib` (`kReuDelete`/`kReuRename`) for
  flat names; map path forms through `dir.lib` (`kDirRenamePath`, `kDirSplit`/
  `kDirRmdir` for directories) when path support is enabled. `remove` deletes a
  file by leaf basename or an empty directory; `rename` switches to dir.lib
  whenever either name contains `/`.
- [x] Map `mkdir`/`rmdir`/`chdir`/`getcwd` to `dir.lib`; paths are ASCII
  converted by the dir shims (components 1-11, total 31 characters), `getcwd`
  walks parent slots with `kReuDirEntry`, root is `/`, and per-task cwd comes
  from `kDirSetCwd`/`kDirGetCwd`.
- [x] Add `LIB_FSWRITE` and `LIB_DIR` mask derivation and lazy-load/budget
  verification; document that these libraries load on first call
  (`c_stdio_path.py` checks SCREEN|STDIO|FSREAD|FSWRITE|DIR for the full probe;
  path read-only/write-only variants pull only their own libraries).
- [x] Add tests for rename/delete/read-only/directory collisions and path
  errors (`tests/py65/c_stdio_path_probe.c` / `c_stdio_path.py`); leave
  `uname`/`strerror` unsupported.
- [x] Path-aware file streams added as separate `<gosstdio.h>` extensions
  (`fopen_path`, `open_path`, `fopen_sized_path`, `fopen_sized_rw_path`,
  `fopen_sized_append_path`, `fopen_sized_append_rw_path`) so flat tasks keep
  their lean masks and routines.

## Phase 4 -- Documentation, ABI/API notes and validation -- DONE

- [x] Document the hooks, the sized-create/append/path extensions, deviation
  table vs POSIX (`r`, `r+`, `w`, `w+`, `a`, `a+`), error mapping, naming
  rules, fd limits and library declarations in `docs/c.md`, `docs/c-reference.md`
  and the relevant docs.
- [x] Record the per-function/dead-stripping check in the C optimisation
  documentation (`docs/cc65-optimizations.md`: separate archive members for
  flat/path/write/read hooks and sized wrappers; masks stay least-privilege).
- [x] Run full validation: `verify-all.ps1 -SkipVice`, C/py65 tests, VICE
  quick smoke, cycle ceilings, size/pool budget ratchet, task header checks,
  `check-lib-declares.py`, `gen-doc-facts.py -Check`, `gen-file-tree.py
  -Check`, links/ASCII/version gates; rebuild both REU images.
- [x] Confirm no `cc65GordonOS` diff is required (all hooks/extensions live in
  `gordon-os/src/clib`).

## Open questions / decisions for implementation

1. Chosen: `fopen_sized(name, size)` in `<gosstdio.h>`; write-only fixed-size
   creation, no POSIX mode string. (Revisit if a mode argument is needed.)
2. Whether Phase 1 should support only flat bare names or go straight to
   `dir.lib` paths (recommend flat first to keep `LIB_DIR` out of read-only
   tasks).
3. Whether any existing C runtime task or test uses `write()`/`read()` such
   that extending `_read`/`_write` pulls `LIB_FSREAD` into a task that should
   stay file-free; split helper linkage if so.
4. Error-code table mapping GordonOS FS codes to `errno` values and what
   `__oserror` should carry.
5. Whether to expose an explicit `fflush`/close behavior with no buffering
   (direct writes) or add buffering later based on measurements.

## Verification checklist

- [x] C tasks using only `printf`/`puts`/`sprintf` (and the other 27 tasks)
  are byte-for-byte unchanged in code size, `libMask`, fixups and pool pages;
  `cgets` has the measured `_read` dispatch branch, same mask/pages.
- [x] Read-only file C task declares only `LIB_FSREAD` and loads its 2 pages
  lazily on first call; a write task declares `LIB_FSWRITE` (8 pages) and a
  path task declares `LIB_DIR`; `check-lib-declares.py` and header masks agree
  (the read-only probe has `SCREEN|STDIO|FSREAD`; the write probe has
  `SCREEN|STDIO|FSREAD|FSWRITE`; a write-only `fopen_sized` task has
  `SCREEN|STDIO|FSWRITE` only).
- [x] `fopen("r")`/`fread`/`fgets`/`fgetc`/`fseek`/`ftell`/`rewind`/`fclose`
  work through the fsread traps; EOF and error returns follow cc65 contracts
  (`tests/py65/c_stdio.py`).
- [x] `fopen("r+")` and sized-create writes work in place/within capacity;
  past-capacity, read-only, missing, duplicate, long-name, no-space and
  directory-as-file cases return documented errors; POSIX `"w"`/`"a"` are
  explicitly rejected (`EINVAL`).
- [x] Per-routine `.proc`/archive member splitting, linker GC and maps confirm
  unused hooks/libraries are not linked (hello/cgets have no file hook or FS
  library; the read probe has no write hook; a write-only sized task has no
  read hook); budgets are re-baselined only for the deliberate cgets dispatch
  growth.
- [ ] Full validation and docs gates pass; no `cc65GordonOS` change is needed.
