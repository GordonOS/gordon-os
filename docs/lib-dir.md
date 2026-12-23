# dir.lib — directory and path helpers (lib 15)

`dir.lib` is a lazy shared library (id 15) providing explicit path
resolution, directory creation/removal and global current-directory helpers.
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
names are 1–11 characters; `.` and `..` are reserved.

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
- **Notes:** persists the slot in header bytes `+24/+25`.

## Commands using dir.lib

- `mkdir <path>` calls `kDirMkdir`.
- `rmdir <path>` calls `kDirRmdir`.
- `cd <path>` calls `kDirSetCwd`.
- `pwd` calls `kDirGetCwd`, walks each directory's parent slot with
  `kReuDirEntry` and prints the path from `/`.

The shell's own command dispatch and runbatch lookup use the resident flat
kReuFindFile scan, so globally unique bare names in folders remain runnable
from any current directory. Shell completion ignores directory entries.

## v1 limits

- Component names are 1-11 characters; the combined path buffer limit is the
  38-byte `cmdArgsBuf` (v1 target single-path maximum 31 characters).
- Basenames are globally unique across the tree until a path-aware resident
  resolver replaces the flat lookup.
- Root is slot 0 and cannot be removed or used as a mkdir target.
