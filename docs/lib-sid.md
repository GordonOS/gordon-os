# `sid.lib` — Library Reference

The COMPUTE!'s Enhanced Sidplayer as a shared library: play a `.mus` tune —
from a buffer in RAM, or straight out of the REU filesystem — and silence the
SID. It is the player body that `sidplay.tsk` wraps, so any task can play music
without carrying a copy of the player — `sidplay.tsk` itself is **1,117 bytes / 107
fixups**, five of its own pages.

| | |
|---|---|
| Lib ID | 5 |
| Entries | 2 (`kSidPlay`, `kSidHush`) |
| Load policy | **lazy** — the first call cold-loads it; declare `libMask` bit 5 (`$0020`) |
| Call indices | 31–32 (jump entries patched via `libJumpLo/Hi`, restored via `libColdOp/Lo/Hi`) |
| Kernel entry points | `kSidPlay` (`$FF7E`), `kSidHush` (`$FF81`) |
| Source | `src/libs/sid.asm` (player body: `src/libs/sidplay.inc`) |
| Pool footprint | 17 pages (4,350 bytes of code, 683 fixups) |

> The two entry points are **not** in the `$E000` jump table — that table is
> full (its only free byte is `$E119`). They are ordinary 3-byte stubs in the
> free block at `$FF7E`, exactly like the five `kSprite*` stubs in the `$CDDE`
> pocket, and they are the *last thing assembled* in the kernel.

`kSidPlay` has **one entry and two modes**, because the call-index space has no
room for a third: `A` says where the tune comes from (0 = RAM, 1 = a file in the
REU filesystem). Everything else — the delay, the repeats, the transposes,
blocking, ownership — is identical, and so is the sound.

**Only an exact `1` asks for the REU**; every other value takes the RAM path. Set `A` on
every call and do not rely on that: a wrong mode is not a quiet failure. Mode 1 reads the
first nine bytes of whatever `kPtr` points at as a config block — so a caller that handed
it a tune image turns the image's three size words into window pointers and DMA's 256 bytes
from a garbage filesystem offset into them.

## Before you call

- **Declare ZP `$02-$0A`** (base 2, length 9) in your task header. This is not
  optional and it cannot be delegated: the player's scratch is remapped into
  that range, and **a library cannot declare ZP** — only a task header has
  `zp_base`/`zp_len`. The play loop yields with `sysSleep`, so the scheduler
  swaps ZP on every jiffy; with any other region the song's state is swapped out
  from under a running tune. The library's manifest entry declares this range as
  `zpReserved`, so the C build keeps cc65's `ZEROPAGE` variables clear of it and
  rejects a C task whose declared window does not cover it (`csid` uses
  `$02/$50`).
- **Own your tune — as a buffer, or as a file.** `kSidPlay` never allocates and
  never touches the REU filesystem. A library's `libMask` is structurally `0`, so
  a library that called `kReuFindFile`/`kReuLoad` would hold no filesys reference
  and `fsread.lib` could be freed under a running player. So **you** either load
  the tune into a buffer (`kReuFindFile` → `kMalloc` → `kReuLoad`, mode 0) or just
  find it and hand over its offset plus three windows (mode 1, see *Streaming*
  below). Either way the library references no filesystem entry of its own.
- **Declare `libMask` bit 5** (`$0020`) so the library is refcounted to your
  task: loaded on demand, freed when the last declared task exits.
- **`kReuFindFile`/`kReuLoad` are kernel entries, so a wrapper needs no library
  at all** (`sidplay.tsk`, `src/libs/sid.asm`'s reference consumer, declares only
  `sid.lib`). A declared library stays resident until the task *exits*, so holding
  `fsread.lib` you only needed once costs its pages for the whole song — on a
  loaded system enough to make the loader evict and restore other tasks around the
  player, which is audible as gaps in the music. Note it is **one-way**: see
  [`dynamic-libraries.md`](dynamic-libraries.md) § *Giving a library back early*.
- **Pass the image as stored**: a `.mus` file is PRG-like and opens with a
  2-byte load address, so the tune proper starts at image + 2. The library skips
  those two bytes for you — do not pre-adjust the pointer.
- **One player at a time.** The SID — or a pair of SIDs — is claimed by one task,
  and the player's state lives in one copy of the library's data, so the second
  caller is refused.
  `libStartPage` for `LIB_SID` is `$FF` until the library is really loaded, so a
  page there means a player owns the chips — the shell reads that byte (with the
  target's `libMask`) and refuses `run` of any task that declares `sid.lib` while
  it is loaded, with `? sid.lib in use`.
  That check needs the target's `libMask`, which is in the binary's header, so
  `run` of a task that declares any library opens the file **twice**: once to read
  the header and once to load it. It is the right trade — a load that fails on the
  pool never returns to the shell — but it is why a run costs two FS opens, and
  the header read leaves `kArg` alone precisely so the load can follow it.

## `kSidPlay` — play a tune at a given speed

- **Input:** `A` = mode — `0` = `kPtr` is the `.mus` image in RAM, `1` = `kPtr`
  is the 9-byte config block described under *Streaming* below, `2` = a `.mus` +
  `.str` pair on two chips (a 20-byte config, see *Two chips*), `3` = **mirror**:
  one streamed tune whose every register write also goes to the chip named in
  `kArg+6`/`kArg+7` (page-aligned, `$DE` for `$DE00`), `4` = **one streamed tune on
  that same chip alone**, so the right half of a pair can be heard on its own chip
  (`$D400` is left untouched); `5` and up are refused.
  `kPtr`/`kPtr+1` = that pointer; `kArg` = delay, the
  scheduler ticks slept per jiffy **on a machine at 100%** (`0` is forced to `1`,
  because a delay of 0 would be a tight loop — the library scales it by the machine's
  speed); `kArg+1` = repeats, `0` = repeat forever, `1` = play
  once, `2`–`255` = that many plays; `kArg+2` = transpose in **octaves** and
  `kArg+3` = transpose in **semitones**, both signed (`0` = none) and both **on top of
  the machine's own compensation** (see *Tuning* below). The two have
  **opposite sign conventions**, because each is added where the player already had a
  field: `kArg+2` is added to the **halving count**, so `+1` is one octave **down**
  (`$FF` is one octave up); `kArg+3` is added to the note's half-step total, so `-12` is
  an octave down. **Keep `kArg+3` within one octave either way**: the note path carries a
  half-step total into an octave exactly once, so a total that would need a second carry
  leaves the half-step outside the 12-entry frequency table and the note comes out at the
  wrong pitch.
  **Set both on every call** — they are read at the call, and an unset
  byte is whatever the last task left in the `kArg` block.
  `kArg+4`/`kArg+5` = **the jiffies to play silently first**, little-endian,
  `0` = start at the tune's first row. **A caller that wants the first row must write
  0 to both** — the same rule as the transposes: unset, they hold whatever the last
  kernel call left in the block (`kReuFindFile`/`kReuLoad`/`kLibHold` all clobber
  `kArg..kArg+5`), and the tune starts part-way in. This is how a caller starts part-way through
  the tune: the format has no seek, so the pass runs from the first row with the
  volume nibble masked, one jiffy after another as fast as the CPU allows, until it
  has played that many — every command takes effect, so the sound state is the tune's
  own and the published jiffy count (`SID_POS_TICK`) is already at the start row. Only
  the SID's own envelope generators run at the compressed speed, so a note already
  sounding when the mask lifts is caught earlier in its envelope than a real-time pass
  would leave it. **Latched at the call**, before any DMA can walk over the block's
  tail, but still caller-owned: set them on every call.
- **Output:** `C=0` — the tune played and the SID was hushed. `C=1` — refused,
  another task is already playing.
- **Clobbers:** A, X, Y, `kArg`+0/+1 (the sleep uses `kArg+1`).
- **Blocks** (politely): the task sleeps `delay` ticks per jiffy, so it yields
  the CPU and the 60 Hz scheduler tick is the player's jiffy clock. A **fast-forward**
  (`kArg+4`/`kArg+5` non-zero) is the exception: it ticks without sleeping, silently,
  and is preempted like any other work, so it costs the pass's own cycle count rather
  than its playing time. The call
  returns when the repeats are done — or earlier if `kSidHush` asks it to stop.
- **Returns with the SID silent** and the owner released.

```asm
        lda #<song              // the kMalloc'd buffer
        sta kPtr
        lda #>song
        sta kPtr+1
        lda #1                  // 1 tick per jiffy AT 100%: the tune's own tempo
        sta kArg
        lda #0                  // 0 = repeat forever
        sta kArg+1
        lda #0                  // no transpose: the library answers the machine
        sta kArg+2              //   (+1 in this field is one octave DOWN)
        lda #0                  // no semitone offset
        sta kArg+3
        lda #0                  // mode: the image is in RAM at kPtr
        jsr kSidPlay
        bcs refused             // someone else owns the SID
```

`delay` is **the tune's tempo on a real machine**: one jiffy of music per `delay`
emulated jiffies, so `1` plays the file as written and `2` plays it at half speed. The
library multiplies it by the machine's speed (`sysSpeedShift`), because a faster machine's
jiffies are shorter and it has to sleep more of them per note — so `sidplay commodo 2` is
half the file's tempo *on any machine*, and no caller compensates the emulator.
`gortris`, `godzi` and `grknoid` all pass 1 (`GT_MUSIC_DELAY`/`GZ_MUSIC_DELAY`/
`GK_MUS_DELAY`).

The **pitch** is compensated in the same place and the same way: `-speed 200` runs the
whole emulated machine at twice the rate — the SID's clock included — so every frequency
doubles and a tune would come out **an octave high**. The library adds the machine's own
shift in octaves down (that is why `+1` in the `kArg+2` field is one octave down), so
callers pass 0 and a tune sounds at its written pitch on any machine. A caller's own
offset is added *after* the tune's `TPS` and *after* the compensation, so a tune that
transposes keeps it; both are latched once per call, so the `sidInitSong` work-memory
clear cannot wipe them.

## Streaming a tune from the REU

A buffer costs `ceil(size/256)` pool pages, so playing from RAM makes a tune's length a
memory question — the largest bundled tune is 18 pages, and a bigger one does not fit at
all. Mode 1 removes it: the file stays in the REU and the player pages it in, so the RAM
cost is **three fixed 256-byte windows** however long the tune is (the filesystem's 16-bit
size field is the only ceiling, 64 KB).

The player addresses a command by **file offset**, and turns an offset into an
address two ways:

     mode 0   address = SidBase (the image's base) + offset
     mode 1   address = winHi : offsetLo

Mode 1 works because each window is **page-aligned and exactly 256 bytes**, so a
command's address is its window's high byte over the offset's low byte — no
arithmetic at all. That is safe because every command is a 2-byte pair at an even
offset, so a command and its option byte can never straddle the end of a window:
crossing a page boundary simply refills the window before the next command is
read. The player refills lazily — a voice's window is only reloaded when that
voice's offset moves into a different page — and `katmand` (18 pages, 142 s)
needs **17 reloads** for the whole song, about 400 cycles each, inside a jiffy
of ~19,600.

**The config block** (9 bytes, in *your* RAM; the player copies it at entry):

| Offset | Contents |
|---|---|
| +0 +1 +2 | the file's filesystem offset, lo/mid/hi — from `kReuFindFile` |
| +3 +4 | voice 1's window pointer (lo, hi) |
| +5 +6 | voice 2's |
| +7 +8 | voice 3's |

Every window must be **page-aligned** (`lo` = 0), 256 bytes, not overlapping, and
must not move while the tune plays: the player keeps no other record of them.

```asm
        lda dataPtr             // name of the tune, screen codes, null-terminated
        sta kArg
        lda dataPtr+1
        sta kArg+1
        jsr kReuFindFile        // -> reuFsPtr (24-bit FS offset), reuFsRemain (size)
        bcs noTune

        lda #3                  // three pages: one window per voice
        jsr kMalloc             // -> kPtr = a page-aligned block
        ...                     // fill the 9-byte config:
                                //   +0..+2 from reuFsPtr, +3..+8 the block's
                                //   first three pages (all three low bytes are the
                                //   block's own, because it is page-aligned)

        lda #1                  // mode: paged from the REU
        jsr kSidPlay
```

Two things make this cheap for the caller. The page fetch is `kReuDmaRange`, a
**kernel** entry that takes the filesystem offset and the destination, so the
player needs **no library at all** to read the file — nothing to hand back with
`kLibHold` before the music starts. And nothing is copied up front: the
player reads one page per crossing, so starting a tune is a single 256-byte DMA
whatever the file's size.

`kReuDmaRange` takes its source offset from the **kernel-global** `reuFsPtr`, so
the fetch stores that and DMA's with interrupts off (`php`/`sei`) — otherwise
another task's filesystem call could land in between and read 256 bytes from
somewhere else entirely. It clobbers `kArg..kArg+5` and the filesystem's own
scratch, which no caller of `kSidPlay` can observe.

**What you give up.** Nothing about the sound: the player is read-only on the
image, the file holds no absolute addresses (streams are located from the size
words, jumps go through runtime phrase slots), so paging needs neither relocation
nor fixups. What you do not get is a seek — the format has none — and the read
pattern is a voice's own stream walked forwards, which is why one window *per
voice* is required: **one shared window would reload 1,724 times** across
`katmand` instead of 17, because the three streams start pages apart and every
jiffy reads all three.

## Two chips — a pair, and the mirror

`kSidPlay` with `A = 2` plays a **pair**: `<name>.mus` on `$D400` and
`<name>.str` on a second SID, both paged from the REU. The caller's config block is
**nine contiguous bytes per stream** — the 3-byte filesystem offset, then that
stream's three windows as lo,hi — the left stream first, then the right, then the
second chip's base at `+18/+19`; `sidInstallStream` copies a stream in one go, so a
layout that is not 9+9+2 hands the player a window pointer it will DMA from.

**The two streams may name the same three windows, or six different ones.** The player
records which stream filled each window (`WinFilledBy`), and a seat that finds a
different stream's mark decides from the config: when both streams name the *same* three
the window was overwritten, so it refills before trusting it; when they name six
different windows the one this stream names still holds its page, so the seat is taken
and no DMA happens. A shared set therefore costs **three pages less** and one page DMA
per voice after every swap, while six separate windows cost that DMA only when a voice
crosses into another page. The two sets must be identical or disjoint — the check reads
the first voice's window page out of `sidCfg`, so a half-shared pair is read as disjoint.
`sidplay` names six, and so does `musedit` (windows 3-5 and 6-8).

The player keeps **one** stream resident; the other waits in a per-stream REU
shadow (`$F9:$4000` and `$F9:$4200`) and is swapped in for its own tick, so the two
voices stay in step and no task-visible state doubles. Only one task may play at a
time, and the second chip's base is published at `$401E/$401F` so `kSidHush`,
`sidrst` and `kill` can silence a chip whose player is gone.

**Each stream publishes its own play clock.** `SID_POS_TICK` (the position block's
`+6..+7`) counts stream 0's jiffies and `sidPosTick2` (`$4048`, `kernel-shared.inc`)
counts stream 1's: the two tick in lockstep but each counts only while it has a voice
on, so a single 16-bit count cannot follow both. A reader that wants the right-hand
half reads the second; a mono play leaves it at zero.

⚠️ **A pair ticks its two streams one after the other inside a jiffy**, so chip 2 is
always written a few hundred cycles after chip 1. When both streams play the *same*
tune that offset is audible as a small phase difference between two otherwise
identical voices — no pitch difference (the register values are equal), but a
different sum. `A = 3` is the answer for that case: **mirror** mode streams one
tune and writes every register to both chips through `sidOut`, four instructions
apart, so the two chips receive identical values *and* identical timing. It takes
the second chip's base in `kArg+6`/`kArg+7` and refuses a base whose low byte is not
zero, because the mirror reuses the same register offset for both chips.

**One stream on the second chip alone is `A = 4`**: the same 9-byte config as `A = 1`,
the same page-aligned base in `kArg+6`/`kArg+7`, and every register write goes to that
chip while `$D400` is left untouched. The base is published at `$401E/$401F` exactly as
a dual play publishes it, so `kSidHush`, `sidrst` and `kill` can still reach the chip
once the player has gone. A caller that hands it the `.str`'s filesystem offset plays the
right half of a pair on its own; `sidplay`'s mode `6` is that caller with `<name>.mus`, so
it plays the *left* channel through the second chip.

## Tuning

**The machine's speed is declared once, not compensated per call.** `speed <percent>`
sets `sysSpeedShift` — the speed the whole machine runs at relative to real time, as a
signed power of two — and this library applies it to every tune: the pitch moves one
**octave** per step and the `delay` scales by the same step. Both are no-ops on a machine
at 100%, and both are exact, because only powers of two are accepted (25 50 100 200 400
800): the pitch lever is a whole octave, so a speed between them could not be compensated
at all. The pairs above 200% are accepted and not recommended: they mean an emulator running
faster than real time, which no real machine declares. One octave down is what 200% needs,
and two or three take the tune below the SID's usable range, so the pitch comes out wrong
rather than merely fast.

**Why any of this moves the pitch: a SID voice's output frequency is the register value
scaled by the clock feeding the chip** — its 24-bit accumulator is advanced by that clock —
so this is arithmetic, not an emulator quirk, and nothing on the chip can compensate for it.
Speeding up the *CPU* alone does not move it: a **C64 Ultimate** runs its turbo as a CPU
speed setting (up to 48x, 64x on an Elite-II) that grants the CPU more of the fast system
clock's time slots while the VIC keeps priority and the bus, SID sockets included, stays at
1 MHz — so the SID is clocked as it is at 1x, **there is no pitch shift**, and `speed 100`
(what `REU-C64U.bin` declares) is all that machine needs. A *master-clock* change — an
emulator's `-speed`, a bus overclock — is the case that does move it.

**PAL and NTSC differ by the same physics in a smaller amount.** The system clock follows
the video standard (985248 Hz PAL, 1022727 Hz NTSC), so one register value sounds 3.8% —
0.646 semitones — higher on NTSC, and the archive's note table is the NTSC one: `$861E` is
C7 on a 1022727 Hz clock to the last bit.

**The library carries both tables and picks one, so a tune is in tune on either machine.**
`sidDetectVideo` runs once per library load — the first `kSidPlay` of the session — and its
answer (`DataVideoStd`) is read by the note path on every note: `0` selects the archive's own
table, `1` selects `DataNoteFreqLoPal`/`DataNoteFreqHiPal`, the same twelve notes scaled by
NTSC/PAL — stored deliberately **one octave down**, because the scaled B7 needs `$106D0` and
no 16-bit register holds it. An octave down every entry fits, and the note path puts the
octave back — a PAL note is halved **one time fewer** than its octave field says, and an
octave-7 note is **doubled** instead. The tuning is therefore exact on all twelve notes
except **B at octave 7**, where that doubling meets the clamp at `$FFFF`: 45.5 cents flat on
the highest note alone, against 64.7 cents flat on all twelve with no compensation at all.
⚠️ **Clamping in the table instead is the trap this design avoids**: the octave halving
divides whatever is in the table, so a clamped entry comes out 45-52 cents flat in *every*
*octave*, and one sour pitch class is far more audible than a tune that is uniformly flat by
a little. Nothing else about a tune changes: the tempo, the jiffy and the `kArg+2`/`kArg+3`
transposes are the same on both standards.

The machine's video standard is **measured from the VIC, never read from the KERNAL**: the
documented `$02A6` is that ROM's *RS232 baud-table selector*, filled in when RS232 is used,
so on a machine that never opened RS232 the byte holds whatever RAM held at reset — `0`, the
"NTSC" answer, on an emulator that never opened it. PAL wraps at 312 raster lines and NTSC at
263, and lines 263-311 are visible only through `$d011`'s ninth bit, so the detection polls for
that window: it reads the register for a PAL frame's worth of iterations and a machine that
never shows a line past 262 answers NTSC. It costs ~20 ms, once. `DataVideoStd` sits outside
the work window `sidInitSong` clears (asserted in the source), so a song restart does not
re-measure, and the flag is a plain byte rather than a work variable for that reason.

The **filter cutoff** tables are in cutoff-register units and the **vibrato and portamento**
rates are absolute register-unit deltas; both are used exactly as the archive wrote them.

**The jiffy is a CIA timer, not a display frame.** The tick runs at ~60 Hz on both
standards, so a tune's tempo, the blink and the key repeat take the same real time on either
machine. Anything gated on `frameCount` follows the *display* frame instead: 50.1 a second
on PAL against 59.8 on NTSC, so a game that paces itself in frames runs ~19% faster on NTSC.
That difference is accepted — a game's pace is its own business, and no game scales its frame
counts for the video standard.

## `kSidHush` — silence the SID

- **Input:** none. **Output:** none. **Clobbers:** A, X, Y.
- **With no player running** it is a plain silence — the same 25 writeable
  registers (`$D400-$D418`) that `sidrst.com` zeroes directly.
- **With a player running** it also raises the stop flag: the player hushes and
  releases the chip as it leaves its loop, **whatever its repeat value was**.
- ⚠️ **It does not clear the owner.** Clearing it here would let a third task
  claim the player while the current one is still inside its loop. The owner is
  released by the player itself, or reclaimed by liveness (below).
- ⚠️ `sidrst.com` deliberately keeps its own direct register pokes: loading a
  14-page library to zero 25 registers would be absurd, and the "stop a running
  player" half is only wanted while a player is alive. `kill.com` pokes the very
  same 25 registers for the same reason — see "Cleaning up after a kill".

## The tune's flag — `FLG`, published to tasks

A `.mus` file's `FLG` command writes its operand to **`sidFlag`**, a fixed
kernel-data byte at `$CFA3` that `src/tasks/kernel-data.inc` names for every task
build:

```asm
        lda sidFlag             ; the last FLG the running tune executed
        cmp #3                  ; tune-defined: "verse over, chorus next"
        bne noChange
```

- **Any task can read it**, not only the one holding the library — that is the
  point of putting it in kernel data rather than in the player's work memory. It
  is the host-poll channel the original player gave its host program: a routine
  running alongside the music watched the byte and changed the border, ran an
  animation or printed a line of words.
- **`kSidPlay` zeroes it when it claims the SID**, so every tune starts at 0 and a
  reader never sees the value a previous tune left behind. Nothing zeroes it when
  a tune *ends*, so the last value stays readable after the player has returned.
- ⚠️ **It is a LEVEL, not a queue.** Two `FLG` commands between polls collapse into
  the second one, so a reader cannot count events with it. For "do this at that
  point in the tune" it is exact; for "do this for every note" it is not.
- ⚠️ **It is not "a tune is playing".** `sidOwner` is the authority for that, and it
  is not published. A stale flag left by a stopped tune looks like a live one.
- **Worked example.** `music/cpcts04.mus` puts an `FLG` at each landmark of the
  fugue (codes 1-21: the subject, the tonal answer, each middle entry, the two
  stretti, the cadence) and `bchdemo` prints the caption for the code it reads --
  the music describing itself as it plays.
- **A pair publishes one flag per stream.** `sidFlag` (`$CFA3`) carries stream 0's
  operand and `sidFlag2` (`$404A`) stream 1's, so each half of a pair has its own and a
  reader picks the chip it cares about. Both are zeroed when a player claims the SID.

## The measure a tune declares — `MS#`, published to tasks

`MS#` says where the music has been placed, and the player publishes it: **`sidMeasure`**
at `$404B` (stream 0) and **`sidMeasure2`** at `$404D` (stream 1), each a plain 16-bit
`0-999` value, both named in `src/tasks/kernel-data.inc` for every task build:

```asm
        lda sidMeasure          ; the measure the tune declared
        lda sidMeasure+1
```

- ⚠️ **It is a DECLARATION, not a position.** A `.mus` file issues `MS#` to state which
  measure the stream is starting; the player stores that operand and **nothing advances
  it**. A driver that wants "how far in" reads `SID_POS_TICK`/`sidPosTick2` (the played
  jiffies) and its own tempo, not this.
- **The operand is decoded, not copied.** The command byte carries the measure's high
  part in its two top bits (`aa011110`), so the published word is
  `(aa << 8) | operand` — a number a reader can use as it stands.
- **Both are zeroed when a player claims the SID**, for the same reason `sidFlag` is: a
  reader must not see the previous tune's declaration. They are not cleared when the
  tune ends.
- **A pair declares one measure per stream**, so a pair written in step says the same
  thing twice and a pair whose halves disagree says each in its own word.

## Ownership, and why a stale owner heals

`sidOwner` holds the slot of the playing task (`$FF` = free) and `sidStop` is
the stop request. The claim is a **check-and-set with interrupts off** — no
syscall may run inside that window, because the syscall dispatcher switches
tasks with `I` set. A recorded owner whose slot is not ALIVE is taken
over, because a **killed** player never runs its hush: without that test a
plain flag would lock the SID for the rest of the session after one `kill`.
(That is why `sidrst.com` exists at all — a `kill` leaves the chip holding
the note the player last wrote, and only a register poke silences it. `gortris`
and `godzi` avoid the problem by owning the player: they call `kSidHush` on the
way out, so nothing is left playing.)

## Cleaning up after a kill

A killed player never runs its own hush, so `kill.com` clears the chip itself
when the task it is killing — **or the task that spawned it** — declared
`sid.lib`. It asks `dynTaskLibMaskLo` (bit 5) **before** the kill, because
`sysKill` frees the victim's dyn entry, then zeroes `$D400-$D418` with the same
write set as `sidrst` (no library call, so none of the library's pages are loaded to do it).

Why the declaration and not the owner: `sidOwner` lives in this library's own
data — relocated into pool pages — so no task can address it, and the library
offers no query entry. The declaration is the right question anyway, because
both music demos play through a **thread child**: the child is the SID owner but
has no dyn entry at all (the declaration is on the parent), so the parent is
asked too — which is what makes `kill <demo.0>` work as well as `kill <demo>`.

The one case it cannot tell apart: two tasks declaring `sid.lib` where the
killed one is not the player (e.g. `sidplay` playing while a *refused* `gortris`
is killed). The chip is still cleared — a live player simply re-writes its
registers on its next tick, so the cost is a glitched note, not a stopped tune.
Silence-on-doubt is deliberate: the drone is permanent, the glitch is not.

## Who uses it

| Caller | What it does |
|---|---|
| `sidplay.tsk` | The wrapper: `run sidplay <name> [delay] [repeats] [transpose] [mode]` — finds the `.mus` in the REU FS and then plays it **either way**: up to three pages it `kMalloc`s a buffer sized to the file and loads it (mode 0); bigger than that it streams it through three windows (mode 1), so the RAM cost stops following the tune's length. The last argument selects the path for testing: `0` auto, `1` stream, `2` buffer, `3` a `.str` pair on two chips, `4` the left channel alone, `5` mirror one tune to both chips, `6` one tune on the second chip alone (the right half heard by itself). `axelf`, `jmsbnd`, `fuguegm`, `cpcts12` and `cpcts04` are the bundled six-voice pairs, and `run sidplay axelf` takes the pair path by itself. On failure it takes a screen, prints `? tune <name>` / `? load <name>` / `? no memory` / `? no player` / `? no .str` / `? no sid2`, waits for a key and hands the display back (a task with no screen cannot report anything). Full reference: [sidplay.md](sidplay.md) |
| `godzi` | Directly, from a thread child: it looks **both** modes' tunes up at startup (`commodo` and `fsonata`, via `kReuFindFile`, keeping each file's FS offset) and takes one three-page window block that both tunes share, so the child plays whichever the player selected, looping it while the demo owns the display. `1`/`2` switch the tune by rewriting the config's three offset bytes — no re-spawn, no allocation, no gap. `q` sets `gzMusQuit`, tells the child to stop, reaps it and frees the windows. Same `filesys`-held-for-the-session arrangement as `gortris` |
| `gortris` ([gortris.md](gortris.md)) | Directly, from a thread child: it looks `music/tetris.mus` up at startup (`kReuFindFile`) and takes a three-page window block, and the child calls `kSidPlay` in a loop over that config while the game owns the display. It keeps `fswrite.lib` unlike the wrapper — its hi-score table has to be *written*, and `kLibHold` is one-way, so both declared libraries stay held for the session |
| `grknoid` ([grknoid.md](grknoid.md)) | Directly, from a thread child: three **CGSC** archive tunes (`katmand`/`immig`/`firstdt`) one per mode, **streamed** through one three-page window block taken by the *task* at startup and freed on the way out, **after** the child has been reaped. A mode change rewrites the config's file offset and allocates nothing, so the pool sees one request per session and the RAM cost does not follow the tune's length (`katmand` is 18 pages if it is buffered). A tune that is not in the FS falls back to the attract tune rather than playing stale bytes. The game-over tune is a one-shot: when it ends the child hands the request back to the attract tune and sets `gkMusDone`, which is the cue the game-over screen waits on — so that tune always plays to its end. Two failures are handled separately: a `C=1` refusal **keeps the tune and retries** (the retry costs no FS read and no allocation), while a tune that is missing falls back to the attract tune and does not retry on a timer. `fswrite.lib` stays held for the session for the same reason as `gortris` (the score table is written, and the child re-reads a tune on every mode switch) |

## Writing a tune

`.mus` files are authored, not converted. `tools/gen-mus.py` is the generator:

```
python tools/gen-mus.py --from-midi <file> --bars 16   # write the shipped tune
python tools/gen-mus.py --build  music/score.mus      # the hand-written fallback score
python tools/gen-mus.py --decode music/commodo.mus    # list any .mus file
```

It carries the format (a PRG-style header, three per-voice command streams each
ending in HLT, then a NUL-terminated description) and the encoder/decoder for
every command the player implements; the score itself is a readable table at the
bottom of the script. `--decode` is the safety net: it was validated by decoding
`commodo.mus` (a real, working file) with zero unrecognised commands before any
tune was written with it.

Two things to know when picking a tempo. **The player's jiffy is the unit of note
duration**, and `kSidPlay`'s `delay` is how many scheduler ticks are slept per
jiffy — so at the game's `delay 2` a tune plays at **half** the tempo written in
it (`tetris.mus` is written at 150 M.M., so it sounds at 75). Under VICE's `-speed 200`
that written tempo is heard at ~150 M.M. of wall clock, which is deliberately where the
game wants it — see *VICE speed, and the blink / repeat timings* in
[quick-start.md](quick-start.md). And a tempo should
be a multiple of 32 if 16th notes are used, because the player derives every
duration by shifting the tempo byte.

A MIDI is a better source of notes than a hand-written table, and the tool reads
one: `--from-midi <file> --bars N` takes the melody from the file's top velocity
class, the bass from the lowest note in each eighth (transposed as a line into the
SID's register), fits a chord to each half bar from the notes actually sounding
(preferring the key over a neat-looking inversion), and voices a harmony under the
melody from those chords.

The shipped tune's MIDI was made from a fan piano sheet — **NinSheetMusic sheet
574**, "Tetris – A Theme (Korobeiniki)", **piano arrangement by Olimar12345**,
credited there to **Hirokazu Tanaka**'s game arrangement, **Nintendo (C) 1989**.
The folk melody itself is public domain; the sheet is not, so only its notes are
used here, and the sheet, its PDF and the MIDI are not redistributed — rebuilding
the tune means supplying the MIDI. The credit is in `NOTICE` and
`reference/tetris/UPSTREAM.md`.

What the MIDI cannot supply is the SID's colour —
waveforms, envelopes, pulse widths — so those stay hand-written in the tool. The
shipped tune uses three different waveforms, one per voice (**sawtooth** lead,
**square** bass — pulse at `$0800` — and a **triangle** harmony), writes the lead and
harmony at the register the MIDI transcribes and the bass an octave below the register
the importer picks for it, and deliberately uses **no pulse-width movement and no
mid-song envelope changes**. The file carries no emulator-speed compensation and needs
none: a tune is written at the pitch it should sound, and the player moves it to the
machine's speed — under `-speed 200` the library's one octave down cancels the doubled
clock, and on a machine at 100% nothing moves at all. Its one piece
of movement is a **slight, quick vibrato on the melody only** (VRT 3 / VDP 12): the
player's vibrato amplitude is `rate * depth` in *frequency-register* units and its
period is `2 * rate` player calls, so 3 x 12 = 36 units is ~16 cents at A3 but only
~8 at A4 (a semitone is ~223 register units at A3, ~445 at A4) at roughly 5 Hz in the
game — which reads as richness on a held note. Much more than that stops sounding
expressive and starts sounding out of tune: rate 40 x depth 6, over a semitone of
wobble, was that mistake. ⚠️ VRT must be sent **before** VDP: VDP only arms the
vibrato, and its first flip reloads the counter from the rate, so a rate still 0 at
that point leaves the counter at 0 — which the ramp then reads as 256 calls of drift
in one direction. The MIDI's own form is A B, so
`--repeat-first` (default 8 bars) plays the opening phrase twice — the theme is
heard as A A B. Volume is set to the chip's maximum once, by voice 1: VOL is the
*global* `$D418` register, and the player ORs the option's high nibble into its
low nibble only, so the filter bits and bit 7 (voice 3 off, which must stay
clear) are left alone.

**The file does not loop.** A Sidplayer tune *can* repeat itself — HED marks the top of
a repeat section, `TAL` jumps back to it, and a count of 0 means forever — and the
shipped tune deliberately sends neither, so it plays once, all three voices halt, and
`kSidPlay`'s own `repeats` argument decides what happens next: `gortris` passes `0` (a
looping soundtrack) while `run sidplay tetris` takes the default `1` and stops after one
pass. A loop in the *file* makes that second case impossible, because `TAL` jumps back
**inside** the stream: the voices never all halt, the player never reaches its end test,
and the repeat count it was given can never be acted on. `tools/gen-mus.py` asserts that
no voice carries HED/TAL, so the split stays put.
`--midi-phrases` labels an arrangement's phrases (A B A B C …) if you need to find
the loop length first.

The file then ships itself: `tools/build-reu.ps1` seeds every `music/*.mus` into
the REU FS (base name ≤ 7 characters so the 11-character name limit holds), so
the same tune the game plays is one `run sidplay <name>` away. For the melody's
provenance — why there is no `sid2mus`, and why a `.sid` cannot be converted at
all — see [`reference/tetris/UPSTREAM.md`](../reference/tetris/UPSTREAM.md).

A direct caller is expected to work like the wrapper: load (or embed) the tune,
set `kPtr`/`kArg`/`kArg+1`, call `kSidPlay`, then free. Note that `kMalloc` and
`kReuLoad` both clobber `kPtr`, which is why the wrapper stashes the buffer
pointer in its instance data before it calls them.

### Editing a tune on the machine

`gen-mus.py` is how this repository authors a tune, but it is not the only way:
**`musedit` is a full editor for the same files** and runs on the C64 — see
[musedit.md](musedit.md). It opens a tune from the REU filesystem as a three-voice
grid, plays it through this library, and writes it back with `SHIFT`+`S`.

Twelve tunes ship in the image, and four of them are the archive's own worked
examples of the parts of the player that are hardest to learn from prose:

| Tune | What it demonstrates |
|---|---|
| `ringmod` | ring modulation — voice 1 modulated by voice 3, the modulator hidden with `3-O` |
| `syncmod` | oscillator sync — one melody in two voices, the second synced and re-voiced section by section |
| `layla` | the **software oscillator**: `LFO 1` with `MAX`/`SCA` rewritten note by note |
| `daytrip` | a voice modulated from **another voice's envelope** (`SRC 2`) rather than from the oscillator |

`run musedit <name>` opens any of them; `run sidplay <name>` just plays it. The
sources are credited in `NOTICE`.

The player reads its three modulation sources through an indexed load
(`lda WorkLFO,y` with Y = `SRC`), so the neighbours of the software oscillator are
part of that command's API: `SRC 0` is the software oscillator, `SRC 1` the sampled
`$D41B` (oscillator 3, or its noise register) and `SRC 2` the sampled `$D41C`
(envelope 3). Both are re-read once per jiffy in the tick, before the voices are
processed. A larger `SRC` reads further into the player's work bytes, which hold
values of 0-3 — a fixed small offset rather than a moving waveform.

## See also

- [`dynamic-libraries.md`](dynamic-libraries.md) — the library system itself
- [`lib-ipc.md`](lib-ipc.md) — the sibling library, and the opposite extreme:
  one pool page, no ZP contract, and a ring of shared state
- [`lib-filesys.md`](lib-filesys.md) — the calls a wrapper uses to load a tune
- [`lib-sprite.md`](lib-sprite.md) — the sprite API: the one library whose
  per-task state is kept by the *kernel* and swapped with the display
- [`reference/sidplayer-how-it-works.md`](../reference/sidplayer-how-it-works.md)
  — the player's internals (jiffy model, `.mus` format)
