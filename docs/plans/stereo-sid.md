# Two-SID (stereo) player support -- design and open work

Playing a Sidplayer **`.mus` + `.str` pair** on a machine with two SID chips, plus a
mirror mode that puts one tune on both chips.

**Section 7 is the open work**: what still needs running, and the gaps that need a
decision. Sections 3-6 and 9-12 are the reference: what the code does, the hardware
model, the gates, the constraints it must keep and the decisions behind it. No section
records history -- `docs/bugs.md` does that.

| # | Deliverable | Accepted when |
|---|---|---|
| **D1** | `run sidplay axelf` plays the pair on a two-SID VICE | both register blocks change, differ, and the published base reads `$00,$DE` |
| **D2** | it is robust | `kill` and `sidrst` cover both chips, mono output is unchanged, the mirror writes both chips identically |
| **D3** | it is proven and documented | every gate green, and `tests/vice/sidstereo.py` asserts the pair |

Branch: `stereo-sid` (local; nothing is pushed until asked).

`musedit` is deliberately **out of scope** -- its own plan comes next.

---

## 1. Inputs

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
  count and pool margin -- the one-half-at-a-time route is sketched in section 13.
- A separate `sidstr.lib` (rejected in section 3).
- The Stereo Editor's *stereo/extended-stereo* note-mapping modes. We implement
  **6-voice = two independent 3-voice streams**, which is what `.mus` + `.str` is.
- `.wds` and the editor's patch format.
- Real-hardware validation (section 11.9).

---

## 3. The shape, and what it costs

`sid.lib` is **4,245 B of code in 17 pool pages**: the second stream, the two REU shadow
slots and the mirror account for two pages, and every `sid.lib` caller already pays one of
them for the player body.

| Shape | Verdict |
|---|---|
| Mirror one stream to both chips | **yes** -- `A = 3`, ~40 B once every store goes through `sidOut` |
| **One core, second state swapped through the REU** | **chosen** -- 17 pages |
| One core, second state in RAM | no: +366 B of library data and a third page |
| 6-voice single-pass rewrite | no: it would touch the gated timing |
| Duplicate the whole player | no: 28-29 pages, does not fit `musedit` |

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

Two saves and two loads per jiffy, 366 B each way, four `kReu*` calls each â€” ~1,800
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
| the base's low byte | added into every register offset (`$04`, `$06`, `$0B`, `$12`, `$15`-`$18`, `$1B`/`$1C`), so a chip is addressed chip-relative; a page-aligned base adds zero |

**The window stays 9 bytes (`$02-$0A`).** `musedit`'s own window is
`MU_ZP_BASE = $0B`, length 229 (`$0B-$EF`), deliberately packed against the SID window.
Claiming `$0B/$0C` would force a repack of the editor's window and three of its asserts
-- a wide, risky change to buy ~40 bytes of code. The state-carried base touches **`sidplay.inc` plus two stores in
`sid.asm`**, and every existing declaration (including `musedit`'s) stays as it is.

Cost: **13 sites** (3 voice control, 3 frequency hi, 4 filter, the 2
`$D41B`/`$D41C` reads, and the two per-voice pointers), no ZP window change, and
`sid.lib` stands at **4,245 B in 17 pages** with the second stream, the two shadow slots
and the mirror. It is the one part of the work the mono play runs through, so a mono
register trace is what proves it unchanged.

### 6.5 `sidHush` must stay ZP-free

Its one-chip path is a single absolute indexed store at `$D400` and must stay exactly
that: `kSidHush` is called from tasks that declare **no** ZP window at all (`gortris`
does `jsr kSidHush` from its main loop), so it cannot use the player's ZP base.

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

## 7. Open work

Two lists: checks that still have to be run, and gaps that need a decision before they can
be closed.

### 7.1 Verification still to run

- **The left stream against the host model**: `python tools/mus-sim.py music/axelf.mus
  --walk 20` compared with `$4015`'s published offsets.
- **A run of `tools/measure-cycles.py --max`** with a pair playing, so the swap's cost is
  measured rather than argued (two saves and two loads of 366 B per jiffy).

`tests/vice/sidstereo.py` covers the rest: one tune, a pair, a pair killed while it
plays, a restart, mirror mode, and a one-chip machine in a second session.

### 7.2 Open issues

Real gaps, not verification. Each needs a decision before it can be closed.

1. **Nothing can tell whether the machine HAS a second chip, so `? no sid2` never fires.**
   The library refuses a *malformed config* (a `$DFxx` base, an unaligned window, a
   non-zero offset byte) and nothing else: `sidPlayDual` never looks at the hardware,
   because there is nothing to look at â€” a SID is write-only. On a genuine one-chip machine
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
   the same voice sums at two phases. Not a pitch error â€” the register values are equal â€”
   but audible, and `A = 3` (mirror) is the documented answer. A pair keeps it by
   construction.
3. **Real hardware is untested.** Every measurement is VICE's. The base is a
   parameter, so the risk is concentrated: whether `$DE00` decodes as a second SID on a
   cartridge or a C64 Ultimate, and whether that machine's SID answers writes at a
   non-`$D400` base as the emulator does.
4. **`musedit` sees both halves now.** It opens `<name>.mus` **and** `<name>.str`, keeps a
   working copy of each (`<base>.wrk`, `<base>.wrs`), switches between them with `V`, saves
   both with one `SHIFT`+`S`, and plays the pair on two chips. The gap this item described --
   an editor blind to the right half, and no entry point that could play a `.str` on its
   own -- is closed by `sid.lib` mode `4` (one tune on the second chip) and by the editor's
   pair block. See `docs/musedit.md` and `docs/plans/musedit-stereo.md`.
5. **Nothing in CI runs the player.** The pair path rests on `tests/vice/sidstereo.py`,
   which is a script somebody has to start; no workflow boots VICE.
6. **`$D420` is accepted but never exercised.** `sidPlayDual` admits any 32-byte-aligned
   base and every register offset carries the base's low byte, so a non-page-aligned second
   chip addresses its own registers â€” but no caller passes one (`sidplay` always sends
   `$00,$DE`), so nothing proves it. Either a caller must be able to name a base (a `sid2`
   declaration would give one), or `sidPlayDual` should require a page-aligned base and the
   design reference stop claiming `$D420`.
7. **A killed player leaves its base published.** A play that reaches its last repeat   hushes both chips and clears `$401E/$401F`; one that is `kill`ed is hushed by the
   command instead, and the publication keeps reading `$00,$DE` with nothing playing. No
   reader is hurt today â€” `kill`, `sidrst` and `sidHush` only poke the address, and the
   next mono play overwrites it â€” but the state says a second chip is in use when no task
   is. Clearing it in `kill` needs a test `kill` cannot make: "was the victim the SID
   owner" lives in `sidOwner`, which is sid.lib's data and `kill` declares no library. So
   the choice is to clear it on the hush heuristic (and accept that killing an unrelated
   task that declares `sid.lib` also drops a live player's publication) or to leave it and
   document that the base stands until the next play.
8. **A pair has one `FLG` byte for two streams.** `FLG` publishes its operand to `sidFlag`
    (`$CFA3`), and both halves of a pair write it, so a reader gets whichever stream
    executed `FLG` last and cannot tell which chip asked. A tune whose halves signal the
    same thing at the same point is unaffected; anything finer needs a published byte per
    stream, beside the second stream's play clock. `musedit` does not read it, so the editor
    work is not blocked by this.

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
| `tests/vice/sidstereo.py` | the scripted session: one tune, a pair, a killed pair, a restart, mirror, and a one-chip machine |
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
| after `kill` | both blocks zero (the published base is a separate question -- 7.2 issue 7) |

---

## 11. Constraints the two-chip player must keep

1. **Every register offset includes the chip base's low byte** â€” the filter block, the
   gated control block and the OSC3/ENV3 read-backs as much as the voice block. A bare
   offset with `$07` = the chip page only works for a page-aligned base.
2. **A save must not overwrite the slot the load then reads.** The shadow is per stream,
   and `sidSongInitAll` writes slot 0 before stream 1 is ever ticked. A single slot ticks
   the resident stream twice a jiffy: double tempo, and the second chip never plays.
3. **The second chip's low byte is 0, so "is there a second chip" tests the HIGH byte.**
   `beq` on `sidChip2Lo` is always taken for `$DE00`. Every reader (`sidHush`, `sidrst`,
   `kill`) tests `sidChip2Hi`.
4. **The published base is the only route to a chip whose player is gone**, and the
   player clears it as it stops â€” so a silence that runs *after* the clear cannot reach
   the second chip. `kill`, `sidrst` and `sidHush` therefore read `$401E/$401F`, and none
   of them may fall back to `$D400` alone.
5. **Patching a store's operand means a label on the instruction**, never `const+1` â€” the
   `$d400` the constant names is the SID, not the code. `kill` leaves its patched operand
   at the published base on purpose, which is what the next call rewrites anyway.
6. **The swap clobbers `kArg`/`kPtr`**, so it happens between ticks and never across a
   `sysSleep` â€” the play loop re-latches everything it needs from library data after the
   sleep for exactly this reason.
7. **The mirror reuses the register offset for both chips**, so its base must be
   page-aligned; `$DF00` can never be one (it is the REU), and a low byte that is not zero
   would shift every register on the second chip.
8. **PAL/NTSC is one library byte** (`DataVideoStd`), so both streams read the same note
   table: a pair whose files disagree is undefined, and no per-chip correction exists or
   should be added.
9. **`sidFlag`** (`$CFA3`) is one published byte; in a pair the last `FLG` wins.
10. **`check-lib-call-args.py` scans back from `jsr kSidPlay` to the nearest label**, so a
    label between the `kArg` stores and the call reads as "the caller wrote none of them".
    The mode therefore goes into a byte first and the call follows the stores directly.
11. **Play-global state does not belong in the swapped stream block.** `VolMask` is written
    once per pass by `sidFold`, so as a stream byte it masks one channel and leaves the
    other audible â€” and a stored `$F0` returns with the next swap.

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

---

## 13. `musedit` on a pair -- the shape of the next plan

`musedit` edits one `.mus` image at a time and is blind to a `.str`, so a pair can be
played but not written. The cheapest way in keeps that: **one editor, two halves, one half
on screen at a time.** The other shape in circulation -- six lanes, one grid, both chips
drawn together -- is rejected in section 2, and this section is the case for not needing
it.

### 13.1 The model

The score on screen IS one stream and every key works on it, because each half of a pair
is an ordinary `.mus` image, which is all the editor has ever walked. Pointing the editor
at the other half is therefore a change of *which image*, not a change of *what the
editor is*: no second grid, no six-lane layout, no new way to enter a note.

- **`v` trades halves** -- the free letter, and the shell's own `view` does the same job,
  so the key reads as "look at the other one". The **same three read windows** are pointed
  at the other scratch -- the held page per voice is forgotten (`muWinReset`) and refetched
  from the new file -- and the band is walked again; the score on screen is the other
  chip's music. Editing a pair costs no window.
- **`v` works during a play too.** The score then follows the other half's own clock, which
  is the reason the clock has to be published per stream (13.4). What a switch *costs*
  mid-pass is a question for the work list: the walk is forward-only, so the band around
  the playhead only exists for a half whose walk has already run up to it.
- **Row 0 carries the half**: `commodo 1  TEM 160  BAR 1 R0`, and the marker is a button
  like `OVR`/`INS` on row 1, so the pointer can trade halves too.
- **Play is what the marker says**: `b` cycles `1 -> 2 -> 1+2`, spelled in the head. With
  no `<base>.str` beside the tune the marker stays `1` and `b` reports `? no .str`; `v` is
  what offers to start one (13.2), and until it is taken the editor is the editor it is
  today.
- **Two scratches**, the same shape as the one it has: `<base>.wrk` for the `.mus` and
  `<base>.wrs` for the `.str`, both 255 pages, both deleted at quit. `? no scratch` now
  needs two of them.

### 13.2 Starting a tune, and deciding it is a pair

A new tune today is `run musedit <base>` on a name that does not exist: three voices
holding nothing but their `HLT`, an empty description and the load address. Two things
have to stay true when a name can also start a pair:

- **The files are the truth, not a mode.** `<base>.str` beside `<base>.mus` is what makes a
  tune a pair, which is the same test `sidplay`'s auto mode makes. So opening a name that
  already has a `.str` is opening a pair -- the editor cannot be told to see half of one --
  and there is no second flag to keep in step with the filesystem.
- **Mono stays one word.** `run musedit commodo` means exactly what it means now, with no
  question to answer first.

**Making a pair**, either way, is one explicit act:

| how | what it does |
|---|---|
| `run musedit mysong 2` | a name that does not exist opens as a pair: half 1 gets the new-tune template, half 2 a scratch of its own, and the first save writes `mysong.mus` and `mysong.str` |
| `v` on a mono tune | `? make 2 chips - y`, and half 2 opens empty; the save writes the `.str` |

The usage line grows to `? name - run musedit <name> [2]`. The alternative -- no argument,
and a startup prompt asking 1 or 2 only when the name is missing -- asks the question at
the one moment it is genuinely unknown, but it costs a keypress on every new mono tune, so
the argument is the better default and the prompt is the fallback if the usage line is to
stay single-argument.

**Half 2 starts empty, not as a copy of half 1.** A copy *is* the doubled tune -- the same
stream on two chips, which lands at two phases (7.2 issue 2) and sounds like one unison
while hiding the part nobody wrote. What it does inherit is the **load address and the
description**, and the left half's opening `TEM` if lifting it is cheap: two halves written
at different tempos drift, and nothing on screen would say why.

**What a save writes.** The `.str` is written when the second half has been touched, so a
mono tune never leaves a stray empty `.str` behind -- a stray one turns every later play of
that tune into a pair with a silent right channel, because auto-pairing tests for the
file's existence. A pair whose second half is emptied and saved is therefore a mono tune
again, and `sidplay` plays it that way.

### 13.3 What needs no work

- **The walk.** It is already per image: a second half is a different file base for the
  same walker, and the tick table (`muLnTick`) belongs to the band on screen rather than
  to the half, so switching halves re-walks and nothing has to be kept twice.
- **Command entry, undo, insert/delete, the piano.** Each half is a well-formed image, so
  the existing checks that refuse an illegal edit apply unchanged, and the piano dots come
  from the editor's own walk rather than from the player -- they follow whichever half is
  drawn without the library's help.
- **Save.** `SHIFT+S` writes the `.mus` and the `.str` from their two scratches; the
  left-to-right pairing is the same one `sidplay` probes for.

### 13.4 What the library has to add

1. **A per-stream play clock.** `SID_POS_TICK` (with the per-voice next-command pointers
   beside it) is written by whichever stream ticked last, and a stream counts only while
   it has a voice on, so the two halves' counts drift apart. Following the half on screen
   needs the count **per stream** -- two counters, written by the stream that just ticked.
   Without it the playhead can follow the left half only, and a pair play is better off
   leaving the cursor where it is than chasing a count that belongs to the other chip.
2. **A tune flag per stream.** `FLG` publishes its operand to the one `sidFlag` byte
   (`$CFA3`), and a pair's two streams both write it, so a reader gets the last writer and
   cannot tell which chip asked. A second byte beside the first gives each half its own --
   the pair's claim path zeroes both, the mono path keeps using the first.
3. **A one-stream play on a named chip.** The mono modes always drive `$D400` and
   `sidPlayDual` fixes stream 0 there, so "play SID 2 only" is a mode of its own: one
   streamed file, `SidChipLo/Hi` from the config, `sidStreamCount = 1`. A few bytes and
   one mode number -- without it, playing the right half alone would put it on the wrong
   chip and it would not sound like itself.
4. **Not for the editor, but worth a decision: a bar counter.** `FLG` is the player's only
   structural channel, and it is a convention each tune invents. The obvious source -- the
   per-voice `WorkMeasureLo/Hi` -- turns out to be the `MS#` command's operand (the tune's
   *declared* measure, never advanced), so a bar number has to be either counted by the
   player from the tempo in force or taken from `MS#` and published. The work list carries
   the three options and their costs (A4).

### 13.5 Play from the cursor, for a pair

The silent fast-forward counts jiffies of the play, and each half's own tempo decides
which row those jiffies reach, so a pair written at one tempo lines up and one that is not
lands each half where its own tempo puts it -- which is what the music does anyway.

### 13.6 Costs and open questions

- **Three more windows, and every one of them is the player's.** The window service is six
  256-byte windows today -- 1,536 bytes -- and nine for a pair, 2,304. The editor's three are
  one per *voice* -- each lane's stream pointer sits on its own page, which is why three
  cover a whole score -- and they are shared between the halves, so nothing about editing a
  pair asks for a fourth window. What grows is playback: `kSidPlay` mode 2 pages three
  windows per stream, and both streams tick in lockstep, so six pages must be resident at
  once -- 3-5 today, 3-8 for a pair. Six pages become nine, and `musedit`'s row in
  `check-pool-budget.ps1` goes from **105 of 113 (margin 8)** to 108, margin 5 -- before the
  editor's own new code and before the per-stream clock if that costs `sid.lib` a page. The
  row is `code 69 + sprite 1 + mouse 2 + fsread 2 + fswrite 8 + sid 17 + malloc 6`: twenty-
  seven of those pages are the libraries the editor needs while it edits, so 8 is the whole
  margin, not the twenty the raw count suggests.
  - **Why 256 bytes.** The REU transfer length is a parameter and the pool's page size is
    only its allocation granularity, so a window of any length would DMA. 256 is simply the
    size that makes the addressing free: a command's place in the file is two numbers the
    player already holds -- the offset's high byte is *which* page, its low byte is *where in
    the page* -- and with the window sitting on a page boundary the address is the window's
    page with that low byte. The byte that remembers which page a window holds is enough for
    the same reason: a 64K file is exactly 256 pages.
  - **A smaller window is a trade, not a rule -- and a cheap trade.** At 128 bytes the player
    would remember two things per voice instead of one (which 128-byte block a window holds,
    and which half of the pool page it sits in) and compute a command's address from `$12B4`
    (window 37, byte `$34`) instead of copying it out of the offset. Counted off the
    instruction listing, `sidWinSeat` goes from **43 cycles to about 62**: a second comparison
    for the half, and `and #$7f` plus an `ora` to build the address. The player seats a window
    for every command it reads -- call it six a jiffy, three voices at two events each -- so
    that is about **115 of the 16,667 cycles a jiffy has, 0.7%**, plus roughly 20 bytes of
    code and three bytes of library data, and page fetches twice as frequent at half the
    size. For scale, the pair's own shadow swap is two saves and two loads of 366 bytes every
    jiffy: about **9%**.
  - **So why not take it?** Because it buys nothing yet. It is the lever to pull if the pair
    does not fit -- 13.7 is that route, worked out.
  - **A larger one does not pay either**: at 512 bytes, three windows are the same 1,536
    bytes as six of 256, so the resident cost is identical and the offset-to-address
    identity is lost.
  - **They cannot be lent to the editor's three.** The editor keeps drawing and walking
    *during* a pass (the playhead scrolls by fetching new lines), and the player needs both
    halves resident while the score shows one -- a window is a page each side writes.
  - **They cannot be shared between the streams.** Three windows hold the three voices'
    current pages, and a pair needs both sets at the same instant; re-paging one set through
    the other would cost three fetches per stream per jiffy (about 1.5 KB of DMA every
    16,600 cycles) plus a player mode of its own, to save three pool pages the editor has.
  - Take them at startup or on the first pair play; the lazy route spends them only when a
    pair is actually played, and a full pool then costs the pair rather than the editor.
- **One more scratch file**: another 65,280 bytes of REU filesystem while a pair is open.
- **Code**: a second FS record, a half flag, the window re-seat, a 20-byte pair config,
  two keys and the head marker -- a page or two, which the pool has.
- **Undo across a switch**: a record that names its half, or a stack that clears on the
  switch and says so.

### 13.7 If the pool runs out: 128-byte windows

**The trigger.** `musedit` sits at 105 of 113 with margin 8, and a pair spends it: +3 for the
second stream's windows, +1 or 2 for the half-switch round, and +1 of `sid.lib` if the
per-stream clock costs a page. Two pages of margin is too thin for a task still being
written.

**Before this, shrink.** The cheapest page is the one the change does not need: a shared
path, a duplicate dropped, a rarely-taken branch living in an existing page's free run.
This section is what comes after that, and it is worth knowing the numbers before taking it:
nine 128-byte windows are 1,152 bytes, **five pool pages where six 256-byte ones take six**
-- so a pair then costs one page *less* than the mono editor does today.

**What changes -- all of it in one go**, so the library and the editor speak one block size:

| where | what |
|---|---|
| `sidplay.inc` data | `StreamPage` (3 B, the offset's high byte) keeps its job; add `StreamHalf: .byte 0,0,0` for the low byte's top bit -- together they are the 9-bit block number a 64K file needs at 128 bytes a block |
| `sidWinSeat` | compare the high byte **and** the half; the address is `win page OR (lo AND $80)` : `lo AND $7F` |
| `sidWinFetch` | fetch 128 bytes (`kArg+6/7` = `$80/$00`) from `StreamPtr + block * 128` -- `StreamPtrMid + StreamPage`, with `StreamHalf` choosing `$00` or `$80` in the low byte |
| `musedit` window service | the same two changes in `muWinSeat`/`muWinFill`: index and compare in 128-byte blocks |
| `check-pool-budget.ps1` | `$LiveMallocFixed['musedit']` 6 -> 5 |

**The price, counted.** `sidWinSeat` 43 -> about 62 cycles; six seats a jiffy makes that
~0.7% of a jiffy. Page fetches twice as often at half the size, so the DMA volume is
unchanged and only the per-call setup doubles. Roughly 20 bytes of code in each of the
library and the editor, and three bytes of library data.

**It changes no behaviour** -- same file, same events, same registers -- so
`tests/vice/sidstereo.py` and `tests/vice/session.py` are the regression test as they stand;
what to watch is the pair's own tempo, which is where a window bug would show first.

### 13.8 If the windows stay 256 bytes: does the rest fit?

**Pages.** `musedit` is 105 of 113 today, and the work lands as:

| item | pages |
|---|---|
| `musedit` as it stands | 105 |
| six player windows, nine in all | +3 |
| the editor's own work -- two more name buffers (`<base>.str`, `<base>.wrs`), the 20-byte pair config, the two keys, the half switch, the second save, about 400 bytes | +2 |
| `sid.lib`, if the per-stream clock and the one-stream mode tip it from 17 to 18 | +1 |
| **total** | **111 of 113, margin 2** |

So yes, it fits -- with two pages to spare, which is only enough if three things hold.

1. **Nothing new in zero page.** The window is 229 bytes, `$0B`-`$EF`, and asserted at both
   ends, so it is exactly full. The half, the play set and the second file record go where
   the editor already keeps such state: the **code image** (copied per instance by the
   loader, direct addressing, 1 byte each) and the **instance buffer**, which has some 70
   bytes spare between the logged-command arrays ending at 173 and the head's scalars at 245.
2. **The pair path reuses the mono path.** Two pages is about 500 bytes, which is enough for
   a config builder, a mode byte and two keys -- not for a second copy of the play loop. The
   second stream is another 9 bytes in `sidCfg`, not another routine.
3. **`sid.lib` stays at 17 pages.** Its three additions (the play clock, the tune flag and
   the one-stream mode) are about 50 bytes and the library's last page has some 107 spare,
   so they fit without a page. If a later item does need one, the first answer is to make
   the item smaller -- share the path, drop a duplicate, let a rarely-taken branch sit in the
   free run of an existing page -- and 13.7 is what comes after that, not instead of it.


