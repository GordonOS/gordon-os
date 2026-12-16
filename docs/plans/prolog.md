# A Prolog interpreter for GordonOS -- the plan

> Working plan. It describes work to be done, so it lives in the repo until the
> last step is done; it is then retired to `Documents/GordonOSPlans/`. It is not
> documentation: the guide that ships is `docs/prolog.md` (step S16).

## 1. What is being built

A Prolog interpreter that runs as a GordonOS task:

```
run prolog
```

takes the display, shows the `?- ` prompt, and answers queries against a
database the user types at the prompt or loads from the REU filesystem.
Programs are saved back to the REU filesystem as text, so `type` and `edit`
work on them too.

Decisions already taken (not open again):

| Decision | Answer |
|---|---|
| Syntax | **Edinburgh** -- `foo(X, [a, b]) :- bar(X).`, variables with an uppercase letter, atoms lowercase |
| Integers | **32-bit**, signed |
| Storage | **read/write** from the REU filesystem, plus a **64 KB REU database file** for a database larger than RAM (S13) |
| Shape | `run prolog` -- an interactive interpreter on its own screen, like `basic` and `musedit` |
| Garbage collection | **yes**, a sliding mark-compact collector in an overlay piece, run between units of work (S10, section 4.4) |
| Overlays | **yes**, through `overlay.lib` and nothing else -- cold pieces behind one window: six from S9, the collector's from S10 (section 4.8) |
| Characters the C64 lacks | five keys (SHIFT+`-`, SHIFT+`=`, SHIFT+`*`, SHIFT+up-arrow, SHIFT+`@` in `keyTableShift`) and a fourth font, `prolog.fnt` -- `gordon.fnt` plus the five glyphs (`_`, `\`, `{`, `}`, `@`), installed by the interpreter while it runs and restored on exit (S3a, section 4.11); `gordon.fnt` is **not** modified; `not/1` is accepted as the `\+` alias |

Out of scope: a second dialect, a compiler to 6502, an embedding API for other
tasks, ISO streams and exceptions, floating point.

### What was looked at

- `oldcompcz/micro-PROLOG` -- the ZX Spectrum micro-PROLOG T1.0 (LPA, 1983):
  14,200 bytes of Z80, 13 modules, reconstructed from a disassembly. It has no
  licence and it is a disassembly of commercial software, so **none of its code
  can be copied**. Its dialect is also not Edinburgh: clauses are parenthesised
  lists, `((App (x|y) z (x|y1)) (App y z y1))`, and variables are `x`/`y`/`z` or
  `X`/`Y`/`Z` with an optional number. What it does supply is technique: its
  stack-based evaluator, its mark-and-collect collector and its reversible
  arithmetic are worth reading for ideas.
- `UlrikHjort/C64-Prolog` (MIT) -- a small Prolog for the C64 in C with one
  6502 routine, built with cc65. Its design is the closest reference: 16-bit
  tagged cells, a heap, a trail, a clause table, a continuation-passing solver.
  Its limits show what to improve on: 48 clauses, 128 atoms, first solution
  only, no top-level `;`.
- `trealla-prolog` (MIT) -- used on a workstation only, to generate the
  expected answers in `tests/prolog/` (section 5.2). It is not part of the
  build.

### Provenance -- whose 6502 is it

**Written for this plan, in GordonOS's own assembly** (KickAssembler, the
relocatable-task shape of `basic`, `musedit`, `edit` and `ovltest`). No
third-party code is copied: micro-PROLOG has no licence and is Z80, and the two
ideas worth having from it (a mark-and-collect collector, a stack-based
evaluator) are writing, not bytes. What the tree already has is the template
for every OS-facing piece -- the screen take-and-hand-back, the key loop, the
line editor's key handling, `kMalloc`/`kFree` discipline, the save through a
temporary name and a rename, the overlay manifest, the py65 harness
(`tools/py65overlay.py`, `tests/py65/overlay_load.py`) and the test-session
shape (`tests/vice/basic-paths.py`).

`UlrikHjort/C64-Prolog` (MIT) is read for design and may be borrowed from:
its `deref` (about 20 cycles a hop, the `HEAP_BASE + (cell >> 1)` trick) and
its cell encoding are the ideas the term layout here starts from. If any of its
assembly is used verbatim rather than rewritten, its MIT notice goes into the
file that holds it and a line here says which routine; the design as a whole is
not a translation -- this plan's cells are 3-bit-tag with boxed 32-bit numbers,
its solver keeps the environment and choice-point stacks in the `kMalloc`
block instead of the C stack, and the GC is its own.

## 2. The dialect

### 2.1 In

Terms: atoms (lowercase, or `'quoted'`), variables (uppercase or `_`),
32-bit integers, compound terms, lists `[a, b | T]`, the empty list `[]`.

Syntax: full stop ends a clause or a query; `%` starts a comment; a fixed
operator table (no `op/3`):

| Operator | Type | Precedence |
|---|---|---|
| `:-` `-->` | xfx | 1200 |
| `;` | xfy | 1100 |
| `->` | xfy | 1050 |
| `,` | xfy | 1000 |
| `\+` | fy | 900 |
| `=` `\=` `==` `\==` `is` `<` `>` `=<` `>=` `=:=` `=\=` `=..` | xfx | 700 |
| `+` `-` | yfx | 500 |
| `*` `/` `//` `mod` | yfx | 400 |
| `-` | fy | 200 |
| `^` | xfy | 200 |

`^` is the C64's up-arrow key (screen code `$1E`, drawn as the arrow); `bagof/3` and
`setof/3` need it for `X^Goal`. A symbolic atom is read as long as it goes (`=..` is one
token), and a `.` ends a clause only on its own -- followed by a space, a `%` or the end
of the line. A `,` chain is right-leaning, as standard Prolog has it: `(a, b, c)` is
`','(a, ','(b, c))`.

**Two characters Edinburgh Prolog uses do not exist on a C64** -- neither as a
glyph in `gordon.fnt` (the C64 character sets have no `_` and no `\`; the font's
other codes are graphics) nor on a key (`keyTable`/`keyTableShift` map no key to
either; SHIFT+`-` and SHIFT+`=` are no-ops today, producing the unshifted code).
They cost five tokens: `_` and `_Name`, and `\+`, `\=`, `\==`, `=\=`. The plan
supplies the characters rather than changing the language (S3a, section 4.11):
the two no-op SHIFT combos become their keys, and the glyphs live in
`prolog.fnt` (a copy of `gordon.fnt` with the two drawn in), which the
interpreter installs as the machine font while it runs and puts back on exit.
`not/1` is accepted as an alias for `\+` too, so negation can be written with
typeable characters even with no font that has `\`.

Control: `true/0`, `fail/0`, `!/0`, `call/1`, `once/1`, `\+/1`, `;/2`, `->/2`,
`,` /2, `findall/3`, `bagof/3` and `setof/3` (S7: they share `findall`'s
collect-all machinery and add the free-variable walk and the grouping key).

Type and term built-ins: `var/1` `nonvar/1` `atom/1` `integer/1` `number/1`
`atomic/1` `compound/1` `is_list/1`, `functor/3` `arg/3` `=../2`,
`copy_term/2`.

Comparison and arithmetic: `=:=/2` `=\=/2` `</2` `>/2` `=</2` `>=/2`,
`is/2` over `+` `-` `*` `/` `//` `mod` `abs` `sign` (unary `-` too).

Database: `assert/1` `asserta/1` `assertz/1` `retract/1` `retractall/1`
`clause/2`, `abolish/1` if cheap.

Lists and numbers: `length/2` `sort/2` `msort/2` `between/3` `succ/2` (the
Prolog-written ones live in a prelude loaded at start, not in the kernel of the
interpreter).

I/O: `write/1` `writeq/1` `nl/0` `tab/1`, `read/1` (later), the answer format
of section 4.9.

Files: `load/1` `consult/1` `save/1` `listing/0` `listing/1` `halt/0`
(section 4.10).

DCG: `-->` is expanded by the reader into `S0`-style difference lists. It is
cheap to implement and it is the way most Prolog programs are written; it is
in S14.

Errors: the interpreter reports and returns to the prompt -- "unknown
predicate", "syntax error", "out of memory", "atom table full", "stack full",
"file error". It does not implement `throw/catch` unless a later step has room.

### 2.2 Later (after the first complete pass)

`read/1`, `throw/catch`, `op/3`, `->` inside conditions beyond the basic
form, `float`.

### 2.3 Out

Floats, ISO streams (`open/4`, `read_term/3`), attributed variables, rationals
and unbounded integers, modules, tabling, constraints, DCG expansion beyond
`-->`, term expansion hooks, Unicode. A 32-bit integer **wraps** on overflow;
the guide states it.

## 3. What the machine gives us

Every figure here is from the built tree (`tools/verify-map.ps1`,
`tools/check-pool-budget.ps1`, `docs/memory-map.md`, `docs/limitations.md`).

| Resource | Value | Note |
|---|---|---|
| Pool | 115 pages, 256 B pages, 29,440 B | first-fit, adjacent pages only; `basic` is 105 pages, `musedit` 109 |
| `kMalloc` | up to **64 pages = 16 KB** per slot, one block is best | a full pool evicts one other task and retries |
| malloc shadow | 8 task slots have one (32 KB each) | not needed if the task is `KF_NOT_EVICTABLE` |
| task CPU stack | **256 B** | the interpreter keeps its own stacks in the `kMalloc` block |
| instance buffer | `dataSize` bytes from a 704 B heap shared by every task | keep it small: 32-64 B of state |
| per-task REU workspace | 4 KB, `REU_WS_BASE + slot * $1000` | a scratch area for large cold data |
| REU filesystem | 512 entries, names 1-11 characters, files up to 64 KB | the save files and the S13 database file |
| `fsread.lib` | 2 pages (lazy) | `kReuOpen`, `kReuReadAt`, `kReuDirEntry` |
| `fswrite.lib` | 8 pages (lazy) | `kReuCreate`, `kReuWriteAt`, `kReuSave`, `kReuDelete`, `kReuRename` |
| `overlay.lib` | 5 pages (lazy) | window up to 4 KB, up to 31 overlays, files up to 64 KB |
| fonts | `gordon.fnt` is the **lowercase/uppercase** set | lowercase at screen codes `$01-$1A`, uppercase at `$41-$5A`; it has **no `_` and no `\`** and is not changed -- S3a adds `prolog.fnt`, a copy with the two glyphs, installed by the interpreter while it runs |
| keyboard | unshifted letter -> `$01-$1A`, SHIFT -> `$41-$5A` | exactly Edinburgh's atom/variable split, no `setfont`; `_` and `\` get keys in S3a |
| task naming | `run prolog` appends `.tsk` | the task is `prolog.tsk` |
| kernel | 312 free bytes -- **the plan adds no kernel bytes** | no kernel routine, no jump-table entry, `TASK_ABI` stays 9; S3a changes two keyboard table values and no sizes |

Keys and their screen codes: RETURN `$81`, DEL `$80`, HOME `$82`, STOP `$83`,
CRSR right `$86`, left `$84`, up `$87`, down `$85`. Digits and punctuation are
`$20-$3F`, the same as their ASCII codes.

## 4. How the interpreter is built

### 4.1 The term cell

Every term is a **16-bit cell**: a 3-bit tag and a 13-bit payload.

| Tag | Name | Payload |
|---|---|---|
| 0 | `REF` | heap cell index of the variable; its own index means unbound |
| 1 | `STR` | heap cell index of the compound's header word |
| 2 | `ATM` | atom id (arity 0) |
| 3 | `INT` | signed 13-bit integer, `-4096 .. 4095` |
| 4 | `LONG` | heap cell index of a two-cell 32-bit value, low word first |
| 5-7 | -- | spare |

A compound `foo(a, b)` is a header word (`STR` points at it) followed by its
arguments:

```
[base]    atom id (10 bits) | arity (6 bits)     <- untagged header word
[base+1]  a
[base+2]  b
```

- **atoms**: up to 1023 ids, arity up to 63.
- **heap index**: 13 bits = 8192 cells, more than any heap region the pool can
  hold.
- **numbers are canonical**: an arithmetic result that fits 13 bits is stored
  as `INT`, so each value has one representation. `unify` and `==` compare
  cells directly; numeric comparison, `@<` and arithmetic widen an `INT` to 32
  bits when the other side is a `LONG`. A `LONG` costs three cells (the cell
  that names it plus the two the value lives in).

### 4.2 The atom table

Atom ids are dense, from 0 up; the table is `id -> offset` into a name pool of
`[length][screen-code characters]` records. Names are interned on sight (the
reader, `functor/3`, `=../2`), so the same atom is always the same id, and
comparison of atoms is comparison of ids.

Pre-interned at start, at fixed ids: `plAtomNames` (`prolog-read.inc`) is interned into
the empty table, so each name's id is its place in the list and the code names it by an
assembly constant (`ATM_*` in `prolog-data.inc`). The 25 operators come first, ids
0-24, so an operator's id is its row in the operator tables and "is it an operator" is
one compare; then `.` `[]` `not` `true`. A step that needs more atoms by name (S6: `!`
`call` `fail`; S7: the built-ins' names) appends them to the list and to the constants.

Limits: 255 atoms and a 1,024-byte name pool for the session's own atoms (the built-in
names are read where they are, in the image: their offsets wrap round to them),
whichever fills first, with a clean "atom table full" error; a name is 1-15 characters
(the reader's name buffer).

### 4.3 The memory map

The interpreter's memory is **three `kMalloc` blocks**: the main block below, a small
database block for the predicate table, and the environment stack's. The task heap holds up to eight blocks
within a 64-page per-slot cap; the three take 39 + 4 + 4 = 47 pages. Every region size is a
constant at the top of `prolog-data.inc`, with `.assert`s that they hold every region,
that the blocks fit the 64-page cap, and that `tools/check-pool-budget.ps1` counts the
same 47 pages. The clauses are in neither: they are records in `prolog.db`, a 64 KB
REU file (S13).

| Region | Size | Use |
|---|---|---|
| atom offsets | 512 B | 256 offsets; ids 0-254 |
| atom names | 1,280 B | the name pool: the session's atoms (the built-in names stay in the image) |
| heap | 6,656 B | 3,328 cells: query terms, `findall` lists, and each clause a call fetches from `prolog.db`; all of it is free between queries |
| heap bitmap | 416 B | 1 bit per heap cell: the collector's marks |
| trail | 512 B | 256 bound-cell addresses (S6 trails conditionally, 4.6) |
| choice-point stack | 512 B | trail mark, heap mark, generation, saved clause position, next clause |
| **total** | **9,888 B** | 39 pages of `kMalloc` (9,984 B, 96 B spare) |
| environment stack | 1,024 B | its own 4-page block: continuations (goal cells, parents), 128 frames |

**The scratch is in the task's zero page window and its image.** The block's address is
a running variable, so a slot inside it can only be reached by computing a pointer for
every access; a label in the image is relocated with the code, so it is an ordinary
absolute address, and an array there is read `lda array,x`. So the window -- `$02-$EF`,
238 bytes, declared in the header and DMA'd to and from the slot's REU shadow on every
context switch -- takes the block bases, the `(zp),y` pointers and every scalar slot
(210 of its 238 bytes), and `plScratch` in the image keeps the arrays: 452 bytes.

- **One shared region, `PL_S_U` (308 B)**, for the work lists that are never live at
  the same time: the reader's frame, `,`-root and argument stacks (inside one
  `plReadTerm`), the writer's work stack and variable names (inside one `plWriteTerm`),
  the unify work list (inside one `plUnify`), and the copy's variable map and work list
  (inside one `plCopyValue`). None of those routines calls another of them, and each
  user's extent is asserted against the region. The collector (S10) runs between
  units of work, when none of them is running, so its mark stack and block counts
  are in the region too.
- **The variable table (144 B)** outlives the read, because the answer names the query's
  variables (S9): 24 entries of `[name offset, cell]` and a 72-byte pool of names.

**The database block** is 4 pages (1 KB): 32 bucket heads of 2 bytes, then predicate
records of 8 bytes (120 of them): the functor's atom and arity, the offset of its first
clause record in `prolog.db`, the bucket link and the last record's offset (so `assertz`
appends without a walk). A record's
offset is from the block's base; `$FFFF` ends a bucket chain, and a record whose key is
`$FF` is free and in no chain.

**The task's other per-task spaces** are the 4 KB per-slot REU workspace
(`REU_WS_BASE + slot x $1000`, zeroed at spawn, kernel-unmanaged) and the instance
buffer (`dataPtr`, 128 B). The instance buffer is not pool memory: it is carved from the
kernel's 704 B per-instance data heap, shared by every live instance (`musedit` already
takes 255 of it), so it holds the line buffer and a few bytes of session state and is
never used as space funding. The workspace is unused: it stays the place for cold data
that is read in bulk. It is not a
store for code -- `overlay.lib` is the only way an overlay is loaded -- and the atom
names do not move there, because interning compares the new name with every name in the
pool and a DMA per compare is too slow.

Sizes are the starting point; S10 (GC) and S15 (speed) tune them, and the asserts keep
them honest. The *layout order* is fixed from S2.

### 4.4 The heap, and what the collector must do

Two mechanisms, because they solve different problems:

1. **Backtracking rewinds the heap.** Every choice point stores `heapTop` (the
   bump pointer) and the trail top. On backtracking the trail is undone and
   `heapTop` is reset -- that is the normal path and it costs nothing.
2. **The GC reclaims what backtracking cannot.** A cut discards choice points
   but their terms stay on the heap; `findall` copies results out and abandons
   the work; a deterministic recursion renames a clause on every call and keeps
   none of them. Those cells are below `heapTop`, and only a collector reclaims them.

So the heap is a bump allocator (`heapTop` up to `heapEnd`, `plAllocCells`) and a
**sliding collector** (overlay G, `prolog-ovg.inc`) that closes the live cells up at
the bottom of the heap. Sliding, not sweeping: every allocation is a run of
contiguous cells (a compound is its header and its arguments, a LONG three cells, a
clause's copy one run per compound), and the holes a sweep leaves are mostly too
small for the next run. A slide keeps the cells' order, so the allocator stays the
bump it is, with no hole path on the hot side, and every heap mark moves with the cells.

- **The collection** (the bitmap is its mark bits, one a cell):
  1. clear the bitmap;
  2. mark from the roots (4.5), with a 127-entry mark stack in the shared scratch.
     A compound's header word becomes `$C0 | arity` as it is marked -- no cell has a
     tag of 6 or 7, so the linear passes tell a header from a cell -- and a LONG's
     own cell (`TAG_LONG` | its own index) is followed by its two raw words. The
     arguments are pushed last first, so a list's tail is popped after its head and
     the stack stays shallow; a full stack drops the value and a pass over the
     marked cells marks from each again, until a pass drops nothing;
  3. count the live cells below each 32-cell block (232 B, in the shared scratch);
     a cell's new index is its block's count plus the marked cells before it in its
     bitmap bytes (a nibble table counts the bits);
  4. move every pointer to its new index: in each marked cell, then in each root,
     heap marks included (an address at the old top becomes the live cells' end);
  5. slide each marked cell down to its new index, each header restored.
- **Backtracking after a GC** needs nothing: a choice point's heap mark has moved
  with the cells, so the reset is as right as before the collection. `gcGen` stays for
  what a collection does not do: a clause asserted (or a `findall` solution copied)
  above an older choice point's heap mark. Backtracking past that choice point undoes
  the trail but leaves the heap top. A clause is not on the heap at all (S13), so the
  console's per-line reset goes down to `PL_S_HEAPKEEP`, the heap's start.
- **Where GC runs.** At a safe point, from G, never inside the allocator. An
  allocation that fails returns "out of memory" up the ordinary error path, out of any
  piece it is in, to the resident routine that started the **unit**:
  - the solver's run of one goal: `plSolve` and `plSolveNext` return to `slvAfter`,
    which collects (site `PL_G_SOLVER`) and runs `PL_S_GOAL` again from its start
    (`slvResume`) with the same continuation, cut barrier and stacks;
  - the fetch of a clause: `slvRenOom` collects (site `PL_G_RENAME`: the walk's term
    is a root too) and fetches again, since a call that has pushed or advanced its
    choice point cannot start over;
  - the console's read of one line: the heap top goes back to where the line started,
    the collector runs (site `PL_G_CONSOLE`) and the line is read again.

  `PL_S_GCTRY` allows one collection a unit; it is cleared where a unit starts (a goal's
  dispatch, a choice point's alternative, a line's read), so the second out-of-memory in
  the same unit is the error: "out of memory" at the prompt, the query failed, the
  database intact. A goal run again must give what one run gives, so this is the one
  discipline the whole interpreter obeys: **a unit has no side effect before its last
  allocation** -- a built-in builds its answer, then binds it; `findall`'s collector
  copies the solution, then links it; `assert` copies the clause, then links it (a
  library predicate's clauses dropped before the copy stay dropped, and the rerun finds
  the record a user predicate). `garbage_collect/0` collects at once, and
  `gc_stats(Collections, Live, Freed)` gives the collections so far and the cells the
  last one kept and freed.
- **Clauses are not heap terms.** `assert` copies the clause to the heap, writes it
  into `prolog.db` as a record and gives the heap cells back at once; a call fetches a
  record into the heap, which is the renaming. The file has its own room: a full file
  is compacted (piece C), and a file full of live clauses is `? database full`, not
  `? out of memory`.

### 4.5 The root set

The GC marks from exactly these, and moves them, and nothing else:

1. the solver's current goal; at a fetch also the walk's term (`PL_S_CALLT`);
2. the goal of every environment frame on the environment stack;
3. every choice point: its goal; `findall`'s first and last solution nodes (a clause
   walk's next clause is a file offset, not a root); its heap mark (moved, never
   marked from);
4. the trail: each entry is a bound cell's index;
5. the query's variables (the reader's table: the answer names them);
6. the console's heap marks: `PL_S_HEAPKEEP` and `PL_S_LINETOP`.

The console's site has only 6: between lines no query is running, and the trail,
the stacks and the variable table belong to the line being read again. The trail is
emptied when a query starts (`plSolve`), so every entry on it is the running query's.
A unit's own temporaries need no slot (the parser's term, a copy's work lists, a
sort's arrays): the unit is run again after a collection.

### 4.6 The stacks

- **Trail**: 2 bytes per entry (a heap cell index). Undo writes `REF self` back
  into the cell. From S6 a binding is trailed only when the variable is older than the
  newest choice point (its cell is below that choice point's heap mark): a younger one
  goes when the heap top is reset, so 256 entries are a measure of the program's
  non-determinism, not its length. A routine that needs a local undo without a choice
  point (`\=`, `plDbMatch`) sets the boundary to the heap top it started at.
- **Environment**: a frame is the goal cell plus a parent pointer plus the next
  goal in the conjunction; the whole chain is the continuation.
- **Choice point**: trail mark, heap mark, `gcGen`, the clause list cursor,
  the environment pointer, the saved current goal.

Each region has a hard end. Running off it is an error reported to the prompt
("stack full") and the query fails cleanly -- the interpreter does not crash
or corrupt the heap. The trail and the environment stack are **not** GC-ed in
the first design (they are rewind-only); if a test shows a legitimate program
needing a deeper trail or environment than the region holds, S10's sizing and
S11's error handling deal with it.

### 4.7 The task

| Field | Value |
|---|---|
| name | `prolog`, `fsName` `prolog.tsk`, kind `tsk` |
| source | `src/tasks/dynamic/prolog.asm` + `src/tasks/dynamic/prolog*.inc` |
| origin | `$5000` (relocatable; the loader places it at a pool page) |
| flags | `KF_RELOCATABLE | KF_NOT_EVICTABLE` (`$41`) -- a session with a 16 KB heap is not swapped out; `KF_TAKES_ARGS` (`$08`) is added in S12 for `run prolog family` |
| `dataSize` | 128 B of the 255 allowed, and the 127-character line buffer with its terminator at offset 0 fills it (S0); S9's console state and S12's file record join it only while they stay small -- the kernel's per-instance data heap is 704 B for every live instance |
| ZP window | `$02-$EF` (238 B): the block bases, the `(zp),y` pointers and every scalar scratch slot that fits |
| `libMask` | `LIB_STRING` (S0), `LIB_OVERLAY` (S9), `LIB_FSWRITE` (S12); all lazy. `LIB_FSREAD` only if S12's read path needs it |
| `TASK_ABI` | unchanged (9) |
| kernel | no change |

`KF_NOT_EVICTABLE` because the session's state (heap, database, files) is the
task's whole value, and because the pool can hold one copy of it and little
else: pinning keeps a later load from silently throwing the session away. The
cost is like `musedit`: it loads when the pool can hold it.

Two per-task spaces are outside the table because they are not header fields:
the 4 KB per-slot REU workspace (`REU_WS_BASE + slot x $1000`, the slot from
`SYS_GETTID`), which is what the cold data and the cold-code backing store use,
and the instance buffer (`dataPtr`, 128 B of the 255 allowed), which holds the
line buffer and a few bytes of session state and buys no pool pages. Section
4.3 says what goes in each.

`run prolog` takes the display the way `basic` does: `kAllocScreen` for its own
surface, `kSwitchView` to show it. The way out is `SYS_EXIT`, and the syscall
does the rest: `transferFocusAway` hands the display to the next live task
while the surface still exists, and `sysExit` frees the surface itself -- a
task that called `kFreeScreen` first would blank the display.

### 4.8 Overlays

**Overlays are used, through `overlay.lib` and nothing else** ([lib-overlay.md](../lib-overlay.md),
§16 of [writing-relocatable-tasks.md](../writing-relocatable-tasks.md)): the cold code
sits in `prolog.ovl` and is copied into one window in the task's image when it is
needed. What follows is the decision, from the sizes the task measures at S5a and the
steps' estimates.

**What a split saves.** The window is part of the task's image and is as big as the
largest overlay, and `overlay.lib` is 5 pool pages while the task runs. So the saving is
(the cold code) - (the largest piece) - 5 pages: one overlay saves nothing, two save
little, and the split pays only when the cold code is several windows big. At S5a the
cold code is the reader (2.4 KB), the writer (1.6 KB) and the database's maintenance
(0.9 KB): 4.9 KB, 20 pages, against a 10-page window and 5 pages of library -- 5 pages
saved, for an overlay change on every console line. That is not worth taking yet, and
the task does not need it: S5a leaves a margin of 22.

**The pieces** (`prolog-ov*.inc`, one file `prolog.ovl`, the manifest's `"overlays"`),
measured:

| Piece | Holds | Size |
|---|---|---:|
| R, the reader | the lexer and the parser, braces included | 2,018 B |
| W, the writer | `writeq`/`write`, the number printer, the console's answer line, what follows an error message, a stored clause as `save` and `listing` write it | 1,869 B |
| D, the database's records | `assert*`: the copy, the first-argument key, the record form, the append and its link | 1,227 B |
| B1, standard order and sorting | `plCompare`, `==`/`\==`/`@<`/`@>`/`@=<`/`@>=`/`compare/3`, `sort/2`, `msort/2`, `keysort/2`, `'$groups'/2` | 1,598 B |
| B2, term construction | `functor/3`, `arg/3`, `=../2`, `copy_term/2`, `term_variables/2`, `'$bag'/4` | 1,081 B |
| P, the prelude's text | the Prolog asserted at start, copied a clause at a time into the line buffer | 1,707 B |
| G, the collector (S10) | the sliding collector (4.4) and `gc_stats/3` | 1,525 B |
| F, files (S12) | the names, the filesystem calls, a clause read from a file, `listing`'s argument, the start's `run` argument, `prolog.fnt` and `prolog.db`, `halt`'s check, every error message | 1,727 B |
| C, the database file's upkeep (S13) | the compaction when `prolog.db` fills, `abolish`, and taking out the clause `retract/1` matched | 1,121 B |
| S, start and grammar rules (S13, S14) | the start-up tables, the atom table's start, clearing `prolog.db`, the banner; the DCG translation | 1,388 B |

The ten are 15.3 KB behind an 8-page window (2,048 B: R is the largest) and 5 pages of
library. G is entered from a safe point only (4.4), and C and S from the resident
assert's retry, so each costs the pool nothing but its stub; the window grows only
with the largest piece.

**How a piece is entered.** One `OvEntry` stub a piece (27 B each), the function in A, a
jump table in the piece; the rest of the interpreter calls the resident names it always
did (`plReadTerm`, `plWriteTerm`, `plAnswer`, `plDbAssert`, ...), each a 5-byte wrapper.
A built-in in B1 or B2 is a subroutine: it ends at a resident return helper (`biRProceed`,
`biRFail`, `biRUnifyArg` ...) that returns its action in A, and the resident wrapper acts
on it (`plBiAct`) -- the solver is never entered from inside a piece.

**What stays resident.** Everything that runs per inference or that an overlay calls:
`deref`, the allocator, `unify`, the trail, the atom table, the renamer (the solver
renames per clause try), the clause index and its walk (lookup, first, next, match), the
solver, the built-in dispatch and the small built-ins (`findall` among them: it is
control), the arithmetic, the unit reruns after a collection, the console loop and its `;` question, the font
switch; and what more than one piece uses -- the character classes, the operator table,
the term builders (`plMkHole`, `plMkOp2`), the list walkers, `plNumGet`, and the built-in
atom names (the atom table points at them).

**The rules the split obeys** -- each follows from the facility's rule 1 (an overlay
calls resident code only, never another overlay):

1. **The collector is entered from resident code only**: an allocation that fails inside a
   piece (the reader, the copy) returns its error out of the piece first, and the
   resident routine that started the unit enters G (4.4).
2. **A built-in that runs a goal keeps its loop resident.** `findall`, `bagof`, `setof`,
   `\+`, `call` and `forall` re-enter the solver, which may enter W (a `write` in the
   goal); a piece on the stack across that would be replaced under itself. Only the leaf
   work -- copying a solution out, grouping, sorting -- is in B1, called from the
   resident loop and returning before the next solution is asked for.
3. **A loop that needs two pieces is resident.** `consult` reads a clause (R) and asserts
   it (D) clause by clause; the driver that alternates them is resident. `listing` walks
   the database (resident) and writes each clause (W).
4. **No writable state in a piece.** The window is reloaded from the file, so a piece
   carries code and constants only; every variable is in the zero page window,
   `plScratch` or the two blocks -- as the code is built today (the operator ids are
   constants, not a table filled at start).
5. **An entry is a stub.** One `OvEntry` stub a piece, the function in A (above).
6. **The console's `;` loop is resident.** Asking for the next solution runs the solver,
   which may enter any piece; W only prints one answer line and returns.

**What an overlay change costs.** One DMA of the piece, then its fixups: about 1,500
cycles of fixed cost, a cycle a byte and ~58 cycles a fixup (`measure-cycles.py`'s two
overlay changes on `ovltest`), so ~15,000 cycles (15 ms) for a 2.5 KB piece with the
~190 fixups the task's code density (644 in 8.4 KB) gives it. A console line costs at most two (R, then W for the answer); a
program that interleaves `read/1` and `write/1` costs two per iteration; nothing costs
one per inference.

**When.** At S9 -- done there, with the six pieces above.

### 4.9 The prompt, the answers, the errors

- The banner is `GordonProlog`; the prompt is `?- `.
- **The line editor is the kernel's own: `kReadString`** (string.lib, lazy, 5
  pages, declared in `libMask`). It echoes, edits with the cursor keys and
  DEL, draws the blinking cursor, returns Y = length and leaves the buffer
  NUL-terminated; up to 127 characters. The prompt loop is the shell's: set
  `kPtr` to the line buffer, `X` = max length, call, and on Y = 0 (an empty
  line, or the task not owning the keyboard) yield and call again -- the line
  is kept across a focus loss. Nothing is hand-written for the editing;
  `halt.` is compared with `kStrcmp` in exact mode (`kArg` = 0 on every call).
- There is no STOP key at the prompt: `kReadString` reports the special keys
  (`$80-$87`) as nothing, so `halt.` is the exit. `$88` and up are characters, which
  is what makes SHIFT+`=` (`$A0`, `\`) typeable. A clause or a query may continue on the
  next line until the full stop (the prompt loops `kReadString` until the
  reader has seen the `.`); `%` comments to the end of the line.
- A query succeeds and prints one line: the bindings as `Name = Value` joined by
  `, ` (`X = bob, Y = 2`), written in `writeq` form, ended by `.`; a goal with
  no bindings prints `true.`, a failed one `false.` (the answer format is the
  corpus's: `tests/prolog/README.md`). Then `;` waits for RETURN (more) or `.`
  (stop), and the last solution prints `false.` as usual.
- **A typed goal is always asked** -- a fact typed at the prompt is a query, so
  it can be asked and discussed. A clause enters the database with
  `assert(Clause)` / `assertz(Clause)` (answered `true.`), and from S12 with
  `consult('name.pl')` on a REU file.
- Errors print on their own line as `? <message>` and the prompt returns; the
  database and heap are left consistent.

### 4.10 Files

- **Name**: a program `family` is the file `family.pl` (names are 1-11
  characters with the extension counted, screen codes, as the filesystem
  requires: a program's name is at most 8).
- **Format**: text in screen codes, in the house convention **CR + NUL** after every
  line (`$0D $00`). A CR that no NUL follows is the letter m (its screen code), and a
  lone NUL is padding, so `type family.pl` prints it and `edit family.pl` edits it.
  `save` writes each clause as its `writeq`, a full stop and the line end; a symbolic
  atom after a symbol character is written with a space between (`t:- \+p(0)`), so
  the text reads back as it was written.
- **Save** (`save(name)`): pass 1 counts the characters the writer emits, `kReuCreate`
  makes a temporary file (`prolog.tmp`) of exactly that size, pass 2 writes the text in
  128-byte runs (`kReuWriteAt`, the line buffer as the staging buffer), then the old
  file is deleted and the temporary renamed into place. A read-only file refuses the
  delete: the save reports it, the temporary goes, the old file stays. Every save
  leaves the old file's space behind until `compact` (the filesystem's delete is a
  tombstone).
- **Load** (`load(name)` / `consult(name)`): `kReuFindFile` gives the file's size and
  FS offset and `kReuDmaRange` copies a window of it into the line buffer -- no
  `fsread.lib`. A clause is read line by line (joined by a space, each line's leading
  spaces and its `%` comment dropped) until it ends, then read and asserted as a typed
  one is; what follows its full stop on the line is the next clause's start. The
  file's first clause for a predicate replaces the clauses it had (the record's
  `PL_DR_OLD` bit marks the predicates a load has not reached), so a file loaded again
  does not double, and the predicates it does not define stay. A syntax error stops the
  load with the line its clause starts on, the clauses before it kept. A clause is at
  most 127 characters joined.
- **`listing`**: prints the database back in source form, the same text `save`
  writes; `listing(Name)` and `listing(Name/Arity)` print one predicate.
- **Unsaved changes**: `assert`, `retract` and `abolish` mark the database changed
  (`PL_S_DIRTY`); `save` and `load` clear it. A `halt` with it changed is the warning
  `? unsaved changes: halt again to leave`, and the next `halt` leaves.
- **`run prolog family`** (`KF_TAKES_ARGS`) loads `family.pl` at start, shown at the
  prompt as a typed `consult(family).`.
- **The samples**: `tools/build-reu.ps1` seeds every `src/prolog/*.pl` into the image,
  read-only (`family`, `lists`, `maths`, `hanoi`, `queens`); a changed copy is saved
  under another name.
- **The REU database file** (S13): the clauses live in `prolog.db`, a 64 KB file in
  the REU, as compiled records; the RAM keeps one record per predicate (its first and
  last clause's offsets). A call fetches each clause it tries straight into the heap.
  Text files remain the exchange format: `save` and `load` read and write text, and
  `prolog.db` is the interpreter's working store, cleared when a session starts.

### 4.11 The characters the C64 does not have

Checked in the tree: `gordon.fnt` is 256 glyphs built by `tools/seed-font.ps1`
(PET letterforms at `$00-$3F` and `$41-$5A`, C64 graphics for the rest) and it
draws no `_` and no `\`. The keyboard maps its 64 keys through
`keyTable`/`keyTableShift` and no entry produces either code: the typeable set
is lowercase `$01-$1A`, uppercase `$41-$5A`, digits `$30-$39`, space and the
punctuation `$21-$2F`, `$3A-$3F`, `$1B-$1F` -- and SHIFT+`-` -> `$2D` and
SHIFT+`=` -> `$3D` are identical to their unshifted codes: two free shift
slots. Five tokens need the two characters: `_` and `_Name`, `\+`, `\=`, `\==`,
`=\=`.

`gordon.fnt` is **not touched.** Two things are added, one step (S3a).

**The keys**, in the kernel's table: `keyTableShift`, SHIFT+`-` -> `$60` and
SHIFT+`=` -> `$A0`, and (S4) SHIFT+`+` -> `$5D`, the vertical bar the grammar
needs for a list tail `[a, b | T]`: no C64 key produces `$5D` and `gordon.fnt`
already draws the bar glyph there. Three values in an existing table -- no byte
added, so the `$E11A` band's pinned addresses do not move and `verify-map.ps1`
still prints `free total 312` and `34` pockets. No task can do this itself: the kernel's
scanner owns the matrix and the queue, and `kReadKey` delivers one code per key,
so without the table a task cannot tell SHIFT+`-` from `-`.

All three keys were free: the `-` entry in `keyTableShift` is `$2D`, the `=`
entry is `$3D` and the `+` entry is `$2B`, each the same code as its unshifted
key. Unshifted `-`, `=` and `+` keep their own codes.

**The braces** (S14), for a grammar rule's `{Goal}`, take two more of those slots:
SHIFT+`*` -> `$74` (`{`) and SHIFT+up-arrow -> `$6A` (`}`), the two keys side by side
at the keyboard's right. `$74` and `$6A` are free glyphs: `gordon.fnt` draws the same
graphics at `$65` and `$67`, so `prolog.fnt` takes them and the OS font loses nothing.
**The at sign** (S15a) is SHIFT+`@` -> `$DE`: the unshifted key's `$00` is the code a
string ends at (and what an empty key queue reads as), so `@` needs a code of its own,
and SHIFT+`@` is the key a user reaches for. `gordon.fnt` draws the same graphic at
`$66`, so `prolog.fnt` takes `$DE` and draws `gordon.fnt`'s own `@` there. The shift
slots that still do nothing are SHIFT+`0`, SHIFT+ the POUND key and SHIFT+ the
left-arrow key (SHIFT+`C=` gives `$00`); the other duplicate glyphs `gordon.fnt` has,
for a later character: `$E6`, `$F4`, `$EA`.

**The glyphs, in `prolog.fnt`.** `tools/seed-font.ps1` writes a fourth charset,
`charsets/prolog.fnt`: a byte copy of `gordon.fnt` with four glyphs drawn in --
`_` at screen code `$60` (blank in `gordon.fnt`, byte-identical to space `$20`), `\`
at `$A0` (a duplicate of the solid block at `$E0`), `{` at `$74`, `}` at `$6A` and `@` at
`$DE`. `tools/build-reu.ps1`
seeds it read-only beside the other three fonts.

**The switch.** The system font is one 3-byte REU record, `FONT_REC_LO/MID/HI`
(`$19DB-$19DD`, published to tasks in `kernel-data.inc`): the blitter fetches a
glyph from `fontRec + code * 8` every time it draws one. `setfont` changes the
font with one SEI'd 3-byte copy into that record, and the interpreter does the
same:

- at start: `kReuFindFile("prolog.fnt")`, check `reuFsRemain >= 2048` as
  `setfont` does, save the three bytes it finds, copy its own three in under
  `sei`. If the three bytes it finds are **its own** (the previous session was
  killed), the restore target becomes `gordon.fnt`, resolved there and then --
  one run heals a kill instead of inheriting it;
- at every prompt: if the record is not the one it installed, put its own back
  (a three-byte compare) -- another task's `setfont` cannot quietly spoil the
  session;
- at exit: restore the three bytes it saved, under `sei`;
- if the task is killed first, the machine keeps `prolog.fnt`, which is
  `gordon.fnt` glyph for glyph except at the five codes; `setfont gordon` (or
  the next session's heal at start, or a reboot) puts the OS font back.

`setfont` itself is not a routine the interpreter can call: it is a `.com`
command task (`src/tasks/cmd/setfont.inc`) that reads its argument from the
shell's `cmdArgsBuf`, resolves `<name>.fnt` with `kReuFindFile`, checks the
size, does that SEI'd 3-byte copy, prints `font set` on the caller's screen and
exits. Spawning it from the interpreter would take a task slot and print
`font set` across the Prolog screen as it left. The interpreter does the same
three bytes itself, with the record it saved rather than a directory walk at
exit.

**No font file is written, by the task or by the build's other half.** The
blitter reads the glyphs straight out of the REU at `fontRec + code * 8` on
every call (the kernel recomputes that address each time, which is what lets a
`setfont` take effect at once), so the one thing a session touches is the
3-byte record that names a file. `prolog.fnt` is a separate seeded file, not a
patched copy: `build-reu.ps1` writes it into the image read-only beside the
other fonts, and the interpreter only ever *reads* its record -- its sole
filesystem writes are `save`'s `.pl` files. So a killed session cannot corrupt
a font: `gordon.fnt`'s bytes in the REU are the ones the build seeded, and
`setfont gordon` re-resolves them and copies its three bytes back. (That is
also why generating `prolog.fnt` at run time -- copying `gordon.fnt` and
patching two glyphs -- would be the wrong shape: it would be a runtime write
into the filesystem that a kill could leave half done, for a file the build
can ship instead.)

Why this and not the alternatives:

- **a modified `gordon.fnt`** is out by decision: the OS font stays exactly the
  C64 hybrid it is.
- **task-owned glyphs through `kPrintGlyph`** (`$E0A8`: an arbitrary 8-byte
  glyph at the cursor, `kPrintGlyphAt` the fixed-cell form) would work, but it
  puts every character the interpreter prints behind one sink with a special
  case, keeps `kPrintString` out of any text holding the two codes, and leaves
  `type`/`edit` with no way to show the characters at all. With `prolog.fnt`
  the interpreter prints through the ordinary font path, and a user who wants
  to read a `.pl` file with `_` and `\` visible runs the existing `setfont
  prolog` (`setfont gordon` puts the OS font back).
- **typeable substitutes** (`?` for `_`, `!=` for `\=`) are out: they would
  make the dialect non-standard in its most-read corner and make saved text
  differ from published Prolog.

What `prolog.fnt` costs: the font is machine-wide while the session runs, and
it differs from `gordon.fnt` only at those five codes -- so the only visible
effect elsewhere is a task printing one of them during that time. And
`type`/`edit` show `gordon.fnt`'s glyphs at the five codes unless the user has
run `setfont prolog`; the guide (`docs/prolog.md`, its keyboard and font section)
says so.

### 4.12 What happens to the font on exit

`halt.` leaves through one path, and the font is the first thing that path
puts back:

- **The three bytes saved at start are written back into
  `FONT_REC_LO/MID/HI` under `sei`** -- the font that was installed when the
  session began: `gordon.fnt` normally, `c64low` if that is what the user had
  set. A session therefore brackets its font switch: entry saves, exit
  restores, and anything the session saw in between is its own.
- **Nothing is redrawn.** A glyph is fetched when it is drawn, so the shell's
  screen is exactly as it was left; every surface a task draws after that uses
  the OS font again. The only glyphs that change belong to text drawn *during*
  the session, and that text is on the Prolog's screen, which the exit hands
  back and frees (`SYS_EXIT`: `transferFocusAway`, then `freeScreen`).
- **If a task switched the font mid-session** (`setfont c64low` from another
  terminal), the restore at exit is still the start font -- the bracket wins.
  The prompt-time re-assert of section 4.11 has already put the Prolog's font
  back by then, so the two do not fight.
- **If the task is killed instead** (the `kill` command, or a `BRK`), the
  restore never runs and the machine keeps `prolog.fnt`, which differs from
  `gordon.fnt` only at `$60`, `$6A`, `$74`, `$A0` and `$DE`. `setfont gordon` puts the OS font back,
  and so does a reboot (boot resolves `gordon.fnt`). The next session also
  repairs it by itself: at start it sees that the record is its own and takes
  `gordon.fnt` as its restore target (section 4.11), so a kill costs one
  restart, not a permanent change.

Also exiting: an unsaved database is lost (S12 makes the first `halt.` warn once
when the database changed since the last `save` or `load`), and the kernel frees
the task's code pages, its 16 KB `kMalloc` block and its instance buffer --
nothing of the interpreter survives except what `save` wrote to the REU
filesystem.

## 5. How it is tested

Four levels, each automated; the first two need no emulator and run in CI.

### 5.1 py65 -- the interpreter's logic, fast

`tools/py65prolog.py` is the harness: it loads `tasks-out/prolog.bin`, places
it at a pool page and relocates it with its own fixup table (as the loader
does), and serves the kernel calls from Python -- printing into a buffer,
scripted keys, `kAllocScreen`/`kSwitchView` as no-ops, `kMalloc` returning a
RAM block, and the filesystem calls against an in-memory dictionary of files.
A test is then a script of typed lines plus the expected output, or -- through the
harness's `Machine` -- the task booted to its first prompt and its routines called one
by one by their labels (`tools/assemble-tasks.sym`, moved by the placement), with terms
built by the task's own reader and printed by its own writer. That is how the data
model, unify and the database are tested: the checks are in Python, not in the image.

- `tests/py65/prolog_*.py` -- one file per step, each with many checks, each
  printing `ok`/`FAIL` lines and exiting non-zero on a failure (the pattern of
  `tests/py65/overlay_load.py`).
- `python tests/run_py65.py` picks them up with the rest -- every push runs
  them.

### 5.2 The corpus -- what "correct" means

`tests/prolog/` holds programs and the queries asked of them:

```
tests/prolog/lists.pl        the program
tests/prolog/lists.q         the queries, one per line
tests/prolog/lists.expected  the exact output the interpreter must print
tests/prolog/README.md       the format, and how .expected is regenerated
```

`tests/py65/prolog_corpus.py` walks the directory and runs each one through the
harness: an empty `.expected` file means the case is not answered yet and it is
skipped, so the corpus grows one case at a time. The expected answers are
**committed**; they are generated once with a reference Prolog on a workstation
(`tools/prolog-oracle.py`, which drives `swipl` or `trealla` if present), so CI
needs no host Prolog. A corpus case is added with the step that makes it pass.

### 5.3 VICE -- the task in the machine

`tests/vice/prolog-paths.py` (the pattern of `tests/vice/basic-paths.py`): boot
the built image, `run prolog`, type a session, and log the screen after each
step for a diff between two builds. It checks what py65 cannot: the real
keyboard path, the display hand-over, the real REU filesystem, `edit` and
`type` on a saved `.pl` file. Starting VICE needs the user's yes, per the
emulator rule.

At S16 a short `run prolog` step joins `tests/vice/smoke.py` and its golden
(regenerated with `--update`).

### 5.4 After every step -- the gates

```
powershell -NoProfile -File tools\build-tasks.ps1        # asserts, fixups, pool budget
powershell -NoProfile -File tools\check-pool-budget.ps1   # the prolog row and its margin
python tools\check-task-headers.py                        # headers, overlay eligibility
python tools\check-lib-declares.py                        # libMask vs the calls made
python tests\run_py65.py                                  # every py65 test, including the new one
powershell -NoProfile -File tools\verify-map.ps1          # the kernel is untouched
python tools\check-ascii.py                               # Rule 19
```

plus, in any step that touches a `.md` file, `python tools\check-links.py` and
`python tools\check-version.py`. A run of `build-tasks.ps1` must end with
`0 FAILED`, and `verify-map.ps1` must still print `free total 312` and
`pocket count 34`: **no step of this plan may add kernel bytes** (S3a changes
two keyboard table values and nothing else; no step adds a routine, a table
entry or a jump-table slot).

## 6. The steps

Each step lists what to build, a checklist, and the tests to run before going
on. Steps are ordered so that every one ends with something runnable and
tested; a step may be split into commits but not merged into the next.

### S0 -- the skeleton task

**Build.** A task that runs, takes the screen, says hello and exits.

- [x] `tools/tasks.json`: `prolog` / `prolog.tsk` / kind `tsk`, with the note
      of its footprint
- [x] `src/tasks/dynamic/prolog.asm`: the header (magic, `$41` flags, origin
      `$5000`, data size, the ZP window), `libMask` = `LIB_STRING`, the
      entry
- [x] `src/tasks/dynamic/prolog.inc`: `kAllocScreen` + `kSwitchView` (the
      blink reset under `sei`), the `GordonProlog` banner and `?- `, a line
      read by the kernel's `kReadString` (`halt.` compared with `kStrcmp`),
      and `halt.` leaving by `SYS_EXIT` (no `kFreeScreen`: the exit hands the
      display away and frees the surface itself)
- [x] build and seed the image: `prolog.tsk` is in the REU image

**Tests after S0.**

- [x] `powershell -NoProfile -File tools\build-tasks.ps1` -- `0 FAILED`;
      `tasks-out\prolog.bin` exists; the pool-budget line for `prolog` prints
- [x] `powershell -NoProfile -File tools\check-pool-budget.ps1` -- a `prolog`
      row: 6 pages, margin 109 (1 page of code + string.lib's 5, lazy and live)
- [x] `python tools\check-task-headers.py` -- ok
- [x] `python tests\run_py65.py` -- every existing test ok
- [x] `powershell -NoProfile -File tools\verify-map.ps1` -- `free total 312`,
      `34` pockets (unchanged)
- [x] VICE (with the user's yes): `tools\build-reu.ps1`, boot, `run prolog` ->
      the banner and `?- ` on its own screen, `halt.` returns to the shell with
      the shell's screen intact

**Done when** the task loads from the shell, shows its prompt, and leaves
cleanly.

### S1 -- the test harness and the corpus

**Build.** The tools every later step tests with.

- [x] `tools/py65prolog.py`: task load + relocation at a pool page, the kernel
      calls served from Python (print, key, screen, malloc, files), a `Session`
      with typed input and captured output
- [x] `tests/py65/prolog_boot.py`: boot, expect the banner and `?- `, type
      `halt.`, expect the exit
- [x] `tests/prolog/README.md`, and three programs to grow: `family.pl`,
      `lists.pl`, `arith.pl` with their `.q` and `.expected`
- [x] `tools/prolog-oracle.py`: regenerate a `.expected` with a host Prolog
- [x] `tests/py65/prolog_corpus.py`: run the corpus (it reports "0 cases" until
      S4 makes the first case possible)

**Tests after S1.**

- [x] `python tests\py65\prolog_boot.py` -- ok
- [x] `python tests\run_py65.py` -- includes `prolog_boot.py ok`, all others ok
- [x] `python tests\py65\prolog_corpus.py` -- runs, reports the cases it has
      and exits 0

**Done when** a keyed session runs under py65 and the corpus runner exists.

### S2 -- cells, atoms, the heap

**Build.** The data model: `prolog-data.inc` (the region table and its asserts, the
zero page window, the tag constants) and the routines in `prolog.inc`.

- [x] the constants: tag masks, `plzHeapBase`/`plzHeapTop`/`plzHeapLim`, and the
      region table of 4.3 with its asserts (the block is 64 pages, the regions
      fill it exactly, the bitmap is one bit per cell)
- [x] `plAtomIntern` / `plAtomSrcPtr` (kStrcmp in exact mode, kStrcpy into the
      pool, kStrlen for the record size); the pre-interned names arrive with the
      reader in S4
- [x] `plAllocCells` (bump; the bitmap is the collector's, 4.4),
      `plMkNum` (canonical INT / three-cell LONG), `plMkAtom`, `plMkStr`,
      `plMkRef`, `plHdrWord`/`plHdrArity`, `plDeref`
- [x] the routines are tested in the built binary by label (5.1's `Machine`),
      so no test code ships in the task

**Tests after S2.**

- [x] `python tests\py65\prolog_cells.py`: atom interning is idempotent; a
      `LONG` is three cells and its value round-trips; `deref` follows a
      3-link chain to the term and stops on an unbound variable; the heap
      fills to the last cell and the next allocation reports out of memory;
      the region table's asserts hold
- [x] `python tests\run_py65.py` -- all ok
- [x] `powershell -NoProfile -File tools\build-tasks.ps1` -- `0 FAILED`

**Done when** terms can be built, read back through `deref`, and the heap's
end is a clean error.

### S3 -- unification and the trail

**Build.** `plUnify(a, b)` and the undo side.

- [x] `plUnify`: `REF` against anything (both directions), `STR` against `STR`
      (same header word, then the argument pairs), `ATM` and `INT` by value,
      `LONG` by the two value words, compound against compound. The work list
      is explicit (`plUnifyPush`/`plUnifyPop`, 64 pairs in the scratch), so the
      routine does not recurse; a failure undoes this call's bindings.
- [x] `plBind`: the cell is written and its index pushed on the trail (a full
      trail fails cleanly); `plTrailSave` / `plTrailUndo`
- [x] numbers are canonical, so an `INT` and a `LONG` can never denote the same
      value: in `unify` a differing tag is a failure (the widening of an `INT`
      to 32 bits belongs to arithmetic and comparison, not here)
- [x] clause-variable renaming is *not* here (S6)

**Tests after S3.**

- [x] `python tests\py65\prolog_unify.py`: `X = foo` binds and `deref` reads
      it; `f(X, b) = f(a, Y)` binds both ways (a wrong example in the first
      draft, `f(X, a) = f(b, X)`, fails in Prolog and would have tested the
      wrong thing); `a` and `b` do not unify and leave the trail at its mark;
      `100000` (a `LONG`) unifies with itself and not with `100001`; `f(a)`
      against `f(a, b)` fails; undo restores the unbound variable. The list
      cases (`[H|T]` against `[1, 2, 3]`) arrive with the reader in S4 -- a
      list is only a compound, so unify has nothing of its own to test there
- [x] `python tests\run_py65.py` -- all ok

**Done when** unification and undo pass their cases with the trail at its mark.

### S3a -- `_` and `\`: the keys, and `prolog.fnt`

**Build.** The two characters the C64 lacks (section 4.11), so the dialect's
standard spelling can be typed and printed.

- [x] `src/kernel/keyboard.inc`, `keyTableShift`: SHIFT+`-` -> `$60`,
      SHIFT+`=` -> `$A0` (two values, no bytes added)
- [x] `src/libs/string.asm`: `kReadString` takes `$80-$87` as the special keys
      and `$88` and up as characters -- `$A0` is in the special range it used
      to reject, so `\` could not be typed without it (three bytes)
- [x] `tools/seed-font.ps1`: write `charsets/prolog.fnt` -- a copy of
      `gordon.fnt` with `_` drawn at `$60` (blank today) and `\` at `$A0` (a
      duplicate of the solid block at `$E0`); `gordon.fnt` itself unchanged
- [x] `tools/build-reu.ps1`: seed `prolog.fnt` read-only beside the three fonts
- [x] `src/tasks/dynamic/prolog.inc`: the font switch -- `kReuFindFile`
      (`prolog.fnt`), the size check, save the three bytes of `FONT_REC_LO..HI`
      (or `gordon.fnt`'s when those three are already its own), SEI'd copy in,
      re-assert at the prompt, restore at exit
- [x] `docs/programmers-guide.md` and `docs/quick-start.md`: the two keys in
      the keyboard list; `docs/development.md` section 8's asset list and
      `docs/features.md`'s charset line name the fourth font; `setfont prolog`
      noted for reading `.pl` files
- [x] rebuild: `build-kernel.ps1`, `build-tasks.ps1`, `build-reu.ps1`

**Tests after S3a.**

- [x] `powershell -NoProfile -File tools\build-kernel.ps1` -- asserts clean;
      `powershell -NoProfile -File tools\verify-map.ps1` -- `free total 312`,
      `34` pockets (two table values, no bytes)
- [x] `powershell -NoProfile -File tools\build-tasks.ps1`,
      `tools\build-reu.ps1`, `tools\check-reu-fs.ps1` -- clean; `dir` shows
      `prolog.fnt` read-only beside `gordon.fnt`
- [x] a check on `charsets/prolog.fnt` -- 2048 bytes, identical to `gordon.fnt`
      except at `$60*8` and `$A0*8`, where the glyphs are the bar and the
      diagonal and differ from space and the solid block; and `gordon.fnt`'s
      hash unchanged
- [x] `python tests\run_py65.py` -- all ok, including a new case that the
      harness (serving `FONT_REC_*` and `kReuFindFile`) sees the switch at
      start, the restore at exit, the re-assert at a prompt after the record
      was changed under it, a start with the record already `prolog.fnt`'s own
      (a kill) resolving `gordon.fnt` as its restore target, and a missing
      `prolog.fnt` failing cleanly (a message, no switch, the interpreter still
      runs); the harness also asserts that no filesystem write it sees names a
      `.fnt` file (the session writes its record and nothing else)
- [x] VICE (with the user's yes): `run prolog`, type SHIFT+`-` and SHIFT+`=`
      -- the Prolog's screen shows `_` and `\`; `halt.`, then `type` a file
      with the two codes shows `gordon.fnt`'s glyphs and `setfont prolog`
      makes it show `_` and `\`; `setfont gordon` puts it back; `python
      tests\vice\smoke.py` golden unchanged (no screen showed `$60` or `$A0`
      before -- if it changed, move the pair to another duplicate code)
- [x] `python tools\check-ascii.py`, `check-links.py`, `check-version.py` -- ok

**Done when** `_` and `\` can be typed and the interpreter prints them, the
machine is back on `gordon.fnt` after the task exits (or is killed),
`setfont prolog` makes `type`/`edit` show them, and the smoke golden matches.

### S4 -- the reader and the writer

**Build.** Text to terms and back. `prolog-read.inc` and `prolog-write.inc`.

- [x] lexer over screen codes: atoms (lowercase start, `'quoted'` with `''` a
      quote), variables (uppercase or `_`, one cell per name in a term, `_`
      alone always fresh), integers with an optional leading `-`, punctuation,
      `%` comments. `,` `;` `!` are one-character atoms; a graphic run is
      `+ - * / < > = : . \ ^` as long as it goes (`\` is `$A0`, `^` the up-arrow
      key's `$1E`), and a `.` on its own before a space, `%` or the line's end
      ends the clause; the bar is `$5D`
- [x] parser with the fixed operator table (2.1), indexed by atom id:
      precedence climbing over a 32-frame stack in the scratch (`PL_S_SFRAME`,
      4 bytes a frame: the level's max, the operator's atom, the left operand),
      compound terms through an argument stack, the `.` terminator, a line
      counter for errors. Every level first checks the task's real stack
      pointer against `PL_STACK_FLOOR` (`$50`): a term nested deeper than the
      stack can take (27 `f(` levels) is "term too deep", never a stack run
      into the page below. A `,` chain and a list are built **top-down** as
      they are read -- each node fills the hole the previous one left -- so
      either costs no depth and no stack at any length, and a chain comes out
      right-leaning (`a, b, c` is `','(a, ','(b, c))`)
- [x] the variable table: 24 named variables a term, their names in a shared
      72-byte pool; one more is "too many variables", never a variable that
      silently stops sharing its cell
- [x] the writer: `writeq` with the operator table's own precedence and the
      parens it needs, atoms quoted only when the reader could not read them
      bare (a bare name is a lowercase letter followed by lowercase letters,
      digits or `_`; an operator's name as a functor is always quoted), 32-bit
      decimal (INT sign-extended, LONG read from its two word cells), lists
      `[a, b | T]`, unbound variables named `_A` .. `_Z` by first appearance,
      a negative number spaced from a symbolic operator (`a- -1`), an
      iterative walk over a 64-item work stack: a list or a right-leaning
      chain costs it nothing, and a term nested deeper than it holds is
      written up to that depth and ends in ` ...`
- [x] the reader takes its input from the line buffer (`plzLP`, a zero page
      pointer so the lexer reads it through `(zp),y`); `PL_S_ROOT` holds the
      parsed term and is the first of the GC roots (4.5). `write` (the
      unquoted form) arrives with the built-ins in S7; the reader and the
      writer are its two halves
- [x] the operand rule: `-` before a digit is a negative literal only where a
      term is expected (a flag the lexer keeps: after a number, a variable, a
      closing bracket or a non-operator atom), so `3-2` is a subtraction and
      `X = -5` a number

**Tests after S4.**

- [x] `python tests\py65\prolog_read.py`: the round-trip property -- for every
      term in a list (`a`, `X`, `-5`, `100000`, `[a,b|T]`, `foo(bar(1), X)`,
      `a+b*c`, `(a+b)*c`, `'hello world'`), `writeq` then read gives the same
      term back; the canonical forms themselves (37 cases); a syntax error
      reports its line and the next line still reads; the corpus files'
      clauses and queries round-trip
- [x] `python tests\py65\prolog_corpus.py`: runs (the corpus cases have no
      expected answers yet, so it reports them and exits 0; their clauses
      round-trip in `prolog_read.py`)
- [x] `python tests\run_py65.py` -- all ok

**Done when** terms survive a write/read round trip byte for byte in a
canonical form.

### S5 -- the clause database

**Build.** Storing clauses.

- [x] the predicate table: `(atom id, arity)` hashed to a bucket, each bucket a
      clause list on the heap
- [x] `assert` (a copy of the clause term on the heap, its variables fresh, so
      the stored clause shares nothing with the caller; linked at the end in
      one write through the record's last-node pointer), `asserta` (front),
      `retract` (unlink; `retract(Head)` is `retract((Head :- true))`, so it
      removes facts only, as standard Prolog has it), `retractall`, `clause/2`
- [x] the renamer (`plCopyValue`): 32 variables and 32 pending compounds a
      copy; past either it is an error (`PL_S_ERR`), and a walk over a clause
      list stops at it -- never a quiet no-match
- [x] `abolish`: the record leaves its bucket chain and is free for any
      predicate
- [x] a clause is a term: `(:- Head Body)` or just `Head`

**Tests after S5.**

- [x] `python tests\py65\prolog_db.py`: assert and find; the order of
      `asserta`/`assertz`; `retract` by head (and by head+body); `retractall`;
      `clause/2` unifies head and body; a retracted clause's cells are garbage
      (checked in S10's GC tests); the predicate table is in the root set
- [x] `python tests\run_py65.py` -- all ok

**Done when** clauses can be added, listed, matched and removed.

### S5a -- fund the space, and correct what S0-S5 built

**Build.** The room the rest of the plan needs, taken before the solver adds to it --
without overlays, which pay only once the cold code is several windows big (4.8) --
and the corrections a review of S0-S5 found, each with a test that failed before it.

**Measured.** `prolog` holds **93 of the 115 pages** (margin 22): code 33 (8,410 B,
644 fixups), `string.lib` 5, `kMalloc` 55 (53 + 2).

The space, without overlays:

- [x] the selftest leaves the image: the checks are Python calling the routines by
      label (5.1's `Machine`), so no test code or test string ships
- [x] the scratch's work lists share one region (`PL_S_U`, 4.3): 1,156 B -> 452 B
- [x] the pre-interned atoms have fixed ids (`ATM_*`) and the operator tables are
      indexed by id: no id table filled at start, no zero page slot per atom, and
      "is it an operator" is one compare
- [x] the unify, copy and writer work lists, the argument stack, the frame stack and
      the variable table are X-indexed (`lda list,x`), not reached through a pointer
      built per access
- [x] the bump allocator sets no bitmap bits (4.4): fewer bytes, and a cell costs no
      bitmap work on the hot path
- [x] the writer's pushes and `plInit`'s region pointers go through a helper and a
      table
- [x] the region trims: trail, environment and choice stacks 1,024 -> 512 B each
      (the trail is conditional from S6, 4.6), the database block 3 -> 2 pages
      (56 records); the heap keeps its 4,608 cells

The corrections, each the behaviour a py65 check holds the code to (`prolog_read.py`,
`prolog_db.py`, `prolog_unify.py`), and each check failed on the S5 build:

- [x] every parser level checks the task's stack pointer (S4): 40 nested `f(` or 46
      nested `[` are "term too deep" and the stack stays above `$30`
- [x] lists and `,` chains are built top-down, so neither has a length limit; the
      argument stack is bounded across levels, and its overflow is "term too deep"
- [x] 24 named variables a term, each keeping its one cell; a 25th is "too many
      variables"
- [x] a `,` chain is right-leaning: `(a, b, c)` is `','(a, ','(b, c))`
- [x] `=..` and `^` are operators, and `=..` reads as one token (a `.` ends a clause
      only on its own)
- [x] `assert` stores a copy: binding the caller's variable afterwards leaves the
      stored clause as it was
- [x] `abolish` takes the record out of its bucket chain, so a predicate that takes the
      freed record leaves every chain whole and every lookup ends
- [x] `retract(Head)` removes facts only
- [x] the renamer keeps its argument loop's index (the variable map is scanned with X),
      so `h(f(A), B)` and `[A, B]` copy exactly, and a LONG's copy keeps its high word
- [x] the renamer holds 32 variables and 32 pending compounds; past either is an error
      that stops a `clause`/`retract` walk, never a quiet no-match
- [x] the writer writes `a - (-1)` as `a- -1`, names 26 variables (`_A` .. `_Z`), and
      ends a term deeper than its work stack in ` ...`
- [x] the console prints the error code's message (`PL_E_*`: out of memory, atom table
      full, trail full, term too deep, too many variables, predicate table full) and
      "syntax error, line N" for a plain failure
- [x] a console line gives its cells back when it is answered, never below what an
      `assert` keeps (`PL_S_HEAPKEEP`)
- [x] `PL_BLOCK_PAGES` is `floor`ed (KickAssembler divides in floating point), and
      `check-pool-budget.ps1`'s figure for the two blocks is asserted against it

**Tests after S5a.**

- [x] `powershell -NoProfile -File tools\build-tasks.ps1` -- `0 FAILED`
- [x] `powershell -NoProfile -File tools\check-pool-budget.ps1` -- `prolog` 93 pages,
      margin 22
- [x] `python tests\run_py65.py` -- all ok, every prolog test through `Machine` or
      the console
- [x] `powershell -NoProfile -File tools\verify-map.ps1` -- the kernel is untouched

**Done when** the space the steps to S8 need is there without overlays, the overlay
split is decided (4.8), and every correction has a check that failed before it.

**The budget, step by step.** The ceilings below are the pool row
(`check-pool-budget.ps1`) after each step -- the pool is 115 pages. They come from the
measured S5a row and the estimates each step carries; **a step holds its ceiling**, and
if it cannot, the overlay split moves to that step or the next heap trim is taken --
the ceiling does not move.

| After | Ceiling | What buys it |
|---|---:|---|
| S5a (measured) | 93 (margin 22) | -- |
| S6 | 103 | +8-10 of solver |
| S7 | 103 | +10-12 of built-ins, and the heap 4,608 -> 3,072 cells (-12) |
| S8 | 109 | +4-6 of arithmetic |
| S9 (measured) | 94 (margin 21) | the console and the list library; the split (4.8): six pieces, 8.9 KB (35 pages), behind an 8-page window and `overlay.lib`'s 5 |
| S9, the heap (measured) | 99 (margin 16) | the heap 3,072 -> 3,712 cells (+5), paid for by the collector going into a piece (G) at S10 |
| S10 (measured) | 99 (margin 16) | +247 B resident (the unit reruns, the trail reset, the two built-ins, G's stub), inside the 44 pages; the collector in G (1,611 B), inside the window |
| S11 (measured) | 99 (margin 16) | the limits were in place; the `plListLen` fix is the same size |
| S12 (measured) | 109 (margin 6) | +1 resident (the output routines, the save and consult loops; the font install moved into F), `fswrite.lib` 8; F (1,551 B) inside the window |
| S13 (measured) | 104 (margin 11) | the heap 3,712 -> 3,072 cells (-5); the start-up code into piece S, the compaction into piece C, both inside the window; the database file's resident code inside the 46 pages |
| S14 (measured) | 104 (margin 11) | DCG: the translation in piece S, braces in R, `phrase/2,3` in the prelude; no window growth |
| S15a (measured) | 105 (margin 10) | `@`: four atoms, four built-in rows, four operator rows and their lookup (+1: the resident code was 3 bytes under its 46 pages); one key-table value, one glyph |
| S15b (measured) | 112 (margin 3) | +7 of `kMalloc`: the predicate table 2 -> 4 pages, the environment stack 512 -> 1,024 B in a block of its own, the name pool 1,024 -> 1,280 B, the heap 3,072 -> 3,328 cells; the main block is capped at 39 pages, the contiguous run the pool has for it (below); `read/1` resident, `get_char/1` and `put_char/1` in F (the resident code exactly 47 pages) |
| S15 | 113 | +1 at most: the clause selection by key is S13's already |

If a measurement breaks this table, the cold half of the step that breaks it goes into
a piece, then the heap comes down (3,072 -> 2,816 cells is -2 pages), and the table is
rewritten with the measured numbers in the same commit.

### S6 -- the solver

**Build.** Resolution. `prolog-solve.inc`.
**Size.** ~2.0-2.5 KB of code (8-10 pages): the goal loop, the clause try, backtracking, cut and the four control constructs. The environment and choice-point stacks are regions the block already has (512 B each after S5a), so no new `kMalloc` page; the two stacks become GC roots in S10.

**Budget.** <= 103 pool pages after this step: 8-10 of solver on top of S5a's 93.

**Measured.** `prolog` holds **101 pages** (margin 14): code 41 (10,434 B), `string.lib`
5, `kMalloc` 55. The solver is 2,024 B.

- [x] the environment stack and the choice-point stack (4.6): an environment frame is
      8 bytes (the goal, the frame after it, its cut barrier, an if-then-else cut
      point), a choice point 16 (prolog-data.inc's `PL_EF_*`, `PL_CP_*`): 64 frames
      and 32 choice points. A frame is taken back when it is the stack's top and no
      choice point holds it
- [x] a clause is tried by renaming its variables to fresh `REF` cells,
      unifying the head with the goal, then running the body as the new goal with
      the rest of the conjunction as the continuation
- [x] backtracking: the next clause of the same predicate, then the parent
      choice point, undoing the trail and (when `gcGen` matches) the heap top;
      an `assert` bumps `gcGen` (4.4), so a stored clause is never under a reset
- [x] the trail is conditional (4.6): a binding is trailed only when its variable
      is older than the newest choice point; outside a query (`plTrailAll`) and
      inside `retract`'s match every binding is
- [x] first-argument selection (the part of S15's indexing a recursion needs): a
      clause whose head's first argument cannot match the call's is passed over
      before it is renamed, and a choice point is made only while a clause that
      could match is left -- so `nrev`, `append` on a bound list and a count down a
      list leave no choice point and no frame
- [x] cut: `!` cuts the choice points of the current clause's head; failure
      propagates correctly through a cut; a cut in `call/1` or in an if-then-else's
      condition is local
- [x] conjunction (`,/2`), disjunction (`;/2`), `->/2` with and without an else,
      `call/1`, and `\+/1` / `not/1` (as `(G -> fail ; true)`)
- [x] the built-ins the console needs to be asked anything: `true`, `fail`, `=/2`,
      `assert/1`, `asserta/1`, `assertz/1`, `retract/1` (its first match; S7 makes it
      backtrack), dispatched by atom id (`plBiCode`)
- [x] the console answers a query with its first solution in the corpus's format
      (`X = [1,2,3].`, `true.`, `false.`), or its error: `? unknown predicate
      name/arity`, `? not callable`, `? stack full`. `plSolveNext` gives the next
      solution; S9's `;` asks for it
- [x] `writeq` writes the standard spacing the corpus compares against: no space
      after a comma (`f(a,b)`, `[a,b|T]`, `a,b`), and a prefix operator spaced only
      where its operand would join it (`- 1`, `\+ \+a`, `\+ (a,b)`, but `\+a`)
- [x] `nth/3` moved from the `lists` case to `arith`: it needs `is` and `>` (S8)

**What the measurement shows.** Renaming copies the whole clause on every call, and
nothing reclaims a deterministic computation's cells until the collector: a naive
reverse of 10 elements takes ~1,300 cells, and of 20 fills the 4,608-cell heap. S10 is
what makes larger programs run; the corpus and the S6-S9 tests stay within the heap.

**Tests after S6.**

- [x] `python tests\py65\prolog_solve.py`: `append/3` forwards, backwards and with
      both inputs open (every split); `member/2` enumerates all solutions; a query
      with no solution fails; a cut inside a clause prunes the alternatives and does
      not prune the caller; `!` in a clause that then fails; a cut in `call/1` is
      local; `(a ; b)` order; if-then-else commits, takes the else, and fails
      without one; `\+` binds nothing; nested `call/1`; naive reverse and a count
      down a list leave no choice point and no frame; an unknown predicate, a goal
      that is not callable and a full choice stack stop with their error; the
      console's answer lines
- [x] `python tests\py65\prolog_corpus.py`: the `lists` and `family` programs
      now answer, checked against their `.expected` (12 answers)
- [x] `python tests\run_py65.py` -- all ok

**Done when** the corpus's pure logic programs give the reference answers.

### S7 -- the built-ins that are not arithmetic

**Build.** The vocabulary a program needs. `prolog-builtins.inc`, and the prelude
`prolog-prelude.pl` (Prolog the interpreter asserts at start; `tools/gen-prolog-prelude.py`
writes it as screen codes, `prolog-prelude.inc`, and the build checks it is current).
**Size.** ~2.5-3.0 KB (10-12 pages), the largest step: the control predicates, the type tests, `functor/arg/=../copy_term`, `findall`, `bagof`/`setof` (0.8-1.0 KB on their own: group keys, the existential quantifier, sorting), the list and write helpers, and the built-in dispatch table (~150 B of data). No block growth: `findall`'s lists are heap cells.

**Budget.** <= 103 pool pages after this step: 10-12 of built-ins, and the heap comes down 4,608 -> 3,072 cells (-12) in the same step; the row is measured before and after the trim. The built-ins are written as the pieces of 4.8 will hold them: a built-in that runs a goal keeps its loop resident, its leaf work in B1 or B2.

**Measured.** `prolog` holds **103 pages** (margin 12, the ceiling): code 58 (14,632 B),
`string.lib` 5, `kMalloc` 40 (38 + 2). The built-ins are ~4.2 KB with the prelude -- over
the estimate, and the ceiling holds because the step also took: the heap trim (-12), the
built-in atom names kept in the image instead of copied into the name pool (the pool
1,536 -> 1,024 B, -2), and the database routines the solver's clause walk replaces
(`plDbClause`, `plDbRetract`, `plDbRetractAll`, `plDbMatch`, `plDbSetup`, `plDbCount`).

- [x] control: `true fail once \+` (`\+` runs the goal, succeeds when it has
      no solution, and leaves the trail as it was)
- [x] type and term: `var nonvar atom integer number atomic compound callable
      is_list`, `=/2` and `\=/2`, `==/2`, `\==/2`, `compare/3` -- the standard order
      (`plCompare`): variables < numbers < atoms < compounds; numbers by value, atoms
      by their names in ASCII's order, compounds by arity, name, then arguments. The
      `@<` family is not there yet: `@` is `$00` on this keyboard, the code that ends a
      string, so the operators cannot be typed; `compare/3` expresses each of them, and
      S15a adds the character and the operators
- [x] term construction: `functor/3` (both directions), `arg/3`, `=../2`
      (both directions), `copy_term/2`, `term_variables/2`
- [x] `findall/3`: the goal runs inside the solver -- a `PL_CPK_FINDALL` choice point
      holds the list, and an internal goal (`TAG_INTERNAL`) copies each solution onto
      it and fails into the next; a copy bumps `gcGen` as an assert does, so no
      backtracking resets the heap below it
- [x] `bagof/3` and `setof/3`: Prolog in the prelude over `findall`, `keysort` and two
      helpers -- `'$bag'/4` (the goal without its `^` prefixes, and the witness of its
      free variables) and `'$groups'/2` (one group per identical key); one solution
      per key, none when the goal has none; `setof` sorts and deduplicates each group
- [x] `sort/2`, `msort/2`, `keysort/2`: one stable merge sort over the standard order,
      lists of up to 255 elements
- [x] `write/1`, `writeq/1`, `print/1`, `nl/0`, `tab/1`; an answer starts on its own
      line after what the query wrote
- [x] `clause/2` and `retract/1` backtrack: they are the solver's clause walk in a mode
      (`PL_S_CMODE`: call, clause, retract) with their own choice point kinds;
      `retractall/1` is the prelude's (`retract((H :- _)), fail`); `abolish/1`
- [x] `assert/1` etc. reachable from a query (S6)
- [x] `between/3`, `length/2` and `succ/2` move to S8: they need integer arithmetic

**Tests after S7.**

- [x] `python tests\py65\prolog_builtins.py`: one check per built-in, both
      directions where it has two; `findall` over a backtracking goal; `\+`
      does not leak bindings; `copy_term` gives independent variables; `bagof`
      answers once per binding of its free variable and `X^Goal` groups
      everything into one bag; `setof` sorts and removes duplicates; both fail
      on a goal with no solution; the sorts across every kind of term, keysort
      stable; `clause`/`retract` backtracking, `retractall`, `abolish`
- [x] `python tests\py65\prolog_db.py` -- clause/retract/retractall as queries
- [x] `python tests\py65\prolog_corpus.py` -- all cases (`arith` waits for S8)
- [x] `python tests\run_py65.py` -- all ok

**Done when** the corpus programs that use these built-ins pass.

### S8 -- arithmetic

**Build.** 32-bit integer arithmetic with canonical numbers. `prolog-arith.inc`.
**Size.** ~1.0-1.5 KB (4-6 pages): the expression evaluator over a small stack, 32-bit `+ - * / // mod abs sign`, canonicalisation into `INT`, the comparisons, the division-by-zero error. `plMkNum` and the 32-bit decimal printer already exist.

**Budget.** <= 109 pool pages after this step: 4-6 of arithmetic, resident.

**Measured.** `prolog` holds **109 pages** (margin 6, the ceiling): code 64 (16,247 B),
`string.lib` 5, `kMalloc` 40. The evaluator and the comparisons are ~1.3 KB; the prelude
grew by `between/3` and `length/2`. The prelude's own clauses are stored without a copy
(`PL_S_DBRAW`: a parsed prelude term shares nothing), so it holds 363 heap cells at boot.

- [x] `is/2`: evaluate `+ - * / // mod abs sign`, unary minus, flat (`plEval`: a work
      stack of the expressions still to do and a value stack, in the shared scratch);
      a result that fits 13 bits becomes `INT` (`plMkNum`)
- [x] comparisons `=:= =\= < > =< >=` across `INT` and `LONG`
- [x] division: `//` truncates toward zero, `/` does the same (there are no floats),
      `mod` follows the divisor's sign (the ISO rule), division by zero is an error
      reported to the prompt (`? division by zero`); an unbound variable or an atom in
      an expression is `? bad argument`
- [x] overflow wraps at 32 bits (documented in the guide, S16)
- [x] `write` prints a 32-bit value in decimal (S4's)
- [x] `between/3`, `length/2` (both directions) and `succ/2`, moved here from S7:
      `succ/2` in assembly, `between/3` and `length/2` in the prelude
- [x] `plMkNum` takes a value as an `INT` only when its whole high word is `$0000` or
      `$FFFF`: 16777216 is a LONG, and 2147483647 + 1 is -2147483648

**Tests after S8.**

- [x] `python tests\py65\prolog_arith.py`: precedence, the INT/LONG edges, results
      canonical (`X is 2 + 3, X == 5`), the 32-bit wrap (`100000 * 100000`,
      `2147483647 + 1`, `-2147483648 - 1`), `//`, `/` and `mod` over every sign
      combination, division by zero and a bad expression answered with their error,
      the comparisons across INT and LONG, `succ/2` both ways, `between/3` generating
      and testing, `length/2` both ways
- [x] `python tests\py65\prolog_corpus.py`: `arith` (factorial, double, the
      operators, `nth/3`) matches its `.expected` -- all three cases, 19 answers
- [x] `python tests\run_py65.py` -- all ok

**Done when** the arithmetic corpus agrees with the reference answers.

### S9 -- the console, and the overlay split

**Build.** What the user touches, and the split of 4.8.
**Size.** ~0.6-0.8 KB (3 pages) of console: the answer printer (variable table, `;`), the error lines, the `halt` path. The prelude is 1-2 pages of data if it ships in the image, or nothing if it is a `prolog.pl` file loaded through S12's read path. A few dozen bytes of session state go in the instance buffer.

**Budget.** <= 98 pool pages after this step: 3 of console and the overlay split of 4.8 (five pieces behind a 10-page window, `overlay.lib` 5, -15 net); the prelude is 1-2 pages of image data and becomes a `prolog.pl` file if the row would pass the ceiling.

**Measured.** `prolog` holds **94 pages** (margin 21): code 44 (11,016 B, the 2 KB window
included), `string.lib` 5, `overlay.lib` 5, `kMalloc` 40. The six pieces are 8.9 KB in
`prolog.ovl`. The prelude's text is a piece of its own (P), not resident image.

- [x] the overlay split (4.8): R, W, D, B1, B2 and P in `prolog.ovl` behind a 2,048-byte
      window; `LIB_OVERLAY` in `libMask`; `plOvm.init` at start, and without the files
      the interpreter says `? no prolog.ovl` and leaves
- [x] the line read by `kReadString` (`kArg` not live across it; the reader
      loops on Y = 0 with a `SYS_YIELD`), continuation to the full stop across
      lines (`|: `, one 127-character buffer), `%` to end of line; a blank line or a
      comment reads nothing
- [x] the answer format of 4.9: bindings on one line; while choice points are left the
      console waits for a key -- `;`, `n` or space for the next answer (" ;"), any
      other for "."; `false.` after the last; `true.`; `assert`/`assertz` taking a clause
- [x] error reporting with the line number, and the prompt returning
- [x] the prelude's list library: `append/3`, `member/2`, `reverse/2`, `nth0/3`,
      `nth1/3`, `last/2`, `select/3`, `sum_list/2`, `max_list/2` (`maplist/2` needs
      `call/N`, a later item). A prelude predicate is the library's (`PL_DR_LIB`): the
      first clause a user asserts for one replaces its clauses, as a user's definition
      overrides a library predicate
- DCG expansion (`-->`) in the reader is S14's (it grows R, which the window must hold)
- [x] `halt/0` leaving the task cleanly through the exit path of section 4.12
      (the font restored, the display handed back, the screen freed), typed alone or
      inside a query

**Tests after S9.**

- [x] `python tests\py65\prolog_console.py`: `;` for the next answers, a key that ends
      with ".", `false.` after the last answer that left a choice point, "." at once
      when none is left; `n` and space; `true.` and `false.`; a query and a list over two
      lines; a blank and a comment line; a syntax error and the prompt after it; the
      list library; a user's `member/2` replacing the library's; `halt/0` in a query; the
      session running through its overlays
- [x] `python tests\py65\prolog_boot.py`: without `prolog.ovl`, `? no prolog.ovl` and
      the exit
- [x] `python tests\py65\prolog_corpus.py` -- all cases
- [x] `python tests\run_py65.py` -- all ok (the harness serves `overlay.lib`'s contract
      from `tasks-out/prolog.ovl`)
- [x] VICE (with the user's yes): `tests/vice/prolog-paths.py` first session --
      `run prolog`, type the family-tree clauses, ask `ancestor(tom, X)`, see
      the bindings and the `;` prompt, `halt.`, back in the shell; the list
      library, `is/2`, `findall/3`, `setof/3`, the sorts, the `|:` prompt and
      `write/1` answer as in py65

**Done when** a user can type a program, query it, and leave -- in VICE, on the
real keyboard.

### S10 -- garbage collection

**Build.** The collector of 4.4 and the root set of 4.5.
**Size.** ~1.0-1.5 KB in piece G: mark (the mark stack, 128-256 B, in the scratch), the passes over the bitmap, `garbage_collect/0` and `gc_stats/3`. ~0.4 KB resident: the reruns of a unit after a collection (4.4). The bitmap region (464 B) already exists.

**Budget.** <= 101 pool pages after this step: 2 resident; G fits the 2,048-byte window, so it adds nothing else.

**Measured.** `prolog` holds **99 pages** (margin 16), as before the step: the resident
code is 11,263 B (+247: the reruns, the trail reset, `garbage_collect/0`, the two atom
names, G's stub), one byte inside its 44 pages; G is 1,611 B. The collector **slides**
rather than sweeps (4.4): every allocation is a contiguous run, so a sweep's holes would
mostly go unused, and a slide keeps the bump allocator and the heap marks right with no
cost on the allocation path. The hot paths gain one `lsr` a goal and one a backtrack
(`PL_S_GCTRY`). A collection that keeps the ~800 cells the prelude and a query hold
takes about 0.4 s at 1 MHz.

**A correction.** The trail was never emptied between queries: outside a query every
binding is trailed, and a query's last bindings stayed on it, so after 256 such entries
every query answered `? trail full`. `plSolve` now empties the trail; the collector
needs that too (an entry from an earlier line names a cell the heap has given again).

- [x] the sliding collector: mark from the roots with the mark stack in the shared
      scratch and the rescan when it fills, the block counts, the pointer move, the
      slide (`prolog-ovg.inc`)
- [x] a header marked as `$C0 | arity`, a LONG's own cell followed by its raw words,
      so the linear passes need no second bitmap
- [x] every root of 4.5, each marked from and moved; the heap marks moved
- [x] the reruns: a goal (`slvAfter`, `slvResume`), a clause's rename (`slvRenOom`), a
      line's read (`plLoopRdErr`); `PL_S_GCTRY` cleared where a unit starts
- [x] `garbage_collect/0` and `gc_stats(Collections, Live, Freed)` -- built in for
      the tests, documented as debugging tools
- [x] G, the collector's piece, with its `OvEntry` stub and `plGc`
- [x] the out-of-memory path: the second failure in a unit is "out of memory" and the
      query fails -- the prompt and the database survive
- [x] the trail emptied when a query starts
- [x] the regions of 4.3 against the code's real usage: the collector's mark stack and
      block counts fit the shared scratch (asserts), and its zero page is the writer's

**Tests after S10.**

- [x] `python tests\py65\prolog_gc.py`:
  - a countdown over several heaps' worth of cells runs to its end (`gc_stats`);
  - a term held in each root (a clause's variable in an environment, a choice
    point's alternative, a trailed binding, `findall`'s solutions so far, an
    asserted clause, a LONG and an open list in a query variable) survives;
  - backtracking into a choice point made before collections still resets the heap;
  - a deep choice-point tree, then a cut: the answer is right after the collections;
  - `findall` over 500 solutions, outgrowing the heap while it collects them;
  - a `copy_term/2` that runs out part-way runs again and answers as in an empty heap;
  - a line whose read runs out is read again after one collection;
  - live data bigger than the heap is "out of memory", and the next query runs;
  - two collections with nothing between: the second frees nothing and moves
    nothing; the atom table and the predicate table's keys are untouched
- [x] `python tests\py65\prolog_console.py`: 14 queries of 20 trailed bindings each
      answer (the trail starts empty)
- [x] `python tests\py65\prolog_corpus.py` -- all cases, with `gc` (a countdown, a
      LONG accumulator, a loop of naive reverses), which exhausts the heap without a GC
- [x] `python tests\run_py65.py` -- all ok
- [x] `powershell -NoProfile -File tools\build-tasks.ps1` -- `0 FAILED`, and
      the pool-budget row for `prolog` is what the plan expects

**Done when** a long-running query in a small heap completes and the GC's
counters are right.

### S11 -- limits and failure

**Build.** Every way to run out of room is a clean error.
**Size.** ~0.4 KB (2 pages): the full-stack and full-table checks with their messages, the malformed-clause rejection.

**Budget.** <= 103 pool pages after this step: 2 of checks.

**Measured.** `prolog` holds **99 pages** (margin 16): the checks were already in place
from S2-S10, and each limit driven to its edge answers its message and leaves a session
whose next query answers. One limit was wrong, and its fix is the same size:
`plListLen` (the sorts' and `=..`'s list length) kept its count in `plzTmp2`, which
`plDeref` clobbers, so a list whose tails are bound variables -- `length/2`'s -- was
miscounted: `msort/2` of 300 such elements answered a 65-element list. The count has a
byte of its own (`PL_S_LCNT`). The limits a session meets, after the prelude:

| Limit | Room | Message |
|---|---|---|
| environment stack | 128 frames (a recursion that is not a tail call, `call/1`, a left-nested conjunction) | `? stack full` |
| choice stack | 32 choice points | `? stack full` |
| trail | 256 bindings older than a choice point | `? trail full` |
| heap | 3,328 cells free between queries (the collector frees the rest): a list of about 640 elements | `? out of memory` |
| clause database | `prolog.db`, 65,280 bytes: 1,500 facts and 400 rules are tested; compacted when full | `? database full` |
| atom table | 147 more atoms, 1,157 bytes of names | `? atom table full` |
| predicate table | 95 more predicates (the prelude holds 25 records) | `? predicate table full` |
| one copied term, `term_variables/2` | 32 and 64 variables | `? too many variables` |
| the evaluator, the unify and copy work lists | 32, 64, 32 entries | `? term too deep` |
| the sorts, `=..` | 255 elements | `? bad argument` |
| a clause over lines | 127 characters | `? syntax error` |

The writer names 26 variables `_A`..`_Z`; past them a variable is written `_` (a term
with more is legal; only its printed form loses which `_` is which). S15b raises these
limits with what is left of the pool once every other step is in.

- [x] trail full, environment full, choice-point full: the query fails with the
      message and the machine is consistent afterwards (`plSolve` resets the stacks and
      the trail, the console the heap)
- [x] command stack depth for `call/1` recursion: not a separate limit -- `call/1` runs
      on the environment stack
- [x] the atom table full (the table or its name pool): the reader reports it and the
      query fails
- [x] a malformed database (a clause that is not a clause) is rejected by `assert/1`
      with a message (`prolog_db.py`); a clause with too many variables too
- [x] `plListLen`'s count kept across `plDeref` in a byte of its own

**Tests after S11.**

- [x] `python tests\py65\prolog_limits.py`: each limit of the table above driven to
      its edge by a computed query -- also inside `findall/3`, `\+` and a condition --
      its message, and a normal query answering on the same state
- [x] `python tests\run_py65.py` -- all ok

**Done when** no input can leave the interpreter in a state where the prompt
stops answering.

### S12 -- files: save, load, listing

**Build.** Storage on the REU filesystem (4.10).
**Size.** ~0.8-1.0 KB (3-4 pages) of code, plus the lazy libraries it holds while alive: `fsread.lib` 2 pages and `fswrite.lib` 8 pages = **10 pool pages** (if the resident `kReuFindFile`/`kReuLoad`/`kReuDmaRange` cover the whole-file read, only `fswrite.lib`'s 8 pages are spent). The file record and the unsaved flag are a dozen bytes of the instance buffer.

**Budget.** <= 112 pool pages after this step: 1 of resident drivers (consult alternates R and D, save walks the database and calls W), the file code in a piece inside the window, and `fswrite.lib`'s 8 pages; the read half uses the resident `kReuFindFile`/`kReuDmaRange` so `fsread.lib` is not loaded.

**Measured.** `prolog` holds **109 pages** (margin 6): the resident code is 11,676 B
(46 pages, 100 B spare), `fswrite.lib` 8. The file code is a piece of its own, **F**
(1,551 B), which also took every error message out of W (W is 1,819 B, room for S15b's
variable names) and the start's `prolog.fnt` install out of the resident code. The
writer prints through the resident `plPutc`/`plPuts`, which send its text to the
screen, a count, or the save's buffer. The file record, the position and the counts
are 17 bytes of the scratch, not of the instance buffer.

**Corrections.** The writer joined a symbolic atom to a symbol character before it --
`t :- \+ p(0)` was written `t:-\+p(0)`, which reads as the atom `:-\+` -- so `writeq`
now puts a space between them (within one term: `write(-), write(>)` still prints
`->`). A load first stored its clauses as the prelude stores its own, which marked
them the library's; it asserts them as typed clauses.

- [x] `save/1`: two passes (count, then `kReuCreate` + `kReuWriteAt` in 128-byte runs),
      through a temporary name and a rename
- [x] `load/1` / `consult/1`: `kReuFindFile` + `kReuDmaRange` windows into the line
      buffer, clause by clause; the file's predicates replace their old clauses
- [x] `listing/0`, `listing/1` (Name or Name/Arity): the same text to the screen
- [x] the file errors: missing file, read-only, no space or directory full, a name of
      more than 8 characters -- each reported, none destructive
- [x] an "unsaved changes" flag: `save` and `load` clear it, `assert*`, `retract*` and
      `abolish` set it, and the first `halt.` warns once
- [x] `KF_TAKES_ARGS`: `run prolog family` loads `family.pl` at start
- [x] `libMask` gains `LIB_FSWRITE`; the read half uses the resident
      `kReuFindFile`/`kReuDmaRange`, and `fsread.lib` is not loaded
- [x] the sample programs `src/prolog/*.pl` seeded into the image, read-only
- [x] the console: `GordonProlog v1.0` on the screen's second line, the first prompt two
      lines under it; RUN/STOP at the prompt breaks off what was typed, a clause's
      earlier lines too (`kReadString`'s request key 4, which `string.lib` gives the
      callers that ask for its request keys; the shell's line carries on)

**Tests after S12.**

- [x] `python tests\py65\prolog_files.py` (the harness's in-memory files):
      save then load round-trips a database; the exact text is `writeq` + full stop +
      `$0D $00` per line; saving again replaces the file; a read-only name refuses and
      stays; hand-written text (comments, blank and indented lines, two clauses on a
      line, the letter m) loads; a file loaded twice does not double; a syntax error
      half-loads with its line; a missing file and a bad name error; `listing/0,1`;
      an empty database; a changed database makes the first `halt.` warn and the
      second leave; `run prolog <name>`
- [x] `python tests\py65\prolog_corpus.py` -- all cases, including `samples`, which
      loads the image's sample programs and queries them
- [x] `python tests\run_py65.py` -- all ok
- [x] VICE (with the user's yes): `tests/vice/prolog-paths.py` learns: `save(fam)`,
      `halt.` (no warning after the save), `setfont prolog` and `type fam.pl` show the
      file, `run prolog family` loads the sample at start, `load(fam)` and a query of it

**Done when** a session's database survives a save, a `halt.` and a load --
and `type` and `edit` read the file.

### S13 -- the REU database file

**Build.** The clause database moves out of the heap into `prolog.db`, a fixed 64 KB
file in the REU: up to roughly 3,000 small facts or 1,000 rules where the heap holds
about 470 or 90 (S11's table). The heap keeps only what a query builds, so it shrinks
and pays for most of the step.

**Size.** Resident: the clause walk over the file and the fetch, ~0.4 KB. In piece D:
compiling a clause into a record. In piece C (1 KB): compaction, abolish and the
retract unlink. In piece S: the start-up code (`plInit`'s tables, the atom table's
start, creating and clearing the file, the banner).

**Budget.** 104 pool pages after this step, margin 11: the heap 3,712 -> 3,072 cells
(-5), the start-up code out of the resident image, the step's own resident code.

**The design.**

- **The file.** `prolog.db`, 65,280 bytes (255 pages: a file's size is 16 bits),
  created on the first run (`kReuCreate`, fswrite.lib, which S12 already holds) and
  found with `kReuFindFile` after that; a session starts with it empty (the free
  offset at its first record, 16). Records are appended at the free offset; a dead
  record's space comes back when a compaction rewrites the live ones. A machine whose
  filesystem has no room for it: `? no room for prolog.db`, and the task leaves, as
  without `prolog.ovl`.
- **A record** is one clause: a 10-byte header -- the next record of the predicate
  (2 bytes, 0 = none), its length in cells (2), the head's first-argument key (2) and
  its tag (1: the key `plClauseFits` compares: an atom, a small integer, a functor's
  header word; a variable fits anything), the compaction's mark (1) and forwarding
  offset (2) -- then the clause's cells, laid out as the heap lays out a term, cell 0
  the clause, with every REF, STR and LONG payload an index relative to cell 0 and
  each compound header marked as the collector marks it (`$C0 | arity`), so a linear
  pass can tell a header from a cell.
- **The directory** is the database block's predicate records (120 after S15b): the first and the last record's offsets replace the heap clause list.
- **A call** walks the predicate's chain by fetching each record's header (a short
  `kReuDmaRange`, resident) and testing its key, so a clause that cannot match is
  passed over without its cells being read (S6's first-argument selection, as fast as
  now); a clause that could match is fetched whole into the heap at its top and
  relocated -- each payload plus the heap index it landed at, each header back to its
  word -- which is the renaming: its variables are fresh cells. `clause/2` and
  `retract/1` walk the same chain.
- **assert** copies the clause to the heap as a contiguous run (the renamer, as
  now), turns it into the record form and appends it with `kReuWriteAt`, linking it
  from the predicate's last record; its heap cells are garbage at once. assert no
  longer moves `PL_S_HEAPKEEP` or bumps `gcGen`: a stored clause is not a heap term.
  **retract** clears the live flag and unlinks the record; **abolish** empties the
  chain.
- **The prelude** is compiled into the file at start like any assert, so its 771
  heap cells go back to the queries.
- **The collector** loses two roots (the clause lists and the clause nodes a choice
  point holds are file offsets now); a choice point's next clause is an offset.
- **The file fills**: a compaction (piece C) marks the records the directory and
  the open choice points reach, gives each a forwarding offset, fixes the links, the
  directory and every choice point's offset, and slides the live records down; then
  the append is tried again, and a file full of live clauses is `? database full`.
- **save/listing/consult** are unchanged in what they do: `save` and `listing` fetch
  each clause into the heap to write it; `load` asserts.

- [x] the file: create on the first run, find after; clear at start; `? no room for prolog.db`
- [x] the record form: compile (piece D) and fetch (resident), headers marked as the
      collector marks them, payloads relative
- [x] the directory in the predicate records: first and last offsets; the clause walk
      over the file with the key in each header
- [x] assert, asserta, retract, abolish, clause/2 over the file; assert no longer keeps
      heap (`PL_S_HEAPKEEP`, `gcGen` only for findall)
- [x] the prelude compiled into the file at start
- [x] the collector's roots without the clause lists; choice points hold offsets
- [x] compaction when the file fills, the directory and the choice points fixed
- [x] the heap 3,712 -> 3,072 cells, the pool assert and `check-pool-budget.ps1` with it
- [x] the start-up code (`plInit`'s tables, `plScreen`, the atom table's start, the
      prelude loop) in a piece of its own
- [x] S11's table rewritten: the clause count, the heap

**Tests after S13.**

- [x] `python tests\py65\prolog_dbfile.py` (the harness's REU file): 1,500 facts
      and 400 rules asserted and queried, the last as fast to find by its first
      argument as the first; a query's heap room the same with them loaded as
      without; retract and abolish over the file; a compaction when the file fills,
      with choice points open across it; `? database full`; the prelude in the file;
      a missing filesystem room is `? no prolog.db`
- [x] every earlier py65 test unchanged (the solver, the built-ins, the collector,
      the files, the limits), the corpus
- [ ] `python tests\run_py65.py` -- all ok
- [ ] VICE (with the user's yes): a session that loads a large program

**Done when** a database of thousands of clauses is queryable and every earlier test
still passes.

### S14 -- DCG

**Build.** The last piece of syntax: grammar rules, and the braces they need.
**Size.** The translation in piece S (it runs at assert, so the reader does not grow);
the braces in R and W; `phrase/2,3` in the prelude.

**Budget.** 104 pool pages after this step: every part is inside a piece, and the
window stays 8 pages.

- [x] braces: SHIFT+`*` -> `$74` and SHIFT+up-arrow -> `$6A` in `keyTableShift`, the
      two glyphs in `prolog.fnt` (4.11); the reader takes `{T}` as `'{}'(T)` and `{}` as
      an atom, the writer prints `{T}` back and the atoms `{}` and `!` bare
- [x] DCG: assert meets `H --> B` (`PL_E_DCG`), piece S translates it into the
      difference-list clause (`S0`/`S` style), and the assert runs again on the result:
      terminal lists, `[]`, `!`, `{Goal}`, `\+`, `,`, `;`, `->`, a variable (through
      `phrase/3`) and nonterminals with arguments; `consult` and `load` translate the
      same way
- [x] `phrase/2` and `phrase/3` in the prelude, a list as the body included
- [x] `docs/prolog.md`, the user guide, with every keyboard and font difference
- [x] no new piece: S holds the translation beside the start-up code

**Tests after S14.**

- [x] `powershell -NoProfile -File tools\build-tasks.ps1` -- `0 FAILED`
- [x] `powershell -NoProfile -File tools\check-pool-budget.ps1` -- the
      `prolog` row still has margin
- [ ] `python tests\run_py65.py` -- all ok
- [x] `python tests\py65\prolog_dcg.py`: braces read and write back; listings of the
      translation; grammars parse, generate (`findall` over a sentence) and return a
      remainder; a grammar consulted from a file
- [x] `python tests\py65\prolog_font.py`: `prolog.fnt` differs from `gordon.fnt` at
      `$60`, `$6A`, `$74`, `$A0` and `$DE` only
- [x] `python tests\py65\prolog_corpus.py` -- all cases
- [ ] VICE (with the user's yes): the braces typed on the Prolog screen; a grammar run

**Done when** a grammar runs and every earlier test still passes.

### S15a -- `@` and the standard-order operators

**Build.** The character the C64 types as the string terminator, done the way S3a did
`_` and `\`, then the four operators that need it. The last of the language steps,
right after S14's braces, before the speed work.
**Size.** A few dozen bytes of code (four atoms, four dispatch rows, the reader's
character class); two values in the kernel's key table; one glyph in `prolog.fnt`.

**Budget.** <= 115 pool pages after this step: no page of its own.

- [x] the key: SHIFT+`@` -> `$DE` (section 4.11); `keyTableShift` changes one value and
      no byte is added
- [x] the glyph: `gordon.fnt`'s own `@` drawn at `$DE` in `prolog.fnt`
      (`tools/seed-font.ps1`); `gordon.fnt` unchanged
- [x] the reader takes the code as `@`, a graphic character; the writer prints it;
      `plScrAsc` orders it (and the braces) as ASCII does
- [x] `@<`, `@>`, `@=<`, `@>=` (xfx 700, atoms 78-81) in the operator table (rows 25-28,
      `plOpRow`), each a `biCmpOp` row: the standard order `compare/3` already
      implements (`plCompare`)
- [x] `edit` takes the key as any printable one; `docs/edit.md` and `docs/prolog.md` say
      to run `setfont prolog` first

**Tests after S15a.**

- [x] `python tests\py65\prolog_builtins.py`: the four operators across every kind of
      term, agreeing with `compare/3`; `@` reads and writes back
- [x] a check on `charsets/prolog.fnt`: the new glyph, and every other code still
      `gordon.fnt`'s except `$60`, `$6A`, `$74`, `$A0` and `$DE`
- [x] `powershell -NoProfile -File tools\verify-map.ps1` -- the kernel's free bytes
      unchanged (one table value)
- [ ] VICE (with the user's yes): the key types `@` on the Prolog screen
- [ ] `python tests\run_py65.py` -- all ok

**Done when** `X @< Y` and its three siblings are typed and answered as standard Prolog.

### S15b -- the limits, revisited

**Build.** Nothing new: the limits S11 measured, raised where the pool lets. It comes
after the language steps (S14, S15a) and before the speed work, and it spends the pool
in the order below -- the limits a user meets first come first. Each limit is a
constant with an assert, or a small change in one place; none changes the dialect.
**Size.** What the margin after S15a is, less what S15 and S16 keep; nothing is built
that does not fit it.

**Budget.** 112 pool pages after this step, margin 3. The page count is not what
limits it: each block must be one contiguous run of the pool. After a boot the shell
(17 pages) is resident when prolog loads, so the layout is fixed:

| Step | Pages | Free after it |
|---|---|---|
| after boot | shell 0-16, `string.lib` 108-112, `fsread.lib` 113-114 | 17-107 |
| prolog's code, 47 (lowest fit) | 17-63 | 64-107 |
| `overlay.lib`, 5 (a library: highest fit) | 103-107 | 64-102: 39 in one run |
| the main block, 39 | 64-102 | none |
| the database block, 4: no room, so the shell is evicted (and `fsread.lib` with it) | 0-3 | 4-16, 113-114 |
| the environment stack's block, 4 | 4-7 | 8-16, 113-114 |
| `fswrite.lib`, 8 (highest fit) | 9-16 | 8, 113-114 |

So the main block is capped at the 39 pages between the code and `overlay.lib` -- one
fewer for each page the resident code grows -- and the room the shell's eviction frees
takes the two small blocks and `fswrite.lib`. A 43-page main block (the first try) did
not start in VICE: py65 has no pool and `check-pool-budget.ps1` counts pages, so
neither saw it. The environment stack moved out of the main block into its own to use
that freed room; an `.assert` in `prolog-data.inc` holds the main block to 39 pages.

**Measured.** After start the library holds 25 of the 120 predicate records, 108 of
the 255 atoms and 123 of the 1,280 name bytes: the user has 95 predicates, 147 atoms
and 1,157 name bytes. The environment stack is 128 frames; the heap 3,328 cells. In
VICE, with Prolog running, the pool holds 112 pages laid out as the table above says.

The limits, as S11 measured them after the prelude, with what raising each one costs:

| Limit | Now | What raising it costs |
|---|---|---|
| environment stack | 64 frames: a recursion that is not a tail call stops near 64 levels -- a naive reverse runs on 55 elements and is `? stack full` on 70 | 32 frames a page of `kMalloc` (8-byte frames) |
| predicate table | 34 user predicates: the prelude holds 22 of the 56 records | 32 records a page of the database block |
| choice stack | 32 choice points | 16 a page (16-byte choice points) |
| trail | 256 bindings older than a choice point | 128 a page |
| heap | 3,072 cells, all free between queries: a list of about 600 elements | 128 cells a page (with its bitmap); a cell index holds up to 8,192 |
| the writer's variable names | `_A`..`_Z`; past 26 a variable is written `_`, so the printed form no longer tells which is which | a two-letter name (`_A1`.. or `_AA`..) in the writer: a few dozen bytes in W, which has 24 bytes free -- something moves out of W first |
| atom table | 255 atoms (162 the user's) and a 1 KB name pool (901 bytes free) | the pool: 4 pages of names a page; past 255 atoms the id is no longer a byte -- every `ldx` of an id, the dispatch and the operator tables (not small) |
| named variables in one term | 24 (the reader's table) | 3 bytes a name in the scratch, and the name pool |
| one copied term | 32 variables, 32 compounds queued (the renamer's lists) | 4 bytes an entry in the shared scratch, which the writer's stack already sizes |
| `term_variables/2` | 64 variables | as the copy's |
| the work lists | the evaluator 32, unify 64 | as the copy's |
| the sorts, `=..` | 255 elements (8-bit indices) | 16-bit indices in the merge sort: B1's code, not memory |
| one line, one clause over lines | 127 characters (the instance buffer) | the line moves out of the instance buffer into the block: a page |
| a clause in a file | 127 characters joined (leading spaces dropped) | as the line's |
| a program's name | 8 characters (`.pl` makes 11, the filesystem's) | the filesystem's |
| a load's error line | the line number is a byte: past 255 it wraps | two bytes and the number printer's 16 bits |
| a save's old file | its space stays until `compact` (a delete is a tombstone) | writing in place when the new text fits, as `edit` does |

- [x] the pool row after S15a: the margin this step may spend (10, less S15's 1 and
      S16's 2)
- [x] the predicate table 56 -> 120 records (+2), the environment stack 64 -> 128 frames
      in a block of its own (+2), the name pool 1,024 -> 1,280 B (+1), the heap 3,072 ->
      3,328 cells (+2); the choice stack and the trail stay
- [x] keyboard input: `read/1` (resident: it runs the console's line reader and R; its
      variables looked up from the query's last entry on, `PL_S_VBASE`; a line read
      once across a collection's rerun, `PL_S_RDKEEP`), `get_char/1` and `put_char/1`
      (F); `end_of_file`, `end_of_line`
- [x] S11's table rewritten with the new numbers; `docs/prolog.md` states every limit

**Tests after S15b.**

- [x] `python tests\py65\prolog_limits.py`: each raised limit at its new edge, its
      message, and the next query answering; a 100-deep recursion that is not a tail
      call runs
- [x] VICE: `run prolog` starts after a boot with the pool at 112 pages, laid out as the
      table above; `tools/shots.py prolog`
- [x] `python tests\py65\prolog_io.py`: `read/1`, `get_char/1`, `put_char/1`
- [ ] `python tests\run_py65.py` -- all ok
- [x] `powershell -NoProfile -File tools\check-pool-budget.ps1` -- `prolog` within 115

**Done when** the margin is spent on the limits, S15's page and S16's 2 kept.

### S15 -- speed

**Build.** Measured, not guessed.
**Size.** ~0.2-0.4 KB (1-2 pages) for the clause index's keys (S6 already selects by first argument); the rest is rewrites, so the code does not grow.

**Budget.** <= 115 pool pages after this step: 1-2 of indexing; the rest is rewrites.


- [ ] a benchmark corpus (`tests/prolog/bench/`): `naive reverse` on 30, 100,
      300 elements; `queens(4)` and `queens(6)`; `fib(20)`; a descendant query
      on a 100-clause family database
- [ ] measure with `tools\measure-cycles.py` where it applies and with a
      frame-count based timer in the harness otherwise; record LIPS
- [ ] first-argument indexing in the clause index: S6 passes over a clause
      that cannot match and makes no choice point when none could; S15 makes the
      lookup itself cheaper (a key per clause node, so a call does not open every
      stored clause to read its head)
- [ ] the hot path in `deref`/`unify`/`allocCell`/the solver, tuned; cycle
      ceilings added to `tools\cycle-ceilings.json` for any routine that
      becomes a named hotspot
- [ ] a fail-driven loop (`between(1, N, X), assert(...), fail`) keeps about 75
      cells an iteration live where a counting recursion keeps none (measured at S13's
      decision): the prelude's `between/3` holds each step's work until the loop ends
- [ ] numbers recorded in `docs/prolog.md`

**Tests after S15.**

- [ ] `python tools\measure-cycles.py --max tools\cycle-ceilings.json` -- ok
- [ ] `python tests\py65\prolog_bench.py` -- the benchmark corpus gives the
      same answers as before the tuning (correctness), and prints the timings
- [ ] `python tests\run_py65.py` -- all ok

**Done when** the benchmark numbers are in the guide and every earlier test
still passes at the new speed.

### S16 -- documents, integration, ship

**Build.** What makes it part of the OS.
**Size.** No code: documents, the smoke golden, the gates.


- [x] `docs/prolog.md`: the guide for users (syntax and how standard it is, the
      built-ins, the example programs, the keyboard and the font, the limits, the
      32-bit wrap); in `$guides` in `tools\publish-binaries.ps1`, its links all
      inside it
- [ ] `docs/prolog.md`: the speed figures (S15)
- [x] `docs/architecture.md`, `docs/features.md`, `docs/quick-start.md`,
      `docs/lib-overlay.md`, `README.md` and the binaries README and quick start: the
      new task, its footprint, its limits; the screenshot (`tools/shots.py prolog`)
- [ ] `docs/writing-relocatable-tasks.md`: `prolog` in any example list it
      belongs in; `docs/memory-map.md` and `docs/limitations.md`: the new task, its
      footprint, its limits
- [x] `docs/development.md`: the guide in the published list
- [ ] `docs/development.md`: the Prolog tests among the gates
- [ ] `tests/vice/smoke.py`: a short `run prolog` step, golden regenerated
- [ ] `tests/vice/prolog-paths.py`: the full session, kept
- [x] `tools/check-pool-budget.ps1`: the task's real row
- [x] every gate of 5.4 green, plus `verify-jumptable-docs`,
      `verify-inventory-docs`, `check-zp-map`, `check-zp-indirect`,
      `check-fs-offsets`, `check-header-offsets`, `check-lib-ids`,
      `gen-task-asm -Check`
- [ ] the branch merged; release notes drafted (a preview release)

**Tests after S16.**

- [ ] the whole gate list of 5.4
- [ ] `python tests\run_py65.py` -- all ok
- [ ] `python tests\vice\smoke.py` -- golden matches
- [ ] VICE: the `prolog-paths.py` session on the built image
- [ ] CI: both workflows green on the merge commit

**Done when** the plan retires to `Documents/GordonOSPlans/`.

## 7. Risks and watch-outs

- **Heap per call.** Renaming copies the whole clause on every call, so a
  deterministic computation runs the collector every few hundred calls (S10's
  `count/1` collects about every 300 calls, ~0.4 s each). S15 may copy only the head
  first and the body after it matches.
- **Speed.** 1 MHz; expect 200-600 LIPS hand-written. The corpus keeps small
  programs only; the guide states the realistic ceiling (a few hundred LIPS,
  not thousands). S15 is where it is improved with evidence.
- **Fragmentation and the heap.** The bump + bitmap design tolerates holes,
  but a program that alternates many cuts and large terms can still exhaust a
  4,608-cell heap. The GC's counters make it visible, and S13 is the escape
  hatch.
- **The atom table** is the quiet limit: 256 atoms (512 bytes of offsets). A
  long session adds an atom for every name it reads. The limit is a clean
  error, and the constant is a single number if a later budget allows more.
- **Numbers that grow a representation.** Every arithmetic result and every
  parsed number goes through the canonicalisation step; forgetting it in one
  builtin makes `X = 5` fail to unify with `2+3`. The round-trip and canonical
  tests are there for this.
- **The space ceiling.** The pool is 115 pages and `prolog` holds 99 of them
  after S9: code 44 (the 8-page window among it), `string.lib` 5, `overlay.lib` 5,
  `kMalloc` 45 (43 + 2, of the 64-page per-slot cap). The remaining steps need ~16
  pages, `fswrite.lib`'s 8 among them; the collector is a piece (G) so that they fit.
  If a step is over, its cold half goes into a piece and then the heap (3,072 cells)
  comes down. Every step is measured against the margin that leaves; the kernel is
  never touched.
- **The trail.** 256 entries hold only because S6 trails conditionally (4.6);
  an unconditional trail would run out on the first long deterministic
  recursion.
- **Pool pressure.** `prolog` joins `basic` and `musedit` as a task that
  cannot share the pool with the other big ones. `KF_NOT_EVICTABLE` keeps a
  session from being thrown away silently; a load that cannot fit fails with
  the loader's message.
- **The 256-byte CPU stack** is never used for interpreter state: any routine
  that is not a leaf must be flat or use the environment/choice stacks. The one
  recursive routine is the parser, and every level of it checks the stack
  pointer against `PL_STACK_FLOOR` before it goes deeper (S4); any other
  recursion is a bug in this task.
- **Screen ownership.** The task takes the display; its exit restores the font
  and then calls `SYS_EXIT`, which hands the display to the next live task and
  frees the surface (`kFreeScreen` is never called). An F-key switch away and
  back must find the prompt usable.
- **`_`, `\`, `{`, `}` and `@` touch the OS in two places.** Five keyboard shift values
  change for every task (SHIFT+`*` no longer types `*`, SHIFT+up-arrow no longer types
  the up arrow), and a fourth font (`prolog.fnt`) ships in the image. While
  the interpreter runs, the machine's font is `prolog.fnt` -- identical to
  `gordon.fnt` except at `$60`, `$6A`, `$74`, `$A0` and `$DE` -- and it puts back what it found on
  exit; a killed task leaves `prolog.fnt` installed, and `setfont gordon`
  restores it. `type`/`edit` need `setfont prolog` to show the five characters.
  S3a checks that no screen depends on the codes, and section 4.11 lists
  the duplicate pairs to fall back on if the smoke golden moves.
- **Rule 20** for every VICE run: ask before launching, drive it through the
  binary monitor, never hide it.

## 8. Done

- [ ] `run prolog` in the shipped image answers the corpus, with GC, save/load,
      and the database file
- [x] `_` and `\` type and print in the standard spelling (`_`, `_Name`, `\+`,
      `\=`, `\==`, `=\=`), `prolog.fnt` ships, and `gordon.fnt` is byte-identical
      to the C64 hybrid it was
- [ ] `docs/prolog.md` ships; the gates and the smoke golden are green
- [x] the kernel's free bytes are still 312 and `TASK_ABI` is still 9
- [ ] the plan is retired to `Documents/GordonOSPlans/prolog-plan.md`
