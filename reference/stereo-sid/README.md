# Two-SID ancestors — Stereo Player and Stereo Editor

Reference material for adding a second SID to the GordonOS player. **Nothing in
this folder is built, imported or linked** — it is kept for study, exactly like
`reference/sidobj64.asm`, `reference/sideditor64.asm` and `reference/tetris/`.

The shipped player (`src/libs/sidplay.inc`, wrapped by `src/libs/sid.asm`) is
Craig Chamberlain's single-chip Enhanced Sidplayer. The programs here are the
originals written to drive a **second 6581**, and they are the models for:

- the second chip's address (`$DE00`, `$DF00`, or none) and how it is chosen;
- two independent player cores, one per chip, in one program;
- `.mus` + `.str` as a left/right pair (6 voices);
- per-voice left/right routing, notes-per-side switching, and right-channel delay;
- detecting that a second chip is fitted.

## Source

The disk images are **unmodified** copies from *Compute's Gazette Sid Collection
v1.47*, from the collection's `CGSC/00_Commodore64/` folder. The CGSC is a
public-domain collection of Sidplayer music and the programs that play it. The
Stereo Editor is freeware with its own distribution notice (see
`docs/stereo-editor-copyright.txt`); its `.d64` is kept whole, which is what that
notice requires.

| Disk | Program | Author | Notes |
|---|---|---|---|
| `disk/Stereo_Player_030.d64` | Stereo SID-Player 3.0 | Mark A. Dickenson, 1987 | earliest version here |
| `disk/Stereo_Player_040.d64` | Stereo SID-Player 4.0 | Mark A. Dickenson, 1987 | |
| `disk/Stereo_Player_070.d64` | Stereo SID-Player 7.0 | Mark A. Dickenson, 1987 | **full manual and hardware schematic on the disk** |
| `disk/Stereo_Player_080.d64` | Stereo SID-Player 8.0 | Mark A. Dickenson, 1987 | |
| `disk/Stereo_Player_100.D64` | Stereo Player 10.0/10.1 | Mark A. Dickenson, 1988 | notices 1-3 |
| `disk/Stereo_Player_102.d64` | Stereo Player 10.2 | Mark A. Dickenson, 1988 | the `stereo.dox` module API |
| `disk/Stereo_Player_103.d64` | Stereo Player 10.3 | Mark A. Dickenson, 1989 | latest player; two-frequency-table core |
| `disk/Stereo_Editor_10.d64` | Stereo Editor 1.0 | Robert A. Stoerrle, 1989 | **6-voice editor for two SIDs**; full manual on the disk |
| `disk/MiscUtils.d64` | SID Tuner 1.0 + `stereo.mod` | John L. Turner | a 6-voice parameter tuner built on Dickenson's module |
| `disk/Sid_Tuner_v21.d64` | SID Tuner 2.1 + `stereo.mod` | John L. Turner | |

The collection's own context is in `docs/cgsc-*` — the `00_Commodore64` readme,
the FAQ (including the VICE setup for a second SID at `$DE00`), the `.mus`/`.str`
duplicate rules, the full `.mus` format descriptions, and a curated index of every
stereo mention in the update logs.

## Layout

- `disk/` — the ten original `.d64` images, byte for byte.
- `src/` — the programs extracted from those images (PRG files, load address
  included), plus two `.mus`/`.str` test pairs.
- `docs/` — the manuals, notices and manuals-on-disk, converted from PETSCII to
  ASCII so they can be read in the repository.
- `disasm/` — mechanical disassemblies of the extracted programs.

## What the originals do

### The chip address

Both families use the same three choices, and the same two addresses:

| Setting | Meaning | Where it lives |
|---|---|---|
| `$CF` / `0` | no second chip (mono) | player's selector byte |
| `$DE` / `222` | second chip at `$DE00` | player's selector byte |
| `$DF` / `223` | second chip at `$DF00` | player's selector byte |

- **Stereo Player 7.0** keeps the page in `$0811` and cycles `$DF → $DE → $CF`
  with the `A` key; the mirror loop at `$4DFE` does
  `STA $D400,Y` then, if selected, `STA $DF00,Y` or `STA $DE00,Y`, for
  `Y = 0..$18` (the 25 writeable registers).
- **Stereo Player 10.x** does the same at `$4F19`, and also writes volume to
  **both** `$DE18` and `$DF18` when muting/restoring (`$16DB`, `$16DE`, `$16F7`,
  `$16FD`), because only one of the two addresses answers on a given machine.
- **`stereo.mod`** documents the selector as byte `$C013` (49171) with
  `0` / `222` / `223`, and patches the selected page into the operand of every
  SID store in its *right-channel* player core. Its left core stays at `$D4`.

### Two cores, one per chip

`stereo.mod` is the clearest model. It is two complete copies of the player body
in one 4 KB module: one at `$C0xx-$C8xx`, one at `$C9xx-$CFxx`, each with its own
work memory and its own IRQ. `SYS 49155` ($C003) installs both; `$C290` patches
and resets the right core, `$C940` swaps in the left core's IRQ, and each half is
started/stopped independently through 49172/49173. The linear listing shows both
copies' filter/volume stores at `$C2D6`/`$C96E`.

Stereo Player 10.3 carries two copies of the note-frequency tables (`$0CC3` and
`$17F5`), which is the same shape: one player per stream. It builds per-voice
base tables at `$0D33`/`$0D39` from `$D4` and the selected second page, so a voice
can be routed to either chip.

### The 6-voice pair

A 6-voice tune is a normal `.mus` file plus a `.str` file. `.str` is **not a new
format**: it is the same PRG header, three length words, three HLT-terminated
streams and description text, and it is simply the right-hand tune. The player
loads both and plays one per chip. The bundled examples in `src/` are a real pair
from the 7.0 disk (`evilways.mus` / `evilways.str`) and the SID Tuner's test pair
(`tunable.mus` / `tunable.str`).

The Stereo Player's other modes are worth knowing because they work on one
3-voice file:

- **STEREO** — each voice has a side and a notes-per-side count; the voice is
  written to the selected chip and flips sides every N notes.
- **EXTENDED STEREO** — the tune steers the routing itself with `FLG` values
  `255..238` (mono / left-only / right-only / flip / counter up / counter down,
  three values per track). See `docs/stereo-player-7.0-manual.txt`.
- **6 VOICE** — the `.mus`/`.str` pair above.
- **Delay** — the right channel is held back N jiffies (`notice3`), the effect the
  10.x player calls reverb.

### Detection (the editor)

Stereo Editor 1.0 probes the second chip at load and sets its base; it can also be
overridden from the Customizing menu. Its module `001` (`$9178`) writes `$13` and
`$11` to `$DE08` and reads `$DE08` back for `$02`, then writes `$03`/`$15` to
`$DE00` and reads `$DE02` for `$02`, returning `$FF`, `$02` or `0`. Module `006`
(`$6435`) mirrors the whole register file to both chips with the second base
patched into its store operand at `$644D` from `$600F`. Module `013` and `004`
click voices 1/2 on `$DE00`/`$DE08`. The address strings `NONE`, `$DE00`,
`$DF00` are in module `004`.

### Hardware

Two ways are documented:

- **Internal piggyback** (`docs/stereo-player-7.0-schematic.txt`): a second 6581
  stacked on the first, with pins 1-4, 8, 23, 24, 26 and 27 bent out; **pin 8
  (chip select) goes to pin 9 of IC U15 (74LS239)** to decode `$DE00`/`$DF00`,
  and audio comes out through a 2N2222 and an RCA socket.
- **SID Symphony cartridge** (Dr. Evil Labs, `docs/stereo-editor-sid-symphony.txt`):
  a plug-in cartridge with three more voices, endorsed by Craig Chamberlain.

## File inventory

### `src/`

| File | What it is |
|---|---|
| `stereoplayer7.0.prg` | Stereo Player 7.0, the version with the full manual |
| `stereoplayerv10.3.prg` | Stereo Player 10.3, latest |
| `stereoplayer8.0.prg` | Stereo Player 8.0 (intermediate) |
| `stereoloader-8.0.prg` | 8.0's loader |
| `stereo.mod.prg` | Dickenson's standalone two-chip player module, documented by `stereo.dox` |
| `stereo-editor-001.prg` | editor startup module: second-chip probe + MIDI detection |
| `stereo-editor-004.prg` | editor core: address selection, click tests, strings |
| `stereo-editor-006.prg` | editor playback: dual-chip register mirror |
| `stereo-editor-013.prg` | editor module: second-chip click/init |
| `stereo-editor-menu.prg`, `stereo-editor-boot.prg` | the editor's menu and boot |
| `evilways.mus`, `evilways.str`, `evilways.wds` | a real 6-voice pair with words |
| `tunable.mus`, `tunable.str` | SID Tuner's test pair |

### `docs/`

| File | What it is |
|---|---|
| `stereo-player-7.0-manual.txt` | the fullest player manual: modes, keys, address command, extended-stereo FLG table, hardware notes |
| `stereo-player-7.0-schematic.txt` | internal second-6581 modification |
| `stereo-player-4.0-manual.txt`, `stereo-player-4.0-schematic.txt` | 4.0 equivalents |
| `stereo-player-3.0-manual.txt` | earliest keyboard manual |
| `stereo-player-8.0-mini-docs.txt` | 8.0 key list |
| `stereo-player-10.x-notice1/2/3.txt`, `stereo-player-10.x-notice-updates.txt` | 10.x manuals and change notes |
| `stereo-player-10.x-errata.txt` | 10.x errata |
| `stereo-player-10.3-note.txt`, `stereo-player-10.3-notice*.txt` | 10.3 release notes |
| `stereo-player-module-api.txt` | `stereo.dox`: the module's SYS addresses and `0`/`222`/`223` selector |
| `stereo-editor-*.txt` | the editor's complete on-disk manual (52 pages), including `loading`, `foreword`, `customizing`, `play-options`, `sid-symphony`, `copyright`, `enh-sid-format` |
| `sid-tuner-1.0-docs.txt`, `sid-tuner-2.1-docs.txt` | SID Tuner manuals |
| `cgsc-00commodore64-readme.txt`, `cgsc-faq.txt`, `cgsc-duplicates-stereo.txt`, `cgsc-stereo-mentions.txt` | CGSC context |
| `cgsc-mus-format-a.txt`, `cgsc-mus-format-b.txt` | two descriptions of the `.mus` format |

### `disasm/`

| File | What it is |
|---|---|
| `stereoplayer7.0.asm` | recursive disassembly from the BASIC entry (`$080E`) |
| `stereoplayerv10.3.asm` | recursive disassembly from `$080E` |
| `stereo.mod.asm` | recursive disassembly from the documented API entries |
| `stereo.mod.linear.asm` | **linear** listing, full coverage of both player cores |
| `stereo-editor-001/004/006/013.asm` | recursive listings of the modules' entries |

The recursive listings follow control flow and mark hardware touches; the linear
listing covers code reached through jump tables at the cost of decoding data as
code. The second-SID stores are summarised in each listing's header.

## How the copies were made

```powershell
# list and extract a disk with VICE's c1541
c1541 -attach disk/Stereo_Player_070.d64 -list
c1541 -attach disk/Stereo_Player_070.d64 -cd <out> -extract
```

The text files were converted from PETSCII to ASCII (letters, digits and
punctuation preserved; block graphics become `.`; CR becomes a newline) and were
not otherwise edited. The disassemblies come from the repository's own tools:

```powershell
python tools/dis6502.py src/stereoplayer7.0.prg --entry 080e --asm
python tools/dis6502.py src/stereo.mod.prg --entry c000 --entry c003 \
    --entry ca08 --entry c272 --entry c290 --entry c940 --entry c957 --asm
python tools/dis6502-linear.py src/stereo.mod.prg c000 cf9f
```

The `.d64` images are the authoritative originals; the extracted PRGs are
byte-for-byte the files inside them, and the text and listings are derived.

## What to keep if we implement a second SID

The smallest useful set is: `disk/Stereo_Player_070.d64`,
`disk/Stereo_Player_103.d64`, `disk/Stereo_Editor_10.d64`, the extracted
`stereoplayer7.0.prg`, `stereoplayerv10.3.prg`, `stereo.mod.prg` and editor
modules `001`/`004`/`006`/`013`, the 7.0 manual and schematic, the module API, the
10.x address command, and the editor's `loading`, `customizing`, `play-options`,
`sid-symphony` and `copyright` pages. Everything else is convenience and can be
dropped once the port is written.

## Licensing

The Stereo Player is 1980s Q-Link/PD software; no explicit licence accompanies it.
The Stereo Editor carries an explicit **freeware** notice (`copyright.t`) that
permits copying and dissemination of the **whole package**, requires that no file
be altered, and requires an unvalidated copy when the recipient does not own the
Compute! book/disk. The unmodified `.d64` here is the whole package, and the
extracted/converted files are study aids; the `NOTICE` entry records this.
Nothing from this folder is built, imported or linked.
