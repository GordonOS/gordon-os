# Two-SID (stereo) player support -- implementation plan

Playing a Sidplayer **`.mus` + `.str` pair** on a machine with two SID chips, plus a
mirror mode that puts one tune on both chips. **Section 7 is the state of the work**:
what is done with its evidence, what is left, and what the measurements made obsolete.
Sections 4-6 and 9-12 are the reference that outlived the steps (hardware model, design,
gates, landmines, decisions).

| # | Deliverable | State |
|---|---|---|
| **D1** | `run sidplay axelf` plays the pair on a two-SID VICE | **met** -- both blocks change, differ, and the published base is `$00,$DE` |
| **D2** | it is robust | `kill` and `sidrst` cover both chips, mono is proven unchanged, the mirror is identical. The one-chip fallback checks are left (7.2) |
| **D3** | it is proven and documented | docs done (7.1); every gate green; the scripted `tests/vice/sidstereo.py` is **not written** |
| **D4** | *(optional)* a visible demo | **dropped** -- the monitor is the evidence and the mirror covers the same-tune case |

Branch: `stereo-sid` (local; nothing is pushed until asked).

`musedit` is deliberately **out of scope** -- its own plan comes next.

---

## 1. What was already in place

- `tools/build-reu.ps1` seeds `music/*.str` beside `music/*.mus`.
- `music/axelf.mus` + `music/axelf.str`, byte-identical to the CGSC pair.
- `reference/stereo-sid/` holds the original Stereo Player / Stereo Editor / SID Tuner
  binaries, disassemblies and manuals.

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

The pre-change library was **3,629 B of code in 15 pool pages**, 211 B spare. It is now
**4,223 B in 17 pages**: the second stream, the two REU shadow slots and the mirror cost
two pages, and every `sid.lib` caller already paid one of them for the player body.

| Shape | Verdict |
|---|---|
| Mirror one stream to both chips | **taken as well** -- `A = 3`, cheap once every store went through `sidOut` |
| **One core, second state swapped through the REU** | **chosen** -- 17 pages |
| One core, second state in RAM | rejected: +366 B of library data and a third page |
| 6-voice single-pass rewrite | rejected: it touches the gated timing |
| Duplicate the whole player | rejected: 28-29 pages, does not fit `musedit` |

Why one library rather than a second `sidstr.lib`: one shared copy (the extra pages are
paid once, not per task); no `LIB_SID`/`LIB_CALLS` churn; no second body to keep in step
with `docs/lib-sid.md`; and `libMask` is a **lifetime** declaration, so a task that wants
mono *and* dual would have to hold both libraries -- which a dual library avoids only by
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

### 6.2 Residency: two shadows, one per stream

```
SID_SHADOW = $F94000      ; 512 B, bank $F9, offset $4000 -- stream 0 (the left)
              $F94200     ; 512 B, same bank   -- stream 1 (the right)
```

Residency alternates, and **each stream owns a slot**:

```
jiffy N:   tick resident A ; save A -> slot 0 ; load slot 1 (B) ; tick B
jiffy N+1: tick resident B ; save B -> slot 1 ; load slot 0 (A) ; tick A
```

One slot is not enough: the save writes the resident stream's slot and the load that
follows reads the *other* one, so with a single slot a save would overwrite exactly what
the load then restored and the resident stream would be ticked twice a jiffy (measured:
the tune ran at double tempo with chip 1 never ticking).

Two saves and two loads per jiffy, 366 B each way, four `kReu*` calls each — ~1,800
cycles of a 19,700-cycle jiffy. The slots are outside the per-slot workspace and are not
zeroed at boot, so they must never be read before they are written (6.3).

The three 256-byte stream windows are the **caller's** pages and are not swapped; only
their addresses and `StreamValid` flags are part of the state.

### 6.3 Init order

1. Install stream A (chip `$D400`) into the live state, `sidInitSong`.
2. Save the live state to **slot 0**.
3. Install stream B (caller's base) into the live state, `sidInitSong`.
4. The loop ticks the resident (B), swaps, ticks A.

From step 2 on, slot 0 always holds a valid save. A restart re-runs the same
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

## 7. State of the work

Everything below is either **done** (with the evidence that settled it), **left** (a
concrete check nobody has run yet), or **dropped** (a line the work disproved or made
unnecessary). The steps as originally written are gone: two of them were based on
assumptions the measurements killed, and keeping them would only mislead the next reader.

### 7.1 Done

**VICE plays two chips.** `-sidextra 1 -sid2address 0xde00` in `.vscode/launch.json`
(all four REU flows), `tools/launch-vice.ps1` (`-NoSecondSid` and `-DryRun` to print the
line without launching), `tools/shots.py` and `tools/vice-drive.py` (`--no-second-sid`,
`--dry-run`), and `tests/vice/vicetest.py` (`vice_cmd(...)`, `Session(second_sid=True)`)
so every scripted session boots the two-chip machine. Confirmed in VICE's own log: both
options before the PRG, and **two** `Sound: reSID:` init lines. Those launch paths now
also pin `-sounddev dx` — VICE writes its settings back on exit, and a run that used the
`dump` device left the next launch with no sound card (twice).

**The chip base is state, not a new ZP location.** Every register write in the player is
chip-relative: the base rides in the stream block and is loaded into `$07` (tick) and
`$05` (init), the bytes those pointers already carried as the constant `$d4`. **No task
header changed and no ZP window moved** — `musedit` keeps `$0B-$EF`, `godzi` `$10-$15`,
`grknoid` `$10-$28`, and the three music children keep `$02-$0A`. Mono output was held
against a pre-change tick-aligned trace: 1,140 shared ticks, 6 differ, all single-sample
(a gate bit, or one `$0C` vibrato step) with matching neighbours.

**Two streams, two shadow slots.** `SID_SHADOW_BANK`/`SID_SHADOW_OFF` (`$F9`:`$4000`),
one 512-byte slot per stream, `sidStateSave`/`sidStateLoad`/`sidSwap`, `sidTickAll`, the
`A = 2` config (9+9+2 bytes, six windows), `sidInstallStream`/`sidSongInitAll`,
`sidHush` clearing all 25 registers of both chips through a patched operand (no ZP, so
`gortris` can still call `kSidHush`), `sidrst` the same shape, and `sidChip2Lo/Hi`
published at `$401E/$401F` with asserts and a memory-map row.

**The pair plays and can be talked to.** `sidplay` grew modes `0` auto / `1` stream /
`2` RAM / `3` pair / `4` mono / `5` mirror, an instance-data map (`+47` base name), the
`.str` probe, `? no .str` and `? no sid2`, and the auto fallback to the left channel.

**A mirror mode, for the same tune on both chips.** `A = 3` in `kSidPlay`: `sidOut`
writes each register to the stream's chip and to a second chip named in `kArg+6/+7`
(page-aligned; `$DF00` refused as the REU), four instructions apart.

**Three defects found and fixed.** The state shadow needed two slots (with one, the save
overwrote what the load restored, so the resident stream was ticked twice a jiffy — the
pair ran at double tempo and chip 1 never ticked); `kill` had its own `$D400`-only silence
routine, so a killed pair left chip 2 holding a stuck note under the next tune; and a
chip-page load inserted between `lda #$00` and `sidInitSong`'s clear loops initialised all
344 bytes of work memory to `$D4`, so every tune played wrong while the registers
re-stored later looked correct (`docs/bugs.md` #239).

**Measured, not assumed.** Both chips receive identical values over 888 sampled song
ticks for a pair of identical files; `$DE00` read-back IS per-address in VICE (an
unmapped `$DF20` returns a constant), so those traces mean what they say; a fixed note
recorded from each chip measures 0.7 cents apart; `kill` leaves both blocks zero; mono
leaves chip 2 at all zeros; the mirror writes both chips at the same volume and sounds
identical (the owner's check).

**Documented.** `lib-sid.md` (mode table, a *Two chips* section), `kernel.md` (the
`kSidPlay` modes), `dynamic-libraries.md`, `memory-map.md` (both shadow slots, the
published base, 17 pages), `features.md`, `limitations.md` (the `$DF00` and phase limits),
`programmers-guide.md`, `quick-start.md` and both binaries documents (the two-SID launch
line, fourteen tunes), `development.md` (the flags, `-NoSecondSid`, `-sounddev dx`), and
`NOTICE` (nine CGSC tunes; `axelf` and `jmsbnd` credited separately as the two six-voice
pairs).

### 7.2 Left

- **The pair on a one-chip machine**: `run sidplay axelf 1 0 0 3` and `run sidplay axelf`
  (auto) with `tools/vice-drive.py launch --no-second-sid`. ⚠️ **Expect the right channel
  to be silent rather than `? no sid2`** — see 7.3 issue 1; this check is what proves the
  gap, and it is the one to run *after* that decision is made.
- **`? no .str` on the hardware**: `run sidplay tetris 1 1 0 3` → verified once; worth
  repeating after any change to the mode dispatch.
- **`sidrst` and `kill` on a *live* pair**: both blocks zero, then a restart plays from
  the top on both chips. `sidrst` with a poked base was verified in step 3; the
  restart-after-`sidrst` case has not been.
- **The left stream against the host model**: `python tools/mus-sim.py music/axelf.mus
  --walk 20` compared with `$4015`'s published offsets.
- **`jmsbnd` on two chips**: seeded and playable, but never measured — only listened to.
- **A scripted stereo session** (`tests/vice/sidstereo.py`): boot, play a pair, sample
  both blocks for 5 s, assert both change and differ; a second session with one SID
  asserting the fallback. The seam (`Session(second_sid=False)`) exists; the script does
  not.

### 7.3 Open issues

Real gaps, not verification. Each needs a decision before it can be closed.

1. **Nothing can tell whether the machine HAS a second chip, so `? no sid2` never fires.**
   The library refuses a *malformed config* (a `$DFxx` base, an unaligned window, a
   non-zero offset byte) and nothing else: `sidPlayDual` never looks at the hardware,
   because there is nothing to look at — a SID is write-only. On a genuine one-chip machine
   a pair therefore plays "successfully" with a silent right channel, while **five
   documents promise `? no sid2`** (`README.md`, `quick-start.md`, `lib-sid.md`,
   `README.binaries.md`, `quickstart.binaries.md`). Two ways out:
   - **declare the hardware**, the pattern already used for `speed` and `mouse`: a
     `sid2 <base>` / `sid2 off` command writing a kernel byte that `kSidPlay` refuses on.
     One small command task, one kernel byte, and the docs become true.
   - **soften the docs**: state that a pair on a one-chip machine plays the left channel
     only, with no error. Cheap and honest, but the OS then knows nothing about a chip it
     is driving.
2. **A pair of *identical* files does not sound like a mono play.** The two streams are
   ticked one after the other, so the second chip is written a few hundred cycles late and
   the same voice sums at two phases. Not a pitch error — the register values are equal —
   but audible, and `A = 3` (mirror) is the documented answer. A pair keeps it by
   construction.
3. **No real hardware has been tried.** Every measurement is VICE's. The base is a
   parameter, so the risk is concentrated: whether `$DE00` decodes as a second SID on a
   cartridge or a C64 Ultimate, and whether that machine's SID answers writes at a
   non-`$D400` base as the emulator does.
4. **`musedit` cannot see the right half of a pair.** It opens `<name>.mus` only, so it
   edits and plays the left channel of `axelf`/`jmsbnd` and is blind to the `.str`; and
   because every entry point appends `.mus`, nothing can play a `.str` on its own. Out of
   scope by decision (§2), but a user-visible gap.
5. **No scripted test.** The pair path rests on hand-run monitor probes and one trace
   comparison; nothing in CI would notice if it broke.

### 7.4 Dropped

- **Re-declaring ZP windows in every task that uses `sid.lib`.** The plan expected the
  player's window to grow. It did not: the chip base became *state*, so `$02-$0A` stands
  and no task header or doc-ZP note changed.
- **`A >= 3` as "the refusal"** and the "run sidplay tetris 5 3" test: `A = 3` is the
  mirror now, `4` and up are refused, and `sidplay` maps its own argument — the refusal is
  reached through a bad mode, not a bad `A` from a task.
- **A separate `sidstr.lib`.** The library absorbed the second stream instead: 17 pool
  pages, which every `sid.lib` caller already paid a page of.
- **The visible two-column demo (`D4`).** `sidplay` already reports what the pair is
  doing through the monitor, and the mirror covers the "same tune on both chips" case
  without a demo task.
- **`SID_SHADOW_STREAM`**, the single-shadow layout, and the "~900 cycles" swap estimate.

## 8. File-by-file map

What the two-chip work actually touched.

### Kernel data

| File | Change |
|---|---|
| `src/main.asm` | `sidChip2Lo/Hi` at `$401E/$401F` + asserts |
| `src/kernel/kernel-shared.inc` | the two constants |
| `src/tasks/kernel-data.inc` | the same aliases, task-side |

### Library

| File | Change |
|---|---|
| `src/libs/sidplay.inc` | chip-relative output through `sidOut` (mirror in one place); `SidChipLo/Hi` and `SidMirrorHi`; the state labels and asserts; two REU shadow slots; `sidStateSave/Load`/`sidSwap`/`sidTickAll`/`sidAccumStill`; ZP-free `sidHush` for both chips |
| `src/libs/sid.asm` | modes `A = 0/1/2/3` with validation and the claim released on refusal; `sidCfg`; `sidInstallStream`/`sidSongInitAll`; the done test on `sidStill`; publish and clear `$401E/$401F` |

### Tasks

| File | Change |
|---|---|
| `src/tasks/dynamic/sidplay.asm` | modes 0-5; the `.str` probe; the 20-byte config and six windows; `? no .str` / `? no sid2`; the auto fallback; data 27 -> 59 |
| `src/tasks/cmd/sidrst.inc` | zero the second chip via the published base |
| `src/tasks/cmd/kill.inc` | silence **both** chips, not just `$D400` |
| `src/tasks/dynamic/godzi.asm`, `gortris.asm`, `grknoid.asm`, `musedit.asm`/`.inc` | **no change** -- the SID window stays `$02-$0A` |
| `music/axelf.mus` + `.str`, `music/jmsbnd.mus` + `.str` | the two shipped six-voice pairs, seeded by `build-reu.ps1` |

### Tools

| File | Change |
|---|---|
| `.vscode/launch.json` | the flags in four configs |
| `tools/launch-vice.ps1` | flags, `-NoSecondSid`, `-DryRun`, `-sounddev dx` |
| `tools/shots.py` | flags, the `stereo` parameter, `-sounddev dx` |
| `tools/vice-drive.py` | flags, `--no-second-sid`, `--dry-run`, `-sounddev dx` |
| `tests/vice/vicetest.py` | `vice_cmd()`, `Session(second_sid=True)` |
| `tools/check-pool-budget.ps1` | `$LiveMallocFixed['sidplay'] = 6` |
| `tools/sid-trace.py` | the tick-aligned register oracle (`--base` takes a second chip) |
| `tools/gen-call-inventory.ps1` | regenerates the two inventories (numbers only) |

### Docs

`lib-sid.md`, `kernel.md`, `dynamic-libraries.md`, `memory-map.md`, `features.md`,
`limitations.md`, `programmers-guide.md`, `quick-start.md`, `development.md`,
`architecture.md`, `games.md`, `NOTICE`, `tools/README.binaries.md`,
`tools/quickstart.binaries.md`.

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

## 11. Landmines this work found

Only the ones specific to the two-chip player. The generic 6502 rules it also tripped
(`(zp),y` versus `(zp),x`, 8-bit immediate truncation, branch distance) live in the
coding instructions and `check-zp-indirect.ps1` — repeating them here would make them look
like stereo problems.

1. **A save must not overwrite the slot the load then reads.** The shadow is per stream,
   and `sidSongInitAll` writes slot 0 before stream 1 is ever ticked. Getting this wrong
   is not a crash: the resident stream is ticked twice a jiffy, the tune runs at double
   tempo, and the second chip never plays at all.
2. **The second chip's low byte is 0, so "is there a second chip" tests the HIGH byte.**
   `beq` on `sidChip2Lo` is always taken for `$DE00`. Every reader (`sidHush`, `sidrst`,
   `kill`) tests `sidChip2Hi`.
3. **The published base is the only route to a chip whose player is gone** — and the
   player clears it as it stops. A hush that runs *after* the clear cannot reach the
   second chip, which is why `kill` had to be fixed separately: it poked `$D400` only and
   a killed pair left chip 2 holding a stuck note under the next tune.
4. **Patching a store's operand means a label on the instruction**, never `const+1` — the
   `$d400` the constant names is the SID, not the code. This cost two attempts (`sidHush`,
   then `sidrst`), and `kill` deliberately leaves its patched operand at the published
   base, which is what the next call rewrites anyway.
5. **The swap clobbers `kArg`/`kPtr`**, so it happens between ticks and never across a
   `sysSleep` — the play loop re-latches everything it needs from library data after the
   sleep for exactly this reason.
6. **The mirror reuses the register offset for both chips**, so its base must be
   page-aligned; `$DF00` can never be one (it is the REU), and a low byte that is not zero
   would shift every register on the second chip.
7. **PAL/NTSC is one library byte** (`DataVideoStd`), so both streams read the same note
   table: a pair whose files disagree is undefined, and no per-chip correction exists or
   should be added.
8. **`sidFlag`** (`$CFA3`) is one published byte; in a pair the last `FLG` wins.
9. **`check-lib-call-args.py` scans back from `jsr kSidPlay` to the nearest label**, so a
   label between the `kArg` stores and the call reads as "the caller wrote none of them".
   The mode therefore goes into a byte first and the call follows the stores directly.

---

## 12. Decisions, as made

1. **No ZP growth.** The chip base rides in the stream state and is loaded into
   `$07`/`$05`, the bytes the pointers already used. `musedit`'s own window starts at
   `$0B`, so claiming `$0B/$0C` would have forced a repack of the editor.
2. **`sidplay` auto-pairs in mode `0`** (a `.str` beside the tune means a pair), with
   `3` forcing it, `4` forcing the left channel only, and `5` the mirror.
3. **`A = 3` is the mirror; `4` and up are refused**, and a refusal hands the SID back.
4. **The second stream lives inside `sid.lib`** rather than in a separate `sidstr.lib`:
   17 pool pages, one page more than the mono library after its two shadow slots.
5. **No demo task.** The pair is verified through the monitor and the mirror covers the
   same-tune case; `sidplay` is the visible end of it.

