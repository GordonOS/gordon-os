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
| Overlays | **yes** -- `overlay.lib` is available and is used wherever the interpreter's code needs it (section 4.8, S14) |
| Characters the C64 lacks | two keys (SHIFT+`-`, SHIFT+`=` in `keyTableShift`), the two glyphs owned by the task and printed with `kPrintGlyph`, and the same two glyphs in `gordon.fnt` so `type`/`edit` read the saved files (S3a, section 4.11); `not/1` is accepted as the `\+` alias |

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
the two no-op SHIFT combos become their keys, the glyphs are the task's own
(printed with `kPrintGlyph`, so the interpreter is right under any font) and
they are drawn into `gordon.fnt` as well, so `type` and `edit` read the saved
files correctly. `not/1` is accepted as an alias for `\+` too, so negation can
be written with typeable characters when a stock C64 font is installed.

Control: `true/0`, `fail/0`, `!/0`, `call/1`, `once/1`, `\+/1`, `;/2`, `->/2`,
`,` /2, `findall/3`, and `bagof/3` / `setof/3` if S9 has the room (they need
the free-variable bookkeeping; otherwise they are "later").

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
"file error". It does not implement `throw/catch` unless S14 has room.

### 2.2 Later (after the first complete pass)

`read/1`, `throw/catch`, `bagof/setof` if not in S9, `op/3`, `->` inside
conditions beyond the basic form, `float`.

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
| fonts | `gordon.fnt` is the **lowercase/uppercase** set | lowercase at screen codes `$01-$1A`, uppercase at `$41-$5A`; it has **no `_` and no `\`**, which S3a adds |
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

All of the interpreter's memory is **one `kMalloc` block**, 64 pages (16,384
bytes) -- the per-slot cap. One block rather than several because the pool is
adjacent-pages-only and a task's allocation is all-or-nothing in practice.
Every region size is a constant at the top of `prolog-data.inc`, with `.assert`s
that they sum to the block size and that the block is at most 64 pages.

| Region | Size | Use |
|---|---|---|
| atom offsets | 512 B | 256 atoms x 2 B (an id that overflows fails cleanly) |
| atom names | 1,536 B | the name pool |
| heap | 9,216 B | 4,608 cells: query terms, clause terms, `findall` lists |
| heap bitmap | 576 B | 1 bit per heap cell: **live** after a GC, the allocator's map of holes |
| trail | 1,024 B | 512 bound-cell addresses |
| environment stack | 1,024 B | continuations (goal cells, parents) |
| choice-point stack | 1,024 B | trail mark, heap mark, generation, saved clause position, next clause |
| scratch | 960 B | mark stack (64 cells), input line (128), number buffer (16), parser state, file record |
| **total** | **16,384 B** | 64 pages |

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
| `dataSize` | ~48-64 B: screen slot, exit request, file record, line state |
| ZP window | a small one, `$04-$23` (32 B), not `basic`'s `$04-$EF`: the solver's hot pointers and the allocator cursors |
| `libMask` | `LIB_FSREAD`, `LIB_FSWRITE` (S12), `LIB_OVERLAY` (S14); all lazy |
| `TASK_ABI` | unchanged (9) |
| kernel | no change |

`KF_NOT_EVICTABLE` because the session's state (heap, database, files) is the
task's whole value, and because the pool can hold one copy of it and little
else: pinning keeps a later load from silently throwing the session away. The
cost is like `musedit`: it loads when the pool can hold it.

`run prolog` takes the display the way `basic` does: `kAllocScreen` for its own
surface, `kSwitchView` to show it, and on the way out `kSwitchView` back to
the parent and then `kFreeScreen` (the display owner must hand the display
over before it frees a surface).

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
  library, no thread children);
- **the split happens when the code needs it, not as a special event.** S0
  sizes the task to fit resident; if a step's build crosses the budget before
  S14, the cold half of that step goes into the overlay then. S14 is the step
  where the split is made deliberate and measured.

The overlay manager (`overlay.lib`) is lazy: a task that never calls it pays
nothing, and a cold routine is reached through an overlay entry whose cost is
a window check -- never inside unification.

### 4.9 The prompt, the answers, the errors

- Prompt `?- `; input is a line of up to 128 characters, DEL to backspace, a
  clause or a query may continue on the next line until the full stop; `%`
  comments to the end of the line.
- A query succeeds: bindings are printed one per line, `X = bob` with `writeq`
  quoting, then `;` waits for RETURN (more) or `.` (stop); when there are no
  more solutions, `false.`; a goal with no variables prints `true.`.
- A clause typed at the prompt is asserted into the database (as `assertz`)
  and answered `ok.` -- so the prompt is both a query reader and a clause
  reader, which is how every Prolog console behaves.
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

Two decisions, one step (S3a).

**The keys are unavoidable**, and they belong in the kernel's table:
`keyTableShift`, SHIFT+`-` -> `$60` and SHIFT+`=` -> `$A0`. Two values in an
existing table -- no byte added, so the `$E11A` band's pinned addresses do not
move and `verify-map.ps1` still prints `free total 312` and `34` pockets. No
task can do this itself: the kernel's scanner owns the matrix and the queue,
and `kReadKey` delivers one code per key, so without the table a task cannot
tell SHIFT+`-` from `-`.

**The glyphs have two homes, and the plan uses both.**

- *In the task.* `kPrintGlyph` (`$E0A8`) prints an arbitrary 8-byte glyph at the
  cursor with `kPrintChar`'s colour, wrap, scroll and cursor handling;
  `kPrintGlyphAt` (`$E0F3`) is the fixed-cell form. So the interpreter keeps the
  two glyphs in its own code and prints `$60` and `$A0` through `kPrintGlyph`.
  This makes the interpreter's own screen right under **any** installed font:
  `setfont c64low`, or a task that changed the font, cannot spoil `_` or `\`.
  The cost is one output sink -- already needed, because `save` streams the same
  characters to a counter and to the REU file -- with a compare per character,
  and the rule that `kPrintString` is never used for text holding either code.
  `kPrintGlyph`'s char shadow is a space, so the task does not enable
  `kSetCharShadow` (it has no use for it).
- *In the font.* Those characters also live in `.pl` files in the REU
  filesystem, and `type`, `edit` and the shell read those bytes through
  `gordon.fnt`. Drawing the same two glyphs into it -- `_` at `$60` (blank
  today, byte-identical to space `$20`) and `\` at `$A0` (today a duplicate of
  the solid block at `$E0`) -- takes two codes where no glyph is lost and makes
  the files read correctly everywhere. If the smoke golden changes when the
  image is rebuilt, some screen did print one of the two codes: the pair moves
  to the next duplicate and the seed script follows (`$5E`/`$E6`, `$65`/`$74`,
  `$66`/`$DE`, `$67`/`$6A`, `$A0`/`$E0`, `$E5`/`$F4`, `$E7`/`$EA`). The task's
  table and the seed script carry the same 8 bytes, and a comment in each
  names the other.

The font half could be dropped if `gordon.fnt` must stay exactly the C64
chargen: the interpreter would still type and print both characters, and
`type`/`edit` would show whatever that font has at the two codes. The
typeable-substitute alternative (`?` for `_`, `!=` for `\=`) was rejected: it
would make the dialect non-standard in its most-read corner and make saved text
differ from published Prolog.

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
harness. The expected answers are **committed**; they are generated once with a
reference Prolog on a workstation (`tools/prolog-oracle.py`, which drives
`swipl` or `trealla` if present), so CI needs no host Prolog. A corpus case is
added with the step that makes it pass.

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

- [ ] `tools/tasks.json`: `prolog` / `prolog.tsk` / kind `tsk`, with the note
      of its footprint
- [ ] `src/tasks/dynamic/prolog.asm`: the header (magic, `$41` flags, origin
      `$5000`, data size, ZP window `$04-$23`), `libMask` empty, the entry
- [ ] `src/tasks/dynamic/prolog.inc`: `kAllocScreen` + `kSwitchView`, a banner
      and `?- `, a `kReadKey` echo loop, `halt.` leaves, the display handed
      back before `kFreeScreen`, then exit
- [ ] build and seed the image: `prolog.tsk` is in the REU image

**Tests after S0.**

- [ ] `powershell -NoProfile -File tools\build-tasks.ps1` -- `0 FAILED`;
      `tasks-out\prolog.bin` exists; the pool-budget line for `prolog` prints
- [ ] `powershell -NoProfile -File tools\check-pool-budget.ps1` -- a `prolog`
      row with its margin (expected: a few pages of code for the skeleton, a
      margin near 112)
- [ ] `python tools\check-task-headers.py` -- ok
- [ ] `python tests\run_py65.py` -- every existing test ok
- [ ] `powershell -NoProfile -File tools\verify-map.ps1` -- `free total 312`,
      `34` pockets (unchanged)
- [ ] VICE (with the user's yes): `tools\build-reu.ps1`, boot, `run prolog` ->
      the banner and `?- ` on its own screen, `halt.` returns to the shell with
      the shell's screen intact

**Done when** the task loads from the shell, shows its prompt, and leaves
cleanly.

### S1 -- the test harness and the corpus

**Build.** The tools every later step tests with.

- [ ] `tools/py65prolog.py`: task load + relocation at a pool page, the kernel
      calls served from Python (print, key, screen, malloc, files), a `Session`
      with typed input and captured output
- [ ] `tests/py65/prolog_boot.py`: boot, expect the banner and `?- `, type
      `halt.`, expect the exit
- [ ] `tests/prolog/README.md`, and three programs to grow: `family.pl`,
      `lists.pl`, `arith.pl` with their `.q` and `.expected`
- [ ] `tools/prolog-oracle.py`: regenerate a `.expected` with a host Prolog
- [ ] `tests/py65/prolog_corpus.py`: run the corpus (it reports "0 cases" until
      S4 makes the first case possible)

**Tests after S1.**

- [ ] `python tests\py65\prolog_boot.py` -- ok
- [ ] `python tests\run_py65.py` -- includes `prolog_boot.py ok`, all others ok
- [ ] `python tests\py65\prolog_corpus.py` -- runs, reports the cases it has
      and exits 0

**Done when** a keyed session runs under py65 and the corpus runner exists.

### S2 -- cells, atoms, the heap

**Build.** The data model.

- [ ] the constants: tag masks, `heapBase`, `heapTop`, `heapEnd`, and the
      region table of 4.3 with its asserts
- [ ] `atomIntern` / `atomName`, the pre-interned table
- [ ] `allocCell`, the live bitmap, `mkAtom`, `mkInt`, `mkLong`, `mkStr`,
      `mkRef`, the header word helpers, `deref`
- [ ] a hidden self-test entry (a console word the tests recognise, e.g.
      `?self-test`) so the py65 tests drive the routines through the built
      binary rather than through labels

**Tests after S2.**

- [ ] `python tests\py65\prolog_cells.py`: atom interning is idempotent; a
      `LONG` is three cells and its value round-trips; `deref` follows a
      3-link chain to the term and stops on an unbound variable; the heap
      fills to the last cell and the next allocation reports out of memory;
      the region table's asserts hold
- [ ] `python tests\run_py65.py` -- all ok
- [ ] `powershell -NoProfile -File tools\build-tasks.ps1` -- `0 FAILED`

**Done when** terms can be built, read back through `deref`, and the heap's
end is a clean error.

### S3 -- unification and the trail

**Build.** `unify(a, b)` and the undo side.

- [ ] `unify`: `REF` against anything, `STR` against `STR` (same header word,
      then arguments), `ATM` and `INT` by value, `LONG` by value across the
      `INT`/`LONG` boundary, compound against compound
- [ ] `bind`: write the cell, push the cell index on the trail; `trailMark` /
      `trailUndo`
- [ ] clause-variable renaming is *not* here (S6)

**Tests after S3.**

- [ ] `python tests\py65\prolog_unify.py`: atom/atom equal and unequal;
      `X = foo` binds and `deref` reads it; `f(X, a) = f(b, X)` binds `X = b`;
      `[H|T]` against `[1,2,3]`; `100000` (a `LONG`) unifies with itself and
      not with `100001`; a failed unification leaves the trail exactly as it
      was; undo restores the unbound variables
- [ ] `python tests\run_py65.py` -- all ok

**Done when** unification and undo pass their cases with the trail at its mark.

### S3a -- `_` and `\`: the keys, and a glyph in the task and in the font

**Build.** The two characters the C64 lacks (section 4.11), so the dialect's
standard spelling can be typed and printed.

- [ ] `src/kernel/keyboard.inc`, `keyTableShift`: SHIFT+`-` -> `$60`,
      SHIFT+`=` -> `$A0` (two values, no bytes added)
- [ ] `src/tasks/dynamic/prolog.inc`: the two 8-byte glyphs in the task and the
      **output sink** -- one routine every character goes through (`_`/`\`
      through `kPrintGlyph`, everything else `kPrintChar`), serving the screen,
      `save`'s counter and the file writer
- [ ] `tools/seed-font.ps1`: draw the same two glyphs into `gordon.fnt` -- `_`
      at `$60` (blank today) and `\` at `$A0` (a duplicate of the solid block
      at `$E0`); regenerate `charsets/gordon.fnt`
- [ ] `docs/programmers-guide.md` and `docs/quick-start.md`: the two keys in
      the keyboard list; `docs/development.md` section 8 if the font's
      description needs the two additions
- [ ] rebuild: `build-kernel.ps1`, `build-tasks.ps1`, `build-reu.ps1` (the
      image carries the new `gordon.fnt`)

**Tests after S3a.**

- [ ] `powershell -NoProfile -File tools\build-kernel.ps1` -- asserts clean;
      `powershell -NoProfile -File tools\verify-map.ps1` -- `free total 312`,
      `34` pockets (unchanged: two values, no bytes)
- [ ] `powershell -NoProfile -File tools\build-tasks.ps1`,
      `tools\build-reu.ps1`, `tools\check-reu-fs.ps1` -- clean, the image
      re-seeded
- [ ] a check on `gordon.fnt` that the two glyphs are the bar and the diagonal
      and that the codes are distinct from space and the solid block (the
      bytes at `$60*8` and `$A0*8`), added where the font is checked
- [ ] `python tests\run_py65.py` -- all ok (no test pins SHIFT+`-`/`=` to
      `-`/`=`), including a new case that the task's sink prints the two
      typed codes as the task's own glyphs
- [ ] VICE (with the user's yes): type SHIFT+`-` and SHIFT+`=` at the Prolog
      prompt -- the Prolog's screen shows `_` and `\`; then `halt.`, `setfont
      c64low`, `edit` a scratch file and the shell shows them too; `python
      tests\vice\smoke.py` golden unchanged (no screen showed `$60` or `$A0`
      before -- if it changed, pick another duplicate pair per section 4.11)
- [ ] `python tools\check-ascii.py`, `check-links.py`, `check-version.py` -- ok

**Done when** both characters can be typed, print correctly on the Prolog's
screen under either font, and read correctly in `type`/`edit`; the kernel's
free bytes are unchanged, and the smoke golden matches.

### S4 -- the reader and the writer

**Build.** Text to terms and back.

- [ ] lexer over screen codes: atoms (lowercase start, `'quoted'`), variables
      (uppercase or `_`), integers with an optional leading `-`, punctuation,
      `%` comments
- [ ] parser with the fixed operator table (2.1): precedence climbing, lists,
      compound terms, the `.` terminator, a line counter for errors
- [ ] writer: `write`/`writeq` with operators and parentheses where the
      precedence needs them, quoting, 32-bit decimal numbers, lists
- [ ] the reader takes its input from the line buffer; `parseRoot` is a root
      from the start (4.5)

**Tests after S4.**

- [ ] `python tests\py65\prolog_read.py`: the round-trip property -- for every
      term in a list (`a`, `X`, `-5`, `100000`, `[a,b|T]`, `foo(bar(1), X)`,
      `a+b*c`, `(a+b)*c`, `'hello world'`), `writeq` then read gives the same
      term back; a syntax error reports the line and leaves the previous term
      alone
- [ ] `python tests\py65\prolog_corpus.py`: the first corpus case (a `.pl`
      round-trips through the reader and writer)
- [ ] `python tests\run_py65.py` -- all ok

**Done when** terms survive a write/read round trip byte for byte in a
canonical form.

### S5 -- the clause database

**Build.** Storing clauses.

- [ ] the predicate table: `(atom id, arity)` hashed to a bucket, each bucket a
      clause list on the heap
- [ ] `assert` (build the clause term on the heap, link it at the end),
      `asserta` (front), `retract` (unlink), `retractall`, `clause/2`
- [ ] `abolish` if it is cheap
- [ ] a clause is a term: `(:- Head Body)` or just `Head`

**Tests after S5.**

- [ ] `python tests\py65\prolog_db.py`: assert and find; the order of
      `asserta`/`assertz`; `retract` by head (and by head+body); `retractall`;
      `clause/2` unifies head and body; a retracted clause's cells are garbage
      (checked in S10's GC tests); the predicate table is in the root set
- [ ] `python tests\run_py65.py` -- all ok

**Done when** clauses can be added, listed, matched and removed.

### S6 -- the solver

**Build.** Resolution.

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

- [ ] control: `true fail once \+` (`\+` runs the goal, succeeds when it has
      no solution, and leaves the trail as it was)
- [ ] type and term: `var nonvar atom integer number atomic compound is_list`,
      `=/2` and `\=/2`, `==/2`, `\==/2`
- [ ] term construction: `functor/3` (both directions), `arg/3`, `=../2`
      (both directions), `copy_term/2` (with `copyTemp` a root)
- [ ] `findall/3`: run the goal, copy each solution, and return the list; its
      accumulator is a root
- [ ] `write writeq nl tab`, `between/3`, `length/2`, `sort/2`, `msort/2`,
      `succ/2`
- [ ] `assert/1` etc. reachable from a query (S5 wired them)

**Tests after S7.**

- [ ] `python tests\py65\prolog_builtins.py`: one check per built-in, both
      directions where it has two; `findall` over a backtracking goal; `\+`
      does not leak bindings; `copy_term` gives independent variables
- [ ] `python tests\py65\prolog_corpus.py` -- all cases
- [ ] `python tests\run_py65.py` -- all ok

**Done when** the corpus programs that use these built-ins pass.

### S8 -- arithmetic

**Build.** 32-bit integer arithmetic with canonical numbers.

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

- [ ] the line editor: 128-character line, DEL, RETURN, continuation to the
      full stop, `%` to end of line
- [ ] the answer format of 4.9: bindings, `;` for more, `false.`, `true.`,
      `ok.` for a clause typed
- [ ] error reporting with the line number, and the prompt returning
- [ ] the prelude: `append/3`, `member/2`, `last/2`, `reverse/2`, `nth/3`,
      `select/3`, `sum_list/2`, `max_list/2`, `maplist/2` (if cheap), asserted
      at start from an in-image term list or from a REU file `prolog.pl`
- [ ] DCG expansion (`-->`) in the reader if S14 has the room, otherwise a
      "later" item
- [ ] `halt/0` and the STOP key leaving the task cleanly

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

- [ ] `save/1`: two passes (count, then `kReuCreate` + streamed
      `kReuWriteAt` in 256 B chunks), through a temporary name and a rename
- [ ] `load/1` / `consult/1`: `kReuOpen` + `kReuReadAt` windows into the
      streaming reader, clause by clause
- [ ] `listing/0`, `listing/1`: the same text to the screen
- [ ] the file errors: duplicate, read-only, no space, directory full, name
      too long, missing file -- each reported, none destructive
- [ ] `KF_TAKES_ARGS`: `run prolog family` loads `family.pl` at start
- [ ] `libMask` gains `LIB_FSREAD` and `LIB_FSWRITE`

**Tests after S12.**

- [ ] `python tests\py65\prolog_files.py` (the harness's in-memory files):
      save then load round-trips a database; saving again over the same name
      replaces it; a read-only name refuses; a missing file errors; a file
      with a syntax error half-loads; the exact text is `writeq` + full stop +
      `$0D $00` per line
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

### S14 -- overlays and DCG

**Build.** The split of 4.8, and the last piece of syntax.

- [ ] move the cold code into `prolog.ovl` (and `prolog.ov1` if needed): the
      reader and operator table, the writer and number printer, the file
      code, the listing, the error text
- [ ] `overlays` in `tools/tasks.json` (window size, manager, files) and the
      `OvEntry` stubs at the cold call sites
- [ ] `libMask` gains `LIB_OVERLAY`
- [ ] DCG: `-->` expanded in the reader into difference lists (`S0`/`S` style)
- [ ] check the interpreter still fits the budget: resident code + window +
      libs + `kMalloc` 64 pages <= 115 with margin

**Tests after S14.**

- [ ] `powershell -NoProfile -File tools\build-tasks.ps1` -- `0 FAILED`; the
      overlay files are built and land in `tasks-out\`
- [ ] `python tools\check-task-headers.py` -- ok (an overlay set is legal:
      the task is relocatable, not re-entrant, not a library)
- [ ] `powershell -NoProfile -File tools\check-pool-budget.ps1` -- the
      `prolog` row now shows the libs and the window, margin positive
- [ ] `python tests\run_py65.py` -- all ok, including `tests/py65/overlay_load.py`,
      and the prolog tests exercise the overlay path through the harness
- [ ] `python tests\py65\prolog_dcg.py`: a small grammar (`sentence --> np, vp`)
      parses a list and generates from a partial list
- [ ] `python tests\py65\prolog_corpus.py` -- all cases
- [ ] VICE: the `prolog-paths.py` session unchanged and green

**Done when** the split is in, the budget still fits with margin, and every
test passes through the overlay path.

### S15 -- speed

**Build.** Measured, not guessed.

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
- **Pool pressure.** `prolog` joins `basic` and `musedit` as a task that
  cannot share the pool with the other big ones. `KF_NOT_EVICTABLE` keeps a
  session from being thrown away silently; a load that cannot fit fails with
  the loader's message.
- **The 256-byte CPU stack** is never used for interpreter state: any routine
  that is not a leaf must be flat or use the environment/choice stacks. A
  recursive 6502 routine is a bug in this task.
- **Screen ownership.** The task takes the display and must hand it over
  before `kFreeScreen`; an F-key switch away and back must find the prompt
  usable.
- **`_` and `\` touch the OS in two places.** Two keyboard shift values change
  for every task, and two `gordon.fnt` glyph codes are redrawn (one blank today,
  one a duplicate). The task owns its own copy of the glyphs so its screen is
  right under any font; `type` and `edit` depend on the font half, and a stock
  font installed with `setfont` shows whatever that font has at the two codes.
  S3a checks that no screen depends on the two codes it redraws, and section
  4.11 lists the duplicate pairs to fall back on if the golden moves.
- **Rule 20** for every VICE run: ask before launching, drive it through the
  binary monitor, never hide it.

## 8. Done

- [ ] `run prolog` in the shipped image answers the corpus, with GC, save/load,
      and the database file
- [ ] `_` and `\` type and print in the standard spelling (`_`, `_Name`, `\+`,
      `\=`, `\==`, `=\=`)
- [ ] `docs/prolog.md` ships; the gates and the smoke golden are green
- [ ] the kernel's free bytes are still 312 and `TASK_ABI` is still 9
- [ ] the plan is retired to `Documents/GordonOSPlans/prolog-plan.md`
