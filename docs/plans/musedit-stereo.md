# `musedit` on a pair -- the work, item by item

Each item is one change that can be built, run and tested on its own. Tick it **when it is
implemented and the test named with it has been run**, not when the code is written.

The design and the reasoning behind it are section 13 of `stereo-sid.md`; this file is the
order to do it in.

Branch: `musedit-stereo`, cut from `stereo-sid` and merged back into it when the list is
ticked.

## Ground rules

- **The pool is the budget.** `musedit` is 105 of 113 pages today: 8 spare, of which the
  pair's windows take 3. Run `tools/check-pool-budget.ps1` after every item and watch that
  one row.
- **Zero page is full.** `$0B-$EF`, asserted at both ends. New state goes in the code image
  (the loader copies it per instance, so it is per-task RAM) or in the instance buffer
  (some 70 bytes spare between the logged-command arrays ending at 173 and the head's
  scalars at 245).
- **The pair path reuses the mono path.** A second stream is another 9 bytes in `sidCfg`,
  never a second play loop.
- **Pages are earned before they are spent.** `sid.lib` is 4,245 bytes in 17 pages, so its
  last page has about **107 bytes spare** -- the three Phase A items together are ~50, which
  fits there without a new page. When an item does need one, the order is: make the change
  smaller (share the path, drop a duplicate, let a rarely-taken branch live in the free run
  of an existing page), and only then take 13.7's 128-byte windows, which return four pages
  for ~0.7% of a jiffy. The page count is never the thing to size the feature against.

Sizes below are estimates; replace them with the measured figure when the item is done.

---

## Phase A -- what `sid.lib` must add

Three items. The first two are gaps in the pair support itself rather than musedit's -- a
task watching a pair's playhead or its `FLG` cannot tell the halves apart -- so either could
land on `stereo-sid` first. The third is what selective play needs.

- [x] **A1 -- publish the play clock per stream**
  - *What*: `sidTick` publishes the played-jiffy count for the stream it is ticking, and a
    pair ticks both streams, so the last one wins a single count. Stream 0 keeps the block's
    own `SID_POS_TICK` (`+6..+7`) and stream 1 publishes a 16-bit count of its own at
    `sidPosTick2` (`$4048`, kernel data). The three next-command offsets are **not**
    duplicated: nothing reads them for stream 0 either, and a count is what a playhead needs.
  - *Where*: `src/libs/sidplay.inc` (`sidTick` reads `sidResident`), `src/kernel/kernel-shared.inc`
    (the constant), `main.asm` (reserves and asserts the bytes), `docs/memory-map.md` (both
    tables), `docs/lib-sid.md` (*Two chips*).
  - *Test*: `tests/vice/sidstereo.py` -- a pair play advances both clocks (they read equal,
    which is right: one jiffy each), and a mono play leaves stream 1's at zero. Passed, and
    `tests/vice/musedit.py` still plays mono with the published block moving.
  - *Size*: measured **+20 B** (4,245 -> 4,265), still 17 pages, 87 spare.

- [x] **A2 -- publish the tune flag per stream**
  - *What*: `FLG` writes its operand to `sidFlag`, one byte, and a pair's two streams both
    write it, so it carries the last writer and a task cannot tell which chip asked. Stream 0
    keeps `sidFlag` (`$CFA3`, mono included) and stream 1 writes `sidFlag2` (`$404A`), chosen
    by `sidResident` in the `FLG` handler; the claim path zeroes both, and now also zeroes
    `sidResident` so a mono play cannot land in stream 1's byte.
  - *Where*: `src/libs/sidplay.inc` (`rc_01000110_FLG`), `src/libs/sid.asm` (the claim path),
    `src/kernel/kernel-shared.inc` (the constant), `main.asm` (reserve + assert),
    `src/tasks/kernel-data.inc`, `docs/lib-sid.md` (its `FLG` section), `docs/memory-map.md`.
  - *Test*: `tests/vice/sidstereo.py` builds a pair whose two halves are the same tune
    (`katmand`, which sets `FLG 1`), plays it and watches both bytes: they read `(1,1)`, so
    each stream's flag reaches its own byte -- and after a fresh mono play both are `(0,0)`.
    Passed. The mono arm was found first: `katmand` alone sets `sidFlag` to 1 and leaves
    `sidFlag2` at 0, while `axelf`, `jmsbnd`, `commodo` and the rest never set it.
  - *Size*: measured **+16 B** (4,265 -> 4,281), still 17 pages, 71 spare; 1 B of kernel data.

- [x] **A3 -- a one-stream play on a named chip (`kSidPlay` `A = 4`)**
  - *What*: the mono path with `SidChipLo/Hi` taken from `kArg+6`/`kArg+7` and
    `sidStreamCount = 1`, so the right half can be heard on its own chip. Refuses a base
    whose low byte is not zero (the register offset is shared), a `$00` page and `$DF`, as
    the pair mode does. The base is published at `$401E/$401F` like a dual play's, so a
    hush after the player has gone still reaches the chip.
  - *Where*: `src/libs/sid.asm` (`sidPlayOneChip` + the dispatch), and
    `src/tasks/dynamic/sidplay.asm` gains task mode `6` (a second `spMirror` value, so the
    streamed path passes `A = 4`), `docs/lib-sid.md` (both mode lists and *Two chips*),
    `docs/architecture.md`.
  - *Test*: `tests/vice/sidstereo.py` -- `run sidplay axelf 1 0 0 6` moves `$DE00`, leaves
    every `$D400` register at zero, publishes `$00,$DE`, and a `kill` then hushes the second
    chip through that published base. Passed.
  - *Size*: measured **+35 B** (4,281 -> 4,316), still 17 pages, 36 spare; `sidplay` 1,099 ->
    1,117 B, its pool row unchanged at 28 pages.

- [ ] **A4 -- publish a bar number (optional; BLOCKED on a decision)**
  - *Correction*: the player has **no running bar counter**. `WorkMeasureLo/Hi` is the `MS#`
    command's operand -- the tune's *declared* measure number -- which `INIT_SONG` sets to
    `$FF00` and nothing advances; this port comments its two stores out because nothing read
    them. So "publish the count that already exists" was wrong: there is nothing to publish.
  - *Three ways out*: **(1) count bars in the player** -- a jiffy-since-bar counter and a bar
    count per stream, the bar's length taken from the tempo in force (`WorkTempo`,
    `WorkTempoTableValue`); the right answer, but it has to handle a tempo change mid-bar and
    costs real code in a page with 36 bytes spare. **(2) publish the `MS#` declaration** --
    re-enable the two stores and publish the 16-bit value per stream: ~20 bytes, but it is a
    level the tune sets rather than a count, and none of the shipped tunes issue `MS#`.
    **(3) drop it** -- `FLG` stays the structural channel and `SID_POS_TICK` gives elapsed
    jiffies, which a reader can divide by its own tempo if it knows it.
  - *Decision*: the user's. Nothing else in this list depends on it -- `musedit` derives rows
    from its own walk -- so the work carries on past it.
  - *Test when it lands*: a pair play advances both bar words (and they agree for a pair
    written in step); a mono play leaves stream 1's at zero. Kernel bytes reserved at
    `$404B-$404E`, free again until then.

## Phase B -- the editor: a pair on disk

No playback in this phase, so a failure here cannot be a SID fault.

- [x] **B1 -- open a pair**
  - *What*: at startup probe `<base>.str`. Present means a pair: set the pair flag and the
    head reads `commodo 1  TEM 160  BAR 1 R0`. Absent means the editor is what it is today.
  - *Where*: `src/tasks/dynamic/musedit.inc` -- `muPairProbe` (called from `muMainGo`), a
    fourth name in `muNameSetup` (`<base>.str`), the marker in `muDrawHead`;
    `assets/ui/musedit-msgs.txt` gains `M_SID1` and (for B2) `M_NOSTR`.
  - *Test*: `tests/vice/musedit.py` -- `run musedit axelf` shows `axelf 1` and
    `run musedit commodo` shows no marker. Passed, on a fresh boot and after a play.
  - *Size*: measured **+1 page** (`musedit` 105 -> 106, margin 7), 24 B of image data.
  - *Deferred*: the second scratch `<base>.wrs` and the `.str` → `.wrs` copy move to B2,
    where the half swap lives -- B1 needs neither to draw a marker, and the copy is the
    same page loop `muLdCopy` already runs.
  - *Kernel bug surfaced by this item*: the second `run` in a session came up with no
    argument at all -- `dynFree` left the killer's `dataPtr` pointing into the loader's
    name buffer, which the next spawn into that slot adopted as its instance buffer. Fixed
    in `dfClearDone`; it hit the games and any task that exits while something is swapped
    out, not musedit alone. Written up in the bug list.

- [x] **B2 -- `v` trades halves**
  - *What*: forget the held page per voice (`muWinReset`), point the window service at the
    other half's file record, re-walk the band, redraw, flip the marker. The score on screen
    then IS the other chip's music, and every key works on it.
  - *How*: the half's names, working record and length words live in two interchangeable
    29-byte blocks and `muHalfSwap` exchanges them (`muSsA`/`muSsB`), so every routine that
    opens, pages or saves a tune -- `muFsArg`, `muSFArg`, `muSFrecArg`, the save's rename
    target -- keeps working on the half on screen with no branch of its own. A half's working
    file is built from its own file the first time it is visited (`muWrsMake`, which reuses
    `muLdPull` and `muLdCheck` from the load path) and reused after that, so unsaved edits
    survive a switch. The undo stack is emptied on a switch: its records patch the image the
    edit was made in. `muTuneView` (the windows, the player's config, the row unit) is the
    startup block, now shared by startup and a switch.
  - *Where*: `musedit.inc` -- `muHalfSwap`, `muWrsMake`, `muHalfKey` (the `v` key), `muSsA`/
    `muSsB`, `muLen2`, `muHalf`, `muLdPull` (extracted from `muLdOpen`), `muTuneView`
    (extracted from `muMainGo`), `muScrDrop` (drops both working files);
    `assets/ui/musedit-msgs.txt` gains `M_SID2`; `docs/musedit.md` gains *A tune in two
    halves*.
  - *Test*: `tests/vice/musedit.py` -- `axelf` shows `axelf 1`, `v` shows `axelf 2` with the
    other half's music, a note entered there saves with `? saved` and is still there after a
    re-open, `v` back finds half 1 unchanged, `v` is refused while the music runs, half 1's
    unsaved edit survives a trip to half 2 and back, `commodo` answers `? no .str`, and the
    image the session leaves has `.str` rewritten, `.mus` untouched and no working files.
    Passed.
  - *Size*: measured **+226 B** (`musedit` 17,691 -> 17,917, still 70 code pages, 106 in the
    pool, margin 7), of which 24 B is the fifth name buffer and 5 B the second record.

- [x] **B3 -- a save writes both halves, and only what exists**
  - *What*: `SHIFT+S` writes `<base>.mus` from `.wrk` and `<base>.str` from `.wrs`, but the
    `.str` only when half 2 has been touched -- a stray empty `.str` would turn every later
    play of the tune into a pair with a silent right channel. One dirty flag per half.
    Emptied half 2 saved is a mono tune again.
  - *How*: `muDirty` (the ZP byte every edit already sets) is the half on screen's flag and
    `muDirtyB` is the waiting one's; `muHalfSwap` exchanges them along with everything else,
    so no edit site changed. `muSaveTry` saves the half on screen, then the other one if its
    flag is set, by swapping it in, saving, and swapping back -- and re-running `muWinReset`
    and `muSidCfg` because window 0 and the player's config both followed the swap. `Q`'s
    warning tests both flags, so unsaved work in the half you are not looking at still
    asks before it goes.
  - *Where*: `musedit.inc` -- `muDirtyB`, `muHalfSwap`, `muSaveTry`, `muQuitChk`;
    `docs/musedit.md` -- *A tune in two halves*.
  - *Test*: `tests/vice/musedit.py` -- an edit on half 2, a `V` back, and `Q` warns
    (`? unsaved - q again`) although the half on screen is clean; then one `SHIFT+S` from
    half 1 says `? saved` and the image the session leaves has **both** `.mus` and `.str`
    rewritten; a mono tune's save leaves no `commodo.str` behind. Passed.
  - *Size*: measured **+56 B** (`musedit` 17,917 -> 17,973, now **107 pages**, pool margin 6).
    The page is the cost of the second half's save path; it is the last page the pool can
    spare (see `tools/check-pool-budget.ps1`).

- [x] **B4 -- `run musedit <name> 2` starts a pair**
  - *What*: accept the second argument, and for a name that does not exist create both
    scratches: half 1 with the new-tune template, half 2 empty (load address, description
    and three `HLT`, with the left half's opening `TEM` carried over if lifting it is cheap).
    Usage line becomes `? name - run musedit <name> [2]`.
  - *How*: `muParseName` looks past the name for a `2` and sets `muWant2`; `muPairNew` (the
    first thing `muMainGo` does, before the windows are configured) exchanges the names
    block in, builds half two's working copy from the same `muLnGo` template half one
    starts from, and exchanges back -- so the second half is materialized without a
    `<base>.str` existing yet. `muPair` is set, so `V` and the marker work from the first
    moment. A save of such a session always writes both halves (`muWant2` joins the
    "worth writing" test), which is what creates `<base>.str` even when nothing has been
    put in it yet. If the working copy cannot be made the tune starts as the single-chip
    one it was, with `? no scratch` on the status line. The opening `TEM` was not carried
    over: half two's tempo is the player's default until it writes its own.
  - *Where*: `musedit.inc` -- `muWant2`, `muParseName`, `muPairNew`, `muSaveTry`;
    `assets/ui/musedit-msgs.txt` -- the usage line; `docs/musedit.md`.
  - *Test*: `tests/vice/musedit.py` -- `run musedit zzsong 2` shows `zzsong 1`, `V` shows
    `zzsong 2`, one `SHIFT+S` says `? saved` and the image the session leaves has both
    `zzsong.mus` and `zzsong.str`; a plain `run musedit zzsong` afterwards is a pair and
    `V` still switches. Passed.
  - *Size*: measured **+88 B** (`musedit` 17,973 -> 18,061, still 107 pages, margin 6).

## Phase C -- playing

C0 is a measurement and sits where its answer is needed: the items before it are what a
playback switch has to be built on, and the two after it are what the measurement decides
between.

- [ ] **C0 -- measure the walk, before deciding how `v` behaves mid-pass**
  - *Why*: the walk is forward-only and stateful -- a band exists only after the rows above
    it have been walked -- so switching halves during a play leaves the other half's band
    non-existent at the playhead. Two ways to answer that, and the choice is a measurement,
    not an opinion: **catch up on demand** (run the other half's walk from row 0 to the
    playhead's row when `v` is pressed, freezing the score while the music keeps playing),
    or **keep both walks current** (walk a line for each half per displayed frame, so `v` is
    instant, at the cost of a second set of band tables and of paging two walker states
    through the one full ZP block).
  - *What to measure*: rows per second of `musedit`'s walk on a real tune, from
    `tickCount`/`frameCount` around a catch-up, and the extra per-frame cost of a second
    walk. Record both numbers in this file when they are known.
  - *Decide by*: a catch-up to the last row of a long tune under about a second means
    on-demand is the answer; more than a few seconds means both walks (or `v` refusing
    mid-pass with `? stop to switch`). Whichever wins, write the figure down -- the next
    person will ask.

- [ ] **C1 -- six windows and the pair config**
  - *What*: the window service takes nine windows (0-2 editor, 3-8 player), and the child's
    `kSidPlay` config grows from 9 bytes to the 20-byte pair block: both halves' offsets and
    six windows. `1+2` then plays through mode 2.
  - *Where*: `musedit.inc` (`MU_WIN_PAGES`, `muWinInit`, `muSidCfg`/`muSidCfgB`),
    `tools/check-pool-budget.ps1`.
  - *Test*: `b` to `1+2`, `SPACE`: both `$D400` and `$DE00` move, and differ (the checks
    `tests/vice/sidstereo.py` already makes, now driven from the editor). `pool` shows the
    three extra pages, and `check-pool-budget.ps1` reads 108.
  - *Size*: ~70 B, +3 pool pages.

- [ ] **C2 -- play one half, or both**
  - *What*: `b` cycles `1 -> 2 -> 1+2` in the head; `1` plays mode 1, `2` plays A3's mode on
    chip 2, `1+2` plays mode 2.
  - *Where*: `musedit.inc` key and play path, the head.
  - *Test*: with `2` selected, `SPACE` moves `$DE00` and leaves `$D400` untouched; with `1`,
    the reverse.
  - *Size*: ~40 B.

- [ ] **C3 -- the playhead on the half on screen**
  - *What*: read the count A1 publishes for the half being drawn, so the cursor follows the
    music it is showing. On `1+2` the half on screen decides which of the two counts is read.
  - *Where*: `musedit.inc` `muPhSync` and the pair flag.
  - *Test*: give the two halves different tempos; on half 2 the head's `BAR`/`ROW` follows
    half 2's own walk, and on half 1 half 1's.
  - *Size*: ~30 B.

- [ ] **C4 -- play from the cursor, for a pair**
  - *What*: the silent fast-forward is one jiffy count for the whole play, so both halves
    arrive where their own tempo puts them. Confirm that is what the player already does and
    that the child passes the count for a pair.
  - *Test*: `SPACE` at bar 5 with `1+2`; each chip sounds what the same half sounds when
    played alone from bar 5.
  - *Size*: ~10 B, or nothing if the config already carries it.

- [ ] **C5 -- `v` while the music plays**
  - *What*: allow the switch during a play, and take the playhead from the other half's own
    clock (C3). Behind it sits whichever mechanism C0 chose.
  - *Test*: start `1+2` on `axelf`, let it run to the middle, press `v`: the score becomes
    the other half at the same instant, the music does not stutter, the head's `BAR`/`ROW`
    count the other half's rows, and the piano dots come from its notes. Then `v` back.
  - *Size*: ~30 B on top of C0's answer.

## Phase D -- the edges, and the docs

- [ ] **D1 -- the messages**
  - *What*: `? no .str`, `? make 2 chips`, and `? no scratch` (which now needs two).
  - *Where*: `assets/ui/musedit-msgs.txt` and the print sites.
  - *Test*: the three appear in a scripted session where each condition is provoked.

- [ ] **D2 -- undo across a switch**
  - *What*: decide whether an undo record names its half, or the stack clears on the switch
    and says so. Write the chosen one down in the plan before the code.
  - *Test*: edit, `v`, `Z` -- the documented behaviour, whichever it is.

- [ ] **D3 -- the docs**
  - *What*: `docs/musedit.md` (a pair section: the marker, `v`, `b`, the two scratches, how
    a tune starts as a pair, what a save writes), `docs/lib-sid.md` (A = 4 and the per-stream
    clock), `docs/memory-map.md` (the new published bytes), `docs/features.md`,
    `docs/limitations.md` and `docs/plans/stereo-sid.md` 7.2 issue 4 (the editor was blind to
    the right half), and the shipping docs if they promise otherwise.
  - *Test*: `check-links.py`, `check-ascii.py`, `verify-jumptable-docs.ps1`,
    `verify-inventory-docs.ps1` (call counts change with A = 4).

- [ ] **D4 -- a scripted session**
  - *What*: `tests/vice/musedit-pair.py`: boot, open `axelf` as a pair, `v`, edit a note on
    half 2, save, `dir`, play `1+2` sampling both chips, stop, quit; then a mono tune for the
    `? no .str` path.
  - *Test*: the script itself, exit 0.

- [ ] **D5 -- the gates, once, over the whole branch**
  - `tools/build-tasks.ps1`, `tools/build-reu.ps1`, `tools/check-pool-budget.ps1`,
    `tests/vice/sidstereo.py`, `tests/vice/musedit.py`, `tests/vice/musedit-pair.py`,
    `tests/vice/session.py`, and the source-only gates CI runs.

- [ ] **M1 -- merge `musedit-stereo` into `stereo-sid`** once everything above is ticked,
  with the branch's CI green.
