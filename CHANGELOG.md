# Changelog

One version string ships in the kernel — `VERSION` in
[`src/kernel/kernel.inc`](src/kernel/kernel.inc), printed by the boot banner and by
`ver` — and every heading below names the string that machine prints. The release
rules (why the string is exactly six characters, how a tag is named, what has to be
in this file) are in
[development.md §5](docs/development.md#the-version-string-tags-and-the-changelog);
[`tools/check-version.py`](tools/check-version.py) is the gate that keeps this file,
the two READMEs and the kernel agreeing.

Latest release: `v1.1pr` — the second preview.

---

## v1.1pr — 2026-12-13 (preview release 2)

Everything since `v1.0-preview-1`: the two-chip player, the editor's pairs, and the
holiday demo with its tune. `ver` prints `v1.1pr`, because the task interface moved
(`TASK_ABI` 4 to 9) and a binary built for the first preview is refused; the binaries
and the image keep their names.

**Two SID chips**

- `sid.lib` plays a `<name>.mus` and its `<name>.str` as a **pair**, one half per chip,
  each with its own play clock (`$4048` for the second), its own `FLG` and its own `MS#`
- one stream is resident and the other waits in a per-stream REU shadow, swapped in for
  its own tick, so both halves stay in step and no task-visible state doubles
- the chip a stream writes is a base it carries, so `$D400` and `$DE00` are the same
  player; `$DF00` is refused, because that is the REU's own register block
- `kSidPlay` takes the mode in `A`: `0` a `.mus` image in RAM, `1` streamed from the REU,
  `2` a **pair** on two chips (a 20-byte config), `3` **mirror** (one stream written to
  both chips), `4` one stream on the second chip alone
- a running pair publishes the second chip's base at `$401E/$401F`, so `kSidHush`,
  `sidrst` and `kill` silence a chip whose player is gone
- a pair may name the **same three windows for both streams**: the player records which
  stream filled each, so a shared set plays identically and costs three pages, not six

**`sidplay`**

- modes `3` (a pair), `4` (the left channel alone), `5` (mirror) and `6` (the right half
  on the second chip), with `? no .str` / `? no sid2` when the machine or the filesystem
  cannot give it what it asked for
- new guide, [`docs/sidplay.md`](docs/sidplay.md), with every argument and mode

**`musedit` on a pair**

- `run musedit <name> 2` opens a tune as a pair, and a `<name>.str` beside a `.mus` makes
  the pair on the next run
- `V` trades halves and keeps the row, so switching and switching back does not lose the
  place; the half on screen is the one the head marks, the one `SPACE` plays and the one
  a save starts from
- one `SHIFT`+`S` writes both halves, a quit warns about both, and undo/redo is per half
- a pair names one three-page window set for the editor, so a play still fits with the
  editor up — the play evicts the shell and takes its 17 pages for `sid.lib`

**The holiday demo, and a new tune**

- `run hnydemo`: a multicolour tree revealed a row a frame, colour-changing lights,
  asterisk snowfall drawn through `kGfxChar` under the kernel's XOR pixel op, and
  "Season's Greetings" across the bottom two rows
- it plays `fuguegm` — J. S. Bach's Fugue in G minor (BWV 578), six voices, SID by
  James E. Grant — as a pair, one half per chip, from a thread child
- `music/fuguegm.mus` and `.str` join the image, credited in `NOTICE`; sixteen tunes
  ship now, three of them pairs

**Tools, tests and the build**

- `tools/sid-trace.py`: a tick-aligned register trace, the oracle the mono output is
  compared against
- `tests/vice/sidstereo.py` (the two-chip player) and `tests/vice/musedit-pair.py` (the
  editor on a pair, seventeen checks), both exiting non-zero on a failure
- `tools/build-kernel.ps1` rewrites the call-count numbers and verifies again, so a new
  call site can never stop a local build; CI's own gate still fails a push that skipped it
- `hnydemo` is single-instance, because it holds `sid.lib`

---

## v1.0pr — 2026-12-12 (preview release)

Everything since `v1.0-beta9`: the Performance and Space plan landed whole, then sprite
multiplexing and the read-only filesystem check on top of it. Package and run as before
— the binaries are the same names, the image is the same shape.

**Scheduler and speed**

- a task that switches to itself is no longer saved and restored
- any-key waits check for a key before scanning the keyboard
- no status poll after the scheduler's fixed-size REU transfers
- glyphs are DMA'd straight from the font into the screen
- input waits and key waits block instead of polling
- `BRK` kills the faulting task, and RUN/STOP+RESTORE breaks the focused task

**Libraries**

- the twenty-three cold stubs are one generic stub, which frees 42 call slots
- `filesys.lib` splits into `fsread.lib` (read half) and `fswrite.lib` (write half),
  so a task that only reads does not hold the write half
- `joy.lib` (either control port) and `screen.lib` (the surface calls a command needs)
- the interactive line editor moves into `string.lib`

**Space and the pool**

- twenty task slots instead of twenty-four
- the per-task `readStr` state moves into the kArg DMA shadow; `taskStackReuLo/Hi`
  is gone
- the shell's own messages move into the REU as a file (`shell.msg`), a slot at a
  time
- the eight sprite slots consolidate into one run at `$0200-$03FF`
- the kernel layout is repacked, and the REU address space is re-partitioned

**Display**

- a per-task frame hook: a task's own code, run from the NMI once per displayed frame
  and again at each raster line it asks for
- raster splits through a CIA #2 timer B, with the line converted to a count against
  the beam's own position
- the sprite commit and the frame counter move into the NMI
- **sprite multiplexing** — `sprmult.lib`: sixteen virtual sprites on the VIC's eight
  hardware slots, sorted, split into parts and re-parked down the screen at scheduled
  splits; demo `run sprmult`
- sprite state (shadow, sheet records, frame indices) is per task and handed over with
  the display, so two sprite tasks coexist
- a per-task fine scroll, applied below the picture once a frame; demos `run ticker`
  and `run pan`
- colour-bar demo `run bars`, from 17 splits a frame

**Loader and tasks**

- `TASK_ABI`: the task header carries an interface version, and a task built for
  another version is refused with error 14 (`? built for another gordonOS`)
- `compact check`: a read-only filesystem walk that reports the file and deleted-slot
  counts and the bytes `compact` would reclaim, naming the bad slot if the directory
  is inconsistent

**Fixed**

- `compact` keeps the font record valid, so `setfont` still works after a compaction
- a newly loaded task can no longer be woken before the loader has finished with it
- drawing to a background surface no longer corrupts it
- `granim` and `grview` stop loading `gfx.lib` without calling it
- `edit` declares the `string.lib` it calls
- a half-typed shell line no longer survives switching screens

**Tests, CI and docs**

- CI builds the kernel and the tasks, and runs the source-only gates on every push
- py65 functional tests of the kernel's routines, and a VICE suite driven over the
  binary monitor
- the architecture reference, the library references, the programmer's guide,
  `limitations.md` and `writing-relocatable-tasks.md` are checked against the built
  tree

---

## Release history

The betas all printed the same string, `v1.0bt`, so the tag is what told one beta from
another. From `v1.0-preview-1` on, the string the machine prints carries the stage too,
so the tag and the banner agree.

| Tag | Date | What it was |
|---|---|---|
| `v1.0-beta` | 2026-10-17 | the first tagged build — `GordonOS v1.0 beta` |
| `v1.0-beta2` | 2026-11-14 | the editor's stream, and the tune-corpus work |
| `v1.0-beta3` | 2026-11-15 | the flood fill tests its surface once per call, not once per pixel |
| `v1.0-beta4` | 2026-11-22 | musedit, optimised |
| `v1.0-beta5` | 2026-11-22 | a per-task REU workspace, and a block IPC path in `ipc.lib` |
| `v1.0-beta6` | 2026-11-22 | a voice's `HLT` is a boundary, so commands can be written there |
| `v1.0-beta7` | 2026-11-22 | dotted lengths, note entry and the 64th's mark |
| `v1.0-beta8` | 2026-11-22 | a freshly seeded REU image |
| `v1.0-beta9` | 2026-11-26 | a freshly seeded REU image |
| `v1.0-preview-1` | 2026-12-12 | the first preview: the Performance and Space plan, sprite multiplexing, the frame service and `compact check`; `ver` prints `v1.0pr` |
| `v1.1-preview-1` | 2026-12-13 | the two-chip player (`sid.lib` pairs, `sidplay` modes, `musedit` on a pair) and the holiday demo with `fuguegm`; `ver` prints `v1.1pr` |

Before `v1.0-beta` the project carried no tags.
