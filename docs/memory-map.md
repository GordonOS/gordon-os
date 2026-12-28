# GordonOS — Memory Map

> Complete memory layout for the Commodore 64 under GordonOS (`$01=$35`).
> Every figure below is checked against the KickAssembler build map by
> `tools/verify-map.ps1`, which rebuilds the kernel, recomputes the free runs
> and their total (**<!-- BEGIN GENERATED:kernel.free_b_summary -->83B across 29 pockets<!-- END GENERATED:kernel.free_b_summary -->**) and asserts the pinned pockets.
> A green build makes **<!-- BEGIN GENERATED:kernel.asserts -->353<!-- END GENERATED:kernel.asserts --> asserts**.
> The FS block must stay above `$0801` — the PRG's first block has to be
> the BASIC stub, or VICE autostart flattens the PRG into one linear
> injection and the system never boots.

---

## Memory Configuration (`$01=$35` = `%00110101`)

GordonOS runs with both the KERNAL ROM and BASIC ROM switched out.

| Bit | Name | Value | Effect |
|---|---|---|---|
| 0 | LORAM | 1 | BASIC ROM and KERNAL ROM require HIRAM=1; LORAM alone has no effect |
| 1 | **HIRAM** | **0** | KERNAL ROM switched out → `$E000-$FFFF` = RAM. BASIC ROM also requires HIRAM=1 → `$A000-$BFFF` = RAM |
| 2 | CHAREN | 1 | I/O at `$D000-$DFFF` (VIC-II, SID, CIA, REU), character ROM at `$D000-$D7FF` |

With HIRAM=0, the entire `$A000-$FFFF` range is RAM. No ROMs are mapped.

---

## Source Import Order

Determines the assembled layout. See `main.asm` for details.

```text
main.asm  .pc=$0801  →  BASIC loader
          .pc=$0810  →  kernel.inc (constants; imports task-header.inc + pool.inc)
                        → init.inc
                        → scheduler.inc → irq.inc → syscall.inc → kernel.asm
          kernel.asm → .pc=$E000 jump table group 1 (65 entries)
                       .pc=$E0C3 group 2 (16 entries, $E0C3-$E0F2)
                       $E0F3 kPrintGlyphAt -- $E0F6 kMouseCall
                       .pc=$E0F9 the in-place I/O entries
                       .pc=$E107/$E10A/$E10D/$E110/$E113/$E116 — the six
                         overflow vectors (kStrcmp, kFillMatrix,
                         kSetGfxMode, kFillColorRam, kFpCall, kReuDmaRange)
                       .pc=$E11A imports, in order:
                        kernel-vars → screen-io → keyboard → scroll-region
                        (frag 1) → gfx.inc → text-blit → screen-mgmt →
                        semaphore → screen-lock → task-util → reuCmpName →
                        malloc → poolevict → lib.inc → flood-fill + kEll
                       gfx.lib scratch (ff* + kEll* + kCircle*) → one contiguous block $FC3F-$FF7D (`.pc`-anchored at $FC3F)
          reu.inc / math.inc → .pc=$C800 REU DMA + math routines
          .pc=$CA99  →  dyn task tables (dynTaskOrigin..dynTaskCount,
                        residency records, pool bitmap, malloc table,
                        dynTaskRam*, per-slot name buffers, per-task
                        colors/readString)
          .pc=*      →  boot.inc (boot task — loads shell from the
                        host-built REU FS)
          .pc=*      →  lib descriptors (libNameLo/Hi, libEntryCount, libEager)
                        — sequential after the boot task, i.e. $CD0C
          .pc=*      →  dynTaskLibMaskLo — $CD97; Hi — $1A13; Top — $0AC8
                        (three bytes per dyn-slot library mask)
          .pc=$CD6D  →  taskScrollTop/Bottom + scrollSeedBuf
          .pc=$429C  →  sprmult.lib's five call entries + its name
          .pc=$4304  →  freeList (orphan free-list)
          dynload.inc → .pc=$4310 (loader + dlCopyArgs + dlEvLibs/dlReLibs)
          .pc=$186F  →  lib tables (libStartPage/libPages/libRefCount,
                        libJumpLo/libJumpHi) for 24 library ids
          .pc=$195F  →  dlPickRollByte (18B) + libNameReserved (6B)
          .pc=$1977  →  static data (gfx LUTs + taskFont + taskShadow)
          .pc=$4000  →  kernel data (kArg, savedSP, per-task arrays, FS state)
          .pc=$13D4  →  reuDirBuf (256B) → reu-fs.inc
          .pc=$E1C8  →  taskLo/taskHi (inside kernel-vars.inc's band spare)
          .pc=$C600  →  scratchBuf (512B scratch text buffer)
          char-shadow.inc → .pc=$CE00
          libstubs.inc → .pc=$1A1B — the lazy call cold path
          sprite.inc → .pc blocks, one per band it must sit in:
                        .pc=$529E warmSpriteReset (the pocket below
                          dlProbeFit; a warm reboot forgets all sprite state)
                        .pc=$1CC0 sprFrameDma (after sysExit, before the
                          data heap)
                        .pc=$CA2F kSpriteCollide + clearSlotSprite
                        .pc=$CD9F sprBlkAddr + sprRestoreFrames + the five
                          entry stubs + sprPtrBytes
                        .pc=$CFA4 the per-task sprite state + the kernel-only
                          bytes (the last pocket before I/O)
```

---

## Full Address Space

| Address | Size | Label | Description |
|---|---|---|---|
| **Zero Page** — `$0000-$00FF` | | | |
| `$0000-$0001` | 2B | — | ⛔ 6510 port registers |
| `$0002-$00EF` | 238B | — | ✓ Task ZP — DMA-preservable per-task via REU |
| `$00F0` | 1B | `blinkRate` | ⛔ Kernel global — cursor blink interval (ticks), set via `blink.com` and re-derived by `speed.com` |
| `$00F1-$00F2` | 2B | `dataPtr` | ⛔ Scheduler saves/restores — task-private data pointer |
| `$00F3-$00F4` | 2B | `taskNamePtr` | ⛔ Task name for spawn (SEI-protected) |
| `$00F5-$00F6` | 2B | `kPtr` | ⛔ Scheduler saves/restores — string/screen pointer |
| `$00F7-$00F8` | 2B | `spawnPtr` | ⛔ Task addr for spawn (SEI-protected) |
| `$00F9-$00FA` | 2B | `srcPtr` | ⛔ Scroll/keyboard scratch (task-owned) |
| `$00FB-$00FC` | 2B | `tmpPtr` | ⛔ Scheduler TCB pointer (IRQ-only) |
| `$00FD` | 1B | `curTask` | ⛔ Current task index (IRQ-only) |
| `$00FE` | 1B | `saveSP` | ⛔ Temp SP during switch (IRQ-only) |
| `$00FF` | 1B | `kbTemp` | ⛔ Keyboard scan temp (IRQ-only) |
| **Low RAM** — `$0100-$1FFF` | | | |
| `$0100-$01FF` | 256B | | ⛔ Stack page — DMA-swapped per task via REU |
| `$0200-$03FF` | 512B | sprite slots 0-7 | 8 × 64B VIC sprite data blocks (`$0200 $0240 $0280 $02C0 $0300 $0340 $0380 $03C0`), slot N at `$0200` + 64 × N. All eight are ordinary task sprites — fixed, not allocated. EhBASIC's page-2 variables (`ccflag`..`vec_sv`, the input buffer `ibuffs`) are labels in `basic`'s own image (`eb2Block`) |
| `$0400-$07FF` | 1KB | | Bitmap video matrix (VIC-II reads this during bitmap mode) |
| `$0801-$080C` | 12B | | BASIC loader `"10 SYS 2064"` |
| `$0810-$0EAA` | ~1.7KB | | **Kernel core part 1**: init (`$0810-$0A75`, including `dlFindMaster`), `stdio.lib`'s stubs/name (`$0A76-$0A97`), then 8B free to `$0A9F`, the fine-scroll tables (`$0AA0-$0AC7`) and `osName`/`osVersion` (`$0AD0-$0AE4`), then the scheduler + irq + the syscall dispatcher and its jump table (`$0AE5-$0EAA`), of which `kbAnyKey` is `$0E5B` and `reuDma8` `$0E69`; `reuDma8` splits an 8-byte glyph read that crosses a bank top into two transfers, with the bank passed in A |
| `$0E3F-$0E5A` | 28B | `syscall.inc` | `syscallTbl` — 14 handler addresses at 2 bytes each, indexed by syscall number. The size pad in `init.inc` is what holds the table's address |
| `$0EAB-$0F19` | 111B | `frame-timer.inc` | `frmTimerInit` (boot): measures the last raster line (PAL 311, NTSC 262 or 261), loads CIA #2 timer A with the frame's length less one, starts it continuous on the fire line (PAL 300, NTSC 13) and enables its NMI; the per-standard tables and `frmStandard` (0 PAL, 1 NTSC, 2 the first NTSC VIC); and the raster splits' per-standard tables (`ftCycles`, `ftT0Lo/Hi`) |
| `$0F1A-$0F6C` | 83B | `reu-run.inc` | `reuRun` — the REU primitives' trigger for a transfer of 1 KB or more (`REU_CHUNK`): it goes as pieces of at most 1 KB, so the NMI frame timer is never held off longer than one piece; `reuToC64`/`reuFromC64` trigger anything shorter directly; each piece waits at `splitGate` while a raster split is near |
| `$0F72-$0F89` | 24B | | ✓ Free — the kernel core's growth room |
| `$0F8A-$0FBF` | 54B | `slot-shadow.inc` | `fineResetEv`/`fineReset` — a slot's frame state back to the standard values and no hook (at spawn, and when eviction swaps or kills its task) — then `clearKArgShadow`, the spawn path's clear of a recycled slot's switch-block shadow; at the top of the run so the room below stays one piece |
| `$0FC0-$0FC9` | 10B | `main.asm` | `libNameMouse` — the `"mouse.lib"` name string |
| `$0FCA` | 1B | `gfxColorPending` | 1 = a colour changed: the next frame applies the display owner's colours (`frameService`, from the NMI). Set by `gfx.lib`'s `kSetGfxColor`; published in `kernel-data.inc` |
| `$0FCB` | 1B | | ✓ Free |
| `$0FCC-$13CC` | 1025B | | **Kernel core part 2**: `spawnCore`'s remainder (`$0FCC-$10D8`) + `sysSpawn`/`sysKill` and the rest of the syscall API (hard limit is `reuDirBuf` at `$13D4`, guarded by the `kernelCoreEnd` assert) |
| `$13CD-$13D3` | 7B | | ✓ Free — the kernel core's growth headroom (`kernelCoreEnd` is at `$13CD`; `main.asm` asserts it stays `<= $13D4`) |
| `$13D4-$14D3` | 256B | `reuDirBuf` | REU directory page buffer |
| `$14D4-$1736` | 611B | | REU filesystem code (the boot size check `reuDetectSize`, which refuses an REU under 16 MB, then init, find/dma helpers, `reuLoad`, `reuDmaRange`, `reuLoadAtomic`) and `clearSlotWorkspace`. With `reuDirBuf` and `fontGlyph` the whole FS block is 962B (`$13D4-$1795`) |
| `$1715-$1736` | 34B | `reu-fs.inc` | `clearSlotWorkspace` — zeroes a spawned slot's 4KB REU workspace (`REU_WS_BASE`), the most expensive clear on the spawn path and still one DMA fill |
| `$1737-$1757` | 33B | `font-glyph.inc` | `fontGlyph` — one font glyph DMA'd to `FONT_GLYPHS` (the font helpers' scratch-copy call), filling the FS block's tail below `spawnCore`'s relocated front half |
| `$1796-$1843` | 174B | `syscall.inc` | `spawnCore`'s first 132B + a 3B `jmp` seam back to the remainder at `$0FCC` (`$1796-$181C`, guarded by the `spawnPieceEnd <= $186F` assert), then `warmBootReset` 26B (`$181D-$1836`), 2B free (`$1837-$1838`) and `sprite.lib`'s name string (`$1839-$1843`). **`$1844-$186A` is `printGlyphAt` and `$186B-$186E` is free.** See the SEAM note in `syscall.inc` |
| `$529E-$52CC` | 47B | `sprite.inc` | `warmSpriteReset` 34B (`$529E-$52BF`) + 1B free (`$52C0`) + `kbScreenGate` 11B (`$52C1-$52CB`) + 1B free (`$52CC`). `kbScreenGate` is the switch path's first stop: it applies a display change the key scan recorded, or jumps straight back. It lives here because every band it is reached from is pinned. `warmSpriteReset` is the reboot half. A reboot must forget every task's sprite state — the live copy in kernel RAM, `sprLiveOwner`, and the whole per-task REU block region — or the boot task (slot 0, which never goes through the spawn path) would inherit the last session's sprites. Called by `warmBootReset` and by `init.inc`'s cold boot (the REU image persists) |
| `$186F-$18B6` | 72B | `main.asm` | `libStartPage`/`libPages`/`libRefCount` — three 24-byte arrays for the 24 library ids (ABI v10 Option B layout) |
| `$18B7-$190A` | 84B | `main.asm` | `libJumpLo` (24 libraries, `LIB_CALLS` = <!-- BEGIN GENERATED:lib.calls_capacity -->84<!-- END GENERATED:lib.calls_capacity --> wide, 73 used, 11 free) |
| `$190B-$195E` | 84B | `main.asm` | `libJumpHi` |
| `$195F-$1976` | 24B | `main.asm` | `dlPickRollByte` (18B) + `libNameReserved` (`"r.lib"`, 6B for ids 16-23) |
| `$1977-$1A12` | 156B | `main.asm` | Static data — gfx LUTs (`gfxRowLut/gfxCellRowLut`) + font record/glyph scratch + `taskShadowFlag/Hi` (addresses unchanged) |
| `$1A1B-$1BC2` | 424B | `libstubs.inc` | the ONE lazy cold stub `libLazy` (with its `lzUnknown` exit for a jump to no known entry) + `libPickCold` + `libColdSave`/`libColdRestore` + `libLoadFail` + `libFailExit` + the two messages. `libStubsEnd` is asserted at `$1C6E`, where `syscall.inc`'s `sysExit` block begins |
| `$1BC3-$1C57` | 149B | `nmi.inc` | **`nmiHandler`** — the NMI, from two sources: CIA #2's timers (acknowledged by the one `$DD0D` read) go to `timerNmi` (frame-split.inc): timer A, the frame timer, runs `frameService`, and timer B a raster split; which counts `frameCount` every frame and, when the timer says the NMI is on time (`frmOnTimeHi`), writes the display owner's colours if `gfxColorPending` is set, runs the sprite commit (`spriteCommit`), then jumps to `frameScroll` (the displayed task's fine scroll and hook); RESTORE with RUN/STOP held records the display owner in `breakReq` unless it is a shell, and clears I in the saved status of a task interrupted in the pool. A pushed status with B set (an NMI that took a BRK's vector) goes to `irqBrk`. It builds `irqHandler`'s stack frame (A, X, Y) and never touches the REU |
| `$1C58-$1C62` | 11B | `main.asm` | `libNameScreen` (`"screen.lib"`), pinned just below `kJoyCall`'s block |
| `$1C63-$1C6D` | 11B | `main.asm` | `kJoyCall` (`jsr libLazy`, joy.lib's one call entry) + `libNameJoy` (`"joy.lib"`), pinned against `sysExit` so the entry's address does not depend on the stub block |
| `$1C6E-$1CBF` | 82B | `syscall.inc` | `sysExit` + `seClean` (`$1C6E-$1CBE` used, `$1CBF` free; guarded by the `sysExitMovedEnd <= $1CC0` assert). Safe with no glue: entered from `syscallTbl` by an assemble-time `.word` and it ends in `jmp reschedule` |
| `$1CC0-$1D3F` | 128B | `sprite.inc` + `lib-hold.inc` | `sprFrameDma` (`$1CC0-$1D13`, 84B), 2B free (`$1D14-$1D15`), then `kLibHold` (42B, `$1D16-$1D3F`) — no free run inside `kLibHold`; guarded by the `sprFrameEnd <= $1D40` assert. The library's `kSpriteFrame` calls it, and so does `sprRestoreFrames` for every sprite on a display hand-over |
| `$1D40-$1FFF` | 704B | | Per-instance data heap — bump allocator (recycled: a dead slot's buffer serves any request its capacity covers, then the orphan free-list) |
| **Screen Buffers** — `$2000-$3FFF` | | | ⚠️ live framebuffer — the DISPLAYED surface's pixels |
| `$2000-$3FFF` | 8KB | — | Framebuffer: pixels of the focused surface (hires bitmap). Swapped via REU DMA with the surface slot on every view switch. All 28 surfaces live in REU (10 KB slots, banks 1+), never here permanently |
| **Kernel Data** — `$4000-$5FFF` | | | |
| `$4000-$400F` | 16B | the switch block | kArg(4) + kResult(4), then `kReadString`'s state (`readStrBuf` 2B, `readStrLen`, `readStrMax`, `readStrPos`, `readStrStartRow`, `readStrLost` -- the line-left-unfinished flag -- and `readStrMode`, whose bit 7 is the line-editor keys). `kArgDma` moves exactly these 16 bytes to/from the task's REU shadow on every real switch, so line input survives preemption with no copy loop (order and size asserted in `main.asm`, `KARG_BLOCK_LEN`) |
| `$4010-$4012` | 3B | `crashSlot`/`crashPcLo`/`crashPcHi` | The last task the kernel killed for executing `BRK` and the address of that `BRK` (`irqBrk`, `irq.inc`); `crashSlot` = `$FF` means nothing to report. Published to tasks (`kernel-data.inc`); the shell prints and clears it after each command |
| `$4013` | 1B | `breakReq` | RUN/STOP+RESTORE's target (`$FF` = none): `nmiHandler` writes the display owner (never a shell), the timer tick (`irqSleepDone`) kills it on its next turn through `sysKill` and clears it; a request whose task has died is dropped |
| `$4014` | 1B | `fnaWaiter` | `findNextAlive`'s idle fallback: the last key-waiter it skipped (`$FF` = none) |
| `$4015-$401C` | 8B | `SID_POS_BLOCK` (`kernel-shared.inc`) | The SID player's published block: each voice's next-command offset (`WorkNxtCmdLo[3]` then `WorkNxtCmdHi[3]`, `+0..+5`; a reader's playhead maps `(ptr − 2)` to the sounding event's row) and `SID_POS_TICK` (`+6..+7`), the jiffies played in this pass, 16-bit, cleared by `sidInitSong`. Every voice's counter starts at 1 and the count is incremented before the tick is processed, so a reader's grid row is **(count - 1) divided by its row unit**. Written by `sid.lib`, reserved by the kernel |
| `$401D` | 1B | `tickCount` | Scheduler-tick counter, incremented by the CIA #1 Timer A handler in `irq.inc` — the same 59.2 Hz (PAL) clock the Sidplayer's jiffy uses. Read by tasks through `kernel-shared.inc`; it follows the player's block so that block stays contiguous |
| `$401E-$401F` | 2B | `sidChip2Lo`, `sidChip2Hi` | The second SID chip's base, published by a dual `kSidPlay` (`$00,$00` = none) and cleared when the play ends. A hush, `sidrst` or a viewer reads it to reach a chip it holds no player state for |
| `$4020-$4033` | 20B | `savedSP` | Per-task saved stack pointer (only TCB data in C64 RAM). No table of REU stack addresses is kept: with `REU_STACK_BASE` at `$0000` a task's image is REU `$00:(task)00`, computed by `stackDma` and `initTCB_ptr` (asserted in `main.asm`) |
| `$4034-$4047` | 20B | `taskKeyWait` | Per-task "parked in `scanOrYield`" flag: `findNextAlive` skips the task until it can get a key (it owns the display and the ring holds one), RUN/STOP+RESTORE names it, or nothing else can run. Cleared by `zeroSwitchShadow`. |
| `$4048-$4049` | 2B | `sidPosTick2` (`kernel-shared.inc`) | The **second stream's** play clock. A pair's two streams tick in lockstep but each counts a jiffy only while it has a voice on, so `SID_POS_TICK` (stream 0) cannot serve both: stream 1 publishes its 16-bit count here. Written by `sid.lib` |
| `$404A` | 1B | `sidFlag2` (`kernel-shared.inc`) | The **second stream's** tune flag: a `FLG` executed while stream 1 is resident writes here, so each half of a pair has its own byte (`$CFA3` is stream 0's). Zeroed when a player claims the SID |
| `$404B-$404C` | 2B | `sidMeasure` (`kernel-shared.inc`) | The measure **stream 0 last declared** with `MS#`, as a plain 0-999 value. A declaration, not a position: the tune sets it and nothing advances it, so `SID_POS_TICK` stays the played count. Zeroed when a player claims the SID |
| `$404D-$404E` | 2B | `sidMeasure2` (`kernel-shared.inc`) | The same for stream 1, so each half of a pair declares its own. Written by `sid.lib` |
| `$404F` | 1B | | **Occupied** — `reuDirPage`, the directory page `reuDirBuf` holds (published), below `taskState` (`$4050`) |
| `$4050-$4275` | ~550B | | Per-task arrays: taskState, priority, surface, ZP DMA, data heap, thread name REU addrs, gfx colors (`taskGfxBorder`/`Bg0`/`Bg1`/`Bg2`), REU FS state (dirBase, dataBase, 24-bit capacity, totalBanks, enabled, name, 24-bit ptr, remain, file, len, flags) |
| `$4276-$429B` | 38B | `cmdArgsBuf` | Foreground-command args buffer (shell writes, command tasks read) |
| `$429C-$42B6` | 27B | `main.asm` | `sprmult.lib`'s five call entries (`kSpriteVPos`/`kSpriteVLook`/`kSpriteVHide`/`kSpriteVUpdate`/`kSpriteVOff`, `jmp libTrap` stubs `libLoad` rewrites in place) + its name string |
| `$42B7-$42DB` | 37B | `main.asm` | The cursor-record sync: `curSyncTail` (the end of `printChar`/`newline`/`printGlyph`, with their `cli`) and `curSyncSet` (the end of `setCursor`) copy `cursorCol`/`cursorRow` into the framebuffer matrix tail under `sei` while the task owns the display |
| `$4304-$430F` | 12B | `freeList` | Orphan free-list — size/lo/hi × 4 entries |
| `$4310-$529B` | 3980B | `dynload.inc` | Dynamic task loader: `dynLoad`, `dynParseHeader`, `dlRegister`, `dynFree`, `dlEvict`, `dlRestore`, the chunked fixup walk, `dlCopyArgs`, `dlEvLibs`/`dlReLibs`, `dlCallerPages`/`dlSelfEvictOk`/`dlSelfEvictedExit`, and the published `dlPendingErr`/`dlPendingSlot` handoff (the library-top placement + caller-lib accounting helpers live in `pool-top.inc` below) — a 2B free run (`$529C-$529D`) follows it before `warmSpriteReset` (`$529E`)
| `$52CD-$52DB` | 15B | `kernel.asm` | `dlProbeFit` — asks the allocator whether a free run of X pages exists (trial-allocate, then hand the run straight back). Used by the pre-evict sufficiency test and the caller-sacrifice guard |
| `$52DC-$52EE` | 19B | `cursor-helpers.inc` | `dlInstallCursor` — `reuFsPtr` = the loader's cursor, before each DMA the loader issues |
| `$52EF-$52F9` | 11B | `kernel.asm` | `scAfterPush` — `spawnCore`'s post-free-list-push dispatch (zero-dataSize -> `scNoBuf`, else `scScan`), so a zero-data spawn returns its slot's old buffer to the free-list instead of orphaning it |
| `$52FA-$52FF` | 6B | | ✓ Free (loader headroom, below the pool) |
| `$5300-$C5FF` | ~28.75KB | ✓ Free (task pool, 115 × 256B pages) | Dynamic tasks load here (relocatable). `POOL_BASE=$5300`, `POOL_END=$C600` (hard against the `$C600` loader/scroll scratch). BASIC's program RAM is the REU working file; resident tasks are evicted to REU and restored on exit (see kernel.md). Nothing else is pinned between the loader and the pool: `sprInstall`, the font and pool-top helpers, `scrollScreenSlot`, `spriteCommit` and the raster splits live in the `$EA4C` band tail and the `$FAB4` chain tail (`dlInstallCursor` sits just above the loader band, at `$52DC`), and the SID player's block and `tickCount` at `$4015`/`$401D` |
| **Font (REU-only)** | | | |
| (REU FS) | 2KB | `fontRecLo/Mid/Hi` = `$19D7-$19D9` | Bitmap text font — 256 glyphs × 8 bytes (lowercase/uppercase), screencode order. Lives in the REU FS (`gordon.fnt`); the boot task resolves the record, the blitter DMA's glyphs on demand |
| **Scratch** — `$C600-$CFFF` | | | |
| `$C600-$C7FF` | 512B | `scratchBuf` | Multi-use C64 scratch: dynamic-loader header staging + char-shadow scroll DMA redirect |
| `$C800-$CA1A` | 539B | | `reu.inc` + `math.inc` (DMA routines, byteToDec, mul16/div16/random) — `reu.inc` `$C800-$C950`, `math.inc` `$C951-$CA1A`, up to `warmClearBufRecs` at `$CA1B` |
| `$CA2F-$CA8B` | 93B | `sprite.inc` | `kSpriteCollide` + `clearSlotSprite` (51B, `$CA2F-$CA61`) + `gfxSurfPrep` head (9B at `$CA62-$CA6A`) + `printGlyphAt`'s tail (32B, `$CA6B-$CA8A`) + 1B free. `kSpriteCollide` is the one sprite call that is **not** a library entry — it reads the collision latches, which are kernel state. `clearSlotSprite` is the spawn hook that zeroes a recycled slot's sprite block and forgets the install if that slot was the live one |
| `$CA8C-$CA98` | 13B | `dlEvMaybeSelf` | Sets `dlEvictedSelf` when the task just swapped or killed is the caller; called by `dlEvMark`, `dlEvMarkShared` and `dlEvSwapOrKill`'s kill branch (one `jsr`, so its address is not part of any contract) |
| `$CA99-$CBDE` | 326B | dyn task tables + malloc table + per-task buffers | `dynTaskOriginLo`..`dynTaskCount`, residency records, `poolBitmap`, malloc table, `dynTaskRam*`, per-slot name buffers, `taskTextColor`/`taskCursorColor` |
| `$CBDF-$CC74` | 150B | `boot.inc` | Boot task (resolves `gordon.fnt` → `fontRec*`, then `kDynLoad`s the shell) |
| `$CC75-$CCBA` | 70B | `readstr-resume.inc` | `scanOrYield` (input waits park the task until a key can reach it) + `zeroSwitchShadow` (a new or restarted slot's switch block starts clean). The line editor itself is `string.lib`'s |
| `$CCBB-$CCF9` | 63B | `frame-scroll.inc` | `frameScroll` — the displayed task's fine scroll (or the standard bits) into `$D011`/`$D016`, then its frame hook through `hookRun` (frame-split.inc); and `splitGate`, which holds an REU transfer piece back while a raster split is near. 18B free after it (`$CCFA-$CD0B`), below the pinned lib descriptors |
| `$CCFA-$CD0B` | 18B | `main.asm` | `overlay.lib`'s two call entries (`kOvInit` `$CCFA`, `kOvChange` `$CCFD`, `jsr libLazy`) + its name, pinned against `libNameLo` at `$CD0C` |
| `$CD0C-$CD6B` | 96B | lib descriptors | four 24-byte arrays: `libNameLo`, `libNameHi`, `libEntryCount`, `libEager` (ids 0-15 shipped + 16-23 reserved); `$CD6C` is 1B free |
| `$CD6D-$CD96` | 42B | | `taskScrollTop`/`taskScrollBottom`/`scrollSeedBuf`; `$CD97-$CD9E` (8B) is `dynTaskLibMaskLo` |
| `$1A13-$1A1A` | 8B | `main.asm` | `dynTaskLibMaskHi` (bits 8-15 per dyn slot) |
| `$0AC8-$0ACF` | 8B | `main.asm` | `dynTaskLibMaskTop` (bits 16-23 per dyn slot) |
| `$CD9F-$CDFF` | 97B | `sprite.inc` | `sprBlkAddr` + `sprRestoreFrames` (48B, `$CD9F-$CDCE`) + `kbApplyScreenReq` (14B, `$CDCF-$CDDC`) + `kbScreenReq` (1B at `$CDDD`, the requested screen, `$FF` = none; the routine applies it and jumps to the restore path) + **all 5 public entry stubs** (`$CDDE-$CDEC`, 15B: `kSpriteSheet`/`kSpriteFrame`/`kSpritePos`/`kSpriteCollide`/`kSpriteReg`) + `sprPtrBytes` (`$CDED-$CDF4`, 8B) + 9B used by `blitGlyphFb`. The four `kSprite*` setters **are** `sprite.lib`'s call entries (patched in place by `libLoad`); `kSpriteCollide` is resident. Shares its band with the scroll-region data's headroom below it |
| `$CE00-$CF7B` | 380B | char shadows | `setCharShadow` + shadow/print/clear/scroll mirror hooks (bank 0, 20×1KB at `$2000-$6FFF`) |
| `$CF7C-$CF9B` | 32B | `slot-shadow.inc` | `clearSlotShadows` — zeroes a slot's per-task ZP shadow when the slot is spawned, so a recycled id cannot inherit the previous occupant's ZP window; 7B free at `$CF9C-$CFA2` |
| `$CFA3` | 1B | `sidFlag` (`kernel-data.inc`) | **The tune's flag byte**: the operand of the last `FLG` command the running tune executed. Written by the SID player (`sidplay.inc`), read by any task as `sidFlag`; zeroed by `kSidPlay` when it claims the SID. A level, not a queue — a reader that polls sees only the newest value. Nothing in the kernel reads it |
| `$CFA4-$CFFF` | 92B (1 free) | `sprite.inc` | **The per-task sprite state, then the kernel-only bytes** — one byte free (`$CFFE`). `spriteSheetLo/Mid/Hi` (24B: one 24-bit record per sprite, `Hi = 0` = unresolved), the **shadow** (39B: `sprShReg` 16B X/Y, `sprShXHi` 8B per-sprite X-MSB flags assembled into `$D010` by the commit, `sprShColour` 8B, 7 control bytes) and `sprFrameIdx` (8B) are **one contiguous 71-byte run** — `SPR_BLK_LEN` — that is DMA'd in and out of a task's REU block on every display hand-over. Then the kernel-only bytes: `spriteSlotLo/Hi` (16B), `sprLiveOwner` 1B (the installed slot, `$FF` = none), `sprPubMask` 1B (ANDed into the `$D015` publish), `sprBusy` 1B (`$CFFD`: `kSpritePos` raises it around a position's three stores, and the commit skips that frame), then `sprFrameCount` 1B pinned at `$CFFF` (the per-frame clock a task reads to align an animation with the display). Every array is 8-wide, matching the hardware |
| **I/O** — `$D000-$DFFF` | | | |
| `$D000-$DFFF` | 4KB | — | ⚠️ Bankable RAM — `$01=$34` (CHAREN=0) maps RAM here. Display freezes, no IRQs/REU while banked. See §Bankable I/O RAM below. |
| (normal mode) | | | |
| `$D000-$D3FF` | 1KB | | ⛔ VIC-II registers (mirrored). ⚠️ Every VIC interrupt is off (`$D01A = 0`): the sprite commit runs once per frame from the CIA #2 NMI, below the picture. `$D000-$D02E` (sprite registers) and `$07F8-$07FF` (data pointers) are written **only** by `spriteCommit` |
| `$D400-$D7FF` | 1KB | | ⛔ SID registers (mirrored) |
| `$D800-$DBFF` | 1KB | | ⛔ Color RAM (4-bit SRAM) |
| `$DC00-$DCFF` | 256B | | ⛔ CIA #1 (Timer A = scheduler tick, Port A = keyboard) |
| `$DD00-$DDFF` | 256B | | ⛔ CIA #2 (disabled) |
| `$DF00-$DF0F` | 16B | | ⛔ REU registers |

---

## Bankable I/O RAM (`$D000-$DFFF`, 4KB)

With `CHAREN=0` (`$01` bit 2 clear), the 4KB I/O region maps to RAM instead of
hardware registers. This is **not** general-purpose RAM — it requires disabling I/O.

### How to access

```asm
    sei                         // interrupts must be off
    lda $01; pha                // save current banking
    lda #$34; sta $01           // HIRAM=0, CHAREN=0 → RAM at $D000
    ; ... use $D000-$DFFF as 4KB scratch ...
    pla; sta $01                // restore $01=$35
    cli
```

### Caveats

| What breaks | Why |
|---|---|
| Display freezes | VIC-II registers (`$D000-$D02E`) inaccessible |
| No IRQs | CIA #1 (`$DC00-$DC0F`) inaccessible — timer stops, keyboard dead |
| No REU DMA | REU registers (`$DF00-$DF0F`) inaccessible |
| Color RAM gone | `$D800-$DBFF` becomes RAM, not color nybbles |

The VIC-II retains its last programmed state — the screen goes static
but doesn't blank. ~1ms of freeze is tolerable for burst operations.

### Future use cases

- **REU transfer staging** — load 4KB from REU into `$D000`, swap I/O back, DMA elsewhere
- **Compression/decompression buffer** — unpack data here, copy out after restoring I/O
- **Disk sector cache** — 16 × 256B C64 disk sectors
- **Large sort/scratch space** — algorithms needing temporary working memory

---

### Kernel High Region (`$E000-$FFFF`)

| Address | Size | Label | Description |
|---|---|---|---|
| `$E000-$E0C2` | 195B | jump table | 65 × 3B JMP vectors (`kClearScreen`..`kBlinkReset`) |
| `$E0C3-$E0F5` | 51B | jump table | 16 × 3B gfx/scroll entries — the eager gfx ones are `jmp libTrap` (patched to the gfx.lib routine on load) + `kPrintGlyphAt` (`$E0F3`) |
| `$E0F6-$E0F8` | 3B | `kernel.asm` | `kMouseCall` — mouse.lib's one call entry, patched in place by `libLoad`. The `$E000` band has no spare entry left |
| `$E0F9-$E104` | 12B | jump table | 4 × 3B filesys in-place I/O stubs (`kReuCreate`/`kReuOpen`/`kReuReadAt`/`kReuWriteAt`) |
| `$E105-$E106` | 2B | | ✓ Free |
| `$E107-$E118` | 18B | | kStrcmp, kFillMatrix, kSetGfxMode, kFillColorRam, kFpCall, kReuDmaRange |
| `$E119` | 1B | | ✓ Free (vector headroom) |
| `$E11A-$E247` | 302B | `kernel-vars.inc` | Cursor state, screen base, semaphores, `taskSleepTicks`, kbFocus, randomSeed — plus **band spares** nothing reads, kept for their size and reusable in place: `bandSpareE11E` (2B), `taskLo`/`taskHi` (`$E1C8-$E1EF`, 40B — the task lookup tables fill most of the old spare; `MAX_TASKS` is 20 here, so raising it needs a new home), `bandSpareE1F0` (`$E1F0-$E1FE`, 15B), `bandSpareE200` (1B), and in `keyboard.inc` `bandSpareE7DA` (11B); `verify-map.ps1` lists them and `main.asm` pins them — plus reserved-but-dead bytes used as code/data homes, which is why the block's **SIZE is ABI**: `hexChars`' 16B is address-stability slack (keep the size or every label after it shifts), 15 of it holding `kmEvictAlloc` (`$E201`) — `kMalloc`'s pool-full recovery: evict one resident task (**never the caller**), then retry — and the 16th an `$EA` pad; two further dead bytes hold the kill cascade's root and fixpoint flag (`dlCascadeRoot`/`dlCascadeFlag`) — and the reserved byte after `randomSeed` is `surfResolved`, `surfDisplayed`'s scratch for `resolve(kbFocus)` (it must not use `kArg`: the scheduler calls it from the timer IRQ and `sysExit` calls it with a parked task's `kArg` live) |
| `$E248-$E7F0` | ~1.4KB | screen/input group | `screen-io.inc` (`$E248-$E4CF`) + `keyboard.inc` (`$E4D0-$E7F0`; the line editor that was here is `string.lib`'s), which also holds `sysSpeedShift` (`$E531`) — the machine's speed as a signed power of two, written by `speed.com` and read by sid.lib (see *VICE speed* in `quick-start.md`) — and `mouseKind` (`$E530`): the pointer device, 0 = off / 1 = 1351, written by the `mouse` command. Both ride in the band's NOP sled, so they add nothing to the band's size. ⚠️ **This band's labels are pinned ABI** — `keyrpt.com` pokes `keybRepeatLda`, and gfx.lib's `ffStk*`/`kCircle*`/`kEll*` scratch aliases sit above it (17 asserts in `main.asm` pin labels in the band), so a size change here must be paid back in place (an inert `.fill n, $ea` NOP sled keeps the size if the bytes are free) |
| `$E7F1-$EA4B` | 603B | `scroll-region.inc` (frag 1) | `setScrollRegion`/`scrollScreen`/`scrollScreenFocused`/`blitCharAt`/`blitCharAtRev` + `paRoute` (`$EA2D-$EA4B`, `kPrintCharAt`'s surface router). Unpinned: it slid down when the line editor and `getScrollRegion` moved to libraries |
| `$EA4C-$EC16` | 459B | `scroll-slot.inc` | `scrollScreenSlot` — per-row background slot scroll, either direction (one row per pass through `scratchBuf`, because REU cannot copy to REU); its REU address computations go through `sssAddr`/`sssAddrPlane` (`$EB9B`); then `scrollStep`/`scrSrc`/`scrDst`/`scrBlank`/`sssRow` (`$EBC9-$EBCD`), `scrollRows` (`$EBCE`) and `scrollRegionDown` (`$EBFF`, `kScrollRegionDown`'s body: sets `scrollStep`, dispatches through `scrollScreen`, clears it again, SEI-held throughout) |
| `$EC17-$EC74` | 94B | `spr-install.inc` | `sprInstall` + `sprStateMove`/`sprStateLoad`/`sprDmaSetup` — the **per-task sprite hand-over**: saves the live state into the outgoing display owner's REU block, loads the incoming owner's, re-DMAs its frames, sets `sprPubMask` and drops the collision latches. Called from the scheduler's restore path (between the save and the reload of the kernel ZP, so its ZP clobber is free) and from the top of every `sprite.lib` setter. A compare and an `rts` when nothing has changed |
| `$EC75-$ECCE` | 90B | `pool-top.inc` | Library pool placement + the caller's evictable pages: `dlLibCore`, `allocFromPoolTop`, `dlAllocCode`, `dlSeCaller` |
| `$ECCF-$ECDA` | 12B | `dynNameBuf` | Persistent task-name scratch for the loader, moved to the free run under `gfx.inc`'s `$ECDC` anchor |
| `$ECDB` | 1B | | ✓ Free — between `dynNameBuf` and `gfx.inc`'s `$ECDC` anchor |
| `$ECDC-$F4C9` | ~2.0KB | gfx + mgmt + utils | `gfx.inc` (`$ECDC-$EFF3`, with `dphAbiCheck` -- `dynParseHeader`'s `TASK_ABI` check, `abi-check.inc` -- at `$EDCB-$EDDE` below the pinned `doGfxSwitch` `$EDE1`; 2B free at `$EDDF-$EDE0` and 4B at `$EFF4-$EFF7`) + `text-blit.inc` (`$EFF8-$F123`) + `screen-mgmt.inc` (`$F124-$F3D9`; `kShareScreen` and three unused screen calls are `screen.lib`'s) + `semaphore.inc`/`screen-lock.inc`/`task-util.inc` (`$F3DA-$F47B`) + `reuCmpName` (`$F47C-$F4C9`). The sub-spans are routine-entry boundaries: `blitChar` opens `text-blit.inc`, `surfSlotToReu` opens `screen-mgmt.inc`, `semWait` opens the semaphore group and `reuCmpName` the last run |
| `$F4CA-$F7A9` | 736B | `malloc.inc` | Page-granular `kMalloc`/`kFree`. On a full pool `kmAllocNow` retries once through `kmEvictAlloc` — the step into `dlEvict` protects the caller, so the victim is always another task. ⚠️ **This block's SIZE is ABI**: the malloc tables that follow are pinned by exact-address asserts in `main.asm`, so any change here must be paid back in place |
| `$F7AA-$F8F8` | 335B | `poolevict.inc` | `dlPreEvict`..`dlFreePages` (the pre-evict loop's sufficiency test lives here) |
| `$F8F9-$FA6C` | 372B | `lib.inc` | Dynamic library loader + lib name strings (⚠️ `libNameSid` and `libNameIpc` are the odd ones out — their strings live in the `$FF7E` block, because more bytes here would have eaten that pocket) |
| `$FA6C-$FAB2` | 71B | `reu-go.inc` | `reuGo` — the shared setup for the kernel's non-hot REU transfers (C64 address, length and command as 5 inline bytes after the `jsr`) |
| `$FAB3-$FB1B` | 105B | `sprite-commit.inc` | `spriteCommit` — the per-frame sprite commit, from the NMI frame service below the picture: shadow → `$D000-$D02E`, `$D010` assembled from the per-sprite X-MSB flags, the pointers `$07F8-$07FF`; skipped while `sprBusy` is set |
| `$FB1C-$FB89` | 110B | `font-help.inc` | REU font helpers: `bootFontResolve` (resolve `gordon.fnt` → `fontRec*`), `fontDmaTo` (one 8-byte glyph to a caller-chosen C64 address — the direct fetch `blitChar` uses) and `fontGlyph` (the FONT_GLYPHS wrapper the slot blitter uses); its 24-bit FS-offset arithmetic expands the `fs-offset.inc` macros |
| `$FB8A-$FC3B` | 178B | `frame-split.inc` | The raster splits: `timerNmi` (the NMI's timer branch: the frame service on timer A, the displayed task's hook again on timer B), `hookRun` (calls a resident task's frame hook with X = the event), `splitArm` (the line a hook asked for → a timer B count, from timer A's position in the frame, never under `SA_MIN` = 128 cycles: a nearer line's hook is called from the same NMI) — one block; then **3B free at `$FC3C-$FC3E`**, the code chain's growth room, up to the `$FC3F` gfx scratch pin |
| `$FC3F-$FF7D` | 831B | gfx.lib scratch | **One contiguous block** (no `.pc` pin): flood-fill span-seed stacks + working vars + `kEll*` ellipse scratch (`ffStkXLo`..`kEllTemp`, `$FC3F-$FF6F`) **+ `kCircle*` circle scratch (`$FF70-$FF7D`)** |
| `$FF7E-$FFA4` | 39B | `main.asm` | **`sid.lib` + `ipc.lib` call entries and the `sid`/`ipc`/`fsread` name strings**: `kSidPlay` `$FF7E` / `kSidHush` `$FF81` / `kIpcPost` `$FF84` / `kIpcPick` `$FF87` (four 3-byte `jsr libLazy` entries — they cannot go in the `$E000` table, which is full) + `"sid.lib"` + `"ipc.lib"` + `"fsread.lib"`, all under one `.pc = $FF7E`. The four entries come first, so each address is fixed arithmetic ($FF7E + 3n) and can be pinned by an assert |
| `$FFA5-$FFD5` | 49B | `frame-state.inc` | The per-task hook tables, published and pinned — `taskHookLo` `$FFA5`, `taskHookHi` `$FFB9` (20B each; aliased in `kernel-data.inc`, asserted in `main.asm`) — then `fscVec`, `hookRun`'s jump vector, the published split request `splitLineLo`/`splitLineHi` (`$FFCF`/`$FFD0`) and the splits' own bytes |
| `$FFD6-$FFE4` | 15B | `main.asm` | `copyParentCwd` — gives a new child slot (X) the spawner's cwd snapshot (`taskCwdLo/Hi`), called from `spawnCore` for dynamic and thread children; `$FFE5` is 1B free |
| `$FFE6-$FFE8` | 3B | `main.asm` | **`kLibHold` entry stub** (`jmp libHold`) — *not* a library entry, it is library-system machinery, so it keeps its own `.pc = $FFE6` anchor at the far end of the pocket; the routine itself is the 42B `lib-hold.inc` block at `$1D16-$1D3F`. ⚠️ The `$FF7E` block and this stub must stay the **last thing assembled**: a `.pc` moves the location counter, and anything emitted after it continues past `$FFFF` |
| `$FFE9-$FFF5` | 13B | `kernel.asm` | `gfxSurfPrep`'s tail — the cursorRow/cursorOn stores, reached by `jmp` from `$CA62` |
| `$FFF6-$FFF8` | 3B | `kernel.asm` | `kScrollRegionDown` entry stub (`jmp scrollRegionDown`) — the `$E000` table and the `$E107` vector headroom are both full, so a new entry takes the last free bytes of the band. **1B free at `$FFF9`** |
| `$FFFA-$FFFF` | 6B | | ⛔ Hardware vectors (NMI, RESET, IRQ) |

---

## Zero Page Detail

| Address | Label | Size | Owner | IRQ Safe? | Purpose |
|---|---|---|---|---|---|
| `$00-$01` | — | 2B | CPU | — | 6510 port registers (never use) |
| `$02-$EF` | — | 238B | Tasks | ✓ | Task ZP scratch; DMA-preservable per-task via REU |
| `$F0` | `blinkRate` | 1B | Kernel | ⛔ | Cursor blink interval (ticks), set via `blink.com` and re-derived by `speed.com` |
| `$F1-$F2` | `dataPtr` | 2B | Scheduler | ⚠️ saved/restored | Task-private data pointer |
| `$F3-$F4` | `taskNamePtr` | 2B | Spawn (SEI) | ✓ | Task name pointer for spawn |
| `$F5-$F6` | `kPtr` | 2B | Kernel | ⚠️ saved/restored | String/screen pointer |
| `$F7-$F8` | `spawnPtr` | 2B | Spawn (SEI) | ✓ | Task entry address for spawn |
| `$F9-$FA` | `srcPtr` | 2B | Kernel | ⚠️ saved/restored | Scroll/keyboard scratch (kernel-clobbered) |
| `$FB-$FC` | `tmpPtr` | 2B | Scheduler | ⛔ IRQ | TCB pointer — do not use in tasks |
| `$FD` | `curTask` | 1B | Scheduler | ⛔ IRQ | Current task index |
| `$FE` | `saveSP` | 1B | Scheduler | ⛔ IRQ | Temp SP during context switch |
| `$FF` | `kbTemp` | 1B | IRQ | ⛔ IRQ | Keyboard scan temp — do not use in tasks |

---

## Kernel Argument Block (`$4000-$4007`)

`kArg` (4 bytes at `$4000`) and `kResult` (4 bytes at `$4004`, overlapping `kArg+4..+7`)
are the kernel's shared parameter block. They are clobbered by virtually every kernel call.
Tasks must assume the entire 8-byte range is garbage after any `jsr` to a kernel routine.

| Bytes | Label | Purpose |
|---|---|---|
| `$4000-$4003` | `kArg` | Primary kernel arguments (4 bytes) |
| `$4004-$4007` | `kResult` | Math results / extended arguments (4 bytes, overlaps `kArg+4`) |

### Routines that use kArg/kResult

| Category | Routines | Usage |
|---|---|---|
| Math | `kMul16` | Operands: `kArg`/`kArg+2` (16-bit). Result: `kResult` (32-bit product) |
| Math | `kDiv16` | Operands: `kArg`/`kArg+2` (16-bit). Result: `kResult` (16-bit quotient + 16-bit remainder) |
| REU DMA | `kReuToC64`, `kReuFromC64` | REU addr lo/hi/bank: `kArg`..`kArg+2`. Length: `kArg+3`/`+4`. Control: `kArg+5` |
| REU fill | `kReuFillC64`, `kReuFillReu` | REU addr: `kArg`..`kArg+2`. Length: `kArg+3`/`+4`. Fill byte in A |
| REU FS | `kReuSave`, `kReuLoad`, `kReuDelete`, `kReuDirEntry`, `kReuFormat` | Name: `kArg`/`+1`. End addr: `kArg+2`/`+3`. Size: `kArg+4`/`+5`. Flags: `kArg+2`. Entry index in A/X; 24-bit offset in `kArg+3/4/5` |
| Time | `kGetTime` | Writes CIA TOD hours/min/sec/decisec → `kArg`..`kArg+3` |
| | `kSetTime` | Reads `kArg`..`kArg+3` → CIA TOD |
| | `kPrintTime` | Uses `kArg` as scratch during formatting |
| Screen lock | `kLockScreen` | Saves `kArg`..`kArg+7` to per-task `taskKArg*` arrays |
| | `kUnlockScreen` | Restores `kArg`..`kArg+7` from per-task arrays |
| Screen mgmt | `kAllocScreen` | `kArg+1` = charset (0=lower, non-zero=upper). `kArg+2` = screen hi |
| | `viewScreen`, `switchView` | `kArg` = target task index |
| gfx.inc | `doGfxSwitch` | `kArg+0` = fromTask, `kArg+7` = toTask |
| Syscalls | `spawnCore` | `kArg` = error code, `kArg+1` = dataSize, `kArg+6`/`+7` = zpBase/zpLen |
| | `sysSetPrio` | `kArg+1` = priority (0-5) |
| | `sysSleep` | `kArg+1` = tick count (1-255) |
| | `sysAllocScreen` | `kArg+1` = charset |
| Misc | `gfxSlotAlloc` | `kArg` = bitmap free-map byte scratch |

---

## Kernel + Task Code (`$0810-$13CC` — ~2.9KB)

Core OS code in low RAM. Task binaries live on the REU FS and are loaded into the pool at runtime.

| File | Contents |
|---|---|
| `kernel.inc` | `MAX_TASKS=20`, TCB offsets, timer constants, ZP labels, screen tail constants |
| `init.inc` | Boot sequence, `$01=$35`, REU detection, `initTCB`/`initTCB_ptr` |
| `scheduler.inc` | `switchTask`, REU DMA save/restore, `findNextAlive`, `reschedule` |
| `irq.inc` | `irqHandler`, `irqRet`, keyboard poll dispatch, sleep tick |
| `syscall.inc` | Dispatcher, 14 syscalls, `findFreeSlot`, `shrinkTotalTasks`, `transferFocusAway`, cascading kill |

---

## Task Lookup Tables (`$E1C8-$E1EF` — 40B)

Runtime lookup tables `taskLo`/`taskHi` (`MAX_TASKS` slots each, 20B each;
`taskLo` at `$E1C8`, `taskHi` at `$E1DC`, populated at spawn time). They live in
the `$E11A` band's old spare, which is why the low library table block could
start at `$186F`.

---

## Kernel Data (`$4000-$4303`)

Kernel data lives in C64 RAM at `$4000-$4303` (772B). The per-task
**stack images** (256B each) live in REU; only `savedSP` remains in
C64 RAM. Layout in `main.asm` order:

| Address | Label | Size | Description |
|---|---|---|---|
| `$4000-$4007` | `kArg`/`kResult` | 8B | Kernel argument block (see below) |
| `$4008-$400F` | `readStrBuf`..`readStrMode` | 8B | `kReadString`'s state — the rest of the 16-byte switch block `kArgDma` saves per task |
| `$4010-$4012` | `crashSlot`/`crashPcLo`/`crashPcHi` | 3B | Last `BRK` crash: slot (`$FF` = none) and the `BRK`'s address |
| `$4013` | `breakReq` | 1B | RUN/STOP+RESTORE target (`$FF` = none) |
| `$4014` | `fnaWaiter` | 1B | `findNextAlive`'s idle fallback (last key-waiter skipped, `$FF` = none) |
| `$4015-$401C` | `SID_POS_BLOCK` | 8B | The SID player's published per-voice position and song jiffies (sid.lib writes it) |
| `$401D` | `tickCount` | 1B | Scheduler-tick counter (59.2 Hz PAL) |
| `$401E-$401F` | `sidChip2Lo`/`sidChip2Hi` | 2B | The second SID chip's published base (`$00,$00` = none) |
| `$4020-$4033` | `savedSP` | 20B | Per-task saved stack pointer (the ONLY TCB data in C64 RAM) |
| `$4034-$4047` | `taskKeyWait` | 20B | 1 = the task is parked waiting for a key; the scheduler skips it until a key can reach it |
| `$4048-$4049` | `sidPosTick2` | 2B | The second stream's play clock (a pair's stream 1; stream 0's is `SID_POS_TICK`) |
| `$404A` | `sidFlag2` | 1B | Stream 1's tune flag (a pair's right-hand half; `sidFlag` is stream 0's) |
| `$404B-$404C` | `sidMeasure` | 2B | The measure stream 0 declared with `MS#` (a declaration, not a count) |
| `$404D-$404E` | `sidMeasure2` | 2B | The measure stream 1 declared with `MS#` |
| `$404F` | `reuDirPage` | 1B | The directory page `reuDirBuf` holds: `reuDirPageDma` writes it on every transfer, a path that fills the buffer another way writes `$40` or more; `fsread.lib` skips its page DMA when it matches. `$FF` at boot |
| `$4050-$4063` | `taskState` | 20B | `0`=DEAD, `1`=ALIVE, `2`=PAUSED, `3`=SLEEPING, `4`=SWAPPED (code evicted; scheduler skips, `resume` refuses) |
| `$4064` | `totalTasks` | 1B | Runtime scheduler scan range |
| `$4065-$4078` | `taskNameLo` | 20B | Task name string pointers (lo) |
| `$4079-$408C` | `taskNameHi` | 20B | Task name string pointers (hi) |
| `$408D-$40A0` | `taskPriority` | 20B | Priority 0-5 |
| `$40A1-$40B4` | `taskSliceLeft` | 20B | Slices remaining this round |
| `$40B5-$40C8` | `screenAlloc` | 20B | `1` = task has an allocated surface |
| `$40C9-$40DC` | `screenOwner` | 20B | `$FF`=owns, index=shares another's screen |
| `$40DD-$40F0` | `taskDataPtrLo` | 20B | Per-instance data buffer pointer (lo) |
| `$40F1-$4104` | `taskDataPtrHi` | 20B | Per-instance data buffer pointer (hi) |
| `$4105-$4118` | `taskDataSize` | 20B | Bytes allocated for this instance |
| `$4119-$412C` | `taskParent` | 20B | Parent task index (`$FF` = none) |
| `$412D-$4140` | `taskThreadIdx` | 20B | Counter for `threadSpawn` naming |
| `$4141-$4154` | `taskThreadNameReuLo` | 20B | Per-task REU address of the generated `parent.N` thread name (lo) |
| `$4155-$4168` | `taskThreadNameReuHi` | 20B | … (hi) |
| `$4169-$416A` | `dataHeap` | 2B | Bump allocator pointer into `$1D40-$1FFF` |
| `$416B-$416C` | `dataHeapEnd` | 2B | End of data heap (`$2000`) |
| `$416D-$4180` | `taskZpBase` | 20B | ZP DMA base (0=disabled) |
| `$4181-$4194` | `taskZpLen` | 20B | ZP DMA length |
| `$4195-$41A8` | `taskZpReuLo` | 20B | Precomputed REU ZP shadow address (lo) |
| `$41A9-$41BC` | `taskZpReuHi` | 20B | … (hi) |
| `$41BD-$41D0` | `screenKind` | 20B | `0`=none, `2`=hires-text, `3`=mc-graphics |
| `$41D1-$41E4` | `taskGfxReuLo` | 20B | REU surface-slot address (lo) |
| `$41E5-$41F8` | `taskGfxReuHi` | 20B | … (hi) |
| `$41F9-$420C` | `taskGfxReuBank` | 20B | … (bank) |
| `$420D-$4220` | `taskGfxBorder` | 20B | Per-task bitmap border color |
| `$4221-$4234` | `taskGfxBg0` | 20B | Per-task bitmap bg0 color |
| `$4235-$4248` | `taskGfxBg1` | 20B | Per-task bitmap bg1 color |
| `$4249-$425C` | `taskGfxBg2` | 20B | Per-task bitmap bg2 color |
| `$425D-$4268` | `reuFs*` | 12B | REU FS state: dirBase/dataBase (lo/hi/bank), capacity (lo/hi/2), `reuTotalBanks` (word), `reuFsEnabled` |
| `$4269-$4275` | `reuFs*` | 13B | `reuFsNameTmp`, `reuFsPtr` (3B, 24-bit), `reuFsRemain`, `reuFsFile`, `reuFsLen`, `reuFsFlags`, `reuFsName` |
| `$4276-$429B` | `cmdArgsBuf` | 38B | Foreground-command args buffer (shell writes, command tasks read) |
| `$429C-$42B6` | — | 27B | `sprmult.lib`'s five call entries + its name |
| `$42B7-$42DB` | — | 37B | `curSyncTail`/`curSyncSet` — the cursor-record sync at the end of `printChar`/`newline`/`printGlyph` and `setCursor` |
| `$42DC-$42FF` | — | 36B | `dlSeRange` — the loader's self-evict trial: a page range cleared in or set again in `poolBitmap` |

---

## Surface Slot Layout (REU, bank 1+, 10 KB per slot)

| Offset | Size | Content |
|---|---|---|
| `+$0000` | 8KB | Pixels (hires bitmap, 320×200) |
| `+$2000` | 1KB | Video matrix (hires: color nibbles; mc: colors) |
| `+$2400` | 1KB | MC color RAM |
| `+$23E8` | 2B | Cursor column/row (matrix tail) |
| `+$23EA` | 1B | Cursor enable (matrix tail) |
| `+$23EB` | 1B | Saved matrix byte under the block (save/restore blink) |
| `+$23EC` | 2B | Saved column/row — block-OFF position (save/restore blink) |
| `+$23EE` | 2B | Scroll region top/bottom (matrix tail) |
| `+$23F0` | 8B | Saved glyph bytes — block-OFF (save/restore blink) |

---

## Screen Buffer Layout — ⚠️ LIVE FRAMEBUFFER (all-bitmap model)

> `$2000-$3FFF` holds the **displayed surface's pixels** (hires bitmap,
> 8KB) and `$0400-$07FF` its video matrix. Every view switch DMAs the
> current surface back to its REU slot and the incoming surface into the
> framebuffer (`surfSave`/`surfLoad` in `gfx.inc`). Surfaces **never live
> permanently in this range** — all 28 slots are in REU (bank 1+, 10 KB
> each). Never place permanent code or kernel data here.

```text
$2000 ┌──────────────────── framebuffer — 8KB pixel data
      │  320×200 hires bitmap; cell N at (row*40+col)*8 bytes
$3FFF
$0400 ┌──────────────────── video matrix — 1KB, hires color nibbles
$07E8 │  cursor col / row (matrix tail)
$07EA │  cursor enable
$07EB │  saved matrix byte (save/restore blink)
$07EC │  saved col / row (block-OFF position)
$07EE │  scroll region top / bottom
$07F0 │  saved glyph bytes ×8 (block-OFF)
$07FF
```

`kAllocScreen(mode)` allocates a REU slot (mode 0 = hires-text,
1 = mc-graphics), fills it (pixels = 0, matrix bg nibble = bg0), and
`doGfxSwitch` brings it into the framebuffer when the task gains focus.

### Framebuffer Matrix Tail (offsets within `$0400-$07FF`)

| Offset | Constant | Size | Content |
|---|---|---|---|
| `+$3E8` | `GFX_CURSOR_COL` | 1B | Cursor column |
| `+$3E9` | `GFX_CURSOR_ROW` | 1B | Cursor row |
| `+$3EA` | `GFX_CURSOR_ON` | 1B | Cursor enable (`cursorOn`) |
| `+$3EB` | `GFX_CURSOR_NIB` | 1B | Saved matrix byte under the block |
| `+$3EC` | `GFX_CURSOR_SCOL` | 1B | Saved column (block-OFF position) |
| `+$3ED` | `GFX_CURSOR_SROW` | 1B | Saved row (block-OFF position) |
| `+$3EE` | `GFX_SCROLL_TOP` | 1B | Scroll region top |
| `+$3EF` | `GFX_SCROLL_BOTTOM` | 1B | Scroll region bottom |
| `+$3F0` | `GFX_CURSOR_GLYPH` | 8B | Saved glyph bytes (block-OFF) |

The same tail layout exists in every surface slot at `slot + $23E8`
(`GFX_CURSOR_*`); the scheduler syncs the focused task's cursor state
between the framebuffer tail and its slot tail on context switches.

---

## TCB Layout (stack images in REU)

Each task's 256-byte stack image (`$0100-$01FF`) lives in REU (bank 0,
`task × 256`), DMA-swapped on every context switch. The only per-task TCB
data kept in C64 RAM is `savedSP`.

| Where | Size | Field |
|---|---|---|
| C64 `$4020 + index` | 1B | `savedSP` — stack pointer when preempted (`$F7` initially) |
| REU `$00:(task)00` + `savedSP` | 256B | Stack image — copy of `$0100-$01FF`. Only the used portion (`$0100 - savedSP` bytes) is DMA'd per switch (typically ~9B for idle tasks). |

---

## I/O Region (`$D000-$DFFF`)

All registers are mirrored within their allocated blocks. No usable RAM exists in this range.

| Range | Device | Registers |
|---|---|---|
| `$D000-$D02E` | VIC-II | 47 registers: sprite positions, raster line, screen control (`$D011`, `$D016`, `$D018`), border/bg colors (`$D020`-`$D023`), sprite colors. Mirrored every 64 bytes through `$D3FF`. |
| `$D400-$D41C` | SID #1 | 29 registers: 3 voice oscillators (freq, pulse width, waveform, ADSR), filter cutoff/resonance/mode, volume. Mirrored every 32 bytes through `$D7FF`. |
| `$D800-$DBFF` | Color RAM | 1KB of 4-bit SRAM (nybbles). Stores foreground color per screen cell. Not affected by `$01` banking. Saved/restored on screen switch via REU DMA. |
| `$DC00-$DC0F` | CIA #1 | 16 registers: Port A (`$DC00`, keyboard matrix column drive), Port B (`$DC01`, keyboard row read), Timer A (`$DC04`-`$DC05`, scheduler tick), Timer B (`$DC06`-`$DC07`), ICR (`$DC0D`, IRQ ack), CRA (`$DC0E`, continuous mode). Mirrored every 16 bytes through `$DCFF`. |
| `$DD00-$DD0F` | CIA #2 | 16 registers: Port A bits 0-1 (`$DD00`) = VIC-II bank select. Disabled via `$DD0D = $7F`. Mirrored every 16 bytes through `$DDFF`. |
| `$DE00-$DEFF` | Open bus / REU | REU uses some addresses in this range on some hardware revisions. |
| `$DF00-$DF0F` | REU | 16 registers: status (`$DF00`), command (`$DF01`), C64 addr (`$DF02`-`$DF03`), REU addr (`$DF04`-`$DF06`), transfer length (`$DF07`-`$DF08`), control (`$DF0A`). Boot halts if REU not detected. |

---

## EhBASIC Memory (`basic.tsk`)

Gordon Basic (`basic.tsk`, relocatable) is loaded from the REU FS by
`run basic` — it is **not** embedded in the kernel PRG
(`tools/build-reu.ps1` pre-seeds it).

| Parameter | Value |
|---|---|
| Binary | `basic.tsk` — relocatable (`BASIC_FLAGS=$01` = RELOCATABLE), code ≈ 15.7KB + 256B header + fixup tail; loads into the task pool (relocatable, nominal origin `$5000`). Single-instance — `run basic` twice → `? already running` |
| Program RAM | Persistent 64 KB REU **working file** `basicwrk`, a hidden file — `run basic` reuses it if present and creates it if absent; deleted on `EXIT` (a crash leaves it for the next run); the 5-byte file record is handed to BASIC in the instance buffer (`dataPtr`) |
| `ram_base`/`ram_top` | REU working-file offsets `$0000-$FFFF` — no pinned C64 region |
| `data_size` | 49 (5-byte file record, 5-byte line state, 2 spare, 32-byte `basic.msg` record) |
| Input buffer | `ibuffs` — 127B (+ the end marker) in `basic`'s own image (`eb2Block`, `basic.asm`), with `ccflag`..`vec_sv` after it; relocated with the code, and placed so it does not cross a page |
| ZP DMA | header declares `zp_base=$04`, `zp_len=$EC` (preserves `$04-$EF` across context switches) |

---

## GordonProlog Memory (`prolog.tsk`)

GordonProlog (`prolog.tsk`, relocatable, pinned) is the Prolog interpreter
([prolog.md](prolog.md)); `run prolog` loads it from the REU FS.

| Parameter | Value |
|---|---|
| Binary | `prolog.tsk` -- relocatable, flags `KF_RELOCATABLE | KF_NOT_EVICTABLE`; 12,022 B of resident code plus ten overlays in `prolog.ovl` (about 17 KB of cold code) behind a 2,048-byte window in the image |
| Libraries | `string.lib`, `overlay.lib`, `fswrite.lib` -- all lazy, 18 pages (5 + 5 + 8) |
| `kMalloc` blocks | three, 47 pages in all: the heap block (39 pages: the atom table, 3,328 cells of heap, the 416-byte live bitmap, the 512-byte trail, the 512-byte choice stack and the file streams' 41 bytes of state), the predicate table (4 pages, 120 records) and the environment stack (4 pages, 128 frames) |
| Clause database | `prolog.db` -- a 64 KB hidden REU file the interpreter makes on its first run (not seeded); the clauses live there, not in C64 RAM |
| Output buffer | `prolog.out` -- a 64 KB hidden REU file the first `tell`/`append` makes; an output file's text collects there and `told` writes the file at its size |
| `data_size` | 128: the 127-character line buffer, with its terminator at offset 0 |
| ZP DMA | `zp_base=$02`, `zp_len=238` (`$02-$EF`): the block bases, the `(zp),y` pointers and every scalar scratch slot |
| Footprint | 112 of the 115 pool pages: 47 code, 18 libraries, 47 blocks |

---

## REU Layout

### C64 Stack Images (bank 0)
| REU Offset | Size | Owner |
|---|---|---|
| `$000000-$0013FF` | 5KB | Task stack images (20 × 256B) |
| `$001400-$001FFF` | 3KB | (free) |

### Char Shadows (bank 0) — live, opt-in
| REU Offset | Size | Owner |
|---|---|---|
| `$002000-$006FFF` | 20KB | **Live char shadows (opt-in)** — 20 × 1KB screen-code mirrors at `SHADOW_BASE + gfxSlot×$400` (`kSetCharShadow`) |
| `$007000-$007FFF` | 4KB | (free) |

### ZP DMA Shadows (bank 0)
| REU Offset | Size | Owner |
|---|---|---|
| `$008000-$0092BF` | 4.8KB | Per-task ZP shadows (20 × max 240B) |
| `$0092C0-$0096FF` | ~1.1KB | (free) |
| `$009700-$00983F` | 320B | Per-task switch-block shadows (20 × 16B, all 16 used: kArg/kResult + `kReadString`'s state) — **page-aligned on purpose** (`$9700`): the scheduler forms the address as `task × 16` with four shifts, whose result IS the low byte and whose carry is the high byte's increment (base alignment, stride and `task < 32` asserted in `main.asm`) |
| `$009840-$009FFF` | ~1.9KB | (free) |

### REU_BOUNCE + dead seed data (bank 0)
`$A000-$BDFF` is the `REU_BOUNCE` scroll/fill bounce (max 7680B).
`$BE00-$BFFF` is dead. The boot task seeds the whole region each boot;
the first scroll clobbers it — harmless.

### Per-task sprite state (bank 0)
| REU Offset | Size | Owner |
|---|---|---|
| `$00C000-$00C13F` | 320B | Thread names (20 × 16B) — the `parent.N` names `ps` prints |
| `$00C140-$00C3FF` | 704B | (free) |
| `$00C400-$00CDFF` | 2.5KB | **Per-task sprite state, 20 × 128B** at `REU_SPR_BASE + slot × 128` — the sheet records, the 39-byte shadow and the frame indices (71B used per block). Page-aligned on purpose: the block address is `slot × 128` with no add, so the base's low byte must be 0 (asserted in `main.asm`). Only the display owner's copy is live in kernel RAM; `sprInstall` swaps them with the display, and `warmSpriteReset` zeroes the region at a warm reboot |
| `$00CE00-$00FFFF` | ~12.5KB | (free in bank 0) — `grpaint`'s saved UI band lives in the task's own REU workspace (`REU_WS_BASE`), so nothing here claims a fixed address |

### Bitmap Slots (banks 1+)
28 slots × 10KB each at `$010000-$055FFF` (slot N = `$010000 + N×$2800`):

| Offset within slot | Size | Content |
|---|---|---|
| `+$0000` | 8KB | Pixel data |
| `+$2000` | 1KB | Video matrix |
| `+$2400` | 1KB | MC color RAM |
| `+$23E8` | 2B | Cursor column/row (matrix tail) |
| `+$23EA` | 1B | Cursor enable |
| `+$23EB` | 1B | Saved matrix byte under the block |
| `+$23EC` | 2B | Saved column/row (block-OFF position) |
| `+$23EE` | 2B | Scroll region top/bottom |
| `+$23F0` | 8B | Saved glyph bytes (block-OFF) |

### REU Full Summary
| REU Offset | Size | Usage |
|---|---|---|
| `$000000-$0013FF` | 5KB | Stack images |
| `$001400-$001FFF` | 3KB | (free) |
| `$002000-$006FFF` | 20KB | Live char shadows (opt-in, 20 × 1KB) |
| `$007000-$007FFF` | 4KB | (free) |
| `$008000-$0092BF` | 4.8KB | ZP DMA shadows |
| `$0092C0-$0096FF` | ~1.1KB | (free) |
| `$009700-$00983F` | 320B | switch-block shadows (20 × 16B, all 16 used: kArg/kResult + `kReadString`'s state) — page-aligned so the address is `task × 16` by shifts alone |
| `$009840-$009FFF` | ~1.9KB | (free) |
| `$00A000-$00BDFF` | ~7.5KB | Scroll bounce (7680B) + `kReuFillC64` fill byte |
| `$00BE00-$00BFFF` | ~0.5KB | (free) |
| `$00C000-$00C13F` | 320B | Thread names (20 × 16B) |
| `$00C140-$00C3FF` | 704B | (free in bank 0) |
| `$00C400-$00CDFF` | 2.5KB | **Per-task sprite state (20 × 128B)** — one block per task slot, swapped with the display |
| `$00CE00-$00FFFF` | ~12.5KB | (free in bank 0) — `grpaint`'s saved UI band is in the task's REU workspace |
| `$010000-$055FFF` | 280KB | Bitmap slots (28 × 10KB, banks 1+) |
| `$056000-$058FFF` | 12KB | (free — gap between bitmap slots and FS) |
| `$059000-$F7FFFF` | ~15.5MB | REU filesystem (16 KB directory + 24-bit data region, banks 5–247, capacity `$F23000`) — see table below |
| `$F80000-$F93FFF` | 80KB | **Per-task REU workspace** (`REU_WS_BASE`) — 20 slots × 4KB (`REU_WS_SIZE`), slot *n* at `REU_WS_BASE + n × $1000`, so slots 16–19 cross into bank 249. Zeroed at spawn by `clearSlotWorkspace`. Banks 248–249 |
| `$F94000-$F941FF` | 512B | `sid.lib` — **stream 0's** saved state (355B) during a two-chip play, the left stream |
| `$F94200-$F943FF` | 512B | `sid.lib` — **stream 1's** saved state, the right stream. One slot per stream: a save writes the resident stream's slot and the load that follows reads the *other* one, so with a single slot a save would overwrite what the load then restored and the resident stream would be ticked twice a jiffy. The library always writes a slot before reading it (`sidSongInitAll` saves stream 0 before stream 1 is ticked), so a cold or dirty image is harmless |
| `$F94400-$F9FFFF` | ~47KB | (free — the rest of the slack above 20 × 4KB inside the two banks the workspace reserved) |
| `$FA0000-$FAFFFF` | 64KB | **Block IPC frames** (`REU_IPC_BASE`) — 256 frames of 256 B, four block channels of 64 frames each for `ipc.lib`'s `kIpcPost`/`kIpcPick` block forms ([lib-ipc.md](lib-ipc.md)). A frame index *is* its address high byte: lo 0, hi = frame, bank `$FA`. Held out of the FS data region, so it costs the filesystem nothing. Bank 250 |
| `$FB0000-$FBFFFF` | 64KB | `grpaint`'s **undo/redo ring** ([gordonpaint.md](gordonpaint.md)) — six 10,240-byte canvas states (a `.pic` payload plus the mode and the palette), bank 251 |
| `$FC0000-$FFFFFF` | 256KB | Malloc shadow (banks 252–255, 32 KB/slot × 8 dyn slots) |

### REU Filesystem (banks 5+, multi-bank)
| REU Offset | Size | Usage |
|---|---|---|
| `$059000-$05CFFF` | 16KB | Directory (512 entries × 32 bytes, bank 5) |
| `$05D000-$05FFFF` | 12KB | Data region — bank 5 tail (`REU_FS_BANK5_CAP = $3000`) |
| `$060000-$06FFFF` | 64KB | Data region — bank 6 (+`$10000` per additional bank, up to bank 247) |
| `$F70000-$F7FFFF` | 64KB | Data region — the highest bank the filesystem may use. `reuFsCapacity` is `$3000 + (banks - 14) × $10000`, so the last data byte is `$F7FFFF`; the workspace, IPC and undo bands above it can never be allocated into |
| `$FC0000-$FFFFFF` | 256KB | **Malloc shadow** — banks 252–255, 32 KB/slot × 8 dyn slots (bank `252 + slot>>1`, within-bank offset `(slot&1)<<7`) |

Capacity formula (24-bit): `$3000 + (reuTotalBanks − 14) × $10000` — byte0 = `$00`, byte1 = `$30`, byte2 = `max(0, totalBanks − 14)` (= `$F2` at 256 banks). Banks 248–249 are the per-task workspace, 250 the IPC buffer and 251 the undo ring; the top 4 (252–255) are the malloc shadow.
For 16MB REU (256 banks): the FS data region spans banks 5–247, capacity ≈ 15.1 MB (`$F23000`). That is the only size that boots: `reuDetectSize` halts `init` with "needs a 16mb reu" on a smaller REU, so `reuFsInitBoot` stores this capacity as a constant.

---

## Free Memory Summary (C64 RAM)

Free ranges in C64 RAM, recomputed from the KickAssembler build map (every
range below is a gap between two emitted blocks or the tail of a pinned
pocket). `tools/verify-map.ps1` checks this exact set: `-ExpectTotal 312
-ExpectPockets 34` are its built-in defaults — no arguments needed.

> **The jump-table addresses in the docs have their own gate:**
> `tools/verify-jumptable-docs.ps1`. It pairs every `` `kName` `` in a
> `docs/kernel.md` section heading with the `$XXXX` that follows it and compares
> that against `src/kernel/jumptable.inc` — which `main.asm`'s `.assert`s pin to
> the assembled table, so `jumptable.inc` is the authority. A stale address is
> worse than a missing one: a task that assembles against the doc calls whatever
> now lives there. Two traps are documented in the script: a heading may list
> several entries on one line (pair each address with the name *before* it), and
> a stale address can collide with another entry's correct one (one routine's
> address can be another's), so repairs must be scoped to a section's own
> heading, never mapped globally.
>
> `tools/verify-inventory-docs.ps1` is the companion gate for
> [`kernel-call-inventory.md`](kernel-call-inventory.md) and
> [`library-call-inventory.md`](library-call-inventory.md): it checks every
> address those two quote (table rows and detail sections alike, <!-- BEGIN GENERATED:documented.addresses -->237<!-- END GENERATED:documented.addresses --> of them)
> against `jumptable.inc`, plus the alias rows
> (`kFreeBitmap` must resolve to the same address as `kFreeScreen`). Both gates
> read the whole `.const` list, trailing comments included — an end-of-line
> anchor in the pattern would silently skip every entry that has one, which is
> most of the table.

| Range | Size | Notes |
|---|---|---|
| `$080D-$080F` | 3B | Free — the tail of the BASIC loader block |
| `$0A5E-$0A75` | 24B | `cursor-find.inc` — `dlFindMaster`, the loader's file find, at the end of `init` (its `fs-offset.inc` macro expansions are inside it) |
| `$0A76-$0A97` | 34B | `main.asm` — `stdio.lib`'s eight call entries (`kCrtPrintf`, `kCrtPuts`, `kCrtMalloc`, `kCrtFree`, `kCrtToScreen`, `kCrtToAscii`, `kCrtSys`, `kCrtScrCommon`, `jsr libLazy`) + its name |
| `$0A98-$0A9F` | 8B | Free — the tail of `init`, below the fine-scroll tables (`$0AA0`) |
| `$0AA0-$0AC7` | 40B | `frame-state.inc` — `taskFineD011` `$0AA0` and `taskFineD016` `$0AB4`, every task's fine-scroll bits (20B each, published, pinned below `osName`/`osVersion` at `$0AD0`/`$0AD9`, which the shell reads there) |
| `$0AC8-$0ACF` | 8B | `dynTaskLibMaskTop` (bits 16-23 per dyn slot) — between the fine-scroll tables and `osName` (`$0AD0`) |
| `$0F72-$0F89` | 24B | Free — the kernel core's growth room (`frmTimerInit` takes `$0EAB-$0F19`, `reuRun` `$0F1A-$0F6C`, then the scheduler's save half to `$0F71`) |
| `$0F8A-$0FBF` | 54B | `slot-shadow.inc` — `fineResetEv`/`fineReset` (a slot's frame state back to the standard) and `clearKArgShadow`, the spawn path's clear of a recycled slot's switch-block shadow (at the top of the run so the room below stays one piece) |
| `$0FC0-$0FC9` | 10B | `libNameMouse` — the `"mouse.lib"` name string |
| `$0FCB` | 1B | Free (`gfxColorPending` takes `$0FCA`) |
| `$13CD-$13D3` | 7B | Free — the kernel core's growth headroom (the core's linear end is `kernelCoreEnd` at `$13CD`). ⚠️ Never park a routine at the bottom of this run: it is the core's only spare space |
| `$1715-$1736` | 34B | `clearSlotWorkspace` — `reu-fs.inc`, the spawn path's zeroing of a recycled slot's 4KB REU workspace (part of the FS code's tail run) |
| `$1737-$1757` | 33B | `font-glyph.inc` — `fontGlyph`, after `clearSlotWorkspace` |
| `$1758-$1795` | 62B | Free — the largest run, below `spawnCore` (`$1796`) |
| `$1844-$186E` | 43B | `printGlyphAt` (39B, `$1844-$186A`) + 4B free — above `sprite.lib`'s name string (`$1839-$1843`, 11B) and `warmBootReset` (26B at `$181D-$1836`, then 2B free), below `libStartPage` at `$186F` |
| `$1CBF` | 1B | Free — above `sysExit`+`seClean` (`sysExitMovedEnd <= $1CC0`) |
| `$1D14-$1D15` | 2B | Free — the tail of the frame routine's pocket, above `sprFrameDma` (84B) and below `kLibHold` |
| `$401E-$401F` | 2B | **Occupied** — `sidChip2Lo`/`sidChip2Hi`, the second SID chip's published base, between `tickCount` (`$401D`) and `savedSP` (`$4020`) |
| `$52C1-$52CC` | 11B used + 1B free | `kbScreenGate` (11B, `$52C1-$52CB`) — the switch path's entry for a display change the key scan recorded — then 1B free at `$52CC` |
| `$52FA-$52FF` | 6B | Free — the loader's remaining growth budget: after `dlProbeFit`, `dlInstallCursor` (`$52CD-$52EE`) and `scAfterPush` (`$52EF-$52F9`), below the pool (`$5300`) |
| `$CA1B-$CA2B` | 17B | `warmClearBufRecs` (kernel/warm-boot-reset.inc) — clears every slot's `taskDataSize`/`taskDataPtrLo/Hi` at a warm reboot, `jsr`-ed from `warmBootReset`. Between the REU DMA routines in `reu.inc` (ending `$CA1A`) and the sprite API (`$CA2F`) |
| `$CA2C-$CA2E` | 3B | Free — the tail of that run |
| `$CA6B-$CA8B` | 33B | `printGlyphAt`'s tail (32B, `$CA6B-$CA8A`) + 1B free — the pocket after `kSpriteCollide` + `clearSlotSprite` (51B at `$CA2F-$CA61`, then 1B free at `$CA6A`), below `dlEvMaybeSelf` (13B at `$CA8C-$CA98`). The routine is split here by SIZE and its two halves are joined by a `jmp` |
| `$CD97-$CD9E` | 8B | `dynTaskLibMaskLo` (bits 0-7 per dyn slot), between the scroll-region data and the sprite block at `$CD9F` |
| `$EA4C-$ECDA` | 655B | The band tail: `scrollScreenSlot` + `scrollRows` + `scrollRegionDown` (`scroll-slot.inc`, `$EA4C-$EC16`), `sprInstall` + the state mover (`spr-install.inc`, `$EC17-$EC74`), the pool-top helpers (`pool-top.inc`, `$EC75-$ECCE`) then **`dynNameBuf` 12B at `$ECCF-$ECDA`**; **1B free at `$ECDB`**, under `gfx.inc`'s `$ECDC` anchor |
| `$CCFA-$CD0B` | 18B | `overlay.lib`'s call entries `kOvInit`/`kOvChange` + its name, after `frame-scroll.inc` and pinned against `libNameLo` (`$CD0C`) |
| `$CDCF-$CDDD` | 15B | `kbApplyScreenReq` (14B, `$CDCF-$CDDC`) + `kbScreenReq` (1B at `$CDDD`) — the deferred display switch, applied from the scheduler's switch path so it never lands in a running task's `kArg` block. `sprBlkAddr` + `sprRestoreFrames` are 48B at `$CD9F-$CDCE`, before it |
| `$CDF5-$CDFD` | 9B | `blitGlyphFb` — the framebuffer glyph blitter, placed here so the code chain keeps its growth room (see `$FC3E`); + 2B free at `$CDFE-$CDFF` |
| `$E0F3-$E0F8` | 6B | `kPrintGlyphAt` (3B at `$E0F3`) then `kMouseCall` (3B at `$E0F6`) — the `$E000` band's own slack, where jump table group 2 stops. **No spare entry left** |
| `$E105-$E106` | 2B | Free (between the gfx table and the filesys stubs) |
| `$E119` | 1B | Free (vector headroom) |
| `$EA2D-$EA4B` | 31B | `paRoute` (`scroll-region.inc`) — `kPrintCharAt`'s surface router, directly below the band tail |
| `$EDCB-$EDE0` | 22B | `dphAbiCheck` (20B, `abi-check.inc`) then **2B free at `$EDDF-$EDE0`**, below the pinned `doGfxSwitch` (`$EDE1`) |
| `$EFF4-$EFF7` | 4B | Free — the end of `gfx.inc`, below the pinned `blitChar` (`$EFF8`) |
| `$FAB4-$FC3E` | 395B | The chain tail: `spriteCommit` (`sprite-commit.inc`, `$FAB4-$FB1C`), the REU font helpers (`font-help.inc`, `$FB1D-$FB8A`), the raster splits (`frame-split.inc`, `$FB8B-$FC38`), then **6B free at `$FC39-$FC3E`**, the code chain's growth room below the `$FC3F` gfx scratch pin |
| `$FFE9-$FFF8` | 16B | `gfxSurfPrep`'s tail (the cursorRow/cursorOn stores, `jmp`ed to from `$CA62`) then the `kScrollRegionDown` entry stub (`$FFF6-$FFF8`); 1B free at `$FFF9`, below the vectors |
| `$FFD6-$FFE4` | 15B | `main.asm` | `copyParentCwd` — child cwd inheritance helper used by `spawnCore` |
| `$FFE5` | 1B | Free — between `copyParentCwd` and `kLibHold` (`$FFE6`) |
| **Total (fixed headroom)** | **<!-- BEGIN GENERATED:kernel.free_b_summary -->83B across 29 pockets<!-- END GENERATED:kernel.free_b_summary -->**, plus 29B of band spares in the `$E11A` band (reusable in place, not counted) | ⚠️ This EXCLUDES the **512B of sprite slots (8 × 64B)**, which `verify-map.ps1` carves out because the map cannot show them. The sprite feature occupies **~1.1KB** in total: those 512B of fixed slots plus the code (`sprInstall` 94 + `warmSpriteReset` 34 + the helpers 48 + `kSpriteCollide`/`clearSlotSprite` 51 + `sprFrameDma` 84 + `spriteCommit` 105), the five entry stubs, the 71-byte per-task state block and the per-task REU blocks. `tools/verify-map.ps1` pins this total and the pocket count (its `-ExpectTotal` / `-ExpectPockets` defaults) and recomputes the runs from the build map, so the map stays the authority. Keep the free runs as long, clean runs rather than splitting them: every reader of this table budgets from the total |

Usable beyond the fixed headroom:

| Range | Size | Notes |
|---|---|---|
| `$1D40-$1FFF` | 704B | Data heap (bump allocator, per-instance task data; `dataHeap` resets to `$1D40` on warm reboot) |
| `$5300-$C5FF` | ~28.75KB | Task pool (115 × 256B pages) — task code grows **up** from the bottom, `.lib` libraries are placed **down** from the top |
| `$D000-$DFFF` | 4KB | Bankable I/O RAM (`$01=$34`) — requires disabling I/O |

### Library pool footprints

A `.lib` file's **code** is allocated from the **top** of the pool when the library loads and is
released when its last holder lets go, so a library's footprint is its code rounded up to
256-byte pages. The sizes are the build's own (its `N bytes of code` line per library), and
`tools/check-pool-budget.ps1` folds that sum, a task's own code, every library it holds
while alive — the eager ones its `libMask` names plus the lazy ones it loads — and the
`kMalloc` blocks it holds into the `? no space in pool` test:

<!-- BEGIN GENERATED:library.pool_table -->
| Library | Code | Pool pages | Headroom |
|---|---:|---:|---:|
| `time.lib` | 234 B | 1 | 22 B |
| `fswrite.lib` | 2,046 B | 8 | 2 B |
| `gfx.lib` | 6,314 B | 25 | 86 B |
| `fp.lib` | 1,989 B | 8 | 59 B |
| `string.lib` | 1,189 B | 5 | 91 B |
| `sid.lib` | 4,350 B | 17 | 2 B |
| `ipc.lib` | 1,433 B | 6 | 103 B |
| `sprite.lib` | 230 B | 1 | 26 B |
| `mouse.lib` | 251 B | 1 | 5 B |
| `fsread.lib` | 436 B | 2 | 76 B |
| `joy.lib` | 99 B | 1 | 157 B |
| `screen.lib` | 247 B | 1 | 9 B |
| `sprmult.lib` | 1,474 B | 6 | 62 B |
| `overlay.lib` | 1,048 B | 5 | 232 B |
| `stdio.lib` | 1,530 B | 6 | 6 B |
| `dir.lib` | 3,292 B | 13 | 36 B |
<!-- END GENERATED:library.pool_table -->

A task's live footprint is its own code plus whichever of these it holds while it runs — the
eager ones its `libMask` names at spawn, and any lazy one its startup touches. The pool is 115
pages.

### NOT Free (commonly mistaken)

| Range | Why |
|---|---|
| `$0400-$07FF` | Bitmap video matrix — VIC-II reads this during bitmap mode |
| `$0200-$03FF` | **Sprite slots 0-7** (8 × 64B) — the VIC fetches sprite pixels from here whenever a sprite is enabled, and a task may write a slot's pixels directly |
| `$13D4-$1795` | REU filesystem: `reuDirBuf` (256B) + FS code + `clearSlotWorkspace` + `fontGlyph` |
| `$1796-$181C` | `spawnCore`'s relocated first 132B + the 3-byte `jmp` seam back to the byte-identical remainder at `$0FCC` |
| `$529E-$52BF` | `warmSpriteReset` (a reboot unpublishes the sprite state, forgets which slot is installed and zeroes every task's REU block; called by `warmBootReset` and by the cold boot) |
| `$186F-$195E` | Library tables for 24 ids — `libStartPage`/`libPages`/`libRefCount` (`$186F-$18B6`), `libJumpLo` (`$18B7-$190A`), `libJumpHi` (`$190B-$195E`) |
| `$195F-$1976` | `dlPickRollByte` helper + `libNameReserved` (`"r.lib"`) |
| `$1977-$1A12` | Static data — gfx LUTs + font record + taskShadow (addresses unchanged) |
| `$1A1B-$1BC2` | `libstubs.inc` (the lazy call cold path); `$1BC3-$1C6D` is `nmi.inc`, `libNameScreen` and `kJoyCall` |
| `$1C6E-$1CBE` | `sysExit` + `seClean` |
| `$1CC0-$1D13` | `sprFrameDma` (84B frame-load routine; `$1D14-$1D15` is free, and `$1D16-$1D3F` is `kLibHold`) |
| `$2000-$3FFF` | Live framebuffer — never general-purpose RAM |
| `$4000-$4303` | Kernel data (`kArg`/`kResult`, `savedSP`, per-task arrays, REU FS state, the SID published block, sprmult.lib's entries) |
| `$4304-$430F` | `freeList` (orphan free-list) |
| `$4310-$529B` | Dynamic task loader (`dynload.inc` — can grow; `warmSpriteReset`, `kbScreenGate` and `dlProbeFit` follow it, then nothing may be pinned directly after it) |
| `$5300-$C5FF` | The task pool (115 × 256B pages) |
| `$C600-$C7FF` | `scratchBuf` |
| `$C800-$CA1A` | `reu.inc` + `math.inc` |
| `$CA2F-$CA61` | `kSpriteCollide` (reads the VIC's collision latches for the display owner) + `clearSlotSprite` (zeroes a recycled slot's sprite block at spawn) |
| `$CA99-$CBDE` | Dynamic task tables + malloc table + per-task buffers |
| `$CBDF-$CC74` | Boot task code |
| `$CC75-$CCBA` | `readstr-resume.inc` (input-wait park, switch-block clear) |
| `$CCBB-$CCF9` | `frame-scroll.inc` (the displayed task's fine scroll and hook, `splitGate`); 18B free after it |
| `$CD0C-$CD6B` | Lib descriptors (24-entry arrays; `$CD6C` is 1B free) |
| `$CD6D-$CD96` | `taskScrollTop`/`taskScrollBottom`/`scrollSeedBuf` (42B) |
| `$CD97-$CD9E` | `dynTaskLibMaskLo` (bits 0-7 per dyn slot) |
| `$1A13-$1A1A` | `dynTaskLibMaskHi` (bits 8-15 per dyn slot) |
| `$0AC8-$0ACF` | `dynTaskLibMaskTop` (bits 16-23 per dyn slot) |
| `$CD9F-$CDF4` | `sprBlkAddr` + `sprRestoreFrames` (48B) + `kbApplyScreenReq`/`kbScreenReq` (15B at `$CDCF-$CDDD`) + the five public `kSprite*` entry stubs (15B — four of them **are** `sprite.lib`'s call entries) + `sprPtrBytes` (8B) |
| `$CE00-$CF7B` | Char-shadow code |
| `$CFA4-$CFFF` | The per-task sprite state — one contiguous 71-byte run (24B sheet records + 39B shadow + 8B frame indices, DMA'd per hand-over) followed by `spriteSlotLo/Hi`, `sprLiveOwner`, `sprPubMask`, the 2B collision latch and `sprFrameCount` (**92B**) |
| `$D000-$DFFF` | I/O region — VIC-II, SID, CIA, Color RAM, REU registers |
| `$E000-$E0C2` | Kernel jump table group 1 (65 entries, `kClearScreen`..`kBlinkReset`) |
| `$E0C3-$E0F2` | Kernel jump table group 2 (16 gfx/scroll entries) |
| `$E0F9-$E104` | the in-place I/O entries (`kReuCreate`/`kReuOpen`/`kReuReadAt`/`kReuWriteAt`) |
| `$E107-$E118` | `kStrcmp`/`kFillMatrix`/`kSetGfxMode`/`kFillColorRam`/`kFpCall`/`kReuDmaRange` |
| `$E11A-$E247` | Kernel vars (`kernel-vars.inc`) + `kmEvictAlloc` + the cascade root/flag bytes |
| `$E248-$E7F0` | `screen-io.inc` + `keyboard.inc` |
| `$E7F1-$EA4B` | `scroll-region.inc` (frag 1) |
| `$EA4C-$ECDA` | `scroll-slot.inc` (`scrollScreenSlot` + `scrollRows` + `scrollRegionDown`) + `spr-install.inc` (`sprInstall`) + `pool-top.inc` (library pool placement) |
| `$ECDC-$F4C9` | `gfx.inc` + `text-blit.inc` + `screen-mgmt.inc` + semaphore/screen-lock/task-util + `reuCmpName` |
| `$F4CA-$F7A9` | `malloc.inc` (size ABI — the malloc tables are address-asserted) |
| `$F7AA-$F8F8` | `poolevict.inc` |
| `$F8F9-$FA6C` | `lib.inc` |
| `$FA6D-$FC3C` | `reu-go.inc` + `sprite-commit.inc` (`spriteCommit`, the per-frame sprite commit, from the NMI) + `font-help.inc` + `frame-split.inc` (the raster splits); 2B free at `$FC3D-$FC3E` |
| `$FC3F-$FF7D` | gfx.lib scratch — flood-fill + `kEll*` + `kCircle*`, one block (no pin) |
| `$4015-$401C` | `SID_POS_BLOCK` — the SID player's published block: per-voice next-command offsets, then `SID_POS_TICK` (song jiffies, 2B) |
| `$401E-$401F` | `sidChip2Lo`/`sidChip2Hi` — the second SID chip's published base (`$00,$00` = none) |
| `$401D` | `tickCount` — the scheduler-tick counter (59.2 Hz PAL), incremented from `irq.inc` |
| `$FF70-$FF7D` | gfx.lib circle scratch (`kCircle*`) — part of the `$FC3F-$FF7D` block |
| `$FFFA-$FFFF` | Hardware vectors |
