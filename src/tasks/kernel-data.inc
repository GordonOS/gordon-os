// ==========================================
//  kernel-data.inc -- shared kernel-data address aliases
// ==========================================
//  Resolved addresses from the kernel build (kernel.inc / kernel-vars.inc
//  / main.asm) -- NOT stable jump-table entries. Keep in sync with the
//  kernel; src/main.asm .asserts the critical ones, so a kernel move
//  fails the kernel build instead of breaking tasks silently. The build-time
//  gate tools/check-layout-consistency.py also compares every `$` constant
//  in this file (and the C runtime's fixed kernel addresses) with build/main.sym.
//
//  Imported ONCE from tools/assemble-tasks.asm. KickAssembler symbols are
//  global across all segments, so task sources must NOT re-define these.

// 24-bit FS offset macros (FSCopy/FSAdd16/FSAddPage/FSToReuAddr). Imported
// here because this file is imported exactly once for the whole task/lib
// assembly -- a second import would re-define the macros (KickAssembler
// symbols, macros included, are global across all segments).
.import source "kernel/fs-offset.inc"

// Task header constants (HDR_*, KF_*, LIB_*) come from
// src/kernel/task-header.inc, imported once by the assemble-tasks preamble --
// not from this file.

// Kernel constants shared with the kernel build: MAX_TASKS, MAX_SEMAPHORES,
// TA_*, REU_BOUNCE, REU_FS_SIGNATURE, MAX_DYN_TASKS, MAX_MALLOC_BLOCKS,
// MAX_RESIDENTS, MAX_LIBS. Imported here (like fs-offset.inc above) since
// this file is imported exactly once for the whole task/lib assembly.
.import source "kernel/kernel-shared.inc"

.const taskState         = $4050
.const totalTasks        = $4064
.const taskPriority      = $408D
.const screenAlloc       = $40B5
.const blinkRate        = $F0      // cursor blink interval (runtime-settable via blink.com)
//  The pointer device this machine has: 0 = off, 1 = 1351. The `mouse` command
//  is the only writer; the task that talks to the device is the reader, and
//  mouse.lib reads the hardware rather than this byte.
.const mouseKind        = $E530
//  The machine's speed relative to real time, as a signed exponent: 1 = 200%,
//  0 = 100%, -1 = 50%. `speed.com` is the only writer (it accepts powers of
//  two only) and it also derives the kernel's blink/key-repeat ticks from it.
//  sid.lib shifts the tune's pitch and its ticks-per-jiffy delay by it, and a
//  task that paces itself in displayed frames shifts its own durations by it.
.const sysSpeedShift    = $E531
.const kbFocus          = $E1FF
.const gfxColorPending  = $0FCA    // 1 = apply the display owner's colours at the next frame start
//  Every task's frame state (src/kernel/frame-state.inc, docs/kernel.md "Frame
//  state"), indexed by slot: fine scroll (bits 0-2) and RSEL/CSEL (bit 3), and the
//  frame hook (Hi = 0: none; set Hi = 0, then Lo, then Hi).
.const taskFineD011     = $0AA0
.const taskFineD016      = $0AB4
.const taskHookLo       = $FFA5
.const taskHookHi        = $FFB9
//  Raster splits (src/kernel/frame-split.inc): in a hook, ask for the next split this
//  frame with the line (0-255; NTSC 14-255) in splitLineLo and 0 in splitLineHi.
.const splitLineLo       = $FFCF
.const splitLineHi       = $FFD0
.const crashSlot        = $4010  // the task BRK killed ($FF = none) -- main.asm
.const crashPcLo        = $4011  // ...and the address of its BRK
.const crashPcHi        = $4012
//  Loader error parked for a self-evicted caller's cold restart (dynload.inc).
//  dlPendingErr is 0 for none, else the loader error code; dlPendingSlot names
//  the caller task. The shell's cold-restart path reports and clears it.
.const dlPendingErr     = $529A
.const dlPendingSlot    = $529B
.const keybHeld         = $E214    // the key currently held, $FF = none. A LEVEL: the IRQ
                                   // scan sets it on a press and leaves it until the key
                                   // is released, so a task can test "is this key down" --
                                   // a paddle or a smooth cursor needs that. kReadKey is
                                   // the EVENT side of the same scan and delivers on its
                                   // repeat cadence (KEYB_INITIAL, then KEYB_REPEAT), not
                                   // once per tick. IRQ-written, so read it in one `lda`.
                                   // It tracks the keyboard whatever the focus is, so a
                                   // task must gate on its own `kbFocus` before acting.
.const keybCount        = $E216    // keyboard ring buffer (IRQ-owned -- SEI before use)
.const keybHead         = $E217
.const keybTail         = $E218
.const keybBuffer       = $E219
.const keybRepeatPatch  = $E54A    // operand byte of lda #KEYB_REPEAT (keyboard.inc)
.const keybInitialPatch = $E55F    // operand byte of lda #KEYB_INITIAL (keyboard.inc)
.const taskParent        = $4119
.const taskCwdLo         = $0F72    // per-task cwd directory slot low bytes (20)
.const taskCwdHi         = $176F    // per-task cwd directory slot high bytes (20)
//  Counting semaphores (kernel.inc MAX_SEMAPHORES = 4). Index 0 is the SCREEN
//  lock -- never touch it from a task; 1-3 are yours, via syscall 10 (acquire,
//  X = index, blocks by yielding while the count is 0) and syscall 11 (release,
//  X = index). A task sets the initial count with a plain store to semCount+X
//  (one byte, atomic). Ownership is tracked in the kernel only, and semOwner is
//  best-effort: a single byte cannot record several holders of a counting
//  semaphore -- only the task that took the last slot (the 1->0 transition) is
//  named, and only that case is auto-released if it dies.
// (MAX_SEMAPHORES comes from kernel-shared.inc, imported above.)
.const semCount          = $E120   // 4 bytes: 0 = unavailable, 1-255 = free slots
.const semOwner          = $E124   // 4 bytes: owner task, or $FF for none
.const cmdArgsBuf        = $4276
.const reuFsDirBaseLo    = $425D
.const reuFsDirBaseHi    = $425E
.const reuFsDirBaseBank  = $425F
.const reuFsCapacityLo   = $4263
.const reuFsCapacityHi   = $4264
.const reuFsCapacity2    = $4265    // 24-bit capacity MSB
.const reuTotalBanks     = $4266
.const reuFsEnabled      = $4268
.const reuFsDataBaseLo   = $4260
.const reuFsDataBaseHi   = $4261
.const reuFsDataBaseBank = $4262
.const reuFsPtr          = $426A    // FS offset (find/save/load scratch) -- 24-bit
.const reuFsRemain       = $426D    // FS size (find/save/load scratch)
.const reuFsFile         = $426F    // entry page scratch (save/rename)
.const reuFsLen          = $4271    // entry index scratch (save/rename)
.const reuFsFlags        = $4273    // page counter scratch
.const reuFsName         = $4274    // name pointer scratch
.const reuDirBuf        = $13D4    // 256B directory page buffer
.const reuDirPage       = $404F    // the directory page reuDirBuf holds ($40+: none)
.const osName            = $AD0    // kernel string (init.inc)
.const osVersion         = $AD9    // kernel string (init.inc)
//  The sprite shadow base (kernel label sprShReg) -- the block the raster
//  commit publishes to $D000-$D02E every frame. It is the middle field of the
//  per-task state: 24B of sheet records come before it, 8B of frame indices
//  after. Tasks read it for diagnostics only; the API is write-only.
//  Offsets + macros: src/tasks/sprite-shadow.inc. Pinned by src/main.asm.
.const sprShadow         = $CFBC
//  Sheet records, per sprite: the 24-bit REU FS offset of frame 0. `Hi = 0`
//  means unresolved -- bank 0 is never an FS data bank (the FS data area is
//  banks 5-251), which is what lets a zeroed block read as "no sheet".
//  A library (src/libs/sprite.asm) resolves them; the kernel re-DMAs from them.
.const spriteSheetLo      = $CFA4
.const spriteSheetMid     = $CFAC
.const spriteSheetHi      = $CFB4
//  The frame last asked for, per sprite. It is what the kernel re-DMAs into the
//  slot when this task's surface takes the display, so a task comes back to the
//  art it left.
.const sprFrameIdx        = $CFE3
//  Kernel routine: DMA frame X of sprite A's sheet into the slot. The library's
//  kSpriteFrame calls it; the kernel's install calls it once per sprite to
//  restore a returning display owner's art.
.const sprFrameDma        = $1CC0
//  Kernel routine: hand the sprite state to the task whose surface is displayed.
//  The scheduler calls it on every context switch, and the library calls it at
//  the top of every setter -- that is what stops a write from landing in the
//  previous owner's live state. Idempotent and cheap when the display has not
//  changed. Clobbers A, X, Y, kPtr (callers that need kPtr keep a copy).
.const sprInstall         = $EC17
//  Per-frame counter, incremented by the NMI frame service once per frame, below
//  the picture (PAL raster line 300, NTSC 13). A task updates ONCE PER FRAME by waiting for this byte to change instead
//  of once per scheduler tick: the tick is 59.2 Hz and the display 50.1 Hz, so
//  per-tick animation is sampled unevenly. Compare for CHANGE only -- 8-bit, and
//  it wraps.
.const frameCount         = $CFFF
.const sprBusy            = $CFFD  // kSpritePos raises it around a position's stores (sprite.inc)
//  The tune's flag byte: the operand of the last FLG command a stream executed.
//  Zeroed when a player claims the SID, so a tune always starts at 0.
//  It is a LEVEL, not a queue -- a reader that polls sees only the newest value,
//  and two changes between polls collapse into one. Nothing in the kernel reads
//  it; a task reads it to follow the music (change the border, start an
//  animation, switch a screen) exactly as the original player's host programs
//  did. This byte is stream 0's -- a mono tune is stream 0 -- and a pair's second
//  stream writes `sidFlag2` instead (`kernel-shared.inc`), so the two halves cannot
//  overwrite each other's flag.
.const sidFlag            = $CFA3

.const taskLo            = $E1C8
.const taskHi            = $E1DC
.const taskShadowFlag    = $19EB
.const taskShadowHi      = $19FF
.const taskGfxReuLo      = $41D1   // per-task bitmap REU address (lo)
.const taskGfxReuHi      = $41E5   // per-task bitmap REU address (hi)
.const taskGfxReuBank    = $41F9   // per-task bitmap REU bank
.const taskGfxBorder     = $420D   // per-task border colour ($D020); bg0/bg1/bg2 follow at +20/+40/+60
.const screenKind        = $41BD   // per-task bitmap mode (0=none, 2=std, 3=mc)
.const curTask           = $FD     // currently-running task slot (scheduler ZP)
.const dynTaskOriginLo   = $CA99
.const dynTaskOriginHi   = $CAA1
.const dynTaskSizeLo     = $CAA9
.const dynTaskSizeHi     = $CAB1
.const dynTaskId         = $CAB9
//  Per-dyn-slot 16-bit library mask: what each loaded task DECLARED, minus
//  whatever `kLibHold` handed back (so a music task's mask is exactly what it
//  kept -- {sid.lib}, plus sprite.lib when it drives sprites). It is the only
//  task-visible record of "this task uses sid.lib"
//  -- the SID owner itself lives in the library's private data, which no task
//  can address -- and `kill` reads it to clean up a killed player's drone.
//  sid.lib = bit 5 of the LOW byte (lib id 5); index by dyn slot, mapping to a
//  task through dynTaskId above. Addresses read from build/main.sym and pinned
//  in docs/memory-map.md -- a kernel move must update them here too.
.const dynTaskLibMaskLo  = $CD97
.const dynTaskLibMaskHi  = $1A13
.const dynTaskLibMaskTop = $0AC8
.const dynTaskResidency  = $CAD1
//  How many instances the residency record has. `ps` reads it through the
//  instance's `dynTaskResidency` to tell a genuinely shared instance from a lone
//  one that is merely attached. Address from build/main.sym.
.const resRefCount       = $CB02
.const dynTaskCount      = $CAE1
.const dynTaskStartPage  = $CAC1
.const dynTaskPageCount  = $CAC9
.const dynTaskFlags      = $CAD9
.const resStartPage      = $CAFA
.const resPageCount      = $CAFE
.const poolBitmap        = $CB07
.const mallocOwner       = $CB16
.const mallocStartPage   = $CB1E
.const mallocPages       = $CB26
.const mallocSwapped     = $CB2E
.const mallocCount       = $CB36
.const dynTaskRamStartPage = $CB37
.const dynTaskRamPages   = $CB3F
.const FONT_REC_LO     = $19DB   // REU-only font: FS data-area offset (24-bit)
.const FONT_REC_MID    = $19DC
.const FONT_REC_HI     = $19DD

// --- Dynamic kernel libraries ---
//  Runtime state (mutated by libLoad/libFree) + read-only descriptors
//  (name ptrs, entry counts, eager flags). The shell's `pool` command
//  walks these to list loaded libraries.
.const libStartPage    = $186F    // $FF = not loaded
.const libPages        = $1887
.const libRefCount     = $189F
.const libNameLo       = $CD0C
.const libNameHi       = $CD24
.const libEntryCount   = $CD3C
.const libEager        = $CD54

// --- The line editor's view of the kernel (kReadString lives in string.lib) ---
//  The editor runs as library code but drives the kernel's own cursor, blink and
//  char shadow, so it needs these internals. main.asm asserts every one of them:
//  if the kernel side moves, the build fails until this list is updated.
.const blitChar          = $EFF8   // A = screen code, X = col, Y = row: one glyph, no cursor
.const pcShadowChar      = $CE93   // mirror kArg+6 into the char shadow at the cursor (SEI held)
.const scanOrYield       = $CC75   // the next key, or $FF after parking the task once
.const cursorCol         = $E11A
.const cursorRow         = $E11B
.const blinkTick         = $E22A
.const cursorVisible     = $E22B
.const cursorOn          = $E22C
.const taskTextColor     = $CBB7   // per-task text colour (fg nibble)
.const gfxCellRowLutLo   = $19A9   // row * 40, lo -- the video-matrix row base
.const gfxCellRowLutHi   = $19C2
.const readStrBuf        = $4008   // kReadString's per-task state: the switch block
.const readStrLen        = $400A
.const readStrMax        = $400B
.const readStrPos        = $400C
.const readStrStartRow   = $400D
.const readStrLost       = $400E   // 1 = the line was left unfinished on losing focus
.const readStrMode       = $400F   // bit 7 = the editor keys are wanted; bits 0-5 = line start column

// --- screen.lib's view of the kernel (kShareScreen and the other screen calls) ---
//  Asserted in main.asm like the line editor's list above.
.const screenOwner       = $40C9   // per-task: $FF = owns its surface, else the owner's slot
.const taskCursorColor   = $CBCB
.const taskScrollTop     = $CD6D
.const taskScrollBottom  = $CD81
.const taskGfxBg0        = $4221   // (= taskGfxBorder + 20)
.const taskGfxBg1        = $4235
.const taskGfxBg2        = $4249
.const doGfxSwitch       = $EDE1   // kArg = from task, X = to task: swap the displayed surface
.const surfFreeSlot      = $F152   // X = owner: release its REU surface slot
