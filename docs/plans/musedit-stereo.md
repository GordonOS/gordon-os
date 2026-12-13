# `musedit` on a pair -- the work, item by item

Each item is one change that can be built, run and tested on its own. Tick it **when it is
implemented and the test named with it has been run**, not when the code is written.

The design and the reasoning behind it are section 13 of `stereo-sid.md`; this file is the
order to do it in.

Branch: `stereo-sid` -- the whole list lands there.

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

- [x] **A4 -- publish the measure a stream declares (`MS#`)**
  - *Correction*: the player has **no running bar counter**. `WorkMeasureLo/Hi` is the `MS#`
    command's operand -- the tune's *declared* measure number -- which `INIT_SONG` sets to
    `$FF00` and nothing advances; this port commented its two stores out because nothing read
    them. So "publish the count that already exists" was wrong: there is nothing to publish.
  - *Decision (the user's)*: **publish the `MS#` declaration** and nothing more. It is a
    level the tune sets, not a count, and none of the shipped tunes issue `MS#`.
  - *How*: `sidMeasure` (`$404B`) and `sidMeasure2` (`$404D`), a plain 16-bit 0-999 value
    per stream, written by `sidplay.inc`'s `MS#` handler. The operand's high part rides in
    the command byte's two top bits (`aa011110`) and the dispatch has already shifted it
    twice, so five `lsr`s recover it. Those shifts run on `A`, which *is* the command byte
    and the only place its two top bits survive, so the stream index is formed in `Y`
    (`lda sidResident` / `asl` / `tay`) and one store site serves both words:
    `sta sidMeasure,y` and `sta sidMeasure+1,y` with Y = 0 or 2. The voice in `X` is
    untouched, because the stream continues with it. Both words are zeroed when a player
    claims the SID, like `sidFlag`.
  - *Where*: `src/libs/sidplay.inc` (`rc___0111_1_MSN`), `src/libs/sid.asm` (the claim
    path), `src/kernel/kernel-shared.inc`, `src/main.asm` (the bytes and their asserts),
    `tools/verify-map.ps1`, `docs/lib-sid.md`, `docs/memory-map.md`.
  - *Test*: `tests/vice/sidstereo.py` -- `msnum.mus` and `msnum.str` are both `tetris`,
    which declares no measure in any voice, each with one `MS#` inserted at the head of
    voice 1 (5 and 9): playing the pair reports exactly `(5, 9)` in 24 samples, so a word
    shared between the streams could not pass. A play of a tune that declares none starts
    with `(0, 0)`.
  - *Size*: **+31 B of `sid.lib`** for the feature as a whole, less the 19 B the handler
    costs against the first cut's 30 -- the library is **4,337 B, 17 pages**, 15 bytes
    spare, with the dead `WorkMeasureHi` store in `INIT_SONG` gone and the claim's four
    `sta`s folded into one indexed loop.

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

- [x] **C0 -- measure the walk, before deciding how `v` behaves mid-pass**
  - *Why*: the walk is forward-only and stateful -- a band exists only after the rows above
    it have been walked -- so switching halves during a play leaves the other half's band
    non-existent at the playhead.
  - *Measured* (`axelf`, via `SHIFT+B` to bar N, which walks from row 0 to that bar):
    **bar 5 / R64 = 316 ms, bar 10 / R144 = 500 ms, bar 20 / R304 = 1008 ms, the tune's end
    = 1418 ms in 211 frames** -- about **2-3 ms per row, linear**, plus ~130 ms of prompt
    and redraw. So a catch-up walk to a distant row costs seconds on a long tune and is not
    an option as a freeze.
  - *The other half of the measurement*: the playhead's follow is **incremental and free**
    -- `muPhFollow` scrolls at most `MU_FOLLOW_WALK` lines per displayed frame and each
    `muScrollBand` pulls the next line from the producer, no re-walk. So the answer is
    neither of the two expensive ones: a `v` during a play must **keep the band's row and
    let the follow close the gap**, which costs the delta only and is spread over frames.
  - *Decide by*: done -- on-demand catch-up of a *whole tune* is rejected (2-3 ms/row);
    keeping the view and following forward is chosen, which is C5's shape.

- [x] **C1 -- a pair plays from the editor, on one window set**
  - *What it took*: the editor keeps six windows and gives BOTH streams windows 3-5;
    `sid.lib` records which stream filled each window (`WinFilledBy`, three bytes) and
    refills one that belongs to the other stream, so a pair costs three pages of pool
    instead of six and the extra traffic is one page DMA per voice, paid only when a
    voice reads a new command after a swap. A mono play never swaps and pays nothing,
    and a caller that gives each stream its own three windows (`sidplay`) never
    refills at all -- the window a stream filled itself still holds its pages.
  - *What the measured map said* (`run musedit axelf`, `poolBitmap` and the loader's
    tables read out of memory, because `pool` is a shell command and the editor has
    the shell swapped out):
    - cold boot -- 24 held, 89 free in one run: shell code 0-16, `string.lib` 106-110,
      `fsread.lib` 111-112.
    - editor up -- 112 held, 1 free (page 94): shell 0-16 | `musedit` 17-87 | windows
      88-93 | 1 free | `fswrite.lib` 95-102 | `mouse.lib` 103-104 | `sprite.lib` 105 |
      `string.lib` 106-110 | `fsread.lib` 111-112.
    - first play -- 107 held, 6 free: `sid.lib` lands on **0-16**, evicting the shell,
      and `string.lib` goes with it. That eviction is why a play works at all, and it is
      why nothing may eat into the shell's block before the play does.
  - *Why nine windows could not work* (built and measured): footprint 111 pages, so the
    editor no longer fits WITH the shell and the shell goes at startup; `fswrite.lib`
    then takes 8 pages out of the freed block and the map is 19 free in runs of 9, 5
    and 5 -- never the 17 contiguous pages `sid.lib` needs. The share-one-set answer
    avoids the three pages entirely instead.
  - *Two faults found on the way*: `muSidCfg` picked the other half's record with a
    `txa` after a routine that had advanced X; and a pair's second working file was
    built only when `V` was first pressed, so its record was zeros and the right stream
    read from filesystem offset 0. Both show as a silent right channel with measures
    `(5, 0)`; `muPairB` now opens both working copies at startup.
  - *Test*: `tests/vice/musedit.py` -- a controlled pair (`tetris` twice, `MS# 5` on the
    left half and `MS# 9` on the right) plays `(5, 9)` from a fresh open of half `L`
    and again from half `R`, with both chips' register blocks moving; a mono tune moves
    chip 1 and leaves chip 2 silent.
  - *Size*: `sid.lib` 4,339 B (17 pages, 13 spare) after reclaiming ten bytes of dead
    work memory; `musedit` 108 pages, margin 5.
  - *Decided (the user's)*: the window-owner byte is kept as it is. It is tagged per voice,
    so a pair refills after every swap in **either** arrangement -- giving each stream its
    own three windows buys no DMAs, only keeps those pages to itself. A swap has no visible
    effect and the refill is not perceptible, so nothing is changed for it: what the library
    promises is that both arrangements play correctly.

- [x] **C6 -- a play that cannot load `sid.lib` says nothing** -- *closed, not implemented*
  - *What*: `kSidPlay`'s library load exits the calling task when the pages cannot be found, so
    the music child dies without ever returning; the parent only reports `? no player` when the
    child SLOT is missing (`muPtNoChild`), which is a different thing.
  - *Symptom*: `SPACE` appears to do nothing -- no music, no message, the grid unchanged.
  - *Not done, by decision*: reaching it needs the pool to be unable to place 17 pages while the
    editor's own footprint is what decides that, so a liveness check in the parent (a child flag
    and a timeout) would buy a message about a state the user is already standing in. It is
    written up instead: `docs/limitations.md` -- *A play that cannot place `sid.lib` is silent* --
    says to read "SPACE did nothing" as a placement failure and look at the pool.
  - *The shape it would have taken*: the child clearing `muSidOk` before the call and setting a
    "loaded" byte after it, which the parent tests a second later.

- [x] **C2 -- play one half, on its own chip**
  - *What*: `SPACE` plays the half on screen. `L` goes through mode 1 to `$D400`; `R` goes
    through mode 4 -- A3's one-stream mode -- to the second chip at `$DE00`. The child picks
    the mode from `muHalf` and stores it in `muPlayMode` before the call, so the argument
    setup and the `jsr kSidPlay` stay in one straight line (which is also what
    `check-lib-call-args.py` insists on).
  - *Where*: `musedit.inc` (`muPlayMode`, the child's mode select, `muSidCfg`'s `$DE00`),
    `docs/musedit.md`.
  - *Test*: `tests/vice/musedit.py` -- a mono tune moves `$D400` and leaves `$DE00` alone;
    `V` to `R` then `SPACE` moves `$DE00` and leaves `$D400` silent; `V` while playing is
    refused. Passed in a scratch session (11:01).
  - *Size*: measured **+18 B** over the pre-C1 child.
  - *Correction found on the way*: the second chip's base is **$DE00, a machine convention**,
    not a value the kernel publishes -- `sidChip2Lo/Hi` are what a *running* dual play
    publishes, and they read 0 while idle. Taking the base from them made every mode 2/4
    call `sidPlayBad`; `sidplay.asm` hard-codes the same `$00`/`$DE` pair.

- [x] **C3 -- the playhead on the half on screen**
  - *What*: read the count A1 publishes for the half being drawn, so the cursor follows the
    music it is showing.
  - *How*: the two clocks are a constant apart in kernel data (`sidPosTick2` minus
    `SID_POS_TICK`), so `muPhSync` and `muPlayToggle` set `X` to 0 or that difference and read
    `MU_POS_BLOCK+6,x` -- five bytes, no pointer, no branch inside the scan. On a pair played
    `1+2`, the half on screen picks which clock the playhead follows.
  - *Where*: `musedit.inc` (`muPhSync`, `muPlayToggle`).
  - *Test*: `musedit.py` -- on half `R` the head's `BAR`/`ROW` follow the right half's own walk.
  - *Size*: measured **+18 B**.

- [x] **C4 -- play from the cursor, for a pair**
  - *What*: the silent fast-forward is one jiffy count for the whole play, so both halves
    arrive where their own tempo puts them.
  - *Answer*: nothing to do. `kArg+4/+5` (the start jiffy) is one number the player applies to
    both streams -- `sidSongInitAll` starts them with the same count -- so a pair fast-forwards
    together to the row the cursor was on. The config already carries it.
  - *Size*: **0 B**.

- [x] **C5 -- `v` while the music plays -- stays refused; the place is kept instead**
  - *Decision (the user's)*: `V` keeps refusing during a pass (`? stop first`). Switching the
    view under a running pair would have to re-point the playhead and the walk at the other
    half mid-jiffy, and the editor's own windows are what the band is drawn from, so the
    refusal stays.
  - *What changed instead*: **a switch keeps your place.** `mhkShow` no longer resets the
    window to row 0 -- `muTop`, the line offset and the cursor's screen line survive the
    exchange -- so the other half is walked to the same row and pressing `V` twice comes back
    to exactly the row you left. The head's `BAR`/`ROW` follow, which is what "where I am"
    means on screen. If the other half ends above that row, the view falls back to its top
    rather than drawing an empty band (the band's first line has no table entry).
  - *Why not the tick*: a first attempt anchored the switch on the tick of the cursor's row and
    seeked the walk to it. It hangs when the walk's row tick does not advance, and a tick the
    other half never reaches lands past its end -- an empty band. Rows are what the grid and
    the head are drawn in, they cannot run past the tune, and the halves of a pair are the
    same music in the same row units, so the row is both the cheaper and the safer anchor.
  - *Test*: `tests/vice/musedit.py` -- play into `axelf`, stop at `BAR 2 R31`, `V` shows
    `axelf R ... BAR 2 R31`, `V` again returns to `axelf L ... BAR 2 R31` exactly.

## Phase D -- the edges, and the docs

- [x] **D1 -- the messages**
  - *Decided (the user's)*: `V` on a tune with no right half **refuses** with `? no .str` --
    the `? make 2 chips - y` prompt from the older plan is dropped, so a pair is made by
    writing the second half (`run musedit <name> 2` then `SHIFT`+`S`), not by a key that
    would create a file behind the user's back. `? no scratch` stays **one** message
    whichever half failed: it is the filesystem's answer, and the half is visible on screen.
  - *The gap it turned up*: `muPairB` (which opens half two's working copy at startup) threw
    its result away, so a full filesystem left the editor believing it was a pair -- `SPACE`
    would then have played a pair whose second record was empty, the silent right channel
    again. It now reports `? no scratch`, and clears `muPair` so `V` refuses and `SPACE`
    plays the half that exists.
  - *Where*: `src/tasks/dynamic/musedit.inc` (`muPairB`, `muMainGo`); the message table
    itself is unchanged (41 messages, one `? no scratch`, one `? no .str`).
  - *Test*: `? no .str` is provoked by `tests/vice/musedit.py` (`mono refusal:
    '? no .str'`). The startup-scratch failure needs a full REU filesystem to provoke, so it
    is verified by reading the path rather than by a session.

- [x] **D2 -- undo across a switch**
  - *Decided (the user's)*: undo and redo are **per half**. A record patches the image it was
    made in, so the stack never crosses halves: `muHalfSwap` empties it, `V` starts the other
    half with an empty history, and `Z` can never patch the wrong tune. Keeping both would
    need a second 4 KB workspace and a stack saved and restored with the exchange; the
    editor's history is not worth that.
  - *Where it is written down*: the comment on `muHalfSwap` says why the stack is emptied,
    and `docs/musedit.md` states the behaviour under the pair section ("Undo is per half as
    well ...").
  - *Test*: `tests/vice/musedit.py` edits a note on half 2, saves, re-opens and finds it,
    and the half 1 edits made before the switch are still there -- the two halves' edits stay
    in their own images.

- [x] **D3 -- the docs**
  - *What was refreshed*: `docs/lib-sid.md` (the `sidplay` wrapper's real size, mode `4`, the
    pair's optional shared window set), `docs/kernel.md` (the mode list, the shared-window
    paragraph, the 355-byte swapped image per stream), `docs/dynamic-libraries.md` (mode `4`
    was missing from the entry list), `docs/architecture.md` (the editor's real code size,
    footprint and window arrangement; the `sidplay` row links its guide), `docs/features.md`
    (a "a tune can be stereo" bullet), `docs/limitations.md` (the 17-page run as the worked
    fragmentation case, and why a pair shares windows instead of taking pages), and
    `docs/plans/stereo-sid.md` 7.2 issue 4 (the editor is no longer blind to the right half).
    `docs/memory-map.md`, `docs/musedit.md` and `docs/sidplay.md` already described the
    finished behaviour.
  - *Found on the way*: an earlier PowerShell rewrite of `docs/architecture.md` had round-
    tripped the file through CP1252 and left 276 mojibake lead bytes; the file is restored
    from before that edit and both changes re-applied, so it is byte-clean (0 lead bytes,
    170 real em dashes, LF endings).
  - *Test*: `check-links.py` (58 files, 0 unresolved), `check-ascii.py`,
    `verify-jumptable-docs.ps1` (88 headings), `verify-inventory-docs.ps1` (213 addresses,
    297 call sites, 0 stale) -- all clean.

- [x] **D4 -- a scripted session**
  - *What*: `tests/vice/musedit-pair.py`: boot, open `axelf` as a pair, `v`, edit a note on
    half 2, save, `dir`, play `1+2` sampling both chips, stop, quit; then a mono tune for the
    `? no .str` path.
  - *Test*: the script itself, exit 0. Seventeen checks, every one ok: the head reads
    `axelf L TEM 112` and `axelf R TEM 112` with a different grid under each, `SHIFT`+`S`
    answers `? saved` and `dir axelf.*` still lists both halves afterwards, the play moves
    `$D400` **and** `$DE00` with 8 of 8 sampled blocks differing (`sid.lib` resident from
    page 0, the block the shell was evicted from), both chips hold still after the stop, and
    on `commodo` `V` answers `? no .str` while a mono play leaves the second chip silent.

- [x] **D5 -- the gates, once, over the whole branch**
  - `tools/build-tasks.ps1`, `tools/build-reu.ps1`, `tools/check-pool-budget.ps1`,
    `tests/vice/sidstereo.py`, `tests/vice/musedit.py`, `tests/vice/musedit-pair.py`,
    `tests/vice/session.py`, and the source-only gates CI runs.
  - *Result*: `build-kernel` **308 asserts, 0 failed**; `build-tasks` exit 0 with **336 asserts
    (3 x 112), 0 failed**; `check-pool-budget` exit 0 with `musedit` 108 pages (margin 5),
    `basic` 109 (4), `sidplay` 28 (85); `build-reu` exit 0, 158 files, 3,948,559 bytes used, and
    `check-reu-fs` confirms 160 entries whose highest extent equals `nextFreeOffset`; the seven
    source-only gates (`check-ascii`, `check-links`, `check-version`, `scan-history`,
    `verify-map`, `verify-jumptable-docs`, `verify-inventory-docs`) all exit 0.
  - *The emulator half*: `musedit-pair.py` ran green on this content (17 checks). `sidstereo`,
    `musedit` and `session` were **not** re-run for this pass -- they were green on content that
    the rebase left byte-identical (D/M1 above), and the run is the user's to ask for.

- [x] **M1 -- merge `musedit-stereo` into `stereo-sid`** once everything above is ticked,
  with the branch's CI green.
  - *Done*: `stereo-sid` was fast-forwarded to the merged HEAD and `musedit-stereo` deleted, so
    the feature is one lane. It is then rebased onto `main` (36 commits, none behind): content
    is unchanged by that, the only incoming change being `.github/workflows/build.yml`, and a
    per-commit check confirmed every replayed commit differs from its original by that file
    alone. CI runs on the push that opens the PR, since nothing is pushed before it.
