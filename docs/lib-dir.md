# dir.lib — directory and path helpers (lib 15)

`dir.lib` is a lazy shared library (id 15) providing explicit path
resolution, directory creation/removal, file-path splitting, parent-aware
open/create/rename and per-task current-directory helpers.
It reads and writes directory pages through the resident `kReuDirPageDma`
entry and never calls another library. Commands that use it hold its pages
only while they run.

The current directory is a per-task 16-bit directory slot (`0` = root),
stored in the kernel's `taskCwdLo`/`taskCwdHi` arrays. Each shell has its own
cwd; a newly spawned task inherits a snapshot of its parent's cwd at launch so
changing directory in a shell never retargets a running task. `cd` updates the
calling shell's parent slot, and `rmdir` refuses a directory referenced as any
task's cwd.
Paths are screen-coded, `/`-separated and NUL-terminated; relative paths
start at the current directory and a leading `/` starts at root. Component
names are 1–11 characters. A `.` component stays in the current directory and
`..` steps to the parent directory (root stays root); they are not stored as
entries. The `dir` command shows virtual `.` and `..` rows when listing a
non-root directory.

Error results return `C = 1` with a code in `kArg+6`:

| Code | Meaning |
|---|---|
| 0 | bad path or name |
| 1 | parent/entry not found |
| 2 | directory already exists |
| 3 | directory not empty |
| 4 | directory in use (current directory) |
| 5 | directory full |
| 6 | filesystem disabled |
| 7 | read-only entry (rename) |
| 8 | is a directory (not a file) |
| 9 | no space |
| 10 | move into itself or a descendant |

## `kDirResolve` — resolve a directory path

- **Input:** `kArg`/`kArg+1` = screen-coded path pointer.
- **Output:** `C = 0`, `kArg+2`/`kArg+3` = directory slot (`0` = root);
  `C = 1` with an error code.
- **Notes:** relative paths start at the stored current directory; a leading
  `/` starts at root. Every component must be a live directory.

## `kDirMkdir` — create a directory

- **Input:** `kArg`/`kArg+1` = screen-coded path pointer.
- **Output:** `C = 0`, `kArg+2`/`kArg+3` = new directory slot; `C = 1` error.
- **Notes:** the parent path must exist. The leaf name must be globally unique
  among live entries (v1 unique-basename rule). Only the parent directory is
  written; no data area is allocated.

## `kDirRmdir` — remove an empty directory

- **Input:** `kArg`/`kArg+1` = path to a directory.
- **Output:** `C = 0` removed; `C = 1` error.
- **Notes:** root, the current directory and non-empty directories are
  refused. The entry becomes a tombstone (deleted bit set, name blanked).

## `kDirGetCwd` — read the current directory

- **Input:** none.
- **Output:** `C = 0`, `kArg+2`/`kArg+3` = current directory slot.

## `kDirSetCwd` — change the current directory

- **Input:** `kArg`/`kArg+1` = path to a live directory.
- **Output:** `C = 0`, `kArg+2`/`kArg+3` = new current directory slot;
  `C = 1` error.
- **Notes:** stores the slot in the calling task's `taskCwdLo/Hi` entry.


## `kDirSplit` — split a file path

- **Input:** `kArg`/`kArg+1` = writable screen-coded path token (max 31
  characters).
- **Output:** `C = 0`, `kArg+2`/`kArg+3` = parent directory slot, `kArg+4`/
  `kArg+5` = pointer to the leaf component inside the token; `C = 1` error.
- **Notes:** parent components must be live directories without wildcards;
  the leaf may contain `*`/`?`. The last `/` is temporarily replaced by NUL
  while the parent prefix is resolved and restored before returning.

## `kDirOpenPath` — resolve a read/source path

- **Input:** `kArg`/`kArg+1` = path pointer, `kPtr`/`kPtr+1` = 5-byte record
  buffer.
- **Output:** `C = 0`, record `[size lo, size hi, base lo, base mid, base hi]`;
  `C = 1` with error code (`8` if the name is a directory).
- **Notes:** an explicit path must name a live file under its resolved parent.
  A bare name checks the cwd child first, then searches the directories listed
  in root `path.cfg` in order (missing/invalid entries ignored), then falls
  back to the resident flat lookup for globally unique basenames.

## `kDirCreatePath` — create a file entry at a destination path

- **Input:** `kArg`/`kArg+1` = path pointer, `kArg+2`/`kArg+3` = size (16-bit),
  `kPtr`/`kPtr+1` = 5-byte record buffer.
- **Output:** `C = 0`, record `[size lo, size hi, base lo, base mid, base hi]`;
  `C = 1` with error code (`2` exists, `5` directory full, `9` no space).
- **Notes:** parent must exist; destination is cwd-relative or rooted (no PATH
  search); duplicate basenames are refused globally. Space is reserved from
  `nextFreeOffset`, and the entry's `parent` and reserved bytes are written
  explicitly; the data region is left for the caller to fill.

## `kDirRenamePath` — rename or move an entry

- **Input:** `kArg`/`kArg+1` = old path, `kArg+2`/`kArg+3` = new path.
- **Output:** `C = 0`; `C = 1` with error code (`7` read-only, `10` move into
  itself/descendant).
- **Notes:** both paths are cwd-relative or rooted (no PATH search, no
  wildcards). Duplicate basenames are checked globally excluding the moved
  entry. A directory cannot move into itself or any descendant. The entry
  keeps its slot; its name and parent bytes are rewritten.

## Commands using dir.lib

- `mkdir <path>` calls `kDirMkdir`.
- `rmdir <path>` calls `kDirRmdir`.
- `cd <path>` calls `kDirSetCwd`.
- `pwd` calls `kDirGetCwd`, walks each directory's parent slot with
  `kReuDirEntry` and prints the path from `/`.
- `attrib` and `del` call `kDirSplit` to resolve their path/pattern, then
  scan only children of the resolved parent.
- `copy` calls `kDirOpenPath` for the source and `kDirCreatePath` for the
  destination; `rename` calls `kDirRenamePath`.
- `setpath` uses `kDirResolve` and `kReuDirEntry` parent links to canonicalize
  entries while editing root `path.cfg`.

The shell's own command dispatch and runbatch lookup use the resident flat
kReuFindFile scan, so globally unique bare names in folders remain runnable
from any current directory. Shell completion ignores directory entries.

## Lookup by consumer

- **Path-aware commands** (`dir`, `del`, `attrib`, `copy`, `rename`, `mkdir`,
  `rmdir`, `cd`, `pwd`, `setpath`, `type`, `more`, `hex`, `grep`, `wc`, `sum`,
  `manual`) resolve explicit paths and cwd-relative names. Read/source lookups
  (`kDirOpenPath`) check the cwd, then root `path.cfg` in order, then the flat
  unique basename; mutations never search `path.cfg`.
- **Task and resource loaders and applications** (`run`, `runbatch`, command
  dispatch, `edit`, `basic`, `prolog`, `musedit`, games, `setfont`, `banner`,
  libraries) use the resident flat `kReuFindFile`/`kReuOpen` lookup: the first
  live non-directory entry matching the bare name in directory slot order.
  They do not consult the cwd or `path.cfg`, and take bare names, not paths.
- **Unique basenames in v1.** `kReuCreate`/`kReuSave`, `dir.lib` path creation
  and rename, `build-reu.ps1` and the host tools refuse a duplicate basename
  anywhere in the image, so normal images have exactly one match for a bare
  name. If a hand-built or legacy image somehow contains two entries with the
  same basename, the flat lookup returns the first live match in directory slot
  order — not the first in `path.cfg`. `kDirOpenPath` still tries the cwd and
  `path.cfg` directories before that flat fallback.
- **Saving an open document.** `fswrite.lib` create/save calls take only a
  name and create at the root (parent 0); `kReuRename` changes the name of an
  existing entry and preserves its parent. Saving apps that create a temporary
  or a new document (`edit`, `musedit`, `grpaint`, Prolog output/`save`, the
  games' hi-score files) patch the new entry's parent to the calling task's
  cwd (`taskCwdLo/Hi`, inherited from the shell when the task started). So an
  in-place save (new file size not larger than the old) stays in the file's
  folder, and a grow-save or write-as lands in the **task cwd** — `cd` to the
  file's folder before running the app to keep it there; launched from root it
  lands at the root. BASIC instead patches saved `.bas` entries to `/basic`.
  Hidden program work files stay at the root regardless. See
  [edit.md](edit.md) and the individual app guides.

## v1 limits

- Component names are 1-11 characters; the combined path buffer limit is the
  38-byte `cmdArgsBuf` (v1 target single-path maximum 31 characters).
- Root `path.cfg` is padded to 128 bytes with spaces; entries beyond 128 bytes
  are rejected by `setpath` (`? path full`).
- Basenames are globally unique across the tree until a path-aware resident
  resolver replaces the flat lookup.
- Root is slot 0 and cannot be removed or used as a mkdir target.
