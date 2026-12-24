# `fsread.lib` + `fswrite.lib` — Library Reference

The REU filesystem is **two libraries**: the read half and the write half.
They are split because a task that only reads (the shell, `dir`, `type`,
`banner`, `grview`, `granim`) should not hold 8 pages of write code while it
runs — the shell's idle filesystem footprint is 2 pages, not 10.

| | `fsread.lib` | `fswrite.lib` |
|---|---|---|
| Lib ID | 9 | 1 |
| Entries | 3 (`open`, `readAt`, `dirEntry`) | 6 (`format`, `save`, `delete`, `rename`, `create`, `writeAt`) |
| Load policy | **lazy** | **lazy** |
| Call indices | 40–42 | 3–8 |
| Code | 413 B (2 pool pages) | 2,005 B (8 pool pages) |
| Source | `src/libs/fsread.asm` | `src/libs/fswrite.asm` |

| Kernel entry points | Library |
|---|---|
| `kReuOpen`, `kReuReadAt`, `kReuDirEntry` | `fsread.lib` |
| `kReuFormat`, `kReuSave`, `kReuDelete`, `kReuRename`, `kReuCreate`, `kReuWriteAt` | `fswrite.lib` |

Only `kReuFindFile`, `kReuLoad`, `kReuDirPageDma`, `kReuCmpName`, `kReuFillReu`
and `kReuFromC64` remain in the kernel, and they are resident: a task that
calls only those (e.g. `sidplay` streaming a tune) needs no filesystem library
at all.

**Declare what you call.** A task that only reads declares `LIB_FSREAD`; one
that only writes declares `LIB_FSWRITE`; one that does both declares both.
`tools/check-lib-declares.py` maps every call site to its library and fails the
task build when a `libMask` does not cover it.

| Task | Declares |
|---|---|
| shell, `banner`, `dir`, `type`, `granim`, `grview`, `pan`, `ticker` | `fsread.lib` |
| `format`, `rename`, `gortris`, `grknoid`, `prolog` (it reads through the resident `kReuFindFile` and `kReuDmaRange`) | `fswrite.lib` |
| `basic`, `copy`, `del`, `edit`, `fstest`, `grpaint`, `musedit` | both |

## Calling

Call the kernel entry points from any task. Each is a lazy entry (`jsr
libLazy`): on the cold path it saves your registers + `kArg` block + `kPtr` +
`dataPtr` + `srcPtr`, loads the half the entry belongs to, restores them, then
returns through the now-patched jump entry.

- If the lib **cannot be loaded**, the command ends: `could not load
  <name>.lib` is printed and the task leaves through `libFailExit` (see
  [dynamic-libraries.md](dynamic-libraries.md) — *What happens when a lazy
  load fails*).
- **Scratch ZP caveat:** a lazy load clobbers `srcPtr`, `taskNamePtr` and
  `spawnPtr` -- and so do the routines themselves, which walk file names and
  records with `srcPtr`. Don't hold a value in them across these calls: address
  what you need through `kPtr`, or re-derive it afterwards.
- Every entry checks the FS signature; if the FS is disabled/unformatted,
  the call fails (`C = 1`) without touching the image.
- Neither half calls any library entry, the other half included: a library
  cannot declare a library, so the callee would load with no owner.
  `fswrite.lib`'s `rename` measures names with its own `fsxStrlen` rather than
  `string.lib`'s `kStrlen`. A read-only task therefore holds exactly 2 pages.

## Shared conventions

- **Filenames** are null-terminated **screen codes** (what keyboard input
  produces), 1–11 characters, passed as a 16-bit pointer.
- Error results return **C = 1** with a code in `kArg+6` where noted.
- `format`/`save`/`delete`/`rename` all run with interrupts disabled around
  the REU directory DMA (`sei` … `cli`) and return with IRQs enabled.

## Entries

### `kReuFormat` — format the filesystem

- **Input:** none.
- **Output:** C = 0 (always on success). A fresh, empty FS: directory
  zeroed, slot-0 signature + capacity + free offset written,
  `reuFsEnabled` set.
- **Clobbers:** A and `kArg`+0…+4 (used for the fill params); X is
  preserved (`kReuFillReu` keeps X).
- **Notes:** unfiles everything — only the 16 KB directory is zero-filled;
  the data region is left untouched, so **file contents survive a `format`**
  (it is not a secure erase). The shell's `format` command wraps this.

### `kReuSave` — save a C64 memory block

- **Input:**
  - `kArg`/`kArg+1` = filename pointer (screen codes, NUL-terminated,
    1–11 chars)
  - `kArg+2`/`kArg+3` = end address (**exclusive**)
  - `kPtr`/`kPtr+1` = start address
- **Output:** C = 0 saved. C = 1 error, code in `kArg+6`:

  | Code | Meaning |
  |---|---|
  | 0 | duplicate name already exists |
  | 1 | no space left in FS |
  | 2 | directory full |
  | 3 | name too long (>11 chars) |
  | 4 | empty name |
  | (unset) | bad size (end ≤ start) or FS disabled |

- **Clobbers:** A, X, Y, `kPtr`, `srcPtr`; `kArg`+0…+6 used (the error
  code lands in `kArg+6`). The directory scan detects a duplicate name
  explicitly (error 0) and at the same time latches the first free slot.
- **Notes:** the block is copied to the REU via DMA; sizes are byte-exact.
  Saving over an existing name never overwrites it — a read-only one included —
  because the duplicate test (code 0) is the same for every live entry,
  including directory entries and files nested in directories (v1 requires
  globally unique basenames). The overwrite a task does by hand is a
  `kReuDelete` then a save, and the delete is where the read-only bit refuses.
  Saving or creating never treats a directory slot as a free slot.

```asm
lda #<filename          // "myfile" in screen codes
sta kArg
lda #>filename
sta kArg+1
lda #<$c000             // save $0400-$c000
sta kArg+2
lda #>$c000
sta kArg+3
lda #<$0400
sta kPtr
lda #>$0400
sta kPtr+1
jsr kReuSave
bcs saveFailed          // kArg+6 = reason
```

### `kReuDelete` — delete a file

- **Input:** `kArg`/`kArg+1` = filename pointer (screen codes).
- **Output:** C = 0 deleted (entry flagged + name cleared). C = 1 error,
  code in `kArg+6`:

  | Code | Meaning |
  |---|---|
  | 0 | not found |
  | 6 | FS disabled |
  | 8 | read-only (the entry is untouched) |

- **Clobbers:** A, X, Y, `kArg`+0…+6 (scratch); `reuFsName`/`reuFsFlags`
  (kernel FS state, safe to ignore).
- **Notes:** deletion is a **tombstone** — bit 7 of the flags byte is set,
  the 16-byte name field is blanked, and the data offset + size are left
  intact. **Nothing is reclaimed.** The file's bytes stay allocated
  (`nextFreeOffset` never decreases) and the directory slot never becomes
  reusable, because the allocator's free-slot test is `size == 0` while a
  tombstone keeps its nonzero size. Only the *name* is freed (tombstones are
  skipped by the duplicate check), so `del x` → `save x` works but consumes
  a fresh slot and fresh data. **Only `kReuFormat` recovers the space**, and
  after 511 delete cycles the directory reports "dir full" even with an
  empty data area. Nothing is erased: contents remain readable through any
  file record obtained before the delete.
- **Read-only:** an entry whose flags byte has **bit 6** set is refused with
  code 8 and left exactly as it was. That is how a file an image was built
  with (the binaries, the fonts, the letter art, `basic.msg`/`msgs`/`shell.msg`)
  is protected from an accidental `del`; the shell's `attrib` command sets and
  clears the bit (see [quick-start.md](quick-start.md)).

### `kReuRename` — rename a file

- **Input:**
  - `kArg`/`kArg+1` = old name pointer (screen codes)
  - `kArg+2`/`kArg+3` = new name pointer (screen codes, 1–11 chars)
- **Output:** C = 0 renamed. C = 1 error, code in `kArg+6`:

  | Code | Meaning |
  |---|---|
  | 0 | old name not found |
  | 1 | new name already exists |
  | 2 | bad name (empty or >11 chars) |
  | 8 | old name is read-only (the entry is untouched) |

- **Clobbers:** A, X, Y, `kPtr`, `srcPtr`, `kArg`+0…+6; `reuFsName`,
  `reuFsFlags`, `reuFsFile`, `reuFsLen` (kernel FS state).
- **Notes:** renaming a file to the same name is a no-op that returns
  C = 0. A read-only entry is refused (code 8) so that a rename cannot take a
  system file out from under its task.

### `kReuDirEntry` — read a single directory entry

- **Input:**
  - A = entry index lo, X = entry index hi (0/1) → index 0–511
  - `kPtr`/`kPtr+1` = C64 buffer for the name (12 bytes: 11 chars + NUL)
- **Output:** C = 0 success — buffer filled, `kArg`/`kArg+1` = size,
  `kArg+2` = flags, `kArg+3`/`kArg+4`/`kArg+5` = data offset lo/mid/hi
  (24-bit, file entries; zero for directories), `kArg+6`/`kArg+7` = parent
  directory slot (`0` = root). C = 1 entry ≥ 512, empty slot, or FS
  disabled. Directory entries are returned too: `kArg+2` has
  `REU_FS_F_DIR` (`$10`) set, size and offset are zero, and the entry is not
  empty. A live entry's flags byte holds **`$40` = read-only**,
  **`$20` = hidden** and **`$10` = directory** (bit 7 is the tombstone, and a
  tombstone is never returned). Hidden is for listings only: `dir` and BASIC's `DIR` leave such an
  entry out, and every other call treats it like any file. The programs' work
  files carry it (`basicwrk`, musedit's `.wrk`/`.wrs`, `prolog.db`, `prolog.out`, and
  `edit`'s `ed<slot>` files -- `i`, `0`-`3`, `c`, `u`, `r`, deleted when it exits):
  each program marks its own after `kReuFindFile` gives the entry's page and index
  (see the programmer's guide, *A fixed-size working file*). These hidden work
  files stay at the filesystem root (`parent` 0) whatever the cwd.
- **Clobbers:** A, X, Y, `kArg`+2…+7.
- **Notes:** entry 0 is the allocator info slot — it returns the
  allocator's `nextFreeOffset` (24-bit) in `kArg+3`/`+4`/`+5` and writes
  `"(free)"` into the name buffer. Callers compute free space as
  `capacity − nextFreeOffset` (3-byte `reuFsCapacity` − `kArg+3/4/5`).
  Iterate entries 1… until C = 1 to list the directory.

## In-place file I/O (fixed-size data files)

Four entries for create/open/read/write of **fixed-size** data files. A
file's size is set at creation and never changes (no append/resize/truncate;
max 65535 bytes). `kReuOpen` resolves the name once and writes a 5-byte
**file record** into caller-owned memory:
`[size lo, size hi, base lo, base mid, base hi]` (16-bit size + 24-bit base).
`kReuReadAt`/`kReuWriteAt` take a pointer to that record, so the directory
is scanned **only at open** — reads/writes do no directory DMA.

### `kReuCreate` — create + zero a fixed-size file

- **Input:**
  - `kArg`/`kArg+1` = filename pointer (screen codes, 1–11 chars)
  - `kArg+2`/`kArg+3` = size (16-bit, > 0)
- **Output:** C = 0 created (zeroed). C = 1 error, code in `kArg+6`:

  | Code | Meaning |
  |---|---|
  | 0 | duplicate name |
  | 1 | no space left in FS |
  | 2 | directory full |
  | 3 | name too long (>11 chars) |
  | 4 | empty name |
  | 5 | zero size |

- **Clobbers:** A, X, Y, `kArg`+0…+7; `reuFs*` state.
- **Notes:** zeroes the new region via multi-bank `kReuFillReu` chunks.
  ⚠️ **It hands back no file record** — only the carry. A caller that means to
  write into the file it just made needs the record, so it must `kReuOpen` the
  name again (`kReuOpen` doubles as the existence check and cannot fail here).
  Creating over an existing name is refused (code 0), and `kReuDelete` does not
  free the slot or the data — a delete is a tombstone — so a caller that may
  overwrite should `kReuOpen` first and write in place when the size already
  matches.

### `kReuOpen` — resolve name → file record

- **Input:**
  - `kArg`/`kArg+1` = filename pointer (screen codes)
  - `kPtr`/`kPtr+1` = 5-byte record buffer (caller-owned)
- **Output:** C = 0 — record written (`size` 16-bit + `base` 24-bit).
  C = 1 not found / FS disabled (`kArg+6` = 6).
- **Clobbers:** A, X, Y, `kArg`+0…+7, `srcPtr`; `reuFs*` state.
- **Notes:** doubles as the existence check (there is no separate
  `kReuFileSize`).

### `kReuReadAt` — read at a 16-bit position (EOF-clamped)

- **Input:**
  - `kArg`/`kArg+1` = record pointer
  - `kArg+2`/`kArg+3` = pos (16-bit, intra-file)
  - `kArg+6`/`kArg+7` = len (16-bit)
  - `kPtr`/`kPtr+1` = C64 destination
- **Output:** C = 0 — `kArg+6`/`kArg+7` = actual bytes read. **0 = EOF**
  (`pos ≥ size`); `< len` = the request ran off the end (clamped).
  C = 1 FS disabled (`kArg+6` = 6).
- **Clobbers:** A, X, Y, `kArg`+0…+7, `srcPtr`; `reuFs*` state.

### `kReuWriteAt` — write at a 16-bit position (past-EOF rejected)

- **Input:**
  - `kArg`/`kArg+1` = record pointer
  - `kArg+2`/`kArg+3` = pos (16-bit)
  - `kArg+6`/`kArg+7` = len (16-bit)
  - `kPtr`/`kPtr+1` = C64 source
- **Output:** C = 0 written. C = 1 error, code in `kArg+6`:

  | Code | Meaning |
  |---|---|
  | 6 | FS disabled |
  | 7 | range past EOF (`pos + len > size`) |

- **Clobbers:** A, X, Y, `kArg`+0…+7, `srcPtr`; `reuFs*` state.
- **Notes:** all-or-nothing — a rejected write leaves the file untouched.

## Moving files between the host and the image

A file lives **inside the REU image**, so it leaves the machine by leaving the
image. Nothing in the kernel does that: the filesystem is only addressable from
the 6510, through the REU's DMA registers. Two host programs close the gap, and
they are the only part of the filesystem that is not 6502 code:

| Program | What it is |
|---|---|
| `tools/reufs.py` | the library, plus a command line: `ls`, `get`, `put`, `rm`, `mkdir`, `rmdir`, `path`, `export`, `import`, `selftest` |
| `tools/reufs-gui.py` | a two-pane file manager over that library — host on the left, image on the right, folder navigation, Put / Get / Delete / New folder / Export all / Import all |

Both are plain Python 3 with no packages (`tkinter` for the window), so they run
on Windows, Linux and macOS. Either takes any image: the VICE one, the C64
Ultimate one, or a copy somebody sent you.

```
python tools/reufs.py ls
python tools/reufs.py get /music/immig.mus ./immig.mus
python tools/reufs.py put ./mytune.mus --name /music/mytune.mus
python tools/reufs-gui.py                 # the window, on reu/REU.bin
```

### What it reproduces, and why that matters

The tools mirror what `kReuSave` and `kReuDelete` do, rather than inventing a
layout of their own, so an image they have written is one the machine could
have written itself:

- **A name is 1–11 characters, extension included.** `musedit.tsk` is exactly
  eleven. The kernel stores the name in **screen codes**, not ASCII — `a`–`z`
  are `$01`–`$1A` and every other character is its own byte — which is why the
  entry for `musedit.tsk` reads `0d 15 13 05 04 09 14 2e 14 13 0b`. A longer
  name is refused, because the kernel would store it and then never find it.
- **A zero-length file cannot exist.** The kernel reads *size 0* as an **empty
  slot**, so `kReuSave` refuses a zero-length block and so does `put`.
- **A live duplicate is refused.** Replace means delete-then-add, which is what
  the tools do when you confirm an overwrite.
- **Data is appended at `nextFreeOffset`**, which then advances by the file's
  size; the space check is `nextFreeOffset + size <= capacity`, an exact fit
  allowed. The first slot whose two size bytes are both 0 is used.
- **A tombstone is not reused.** `kReuDelete` sets bit 7 and blanks the name but
  keeps the entry's offset and size, because `compact` needs the extent to
  repack it. Space therefore comes back only when `compact` runs **on the
  machine** — the host tools never compact, and a `put` onto a full directory
  says so.
- **A read-only entry is refused, as `del` refuses it.** `rm` and a `put` that
  would replace one raise the same code 8; `--force` is the host's way past it,
  and `put --readonly` sets the bit. `ls` and the window's file list mark it.

Writes are atomic: the image is changed in memory and written to a sibling
temporary file that is then renamed over the original, so a failed write cannot
leave a half-written directory behind.

### The one rule that is not about the format: VICE

The emulator memory-maps the image, and it keeps the mapping for the whole
session. On **Windows** a second writer is refused outright; on **Linux and
macOS** it is not, and the emulator would carry on with the old copy while the
file on disk changed underneath it — the two diverge with no error at all.

So the tools **refuse to change an image while a VICE process is running**, on
every platform, found by process name. Reading is always allowed, which is the
useful half: a file a task saved can be pulled out of a session that is still
running, including one that has wedged. Close the emulator to copy files in, or
force it when the emulator is only sitting at a prompt — its next write-back
would then overwrite the change. The GUI shows this as a banner and disables
its editing buttons; the command line has `--force`.

### Where the format is defined

The directory is 512 × 32-byte entries at REU bank 5 + `$9000`; slot 0 is the
header (`$A5` signature at +1, format version at +0: absent/0 = legacy flat,
2 = directory format; `nextFreeOffset` at +17, capacity at +20). File data
starts at bank 5 + `$D000`, and an entry's 24-bit offset is **relative to that
base**, so an image byte is `offset + $5D000` and a bank wraps at offsets ending
`$3000`, not `$0000`.

Directory entries use flags bit 4 (`REU_FS_F_DIR = $10`): they have no data
extent (`offset = 0`, `size = 0`), store their parent directory slot in bytes
`+22..+23` (`0` = root), and leave `+24..+31` reserved zero. Component names
are 1-11 characters and cannot be stored as `.` or `..`; `/` is the path
separator, and path resolution treats `.` as the current directory and `..` as
its parent (root stays root) without storing virtual entries. `dir` lists
virtual `.` and `..` rows for non-root directories.

The search path is the root ASCII environment file `path.cfg` (one directory
path per line; blank lines, `#` comments and padding spaces ignored),
padded to 128 bytes with spaces so `setpath` can update it in place.
`setpath` lists, replaces, adds, removes or clears entries (canonical rooted
paths for existing directories). Bare-name reads in `dir.lib`'s
`kDirOpenPath` check the cwd child first, then `path.cfg` directories in file
order, then the flat unique-basename fallback; explicit paths bypass PATH.
Mutations (`del`, `rename`, `copy` destination, `attrib`) resolve only cwd or
explicit/rooted paths. The v1 explicit path limit is 31 characters.
`tools/check-reu-fs.ps1` decodes the same directory and checks the image is
internally consistent — `nextFreeOffset` equal to the highest extent of any
entry, tombstones included — and validates `path.cfg` entries.
