# Two-SID (stereo) player support -- implementation plan

Implementation plan for playing a Sidplayer **`.mus` + `.str` pair** on a machine with
two SID chips. The library comes first, then a player task that demonstrates it.

`musedit` is deliberately **out of scope** (section 2).

---

## 1. What "done" means

1. `sid.lib` can drive **two independent three-voice streams**, one per SID chip, and
   every existing single-chip caller keeps its current behaviour byte for byte.
2. `sidplay` demonstrates it: `run sidplay axelf` plays `axelf.mus` on `$D400` and
   `axelf.str` on the second chip.
3. The VICE two-SID configuration is documented and wired into every launch path, so
   a session is reproducible from a clean install.
4. All gates, tests and the pool budget stay green; the library stays inside the
   pool-cost envelope measured in section 9.

Acceptance evidence is register-level, not "it made a noise" (section 13).

### 1.1 Already in place on this branch

- `tools/build-reu.ps1` seeds `music/*.str` beside `music/*.mus` (so a fresh image
  carries both channels of a stereo tune).
- `music/axelf.mus` + `music/axelf.str`, byte-identical to the CGSC pair, is the first
  two-chip sample.
- `reference/stereo-sid/` holds the original Stereo Player / Stereo Editor / SID Tuner
  binaries, disassemblies and manuals, for behaviour questions.

Nothing in this plan needs those redone; they are the inputs.

---

## 2. Scope

**In scope**

- `sid.lib` (the library): two streams, two chips, backward-compatible API.
- The second chip's base address as a caller parameter.
- `kSidPlay` dual mode, `kSidHush` covering both chips, `sidrst` silencing both.
- The published second-chip base, so that reset and `sidrst` can find it.
- `sidplay`: auto-pairing a `.str`, dual streaming path.
- VICE configuration: the flags, and every place this repo launches the emulator.
- Docs, gates, a scripted VICE test.

**Out of scope (decided, not forgotten)**

- `musedit`: the two-line grid, the right-channel playhead, 6-lane editing, its
  window count and its pool margin. Its own plan comes next.
- A separate `sidstr.lib`. Rejected in section 3.
- The Stereo Editor's *stereo/extended-stereo* note-mapping modes. What we implement
  is **6-voice = two independent 3-voice streams** (the Stereo Player's "6 voice"
  mode), which is exactly what `.mus` + `.str` means.
- `.wds` files and the Stereo Editor's own patch format.
- Real-hardware validation on a C64 Ultimate (a follow-up, section 14.9).

---

## 3. Decision: upgrade `sid.lib`, do not add a second library

### 3.1 The measured cost of each shape

`sid.lib` today: **3,629 B of code+data in 15 pool pages** (3,840 B), **211 B spare**
before page 16. Pool page = 256 B, pool = 113 pages.

| Shape | New code | New static data | Library pages | Note |
|---|---|---|---|---|
| Mirror one stream to both chips | ~150-200 B | ~10 B | 15 (+0) | cannot play `.str` |
| **One core, second stream state swapped through the REU** | **~250-450 B** | **0** | **16-17 (+1/+2)** | **recommended** |
| One core, second state in RAM | ~250-450 B | +364 B | 18 (+3) | simpler, one more page |
| 6-voice single-pass rewrite | ~400-800 B | +~360 B | 18-20 (+3/+5) | touches gated timing paths |
| Duplicate the whole player (`stereo.mod` model) | +3.3-3.6 KB | - | 28-29 (+13/14) | does not fit `musedit` |

The tier boundaries matter more than the estimate:

| Library pages | Bytes | New code it buys | Global pool cost |
|---|---|---|---|
| 16 | 4,096 | **467 B** | +1 page (256 B, 0.9%) |
| 17 | 4,352 | **723 B** | +2 pages (512 B, 1.8%) |
| 18 | 4,608 | 979 B | +3 pages |

### 3.2 Why option 1 (one library)

- **One shared copy.** The library's pages are allocated once however many tasks
  declare `LIB_SID`; the increase is 1-2 pages for the whole system.
- **No ABI churn.** `LIB_SID` (5), `LIB_CALLS` (84), `LIB_CALLS_USED` (54), the
  `libMask` bit and both existing call entries stay exactly as they are.
- **No second body.** The player is 3.6 KB of delicate, gated code; a second copy
  would have to be maintained in step with `docs/lib-sid.md` and the musedit walk.
- **A task cannot hold both libraries.** `libMask` is a *lifetime* declaration, so a
  task that wants mono and dual would need both libraries loaded at once. A dual
  library must therefore contain the mono path anyway -- which is option 1 under a
  different file name.
- The only thing option 2 buys is 1-2 pages for the four mono-only task rows, which
  have 60+ pages of margin. Not worth a second id, build row, doc and gate.

### 3.3 Growth target

**Budget 467 B (16 pages).** The work items in section 6 add up to roughly 240-280 B,
so 16 pages is the expected outcome; 17 is the fallback if the dispatch and swap code
grows. Anything that needs more than 723 B is a design change, not an estimate error.

---

## 4. Hardware model

| | Address | Notes |
|---|---|---|
| Chip 1 | `$D400-$D41F` | fixed, as today |
| Chip 2 | caller-supplied base | 32-byte block at `base+$00..$1F` |

- **`$DF00` is not available on GordonOS.** `$DF00-$DF0A` are the REU registers
  (memory map), and the boot halts without an REU. VICE lists `$DF00` as a legal
  second-SID base; we must not use it.
- Practical bases: **`$DE00`** (VICE's default, SID Symphony, the address the Stereo
  Player and Stereo Editor target) and VICE's `$D420-$D4E0`, `$D500-$D7E0`,
  `$DE00-$DFE0` values (note the `$xxF0` slot is not offered in any page).
- **The base is 16-bit, not a page.** `$D420` is not page-aligned, so the base is
  kept as a lo/hi pair. `base_lo` is a multiple of `$20` and every register offset is
  `<= $1F`, so `base_lo + offset` never carries: the hi byte is constant per stream.
- `$DE00-$DEFF` is the cartridge I/O area and GordonOS maps no cartridge, so a write
  there on a machine *without* a second SID goes nowhere -- which matters for the mono
  fallback. (The memory map notes that some REU hardware revisions decode part of
  this range; the emulated REU and the 1764/1750 decode only `$DF00-$DF0F`.)
- The SID's registers are write-only; only `$D41B` (OSC3) and `$D41C` (ENV3) reflect
  the chip, and only after it has been driven. **The caller therefore states the base;
  the library does not probe.** A best-effort probe is a possible later addition, not
  part of this plan.

---

## 5. VICE configuration for two SIDs

### 5.1 Verified facts (GTK3VICE 3.10, installed `doc/vice.pdf`)

- `SidStereo` / **`-sidextra <n>`**: the number of **extra** chips. `-sidextra 1` =
  2 chips total (0 off ... 7).
- `Sid2AddressStart` / **`-sid2address <base>`**: the second chip's base.
  **The default is `$DE00`** (manual, SID settings). Legal x64sc values:
  `$D420, $D440, ... $D7E0, $DE00, $DE20, ... $DFE0`.
- `SidModel` applies to **all** chips; 3.10 documents no per-chip model resource.
  (This machine has `SidModel=2`, i.e. 8580 + digiboost, for both.)
- Sound output defaults to `SoundOutput=0`, "system decides", which is stereo when a
  stereo SID is present. `-soundoutput 2` forces it if a test needs it.
- The manual's own SID section names *"Stereo SID Player" by Mark Dickenson* as the
  software this second-SID mapping exists for -- the same program family our
  `.mus`/`.str` format comes from.

### 5.2 The command line

```
x64sc -sidextra 1 -sid2address 0xde00 [everything else] build/gordon-os.prg
```

`-sidextra` and `-sid2address` **must come before the PRG**: VICE reads anything after
the autostart image as a program argument and aborts with
`Extra arguments on command-line`.

A mono machine (for the "no second chip" tests) is the same line with
`-sidextra 0`.

### 5.3 Where the flags go (five launch sites)

| Site | What it is | Change |
|---|---|---|
| `.vscode/launch.json` | the four VS64 "vice" configurations (F5/launch) | add the two flags to each `args` string |
| `tools/launch-vice.ps1` | the launcher the F5 *tasks* run (line ~94) | add to the command line; add a **`-NoSecondSid`** switch that emits `-sidextra 0` |
| `tools/shots.py` | `launch()`, the automated screenshot/driver path | add the flags to `cmd`, plus a `stereo=False` parameter that selects `-sidextra 0` |
| `tools/vice-drive.py` | its own `cmd_launch` builder | pass the flags through (it already builds its full line) |
| `tests/vice/vicetest.py` | the scripted-session harness | pass them as `extra_vice_args=(...)` from the new `tests/vice/sidstereo.py` |

### 5.4 Why explicit flags, not the user's settings

`%APPDATA%\vice\vice.ini` on this machine already contains `SidStereo=1` (and no
`Sid2AddressStart`, so the `$DE00` default applies), so the interactive F5 sessions
here are two-SID already. That is **user state, not repo state**:

- a fresh install has no such setting;
- `tests/vice/vicetest.py` deliberately boots under a scratch config, so the user's
  `vice.ini` does **not** apply to the scripted sessions.

Both reasons are why the flags must be in the repo, not assumed.

### 5.5 Documented in

`docs/quick-start.md` (how to run a stereo session) and `docs/development.md` (the
flags and the `-NoSecondSid` switch).

---

## 6. Library design

### 6.1 What belongs to a stream

The player is written as one singleton: state lives in the library's own data, in a
contiguous run that starts at `SID_STATUS`. Measured from `tools/assemble-tasks.sym`
and the declaration order in `src/libs/sidplay.inc`:

| Region | Labels | Bytes | Swapped? |
|---|---|---|---|
| Work memory | `SID_STATUS` ... `WorkPhraseUnknown` | **344** | **yes** |
| Caller transpose | `DataPitchOct`, `DataPitchSemi` | 2 | no -- one call's transpose, shared |
| Machine detection | `DataVideoStd` | 1 | no -- a machine property |
| Stream block | `StreamMode` ... `VolMask` | **20** | **yes** |
| Read-only tables | `DataNoteFreq*`, `DataTempoTable`, `DataMinCallStack`, `DataVoiceBitMask`, `DataHalfStepsFromC*`, `AuxRoutineAddrLoHi`, ... | ~600 | no -- shared, identical for both streams |

**Per-stream state = 364 B in two runs** (344 B, then 20 B). Everything else is
constant and stays shared.

Two rules follow, and both must be enforced by `.assert`s, not by comments:

- The swap size is written `sidStateEnd - SID_STATUS` and
  `sidStreamBlockEnd - StreamMode`, never as a literal.
- **A new mutable byte added anywhere below `sidStateEnd` automatically joins the
  swap.** A new mutable byte added *outside* it (next to the transposes) does not --
  so the rule is: mutable per-tune state goes inside the work block or the stream
  block, and nothing else may be added between them.

`SID_STATUS`'s voice-enable bits (0-2) are the "song still playing" test today
(`SID_STATUS & 7`); a pair is finished when **both** streams report zero.

### 6.2 Residency: one shadow, alternating

The idle stream's 364 B lives in a fixed REU slot:

```
SID_SHADOW = $F94000      ; 512 B, bank $F9 offset $4000
```

That address is in the 48 KB slack between the end of the 20-slot per-task workspace
(`$F80000-$F93FFF`) and the top of the bank (see the memory map), so nothing else
claims it. It is **outside** `clearSlotWorkspace`'s 4 KB per-slot region, and it is
not zeroed at spawn or at warm boot: the library must **never read it before writing
it** (see the init order below).

Only **one** shadow is needed, because residency alternates:

```
jiffy N:   tick resident A ; save A -> shadow ; load B <- shadow ; tick B
           (B is now resident)
jiffy N+1: tick resident B ; save B -> shadow ; load A <- shadow ; tick A
```

One save and one load per jiffy -- 728 B of DMA, four `kReuToC64`/`kReuFromC64`
calls, about **900 cycles** including call setup. (Both transfers are well under the
1 KB piece limit, so each is one halt.) The page refills the streams already do
(`StreamPage`/`StreamValid`, up to ~400 cycles per voice) are unchanged and per
stream; a jiffy in which both streams cross a page costs two of them.

Nothing is re-fetched on a swap: each stream's three 256-byte windows are the
**caller's** pages and are not part of the swapped state -- only their addresses and
`StreamValid` flags are.

**If a tick overruns the jiffy the song simply plays slower**, because the play loop
sleeps *after* its work; both streams are ticked in the same iteration, so they stay
in step with each other. This is why the doubled tick cost is not a correctness risk.

### 6.3 Init order (the shadow is written before it is read)

1. `sidInitSong` for the **left** stream into the live state (chip base = `$D400`).
2. Save the live state to `SID_SHADOW`.
3. `sidInitSong` for the **right** stream into the live state (chip base = the
   caller's, e.g. `$DE00`).
4. First jiffy: tick the resident (right) stream; swap; tick the left stream -- which
   is the copy taken in step 2.

From step 2 onwards the shadow always holds a valid save, so a cold or dirty REU
image cannot leak into the music. (A warm reboot does not have to clear it; the first
dual play overwrites it before any read.)

The nine scratch bytes (`$02-$0A`) are **zeroed on every swap**, so a stream never
inherits the other's transient scratch. They are documented as transient *within* a
tick, so zeroing between ticks is always safe. The two new base bytes (`$0B/$0C`) are
loaded from the state that was just restored, not zeroed.

### 6.4 The chip base in the player

Today every register access is either an absolute `$D4xx` or the per-voice pointer
built from `lda #$d4`. The full inventory:

| Kind | Sites | Today |
|---|---|---|
| voice control | `SID.voice1/2/3Control` | 3 absolute stores |
| voice frequency hi | `SID.voice1/2/3FrequencyHi` | 3 absolute stores |
| filter | `filterCutoffLo/Hi`, `filterResonanceControl`, `filterVolumeAndFilter` | 4 absolute stores |
| OSC3/ENV3 reads | `lda $d41b`, `lda $d41c` | 2 absolute loads |
| per-voice pointer | `lda #$d4` in `sidTick` and `sidInitSong` | 2 immediate loads |

**Approach: a chip base in the player's zero page, and every absolute access becomes
`(zp),y`.**

- The ZP window grows from **9 to 11 bytes** (`$02-$0C`): the two new bytes hold the
  chip base (lo, hi). Every declarer's header changes one constant
  (`SID_ZP_LEN 9 -> 11`): `src/tasks/dynamic/sidplay.asm`, `godzi.asm` (the music
  child's window), `gortris.asm` (the music thread's window), `grknoid.asm`,
  `musedit.asm`/`musedit.inc`.
- Writes become `ldy #off / sta (base),y` (+2 B per site, 11 sites = **+22 B**);
  reads become `ldy #$1b / lda (base),y` (+2 B each).
- The per-voice pointer is computed as `base_lo + 7*voice` with `base_hi` from the
  state -- the same shape as today, one load wider.

**The real cost of this route is documentation, not code.** The window `$02-$0A`
(base 2, length 9) is quoted in eight documents -- `docs/lib-sid.md`,
`docs/dynamic-libraries.md`, `docs/kernel.md`, `docs/programmers-guide.md`,
`docs/quick-start.md`, `docs/tutorial.md`, `docs/writing-relocatable-tasks.md`,
`docs/gortris.md`, `docs/grknoid.md` -- and in five task headers. That is a mechanical
but real sweep, and it must land in the same commit as the code. `docs/bugs.md` is
history and is not edited.

Two alternatives, both costed:

| Alternative | Cost | Why not |
|---|---|---|
| Build the base into the existing `$06/$07` pointer before each affected site | ~44 B of code instead of ~22 B, and every output site five bytes longer | no ZP or doc change; still fits, but the output stage stops being uniform |
| Patch the operand bytes of the 11 absolute sites at stream select | ~50-60 B of code (lo and hi byte per site, because `$D420` moves the low byte too) | **the library's code is shared by every declaring task**; a mutable operand there is global state in the one place it must not be. Also invisible to a diff and to the assembler |

The ZP route is recommended: it is the only one where the chip base is ordinary
per-stream state with a compile-time-checked home (`(zp),y`, caught by
`check-zp-indirect.ps1` if written wrong).

### 6.5 Tick, hush, stop

- `sidTick` (the one-jiffy body) is split so a wrapper can drive it twice:
  `sidTickOne` = today's body, `sidTickDual` = tick, swap, tick.
  **Read `sidTick`'s entry/exit contract before touching it** -- it is the most
  delicate edit in this plan, and its tail must stay a plain `rts` to the play loop.
- `sidHush` must silence **both** chips (all six voices), because a caller of
  `kSidHush` expects silence and a half-hushed pair is a bug. The library keeps the
  last configured second-chip base for this, even after the player stops.
- `kSidHush`/`kSidPlay` ownership stays a **single** owner (`sidOwner`/`sidStop`):
  one task owns both chips.
- `sidrst` (a 1-page `.com` that zeroes `$D400-$D418`) must also zero the second
  chip, or a killed stereo tune leaves it sounding. It learns the base from the
  published byte pair in 6.6 and adds ~20 B (`margin 112`, so no budget question).
- A task killed while playing leaves the second chip sounding until `sidrst`, exactly
  as a mono player leaves chip 1 sounding today. Behaviour parity, not a regression.

### 6.6 Publishing the second chip's base

`$401E-$401F` is the last free pair in the kernel data block (`src/main.asm`,
`SID_POS_BLOCK` is `$4015-$401C` and `tickCount` is `$401D`):

```
sidChip2Lo = $401E        ; 0,0 = no second chip in use
sidChip2Hi = $401F
```

- The library writes it when a dual play starts and clears it when the play ends.
- `sidrst` reads it and zeroes `base+$00..$18` when it is non-zero.
- A viewer (the demo, and later musedit) can read it to know which chip to watch.
- Both bytes are added to `src/tasks/kernel-data.inc` for task builds and pinned with
  `.assert`s in `src/main.asm` beside the SID position block.

No new kernel *code* and no `main.asm` free-run accounting: the two bytes are already
free. (A full second 8-byte position block for the right channel is a musedit-time
decision; today the right channel's progress is visible directly in its SID
registers, which is better evidence anyway.)

### 6.7 The API: `A = 2` on `kSidPlay`

`kSidPlay` currently selects its input with `A`:

| `A` | Meaning |
|---|---|
| 0 | `kPtr` = `.mus` image in RAM (mono) |
| **1** | `kPtr` = 9-byte config block, tune streamed from the REU (mono) |
| **2** | **`kPtr` = 20-byte config block, a pair streamed from the REU (dual)** |
| 3+ | **refused (`C = 1`)** -- today they silently take the RAM path |

The 20-byte block for `A = 2`:

```
+0  +1  +2    left  file FS offset (lo, mid, hi)   -- kReuFindFile's 24-bit result
+3  +4  +5    right file FS offset (lo, mid, hi)
+6  +7       second chip base (lo, hi)             -- e.g. $00,$de for $DE00
+8  +9       left  voice 1 window (lo, hi)         -- page-aligned, 256 B each
+10 +11      left  voice 2 window
+12 +13      left  voice 3 window
+14 +15      right voice 1 window
+16 +17      right voice 2 window
+18 +19      right voice 3 window
```

`kArg+0..+5` keep their meaning (delay, repeats, transpose octaves, transpose
semitones, start jiffies), so a dual play is started exactly like a mono one. Both
streams share the transpose (a `.str` that needs its own octave is a later feature).

Return convention is `kSidPlay`'s: `C = 1` when refused (another task owns the SID, or
the config is malformed -- an unaligned window, a base whose low byte is not a
multiple of `$20`, or a base in the REU's `$DF` page). Dual has **no RAM mode**: the
pair is always streamed, per the rule that a `.str` is read from the REU like the mono
streamed path.

### 6.8 Why `A = 2` and not a new call entry

The library call table is **positional**: `libEntryCount[]` is summed in library-id
order, so a call row inserted for `sid.lib` (index 33, before `ipc.lib`) would
**renumber every library call after it** -- `kIpcPost` 33 -> 34, sprite 35-38 ->
36-39, mouse 39 -> 40, fsread 40-42 -> 41-43, joy 43 -> 44, screen 44-48 -> 45-49,
sprmult 49-53 -> 50-54 -- and every inventory doc with them. A new `A` value costs a
dozen bytes of dispatch and nothing else. `LIB_CALLS_USED` stays 54, the `$FF9A`
pocket stays free, and no task is rebuilt for the renumbering.

The one thing this trades away is the "only exactly 1 is a stream" safety net, so
`A >= 3` must **refuse** instead of silently taking the RAM path. That is a small
behaviour change and a strictly safer one; it goes in `docs/lib-sid.md` with the mode
table.

---

## 7. The `sidplay` task

### 7.1 Command line (extended, backward compatible)

```
run sidplay <name> [delay] [repeats] [transpose] [mode]
```

| `mode` | Meaning |
|---|---|
| 0 (default) | **auto**: if `<name>.str` exists in the FS, play the pair; otherwise today's size-based choice (RAM <= 3 pages, else streamed) |
| 1 | mono, streamed (as today) |
| 2 | mono, RAM buffer (as today) |
| 3 | dual, fail if there is no `<name>.str` |
| 4 | mono even though a `.str` exists |

### 7.2 Finding the pair

- `<name>.mus` is required; `<name>.str` is optional (auto and forced-mono paths).
- `kReuFindFile` clobbers `kPtr`/`kArg`, so the first offset is parked in the
  instance data while the second file is looked up (the existing pattern).
- The wrapper appends `.mus` to the typed name exactly as today, and appends `.str`
  from a second, separate buffer.

### 7.3 The dual path

1. Six page-aligned 256-byte windows via `kMalloc` (6 pages).
2. Build the 20-byte config in the instance data (data size grows `27 -> 38`).
3. `kSidPlay` with `A = 2`.
4. Free the windows on return, and the tune buffer if the mono path allocated one.

The instance data has no pool cost (it comes from `dataHeap`), so only the six
windows are charged.

### 7.4 Failure paths

Existing `spFailTune` / `spFailMem` / `spFailPlayer` cover most cases. Add:

- `? no .str` for `mode 3` without a right channel;
- `? no sid2` when the library refuses a dual config (C = 1) -- that is the
  "graceful refusal" for a machine with no second chip.

If the auto path finds a `.str` but the library refuses the dual config, the wrapper
**falls back to the mono streamed path** and plays the left channel rather than
playing nothing. That is the "gracefully degrade" behaviour; it is one branch and it
must be documented.

### 7.5 Footprint

`run sidplay axelf` (dual): code 3 -> 4 pages (config builder and dual branch),
`sid.lib` 16-17, windows 6 = **26-27 pages** of 113. `tetris` (mono) is unchanged at
21-23.

`tools/check-pool-budget.ps1` gains `$LiveMallocFixed['sidplay'] = 6` (today 3); the
`$LiveLazy` row is unchanged.

---

## 8. Optional visible demo (`sidstereo`)

Only if a visual demonstration is wanted before `musedit`:

- a task that takes the display and draws two columns, each with its three voices'
  gate bits (`WorkVc*Control`), the song jiffies, and which chip it is writing;
- ~2 code pages + 6 windows + library = 25-27 pages;
- it gives a screenshot for the guide and makes manual verification trivial.

It shares the wrapper logic with `sidplay`; if the duplication is unwelcome, the demo
is a mode of `sidplay` (`mode 5`) that allocates a screen instead. Decision pending
(section 16).

---

## 9. Pool budget (all measured from `tools/check-pool-budget.ps1`)

Library 16 pages (+1) / 17 pages (+2); global cost 256 / 512 B of 28,928 B.

| Task | Today | 16 pages | 17 pages | Margin at 17 |
|---|---|---|---|---|
| `sidplay` mono | 21 | 22 | 23 | 90 |
| `sidplay` dual | - | 26 | 27 | 86 |
| `godzi` | 24 | 25 | 26 | 87 |
| `grknoid` | 46 | 47 | 48 | 65 |
| `gortris` | 51 | 52 | 53 | 60 |
| `musedit` (out of scope, listed for the budget) | 103 | 104 | 105 | 8 |

Nothing else declares `LIB_SID`. `sidrst` does not load the library (it pokes
registers), so its footprint is unchanged apart from the ~20 B of code.

---

## 10. File-by-file change list

### Kernel data

| File | Change |
|---|---|
| `src/main.asm` | `sidChip2Lo/Hi` labels at `$401E/$401F` with `.assert`s beside the SID block |
| `src/tasks/kernel-data.inc` | the same two aliases for task builds |
| `src/main.asm` | no call-table change; the comment in the `$FF9A` pocket stays true |

### Library

| File | Change |
|---|---|
| `src/libs/sidplay.inc` | base-relative output stage; `sidTickOne`; dual tick and swap; hush both; init per chip; header comment (window 9 -> 11, state table, shadow address) |
| `src/libs/sid.asm` | `A = 2` dispatch and 20-byte config validation; second-chip state; publish/clear `$401E/$401F`; header comment (modes, ZP, cost) |

### Task

| File | Change |
|---|---|
| `src/tasks/dynamic/sidplay.asm` | `SID_ZP_LEN 11`; `mode` 0/1/2/3/4; `.str` lookup; 20-byte config; six windows; fallback; data size 27 -> 38 |
| `src/tasks/cmd/sidrst.inc` (the body `sidrst.asm` carries) | zero the second chip when `$401E/$401F` is non-zero |
| `src/tasks/dynamic/godzi.asm` | music-child ZP length 9 -> 11 |
| `src/tasks/dynamic/gortris.asm` | music-thread ZP length 9 -> 11 |
| `src/tasks/dynamic/grknoid.asm` | music-child ZP length 9 -> 11 |
| `src/tasks/dynamic/musedit.asm` / `musedit.inc` | player-child ZP length 9 -> 11 (mono behaviour unchanged) |

### Tools

| File | Change |
|---|---|
| `.vscode/launch.json` | `-sidextra 1 -sid2address 0xde00` in the four REU configurations |
| `tools/launch-vice.ps1` | the flags, plus `-NoSecondSid` |
| `tools/shots.py` | the flags, plus a `stereo` parameter |
| `tools/vice-drive.py` | pass the flags |
| `tools/check-pool-budget.ps1` | `$LiveMallocFixed['sidplay'] = 6` |
| `tools/check-zp-indirect.ps1` | no change, but run it: it is the gate that catches a `(zp),x` written where `(zp),y` was meant |
| `tests/vice/sidstereo.py` | **new** scripted session (section 13.3) |

### Docs

| File | Change |
|---|---|
| `docs/lib-sid.md` | modes table (`A = 0/1/2`, 3+ refused); two-chip section (state table, swap, shadow, init order, base rules, hush, `sidrst`, limits); ZP window 9 -> 11 (two places); the 20-byte config |
| `docs/kernel.md` | the `kSidPlay` entry: the mode table and the ZP `$02-$0A` note (line ~596) |
| `docs/dynamic-libraries.md` | the `sid.lib` row's "ZP `$02-$0A`" (two places) and a sentence on the second chip |
| `docs/programmers-guide.md` | the ZP window in three places (`$02-$0A`, len 9) |
| `docs/quick-start.md` | running a two-SID session in VICE; the ZP window mention |
| `docs/tutorial.md`, `docs/writing-relocatable-tasks.md` | the ZP window mention |
| `docs/gortris.md`, `docs/grknoid.md` | each states the music child's window |
| `docs/development.md` | the flags, the `-NoSecondSid` switch, the new test session |
| `docs/memory-map.md` | `$F94000-$F941FF` shadow; `$401E-$401F`; `$DE00` as the second SID |
| `docs/features.md`, `docs/limitations.md` | one line each: two-SID playback, second chip at a caller-specified base, `$DF00` unavailable |
| `NOTICE` | only if any code is copied verbatim from `reference/stereo-sid/` (the plan does not require it -- the design is ours, the format is already credited) |

`docs/bugs.md` is the bug record and is **not** edited for a window change.

Run `git add docs/plans/stereo-sid.md` **before** `check-links.py`: it validates the
files git knows about.

---

## 11. Gates and tests

Run in this order (the first eight are seconds each):

```
pwsh -File tools/check-fs-offsets.ps1
pwsh -File tools/check-lib-ids.ps1
pwsh -File tools/check-zp-indirect.ps1
python tools/check-zp-map.py
pwsh -File tools/check-header-offsets.ps1
pwsh -File tools/gen-task-asm.ps1 -Check
pwsh -File tools/verify-jumptable-docs.ps1
pwsh -File tools/verify-inventory-docs.ps1
python tools/check-version.py
python tools/check-lib-declares.py
python tools/check-ascii.py
python tools/check-links.py
pwsh -File tools/check-pool-budget.ps1
pwsh -File tools/build-tasks.ps1          # also runs the pool gate
pwsh -File tools/build-kernel.ps1         # kernel data changed
pwsh -File tools/build-reu.ps1            # seeds the rebuilt lib + task
python tests/run_py65.py
pwsh -File tools/verify-map.ps1
python tools/measure-cycles.py --max
```

New tests worth adding:

1. **Mono regression, byte exact.** Before the change, boot `sidplay tetris` with
   VICE `-sounddev dump -soundarg temp/mono-before.wav` for a fixed wall time; after
   the change, the same run to `temp/mono-after.wav`. The register writes must be
   identical, so the two dumps must be identical. If they differ, find the first
   differing sample and correlate it with a jiffy boundary before assuming a bug.
2. **The host model still agrees with the player.** `python tools/mus-sim.py
   music/axelf.mus --walk 20` and `... axelf.str --walk 20` give the expected per-voice
   lines; the C64 walk (readable from `SID_POS_BLOCK`) must match the left stream.
3. **Scripted session** `tests/vice/sidstereo.py` (section 13.3).

---

## 12. Docs of record

- `docs/lib-sid.md` is the library's contract; it must state the two-chip behaviour,
  the shadow address and the state table, in the present tense.
- `docs/bugs.md` is the only place a bug and its fix are written down; this plan does
  not reference it and neither should the code.
- The published guide set does not include `docs/plans/`; nothing here ships.

---

## 13. VICE verification

**Rule 20 applies: no emulator launch without the user's yes for that launch.**

### 13.1 Manual, interactive

```
python tools/vice-drive.py launch        # visible, with -sidextra 1 -sid2address 0xde00
python tools/vice-drive.py text          # shell prompt, frameCount advancing
python tools/vice-drive.py type "run sidplay axelf 1 0"
```

`repeats = 0` loops forever so the machine can be sampled at leisure.

### 13.2 Register evidence (the objective test)

```
n, left  = m.mem_get(0xD400, 0x19)     # 25 registers
n, right = m.mem_get(0xDE00, 0x19)
```

Sample three times a second apart, with `m.resume()` between samples, and require:

| Check | Why |
|---|---|
| `left` and `right` both change between samples | both streams are running |
| `left != right` in at least one voice's frequency and control bytes | the streams are **independent**, not mirrored |
| `left[0x18]` and `right[0x18]` non-zero | each chip has its volume set |
| voice gates go 0 at different times (axelf's two files are 2,138 and 2,678 B) | each stream keeps its own song clock |
| `$4015-$401C` advances; `$401E/$401F` = `$00,$DE` | the published block and the published base agree |
| after `kill <slot>`, both blocks go silent within a jiffy and `$401E/$401F` clear | `sidHush`/`sidrst` cover both chips |

Then repeat with `-sid2address 0xd420` and require the writes at `$D424..$D43F`
(note: the base is `$D420`, so the block is `$D420-$D43F`, and `base_lo + 4 = $24`):
that is what proves the base is a real parameter and not a hardcoded `$DE`.

### 13.3 Scripted session `tests/vice/sidstereo.py`

Built on `tests/vice/vicetest.py` (which boots a scratch config, so the flags must be
passed as `extra_vice_args=("-sidextra", "1", "-sid2address", "0xde00")`):

1. boot to the shell;
2. `run sidplay axelf 1 0`;
3. install a frame hook that samples the two SID blocks once a frame and counts
   changes;
4. assert both changed, that they differ, and that `$401E/$401F` is `$00,$DE`;
5. `kill` the task, assert both blocks are silent;
6. assert the screen never printed `? no player` / `? no .str`.

A second run with `-sidextra 0` asserts the graceful path: `mode 3` says `? no sid2`
and `mode 0` still plays the left channel.

---

## 14. Risks and landmines

1. **`sidTick` restructuring.** Its tail returns to the play loop; the dual wrapper
   must call it twice without breaking that frame. Read it before editing; keep the
   mono path calling the same `sidTickOne` so its behaviour cannot drift.
2. **ZP window growth.** Five tasks change one header constant. Check each declarer's
   own window first (`godzi` and `grknoid` also use `$10+` for their own state) so the
   SID window never overlaps a task's private window.
3. **`(zp),y` assembly.** `check-zp-indirect.ps1` exists because `(zp),x` silently
   assembles as `zp,X`. Every new indirect access uses `(zp),y` only, and the emitted
   bytes are checked once per site.
4. **8-bit immediates truncate silently.** The shadow's offset (`$4000`) must be split
   into `#$00`/`#$40` explicitly; never write `lda #$4000`.
5. **`kReuToC64`/`kReuFromC64` take a 16-bit length in `kArg+3/+4`.** Set it for every
   transfer; a stale high byte from another call is a 64 KB fill over the machine.
6. **The shadow is stale by definition at cold boot.** The init order in 6.3 is what
   makes that harmless; do not "optimise" it into a load-before-save.
7. **Branch distance.** The dual dispatch and the swap add code to routines that are
   already long; a new branch may need the inverted `bne` + `jmp` form.
8. **Library size change is an ABI question.** `sid.lib` is relocatable and loaded at
   the highest fit; nothing pins its internals, but `docs/lib-sid.md` and the pool
   gate quote its size, so both move in the same commit.
9. **Real hardware.** `$DE00` needs a cartridge or a piggyback SID; a C64 Ultimate
   exposes its extra SIDs at selectable addresses (verify before claiming support).
   The plan's parameter is what makes that a configuration, not a code change.
10. **PAL/NTSC.** `DataVideoStd` is shared, so a pair whose two files disagree about
    the machine standard is undefined. Document it as a tune-authoring rule.
11. **`sidFlag`** (`$CFA3`) is a single published byte; in dual the last stream to
    issue `FLG` wins. Document it; do not add a second byte until something needs it.

---

## 15. Milestones

| # | Work | Acceptance |
|---|---|---|
| M0 | VICE flags in all five launch sites; `-sidextra`/`-sid2address` documented | `bin/vicelog.txt` shows both flags; `$DE18` is writable and readable from the monitor |
| M1 | Base-relative output stage (chip 1 only, no dual yet) | mono audio dump identical to the pre-change build; all gates green |
| M2 | Two states, swap, dual tick, hush both, published base | a hand-driven player loop writes two different register streams; `$401E/$401F` correct |
| M3 | `kSidPlay` `A = 2`, config validation, `sidrst` | `run sidplay axelf` plays; `kill` silences both; `sidrst` silences both |
| M4 | `sidplay` auto-pair + graceful fallback; pool gate rows | `run sidplay tetris` unchanged; `run sidplay axelf` dual; `mode 3` on a one-chip machine says `? no sid2` |
| M5 | Docs, scripted session, screenshots | `tests/vice/sidstereo.py` passes; every gate green; `check-ascii` OK |
| M6 (optional) | visible `sidstereo` demo | screenshot in `docs/img/` |

Nothing is pushed until the user asks (the branch is local: `stereo-sid`).

---

## 16. Open decisions

1. **Second chip base:** `$DE00` only, or also validate/ship `$D420`? (Recommended:
   default `$DE00`, accept any VICE-legal base, test `$D420` once.)
2. **ZP window 9 -> 11** versus building the base into `$06/$07` at each site (6.4).
   The window is cleaner code but touches five task headers and nine documents; the
   pointer route is ~22 B of extra code and no doc sweep. Recommended: grow the
   window once, in one commit.
3. **`sidplay` auto-pairing** in `mode 0` (changes behaviour for any future tune that
   ships a `.str` beside it) versus an explicit `mode 3` only. Recommended: auto,
   because the pair is the convention.
4. **Visible demo:** `sidstereo` task versus a `mode 5` display in `sidplay` versus
   none until `musedit`.
5. **`A >= 3` refusal:** adopt it (recommended) or keep "anything not 0/1/2 takes the
   RAM path" exactly as today.
