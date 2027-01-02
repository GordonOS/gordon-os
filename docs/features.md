# GordonOS — Feature Overview

GordonOS is a preemptive multitasking operating system for the Commodore 64 with a
RAM Expansion Unit. The KERNAL and BASIC ROMs are banked out, so the whole 64 KB address
space is RAM — shared between the kernel, the display and the task pool that task
binaries are loaded into — while a 16 MB REU carries the per-task stacks and zero-page
shadows, the screen surfaces, the sprite state, and a persistent filesystem that holds
every task and library binary.

This page is the tour: what the system offers, and where the detail lives for each
part. Nothing here is a substitute for the deep documents, which are linked throughout.

- New to running it: [quick-start.md](quick-start.md)
- Writing tasks: [writing-relocatable-tasks.md](writing-relocatable-tasks.md) and
  [programmers-guide.md](programmers-guide.md)
- Kernel internals: [kernel.md](kernel.md), [architecture.md](architecture.md),
  [memory-map.md](memory-map.md)

---

## What this is, and what it is for

GordonOS began as a hobby project. Every subsystem it offers is documented and reachable
from an ordinary task through a call rather than by reimplementing the hard part:
preemptive scheduling with REU-swapped contexts, a relocatable loader with eviction and
residency records, refcounted shared libraries, a persistent filesystem, 28 bitmap
surfaces with per-surface state, sprites whose state travels with the display, raster
splits timed by the kernel's own timer, and hardware sprite multiplexing.

The kernel owns the machine, and **programs are expected — and in several places
enforced — to use its interfaces:**

- **Raster effects** go through a frame hook and its raster splits. You ask for a line
  and the kernel converts it to a timer B count against the beam's own position — you
  never count cycles to it, and a line it cannot arm in time is called from the same
  NMI rather than dropped.
- **Sprite multiplexing** is [`sprmult.lib`](lib-sprmult.md): sixteen virtual sprites on
  the eight hardware slots, sorted and re-parked down the screen every frame.
- **Sprites** are written to a per-task shadow and published by the per-frame commit in
  the vertical blank. A task never pokes `$D000-$D02E` — the ABI makes the wrong thing
  impossible rather than merely discouraged, and the sprite state follows the display so
  two sprite tasks coexist.
- **Graphics and text** are [`gfx.lib`](lib-gfx.md) and the kernel's glyph layer over a
  bitmap surface, so text and drawing mix on any screen.
- **Scrolling** is per surface and in the kernel: a scroll band the console prints
  through (`kSetScrollRegion`), and the fine-scroll bits the kernel applies below the
  picture every frame for a whole screen, so the coarse step is the only part that
  waits for the beam.

A task that writes the VIC directly competes with the kernel for registers it rewrites
every frame, and with the per-frame commit and display switches. Using the kernel
interfaces avoids that and keeps behaviour consistent across machine speeds and display
changes. What a programmer writes instead is the application itself.

Two full applications ship as ordinary tasks built from the same documented calls any new
program would use: [`musedit`](musedit.md) is a tracker and editor for Sidplayer tunes —
three voices on one grid, a playhead driven by the player's own clock, every effect the
format has, and a 64 KB score held in the REU. **GordonPaint** ([`grpaint`](gordonpaint.md))
is a 1351 paint program: a hires or multicolour canvas, thirteen tools, an undo ring, and
`.pic` files that `grview` can show.

**GordonProlog** ([prolog.md](prolog.md); `run prolog`) is a full Edinburgh Prolog
implementation written from scratch for the 6502: unification and backtracking, cut,
if-then-else and negation, a sliding garbage collector, grammar rules,
`findall`/`bagof`/`setof`, double-quoted strings, the standard order of terms, 32-bit
arithmetic, `read/1` and `get_char/1` for interactive programs, the Edinburgh file
streams for files of data, and `.pl` programs consulted, saved and listed as text. Its
design relies on the OS's overlays and REU filesystem: the interpreter is far bigger than
any task the pool could hold whole, so 17 KB of its code is ten overlay pieces (the
reader, the writer, the database's record compiler and its compaction, the sorting, term
and character built-ins, the collector, the program files, the file streams, the start-up
and the grammar translator) taking turns in one 2 KB window through
[`overlay.lib`](lib-overlay.md), and the whole system runs in 112 of the pool's 115 pages.
Its clauses are compiled into records in a 64 KB REU file and fetched only when a call
could match them, so a program holds thousands of clauses where the C64's own memory
would hold a few hundred. Its own font, installed while it runs, and five shifted keys
supply the characters the C64 never had: `_`, `\`, `{`, `}` and `@`.

**And there is C.** A task can be written in
ordinary cc65 C and compiled on the host into the same relocatable binary as any assembly
task — every kernel entry, every library call row and every syscall is bound in C, the
runtime converts ASCII to the screen's character set at the I/O edge, and a printing
`hello` is 6 code pages with a hand-written 6502 `printf`. Native C `float`/`double`
(4-byte `fp.lib` values, `<math.h>`, and task-local opt-in `%f` via `"float-printf"`)
are available too. It supports every library and kernel call GordonOS offers. <!-- BEGIN GENERATED:c.task_count_title -->29<!-- END GENERATED:c.task_count_title --> C tasks ship, one per library
plus the `cthread` thread demo and the `csprdm1`/`csprdm2` pair of `sprdemo` clones; the guide is [c.md](c.md) and the complete language and API reference is
[c-reference.md](c-reference.md); the C-versus-assembly speed/size case study and cc65
optimisation notes are in [c-vs-assembly.md](c-vs-assembly.md). There is no compiler on the
C64 itself: the toolchain is host-side, like KickAssembler.

---

## 1. The machine it makes of a C64

- **The whole 64 KB address space is RAM.** Both ROMs are banked out, so nothing is
  shadowed by the KERNAL or BASIC — but the space is **shared**, not the kernel's:
  the kernel core and its `$E000` call band, the video matrix (`$0400-$07FF`) and the
  framebuffer (`$2000-$3FFF`), the task pool (28.75 KB: 115 pages, sized in
  `src/kernel/pool.inc`) and the byte the CPU port points at all live in it. The pool
  is where task binaries are loaded at run time, so a task's own code and data sit
  inside that same 64 KB. [memory-map.md](memory-map.md) has the byte-level split.
- **All-bitmap display.** The VIC-II stays in hires bitmap mode permanently: the
  framebuffer is `$2000-$3FFF` and the video matrix `$0400-$07FF`. "Text" is an 8×8
  glyph layer blitted over bitmap surfaces, so text and graphics mix freely on any
  screen, in both hires (320×200) and multicolour (160×200).
- **The REU is the system's storage, not a cache.** Task binaries, libraries, screens,
  stacks, sprite sheets, fonts, music and the scores all live there.
- **One clock, two rates.** The scheduler ticks on CIA #1 timer A at ~60 Hz. The
  *display* frame is the VIC's, 50.1 Hz on PAL and 59.8 Hz on NTSC — anything animated
  is paced on `frameCount`, the display's own clock, never on the tick.
- **Two images, one OS.** `reu/REU.bin` declares `speed 200` (VICE at 200% of real
  time) and `reu/REU-C64U.bin` declares `speed 100` (a C64 Ultimate, or any real
  machine). See [quick-start.md](quick-start.md) → *speed*.

## 2. Multitasking

- **Up to 20 concurrent tasks**, each with its own 256-byte stack image in REU and its
  own preserved zero page.
- **Preemptive, priority-driven round-robin.** Six priority levels (0-5), a per-task
  time slice, and a context switch driven by the timer interrupt.
- **REU-accelerated context switches.** The outgoing stack and the incoming stack are
  moved by REU DMA rather than by copying through the CPU.
- **Per-task zero-page preservation on demand.** A task declares the window it cares
  about (`zp_base`/`zp_len` in its header, within `$02-$EF`) and the scheduler DMAs
  that window to and from a per-slot REU shadow on every switch. A task that declares
  nothing pays nothing. `$F0` is the kernel's own `blinkRate` and is never a task's.
- **Tasks can be paused, resumed, reprioritised and killed** from the shell
  (`pause`, `resume`, `prio`, `kill`), and `kill` cascades to a task's thread children.
- **Threads.** A task can spawn children that share its code pages (`SYS_THREADSPAWN`),
  named `parent.N`. They are cheap — no loader entry, no separate image — and the
  scheduler holds a child whose parent has died or been swapped out.
- **Semaphores.** Four counting semaphores, of which index 0 is the screen lock every
  kernel output routine takes; 1-3 are free for tasks.
- **IPC.** `ipc.lib` provides four fixed 128-byte byte channels with a lock-free
  single-producer/single-consumer ring, a blocking post that yields under
  backpressure rather than spinning, a pick that can wait for the next message
  (the consumer has it on its next turn), and no caller zero page — plus four **block
  channels** that carry whole 256-byte frames through REU bank 250, one DMA per
  message, for payloads a byte ring is the wrong shape for. Cooperative channel
  ownership (`IPC_CTL_CLAIM/RELEASE/OWNER`) records producer/consumer roles,
  enforces them on post/pick, and leaves death cleanup explicit/cooperative;
  block channel pairs form two mailbox conventions. See [lib-ipc.md](lib-ipc.md).

## 3. Memory: one pool, two directions

- **A single page-granular pool** from `$5300` to `$C600`. Tasks, program RAM and
  `kMalloc` grow up from the bottom; libraries allocate down from the top, so a
  library can never split the task region.
- **A generic kernel heap.** `kMalloc`/`kFree` hand out task-owned blocks that survive
  the owner being swapped out; `pool` prints the map (`pool` cannot show a *placement*
  problem — see [kernel-fragmentation.md](kernel-fragmentation.md)).
- **Eviction when the pool is full.** The loader swaps a victim out to REU or kills it
  (with its thread children), and the caller is never the victim.
- **Residency records for shared code.** A reentrant binary resident once is refcounted
  per instance, so several running copies share one set of pages.
- [memory-map.md](memory-map.md) has the byte-level view.

## 4. The dynamic loader

- **Tasks and libraries are files, not code linked into the kernel.** `run <name>`
  loads a relocatable binary from the REU filesystem into the pool at any free address.
- **Three kinds of binary**: `.tsk` (a full task), `.com` (a command that runs on the
  shell's screen and exits), `.lib` (a kernel library).
- **Flags that change how a task is treated**: relocatable, reentrant (one code copy,
  many instances), re-runnable (a fresh copy per `run`), not-evictable (pinned),
  takes-args, needs-screen, program-RAM.
- **Relocation is verified at build time.** Assembly tasks are assembled three times at
  three origins and the fixup results are compared; C tasks get their fixup table from
  ld65's GOS output format as it checks every expression under the same page shifts. A
  botched fixup fails the build rather than the machine. See
  [writing-relocatable-tasks.md](writing-relocatable-tasks.md).

## 5. Libraries

Shared code loaded on demand and refcounted, so a task declares what it needs and the
loader does the rest. **Sixteen** ship today; five are eager (loaded at spawn) and the
rest are lazy (loaded by their first call):

| Library | Loading | What it gives you |
|---|---|---|
| `time.lib` | lazy | the CIA time-of-day clock: `kGetTime`, `kSetTime`, `kPrintTime` |
| `fsread.lib` | lazy | the REU filesystem, read half: `open`, `readAt`, `dirEntry` (2 pool pages) |
| `fswrite.lib` | lazy | the REU filesystem, write half: `format`, `save`, `delete`, `rename`, `create`, `writeAt` (8 pool pages) |
| `gfx.lib` | eager | the bitmap primitive set (section 7) |
| `fp.lib` | eager | the EhBASIC floating-point core, usable on its own — `fpdemo` is the demo |
| `string.lib` | lazy | `kStrlen`, `kStrcpy`, `kStrcmp`, `kSkipSpaces`, hex helpers, and `kReadString` — the line editor the shell's prompt uses |
| `sid.lib` | lazy | the SID player (section 9) |
| `ipc.lib` | lazy | byte and REU block channels, cooperative ownership/mailbox convention and C wrappers (section 2) |
| `sprite.lib` | eager | the sprite API (section 8) |
| `mouse.lib` | eager | the Commodore **1351** reader: `MOUSE_READ` (raw x/y, signed deltas, the button lines), `MOUSE_ENABLE`, `MOUSE_DISABLE`, behind one dispatching call entry |
| `screen.lib` | lazy | `kShareScreen` (every command attaches to the shell's screen through it), `kTakeScreenOwnership`, `kViewScreen`, `kGetScrollRegion`, `kSetCursorColor` |
| `joy.lib` | lazy | the joystick in either control port: `JOY_READ` returns the held directions and fire, active-high, for the task that owns the display, behind one dispatching call entry |
| `sprmult.lib` | eager | sprite **multiplexing**: up to 16 virtual sprites on the eight hardware slots, by moving the slots down the screen with the raster splits (section 8) |
| `overlay.lib` | lazy | **task overlays**: code a task keeps in up to ten overlay files of 64 KB, brought one overlay at a time into a window in its image ([lib-overlay.md](lib-overlay.md)); GordonProlog runs ten pieces through it |
| `dir.lib` | lazy | **directory and path helpers**: `kDirResolve`, `kDirMkdir`, `kDirRmdir`, `kDirGetCwd`, `kDirSetCwd`, `kDirSplit`, `kDirOpenPath`, `kDirCreatePath`, `kDirRenamePath`, and the per-task current-directory slot ([lib-dir.md](lib-dir.md)) |
| `stdio.lib` | lazy | **the shared C runtime**: `printf`, `puts`, charset converters, syscall/name helpers and the legacy page-granular `kCrtMalloc`/`kCrtFree` entries in one <!-- BEGIN GENERATED:stdio.code_bytes -->1,530<!-- END GENERATED:stdio.code_bytes -->-byte library; C `malloc`/`free` are task-local (`heap.s`) ([lib-stdio.md](lib-stdio.md)) |

Each is eager or lazy, and a caller never needs to know which: the signature is the
kernel call's own, so `kStrlen` reads the same however the library came to be there.
[dynamic-libraries.md](dynamic-libraries.md) and
[library-call-inventory.md](library-call-inventory.md) cover the machinery and every
entry.

## 6. Screens and text

- **Every screen is a 10 KB REU bitmap slot** (28 of them). A task can own several
  virtual screens with their own cursor and colours. The **font is machine-wide**:
  `setfont` replaces it for every surface, because a glyph is fetched from one record
  by the routine that draws it.
- **Surfaces are handed over, not shared by accident.** `kAllocScreen` takes one,
  `kSwitchView` displays a task's own screen and takes keyboard focus, `kShareScreen`
  attaches a task to another's screen (which is how the shell's commands print),
  `kFreeScreen` releases it, and an exiting task's surface is released for it. The whole
  screen state — framebuffer, matrix, colours, cursor, char shadow — follows the
  display.
- **Text is a glyph layer**, so it takes the surface's text colour and mixes with
  graphics: `kPrintChar`/`kPrintString`/`kPrintAt` for the text cursor, `kPrintGlyph`
  and `kPrintGlyphAt` for custom glyphs, `kBlitChar`/`kBlitCharRev` to place a
  character at an explicit cell without touching the cursor.
- **Scroll regions.** A task can restrict output to a band of rows
  (`kSetScrollRegion`), and the region scrolls on its own. This is what a terminal, a
  multi-pane console or a fixed HUD is built from.
- **Char shadow, cursors and colours.** Per-task text colour, cursor colour, cursor
  enable, and an optional char shadow that mirrors what is on screen for a task whose
  surface is not displayed. A surface that is not displayed scrolls like the displayed one,
  so a task that keeps printing while hidden (`view` another task and watch `maze`, or a
  shell command like `dir` still filling the shell you switched away from) keeps its
  scrollback instead of overwriting the bottom row.
- **Custom charsets** load as `.fnt` files (`setfont`) and banners as `.bnr` images
  (`banner`), both straight from the REU filesystem. Four ship in the image: the OS
  font `gordon.fnt`, `prolog.fnt` (the same font with `_` and `\`, the two characters
  the OS font lacks), and the stock `c64uppr.fnt` / `c64low.fnt`.

## 7. Graphics

`gfx.lib` draws straight into the task's bitmap surface, in either hires or
multicolour mode, in the current graphics colour:

- **Primitives**: `kPlot`, `kLine`, `kBox`, `kFillBox`, `kCircle`, `kEllipse`,
  `kFloodFill`, `kClearBitmap`, `kSetGfxColor`, `kFillMatrix`.
- **Colour RAM** is filled by `kFillColorRam`, which is **resident** kernel code rather
  than a `gfx.lib` call (it is what a mode switch needs before the library is resident).
- **Pixel-positioned text**: `kGfxChar`, `kGfxString`, both hires- and
  multicolour-aware.
- **Read-back**: `kGetPixel`, `kCharAt`.
- **Mode switching in place**: `kSetGfxMode`.

See [lib-gfx.md](lib-gfx.md).

## 8. Sprites

- **All eight hardware sprite slots are task sprites** — nothing is reserved.
- **State is per task and swapped with the display.** A task's sheets, shadow registers
  and frame indices live in its own 128-byte REU block and are installed when its
  surface is displayed, so several sprite tasks coexist and each keeps its own art.
- **The API**: `kSpriteSheet` (resolve a `.spr` sheet from the filesystem into a slot),
  `kSpriteFrame`, `kSpritePos`, `kSpriteReg` (enable, colour, priority, MC mode,
  expansion) and `kSpriteCollide` (the hardware collision latches).
- **Collision is the VIC's own**: per-pixel, latched, and accumulated until read.
- See [lib-sprite.md](lib-sprite.md) and [programmers-guide.md](programmers-guide.md) →
  *Sprites*.

## 9. Sound

- **`sid.lib` plays Compute!'s Sidplayer tunes** (`.mus` files) with a single call:
  `kSidPlay` blocks for the length of the tune and `kSidHush` silences the chip.
- **Two SID chips are supported, in two shapes.** A `.mus` + `.str` **pair** plays the
  two halves of a six-voice stereo tune on `$D400` and a second chip (`$DE00` for the SID
  Symphony address): one stream is resident, the other waits in its own REU shadow and
  they swap between jiffies, so both stay in step and no per-task state doubles. A
  **mirror** play instead writes one tune to both chips through a single output routine,
  which is the way to put the same sound on two chips from one stream. The second chip's
  base is published at `$401E/$401F`, so `kSidHush`, `sidrst` and `kill` reach a chip
  whose player is gone.
- **The library owns all machine-speed compensation.** A caller asks for the tune's
  own tempo and transpose; the library derives the ticks-per-jiffy and the pitch shift
  from the machine's declared speed, so the same call is right on any machine.
- **The SID is a claimed resource.** A second player is refused, `kill` silences the
  chip for a task that declared `sid.lib`, and `sidrst` is the manual fallback.
- **A tune can drive a task.** `FLG` is no longer a dead command: its operand is
  published as `sidFlag` (`$CFA3`), a byte any task can read, so a game or demo can
  change its palette or switch a screen at a chosen point in the music. It is zeroed
  when a player claims the SID, and it is a level rather than a queue — a reader sees
  the newest value, not every change.
- **A tune can be stereo.** A `.mus` beside its own `.str` is a *pair*: two
  independent streams played at once, one per SID chip — the first at `$D400`, the second
  at `$DE00` — each with its own clock, its own `FLG` and its own `MS#`. `run sidplay
  axelf` plays the bundled pairs (`axelf`, `jmsbnd`, `fuguegm`, `cpcts12` and `cpcts04`), and `musedit` edits and auditions both halves of one,
  with `V` switching halves and keeping your place.
- **`musedit` edits those tunes on the machine**: a three-voice grid with the note and its
  duration on one row, a playhead that follows the music line by line through the kernel's
  REU row scroll, three coloured dots on an eight-octave piano showing what each voice is
  sounding, and an editing model — insert, rest, a command prompt for every effect the
  format has, page and bar jumps, undo/redo — with `SHIFT`+`S` saving back to the REU FS.
  The score is a 64 KB scratch copy in the filesystem, so a tune may be far longer than the
  64 KB the original Sidplayer shared with its own editor. See [musedit.md](musedit.md).
- **The archive's own demonstrations ship**: `ringmod` and `syncmod` are the Sidplayer
  demonstrations of ring modulation and oscillator sync, `layla` uses the player's software
  oscillator, and `daytrip` modulates one voice from another voice's envelope. See
  [../NOTICE](../NOTICE) for the credit.
- See [lib-sid.md](lib-sid.md).

## 10. Storage: the REU filesystem

- **A directory filesystem in REU bank 5**: 512 fixed 32-byte directory entries (including directories with parent links) and a data
  area, with `format`, `save`, `delete`, `rename`, `dirEntry`, `create`, `open`,
  `readAt` and `writeAt`. The shell's `copy` and `compact` commands are built on those
  primitives rather than being calls of their own.
- **It persists because it is an image.** The filesystem lives in the REU image file,
  so files saved in one session are there in the next. `tools/build-reu.ps1` seeds a
  fresh image from the task list and the project's data files.
- **It is the loader's source.** Every `.tsk`, `.com` and `.lib` is a file here; the
  same API serves the shell's `dir`/`type`/`fsinfo`, the editor's
  documents, the games' hi-score tables and BASIC's working file. A file can be
  read-only (`del` and `rename` refuse it) and hidden (`dir` leaves it out); the
  programs' work files are hidden. Hidden work files stay at the filesystem root
  whatever the cwd; seeded groups live in `/gordonos`, `/music`, `/pics`,
  `/fonts`, `/anim`, `/prolog`, `/basic` and `/docs`.
- **`format` gives you an empty one, `compact` reclaims the holes, `fstest` proves the
  bank boundary.** `compact check` is the same verify-and-measure shortened to a
  report -- it runs `compact`'s own Pass 1 and stops before any write, so a damaged
  directory is diagnosed without touching it. See [lib-filesys.md](lib-filesys.md).
- **Files cross to the host through the image.** `tools/reufs.py` (command line) and
  `tools/reufs-gui.py` (a two-pane window) read and write the filesystem **inside the
  image** from Windows, Linux or macOS — so a tune written on the C64 can reach another
  machine, and a file can be dropped in without rebuilding the image. Both mirror the
  kernel's own rules (screen-code names, 1–11 characters, no zero-length file, appends
  at `nextFreeOffset`, tombstones kept until `compact`), both refuse to write while
  a VICE process holds the image, and both adapt a host name instead of refusing it:
  a character the C64 keyboard cannot type is removed — it has no glyph either, so
  `Axel_F.mus` goes in as `AxelF.mus` — and a longer name is cut with its extension
  kept (`alongname.xxx` becomes `alongna.xxx`).
- **A seeded file is read-only, and a work file is hidden.** Every file
  `tools/build-reu.ps1` seeds carries the entry's read-only bit (flags bit 6) except
  the tunes, which `musedit` saves over: `kReuDelete` and `kReuRename` refuse one with
  code 8, so a system file cannot be deleted by accident. A program's own work file
  carries the hidden bit (flags bit 5): `dir` and BASIC's `DIR` leave it out, and
  `dir /h` lists every entry with a second access letter (`r` or `w`, then `h` if
  hidden, a space otherwise). The shell's `attrib` command lists both bits and sets
  or clears them (`attrib +r <pattern>`, `-r`, `+h`, `-h`); `dir` prints each file's
  access as a letter before its size (`basic.msg   r $0440` — `r` read-only, `w`
  writable); and the host tools show the same two bits and refuse the same
  operations.

## 11. The shell and the commands

The shell boots as a task and gives you line editing, cursor keys, mid-line editing
and a blinking block cursor.

Shell built-ins (10): `help`, `cls`, `run`, `view`, `exit`, `print`,
`runbatch`, `ver`, `me`, `wait`.

Command tasks (each a `.com` that runs on the shell's screen and exits):
`ps`, `dir`, `time`, `kill`, `pause`, `resume`, `prio`, `format`, `type`, `setfont`,
`rename`, `copy`, `del`, `attrib`, `compact`, `banner`, `sidrst`, `blink`, `keyrpt`, `speed`,
`mouse`, `mtest`, `ws`, `fstest`, `ipctest`, `ovltest`, `crash`, `poolchk`,
`mkdir`, `rmdir`, `cd`, `pwd`, `setpath`, `more`, `hex`, `grep`, `wc`, `sum`, `manual`, `pool`, `fsinfo`, `alias` — 42 in the image.

`edit` is the full-screen text editor: 25×40, insert/overwrite, two-way scrolling with
content-aware cursor movement, mark/copy/cut/paste, undo and redo (STOP+U / STOP+R), and
documents up to **4,096 lines and 64 KB** kept in hidden REU working files, so a large
file costs the pool no pages. A `.pl` file opens in `prolog.fnt` by itself. Full
reference: [edit.md](edit.md).

`runbatch <file>` runs a `.bat` script; `boot.bat` in the image is what declares the
machine's speed at boot and can start tasks before you touch the keyboard.

## 12. What ships in the image

| | |
|---|---|
| **The system** | `shell` (reentrant), `edit`, `basic` — EhBASIC with bitmap-graphics commands and a persistent 64 KB REU working file |
| **Languages** | `prolog` — **GordonProlog**, a full Edinburgh Prolog with a 64 KB REU clause database, grammar rules, a garbage collector, keyboard input and files of data; six sample programs (`family`, `hanoi`, `lists`, `maths`, `queens`, and `dungeon`, a text adventure — [dungeon.md](dungeon.md)). Full reference: [prolog.md](prolog.md) |
| **C** | host-compiled cc65 tasks: `hello`, `cgets`, `ctsk` (a `.tsk`), `cthread` (C thread children), `csprdm1`/`csprdm2` (the straight and optimised C clones of `sprdemo`), `grchess` (GordonChess, three UI overlays with custom-glyph board cells, 1351 mouse pointer and REU undo ring), and one demo per library (`cfs`, `cgfx`, `cfp`, `csid`, `cipc`, `cmouse`, `cjoy`, `cspr`, `csprm`, `covl`, `cstring`, `ctime`, `cscreen`, `cvol`) — [c.md](c.md), [c-reference.md](c-reference.md) |
| **Games** | `gortris` (Tetris, with attract loop, level select and REU-file hi scores), `grknoid` (Arkanoid: paddle, ball, brick wall, five levels), `godzi` (the two-mode sprite demo), `grchess` (GordonChess, the C chess port with keyboard/1351 mouse and four AI levels). Full reference: [gortris.md](gortris.md), [grknoid.md](grknoid.md) and [grchess.md](grchess.md) |
| **Graphics** | `spirog` (integer spirograph, presets, single shapes or a montage), `gfxdemo`, `fpdemo` (a graphics demo for `fp.lib`: a sine and cosine wave drawn pixel by pixel across the full bitmap), `sprdemo` (eight sprite balls with real collision), `sprmult` (sixteen virtual sprites on the eight hardware slots, drawn through raster splits), and `ticker`/`pan`/`bars` (the smooth-scroll demos) |
| **Pictures** | `grpaint` — the **1351 paint program**: a full-screen canvas in hires or multicolour, with the palette, thirteen tools and an undo/redo ring in a band over the bottom two cell rows, saved as `.pic` files; `grview`, the viewer for those files. Full reference: [gordonpaint.md](gordonpaint.md) |
| **Other** | `maze` (re-runnable), `clock`, `sidplay`, `musedit` (the tune editor) |
| **Animation** | `granim` — a full-screen animation played from the REU filesystem (`.anm` chunks plus a manifest). The bundled film is 360 multicolour frames at 24 fps, 15 seconds, a greyscale conversion of *Caminandes 1: "Llama Drama"* (credit in [../NOTICE](../NOTICE)). `+`/`-` change the rate, SPACE pauses, `q` exits |
| **Libraries** | the <!-- BEGIN GENERATED:lib.count_word -->sixteen<!-- END GENERATED:lib.count_word --> in section 5 |
| **Data** | charsets, sprite sheets, banners, <!-- BEGIN GENERATED:music.mus_count_word -->eighteen<!-- END GENERATED:music.mus_count_word --> tunes in `music/`, and the animation chunks under `assets/anim/` |

## 13. The kernel interface

- **A jump table of documented entry points** (<!-- BEGIN GENERATED:published.entries -->129<!-- END GENERATED:published.entries --> published entries: <!-- BEGIN GENERATED:published.resident -->56<!-- END GENERATED:published.resident --> resident calls and
  the <!-- BEGIN GENERATED:published.library -->73<!-- END GENERATED:published.library --> library calls behind them) — `kPrintChar`,
  `kMalloc`, `kSpritePos`, `kReuToC64` and the rest — plus the `syscall` dispatcher for
  the operations that need a task-slot argument or a block.
- **Every entry documents its clobbers.** On a 6502 that is the difference between
  working code and an intermittent bug; the tables in
  [kernel.md](kernel.md) and the [kernel-call-inventory.md](kernel-call-inventory.md)
  are the contract.
- **The documentation is gated like code.** Two build tools fail if the inventories and
  the jump table disagree, so a new entry cannot land undocumented.

## 14. Building and running

- **Toolchain**: VS64 in VS Code driving KickAssembler and Ninja, plus the GordonOS cc65 fork (V2.19 base) for the
  C tasks. `tools/build-kernel.ps1` builds the kernel, `tools/build-tasks.ps1` the tasks and
  libraries (its `tools/cc-build.py` step compiles the `lang: "c"` entries),
  `tools/build-reu.ps1` the REU images. The C runtime, bindings and commands are in
  [c.md](c.md) and the complete language and API reference is in [c-reference.md](c-reference.md).
  cc65 is found from `vs64.cc65InstallDir` in `.vscode/settings.json` or `CC65_DIR`; F5's
  *Build & Launch with fresh REU* flow compiles the C tasks and seeds them into the image.
- **The build fails loudly.** Failed `.assert`s fail the build (a wrapper catches
  KickAssembler's exit code), the memory map's pockets and totals are pinned, the REU
  image's contents are checked against the binaries just built, and tripwires check the
  offset arithmetic no assert can see -- plus the documents that quote an address, a call
  count or the version string, so a stale one fails the build rather than the review.
- **Running it**: `tools/launch-vice.ps1` starts VICE with the REU image and the kernel,
  or use the F5 dropdown — *VICE with REU* to keep the existing image, *VICE with fresh
  REU* to rebuild it first.
- **One command line to remember**: VICE needs `-speed 200` with `REU.bin`, and a C64
  Ultimate needs no speed setting with `REU-C64U.bin`.
- **The environment itself** — the toolchain, the three build stages, the gate list and
  the launch flows: [development.md](development.md).

---

## Where to go next

| Topic | Document |
|---|---|
| Setting up the toolchain and building the tree | [development.md](development.md) |
| What it cannot do, and the way around each limit | [limitations.md](limitations.md) |
| Running it, command by command | [quick-start.md](quick-start.md) |
| Writing your first task, step by step | [tutorial.md](tutorial.md) |
| Writing a task or a command | [writing-relocatable-tasks.md](writing-relocatable-tasks.md) |
| Writing a C task | [c.md](c.md), [c-reference.md](c-reference.md) |
| The whole programming guide | [programmers-guide.md](programmers-guide.md) |
| Kernel calls and their clobbers | [kernel.md](kernel.md), [kernel-call-inventory.md](kernel-call-inventory.md) |
| The system calls | [syscall.md](syscall.md) |
| How it is put together | [architecture.md](architecture.md), [memory-map.md](memory-map.md) |
| Libraries | [lib-gfx.md](lib-gfx.md), [lib-sid.md](lib-sid.md), [lib-sprite.md](lib-sprite.md), [lib-sprmult.md](lib-sprmult.md), [lib-overlay.md](lib-overlay.md), [lib-ipc.md](lib-ipc.md), [lib-filesys.md](lib-filesys.md), [lib-string.md](lib-string.md), [lib-time.md](lib-time.md), [lib-fp.md](lib-fp.md), [lib-mouse.md](lib-mouse.md), [lib-joy.md](lib-joy.md), [lib-screen.md](lib-screen.md), [lib-dir.md](lib-dir.md) |
| Dynamic libraries and the loader | [dynamic-libraries.md](dynamic-libraries.md) |
| The `.pic` picture format | [pic-format.md](pic-format.md) |
| Gordon Basic | [gordonbasic.md](gordonbasic.md) |
| GordonProlog | [prolog.md](prolog.md) |
| The text editor | [edit.md](edit.md) |
| The tune editor | [musedit.md](musedit.md) |
| The music player | [sidplay.md](sidplay.md) |
| GordonPaint | [gordonpaint.md](gordonpaint.md) |
| The games | [gortris.md](gortris.md), [grknoid.md](grknoid.md), [grchess.md](grchess.md), [dungeon.md](dungeon.md) |
| What could come next | [future-improvements.md](future-improvements.md) |
