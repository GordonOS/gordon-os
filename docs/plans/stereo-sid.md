# Two-SID (stereo) player support -- implementation plan

Executable plan for playing a Sidplayer **`.mus` + `.str` pair** on a machine with two
SID chips. Every step below has an implementation checklist and a test checklist; tick
them in order and the deliverable above them is met.

**Deliverable 1 is a player that plays `axelf` on VICE.** Everything after that makes
it robust, documented and gated.

| # | Deliverable | Met when |
|---|---|---|
| **D1** | `run sidplay axelf` plays the pair on a two-SID VICE | both register blocks change, differ, and the left one matches the host model |
| **D2** | it is robust | `kill`, `sidrst`, a refused dual config and a mono machine all behave; mono output is proven unchanged |
| **D3** | it is proven and documented | `tests/vice/sidstereo.py` passes; every gate green; docs describe the two-chip player |
| **D4** | *(optional)* a visible demo | a screen shows both channels; a screenshot is in `docs/img/` |

Branch: `stereo-sid` (local; nothing is pushed until asked).

`musedit` is deliberately **out of scope** -- its own plan comes next.

---

## 1. Already in place on this branch

- `tools/build-reu.ps1` seeds `music/*.str` beside `music/*.mus`.
- `music/axelf.mus` + `music/axelf.str`, byte-identical to the CGSC pair, is the sample.
- `reference/stereo-sid/` holds the original Stereo Player / Stereo Editor / SID Tuner
  binaries, disassemblies and manuals.

Nothing here needs redoing; these are the inputs.

---

## 2. Scope

**In**

- `sid.lib`: two independent streams, two chips, backward-compatible API.
- The second chip's base as a caller parameter.
- `kSidPlay` dual mode, `kSidHush` covering both chips, `sidrst` silencing both.
- The published second-chip base, so reset and `sidrst` can find it.
- `sidplay`: auto-pairing a `.str`, dual streaming path.
- VICE configuration in every launch path this repo owns.
- Docs, gates, a scripted VICE session.

**Out**

- `musedit`: the two-line grid, the right-channel playhead, 6-lane editing, its window
  count and pool margin.
- A separate `sidstr.lib` (rejected in section 3).
- The Stereo Editor's *stereo/extended-stereo* note-mapping modes. We implement
  **6-voice = two independent 3-voice streams**, which is what `.mus` + `.str` is.
- `.wds` and the editor's patch format.
- Real-hardware validation (section 11.9).

---

## 3. The decision, and what it costs

`sid.lib` today: **3,629 B of code+data in 15 pool pages** (3,840 B), **211 B spare**.
Pool page = 256 B, pool = 113 pages, 28,928 B.

| Shape | New code | New data | Pages | Verdict |
|---|---|---|---|---|
| Mirror one stream to both chips | ~150-200 B | ~10 B | 15 (+0) | cannot play `.str` |
| **One core, second state swapped through the REU** | **~250-450 B** | **~24 B** | **16 (+1)** | **chosen** |
| One core, second state in RAM | ~250-450 B | +366 B | 18 (+3) | one more page, less code |
| 6-voice single-pass rewrite | ~400-800 B | +~360 B | 18-20 | touches gated timing |
| Duplicate the whole player | +3.3-3.6 KB | - | 28-29 | does not fit `musedit` |

Page tiers: **16 pages buys 467 B of code**, 17 buys 723 B. The work below is
~250-300 B, so **16 pages (+1) is the target** and 17 is the fallback. If it needs more
than 723 B, the design is wrong, not the estimate.

Why one library rather than a second `sidstr.lib`: one shared copy (the +1 page is paid
once, not per task); no `LIB_SID`/`LIB_CALLS` churn; no second body to keep in step with
`docs/lib-sid.md`; and `libMask` is a **lifetime** declaration, so a task that wants mono
*and* dual would have to hold both libraries -- which a dual library avoids only by
containing the mono path anyway.

---

## 4. Hardware model

| | Address | Notes |
|---|---|---|
| Chip 1 | `$D400-$D41F` | fixed |
| Chip 2 | caller-supplied base | 32-byte block at `base+$00..$1F` |

- **`$DF00` is unavailable on GordonOS**: `$DF00-$DF0A` are the REU registers and the
  boot halts without an REU. VICE offers it as a legal base; we must not use it.
- Practical bases: **`$DE00`** (VICE's default, SID Symphony, what the reference players
  target), and VICE's `$D420-$D4E0`, `$D500-$D7E0`, `$DE00-$DFE0` (note `$xxF0` is not
  offered in any page).
- **The base is 16-bit, not a page.** `$D420` is not page-aligned. `base_lo` is a
  multiple of `$20` and every offset is `<= $1F`, so `base_lo + offset` never carries:
  the high byte is constant per stream.
- `$DE00-$DEFF` is cartridge I/O and no cartridge is mapped, so a stray write there on a
  one-SID machine goes nowhere. (The memory map notes some REU hardware revisions decode
  part of the range; the emulated REU and the 1764/1750 decode only `$DF00-$DF0F`.)
- SID registers are write-only; only `$D41B` (OSC3) and `$D41C` (ENV3) reflect the chip,
  and only once driven. **The caller states the base; the library does not probe.**

---

## 5. VICE configuration

### 5.1 What VICE needs (verified, GTK3VICE 3.10 `doc/vice.pdf`)

| Option | Meaning |
|---|---|
| `-sidextra <n>` | number of **extra** chips; `1` = two SIDs total (0 off ... 7) |
| `-sid2address <base>` | second chip's base; **default `$DE00`** |
| `-sidmodel <m>` | model for **all** chips (3.10 documents no per-chip model) |
| `-soundoutput <0/1/2>` | 0 = system decides (stereo when a stereo SID is present) |

```
x64sc -sidextra 1 -sid2address 0xde00 [everything else] build/gordon-os.prg
```

Both options **must precede the PRG**: anything after the autostart image is read as a
program argument and VICE aborts with `Extra arguments on command-line`.

The manual's SID chapter names *"Stereo SID Player" by Mark Dickenson* as the software
this mapping exists for -- the same program family as our `.mus`/`.str` format.

### 5.2 Why the flags must be in the repo

`%APPDATA%\vice\vice.ini` on this machine already has `SidStereo=1`, so interactive F5
sessions here are two-SID already. That is **user state**: a fresh install has none, and
`tests/vice/vicetest.py` boots a **scratch config**, so the scripted sessions never see
it.

### 5.3 Five launch sites

| Site | What |
|---|---|
| `.vscode/launch.json` | the four `vice` configurations' `args` (the `6502` built-in is VS64's own emulator and accepts no `args`) |
| `tools/launch-vice.ps1` | one `$argv` shared by `-DryRun` and the launch, plus `-NoSecondSid` |
| `tools/shots.py` | `launch()`'s `cmd`, plus a `stereo` parameter |
| `tools/vice-drive.py` | its own `cmd_launch`, plus `--no-second-sid` / `--dry-run` |
| `tests/vice/vicetest.py` | `vice_cmd()`, which every session (and `shot.py`) boots through; `Session(second_sid=False)` is the mono machine |

---

## 6. Design reference

### 6.1 What belongs to a stream

Measured from `tools/assemble-tasks.sym` and the declaration order in
`src/libs/sidplay.inc`:

| Region | Labels | Bytes | Swapped |
|---|---|---|---|
| Work memory | `SID_STATUS` ... `WorkPhraseUnknown` | **344** | **yes** |
| Caller transpose | `DataPitchOct`, `DataPitchSemi` | 2 | no -- one call's transpose |
| Machine detection | `DataVideoStd` | 1 | no -- a machine property |
| Stream block | `StreamMode` ... `VolMask` + the two new chip-base bytes | **22** | **yes** |
| Read-only tables | `DataNoteFreq*`, `DataTempoTable`, `DataMinCallStack`, ... | ~600 | no |

**Per-stream state = 366 B in two runs.** Two `.assert`s pin the shape:

```
.assert (sidStateEnd - SID_STATUS)   == 344        // the swap's run 1
.assert (sidStreamEnd - StreamMode)  == 22         // the swap's run 2
```

and the shadow layout is derived from them (`SID_SHADOW + (sidStateEnd - SID_STATUS)`),
never typed as a literal. **Any new mutable byte must go inside those two runs**, or the
swap silently stops copying it.

The pair is "still playing" when **either** stream reports a voice enabled; a single
repeat counter governs the pair (see 6.7).

### 6.2 Residency: one shadow, alternating

```
SID_SHADOW = $F94000      ; 512 B, bank $F9, offset $4000 (48 KB slack, memory map)
```

Only **one** shadow is needed because residency alternates:

```
jiffy N:   tick resident A ; save A -> shadow ; load B ; tick B     (B resident)
jiffy N+1: tick resident B ; save B -> shadow ; load A ; tick A     (A resident)
```

One save + one load per jiffy: 366 B each way, four `kReu*` calls, ~900 cycles. The
shadow is outside the per-slot workspace and is not zeroed at boot, so it must never be
read before it is written (6.3).

The three 256-byte stream windows are the **caller's** pages and are not swapped; only
their addresses and `StreamValid` flags are part of the state.

### 6.3 Init order

1. Install stream A (chip `$D400`) into the live state, `sidInitSong`.
2. Save the live state to `SID_SHADOW`.
3. Install stream B (caller's base) into the live state, `sidInitSong`.
4. The loop ticks the resident (B), swaps, ticks A.

From step 2 on, the shadow always holds a valid save. A restart re-runs the same
sequence from a library copy of the config (`sidCfg`, 20 B), so it does not depend on
the caller's kPtr surviving.

### 6.4 The chip base, and where it lives

Every register access in the player becomes chip-relative. The base is **state**, not a
new zero-page location:

| | |
|---|---|
| `SidChipLo`/`SidChipHi` | two bytes at the end of the stream block (so a swap carries them) |
| in the tick | loaded into `$07`, the page the voice pointer `$06/$07` already carried as the constant `$d4` |
| in `sidInitSong` | loaded into `$05`, the same byte for the `$04/$05` pointer |
| the base's low byte | added into `$06`/`$04` when it is not zero -- that is what makes `$D420` work, not just a page-aligned `$DE00` |

**The window stays 9 bytes (`$02-$0A`).** Growing it to `$0B/$0C` was the plan's first
choice and it is wrong: `musedit`'s own window is `MU_ZP_BASE = $0B`, length 229
(`$0B-$EF`), deliberately packed against the SID window. Claiming `$0B/$0C` would force
a repack of the editor's window and three of its asserts -- a wide, risky change to buy
~40 bytes of code. The state-carried base touches **`sidplay.inc` plus two stores in
`sid.asm`**, and every existing declaration (including `musedit`'s) stays as it is.

Inventory converted (13 sites): 3 voice control, 3 frequency hi, 4 filter, the 2
`$D41B`/`$D41C` reads, and the two per-voice pointers.

Measured cost: **+49 B** (3,629 -> 3,678), which keeps the library at **15 pages**, so
no task's footprint changes at all. This is the one change that touches the mono path,
so it lands alone and is proven by a register-trace comparison before any dual code
exists.

### 6.5 `sidHush` must stay ZP-free

**This is step 3/5's work, not step 2's** -- with one chip the current body is already
correct, and leaving it untouched is what keeps step 2's mono comparison exact.

`kSidHush` is called from tasks that declare **no** ZP window at all (`gortris` does
`jsr kSidHush` from its main loop). It therefore cannot use the player's ZP base.

The body becomes one absolute indexed store whose operand is patched for the second
chip, inside `php`/`sei`/`plp` so no task switch can observe the patched state (the NMI
does not run library code):

```asm
sidHush:
        php
        sei
        lda #0
        ldx #$18                    ; 25 writeable registers
shZero: sta sidHushBase,x           ; sidHushBase = $d400, operand patched below
        dex
        bpl shZero
        lda sidChip2Lo              ; 0 = no second chip
        beq shDone
        sta shZero+1
        lda sidChip2Hi
        sta shZero+2
        lda #0
        ldx #$18
shZero2: sta sidHushBase,x
        dex
        bpl shZero2
        lda #$00
        sta shZero+1                ; restore $d400
        lda #$d4
        sta shZero+2
shDone: plp
        rts
```

This zeroes all 25 registers rather than today's seven, which is stronger and simpler;
the next play re-initialises the chip. It is the plan's **only** use of a patched
operand, and it exists because the hush cannot borrow a caller's ZP window.

`sidrst` uses the same trick with the published base (6.8), for the same reason.

### 6.6 API: `A = 2` on `kSidPlay`

| `A` | Meaning |
|---|---|
| 0 | `kPtr` = `.mus` image in RAM (mono) -- unchanged |
| 1 | `kPtr` = 9-byte config, one stream from the REU (mono) -- unchanged |
| **2** | **`kPtr` = 20-byte config, a pair from the REU (dual)** |
| 3+ | **refused, `C = 1`** (today they silently take the RAM path) |

```
+0  +1  +2    left  file FS offset (lo, mid, hi)
+3  +4  +5    right file FS offset (lo, mid, hi)
+6  +7       second chip base (lo, hi)          e.g. $00,$de
+8  +9       left  voice 1 window (lo, hi)      six page-aligned 256-byte windows
+10 +11      left  voice 2 window
+12 +13      left  voice 3 window
+14 +15      right voice 1 window
+16 +17      right voice 2 window
+18 +19      right voice 3 window
```

`kArg+0..+5` keep their meaning (delay, repeats, transpose octave, transpose semitone,
start jiffies), so a dual play is started exactly like a mono one. One transpose for
both streams.

Validation (`C = 1`): another task owns the SID; a window whose low byte is not zero; a
base whose low byte is not a multiple of `$20`; a base in the `$DF` page.

Dual has **no RAM mode** -- a pair is always streamed.

**Why not a new call entry:** the library call table is positional (`libEntryCount[]`
summed in id order), so a row inserted for `sid.lib` at index 33 renumbers every call
after it (ipc 33-34 -> 34-35, sprite 35-38 -> 36-39, mouse 39 -> 40, fsread 40-42 ->
41-43, joy 43 -> 44, screen 44-48 -> 45-49, sprmult 49-53 -> 50-54) and every inventory
doc. A new `A` value costs a dozen bytes and nothing else. `LIB_CALLS_USED` stays 54.

### 6.7 Tick, init, restart, done

```
sidTickAll:
        lda #0
        sta sidStill
        jsr sidplay.sidTick        ; resident stream
        jsr sidAccumStill          ; sidStill |= (SID_STATUS & 7) != 0
        lda sidStreamCount
        beq staDone
        jsr sidSwap                ; save resident -> shadow, load other, select chip
        jsr sidplay.sidTick
        jsr sidAccumStill          ; ... and leave the other stream resident
staDone:rts
```

- The play loop's done test becomes `lda sidStill / bne sidSing`, which is identical to
  today for one stream.
- `sidSongInitAll` = install A, init, save, install B, init (6.3); used at start and at
  `sidRestart`.
- The fast-forward (`sidFold`) calls `sidTickAll`, so both streams advance silently.
- **One repeat counter for the pair**, decremented when both streams have finished. The
  two files may end at different times; the shorter stream goes silent, the pair restarts
  together. A pair should be authored to the same length (documented).

### 6.8 The published second base

```
sidChip2Lo = $401E      ; 0,0 = no second chip in use
sidChip2Hi = $401F
```

`$4015-$401C` is `SID_POS_BLOCK`, `$401D` is `tickCount`, and `$401E-$401F` is the last
free pair in that run. The library writes it at play start, clears it at play end;
`sidrst` and any viewer read it. Two `.assert`s in `src/main.asm` pin it, and
`src/tasks/kernel-data.inc` carries the aliases.

---

## 7. Work breakdown

### 7.0 Pre-flight

**Implement**

- [ ] `git switch stereo-sid` and confirm a clean tree (`git status --short` empty).
- [ ] Confirm VICE is **not** running (a running VICE maps `reu/REU.bin`, so the next
      `build-reu` fails).
- [ ] `pwsh -File tools/build-tasks.ps1` -- baseline green.
- [ ] `pwsh -File tools/build-reu.ps1` -- fresh image with `axelf.mus` **and**
      `axelf.str` (it seeds both).
- [x] Capture the mono baseline with `tools/sid-trace.py` from the **pre-change** build
      (the committed `reu/REU.bin` still carries it): `run sidplay tetris 1 0`, then a
      dense 20 s trace to `temp/mono-before.txt` (10.2). This file is the oracle, and
      running it twice on one build proves the method (0 differences).

**Done when** the baseline trace exists and the build is green.

---

### 7.1 D1 -- a player that plays `axelf`

#### Step 1 -- VICE plays two SIDs

*Why first:* everything else is untestable if the emulator has one chip.

**Implement**

- [x] `.vscode/launch.json`: add `-sidextra 1 -sid2address 0xde00` to all four REU
      `args` strings.
- [x] `tools/launch-vice.ps1`: `$sidArgs = @("-sidextra","1","-sid2address","0xde00")`,
      and `@("-sidextra","0")` when `-NoSecondSid` is given; one `$argv` array is shared
      by the dry run and the launch, so the flags cannot drift from what was checked.
- [x] `tools/launch-vice.ps1`: add **`-DryRun`** -- print `$argv` and exit without
      touching the REU images. This is what makes a flag's *position* checkable without
      starting the emulator.
- [x] `tools/shots.py` `launch(shot_png, port, extra=(), stereo=True)`: insert the same
      two (or `-sidextra 0`) before the PRG.
- [x] `tools/vice-drive.py` `cmd_launch`: same two options before the PRG.
- [x] `tools/vice-drive.py`: add `--no-second-sid` and `--dry-run` to `launch`.
- [x] `tests/vice/vicetest.py`: factor the command into `vice_cmd(config, image, port,
      prg, extra_vice_args=(), second_sid=True)` with a `SECOND_SID` tuple, and have
      `Session.__init__` call it. **Every scripted session -- and `shot.py` -- boots a
      two-SID machine from then on**; `Session(..., second_sid=False)` is the mono one.
      The seam exists so the line can be printed and asserted without an emulator.

**Test**

- [x] `python tools/vice-drive.py launch` (ask the user first -- Rule 20), then
      `python tools/vice-drive.py text`.
      **Expect:** the GordonOS banner and shell prompt, and `frameCount` reported as
      advancing. *(Seen: `gordonOS v1.0pr` / `shell ?1?`, `alive: yes`.)*
- [x] Read the emulator's own log for `Main: command line was:`. **Expect** both
      `-sidextra 1` and `-sid2address 0xde00`, both before `gordon-os.prg`, **and one
      `Sound: reSID:` init line per chip** (two lines = two SIDs emulated). *(Seen:
      both, in `temp/vice-linkpc2.log`.)*
      ⚠️ **The log is not always `bin\vicelog.txt`.** `vice.ini`'s `LogFileName`
      resource overrides it, and this machine's points at `temp/vice-linkpc2.log`.
      Find the file from the resource, not by assumption.
- [x] `python tools/vice-drive.py launch --dry-run --no-second-sid` -- the printed line
      carries `-sidextra 0` and no `-sid2address`.
- [x] `powershell -File tools/launch-vice.ps1 -DryRun` and `... -DryRun -NoSecondSid` --
      same two lines (`pwsh` is not installed here; use `powershell`).
- [x] Every scripted session's line, printed without a launch:
      `python -c "import sys; sys.path.insert(0,'tests/vice'); import vicetest;
      print(' '.join(vicetest.vice_cmd('c','i',6540,'p')[1:]))"` -- `-sidextra 1
      -sid2address 0xde00` before the PRG; `second_sid=False` gives `-sidextra 0`.
- [x] `grep` proves there is no other VICE spawn site: the only `Popen` calls that start
      the emulator are `tools/vice-drive.py`, `tools/shots.py` and
      `tests/vice/vicetest.py`.
- [ ] Real runs of `launch-vice.ps1` (both variants) to the prompt. The argv is shared
      with the dry run (`$argv`), so this is a formality; do it with the next launch the
      work needs rather than spending a launch on it.

**Done when** the log proves the flags and both variants build the right line. *(Met;
the launch-script formality rides with step 2's test.)*

**If it fails:** an `Extra arguments on command-line` abort means the flags landed after
the PRG -- VICE takes them before the image, always.

---

#### Step 2 -- the chip base moves into the player (mono only)

*Why alone:* this is the only change that can alter mono output. Prove it before adding
a second stream.

**Implement**

- [x] `src/libs/sidplay.inc`: `SidChipLo`/`SidChipHi` at the end of the stream block
      (after `VolMask`), labels `sidStateEnd` (after `WorkPhraseUnknown`) and
      `sidStreamEnd` (after `SidChipHi`), and the two `.assert`s (344 / 22).
- [x] Convert the 13 sites to the state-carried base (6.4) -- **no new ZP**: `$07` in the
      tick and `$05` in `sidInitSong` carry the page, the base's low byte is added into
      `$06`/`$04`, and the filter, control and read groups set the offset they need.
- [x] `sid.asm` `sidClaim`: `SidChipLo/Hi = $00/$d4` (A is 0 there, so the low byte needs
      no load).
- [x] **No task header changes and no ZP redeclaration anywhere** -- the window stays
      `$02-$0A`, so `musedit`'s `$0B-$EF`, `godzi`'s `$10-$15`, `grknoid`'s `$10-$28` and
      the three `$02-$0A` music-child spawns are all untouched.
- [x] `sidHush` deliberately NOT rewritten yet: with one chip it is already correct, and
      leaving it alone keeps this step's mono comparison exact. It gains the second chip
      (and the patched-operand form) in step 3/5, when there is something to hush.

**Test**

- [x] `tools/build-tasks.ps1`: **107 asserts, 0 failed**; `sidlib` **3,678 B (+49)**;
      pool gate reports every row **unchanged** (the library is still 15 pages, so
      `sidplay` stays 21 and `musedit` 103).
- [x] `check-zp-indirect.ps1`: OK, 168 sources.
- [x] `build-reu.ps1`: reseeded with the rebuilt library.
- [x] `run sidplay tetris 1 0`: no write reaches the second chip (nothing claims it yet).
- [x] Register trace, tick-aligned (`tools/sid-trace.py`): **1,140 common ticks, 6 differ**
      -- and the six are single-sample artifacts: on four of them only the control
      registers' gate bit differs, `04d4` differs alone while both neighbours match.
      Every frequency, pulse width, cutoff, ADSR, resonance and volume byte is identical.
- [x] `kill` the player: the chip is silent (all 25 registers zero) and the shell stays
      responsive -- the hush/exit path is untouched and still works.
- [x] Audible: correct (the owner's check, after the `$D4`-in-work-memory bug below).

**Done when** the mono trace matches and the second chip is untouched. **Met.**

**If it fails:** a mono trace that differs *everywhere* points at a live accumulator --
see risk 2. A trace that differs on a handful of isolated ticks is the sampler landing
mid-tick, not a value difference; check the ticks either side before believing it.

---

#### Step 3 -- two states, the swap, and `A = 2`

*Why now:* the library can address a chip; it needs a second stream and a second state.

**Implement**

- [x] `SID_SHADOW_BANK`/`SID_SHADOW_OFF`/`SID_SHADOW_STREAM` (`$F9`:`$4000`), with an
      assert that the two runs fit inside the bank. **The first attempt asserted a 24-bit
      address against `$10000` and failed the build** -- the REU wants a bank and a 16-bit
      offset, so the constants say that.
- [x] `sidStateSave` / `sidStateLoad`: two `kReu*` calls each (`$158` then 22 bytes),
      `kPtr` = C64 address, `kArg+0/+1` = REU offset, `kArg+2` = the bank, `kArg+3/+4` =
      the run length from the labels. `sidXferDir` picks the direction so the parameter
      setup is written once. Documented: they clobber `kArg`/`kPtr` and must not be called
      across a `sysSleep`.
- [x] `sidSwap`: save, `eor #1` on `sidResident`, load -- no `sidChipSelect` is needed,
      because `sidTick` loads `$07` from the state every jiffy.
- [x] `sidTickAll` / `sidAccumStill`; the fold loop and the main loop call `sidTickAll`,
      the done test reads `sidStill`, `sidRestart` calls `sidSongInitAll`.
- [x] `sid.asm`: the 20-byte config copied into `sidCfg`; `A = 2` -> `sidPlayDual`
      (validate, publish, `sidStreamCount = 2`); `A = 0/1` unchanged; `A >= 3` -> `sec`.
      **A refused call gives the SID back** (`sidOwner = $FF`) -- otherwise one bad mode
      would lock the chip out for the session.
- [x] `sidInstallStream` + `sidSongInitAll`: install A, init, save to the shadow, install
      B, init -- so the shadow is written before it is ever read.
- [x] `sidHush` rewritten: all 25 registers on each chip, the second reached by patching a
      single store's operand inside `php`/`sei`/`plp` (no ZP, so `gortris` can still call
      `kSidHush`). The "is there a second chip" test reads `sidChip2Hi`, **not the low
      byte** -- `$DE00`'s low byte is 0.
- [x] `src/main.asm` + `kernel-shared.inc` + `src/tasks/kernel-data.inc`: `sidChip2Lo/Hi`
      at `$401E/$401F` with asserts; published by a dual play, cleared at stop.
- [x] `tools/verify-map.ps1` + `docs/memory-map.md`: that pair is no longer a free run, so
      the pinned totals move (`260B/35` -> `258B/34`), a map row replaces the "free" row,
      and the REU map gains the `$F94000-$F941FF` shadow.
- [x] `tools/gen-call-inventory.ps1`: the library calls `kReuToC64`/`kReuFromC64` once
      more each, so the kernel-call inventory is regenerated (numbers only).
- [x] `src/tasks/cmd/sidrst.inc`: both chips, same patched-operand shape. **The first
      attempt patched `sidrstBase+1/+2` -- the constant `$d400`, i.e. the SID itself --
      and the register read showed `$D402 = $d4`.** A label on the instruction is the
      thing to patch, and one instruction re-entered (with a round byte) is what keeps it
      to one.

**Test**

- [x] `build-tasks.ps1`: **108 asserts, 0 failed**; `sidlib` **4,071 B -> 16 pages**
      (25 B spare -- the pair's six windows and the swap cost the one page the plan
      predicted); every sid row +1: `sidplay` 22, `godzi` 25, `grknoid` 47, `gortris` 52,
      `musedit` 104.
- [x] `verify-map.ps1`: 304 asserts, `OK sidChip2 401E`, totals 258/34.
- [x] `check-ascii`, `check-links`, `check-zp-indirect`, `check-fs-offsets`,
      `check-lib-ids`, `check-header-offsets`, `gen-task-asm -Check`: clean.
- [x] Mono trace through `sidTickAll`: **1,313 shared ticks, 14 differ** -- all 14 on
      ticks whose neighbours match, and all either a control-register gate bit or one
      frequency byte off by exactly `$0C` (a one-tick vibrato delta): the halt landing
      between the counter increment and the register writes. Not a value change.
- [x] `kill` the player: all 25 registers zero (the new hush).
- [x] `sidrst` with a **poked** published base (`$401E/$401F = $00,$DE`) and both blocks
      dirtied to `$AA`/`$55`: both come back zero. The second-chip pass is real.
- [ ] `A >= 3` refusal: **not reachable through `sidplay`** -- the task maps its own mode
      argument and passes only 0/1, so the plan's "run sidplay tetris 5 3" test was wrong
      about the route. The path is exercised by step 4's validation failures (same
      `sidPlayBad` label).

**Done when** mono is unchanged, both chips hush, and the dual path only needs a caller.
**Met**, with the refusal deferred to step 4.

**If it fails:** a register that reads back as a *constant* (`$D402 = $d4`) means a patch
landed on the hardware address instead of the instruction's operand -- check for a
`.const` where a label was needed.

---

#### Step 4 -- `sidplay` builds and plays the pair (D1 met)

**Implement**

- [ ] Instance data grows `27 -> 59`, laid out as:
      `+0..15` command line, `+16/+17` buffer/window pointer, `+18..26` mono config,
      `+27..46` dual config, `+47..58` the typed base name plus room for `.str` + NUL.
- [ ] Save the typed base name (X chars + NUL) to `+47` **before** appending `.mus` to
      the command line.
- [ ] `mode`: `0` = auto, `1` = stream mono, `2` = RAM mono, `3` = dual (fail if absent),
      `4` = mono even if a `.str` exists.
- [ ] Auto path: after `kReuFindFile` for `.mus`, build `+47` + `.str`, `kReuFindFile`
      again; found -> dual, not found -> today's size-based mono choice.
- [ ] `spDual`: store the left offset at `+27` (from the first find) and the right at
      `+30`; `lda #6 / jsr kMalloc`; stash the block at `+16/+17`; write the six window
      pairs at `+35..46` from the block's pages; base `$00/$DE` at `+33/+34`;
      `lda #2 / jsr kSidPlay` with `kArg` set exactly as the mono streamed path does.
- [ ] Free the six windows after the call (the existing `spFreeBuf` path).
- [ ] Failure texts: `? no .str` (mode 3) and `? no sid2` (library refused); the auto
      path falls back to mono on a refusal.

**Test**

- [ ] `pwsh -File tools/build-tasks.ps1` + `build-reu.ps1`.
- [ ] `run sidplay axelf 1 0` on the two-SID machine. **Then, with the Monitor:**
      - [ ] `$D400-$D418` changes between samples;
      - [ ] `$DE00-$DE18` changes between samples;
      - [ ] the two 25-byte blocks **differ** in at least one frequency and one control
            byte (independent streams, not a mirror);
      - [ ] `$D418` and `$DE18` are both non-zero (both volumes set);
      - [ ] `$4015-$401C` (song jiffies at `+6/+7`) advances;
      - [ ] `$401E/$401F` reads `$00,$DE`.
- [ ] Listen to both channels (the user, or a stereo audio dump): left and right carry
      different parts of Axel F.
- [ ] `python tools/mus-sim.py music/axelf.mus --walk 20` and compare the walk with
      `$4015`'s offsets -- the left stream must match the host model.
- [ ] `kill <sidplay slot>` then `run sidplay axelf 1 0` again -- it restarts (owner heal).

**D1 is met when all six register checks hold.** Keep the monitor output as evidence.

**If it fails:** silence on the right with a changing `$DE00` is a *routing* bug (the
chip base is patched but a volume or filter write still goes to `$D4`); silence with a
static `$DE00` means stream B never ticks (check `sidStreamCount` and the swap order).

**Results (measured).** The pair plays, both chips tick, `$D400-$D418` and
`$DE00-$DE18` are non-zero and differ, the published base is `$00,$DE`, a `kill`
zeroes both blocks, and a restart heals the owner. Two defects were found and fixed
on the way: the state shadow needed **two slots** (one per stream -- with one, the
save overwrote what the load then restored, so the resident stream was ticked twice
per jiffy and the pair ran at double tempo), and `kill` had its own `$D400`-only
silence routine, so a killed pair left chip 2 holding a stuck note.

**The one thing the pair cannot do.** Ticking two streams one after the other inside
a jiffy means chip 2 is always written a few hundred cycles after chip 1. Playing the
*same* tune on both chips then sums two identical voices at different phases, which is
audible as a small difference between them (the register values are equal, so it is not
a pitch error). `A = 3` -- **mirror** -- streams one tune and writes each register to
both chips through `sidOut`, four instructions apart, and that measures and sounds
identical. A pair of two *different* tunes has nothing to compare and is unaffected.
Note this was chased the long way: `$DE00` read-back IS per-address in VICE (an
unmapped `$DF20` returns a constant), so the register traces above are trustworthy.

---

### 7.2 D2 -- robust

#### Step 5 -- hush, `sidrst`, and the killed-player case

**Implement**

- [ ] `src/tasks/cmd/sidrst.inc`: after the chip-1 loop, if `$401E/$401F` is non-zero,
      patch the same store's operand (per 6.5) and zero `base+$00..$18`, then restore
      `$d400`.
- [ ] `sid.asm` `sidStopNow`: the body hushes both chips, then clear `sidChip2Lo/Hi`.
- [ ] Document that a killed player leaves both chips sounding until `sidrst` -- exactly
      as a mono player leaves chip 1 sounding today.

**Test**

- [ ] `run sidplay axelf 1 0`, let it play, `kill <slot>`: `$D400-$D418` and
      `$DE00-$DE18` both go to zero within a jiffy (the exit path hushes).
- [ ] `run sidplay axelf 1 0`, then from another console `sidrst`: both blocks zero.
- [ ] Freeze a player mid-play (the monitor's halt), kill it, then `sidrst`: both blocks
      zero even though the player never hushed.
- [ ] Restart a tune after `sidrst`: it plays from the top on both chips.

**Done when** no path can leave either chip droning.

---

#### Step 6 -- a machine with one SID

**Implement**

- [ ] `mode 3` on a one-SID machine reports `? no sid2` and exits.
- [ ] `mode 0`/auto with a `.str` present reports nothing and plays the left channel via
      the mono streamed path (fallback).
- [ ] Document both.

**Test**

- [ ] `launch-vice.ps1 -NoSecondSid`, then `run sidplay axelf 3`: **expect** the failure
      screen with `? no sid2`, then a clean exit.
- [ ] Same machine, `run sidplay axelf` (auto): **expect** music on chip 1 only, no error
      text, `$D400` changing, and `$401E/$401F` still `$00,$00`.
- [ ] `run sidplay tetris` on the same machine: unchanged.

**Done when** a one-chip machine never dangles and never lies.

---

#### Step 7 -- mono regression, proven

**Implement**

- [ ] Nothing to code; this is the proof step for steps 2 and 3.

**Test**

- [ ] Re-run the section 10.2 trace for `tetris` and diff against
      `temp/mono-before.txt` (**identical**).
- [ ] Same for `commodo` if it is seeded, to cover a different tune shape.
- [ ] Optional: two 8 s `-sounddev dump` captures (`temp/mono-before.wav`,
      `temp/mono-after.wav`); a small alignment shift from the loader's extra pages is
      acceptable, and the trace above is the authority.
- [ ] `python tools/measure-cycles.py --max` -- no regression outside `sid.lib`.

**Done when** two tunes produce identical traces.

---

#### Step 8 -- the cost is what we said

**Implement**

- [ ] Nothing to code.

**Test**

- [ ] `pwsh -File tools/check-pool-budget.ps1`: `sid.lib` **16** pages; `sidplay` 26
      dual (the gate row uses the max), `godzi` 25, `grknoid` 47, `gortris` 52,
      `musedit` 104. Update `$LiveMallocFixed['sidplay'] = 6`.
- [ ] `pool` from the shell while a dual tune plays: **one** `sid.lib` row (one shared
      copy); the six windows appear as the task's malloc.
- [ ] If `sid.lib` came out at 17 pages, record where the extra ~200 B went in this
      section before moving on.

**Done when** the numbers in section 3 are confirmed or corrected.

---

### 7.3 D3 -- proven and documented

#### Step 9 -- the scripted session

**Implement**

- [ ] `tests/vice/sidstereo.py`, on `tests/vice/vicetest.py`:
      `Session(args, extra_vice_args=("-sidextra","1","-sid2address","0xde00"))`.
- [ ] Steps: boot; `run sidplay axelf 1 0`; sample both blocks once a second for 5 s;
      assert both changed, they differ, `$401E/$401F == $00,$DE`; `kill`; assert both
      blocks zero; assert the screen never shows `? no player` / `? no sid2`.
- [ ] A second session with `-sidextra 0` asserting the fallback (`mode 3` -> `? no
      sid2`, `mode 0` -> left channel only, `$401E/$401F == $00,$00`).
- [ ] List both in `tests/README.md` if it enumerates the sessions.

**Test**

- [ ] `python tests/vice/sidstereo.py --image temp/REU-stereo.bin` -- passes, log written.
- [ ] Run it twice: identical logs (determinism).
- [ ] Run it against a build **before** the change (if one is kept) -- it must fail,
      proving the test has teeth.

**Done when** the session passes and is deterministic.

---

#### Step 10 -- documentation

**Implement** (each states the *current* behaviour; no history)

- [ ] `docs/lib-sid.md`: the mode table (`A = 0/1/2`, 3+ refused); a "Two chips" section
      -- state table, shadow address and layout, init order, base rules, hush, `sidrst`,
      one repeat per pair, PAL/NTSC caveat; the ZP window 9 -> 11; the 20-byte config.
- [ ] `docs/kernel.md`: the `kSidPlay` entry and the ZP note (~line 596).
- [ ] `docs/dynamic-libraries.md`: the `sid.lib` row's ZP mention (two places) and a
      sentence on the second chip.
- [ ] `docs/programmers-guide.md`: the ZP window in three places.
- [ ] `docs/quick-start.md`: how to launch a two-SID VICE session; the ZP mention.
- [ ] `docs/tutorial.md`, `docs/writing-relocatable-tasks.md`: the ZP mention.
- [ ] `docs/gortris.md`, `docs/grknoid.md`: the music child's window.
- [ ] `docs/development.md`: the flags, `-NoSecondSid`, the new session.
- [ ] `docs/memory-map.md`: `$F94000-$F941FF` shadow, `$401E-$401F`, `$DE00`.
- [ ] `docs/features.md`, `docs/limitations.md`: two-SID playback; `$DF00` unavailable.
- [ ] `NOTICE`: only if code was copied verbatim from `reference/stereo-sid/`.

**Test**

- [ ] `python tools/check-links.py` -- 0 unresolved.
- [ ] `python tools/check-ascii.py` -- OK.
- [ ] `pwsh -File tools/verify-inventory-docs.ps1` and
      `pwsh -File tools/verify-jumptable-docs.ps1` -- call counts still match.

**Done when** a reader who has never seen this branch can configure VICE and call the
library from the docs alone.

---

#### Step 11 -- the gate sweep and the commit

**Implement**

- [ ] Run the full list in section 9 in order; fix the tree, never the gate.

**Test**

- [ ] Every command exits 0; `check-pool-budget` reports the table in section 8.
- [ ] `git status --short` shows only intended files.

**Done when** the sweep is green and the work is on `stereo-sid`, unpushed.

---

### 7.4 D4 (optional) -- a visible demo

**Implement**

- [ ] `sidstereo`: a screen with two columns (left/right), each showing the three voice
      gate bits, the song jiffies and the chip base; ~2 code pages + 6 windows + library.
- [ ] `tools/tasks.json` entry, `$LiveMallocFixed` row, a docs page.
- [ ] A screenshot in `docs/img/` from `tools/shots.py`.

**Test**

- [ ] Boots, plays, both columns move, `Q`/`kill` exits and hushes both chips.
- [ ] `check-pool-budget` green.

---

## 8. File-by-file map

### Kernel data (step 3)

| File | Change |
|---|---|
| `src/main.asm` | `sidChip2Lo/Hi` at `$401E/$401F` + asserts |
| `src/tasks/kernel-data.inc` | the same aliases |

### Library (steps 2, 3, 5)

| File | Change |
|---|---|
| `src/libs/sidplay.inc` | `(zp),y` output stage; `SidChipLo/Hi`; state labels and asserts; `sidStateSave/Load`; `sidChipSelect`; `sidSwap`; `sidTickAll`; ZP-free `sidHush` |
| `src/libs/sid.asm` | `A = 2` + validation; `sidCfg`; `sidSongInitAll`; done test on `sidStill`; publish/clear `$401E/$401F` |

### Tasks (steps 4, 5)

| File | Change |
|---|---|
| `src/tasks/dynamic/sidplay.asm` | modes 0-4; `.str` lookup; 20-byte config; six windows; fallback; data 27 -> 59 |
| `src/tasks/cmd/sidrst.inc` | zero the second chip via the published base |
| `src/tasks/dynamic/godzi.asm`, `gortris.asm`, `grknoid.asm`, `musedit.asm`/`.inc` | **no ZP change** -- the SID window stays `$02-$0A` |

### Tools (steps 1, 9)

| File | Change |
|---|---|
| `.vscode/launch.json` | flags in four configs |
| `tools/launch-vice.ps1` | flags + `-NoSecondSid` |
| `tools/shots.py` | flags + `stereo` parameter |
| `tools/vice-drive.py` | flags + `-NoSecondSid` |
| `tools/check-pool-budget.ps1` | `$LiveMallocFixed['sidplay'] = 6` |
| `tests/vice/sidstereo.py` | new session |

### Docs (step 10)

The eleven documents listed in step 10.

---

## 9. Gate order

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
pwsh -File tools/build-tasks.ps1
pwsh -File tools/build-kernel.ps1
pwsh -File tools/build-reu.ps1
python tests/run_py65.py
pwsh -File tools/verify-map.ps1
python tools/measure-cycles.py --max
```

---

## 10. VICE verification procedures

### 10.1 Permission and liveness

Rule 20 applies: **no launch without the user's yes for that launch**, and never drive
the window. `tools/vice-drive.py text` decodes the screen *and* reports whether
`frameCount` ($CFFF) advances -- look before pressing anything.

### 10.2 The register trace (the mono oracle)

`tools/sid-trace.py` samples the 25 registers together with the song tick and keeps the
last state per tick, so two runs are comparable **by song tick** even though they sampled
different parts of a looping tune:

```
python tools/sid-trace.py --seconds 20 --interval 0.005 --out temp/old.txt   # dense: alignment
python tools/sid-trace.py --compare temp/old.txt temp/new.txt
```

- **Dense (5 ms)** is for comparison only: every sample halts the CPU, so the music
  stutters while it runs. The register-per-tick data is unaffected -- it is what the
  player wrote, not what was heard.
- **Sparse (1 s, the default)** is for listening: under 1% of the time halted.
- A handful of differing ticks is expected; if they are isolated (neighbours match) and
  differ only in the control registers' gate bit, the sample landed mid-jiffy. A
  difference that persists across many ticks is real.
- Why it happens at all: the player increments its jiffy counter at the START of a tick
  and writes the registers later, so a halt in that window records "tick N with tick
  N-1's registers". It is one sample in ~1% of ticks, and the neighbour test is the
  discriminator.
- Validate the method by running the **same** build twice: it must produce 0 differences
  (it does -- 563 common ticks, 0 differ).

### 10.3 The dual evidence

Same loop on both blocks:

| Check | Expect |
|---|---|
| `$D400-$D418` over time | changes |
| `$DE00-$DE18` over time | changes |
| the two blocks | differ in >= 1 frequency and >= 1 control byte |
| `$D418`, `$DE18` | non-zero |
| `$4015-$401C` | advances (left stream's voice offsets) |
| `$401E/$401F` | `$00,$DE` |
| after `kill` | both blocks zero, then `$401E/$401F` = `$00,$00` |

Then a second run with `-sid2address 0xd420`: the writes must land at `$D424-$D43F`
(base `$D420`, so `base_lo + 4 = $24`) -- proof the base is a parameter, not `$DE`
hardcoded.

---

## 11. Risks and landmines

1. **`sidTick`'s frame.** It returns to the play loop; `sidTickAll` must call it twice
   without disturbing that frame, and the mono path must call the same `sidTickOne`.
2. **An inserted store must not destroy a value the next code consumes.** In
   `sidInitSong` a chip-page load placed between `lda #$00` and the two clear loops
   replaced `A`, so all 344 bytes of work memory were initialised to `$D4` instead of
   zero: the LFO ramp started at `$D4` and every tune played wrong while control
   registers, ADSR and volume -- re-stored explicitly later -- looked correct. Any
   insertion into a routine with a live accumulator must be audited for A, X, Y and
   the flags, not just for the bytes it writes.
3. **`(zp),y` only.** `(zp),x` assembles silently as `zp,X`; `check-zp-indirect.ps1` is
   the gate.
4. **8-bit immediates truncate silently.** `$4000`, `$4158` and the run lengths must be
   split into `#<` / `#>`; never `lda #$4000`.
5. **`kReu*` take the length in `kArg+3/+4`** and clobber `kArg+0..4`, `kPtr`. Set the
   length for every transfer; a stale high byte is a 64 KB fill.
6. **The shadow is stale at cold boot.** The init order in 6.3 is what makes it harmless.
7. **The swap clobbers `kArg`/`kPtr`.** It must sit between ticks, never across
   `sysSleep`.
8. **One repeat counter for the pair.** A pair authored to different lengths leaves the
   shorter channel silent until the restart; document it.
9. **Real hardware.** `$DE00` needs a cartridge or a piggyback SID; a C64 Ultimate
   exposes its extra SIDs at selectable addresses (verify before claiming support).
   Parameterising the base is what makes that configuration, not code.
10. **PAL/NTSC.** `DataVideoStd` is shared, so a pair whose files disagree is undefined.
11. **`sidFlag`** (`$CFA3`) is one published byte; in dual the last `FLG` wins.
12. **Branch distance.** The dual dispatch and the swap add code to long routines; use
    the inverted `bne` + `jmp` form where needed.

---

## 12. Open decisions (defaults chosen; override any)

1. Second base: default `$DE00`, accept any VICE-legal base, test `$D420` once.
2. ~~ZP window 9 -> 11~~ **Settled: no ZP growth.** The base rides in the stream state and
   is loaded into `$07`/`$05`, the bytes the pointers already used. `musedit`'s own window
   starts at `$0B`, so claiming `$0B/$0C` would have forced a repack of the editor.
3. `sidplay` auto-pairs in `mode 0` (chosen) versus explicit `mode 3` only.
4. Visible demo: `sidstereo` task (chosen if D4 is wanted) versus a `mode 5` display.
5. `A >= 3` refuses (chosen) versus today's silent RAM fallback.
