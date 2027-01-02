# Writing Relocatable Tasks for GordonOS

> Audience: someone writing a **new task or command** for GordonOS in 6502
> assembly. Everything here is about producing a *relocatable* binary that
> `run`, the shell, and the dynamic loader can place anywhere in the pool.
>
> This document is the single place for: the task header, the fixup table, the
> build pipeline and the two task flavours (`.tsk` and `.com`). The kernel
> surface API itself (screen, keyboard, strings, math) lives in
> **[kernel.md](kernel.md)**; the library APIs in
> **[dynamic-libraries.md](dynamic-libraries.md)** and the `lib-*.md` files.
>
> **New to this?** **[tutorial.md](tutorial.md)** walks the same material one
> runnable step at a time. This document is the reference that walkthrough lands on.
>
> **In a hurry?** `tools/new-task.ps1 -Name hello -Kind tsk` writes a task that
> builds and runs as it stands, and wires it into the build — see
> [§10.1](#101-the-quick-way-toolsnew-taskps1).

---

## Contents

1. [Two kinds of task: `.tsk` and `.com`](#1-two-kinds-of-task-tsk-and-com)
2. [How a relocatable binary is laid out](#2-how-a-relocatable-binary-is-laid-out)
3. [How fixups are applied at load](#3-how-fixups-are-applied-at-load)
4. [Header field reference](#4-header-field-reference)
5. [Flags](#5-flags)
6. [Declaring libraries (`libMask`)](#6-declaring-libraries-libmask)
7. [Rules that apply to every task](#7-rules-that-apply-to-every-task)
8. [Part A — writing a `.tsk` task](#8-part-a--writing-a-tsk-task)
9. [Part B — writing a `.com` command](#9-part-b--writing-a-com-command)
10. [Adding the task to the build](#10-adding-the-task-to-the-build) —
    [10.1 The quick way: `tools/new-task.ps1`](#101-the-quick-way-toolsnew-taskps1)
11. [Testing it on the machine](#11-testing-it-on-the-machine)
12. [Troubleshooting](#12-troubleshooting)
13. [Checklists](#13-checklists)
14. [Reference tables](#14-reference-tables)
15. [The per-task REU workspace](#15-the-per-task-reu-workspace)
16. [Overlays](#16-overlays)
17. [C tasks](#17-c-tasks)

---

## 1. Two kinds of task: `.tsk` and `.com`

Both are the *same* kind of binary — a relocatable dynamic task loaded from
the REU filesystem into pool pages. The difference is **who spawns it and how
long it lives**:

| | `.tsk` (task) | `.com` (shell command) |
|---|---|---|
| Started by | `run <name>`, `boot.bat`, `spawn`, `threadSpawn` | a command word typed at the shell prompt |
| Lifetime | stays until it `exit`s or is `kill`ed | runs once and `exit`s; the shell waits for it |
| Screen | its own surface (`kAllocScreen`), or the shell's | **shares the shell's surface** (`kShareScreen`) |
| Arguments | optional, via `KF_TAKES_ARGS` (instance buffer) | always via the shell's `cmdArgsBuf` |
| Source dir | `src/tasks/dynamic/` | `src/tasks/cmd/` |
| FS name | `<name>.tsk` | `<name>.com` |
| List in `ps` | yes | only while running |

**Rule of thumb:** if it leaves something running, it is a `.tsk`; if it does
a job and comes back, it is a `.com`.

You never type the extension: `run hello` looks up `hello.tsk`, and the
command word `hello` looks up `hello.com`. `run` rejects an explicit
extension with `? run: no extension`.

---

## 2. How a relocatable binary is laid out

A task binary is a **256-byte header page** followed by the **code body**:

```
file offset 0                 header page (256 bytes)
             +0    magic "GO"
             +2    flags
             +3    origin (nominal)
             +5    code size
             +7    data_size
             +8    zp_base, zp_len
             +10   libMask (24-bit, little-endian: +10..+12)
             +13   name_len, then the name bytes (+14...)
             ...   fixup count, fixup table, sentinel (see §4)
file offset 256               code body  <-- entry point is its first byte
```

The **code body always starts at file offset 256**, in every build variant,
because the wrapper zero-pads the header page. That is why the loader can
copy the body to any page-aligned pool address and only patch high bytes.

**What happens at `run` time:**

1. The loader finds the file in the REU FS and reads the header page.
2. It allocates `code_size` bytes (rounded up to pages) in the pool. A
   relocatable task gets **whatever page the pool has room for**, so the
   address it actually runs at is usually *not* the `origin` in the header.
3. It copies the code body to that address, then walks the fixup table
   adding the page delta `(load_addr - origin)/256` to each listed byte.
   Low bytes never change; only high bytes do. That is the whole trick.
4. It sets up the instance buffer (`data_size`), the per-task ZP region
   (`zp_base`/`zp_len`) and loads the declared libraries (`libMask`).
5. It spawns the task at the entry point = the first byte of the code body.

**What this means for you:** any 16-bit absolute address *inside your own
code* is a relocation site and must be listed in the fixup table. Absolute
addresses to *fixed* things (the kernel jump table at `$E000`, hardware
registers like `$D020`, screen RAM `$0400`) never need fixups. You do not
write the fixup table — the pipeline derives it from three assemblies
(§10).

### 2.1 How relocation works, and what a fixup is

This is the machinery behind the word "relocatable", and it explains most of
the rules in §7.

**The constraint that makes it cheap.** Pool pages are 256 bytes
(`POOL_PAGE_SIZE`, `src/kernel/pool.inc`) and the allocator hands out whole
pages. A task's origin is page-aligned, so the code body — which starts one
page above the origin, at `origin + 256` — is page-aligned too. The loader
therefore never moves code by a partial page: a task runs at
`origin + 256 + k × 256` for some whole number of pages `k`.

**What that means for a 16-bit address.** An absolute address inside your own
image was assembled relative to `origin + 256`. When the loader places that
image at a different page, every such address must change — but only in its
**high byte**, because adding a whole number of pages never touches the low
byte. So the loader needs to know exactly one thing: *which bytes of the code
are the high bytes of in-image addresses*. Those bytes are the **fixups**.

Worked example. A wrapper declaring `origin = $5000` is assembled with its code
at `$5100`, and the body contains `lda #>msg` where `msg` lands at `$5120`:

- the assembler emits `A9 51` — `51` is the high byte of `$5120`
- the pipeline records the offset of that `51` byte in the fixup table
- the loader places the code at `$6300` instead, so
  `delta = load_hi − (origin_hi + 1) = $63 − $51 = $12`
- it finds that byte and writes `$51 + $12 = $63`, so the instruction now reads
  `A9 63` = `$6320` — the same label, at its new address

**The delta is one byte, and it wraps.** The loader subtracts with `SBC` and
adds with `ADC`, discarding the carry — so a task can also load *below* its
origin. A task declares its nominal origin in the header — say `$C200` — so its code is assembled at `$C300`
(`$C200` plus its header page), while the pool it is loaded into sits at
`$5300-$C5FF`. Placed at `$A900`, say, the delta is `$A9 − $C3 = $E6`
(−26 in 8 bits); `$C3 + $E6` = `$1A9`, and dropping the carry leaves `$A9`.
This works as long as the whole image stays inside one 64 KB address space,
which it always does.

**Why the origin must be page-aligned.** It is what keeps the low byte
constant, which is what makes a fixup one byte and the delta one byte. A
non-aligned origin would mean low bytes change on relocation too, making every
such byte a fixup with its own addend and forcing 16-bit arithmetic per fixup.
It is also why the kernel pool only ever hands out whole pages: `kMalloc`/`kFree` are
page-granular, and no sub-page allocator is offered or planned there (C `malloc` layers
a task-local slab suballocator over whole `kMalloc` pages; see
[`programmers-guide.md`](programmers-guide.md) → Pools).
The loader *enforces* alignment: a non-page-aligned origin is refused with
error 8, `? origin not aligned` (`dynload.inc`: "Origin must be page-aligned
(delta_lo = 0 requirement)").

**What costs a fixup, and what does not.**

| Reference | Fixup? | Why |
|---|---|---|
| `lda #>mylabel` | **yes** | high byte of an in-image address |
| `lda #<mylabel` | no | low byte — unchanged by a whole-page move |
| `.word mylabel` | **one, for the high byte** | little-endian: byte 0 is the low byte, byte 1 the high |
| `jsr kPrintString` | no | the jump table is pinned at `$E000` for everyone |
| `sta $D020`, `$0400` | no | hardware and screen RAM are fixed addresses |
| ZP references | no | zero page does not move |
| branches, immediates | no | no address is involved |

That is why §7 recommends pointing at your data with ZP pointers:
`lda #<msg / sta kPtr / lda #>msg / sta kPtr+1` costs exactly one fixup and
works from any load address, while a table of `.word` addresses costs one per
entry.

**How the fixup table is built.** Not by hand — the pipeline derives it from
three assemblies of the same source (§10):

| Pass | `.pc` | Output |
|---|---|---|
| base | `origin` | `*.base.bin` |
| shift | `origin + $100` | `*.shift.bin` |
| check | `origin + $200` | `*.check.bin` |

Diffing base against shift *reveals* the fixups: a byte that had to change when
the whole image moved up one page is, by definition, a high byte of an in-image
address. The pipeline records every offset where `shift[i] − base[i] == 1`.

**Why three assemblies, and not two.** The first two passes **produce** the
table. The third **tests** it, and testing it needs a different distance,
because a rule cannot be checked against the very data it was derived from:

- **base vs shift** answers *"which bytes are address high bytes?"* — anything
  whose value moved by exactly one page did so because it holds the high byte of
  an in-image address. That is the derivation, and its output *is* the fixup
  table.
- **base vs check** (the source two pages up) answers the two things that
  derivation cannot answer about itself:
  - *"Is every byte you listed really an address byte?"* A genuine one tracks the
    page delta linearly, so it must move by exactly **two** pages when the source
    moves two pages. The pipeline asserts `base[i] + 2 == check[i]` for every
    entry. A byte that merely happened to change by one page fails this.
  - *"Did you list everything that had to be listed?"* Every byte **not** in the
    table must be *identical* in base and check. A position-dependent byte the
    `== 1` detector could not classify — a low byte that moved because an origin
    was not page-aligned, an expression that changes only at certain deltas —
    shows up here, and the build fails with
    `non-fixup byte changed at code offset N`.

The loader never sees the check variant; it needs only the table. The third pass
is a gate on the *people writing the task*, and it costs one extra KickAssembler
run over sources that are already being assembled twice — seconds.

What it buys, concretely:

- Without it the pipeline has a **derivation with no test**. It would still
  build, and a byte it got wrong would surface at run time as a wild pointer or a
  corrupted label — the hardest failure in this system to attribute, because the
  task itself looks correct and the fault moves when the pool layout changes.
- With it, position-independence is **checked for every byte of the code body**
  rather than assumed. For `sidrst`, which carries **0** fixups, this
  check is the only evidence that they are relocatable at all.

Why not simply have the assembler emit the list? KickAssembler emits no
relocation information and cannot enumerate which immediates and data words hold
in-image addresses. Two shifted assemblies plus a checker is the cheapest way to
recover that from the binary itself — and because the table is derived and
checked on every build, it cannot drift out of date the way a hand-maintained
list would.

**How the loader applies them.** After copying the code body from file offset
256 to the pool page, `dynload.inc` computes `delta` and walks the table.

The table lives in the *file*, after the code body, so it is never in the
staged header page: the loader streams it from the REU in chunks of 128 fixups
(256 bytes each) and applies each chunk before fetching the next. For each
entry it reads a 16-bit code-body-relative offset, checks that it lies inside
the code (`offset < code_size`, else error 1 — `? bad task file`), and adds
`delta` to the byte at `code_base + offset`.

Chunking is what removes any ceiling on the count: a task with 2,000
relocations loads the same way as one with none. A wrapper never mentions any
of this — the emitter writes the table and the loader consumes it.

The whole load — code DMA, fixup walk, bounds checks — runs with interrupts
disabled, so a task can never be scheduled half-relocated.

### 2.2 Referencing kernel routines, syscalls and libraries

Task and library sources normally contain **no `.import` lines at all**. The
task pipeline imports the shared files once, before anything is assembled, and
KickAssembler symbols are global across the whole assembly — so re-importing
any of them from a task source is a duplicate-symbol error, not a fresh copy.

| You want to call | Names come from | Notes |
|---|---|---|
| a kernel routine (`kPrintChar`, `kAllocScreen`, `kMalloc`, …) | `kernel/jumptable.inc` — the `k*` constants | imported by the task pipeline |
| a syscall (`SYS_GETTID`, `SYS_SLEEP`, …) | `src/kernel/syscalls.inc` | imported by the pipeline *and* the kernel build |
| the syscall dispatcher | `jsr syscall` — an alias for `kSyscall = $E090` | defined in the pipeline preamble |
| kernel data (`taskState`, `taskParent`, `cmdArgsBuf`, `reuFs*`, `dynTask*`, `curTask`, …) | `src/tasks/kernel-data.inc` | imported by the pipeline |
| pool geometry (`POOL_BASE`, `POOL_PAGES`, `POOL_PAGE_SIZE`, `POOL_END`, `poolAsl`/`poolLsr`) | `src/kernel/pool.inc` | imported by the pipeline *and* the kernel |
| task header ABI (`HDR_*`, `KF_*`, `LIB_*`, `DYN_FLAG_SWAPPED`) | `src/kernel/task-header.inc` | imported by the pipeline *and* the kernel |
| floating-point constants and asserts (`FP_*`, `fpZPFree`, `fpZpDeclared`) | `src/libs/fp.inc` | imported by the pipeline |
| the shared ZP aliases (`dataPtr`, `kPtr`, `srcPtr`, `taskNamePtr`, `spawnPtr`, `kArg`, `screenBase`) | defined at the top of the generated `tools/assemble-tasks.asm` | always available |
| a library's entry points | the same `k*` jump-table constants | a lib-backed entry is patched to the lib routine on load |

Worth knowing:

- The `k*` names exist twice on purpose. `kernel.asm` defines them as real
  labels (`kPrintChar: jmp printChar`) for kernel-internal calls, while
  `kernel/jumptable.inc` defines them as constants for task code. That is also
  why the kernel build cannot import `jumptable.inc` — the names would collide.
- Use the names, not raw addresses: `jsr kPrintString`, never `jsr $E006`.
- Declaring a library you call is a **header field**, not an import: set the bit
  in `libMask` (§6). Importing a lib's constants does not load it.
- Library call references (inputs, outputs, clobbers, errors) are in
  [lib-time.md](lib-time.md), [lib-filesys.md](lib-filesys.md),
  [lib-gfx.md](lib-gfx.md), [lib-fp.md](lib-fp.md), [lib-sid.md](lib-sid.md),
  [lib-mouse.md](lib-mouse.md); the kernel routines
  themselves in [kernel.md](kernel.md).

---

## 3. How fixups are applied at load

The fixup table lives **after the code body**, and the header records where.
The count is a 16-bit word and the `fixup_offset` word that follows it is the
table's own file offset — always `256 + code size`. `dynParseHeader` asserts
that agreement, so a file whose table is not where its header claims is
refused with `? bad task file` rather than loaded with wrong addresses.

There is no ceiling on the count. The table is DMA'd in from the REU in
chunks of 128 fixups (256 bytes at a time), so a task with 2,000 relocations
loads the same way as one with none — which is why no task has to worry about
how many absolute addresses it contains.

Each entry is a code-body-relative offset; the loader adds the page delta to
the byte at that offset, and bounds-checks it against the code size first.

The wrapper never writes any of this by hand: see §4 for the fields and §10
for how the build fills them in.

---

## 4. Header field reference

The wrapper (`src/tasks/dynamic/<name>.asm`) lays this out by hand. Offsets
are file offsets from the start of the wrapper's `...BinStart` label.

| Offset | Size | Field | Notes |
|---|---|---|---|
| +0 | 2 | magic | `HDR_MAGIC` (`$4F47`). **This emits bytes `$47 $4F`** — `$47 'G'` then `$4F 'O'`. Never spell the value out: `.word $474F` emits `$4F $47` and the loader rejects it as a bad magic. |
| +2 | 1 | flags | see §5 |
| +3 | 2 | origin | nominal page-aligned origin, **must match `origin` in `tools/tasks.json`**. The pipeline assembles at `origin`, `origin+$100`, `origin+$200`; this field stays at `origin` in all three. |
| +5 | 2 | code size | `end_label - entry_label`. Exactly this: anything before the entry label is *excluded* (see §7). |
| +7 | 1 | data_size | bytes of per-instance private buffer. `dataPtr` (`$F1/$F2`) points at it. `0` = none. Use it for scratch you want to survive preemption without declaring ZP. |
| +8 | 1 | zp_base | first ZP byte this task wants preserved (see §7) |
| +9 | 1 | zp_len | length of that region; `0` = no ZP save, zero overhead. `base + len ≤ $F0`. The window is **zeroed when your task is spawned**, so you always start on zeros — never on whatever the slot's previous occupant left there. |
| +10 | 3 | libMask | 24-bit little-endian library bitmask; the bits are the `LIB_*` ids (§6) |
| +13 | 1 | name length | bytes in the name that follows |
| +14 | name_len | name | screen codes. Shown by `ps` and used as the shared-code residency key. Keep it ≤ 11 chars. |
| +14+name_len | 2 | fixup count | 16-bit little-endian; the build writes it |
| +16+name_len | 2 | fixup offset | the table's own file offset — always `256 + code size`, which the loader asserts |
| … | — | padding | zeroes up to byte 254 |
| +255 | 1 | interface version | `TASK_ABI` (`HDR_ABI`). **End the header with `HeaderTail(<binStart>)`**, which writes the padding and this byte. The loader refuses a binary whose byte 255 is not this build's `TASK_ABI` (error 14, `? built for another gordonOS`) |
| +256 | — | code body | |
| +256+code_size | 2·F | fixup table | F little-endian words of code-body-relative offsets |
| +256+code_size+2·F | 2 | sentinel | `$FFFF` terminating the fixup list |

`.encoding "screencode_mixed"` must be active when the wrapper's `.text`
name is assembled, so the name is emitted as screen codes.

### 4.1 The interface version — `TASK_ABI`

Byte 255 of every header is `TASK_ABI` (`HDR_ABI` in `src/kernel/task-header.inc`),
written by `HeaderTail(<binStart>)` — so a wrapper that ends with that macro has it,
and one that hand-rolls its padding does not.

**What it buys.** A binary is built against a *set* of addresses and contracts: the
`$E000` jump table (`src/kernel/jumptable.inc`), the published kernel addresses
(`src/tasks/kernel-data.inc`) and every call's registers and flags. `dynParseHeader`
tests byte 255 **first** (`dphAbiCheck`, `src/kernel/abi-check.inc`), and a binary
whose byte differs is refused with **load error 14**, which the shell prints as
`? built for another gordonOS`. Without that check a binary from an older build would
load happily and then `jsr` into whatever lives at those addresses now.

**When to bump it.** Whenever a published *address* or a call's *contract* changes: a
value in `jumptable.inc` or `kernel-data.inc`, an entry's registers or flags, or the
header layout itself. Bump it in the same commit and rebuild everything — the constant
lives in one `.inc` that both builds import, so the kernel and a task built from the
same tree can never disagree.

**When you see the message.** The binary and the kernel were built from different
trees. A `reu/REU.bin` older than the kernel is the usual cause (a task rebuilt but
never reseeded), and a stale `tasks-out/` after a kernel rebuild is the other. Rebuild
the tasks and reseed the image; nothing is wrong with the source.

---

## 5. Flags

Every value in the header is declared in **`src/kernel/task-header.inc`**,
which is imported once by each build — `src/kernel/kernel.inc` for the kernel,
and `tools/gen-task-asm.ps1` (which generates `tools/assemble-tasks.asm`) for
every task and library. Write the names, never the numbers:

```asm
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE | KF_NOT_EVICTABLE   // +2:  flags
    .word (1 << LIB_FSWRITE)     // +10: libMask
```

Do **not** re-declare any of them in a wrapper: KickAssembler symbols are
global, so a local copy is a duplicate-symbol error. The values in the table
below are for reading, not for copying.

| Flag | Value | Meaning |
|---|---|---|
| `KF_RELOCATABLE` | `$01` | **Required for every task.** Has a fixup table; loadable at any page-aligned pool address. |
| `KF_NEEDS_SCREEN` | `$02` | Task requires an allocated screen. *Defined but not used by any task in the tree today* — allocate explicitly with `kAllocScreen` and check the carry instead. |
| `KF_REENTRANT` | `$04` | Relocatable **and resident**: the first load copies the code into pool pages, later loads of the same name share those pages and only get a fresh instance buffer. `ps` shows `shared`. Use for a task you may run twice (the shell is `$0D`). |
| `KF_TAKES_ARGS` | `$08` | The loader copies up to `MAX_TASK_ARGS` (64) bytes of `run`-supplied arguments into the instance buffer at spawn. Used by `edit`, `gfxdemo`, `godzi`, `granim`, `grpaint`, `grview`, `prolog`, `shell`, `sidplay`, `spirog` — and by nothing else. **Not needed for `.com` commands** — they read the shell's `cmdArgsBuf` instead. |
| `KF_MALLOC_RAM` | `$10` | A **spawn-time** reservation: the loader `kMalloc`s a block of `kArg+2/+3` pages for this task (`? pages required`, error 9, if 0). **Defined but set by no task in the tree** — like `KF_NEEDS_SCREEN` above. It is *not* how tasks get pool memory: that is the **`kMalloc` kernel call** (`$E0AE`), which any task may make whenever it wants and which `banner`, `copy`, `edit`, `godzi`, `gortris`, `grknoid` and `sidplay` all call. The flag is only for a task that needs its pages reserved *before it starts*. |
| `KF_RE_RUNNABLE` | `$20` | Relocatable **multi-instance**: each `run` loads a *fresh* pool copy (no sharing), but a second `run` of the same name is allowed instead of `? already running`. In the tree: `edit`, `fpdemo`, `gfxdemo`, `granim`, `grview`, `maze`, `spirog`, `sprdemo` — and nothing else. **Not** for a task that owns a global resource for the duration — `godzi` holds the SID claim while it runs, and `gortris`/`grknoid` own the display for their whole life and hold their board in their own image, so all three stay single-instance on purpose (a second `run` gets `? already running`, not a second game fighting for the screen). **Sprites are not such a resource**: each task's sprite state is saved with its slot and swapped in with the display, so any number of sprite tasks may run at once (see [lib-sprite.md](lib-sprite.md)). |
| `KF_NOT_EVICTABLE` | `$40` | Pinned — pool eviction will never swap this task out. Use only when cold-restart would lose something the user cares about (`edit` would lose the document it is holding; `gortris` and `grknoid` would each have to restart a live game cold, and each owns the display for its whole life; `godzi` likewise — its music thread and its look would reset mid-show). The whole set is `edit`, `godzi`, `gortris`, `grknoid`. Each pinned task permanently costs its pages. |

**`KF_MALLOC_RAM` versus `kMalloc`.** Both get pool pages; they are two different *moments*. The flag reserves a **second contiguous block at spawn**: the loader counts it into the eviction plan (so `dlPreNeed` includes the RAM), allocates it beside the code block, records its base and length in the instance buffer and frees it with the task. `kMalloc` is a kernel call any task may make at any time.

Choose the flag only when the workspace must exist **before your first instruction**. It makes the spawn **atomic** — code + RAM fit together or the load fails cleanly (`? pages required`, `? no space in pool`) and unwinds — so a startup cannot half-run for want of memory, and the reservation never triggers an eviction of its own because it was planned before the load began. `kMalloc` trades the other way: pages only while you want them, but a full pool makes it **evict another task**, and it clobbers `kArg..kArg+7`. There is also a cap on the reservation (`MAX_MALLOC_PAGES`, error 4).

Every `.com` command in the tree is plain `$01`. That is the right default for
a command: it is short-lived, takes its arguments from the shell, and exits.

Without `KF_REENTRANT` or `KF_RE_RUNNABLE`, a second `run` of the same name is
refused with `? already running`.

> **A task can spawn another task by name, not just the shell.** `kDynLoad` is a
> plain kernel call: point `kPtr` at a buffer holding the FS name,
> null-terminated, followed by the argument string — exactly what the shell
> builds, `"sidplay.tsk\0commodo 2\0"` — then `jsr kDynLoad` with `kPtr` set. On
> success **`X` is the new task's slot**, which is what you watch in `taskState[]`
> or hand to `kill` (on failure `C=1` and `kArg` holds the error; "already
> running" and "pool full" are both transient, and a spawner that retries on a
> cadence absorbs them). ⚠️ **`exit` does not cascade** — a task that exits
> leaves what it spawned running, and only `threadSpawn` children cascade under
> `kill` (syscall.md §0) — so a task that spawns must clean up itself, and should
> check the slot it is about to kill still holds the name it expects (a slot that
> died and was recycled belongs to somebody else). The example in the tree is the
> shell itself (`pcRun`/`pcRunf` build exactly that buffer and load it). Prefer
> a **library** over a spawned task whenever the work is code you can hold —
> `godzi` does this for its music (`sid.lib` from a thread child, `gortris`'s
> arrangement), which costs one
> `libMask` bit and no slot to watch, no re-load cadence and no `sidrst` to
> clean up after a kill. Keep `kDynLoad` for loading something the user asked for by
> name, where its own arguments and screen are the point.
>
> ⚠️ **And if you spawn a THREAD child (`SYS_THREADSPAWN`), reap it before you
> exit.** A thread child has no dyn entry and runs *your* code pages, so it is not
> a tidy-up detail: `kill` cascades over the whole thread subtree, pool eviction
> refuses to swap a task that has live thread children (it kills the subtree
> instead), and `findNextAlive`'s `childGate` holds any thread child whose parent
> has exited or been swapped — so a survivor cannot be scheduled into freed
> pages. It is still never *reclaimed* (it keeps its TCB slot), so the contract
> stands: reap. `godzi`/`gortris`/`ipctest` reap.

### 5.1 Re-runnable vs reentrant — how they differ, and the do's and don'ts

These two flags are the ones people confuse, because both let you start the same
task twice while meaning completely different things.

| | `KF_RE_RUNNABLE` (`$20`) | `KF_REENTRANT` (`$04`) |
|---|---|---|
| Second `run` of the same name | allowed | allowed |
| Code pages | a **fresh copy per instance** — each `run` costs its own pool pages | **one copy shared** by every instance |
| Where private state lives | instance buffer (`data_size`) + declared ZP | instance buffer (`data_size`) + declared ZP |
| `ps` shows | one row per instance | `shared` on the resident copy |
| Pool cost | pages × instances | pages once |
| Keyed by | the dynamic slot | the name of a **live instance** (`findLiveByName`) — derived, never stored |
| Pool eviction | each instance can be swapped out on its own | skipped while more than one instance shares it |
| In the tree | `edit`, `fpdemo`, `gfxdemo`, `granim`, `grview`, `maze`, `spirog`, `sprdemo` | `shell` |

**Re-runnable (`$20`) — do**

- use it for stateless or self-contained tasks: demos, test tasks, anything whose
  only state is in the instance buffer or declared ZP
- use it when you *want* isolation — two copies cannot disturb each other through
  the code image
- budget the pool: five copies of a 10-page task need 50 continuous pages, and
  the allocator only hands out contiguous runs

**Re-runnable — don't**

- don't assume you are alone. Two instances that both write the border, the SID,
  or `$0400` will visibly fight; the last writer wins
- don't treat a shared hardware resource (SID voices, border, a surface you both
  `kShareScreen`) as yours alone
- don't reach for it just to "allow reruns" on a task that must be a singleton
  (a device driver, a daemon with one job) — the default, with no flag, already
  refuses the second `run` with `? already running`, which is what you want
- don't set it on a task whose live footprint is a large fraction of the pool. The
  loader sizes the second load as code + its eager libraries, and `dlEagerLibPages`
  counts a **resident** library in full — so a second instance of a big task can
  evict the first one, and the copy that gets evicted is the one that is *running*
  (`grpaint` before its `KF_NOT_EVICTABLE` flag was set)

```asm
    .byte KF_RELOCATABLE | KF_RE_RUNNABLE
    .byte 0, 0, 0                // data_size, zp_base, zp_len
```

**Reentrant (`KF_REENTRANT`) — do**

- use it when one program should back several tasks and the code is big enough
  that sharing pays — the shell is the reference case (`KF_RELOCATABLE |
  KF_REENTRANT | KF_TAKES_ARGS`)
- keep **all** mutable state in the instance buffer (`dataPtr`) or in declared ZP
- keep the header name unique and stable: it *is* the residency key, so two
  different binaries that declare the same name would share each other's code
- remember the residency table holds **4** records — a fifth distinct reentrant
  binary resident at once gives `? too many shared tasks`

**Reentrant — don't**

- **never keep writable state inside the code image.** Every instance maps the
  same bytes, so a buffer in the code segment is a shared variable, not a private
  one. This is the trap that makes a task "work alone, corrupt in pairs"
- don't self-modify code, for the same reason
- don't put per-instance initialisation in the code image and assume each load
  re-runs it in isolation — the first load DMAs the code, later loads share it
- don't combine `KF_REENTRANT` with `KF_RE_RUNNABLE`: they express opposite
  intents (one shared copy versus one copy each)

```asm
    .byte KF_RELOCATABLE | KF_REENTRANT | KF_TAKES_ARGS
    .byte SHELL_DATA_SIZE        // 105: the shell's whole command block lives here
                                 //      (shell.asm's own constant — your task
                                 //      declares whatever ITS state needs)
```

**Where should my state live?** In order of preference:

1. **Instance buffer** — `data_size` bytes addressed through `dataPtr`. Private
   per instance, works with every flag, survives preemption, no ZP cost. The
   right default.
2. **Declared ZP** — `zp_base`/`zp_len`. Also private per instance, but DMA'd on
   every context switch, so use it only when the code needs ZP addressing modes.
3. **Never** — a label inside the code image, if the task might ever become
   reentrant. With `KF_RE_RUNNABLE` it happens to be private (fresh copy each
   time), which is exactly why the bug stays hidden until someone adds `$04`.

---

## 6. Declaring libraries (`libMask`)

Cold kernel code ships as shared, refcounted `.lib` binaries that are loaded
on demand and released when the last declaring task exits. Declare what you
use in the 24-bit `libMask` at `+10..+12` (bits 0-15 are the word at +10; bits 16-23 the byte at +12):

| Bit | Lib | Value | Loading |
|---|---|---|---|
| 0 | `time.lib` | `$0001` | lazy |
| 1 | `fswrite.lib` | `$0002` | lazy |
| 9 | `fsread.lib` | `$0200` | lazy |
| 2 | `gfx.lib` | `$0004` | eager |
| 3 | `fp.lib` | `$0008` | eager |
| 4 | `string.lib` | `$0010` | lazy |
| 5 | `sid.lib` | `$0020` | lazy |
| 6 | `ipc.lib` | `$0040` | lazy |
| 7 | `sprite.lib` | `$0080` | eager |
| 8 | `mouse.lib` | `$0100` | eager |
| 10 | `joy.lib` | `$0400` | lazy |
| 11 | `screen.lib` | `$0800` | lazy — `kShareScreen` is in it, so **every command that shares the shell's screen declares this bit** |
| 12 | `sprmult.lib` | `$1000` | eager |
| 13 | `overlay.lib` | `$2000` | lazy — a task's overlays (§16) |
| 14 | `stdio.lib` | `$4000` | lazy — the shared C runtime `printf` formatter |

`gfx.lib`, `fp.lib`, `sprite.lib`, `mouse.lib` and `sprmult.lib` load at spawn; the rest are
pulled in on the first call to one of their entries. The authority is the
`libEager` byte table in `src/main.asm` — `lib 2`, `lib 3`, `lib 7`, `lib 8` and `lib 12`
are non-zero there.

⚠️ **Bits 5 and 6 come with caller obligations.** `sid.lib` keeps the player's
state in its own data, but its *scratch* lives in ZP `$02-$0A` — the declaring
task has to declare that window too (a library cannot declare ZP), and it owns
the tune buffer as well. `ipc.lib`'s four 128-byte channel rings are also the
library's own data, shared by every declaring task, and it needs no caller ZP
at all.

```asm
    .word $0012                  // +10: filesys (bit 1) | string (bit 4)
    .byte 0                      // +12: libMask high byte
```

Eager libs are loaded before your task is spawned; if one fails to load, the
spawn is rolled back cleanly and the shell reports the error. Lazy libs are
loaded on first call through a self-patching jump entry. If you call a
library routine, you **must** declare its lib, or you will execute a trap
stub.

Full mechanism and how to add a library:
**[dynamic-libraries.md](dynamic-libraries.md)**.

---

## 7. Rules that apply to every task

**The entry label must be the first label in the body.** The header's
`code size` is `end - entry`, and the loader spawns the task at `entry`. Any
helper placed *before* the entry label is not counted in the size field, so
the fixup offsets can exceed the declared code size and the loader rejects
the file with `? bad task file`. Put helpers and constants **after** the
entry point (see the `helloMsg` data at the end of the example in §8).

**Labels are global.** KickAssembler shares one symbol namespace across all
files the pipeline assembles, so every wrapper must use a unique label
prefix: `<name>BinStart`, `<name>Name`, `<name>NameEnd`, `<name>End`, and the
body's own entry label must be unique too. Two files that both define
`start:` will collide at assembly time. (This is why the two worked examples
below use different prefixes — `hello` for the task, `hi` for the command —
rather than both being called `hello`.)

**Do not set `.pc`.** The pipeline sets it from the manifest's `origin`
(`.pc = <origin> + SHIFT`, where `SHIFT` is 0/256/512 for the three passes).
A `.pc` in your source breaks the fixup derivation.

**What costs a fixup.** Every 16-bit absolute reference to something inside
your own image:

```asm
    lda #<msg                    // low byte — never a fixup
    sta kPtr
    lda #>msg                    // high byte — ONE fixup
    sta kPtr+1
    jsr kPrintString             // jump table — no fixup
    sta $D020                    // hardware — no fixup
    bne loop                     // branches — no fixup
```

Point at data with ZP pointers (`kPtr`, `srcPtr`, `dataPtr`) rather than
absolute addressing. A missed one is not a silent bug: the pipeline's
position-independence check fails the build (see §10).

**ZP and private state.** ZP `$00-$01` are the 6510 port registers — never
touch them. `$F0` is `blinkRate`, a kernel global — never use it. `$F1-$FF`
are kernel-owned. If you need ZP state that survives preemption, declare
`zp_base`/`zp_len` and the scheduler DMAs that window to a per-task REU
shadow on every context switch; `zp_len = 0` costs nothing. That shadow is
per-slot and outlives its task, so the kernel **zeroes it when a task is
spawned** — the window you start with is zeros, never the previous
occupant's state. For scratch that
is simpler than declaring ZP, ask for `data_size` and use `dataPtr`.

**Use the named constants for syscalls.** The number goes in A and the kernel
dispatcher is `syscall`. Write `lda #SYS_GETTID` / `jsr syscall`, not
`lda #7` — the `SYS_*` constants live in `src/kernel/syscalls.inc`, which both
the kernel build and the task pipeline import, and they must match the
dispatcher table in `src/kernel/syscall.inc`. Syscalls 8 and 9 are reserved no-ops
and are deliberately not named. (These are **not** the loader error codes that
`kDynLoad` returns in `kArg` — different numbering at the same values.)

**NMOS 6502 only.** No `phy`, `ply`, `stz`, `bra`. Use `tya; pha` / `pla; tay`.

**Kernel call clobbers are real.** Every kernel routine documents what it
destroys, and the screen output routines (`kPrintChar`, `kPrintString`,
`kNewline`, `kScrollScreen`, `kClearScreen`) clobber A, X, Y, `kPtr` **and
`kArg`**. If you pass something in X to a routine that does not explicitly
preserve X, save it. This is the single most common source of "worked in
isolation, broke in the OS" bugs.

**Every task must be able to end itself.** The shell is **evictable**: another
task's load -- or a `kMalloc` that has to make room -- can swap the shell's code
out, and the kernel only **restores** swapped tasks when a task exits (`dynFree`
runs `dlRestore`). A task that never ends can therefore leave the shell swapped
out and unreachable: there is no prompt, and `ps`, `kill` and `view` are shell
commands, so they are no help. The F-key screen cycle (F1/F3/F5/F7 and their
Shift variants) only changes what you see and where you type -- it does not run
the shell. A command is worse still: the shell waits for a `.com` in `pcFgWait`
until the child's `taskState` is 0, so a command that never exits blocks the
shell outright. A `KF_NOT_EVICTABLE` task adds a second cost: eviction can never
take its pages, so only the task *ending* frees them -- its own `exit`, or a
`kill` from a shell that is still reachable -- and the pool can be unable to fit
anything else for the rest of the session.

End it on a key the user can find, and say so on screen. The tasks in this tree
are the reference:

| task | how the user leaves it |
|---|---|
| `maze`, `gfxdemo`, `fpdemo`, `spirog`, `sprdemo`, `godzi`, `gortris`, `grknoid`, `granim` | `q` |
| `grpaint` | `q` — a second `q` confirms leaving with unsaved work ([gordonpaint.md](gordonpaint.md)) |
| `grview` | any key but `m`, which reinterprets the picture instead |
| `basic` | the `exit` command |
| `prolog` | the `halt.` command (a second one if the database has unsaved changes) -- [prolog.md](prolog.md) |
| `edit` | `STOP+Q` (quit), `STOP+X` (save and exit) — see [edit.md](edit.md) |
| the shell itself | `exit` — leaving the last shell warm-reboots the OS |
| every `.com` command | `SYS_EXIT` when its one-shot job is done; `mtest` runs until a key |

`SYS_EXIT` frees your surface and hands the display back, so leaving cleanly is
also what brings the shell back. A deliberately endless task is acceptable only
when it never takes the display and never pins its pages: `clock` (an overlay that
shares its parent's surface and allocates none) is that shape, and so is `sidplay`
with `repeats = 0` (no screen, one tune buffer, `kill`able from the prompt).

**Text is the most expensive kind of data.** A pool page is 256 bytes and a
`.text` literal costs one byte a character -- plus, for a message a caller points
at, the two-instruction store that addresses it. A screen full of chrome and
messages is easily two or three pages. Long or numerous strings belong in a file
instead: `musedit` keeps every string it prints in the REU-FS file `msgs`, one
fixed 64-byte record per message, so the offset is `index * 64`, one `kReuReadAt`
brings a message in and the code holds nothing but the index
(`docs/development.md`, and `tools/gen-musedit-msgs.py` which emits both the file
and the `.inc` of indices). A caller needs no copy: point the printer at the
read buffer, and remember that the buffer holds one message at a time -- and that
it reads only the FRONT of the record, its own buffer's width, so a message has to
fit that buffer as well as its slot. The same
file carries the editor's 49 command mnemonics in a block of four-byte fields
after the slots, on a page boundary so a field's offset is `(id - 1) * 4` with the
page in the high byte -- a table of short, fixed-width words is the other shape
that pays: nothing else indexable is needed and the read is one DMA per word.

The shell does the same with a 32-byte slot (`shell.msg`,
`tools/gen-shell-msgs.py`), and so does BASIC (`basic.msg`, `tools/gen-basic-msgs.py`:
two code pages, and an error code is twice its message's slot, so no table is left
behind). The shell's is worth reading for the two decisions that
move the most: a `printMsg(S_X)` site is one index and one call, 5 bytes, where the
`block + offset` sequence it replaced was 19, so the text **and** its addressing
both leave the image (the shell's code is 17 pages); and the messages that describe a *filesystem
failure* stay in the task, because a message read from the filesystem cannot report
that the filesystem is what failed. A second trap is a task's entry label: the
code-size field is `end - entry`, so a helper placed BEFORE the entry falls outside
the declared size and the loader rejects the file -- the shell's reader routines
live after `shell:` for that reason.

**You are in a multitasking system.** No unbounded blocking without yielding
or sleeping, no writing outside your granted memory, no assuming you are the
only writer of a global. Screen output during your timeslice is fine; the
cursor is handled by the kernel (do not manage `cursorOn` yourself when
calling kernel output routines).

### 7.1 Guarding your task with `.assert`

Asserts are the cheapest defence against the failure modes in this document,
because they run **at assembly time** and cost nothing at runtime. Use them for
anything you can compute while assembling: buffer sizes, ZP bounds, flag values,
and the entry-label rule.

**Syntax.** Use the three-argument form:

```asm
.assert "message", expression, expected
```

Two traps:

- the expression must be a **number**, so a boolean comparison has to be wrapped
  as `(condition) ? 1 : 0` and compared against `1`
- the two-argument form is a parser trap — always supply the expected value

A passing assert prints `message=actual (expected)`; a failing one prints
`ERROR IN ASSERTION`. KickAssembler **exits 0 even when an assertion fails**, so
the build scripts wrap every invocation in `tools/kick.ps1`, which turns
`ERROR IN ASSERTION` / `Made N asserts, M FAILED!` into a real build failure. A
green build therefore means your asserts held.

**The four asserts worth writing in a task:**

```asm
// --- in the wrapper, right after the body import -------------------------
// The entry label must be the first label in the body: anything emitted before
// it is excluded from the code-size field and the loader rejects the file with
// "? bad task file". Put a label immediately before the import to pin that.
myBodyStart:
.import source "mybody.inc"
.label myEnd = *

.assert "mytask: entry label must be the first body label", myEntry, myBodyStart

// --- in the body, next to the constants the asserts need -----------------
// Define MY_* in the wrapper so the header fields and the asserts share them.
.const MY_BUF = 0
.const MY_END = MY_BUF + 48          // instance-buffer layout

.assert "mytask: instance layout exceeds data_size", (MY_END <= MY_DATA_SIZE) ? 1 : 0, 1
.assert "mytask: ZP region must stay below $F0", (MY_ZP_BASE + MY_ZP_LEN <= $F0) ? 1 : 0, 1
.assert "mytask: flags must be KF_RELOCATABLE | KF_RE_RUNNABLE", (MY_FLAGS == $21) ? 1 : 0, 1
```

Real examples in the tree: `compact.inc` asserts its instance layout fits
`CMP_DATA_SIZE`; `basic.asm` asserts its ZP range against `$F0` and its flag
value; `edit.inc` and its store assert the instance layout, the cache block's layout and the record-file sizes;
`shell.inc` asserts its command strings fit in 256 bytes. Libraries ship assert
macros too — `fpZPFree` and `fpZpDeclared` (`src/libs/fp.inc`) check that your ZP
declaration does not collide with the floating-point window.

**What you cannot assert:** the fixup count. It is derived after assembly, so the
generated emitter enforces the only limit instead — a header page too small to
hold the name is refused with `header overflow`.

---

## 8. Part A — writing a `.tsk` task

A `.tsk` is a long-lived task. It allocates its own surface, does its work,
and either loops forever (the timer preempts it) or calls `sysExit`.

### Wrapper — `src/tasks/dynamic/hello.asm`

```asm
// ==========================================
//  hello.asm — "hello" task (relocatable)
// ==========================================
//  Wraps hello.inc — zero changes to the body. The pipeline sets .pc from
//  tools/tasks.json and appends the fixup table, so this file has neither.

.encoding "screencode_mixed"

helloBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE | KF_RE_RUNNABLE  // +2:  flags
    .word $5000                  // +3:  origin (nominal — match tasks.json)
    .word helloEnd - hello       // +5:  code size = end - ENTRY LABEL
    .byte 0                      // +7:  data_size (0 = no instance buffer)
    .byte 0, 0                   // +8/+9: zp_base, zp_len (0 = no ZP save)
    .word 0                      // +10: libMask low 16 bits = 0 (declare what you call; see §6)
    .byte 0                      // +12: libMask high byte (ids 16-23)
    .byte helloNameEnd - helloName     // +13: name length
helloName:
    .text "hello"
helloNameEnd:
    .word 0                      // fixup_count + fixup_offset — written by the build
    HeaderTail(helloBinStart)  // pad the header page and stamp TASK_ABI in byte 255: code at offset 256

helloBodyStart:
.import source "hello.inc"
.label helloEnd = *              // the pipeline uses this as the code size

// Build-time guard: the entry label must be the FIRST label in the body.
// Anything emitted before it falls outside the code-size field above, which
// makes the fixup offsets exceed the declared size and the loader rejects the
// file with "? bad task file". See §7.1 for more asserts worth writing.
.assert "hello: entry label must be the first body label", hello, helloBodyStart
```

### Body — `src/tasks/dynamic/hello.inc`

```asm
// ==========================================
//  hello.inc — body of the "hello" task
// ==========================================
//  Owns a surface, prints one line, sleeps, repeats until `q`.
//  A task that owns the display has to be leaveable -- see §7 for why an
//  endless task can strand the shell.

hello:                           // ENTRY — first label in the body
    // --- own a 10KB surface (hires-text, dark grey border on black) ---
    lda #$0b; sta kArg           // border
    lda #$00; sta kArg+1         // bg0
    lda #$00; sta kArg+2         // bg1
    lda #$00; sta kArg+3         // bg2
    lda #0                       // 0 = hires-text surface
    jsr kAllocScreen             // C=1: no free surface slot
    bcs helloNoScreen

helloLoop:
    lda #<helloMsg               // low byte — no fixup
    sta kPtr
    lda #>helloMsg               // high byte — one fixup
    sta kPtr+1
    jsr kPrintString             // note: clobbers kArg, kPtr, X, Y
    jsr kNewline
    lda #50
    sta kArg+1                   // syscall 13 takes its count in kArg+1
    lda #SYS_SLEEP
    jsr syscall                  // sleep ~50 ticks (~0.8s)
    jsr kScanKeyboard            // non-blocking poll: $FF = no key, or not focused
    cmp #$ff
    beq helloLoop
    cmp #'q'                     // q leaves, and the shell comes back with it
    bne helloLoop
    lda #SYS_EXIT
    jsr syscall                  // exit — never returns

helloNoScreen:
    lda #SYS_EXIT
    jsr syscall                  // exit — never returns

.encoding "screencode_mixed"
helloMsg:
    .text "hello from a relocatable task"
    .byte 0
```

**Notes on the example**

- `kAllocScreen` takes the colours in `kArg..kArg+3` and the mode in A
  (0 = hires-text, 1 = mc-graphics). It clobbers A/X/Y/`kPtr`, so do not
  leave anything live in those registers across it.
- A task with its own surface is only *visible* when it is displayed — use
  `view <id>` from the shell, or `kShareScreen` the shell's surface instead
  (that is the `.com` pattern in §9).
- If you want a fixed header or status bar, narrow the scroll region with
  `kSetScrollRegion` and draw the fixed rows with `kPrintCharAt`.
- Do not call `kFreeScreen` in your entry path if the task could be
  pool-evicted and re-entered — `kAllocScreen` is idempotent for restored
  tasks and will re-use the existing surface.
- Sleep (`syscall 13`) or yield (`syscall 3`) rather than spinning if you have
  nothing to do; a tight loop still costs its timeslice and power.
- `kScanKeyboard` is the poll to use for a quit key: it answers `$FF` when there
  is no key **and** when you do not own focus, so a background task cannot
  swallow another task's keystrokes. `kReadKey` instead *pops* one buffered key
  and returns 0 for an empty buffer (a release reads as 0 too), so only use it
  when you are the foreground and every 0 is meaningful.
- `threadSpawn` (`syscall 12`) children are *cascade-killed* when you are
  killed, and `exit` leaves them running as orphans. Pick deliberately.

---

## 9. Part B — writing a `.com` command

A `.com` is a one-shot task the shell runs in the foreground. It shares the
shell's surface, reads its arguments from the shell's `cmdArgsBuf`, prints
what it wants, and **exits**. The shell waits for it and then reprompts.

### Wrapper — `src/tasks/cmd/hi.asm`

```asm
// ==========================================
//  hi.asm — "hi" command (relocatable)
// ==========================================

.encoding "screencode_mixed"

hiBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE         // +2:  flags
                                 //      (no KF_TAKES_ARGS — see the notes)
    .word $5000                  // +3:  origin (nominal — match tasks.json)
    .word hiEnd - hi             // +5:  code size = end - ENTRY LABEL
    .byte 0                      // +7:  data_size (0 = no instance buffer)
    .byte 0, 0                   // +8/+9: no ZP region
    .word (1 << LIB_SCREEN)      // +10: libMask -- kShareScreen is a screen.lib call (§6)
    .byte 0                      // +12: libMask high byte
    .byte hiNameEnd - hiName     // +13: name length
hiName:
    .text "hi"
hiNameEnd:
    .word 0                      // fixup_count + fixup_offset — written by the build
    HeaderTail(hiBinStart)

.import source "hi.inc"
.label hiEnd = *
```

### Body — `src/tasks/cmd/hi.inc`

```asm
// ==========================================
//  hi.inc — body of the "hi" command
// ==========================================
//  Shares the shell's screen, echoes any arguments, exits.

hi:                              // ENTRY — first label in the body
    // --- find the shell (our parent) and share its surface -----------
    lda #SYS_GETTID
    jsr syscall                  // gettid → A = my slot
    tax                          // X = my slot
    lda taskParent,x             // the shell's slot (set by the spawner)
    tax
    jsr kShareScreen             // X = target; C=1 if it has no surface
    bcs hiNoScreen

    // --- print the greeting on the shared surface -------------------
    lda #<hiMsg
    sta kPtr
    lda #>hiMsg
    sta kPtr+1
    jsr kPrintString

    // --- echo arguments from the shell's cmdArgsBuf -----------------
    lda cmdArgsBuf               // first argument byte
    beq hiDone                   // nothing typed → done
    lda #<hiArgMsg
    sta kPtr
    lda #>hiArgMsg
    sta kPtr+1
    jsr kPrintString

    lda #<cmdArgsBuf             // the shell copies the args in, NUL-terminated
    sta kPtr                     // (at most 37 characters); a kernel address,
    lda #>cmdArgsBuf             // so no fixup
    sta kPtr+1
    jsr kPrintString             // one call: kPrintChar clobbers X/Y, so a loop
    jsr kNewline                 // indexing the buffer in X would run away

hiDone:
    lda #SYS_EXIT
    jsr syscall                  // exit — the shell reprompts

hiNoScreen:
    lda #SYS_EXIT
    jsr syscall                  // exit anyway: never leave the shell waiting

.encoding "screencode_mixed"
hiMsg:
    .text "hi"
    .byte 0
hiArgMsg:
    .text " args: "
    .byte 0
```

### What makes a `.com` different from a `.tsk`

1. **Source goes in `src/tasks/cmd/`**, and the manifest entry names it
   `<word>.com` (§10). The shell appends `.com` itself.
2. **Share the shell's screen** — the `gettid` → `taskParent` →
   `kShareScreen` sequence above. Commands have no surface of their own; if
   you allocate one with `kAllocScreen`, your output is invisible because the
   user is looking at the shell.
3. **Read arguments from `cmdArgsBuf`.** The shell copies everything after
   the command word into that buffer before spawning you. Parse it with an
   index in X or a ZP pointer; commands commonly null-terminate a filename in
   place so they can pass it to filesys calls. Cap names at 11 characters.
4. **Do not set `KF_TAKES_ARGS`.** That flag is for tasks spawned with
   explicit `run <name> <args>`; commands are handed `cmdArgsBuf` by the
   shell and every command in the tree is plain `$01`.
5. **Always `exit`** (`syscall 0`), on every path including error paths. The
   shell is blocked waiting for you — a command that returns with `rts`, or
   loops forever, hangs the prompt.
6. **You inherit the shell's cursor and text colours.** Use the kernel print
   routines and do not manage `cursorOn` yourself; they save/restore it.
7. **Keep it short.** The shell is unavailable until you exit, and the pool
   holds your code the whole time.

---

## 10. Adding the task to the build

The pipeline is driven by **one manifest file**: `tools/tasks.json`. You do
not edit the assembler files. `tools/new-task.ps1` (§10.1) writes the entry for
you, together with a starting wrapper and body.

> The environment that runs this — the toolchain, the three build stages and
the gates a change passes through — is [development.md](development.md).

```json
{ "name": "hello", "source": "src/tasks/dynamic/hello.asm",
  "origin": "$5000", "fsName": "hello.tsk", "kind": "tsk",
  "note": "hello demo task" }
```

| Field | Meaning |
|---|---|
| `name` | label prefix and the temp binary base name (`tasks-out/temp/hello.base.bin` …) |
| `source` | the wrapper `.asm` to import |
| `origin` | nominal origin; must equal the `+4` origin in the wrapper |
| `out` | *(optional)* final binary name under `tasks-out/`, defaults to `<name>.bin`. Only `fplib` needs it (it emits `fp.bin`). |
| `fsName` | the filename inside the REU filesystem (`.tsk`, `.com` or `.lib`) |
| `kind` | `tsk`, `com` or `lib` — grouping/docs only |
| `note` | emitted as the block comment in both generated files |
| `overlays` | *(optional, tasks only)* the task's overlays — §16 |
| `zpReserved` | *(optional, library entries only)* fixed ZP ranges the C build must keep cc65's `ZEROPAGE` clear of, as `[{ "base": "$02", "len": 9 }]`; the C task window must cover every linked library's ranges |

Then:

```bash
pwsh -NoProfile -File tools/build-tasks.ps1                                 # Linux/macOS
pwsh -NoProfile -File tools/build-reu.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/build-tasks.ps1   # Windows
powershell -NoProfile -ExecutionPolicy Bypass -File tools/build-reu.ps1
```

or in VS Code, the **"Build dynamic tasks + REU"** task, or the
**"Build & Launch with fresh REU"** launch flow (§11.1).

**What `build-tasks.ps1` does**

1. Runs `tools/gen-task-asm.ps1`, which regenerates two files from the
   manifest: `tools/assemble-tasks.asm` and `tools/gen-fixups.asm`. Both are
   **generated — never edit them by hand**; they are checked in so the change
   shows up in review, and the generator only rewrites them when stale.
2. Clears `tasks-out/*.bin` and `tasks-out/temp/*.bin`. Every binary is written
   again below, so a file left by an earlier run — or by an entry that has
   since left the manifest — cannot survive as a stale binary.
3. Assembles `assemble-tasks.asm` three times (`:shift=0/256/512`), writing
   `tasks-out/temp/<name>.{base,shift,check}.bin` for every manifest entry.
   (Why three? See §2.1 — two passes derive the fixup table, the third tests
   it.)
4. Runs `gen-fixups.asm`, which for each task **diffs the three code bodies**:
   every byte where `shift[i] == base[i] + 1` is an absolute high byte and
   becomes a fixup. It then verifies each fixup satisfies
   `base + 2 == check`, and that every *non*-fixup byte is identical in base
   and check. A task that is not truly position-independent **fails the
   build** here rather than misbehaving at runtime.
5. Emits the final binary into `tasks-out/<out>`, printing its code size and
   fixup count.
6. Writes `tasks-out/build.stamp`: a content hash of `tools/tasks.json` plus
   every `.asm`/`.inc` under `src/`, which is the input set the assembly reads
   (a task pulls shared files in with `.import source`). `build-reu.ps1`
   refuses to seed a set the sources have moved on from — see
   `tools/tasks-stamp.ps1`.

`tools/build-reu.ps1` then formats the REU filesystem and seeds every
manifest entry under its `fsName`, plus the fonts, `src/batch/*.bat`,
`src/banners/*.bnr`, `src/corpus/*.bas` and `music/*.mus`. The manifest order
is the order files land in the FS, so append new entries at the end to keep
the image layout stable.

> **Why the assembler files are generated.** KickAssembler needs a distinct
> `.segmentdef`/`outBin` per task, and a segment *name* must be a literal
> identifier — a computed name fails with `Not implemented`, a macro
> parameter as the name expands to `Invalid directive`, and `.import source`
> demands a string constant. So the per-task blocks cannot be produced inside
> the assembler and are emitted as text instead.

### 10.1 The quick way: `tools/new-task.ps1`

One command creates a task that assembles, passes every build gate and runs, and
does the bookkeeping this section describes:

```bash
pwsh -NoProfile -File tools/new-task.ps1 -Name hello -Kind tsk                                 # Linux/macOS
powershell -NoProfile -ExecutionPolicy Bypass -File tools/new-task.ps1 -Name hello -Kind tsk   # Windows
```

| Parameter | Meaning |
|---|---|
| `-Name` | the `run` name or command word, and the stem of the FS name: `a`-`z` and `0`-`9`, a letter first, at most **7** characters (the REU FS caps a filename at 11, extension included) |
| `-Kind` | `tsk` (a task, `src/tasks/dynamic/`) or `com` (a shell command, `src/tasks/cmd/`) |
| `-Libs` | *(optional)* libraries for the header's `libMask`, by file stem: `-Libs time,string`. Names: `time`, `fswrite`, `fsread`, `gfx`, `fp`, `string`, `sid`, `ipc`, `sprite`, `mouse`, `joy`, `screen`, `sprmult` |
| `-Note` | *(optional)* one line describing the task; it goes into the wrapper's header comment and the manifest's `note` |

What it does:

1. Writes `<name>.asm` (the header: §4's fields, `HeaderTail`, and the
   entry-first `.assert` of §7.1) and `<name>.inc` (the body):
   - a **`.tsk`** allocates a hires-text surface, shows it with `kSwitchView` so
     it has the display and the keyboard, prints one line and exits on `q` — the
     shell comes back. It is `KF_RE_RUNNABLE`;
   - a **`.com`** shares the shell's screen (`gettid` → `taskParent` →
     `kShareScreen`), prints one line followed by any arguments, and exits. It
     always declares `screen.lib`, because `kShareScreen` is in it.
2. Appends the entry to the end of `tools/tasks.json` (§10: appending keeps the
   image layout stable) and runs `tools/gen-task-asm.ps1`.
3. For a `.com`, adds its `$LiveLazy` row to `tools/check-pool-budget.ps1`, so
   the pool budget counts the `screen.lib` it loads.
4. Prints what is left: `build-tasks.ps1`, `build-reu.ps1`, then `run <name>`
   or the command word.

It refuses, and writes nothing, when the name breaks the rules above, when the
manifest already has the name or the FS name, when the wrapper or body file
exists, or when a label the template defines (`<name>`, `<name>BinStart`,
`<name>Msg`, …) is already defined anywhere under `src/` — every task is
assembled in one run, in one global namespace.

From there the files are yours: replace the body, keep the entry label first,
and keep `libMask` in step with what the code calls (§6). When the code calls a
**lazy** library, add the task's row to `$LiveLazy` in
`tools/check-pool-budget.ps1` — which libraries a task loads is a property of
its code, so the script cannot know it; when `-Libs` names a lazy library it
prints the row to add.

---

## 11. Testing it on the machine

1. Rebuild tasks and the REU (above). **No kernel rebuild is needed** — the
   kernel does not embed tasks.
2. Boot. `dir` should list your new `hello.tsk` / `hello.com`.
3. `.tsk`: `run hello`. `ps` should show it with its code address, size and
   pool usage; `view <id>` to look at its surface; `q` on its screen to leave
   (`kill <id>` from the prompt also stops it).
4. `.com`: type `hi world` at the prompt. It should print and return you
   to the prompt.

**Watch out:** the REU filesystem persists. VICE is launched with
`-reuimagerw`, so a session writes the image back and a stale binary can
shadow a fresh build. If you change a task's source and the old behaviour
persists:

- prefer the **"Build & Launch with fresh REU"** flow, which rebuilds
  `reu/REU.bin` before starting VICE, or
- `del hello` in the shell and re-seed, or
- delete `reu/REU.bin` and rebuild it.

A stale **`tasks-out/`** is caught before the image is written: `build-reu.ps1`
refuses to seed when the sources have changed since the last task build, because
the image would otherwise hold the old binary while every other check still
passed — see `tools/tasks-stamp.ps1`.

Also note the loader keys **shared-code residency on the name in the header**,
not the FS filename: if you change a reentrant task's name, remember that
both the wrapper's name and the manifest `fsName` describe the same thing
from different sides.

### 11.1 Driving all of this from VS Code (F5)

Everything above is also one keypress. `launch.json` defines two VICE
configurations, and both are launched with `-reuimagerw`, so the session writes
the REU image back on exit:

| Configuration (Run and Debug view) | Builds first | Use when |
|---|---|---|
| **Build & Launch with REU** | the kernel only (`VS64: Build`) | kernel-only changes; the existing `reu/REU.bin` is current |
| **Build & Launch with fresh REU** | kernel + dynamic tasks + a fresh filesystem (`Prepare fresh REU`) | **you changed, added or removed a task** — this is the one you want |
| **Publish binaries** | the kernel only (`VS64: Build`) | you are publishing: it copies `build/gordon-os.prg` and `reu/REU.bin` into the binaries clone, commits and pushes — a missing artifact is built first |

So the normal loop for task work is: edit your `.asm`/`.inc`, pick **"Build &
Launch with fresh REU"** in the Run and Debug view, press **F5**. The task
binaries are rebuilt, `reu/REU.bin` is regenerated, VICE starts, and you can
`run <name>` at the prompt.

> **The trap:** "Build & Launch with REU" does **not** rebuild dynamic tasks. Use
> it after a task change and you boot the *previous* binary — and because the
> session writes the image back, the stale copy persists. When a change seems to
> have no effect at all, this is why.

The same steps are available individually under **Terminal → Run Task**, which is
handy when you want the output without starting the emulator:

| Task | Runs |
|---|---|
| **Build dynamic tasks** | `tools/build-tasks.ps1` — regenerates both pipeline files from `tools/tasks.json`, then assembles and emits every task |
| **Build REU** | `tools/build-reu.ps1` — reseeds `reu/REU.bin` and `reu/REU-C64U.bin` from `tasks-out/` |
| **Build dynamic tasks + REU** | both, in order |
| **VS64: Build** | the kernel through VS64/Ninja, assert-safe via `tools/kick.ps1` |
| **Prepare fresh REU** | kernel + tasks + REU |
| **VICE with REU** / **VICE with fresh REU** | the two launch flows above, without F5 |
| **Publish binaries** | `tools/publish-binaries.ps1` — no kernel build up front, so whatever is in `build/` is what gets published (a *missing* PRG or REU image is built on the spot); the F5 target always rebuilds first |

Changing only task sources never *requires* a kernel rebuild — the kernel does not
embed task binaries or a seed table.

---

## 12. Troubleshooting

The shell prints a message per loader error code. What to check:

| Message | Loader code | Likely cause |
|---|---|---|
| `? no free dyn slots` | 0 | The dynamic-table is full (8 entries). Kill something and retry. |
| `? bad task file` | 1 | Fixup offset past the end of the code body — nearly always the **entry label is not the first label in the body**, or the `code size` field is wrong. Also: the generated `FF FF` terminator ran past the header page. |
| `? not relocatable` | 2 | The binary's `flags` field does not set `KF_RELOCATABLE`. Every GordonOS task and library must set it — a fixed-address image is refused. |
| `? address in use` | 3 | The task's reserved region overlaps a resident task (e.g. its program-RAM block). |
| `? no space in pool` | 4 | No *contiguous* run of free pool pages large enough. Total free pages is not enough — the pool allocator needs a single run. Kill tasks, or `compact` the FS, or make the task smaller. |
| `? no fs or not found` | 5 | The FS filename does not match — check `fsName` in the manifest (`.com` vs `.tsk`) and that you rebuilt the REU. |
| `? origin not aligned` | 8 | The origin field is not page-aligned. |
| `? pages required` | 9 | `KF_MALLOC_RAM` set with `kArg+2/+3` = 0 pages. |
| `? too many shared tasks` | 10 | The shared-code residency table (4 records) is full of reentrant binaries. |
| `? already running` | 11 | Non-reentrant task, second `run`. Add `KF_RE_RUNNABLE` or `KF_REENTRANT`. |
| `? instance heap full` | 12 | Out of instance-buffer space. Reduce `data_size`. |
| `? no free task slots` | 13 | All 20 task slots are in use. |
| `? built for another gordonOS` | 14 | The binary's byte 255 is not this kernel's `TASK_ABI`: the image (or `tasks-out/`) is older than the kernel. Rebuild the tasks and reseed — see §4.1. |
| `? no screens available` | — | All 28 REU surface slots are taken (`kAllocScreen` returned carry set). |

Build-time failures you may meet:

| Error | Meaning |
|---|---|
| `: header overflow` | The header page cannot hold the 14 fixed bytes, the name and the 4-byte fixup trailer. Shorten the task's `name`. |
| `: non-fixup byte changed at code offset N` | Your code is not position-independent at that offset — an absolute reference that the diff could not classify (often a 16-bit address written as two separate immediates, or a data table of addresses). |
| `: fixup verify failed at code offset N` | A byte moved by one page but did not move by two in the `+$200` variant — usually an address into a region that is not page-aligned. |
| `Invalid directive`, `Import source must be given a string constant` | You hand-edited a generated file. Regenerate it. |
| `.assert` failures | `tools/kick.ps1` makes them fatal on purpose. Read the assertion message. |

---

## 13. Checklists

**New `.tsk`**

`tools/new-task.ps1 -Name <name> -Kind tsk` (§10.1) gives you 1-5 and 7-10 in a
task that already runs; then step 11, and step 6 when your code needs it.

1. `src/tasks/dynamic/<name>.asm` (wrapper) + `<name>.inc` (body).
2. Entry label first in the body; helpers and data after it.
3. Unique label prefix; no `.pc` in the source.
4. Version: `$03` unless you have a reason for `$02`.
5. Flags: `KF_RELOCATABLE` + `KF_RE_RUNNABLE` (or `KF_REENTRANT`); add
   `KF_NOT_EVICTABLE` only if you must.
6. `data_size` / `zp_base`+`zp_len` if you need private or ZP state.
7. `libMask` for every library you call.
8. Allocate a surface with `kAllocScreen` (check carry), or share one.
9. A **quit path** (a key, a command, or a menu action) that ends in `syscall 0`
   — a task that only loops forever can strand the shell (§7).
10. Manifest entry with `kind: "tsk"` and `fsName: "<name>.tsk"`.
11. Build tasks → build REU → `run <name>`.

**New `.com`**

`tools/new-task.ps1 -Name <name> -Kind com` (§10.1) does 1-6 and adds the
`$LiveLazy` row; then step 7.

1. `src/tasks/cmd/<name>.asm` (wrapper) + `<name>.inc` (body).
2. Same header rules, flags `$01`.
3. `gettid` → `taskParent` → `kShareScreen` before printing.
4. Arguments from `cmdArgsBuf`; names capped at 11 characters.
5. `syscall 0` on **every** exit path.
6. Manifest entry with `kind: "com"` and `fsName: "<name>.com"`.
7. Build tasks → build REU → type the command word at the prompt.

---

## 14. Reference tables

### Fixup budget

There is no ceiling on the fixup count. The table lives in the file after the
code body and is streamed in 128-entry chunks at load time, so a task with
2,000 relocations loads the same way as one with none.

The only size constraint is the header page itself — `14 + name_len + 4 ≤ 256`
— which the build enforces with `header overflow`, and which no realistic name
approaches.

### Pool

| | |
|---|---|
| Pool base / size | `POOL_BASE = $5300`, `POOL_PAGES = 115` × 256B = 29,440 bytes |
| Origin field | **nominal only.** The loader places the code wherever the pool has room and uses `origin` solely to compute the fixup delta — a task may declare `$C200` and still load into the `$5300-$C5FF` pool. |
| Allocation | **contiguous pages only** — this is why `? no space in pool` can appear with free pages remaining |
| Placement | **task code/RAM/`kMalloc` grow up from the bottom; libraries come down from the top.** An exiting task's pages always rejoin the contiguous task region, and a library can never sit between two task blocks. Neither kind reserves pages, and both directions make the same fit decision — a load fails only when no run of that size exists |
| Diagnosing `? no space in pool` | `pool`'s used/free come from the **tables**, so a correct-looking `pool` with a failing load means *placement*, not shortage. Compare the `pg` column with a fresh boot: a library whose `pg` moved (e.g. `19` → `59`) was freed and re-loaded, i.e. its declaring task was evicted. Check the largest free **run** too — `basic` needs 65 contiguous pages for its code alone |
| Eviction | when a new task does not fit, the loader cold-swaps the largest suspectable task out (its code pages are freed and it is re-loaded on demand at its entry point, losing program state) |

### Surface slots

| | |
|---|---|
| Slots | 28 REU surfaces, 10 KB each |
| Allocate | `kAllocScreen` (A = mode, `kArg` = colours) |
| Share | `kShareScreen` (X = target) |
| Free | `kFreeScreen` — only the owner can free; `SYS_EXIT` frees it for you |
| Display | the focused task's surface; `view <id>` / `kSwitchView` to look at another |

### Where things live

| What | Where |
|---|---|
| Task wrapper + body | `src/tasks/dynamic/` |
| Command wrapper + body | `src/tasks/cmd/` |
| Libraries | `src/libs/` |
| Manifest | `tools/tasks.json` |
| Generated: stage 1 / stage 2 | `tools/assemble-tasks.asm`, `tools/gen-fixups.asm` |
| Generator | `tools/gen-task-asm.ps1` |
| Build scripts | `tools/build-tasks.ps1`, `tools/build-reu.ps1` |
| Output | `tasks-out/*.bin`, seeded into `reu/REU.bin` |
| Kernel API | [kernel.md](kernel.md) |
| Syscalls | [syscall.md](syscall.md) |
| Libraries | [dynamic-libraries.md](dynamic-libraries.md) |

---

## 15. The per-task REU workspace

Every task slot owns **4KB of REU scratch** that the kernel never allocates into:
slot *n* is at `REU_WS_BASE + n × REU_WS_SIZE`, where both constants come from
`src/kernel/kernel-shared.inc` (so `kernel-data.inc` gives them to the task build
for free).

**There is no kernel call to ask for it.** A task learns its own slot from
`SYS_GETTID` and does the arithmetic — the same shape the kernel's own
`clearSlotWorkspace` uses:

```asm
    lda #SYS_GETTID
    jsr syscall                 // A = this task's slot
    ldy #WS_SLOT
    sta (dataPtr),y             // park it in your instance buffer

    lda #0
    sta kArg                    // REU addr lo -- REU_WS_BASE is page-aligned
    lda (dataPtr),y             // ...y is still WS_SLOT
    asl
    asl
    asl
    asl                         // slot x 16 IS the high byte of slot x $1000
    sta kArg+1
    lda #REU_WS_BANK
    adc #0                      // the shift's carry: slots 16-23 are in bank 249
    sta kArg+2
```

`kArg..kArg+2` is then a ready 24-bit REU address for `kReuToC64` /
`kReuFromC64` — set `kArg+3/+4` to the length and `kPtr` to the C64 end. The
`adc #0` is not decoration: with 20 slots × 4KB the region is 80KB, so slots
16-23 genuinely cross into the next bank, and dropping it would point them 64KB
low.

> ⚠️ **Take the bank from `REU_WS_BANK`, never from `#>REU_WS_BASE`.** KickAssembler's
> `>` takes bits 8-15 of the value, so for `$F80000` it yields `$00`, and a task that
> wrote that into `kArg+2` addressed **bank 0** — 4KB into the REU's low memory, over the
> FS allocator's neighbourhood — instead of bank 248. `kernel-shared.inc` names the bank
> byte for exactly this reason.

**The workspace is zeroed when your task is spawned**, by `clearSlotWorkspace`
in the kernel's spawn path. That costs 4KB of DMA fill (about 4 ms) per spawn, so
it is the one clear on that path you can feel — but it is what makes the region
*defined*: slots are recycled, and without it a task would start with whatever
the previous occupant of its slot left behind. The boot task (slot 0) does not go
through the spawn path, so its workspace is whatever the REU image holds.

`ws` (`src/tasks/cmd/ws.inc`) is the worked example: run it twice and it must
report `FRESH OK` both times, which is the difference between a real per-spawn
clear and a boot-time coincidence.

### Using it: a block to park and put back

**`grpaint`** keeps the saved copy of its tool band in the workspace — 640 pixel
bytes at offset 0 and the 80-byte colour matrix at 640 — so the band can hide
while a gesture runs. A table row holds the three things a transfer needs (the
C64 end, the length, the offset in the workspace) and one routine makes all four
calls: band → REU, matrix → REU, and each one back again.

```asm
//  One row per image: the C64 end, the length, the workspace offset, and two spare
//  bytes so a row is eight long -- which makes the row index one shift.
gpDmaImg:
    .byte <GP_PK_SCR0, >GP_PK_SCR0, <GP_PK_LEN, >GP_PK_LEN, <GP_WS_PIX, >GP_WS_PIX, 0, 0
    .byte <GP_PK_MAT0, >GP_PK_MAT0, <GP_PK_MLEN, >GP_PK_MLEN, <GP_WS_MAT, >GP_WS_MAT, 0, 0

//  kArg+1/+2 = this slot's workspace hi byte and bank, seated from SYS_GETTID.
gpWsBase:
    lda #SYS_GETTID
    jsr syscall                 // A = this task's slot
    asl
    asl
    asl
    asl                         // slot x 16 IS the hi byte of slot x $1000
    sta kArg+1
    lda #REU_WS_BANK
    adc #0                      // the shift's carry: slots past 15 are in bank 249
    sta kArg+2
    rts

//  ...then, per transfer, the row's offset goes into the address with its carry:
    lda #<GP_WS_PIX             // the row's offset, low byte
    sta kArg
    lda #>GP_WS_PIX             // ...and high byte, added to the slot's base
    clc
    adc kArg+1
    sta kArg+1
    bcc gpSeatDone
    inc kArg+2                  // only reachable when slot x 16 is near $FF
gpSeatDone:
    jmp kReuFromC64             // out; kReuToC64 is the way back
```

The offset is at most two pages, so the carry into the bank is rare — but a
`bcc` that skips `inc kArg+2` puts slots 15-23 a bank low, so it has to be
there.

### Using it: a buffer too big to keep in RAM

**`musedit`** keeps its whole undo stack in the workspace — 4096 bytes, read and
written **a byte at a time**, so the editor carries no window page, no dirty
flag and no page-boundary arithmetic. The cursor is a 16-bit offset in the
instance buffer; its high byte *is* the page, which is what makes seating the
address two loads and an add:

```asm
muUndoAt:                       // kArg = the workspace byte at the cursor, len 1
    lda muUcOf                  // the offset's low byte
    sta kArg
    lda muUcPg                  // its high byte, plus the slot's base
    clc
    adc muUndoHi                // slot x 16
    sta kArg+1
    lda muUndoBank
    adc #0                      // the add's carry
    sta kArg+2
    lda #1
    sta kArg+3                  // length = 1
    lda #0
    sta kArg+4
    lda #<muUcTmp               // the C64 end: one byte of scratch
    sta kPtr
    lda #>muUcTmp
    sta kPtr+1
    rts

muUndoGet:                      // A = the byte at the cursor; the cursor advances
    lda kPtr                    // a caller may be holding an image address here
    pha
    lda kPtr+1
    pha
    jsr muUndoAt
    jsr kReuToC64
    jsr muUndoNext
    pla
    sta kPtr+1
    pla
    sta kPtr
    lda muUcTmp
    rts
```

⚠️ That `kPtr` save is not decoration. `kReuToC64`/`kReuFromC64` leave `X` and
`Y` alone, but they **read `kPtr`**, so the helper has to point it at its own
scratch — and a caller that keeps an image address in `kPtr` across the call
(`sta (kPtr),y` while copying the stack into the image) would then write through
the scratch instead. A byte-at-a-time helper therefore restores `kPtr` before it
returns.

### Using it: keep offsets, not addresses

A task's slot cannot change while it runs, so a cached workspace address looks
tempting. Store **offsets** instead and seat the slot base where you use it: the
four lines of `SYS_GETTID` arithmetic then live in one routine, and a table of
offsets (`gpDmaImg` above) can describe several buffers in the one region
without any of them knowing the slot.

**What it is not for.** The 6502 cannot read or write an REU byte in place —
every access is a DMA — so the workspace holds *parked* data: a saved copy, a
buffer you move in chunks, a stack you page through. Anything the CPU addresses
directly (a bounce window, a row buffer, a music player's page) stays in C64
RAM. And nothing survives the task: the region is zeroed when the next task is
spawned into the slot.

---

## 16. Overlays

An overlay keeps code that a task runs rarely in the REU, in **overlay files** beside the
task's own file, and brings it into a **window** inside the task's code image when it is
needed. The task's code shrinks by the overlays' size less the window's, and so does what
it holds in the pool while it is alive — the only lever that lowers a task's peak footprint
(a lazy library is held once called, the instance-buffer heap is 704 B shared by every
task, `kMalloc` is pool pages). A task can keep up to ten overlay files of 64 KB each, so its
overlay code can be many times what the pool could ever hold at once. `ovltest.com`
(`src/tasks/cmd/ovltest*.{asm,inc}`) is a complete assembly example, `covl.com`
(`src/c/covl.c`, `src/c/covl_ov*.c`) is the C example, and `prolog` and `musedit`
are the real users; the library's reference
is [lib-overlay.md](lib-overlay.md), the design and its reasoning the overlays plan
(`Documents/GordonOSPlans/overlays-plan.md`, outside this repository).

**How it works.** The build assembles each overlay at the window's address, derives its
fixups exactly as a task body's (the three-assembly diff and check of §10), and writes the
overlay files: `<stem>.ovl` with the directory, then `<stem>.ov1` .. `<stem>.ov9` for any
further files, `<stem>` being the task's FS name before the dot. `overlay.lib` (lib 13,
lazy, shared by every task that uses overlays) finds the files with the kernel's resident
`kReuFindFile`, reads an overlay with its own REU transfers and adds the task's page delta
(from `taskHi`) to each fixup. The loader and the task's own file are untouched: no header
field, no `TASK_ABI` change.

### Which tasks can use them

| | Overlays |
|---|---|
| `.tsk` and `.com`, relocatable, re-runnable, pinned or evictable | yes — eviction is a cold restart, so the window comes back empty and loads again on the next entry |
| `KF_REENTRANT` | **no**: its instances share one code copy and so one window (`check-task-headers.py` refuses it on the built header) |
| a library | **no**: it is shared by every task that loads it (the generator and `check-task-headers.py` refuse it) |
| a task with thread children | yes, but nothing a child reaches may be in an overlay |

The task declares **`LIB_OVERLAY`** (`$2000`). `overlay.lib` is 5 pool pages, held while any
task that called it is alive, and counted in the task's `$LiveLazy` row of
`tools/check-pool-budget.ps1`.

### Adding overlays to a task

**1. The manifest.** One object in the task's `tools/tasks.json` entry:

```json
"overlays": { "size": 512, "manager": "myOvm",
              "files": [ [ "src/tasks/dynamic/my-ov0.inc", "src/tasks/dynamic/my-ov1.inc" ],
                         [ "src/tasks/dynamic/my-ov2.inc" ] ] }
```

| Field | Meaning |
|---|---|
| `size` | the window's size in bytes, 1-4,096: at least the largest overlay |
| `manager` | the label of the task's `OvManager` call |
| `files` | one list of overlay sources per overlay file, 1-10 files; or `sources`: one list, one file |

Overlays are numbered across the files in order (above: 0 and 1 in `my.ovl`, 2 in `my.ov1`),
up to 31 of them. Each file is at most 64 KB — a filesystem file's size is 16-bit — and the
build refuses one that is larger. The generator defines `<name>OvWinSize`, `<name>OvCount`
and `<name>OvNames` (the files' FS names) before the task's source, `<name>` being the
manifest's `name`.

**2. The manager**, once, in the task's resident code:

```asm
myOvm:      :OvManager(myOvWinSize, myOvCount, myOvNames, 0)   // 0: no hook
```

It assembles the task's glue (`myOvm.init`, `myOvm.ensure`, `myOvm.reset`), its control
block, the files' names and the window (`myOvm.win`). The last argument is a **hook**: a
routine called after every change, for a task that has to invalidate something of its own
when the window changes.

**3. Startup.** Call `init` once, before any entry:

```asm
    jsr myOvm.init               // C=1: no overlays (a file missing, or another build's)
```

On C=1 every entry refuses with `OV_ERR_NOFILE`; the task decides whether to carry on
without the overlay code or to report and exit. Its first call loads `overlay.lib`.

**4. Entries.** Each entry point gets a resident stub:

```asm
openPanel:  :OvEntry(myOvm.ensure, myOvm.depth, 1, panelMain, ovFailed)
```

A caller `jsr openPanel`s as it would `jsr panelMain`. The stub makes overlay 1 resident
(one compare and a branch, in the task, when it already is), calls `panelMain` in the
window and returns its A and flags. A and the flags reach `panelMain` as the caller had
them; X and Y do not survive a change. A refused entry jumps to `ovFailed` with `OV_ERR_*`
in A, with the stub's own pushes dropped, so `ovFailed`'s `rts` returns to the stub's caller.

**5. Stack resets.** Every path that resets the task's stack — an error handler that
`txs`es, a warm start, an abort — calls `myOvm.reset`, which clears the depth the stubs
keep. A task whose overlays only ever return needs nothing.

**6. Build, seed, run** as for any task (§10, §11): the overlay files go into the image
beside the task. The build prints each overlay's size and fixup count, and
`check-task-headers.py` lists the overlay count (`ovl` column) and checks the files.

### C tasks

A C task (`"lang": "c"`) uses the same overlay file format, but its overlay sources are
C files with one entry function each. The manifest has no `manager`; each overlay object
names its `source` and `entry`:

```json
"overlays": { "size": 128, "files": [
    [ { "source": "src/c/covl_ov0.c", "entry": "covl_ov0" } ],
    [ { "source": "src/c/covl_ov1.c", "entry": "covl_ov1" } ] ] }
```

`tools/cc-build.py` compiles each source, links it at the window address against the
resident task's symbols with `cfg/gos-ovl.cfg` and the GOS output writer (which supplies
the body and fixup table directly), checks the entry is at the window start and writes the
files and the task's build stamp. It also generates `gos_ov_window`, the control block and
the `gos_ov_init` / `gos_ov_change` / `gos_ov_enter` / `gos_ov_leave` helpers in the task
(`<gordonos.h>` declares them). `gos_ov_enter` marks the overlay active in `OVB_DEPTH`;
call `gos_ov_leave` when its entry returns, so a nested change is refused with
`OV_ERR_BUSY`. The `entry` function must be the first and non-static function in the
source, because the caller invokes it at the window's first byte. An overlay may call
resident task functions and globals and use read-only `const` data, but the build refuses
writable `DATA`/`BSS` (overlays hold no state); a library binding an overlay calls must
already be linked into the resident task so it is in the task's `libMask`. `covl.com`
(`src/c/covl.c`, `src/c/covl_ov0.c`, `src/c/covl_ov1.c`) is the worked example; see
[c.md](c.md) and [c-reference.md](c-reference.md).

### What `ensure` returns

`myOvm.ensure` (A = the overlay) returns C=0 with the overlay in the window, or C=1:

| A | Constant | Meaning |
|---|---|---|
| 1 | `OV_ERR_NOFILE` | `init` failed or was not called |
| 2 | `OV_ERR_BUSY` | an overlay is on the stack (rule 1 below) — the window is untouched |
| 3 | `OV_ERR_RANGE` | no such overlay |
| 4 | `OV_ERR_READ` | an entry is bad or a read would pass the end of its file; the window holds no overlay, and the next entry loads again |

A change clobbers A, X, Y and `kArg`..`kArg+7`, and gives `kPtr` and `srcPtr` back as they
were. Interrupts are off only while a read is set up and its result used.

### Rules

1. **Never replace an overlay that is on the stack.** While overlay A runs, nothing it calls
   — directly or through resident code — may enter overlay B. The stubs refuse it at run
   time (`OV_ERR_BUSY`); choose the overlay sets so it cannot happen. Watch resident code
   that an overlay calls and that itself enters an overlay.
2. **An overlay holds no state.** It is reloaded from its file each time it comes back, so a
   variable, a buffer or a self-modified operand in it resets without warning.
3. **Nothing outside the main thread enters a window**: no thread child, frame hook, NMI or
   IRQ path.
4. **Keep no address into the window** across calls, except the stubs'.
5. **Keep hot paths resident.** A change costs its bytes and fixups (below); code in a loop
   belongs in an overlay only if nothing else in the loop needs a different one.
6. **Every stack reset calls `reset`.**
7. **The window holds the largest overlay**, and is the price paid back: overlays of
   similar sizes save the most, and one much larger than the rest is worth splitting.

### What it costs

| | Cycles |
|---|---:|
| an entry whose overlay is resident | ~70 (the stub's pushes, `ensure`'s 14, the depth bracket) |
| a change: 29 B and 4 fixups | 1,471 |
| a change: 363 B and 48 fixups | 4,438 |

These are `measure-cycles.py --only overlay`'s rows, everything included: the library's
work, its REU programming and one stall cycle per byte moved. A task that uses overlays
carries its glue, a control block of 17 bytes plus 5 per file, the files' names, a 27-byte
stub per entry point and its window; `overlay.lib` is shared.

### What the build checks

- each overlay fits the window (an `.assert` at assembly, and `gen-fixups.asm` again), and
  the window reserves exactly `size` bytes;
- each overlay's fixups are right and every other byte position-independent, in all three
  assemblies;
- each overlay file is at most 64 KB;
- the files are well-formed (`check-task-headers.py`): the directory, every further file's
  head, every body inside its file and the window, every table in order and
  `$FFFF`-terminated, nothing after a file's last overlay.

A **build stamp** in the files and in the task's code ties them to the build that made them:
`init` refuses a set in which any file is missing or another build's, so a task never loads
bytes it was not built with.

### Tests

`tests/py65/overlay_load.py` runs the task's glue and `overlay.lib` as built, on
`ovltest.com` at two load pages: every overlay against the check assembly and the fixup
tables, every refusal, files across a bank boundary and a 512 KB step, an overlay 40 KB
into a file and a read past 64 KB, and a change interrupted by another task's change.
`ovltest` at the shell runs nine checks in the real system and prints how many passed.


---

## 17. C tasks

The C guide is [c.md](c.md) and the complete language and API reference is
[c-reference.md](c-reference.md). This section is the task-author's build-side view.

A C source (`src/c/*.c`) builds into the same relocatable task binary as an assembly task:
the same header, the same code body at file offset 256, the same fixup table and the same
`libMask` rules. What differs is the producer: `tools/cc-build.py` compiles with cc65 and
links with `ld65 -t gos` and `cfg/gos.cfg`; ld65's GOS output format evaluates each
expression at the base layout and at `+$100`/`+$200` page shifts and writes the header,
body, fixup table and sentinel directly, then `tools/cc-build.py` copies it to
`tasks-out/<name>.bin`. C overlays use the same writer through `cfg/gos-ovl.cfg`. The manifest entry
carries `"lang": "c"`, and `tools/build-tasks.ps1` sends it to that script instead of
KickAssembler. A C task may also have overlays: `tools/cc-build.py` compiles and packs the
C overlay sources into `<stem>.ovl` / `<stem>.ov1` and generates the task-side glue (§16).

What this asks of the header:

- **The origin is the header page**, so the body runs at `origin + 256` — the same rule as
  an assembly task. The GOS link starts there, and the loader's fixup delta is
  `load_page - (origin_page + 1)`.
- **The code size is the trimmed body** (the map's highest segment end, including the
  zero-filled BSS), and the fixup table follows it exactly as `check-task-headers.py` expects.
- **`dataSize` is the C software stack's home**: `crt0` sets `sp` to `dataPtr + dataSize`,
  and the instance buffer is the stack, so a task that needs more than 255 bytes of stack or
  locals `kMalloc`s a buffer.
- **`zpBase`/`zpLen` is the task's zero-page window**: `$02/$50` holds the fixed C
  runtime block (`CRT_ZP`: 36 B `zeropage.s` + 31 B `fmtvars.s`, allocated once from the
  manifest's fixed claims and `$0B-$4D` with today's libraries) plus room for task-private
  `ZEROPAGE`; a task using `fp.lib` declares `$02/$C4` for the `$90-$C5` float window.
  Every fixed-ZP owner declares its range as `zpReserved` (libraries) or in
  `crtZpReserved` (the C runtime); a `zpReserved` item may omit `base` to have the build
  allocate one. `cc-build.py` requires the task window to cover the runtime block and
  every linked library's range and places task-private `ZEROPAGE` in the lowest free run
  that avoids them.
- **`libMask` is derived from the link**, not declared: the map's imports name the bindings
  the program calls, and cc-build ORs their library bits into the header. Lazy libraries
  still load on first use through their call entry; `check-pool-budget.ps1` reads the mask
  from the header plus the task's `$LiveLazy` row.
- **`"rerunnable": true` adds `KF_RE_RUNNABLE`** to a C task's header, so a second `run`
  loads a fresh pool copy instead of being refused; use it only when two copies fit the pool
  and the task owns no shared state (`csprdm1` and `csprdm2` are two).
- **`"notEvictable": true` adds `KF_NOT_EVICTABLE`** (pinned): pool eviction never swaps the
  task out; use it only when a cold restart would lose state the user cares about.
- **`KF_REENTRANT` is not supported for C tasks.** C globals, statics, BSS and the runtime's
  `argv`/stdio/error buffers live in the code image, which a reentrant task shares between
  its instances; the shared BSS image and buffers would corrupt each other. `cc-build.py`
  refuses `"reentrant": true` in a C manifest entry and `check-task-headers.py` refuses a C
  binary carrying `KF_REENTRANT`. Use `"rerunnable": true` for multiple instances, or write
  the shared-code task in assembly (§5.1).
- **`"args": true` links the argv splitter** for a C task whose `main` takes
  `argc`/`argv`; a `main (void)` task omits it and does not carry `args.s`. `cc-build.py`
  refuses a C source whose `main` takes parameters without the flag.
- **`.tsk` adds `KF_TAKES_ARGS`** automatically; a `.com` reads the shell's `cmdArgsBuf`
  instead. `KF_NEEDS_SCREEN` and `KF_MALLOC_RAM` are not exposed by the C build.
- **A `.com` gets `-DGOS_COM=1`** and uses the shell's screen and `cmdArgsBuf`; a `.tsk`
  allocates its own surface, switches the view and takes its arguments from the instance
  buffer (`KF_TAKES_ARGS`). A task with `"args": true` also gets `-DGOS_ARGS=1`.

### Extra sources and headers

A C task's manifest entry may carry `extraSources`, a list of repository-relative `.c` or
`.s` files that are compiled/assembled and linked into the same task. This is how a task is
split across C files and how it gets a hand-written assembly routine (for example the
NMI-safe frame hook in [c-reference.md](c-reference.md)):

```json
{ "name": "mytsk", "source": "src/c/mytsk.c",
  "extraSources": ["src/c/mytsk_ui.c", "src/c/my_hook.s"],
  "origin": "$5000", "fsName": "mytsk.tsk", "kind": "tsk", "lang": "c",
  "dataSize": 128, "zpBase": "$02", "zpLen": "$50" }
```

- **`.c` extras** are compiled with `cl65 -t gos -c`, like the main source. They see the
  same include paths (`src/clib` and `src/clib/include`) and the same
  `GOS_COM`/`GOS_ARGS`/`GOS_ZP_*` defines.
- **`.s` extras** are assembled by ca65 through `cl65 -c`; put `.export _name` in the
  assembly file to expose `name` to C, and use `.segment "CODE"`/`.segment "BSS"` for its
  code and data. The GOS relocation pass covers the object too, so absolute high bytes in
  the assembly are emitted as task fixups.
- **Unique stems and labels:** every source in one task needs a distinct file stem (the
  build names objects after it, and a `.c` with the same stem as a `.s` is rejected because
  cl65 would overwrite the hand-written file with its intermediate). Global labels must be
  unique across all linked objects.
- **Headers (`.h`) are not `extraSources`:** a header is included by the preprocessor, not
  compiled on its own. Put a task-local header beside its `.c` (`src/c/mytsk.h`) and use
  `#include "mytsk.h"`; quoted includes search the including file's directory first, so no
  extra include flag is needed. Put an include guard around it and keep only declarations,
  macros and `extern` prototypes there; define the functions and variables in one `.c`
  file. A typical split task has `src/c/mytsk.c` (the manifest `source`),
  `src/c/mytsk_ui.c` (in `extraSources`) and `src/c/mytsk.h` (included by both, not in the
  manifest); [c.md](c.md) shows the three files. Runtime headers live in
  `src/clib/include/`; there is no per-task `includeDirs` manifest field, so use a
  relative path for a shared header outside the task folder. The build stamp hashes every
  `.h` under `src/`, so a header edit marks the tasks stale; the header itself is never
  seeded into the REU image.

For a frame hook, create `src/c/my_hook.s` (and optionally a `src/c/my_hook.h` declaring
`extern void my_hook (void);` for the C files), list the `.s` in `extraSources`, include
the `.h` in the C source, and install the address with the frame-state tables in
`c-reference.md`. Build with `python tools/cc-build.py --only mytsk` first, then
`tools/build-tasks.ps1` and `tools/build-reu.ps1`.

The runtime, the bindings, the charset and the commands are in **[c.md](c.md)**; the
complete language and API reference is **[c-reference.md](c-reference.md)**. The one
thing the task rules add for C: the hardware stack is 247 bytes from SP = `$F7`, and a
recursive C call chain deep enough to cross it dies; the deepest a `printf` reaches is
recorded by `tests/py65/c_task_load.py`.

A C task can also spawn thread children with `gos_thread_spawn` (`src/clib/thread.s`):
each child is a `SYS_THREADSPAWN` task sharing the parent's code pages and globals, with
its own slot, hardware stack, ZP window and a 128-byte C software stack from the runtime
table (`GOS_THREAD_MAX = 4`). The parent must `gos_thread_join` or `gos_thread_kill` every
child before returning from `main`; a child must not enter an overlay or call `gos_data()`.
`cthread` (`src/c/cthread.c`) is the worked example and `tests/py65/c_thread.py` the gate.
