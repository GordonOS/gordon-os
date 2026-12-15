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
| Garbage collection | **yes**, mark-and-sweep, planned from the first cell (S10) |
| Overlays | **yes** -- `overlay.lib` is available and is used wherever the interpreter's code needs it (section 4.8, funded at S5a) |
| Characters the C64 lacks | two keys (SHIFT+`-`, SHIFT+`=` in `keyTableShift`) and a fourth font, `prolog.fnt` -- `gordon.fnt` plus the two glyphs, installed by the interpreter while it runs and restored on exit (S3a, section 4.11); `gordon.fnt` is **not** modified; `not/1` is accepted as the `\+` alias |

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
| `=` `\=` `==` `\==` `is` `<` `>` `=<` `>=` `=:=` `=\=` | xfx | 700 |
| `+` `-` | yfx | 500 |
| `*` `/` `//` `mod` | yfx | 400 |
| `-` | fy | 200 |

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

Pre-interned at start (lowest ids): the operator names, `[]` `.` and the atoms
the built-ins need (`true` `fail` `!` `is` `mod` and so on).

Limits: `MAX_ATOMS` (section 4.3) with a clean "atom table full" error.

### 4.3 The memory map

The interpreter's memory is **two `kMalloc` blocks**: the heap block below, and a
small database block for the predicate table. The task heap holds up to
eight blocks within a 64-page per-slot cap, and the two blocks together must fit
it: 59 + 3 = 62 pages. Every region size is a constant at the top of
`prolog-data.inc`, with `.assert`s that they hold every region and that the
blocks fit the 64-page value of `kMalloc`.

| Region | Size | Use |
|---|---|---|
| atom offsets | 512 B | 256 atoms x 2 B (an id that overflows fails cleanly) |
| atom names | 1,536 B | the name pool |
| heap | 9,216 B | 4,608 cells: query terms, clause terms, `findall` lists |
| heap bitmap | 576 B | 1 bit per heap cell: **live** after a GC, the allocator's map of holes |
| trail | 1,024 B | 512 bound-cell addresses |
| environment stack | 1,024 B | continuations (goal cells, parents) |
| choice-point stack | 1,024 B | trail mark, heap mark, generation, saved clause position, next clause |
| **total** | **14,912 B** | 59 pages of `kMalloc` (15,104 B, 192 B spare) |

**The scratch is in the task's zero page window and its image.** The block's
address is a running variable, so a slot inside it can only be reached by
computing a pointer for every access; and a label in the image is relocated with
the code, so it is an ordinary absolute address but three bytes (`lda abs`)
instead of two (`lda zp`). So the window -- `$02-$EF`, 238 bytes, declared in the
header and DMA'd to and from the slot's REU shadow on every context switch -- takes
the block bases, the `(zp),y` pointers and every scalar scratch slot that fits
(231 of its 238 bytes), and `plScratch` in the image keeps the arrays that are too
big for it: the reader's frame stack, the writer's work stack, the unify work list,
the variable table, the argument stack, the copy work list and its variable map,
the `,`-chain stack and the writer's variable cells (1,156 B).

**The database block** is 3 pages (768 B): 32 bucket heads of 2 bytes, then
predicate records of 8 bytes (88 of them). A record's offset is from the block's
base; `$FFFF` ends a bucket chain, and a record whose key is `$FF` is free.

**The task's other per-task spaces** are the 4 KB per-slot REU workspace
(`REU_WS_BASE + slot x $1000`, zeroed at spawn, kernel-unmanaged) and the
instance buffer (`dataPtr`, 128 B now, up to 255). The workspace is where cold
data goes when it stops paying for a pool page (4.8, S5a). The instance buffer
is not pool memory: it is carved from the kernel's 704 B per-instance data
heap, shared by every live instance (`musedit` already takes 255 of it), so it
holds the line buffer and a few bytes of session state and is never used as
space funding.

Sizes are the starting point; S10 (GC) and S15 (speed) tune them, and the
asserts keep them honest. The *layout order* is fixed from S2.

### 4.4 The heap, and what the collector must do

Two mechanisms, because they solve different problems:

1. **Backtracking rewinds the heap.** Every choice point stores `heapTop` (the
   bump pointer) and the trail top. On backtracking the trail is undone and
   `heapTop` is reset -- that is the normal path and it costs nothing.
2. **The GC reclaims what backtracking cannot.** A cut discards choice points
   but their terms stay on the heap; `findall` copies results out and abandons
   the work; a query that fails leaves its work behind. Those are holes below
   `heapTop`, and only a collector reclaims them.

So the heap is a bump allocator (`heapTop` up to `heapEnd`) plus a **live
bitmap** that an allocation can fall back on when the bump reaches the end:

- `allocCell`: take a cell from the free bitmap if one is left from the last
  GC, otherwise bump `heapTop`. When neither works, run the GC and retry once;
  if it still fails, the allocation fails with "out of memory".
- **GC (mark and sweep):**
  1. clear the bitmap;
  2. mark from the roots (4.5) -- an explicit 64-cell mark stack in scratch; if
     it overflows, set a flag and make another pass over the marked cells until
     a pass marks nothing new (bounded memory, no recursion);
  3. sweep: the unmarked cells below `heapTop` become the allocator's holes;
     the marked ones are live;
  4. bump `gcGen` (one byte, wrapping -- a choice point stores the value it was
     made under).
- **Backtracking after a GC.** If a choice point's stored `gcGen` differs from
  the current one, its `heapMark` may name recycled cells, so the heap top is
  **not** reset -- the trail is still undone (trail entries are roots), and the
  GC owns those cells from then on. This is the whole cost of having a
  collector, and it is one `lda`/`cmp`/`bne` on the backtrack path.
- **Where GC runs.** Only inside `allocCell`, where every term the solver still
  needs is reachable from a root (4.5). Routines that build a term and hold it
  across another allocation park it in a root slot (the parser's `parseRoot`,
  the printer's `printTerm`, `copy_term`'s temporary, `findall`'s accumulator).
  This is the one discipline the whole interpreter obeys: **a term held across
  an allocation is in a root**. `garbage_collect/0` and `gc_stats/3` (cells
  marked, cells freed, generation) exist for the tests.
- **Clauses are heap terms too.** `assert` builds the clause on the heap and
  links its record into the predicate's clause list; `retract` unlinks it, so
  the GC reclaims it. That leaves one allocator and one out-of-memory
  condition instead of a second allocator for the database. Clause lists are
  part of the root set.

The alternative -- a compacting collector -- would keep a pure bump heap with
no bitmap, at the price of a fix-up pass over every pointer. It is the later
optimisation if fragmentation ever shows; it is not the first design.

### 4.5 The root set

The GC marks from exactly these, and from nothing else:

1. the solver's current goal and its saved term cells (the "registers");
2. every environment on the environment stack, top to bottom;
3. every choice point on the choice stack: saved goals, the clause list cursor,
   its environment and its heap mark;
4. the trail: each entry names a bound cell, which is a root;
5. the predicate table: every clause list, head and body;
6. the parked single terms: `parseRoot`, `printTerm`, `copyTemp`,
   `findallAcc`;
7. the answer term being printed when a query succeeds.

### 4.6 The stacks

- **Trail**: 2 bytes per entry (a heap cell index). Undo writes `REF self` back
  into the cell.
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
| `libMask` | `LIB_STRING` (S0), `LIB_OVERLAY` (S5a), `LIB_FSWRITE` (S12); all lazy. `LIB_FSREAD` only if S12's read path needs it |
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

**Overlays are available and will be used.** The code of a complete
interpreter (8-11 KB, the size of `basic`) does not sit beside a 16 KB heap in
115 pages all at once, and the overlay facility exists exactly to solve that:

- the interpreter's **cold code** lives in `prolog.ovl` (and `prolog.ov1` if
  it grows past one file): the parser and operator table, the writer and
  number printer, the file load/save code, the listing, the error text --
  everything whose cost is per query, not per inference;
- the **resident code** is the engine: `deref`, `allocCell`, `unify`, the
  trail, the solver, the choice points, the clause index, the GC, the
  arithmetic core;
- the window is sized to the largest overlay (up to 4 KB), the library costs
  5 pool pages, and the task is a relocatable `.tsk` -- the eligibility the
  facility's gate checks (`check-task-headers.py`: not re-entrant, not a
  library, no thread children). The saving of a split is (cold code) minus
  (the largest overlay) minus those 5 pages, so the pieces have to be of
  similar size and an overlay may call resident code only (rule 1 of the
  facility): a cold routine whose callee is cold stays resident with it;
- **the split is funded before the solver, at S5a.** S0 sizes the task to fit
  resident; at the end of S5 the task holds 112 of 115 pages and the steps
  still to come need 40-50, so S5a splits the cold code that exists (the
  reader and the operator table, the writer, the database, the selftest) and
  trims the block regions. After that a step splits its own cold half when
  that pays for its window (the rule stands: the cold code goes into an
  overlay when the budget says so, at the step that needs it).

The overlay manager (`overlay.lib`) is lazy: a task that never calls it pays
nothing, and a cold routine is reached through an overlay entry whose cost is
a window check -- never inside unification.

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
  requires).
- **Format**: text, in the house convention **CR + NUL** per line (`$0D $00`),
  each line the `writeq` of one clause plus a full stop. `type family.pl`
  prints it, `edit family.pl` edits it, and `load(family)` reads back what the
  interpreter wrote.
- **Save** (`save(name)`): pass 1 counts the characters the writer would emit;
  `kReuCreate(name.pl, count)`; pass 2 streams `kReuWriteAt` in 256 B chunks.
  A save never destroys the old file: it writes a temporary name, deletes the
  old one, renames the temporary into place (the editor's model, `docs/edit.md`
  -> *Files, and what a save does about failure*). A read-only file refuses
  the delete and the save reports it.
- **Load** (`load(name)` / `consult(name)`): `kReuOpen`, then `kReuReadAt` in
  256 B windows into a streaming reader that parses one clause at a time and
  asserts it; a syntax error stops the load with the line number and leaves
  the clauses loaded so far in the database.
- **`listing`**: prints the database back in source form, the same text `save`
  writes.
- **The REU database file** (S13): the live database for the case the RAM heap
  cannot hold -- a fixed 64 KB file (`prolog.db`), records of compiled clauses
  with a RAM directory (`functor/arity -> offset`) and one clause cached in RAM
  at a time. Text files remain the exchange format; the database file is the
  interpreter's own working store. It is the last storage step because the
  interpreter has to work before it needs more room than RAM gives it.

### 4.11 The two characters the C64 does not have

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
key. The other shift slots that do nothing today are SHIFT+`0`, SHIFT+`^`,
SHIFT+`*`, SHIFT+ the POUND key and SHIFT+ the left-arrow key; SHIFT+`@` and
SHIFT+`C=` give `$00`, which is what an empty key queue reads as, so they are no
use. Unshifted `-`, `=` and `+` keep their own codes.

**The glyphs, in `prolog.fnt`.** `tools/seed-font.ps1` writes a fourth charset,
`charsets/prolog.fnt`: a byte copy of `gordon.fnt` with two glyphs drawn in --
`_` at screen code `$60` (blank today, byte-identical to space `$20`) and `\` at
`$A0` (today a duplicate of the solid block at `$E0`). `tools/build-reu.ps1`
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
  `gordon.fnt` glyph for glyph except at the two codes; `setfont gordon` (or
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
it differs from `gordon.fnt` only at those two codes -- so the only visible
effect elsewhere is a task printing `$60` or `$A0` during that time. And
`type`/`edit` show `gordon.fnt`'s glyphs at the two codes unless the user has
run `setfont prolog`; the guide (S16) says so.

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
  `gordon.fnt` only at `$60` and `$A0`. `setfont gordon` puts the OS font back,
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
A test is then a script of typed lines plus the expected output.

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
- [x] `plAllocCells` (bump, and the live bitmap's bits set for the run),
      `plMkNum` (canonical INT / three-cell LONG), `plMkAtom`, `plMkStr`,
      `plMkRef`, `plHdrWord`/`plHdrArity`, `plDeref`
- [x] a hidden self-test entry: the console word `selftest.` prints the checks
      as hex lines (`atoms`, `ids`, `long`, `chain`, `unbound`, `oom`), so the
      py65 tests drive the routines through the built binary rather than
      through labels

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
      `+ - * / < > = : \` (`\` is `$A0`); the bar is `$5D`
- [x] parser with the fixed operator table (2.1): precedence climbing over a
      48-frame stack in the scratch (`PL_S_SFRAME`, 4 bytes a frame: the
      level's max, the operator's atom, the left operand), lists built from
      the right out of an argument stack, compound terms, the `.` terminator,
      a line counter for errors. The `,` chain is **iterative** (`plPeComma`):
      a conjunction of any length costs no depth and comes out left-leaning
      (`a, b, c` is `,(,(a, b), c)`)
- [x] the writer: `writeq` with the operator table's own precedence and the
      parens it needs, atoms quoted only when the reader could not read them
      bare (a bare name is a lowercase letter followed by lowercase letters,
      digits or `_`; an operator's name as a functor is always quoted), 32-bit
      decimal (INT sign-extended, LONG read from its two word cells), lists
      `[a, b | T]`, unbound variables named `_A` .. `_H` by first appearance,
      an iterative walk over a 64-item work stack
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
- [x] `assert` (build the clause term on the heap, link it at the end),
      `asserta` (front), `retract` (unlink), `retractall`, `clause/2`
- [x] `abolish` if it is cheap
- [x] a clause is a term: `(:- Head Body)` or just `Head`

**Tests after S5.**

- [x] `python tests\py65\prolog_db.py`: assert and find; the order of
      `asserta`/`assertz`; `retract` by head (and by head+body); `retractall`;
      `clause/2` unifies head and body; a retracted clause's cells are garbage
      (checked in S10's GC tests); the predicate table is in the root set
- [x] `python tests\run_py65.py` -- all ok

**Done when** clauses can be added, listed, matched and removed.

### S5a -- fund the space

**Build.** The room the rest of the plan needs, taken before the solver adds to it.

At the end of S5 the task holds **112 of the 115 pages**: code 45 (11,459 B),
`string.lib` 5 (lazy, live), `kMalloc` 62 (the 59-page heap block and the
3-page database block) -- margin 3, and 2 pages of the 64-page per-slot cap
left. The steps still to come are estimated at **10-13 KB of code, 41-52 pages,
plus 11-13 pages of data and libraries**; each step carries its own figure:
S6 8-10, S7 10-12, S8 4-6, S9 3 (+ 1-2 prelude), S10 4-6, S11 2, S12 3-4
(+ `fsread.lib` 2 and `fswrite.lib` 8), S13 4 (+ 1 cache page), S14 2,
S15 1-2.

**Budget.** <= 82 pool pages after this step (today's 112 less 30 of
funding); the table below carries the ceiling of every step after it.

**What the window costs, and why the split has to be shaped for it.** An
overlay's window is a piece of the *task's image*, sized to the largest overlay
(4.8), and `overlay.lib` is 5 pages. So a single overlay saves nothing: the
cold code it holds is simply replaced by a window its own size, plus the 5
pages. The saving is (cold code) - (largest overlay) - 5 pages, which means
**the overlays must be of similar size** and the pieces must be chosen where
the call graph crosses resident code -- an overlay may call resident code only
(4.8's rule 1: never an overlay from inside an overlay).

| Cold code today | Bytes | Fits a piece how |
|---|---:|---|
| reader: the lexer and the operator table | ~1,250 | resident: the parser calls it per token |
| reader: the parser | ~1,350 | overlay 0 |
| writer (writeq, the number printer) | 1,472 | overlay 1 |
| database: assert/retract/clause/abolish | ~1,200 | overlay 2 |
| database: `plCopyValue` (the renamer) | ~700 | resident: the solver renames per clause (S6) |
| selftest: cells + unify + database phases | 2,000 + 350 strings | retired, or three overlays of their own |

Four pieces of ~1,350 B behind a 1,350-byte window: the 5,300 B (21 pages)
become a 6-page window plus 5 pages of library -- **12 pages saved**. The
selftest is the other large item (9 pages with its strings): it is test-only
code that ships in the task, and once S6 and S7 make the checks reachable from
the console path it retires with its strings; until then its phases are
overlays like any other, calling resident code only.

**The other per-task spaces, and what each can hold.** The zero page window is
not the task's only per-task memory; three more exist and two of them are
untouched by `prolog` today:

| Space | Size | State | What it can hold |
|---|---|---|---|
| per-slot REU workspace (`REU_WS_BASE + slot x $1000`, slot from `SYS_GETTID`, already in `plzSlot`; zeroed at spawn by `clearSlotWorkspace`; the kernel never manages it) | 4 KB | **unused** | cold data -- the atom name pool is 1,536 B (6 block pages) and is read only when a name is interned or printed, behind a 256 B staging page (net 5 pages); or a backing store for a cold-code window, since the resident `kReuFindFile`/`kReuLoad`/`kReuDmaRange` load a whole file into the workspace at start without `overlay.lib`'s 5 pages (4 KB holds the parser 1.35 KB and the writer 1.47 KB together -- the cold set has to be chosen to fit, or the rest stays behind `overlay.lib`); `grpaint` is the precedent |
| instance buffer (`dataPtr`, `data_size` is a byte: up to 255 B) | 128 B used: the line buffer, and nothing else | in use | **funds no pool pages** -- it is not pool, it is the kernel's per-instance data heap, **704 B shared by every live instance** (`musedit` 255, `shell` 174, `grpaint` 172, `granim` 111 ...). It holds only session state that is per-instance by nature: the line buffer (already there), S9's console state and S12's file record if they stay a few dozen bytes. It is never counted toward the 40-50 pages |
| `kMalloc` per-slot cap | 64 pages | 62 used | 2 pages |
| CPU stack page / sprite block | 256 B / 128 B | unused | no: 4.6 forbids interpreter state on the stack page, and the sprite block is sprites |

**The trims** are the third part of the funding, and they are sizes in
`prolog-data.inc`, not code: trail, environment and choice-point stacks
1,024 B -> 512 B each (6 pages), the atom name pool 1,536 B -> 1,024 B
(2 pages) or into the workspace (6 pages), the database block 3 pages -> 2
(60 records, 1 page).

**Consolidation: bake it in, because every page counts.** Measured over the
11,459 B the task carries at the end of S5 (177 sixteen-bit copies = 1,416 B,
12% of the task; 4,412 instruction lines):

| Repeated code | Sites | Today | Sharing gets | Saves |
|---|---:|---:|---:|---:|
| the selftest block (`plSelfTest` .. `plStParse`, 2,006 B) and its strings | 1 | 2,300 B | retired, or in an overlay | 9 pages (counted below) |
| the three work-list stacks: `plUnifyPush/Pop`, `plWPush/Pop`, `plCopyPush/Pop` -- the same 50 B push and 50 B pop three times | 6 | ~300 B | one parameterised push/pop and a 4-byte header a stack | ~170 B |
| `lda A / sta plzV / ... / lda B / sta plzW / jsr plUnify` pair setup | 9 | 180 B | `plUnify2`: the two slots named as data after the `jsr` (7 B a call, ~40 B the routine) | ~80 B |
| `lda #<x / sta kPtr / lda #>x / sta kPtr+1` (and `plzPtr`, `plzIdx`) outside the macros | 16 | 192 B | `lda #<x / ldx #>x / jsr plSetKPtr` (7 B) | ~70 B |
| the `PLTEXT` / `PLSPARSE` / `PLINTERN` macro sites | 61 | ~730 B of expansion | a string-pointer table and an index (5 B a call) | ~350 B, all in the selftest, so it goes with it |
| **the 16-bit copies outside the selftest**: 61 in `prolog-db.inc` (488 B, mostly the shuffles through `PL_S_DBB2`/`CPYVAL`/`DBMARK`), 43 in `prolog.inc` (344 B), 21 in the reader (168 B), 10 in the writer (80 B) | 135 | 1,080 B | no macro and no `jsr` can beat 8 B a copy, so these go only by not copying: keep the value in `plzV`/`plzW` across a call, or name the slot (the helpers above) | **~300 B**, and the rule that stops it growing |

The consolidation is **work in this step**, with targets:

- [ ] one shared work-list push/pop for the three stacks (unify, writer, copy):
      a 4-byte header a stack, one push and one pop -- **~170 B**
- [ ] `plUnify2` (the pair named as data after the `jsr`) and
      `plSetKPtr`/`plSetPtr`/`plSetIdx` (an immediate pair through A and X):
      every site they shrink, in the database and the selftest first -- **~150 B**
- [ ] the copy pass on `prolog-db.inc` (61 copies, 488 B): the value stays in
      `plzV`/`plzW` across a call where it can, `PL_S_DBB2`/`CPYVAL`/`DBMARK`
      only where it cannot, the rest through the helpers -- **target -200 B**
- [ ] the copy pass on the reader, the writer and the resident engine (74
      copies, 592 B) -- **target -100 B**
- [ ] the rule for every later step: a new routine uses `plUnify2` and the
      shared push/pop and never a fresh copy of either, so the saving compounds
      (the solver unifies on every inference) -- **no regression**

The selftest's own 42 copies go with the selftest. Counted together the
consolidation is **~2.5 pages**, and it is taken before S6 adds code that would
otherwise repeat the same patterns again.

Counting it: 12 (the split, without `overlay.lib` if the workspace backs the
window, +5) + 9 (the selftest) + 9 (the trims) + 5 (the atom name pool in the
workspace) + 2.5 (the consolidation) = **30-40 pages** with the 3 free pages,
against the 44-65 the rest of the plan needs (41-52 of code plus the S12
libraries, the S9 prelude if it ships in the image, and the S13 cache). The gap
is closed by the heap -- 4,608 cells is 36 pages and 3,072 frees 12 -- and by
the two soft items: the prelude becomes a `prolog.pl` file (S12's read path),
and S13 is a decide-first step. This step measures the margin and rewrites
this paragraph with the measured numbers before S6 starts.

**The budget, step by step.** The ceilings below are the pool row
(`check-pool-budget.ps1`) after each step -- the pool is 115 pages. They are
computed from the estimates each step carries and from the funding counted
above; **a step holds its ceiling**, and if it cannot, its cold half goes into
the window or the next heap trim is taken -- the ceiling does not move.

| After | Ceiling | What buys it |
|---|---:|---|
| S5 (today) | 112 (margin 3) | -- |
| S5a | **82** | 30 pages of funding: the split, the selftest, the trims, the workspace, the consolidation |
| S6 | 92 | +8-10 of solver |
| S7 | 92 | +10-12 of built-ins, and the heap 4,608 -> 3,072 cells (-12) |
| S8 | 98 | +4-6 of arithmetic |
| S9 | 103 | +3 of console, +1-2 of prelude (the prelude becomes a `prolog.pl` file if the row is over) |
| S10 | 109 | +4-6 of collector |
| S11 | 111 | +2 of limits |
| S12 | 115 | +3-4 of files and `fswrite.lib`'s 8 pages: `fsread.lib` is avoided (the resident `kReuFindFile`/`kReuLoad`/`kReuDmaRange` read the file) and the heap goes 3,072 -> 2,560 (-8) if the row is over |
| S13 | 115, only if the margin is >= 6 | it is the decide-first step; not building it is the default |
| S14 | 115 | +2 of DCG, in the reader (an overlay piece) |
| S15 | 115 | +1-2 of indexing |

If a later measurement breaks this table (the 41-52 page estimate for the code
turns out low), the rule is the one of 4.8: the cold half of the step that
breaks it goes into the window, then the heap comes down, and the table is
rewritten with the measured numbers in the same commit.

- [ ] the split of the table above: the cold bodies behind `OvEntry` stubs,
      each piece calling resident code only, and the pieces of similar size
- [ ] `overlays` in `tools/tasks.json` (`size` = the largest overlay,
      `manager`, `files`), the `OvManager` call, `init` at start,
      `libMask` gains `LIB_OVERLAY`; the files build as `prolog.ovl`
- [ ] the writable state an overlay touches stays resident: the ZP window,
      `plScratch` and the two `kMalloc` blocks hold every variable; an
      overlay carries only its code and its constants (4.8's rule 2)
- [ ] the trims: trail, environment and choice stacks 1,024 -> 512 B each,
      the atom name pool out of the block (into the 4 KB workspace behind a
      256 B staging page, or 1,536 -> 1,024 B), the database block 3 -> 2 pages
- [ ] the consolidation above, to its byte targets: the shared stack push/pop,
      `plUnify2`, the immediate-pointer helpers, the copy passes on the database
      and on the reader/writer/engine; measured with `build-tasks.ps1` before
      and after, and the six numbers written into this section when it lands
- [ ] decide which per-task space carries what, and record it: the 4 KB
      workspace for the atom names and, if the cold set fits 4 KB, for the
      window's backing store (no `overlay.lib`, the resident `kReuLoad` into
      the workspace, the pieces relocated in the task). The instance buffer is
      not part of the funding: it stays the line buffer plus, at S9 and S12,
      a few dozen bytes of session state, and it never grows to buy a page
- [ ] the selftest: its phases as overlays, or retired (with its strings) when
      the checks are driven through the console path instead
- [ ] the heap: 4,608 cells unless the margin after the above is under the S6
      and S7 estimates; if it is, the cell count comes down and the number is
      written into 4.3
- [ ] the sizes the step changes are updated where they are written down: the
      tables in 4.3 and 4.7 and the constants in `prolog-data.inc`

**Tests after S5a.**

- [ ] `powershell -NoProfile -File tools\build-tasks.ps1` -- `0 FAILED`; the
      overlay files are built and land in `tasks-out\`
- [ ] `powershell -NoProfile -File tools\check-pool-budget.ps1` -- the
      `prolog` row shows the resident code, the window, `overlay.lib`, the
      string library and `kMalloc`; **margin >= 20 pages**, and what S6 and S7
      are estimated to need fits in what is left
- [ ] `python tools\check-task-headers.py` -- ok (an overlay set is legal for
      this task: relocatable, not re-entrant)
- [ ] `python tools\check-lib-declares.py` -- `LIB_OVERLAY` is declared where
      the calls are made
- [ ] `python tests\run_py65.py` -- all ok, every prolog test through the
      overlay path
- [ ] `powershell -NoProfile -File tools\verify-map.ps1` -- the kernel is
      untouched (`free total 312`, `pocket count 34`)

**Done when** the resident code, the window, the libraries and the two blocks
fit 115 pages with at least 20 pages of margin, the overlay path is what every
prolog test runs through, and the S6/S7 estimates fit the margin that is left.

### S6 -- the solver

**Build.** Resolution.
**Size.** ~2.0-2.5 KB of code (8-10 pages): the goal loop, the clause try, backtracking, cut and the four control constructs. The environment and choice-point stacks are regions the block already has (512 B each after S5a), so no new `kMalloc` page; the two stacks become GC roots in S10.

**Budget.** <= 92 pool pages after this step: 8-10 of solver on top of S5a's 82.


- [ ] the environment stack and the choice-point stack (4.6)
- [ ] a clause is tried by renaming its variables to fresh `REF` cells,
      unifying the head with the goal, then pushing the body as the new goal
      and the rest of the conjunction as the continuation
- [ ] backtracking: the next clause of the same predicate, then the parent
      choice point, undoing the trail and (when `gcGen` matches) the heap top
- [ ] cut: `!` cuts the choice points of the current clause's head; failure
      propagates correctly through a cut
- [ ] conjunction (`/2`), disjunction (`;/2`), `->/2`, and `call/1`

**Tests after S6.**

- [ ] `python tests\py65\prolog_solve.py`: `append/3` both directions and
      backwards; `member/2` enumerates all solutions; a query with no solution
      fails; a cut inside a clause prunes the alternatives and does not prune
      the caller; `!` in a clause that then fails; `(a ; b)` order; nested
      `call/1`
- [ ] `python tests\py65\prolog_corpus.py`: the `lists` and `family` programs
      now answer, checked against their `.expected`
- [ ] `python tests\run_py65.py` -- all ok

**Done when** the corpus's pure logic programs give the reference answers.

### S7 -- the built-ins that are not arithmetic

**Build.** The vocabulary a program needs.
**Size.** ~2.5-3.0 KB (10-12 pages), the largest step: the control predicates, the type tests, `functor/arg/=../copy_term`, `findall`, `bagof`/`setof` (0.8-1.0 KB on their own: group keys, the existential quantifier, sorting), the list and write helpers, and the built-in dispatch table (~150 B of data). No block growth: `findall`'s lists are heap cells.

**Budget.** <= 92 pool pages after this step: 10-12 of built-ins, and the heap comes down 4,608 -> 3,072 cells (-12) in the same step; the row is measured before and after the trim.


- [ ] control: `true fail once \+` (`\+` runs the goal, succeeds when it has
      no solution, and leaves the trail as it was)
- [ ] type and term: `var nonvar atom integer number atomic compound is_list`,
      `=/2` and `\=/2`, `==/2`, `\==/2`
- [ ] term construction: `functor/3` (both directions), `arg/3`, `=../2`
      (both directions), `copy_term/2` (with `copyTemp` a root)
- [ ] `findall/3`: run the goal, copy each solution, and return the list; its
      accumulator is a root
- [ ] `bagof/3` and `setof/3`: the free variables of the goal are the group key
      (`X^Goal` existentially quantifies), one solution per key, and no solution
      at all when the goal has none; `setof` is `bagof` with each group sorted
      and deduplicated
- [ ] `write writeq nl tab`, `between/3`, `length/2`, `sort/2`, `msort/2`,
      `succ/2`
- [ ] `assert/1` etc. reachable from a query (S5 wired them)

**Tests after S7.**

- [ ] `python tests\py65\prolog_builtins.py`: one check per built-in, both
      directions where it has two; `findall` over a backtracking goal; `\+`
      does not leak bindings; `copy_term` gives independent variables; `bagof`
      answers once per binding of its free variable and `X^Y^Goal` groups
      everything into one bag; `setof` sorts and removes duplicates; both fail
      on a goal with no solution
- [ ] `python tests\py65\prolog_corpus.py` -- all cases
- [ ] `python tests\run_py65.py` -- all ok

**Done when** the corpus programs that use these built-ins pass.

### S8 -- arithmetic

**Build.** 32-bit integer arithmetic with canonical numbers.
**Size.** ~1.0-1.5 KB (4-6 pages): the expression evaluator over a small stack, 32-bit `+ - * / // mod abs sign`, canonicalisation into `INT`, the comparisons, the division-by-zero error. `plMkNum` and the 32-bit decimal printer already exist.

**Budget.** <= 98 pool pages after this step: 4-6 of arithmetic.


- [ ] `is/2`: evaluate `+ - * / // mod abs sign`, unary minus; a `LONG` result
      that fits 13 bits becomes `INT`
- [ ] comparisons `=:= =\= < > =< >=` across `INT` and `LONG`
- [ ] division: `//` truncates toward zero, `mod` follows the divisor's sign
      (the ISO rule), division by zero is an error reported to the prompt
- [ ] overflow wraps at 32 bits (documented in the guide)
- [ ] `write` prints a 32-bit value in decimal

**Tests after S8.**

- [ ] `python tests\py65\prolog_arith.py`: `2+3`, `-7`, `6*7`, `10/4` variants
      (`5 // 2`, `-5 // 2`, `mod` of negatives), `100000*100000` wraps as
      documented, `2147483647+1` wraps, `X is 2+3, X = 5` holds because the
      result is canonical; a division by zero errors and the prompt returns
- [ ] `python tests\py65\prolog_corpus.py`: `arith` (factorial, gcd, fib,
      between) matches its `.expected`
- [ ] `python tests\run_py65.py` -- all ok

**Done when** the arithmetic corpus agrees with the reference answers.

### S9 -- the console

**Build.** What the user touches.
**Size.** ~0.6-0.8 KB (3 pages) of console: the answer printer (variable table, `;`), the error lines, the `halt` path. The prelude is 1-2 pages of data if it ships in the image, or nothing if it is a `prolog.pl` file loaded through S12's read path. A few dozen bytes of session state go in the instance buffer.

**Budget.** <= 103 pool pages after this step: 3 of console; the prelude is 1-2 pages of image data and becomes a `prolog.pl` file if the row would pass the ceiling.


- [ ] the line read by `kReadString` (`kArg` not live across it; the reader
      loops on Y = 0 with a `SYS_YIELD`), continuation to the full stop across
      lines, `%` to end of line
- [ ] the answer format of 4.9: bindings on one line, `;` for more, `false.`,
      `true.`, `assert`/`assertz` taking a clause
- [ ] error reporting with the line number, and the prompt returning
- [ ] the prelude: `append/3`, `member/2`, `last/2`, `reverse/2`, `nth/3`,
      `select/3`, `sum_list/2`, `max_list/2`, `maplist/2` (if cheap), asserted
      at start from an in-image term list or from a REU file `prolog.pl`
- [ ] DCG expansion (`-->`) in the reader if S14 has the room, otherwise a
      "later" item
- [ ] `halt/0` leaving the task cleanly through the exit path of section 4.12
      (the font restored, the display handed back, the screen freed)

**Tests after S9.**

- [ ] `python tests\py65\prolog_console.py`: a session that asserts clauses,
      asks a query with variables, answers `;` twice and then `.`; a query
      with no bindings; a syntax error and the prompt after it; a query that
      uses a prelude predicate
- [ ] `python tests\py65\prolog_corpus.py` -- all cases
- [ ] `python tests\run_py65.py` -- all ok
- [ ] VICE (with the user's yes): `tests/vice/prolog-paths.py` first session --
      `run prolog`, type the family-tree clauses, ask `ancestor(tom, X)`, see
      the bindings and the `;` prompt, `halt.`, back in the shell

**Done when** a user can type a program, query it, and leave -- in VICE, on the
real keyboard.

### S10 -- garbage collection

**Build.** The collector of 4.4 and the root set of 4.5.
**Size.** ~1.0-1.5 KB (4-6 pages): mark (the mark stack, 128-256 B, in the scratch or the workspace), the bitmap sweep, the `gcGen` tests on the backtrack path, `garbage_collect/0` and `gc_stats/3`. The bitmap region (576 B) already exists.

**Budget.** <= 109 pool pages after this step: 4-6 of collector.


- [ ] the live bitmap and the free-cell allocator path
- [ ] `gcGen` in every choice point, and the `gcGen` test on the backtrack path
- [ ] mark: the mark stack in scratch, the over-the-mark rerun when it fills,
      every root of 4.5
- [ ] sweep: unmarked cells below `heapTop` become free; the counters for
      `gc_stats/3`
- [ ] `garbage_collect/0` and `gc_stats/3` (cells marked, cells freed, the
      generation) -- built in for the tests, documented as debugging tools
- [ ] size the regions of 4.3 against the code's real usage; the asserts keep
      the sum at the block size
- [ ] the out-of-memory path: GC, retry once, then "out of memory" and the
      query fails -- the prompt and the database survive

**Tests after S10.**

- [ ] `python tests\py65\prolog_gc.py`:
  - build terms until the heap is full with a live term held in a variable ->
    GC keeps it (deref still reads it) and frees the rest (`gc_stats`);
  - a query that makes a deep choice-point tree, then cuts: the cells below the
    cut are freed by the next GC and the answer is still right;
  - `findall` over 500 solutions with the heap nearly full: it completes
    (the accumulator is a root);
  - after a GC, backtracking past a choice point made *before* it does not
    reset the heap top (`gcGen` differs) and still undoes the trail;
  - `garbage_collect/0` twice in a row frees nothing the second time;
  - the GC does not touch atoms or the predicate table;
  - a term held in each root slot (current goal, environment, choice point,
    trail, `parseRoot`, `printTerm`, `copyTemp`, `findallAcc`) survives a GC
- [ ] `python tests\py65\prolog_corpus.py` -- all cases, now with a loop case
      that would exhaust the heap without a GC
- [ ] `python tests\run_py65.py` -- all ok
- [ ] `powershell -NoProfile -File tools\build-tasks.ps1` -- `0 FAILED`, and
      the pool-budget row for `prolog` is what the plan expects

**Done when** a long-running query in a small heap completes and the GC's
counters are right.

### S11 -- limits and failure

**Build.** Every way to run out of room is a clean error.
**Size.** ~0.4 KB (2 pages): the full-stack and full-table checks with their messages, the malformed-clause rejection.

**Budget.** <= 111 pool pages after this step: 2 of checks.


- [ ] trail full, environment full, choice-point full: the query fails with the
      message and the machine is consistent afterwards
- [ ] command stack depth for `call/1` recursion, if it is a separate limit
- [ ] the atom table full: the reader reports it and the query fails
- [ ] a malformed database (a clause that is not a clause) is rejected by
      `assert/1` with a message

**Tests after S11.**

- [ ] `python tests\py65\prolog_limits.py`: drive each limit to its edge with a
      computed query (a recursive counter, a very deep conjunction, a term
      with thousands of variables), expect the message and then expect a
      normal query to succeed on the same state
- [ ] `python tests\run_py65.py` -- all ok

**Done when** no input can leave the interpreter in a state where the prompt
stops answering.

### S12 -- files: save, load, listing

**Build.** Storage on the REU filesystem.
**Size.** ~0.8-1.0 KB (3-4 pages) of code, plus the lazy libraries it holds while alive: `fsread.lib` 2 pages and `fswrite.lib` 8 pages = **10 pool pages** (if the resident `kReuFindFile`/`kReuLoad`/`kReuDmaRange` cover the whole-file read, only `fswrite.lib`'s 8 pages are spent). The file record and the unsaved flag are a dozen bytes of the instance buffer.

**Budget.** <= 115 pool pages after this step: 3-4 of code and `fswrite.lib`'s 8 pages; the read half uses the resident `kReuFindFile`/`kReuLoad`/`kReuDmaRange` so `fsread.lib` is not loaded, and the heap goes 3,072 -> 2,560 (-8) in this step if the row is over.


- [ ] `save/1`: two passes (count, then `kReuCreate` + streamed
      `kReuWriteAt` in 256 B chunks), through a temporary name and a rename
- [ ] `load/1` / `consult/1`: `kReuOpen` + `kReuReadAt` windows into the
      streaming reader, clause by clause
- [ ] `listing/0`, `listing/1`: the same text to the screen
- [ ] the file errors: duplicate, read-only, no space, directory full, name
      too long, missing file -- each reported, none destructive
- [ ] an "unsaved changes" flag: `save` and `load` clear it, `assert*`,
      `retract*` and a clause typed at the prompt set it, and the first `halt.`
      warns once (section 4.12)
- [ ] `KF_TAKES_ARGS`: `run prolog family` loads `family.pl` at start
- [ ] `libMask` gains `LIB_FSWRITE` (the write half: `kReuCreate`, `kReuWriteAt`); the read half uses the resident `kReuFindFile`/`kReuLoad`/`kReuDmaRange`, and `LIB_FSREAD` is added only if a streaming read turns out to need it and the budget has the 2 pages

**Tests after S12.**

- [ ] `python tests\py65\prolog_files.py` (the harness's in-memory files):
      save then load round-trips a database; saving again over the same name
      replaces it; a read-only name refuses; a missing file errors; a file
      with a syntax error half-loads; the exact text is `writeq` + full stop +
      `$0D $00` per line; a changed database makes the first `halt.` warn and
      the second leave
- [ ] `python tests\py65\prolog_corpus.py` -- all cases, including one that
      loads its program from a file
- [ ] `python tests\run_py65.py` -- all ok
- [ ] VICE (with the user's yes): `tests/vice/prolog-paths.py` learns: save a
      program, `halt.`, `type family.pl` shows it, `edit family.pl` opens it,
      `run prolog`, `load(family)`, query it

**Done when** a session's database survives a save, a `halt.` and a load --
and `type` and `edit` read the file.

### S13 -- the REU database file

**Build.** A database larger than the RAM heap.
**Size.** ~0.8-1.0 KB (4 pages) plus a 256 B clause-cache page if it is built; the RAM directory lives in the block or the workspace. It is a decide-first step: the alternative costs no code at all (a larger heap).

**Budget.** <= 115 pool pages after this step: only if the margin at S12's end is >= 6; the default is not to build it.


Decide first, on the evidence of S12: whether the live database should move to
a **64 KB file** (`prolog.db`, created once, fixed size, compiled clause
records) with a RAM directory (`functor/arity` -> record offset) and one
clause cached in RAM at a time, or whether the text files plus a larger heap
are enough. If it is built:

- [ ] file layout: header, directory pages, record area; a version byte
- [ ] a RAM directory: predicates and their clause offsets
- [ ] clause fetch: `kReuReadAt` one record into a cache buffer; a miss reloads
- [ ] the database file's RAM parts in the GC root set
- [ ] `save`/`load` still the text form; an import/export predicate between
      the two

**Tests after S13.**

- [ ] `python tests\py65\prolog_dbafile.py`: a 1,000-clause database answers a
      query whose clause is far into the file; the cache reloads correctly;
      the directory is rebuilt from the file at load; a truncated file errors
- [ ] `python tests\run_py65.py` -- all ok
- [ ] VICE: a session against the real REU file

**Done when** a database too large for the heap is queryable.

### S14 -- DCG

**Build.** The last piece of syntax.
**Size.** ~0.3-0.5 KB (2 pages) in the reader -- by then the reader may be an overlay piece, so the cost falls outside the resident image.

**Budget.** <= 115 pool pages after this step: 2, in the reader (an overlay piece).


- [ ] DCG: `-->` expanded in the reader into difference lists (`S0`/`S` style)
- [ ] `overlays` grows only where a new cold block earns it (the rule of 4.8):
      a later step whose cold half is large enough to pay for its window is
      split then, at the step, not held over to here

**Tests after S14.**

- [ ] `powershell -NoProfile -File tools\build-tasks.ps1` -- `0 FAILED`
- [ ] `powershell -NoProfile -File tools\check-pool-budget.ps1` -- the
      `prolog` row still has margin
- [ ] `python tests\run_py65.py` -- all ok
- [ ] `python tests\py65\prolog_dcg.py`: a small grammar (`sentence --> np, vp`)
      parses a list and generates from a partial list
- [ ] `python tests\py65\prolog_corpus.py` -- all cases
- [ ] VICE: the `prolog-paths.py` session unchanged and green

**Done when** a grammar runs and every earlier test still passes.

### S15 -- speed

**Build.** Measured, not guessed.
**Size.** ~0.2-0.4 KB (1-2 pages) for first-argument indexing in the clause index; the rest is rewrites, so the code does not grow.

**Budget.** <= 115 pool pages after this step: 1-2 of indexing; the rest is rewrites.


- [ ] a benchmark corpus (`tests/prolog/bench/`): `naive reverse` on 30, 100,
      300 elements; `queens(4)` and `queens(6)`; `fib(20)`; a descendant query
      on a 100-clause family database
- [ ] measure with `tools\measure-cycles.py` where it applies and with a
      frame-count based timer in the harness otherwise; record LIPS
- [ ] first-argument indexing in the clause index (the classic win)
- [ ] the hot path in `deref`/`unify`/`allocCell`/the solver, tuned; cycle
      ceilings added to `tools\cycle-ceilings.json` for any routine that
      becomes a named hotspot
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


- [ ] `docs/prolog.md`: the guide for users (syntax, the built-ins, the
      example programs, the limits, the 32-bit wrap, the speed figures); if it
      ships in the binaries repo, add it to `$guides` in
      `tools\publish-binaries.ps1`, and remember a shipped guide must not link
      to developer docs (their links are neutralised)
- [ ] `docs/writing-relocatable-tasks.md`: `prolog` in any example list it
      belongs in; `docs/architecture.md`, `docs/features.md`,
      `docs/memory-map.md`, `docs/limitations.md` and `README.md`: the new
      task, its footprint, its limits
- [ ] `docs/development.md`: the guide in the list, the gates
- [ ] `tests/vice/smoke.py`: a short `run prolog` step, golden regenerated
- [ ] `tests/vice/prolog-paths.py`: the full session, kept
- [ ] `tools/check-pool-budget.ps1`: the task's real row
- [ ] every gate of 5.4 green, plus `verify-jumptable-docs`,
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
- **The space ceiling.** The pool is 115 pages and `prolog` holds 112 of them
  at the end of S5: code 45, `string.lib` 5, `kMalloc` 62 (59 + 3, of the
  64-page per-slot cap). The remaining steps need 40-50 pages of code. The
  funding is S5a's: the overlay split of the cold code, the 4 KB per-slot REU
  workspace (cold data, or the window's backing store instead of
  `overlay.lib`), the region trims (trail, environment and choice stacks, the
  name pool, the database block), and the heap last. Every step after it is
  measured against the margin that leaves; the kernel is never touched.
- **Pool pressure.** `prolog` joins `basic` and `musedit` as a task that
  cannot share the pool with the other big ones. `KF_NOT_EVICTABLE` keeps a
  session from being thrown away silently; a load that cannot fit fails with
  the loader's message.
- **The 256-byte CPU stack** is never used for interpreter state: any routine
  that is not a leaf must be flat or use the environment/choice stacks. A
  recursive 6502 routine is a bug in this task.
- **Screen ownership.** The task takes the display; its exit restores the font
  and then calls `SYS_EXIT`, which hands the display to the next live task and
  frees the surface (`kFreeScreen` is never called). An F-key switch away and
  back must find the prompt usable.
- **`_` and `\` touch the OS in two places.** Two keyboard shift values change
  for every task, and a fourth font (`prolog.fnt`) ships in the image. While
  the interpreter runs, the machine's font is `prolog.fnt` -- identical to
  `gordon.fnt` except at `$60` and `$A0` -- and it puts back what it found on
  exit; a killed task leaves `prolog.fnt` installed, and `setfont gordon`
  restores it. `type`/`edit` need `setfont prolog` to show the two characters.
  S3a checks that no screen depends on the two codes, and section 4.11 lists
  the duplicate pairs to fall back on if the smoke golden moves.
- **Rule 20** for every VICE run: ask before launching, drive it through the
  binary monitor, never hide it.

## 8. Done

- [ ] `run prolog` in the shipped image answers the corpus, with GC, save/load,
      and the database file
- [ ] `_` and `\` type and print in the standard spelling (`_`, `_Name`, `\+`,
      `\=`, `\==`, `=\=`), `prolog.fnt` ships, and `gordon.fnt` is byte-identical
      to the C64 hybrid it was
- [ ] `docs/prolog.md` ships; the gates and the smoke golden are green
- [ ] the kernel's free bytes are still 312 and `TASK_ABI` is still 9
- [ ] the plan is retired to `Documents/GordonOSPlans/prolog-plan.md`
