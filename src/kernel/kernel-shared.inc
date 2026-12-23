// ==========================================
//  kernel-shared.inc -- kernel constants shared with the task build
// ==========================================
//  Imported by BOTH the kernel build (via kernel.inc) and the task build
//  (via src/tasks/kernel-data.inc), so each value is defined in exactly
//  one place -- same pattern as pool.inc for pool geometry.

// --- Task slot limit ---
//  38 per-task arrays are this long, so the constant is the whole cost of a slot: four
//  slots are ~152 B of kernel RAM. Every reader bounds itself with `cpx #MAX_TASKS` and
//  every table is `.fill MAX_TASKS`, so the arrays follow on their own. Three things are
//  written per slot by hand and must move with it: gxSetGfxColor's `selector*MAX_TASKS`
//  stride (gfx.asm, asserted against the array spacing in main.asm), the published
//  taskGfx*/taskFine*/taskHook* addresses (kernel-data.inc, asserted in main.asm), and
//  the REU block geometry below (asserted page-whole and below $D000).
.const MAX_TASKS = 20         // change to resize all arrays

//  The SID player's published position block (8 B, src/libs/sid.asm): each voice's
//  next-command offset at +0..+5 and the pass's jiffies at +6..+7. The kernel
//  reserves the bytes (main.asm, the $4000 data block); sid.lib writes them and
//  musedit reads them.
.const SID_POS_BLOCK = $4015
//  The scheduler's tick counter (src/kernel/irq.inc increments it once per CIA
//  Timer A interrupt), the byte after the SID block. Published to tasks at a fixed
//  address -- see src/tasks/kernel-data.inc, which names the same byte for task builds.
.const tickCount = SID_POS_BLOCK + 8
//  The second SID chip's base, published by a dual play and cleared when it ends
//  ($00,$00 = no second chip). A hush or a reset reads it to reach a chip it does
//  not hold the player's state for. The last free pair in this block.
.const sidChip2Lo = $401E
.const sidChip2Hi = $401F
//  The second stream's play clock. The two streams of a pair tick in lockstep but each
//  counts a jiffy only while it has a voice on, so the block above carries stream 0's
//  count (SID_POS_TICK) and stream 1 publishes its own pair here -- a reader following
//  the right-hand half reads this, and one following the left reads the block. In the
//  free run above taskState (main.asm reserves and asserts it). Written by sid.lib.
.const sidPosTick2 = $4048
//  The second stream's tune flag: stream 0's is `sidFlag` ($CFA3), and a pair plays
//  two streams that can each set their own, so stream 1's FLG operand lands here.
//  Both are zeroed when a player claims the SID. Reserved by main.asm.
.const sidFlag2 = $404A
//  The measure each stream last declared with MS#: a plain 16-bit 0-999 value, stream
//  0 first. The command declares where the music was placed, and nothing advances it,
//  so this is not a position -- SID_POS_TICK/sidPosTick2 are the played count. Both
//  are zeroed when a player claims the SID. Reserved by main.asm.
.const sidMeasure = $404B
.const sidMeasure2 = $404D

// --- Semaphore pool ---
.const MAX_SEMAPHORES = 4     // counting semaphores for task synchronisation (0=unavailable, 1-255=available slots)

// --- Task states ---
.const TA_DEAD   = 0          // slot free / task terminated
.const TA_ALIVE  = 1          // task running (scheduled)
.const TA_PAUSED = 2          // task suspended (skipped by scheduler)
.const TA_SLEEPING = 3        // task sleeping (timed block, skipped by scheduler)
.const TA_SWAPPED = 4         // task evicted from the pool (code not resident; skipped by scheduler)
//  hookRun (frame-split.inc) asks one question of all five -- `and #%00000011` -- and
//  calls the task's frame hook only when it is not 0, because a hook is code. DEAD (0)
//  and SWAPPED must therefore both land on 0, which is what makes SWAPPED 4 and not 5.
//  A new state whose code is not resident has to clear the same mask: 5, 6 and 7 would
//  all read as resident.
.assert "TA_SWAPPED is invisible to hookRun's state mask", (TA_SWAPPED & %00000011), 0

// --- REU bounce buffer -- the scroll's 7680B pixel round-trip, 960B matrix
// round-trip, and kReuFillC64's 1-byte fill. Lives in the dead
// REU_CHAR_SHADOW region ($A000-$BFFF, never read). ---
.const REU_BOUNCE = $A000     // scroll/fill bounce (max 7680B: $A000-$BDFF)

// --- Per-task REU workspace ---
//  Scratch the kernel never manages: slot n owns REU_WS_BASE + n * REU_WS_SIZE,
//  and a task derives its own base from its slot (syscall 7 returns it), so the
//  region costs the kernel no call and no table entry. Four banks come off the
//  top of the FS data region to pay for it -- see reu-fs.inc's capacity comment.
.const REU_WS_BASE = $F80000  // bank 248
.const REU_WS_BANK = REU_WS_BASE >> 16  // its bank byte: '>' selects bits 8-15 (which
                                //   are 0 here), so a site that seats $DF06 must take
                                //   the bank from this constant, never from '>' BASE
.const REU_WS_SIZE = $1000    // 4KB per slot: MAX_TASKS x this = $14000 (banks 248-249)

// --- Block IPC frames ---
//  One 64KB bank of 256-byte frames for ipc.lib's block channels: frame n is at
//  REU_IPC_BASE + n * 256, so its address is lo 0, hi = n, bank = IPC bank. Bank
//  250, held out of the FS data region like the workspace above.
.const REU_IPC_BASE = $FA0000 // bank 250
.const REU_IPC_FRAME = 256    // one frame per page: lo 0, hi = the frame index

// --- REU filesystem format signature/version (slot 0) ---
.const REU_FS_SIGNATURE = $A5
.const REU_FS_VERSION   = 2      // slot 0 +0; 0/absent = legacy flat image

// --- REU filesystem directory entry flags (byte 0 of a 32-byte entry) ---
//  The only flags there are: a tombstone keeps its extent for compact, a hidden
//  entry is left out of a listing (attrib +h/-h), and a read-only entry is one
//  kReuDelete and kReuRename refuse, so the files a task or
//  the kernel reads cannot be deleted by accident. tools/build-reu.ps1 sets it on
//  the files an image is built with, and attrib.com sets and clears it on the
//  machine. It does not guard kReuWriteAt: a file record carries no flags.
.const REU_FS_F_DELETED  = $80
.const REU_FS_F_HIDDEN   = $20   // dir and BASIC's DIR leave it out; dir /h shows it
.const REU_FS_F_READONLY = $40
.const REU_FS_F_DIR      = $10   // directory entry: no data; parent at +22..+23
// Directory entry extra bytes: +22..+23 parent slot (0 = root), +24..+31
// reserved zero. Names/components are 1..11 chars; explicit paths are at most
// 31 characters in v1. The search path is the root ASCII file path.cfg, one
// directory path per line; it is not stored in directory flags.
.const REU_FS_PATH_MAX   = 31

// --- Dynamic task loader ---
.const MAX_DYN_TASKS     = 8
.const MAX_MALLOC_BLOCKS = 8   // kMalloc block-table entries
//  Shared-code residency records -- one per distinct reentrant BINARY
//  resident at once (not per running instance -- that's MAX_DYN_TASKS).
//  pcPool's shared-record dedup packs one bit per record into a
//  single-byte bitmask (POOLRS), so this must stay <= 8 -- asserted in
//  src/tasks/dynamic/shell.inc.
.const MAX_RESIDENTS = 4

// --- Dynamic kernel libraries ---
.const MAX_LIBS = 16

// --- Keyboard repeat and cursor blink (in ticks, ~60 Hz) ---
//  REAL-TIME values: 30 ticks is ~500 ms on a machine running at 100%.
//  `speed.com` scales all three by the machine's speed (a left/right shift
//  by `sysSpeedShift`) before poking the kernel, so a 200% machine gets
//  60/60/12. They are shared with the task build because the command is a
//  task: it derives the pokes from these and never from the live values,
//  which is what makes running `speed` twice a no-op.
.const KEYB_INITIAL = 30       // delay before the first repeat (~500 ms)
.const KEYB_REPEAT  = 6        // ticks between repeats (~100 ms)
.const BLINK_RATE   = 30       // cursor blink interval per toggle (~500 ms)
