# GordonOS — Kernel Code Fragmentation Survey

> Snapshot of where every resident kernel module currently lives.
> Verified against the KickAssembler `Memory Map` block printed by
> `tools/build-kernel.ps1`; `tools/verify-map.ps1` recomputes these runs and pins
> the totals. What those free bytes mean in practice — and every other limit the
> system has — is [limitations.md](limitations.md).

The kernel's code and data are emitted as ~34 contiguous blocks, spread
from `$0801` to `$FF7D`. Most files assemble contiguously; the table below
splits a block further where it is useful (the per-file split comes from
`build/gordon-os.dbg`, which maps every address to its source file).
`scroll-region.inc`/`scroll-slot.inc` are two fragments by design, and the
`main.asm`/`kernel.asm` data blocks are placed intentionally.

> This document is about **kernel code/data** placement. The *task pool* is a
> different kind of fragmentation (a load needs N **adjacent** free pages) and is
> documented as an accepted limitation in
> [programmers-guide.md](programmers-guide.md) § Pool fragmentation.

---

## Kernel layout, by address (low → high)

| Address | Size | File | What's there |
|---|---|---|---|
| `$0801-$080C` | 12B | `main.asm` | BASIC stub |
| `$0810-$0E5A` | 1611B | `init.inc` + `scheduler.inc` + `irq.inc` + `syscall.inc` (the dispatcher and its 28B jump table, `$0E3F-$0E5A`) | Kernel core part 1 |
| `$0E5B-$0EBB` | 97B | `kbAnyKey` + `reuDma8` | the any-key check and the glyph DMA's bank split |
| `$0EBC-$0F2A` | 111B | `frame-timer.inc` | `frmTimerInit` -- the NMI frame timer's boot set-up (PAL/NTSC detection, the period, the fire line), and the raster splits' per-standard tables |
| `$0F2B-$0F7D` | 83B | `reu-run.inc` | `reuRun` -- long REU transfers as pieces of at most 1 KB, each through `splitGate` |
| `$0F7E-$0F89` | 12B | — | free — the kernel core's growth room |
| `$0F8A-$0FBF` | 54B | `slot-shadow.inc` | `fineResetEv`/`fineReset` (a slot's frame state back to the standard, at spawn and eviction) and `clearKArgShadow` — zeroes a recycled slot's switch-block shadow when a task is spawned into it (at the top of the run, so the room below stays one piece) |
| `$0FC0-$0FC9` | 10B | `main.asm` | `libNameMouse` -- the `"mouse.lib"` name string (`libNameLo/Hi[8]` points at it) |
| `$0FCA` | 1B | `main.asm` | `gfxColorPending` -- the frame-start colour apply's flag |
| `$0FCB` | 1B | — | free |
| `$0FCC-$13C9` | ~1.0KB | `syscall.inc` | Kernel core part 2 — `spawnCore`'s remainder (its first 132B sit at `$1796`) + the rest of the syscall layer, ending at `kernelCoreEnd` |
| `$13CA-$13D3` | 10B | — | free — the kernel core's growth headroom (`kernelCoreEnd` is `$13CA`). ⚠️ Never park a routine at the bottom of it: it is the core band's only spare space, and a change larger than it needs a relocation |
| `$13D4-$14D3` | 256B | `main.asm` | `reuDirBuf` |
| `$14D4-$1774` | 673B | `reu-fs.inc` | FS code (assembled after `reuDirBuf`) plus `clearSlotWorkspace` (34B at `$1753-$1790`) — the spawn path's zeroing of a recycled slot's REU workspace; 5B free at `$1791-$1795` |
| `$1775-$1795` | 33B | `font-glyph.inc` | `fontGlyph` -- one glyph to `FONT_GLYPHS`, filling the run below `spawnCore` |
| `$1796-$181C` | 132B | `syscall.inc` | `spawnCore`'s relocated front half + the 3B `jmp` seam into the byte-identical remainder at `$0FCC` |
| `$181D-$1838` | 28B | `warm-boot-reset.inc` | `warmBootReset` — the warm-reboot entry point: releases every library, drops the sprite intent, then `jmp start` |
| `$1839-$1843` | 11B | `main.asm` | `sprite.lib`'s name string (`libNameSprite`, `"sprite.lib"`) — the `$FFxx` band has no room for it (`kLibHold` is pinned at `$FFE6`) |
| `$1844-$186E` | 43B | `kernel.asm` | `printGlyphAt` (40B, `$1844-$186B`) + 4B free -- the `kPrintGlyphAt` fixed-cell glyph writer, a leaf reached from its jump-table entry |
| `$186F-$1896` | 40B | `tasks.inc` | `taskLo`/`taskHi` |
| `$1897-$189E` | 8B | — | free, between the task lookup tables and the static data block |
| `$189F-$1A12` | 372B | `main.asm` | lib runtime + `libJumpLo/Hi` (`LIB_CALLS` = 84 wide, 42 rows free) + `libColdOp/Lo/Hi` + gfx LUTs + font record/glyph scratch + `taskShadow`; `$1A13-$1A1A` (8B) free below `libColdSave`. ⚠️ The two tables end flush against `gfxRowLutLo`, so growing `LIB_CALLS` shifts this whole tail and every aliased copy of it |
| `$1A1B-$1BC2` | 424B | `libstubs.inc` | the ONE lazy cold stub `libLazy` + `libPickCold` + `libColdSave`/`libColdRestore` + `libLoadFail` + `libFailExit` |
| `$1BC3-$1C57` | 149B | `nmi.inc` | `nmiHandler` -- the timers (`timerNmi`, frame-split.inc; `frameService`: `frameCount`, the colours, the sprite commit, then `frameScroll`: the displayed task's fine scroll and hook) and RUN/STOP+RESTORE |
| `$1C58-$1C62` | 11B | `main.asm` | `libNameScreen` -- screen.lib's name, pinned below `kJoyCall` |
| `$1C63-$1C6D` | 11B | `main.asm` | `kJoyCall` + `libNameJoy` -- joy.lib's one lazy call entry and its name, pinned below `sysExit` |
| `$1C6E-$1CBB` | 78B | `syscall.inc` | `sysExit`+`seClean` — the task-exit path and its cleanup |
| `$1CC0-$1D15` | 86B | `sprite.inc` | `sprFrameDma` — the frame DMA (called by the library's `kSpriteFrame` and by `sprRestoreFrames`) |
| `$1D16-$1D3F` | 42B | `main.asm` | `kLibHold` — **fills this pocket exactly** (42B): there are no free bytes here |
| `$1D40-$1FFF` | 704B | — | data heap |
| `$4000-$4303` | 772B | `main.asm` | kernel data (kArg, TCB arrays, FS state) |
| `$4304-$430F` | 12B | `main.asm` | `freeList` |
| `$4310-$529D` | 3982B | `dynload.inc` | loader + `dlCopyArgs` + lib-lifecycle helpers; it ends exactly at `warmSpriteReset`'s pin (`$529E`), so any growth moves something out first |
| `$529E-$52BF` | 34B | `sprite.inc` | `warmSpriteReset` — a reboot unpublishes the sprite state, forgets `sprLiveOwner` and zeroes every task's REU block; called by `warmBootReset` and by the cold boot |
| `$52C1-$52CB` | 11B | `sprite.inc` | `kbScreenGate` — the switch path's entry for a display change the key scan recorded; `$52CC` (1B) free |
| `$52CD-$52DB` | 15B | `kernel.asm` | `dlProbeFit` — asks the allocator whether a free run of X pages exists |
| `$52DC-$52EE` | 19B | `cursor-helpers.inc` | `dlInstallCursor` -- `reuFsPtr` = the loader's cursor |
| `$52EF-$52FF` | 17B | — | free (loader headroom, below the pool) |
| `$5300-$C3FF` | 28.25KB | — | task pool (113 × 256B pages; tasks grow up, libs come down) |
| `$C400-$C7FF` | 1KB | `main.asm` | `scratchBuf` |
| `$C800-$C94D` | 334B | `reu.inc` | DMA routines (the two primitives' short path calls `splitGate` for 256 bytes or more) |
| `$C94E-$CA17` | 202B | `math.inc` | byteToDec, mul16/div16, random |
| `$CA18-$CA1A` | 3B | — | free -- below `warmClearBufRecs` |
| `$CA2F-$CA61` | 51B | `sprite.inc` | `kSpriteCollide` (reads the VIC's collision latches for the display owner) + `clearSlotSprite` (zeroes a recycled slot's sprite block at spawn) |
| `$CA6B-$CA8B` | 33B | `kernel.asm` | `printGlyphAt`'s tail (32B, `$CA6B-$CA8A`) + 1B free -- the routine is split across two runs by SIZE and its halves are joined by a `jmp` |
| `$CA8C-$CA98` | 13B | `kernel.asm` | `dlEvMaybeSelf` — caller-self detection for eviction (`dlEvMark`/`dlEvMarkShared`) |
| `$CA99-$CBDE` | 326B | `main.asm` | dyn task tables + malloc table + per-task colour buffers |
| `$CBDF-$CC74` | 150B | `boot.inc` | boot task |
| `$CC75-$CCBA` | 70B | `readstr-resume.inc` | `scanOrYield` + `zeroSwitchShadow` |
| `$CCBB-$CCF9` | 63B | `frame-scroll.inc` | `frameScroll` + `splitGate` — the displayed task's fine scroll and its hook |
| `$CCFA-$CD0B` | 18B | — | free — below the pinned lib descriptors (`$CD0C`) |
| `$CD0C-$CD4B` | 64B | `main.asm` | lib descriptors |
| `$CD4C-$CD5B` | 16B | `main.asm` | `dynTaskLibMask` |
| `$CD5C-$CD6C` | 17B | — | free |
| `$CD6D-$CD9E` | 50B | `main.asm` | scroll region per-task data |
| `$CD9F-$CDCE` | 48B | `sprite.inc` | `sprBlkAddr` (slot → REU block address) + `sprRestoreFrames` (re-DMA every resolved frame on a hand-over) |
| `$CDCF-$CDDD` | 15B | — | free |
| `$CDDE-$CDEC` | 15B | `sprite.inc` | the five public sprite entry stubs — four of them **are** `sprite.lib`'s call entries, patched in place by `libLoad` |
| `$CDED-$CDF4` | 8B | `sprite.inc` | `sprPtrBytes` (VIC data pointer bytes, one per slot) |
| `$CDF5-$CDFD` | 9B | `kernel.asm` | `blitGlyphFb` — the framebuffer glyph blitter, kept out of the packed code chain (+ `$CDFE-$CDFF`, 2B free) |
| `$CE00-$CF81` | 386B | `char-shadow.inc` | char-shadow code |
| `$CF82-$CFA1` | 32B | `slot-shadow.inc` | `clearSlotShadows` — zeroes a new task's ZP shadow when its slot is reused; `$CFA2` free |
| `$CFA4-$CFFF` | 92B (1 free, `$CFFE`) | `sprite.inc` | the per-task sprite state — one contiguous 71-byte run (24B sheet records + 39B shadow + 8B frame indices, DMA'd per hand-over) — then the kernel-only bytes: `spriteSlotLo/Hi`, `sprLiveOwner`, `sprPubMask`, the 2B collision latch and `sprFrameCount` (the per-frame clock) |
| `$E000-$E0C2` | 195B | `kernel.asm` | jump table group 1 (65 entries, `kClearScreen`..`kBlinkReset`) |
| `$E0C3-$E0F2` | 48B | `kernel.asm` | jump table group 2 (16 gfx/scroll entries) |
| `$E0F3-$E0F5` | 3B | `kernel.asm` | `kPrintGlyphAt` -- the `$E000` band's own slack, where jump table group 2 stops |
| `$E0F6-$E0F8` | 3B | `kernel.asm` | `kMouseCall` -- mouse.lib's one call entry, patched in place by `libLoad` |
| `$E0F9-$E104` | 12B | `kernel.asm` | the in-place I/O entries (`kReuCreate`/`kReuOpen`/`kReuReadAt`/`kReuWriteAt`) |
| `$E105-$E106` | 2B | — | free |
| `$E107-$E118` | 18B | `kernel.asm` | kStrcmp/kFillMatrix/kSetGfxMode/kFillColorRam/kFpCall/kReuDmaRange |
| `$E119` | 1B | — | free |
| `$E11A-$E247` | 302B | `kernel-vars.inc` | cursor/semaphore/keyboard vars |
| `$E248-$E4CE` | 647B | `screen-io.inc` | screen + cursor + blit |
| `$E4CF-$E7F0` | 802B | `keyboard.inc` | keyboard scan + ring buffer (the line editor is `string.lib`'s) |
| `$E7F1-$E9AA` | 442B | `scroll-region.inc` (frag 1) | `slotRegionAddr`/`setScrollRegion`/`scrollScreen`/`scrollScreenFocused`/`blitCharAt`/`blitCharAtRev` |
| `$EA2D-$EA4B` | 31B | `scroll-region.inc` | `paRoute` — `kPrintCharAt`'s surface router |
| `$EA4C-$EC16` | 459B | `scroll-slot.inc` | `scrollScreenSlot` + `sssAddr`/`sssAddrPlane` + the direction data, `scrollRows` and `scrollRegionDown` |
| `$EC17-$EC74` | 94B | `spr-install.inc` | `sprInstall` + `sprStateMove`/`sprStateLoad`/`sprDmaSetup` — the per-task sprite hand-over |
| `$EC75-$ECD9` | 101B | `pool-top.inc` | library pool placement (`dlLibCore`, `allocFromPoolTop`, `dlAllocCode`) + caller-eviction accounting (`dlCallerAddLibs`, `dlCallerLibPages`) |
| `$ECDA-$ECDB` | 2B | — | free, under `gfx.inc`'s anchor |
| `$ECDC-$EFF7` | 796B | `gfx.inc` | bitmap mode switch + surface alloc + `printCharAt`. ⚠️ **`.pc`-anchored at `$ECDC`**: its data addresses are ABI (gfx.lib hardcodes `gfxPixelMasks`/`gfxCol`/`dispIsBitmap`/`kLineX1Lo`/`kBoxColor`), so it must not drift when `scroll-region.inc` changes size |
| `$EFF8-$F123` | 300B | `text-blit.inc` | glyph blitters: `blitChar`/`blitFbCommon` (framebuffer) + `blitCharSlot`/`blitGlyphSlot` (REU slot); `blitGlyphFb` lives in the `$CDF5` pocket |
| `$F124-$F3D9` | 694B | `screen-mgmt.inc` | surface alloc/free + `switchView` + `setGfxMode` (share/take/view are `screen.lib`'s) |
| `$F3DA-$F413` | 58B | `semaphore.inc` | `semWait` + `semSignal` |
| `$F414-$F443` | 48B | `screen-lock.inc` | `lockScreen` + `unlockScreen` |
| `$F444-$F47B` | 56B | `task-util.inc` | `getTaskName` |
| `$F47C-$F4C9` | 78B | `kernel.asm` | `reuCmpName` (the name compare both filesystem halves use) |
| `$F4CA-$F7A9` | 736B | `malloc.inc` | `kMalloc`/`kFree` (page-granular) |
| `$F7AA-$F8F8` | 335B | `poolevict.inc` | `dlPreEvict`..`dlFreePages` |
| `$F8F9-$FA6C` | 372B | `lib.inc` | library loader + name strings |
| `$FA6D-$FAB3` | 71B | `reu-go.inc` | `reuGo` -- the shared setup for the non-hot REU transfers |
| `$FAB4-$FAC7` | 20B | `kernel.asm` | `dphAbiCheck` -- the header's interface-version check |
| `$FAC8-$FB30` | 105B | `sprite-commit.inc` | `spriteCommit` — the per-frame sprite commit from the NMI frame service: shadow → `$D000-$D02E`, `$D010` assembly, sprite pointers, `sprPubMask` gate, skipped while `sprBusy` is set |
| `$FB31-$FB9E` | 110B | `font-help.inc` | REU font helpers (`bootFontResolve` + `fontDmaTo`); the `fs-offset.inc` macros it expands live here too |
| `$FB9F-$FC3E` | 160B | `frame-split.inc` | the raster splits: `timerNmi`, `hookRun`, `splitArm` -- one block, up to the `$FC3F` anchor (no chain growth room left) |
| `$FC3F-$FF7D` | 831B | `kernel.asm` (gfx.lib data) | **one contiguous block**: flood-fill span-seed stacks + `kEll*` ellipse scratch + `kCircle*` circle scratch. ⚠️ **`.pc`-anchored at `$FC3F`**: gfx.lib hardcodes these addresses, so the code ahead of it grows into the gap above the anchor instead of moving them |
| `$FF7E-$FFD5` + `$FFE6-$FFE8` | 91B | `main.asm` + `frame-state.inc` | `sid.lib` + `ipc.lib` call entries and the `sid`/`ipc`/`fsread` name strings (`$FF7E-$FFA4`), the per-task hook tables, `hookRun`'s vector and the split bytes (`$FFA5-$FFD5`), plus the `kLibHold` stub at the far end (`$FFD6-$FFE5`, 16B, is free between them) — the block that must stay the last thing assembled. ⚠️ **The gfx scratch band below it ends at `$FF7D` with ZERO slack**: any growth anywhere in the kernel's code band collides with this block and fails the build |
| `$FFE9-$FFF5` | 13B | `kernel.asm` | `gfxSurfPrep`'s tail (the `cursorRow`/`cursorOn` stores, `jmp`ed to from `$CD5C`) — `$FFF6-$FFF9` is free, the run above the `$FF7E` block
| `$FFFA-$FFFF` | 6B | — | hardware vectors |

---

## Fragmented files

| File | Fragments |
|---|---|
| `dynload.inc` | ✅ **1** — `$4310-$529A` (the band continues with `warmSpriteReset`, `kbScreenGate` and `dlProbeFit`, then the pool at `$5300`) |
| `malloc.inc` | ✅ **1** — `$F4CA-$F7A9` |
| `polevict.inc` | ✅ **1** — `$F7AA-$F8F8` |
| `scroll-region.inc` | frag 1 `$E7F1-$E9AA` + `paRoute` `$EA2D-$EA4B`; `scrollScreenSlot`/`scrollRows`/`scrollRegionDown` are `scroll-slot.inc`, right after it at `$EA4C-$EC16` |
| `kernel.asm` | jump table `$E000-$E118` (no spare entry left — `kMouseCall` took the last one); `reuCmpName` `$F48B`; `blitGlyphFb` `$CDF5`; the gfx.lib working RAM at `$FC3F-$FF7D` (one block) |
| gfx.lib working RAM | **1** — flood-fill + ellipse + circle all at `$FC3F-$FF7D` |
| `main.asm` | BASIC stub `$0801`; `reuDirBuf` `$13D4`; static data block `$189F-$1A12` (lib tables + LUTs + font record + taskShadow); `libHold` `$1D16-$1D3F` (the pocket below the data heap, filled exactly); kernel data `$4000-$4303` + `freeList` `$4304`; sprmult.lib's five call entries + name `$429C-$42B6` and `reu-dma8-split.inc`'s `r8Cross` `$42B7-$42F1`; `scratchBuf` `$C400`; dyn tables `$CA99`; lib descriptors `$CD0C`; `dynTaskLibMask` `$CD4C`; scroll-region data `$CD6D`; sid.lib + ipc.lib entries + stubs + names + `kLibHold` `$FF7E-$FFE8` |
| `warm-boot-reset.inc` | **2 fragments** — `warmBootReset` `$181D-$1838` + `warmClearBufRecs` `$CA1B-$CA2B` |
| `sprite.inc` | **5 fragments** — `sprBlkAddr` + `sprRestoreFrames` + the 5 stubs + `sprPtrBytes` `$CD9F-$CDF4`, `warmSpriteReset` `$529E-$52BF`, `sprFrameDma` `$1CC0-$1D15`, `kSpriteCollide` + `clearSlotSprite` `$CA2F-$CA69`, tables/state `$CFA4-$CFFF`; `sprInstall` (`spr-install.inc`, `$EC17`) and `spriteCommit` (`sprite-commit.inc`, `$FAC8`) sit in kernel.asm's two code chains |
| `warm-boot-reset.inc` | **2 fragments** — `warmBootReset` `$181D-$1838` (the warm-reboot entry point: every library released, every task's sprite state forgotten, reached by re-pointing the scheduler's `jmp start`) + `warmClearBufRecs` `$CA1B-$CA2B` |
| `irq.inc` | `$0DAC-$0E22` — the interrupt dispatch, one source (CIA #1 Timer A, the scheduler tick) |

---

## Constraints on any move

- Jump table (`$E000-$E118`) is at fixed addresses — moving it breaks every `jsr`/`jmp` in tasks and libs; treat as pinned.
- The `main.asm` data blocks are pinned by hardcoded aliases in
  `src/tasks/kernel-data.inc`, `src/libs/gfx.asm`, `src/tasks/dynamic/shell.asm`,
  `src/tasks/dynamic/basic.asm` — a move must update those aliases **and**
  the `.assert` guards in `main.asm` in the same change.
- `poolevict.inc` has four exact-address asserts (`kEllCxLo`, `kEllTemp`,
  `ffStkXLo`, `ffSeedBit`) — it cannot move without breaking `gfx.lib`.
- `.inc` files must stay listed in `project-config.json` `sources`.
- Largest free pockets (largest first, as `tools/verify-map.ps1` reports them):
  `$CCFA-$CD0B` (18B), `$42F2-$4303` (18B, what is left of the kernel data
  block's pocket after `sprmult.lib`'s five call entries + name and
  `r8Cross`), `$52EF-$52FF` (17B, the
  loader's headroom below the pool), `$FFD6-$FFE5` (16B, below `kLibHold`), `$0F7E-$0F89`
  (12B, the kernel core's growth room), `$CA62-$CA6A` (9B) and the core's growth headroom
  `$13CD-$13D3` (7B); after those a tail of 8B-or-less pockets, for **175B free in total**
  across **32 pockets** (`$1844` and `$CA6B` hold `printGlyphAt`) - excluding the 512B of
  fixed sprite slots
  (`memory-map.md` has the full list). Nothing may occupy the core's growth
  headroom at `$13CD-$13D3`. `kLibHold` (42B) fills the 43B data-heap pocket at `$1D16`
  exactly, which is why it was written to size.
  ⚠️ Sprite data can only live in pages 2 and 3 (`$0200-$03FF`): `$1000-$1FFF` is
  char ROM *to the VIC* (sprite fetches included), and the rest of bank 0 is the
  matrix, the kernel core and the framebuffer. `memory-map.md`'s *NOT free* table
  lists what else reads as free but is not.
- The loader band `$4310-$529D` grows with the loader: never sit kernel data
  directly after it - the band that follows it is `warmSpriteReset`, `dlProbeFit`
  and `sprInstall`, each pinned by an address assert.
