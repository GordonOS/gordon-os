# GordonOS — Kernel Code Fragmentation Survey

> Snapshot of where every resident kernel module currently lives.
> Verified against the KickAssembler `Memory Map` block printed by
> `tools/build-kernel.ps1`; `tools/verify-map.ps1` recomputes these runs and pins
> the totals. What those free bytes mean in practice — and every other limit the
> system has — is [limitations.md](limitations.md).

---

## Kernel layout, by address (low → high)

The kernel's code and data are emitted as 73 contiguous blocks, spread
from `$0801` to `$FFF8`. Most files assemble contiguously; the table below
splits a block further where it is useful (the per-file split comes from
`build/gordon-os.dbg`, which maps every address to its source file).
`scroll-region.inc`/`scroll-slot.inc` are adjacent by design, and the
`main.asm`/`kernel.asm` data blocks are placed intentionally.

> This document is about **kernel code/data** placement. The *task pool* is a
> different kind of fragmentation (a load needs N **adjacent** free pages) and is
> documented as an accepted limitation in
> [programmers-guide.md](programmers-guide.md) § Pool fragmentation.

| Address | Size | File | What's there |
|---|---|---|---|
| `$0801-$080C` | 12B | `main.asm` | BASIC stub |
| `$080D-$080F` | 3B | — | free — the tail of the BASIC loader block |
| `$0810-$0A5D` | 590B | `init.inc` | boot, vectors, `initTCB` |
| `$0A5E-$0A75` | 24B | `cursor-find.inc` | `dlFindMaster`, the loader's file find (its `fs-offset.inc` macro expansions live inside it) |
| `$0A76-$0A97` | 34B | `main.asm` | `stdio.lib`'s eight call entries (`kCrtPrintf`, `kCrtPuts`, `kCrtMalloc`, `kCrtFree`, `kCrtToScreen`, `kCrtToAscii`, `kCrtSys`, `kCrtScrCommon`, `jsr libLazy`) + its name |
| `$0A98-$0A9F` | 8B | — | free — the tail of `init`, below the fine-scroll tables |
| `$0AA0-$0AC7` | 40B | `frame-state.inc` | `taskFineD011`/`taskFineD016` (published, pinned) |
| `$0AC8-$0ACF` | 8B | `main.asm` | `dynTaskLibMaskTop` (bits 16-23 per dyn slot) |
| `$0AD0-$0AE4` | 21B | `init.inc` | `osName`/`osVersion` (published) |
| `$0AE5-$0DAB` | 711B | `scheduler.inc` | `switchTask`, `findNextAlive`, the DMA helpers |
| `$0DAC-$0E22` | 119B | `irq.inc` | the interrupt dispatch (CIA #1 Timer A) |
| `$0E23-$0EAA` | 136B | `syscall.inc` | the syscall dispatcher + `syscallTbl` |
| `$0EAB-$0F19` | 111B | `frame-timer.inc` | `frmTimerInit` + the per-standard split tables |
| `$0F1A-$0F6C` | 83B | `reu-run.inc` | `reuRun`'s piecewise trigger |
| `$0F72-$0F89` | 24B | — | free — core part 1's growth room |
| `$0F8A-$0FBF` | 54B | `slot-shadow.inc` | `fineResetEv`/`fineReset` + `clearKArgShadow` |
| `$0FC0-$0FC9` | 10B | `main.asm` | `libNameMouse` |
| `$0FCA` | 1B | `main.asm` | `gfxColorPending` |
| `$0FCB` | 1B | — | free |
| `$0FCC-$13CC` | 1025B | `syscall.inc` | core part 2 — `spawnCore`'s remainder + the rest of the syscall layer, ending at `kernelCoreEnd` |
| `$13CD-$13D3` | 7B | — | free — the kernel core's growth headroom (`kernelCoreEnd` is `$13CD`). ⚠️ Never park a routine at the bottom of it: it is the core band's only spare space, and a change larger than it needs a relocation |
| `$13D4-$14D3` | 256B | `main.asm` | `reuDirBuf` |
| `$14D4-$1736` | 611B | `reu-fs.inc` | FS code + `clearSlotWorkspace`; the `fs-offset.inc` macros it expands are inside the run |
| `$1737-$1757` | 33B | `font-glyph.inc` | `fontGlyph` |
| `$1758-$1795` | 62B | — | free — the largest run, below `spawnCore` (`$1796`) |
| `$1796-$181C` | 135B | `syscall.inc` | `spawnCore`'s relocated front half + the 3B `jmp` seam into the remainder at `$0FCC` |
| `$181D-$1836` | 26B | `warm-boot-reset.inc` | `warmBootReset` |
| `$1837-$1838` | 2B | — | free |
| `$1839-$1843` | 11B | `main.asm` | `libNameSprite` |
| `$1844-$186A` | 39B | `kernel.asm` | `printGlyphAt` |
| `$186B-$186E` | 4B | — | free |
| `$186F-$18B6` | 72B | `main.asm` | `libStartPage`/`libPages`/`libRefCount` — three 24-byte arrays for the 24 library ids |
| `$18B7-$190A` | 84B | `main.asm` | `libJumpLo` (`LIB_CALLS` = 84) |
| `$190B-$195E` | 84B | `main.asm` | `libJumpHi` |
| `$195F-$1976` | 24B | `main.asm` | `dlPickRollByte` (18B) + `libNameReserved` (`"r.lib"`, 6B for ids 16-23) |
| `$1977-$1A12` | 156B | `main.asm` | static data — gfx LUTs + font record + `taskShadow` (addresses unchanged) |
| `$1A13-$1A1A` | 8B | `main.asm` | `dynTaskLibMaskHi` (bits 8-15 per dyn slot) |
| `$1A1B-$1BC2` | 424B | `libstubs.inc` | the one lazy cold stub `libLazy` + `libPickCold` + cold save/restore + failure path |
| `$1BC3-$1C57` | 149B | `nmi.inc` | `nmiHandler` + `frameService` (the frame timer, RUN/STOP+RESTORE) |
| `$1C58-$1C62` | 11B | `main.asm` | `libNameScreen` |
| `$1C63-$1C6D` | 11B | `main.asm` | `kJoyCall` + `libNameJoy` |
| `$1C6E-$1CBE` | 81B | `syscall.inc` | `sysExit` + `seClean` |
| `$1CBF` | 1B | — | free |
| `$1CC0-$1D13` | 84B | `sprite.inc` | `sprFrameDma` |
| `$1D14-$1D15` | 2B | — | free |
| `$1D16-$1D3F` | 42B | `lib-hold.inc` | `kLibHold` — fills the pocket exactly |
| `$1D40-$1FFF` | 704B | — | data heap |
| `$4000-$401F` | 32B | `main.asm` | the switch block, the crash record and the SID published block |
| `$4020-$404E` | 47B | `main.asm` | `savedSP`, `taskKeyWait`, the second stream's clocks/flags |
| `$404F` | 1B | `main.asm` | `reuDirPage` — the directory page `reuDirBuf` holds (published) |
| `$4050-$429B` | 588B | `main.asm` | `taskState` and the per-task arrays |
| `$429C-$42B6` | 27B | `main.asm` | sprmult.lib's five call entries + its name |
| `$42B7-$42DB` | 37B | `main.asm` | `curSyncTail`/`curSyncSet` — keep the displayed surface's cursor record in step |
| `$42DC-$42FF` | 36B | `main.asm` | `dlSeRange` — the self-evict trial's bitmap range (clear or set again) |
| `$4300-$4303` | 4B | — | free |
| `$4304-$430F` | 12B | `main.asm` | `freeList` |
| `$4310-$529B` | 3980B | `dynload.inc` | the loader + library lifecycle (the `fs-offset.inc` macros it expands are inside the run) |
| `$529C-$529D` | 2B | — | free — the loader band's growth run |
| `$529E-$52BF` | 34B | `sprite.inc` | `warmSpriteReset` |
| `$52C0` | 1B | — | free |
| `$52C1-$52CB` | 11B | `sprite.inc` | `kbScreenGate` |
| `$52CC` | 1B | — | free |
| `$52CD-$52DB` | 15B | `kernel.asm` | `dlProbeFit` |
| `$52DC-$52EE` | 19B | `kernel.asm` + `cursor-helpers.inc` | `dlInstallCursor` (18B) + 1B |
| `$52EF-$52FF` | 17B | — | free — the loader's headroom below the pool |
| `$5300-$C5FF` | 115 pages | — | task pool (115 × 256B) |
| `$C600-$C7FF` | 512B | `main.asm` | `scratchBuf` |
| `$C800-$C950` | 337B | `reu.inc` | DMA routines |
| `$C951-$CA1A` | 202B | `math.inc` | `byteToDec`, `mul16`/`div16`, `random` |
| `$CA1B-$CA2B` | 17B | `warm-boot-reset.inc` | `warmClearBufRecs` |
| `$CA2C-$CA2E` | 3B | — | free |
| `$CA2F-$CA61` | 51B | `sprite.inc` | `kSpriteCollide` + `clearSlotSprite` |
| `$CA62-$CA6A` | 9B | `kernel.asm` | `gfxSurfPrep` head (relocated; tail at `$FFE9`) |
| `$CA6B-$CA8A` | 32B | `kernel.asm` | `printGlyphAt`'s tail |
| `$CA8B` | 1B | — | free |
| `$CA8C-$CA98` | 13B | `kernel.asm` | `dlEvMaybeSelf` |
| `$CA99-$CBDE` | 326B | `main.asm` | dyn task tables + malloc table + per-task colour buffers |
| `$CBDF-$CC74` | 150B | `boot.inc` | boot task |
| `$CC75-$CCBA` | 70B | `readstr-resume.inc` | `scanOrYield` + `zeroSwitchShadow` |
| `$CCBB-$CCF9` | 63B | `frame-scroll.inc` | `frameScroll` + `splitGate` |
| `$CCFA-$CD0B` | 18B | `main.asm` | `overlay.lib`'s two call entries (`kOvInit`/`kOvChange`) + its name, below the pinned lib descriptors |
| `$CD0C-$CD6B` | 96B | `main.asm` | lib descriptors — four 24-byte arrays (ids 0-15 shipped, 16-23 reserved) |
| `$CD6C` | 1B | — | free |
| `$CD6D-$CD96` | 42B | `main.asm` | scroll-region data |
| `$CD97-$CD9E` | 8B | `main.asm` | `dynTaskLibMaskLo` (bits 0-7 per dyn slot) |
| `$CD9F-$CDCE` | 48B | `sprite.inc` | `sprBlkAddr` + `sprRestoreFrames` |
| `$CDCF-$CDDD` | 15B | `sprite.inc` | `kbApplyScreenReq` + `kbScreenReq` |
| `$CDDE-$CDEC` | 15B | `sprite.inc` | the five public sprite entry stubs |
| `$CDED-$CDF4` | 8B | `sprite.inc` | `sprPtrBytes` |
| `$CDF5-$CDFD` | 9B | `kernel.asm` | `blitGlyphFb` |
| `$CDFE-$CDFF` | 2B | — | free |
| `$CE00-$CF7B` | 380B | `char-shadow.inc` | char-shadow code |
| `$CF7C-$CF9B` | 32B | `slot-shadow.inc` | `clearSlotShadows` |
| `$CF9C-$CFA2` | 7B | — | free |
| `$CFA3` | 1B | `slot-shadow.inc` | `sidFlag` (the tune flag a task reads) |
| `$CFA4-$CFFD` | 90B | `sprite.inc` | the per-task sprite state + the kernel-only sprite bytes |
| `$CFFE` | 1B | — | free |
| `$CFFF` | 1B | `sprite.inc` | `frameCount` (published) |
| `$E000-$E0C2` | 195B | `kernel.asm` | jump table group 1 (65 entries) |
| `$E0C3-$E0F2` | 48B | `kernel.asm` | jump table group 2 (16 gfx/scroll entries) |
| `$E0F3-$E0F5` | 3B | `kernel.asm` | `kPrintGlyphAt` |
| `$E0F6-$E0F8` | 3B | `kernel.asm` | `kMouseCall` |
| `$E0F9-$E104` | 12B | `kernel.asm` | the in-place I/O entries |
| `$E105-$E106` | 2B | — | free |
| `$E107-$E118` | 18B | `kernel.asm` | `kStrcmp`/`kFillMatrix`/`kSetGfxMode`/`kFillColorRam`/`kFpCall`/`kReuDmaRange` |
| `$E119` | 1B | — | free |
| `$E11A-$E247` | 302B | `kernel-vars.inc` | cursor/semaphore/keyboard vars, plus the band spare holding `taskLo`/`taskHi` (`$E1C8-$E1EF`, 40B) and `bandSpareE1F0` (`$E1F0-$E1FE`, 15B) |
| `$E248-$E4CF` | 648B | `screen-io.inc` | screen + cursor + blit |
| `$E4D0-$E7F0` | 801B | `keyboard.inc` | keyboard scan + ring buffer |
| `$E7F1-$EA4B` | 603B | `scroll-region.inc` | `setScrollRegion`/`scrollScreen`/`blitCharAt` + `paRoute` (the last 31B) |
| `$EA4C-$EC16` | 459B | `scroll-slot.inc` | `scrollScreenSlot` + `scrollRows` + the direction data |
| `$EC17-$EC74` | 94B | `spr-install.inc` | `sprInstall` + the state mover |
| `$EC75-$ECCE` | 90B | `pool-top.inc` | library placement + the caller's evictable pages (`dlSeCaller`) |
| `$ECCF-$ECDA` | 12B | `main.asm` | `dynNameBuf` — persistent task-name scratch for the loader, in the free run under `gfx.inc`'s `$ECDC` anchor |
| `$ECDB` | 1B | — | free |
| `$ECDC-$EDCA` | 239B | `gfx.inc` | bitmap mode switch + surface alloc (⚠️ `.pc`-anchored at `$ECDC`: its data addresses are ABI) |
| `$EDCB-$EDDE` | 20B | `abi-check.inc` | `dphAbiCheck` |
| `$EDDF-$EDE0` | 2B | — | free |
| `$EDE1-$EFF3` | 531B | `gfx.inc` | `doGfxSwitch` + `printCharAt` |
| `$EFF4-$EFF7` | 4B | — | free |
| `$EFF8-$F123` | 300B | `text-blit.inc` | `blitChar` + the framebuffer/slot blitters |
| `$F124-$F3D9` | 694B | `screen-mgmt.inc` | surface alloc/free + `switchView` + `setGfxMode` |
| `$F3DA-$F413` | 58B | `semaphore.inc` | `semWait` + `semSignal` |
| `$F414-$F443` | 48B | `screen-lock.inc` | `lockScreen` + `unlockScreen` |
| `$F444-$F47B` | 56B | `task-util.inc` | `getTaskName` |
| `$F47C-$F4C9` | 78B | `kernel.asm` | `reuCmpName` |
| `$F4CA-$F7A9` | 736B | `malloc.inc` | `kMalloc`/`kFree` |
| `$F7AA-$F8F8` | 335B | `poolevict.inc` | `dlPreEvict`..`dlFreePages` |
| `$F8F9-$FA6C` | 372B | `lib.inc` | library loader + name strings |
| `$FA6C-$FAB2` | 71B | `reu-go.inc` | `reuGo` |
| `$FAB3-$FB1B` | 105B | `sprite-commit.inc` | `spriteCommit` (the per-frame sprite commit from the NMI) |
| `$FB1C-$FB89` | 110B | `font-help.inc` | `bootFontResolve` + `fontDmaTo` (the `fs-offset.inc` macros it expands are inside the run) |
| `$FB8A-$FC3B` | 178B | `frame-split.inc` | `timerNmi`, `hookRun`, `splitArm` |
| `$FC39-$FC3E` | 6B | — | free — the code chain's growth room, below the `$FC3F` anchor |
| `$FC3F-$FF7D` | 831B | `kernel.asm` (gfx.lib data) | **one contiguous block**: flood-fill span-seed stacks + `kEll*` ellipse scratch + `kCircle*` circle scratch. ⚠️ **`.pc`-anchored at `$FC3F`**: gfx.lib hardcodes these addresses, so the code ahead of it grows into the gap above the anchor instead of moving them |
| `$FF7E-$FFA4` | 39B | `main.asm` | `sid.lib` + `ipc.lib` call entries and the `sid`/`ipc`/`fsread` name strings |
| `$FFA5-$FFD5` | 49B | `frame-state.inc` | the per-task hook tables, `hookRun`'s vector and the split bytes (published, pinned) |
| `$FFD6-$FFE5` | 16B | — | free — between the frame state and `kLibHold` |
| `$FFE6-$FFE8` | 3B | `main.asm` | the `kLibHold` entry stub |
| `$FFE9-$FFF5` | 13B | `kernel.asm` | `gfxSurfPrep`'s tail (reached by `jmp` from `$CA62`) |
| `$FFF6-$FFF8` | 3B | `kernel.asm` | the `kScrollRegionDown` entry stub |
| `$FFF9` | 1B | — | free |
| `$FFFA-$FFFF` | 6B | — | hardware vectors |

---

## Free runs (generated)

<!-- BEGIN GENERATED:kernel.free_runs_table -->
| Size | Range |
|---:|---|
| 8 B | `$0A98-$0A9F` |
| 7 B | `$178F-$1795` |
| 7 B | `$CF9C-$CFA2` |
| 6 B | `$52FA-$52FF` |
| 6 B | `$FC39-$FC3E` |
| 4 B | `$0F86-$0F89` |
| 4 B | `$13D0-$13D3` |
| 4 B | `$186B-$186E` |
| 4 B | `$4300-$4303` |
| 4 B | `$EFF4-$EFF7` |
| 3 B | `$080D-$080F` |
| 3 B | `$CA2C-$CA2E` |
| 2 B | `$1837-$1838` |
| 2 B | `$1D14-$1D15` |
| 2 B | `$529C-$529D` |
| 2 B | `$CDFE-$CDFF` |
| 2 B | `$E105-$E106` |
| 2 B | `$EDDF-$EDE0` |
| 1 B | `$0FCB-$0FCB` |
| 1 B | `$1CBF-$1CBF` |
| 1 B | `$52C0-$52C0` |
| 1 B | `$52CC-$52CC` |
| 1 B | `$CA8B-$CA8B` |
| 1 B | `$CD6C-$CD6C` |
| 1 B | `$CFFE-$CFFE` |
| 1 B | `$E119-$E119` |
| 1 B | `$ECDB-$ECDB` |
| 1 B | `$FFE5-$FFE5` |
| 1 B | `$FFF9-$FFF9` |
<!-- END GENERATED:kernel.free_runs_table -->

Total: <!-- BEGIN GENERATED:kernel.free_total_phrase -->**83B free in total** across **29 pockets**<!-- END GENERATED:kernel.free_total_phrase --> (`$1844` and `$CA6B` hold `printGlyphAt`), excluding the 512B of fixed sprite slots. Nothing may occupy the core's growth headroom at `$13CD-$13D3`. `kLibHold` (42B) fills the 42B data-heap pocket at `$1D16` exactly, which is why it was written to size.

---

## Fragmented files

| File | Fragments |
|---|---|
| `dynload.inc` | ✅ **1** — `$4310-$529B` (the band continues with `dlProbeFit`, `dlInstallCursor` and `scAfterPush`; 6B free at `$52FA-$52FF` before the pool at `$5300`) |
| `malloc.inc` | ✅ **1** — `$F4CA-$F7A9` |
| `polevict.inc` | ✅ **1** — `$F7AA-$F8F8` |
| `scroll-region.inc` | ✅ **1** — `$E7F1-$EA4B` (603B), with `paRoute` as its last 31B; `scrollScreenSlot`/`scrollRows`/`scrollRegionDown` are `scroll-slot.inc`, right after it at `$EA4C-$EC16` |
| `kernel.asm` | jump table `$E000-$E118` (no spare entry left — `kMouseCall` took the last one); `printGlyphAt` `$1844-$186A` + `$CA6B-$CA8A`; `reuCmpName` `$F47C-$F4C9`; `blitGlyphFb` `$CDF5`; `dlEvMaybeSelf` `$CA8C`; the gfx.lib working RAM at `$FC3F-$FF7D` (one block) |
| gfx.lib working RAM | **1** — flood-fill + ellipse + circle all at `$FC3F-$FF7D` |
| `main.asm` | BASIC stub `$0801`; `dynTaskLibMaskTop` `$0AC8`; `reuDirBuf` `$13D4`; library tables `$186F-$195E`, `dlPickRollByte`/`libNameReserved` `$195F-$1976`, static data `$1977-$1A12`, `dynTaskLibMaskHi` `$1A13`; kernel data `$4000-$4303` + `freeList` `$4304-$430F`; sprmult.lib's five call entries + name `$429C-$42B6`; `scratchBuf` `$C600`; dyn tables `$CA99`; `dynNameBuf` `$ECCF-$ECDA`; lib descriptors `$CD0C-$CD6B`; `dynTaskLibMaskLo` `$CD97-$CD9E`; scroll-region data `$CD6D`; sid.lib + ipc.lib entries + names `$FF7E-$FFA4`; `kLibHold` stub `$FFE6-$FFE8` (routine `$1D16-$1D3F`) |
| `lib-hold.inc` | ✅ **1** — `kLibHold` `$1D16-$1D3F` (the 42B pocket below the data heap, filled exactly) |
| `warm-boot-reset.inc` | **2 fragments** — `warmBootReset` `$181D-$1836` (the warm-reboot entry point: every library released, every task's sprite state forgotten, reached by re-pointing the scheduler's `jmp start`) + `warmClearBufRecs` `$CA1B-$CA2B` |
| `sprite.inc` | **5 fragments** — `sprBlkAddr` + `sprRestoreFrames` + the 5 stubs + `sprPtrBytes` `$CD9F-$CDF4`, `warmSpriteReset` `$529E-$52BF`, `sprFrameDma` `$1CC0-$1D13`, `kSpriteCollide` + `clearSlotSprite` `$CA2F-$CA61`, tables/state `$CFA4-$CFFF`; `sprInstall` (`spr-install.inc`, `$EC17`) and `spriteCommit` (`sprite-commit.inc`, `$FAB3`) sit in kernel.asm's two code chains |
| `irq.inc` | ✅ **1** — `$0DAC-$0E22`, the interrupt dispatch, one source (CIA #1 Timer A, the scheduler tick) |

---

## Constraints on any move

- Jump table (`$E000-$E118`) is at fixed addresses — moving it breaks every `jsr`/`jmp` in tasks and libs; treat as pinned.
- The `main.asm` data blocks are pinned by hardcoded aliases in
  `src/tasks/kernel-data.inc`, `src/libs/gfx.asm`, `src/tasks/dynamic/shell.asm`,
  `src/tasks/dynamic/basic.asm` — a move must update those aliases **and**
  the `.assert` guards in `main.asm` in the same change.
- `poolevict.inc` is one 335-byte block (`$F7AA-$F8F8`). The four exact-address
  asserts in `main.asm` (`kEllCxLo`, `kEllTemp`, `ffStkXLo`, `ffSeedBit`) pin the
  gfx.lib scratch band at `$FC3F-$FF7D`, not this routine; moving the scratch
  breaks `gfx.lib`.
- `.inc` files must stay listed in `project-config.json` `sources`.
- Current free pockets and totals are generated from `tools/verify-map.ps1` in
  *Free runs (generated)* above and also listed in [memory-map.md](memory-map.md).
  ⚠️ Sprite data can only live in pages 2 and 3 (`$0200-$03FF`): `$1000-$1FFF` is
  char ROM *to the VIC* (sprite fetches included), and the rest of bank 0 is the
  matrix, the kernel core and the framebuffer. `memory-map.md`'s *NOT free* table
  lists what else reads as free but is not.
- The loader band `$4310-$527E` grows with the loader: never sit kernel data
  directly after it - the band that follows it is `warmSpriteReset`, `kbScreenGate`
  and `dlProbeFit`, each pinned by an address assert.
