# GordonOS — Future Improvements

> Work that is **not built yet.** Anything already implemented is documented
> where it lives: [`kernel.md`](kernel.md) for the kernel API,
> [`programmers-guide.md`](programmers-guide.md) for task authoring,
> [`writing-relocatable-tasks.md`](writing-relocatable-tasks.md) §15 for the
> per-task REU workspace, and
> [`dynamic-libraries.md`](dynamic-libraries.md) for libraries.
>
> What the system cannot do today — including the limits that are staying, not
> just the work in progress — is [limitations.md](limitations.md).
>
> Section numbers are document order, not priority — see
> [Recommended order](#recommended-order). Candidates that are in neither the roadmap
> nor the closed plan's tail are in
> [Optimisation candidates](#optimisation-candidates-proposed-not-in-either-list-above).
>
> [Remaining work from the Performance and Space
> plan](#remaining-work-from-the-performance-and-space-plan) is the tail of that plan,
> which closed on 2026-12-12 with every other item landed and now lives outside the repo
> (`Documents/GordonOSPlans/performance-and-space.md`). It keeps the plan's rule: one item
> at a time, and an item is ticked only once it has been tested on the machine.

## Goals and constraints for every item

New work adds capability at the task, library-call or content level first.

- No loss of existing features, commands, libraries, demos, Prolog/BASIC behaviour
  or REU filesystem behaviour.
- No `TASK_ABI` bump, no binary/REU filesystem format change and no C API change
  unless an item explicitly says it is an ABI project and gets a separate budget
  re-baseline.
- No resident kernel growth by default: keep the current 83 B / 29-pocket
  free-space baseline and its largest 8 B run intact. Any unavoidable kernel
  change must be measured, reviewed and re-baselined.
- Keep library and task budgets inside `tools/check-budgets.py`; do not grow
  `stdio.lib` casually (6 B of page headroom). Use the 11 free library call
  indices or dispatcher entries before adding call rows. Of `MAX_LIBS = 24`,
  ids 0-15 are shipped and ids 16-23 are reserved for new libraries; the call
  indices, not the library ids, are the constraint.
- Every change keeps `tools/verify-all.ps1`, the source/doc gates, C tests,
  non-Prolog `py65` tests, generated documentation, budgets, REU checks and
  cycle ceilings green. Add focused tests for each new capability.
- Code comments stay pure ASCII and describe the present rule, not its history.
- Hardware-specific changes are documented against
  [hardware-smoke.md](hardware-smoke.md); a C64 Ultimate is optional for
  development and the checklist result is recorded when hardware is available.

## The room a change has

Every item below is bounded by the same numbers, and they are what separates
"possible" from "a project". All of them are read out of the built tree by the
gate scripts (`tools/verify-map.ps1`, `tools/check-pool-budget.ps1` and the task
build) rather than recalled; [kernel-fragmentation.md](kernel-fragmentation.md)
holds the pocket-by-pocket survey these figures come from.

| Budget | Today | What it means |
|---|---|---|
| Kernel free runs | **<!-- BEGIN GENERATED:kernel.free_space_summary -->83 B across 29 pockets<!-- END GENERATED:kernel.free_space_summary -->** ([kernel-fragmentation.md](kernel-fragmentation.md)), plus 29 B of band spares usable in place (the `$E11A` band pockets named in [memory-map.md](memory-map.md) and [kernel-vars.inc](../src/kernel/kernel-vars.inc)) | the largest are <!-- BEGIN GENERATED:kernel.top_pockets_sentence -->**8 B** at `$0A98-$0A9F`, **7 B** at `$178F-$1795`, **7 B** at `$CF9C-$CFA2`, **6 B** at `$52FA-$52FF` and **6 B** at `$FC39-$FC3E`<!-- END GENERATED:kernel.top_pockets_sentence --> — there is no long run |
| Kernel core part 1 growth | **<!-- BEGIN GENERATED:kernel.top2_size -->7<!-- END GENERATED:kernel.top2_size --> B** at `<!-- BEGIN GENERATED:kernel.top2_range -->$CF9C-$CFA2<!-- END GENERATED:kernel.top2_range -->` | it was 224 B before S3 and S2; a core change of any size now needs a relocation, or a `jmp` into a free run elsewhere |
| Core headroom | **4 B** after `$13D0` | treat as zero: a core change larger than it needs a relocation |
| Syscall table | 14 slots, **8 and 9 inert** | a new call costs 2 B of table plus ~80 B of handler (`sysExit` is the scale) |
| `LIB_CALLS` | **<!-- BEGIN GENERATED:lib.calls_used -->73<!-- END GENERATED:lib.calls_used --> of <!-- BEGIN GENERATED:lib.calls_capacity -->84<!-- END GENERATED:lib.calls_capacity --> used** | a new call is one entry plus one byte in each table — indices <!-- BEGIN GENERATED:lib.calls_free_range -->73-83<!-- END GENERATED:lib.calls_free_range --> are free, so nothing has to be relocated first |
| Libraries | **16 shipped of 24** (`MAX_LIBS`) | ids 16-23 are reserved and free for new libraries; call indices are the constraint (11 free) |
| C runtime | `stdio.lib` **1,530 B / 6 pages** (6 B headroom); 29 C tasks total **102,721 B** (6,247 fixups; per-routine dead stripping) | keep C runtime size and `stdio.lib` ratcheted; new C demos only exercise a new library/API |
| Pool | 115 pages: `musedit` **107** (margin 8), `basic` **107** (margin 8), `prolog` **112** (margin 3) | a few KB of task or library *data* is affordable; a KB-scale ring is not |
| Task code | `basic` 16,237 B (**147 B** before a 65th page), `musedit` 16,343 B (**41 B** before a 65th page) | the pool has pages spare, the two big binaries have none: a feature in either is a page that is not there |
| REU | banks 248-255 all allocated | the per-slot **4 KB workspace** is the free home for a big per-task buffer, so "where does it live" is no longer a design question |

**Cost at a glance.** "Fits" means the code lands in a free run without moving a
pinned address — and today that means **<!-- BEGIN GENERATED:kernel.largest_size -->8<!-- END GENERATED:kernel.largest_size --> B or less**, reached by `jmp`.

| Item | Needs | Fits today? | Buys |
|---|---|---|---|
| **§9 deeper `edit` history** | more stack files in the REU filesystem, or a compaction pass that evicts the oldest step; **0 kernel bytes** | yes — `edit` has margin 37 pool pages | a history that survives a step bigger than 32 KB |
| **§8 char cache** | the hidden-surface scrollback is built (46 202 cycles a screenful); what is left is the rasteriser, dirty mask and rotation, ~200 B — `printChar`/`wrapClamp` sit in the `$E11A` band pinned by 25 ABI asserts | bytes yes, but not contiguously | a hidden scroll becomes a row-offset bump, read-back stops being opt-in, and stage 2 stops bulk output paying a pixel blit per character |
| **§2 signals** | a pending byte per task, a syscall on slot 8 or 9 (~60 B), and a test in the yield/sleep path | one run short of the largest pocket | only pays off once something can block for a long time (§4) |
| **§4 blocking I/O** | a `BLOCKED` state in `switchTask`/`taskState` plus a device table — and `findNextAlive` warm-reboots when no task is eligible, so it needs a guaranteed-runnable fallback | the state machine does; the idle task and drivers do not | the enabler for §3, and the end of `kWaitKey`'s yield-and-rescan wait |
| **§3 streams** | a per-task stream table, `read`/`write` syscalls, a pipe buffer in REU, a device vtable | no — a project | pipelines, and a child's output becoming capturable at all |
| **§10 FS directory follow-ups** | duplicate basenames and a path-aware loader, a traversal handle, recursive copy/`dir /s`, larger capacity and long names/metadata | `dir.lib` has 36 B headroom; the table is fixed at 512 shared slots; kernel has 83 B in pockets | per-folder names, a traversal cursor, tree operations and format growth — not more files |
| **§5 IEC disk**, **§7 sector cache** | cycle-exact bit-banging in a library; **the 60 Hz tick has to be masked across a transfer**, so multitasking stops for tens of ms per sector | bytes yes; untestable in this harness | only matters on real hardware with a 1541. §7 is blocked on §5 — the shipping filesystem is already RAM |
| **R5 runtime checks** | ~150-200 B, contiguous in the chains it wraps | no — this is why it is still open | kernel invariants caught at run time, in a build that costs the release nothing |
| **F2 Ultimate** | a UCI helper and two command options (`sync`, `time ult`); **0 kernel bytes** | yes — command tasks only; untestable without a C64 Ultimate beyond a mock | persistence and a real-time clock |
| **D3 docs housekeeping** | none | yes | docs that stay readable |

---

## Roadmap

### 1. SEND/RECEIVE IPC — the missing half

**Effort:** Low for the wiring (task-side), Medium for ownership (the design is the
blocker, not the bytes)

**Want.** Two things the primitive does not have: a mutex inside the library, and a way for
a pair to *own* a channel.

**What already ships** ([lib-ipc.md](lib-ipc.md), calls 33/34):

- **Byte channels**, four of them (`X` = 0-3): 128-byte rings in the library's own data,
  127 usable slots (one stays empty so full and empty differ), single-producer /
  single-consumer. `kIpcPost` blocks while the ring is full — by `SYS_SLEEP`, one tick at a
  time — and `kIpcPick` returns carry set on empty, or with `X` + `$40` waits for the
  message, retrying after each `SYS_YIELD`, so a consumer has it on its next turn.
- **Block channels**, four of them (`X` = `$80`-`$83`): 64 frames of 256 bytes in REU bank
  250 (`REU_IPC_BASE`, `$FA0000`), one DMA per message. The length lives in the library's
  `ipcBlkLen` array, not in a frame header, and a zero-length post is rejected.
- **Kernel semaphores**: four (`MAX_SEMAPHORES`), `semCount` at `$E120` and `semOwner` at
  `$E124`, with the death release in `sysExit`'s `seClean` and `sysKill`'s `skDeadSem` scan.
- `ipc.lib` owns `LIB_CALL` entries 33 and 34; `LIB_CALLS` is <!-- BEGIN GENERATED:lib.calls_capacity -->84<!-- END GENERATED:lib.calls_capacity --> wide with <!-- BEGIN GENERATED:lib.calls_free -->11<!-- END GENERATED:lib.calls_free --> free.

**What is missing.**

1. **A semaphore in the library.** The kernel's four cover a mutex between two tasks, but a
   semaphore living in `ipc.lib` would remove the last kernel dependency — and it needs a
   death story the kernel's scan cannot provide, because that scan only knows its own tables.
2. **Allocation and ownership.** Four channels of each kind are fixed and anonymous: a pair
   cannot claim one, and the kernel cannot tell when an owner dies — so a consumer waiting
   on a dead producer waits for good. Add task-side ownership and cleanup conventions for
   a pair that claims a channel, including what happens when the producer or consumer dies.
3. **A mailbox/message-service convention.** Define a small mailbox/message-service task
   or protocol around the four byte and four block channels with request/reply conventions
   and documented channel ownership.
4. **Examples and tests.** Add mutex/event producer-consumer examples and tests using the
   existing blocking post and wait-pick paths, including killed consumer/owner cleanup and
   channel full/empty paths. Leave a library-resident semaphore or scheduler-visible
   `SYS_RECV` as a separate decision because it needs kernel bytes.

**What it buys.** Channels a pair can claim and the kernel can clean up when an owner dies,
which is what §3 needs to build on. Acceptance: examples and tests show no lost wakeups or
leaked semaphore counts, channel ownership conventions are documented, pool usage stays
inside budget and library call-index capacity remains within 84.

**Caveats.**

- The **death release is narrower than it looks**: it reclaims an *exhausted mutex* held by a
  dying task, not a partially consumed count. A library semaphore that copies that rule
  inherits the same hole, and a pair cannot repair it without the kernel.
- The waiting pick is a **yield loop**: a waiting consumer takes a turn of CPU each
  scheduling round. A consumer that is not scheduled until a post would need a `SYS_RECV`
  with a wait list, and that needs a **death sweep of the list** — the same "a missing
  parent is not proof of safety" problem `childGate` already solves for thread children.
- `LIB_CALLS` has <!-- BEGIN GENERATED:lib.calls_free -->11<!-- END GENERATED:lib.calls_free --> free indices, so a library semaphore can have its own call entry rather
  than hide behind a *dispatching* one (the `kFpCall` shape): one row per table, nothing moves.
- Only `ipctest` uses block channels. Two consumers worth wiring before any design change —
  `grview` taking a picture straight from the task that made it, and `musedit`'s player
  taking its tune over a channel instead of paging its `.wrk` file — are task-side changes
  and would prove the frame API before §3 leans on it.

**Room today.** A library semaphore and channel ownership live in `ipc.lib`'s own pool
pages (zero kernel bytes) apart from the death hook; a `SYS_RECV` is 2 B of table on slot 8
or 9 plus ~130 B of handler, which does not fit one run today (312 B in total, <!-- BEGIN GENERATED:kernel.largest_size -->8<!-- END GENERATED:kernel.largest_size --> B in the
largest) and would need a relocation to place.

---

### 2. Signals

**Effort:** Medium, and it depends on §4 rather than the other way round

**Want.** A task registers a handler and a mask; `sendsig(tid, sig)` sets a bit in the
target's pending byte; when the target is next scheduled the kernel enters the handler.
SIG_INT would make a blocking call interruptible (`E_INT`), SIG_CHLD would tell a parent its
child exited.

**What already ships.** Nothing — there is no pending bitmap, no handler field and no `SIG_`
constant anywhere in `src`.

**What the waits look like today** — this is what a signal would have to interrupt:

| Call | How it waits | Cancellable |
|---|---|---|
| `semWait` (syscall 10) | `SYS_YIELD`, then retry the test | no |
| `kWaitKey` | `scanOrYield`: scans, then yields and parks (`taskKeyWait`) when empty | no |
| `kIpcPost` on a full channel | `SYS_SLEEP` one tick, then retry | no |
| `SYS_SLEEP` (13) | timed: the IRQ counts down, wakes at zero | n/a (timed) |

**What it buys.** The first three are unbounded waits with no way out, and the shell's own
child-wait is a fourth (it polls `taskState` and yields until the child is `TA_DEAD`).
SIG_CHLD would replace that poll; SIG_INT would let a wedged wait be abandoned.

**Caveats.**

- **A yield-and-rescan wait cannot be abandoned.** `kWaitKey` yields on every empty scan
  (`scanOrYield`, parking through `taskKeyWait`), so it reaches the scheduler — but it re-scans
  on resume, so a signal has nothing to interrupt. That makes §4 (a scheduler-visible wait) a
  *prerequisite*, not a follow-on.
- The delivery point is `switchTask`'s resume path, in core part 1 — the 29 B run after
  it is all the room there is, and §4 wants the same bytes.
- A handler runs on the task's own 256-byte stack, and there is no second stack to give it.
  A handler that needs much (a register save, a longjmp) is out of reach; a handler that sets
  a flag and returns is not.
- One byte per task is eight signals — enough, but there is no queue: two signals of the same
  bit collapse into one.

**Room today.** 20 B of state (one byte per task, and a free run holds it) + 2 B of table and
~60 B of handler on slot 8 or 9.

---

### 3. Stream Abstraction

**Effort:** Hard — a project, and it is the item with the least underneath it

**Want.** `GETC`/`PUTC` on named streams — pipes between tasks, stdin/stdout in the shell, so
`dir | grep foo` means something.

**What already ships.** No stream table, no file-descriptor table — nothing in `src/kernel`,
`src/libs` or `src/tasks`. The nearest things are the REU filesystem's open record
(`kReuOpen`/`kReuReadAt` in `fsread.lib`, `kReuWriteAt` in `fswrite.lib`) and the kernel's *global* transfer
state (`reuFsFile`, `reuFsLen`, `reuFsFlags`, `reuDirBuf`) — global by design, which is why
a second concurrent reader has to be excluded by convention.

There is also **nothing to redirect**: a child task draws on its parent's screen through the
parent link, and the shell's `run` loop polls `taskState` until the child dies.

**What is missing.** All of it: a per-task descriptor table, a device/producer abstraction
behind it, `read`/`write` syscalls (or one dispatching library call), a pipe buffer, and a
shell syntax to wire two ends together.

**What it buys.** Pipelines; capture of a child's output (today a child can only draw on
whatever surface its parent owns); and a single place where "where does this task's output
go" is decided — which is the precondition for any redirection, including to a file.

**Caveats.**

- **A blocking `getc` needs §4's `BLOCKED` state.** Without it, `getc` is a poll — which is
  what the shell already does, at a yield per retry — so the abstraction would buy syntax and
  lose nothing else.
- **The pipe buffer has to live in REU.** A 256-byte pipe per end is pool *data*, and
  `basic` has ten pool pages spare. The slot's 4 KB workspace (or a bank like the IPC frames) is the only
  affordable home, which means a pipe is a DMA per refill, not a ring in RAM.
- **The shell cannot hold it.** Its instance buffer is 255 B and fully used (line buffer plus
  the task header fields), so stream handles are kernel state or nothing.
- **A global handle is a trap the FS already demonstrates**: one `kReadString` buffer, one
  directory buffer, and two tasks that want them at once have to take turns. A stream layer
  that repeats that pattern is not worth building.
- `LIB_CALLS` has <!-- BEGIN GENERATED:lib.calls_free -->11<!-- END GENERATED:lib.calls_free --> free indices, so a stream API can take one of them; a *single*
  dispatching entry (`kStreamCall`) is only needed if the whole API must be one call. Syscall
  slots 8/9 are also contested by §1 and §2.

**Room today.** None of it exists; the table is kernel data, the code is a dispatcher plus a
couple of hundred bytes, and the work is in deciding what a stream *is* here.

---

### 4. Blocking I/O & Device Drivers

**Effort:** Hard, and it carries a constraint that is not in the original sketch

**Want.** A task asks for I/O, the scheduler skips it until the device answers, an IRQ wakes
it. No polling anywhere.

**What already ships.** Five task states — `TA_DEAD` (0), `TA_ALIVE` (1), `TA_PAUSED` (2),
`TA_SLEEPING` (3), `TA_SWAPPED` (4) — and `TA_SLEEPING` with `taskSleepTicks` is already the
shape a blocked task needs: the IRQ decrements the countdown and marks the task `TA_ALIVE` at
zero. A blocked task is the same machine with an event instead of a countdown. The keyboard
IRQ ring (16 entries) is the device side that already exists.

**What is missing.** A `BLOCKED` value, a wait-reason field, a wake path per device, and the
drivers themselves (a keyboard driver needs nothing new; a disk driver needs §5).

**⚠️ The constraint that decides the design.** `findNextAlive` accepts only
`taskState == TA_ALIVE` and **warm-reboots when no slot is eligible**. So a state that can
swallow every task turns "everything is waiting" into a reboot. A blocking design therefore
needs one of: a guaranteed-runnable idle task, or a rule that the last blocked task is forced
runnable. Neither exists today.

**What it buys.** Removes the polling: `kWaitKey` rescans through a yield today, and
`semWait` costs a context save and restore per retry. A blocked task costs the scheduler one
skipped slot, and — with an idle task — the machine stops burning cycles when there is
nothing to do.

**Caveats.**

- A wake path runs **in IRQ context**, where a syscall is illegal (the dispatcher re-enables
  interrupts); the wake must be a flag the scheduler reads, not a teardown.
- Every blocked state needs a timeout story, or one dead device wedges a task forever — and
  the only existing timeout mechanism is the sleep countdown, which a device wait cannot use
  without losing the wake.
- A per-task device table has nowhere to live: the shell's instance is 255 B and full, and
  `basic` has ten pool pages spare.
- §2 (interruptible waits) wants the same bytes as this item's
  `switchTask` change — the 29 B run after core part 1 — so the two have to be sequenced, not
  batched.

**Room today.** The state machine is small — a state value, a reason byte per task, a test in
`findNextAlive` — but it is not free: it has to share the 29 B run with the tick. Everything
else — drivers, a device table, an idle task — does not exist.

---

### 5. File System (IEC / Disk)

**Effort:** Very Hard, and it is the only item here that must stop multitasking

**Want.** Read and write real floppy disks — `LOAD`/`SAVE` and the 1541's file protocol over
the serial bus.

**What already ships.** A complete REU filesystem: 512 directory slots of 32 bytes at bank 5
`$9000-$CFFF` (slot 0 is the header, so 511 files), data from `$05D000`, capacity 15 872 000
bytes, with open/read/write/delete/rename/compact and a host-side editor (`reufs.py`, which
`reufs-gui.py` imports) that keeps the image and the C64 in step.

**What is not there.** Any IEC code at all: the CIA #2 timer registers are in use by the NMI
frame timer and splits, but there is no serial-port use of CIA #2 (`$dd00`, ATN, CLOCK or
DATA) in `src`. The KERNAL is not available either: startup writes `$35` to `$01`
(HIRAM=0), so `$E000-$FFFF` is RAM holding this kernel and its vectors. Every `$FFxx` vector
the ROM would have provided is gone, so the driver has to be written from scratch.

**What is missing.** Bit-banged ATN/CLOCK/DATA with cycle-exact timing, the 1541's command
protocol (channel 15, secondary addresses, error-channel reads), a sector or file-level layer,
and error handling for "no drive", "device not present", and a drive that is mid-command.

**What it buys.** Compatibility with real hardware, and movement of files between the two
filesystems. From inside an image, nothing: `reufs.py` already moves files in and out.

**Caveats.**

- **It cannot be preempted.** An IEC byte is a timed sequence of line states; the 59.2 Hz
  scheduler tick has to be masked across it or the transfer corrupts. That means the
  scheduler, the sprite commit and screen output all stop for the duration — tens of
  milliseconds per sector — which is the one place in this roadmap where multitasking has to
  give way.
- **Untestable in the current flow.** VICE needs a true-drive emulation with cycle-accurate
  CIA line timing; the `vice-drive.py` harness drives through the binary monitor and has no
  disk model.
- Two filesystems then coexist, and nothing in the tree can copy between them — that bridge
  is a second project, not a detail.
- the filesystem libraries (`fsread.lib` 413 B + `fswrite.lib` 2 046 B, 10 pool pages
  together) are the model for where a driver *would* live: a lazy library. But a driver that runs with the scheduler stopped is nothing like the existing
  libraries, none of which touch interrupt state.

**Room today.** A library, so the pool pays 10-20 pages and the kernel pays nothing except
the SEI window's consequences. The bytes are not the problem; the timing is.

---


### 7. RAM Disk / Sector Cache

**Effort:** High, and it is blocked on §5 — with one correction to its premise

**Want.** A disk sector cache in REU: whole 1541 tracks DMA'd into REU so a repeated read
costs nothing.

**The premise needs correcting.** There is no disk filesystem to cache. The filesystem that
ships *is* RAM — the REU FS — and its read path is already one DMA per transfer
(`kReuReadAt`), so "a sector cache over the REU FS" would be caching RAM in RAM. The idea only
means something for a real disk, i.e. after §5.

**What is missing.** §5 first; then a track/sector model, an eviction policy, and a
correctness rule for a cache that the drive can invalidate (a disk swap, a write to a cached
track).

**What it buys.** For a real 1541: the difference between ~2 s and ~0.2 s to re-read a
directory, because the bottleneck is the serial bus, not the REU. Nothing at all until §5
exists.

**Caveats.**

- **The proposed range is inside the picture band.** `$020000-$02FFFF` is bitmap-slot space
  (slots are 10 KB each from `$010000`), so a 64 KB cache comes out of the graphics band, not
  out of the FS data region. The FS capacity formula (`$3000 + (banks − 14) × $10000`) is what
  a reserve has to change, and every `memory-map.md` figure with it.
- **Allocation in the FS is monotonic between compactions** — deletes leave tombstones and
  `compact` repacks — so a reserved cache region must be re-derived whenever the FS grows, or
  a `compact` will hand it to a file.
- The **swap-DMA (`$92`) copy-on-write** idea is unverified. Do not build on it without
  reading the REU's documented behaviour first (Rule 9).
- A cache in the kernel is the wrong home: it belongs beside the driver, as a library, so a
  machine without a drive pays nothing for it.

**Room today.** Not applicable — nothing is allocated, and the sizes depend on §5's driver.

---

### 8. Char Cache for Text Surfaces

**Effort:** the hidden-surface scrollback is built; the rest is Medium-Hard — designed, not
built

**Want.** Two separate things, which need two different mechanisms:

1. **Scrollback for a hidden text surface.** Built: see *What ships now*.
2. **Bulk output whose cost follows the screen, not the volume printed.** Every printed
   character costs a font-glyph REU DMA (`fontGlyph`, 8 B) plus an 8-byte blit — to the
   framebuffer when displayed, to the REU slot when hidden (`blitCharSlot`) — plus the video
   matrix nibble. A scroll moves ~8.4 KB through `REU_BOUNCE` (24 × 320 pixels + 24 × 40
   matrix). 100 lines of `dir` is ~4 000 characters + 100 scrolls ≈ 5 M cycles ≈ 5 s at 1 MHz.

**What ships now.**

- **A surface that is not displayed scrolls.** `wrapClamp` no longer asks `surfDisplayed`:
  `scrollScreen` routes a background surface to `scrollScreenSlot`, so a hidden task keeps its
  scrollback instead of overwriting row 24 (`maze` is the shipped task that prints while
  hidden — `view` another task and it keeps filling its own surface). What it costs is that
  line scroll: 46 202 cycles (~46 ms) for a 25-row region, against a row-offset bump the
  design below would pay instead.
- The 1 KB per-surface char mirror exists and is **opt-in**: `kSetCharShadow` (A=1/0) arms it
  for the current task, 1 KB per surface at `SHADOW_BASE + gfxSlot × $400` in bank 0,
  `taskShadowHi` cached per task, mirrored by `pcShadowChar` from
  `printChar`/`printGlyph`/`printGlyphAt`/`kPrintCharAt`/`clearScreen`/`scrollScreen`, read
  back through `kCharAt` and `kReadRow`, blanked for a fresh slot by `allocScreen` and
  surviving pool eviction. Arming it costs 101 cycles on every printed character (869 for
  `kPrintChar` against 768), and the arming does not survive eviction — the task's entry has
  to call `kSetCharShadow(1)` again.

**What is missing.**

- **The mirror is a side effect, not the text model**: `printChar` still blits pixels on every
  character, so a hidden surface pays full pixel cost, and a task restored from eviction must
  re-arm the mirror or read-back silently degrades to `$20`.
- **No dirty tracking**: nothing can say "this row needs rasterising", and `pcShadowScroll`
  moves R × 40 bytes through scratch RAM on every scroll.
- **No rasteriser**: nothing draws a row *from* the cache into a slot.
- **A hidden scroll is expensive and runs under `sei`**: 46 202 cycles a screenful for the
  slot's rows, plus 12 046 more when the mirror is armed.

**Shape — the remainder.** The mirror becomes the text model — unconditional (with
`kSetCharShadow` kept only as an opt-out) and the cache authoritative for text:

- **Dirty mask**: 25 bits plus a row offset per surface, bits set by `printChar`, all set by
  `clearScreen` and by any scroll. Marking every row dirty on a scroll costs nothing extra,
  because a rasterise is at most 25 rows.
- **Scroll is a rotation** for a hidden surface: the row offset advances instead of moving
  bytes, so the ~46 ms slot scroll above goes away.
- **Rasterise on switch**: save the outgoing slot, rasterise the incoming surface's dirty rows
  into its slot with `blitCharSlot`, then load the slot (~80-120 B of kernel code).
- Result: read-back is universal without the arming discipline, and a hidden scroll is nearly
  free. The *displayed* path is untouched, so `dir` speed is unchanged — this buys
  correctness, not speed.

**Shape — stage 2 (speed).** Speed appears only if rasterisation is **deferred**: cache the
characters, mark rows, and rasterise when the screen is next looked at. That needs a flush
rule, and the rule — not the code — is the decision:

- an explicit bulk mode a task opts into (`kPrintBulk` on/off, flush at the end), which leaves
  interactive output byte-for-byte as it is today; or
- a flush on block-for-input and on switch-in, which is invisible for a background task but
  makes a *displayed* burst of 100 lines show only its last screen — today the user watches
  that text scroll past, and the animation is something a user can lose.
- a per-frame budget in the idle path is the third option and the worst: it splits ~250 k
  cycles of rasterise over 12+ frames and delays everything else.

With stage 2 the arithmetic is ~60 cycles per character (the existing `pcShadowChar` already
does one 1-byte DMA plus the cell maths), a scroll is a row-offset bump, and the visible 1 000
cells rasterise once at ~250 k cycles: **~4×** on the 100-line case, and flat as the volume
grows.

**Caveats.**

- **A rasterise erases what it cannot reproduce.** `kBlitChar`/`kBlitCharRev`,
  `kPrintCharAt`, `kPrintGlyphAt` and all of gfx.lib draw pixels and deliberately bypass the
  mirror — the status bar, `gortris`'s frame, every graphics surface, and any text surface
  with graphics drawn on it. Those writers must either write the cache too (with their own
  nibble) or their cells must be excluded. This is the part that reaches into tasks and
  libraries, and it is why the cache cannot be authoritative for a surface that also draws
  pixels.
- **Colour is not in the cache.** A cell's colour is the video-matrix nibble `(fg<<4) | bg`,
  and reverse-video bars invert it. Faithful rasterisation needs a second ~500 B-1 KB per
  surface, or a documented rule that a rasterised surface uses the task's uniform colour.
- **Switch-in gets slower.** Today a hidden surface's slot is already correct, so a switch is
  one DMA (~10 ms). Inverted, a task that printed a lot while hidden costs up to 1 000 cell
  blits on the way in — nearer 250 ms than the 150 ms this item used to quote.
- **Cursor blink.** The block is XOR'd into pixels at a saved position; a rasterise must
  re-apply it and must not capture it. `printGlyph` already dodges the same class of problem by
  mirroring a space.
- **A 1-byte cache write is not free** — ~35-45 cycles of DMA setup. The win is 4-5×, not "no
  cost"; an 8-cell staging buffer is what would make the per-character cost small enough to
  stop paying the font DMA as well.
- **The integration is the budget, not the bytes.** `printChar` and `wrapClamp` live in the
  `$E11A` band that 25 asserts in `main.asm` pin (`keyrpt` pokes `keybRepeatLda`, and gfx.lib
  resolves scratch addresses inside it), so a size change there is an ABI change: give the
  bytes back as an inert `.fill $ea` sled, or update every assert and every alias in the same
  commit. Outside the band the tree holds <!-- BEGIN GENERATED:kernel.free_space_summary -->83 B across 29 pockets<!-- END GENERATED:kernel.free_space_summary -->, and the `$ECDC` code
chain's own growth room is 3 B.

**Room today.** The 1 KB is already allocated — `$2000-$6FFF` in bank 0 is reserved for 20
surfaces of 1 KB ([memory-map.md](memory-map.md)), page-aligned per slot, and it needs nothing
from the pool or from the per-task workspace. Stage 1 is ~150-200 B of kernel code (dirty mask,
rotation, rasteriser, switch hook); stage 2 adds the flush rule and a colour decision.

**Done when:** a background task that prints more than a screenful keeps its history, `kCharAt`
is exact on every text surface with no opt-in, a display switch costs no more than the dirty
rows, and — stage 2 — bulk output on a displayed surface no longer costs a pixel blit per
character.

---

### 9. Editor Undo / Redo

**Effort:** Small (built; two refinements left)

**Built.** `edit` has undo and redo on STOP+U / STOP+R for every change to the document, a
typing run, a backspace run, a RETURN, a paste or a cut as one step, with the cursor
restored. The document store logs line images, inserted lines and deleted lines to two
hidden 32 KB REU stacks, and an undo replays a step backwards while the same hooks log the
redo. The model, the entries and the grouping rules are in [edit.md](edit.md) ("Undo and
redo", "The undo history"); `tests/vice/edit-undo.py` checks that undoing everything gives
the original file back and redoing everything gives the edit back. The same history takes
back a paste that runs past the 64 KB limit partway.

**Left.**

- **A deeper history.** A stack that overflows empties, and the history starts again after
  the step that did not fit. Several stack files per side (up to 64 KB each), or evicting
  the oldest step instead of all of them, would keep more; the cost is REU filesystem space
  and a compaction pass through `SB_XFER`.
- **An undoable clear.** Clear empties the document store, so it starts a new document and
  the history with it. Making it undoable needs a snapshot of the whole document (its line
  index and records) in the history, up to about 50 KB.

**How the established editors do it** — the survey the model came from: runs are coalesced
by key class and adjacency, not by a timer (Wine's Win32 EDIT, Scintilla, VS Code, Emacs'
amalgamation, Vim's one-command blocks); most editors log character deltas, while Vim saves
whole line images, the model that fits a store of fixed 41-byte line records; VS Code and Vim
keep the cursor state with each step.

**Sources.** Win32 EDIT undo — <https://learn.microsoft.com/en-us/windows/win32/controls/em-undo>
and Wine's `EDITSTATE`/`EDIT_EM_ReplaceSel` (<https://github.com/wine-mirror/wine/blob/master/dlls/user32/edit.c>);
Scintilla `UndoHistory` (<https://github.com/mirror/scintilla/blob/master/src/UndoHistory.cxx>)
and `SCI_SETUNDOSELECTIONHISTORY` (<https://www.scintilla.org/ScintillaDoc.html#UndoRedo>);
VS Code `editStack.ts` and `cursorTypeEditOperations.ts`
(<https://github.com/microsoft/vscode/blob/main/src/vs/editor/common/model/editStack.ts>);
Emacs undo (<https://www.gnu.org/software/emacs/manual/html_node/elisp/Undo.html>) and amalgamation
(<https://www.gnu.org/software/emacs/manual/html_node/elisp/Maintaining-Undo.html>); Vim undo
(<https://vimhelp.org/undo.txt.html>).

---

### 10. REU filesystem directory follow-ups

**Effort:** Medium for recursive operations; Medium/Hard for lookup, traversal and
capacity work; the capacity/format part is a separate ABI project.

V1 directories shipped in preview release 23 (`v1.2-preview-21`): the v2 directory
format, `dir.lib` (id 15, 3,292 B / 13 pages, 36 B headroom), paths/cwd, `path.cfg`
and folder-aware commands/apps/host tools. The remaining work is below; v1 keeps
globally unique basenames across the tree, 512 fixed 32-byte entries shared by files
and directories, component names of 1-11 characters and a 31-character command path
token.

**Remaining work.**

1. **Per-directory duplicate basenames.** Allow live entries with the same basename
   under different parent directories: update `dir.lib` create/rename checks,
   `fswrite.lib` create/save duplicate scans, `build-reu.ps1`, `reufs.py`/`reufs-gui.py`
   and validators. Replace the flat unique-name lookup for shell command dispatch,
   `run`, `runbatch`, task/library/overlay loading and application resource opens with
   a path-aware resolver checking cwd then `path.cfg` in order; keep it out of the
   shell/Prolog code-page window or re-budget those windows explicitly. Define legacy
   image and `kReuOpen`/`kReuFindFile` compatibility, and update C bindings, docs and
   golden tests.
2. **Directory traversal API.** Add `kReuOpenDir`/`kReuReadDir`/`kReuCloseDir` (or a
   cursor handle) so callers no longer loop `kReuDirEntry` and filter parent slots
   themselves. Define behavior for concurrent directory changes and FS-busy/disabled
   errors; migrate `dir`, `attrib`, `del`, `compact`, `fstest`, host tools and C
   bindings where the API reduces scanning. Place it in a library with page headroom
   or fund a kernel pocket deliberately; tests cover empty, deleted, nested and
   concurrent-modification cases.
3. **Recursive operations.** Add recursive copy and `dir /s` with directory-tree,
   cycle-safety and depth/display rules; keep mutation PATH rules cwd/explicit-only; update
   shell help, manual, `lib-dir` docs, tests and goldens.
4. **Capacity and format evolution (separate ABI/format project).** Support larger
   directory capacity than 511 shared slots (directory blocks or a moved data base,
   format version migration, legacy-image compatibility, `compact`/`fstest`/host-tool/
   C-binding updates and full image rebuild), and long names beyond 11 characters per
   component with timestamps/permissions (versioned schema extension, updated path/name
   buffers, host tools and docs).

**Caveats.**

- **One handle, by design** — the same single-threaded model as `kReadString` and
  `reuDirBuf`. Two traversals at once (a background `dir` and BASIC's `DIR`) cannot coexist,
  so the API must either refuse a second open or the second caller works.
- **The table is still fixed** at 512 shared slots; directories organise it rather than
  enlarging it, and deeper nesting still shares the same capacity.
- **No spare jump-table slot**: the `$E000` table's 91 slots are full (`kMouseCall` at
  `$E0F6` is the last slack one). Library calls are not a problem — 11 of `LIB_CALLS`'s
  84 indices are free — but only 11 are left; ids 0-15 are shipped and 16-23 reserved.

**Room today.** Kernel free space is 83 B across 29 pockets (largest run 8 B): a
resident path-aware loader or traversal helper needs a relocation or a deliberate
kernel/ABI budget. `dir.lib` has 36 B headroom; `fsread.lib` is 2 pages, `fswrite.lib`
8 pages, `string.lib` 5 pages and the shell 17 code pages; Prolog runs in 112 of 115
pool pages (margin 3), so any library growth touching those windows must be budgeted.
The host tools are part of the change.

---

### 11. Floating point in GordonProlog

**Effort:** Hard — the largest Prolog change yet; no kernel bytes, no pool page beyond one of
margin, no limit reduced

**Want.** Floats in [GordonProlog](prolog.md): literals (`3.14`, `1.0e10`), `is/2` with mixed
integer and float arithmetic (`/` giving a float), `float/1`, the comparisons and the standard
order across both kinds, and `sqrt`, `sin`, `cos`, `tan`, `atan`, `log`, `exp`, `**` — at
`fp.lib`'s precision, about 7 significant digits (a 24-bit mantissa), as C64 BASIC has.

**Why `fp.lib` itself cannot be used.** The numbers, from the built tree:

| | Value | What it rules out |
|---|---|---|
| `fp.lib` | <!-- BEGIN GENERATED:library.fp.code_pages -->1,989 B = 8 pool pages<!-- END GENERATED:library.fp.code_pages -->, **eager** (loaded at spawn when declared) | Prolog holds 112 of the 115 pages, margin 3: with the library it would need 120 |
| its state | zero page `$90`-`$C5` (54 bytes) | Prolog's window `$02`-`$EF` is fully used: those bytes are live interpreter state |
| overlays | no nesting: `kOvChange` refuses while a piece is on the stack | the reader (R) and the writer (W) cannot call a float piece while they run |

**The design that fits.** `fp.lib`'s code, not the library, as overlay pieces of `prolog.ovl`:

- **Three new pieces**, each with its own copy of the arithmetic core (pieces cannot share
  code), each within the 2 KB window, so none costs a pool page; `prolog.ovl` grows by about
  4.5 KB in the REU:

  | Piece | Holds | Size |
  |---|---|---|
  | float arithmetic | the core (add, subtract, multiply, divide, normalise, compare, conversions, ×10, ÷10: 993 B) and the mixed integer/float evaluation | ~1,450 B |
  | float text | a core subset, text to float (~250 B) and float to text (~340 B, EhBASIC's routines), a walk over a term | ~1,400 B |
  | float functions | the transcendental routines and their constants (~816 B) and a core subset | ~1,500 B |

  Each piece keeps the interpreter's 54 bytes at `$90`-`$C5` in the main block's spare room
  (55 bytes left after the file streams' state) while it runs, and puts them back.
- **A float is a box**, header plus 4 bytes, as a 32-bit integer is; the term has two tag
  values unused.
- **Reading.** R marks where each float literal is (about 70 bytes; R has 43 free, so a few
  cold parser routines may have to move); after the read, resident code has the float-text
  piece convert them.
- **Writing.** Before the writer runs on a term that holds floats, resident code has the
  float-text piece render each float into a small cache, and W prints from it (about 50 bytes;
  W has 111 free). Programs that never make a float skip this: every hook tests a
  "no floats yet" flag.
- **Comparisons and the standard order** in B1 (450 bytes free): float against float by their
  bytes, an integer against a float by converting the integer, which needs no float core.

**The resident cost and where it comes from.** About 230 bytes: three piece stubs (27 each),
the reader's fix-up call, the writer's render calls (`write`, answers, `listing`/`save`), the
evaluator's switch to the float piece, `float/1`, `integer/1` refusing a float. The resident
code has 10 bytes free in its 47 pages, and moving code out of it would slow hot paths, so the
room comes from the memory layout instead: the trail (512 bytes) leaves the main block for a
2-page block of its own in the 2 pages free at the top of the pool after a boot. The main block
drops from 39 to 37 pages, so the resident code can take a 48th page and the main block still
fits the run left between the code and `overlay.lib` (one page shorter). Prolog goes from 112
to 113 pool pages; the heap, the stacks, the trail's 256 entries, the predicate table, the
atoms and the name pool keep their sizes.

**Caveats.**

- **Speed.** Software floating point on a 1 MHz 6502, and an overlay change (~15 ms) whenever
  float arithmetic and printing take turns in the window. Integer arithmetic pays nothing.
- **The layout.** The run between the code and `overlay.lib`, and the 2-page hole at the top,
  are the layout after a boot with the shell resident — the assumption the main block's
  39-page cap already rests on. Checked in VICE before anything else is built.
- **Two estimates to confirm first:** the reader's float-literal code (~70 bytes against R's
  29 free) and the mixed evaluator (~350 bytes). If R cannot hold its part, cold parser
  routines move to another piece; if that does not fit, the item stops there.

**Room today.** Zero kernel bytes; one of Prolog's three pages of pool margin; the window and
every limit unchanged. The first step is to measure the two estimates and move the trail, and
to stop if either does not fit.

---

### 12. Content, demos, BASIC/Prolog and assets

Low-risk additions that do not touch the OS kernel.

- [ ] Add games/graphics/sprite-multiplexer demos and SID pair samples.
- [ ] Add BASIC sample programs and Prolog sample programs/libraries; keep existing
  `tests/prolog` corpora and expected output green.
- [ ] Add sprite sheets, pictures, fonts, music and animation assets through
  `build-reu.ps1`; update `check-smoke-golden` and VICE goldens deliberately.
- [ ] Add C demos only when they exercise a new library or API clearly; keep C runtime
  size and `stdio.lib` budgets ratcheted.

---

### 13. Standard C stdio file I/O over the REU filesystem

**Status:** Phases 1-2 are implemented in `src/clib` and documented in
[c.md](c.md): read-only flat stdio over `fsread.lib`, in-place `"r+"` and
direct `O_WRONLY`/`O_RDWR` writes within an existing size over `fswrite.lib`,
and the fixed-size create extensions in `<gosstdio.h>`: `fopen_sized`,
`fopen_sized_rw` (sized `w+`) and `fopen_sized_append`/`_rw` (fixed-capacity
append with an explicit logical length). POSIX `"w"`/`"w+"`/`"a"`/`"a+"`
through `fopen` remain explicitly rejected; the path/mutation/directory phase
below remains future work.

**Effort:** Medium for read-only; larger for writable streams. Task-local C runtime
work only — no kernel, syscall, ABI or REU-filesystem format change.

**Want.** Make the cc65 standard file functions usable from GordonOS C tasks by
providing the missing target hooks over `fsread.lib`/`fswrite.lib` (and `dir.lib`
when paths are wanted). The API should map onto the fixed-size REU filesystem
honestly, with deviations from POSIX where the filesystem cannot express the POSIX
operation.

**What exists today.** `lib/gos.lib` already contains cc65's `fopen`, `fread`,
`fwrite`, `fgets`, `fgetc`, `fseek`, `ftell`, `fclose`, `remove`, `rename`, etc.
They need target hooks `_open`, `_close` and `_lseek`; the existing
`src/clib/read.s` and `write.s` provide `_read`/`_write` only for the console
(fds 0/1/2) and ignore the fd argument. `fsread.lib` exposes record-based
`kReuOpen`/`kReuReadAt` (2 pool pages, lazy); `fswrite.lib` exposes
`kReuCreate`/`kReuWriteAt`/`kReuDelete`/`kReuRename` (8 pages, lazy); `dir.lib`
adds path-aware `kDirOpenPath`/`kDirCreatePath`/`kDirRenamePath`, `mkdir`/`rmdir`/
`cd`/`pwd` helpers. No cc65GordonOS source change is needed for the stdio layer
itself.

**Design and scope.**

- **Where the adapter lives.** Put the target hooks in the task-local C runtime
  (`src/clib`, or a task-linked archive), not in shared `stdio.lib`: a dynamic
  library cannot call another library, and a task that only uses `printf`/`puts`
  must not pull filesystem wrappers or declare FS libraries. Keep file hooks in
  separate archive members so existing C tasks keep their code size, `libMask` and
  pool footprint. Console behaviour for fds 0/1/2 must stay byte-for-byte as it is.
- **fd table.** Keep a small task-local table for fds 3..N, each entry holding the
  5-byte `gos_file_record` (16-bit size + 24-bit base), current 16-bit position,
  mode flags and optionally a converted filename. `FILE.f_fd` is a byte and
  `FOPEN_MAX` is fixed; no kernel fd table is needed. Convert C ASCII names to the
  screen codes the FS calls require (1-11 character components); path support uses
  `dir.lib` with its 31-character limit, otherwise bare names use the flat
  `kReuOpen` lookup.
- **Read-only layer (first phase).** Map `fopen(name, "r")` to `kReuOpen`, then
  implement `_read` for fds >=3 with `kReuReadAt`, `_lseek` from the table
  (`SEEK_SET`/`SEEK_CUR`/`SEEK_END`, clamped to the fixed record size), and
  `_close` by releasing the slot. This makes `fread`, `fgets`, `fgetc`, `fseek`,
  `ftell`, `rewind` and `fclose` work with `LIB_FSREAD` only. Reads and EOF
  clamping are already provided by `kReuReadAt`; `errno`/`__oserror` map missing
  files and disabled FS errors.
- **Writable layer with deviations (second phase).** An existing file can be
  opened for in-place update within its current size (`"r+"`): use `kReuWriteAt`,
  whose past-EOF writes are rejected all-or-nothing (report a short/error result).
  POSIX `"w"`/`"w+"` create-and-truncate and `"a"` append are **not** directly
  expressible: `kReuCreate(name, size)` requires the final size up front and
  zero-fills it, there is no truncate/resize/append, delete is a tombstone and no
  space is reclaimed. Expose an explicit fixed-size create API instead (for
  example `fopen_sized(name, mode, size)`, or a documented capacity argument /
  mode extension) that creates a file of that size, writes within capacity and
  reports capacity errors. Do **not** emulate `"w"` by delete-then-create or by
  buffering the whole file in task memory; replacing a file with a different size
  remains an `fswrite`/host workflow. A true append or truncate would require a
  future `fswrite`/REU-FS change and is out of scope here.
- **Mutations and directories (optional follow-up).** `remove`/`rename` map to
  `fswrite.lib` (`kReuDelete`/`kReuRename`) for bare names, or `dir.lib`
  `kDirRenamePath` for paths. `mkdir`/`rmdir`/`chdir`/`getcwd` map to `dir.lib`
  and its per-task cwd. These require declaring `LIB_FSWRITE` and/or `LIB_DIR`;
  path handling needs ASCII-to-screen-code conversion. `uname` and `strerror` are
  not REU-FS operations; leave them unsupported unless separately provided.
- **Keep per-function optimisation for libraries.** The new hooks, wrappers and
  any library routines added for this must preserve the fork's per-routine dead
  stripping and linker reachability GC: each wrapper goes in its own `.proc` /
  qualified segment or archive member for the `gos` target, only the required
  exports are rooted, and `gos.lib`, task-local `clib.lib` and any dynamic
  library sources keep linking only the functions a task calls. Do not bundle
  the file hooks into a monolithic object or disable segment GC; verify the
  linker maps/GC output and existing library/task size budgets so per-function
  optimisation does not regress.
- **Runtime contracts.** `fsread`/`fswrite` calls clobber `kArg`, `kPtr` and
  `srcPtr`, and lazy loads clobber scratch ZP: the wrappers must respect the C
  runtime's ZP/temp contracts. Map filesystem failures to `errno`/`__oserror`;
  `fread` returns actual bytes and sets EOF naturally; `fwrite` is all-or-nothing
  per `kReuWriteAt` unless a later buffered design is measured. Check library
  declarations (`check-lib-declares.py`/`cc-build.py`) derive `LIB_FSREAD`,
  `LIB_FSWRITE` and `LIB_DIR` bits correctly, and include the lazy libraries in
  pool-budget checks only for tasks that actually use them.
- **Tests.** Add focused C/py65 coverage on a built REU image: read existing
  files, `fseek`/`ftell`/EOF; fixed-size create/write/reread; errors for missing
  files, read-only entries, writes past capacity, long names, no space and
  directory-as-file; and a regression check that a non-file C task gains no
  `libMask` bits, code bytes or pool pages.

---

## Verification checklist for every item

- [ ] `tools/verify-all.ps1` passes, including source/doc gates, builds, REU checks,
  generated doc facts, budget ratchet and cycle ceilings.
- [ ] New tests pass in `tests/py65` and all C tests stay green.
- [ ] VICE quick smoke passes; full smoke/goldens are updated only deliberately.
- [ ] `tools/gen-doc-facts.py -Check` and `tools/gen-file-tree.py -Check` pass.
- [ ] `tools/check-budgets.py` shows no unreviewed size/layout/ABI regression.
- [ ] Documentation describes only current state; no historical narration in code
  comments or docs.

---

## Remaining work from the Performance and Space plan

The Performance and Space plan closed on 2026-12-12 with every recommended item landed; it
lives outside the repo now (`Documents/GordonOSPlans/performance-and-space.md`). The three
below are the items it closed without starting that are still open. They keep the plan's
design notes, and their figures are read from the tree. They keep the plan's rule: **one at a time, and a box is
ticked only after the user has tested the item and said so.**

---

### R5. A build with runtime checks

- [ ] Implemented and tested.

**Effort:** Medium — the checks are small; finding their bytes is the work.

**Problem.** Kernel invariants are checked only at assembly time. A stack about to wrap, a
corrupted kernel zero-page byte or a pool bitmap that disagrees with the residency tables is
found only when something later misbehaves.

**What it solves.** Faster diagnosis during development, at no cost to the release build.

**How to implement.**
1. Use a new symbol, **not** `DEBUG`: the VS64-generated build already passes `-define
   DEBUG`. For example `GORDON_CHECKS`, passed by a `-Checks` switch on
   `tools/build-kernel.ps1` — both of its routes, the Ninja rule it rewrites and the direct
   KickAssembler command CI uses.
2. Under `.if (GORDON_CHECKS)`:
   - in `switchTask`'s save half: if the saved SP is below `$20`, report the task through
     the crash path ("stack nearly full");
   - on each tick: `curTask < totalTasks <= MAX_TASKS`, and `kbFocus` is `$FF` or a live
     slot; otherwise halt with a code in the border colour;
   - after every `dynFree`: the pool bitmap matches the residency and library tables (the
     same comparison `tools/vsf-pool-audit.py` makes from a snapshot).
3. `verify-map.ps1` runs the release build only; the checks build is for running, not for
   layout gating.

**Room today.** The checks wrap existing routines, so they need contiguous room in the chains
they sit in, not a pocket — and the largest run in the kernel is <!-- BEGIN GENERATED:kernel.largest_size -->8<!-- END GENERATED:kernel.largest_size --> B. The ~150-200 B has to
be found: a `.if`-guarded block in a free run reached by `jmp`, a checks build whose layout is
allowed to differ (its own outputs and its own symbol file, since nothing gates it), or both.

**Done when** a checks build boots, runs the usual session, and trips on a deliberately
broken invariant.

---


### F2. Persistence and clock on the Ultimate

- [ ] Implemented and tested.

**Effort:** Small to medium: two command options and a shared helper, **0 kernel bytes**. No
C64 Ultimate is available to the project, so the work is built on the firmware documentation
and tested against a mock; only a run on the hardware confirms it.

**Problem.** On the Ultimate, REU contents are lost at power-off unless the user saves the
REU from the Ultimate menu ([README "Persistence"](../README.md)). There is also no
real-time clock: `time` has to be set by hand.

**What the hardware offers.** The Ultimate Command Interface (UCI) is documented for every
product from the 1541 Ultimate-II to the Commodore 64 Ultimate
([core architecture](https://1541u-documentation.readthedocs.io/en/latest/uci/core_uci_architecture.html),
[DOS target](https://1541u-documentation.readthedocs.io/en/latest/uci/ultimate_dos_target.html),
[control target](https://1541u-documentation.readthedocs.io/en/latest/uci/control_target.html)).

- **Registers.** `$DF1B-$DF1F`, above the REU's `$DF00-$DF0A`; nothing in GordonOS uses
  `$DF1x`. The user turns the interface on in the Ultimate's settings ("Command Interface").
  - `$DF1C` write: control. Bit 0 push command, bit 1 data accepted, bit 2 abort, bit 3
    clear error.
  - `$DF1C` read: status. Bits 5:4 state (00 idle, 01 busy, 10 last data, 11 more data),
    bit 6 status available, bit 7 data available.
  - `$DF1D` write: command bytes. Read: identification, `$C9` (`$49` with the completion
    IRQ enabled), which is the presence probe. VICE does not emulate the UCI, so the probe
    fails there and the commands report that there is no interface.
  - `$DF1E` read: response data. `$DF1F` read: status text (`00,OK` and so on).
- **Handshake.** Write the command to `$DF1D` (first byte = target), set push, poll until
  the state leaves busy, read `$DF1E`/`$DF1F` while their flags are set, then write data
  accepted. A command or a response is at most 896 bytes.
- **Saving the REU.** The Ultimate's own processor reads REU memory and writes the file;
  the C64 only polls.
  - Control target: `$04 $09 <filename>` saves the whole REU to the file, as the menu's
    "Save REU Memory" does. The response is a 4-byte count; statuses include `84,REU NOT
    ENABLED` and `85,REU FILE CANNOT BE OPENED`.
  - DOS target: open with `$01 $02 $0E <filename>`, then `$01 $22 <addr:4> <len:4>` saves
    any range, then `$01 $03` closes. The top byte of the length is ignored, so the whole
    16 MB takes two calls.
- **The clock.** DOS target `$01 $26 $00` returns `yyyy/mm/dd hh:mm:ss` in ASCII (DOS
  target 1.2 or later). It reads the Ultimate's clock as set in its menu; whether the C64
  Ultimate keeps it with a battery or sets it from the network is not documented.

**Plan.** Everything goes in command tasks; the kernel has 10 bytes free and needs none of
this.

1. **A UCI helper** shared by both commands: probe, send, wait, read the response and the
   status, acknowledge. A busy wait yields, and a time limit turns a missing or stuck
   interface into an error message rather than a hang.
2. **`sync`** sends `$04 $09` with the preload image's path (default `/Usb0/REU.bin`,
   the README's path; an argument overrides it) and prints the status text.
   - **Consistency.** The save copies the REU as it stands, so no filesystem write may be
     in flight. `sync` holds the same serialisation the filesystem's writers use for the
     whole save, or refuses while one is running. The top banks (workspace, IPC, undo,
     malloc shadow) are saved too; boot already accepts an image saved from the menu with
     them in it.
   - **Time.** Writing 16 MB to USB is expected to take tens of seconds, so `sync` prints a
     line before it starts.
   - Saving only the used part with the DOS target is not planned: it needs REU Preload to
     accept a file shorter than 16 MB, which cannot be checked without the hardware, and it
     gains little because the volatile banks sit at the top.
3. **`time ult`** reads `$01 $26 $00` and hands the `hh:mm:ss` part to the same 24-hour
   path `time hhmmss` uses (00-23 to the TOD's 12-hour BCD with bit 7 = PM), which sets
   the clock through `kSetTime`. `boot.bat` gets a `time ult` line, which does nothing
   visible where there is no interface.

**Assumptions the code makes**, each to be confirmed on a C64 Ultimate:

- the interface is present when `$DF1D` reads `$C9` or `$49`, and works alongside the REU;
- the documented command bytes and response formats match the shipped firmware;
- `$04 $09` writes a file that REU Preload accepts, and the C64 can keep polling while it
  runs;
- the path `/Usb0/REU.bin` is how the firmware names the first USB drive;
- the clock text is local time.

**The TOD's 12 o'clock.** The TOD follows the 6526 datasheet (hours bit 7 = PM), but a
written hour 12 does not keep its flag: VICE stores 12 PM for both. `kSetTime` therefore
reaches either 12 o'clock by rollover from 11:59:59.9 ([lib-time.md](lib-time.md)), which
works whatever a real CIA does with a written 12; `tests/vice/time-ampm.py` covers it in
VICE, and a C64 Ultimate run confirms it on the hardware.

**Tests.** A py65 mock of `$DF1C-$DF1F` that answers the documented handshake, covering:
`sync` sends the expected bytes and reports a status; `time ult` converts sample times,
including 00:xx, 12:xx and 23:xx; both report "no command interface" when the probe fails;
a stuck busy state ends in the time-limit error.

**Done when** both commands pass the mock tests, and a run on a C64 Ultimate saves an image
that boots with the saved files and sets the clock at boot.

**References.** The Ultimate documentation this item is built on; it covers the products from
the 1541 Ultimate-II to the Commodore 64 Ultimate:

- [Core UCI Architecture](https://1541u-documentation.readthedocs.io/en/latest/uci/core_uci_architecture.html):
  the registers at `$DF1B-$DF1F`, the control and status bits, the handshake, the queue sizes
  and the targets, and the products the interface runs on.
- [Ultimate DOS Target](https://1541u-documentation.readthedocs.io/en/latest/uci/ultimate_dos_target.html):
  `OPEN_FILE`, `CLOSE_FILE`, `SAVE_REU` (`$22`), `LOAD_REU` (`$21`), `GET_TIME` (`$26`) and
  `SET_TIME` (`$27`), with their parameters, responses and the DOS versions that added them.
- [Control Target](https://1541u-documentation.readthedocs.io/en/latest/uci/control_target.html):
  `SAVE_REU` (`$04 $09`) and `LOAD_REU` (`$04 $08`) by filename, their statuses, and the
  commands that only the Ultimate 64 family and the Commodore 64 Ultimate have.
- [README "Persistence"](../README.md): saving the REU from the Ultimate menu, and the REU
  Preload settings that `sync` writes for.

---

### D3. Docs housekeeping

- [ ] Implemented and tested.

**Effort:** Small. Built; the box waits for the user's check.

- **bugs.md** holds the open bugs (#18, #37, #59) and a summary of them;
  **bugs-archive.md** holds every fixed entry with its heading unchanged, so numbers and
  anchors stay, and the references that name an archived bug point at it.
- **CHANGELOG.md** exists, started from the tag history, and `tools/check-version.py`
  keeps it (and both READMEs) quoting the string the kernel prints.
- **README.md** keeps the tour and the quick start; the source tree is
  [development.md](development.md) § *Source layout*, with a one-table summary left in
  the README, and the prerequisites point to development.md § 2 for the detail.

---

## Optimisation candidates (proposed, not in either list above)

> Candidates that are in neither the roadmap nor the closed plan's tail, kept separate so
> that choosing one disturbs neither list. Every figure is read from the built tree —
> `tools/verify-map.ps1` (kernel runs), `tools/check-pool-budget.ps1` (live footprints),
> `tools/measure-cycles.py` (cycles) and the code-size field of each `tasks-out/*.bin` —
> rather than recalled. O7 is done for the two tasks that gate the pool, O2 is partly
> landed (see the item), the rest are not, and none is in
> [Recommended order](#recommended-order) until one is chosen.

### O2. Shave one page off the libraries that gate the big tasks

- [ ] Partly implemented and tested — see below.

**Status:** `mouse.lib` is 251 B of code and **1 page**. `gfx.lib` is 6,314 B and **25 pages**:
the ellipse plotted through a byte-for-byte copy of the circle's pixel writer, which differed
only in the three scratch bytes it read, so the ellipse now writes the circle's bytes and calls
`gxCirclePix`, and the copy (251 B) is gone. To keep every routine's timing, `gxString` and
`gxFillMatrix` moved into that room and a pad keeps the flood fill and everything after it at
the offset within its page they had (an `.assert` pins it), so no taken branch or table read
crosses a page it did not. A py65 comparison of all 13 entries, hires and multicolour, on screen
and in the background (86 cases), draws identical bytes; none is a cycle slower, and the ellipse
is up to 540 cycles faster. `ipc.lib`, `overlay.lib` and `sid.lib` are unchanged. `string.lib` is 1,189 B and still **5 pages**: its `strcmp` was rewritten for
speed (the wildcard walk now costs a third of what it did) and then shaved back, so its page
is **165 B** away — see *What string.lib would still need* below.

**Where the value is.** `basic` and `musedit` both sit at 107 pages (margin 8) and
`prolog` at 112 (margin 3). `overlay.lib` is only 24 B above the 4-page boundary and is
held by `prolog`, `musedit`, `covl` and `ovltest`, so its page is the cheapest one that
frees a page for the two largest tasks (`prolog` 112 → 111, `musedit` 107 → 106).
`mouse.lib` and `gfx.lib` have already had their page shave; `gfx.lib`'s 86 B is the
remaining headroom in its 25th page, and another gfx page would need 170 B shed.
`basic` and `musedit` call nothing in `string.lib`, so its page would not help them; it
would give `prolog` 112 → 111, `edit` 78 → 77, `shell` 24 → 23, `del` 32 → 31, `dir`
27 → 26, `attrib` 25 → 24, `cstring` 18 → 17, `format` 15 → 14, `fsinfo` 11 → 10,
`pool` 10 → 9, `ps` 8 → 7 and `crash` 7 → 6.

**Effort:** Small per library; finding the bytes is the work.

**Problem and solution.** A library's footprint is its code rounded up to 256-byte pages.
Six are close enough to a boundary that a small shave frees a page for every task that
holds them:

| Library | Code | Pages | Shed to drop a page | Gains |
|---|---:|---:|---:|---|
| `mouse.lib` | 251 B | **1** | done | `musedit` 107, `grpaint` 68, `cmouse` 11, `mousetest` 8 |
| `gfx.lib` | 6,314 B | **25** | done | `basic` 107, `grpaint` 68, `bchdemo` 58, `hnydemo` 50, `cgfx` 36, `fpdemo` 35, `spirog` 32, `gfxdemo` 27 |
| `overlay.lib` | 1,048 B | 5 | **24 B** | `prolog` 112 → 111, `musedit` 107 → 106, `covl` 18 → 17, `ovltest` 11 → 10 |
| `string.lib` | 1,189 B | 5 | **165 B** | `prolog` 112 → 111, `edit` 78 → 77, `shell` 24 → 23, `del` 32 → 31, `dir` 27 → 26, `attrib` 25 → 24, `cstring` 18 → 17, `format` 15 → 14, `fsinfo` 11 → 10, `pool` 10 → 9, `ps` 8 → 7, `crash` 7 → 6 |
| `ipc.lib` | 1,132 B | 5 | **108 B** | `cipc` 16 → 15, `ipctest` 12 → 11 |
| `sid.lib` | 4,350 B | 17 | **254 B** | `musedit` 107 → 106, `bchdemo` 58 → 57, `gortris` 53 → 52, `hnydemo` 50 → 49, `grknoid` 49 → 48, `sidplay` 28 → 27, `csid` 29 → 28, `godzi` 26 → 25 |

`mouse.lib` is done: the per-task record is 3 bytes (flags, x, y), the sample parks the
button byte on the reader's own stack across the interrupts-on axis loop, and the merged
enable/disable shares one record-index tail. The code is 251 B and the old build's outputs
(A, C, `kArg+0..3`, both port registers, stack balance) are unchanged.

**What `string.lib` would still need.** Its 1,189 B sit **165 B** above the 4-page boundary.
Three things were already done while measuring: `byteToHex` formats through `nibbleToHex`
(its own 16-byte `hexChars` table is gone), `skipSpaces` has one exit tail, and `kReadString`
has one terminate tail shared by RETURN and the mode's request keys. What is left:

1. **An index-based wildcard walk** (~45 B). The walk keeps `kPtr`/`srcPtr` and moves them
   with 16-bit increments; holding `patIdx`/`nameIdx`/`starPatIdx`/`starNameIdx` in
   `kArg+2..+5` makes every advance and every backtrack a one-byte `inc`/`sta`. It costs
   about 3 cycles a character, because each access then needs its own `ldy`.
2. **One DEL path instead of two** (~19 B). The mid-line delete's shift-and-redraw already
   does what the end-of-line delete does when `readStrPos == readStrLen`; it is slower per
   keystroke, though, because the redraw walks the cursor into place from the line's start.
3. **A dispatch table for the cursor keys** (~38 B) instead of the eight-way compare chain,
   which needs an indirect `jmp` and so a zero-page pair the library may not own.

Even all three leave it about 60 B short, and item 3 is the risky one. The bigger lever is
the **suffix fast path** (`*.tsk`/`*.com` answered as a suffix compare): it is 84 B and it
is what took `dir /gordonos *.tsk` from 1,083 to 388 cycles, so the page and that fast path are
alternatives, not additions. Given what the page is worth (see *Where the value is*), the
fast path is the better half of the trade.

**The shell/`sid.lib` pairing.** A `musedit` play works by evicting the shell and taking its
**17-page** code block for `sid.lib`. A 16-page `sid.lib` still fits inside that block with
a page spare, so shrinking `sid.lib` is safe. Shrinking the **shell** to 16 pages while
`sid.lib` is 17 would remove the only 17-page run and break playback; the two must move
together, or `sid.lib` first.

**Done when** `check-pool-budget.ps1` shows the lower page counts and each affected task
runs, including a mono and a pair play.

### O4. A run-based `kPrintString`

- [ ] Implemented and tested.

**Effort:** Medium.

**Problem.** `printChar` costs **768 cycles**, of which `blitChar` is only **236**. The other
~530 is per-character prologue: `sei`/`cli`, cursor save/restore, the shadow check, the
`taskTextColor` reload, `surfDisplayed`, `eraseCursor`, the row-LUT cell address, the matrix
read-modify-write and `wrapClamp`. `kPrintString` has 120 call sites.

**What it buys.** A run loop can hoist all of that to once per string, increment the cell
pointer by 8 and the matrix pointer by 1, handle `col == 39` by calling the existing
`printChar` for that character, and fall back entirely for a background surface or an
enabled char shadow. The estimate is **15-20 % off bulk text** — `dir`, `type`, shell
messages and help text. This is not §8: there is no char mirror and no deferred
rasterising; semantics stay identical.

**How.** The loop needs roughly 100-150 B in one piece, and the largest free run is <!-- BEGIN GENERATED:kernel.largest_size -->8<!-- END GENERATED:kernel.largest_size --> B
(`nmi.inc` fills `$1BC3-$1C57`), so it waits for room: a relocation. Repoint the `kPrintString` entry at it. On any
slow condition, restore `cursorOn` and `jmp printString` so the existing routine finishes
the string. No bytes leave the ABI-pinned `$E11A` band.

**Done when** the `measure-cycles.py --only string` group shows the saving, screen output
is byte-identical for the existing test sessions, and the lowered ceilings are in
`tools/cycle-ceilings.json`.

### O7. The cheapest task page-sheds

- [ ] Implemented and tested. The two rows that gate the pool (`musedit`, `basic`) and `gortris` are done; the rest are optional.

**Status:** `musedit` (64 code pages; its five overlays and `overlay.lib` keep the footprint at 107 pages), `basic` (64 code pages, 16,237 B) and `gortris` (24 pages, 5,920 B: its move and turn routines share one tail jump to the piece draw, and its other call-then-return tails are jumps) have shed their page; `tests/vice/gortris-moves.py` plays it. The rows below lower only their own task's footprint and are open.

**Effort:** Small per task.

**What it buys.** A task's code is rounded up to a page, so a small shave can free one. The
exact `code − (pages−1)×256` figures today:

| Task | Code | Pages | Shed to drop a page |
|---|---:|---:|---:|
| `godzi` | 1,039 B | 5 | 15 B |
| `hnydemo` | 1,054 B | 5 | 30 B |
| `ticker` | 1,568 B | 7 | 32 B |
| `grpaint` | 7,747 B | 31 | 67 B |
| `edit` | 13,339 B | 53 | 27 B |
| `grview` | 577 B | 3 | 65 B |

None of these clears a placement that fails today; they lower a task's own
footprint.

**Done when** `check-pool-budget.ps1` and `ps` agree with the new page count and the task
still runs its own test session.

### O8. Optional, and larger

- **A per-task `surfDisplayed` cache.** `printChar`, `printGlyph`, `scrollScreen` and
  `paRoute` each recompute `surfDisplayed` (about 30-50 cycles per call). A
  per-task displayed byte would replace it with one compare, but it must be invalidated on
  every focus transfer, share/take, surface alloc/free, view switch and F-key path — a stale
  byte writes to the wrong surface. Worth it only if O4 is not enough.
- **One 3-byte cursor DMA.** The scheduler saves the cursor row/col (2 B) and `cursorOn`
  (1 B) in two transfers because the C64 side is not contiguous. Moving `cursorOn` beside
  `cursorState`, and updating its published alias and `string.lib`, turns them into one
  transfer and saves a DMA setup (~40 cycles) per direction on background-surface switches.
- **A `text.lib` cluster move.** `printGlyph`, `printCharAt`, `readRow`, `charAt`,
  `setCharShadow` and `kCursorAddr` are ~450-700 B of resident code whose only callers are
  tasks. Moving them as one library, with the four to six internals they need exported
  through the `$E107` vector headroom and a `$FFxx` pocket, frees more resident code than
  the tree has free today. It needs a `TASK_ABI` bump and an alias/assert sweep; see
  [kernel-to-lib-survey.md](kernel-to-lib-survey.md).

### O9. Directory high-water mark (further)

**Effort:** Medium, and a format decision.

`kReuFindFile` scans all 64 directory pages because the table has no high-water slot; a name
lookup that misses costs a full scan (~20 k cycles) even on an almost-empty filesystem. A
high-water entry index in slot 0, advanced on save and reclaimed by `compact`, would let a
miss stop early. It changes the directory format and both host tools:
`tools/reufs.py` and `tools/reufs-gui.py` must write the field, and `check-reu-fs.ps1` must
check it.

### O10. C compiler and runtime optimisation roadmap

- [ ] Ongoing roadmap; remaining candidates below are open.

**Where we are.** All 29 C tasks build with `-O -Oi -Os -Or --register-space 16`
and `["whole-program", "gos-stack-opt", "gos-peephole"]`; the measured totals are
**102,721 B** / 82,745 code / 6,247 fixups / 334 code pages, and `stdio.lib` is
1,530 B across 6 pages. The fork provides the differential fuzz harness, CFG-aware
branch folding and unreachable-block elimination, tail-return cleanup, broader
constant arithmetic, per-routine `.proc` segments and linker dead stripping, and
the `bench_text` real-task-like benchmark. `gos-peephole` includes unsigned/signed
constant division and remainder (2..255) through byte-wise unrolled helpers with
base-256 16-bit decomposition, inline constant local `+=`/`-=`, zero/fixed-offset
stack-helper peepholes, zero-extended `pushax` to `pusha0`, and fully unrolled
16x16 / four-way unrolled 8x16/8x8 runtime multiply loops. Current benchmarks:
`bench_long` **605,448** cycles, `bench_int` **1,739,775**, `bench_ctrl`
**309,026**, `bench_calls` **179,384**, `bench_mem` **42,850**, `bench_text`
**603,186**. Sprite demos (`csprdm1`/`csprdm2`) are unchanged; real tasks still
spend most cycles in kernel, REU, screen and library paths. `--gos-peephole`
stays off by default in the compiler; default output is unchanged. A task
drops a code page only when its body crosses a 256 B boundary.

**Candidates, most realistic first:**

1. **Basic-block/dataflow peephole optimizer (remaining).** Extend the current
   linear value/flag/register tracking conservatively across branch joins:
   eliminate dead stores to stack locals and ZP temporaries, redundant loads,
   `sta X; lda X` variants; add remaining constant-foldable division/modulo
   (constants >255 and wider 32-bit decompositions), shifts/bit tests,
   compare/branch folding, dead code after unconditional jumps and more
   tail-return/call cleanup. Effort: medium; risk: moderate around flags and
   stack page crossings. Expected: roughly 3-8% size/cycles on stack-heavy
   code, less on call-dominated tasks. Done when the benchmark basket and
   sim65/GOS tests improve without regressions and the changed task sizes are
   measured with `tools/measure-codegen.py`.
2. **High-level / interprocedural mid-end inside a task.** A task is essentially
   one translation unit, so local/global constant and copy propagation (SCCP),
   simple CSE/GVN, induction-variable strength reduction, loop-invariant
   hoisting, pointer-walk conversion, selective inlining of tiny static helpers,
   dead-parameter/return removal, general tail-call conversion and dead static
   function elimination are feasible without cross-unit LTO. Effort: medium;
   expected roughly 3-10% on helper/loop-heavy C, small on `printf`/library-heavy
   tasks. Needs a cost model so code growth is never silent.
3. **Runtime and shared-library work (remaining).** The multiply/divide
   helpers have been tuned; still open: move frequently used shims and runtime
   helpers that currently sit in every task's `clib.lib` into shared
   `stdio.lib` (all C tasks already carry `LIB_STDIO`), profile and tune the
   hand-written `printf`/`puts`/conversion/output paths, replace more generic
   cc65 helpers with GordonOS-specific assembly (string helpers, conversions),
   and batch screen output where kernel call overhead dominates. Text-heavy
   tasks (`setpath`, `alias`, `hex`, `grep`, `wc`, `sum`, `manual`, `more`) may
   gain the most speed; size gains are modest and `stdio.lib` is currently near
   its 6-page boundary, so measure the shared pool cost before moving members.
   Effort: low to medium per helper.
4. **Register allocation, calling convention and an optimizing backend.**
   cc65 is fundamentally stack-machine oriented: values are pushed, loaded from
   `c_sp` and popped. The largest ceiling comes from allocating locals and
   parameters to ZP/register storage across functions, a custom GordonOS
   register/fastcall ABI for leaf functions, more tail-call and return-value
   handling, and eventually a CFG/SSA-style middle end before 6502 code
   generation. Effort: high; changes ABI/runtime interactions and risks the
   tested C/runtime/library ecosystem. Expected in a good implementation:
   15-30% cycles and 10-20% size on numeric/loop-heavy code. Defer until a
   compute-heavy C workload justifies the backend work.
5. **A literal two-pass compiler is not the lever.** cc65 is already
   multi-stage (parse and constant fold, code-segment generation, optimizer
   passes, assembly/link); a second syntax pass alone buys little without an
   optimizing middle/back end. Rewriting the backend or adopting a different
   6502 compiler would be months-scale and would have to reproduce the `gos`
   target, `ld65 -t gos` direct output, runtime ABI, fixups, overlays and every
   C/runtime test.
6. **C runtime/library granularity follow-ups (require ABI/Kernel changes or
   more source splitting).**
   - **`stdio.lib` granularity — now possible with ABI v10.** Lib 14 currently
     bundles `printf`, `puts`, `malloc`/`free`, charset converters, `gos_sys`
     and the screen-name helper into a 6-page image; any stdio reference loads
     all eight entries. ABI v10 provides ids 16-23 as reserved descriptor slots,
     so splitting can assign a reserved id and regroup existing call rows without
     consuming new call indices. Evaluate: a printf-only shared lib with small
     helpers linked from symbol-granular `clib.lib`, or several C runtime
     sub-libraries (`printf`, heap, charset/name helpers). Also reconsider
     retiring `stdio.lib` in favour of local symbol-granular linking; the
     local-runtime approach grew task binaries by about 40 KB for about 31 live
     pool pages saved, so weigh that against the shared-image cost.
   - **Finish per-routine granularity for fallthrough/ABI-coupled runtime.**
     Split `popax`/`incsp2`, the alternate-entry groups
     (`push0`/`pusha0`/`pushax`, `pushw0sp`/`pushwysp`, `stax0sp`/`staxysp`,
     `addeq0sp`/`addeqysp`), the unqualified thread spawn core/child-entry
     tables in `thread.s`, and shared `fphelpers.s` helpers (`tosfbin`,
     `tosfcmp`, `gosf_pack`, `tosf_left_finish`) into independently droppable
     objects/segments (for example with jump thunks or separate source files).
   - **Per-function data/RODATA granularity.** Unused functions' string
     literals and file-scope `RODATA`/`DATA`/`BSS` blocks in the same
     translation unit can remain grouped even when the routines that use them
     are dropped; consider per-function data sections or data-level GC.
   - **Linker GC custom-root coverage.** Add config-driven roots (constructors/
     `ONCE`, custom entry segments) so `--gc-root` is only needed for unusual
     overlays; ignore unresolved imports that occur only in dropped segments;
     preserve original function ordering where segment ordering changes branch
     distances/cycles.
   - **Runtime shared-library (`stdio.lib`) split** also needs regenerated
     kernel library tables/task headers/tests and measurement of per-task
     binary/live-pool/REU effects for minimal consumers (`puts`-only,
     `malloc`-only, `gos_sys`-only) and `printf` users.

**Measurement first.** Before choosing the next tier, profile the largest C
tasks (`setpath`, `alias`, `hex`, `cfp`, `cfs`, `grep`, `csprdm1`) under py65
for instruction mix and time split between stack traffic, arithmetic, library
calls and kernel/output calls, and compare that with the synthetic benchmarks.
Use `tools/measure-codegen.py` for sizes and cycles, and check 256 B page
margins before claiming size wins.

### Considered and rejected for these candidates

- **A glyph cache in C64 RAM.** A cache hit is a CPU copy (`blitGlyphFb`, 217 cycles) against
  the DMA path (`blitChar`, 236), so it saves ~20 cycles a character for 512 B that could be
  two pool pages.
- **Chunking scroll or `clearScreen` to shorten the `sei` window.** A display switch could
  land between pieces unless a deferral flag is added; the row-offset/char-cache design is
  the sanctioned fix for the same cost.
- **Moving `gfx.lib`'s 831-byte scratch out of the kernel.** It would cost four library
  pages, against `basic`'s margin of ten.
- **Removing the four zero-call API entries** (`kCursorAddr`, `kDynFree`, `kLibHold`,
  `kSpriteCollide`). At most ~50 B, at the cost of published API.
- **Skipping the sleep scan or an ALIVE bitmask.** The counter is fragile state across eight
  transitions; `findNextAlive`'s 433-cycle worst case is the sparse case only.
- **A tighter fixup loop in the loader.** Indexing each chunk with Y and keeping the code
  base in a second pointer would take the loop from ~90 to ~55 cycles a fixup, about 70 ms
  off `musedit`'s load. The loader block has no free byte, so the rewrite would likely
  take resident kernel bytes, and a once-per-load saving nobody notices is not worth them.
- **`musedit`'s player windows on demand.** Allocating the player's six `kMalloc` pages only
  while a tune plays would lower `musedit`'s resting footprint from 107 to 101 pages, but a
  play can start at any moment and takes them back, so nothing else could count on those
  pages while `musedit` is resident. Its five overlays are where its code growth now goes.
- **Removing the loader's per-fixup bounds check.** It saves ~25 ms on `musedit`'s 1,416
  fixups but drops validation of the one input the loader cannot trust.

---

## Recommended order

Ranked by what it costs today against what it buys — not by ambition. The list mixes the
roadmap's own numbering with the items carried over from the closed plan, which is why
the ids do not sort.

| Priority | Idea | Cost today | Why |
|---|---|---|---|
| **1** | Char cache (§8) | hidden-surface scrollback is built; the rotation, dirty mask and rasteriser are ~200 B, stage 2 needs a flush-rule decision | A hidden scroll becomes a row-offset bump, read-back stops needing arming, stage 2 is the bulk-output speedup |
| **2** | Signals (§2) | 20 B of state + ~60 B handler, plus a test in `switchTask` | Only pays off once something can block for a long time (§4) |
| **3** | Blocking I/O (§4) | a state value and a test fit the 29 B run; the idle task and the drivers do not | The enabler for §3 and for §2's interruptible waits, and the end of `kWaitKey`'s yield-and-rescan wait |
| **4** | Runtime checks (R5) | ~150-200 B, contiguous | The biggest robustness win, and the one that needs a layout of its own; it waits until the rest of the list has settled the map |
| **5** | Stream abstraction (§3) | needs §4, a per-task table and a pipe buffer in REU | Pipelines, and a child's output becoming capturable |
| **6** | REU filesystem directory follow-ups (§10) | duplicate basenames/path-aware loader, traversal handle, recursive copy/`dir /s`, larger capacity and long names; `dir.lib` has 36 B headroom | Per-folder names, a traversal cursor and tree operations; the entry table stays at 512 slots unless a separate format project enlarges it |
| **7** | Ultimate persistence and clock (F2) | 0 kernel bytes; command tasks and a mock-tested UCI helper | Two long-standing gaps; the Command Interface documents both, and only a run on a C64 Ultimate confirms them |
| **8** | RAM disk (§7) | needs §5 | A sector cache for a filesystem that does not exist yet |
| **9** | File system, IEC/Disk (§5) | a library, no kernel space — but the tick must be masked across every transfer | Only matters on real hardware with a 1541; the REU filesystem is what ships, and it is already RAM |
| **10** | Floating point in GordonProlog (§11) | 0 kernel bytes, one page of Prolog's pool margin, ~4.5 KB more `prolog.ovl` | Floats for the language, without giving up any limit; the work is getting floats through the reader and writer across the piece boundary |
| **11** | A deeper `edit` history (§9) | 0 kernel bytes; more REU stack files or an eviction pass | Undo and redo are built; this keeps history across a step bigger than 32 KB |
| **12** | Standard C stdio file I/O over the REU filesystem (§13) | task-local adapter; read-only is small, writes need an explicit fixed-size create API and deviations; no kernel/ABI change | Gives C tasks the standard file API; read-only first, then fixed-size writes mapped honestly to the REU FS |
| **13** | Content, demos, BASIC/Prolog and assets (§12) | none — task/data level, low risk | Adds games, samples and assets without touching the kernel |
| **14** | Docs housekeeping (D3) | none | Last, so it covers everything the other items changed |

Nothing in [Optimisation candidates](#optimisation-candidates-proposed-not-in-either-list-above)
is in this ranking until one is chosen.

Crash protection is not ranked: its reachable half — a `BRK` kills, reports and tears the
task down ([limitations.md](limitations.md)) — has shipped, and what remains needs an MMU.
Boot also refuses an REU smaller than 16 MB.

Two sequencing facts worth keeping in mind. **Library calls no longer need the scan-table
relocation** — <!-- BEGIN GENERATED:lib.calls_free -->11<!-- END GENERATED:lib.calls_free --> of `LIB_CALLS`'s <!-- BEGIN GENERATED:lib.calls_capacity -->84<!-- END GENERATED:lib.calls_capacity --> indices are free, so a new call is one entry plus one
byte in each table. And **anything that grows the core band in two places** (`irq.inc` for
§2, `switchTask` for §4) is competing for the same 29 B run, so those changes
are best done one at a time, each verified with `tools/verify-map.ps1` before the next.
