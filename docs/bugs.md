# GordonOS — Known Bugs & Code Issues

> The bugs that are still open, each with its root cause and the fix it needs. Fixed
> bugs — the mechanism, the fix and the rule each one left — are in
> [bugs-archive.md](bugs-archive.md).
>
> Bug numbers run across both files; the next one is **#255**. A new bug goes at the
> top of **Open bugs**; once it is fixed, its entry moves to the top of the archive's
> **Fixed bugs** with the fix and how it was tested.

---

## Legend

| Icon | Meaning |
|---|---|
| 🔴 | Confirmed bug — produces incorrect behaviour (Critical/High) |
| 🟡 | Potential bug — triggers under specific conditions (Medium) |
| 🟢 | Low severity or won't fix |
| ⚫ | Code quality — duplicate, dead code, or concision opportunity |

---

# OPEN BUGS

## Bug #59 — `kill` after `run basic` loses the shell; exiting basic lands on an empty screen 🟡 OPEN

**Status:** 🟡 Reported (2026-08-26), not root-caused — and as of 2026-11-15 the repro below **cannot be run**: `basic` and the shell no longer co-exist, so there is no shell prompt from which to type `kill 2`. The reachable variants of the same class (a display-owning task exits) were verified working. See *Repro status*.

**Location:** eviction/restore + focus transfer (`src/kernel/dynload.inc` `dlEvict`/`dlRestore`, `src/kernel/syscall.inc` `transferFocusAway`), `kill.com`

**Repro (user-verified):**
1. Boot → shell = id 1.
2. `run basic 4` (does **not** evict the shell — pool has room).
3. Switch back to the shell (`ps` shows basic = id 2, `pool` correct).
4. `kill 2` → the view switches **to basic** (the user suspects kill.com's load evicts the shell).
5. `exit` inside basic → **empty screen**; the shell is never restored.

**Observed facts to reconcile:** basic is still ALIVE and interactive after `kill 2` (so the kill did not reap it), yet the display left the shell — and once basic exits, `transferFocusAway` finds no alive task with a surface and blanks the display (its `cmp #TA_ALIVE` skips swapped victims). The shell therefore ended up either dead or TA_SWAPPED without a later restore. With 104 pool pages and basic ≈57+fswrite 6+fp 11+RAM 4, shell ≈21, `kill.com` (3) should fit without eviction — so the victim selection / kill cascade path needs a live trace (breadcrumbs or monitor) to explain which path killed/evicted the shell. `dlRestore`'s `dlrNone` focus hand-back (X=$FF) only acts when `kbFocus == $FF`, which is satisfied by the blank, so a restore failure would have to be in the reload itself (e.g. file re-find) or the shell being DEAD rather than SWAPPED.

**Workaround:** don't `kill` basic while the pool is tight; `exit` basic instead (its `sysExit` frees pages and `dynFree`→`dlRestore` brings evicted tasks back).

### Repro status (2026-11-15) — steps 2-3 are unreachable, the class is not

The repro assumed basic and the shell can be resident together. They cannot: `shell` is **32** pool pages and `basic` is **109** of 109 (`tools/check-pool-budget.ps1`), so `run basic` **swaps the shell out** — measured: after `run basic`, `taskState[1]` is `04` (`TA_SWAPPED`), BASIC is `TA_ALIVE` in its own slot with `screenOwner = $FF`, and `kbFocus` is BASIC. With the shell swapped there is no prompt to type `ps` or `kill 2` at, so the sequence cannot start.

What can still be reached is the shape underneath it — a task that owns the display exits — and both sub-cases were verified on 2026-11-15:

* **with the shell swapped out** (`run basic`, then `exit` inside BASIC, three cycles): shell `04 → 01`, `kbFocus → 01`, `$D011` back to text, the shell's screen contents intact, and `pool` afterwards `22 used / 87 free` — no leak. The slot BASIC vacated is the recycled slot the spawn path clears, so this also exercises `clearSlotShadows`/`clearKArgShadow`.
* **with the shell still resident** (`run edit boot.bat`, then STOP+`q`): the editor's `edGiveDisplay` → `kFreeScreen` order hands the display back, `kbFocus` returns to the shell, `$D011` to text, the shell's history intact, `pool` `32 used / 77 free` (filesys loaded by the command, nothing leaked).

Also checked while here, because it would be the other way to strand the focus: **eviction never writes `kbFocus`** (its only writers are `init`, `switchView` and `transferFocusAway`), but it cannot steal the focus either — the spawner is protected from self-eviction (`dlNoSelfEvict`) and the victim is a third task, so the focus holder is always either the caller or the newly spawned task.

So: the reported sequence is closed by pool sizing rather than by a fix, and **nothing here confirms or refutes the original mechanism**. If `basic` ever gets a smaller footprint, or the pool grows, re-run steps 2-5 before assuming this is still absent.

---

## Bug #37: Intermittent Visual Artifacts from REU Context Switching 🟡

**Severity:** Medium (cosmetic — does not affect correctness)  
**Status:** Partly fixed 2026-09-23 — the switch blanks the display; one colour mechanism remains unverified  
**Location:** REU DMA in `scheduler.inc` (context switch), `screen-io.inc` (scroll), color RAM save/restore

**Symptoms:**
- Cursor occasionally displays a stale character when not blinking (ghost character under cursor)
- Characters or the cursor occasionally turn blue
- Color RAM separation between text screens is sometimes buggy — most noticeable when one task's screen scrolls, causing another task's colors to bleed
- 'Snow' appearing on the screen, and increasing as the number of tasks using different screens increasese

Some of these are rare, intermittent, and do not necessarily affect correct text display or program execution.

### What was checked (2026-09-23), and what it rules out

**Cause 3 — "IRQ mid-scroll + context switch REU DMA could interleave" — is disproven.** Every REU
transfer in the kernel excludes interrupts around setup + trigger + poll, so no two can overlap:

| Site | Protection |
|---|---|
| `kReuToC64`/`FromC64`/`FillC64`/`FillReu` (`reu.inc`) | `php`/`sei`…`plp` — "IRQs remain disabled for the entire operation" |
| `syscall` dispatcher (`syscall.inc:44`) | `sei` at entry, `cli` out — so **every** switch (tick *and* `sysYield`/`sysSleep`) runs with I=1 |
| `doGfxSwitch` (`gfx.inc`) | `php`/`sei` — so the 20 KB surface transfer cannot be interrupted |
| `rsDelErase`, `readRow`, `csrSyncTail`, `printGlyphAt` | own `sei`; two of them say so in the comment ("...**or the IRQ's REU traffic**") |
| `pcShadowChar` callers | `screen-io.inc` marks both "(SEI held)"; `scrollScreenFocused` holds it |
| `reuDirPageDma` | "Caller must SEI (all FS kernel calls wrap in SEI/CLI)" |
| `scheduler.inc` (7 DMAs per switch) | dispatcher SEI, and the timer path is already I=1 |

Because the IRQ handler *does* use the REU (the per-switch kArg shadow / ZP shadow / cursor DMAs),
the SEI across a whole transfer is not gratuitous — it **is** the mutual exclusion. This is exactly
caveat 2 of the 1750 guide's production-library list ("whether IRQ handlers can use the REU"), and it
is why the guide's own advice ("normally allow interrupts while a long DMA transfer is in progress")
cannot be followed without making the handler's DMAs deferrable. The cost is measurable: a screen
switch runs ~20 KB with I=1 (~21 ms, two timer ticks) and a scroll bounce ~15,360 bytes (~16 ms, one
tick), during which keyboard scanning, sleep ticks and `rasterCommit` all stall (the sprite commit is
*skipped* by its deadline guard, not torn — benign).

The survivor of the whole review is a single unprotected transfer: `getTaskName`'s thread-name DMA —
see bug #133.

### Remaining symptoms, per symptom

- **Ghost character under the cursor** — *proven*, and fixed: it is bug #83 (a live block cursor baked
  into the outgoing surface by `surfSave`), whose kernel path is now closed.
- **"Snow" / a half-restored screen on a switch** — fixed by blanking. `doGfxSwitch` now clears `DEN`
  (`$D011` bit 4) before the hand-over and restores it with the incoming surface's mode bits, so the
  20 KB transfer happens with the display off. Cost: 8 B of chain code (kernel free total 184 -> 176 B)
  and one black frame where the torn screen used to be.
- **Characters or the cursor turn blue / colour RAM bleeds between surfaces** — *partly* addressed by
  the same change, and still not *proven*. The blanking removes the VIC's `c`-accesses for the duration
  of the transfer (a `c`-access is what reads colour RAM: "video matrix and Color RAM", VIC-II article
  section 3.6.2), so if the symptom is the VIC's colour-RAM fetches winning against the REU's writes,
  blanking removes the conflict. The other candidate — the mode and colour registers being programmed
  **after** the pixels, matrix and colour RAM are loaded — is also removed by the new order (blank,
  transfer, program, unblank). What is *not* closed: neither the VIC-II article nor the local 1750
  guide states what happens when the REU, a third bus master, writes colour RAM while the VIC fetches
  it. If the symptom survives, the decisive test is a task-side one: DMA a known pattern into `$D800`
  during the visible area, read it back (and watch the screen) at several start rasters.

---

## Bug #18: Slot 0 Reserved — Not Recyclable 🟡 

**Severity:** Low  
**Status:** Open (intentionally not fixed)  
**Location:** `src/kernel/syscall.inc` — `findFreeSlot`; `src/kernel.asm` — `kbSwitchToScreen`

**Current state:** `findFreeSlot` starts at `ldx #1` and `kbSwitchToScreen` starts at `ldy #1`. Both intentionally skip slot 0. With `MAX_TASKS=24`, only 23 slots (1–23) are usable for spawning. Slot 0's screen is also invisible to F-key switching.

### Root Cause

```asm
findFreeSlot:
    ldx #1              ; slot 0 = boot, never recycled
```

Boot spawns shell then exits, leaving slot 0 DEAD forever. Recycling slot 0 would require making its screen accessible via F-keys in `kbSwitchToScreen` (currently starts at `ldy #1`). The simpler choice is to document the 7-slot effective limit.

### Fix

Either (a) change both `ldx #1`→`ldx #0` and `ldy #1`→`ldy #0`, or (b) document the `MAX_TASKS-1` effective spawn limit.

---

# SUMMARY

| ID | Severity | Status | Title |
|---|---|---|---|
| #59 | 🟡 Medium | 🟡 Open, not root-caused | `kill` after `run basic` loses the shell; exiting `basic` lands on an empty screen |
| #37 | 🟡 Medium | 🟡 Partly fixed | Intermittent visual artifacts when the display switches between tasks |
| #18 | 🟢 Low | Open by design | Slot 0 is never recycled for a spawn, so `MAX_TASKS - 1` slots can run tasks |
