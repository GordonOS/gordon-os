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

## The room a change has

Every item below is bounded by the same numbers, and they are what separates
"possible" from "a project". All of them are read out of the built tree by the
gate scripts (`tools/verify-map.ps1`, `tools/check-pool-budget.ps1` and the task
build) rather than recalled; [kernel-fragmentation.md](kernel-fragmentation.md)
holds the pocket-by-pocket survey these figures come from.

| Budget | Today | What it means |
|---|---|---|
| Kernel free runs | **330 B across 35 pockets** ([kernel-fragmentation.md](kernel-fragmentation.md)), plus 69 B of band spares usable in place (O12) | the largest are **62 B** at `$1758-$1795`, 42 B at `$0A76-$0A9F`, 31 B at `$527F-$529D` and 29 B at `$0F6D-$0F89` — there is no long run |
| Kernel core part 1 growth | **29 B** at `$0F6D-$0F89` | it was 224 B before S3 and S2; a core change of any size now needs a relocation, or a `jmp` into a free run elsewhere |
| Core headroom | **7 B** after `$13CD` | treat as zero: a core change larger than it needs a relocation |
| Syscall table | 14 slots, **8 and 9 inert** | a new call costs 2 B of table plus ~80 B of handler (`sysExit` is the scale) |
| `LIB_CALLS` | **54 of 84 used** | a new call is one entry plus one byte in each table — indices 54-83 are free, so nothing has to be relocated first |
| Pool | 115 pages: `basic` **106** (margin 9), `musedit` **109** (margin 6) | a few KB of task or library *data* is affordable; a KB-scale ring is not |
| Task code | `basic` 16,127 B (**1 B** before a 64th page), `musedit` 18,147 B (**29 B** before a 72nd page) | the pool has pages spare, the two big binaries have none: a feature in either is a page that is not there |
| REU | banks 248-255 all allocated | the per-slot **4 KB workspace** is the free home for a big per-task buffer, so "where does it live" is no longer a design question |

**Cost at a glance.** "Fits" means the code lands in a free run without moving a
pinned address — and today that means **62 B or less**, reached by `jmp`.

| Item | Needs | Fits today? | Buys |
|---|---|---|---|
| **§9 `edit` undo/redo** | ~400 B of `edit` code and ~12 B of instance fields; **0 kernel bytes** | yes — `edit` has margin 31 pool pages | the last editor without history gets it |
| **§1 IPC wakeup** | (a) a semaphore handshake: syscalls 10/11 exist and release on death — **~40 B of library code, 0 kernel**; (b) or a real `SYS_RECV` plus a wait list — 2 B of table and ~130 B of handler | (a) yes; (b) no longer fits one run | a consumer that blocks instead of polling |
| **§6 crash protection** | **shipped** — `irqHandler` gates the `BRK` path and the task dies through `sysKill`; what is left (a wild `JMP` or store) needs an MMU | not a budget question | a `BRK` is a defined task abort with the slot, the address and the teardown (see the caveats in the section) |
| **§8 char cache** | the 1 KB mirror already exists in bank 0, so nothing new is allocated; the cost is the integration — `printChar`/`wrapClamp` sit in the `$E11A` band pinned by 25 ABI asserts — plus ~200 B for the rasteriser, dirty mask and rotation | bytes yes, but not contiguously | stage 1: a hidden surface keeps scrollback and read-back stops being opt-in; stage 2: bulk output stops paying a pixel blit per character |
| **§2 signals** | a pending byte per task, a syscall on slot 8 or 9 (~60 B), and a test in the yield/sleep path | one run short of the largest pocket | only pays off once something can block for a long time (§4) |
| **§4 blocking I/O** | a `BLOCKED` state in `switchTask`/`taskState` plus a device table — and `findNextAlive` warm-reboots when no task is eligible, so it needs a guaranteed-runnable fallback | the state machine does; the idle task and drivers do not | the enabler for §3, and the end of `kWaitKey`'s yield-and-rescan wait |
| **§3 streams** | a per-task stream table, `read`/`write` syscalls, a pipe buffer in REU, a device vtable | no — a project | pipelines, and a child's output becoming capturable at all |
| **§10 FS directories** | a path parser (~120 B) behind a new call index in `fsread.lib` and a change to **every** consumer, host tool included; one global traversal handle | the call index is free; the 120 B walker is not one run | a traversal cursor, then nesting — not more files (the table is fixed at 512 slots) |
| **§5 IEC disk**, **§7 sector cache** | cycle-exact bit-banging in a library; **the 60 Hz tick has to be masked across a transfer**, so multitasking stops for tens of ms per sector | bytes yes; untestable in this harness | only matters on real hardware with a 1541. §7 is blocked on §5 — the shipping filesystem is already RAM |
| **§11 C compiler** | a cc65 retarget: KERNAL-free runtime, relinkable image, libc subset | no | a project |
| **P2 constant tables** | **done for `basic`** (65 → 63 code pages); `musedit` has no cold table near its 227 B | task code only | `basic`'s two pages |
| **C3 headless VICE** | no kernel bytes; a golden-image comparison and a workflow | yes | an end-to-end regression check that can run nightly |
| **D1 VICE symbols** | a build flag and a `-moncommands` file; **0 kernel bytes** | yes | breakpoints and disassembly by name |
| **D2 new-task scaffold** | a host script only | yes | a task that builds, seeds and runs from one command |
| **R4 REU size check** | **shipped** — in the 100 B of the old, uncalled `reuDetectSize`; 0 new kernel bytes | not a budget question | boot stops with a message on a small REU instead of corrupting it |
| **R5 runtime checks** | ~150-200 B, contiguous in the chains it wraps | no — this is why it is still open | kernel invariants caught at run time, in a build that costs the release nothing |
| **P1 overlays** | a header field and task-side code through `fsread.lib`; **0 kernel bytes** ([plan](plans/overlays.md)) | yes — task code only | a few code pages for each big task: an estimated ~2-7 for `basic`, ~4-5 for `musedit` |
| **F2 Ultimate** | investigate the Command Interface first | n/a | persistence and a real-time clock |
| **D3 docs housekeeping** | none | yes | docs that stay readable |

---

## Roadmap

### 1. SEND/RECEIVE IPC — the missing half

**Effort:** Low for the wiring (task-side), Medium for a real wakeup (the design is the
blocker, not the bytes)

**Want.** Three things the primitive does not have: a mutex inside the library, a way for a
pair to *own* a channel, and a consumer that blocks instead of polling.

**What already ships** ([lib-ipc.md](lib-ipc.md), calls 33/34):

- **Byte channels**, four of them (`X` = 0-3): 128-byte rings in the library's own data,
  127 usable slots (one stays empty so full and empty differ), single-producer /
  single-consumer. `kIpcPost` blocks while the ring is full — by `SYS_SLEEP`, one tick at a
  time — and `kIpcPick` never blocks (carry set on empty).
- **Block channels**, four of them (`X` = `$80`-`$83`): 64 frames of 256 bytes in REU bank
  250 (`REU_IPC_BASE`, `$FA0000`), one DMA per message. The length lives in the library's
  `ipcBlkLen` array, not in a frame header, and a zero-length post is rejected.
- **Kernel semaphores**: four (`MAX_SEMAPHORES`), `semCount` at `$E120` and `semOwner` at
  `$E124`, with the death release in `sysExit`'s `seClean` and `sysKill`'s `skDeadSem` scan.
- `ipc.lib` owns `LIB_CALL` entries 33 and 34; `LIB_CALLS` is 84 wide with 30 free.

**What is missing.**

1. **A semaphore in the library.** The kernel's four cover a mutex between two tasks, but a
   semaphore living in `ipc.lib` would remove the last kernel dependency — and it needs a
   death story the kernel's scan cannot provide, because that scan only knows its own tables.
2. **Allocation and ownership.** Four channels of each kind are fixed and anonymous: a pair
   cannot claim one, and the kernel cannot tell when an owner dies.
3. **A wakeup.** `kIpcPick` never blocks on purpose (a dead producer must not strand a
   consumer), so a consumer polls — up to a tick of latency per message.

**What it buys.** Removes the tick of latency per message, and — more useful — turns "is
there a message" from a poll into a wait, which is what §3 needs to build on.

**Caveats.**

- The **death release is narrower than it looks**: it reclaims an *exhausted mutex* held by a
  dying task, not a partially consumed count. A library semaphore that copies that rule
  inherits the same hole, and a pair cannot repair it without the kernel.
- A `SYS_RECV` needs a **death sweep of its wait list** — the same "a missing parent is not
  proof of safety" problem `childGate` already solves for thread children.
- `LIB_CALLS` has 30 free indices, so a library semaphore can have its own call entry rather
  than hide behind a *dispatching* one (the `kFpCall` shape): one row per table, nothing moves.
- Only `ipctest` uses block channels. Two consumers worth wiring before any design change —
  `grview` taking a picture straight from the task that made it, and `musedit`'s player
  taking its tune over a channel instead of paging its `.wrk` file — are task-side changes
  and would prove the frame API before §3 leans on it.

**Room today.** ~40 B inside `ipc.lib`'s own pool pages for the handshake (zero kernel
bytes); a real `SYS_RECV` is 2 B of table on slot 8 or 9 plus ~130 B of handler, which
does not fit one run today (330 B in total, 62 B in the largest) and would need a
relocation to place.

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
  it is all the room there is, and §4 and §6 want the same bytes.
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
  `basic` has nine pool pages spare. The slot's 4 KB workspace (or a bank like the IPC frames) is the only
  affordable home, which means a pipe is a DMA per refill, not a ring in RAM.
- **The shell cannot hold it.** Its instance buffer is 174 B and fully used (line buffer plus
  the task header fields), so stream handles are kernel state or nothing.
- **A global handle is a trap the FS already demonstrates**: one `kReadString` buffer, one
  directory buffer, and two tasks that want them at once have to take turns. A stream layer
  that repeats that pattern is not worth building.
- `LIB_CALLS` has 30 free indices, so a stream API can take one of them; a *single*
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
- A per-task device table has nowhere to live: the shell's instance is 174 B and full, and
  `basic` has nine pool pages spare.
- §2 (interruptible waits) and §6 (the crash hook) both want the same bytes as this item's
  `switchTask` change — the 29 B run after core part 1 — so they have to be sequenced, not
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
- the filesystem libraries (`fsread.lib` 413 B + `fswrite.lib` 2 005 B, 10 pool pages
  together) are the model for where a driver *would* live: a lazy library. But a driver that runs with the scheduler stopped is nothing like the existing
  libraries, none of which touch interrupt state.

**Room today.** A library, so the pool pays 10-20 pages and the kernel pays nothing except
the SEI window's consequences. The bytes are not the problem; the timing is.

---

### 6. Crash Protection

> **Implemented (the `BRK` half).** `irqHandler` tests the pushed B flag; `irqBrk`
> (`src/kernel/irq.inc`) records the slot and the address of the `BRK` in
> `crashSlot`/`crashPcLo`/`crashPcHi` (`$4010-$4012`, published to tasks) and kills the
> task through `sysKill`; the shell prints `task N crashed at $XXXX` after the next
> command. The caveats below still stand: a wild jump or store is not caught. The text
> below is the design as it was written.

**Effort:** Low, once the premise is corrected

**Want.** A fault in one task should kill that task, not the machine.

**What actually happens today.** `irqHandler` opens with `cld` and saves the registers; it
tests neither the pushed status register nor the B flag. The vector a `BRK` takes is the IRQ
vector, so a `BRK` runs the ordinary tick path and the task is resumed through `RTI` with no
abort at all — there is no crash, and no diagnosis either. So the item is not "stop the
machine dying": it is "give a task a defined way to die".

**What it buys.** `BRK` becomes a task abort — an assert/panic instruction an assembly task
can execute deliberately — routed into `sysExit`/`sysKill`'s existing teardown so the slot,
its surfaces, its pages and its child threads are reclaimed. It is also the only fault a 6510
lets the kernel see at all. That is worth having: "load a new task, watch it wedge, want to
kill it" is daily work in this tree.

**Caveats.**

- **A wild `JMP`, a wild store, or a stack overflow remains undetectable** — there is no MMU
  and no guard page. Reading a rogue pointer never faults here; it silently corrupts whatever
  it lands on, and the crash surfaces somewhere else entirely.
- A `BRK` cannot be told apart from *executed data that happens to be `$00`* — the same
  instruction. The distinction is diagnostic, not structural: the register dump at the moment
  of the BRK is the only evidence of which happened.
- The handler must **not** run the ordinary tick when it decides the interrupt was a `BRK`,
  or a task that panics in a loop doubles the tick rate and starves everything.
- It is not a supervisor: a task that corrupts kernel data (or another task's slot) cannot be
  caught by anything the 6502 offers.

**Room today.** ~40 B at `irqHandler`'s entry plus a route into the teardown — it fits the
42 B or 62 B run, which a `jmp` reaches from the IRQ.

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

**Effort:** Medium for the correctness half (stage 1), Medium-Hard for the speed half (stage 2)
— designed, not built

**Want.** Two separate things, which need two different mechanisms:

1. **Scrollback for a hidden text surface.** A non-displayed surface does not scroll —
   `wrapClamp` clamps the cursor at the region bottom and skips `scrollScreen` when
   `surfDisplayed` is false — so a background `dir` or `type` keeps overwriting row 24 and
   loses everything above it.
2. **Bulk output whose cost follows the screen, not the volume printed.** Every printed
   character costs a font-glyph REU DMA (`fontGlyph`, 8 B) plus an 8-byte blit — to the
   framebuffer when displayed, to the REU slot when hidden (`blitCharSlot`) — plus the video
   matrix nibble. A scroll moves ~8.4 KB through `REU_BOUNCE` (24 × 320 pixels + 24 × 40
   matrix). 100 lines of `dir` is ~4 000 characters + 100 scrolls ≈ 5 M cycles ≈ 5 s at 1 MHz.

**What already ships.** The 1 KB per-surface char mirror exists, and it is the half that is
hard to get right: `kSetCharShadow` (opt-in), 1 KB per surface at
`SHADOW_BASE + gfxSlot × $400` in bank 0, `taskShadowHi` cached per task, mirrored by
`pcShadowChar` from `printChar`/`clearScreen`/`scrollScreen`, read back through `kCharAt` and
`kReadRow`, blanked for a fresh slot by `allocScreen` and surviving pool eviction. So the job
is not "add a cache"; it is "promote the mirror to the text model, and stop doing pixel work
for text that is about to scroll away".

**What is missing.**

- The mirror is **opt-in and a side effect**: `printChar` still blits pixels on every
  character, so a hidden surface pays full pixel cost and still cannot scroll, and a task
  restored from eviction must call `kSetCharShadow(1)` again or read-back silently degrades to
  `$20`.
- **No dirty tracking**: nothing can say "this row needs rasterising", and `pcShadowScroll`
  moves R × 40 bytes through scratch RAM on every scroll.
- **No rasteriser**: nothing draws a row *from* the cache into a slot.

**Shape — stage 1 (correctness).**

- The mirror becomes **unconditional** for text surfaces: the flag and its re-arm discipline go
  away, and `kCharAt`/`kReadRow` become exact on every text surface.
- **Dirty mask**: 25 bits plus a row offset per surface, bits set by `printChar`, all set by
  `clearScreen` and by any scroll. Marking every row dirty on a scroll costs nothing extra,
  because a rasterise is at most 25 rows.
- **Scroll is a rotation** for a hidden surface: the row offset advances instead of moving
  bytes, so `wrapClamp` loses its `surfDisplayed` test.
- **Rasterise on switch**: save the outgoing slot, rasterise the incoming surface's dirty rows
  into its slot with `blitCharSlot`, then load the slot (~80-120 B of kernel code).
- Result: hidden scrollback works and read-back is universal. The *displayed* path is
  untouched, so `dir` speed is unchanged — this stage buys correctness, not speed.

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
  commit. Outside the band the tree holds 330 B across 35 pockets, and the `$ECDC` code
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

**Effort:** Hard (designed, not built — a first engine is parked on the `edit-undo` branch, see *Status*)

**Want.** Undo and redo in `edit.tsk` ([edit.md](edit.md)) covering every mutation — typing,
overtype, backspace, RETURN split/join, the line cascade, insert/delete line, paste, cut and
clear — with "a new edit after an undo discards the redo tail" and a "nothing to undo" report
at the oldest slot. Three requirements decide the model:

1. **The cursor comes back to the change.** An undo of an insert leaves the cursor where the
   inserted text began, an undo of a delete leaves it after the reinserted text, and a redo
   mirrors it.
2. **A run of typing is one step.** Typing `hello` and undoing removes the whole word, not one
   character. The run ends when the next edit does not continue the previous one — a cursor
   move, a mode change, RETURN, a block operation, a backspace.
3. **A block operation is one step**, however big: paste of a 200-character clipboard, cut of a
   marked range, delete of many lines. Nothing may cap an undo step at a fixed record size.

**How the established editors do it.** *(sources at the end)*

- Runs are coalesced by **position adjacency**, not by a timer. Wine's Win32 EDIT control — the
  model behind Notepad — extends an insert run when the new insert sits at `undo_position` or at
  `undo_position + undo_insert_count`, and extends a delete backwards (backspace) or forwards
  (delete) from the end of the saved buffer. Scintilla coalesces an insert at `prevPos + prevLen`
  and a one- or two-character remove adjacent to the previous one. VS Code closes a "Typing"
  stack element as soon as the next operation is not typing; Emacs closes a change group at each
  key sequence but amalgamates consecutive `self-insert-command`; Vim makes one typed command one
  block.
- **Cursor after undo** has two schools. *Derived*: Scintilla computes the caret from the action
  it just reversed (insert undo → start of the removed range, remove undo → end of the
  reinserted text) and stores nothing. *Stored*: VS Code keeps before/after cursor state per
  stack element, Vim stores `uh_cursor` in its undo header. The derived rule costs no bytes and
  already satisfies requirement 1, so it is the one to take.
- **Record format**: delta records are the norm — Scintilla `{type, position, length,
  mayCoalesce}` over a separate scrap stack, VS Code `TextChange(oldPos, oldText, newPos,
  newText)`, Emacs `(beg . end)` for inserted and `(text . position)` for deleted text. Vim is
  the outlier that saves whole-line images. A block is simply a larger delta inside one group,
  and a compound action (a replace, an auto-indent with its newline) is several deltas in one
  group.
- **Growth**: Emacs and Vim evict whole groups; Scintilla and VS Code showed no depth cap in the
  code read.

**Chosen model: a delta log in the slot's 4 KB REU workspace, coalesced per action.** Two models
were weighed:

| Model | Code | Storage per action | Depth in 4 KB | Where it fails |
|---|---|---|---|---|
| Swap snapshot of the used records | no inverse logic at all | `41 × ED_LINES + 6`: 416 B for a ten-line file, 7 878 B for a full one | 9 steps small, **0 for a full document** | a 192-line document does not fit, so undo would be missing exactly when it is wanted |
| **Delta log** (chosen) | one inverse per record kind | `6 + n`; a typing run grows one record in place | ~500 single-character steps, a 200-char paste in 206 B | every inverse is a case to get right |

The snapshot is the simpler machine and would win if the workspace were 32 KB. It is not: 4 KB
holds less than one full document, and a *per-slot* budget is what keeps two `edit` instances
from sharing a history. The delta log is what every serious editor uses for the same reason —
storage proportional to the *change*, not to the document.

**Shape**

- **Record.** `kind` (bit 7 = "this record starts a new action", bits 0-2 = the kind), `prev`
  (2 B, the previous record's offset — the back link that makes a reverse walk one read), `line`,
  `col`, `len`, then `len` payload bytes. Six header bytes; `len` ≤ 255, so a longer span chains
  records inside the same action.
- **Kinds.** `INS_TEXT` (payload = the characters that appeared), `DEL_TEXT` (payload = the
  characters that went), `INS_LINE`, `DEL_LINE` (payload = the 41-byte record that went), `SPLIT`
  and `JOIN` (line structure only). Each inverts exactly.
- **Where the hooks go.** Every mutation funnels through `edInsChar`, `edDelChar`, `edReturn`,
  `edInsLine`/`edInsNoGrow`, `edDelLine` and the cascade helpers `edCascadeStep`/`edInsCascLp`;
  paste, cut and clear are built from those. A hook runs *before* the primitive writes and
  records the bytes about to be lost — which is why the lossy sites (`edCascDelDone`'s roll-off,
  `edInsOverflow`'s overwritten tail character) need no special case: their character is in a
  `DEL_TEXT` payload like any other.
- **Coalescing.** A record is appended unless the previous one is the same kind, its action is
  still open, no non-typing key has arrived since, and the new edit continues it — for `INS_TEXT`
  the same line with `col == prev col + prev len`, for `DEL_TEXT` the backspace (same `col`,
  payload grows leftwards) or delete (same `col`, payload grows rightwards) adjacency. Continuing
  a run *appends to the payload in place* (one byte at `record + 6 + len`, then bump `len`), so a
  typed word costs one record plus one byte per character.
- **Cursor policy.** Derived, stored nowhere: undo of `INS_TEXT` → `(line, col)`; undo of
  `DEL_TEXT` → `(line, col + len)`; redo mirrors. The line kinds leave the cursor on the affected
  line at the recorded column.
- **Undo / redo.** `UPOS` walks the action boundaries; the *first* record of an action carries
  bit 7, and an action's records are applied in **reverse** so a `SPLIT`'s halves are rejoined
  before the text that moved is written back. A new edit winds `UPOS` back to the action start,
  which is the redo tail falling away.
- **Instance fields.** ~12 B: `ULAST` (2, the most recent record's offset), `UPOS` (2, the undo
  position), `UTOP` (2, the append offset), `UREC` (2), `UHDR` (2), and the `UGRP`/`UREST`/`UDIR`
  guards. `edit`'s `data_size` is 208 in the tree (its fields end at 207); the parked engine's
  fields run 208-222 and raise it to 223 on the `edit-undo` branch.
- **Overflow.** When a record will not fit, the whole history is dropped at an action boundary and
  the next undo reports "no history". Evicting the oldest action instead needs a compaction pass
  through the bounce buffer, and is a later refinement.
- **Clear.** `edClear` frees every chunk, so it is a new document rather than an edit: it resets
  the history and is documented as not undoable. Making it undoable needs ~9 KB of `DEL_LINE`
  records.
- **Not in history.** The clipboard stays outside it — "undo a cut, then paste" duplicates text,
  as it does on Windows.

**Traps.** A restore must not log itself (one guard byte checked by every hook). `ED_MOD` is set
by an undo, not restored. A restore can need *more* chunks than exist (undoing a big delete), so
it grows chunks first and reports "no room" rather than leaving half a document. `ED_SIZE` cannot
be maintained incrementally across a restore; it is recounted from the line lengths, plus the
`2 × ED_LINES` the status bar adds for the CR+NUL pairs.

**Room today:** 0 kernel bytes. The engine is `edit`'s own code — `edit` sits at 84 of the
pool's 115 pages, **margin 31**, so a few KB of code is affordable; the log is the per-slot 4 KB workspace `grpaint` and `musedit` already use, and the
bindings are two free screencodes.

**Prerequisites — both were live bugs the first engine exposed.**

- **The workspace bank byte.** `REU_WS_BASE` is `$F80000`, and `<`/`>` take bytes of the *low 16
  bits*, so `#>REU_WS_BASE` assembles to `$00`, not `$F8`. Every workspace DMA — this feature,
  `musedit`'s undo stack, `grpaint`'s band and the kernel's `clearSlotWorkspace` — was aimed at
  **bank 0**, over the stack images, char shadows and ZP shadows. `REU_WS_BANK =
  REU_WS_BASE >> 16` in `kernel-shared.inc`, with two asserts, and the five sites now load it;
  on the branch, `ED_UBANK` reads `$F8` (verified in VICE).
- **`edit`'s `data_size`.** The tree's header declares 208 B and its fields end at 207
  (`ED_PAD`). The parked engine's 15 fields run 208-222; on the `edit-undo` branch,
  `ED_DATA_SIZE = 223` sits beside the header in `edit.asm`, and the body asserts its fields
  fit inside it.

**Status — parked.** What the branch carries, and what it does.

- **Written** (`src/tasks/dynamic/edit.inc`): an engine of ~272 B — 15 instance fields (208-222),
  seven mutation hooks, STOP+U (`$15`) / STOP+R (`$12`) bindings, `edUInit`/`edUClose`/
  `edUApply`/`edUUndo`/`edURedo`/`edUSize`. Its storage is the model this plan rejects: **one
  88-byte record per line**, holding that line before and after the edit, 46 records deep, and one
  record per keystroke — no runs, no block spans, no cursor restore.
- **Works, measured in VICE** (`edit` in slot 2): the log seats at bank 248 offset `$2000`
  (`ED_UBANK = $F8`, `ED_UHI = $20`); a keystroke appends exactly one record (`UTOP` → `$0058`);
  undo restores the edited line's text and winds `UPOS` to 0; redo brings it back; a new edit
  drops the redo tail; ordinary typing, overtype, RETURN, DEL and paste behave as before.
- **Broken, measured:** undoing an insert leaves an **extra line holding the pre-edit text**
  (`ED_LINES` 9 → 11, the stray line = `aspeed 200` after undoing a typed `a`), and the size
  read-out disagrees with the document (93 where the file is 81). The record's header reads back
  as `$80` (image, action start) and exactly one record is applied, so the stray line is produced
  by the restore path or by the `edUSize` recount — **not yet isolated**. The keys are still
  bound, so **do not merge this branch**; the engine is a starting point for the plumbing
  (workspace seat, arming, guard, keys), not for the storage model.
- **Next step if resumed:** re-run the undo test after the `data_size` fix (it has not been
  re-tested since), and if the stray line persists, breakpoint the restore path in VICE rather
  than reasoning from the source.

**Test plan** (VICE, per Rule 20 — one consent per launch, keys through the binary monitor):

1. Load `boot.bat`, type `hello`, STOP+U → the word goes and the cursor is where `h` was;
   STOP+R → it returns with the cursor after it.
2. Overtype a character, backspace mid-line, backspace at column 0 (join), DEL, RETURN (split),
   STOP+V paste of a marked block, STOP+K cut, STOP+C clear (history resets).
3. Fill to the document limit and undo across the chunk grow/shrink, then undo until "no history"
   is reported.
4. Verify by *reading memory*, not by the screen: the editor's instance buffer is found in the
   data heap by its filename bytes, `ED_LINES` (12), `ED_SIZE` (22), `ED_CHKTAB` (54) and the log
   fields (208-222) are read from it, and the chunk records give every line's length and text.

**Milestones.** (1) record layer + `INS_TEXT`/`DEL_TEXT` + coalescing + the two keys, tested for
typing runs and backspace; (2) `SPLIT`/`JOIN`/`INS_LINE`/`DEL_LINE`, tested across the cascade
and chunk boundaries; (3) paste/cut as single steps with a payload chain; (4) overflow and the
"nothing to undo" report; (5) docs — [edit.md](edit.md) keys and depth, [limitations.md](limitations.md)
row removed, `README.md`, and this section deleted.

**Open questions.**

- How deep should history go? ~500 single-character steps and ~40 block operations is what 4 KB
  buys; deeper means a second workspace page or evicting the oldest action.
- Does undo reach back past a save, and does saving clear the modified flag that an undo set?
- Is "clear" allowed to stay outside history?
- Should a whole-word run be capped (Emacs amalgamates 20 commands) or run until the edit stops
  being adjacent?

**Done when:** undo/redo work for every mutation, one step per run and per block operation, with
the cursor restored, across chunk grow/shrink, and with no pool or workspace leak.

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

### 10. REU FS Directories

**Effort:** Medium (traversal API) / Hard (subdirectories) — designed, not built

**What already ships.** A flat namespace: 512 slots of 32 bytes at bank 5 `$9000-$CFFF`
(slot 0 is the FS header and allocator offset, so **511 file entries**), data from `$05D000`,
15 872 000 bytes of capacity. `kReuDirEntry` reads entry *n* by index. The consumers are
`del` (loops), BASIC's `DIR` (loops from index 1 until an empty slot), `banner`, `type` and
`dir` (entry calls), `musedit` and the shell (slot 0 only, for the allocator). The host tool
`reufs.py` decodes the same table, and `reufs-gui.py` imports it rather than re-implementing
it. `/` is already reserved as a path separator *in names* by the host tool.

**What is missing.**

1. **A traversal API** — `kReuOpenDir`/`kReuReadDir`/`kReuCloseDir` do **not** exist; there is
   no handle, no cursor and no `closedir`. The scan itself exists inside `kReuDirEntry`, so
   this is saved cursor state plus three entry points.
2. **Subdirectories** — a directory is an entry with a directory bit whose payload is a
   pointer list into the data area rather than a slot in the fixed table; a path walker
   (`/`-separated) sits in front of it, ported from the same Lee Davison ROM FS model that
   supplied the entry format and `kReuCmpName`. Names then identify paths, so `run`,
   `del`, `dir`, `rename`, `copy`, BASIC's `DIR`, both loaders and both host tools all
   become path consumers.

**What it buys.** A traversal cursor instead of every consumer walking the table (which is
also how a caller currently gets out of step with a concurrent delete), and then nesting.

**Caveats.**

- **One handle, by design** — the same single-threaded model as `kReadString` and
  `reuDirBuf`. Two traversals at once (a background `dir` and BASIC's `DIR`) cannot coexist,
  so the API must either refuse a second open or the second caller works.
- **Nesting is not capacity.** The table is fixed at 512 entries; subdirectories give
  structure, not room, unless the table itself becomes dynamic — a much bigger change.
- **The blast radius is the cost**: every consumer plus both host tools, in one commit, and
  `del`/`compact` must learn about directory entries or they leak them.
- **No spare jump-table slot**: the `$E000` table's 91 slots are full (`kMouseCall` at `$E0F6`
  is the last slack one). Library calls are not a problem — 30 of `LIB_CALLS`'s 84 indices are
  free — so the three calls are three entries in `fsread.lib`; only the walker needs kernel
  space, and a single `kReuDirCall`-style dispatcher is the cheaper shape for that.
- Worth it only alongside a reason to nest — `reufs-gui.py` already gives a host-side tree,
  and a flat namespace is what the image format documents.

**Room today.** The path walker (~120 B) does not fit one run (62 B is the largest), so it
needs a relocation or a chain of `jmp`s; the three calls are free indices in `fsread.lib`; the
host tools are part of the change.

---

### 11. A C compiler

**Effort:** Hard — a toolchain retarget, not a kernel change

**Want.** Write a task in C, build it to a relocatable `.tsk`, run it.

**What already ships.** Everything a retarget needs on this side: EhBASIC as the only
high-level language in the image; `fp.lib` as the float engine (five-byte values, 26 opcodes
behind one `kFpCall` dispatcher — [lib-fp.md](lib-fp.md)); a task ABI with a 256-byte header
and a **derived** fixup table (the pipeline assembles each task at three shifted bases and
diffs which bytes moved — `tools/assemble-tasks.asm`, `tools/gen-fixups.asm`, and
[writing-relocatable-tasks.md](writing-relocatable-tasks.md)); a pool budget checker
(`tools/check-pool-budget.ps1`, 115 pages, `basic` at 106); and lazy library loading with a
cold stub, which is how a libc would have to enter. There is no C toolchain in the tree today.

**What is missing.** A compiler plus four pieces of runtime:

1. **A KERNAL-free runtime.** Every C64 C runtime calls the ROM: `$FFxx` vectors, the
   zero-page pointer block, the `$0100` stack. None of that exists here — `$FFxx` is RAM and
   the kernel's own API, zero page is per task and DMA-preserved, and each task has a 256-byte
   stack. Startup, console I/O and allocation have to be re-expressed on the syscalls
   ([syscall.md](syscall.md)), the screen routines ([kernel.md](kernel.md)), `kMalloc` and
   [fsread.lib + fswrite.lib](lib-filesys.md).
2. **A relocatable task, not a PRG.** The output must carry the header and be re-linkable at
   the pool's base — which is exactly what the derived-fixup pipeline already requires of
   assembly tasks. A `ld65` configuration plus a `crt0` that ends in the task entry contract
   is where that lands.
3. **Float on `fp.lib`.** cc65 documents no `float`/`double` at all, and the others bring
   their own arithmetic; this OS already has a better answer — map C `float` onto the
   library's five-byte value and make the operators opcode calls.
4. **A small libc.** A header of wrappers over the jump table plus a libc subset small enough
   that a *hello world* does not cost thirty resident pages.

**What it buys.** A second language for the tasks that are painful in assembly (parsers,
number formatting, anything with data structures) — and, with `fp.lib`, floating point that
agrees with BASIC instead of a second soft-float implementation.

**Caveats.**

- **The 256-byte task stack is the hard limit.** C code uses the stack for locals, spills and
  call frames; a recursive function or a modest local array will not fit. Any C runtime needs
  either a bigger per-task stack (a kernel change: the stack image is 256 B per slot in the
  REU) or a documented "no large locals, no deep recursion" rule — a language subset, in
  effect.
- **cc65's own C64 runtime is the wrong runtime** (KERNAL + `$0100` stack + zero page). The
  port is the work, not the compiler install, and the toolchain would then be two assemblers
  in one build (KickAssembler for the kernel, `ca65`/`ld65` for C tasks).
- **Licences**: cc65 is zlib (fine); Oscar64 is GPL-3.0, and this tree is GPL-2.0-*or-later*,
  so linking its runtime into a task is permitted but makes that task GPL-3.0 — a decision,
  not a detail. llvm-mos is the most capable and by far the largest. SubC has no 6502 back
  end, so choosing it means writing one.
- A libc in the pool competes with `basic`'s nine-page margin: it must be **lazy**, and the
  first thing to prove is that a compiled hello-world is smaller than the assembly
  equivalent — otherwise the toolchain is a hobby, not a capability.

**Room today.** Zero kernel bytes. The work is a host toolchain plus a runtime that lives in
a library and in task code; the pool — 115 pages, with `basic` on margin 9 — is the budget that
decides whether it is usable.

---

## Remaining work from the Performance and Space plan

The Performance and Space plan closed on 2026-12-12 with every recommended item landed; it
lives outside the repo now (`Documents/GordonOSPlans/performance-and-space.md`). These nine
were never started. They moved here with their design notes, and their figures were re-read
from the tree at that point. They keep the plan's rule: **one at a time, and a box is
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
     §6's crash path ("stack nearly full");
   - on each tick: `curTask < totalTasks <= MAX_TASKS`, and `kbFocus` is `$FF` or a live
     slot; otherwise halt with a code in the border colour;
   - after every `dynFree`: the pool bitmap matches the residency and library tables (the
     same comparison `tools/vsf-pool-audit.py` makes from a snapshot).
3. `verify-map.ps1` runs the release build only; the checks build is for running, not for
   layout gating.

**Room today.** The checks wrap existing routines, so they need contiguous room in the chains
they sit in, not a pocket — and the largest run in the kernel is 62 B. The ~150-200 B has to
be found: a `.if`-guarded block in a free run reached by `jmp`, a checks build whose layout is
allowed to differ (its own outputs and its own symbol file, since nothing gates it), or both.

**Done when** a checks build boots, runs the usual session, and trips on a deliberately
broken invariant.

---

### C3. Headless VICE smoke test

- [ ] Implemented and tested.

**Effort:** Medium to large — the driving already exists; the goldens do not.

**Problem.** Behaviour across the whole system (boot, the shell, commands, display switches)
is checked by hand.

**What it solves.** An end-to-end regression check that can run nightly.

**How to implement.** Build on `tools/vice-drive.py` (binary monitor, typing) and
`tools/shots.py` (captures): boot a fresh image, wait for the prompt, run a script of
commands (`ver`, `ps`, `dir`, `run sprdemo`, F-key switches, `kill`), capture each screen
and compare with golden images (turn the cursor blink off first, or mask its cell). On Linux
CI, run VICE under `xvfb-run`.

`tests/vice/` already holds the sessions to draw from — `session.py`, `shell.py`,
`musedit.py`, `basic.py`, `shell-compact.py`, `shell-fscheck.py`, `fine-scroll.py`,
`frame-hook.py`, `raster-split.py`, `shot.py` — each of which boots, drives and asserts.
What is missing is the golden-image comparison, one script that runs a session end to end,
and a workflow that runs it headless.

**Done when** a scripted session passes against goldens and a deliberately broken command
fails it.

---

### P2. Move constant tables out of the two big tasks

- [x] Implemented and tested.

**Status:** done for `basic`, which is **63 code pages** (16,127 B, from 16,525 B in 65) and
**106** of the pool's 115 with its libraries. Every string it printed from its code -- the
nineteen error messages and their pointer table, `ready`, `break`, ` error`, ` in line `,
the two `INPUT` complaints, the sign-on, the banner and its SAVE/LOAD replies -- is in the
REU file `basic.msg` (`assets/ui/basic-msgs.txt`, `tools/gen-basic-msgs.py`): 32-byte
slots, ASCII for EhBASIC's own text and screen codes for `kPrintString`'s. `bmMsgAY` reads
one slot into the instance buffer (which grows by 37 B, from the kernel's data heap, not
the pool) and hands lab_18c3 or `kPrintString` a pointer; an error code is twice its
message's index, so `lab_xerr` needs no table. A message is only ever printed on the way
out of a statement or a command, so no program runs slower. With no `basic.msg` each
message prints as `?` and BASIC otherwise runs. Its SAVE/LOAD refusals moved too, unlike the
shell's filesystem-failure messages: BASIC cannot start without the filesystem (its program
is the REU working file), so the file its messages are read from is always there to read. In VICE, 26 steps that print every kind of
message (13 errors, `in line`, `INPUT`'s two, `break`, the sign-on, all five SAVE/LOAD
replies) give the same screens on the old and the new build, line for line.
`musedit` is not done: its messages were already in the REU, and its constant data is 872 B
spread over 162 small tables, most of them read while the grid, the piano and the status
line draw. The cold part, the command panel's four tables, is 205 B -- short of the 227 B a
page needs, and it would want a RAM buffer `musedit` does not have (its instance buffer is
at its 255-byte limit and its nine windows are in use).

**Effort:** Medium.

**Problem and solution.** Find constant tables and strings in `basic` and `musedit` that are
not on hot paths and move them to REU files, read with `kReuOpen`/`kReuReadAt` when needed
(`musedit` already does this for its messages, `musedit-msgs.bin`). Tables used on every
keystroke or every token (BASIC's tokenizer and keyword tables) must stay.

**What it buys.** A whole code page, which is what neither task can find on its own:
`basic`'s code is 16,127 B in 63 pages and must shed **255 B** to reach 62; `musedit`'s is
18,147 B in 71 pages and must shed **227 B** to reach 70. Either is more than the slack each
has before another page (1 B and 29 B).

**How to start.** List data blocks by size from `tools/assemble-tasks.sym` (gaps between
labels that hold only data), then check each one's readers.

**Done when** at least one page is freed in each task without a measurable slowdown.

---

### P1. Overlays for `basic` and `musedit`

- [ ] Implemented and tested.

**Plan:** [plans/overlays.md](plans/overlays.md) — the task loads its own overlays through
`fsread.lib`, from the end of its own `.tsk` file, so no kernel call and no kernel bytes are
needed. The sketch below is the starting point that plan replaces.

**Effort:** Large.

**Problem.** Neither big task can grow: `basic`'s code has 1 B before a new page and
`musedit`'s 29 B, so a feature of any size costs a page that is not there. The pool itself
is no longer the constraint — `basic` has nine pages spare and `musedit` six — the
binaries are.

**What it solves.** Code that is rarely used is kept in the REU and copied into a small
window inside the task when needed. A 1 KB copy takes about 1 ms. Moving, say, 4 KB of cold
code behind a 1 KB window frees 12 pages *for code* in that task.

**How to implement:**
1. A header flag (e.g. `KF_OVERLAYS`) and an overlay table after the fixup list: per
   overlay, its file offset, its length and its own fixup list.
2. The task declares a window at the end of its code. A call into overlay code goes through
   a stub that checks which overlay is resident and, if needed, asks the kernel to load it.
3. A kernel call `kOverlay` (A = overlay number) DMAs the segment from the task's file into
   the window and applies its fixups relative to the task's load address. It needs a call
   index — 30 of the 84 are free — and resident code, which is the hard part.
4. The loader keeps the file's FS offset for the task's lifetime; `compact` already refuses
   to run while the task is alive, and `compact check` reports without moving anything, so an
   overlay's source cannot shift underneath it.
5. Candidates: in `basic`, rarely used statements (graphics wrappers, `LOAD`/`SAVE`, error
   texts); in `musedit`, the command panel and the save path.

**Traps.** Re-entrant tasks share code between instances, so a shared window needs either
one window per instance or serialised use. Code in the window must never be on the stack
(a return address into it) when another overlay is loaded — and an overlay must not be
replaced while a task is suspended inside it, so a window cannot cross a `yield`/`sleep`
boundary.

**Done when** `basic` or `musedit` gains at least a few pages of margin with no visible
slowdown.

---

### F2. Persistence and clock on the Ultimate

- [ ] Implemented and tested.

**Effort:** Investigate first — what the hardware can do decides whether there is an item.

**Problem.** On the Ultimate, REU contents are lost at power-off unless the user saves the
REU from the Ultimate menu ([README "Persistence"](../README.md)). There is also no
real-time clock: `time` has to be set by hand.

**Investigate first.** The Ultimate's Command Interface (registers at `$DF1C-$DF1F` when
enabled) offers file access and, on some firmware, the real-time clock. Confirm what the C64
Ultimate supports, whether it coexists with the REU's registers at `$DF00-$DF0A`, and
whether a saved file can replace the 16 MB preload image (writing only the used part would
need the preload to accept a shorter file).

**If it works.** A `sync` command that writes the REU image to USB, and setting the TOD
clock from the RTC at boot (in the boot batch).

---

### D1. Kernel symbols in the VICE monitor

- [ ] Implemented and tested.

**Effort:** Small.

**Problem.** Debugging in VICE's monitor shows addresses only; nothing loads `main.sym`.

**What it solves.** Breakpoints and disassembly by name.

**How to implement.** Add KickAssembler's `-vicesymbols` to the kernel build — both routes
in `tools/build-kernel.ps1`, the Ninja rule it rewrites and the direct KickAssembler command
CI uses — and pass `-moncommands build/gordon-os.vs` from `tools/launch-vice.ps1` and the
launch configurations. Tasks load at a run-time address, so for them a small helper could
turn a task's labels into a VICE label file at the address `ps` shows.

**Done when** `break switchTask` works in a freshly launched VICE.

---

### D2. New-task scaffold

- [ ] Implemented and tested.

**Effort:** Small.

**Problem.** Adding a task means a header, an entry, a `tasks.json` row, regenerating the
pipeline and, for the lazy libraries it loads, a `check-pool-budget.ps1` row. It is a recipe
spread over several docs, chiefly
[writing-relocatable-tasks.md](writing-relocatable-tasks.md).

**How to implement.** `tools/new-task.ps1 -Name x -Kind tsk|com [-Libs filesys,string]`:
copy a minimal template (header, entry, exit), add the `tasks.json` row, run
`tools/gen-task-asm.ps1`, and print the remaining steps (`build-tasks`, `build-reu`, budget
row).

**Done when** a new "hello" task builds, seeds and runs using only the script and the steps
it prints.

---

### R4. Refuse to boot on an REU smaller than 16 MB

- [x] Implemented and tested.

**Status:** implemented on the `o1-scratchbuf-pool` branch, in the 100 B that held the old,
uncalled `reuDetectSize` (`$14D4-$1537`), so nothing after it moved and `init` grew by no
byte: its `jsr reuFsInitBoot` became `jsr reuDetectSize`, which falls into `reuFsInitBoot`.

**Problem.** The kernel uses banks up to 255 (per-task workspace in 248-249, IPC frames in
250, malloc shadows in 252-255) and the filesystem spans banks 5-247. On a smaller REU (a
real 1750/1764, or VICE without `-reusize 16384`) those addresses wrap onto low banks and
silently overwrite task stacks and files.

**What it solves.** Boot stops with "needs a 16 mb reu" instead of corrupting the REU.

**How it works** ([reu-fs.inc](../src/kernel/reu-fs.inc), `reuDetectSize`). An REU of N
banks (a power of two) ignores the bank bits above N-1, so for every N up to 128, banks 255
and 127 are the same physical bank. The probe saves the `$FFF0` byte of both, writes the
complement of bank 255's byte to bank 255, and reads bank 127 again: unchanged means two
banks, changed means one. Bank 255's byte is written back, which on a small REU is bank
127's too, so every REU is left as it was. Five one-byte transfers through `reuDirBuf`,
which `reuFsInitBoot` reads page 0 over next.

The message is written as screen codes into the text matrix at `$0400`: at that point in
`init` VIC is still in text mode with the character ROM, and the font `kPrintString` needs
is in the REU filesystem.

**Tests.** `tests/py65/reu_size_check.py` runs the routine on the built kernel with an REU
model whose banks alias: on 16 MB it falls into `reuFsInitBoot` (FS on, text matrix
untouched, image byte-identical, five probe transfers), including when the two probed
bytes are equal or complementary; on every size from 64 KB to 8 MB it halts at `rdsHalt`
with the message, `reuFsInitBoot` unreached and the REU unchanged. In VICE, `-reusize 512`
and `2048` show "NEEDS A 16MB REU" on the first row of the start-up screen; `-reusize 16384`
boots, lists 163 files, warm-reboots through `exit` and lists them again, and
`reufs.py ls` of the image VICE wrote back equals the original's.

---

### D3. Docs housekeeping

- [ ] Implemented and tested.

**Effort:** Small.

- **bugs.md** is long, nearly all of it fixed bugs. Move fixed entries to
  `docs/bugs-archive.md`, keeping numbers and anchors, and fix the links into it
  (`grep -rn "bugs.md#" docs README.md`); `check-links.py` must pass.
- **CHANGELOG.md**: done — the file exists, started from the tag history, and
  `tools/check-version.py` keeps it (and both READMEs) quoting the string the kernel
  prints. What is left here is the other two files.
- **README.md**: keep the tour and the quick start, and link out for the rest.

---

## Optimisation candidates (proposed, not in either list above)

> Candidates that are in neither the roadmap nor the closed plan's tail, kept separate so
> that choosing one disturbs neither list. Every figure is read from the built tree —
> `tools/verify-map.ps1` (kernel runs), `tools/check-pool-budget.ps1` (live footprints),
> `tools/measure-cycles.py` (cycles) and the code-size field of each `tasks-out/*.bin` —
> rather than recalled. O1, O3, O10, O11, O12, O13 and O15 are implemented; O2, O5 and O7
> are partly landed (see each item); the rest are not, and none is in
> [Recommended order](#recommended-order) until one is chosen.

### O1. Grow the pool by two pages from `scratchBuf`

- [x] Implemented and tested.

**Status:** implemented on the `o1-scratchbuf-pool` branch; a full-screen `basic` scroll and
`scrollby -24` ran with `kSetCharShadow` on, with the machine alive.

**Effort:** Small to medium.

**Why.** The two big tasks have little margin: `basic` **106** pages and `musedit` **109**,
against a 115-page pool. The 512 B above the pool is `scratchBuf` at `$C600-$C7FF`, and its
real users fit it: the loader's 256-byte header and fixup chunks, `lib.inc`'s 256-byte header
page, `scroll-slot`'s 320-byte pixel row, and `pcShadowScroll`'s shadow rows. The boot
char-shadow seed reads 1 KB, but that data is dead and exists only for its boot-time length.

**What it buys.** Two pages at the top of the pool where libraries are placed, with no task
or library byte changed: `basic` has margin 9 and `musedit` 6.

**How it is done.**

1. `scratchBuf` is 512 B at `$C600-$C7FF`; `POOL_SIZE` is `$7300` (`POOL_END` `$C600`) in
   [pool.inc](../src/kernel/pool.inc). `POOL_BITMAP_BYTES` stays 15 bytes at 115 pages, so
   the `$CA99` block does not shift.
2. Every C64 scratch operand is `#<scratchBuf`/`#>scratchBuf` in
   [dynload.inc](../src/kernel/dynload.inc), [lib.inc](../src/kernel/lib.inc),
   [scroll-slot.inc](../src/kernel/scroll-slot.inc) and
   [char-shadow.inc](../src/kernel/char-shadow.inc). The boot seed keeps its 1 KB source at
   `$C400-$C7FF` (the pool's top 512 B and then `scratchBuf`) because its content is dead
   and its length is the timing device; its constants are `BOOT_SEED_SRC_LO/HI` and its
   `$C7FE/$C7FF` tail lands at shadow offset `$3FE/$3FF`.
3. `pcShadowScroll` moves one 40-byte row at a time through the 512 B buffer, walking from
   the far end of the move towards the vacated row so a source row is always read before a
   move can overwrite it. It blanks the vacated row through the same address helper. The
   routine is 113 B and the char-shadow block ends at `$CF7B`.
4. The pool asserts in [main.asm](../src/main.asm) are 115/`$C600`, `verify-map.ps1`'s
   carve is `$5300-$C5FF`, and `diff_relocated.py` maps the scratch by symbol instead of a
   fixed range.

**Room and cost.** The 512 B is pool, and the shadow routine is 113 B, so the tree has
**330 B across 35 pockets**. The cost is speed: a shadow scroll takes two 40-byte DMAs per
row instead of two for the whole region, so a full-screen scroll of a task that has a char
shadow costs roughly 5k more cycles. Only tasks that call `kSetCharShadow` pay it, and the
scroll is already ~21k cycles.

**Done when** `pool` reports 115 pages, `check-pool-budget.ps1` shows the two margins, and
`run basic` scrolls a full screen with `kSetCharShadow` on, matching the current build.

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
is up to 540 cycles faster. `ipc.lib` and `sid.lib` are unchanged. `string.lib` is 1,155 B and still **5 pages**: its `strcmp` was rewritten for
speed (the wildcard walk now costs a third of what it did) and then shaved back, so its page
is **131 B** away — see *What string.lib would still need* below.

**Where the value is.** `basic` and `musedit` — the two tasks that gate the pool — call
nothing in `string.lib`, so its page would only give `shell` 24 → 23, `edit` 84 → 83, `dir`,
`ps`, `del`, `format` and `ws`, which all have 30 pages of margin or more. `gfx.lib`'s 86 B
lowers **`basic`** and every gfx task, so that is the row worth doing first.

**Effort:** Small per library; finding the bytes is the work.

**Problem and solution.** A library's footprint is its code rounded up to 256-byte pages.
Five are close enough to a boundary that a small shave frees a page for every task that
holds them:

| Library | Code | Pages | Shed to drop a page | Gains |
|---|---:|---:|---:|---|
| `mouse.lib` | 251 B | **1** | done | `musedit` 107, `grpaint` 68, `mousetest` 8 |
| `gfx.lib` | 6,314 B | **25** | done | `basic` 106, `grpaint` 68, `hnydemo` 50, `fpdemo` 35, `spirog` 32, `gfxdemo` 27 |
| `string.lib` | 1,155 B | 5 | **131 B** | `shell` 24 → 23, `edit` 84 → 83, `dir`, `ps`, `del`, `format`, `ws` |
| `ipc.lib` | 1,088 B | 5 | **64 B** | `ipctest` 11 → 10 |
| `sid.lib` | 4,350 B | 17 | **254 B** | `musedit` (one more page), `sidplay` 28 → 27, `gortris` 53 → 52, `grknoid` 48 → 47, `godzi` 26 → 25, `hnydemo` 50 → 49 |

`mouse.lib` is done: the per-task record is 3 bytes (flags, x, y), the sample parks the
button byte on the reader's own stack across the interrupts-on axis loop, and the merged
enable/disable shares one record-index tail. The code is 251 B and the old build's outputs
(A, C, `kArg+0..3`, both port registers, stack balance) are unchanged.

**What `string.lib` would still need.** Its 1,155 B sit **131 B** above the 4-page boundary.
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

Even all three leave it a few bytes short, and item 3 is the risky one. The bigger lever is
the **suffix fast path** (`*.tsk`/`*.com` answered as a suffix compare): it is 84 B and it
is what took `dir *.tsk` from 1,083 to 388 cycles, so the page and that fast path are
alternatives, not additions. Given what the page is worth (see *Where the value is*), the
fast path is the better half of the trade.

**The shell/`sid.lib` pairing.** A `musedit` play works by evicting the shell and taking its
**17-page** code block for `sid.lib`. A 16-page `sid.lib` still fits inside that block with
a page spare, so shrinking `sid.lib` is safe. Shrinking the **shell** to 16 pages while
`sid.lib` is 17 would remove the only 17-page run and break playback; the two must move
together, or `sid.lib` first.

**Done when** `check-pool-budget.ps1` shows the lower page counts and each affected task
runs, including a mono and a pair play.

### O3. Cache the directory page in `fsread.lib`

- [x] Implemented and tested.

**Status:** implemented on the `o1-scratchbuf-pool` branch.

**Effort:** Small.

**Why.** Eight 32-byte entries share one 256-byte directory page, and `fsxDirEntry`
([fsread.asm](../src/libs/fsread.asm)) is called once per slot: `dir`, `del`, `shell`'s Tab
completion and batch lookup, `basic`'s `DIR` and `musedit` walk all 512 slots, and a walk that
DMAs a page per slot moves 128 KB to read 16 KB.

**How it is done.** One published kernel byte, `reuDirPage` (`$404F`), names the directory page
`reuDirBuf` holds:

1. `reuDirPageDma` ([reu.inc](../src/kernel/reu.inc)) writes the page into it on every
   transfer, read or write: after either one the buffer equals that page. It starts as `$FF`.
2. `fsxDirEntry` skips the DMA when `reuDirPage` already names the page it needs. The test and
   the reads run under one `sei`.
3. Every other writer of `reuDirBuf` keeps the byte true. `dlPeekLibPages`
   ([poolevict.inc](../src/kernel/poolevict.inc)) puts a library header through the buffer
   during the load path's eviction preflight, so it writes `$D4` (no page) first, under the
   load path's `sei`; its 3 bytes came out of that block's NOP padding, so no pinned address
   moved. `fswrite.lib` and `compact` change the buffer in place and always write it back
   through `reuDirPageDma` before they let go of `sei`; at every boot, cold or warm,
   `reuFsInitBoot` reads page 0 through `reuDirPageDma`, so the byte that survives a warm
   reboot is rewritten with the buffer.

A tag rather than a generation counter: a counter wraps, and after 256 transfers it would
match again with another page in the buffer.

**Measured** (`measure-cycles.py --only dir`, a full directory with 11-character names, the
worst case, with O15's per-entry trim in): a walk of all 512 slots is **240,357** cycles and
64 page DMAs, against 398,949 and 512 with the tag cleared before every call; on the shipped
image's directory (163 files) it is 120,949 against 279,541, so a Tab completion takes about
0.12 s instead of 0.28 s. A read on the page already held is 432 cycles, one that moves its
page 774. The three rows have ceilings in `tools/cycle-ceilings.json`.

**Room and cost.** 3 B in `reuDirPageDma` (the run after `math.inc` is full), 3 B in
`dlPeekLibPages` from its block's padding, the data byte at `$404F`, and 6 B of `fsread.lib`
(413 B with O15, still 2 pages).

**Tests.** `tests/py65/dir_page_tag.py` walks all 512 slots of `reu/REU.bin` and compares
every result with the image's directory, counts 64 DMAs, checks both directions of
`reuDirPageDma`, and runs `dlPeekLibPages` and then reads the slot on the page `reuFindFile`
left behind (without the invalidation, `fsread.lib`'s own entry reads back as an empty slot).
In VICE: `dir` lists 163 files, `run gortris` (three declared libraries, the eviction
preflight), `dir` 163, `del ws.com`, `dir` 162, and after `compact` (with `compact`'s bank clamp
fixed, `docs/bugs.md` #244) `dir` lists the 162 files with the new free figure.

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

**How.** The loop needs roughly 100-150 B in one piece, and the largest free run is 62 B
(`nmi.inc` fills `$1BC3-$1C57`), so it waits for room: a relocation. Repoint the `kPrintString` entry at it. On any
slow condition, restore `cursorOn` and `jmp printString` so the existing routine finishes
the string. No bytes leave the ABI-pinned `$E11A` band.

**Done when** a new `measure-cycles.py --only string` group shows the saving, screen output
is byte-identical for the existing test sessions, and the new ceilings are in
`tools/cycle-ceilings.json`.

### O5. Cycle groups and ceilings for the paths that have none

- [ ] Partly implemented and tested — see below.

**Effort:** Small to medium.

**Problem.** `tools/measure-cycles.py` measures `switch`, `irq`, `text`, `scroll`, `reu` and
`dir`. There is no group for the NMI frame service, the loader/evict path, or `printString` —
which are exactly the paths O2-O4 and O6 touch.

**What it buys.** Every candidate above becomes provable before and after, and CI's
`--max tools/cycle-ceilings.json` guards it from then on. `tests/py65/frame_service.py`
already shows how to set the NMI state the harness needs.

**How.** Add `--only frame|load|string` groups, a row per path in
`tools/cycle-ceilings.json`, and (for `load`) a fixed fixture binary so the measured task
does not drift. Keep the ROWS labels stable — the ceiling file matches on them.

**Done when** the new groups reproduce from a clean build and a renamed case fails `--max`.

### O6. `musedit`: the player's windows on demand

- [ ] Implemented and tested.

**Effort:** Medium.

**Problem.** `musedit`'s nine `kMalloc` pages are three editor read windows plus three for
each player stream. All nine are allocated at startup, so the task carries the player's six
while it is only editing.

**What it buys.** Six pages at rest (`musedit` 109 → 103; the play-time peak is unchanged),
which is the state the editor is in almost all the time. A play already evicts the shell, so
the allocation happens in the loosest pool the editor ever sees.

**How.** Allocate the player's six windows when a play starts (in the music child's setup)
and free them when it stops. The editor's own three stay. Each stream names its own three.

**Traps.** A play that cannot allocate must report. `musedit` currently reports a missing
child slot as `? no player` with no cause; that message must distinguish "no child" from
"no pool pages".

**Done when** `pool` shows the lower resting footprint, a mono and a pair play both work
from a crowded pool, and a deliberately starved pool reports the failure.

### O7. The cheapest task page-sheds

- [ ] Partly implemented and tested — see below.

**Status:** `musedit` is done: it is 71 pages. Code that repeated another routine's exit now shares it (the walk's full-stack exit, the "no event" exits, the save refusals, the scratch-file open, the object pair's set-up), one routine that copied another is gone, and a dead `cmp #0`/`bcc` pair is dropped; no hot path got slower. The rest of the table is open.

**Effort:** Small per task.

**What it buys.** A task's code is rounded up to a page, so a small shave can free one. The
exact `code − (pages−1)×256` figures today:

| Task | Code | Pages | Shed to drop a page |
|---|---:|---:|---:|
| `godzi` | 1,039 B | 5 | 15 B |
| `gortris` | 5,911 B | 24 | 23 B |
| `hnydemo` | 1,054 B | 5 | 30 B |
| `ticker` | 1,568 B | 7 | 32 B |
| `grpaint` | 7,712 B | 31 | 32 B |
| `edit` | 9,010 B | 36 | 50 B |
| `musedit` | 18,147 B | 71 | 227 B |
| `grview` | 577 B | 3 | 65 B |
| `basic` | 16,127 B | 63 | 255 B |

Only `musedit` and `basic` change what can coexist in the pool; the rest lower a task's
footprint without clearing a placement that fails today. A page saved in `musedit` is the
cheaper half of P2's target.

**Done when** `check-pool-budget.ps1` and `ps` agree with the new page count and the task
still runs its own test session.

### O8. Optional, and larger

- **A per-task `surfDisplayed` cache.** `printChar`, `printGlyph`, `scrollScreen`,
  `wrapClamp` and `paRoute` each recompute `surfDisplayed` (about 30-50 cycles per call). A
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

### O10. Delete the two kernel routines nothing calls

- [x] Implemented and tested.

**Status:** `markPagesUsed` is deleted. `reuDetectSize`'s 100 B now hold R4's size check,
so this item is closed with the 31 B it delivered.

**Effort:** Small.

**What it buys.** 31 B of kernel space.

| Routine | Where | Size | State |
|---|---|---:|---|
| `markPagesUsed` (`dynload.inc`) | was `$43F0-$440E` | 31 B | **deleted**: the loader's growth run is `$527F-$529D`, 31 B |
| `reuDetectSize` ([reu-fs.inc](../src/kernel/reu-fs.inc)) | `$14D4-$1537` | 100 B | **in use**: R4's size check, called from `init` |

`basic` has a third dead routine, `gxTodo` (3 B, a `jmp lab_sner` stub nothing jumps to),
too small to move its page count (O7: `basic` needs 255 B).

### O11. Fold `reuFsInitBoot`'s capacity code to constants

- [x] Implemented and tested.

**Status:** implemented on the `o1-scratchbuf-pool` branch. `reuFsInitBoot` stores the
directory base, the data base and the capacity as constants, and the signature test stores
the byte it compared; the run after `fontGlyph` is 62 B (`$1758-$1795`), the largest in
the kernel. `tests/py65/fs_init_boot.py` checks the bases, the capacity against the figure
`tools/build-reu.ps1` writes into the image's slot 0, the FS on with the signature and off
without it, and `reuTotalBanks` still 256.

**Effort:** Small.

**What it buys.** 62 B in the reu-fs run.

**Why it is safe.** `reuTotalBanks` is only ever its assembled default, 256: nothing writes
it. So in `reuFsInitBoot` the "fewer than 6 banks" test never fails and the capacity
arithmetic (`$3000 + (banks - 14) x $10000`, clamped) always produces the same three
bytes. Store them as constants; keep `reuTotalBanks` itself, which the shell reads
(`shell.asm alias`, `$4266`). R4 halts boot on an REU smaller than 16 MB before this code
runs, so the constants are the design and not a shortcut.

**Warning.** The constants hold for 256 banks only; a routine that sets `reuTotalBanks`, or
a change that lets a smaller REU boot, must bring the calculation back. Both routines'
headers say so.

### O12. Reuse the dead bytes inside the pinned `$E11A` band

- [x] Implemented and tested.

**Status:** implemented on the `o1-scratchbuf-pool` branch: the spares are named
`bandSpareE11E`, `bandSpareE1E8`, `bandSpareE200` and `bandSpareE7DA` (with `taskSleepPad`),
`$ea`-filled, pinned by `main.asm` asserts, listed by `verify-map.ps1` and recorded in
[memory-map.md](memory-map.md). Nothing lives in them yet.

**Effort:** Small to mark; each use is its own change.

**What it buys.** 69 B of fixed-address space the memory map counts as used. Every address
in the `$E11A` band is published or pinned, so these bytes cannot be freed — but code or
data can occupy them in place, as long as each block keeps its size.

| Bytes | Where | Size | Condition |
|---|---|---:|---|
| `taskSleepPad` | `$E1C8-$E1E7` | 32 B | exists while `MAX_TASKS` is 20 (it is `8 x (24 - MAX_TASKS)`): a later raise of the slot count must move what lives there |
| `bandSpareE1E8` (two NOP sleds and a 16-byte buffer nothing read; `time.lib` keeps its own) | `$E1E8-$E1FE` | 23 B | none |
| `bandSpareE7DA` (a blink reset nothing called; `string.lib` carries its own copy) | `$E7DA-$E7E4` | 11 B | none |
| `bandSpareE11E`, `bandSpareE200` (bytes nothing read) | `$E11E-$E11F`, `$E200` | 3 B | none |

The first two are one block, `$E1C8-$E1FE`: 55 B in one piece, 23 B of it whatever the
slot count. A routine there is reached by `jmp`/`jsr` like any other pocket.

**Using one.** Replace the `.fill` with the code or data and a `.fill` for the rest, so the
block keeps its size; the asserts catch a block that grows. Code in `taskSleepPad` has to
move before `MAX_TASKS` is raised.

### O13. Drop the five redundant `sei` after `reuDmaRange`

- [x] Implemented and tested.

**Status:** implemented on the `o1-scratchbuf-pool` branch. Each site already held `sei`
from its path's entry, `reuDmaRange` has one exit and it ends in `plp`, and nothing between
re-enables interrupts. The comments now say the call gives the caller's I back. Two more
comments claimed `reuFindFile` "returns CLI'd"; it saves and restores the flags too, and
they now describe the `sei` after them as the path's own.

**Effort:** Small.

**What it buys.** 5 B (four in the loader band, one in `lib.inc`, which moved the chain
tail down a byte: 3 B free at `$FC3C`) and comments that tell the truth. `reuDmaRange` saves the caller's flags and gives them back (`php`/`sei` ...
`plp`), but `dynload.inc` says "reuDmaRange returns CLI'd -- keep load atomic" and follows
each call with a `sei` that has nothing to undo. A reader trusting that comment would
believe the loader opens an interrupt window that it does not.

**Done when** the five are gone, the comments describe `reuDmaRange` as it is, and a load
of `musedit` and a library-declaring task still run.

### O14. A tighter fixup loop in the loader

- [ ] Implemented and tested.

**Effort:** Small to medium.

**What it buys.** About 90 cycles per fixup today, so `musedit`'s 2,037 fixups take
~0.19 s of its load. The loop moves `srcPtr` by 2 with a 16-bit add, adds the offset's high
byte into `kPtr+1` and subtracts it back for every fixup, and decrements a 16-bit count
with a branch. Indexing the chunk with Y (two bytes per fixup, a new chunk every 128) and
keeping the code base in a second pointer instead of patching `kPtr+1` should bring it to
~55, about 70 ms off `musedit`'s load and proportionally less for smaller tasks. The
bounds check stays (see *Considered and rejected*).

**Room.** The loader block has no free byte (it ends against `warmSpriteReset`), so the
rewrite has to come out no larger than the loop it replaces, or take O10's 31 B at the
loader's end.

**Done when** a new `measure-cycles.py` row for a fixup chunk shows the saving and every
task still loads (`diff_relocated.py` against the previous build).

### O15. Trim `kReuDirEntry`'s per-entry work

- [x] Implemented and tested.

**Status:** implemented on the `o1-scratchbuf-pool` branch, in `fsxDirEntry`
([fsread.asm](../src/libs/fsread.asm)):

- the range and slot-0 tests use the X the caller passed;
- the page is `lo >> 3`, with `ora #32` when the hi is 1;
- the in-page offset is computed once, as `lo << 5` (the shifts drop the bits `and #7` cleared);
- flags, size and data offset are read while Y still holds that offset, and the deleted test is a `bmi` on the flags byte it stores;
- the name copy tests its 11-character bound at the bottom of the loop.

**Effort:** Small.

**What it buys.** Measured with `measure-cycles.py --only dir` (11-character names, the
worst case): a read on the page already held went from 513 cycles to **432**, one that moves
its page from 854 to 774, and a walk of all 512 slots from 281,627 to **240,357** (-15 %).
On the shipped image's directory (163 files) a walk is 120,949 cycles, down from 141,975: a
Tab completion takes about 0.12 s. `fsread.lib` shrank from 449 B to 413 B (still 2 pages).

**Tests.** `tests/py65/dir_page_tag.py` compares every slot of `reu/REU.bin` with the
image's own directory bytes. It also writes crafted entries on pages 31 and 63 and reads them back:
an 11-character name, 1-character and spaced names, a deleted entry with a size, size 0,
the size in the high byte only, flag bits, and a leading space. With the bound broken
(`cpy #10`) both checks fail. The three directory ceilings in `tools/cycle-ceilings.json`
are lowered to the new figures.

### Considered and rejected for these candidates

- **A glyph cache in C64 RAM.** A cache hit is a CPU copy (`blitGlyphFb`, 217 cycles) against
  the DMA path (`blitChar`, 236), so it saves ~20 cycles a character for 512 B that could be
  two pool pages.
- **Chunking scroll or `clearScreen` to shorten the `sei` window.** A display switch could
  land between pieces unless a deferral flag is added; the row-offset/char-cache design is
  the sanctioned fix for the same cost.
- **Moving `gfx.lib`'s 831-byte scratch out of the kernel.** It would cost four library
  pages, against `basic`'s margin of four.
- **Removing the four zero-call API entries** (`kCursorAddr`, `kDynFree`, `kLibHold`,
  `kSpriteCollide`). At most ~50 B, at the cost of published API.
- **Skipping the sleep scan or an ALIVE bitmask.** The counter is fragile state across eight
  transitions; `findNextAlive`'s 433-cycle worst case is the sparse case only.
- **Removing the loader's per-fixup bounds check.** It saves ~25 ms on `musedit`'s 2,037
  fixups but drops validation of the one input the loader cannot trust.

---

## Recommended order

Ranked by what it costs today against what it buys — not by ambition. The list mixes the
roadmap's own numbering with the nine items carried over from the closed plan, which is why
the ids do not sort.

| Priority | Idea | Cost today | Why |
|---|---|---|---|
| **1** | Editor undo / redo (§9) | **0 kernel bytes**, ~400 B of `edit` code, margin 31 pages | The last editor without history gets it, and the storage question is answered by the slot's 4 KB workspace — a delta log, not snapshots |
| **2** | Constant tables out of the two big tasks (P2) | task code only | The cheapest page either big task will ever get, and the first step towards P1 |
| **3** | IPC wakeup (§1) | ~40 B of library code in `ipc.lib`'s own pages, 0 kernel | Removes up to a jiffy of poll latency per message, and is the primitive §3 builds on |
| **4** | Char cache (§8) | the mirror already exists; stage 1 is ~150-200 B of kernel code, stage 2 needs a flush-rule decision | Stage 1 fixes hidden-task scrollback and opt-in read-back; stage 2 is the bulk-output speedup |
| **5** | Headless VICE smoke test (C3) | no kernel bytes | Nothing else on this list is checked end to end; a golden-image run is the regression net for all of it |
| **6** | Kernel symbols in the VICE monitor (D1) | a build flag | Small, and it lowers the cost of every debugging session after it |
| **7** | New-task scaffold (D2) | a host script | Small, and it is the on-ramp the docs currently spread over four files |
| **8** | Signals (§2) | 20 B of state + ~60 B handler, plus a test in `switchTask` | Only pays off once something can block for a long time (§4) |
| **9** | Blocking I/O (§4) | a state value and a test fit the 29 B run; the idle task and the drivers do not | The enabler for §3 and for §2's interruptible waits, and the end of `kWaitKey`'s yield-and-rescan wait |
| **10** | Runtime checks (R5) | ~150-200 B, contiguous | The biggest robustness win, and the one that needs a layout of its own; it waits until the rest of the list has settled the map |
| **11** | Stream abstraction (§3) | needs §4, a per-task table and a pipe buffer in REU | Pipelines, and a child's output becoming capturable |
| **12** | REU FS directories (§10) | a ~120 B path walker and one global handle; every consumer plus both host tools change | A traversal cursor, then nesting — the entry table stays at 512 slots |
| **13** | Overlays for `basic` and `musedit` (P1) | a header field and task-side code, 0 kernel bytes; the design is [plans/overlays.md](plans/overlays.md) | The only thing that gives either big task room again |
| **14** | Ultimate persistence and clock (F2) | investigate the Command Interface first | Two long-standing gaps, if the hardware allows it |
| **15** | RAM disk (§7) | needs §5 | A sector cache for a filesystem that does not exist yet |
| **16** | File system, IEC/Disk (§5) | a library, no kernel space — but the tick must be masked across every transfer | Only matters on real hardware with a 1541; the REU filesystem is what ships, and it is already RAM |
| **17** | A C compiler (§11) | a toolchain retarget | cc65 is the candidate; `float` lands on `fp.lib`; the work is the runtime, the relinkable image and the libc subset |
| **18** | Docs housekeeping (D3) | none | Last, so it covers everything the other seventeen changed |

Nothing in [Optimisation candidates](#optimisation-candidates-proposed-not-in-either-list-above)
is in this ranking until one is chosen.

§6's reachable half has shipped, so it is not ranked: what remains of it needs an MMU,
and the section says so. R4 (refuse a small REU) has shipped too.

Two sequencing facts worth keeping in mind. **Library calls no longer need the scan-table
relocation** — 30 of `LIB_CALLS`'s 84 indices are free, so a new call is one entry plus one
byte in each table. And **anything that grows the core band in two places** (`irq.inc` for
§2 and §6, `switchTask` for §4) is competing for the same 29 B run, so those changes
are best done one at a time, each verified with `tools/verify-map.ps1` before the next.
