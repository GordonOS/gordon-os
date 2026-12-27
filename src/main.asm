// ==========================================
//  GordonOS -- Preemptive multitasking kernel
//  Target: Commodore 64 (6510, ~1 MHz)
//  Assembler: KickAssembler v5.25
// ==========================================
//
//  === FOR AI AGENTS / NEW DEVELOPERS ===
//  Full documentation in project root:
//    README.md              -- overview + quick start
//    architecture.md        -- kernel internals, data structures
//    programmers-guide.md   -- syscall API, task patterns
//    future-improvements.md   -- roadmap
//
//  === BUILD ===
//    ninja -C build -t clean && ninja -C build
//    Output: build/gordon-os.prg
//    Requires: KickAssembler v5.25, Java JDK, Ninja, VS64
//
//  === MEMORY MAP ===
//    $0801    BASIC loader (SYS 2064)
//    $0810    Kernel code (this file + imports)
//    $4000    Kernel data -- TCB table (MAX_TASKS x 257 bytes)
//             + tcbLo/Hi, taskState, totalTasks, screen arrays,
//               REU tables, task priorities, data heap
//    $E000    Kernel utility library (jump table + routines)
//    $FFFA    NMI vector -> nmiHandler (nmi.inc: the frame timer, RUN/STOP+RESTORE)
//    $FFFE    IRQ vector -> irqHandler
//
//  === SOURCE FILES (import order) ===
//    kernel/kernel.inc    -- MAX_TASKS=20, TCB_SP=0, TCB_STACK=1
//                            CIA timer $4100 (~60 Hz), ZP $F1-$FF, GFX_SLOT_COUNT=28
//    kernel/init.inc      -- boot: bank KERNAL, set vectors,
//                            initTCB (compile-time tasks),
//                            initTCB_ptr (runtime spawn),
//                            start CIA timer, enter task1 via RTI
//    kernel/scheduler.inc -- switchTask (stay, or save stack -> TCB,
//                            findNextAlive, restore TCB -> stack),
//                            restoreStack, reschedule
//    kernel/irq.inc       -- irqHandler (PHA,TXA:PHA,TYA:PHA,
//                            ack CIA, JSR switchTask),
//                            irqRet (PLA:TAY,PLA:TAX,PLA,RTI)
//    kernel/syscall.inc   -- dispatcher (PHP/PLA save SR, SEI),
//                            sysExit(0), sysSpawn(1), sysKill(2),
//                            sysYield(3), sysPause(4), sysResume(5),
//                            sysSetPrio(6), sysGetTid(7),
//                            (8/9 unused -> syscallBad no-op),
//                            sysSemWait(10), sysSemSignal(11),
//                            sysThreadSpawn(12),
//                            findFreeSlot, shrinkTotalTasks,
//                            transferFocusAway
//    kernel/kernel.asm    -- jump table at $E000 + imports:
//                            kernel-vars.inc, screen-io.inc,
//                            keyboard.inc, string.inc, semaphore.inc,
//                            screen-lock.inc, task-util.inc,
//                            screen-mgmt.inc, gfx.inc ($F063)
//    kernel/kernel-vars.inc -- kernel vars; taskLo/taskHi live in its $E1C8 band spare
//    kernel/reu.inc       -- REU DMA routines ($5CA6)
//    kernel/math.inc      -- mul16, div16, random
//
//  === ARCHITECTURE SUMMARY ===
//    Scheduler:  Round-robin, CIA #1 Timer A tick (~60 Hz)
//    Switch:     Full $0100-$01FF saved/restored per task via REU DMA
//    TCB:        257 bytes (savedSP + 256-byte stack image)
//    Stack frame: 8 bytes at $01F8-$01FF, savedSP=$F7
//    RTS +1 bug:  Store irqRet-1 (6502 RTS adds 1)
//    States:      taskState[] = 0=DEAD, 1=ALIVE, 2=PAUSED, 3=SLEEPING
//                 totalTasks grows on spawn, shrinks on exit
//    Reentrant:   task-private dataPtr ($F1-$F2) per instance
//                 data heap at $1C00-$1FFF, bump-allocated
//    Reentrancy:  Syscall dispatcher does SEI; CLI on return
//
//  === SYSCALLS ===
//    Number goes in A, then jsr syscall. Prefer the SYS_* names defined in
//    kernel/syscalls.inc (see syscall.md); the numbers must match
//    syscallTbl in kernel/syscall.inc.
//    lda #SYS_EXIT;        jsr syscall  -> 0  exit (never returns)
//    lda #SYS_SPAWN;       jsr syscall  -> 1  spawn (spawnPtr=$F7-$F8 = addr)
//    lda #SYS_KILL;        jsr syscall  -> 2  kill (X = target index)
//    lda #SYS_YIELD;       jsr syscall  -> 3  yield (resumes at JSR+3)
//    lda #SYS_PAUSE;       jsr syscall  -> 4  pause (X = target index)
//    lda #SYS_RESUME;      jsr syscall  -> 5  resume (X = target index)
//    lda #SYS_SETPRIO;     jsr syscall  -> 6  setprio (X=target, kArg+1=prio 0-5)
//    lda #SYS_GETTID;      jsr syscall  -> 7  gettid (returns curTask in A)
//        8-9 are no-ops (unassigned)
//    lda #SYS_SEMWAIT;     jsr syscall  -> 10 semWait (X = semaphore index; yields
//                                            while it is 0)
//    lda #SYS_SEMSIGNAL;   jsr syscall  -> 11 semSignal (X = semaphore index)
//    lda #SYS_THREADSPAWN; jsr syscall  -> 12 threadSpawn (child named parent.N;
//                                            kArg+6/+7 = zpBase/zpLen, caller's)
//    lda #SYS_SLEEP;       jsr syscall  -> 13 sleep (kArg+1 = ticks, resumes after N)
//
//  === IMPORT FILES ===
    .pc = $0801

    // BASIC loader: 10 SYS 2064
    .byte $0c, $08, $0a, $00, $9e, $32, $30, $36, $34, $00, $00, $00

    .pc = $0810

    // --- Kernel source (code at $0810+) ---
    .import source "kernel/kernel.inc"   // constants + ZP (no code)
.import source "kernel/fs-offset.inc" // 24-bit FS offset macros (no code, no .pc)
    .import source "kernel/syscalls.inc" // syscall numbers (SYS_*) -- shared with tasks
    .import source "kernel/init.inc"     // boot + TCB builders
    .import source "kernel/scheduler.inc"// context switch
    .import source "kernel/irq.inc"      // IRQ handler
    .import source "kernel/syscall.inc"  // syscall API
    .import source "kernel/kernel.asm"   // kernel utility library ($C800 bitmap, $E000 kernel)
    .encoding "screencode_mixed"     // screen codes for task code

    .import source "kernel/reu.inc"      // REU DMA routines ($C800+)
    .import source "kernel/math.inc"     // math utilities

// ==========================================
//  Dynamic task loader tables (in $C800-$CFFF)
// ==========================================
.pc = $CA99                   // pinned -- kernel-data.inc aliases + task binaries bake this base in

dynTaskOriginLo:   .fill MAX_DYN_TASKS, 0
dynTaskOriginHi:   .fill MAX_DYN_TASKS, 0
dynTaskSizeLo:     .fill MAX_DYN_TASKS, 0
dynTaskSizeHi:     .fill MAX_DYN_TASKS, 0
dynTaskId:         .fill MAX_DYN_TASKS, $FF
dynTaskStartPage:  .fill MAX_DYN_TASKS, 0
dynTaskPageCount:  .fill MAX_DYN_TASKS, 0
dynTaskResidency:  .fill MAX_DYN_TASKS, $FF
dynTaskFlags:      .fill MAX_DYN_TASKS, 0
dynTaskCount:      .byte 0

// --- Shared-code residency records (name-keyed, 10B each) ---
//  Reentrant binaries share ONE loaded copy; records key on the
//  binary name (pointer into the per-slot dynTaskNameBuf).
resNameLo:         .fill MAX_RESIDENTS, 0
resNameHi:         .fill MAX_RESIDENTS, 0
resAddrLo:         .fill MAX_RESIDENTS, 0
resAddrHi:         .fill MAX_RESIDENTS, 0
resSizeLo:         .fill MAX_RESIDENTS, 0
resSizeHi:         .fill MAX_RESIDENTS, 0
resStartPage:      .fill MAX_RESIDENTS, 0
resPageCount:      .fill MAX_RESIDENTS, 0
resRefCount:       .fill MAX_RESIDENTS, 0
resCount:          .byte 0

// --- Pool bitmap ---
poolBitmap:        .fill POOL_BITMAP_BYTES, 0   // POOL_PAGES bits

// --- Generic page-granular malloc blocks (kMalloc/kFree) ---
//  One entry per live block. owner = GordonOS task slot ($FF = free);
//  swapped = pages freed, data preserved in the per-dyn-slot REU shadow.
mallocOwner:       .fill MAX_MALLOC_BLOCKS, $FF
mallocStartPage:   .fill MAX_MALLOC_BLOCKS, 0
mallocPages:       .fill MAX_MALLOC_BLOCKS, 0
mallocSwapped:     .fill MAX_MALLOC_BLOCKS, 0
mallocCount:       .byte 0

// --- Per-dyn-slot program-RAM block (KF_MALLOC_RAM) ---
//  startPage=$FF while swapped.
dynTaskRamStartPage: .fill MAX_DYN_TASKS, 0
dynTaskRamPages:     .fill MAX_DYN_TASKS, 0


// --- Per-slot dynamic task name buffers (12 B each) ---
//  Each dynamic task copies its name here so `ps`/`kill` show the
//  task's OWN name, not whichever dynamic task was loaded last.
dynTaskNameBuf:
    .fill MAX_DYN_TASKS * 12, 0
dynTaskNameLo:
    .for (var i = 0; i < MAX_DYN_TASKS; i++)
        .byte <(dynTaskNameBuf + (i * 12))
dynTaskNameHi:
    .for (var i = 0; i < MAX_DYN_TASKS; i++)
        .byte >(dynTaskNameBuf + (i * 12))

// --- Per-surface text/cursor colors ---
//  Foreground (color-RAM low nibble) per surface; kSetTextColor and
//  kSetCursorColor write these.
taskTextColor:   .fill MAX_TASKS, 0
taskCursorColor: .fill MAX_TASKS, 0


// ==========================================
//  Boot task code -- loads the shell from the host-built REU FS.
//  Lives right after the dyn tables; boot/bootEnd are referenced by init.inc.
// ==========================================
.pc = *
    .import source "tasks/boot.inc"
.label bootEnd = *

// --- kReadString's line resume (and the per-slot switch-block clear it needs) ---
//  In the run after the boot task, below the pinned lib descriptors.
    .import source "kernel/readstr-resume.inc"
//  The displayed task's per-frame work (fine scroll, frame hook), run from the NMI.
    .import source "kernel/frame-scroll.inc"
.assert "frame-scroll.inc fits below overlay.lib's entries", (frameScrollEnd <= $CCFA) ? 1 : 0, 1

// ==========================================
//  overlay.lib's call entries and name -- the 18 bytes below the lib descriptors
// ==========================================
//  Pinned against the descriptors at $CD0C, so the entries' addresses are fixed.
//  overlay.lib is LAZY: both entries start as `jsr libLazy`.
.pc = $CCFA "overlay.lib entries + name"
kOvInit:        jsr libLazy
kOvChange:      jsr libLazy
libNameOverlay: .text "overlay.lib"; .byte 0
.label ovlStubEnd = *
.assert "jumptable.inc alias: kOvInit moved", kOvInit, $CCFA
.assert "jumptable.inc alias: kOvChange moved", kOvChange, $CCFD
.assert "overlay.lib entries + name end at the lib descriptors", ovlStubEnd, $CD0C

// ==========================================
//  Dynamic kernel library descriptors.
//  Read-only, indexed by lib id. Lives in the free pocket after the
//  boot task (bootEnd) and before char-shadow.inc ($CE00).
//  libNameLo/Hi point at "<name>.lib\0" strings in kernel text;
//  libEntryCount = number of exposed call stubs per lib;
//  libEager = non-zero -> load at spawn (else lazy, first call).
//  PINNED at $CD0C: kernel-data.inc publishes libNameLo and libEager to tasks, so a
//  change in the size of what precedes them must not move them. The run between
//  bootEnd and $CD0C is free.
// ==========================================
.pc = $CD0C "lib descriptors (published, pinned)"
libNameLo:
    //  WARNING: THE ORDER OF THESE IS THE LIBRARY ID. It must match the LIB_*
    //  constants in src/kernel/task-header.inc: tasks put those ids in their
    //  libMask and libstubs.inc passes them to libLoad, so reordering here
    //  renumbers every task binary in the tree. tools/check-lib-ids.ps1
    //  compares this list against task-header.inc and fails the build on drift.
    //  ids 0-15 are the shipped libraries; 16-23 are the ABI v10 reserved slots.
    .byte <libNameTime, <libNameFswrite, <libNameGfx, <libNameFp, <libNameString
    .byte <libNameSid, <libNameIpc, <libNameSprite, <libNameMouse, <libNameFsread
    .byte <libNameJoy, <libNameScreen, <libNameSprmult, <libNameOverlay, <libNameStdio
    .byte <libNameDir
    .byte <libNameReserved16, <libNameReserved17, <libNameReserved18, <libNameReserved19
    .byte <libNameReserved20, <libNameReserved21, <libNameReserved22, <libNameReserved23
libNameHi:
    .byte >libNameTime, >libNameFswrite, >libNameGfx, >libNameFp, >libNameString
    .byte >libNameSid, >libNameIpc, >libNameSprite, >libNameMouse, >libNameFsread
    .byte >libNameJoy, >libNameScreen, >libNameSprmult, >libNameOverlay, >libNameStdio
    .byte >libNameDir
    .byte >libNameReserved16, >libNameReserved17, >libNameReserved18, >libNameReserved19
    .byte >libNameReserved20, >libNameReserved21, >libNameReserved22, >libNameReserved23
libEntryCount:
    .byte 3, 6, 13, 1, 8, 2, 2, 4, 1, 3, 1, 5, 5, 2, 8, 9  // 0-15
    .byte 0, 0, 0, 0, 0, 0, 0, 0                          // 16-23 reserved
libEager:
    .byte 0, 0, 1, 1, 0, 0, 0, 1, 1, 0, 0, 0, 1, 0, 0, 0  // 0-15: gfx/fp/sprite/mouse/sprmult eager
    .byte 0, 0, 0, 0, 0, 0, 0, 0                          // 16-23 reserved

// --- Per-dyn-slot library mask -- the 24-bit libMask each
//  dynamic task declared; dynFree reads it to release libraries.  The three
//  8-byte arrays live in free pockets (ABI v10 Option B layout). ---
.pc = $CD97
dynTaskLibMaskLo: .fill MAX_DYN_TASKS, 0
.pc = $1A13
dynTaskLibMaskHi: .fill MAX_DYN_TASKS, 0
.pc = $0AC8
dynTaskLibMaskTop: .fill MAX_DYN_TASKS, 0

// ==========================================
//  Per-task scroll region. Lives in the free pocket
//  $CD6D-$CDFF before char-shadow.inc ($CE00). Default 0..24 = whole
//  screen (current behavior).
// ==========================================
.pc = $CD6D
taskScrollTop:    .fill MAX_TASKS, 0
taskScrollBottom: .fill MAX_TASKS, 24
scrollSeedBuf:    .byte 0, 0

// ==========================================
//  Orphan free-list -- spawnCore pushes dead slots' wrong-size buffers here
//  before recycling so mixed-size churn stays recyclable. Lives in the
//  $4304-$4329 gap.
// ==========================================
.pc = $4304
freeListSize: .fill FREE_LIST_ENTRIES, 0
freeListLo:   .fill FREE_LIST_ENTRIES, 0
freeListHi:   .fill FREE_LIST_ENTRIES, 0

// --- dynNameBuf: persistent task-name scratch for the loader (12 B) ------
.pc = $ECCF
dynNameBuf: .fill 12, 0
.assert "dynNameBuf fits the ECCF pocket", (dynNameBuf + 12 <= $ECDC) ? 1 : 0, 1

// ==========================================
//  Dynamic task loader code -- sets its own .pc = $4310 (owns $4310-$529F)
// ==========================================
    .import source "kernel/dynload.inc"

// ==========================================
//  Static data block -- lib runtime tables + gfx LUTs + task font/shadow,
//  in the low-band hole at $189F+.
//  libStartPage/Pages/RefCount are indexed by lib id (0..15).
//  libJumpLo/Hi + libColdOp/Lo/Hi let libLoad patch each call's 3-byte
//  kernel jump entry in place.
// ==========================================
.pc = $186F
libStartPage:  .fill MAX_LIBS, $FF    // $FF = not loaded
libPages:      .fill MAX_LIBS, 0      // pool pages held
libRefCount:   .fill MAX_LIBS, 0      // resident tasks depending on it

//  LIB_CALLS is the width of both scan tables, and it is the ceiling the
//  library system actually has (docs/dynamic-libraries.md section 4). The
//  highest index in use is overlay.lib's kOvChange (55); 56-83 are free, and
//  raising the ceiling is this one constant -- the fill below the tables holds
//  `gfxRowLutLo` exactly where it is.
.const LIB_CALLS = 84           // 2 tables x LIB_CALLS = the 168B $18CF-$1976 run
                                //   time3 + fswrite6 + gfx13 + fp1 + string8
                                //   + sid2 (kSidPlay/kSidHush)
                                //   + ipc2 (kIpcPost/kIpcPick)
                                //   + sprite4 (kSpriteSheet/Frame/Pos/Reg)
                                //   + mouse1 (kMouseCall) + fsread3
                                //   + joy1 (kJoyCall) + screen5 + sprmult5
                                //   + overlay2 (kOvInit/kOvChange)
                                //   + stdio8 (kCrtPrintf/kCrtPuts/kCrtMalloc/kCrtFree/
                                //             kCrtToScreen/kCrtToAscii/kCrtSys/
                                //             kCrtScrCommon)
                                //   + dir9 (kDirResolve/kDirMkdir/kDirRmdir/
                                //           kDirGetCwd/kDirSetCwd/kDirSplit/
                                //           kDirOpenPath/kDirCreatePath/
                                //           kDirRenamePath)
                                //   = 73 in use
                                //  WARNING: a new call index costs one byte in each
                                //  table and nothing else; LIB_CALLS is what keeps
                                //  the pinned tail still.
.const LIB_CALLS_USED = 73      // call rows actually listed below

libJumpLo:
    .byte <kGetTime, <kSetTime, <kPrintTime                 // time 0-2
    .byte <kReuFormat, <kReuSave, <kReuDelete, <kReuRename  // fswrite 3-6
    .byte <kReuCreate, <kReuWriteAt                         // fswrite 7-8
    .byte <kPlot, <kLine, <kBox, <kFillBox                  // gfx 9-20
    .byte <kCircle, <kEllipse, <kFloodFill, <kGetPixel
    .byte <kClearBitmap, <kSetGfxColor, <kGfxChar, <kGfxString
    .byte <kFillMatrix                                      // gfx 21
    .byte <kFpCall                                          // fp 22
    .byte <kStrlen, <kStrcpy, <kStrcmp, <kSkipSpaces        // string 23-29
    .byte <kByteToHex, <kHexDigit, <kNibbleToHex
    .byte <kReadString                                      // 30: string.lib, the line editor
    .byte <kSidPlay, <kSidHush                              // 31-32: sid.lib
    .byte <kIpcPost, <kIpcPick                             // 33-34: ipc.lib
    .byte <kSpriteSheet, <kSpriteFrame, <kSpritePos        // 35-37: sprite.lib
    .byte <kSpriteReg                                      // 38: sprite.lib
    .byte <kMouseCall                                      // 39: mouse.lib (eager)
    .byte <kReuOpen, <kReuReadAt, <kReuDirEntry            // 40-42: fsread.lib
    .byte <kJoyCall                                         // 43: joy.lib
    .byte <kShareScreen, <kTakeScreenOwnership, <kViewScreen // 44-48: screen.lib
    .byte <kGetScrollRegion, <kSetCursorColor
    .byte <kSpriteVPos, <kSpriteVLook, <kSpriteVHide        // 49-53: sprmult.lib
    .byte <kSpriteVUpdate, <kSpriteVOff
    .byte <kOvInit, <kOvChange                              // 54-55: overlay.lib
    .byte <kCrtPrintf, <kCrtPuts, <kCrtMalloc, <kCrtFree  // 56-59: stdio.lib
    .byte <kCrtToScreen, <kCrtToAscii                     // 60-61: stdio.lib
    .byte <kCrtSys, <kCrtScrCommon                        // 62-63: stdio.lib
    .byte <kDirResolve, <kDirMkdir, <kDirRmdir            // 64-72: dir.lib
    .byte <kDirGetCwd, <kDirSetCwd, <kDirSplit
    .byte <kDirOpenPath, <kDirCreatePath, <kDirRenamePath
    .fill LIB_CALLS - LIB_CALLS_USED, 0                     // 73-83: unused, see below
libJumpHi:
    .byte >kGetTime, >kSetTime, >kPrintTime
    .byte >kReuFormat, >kReuSave, >kReuDelete, >kReuRename
    .byte >kReuCreate, >kReuWriteAt
    .byte >kPlot, >kLine, >kBox, >kFillBox
    .byte >kCircle, >kEllipse, >kFloodFill, >kGetPixel
    .byte >kClearBitmap, >kSetGfxColor, >kGfxChar, >kGfxString
    .byte >kFillMatrix
    .byte >kFpCall
    .byte >kStrlen, >kStrcpy, >kStrcmp, >kSkipSpaces
    .byte >kByteToHex, >kHexDigit, >kNibbleToHex
    .byte >kReadString                                      // 30: string.lib, the line editor
    .byte >kSidPlay, >kSidHush                              // 31-32: sid.lib
    .byte >kIpcPost, >kIpcPick                             // 33-34: ipc.lib
    .byte >kSpriteSheet, >kSpriteFrame, >kSpritePos        // 35-37: sprite.lib
    .byte >kSpriteReg                                      // 38: sprite.lib
    .byte >kMouseCall                                      // 39: mouse.lib (eager)
    .byte >kReuOpen, >kReuReadAt, >kReuDirEntry            // 40-42: fsread.lib
    .byte >kJoyCall                                         // 43: joy.lib
    .byte >kShareScreen, >kTakeScreenOwnership, >kViewScreen // 44-48: screen.lib
    .byte >kGetScrollRegion, >kSetCursorColor
    .byte >kSpriteVPos, >kSpriteVLook, >kSpriteVHide        // 49-53: sprmult.lib
    .byte >kSpriteVUpdate, >kSpriteVOff
    .byte >kOvInit, >kOvChange                              // 54-55: overlay.lib
    .byte >kCrtPrintf, >kCrtPuts, >kCrtMalloc, >kCrtFree  // 56-59: stdio.lib
    .byte >kCrtToScreen, >kCrtToAscii                     // 60-61: stdio.lib
    .byte >kCrtSys, >kCrtScrCommon                        // 62-63: stdio.lib
    .byte >kDirResolve, >kDirMkdir, >kDirRmdir            // 64-72: dir.lib
    .byte >kDirGetCwd, >kDirSetCwd, >kDirSplit
    .byte >kDirOpenPath, >kDirCreatePath, >kDirRenamePath
    .fill LIB_CALLS - LIB_CALLS_USED, 0                     // 73-83: unused

//  THE GROWTH RESERVOIR. Both tables are exactly LIB_CALLS bytes, so a new call
//  index costs one byte in each -- and that is what keeps `gfxRowLutLo`, and the
//  whole pinned tail behind it (`FONT_*`, the task shadows, libstubs.inc), from
//  moving. The two tables together are the 168-byte $18CF-$1976 run.
.label libThunkTablesEnd = *// --- The tail below the tables is pinned ---
//  `gfxRowLutLo` onward is ABI: gfx.asm, kernel.inc and kernel-data.inc each
//  alias these addresses and main.asm asserts every one, so nothing may be
//  emitted between `libThunkTablesEnd` and `gfxRowLutLo`. Keeping the two
//  tables' total at 168 bytes is what does it.

// --- ABI v10 Option B gap between the library low block and the pinned LUTs ---
.pc = $195F
dlPickRollByte:
    lda dlRollMask
    cpx #8
    bcc dlPrbDone
    lda dlRollMaskHi
    cpx #16
    bcc dlPrbDone
    lda dlRollMaskTop
dlPrbDone:
    rts
.label dlPickRollByteEnd = *
.assert "dlPickRollByte fits the $195F gap", (dlPickRollByteEnd <= $1971) ? 1 : 0, 1
.pc = $1971
libNameReserved: .text "r.lib"; .byte 0
.label libNameReservedEnd = *
.assert "libNameReserved fits to gfxRowLutLo", (libNameReservedEnd <= $1977) ? 1 : 0, 1
.label libNameReserved16 = libNameReserved
.label libNameReserved17 = libNameReserved
.label libNameReserved18 = libNameReserved
.label libNameReserved19 = libNameReserved
.label libNameReserved20 = libNameReserved
.label libNameReserved21 = libNameReserved
.label libNameReserved22 = libNameReserved
.label libNameReserved23 = libNameReserved
.pc = $1977
gfxRowLutLo:
    .for (var r = 0; r < 25; r++)
        .byte <($2000 + (r * 320))
gfxRowLutHi:
    .for (var r = 0; r < 25; r++)
        .byte >($2000 + (r * 320))

// Cell row offset: r*40 for r=0..24 (matrix nibble calculation)
gfxCellRowLutLo:
    .for (var r = 0; r < 25; r++)
        .byte <(r * 40)
gfxCellRowLutHi:
    .for (var r = 0; r < 25; r++)
        .byte >(r * 40)

// REU-only font -- the glyph data itself lives in the REU.
// 48B total, and downstream addresses depend on that size.
fontRecLo:      .byte 0          // current font FS data-area offset (24-bit)
fontRecMid:     .byte 0
fontRecHi:      .byte 0
fontC2:         .byte 0          // blitChar col/row stash across the glyph DMA
fontC3:         .byte 0
fontC6:         .byte 0          // blitCharSlot kArg+6/+7 stash
fontC7:         .byte 0
fontGlyphs:     .fill 8, 0       // 8-byte glyph DMA scratch
fontChar:       .byte 0          // fontGlyph's char stash (A clobber guard)
taskShadowFlag:    .fill MAX_TASKS, 0
taskShadowHi:      .fill MAX_TASKS, 0

    .import source "kernel/char-shadow.inc"   // .pc = $CE00 (free $CDA6-$DFFF)
    .import source "kernel/slot-shadow.inc"   // clearSlotShadows after it; later fragments set their own .pc
    .import source "kernel/libstubs.inc"      // .pc = $1A1B -- the lazy call cold path
    .import source "kernel/nmi.inc"           // the NMI: frame timer + RESTORE, after the stubs

// ==========================================
//  Sprite support -- sprite.inc sets its own
//  four .pc blocks. The 8 fixed sprite slots fragment the free space so badly
//  that the routines cannot share one pocket, hence:
//    $CD9F-$CDFF  sprBlkAddr + sprRestoreFrames, the 5 public stubs and
//                 sprPtrBytes
//    $1CC0-$1D3F  sprFrameDma          (128B pocket, below the data heap $1D40)
//    spriteCommit and sprInstall are in kernel.asm's code chains
//                 (sprite-commit.inc, spr-install.inc)
//    $CFA4-$CFFF  tables + state       (92B pocket, above char-shadow $CE00)
//  The call entries are NOT in the $FF7E-$FFF9 run's bottom: that run is the gfx
//  scratch's growth headroom. sid.lib's two entries and ipc.lib's two, with both
//  name strings, hold its bottom 28B ($FF7E-$FF99), kLibHold is pinned at $FFE6,
//  and the gap between them -- $FF9A-$FFE5 (76B) -- is free.
// ==========================================
    .import source "kernel/sprite.inc"

// --- sprite: region ends (each block's neighbour) ---
.assert "sprite: install helpers clear the scroll-region data", (scrollSeedBuf + 2 <= $CD9F) ? 1 : 0, 1
.assert "sprite: install helpers fit below the entry stubs ($CDDE)", (sprInstallHelpEnd <= $CDDE) ? 1 : 0, 1
.assert "sprite: sheet code + stubs fit below char-shadow ($CE00)", (sprStubEnd <= $CE00) ? 1 : 0, 1
.assert "sprite: char-shadow stays below the tune flag byte ($CFA3)", (charShadowEnd <= $CFA3) ? 1 : 0, 1
.assert "clearSlotShadows stays below the tune flag byte ($CFA3)", (slotShadowEnd <= $CFA3) ? 1 : 0, 1
.assert "libstubs must not grow past screen.lib's name at $1C58", (libStubsEnd <= $1C58) ? 1 : 0, 1
.assert "nmi.inc fits below screen.lib's name at $1C58", (nmiEnd <= $1C58) ? 1 : 0, 1
.assert "sprite: frame code fits below the data heap ($1D40)", (sprFrameEnd <= $1D40) ? 1 : 0, 1
.assert "sprite: tables fit below I/O ($D000)", (sprDataEnd <= $D000) ? 1 : 0, 1
//  kScrollRegionDown's stub sits in the $FFF6 pocket; the NMI/IRQ vectors begin
//  at $FFFA, so the stub block must end by then.
.assert "kernel: kScrollRegionDown stub moved", kScrollRegionDown, $FFF6
.assert "kernel: kScrollRegionDown stub fits below the vectors ($FFFA)", (kScrollRegionDownEnd <= $FFFA) ? 1 : 0, 1
.assert "sprite: API fits below the pinned dyn tables ($CA99)", (sprApiEnd <= $CA99) ? 1 : 0, 1
.assert "sprite: warm reset fits the freed $529E pocket", (warmSpriteResetEnd <= $52CD) ? 1 : 0, 1
.assert "sprite: pointer bytes fit below char-shadow ($CE00)", (sprPtrBytesEnd <= $CE00) ? 1 : 0, 1
//  The commit's two copy loops use abs,x, and a page crossing costs an extra
//  cycle per iteration (19 accesses/frame). Both must sit inside one page.
.assert "sprite: shadow does not straddle a page", ((sprShReg & $FF00) == ((sprShReg + 16) & $FF00)) ? 1 : 0, 1
.assert "sprite: colours do not straddle a page", ((sprShColour & $FF00) == ((sprShColour + 7) & $FF00)) ? 1 : 0, 1

// --- sprite: slot addresses are forced, so guard the regions they sit in ---
//  THE CHAR ROM BOUNDARY IS THE LOAD-BEARING ONE. $1000-$1FFF in VIC bank 0 is
//  character ROM to every VIC fetch, so a slot placed there renders font bytes
//  instead of art. Any slot must stay below $1000 or
//  this build fails.
.assert "sprite: no slot reaches the char ROM mirror ($1000)", (SPRITE_SLOT7 + 64 <= $1000) ? 1 : 0, 1
.assert "sprite: all 8 slots are 64-byte aligned", (((SPRITE_SLOT0&63) + (SPRITE_SLOT1&63) + (SPRITE_SLOT2&63) + (SPRITE_SLOT3&63) + (SPRITE_SLOT4&63) + (SPRITE_SLOT5&63) + (SPRITE_SLOT6&63) + (SPRITE_SLOT7&63)) == 0) ? 1 : 0, 1
.assert "sprite: slots start above the stack ($0200)", (SPRITE_SLOT0 >= $0200) ? 1 : 0, 1
.assert "sprite: slots clear the video matrix ($0400)", (SPRITE_SLOT7 + 64 <= $0400) ? 1 : 0, 1
.assert "sprite: the eight slots are one run ($0200-$03FF)", ((SPRITE_SLOT7 - SPRITE_SLOT0) == 7*64) ? 1 : 0, 1
.assert "sprite: slots in order, 64 bytes apart", ((SPRITE_SLOT1 - SPRITE_SLOT0 == 64) && (SPRITE_SLOT2 - SPRITE_SLOT1 == 64) && (SPRITE_SLOT3 - SPRITE_SLOT2 == 64) && (SPRITE_SLOT4 - SPRITE_SLOT3 == 64) && (SPRITE_SLOT5 - SPRITE_SLOT4 == 64) && (SPRITE_SLOT6 - SPRITE_SLOT5 == 64)) ? 1 : 0, 1
//  Nothing of the kernel may sit in the slots: a frame is DMA'd over its whole
//  64 bytes, so code or a table there (the syscall table's handler addresses, say)
//  would be replaced by sprite pixels. The kernel starts at $0801.
.assert "sprite: the kernel starts above the slots", ($0801 >= SPRITE_SLOT7 + 64) ? 1 : 0, 1
//  No slot is reserved for anything: eight slots, eight task sprites, and the
//  public calls reject only 8+ (out of range). A task that wants a mouse pointer
//  drives a sprite like any other.
.assert "sprite: every slot is a task slot (no reservation)", SPRITE_TASK_SLOTS, SPRITE_SLOT_COUNT
.assert "sprite: slot count is eight (the hardware maximum)", SPRITE_SLOT_COUNT, 8
.assert "sprite: enable mask is $FF at eight slots", SPR_ENABLE_MASK, $FF
//  The relocated routines must fit their reserved runs -- $1CBF is the last byte
//  before spriteFrame ($1CC0), and the spawnCore piece's ceiling is libStartPage
//  ($186F). The sprite gate is in the loader band; see sprite.inc.
.assert "sprite: moved sysExit fits below spriteFrame ($1CC0)", (sysExitMovedEnd <= $1CC0) ? 1 : 0, 1
.assert "sprite: moved spawnCore piece fits below libStartPage ($186F)", (spawnPieceEnd <= $186F) ? 1 : 0, 1
// --- sprite: task-facing ABI, mirrored in jumptable.inc ---
.assert "jumptable.inc alias: kSpriteSheet moved", kSpriteSheet, $CDDE
.assert "jumptable.inc alias: kSpriteFrame moved", kSpriteFrame, $CDE1
.assert "jumptable.inc alias: kSpritePos moved", kSpritePos, $CDE4
.assert "jumptable.inc alias: kSpriteCollide moved", kSpriteCollide, $CDE7
.assert "jumptable.inc alias: kSpriteReg moved", kSpriteReg, $CDEA
//  The task-side shadow header (src/tasks/sprite-shadow.inc) publishes these
//  offsets as an ABI; a layout change must fail here rather than corrupt tasks.
.assert "sprite-shadow.inc alias: SPR_SHD_SIZE changed", SPR_SHD_SIZE, 39
.assert "sprite-shadow.inc alias: SPR_SHD_COLOUR moved", (sprShColour - sprShReg), 24
.assert "sprite-shadow.inc alias: SPR_SHD_XHI moved", (sprShXHi - sprShReg), 16
.assert "sprite-shadow.inc alias: SPR_SHD_ENABLE moved", (sprShEnable - sprShReg), 32
.assert "sprite: slot owner table follows the shadow", (sprFrameIdx - sprShReg), SPR_SHD_SIZE
//  The live region is ONE CONTIGUOUS RUN in the saved block's own order, and
//  SPR_BLK_LEN is the length of both halves of a hand-over: if these disagree,
//  sprInstall would save a different set of bytes than it loads.
.assert "sprite: the per-task block is one run", SPR_BLK_LEN, (sprFrameIdx + SPRITE_SLOT_COUNT - sprLiveState)
.assert "sprite: the block is sheet/hi/shadow/frames in that order", (spriteSheetHi - sprLiveState), 16
.assert "kernel-data.inc alias: curTask moved", curTask, $FD
.assert "kernel-data.inc alias: sprLiveOwner moved", sprLiveOwner, $CFFB
.assert "kernel-data.inc alias: blitChar moved (string.lib's line editor)", blitChar, $EFF8
.assert "kernel-data.inc alias: pcShadowChar moved (string.lib's line editor)", pcShadowChar, $CE93
.assert "kernel-data.inc alias: scanOrYield moved (string.lib's line editor)", scanOrYield, $CC75
.assert "kernel-data.inc alias: cursorCol moved (string.lib's line editor)", cursorCol, $E11A
.assert "kernel-data.inc alias: cursorRow moved (string.lib's line editor)", cursorRow, $E11B
.assert "kernel-data.inc alias: blinkTick moved (string.lib's line editor)", blinkTick, $E22A
.assert "kernel-data.inc alias: cursorVisible moved (string.lib's line editor)", cursorVisible, $E22B
.assert "kernel-data.inc alias: cursorOn moved (string.lib's line editor)", cursorOn, $E22C
.assert "kernel-data.inc alias: taskTextColor moved (string.lib's line editor)", taskTextColor, $CBB7
.assert "kernel-data.inc alias: gfxCellRowLutLo moved (string.lib's line editor)", gfxCellRowLutLo, $19A9
.assert "kernel-data.inc alias: gfxCellRowLutHi moved (string.lib's line editor)", gfxCellRowLutHi, $19C2
.assert "kernel-data.inc alias: readStrBuf moved (string.lib's line editor)", readStrBuf, $4008
.assert "kernel-data.inc alias: readStrLen moved (string.lib's line editor)", readStrLen, $400A
.assert "kernel-data.inc alias: readStrMax moved (string.lib's line editor)", readStrMax, $400B
.assert "kernel-data.inc alias: readStrPos moved (string.lib's line editor)", readStrPos, $400C
.assert "kernel-data.inc alias: readStrStartRow moved (string.lib's line editor)", readStrStartRow, $400D
.assert "kernel-data.inc alias: readStrLost moved (string.lib's line editor)", readStrLost, $400E
.assert "kernel-data.inc alias: screenOwner moved (screen.lib)", screenOwner, $40C9
.assert "kernel-data.inc alias: taskCursorColor moved (screen.lib)", taskCursorColor, $CBCB
.assert "kernel-data.inc alias: taskScrollTop moved (screen.lib)", taskScrollTop, $CD6D
.assert "kernel-data.inc alias: taskScrollBottom moved (screen.lib)", taskScrollBottom, $CD81
.assert "kernel-data.inc alias: taskGfxBg0 moved (screen.lib)", taskGfxBg0, $4221
.assert "kernel-data.inc alias: taskGfxBg1 moved (screen.lib)", taskGfxBg1, $4235
.assert "kernel-data.inc alias: taskGfxBg2 moved (screen.lib)", taskGfxBg2, $4249
.assert "kernel-data.inc alias: doGfxSwitch moved (screen.lib)", doGfxSwitch, $EDE1
.assert "kernel-data.inc alias: surfFreeSlot moved (screen.lib)", surfFreeSlot, $F152
//  Task-side literals that must track the kernel: if the kernel side moves,
//  the build fails HERE so both sides are updated together (the alias files
//  are src/tasks/kernel-data.inc and src/tasks/sprite-shadow.inc).
.assert "kernel-data.inc alias: sprShadow moved", sprShReg, $CFBC
.assert "kernel-data.inc alias: sprFrameIdx moved", sprFrameIdx, $CFE3
.assert "kernel-data.inc alias: frameCount moved", sprFrameCount, $CFFF
.assert "kernel-data.inc alias: sprBusy moved", sprBusy, $CFFD
.assert "tune flag byte sits at $CFA3", sidFlagByte, $CFA3
.assert "sprite-shadow.inc alias: SPR_SLOT0 changed", SPRITE_SLOT0, $0200
.assert "sprite-shadow.inc alias: SPR_SLOT4 changed", SPRITE_SLOT4, $0300
.assert "sprite-shadow.inc alias: SPR_SLOT5 changed", SPRITE_SLOT5, $0340
.assert "sprite-shadow.inc alias: SPR_SLOT7 changed", SPRITE_SLOT7, $03C0
.assert "jumptable.inc alias: SPRITE_TASK_SLOTS changed", SPRITE_TASK_SLOTS, 8

// ==========================================
//  Data heap relocated to $1C00 (was $0400).
//  $0400-$07FF now free for bitmap video matrix.
// ==========================================

// ==========================================
//  Kernel data at $4000
// ==========================================
.pc = $4000                    // kernel data: the switch block, savedSP, two free gaps, per-task arrays ~= 1.0KB. Total ~= 1.1KB ($4000-$445D).

// --- The SWITCH BLOCK, $4000-$400E: one 15-byte REU transfer per switch direction ---
//  kArgDma moves exactly these bytes to and from the task's shadow (REU_KARG_BASE +
//  task x 16), so everything here is per-task state with no copy loop: kArg/kResult,
//  then kReadString's state, which a task can be preempted in the middle of.
//  The order is fixed by the asserts below; KARG_BLOCK_LEN is its size.
    .byte 0, 0, 0, 0, 0, 0, 0, 0   // $4000-$4007: kArg(4) + kResult(4)
readStrBuf:
    .word 0                     // saved buffer pointer for kReadString
readStrLen:
    .byte 0                     // current length (survives task switches)
readStrMax:
    .byte 0                     // max length (survives task switches)
readStrPos:
    .byte 0                     // cursor position within buffer (0..len)
readStrStartRow:
    .byte 0                     // saved cursor row on entry (for HOME)
readStrLost:
    .byte 0                     // 1 = the line was left unfinished on losing focus
                                //   (readstr-resume.inc resumes it)
readStrMode:
    .byte 0                     // bit 7: the caller wants the line-editor keys;
                                //   bits 0-5: the line's start column (prompt prefix)
.label kArgBlockEnd = *
.assert "the switch block starts at kArg ($4000)", kArg, $4000
.assert "kReadString's state follows kResult", readStrBuf, $4008
.assert "the switch block is KARG_BLOCK_LEN bytes", kArgBlockEnd - kArg, KARG_BLOCK_LEN

// --- the last crash, for the shell to report (irqBrk writes, shCrashReport reads) ---
//  Published to tasks (kernel-data.inc). crashSlot = $FF: nothing to report.
crashSlot:
    .byte $ff                   // the task BRK killed (set last, so it marks the PC valid)
crashPcLo:
    .byte 0                     // the address of its BRK
crashPcHi:
    .byte 0
.assert "kernel-data.inc alias: readStrMode moved", readStrMode, $400F
.assert "kernel-data.inc alias: crashSlot moved", crashSlot, $4010
.assert "kernel-data.inc alias: crashPcLo moved", crashPcLo, $4011
.assert "kernel-data.inc alias: crashPcHi moved", crashPcHi, $4012

// --- RUN/STOP+RESTORE: the task to break ($FF = none). nmiHandler writes it, the
//     timer tick (irqSleepDone) kills that task on its next turn and clears it. ---
breakReq:
    .byte $ff

// --- findNextAlive's all-idle fallback: the last key-waiter it skipped ($FF = none) ---
fnaWaiter:
    .byte $ff

// --- $4015-$401D: the SID player's published block and the tick counter ---
//  SID_POS_BLOCK (kernel-shared.inc): each voice's next-command offset at +0..+5 and
//  the song jiffies at +6..+7, one contiguous block sid.lib writes and a reader
//  (musedit) may trust. tickCount follows: incremented once per CIA Timer A interrupt
//  (src/kernel/irq.inc), the clock `kSidPlay` sleeps against -- a tick per jiffy --
//  which a display frame count cannot express (50.1 Hz against 59.2). 8-bit and
//  wrapping, so subtract two readings for the elapsed ticks.
sidPosBlock:
    .fill 8, 0
tickCountByte:
    .byte 0
.assert "SID_POS_BLOCK is the reserved block", sidPosBlock, SID_POS_BLOCK
.assert "tickCount is the byte after the SID block", tickCountByte, tickCount
// --- $401E-$401F: the second SID chip's published base ---
//  sidChip2Lo/Hi (kernel-shared.inc): a dual play writes the chip it drives
//  ($00,$00 = none) and clears the pair when it ends, so a hush, a reset or a
//  viewer can reach that chip without holding the player's state.
sidChip2LoByte:
    .byte 0
sidChip2HiByte:
    .byte 0
.assert "sidChip2Lo is the byte after tickCount", sidChip2LoByte, sidChip2Lo
.assert "sidChip2Hi follows it", sidChip2HiByte, sidChip2Hi
.pc = $4020 "savedSP"

// --- savedSP: the per-task saved SP, the only TCB data kept in C64 RAM ---
//  No per-task table of REU stack addresses is kept: REU_STACK_BASE is $0000, so a
//  task's stack image is at REU $00:(task)00, and stackDma and initTCB_ptr compute it
//  (low byte = offset, high byte = task).
savedSP:
    .fill MAX_TASKS, 0
.assert "REU_STACK_BASE is $0000 (stackDma/initTCB_ptr compute task*256)", REU_STACK_BASE, 0

// --- taskKeyWait: 1 = the task is parked in scanOrYield waiting for a key ---
//  findNextAlive skips such a task unless it can get a key now (it owns the display
//  and the ring holds one) or RUN/STOP+RESTORE has named it; the task stays TA_ALIVE,
//  so eviction, focus hand-over, pause and every taskState reader are unaffected.
//  Cleared for a slot by zeroSwitchShadow (spawn, cold restore, boot).
taskKeyWait:
    .fill MAX_TASKS, 0
.label taskKeyWaitEnd = *
.assert "taskKeyWait ends 8 bytes below taskState", taskKeyWaitEnd, $4048
// --- $4048-$404E: the pair's published second-stream state ---
//  sidPosTick2 (kernel-shared.inc): stream 1's played jiffies, because SID_POS_TICK
//  inside the block at $4015 belongs to stream 0. sid.lib writes it; a reader
//  following the right-hand half of a pair reads it.
sidPosTick2Byte:
    .byte 0, 0
.assert "sidPosTick2 is the reserved run above taskState", sidPosTick2Byte, sidPosTick2
//  sidFlag2 (kernel-shared.inc): stream 1's tune flag, because $CFA3 belongs to
//  stream 0. sid.lib writes it; any task can read it.
sidFlag2Byte:
    .byte 0
.assert "sidFlag2 follows sidPosTick2", sidFlag2Byte, sidFlag2
//  sidMeasure/sidMeasure2 (kernel-shared.inc): the measure number each stream last
//  declared with MS#, a plain 0-999 value. A tune declares it and never advances it,
//  so it says where the music has been placed, not where it has reached.
sidMeasureByte:
    .byte 0, 0
.assert "sidMeasure follows sidFlag2", sidMeasureByte, sidMeasure
sidMeasure2Byte:
    .byte 0, 0
.assert "sidMeasure2 follows sidMeasure", sidMeasure2Byte, sidMeasure2
// --- reuDirPage ($404F, published) -- the directory page reuDirBuf holds ---
//  reuDirPageDma writes the page number on every transfer, read or write: after
//  either one the buffer equals that page. A path that fills reuDirBuf any other
//  way writes a value of 64 or more first (dlPeekLibPages: $D4), and a path that
//  changes the buffer in place writes it back through reuDirPageDma before it
//  lets go of SEI. fsread.lib skips its page DMA when this byte names the page it
//  wants. $FF at boot: no page.
reuDirPage:
    .byte $ff
.assert "reuDirPage is at $404F", reuDirPage, $404F
.pc = $4050 "taskState (published)"

// --- Task state: 1=ALIVE, 0=DEAD ---
taskState:
    .fill MAX_TASKS, 0          // all DEAD; init.inc sets compile-time slots ALIVE

// --- Runtime task count (grows/shrinks) ---
totalTasks:
    .byte 0                     // set by init

// --- Task name pointers (indexed by slot) ---
taskNameLo:
    .fill MAX_TASKS, 0
taskNameHi:
    .fill MAX_TASKS, 0

// --- Task priority (1-255, higher = more slices) ---
taskPriority:
    .fill MAX_TASKS, 0
taskSliceLeft:
    .fill MAX_TASKS, 0          // slices remaining this round

// --- Virtual screen arrays ---
screenAlloc:
    .fill MAX_TASKS, 0          // 1 = task has a surface
screenOwner:
    .fill MAX_TASKS, 0          // $FF = owns, 0-7 = shares this task's surface

// --- Per-task data pointer arrays (for re-entrant tasks) ---
taskDataPtrLo:
    .fill MAX_TASKS, 0          // per-instance data buffer low byte
taskDataPtrHi:
    .fill MAX_TASKS, 0          // per-instance data buffer high byte
taskDataSize:
    .fill MAX_TASKS, 0          // bytes allocated for this instance (0 = none)

// --- Parent task tracking (for cascading kill) ---
taskParent:
    .fill MAX_TASKS, $ff        // $FF = no parent, else parent task index

// --- Thread index counter (per task, for naming) ---
taskThreadIdx:
    .fill MAX_TASKS, 0          // increments on each threadSpawn

// --- Thread name REU addresses (per-slot, for "parent.N" naming) ---
taskThreadNameReuLo:
    .fill MAX_TASKS, 0
taskThreadNameReuHi:
    .fill MAX_TASKS, 0

// --- Per-instance data heap (bump allocator) ---
// Starts after REU FS code (which can grow to ~$1D40 with bank-crossing DMA)
dataHeap:
    .word $1D40                 // next free byte in heap
dataHeapEnd:
    .word $2000                 // end of heap ($1D40-$1FFF = 704B)

// --- Per-task ZP DMA save/restore ---
taskZpBase:
    .fill MAX_TASKS, 0          // start of ZP region to save (0 = no ZP save)
taskZpLen:
    .fill MAX_TASKS, 0          // length of ZP region (0 = skip DMA)
taskZpReuLo:
    .fill MAX_TASKS, 0          // REU shadow address lo (precomputed at boot)
taskZpReuHi:
    .fill MAX_TASKS, 0          // REU shadow address hi

// --- Bitmap mode tracking (screen kind per task) ---
screenKind:
    .fill MAX_TASKS, 0          // 0=none, 1=text, 2=std bitmap, 3=mc bitmap

// --- Per-task bitmap REU slot addresses ---
taskGfxReuLo:
    .fill MAX_TASKS, 0
taskGfxReuHi:
    .fill MAX_TASKS, 0
taskGfxReuBank:
    .fill MAX_TASKS, 0

// --- Per-task bitmap VIC colors ---
taskGfxBorder:
    .fill MAX_TASKS, 0
taskGfxBg0:
    .fill MAX_TASKS, 0
taskGfxBg1:
    .fill MAX_TASKS, 0
taskGfxBg2:
    .fill MAX_TASKS, 0

// --- REU Filesystem state variables ---
reuFsDirBaseLo:     .byte 0
reuFsDirBaseHi:     .byte 0
reuFsDirBaseBank:   .byte 0
reuFsDataBaseLo:    .byte 0
reuFsDataBaseHi:    .byte 0
reuFsDataBaseBank:  .byte 0
reuFsCapacityLo:    .byte 0
reuFsCapacityHi:    .byte 0
reuFsCapacity2:     .byte 0        // 24-bit capacity MSB
reuTotalBanks:      .word 256
reuFsEnabled:       .byte 0
reuFsNameTmp:       .byte 0
reuFsPtr:           .byte 0, 0, 0  // 24-bit FS data offset
reuFsRemain:        .word 0
reuFsFile:          .word 0
reuFsLen:           .word 0
reuFsFlags:         .byte 0
reuFsName:          .word 0
cmdArgsBuf:         .fill 38, 0  // foreground-command args ( writes, command reads)

// ==========================================
//  sprmult.lib -- its five call entries and its name
// ==========================================
//  The multiplexer's five call entries are `jmp libTrap` stubs that `libLoad`
//  rewrites in place, like the $CDDE block's four: sprmult.lib is EAGER, because
//  its own hook routine is an address the task registers (taskHookLo/Hi) and the
//  NMI jumps to. A lazy library can be released and reloaded at a DIFFERENT pool
//  address -- dlLibCore takes the highest fit at load time -- which would leave
//  that hook pointing into pages that now belong to something else. Eager is
//  loaded once at spawn, nothing reloads it elsewhere, and a release puts these
//  entries back to the fail-safe `jmp libTrap` instead of quietly reloading.
//  `libJumpLo/Hi[49..53]` point here, so the address is only an index into that
//  table.
//  They take the top of the kernel data block's free run ($429C-$4303), which is
//  the largest hole in the map after the core's growth room -- the same reasoning
//  as $FF7E for sid.lib/ipc.lib: spend the biggest hole and leave the small ones
//  available. The name string follows them, so one block carries both, and
//  `$FFD6-$FFE5` stays free for the next change.
.pc = $429C
kSpriteVPos:    jmp libTrap
kSpriteVLook:   jmp libTrap
kSpriteVHide:   jmp libTrap
kSpriteVUpdate: jmp libTrap
kSpriteVOff:    jmp libTrap
libNameSprmult: .text "sprmult.lib"; .byte 0
.label sprmultEntriesEnd = *
.assert "sprmult.lib's entries + name fit the $429C run", (sprmultEntriesEnd <= $4304) ? 1 : 0, 1

// ==========================================
//  curSyncTail / curSyncSet -- keep the displayed surface's cursor record in step
// ==========================================
//  A surface carries its cursor in the video-matrix tail ($07E8 column,
//  $07E9 row) and a display hand-over restores it from there, so the tail has
//  to agree with the cursor that is really on screen. Only the live bytes move
//  while the owner prints or places its cursor, so every path that moves the
//  cursor ends here: without it a surface saved later carries whichever
//  position the last hand-over left in the tail, and the restore puts the
//  cursor back at that stale cell.
//  A task that is not the focus renders into its own slot, so its writes must
//  not touch the displayed surface's record; `curTask == kbFocus` is the cheap
//  sufficient test for "this task's surface is the displayed one".
//  WARNING: THE TEST AND THE WRITES RUN UNDER SEI. An F-key display switch runs
//  in the IRQ tick; one landing between the test and the writes would put this
//  task's cursor into the record of the surface just switched in.
//  curSyncTail: the end of printChar, newline and printGlyph, which jmp here in
//    place of their `cli; rts` -- the cli is this routine's.
//  curSyncSet: the end of setCursor, which keeps its caller's interrupt state.
//  Both preserve A, X, Y and the flags their callers returned before the sync
//  (curSyncTail then clears I): `lda #ch / jsr kSetCursor / jsr kPrintChar` is
//  how tasks call them.
.pc = $42B7
curSyncTail:
    sei
    jsr csSync
    cli
    rts
curSyncSet:
    php
    sei
    jsr csSync
    plp
    rts
csSync:
    php
    pha
    lda curTask
    cmp kbFocus
    bne csTailDone
    lda cursorCol
    sta GFX_MATRIX_BASE + GFX_CURSOR_COL
    lda cursorRow
    sta GFX_MATRIX_BASE + GFX_CURSOR_ROW
csTailDone:
    pla
    plp
    rts
.label curSyncTailEnd = *

// --- dlSeRange -- clear (dlSeMode = 0) or set again pool pages X .. X+Y-1 ---
//  dlSelfEvictOk's trial: the pages evicting the caller would free are cleared in
//  poolBitmap, the whole request is probed, and the same ranges are set again --
//  so the answer comes from the layout the eviction would leave, not from a count.
//  Clobbers A, X, Y, kArg+4, kArg+6.
dlSeRange:
    lda dlSeMode
    bne dlSrSet
    jmp freeFromPool            // X = start, Y = pages
dlSrSet:
    stx kArg+6
    sty kArg+4
dlSrLoop:
    lda kArg+4
    beq dlSrRts
    dec kArg+4
    lda kArg+6
    clc
    adc kArg+4
    jsr poolBitSet
    jmp dlSrLoop
dlSrRts:
    rts
.label dlSeRangeEnd = *
.assert "dlSeRange stays below the dyn tables", (dlSeRangeEnd <= $4304) ? 1 : 0, 1

// ==========================================
//  Scratch text buffer -- 512B at $C600-$C7FF
//  When a bitmap is displayed, background text tasks render
//  here instead of their C64 screen buffer at $2000+slot*$0400.
//  The scheduler DMAs this <-> REU char shadow on each context switch.
//  Every user of it fits one 512B block: the loader's 256B header page,
//  a 320B pixel row + 40B matrix row, and the char-shadow scroll's rows.
// ==========================================
.pc = $C600
scratchBuf:
    .fill $0200, 0              // 512B scratch text buffer (right before I/O)

// ==========================================
//  Task lookup tables moved to the E1C8 band spare (kernel-vars.inc); the
//  library low block below now starts at $186F (ABI v10 Option B layout).
// ==========================================

// ==========================================
//  REU Filesystem data at $13D4
// ==========================================
.pc = $13D4
reuDirBuf:
    .fill REU_DIR_PAGE_SIZE, 0     // $13D4-$14D3: 256B directory page buffer

.import source "kernel/reu-fs.inc"  // REU filesystem code after reuDirBuf
.import source "kernel/font-glyph.inc"  // fontGlyph, in the run after clearSlotWorkspace
.assert "font-glyph.inc fits below spawnCore ($1796)", (fontGlyphEnd <= $1796) ? 1 : 0, 1

// ==========================================
//  dir.lib's call entries and name -- the $1758 pocket below spawnCore ($1796)
// ==========================================
.pc = $1758
kDirResolve:    jsr libLazy
kDirMkdir:      jsr libLazy
kDirRmdir:      jsr libLazy
kDirGetCwd:     jsr libLazy
kDirSetCwd:     jsr libLazy
libNameDir:     .text "dir.lib"; .byte 0
.label dirStubEnd = *
.assert "kDirResolve pinned", kDirResolve, $1758
.assert "kDirMkdir pinned", kDirMkdir, $175B
.assert "kDirRmdir pinned", kDirRmdir, $175E
.assert "kDirGetCwd pinned", kDirGetCwd, $1761
.assert "kDirSetCwd pinned", kDirSetCwd, $1764
.assert "dir.lib stubs + name fit below spawnCore ($1796)", (dirStubEnd <= $1796) ? 1 : 0, 1

// ==========================================
//  Nothing is pinned between the loader band ($4310-$52DB) and the pool at
//  $5300 but dlInstallCursor, after dlProbeFit: the font and pool-top helpers,
//  scrollScreenSlot, sprInstall, spriteCommit and the raster splits live in
//  kernel.asm's band tail and chain tail. See docs/memory-map.md.
// ==========================================

//  The kernel core ($0810+) is bounded by reuDirBuf, pinned at $13D4. Nothing
//  guarded this before: syscall.inc is the last core file, so if it grew past
//  $13D4 the .pc = $13D4 above would silently collide with it and the build
//  would still be green.
.assert "kernel core fits below reuDirBuf ($13D4)", (kernelCoreEnd <= $13D4) ? 1 : 0, 1

// ==========================================
//  M5 guard: src/tasks/dynamic/basic.asm hardcodes these kernel-
//  internal addresses as aliases. A kernel move must fail the build
//  here instead of breaking BASIC silently at runtime.
// ==========================================
.assert "basic.asm alias: screenBase moved", screenBase, $E11C
.assert "kernel-vars.inc alias: cursorCol moved", cursorCol, $E11A
.assert "kernel-vars.inc alias: cursorRow moved", cursorRow, $E11B
.assert "kernel-vars.inc alias: cursorOn moved", cursorOn, $E22C
.assert "kernel-vars.inc alias: cursorVisible moved", cursorVisible, $E22B
.assert "kernel-vars.inc alias: blinkTick moved", blinkTick, $E22A
.assert "band spare $E11E is 2B", bandSpareE11E, $E11E
.assert "band spare E1F0 ends at kbFocus", bandSpareE1F0 + 15, kbFocus
.assert "taskLo/taskHi fill the E1C8 band spare to E1F0", taskLo, $E1C8
.assert "band spare $E200 is the byte after kbFocus", bandSpareE200, $E200
.assert "band spare $E7DA is 11B, below blinkResetK", bandSpareE7DA + 11, blinkResetK
.assert "kernel-data.inc alias: kbFocus moved", kbFocus, $E1FF
.assert "kernel-data.inc alias: keybHeld moved", keybHeld, $E214
.assert "kernel-data.inc alias: keybCount moved", keybCount, $E216
.assert "kernel-data.inc alias: keybTail moved", keybTail, $E218
.assert "kernel-data.inc alias: keybBuffer moved", keybBuffer, $E219
.assert "kernel-data.inc alias: semCount moved", semCount, $E120
.assert "kernel-data.inc alias: semOwner moved", semOwner, $E124
.assert "keyboard.inc alias: keybRepeatLda moved", keybRepeatLda, $E549
.assert "keyboard.inc alias: keybInitialLda moved", keybInitialLda, $E55E
.assert "keyboard.inc alias: mouseKind moved", mouseKind, $E530
.assert "keyboard.inc alias: sysSpeedShift moved", sysSpeedShift, $E531

// shell.asm aliases (relocated shell hardcodes these kernel
// addresses -- a kernel move must fail this build, not the shell's)
.assert "shell.asm alias: taskState moved", taskState, $4050
.assert "shell.asm alias: totalTasks moved", totalTasks, $4064
.assert "shell.asm alias: taskPriority moved", taskPriority, $408D
.assert "shell.asm alias: screenAlloc moved", screenAlloc, $40B5
.assert "kernel-data.inc alias: taskParent moved", taskParent, $4119
.assert "kernel-data.inc alias: cmdArgsBuf moved", cmdArgsBuf, $4276
.assert "kernel-data.inc alias: FONT_REC_LO moved", FONT_REC_LO, $19DB
.assert "kernel-data.inc alias: reuFsDataBaseLo moved", reuFsDataBaseLo, $4260
.assert "kernel-data.inc alias: reuFsDataBaseHi moved", reuFsDataBaseHi, $4261
.assert "kernel-data.inc alias: reuFsDataBaseBank moved", reuFsDataBaseBank, $4262
.assert "kernel-data.inc alias: taskShadowFlag moved", taskShadowFlag, $19EB
.assert "kernel-data.inc alias: taskShadowHi moved", taskShadowHi, $19FF
.assert "char-shadow region fits under ZP shadows", (SHADOW_BASE + MAX_TASKS*$400 <= REU_ZP_BASE) ? 1 : 0, 1
//  The scheduler computes the switch-block shadow address as `task x 16` with NO
//  add: four shifts give the low byte and their carry the high byte's increment.
//  That is only the full address because the base is page-aligned, the stride is
//  16 and task < 32. Break any of them and every task silently reads and writes
//  another task's kArg and line-input state.
.assert "kArg shadow base is page-aligned", ((REU_KARG_BASE & $FF) == 0) ? 1 : 0, 1
.assert "kArg shadow stride holds the switch block", (KARG_BLOCK_LEN <= KARG_STRIDE) ? 1 : 0, 1
.assert "kArg shadow stride is 16 (kArgDma/clearKArgShadow shift by 4)", KARG_STRIDE, 16
.assert "kArg shadow index fits a 4-shift + carry (task < 32)", (MAX_TASKS <= 32) ? 1 : 0, 1
.assert "kArg shadows end inside the free REU run below $A000", ((REU_KARG_BASE + MAX_TASKS * KARG_STRIDE) <= $A000) ? 1 : 0, 1
//  `sysThreadSpawn` computes the thread-name address as `slot x 16` with NO
//  add -- the shift's overflow is the high byte's carry -- so the base's low
//  byte must be zero, and the table must span at most two pages (one carry).
//  Break either and a thread child in slot 16+ writes its name over the child
//  16 slots earlier, which `ps` then shows.
.assert "thread-name base is page-aligned", ((REU_THREAD_NAME & $FF) == 0) ? 1 : 0, 1
.assert "thread-name table needs at most one carry", (MAX_TASKS*16 <= 512) ? 1 : 0, 1
//  `sprBlkAddr` computes a slot's sprite block as `slot x 128` with no add and
//  no table -- the base's low byte must be zero for the low byte of the result
//  to be `(slot&1) << 7`, and the shift's overflow (one bit) is the high byte's
//  carry. Break either and a task's sprite state is read from the wrong block.
//  The region must also clear the thread-name table below it, and stay out of
//  bank 0's $D000+ range (REU address space, but no reason to look like C64 I/O).
.assert "sprite block base is page-aligned", ((REU_SPR_BASE & $FF) == 0) ? 1 : 0, 1
.assert "sprite blocks clear the thread names", (REU_SPR_BASE >= REU_THREAD_NAME + MAX_TASKS*16) ? 1 : 0, 1
.assert "sprite blocks stay below the $D000 mark", (REU_SPR_BASE + MAX_TASKS*128 <= $D000) ? 1 : 0, 1
//  warmSpriteReset fills the whole region with one transfer, and its length is written as
//  `#>MAX_TASKS*128` -- the high byte alone. A block count that is not a multiple of 2
//  would truncate that fill to whole pages.
.assert "the sprite block region is a whole number of pages", (((MAX_TASKS*128) & $FF) == 0) ? 1 : 0, 1
.assert "shell.asm alias: reuFsCapacityLo moved", reuFsCapacityLo, $4263
.assert "shell.asm alias: reuFsCapacityHi moved", reuFsCapacityHi, $4264
.assert "kernel-data.inc alias: reuFsCapacity2 moved", reuFsCapacity2, $4265
.assert "shell.asm alias: reuFsEnabled moved", reuFsEnabled, $4268
.assert "shell.asm alias: reuTotalBanks moved", reuTotalBanks, $4266
.assert "kernel-data.inc alias: reuFsDirBaseLo moved", reuFsDirBaseLo, $425D
.assert "kernel-data.inc alias: reuFsDirBaseHi moved", reuFsDirBaseHi, $425E
.assert "kernel-data.inc alias: reuFsDirBaseBank moved", reuFsDirBaseBank, $425F
.assert "kernel-data.inc alias: reuFsPtr moved", reuFsPtr, $426A
.assert "kernel-data.inc alias: reuFsRemain moved", reuFsRemain, $426D
.assert "kernel-data.inc alias: reuFsFile moved", reuFsFile, $426F
.assert "kernel-data.inc alias: reuFsLen moved", reuFsLen, $4271
.assert "kernel-data.inc alias: reuFsFlags moved", reuFsFlags, $4273
.assert "kernel-data.inc alias: reuFsName moved", reuFsName, $4274
.assert "kernel-data.inc alias: reuDirBuf moved", reuDirBuf, $13D4
.assert "kernel-data.inc alias: reuDirPage moved", reuDirPage, $404F
.assert "shell.asm alias: osName moved", osName, $AD0
.assert "shell.asm alias: osVersion moved", osVersion, $AD9
//  The version string is 6 characters ("v1.0pr") on purpose: osName/osVersion are
//  published and pinned, so a longer or shorter VERSION moves every byte after them.
.assert "VERSION is 6 characters (osVersion ends at $0AE0)", osVersionEnd, $AE0
.assert "shell.asm alias: taskLo moved", taskLo, $E1C8
.assert "shell.asm alias: taskHi moved", taskHi, $E1DC
.assert "gfxdemo.asm alias: taskGfxReuLo moved", taskGfxReuLo, $41D1
.assert "gfxdemo.asm alias: taskGfxReuHi moved", taskGfxReuHi, $41E5
.assert "gfxdemo.asm alias: taskGfxReuBank moved", taskGfxReuBank, $41F9
.assert "gfx.asm alias: taskGfxBorder moved", taskGfxBorder, $420D
.assert "the per-task colour arrays are MAX_TASKS apart (gxSetGfxColor stride)", (taskGfxBg0 - taskGfxBorder == MAX_TASKS) ? 1 : 0, 1
.assert "gfx.asm alias: FONT_REC_LO moved", FONT_REC_LO, $19DB
.assert "gfx.asm alias: FONT_GLYPHS moved", FONT_GLYPHS, $19E2
.assert "gfx.asm alias: screenKind moved", screenKind, $41BD
.assert "gfx.asm alias: gfxPixelMasks moved", gfxPixelMasks, $ECE9
.assert "gfx.asm alias: gfxCol moved", gfxCol, $ED40
.assert "gfx.asm alias: dispIsBitmap moved", dispIsBitmap, $ED45
.assert "gfx.asm alias: kLineX1Lo moved", kLineX1Lo, $ED46
.assert "gfx.asm alias: kBoxColor moved", kBoxColor, $ED56
.assert "gfx.asm alias: gfxOp moved", gfxOp, $ED5D
.assert "gfx.asm alias: gfxRowLutLo moved", gfxRowLutLo, $1977
.assert "gfx.asm alias: gfxCellRowLutLo moved", gfxCellRowLutLo, $19A9
.assert "gfx.asm alias: kCircleCxLo moved", kCircleCxLo, $FF70
.assert "gfx.asm alias: kCircleTemp moved", kCircleTemp, $FF7D
.assert "gfx.asm alias: kEllCxLo moved", kEllCxLo, $FF49
.assert "gfx.asm alias: kEllTemp moved", kEllTemp, $FF6F
.assert "gfx.asm alias: ffStkXLo moved", ffStkXLo, $FC3F
.assert "gfx.asm alias: ffSeedBit moved", ffSeedBit, $FF47

// jumptable.inc hardcodes these bitmap-graphics jump entries (they live
// AFTER reuCmpName in the $E000+ section, so a kernel-size change shifts
// them and breaks every task that JSRs them by address). Guard them.
.assert "jumptable.inc alias: kGetCursorOn moved", kGetCursorOn, $E099
.assert "jumptable.inc alias: kSetCharShadow moved", kSetCharShadow, $E09C
.assert "jumptable.inc alias: kCharAt moved", kCharAt, $E09F
.assert "jumptable.inc alias: kReadRow moved", kReadRow, $E0A2
.assert "jumptable.inc alias: kPrintCharAt moved", kPrintCharAt, $E0A5
.assert "jumptable.inc alias: kPrintGlyph moved", kPrintGlyph, $E0A8
.assert "jumptable.inc alias: kPrintGlyphAt moved", kPrintGlyphAt, $E0F3
.assert "jumptable.inc alias: kReuRename moved", kReuRename, $E0AB
.assert "jumptable.inc alias: kMalloc moved", kMalloc, $E0AE
.assert "jumptable.inc alias: kFree moved", kFree, $E0B1
.assert "jumptable.inc alias: kReuDirPageDma moved", kReuDirPageDma, $E0B4
.assert "jumptable.inc alias: kReuCmpName moved", kReuCmpName, $E0B7
.assert "jumptable.inc alias: kReuFindFile moved", kReuFindFile, $E0BA
.assert "jumptable.inc alias: kSurfDisplayed moved", kSurfDisplayed, $E0BD
.assert "jumptable.inc alias: kBlinkReset moved", kBlinkReset, $E0C0
.assert "jumptable.inc alias: kReuCreate moved", kReuCreate, $E0F9
.assert "jumptable.inc alias: kReuOpen moved", kReuOpen, $E0FC
.assert "jumptable.inc alias: kReuReadAt moved", kReuReadAt, $E0FF
.assert "jumptable.inc alias: kReuWriteAt moved", kReuWriteAt, $E102
.assert "reu-fs.inc: FS block grows into task registry", (reuFsCodeEnd <= taskLo) ? 1 : 0, 1
.assert "reu-fs.inc: reuLoadAtomic must stay above $0801 (VICE autostart)", (reuLoadAtomic >= $0801) ? 1 : 0, 1
.assert "jumptable.inc alias: kPlot moved", kPlot, $E0C3
.assert "jumptable.inc alias: kLine moved", kLine, $E0C6
.assert "jumptable.inc alias: kBox moved", kBox, $E0C9
.assert "jumptable.inc alias: kFillBox moved", kFillBox, $E0CC
//  kAllocBitmap / kFreeBitmap have no entry and no address of their own: their
//  names are .const aliases of kAllocScreen / kFreeScreen in jumptable.inc, so
//  there is nothing to pin here.
.assert "jumptable.inc alias: kCircle moved", kCircle, $E0CF
.assert "jumptable.inc alias: kEllipse moved", kEllipse, $E0D2
.assert "jumptable.inc alias: kFloodFill moved", kFloodFill, $E0D5
.assert "jumptable.inc alias: kGetPixel moved", kGetPixel, $E0D8
.assert "jumptable.inc alias: kClearBitmap moved", kClearBitmap, $E0DB
.assert "jumptable.inc alias: kSetGfxColor moved", kSetGfxColor, $E0DE
.assert "jumptable.inc alias: kGfxChar moved", kGfxChar, $E0E1
.assert "jumptable.inc alias: kGfxString moved", kGfxString, $E0E4
.assert "shell.asm alias: dynTaskOriginLo moved", dynTaskOriginLo, $CA99
.assert "shell.asm alias: dynTaskSizeLo moved", dynTaskSizeLo, $CAA9
.assert "shell.asm alias: dynTaskId moved", dynTaskId, $CAB9
.assert "shell.asm alias: dynTaskResidency moved", dynTaskResidency, $CAD1
.assert "shell.asm alias: dynTaskCount moved", dynTaskCount, $CAE1
.assert "kernel-data.inc alias: resStartPage moved", resStartPage, $CAFA
.assert "kernel-data.inc alias: resPageCount moved", resPageCount, $CAFE
.assert "kernel-data.inc alias: resRefCount moved", resRefCount, $CB02
.assert "kernel-data.inc alias: poolBitmap moved", poolBitmap, $CB07
.assert "kernel-data.inc alias: mallocOwner moved", mallocOwner, $CB16
.assert "kernel-data.inc alias: mallocStartPage moved", mallocStartPage, $CB1E
.assert "kernel-data.inc alias: mallocPages moved", mallocPages, $CB26
.assert "kernel-data.inc alias: mallocSwapped moved", mallocSwapped, $CB2E
.assert "kernel-data.inc alias: mallocCount moved", mallocCount, $CB36
.assert "kernel-data.inc alias: dynTaskRamStartPage moved", dynTaskRamStartPage, $CB37
.assert "kernel-data.inc alias: dynTaskRamPages moved", dynTaskRamPages, $CB3F
.assert "kernel-data.inc alias: libStartPage moved", libStartPage, $186F
.assert "kernel-data.inc alias: libNameLo moved", libNameLo, $CD0C
.assert "kernel-data.inc alias: libEager moved", libEager, $CD54
.assert "sid: kSidPlay entry stub moved", kSidPlay, $FF7E
.assert "sid: kSidHush entry stub moved", kSidHush, $FF81
.assert "ipc: kIpcPost entry stub moved", kIpcPost, $FF84
.assert "ipc: kIpcPick entry stub moved", kIpcPick, $FF87
//  sprite.lib's four call entries are the $CDDE stubs (sprite.inc); the assert
//  for them is with the other sprite addresses. Nothing follows kLibHold in the
//  $FF7E pocket, so $FFE9 stays free.
//  The two tables plus the fill are exactly the distance to the pinned
//  `gfxRowLutLo`, which is what lets LIB_CALLS grow without moving anything.
.assert "lib jump tables end at or before gfxRowLutLo", (libThunkTablesEnd <= gfxRowLutLo) ? 1 : 0, 1
.assert "lib thunk tables are exactly LIB_CALLS wide", (((libJumpHi - libJumpLo) == LIB_CALLS) ? 1 : 0) * (((libThunkTablesEnd - libJumpHi) == LIB_CALLS) ? 1 : 0), 1
.assert "lib descriptors fit below char-shadow", (libEager + MAX_LIBS <= $CE00) ? 1 : 0, 1
.assert "dynTaskLibMask fits below char-shadow", (dynTaskLibMaskTop + MAX_DYN_TASKS <= $0AD0) ? 1 : 0, 1
.assert "lib loader fits below hardware vectors", (libNameString < $FFFA) ? 1 : 0, 1
//  The loader band ends at warmSpriteReset ($529E); the three pinned blocks
//  after it (warmSpriteReset, kbScreenGate, dlProbeFit) end below POOL_BASE.
.assert "dynload fits before warmSpriteReset ($529E)", (dlLibsEnd <= $529E) ? 1 : 0, 1
.assert "kernel-data.inc alias: dlPendingErr moved", dlPendingErr, $529A
.assert "kernel-data.inc alias: dlPendingSlot moved", dlPendingSlot, $529B
.assert "libstubs fit below data heap", (libStubsEnd <= $1D40) ? 1 : 0, 1
.assert "shell.asm alias: POOL_BASE moved", POOL_BASE, $5300
.assert "shell.asm alias: POOL_PAGES changed", POOL_PAGES, 115
.assert "shell.asm alias: POOL_END moved", POOL_END, $C600
.assert "pool: POOL_PAGE_SIZE = $100 << SHIFT", POOL_PAGE_SIZE, ($0100 << POOL_PAGE_SHIFT)
.assert "pool: POOL_PAGES derived from SIZE", POOL_PAGES, 115
.assert "pool: POOL_END derived", POOL_END, $C600
.assert "pool: bitmap bytes", POOL_BITMAP_BYTES, 15
.assert "pool: MAX_MALLOC_PAGES derived", MAX_MALLOC_PAGES, 64
.assert "jumptable.inc alias: kSetScrollRegion moved", kSetScrollRegion, $E0E7
.assert "jumptable.inc alias: kGetScrollRegion moved", kGetScrollRegion, $E0EA
.assert "jumptable.inc alias: kBlitChar moved", kBlitChar, $E0ED
.assert "jumptable.inc alias: kBlitCharRev moved", kBlitCharRev, $E0F0
.assert "scroll-region data fits below char-shadow", (scrollSeedBuf + 2 <= $CE00) ? 1 : 0, 1
.assert "scroll-region code fits below lib.inc", (scrollRegionEnd <= $FE66) ? 1 : 0, 1
.assert "blitCharAt fits below lib.inc", (blitCharAtEnd <= $FE66) ? 1 : 0, 1
.assert "kPrintCharAt router fits the pocket under gfx.inc ($ECDC)", (paRouteEnd <= $ECDC) ? 1 : 0, 1
.assert "blitGlyphFb relocated to the $CDF5 pocket", blitGlyphFb, $CDF5
.assert "blitGlyphFb fits its pocket (char-shadow is $CE00)", (blitGlyphFbEnd <= $CE00) ? 1 : 0, 1
//  printGlyphAt is one routine in two runs: the prologue is too big for the
//  larger pocket, so its tail is a `jmp` away. Neither half may cross the block
//  that follows its run (libStartPage, then the library tables).
.assert "printGlyphAt fits the $1844 pocket (libStartPage is $186F)", (printGlyphAtEnd <= $186F) ? 1 : 0, 1
.assert "printGlyphAt's tail fits the $CA6B pocket (pinned dyn tables at $CA8C)", (printGlyphAtTailEnd <= $CA8C) ? 1 : 0, 1
.assert "gfxSurfPrep fits the $CA62 pocket", (gfxSurfPrepEnd <= $CA6B) ? 1 : 0, 1
.assert "gfxSurfPrep's tail fits the $FFE9 pocket (17B, above kLibHold)", (gfxSurfPrepTailEnd <= $FFFA) ? 1 : 0, 1
.assert "kernel-data.inc alias: sprInstall moved", sprInstall, $EC17
.assert "band tail fits below gfx.inc ($ECDC)", (bandTailEnd <= $ECDC) ? 1 : 0, 1
.assert "chain tail fits below the gfx.lib scratch ($FC3F)", (frameSplitEnd <= $FC3F) ? 1 : 0, 1
.assert "loader-band blocks stay below the pool", (dlProbeFitEnd <= POOL_BASE) ? 1 : 0, 1

//  kLibHold's routine lives in the $1D16-$1D3F pocket. Imported HERE, right
//  before the `.pc = $FF7E` below, and nowhere else: a `.pc` takes over the
//  location counter, so importing it earlier would emit every following byte
//  from $1D3F upward and break the six gfx.asm aliases pinned to those
//  addresses. The $FF7E block resets the counter, so nothing is disturbed.
.import source "kernel/lib-hold.inc"

//  Asserted here, not in the block above, because `.assert` conditions must be
//  resolvable in the FIRST parse -- libHoldEnd does not exist until the import.
.assert "lib: libHold fits the $1D16 pocket", (libHoldEnd <= $1D40) ? 1 : 0, 1
.assert "lib: kLibHold entry stub moved", kLibHold, $FFE6
//  The warm-reboot reset lives at $181D, in the run between spawnCore's
//  relocated first half and libStartPage ($186F) -- the `sprite.lib` name string
//  follows it at $1839. Same `.pc` caveat as
//  kLibHold -- lib-hold.inc's `.pc = $1D16` resets the counter again. WARNING: It must
//  NOT move into the core's growth headroom: that pocket has to stay free for
//  the core band to grow into.
.import source "kernel/warm-boot-reset.inc"

.assert "lib: warmBootReset fits below libStartPage ($186F)", (warmResetEnd <= $186F) ? 1 : 0, 1
.assert "lib: warmBootReset leaves the core its headroom", (warmResetEnd <= $181D+$23) ? 1 : 0, 1

// ==========================================
//  sprite.lib -- name string
// ==========================================
//  The name cannot live in the $FFxx band (kLibHold is pinned at $FFE6 and
//  nothing may be inserted before it), so "sprite.lib" sits in the free pocket
//  between warmBootReset and the task tables. `libNameLo/Hi[7]` point at it.
//
//  WARNING: sprite.lib HAS NO ENTRY BYTE OUTSIDE THE $CDDE STUB BLOCK. It is
//  EAGER, so every one of its call entries starts as `jmp libTrap`, `dynLoad`
//  loads it at spawn, and `libLoad` patches the entries themselves
//  (src/kernel/sprite.inc).
.pc = $1839
libNameSprite:  .text "sprite.lib"; .byte 0
.label libNameSpriteEnd = *

.assert "sprite lib name fits below libStartPage ($186F)", (libNameSpriteEnd <= $186F) ? 1 : 0, 1

// ==========================================
//  mouse.lib -- name string
// ==========================================
//  "mouse.lib" is 10 bytes with its NUL, which is what the 12-byte
//  pocket between clearKArgShadow and spawnCore's remainder ($0FC0-$0FCB) holds. It cannot
//  join the block in lib.inc, which ends flush at $FF7D, and `libNameLo/Hi[8]`
//  reach it from anywhere. mouse.lib is EAGER, so its one call entry starts as
//  `jmp libTrap` like every eager library's.
.pc = $0FC0
libNameMouse:   .text "mouse.lib"; .byte 0
.label libNameMouseEnd = *
// --- gfxColorPending: 1 = a colour changed, the next frame start applies it ---
//  gfx.lib's kSetGfxColor sets it; the NMI frame service (nmi.inc, frameService)
//  writes the display owner's four colours and clears it. A direct write to
//  $D020-$D023 is left alone until the next colour call or display switch.
gfxColorPending: .byte 0
.assert "kernel-data.inc alias: gfxColorPending moved", gfxColorPending, $0FCA
.assert "gfxColorPending fits the $0FC0 pocket", (gfxColorPending < $0FCC) ? 1 : 0, 1

.assert "mouse lib name fits in the $0FC0 pocket", (libNameMouseEnd <= $0FCC) ? 1 : 0, 1

// ==========================================
//  screen.lib's name -- pinned just below joy.lib's block
// ==========================================
//  Its five call entries are the $E000 table's own (kShareScreen ...), so only
//  the name needs a home; libNameLo/Hi[11] reach it.
.pc = $1C58
libNameScreen:  .text "screen.lib"; .byte 0
.label libNameScreenEnd = *
.assert "screen.lib name ends at kJoyCall's block", libNameScreenEnd, $1C63

// ==========================================
//  joy.lib's call entry and name -- the top of the $1BC3 run
// ==========================================
//  11 bytes pinned against sysExit's block at $1C6E, so `kJoyCall`'s address is
//  fixed whatever libstubs.inc's tail does; the free run below shrinks from the
//  top instead. joy.lib is LAZY: the entry starts as `jsr libLazy`.
.pc = $1C63
kJoyCall:       jsr libLazy
libNameJoy:     .text "joy.lib"; .byte 0
.label joyStubEnd = *

.assert "kJoyCall pinned", kJoyCall, $1C63
.assert "joy.lib entry + name end at sysExit's block", joyStubEnd, $1C6E

// ==========================================
//  stdio.lib's call entries and name -- the init tail at $0A76
// ==========================================
//  The $FF7E block stays full (four existing entries and three name strings),
//  and the init tail has room below the fine-scroll tables ($0AA0):
//  dlFindMaster ends at $0A76 and the free run runs to $0A9F. stdio.lib is
//  LAZY, so each entry starts as `jsr libLazy`.
.pc = $0A76
kCrtPrintf:     jsr libLazy
kCrtPuts:       jsr libLazy
kCrtMalloc:     jsr libLazy
kCrtFree:       jsr libLazy
libNameStdio:   .text "stdio.lib"; .byte 0
kCrtToScreen:   jsr libLazy
kCrtToAscii:    jsr libLazy
kCrtSys:        jsr libLazy
kCrtScrCommon:  jsr libLazy
.label stdioStubEnd = *
.assert "kCrtPrintf pinned", kCrtPrintf, $0A76
.assert "kCrtPuts pinned", kCrtPuts, $0A79
.assert "kCrtMalloc pinned", kCrtMalloc, $0A7C
.assert "kCrtFree pinned", kCrtFree, $0A7F
.assert "kCrtToScreen pinned", kCrtToScreen, $0A8C
.assert "kCrtToAscii pinned", kCrtToAscii, $0A8F
.assert "kCrtSys pinned", kCrtSys, $0A92
.assert "kCrtScrCommon pinned", kCrtScrCommon, $0A95
.assert "stdio.lib stubs + name start after dlFindMaster", (cursorFindEnd <= $0A76) ? 1 : 0, 1
.assert "stdio.lib stubs + name fit below fine-scroll tables", (stdioStubEnd <= $0AA0) ? 1 : 0, 1

// ==========================================
//  sid.lib's and ipc.lib's call entries -- the $FF7E pocket
// ==========================================
//  These four 3-byte entries could not go in the $E000 jump table (full: its
//  only free byte is $E119). So they live in the largest free pocket in the
//  map, exactly like the five kSprite* stubs in the $CDDE pocket. Using the
//  biggest hole rather than a small one keeps the smaller holes available.
//
//  `kSidPlay`/`kSidHush` are task-visible through jumptable.inc's consts and are
//  pinned by the asserts above; each entry is `jsr libLazy`, which `libLoad`
//  rewrites to `jmp <routine>` and `libFree` puts back.
//
//  WARNING: THIS BLOCK MUST STAY THE LAST THING ASSEMBLED. A `.pc` sets the location
//  counter, so anything emitted afterwards continues from here -- at the very top
//  of RAM -- and silently walks off the end of addressable memory (that is how
//  the first attempt at this broke six gfx.asm aliases). Nothing follows these
//  bytes except the asserts below.
//
//  ALL FOUR ENTRIES COME FIRST, then the name strings -- so each entry address
//  is fixed arithmetic ($FF7E + 3n) and can be pinned by an assert, rather than
//  depending on the size of anything above it.
.pc = $FF7E
kSidPlay:       jsr libLazy
kSidHush:       jsr libLazy
kIpcPost:       jsr libLazy
kIpcPick:       jsr libLazy

//  The lib name strings live in this pocket rather than beside the other lib
//  names in lib.inc: that block ends at $FF7D, so more bytes there would consume
//  the pocket this block sits in. `libNameLo/Hi[5]`/`[6]` point at them either
//  way, so the only cost is that they are not adjacent to their siblings.
libNameSid:     .text "sid.lib"; .byte 0
libNameIpc:     .text "ipc.lib"; .byte 0
libNameFsread:  .text "fsread.lib"; .byte 0

.label libNamesEnd = *
.import source "kernel/frame-state.inc"     // every task's frame state (two pinned blocks)
.assert "the library names end below the hook tables ($FFA5)", (libNamesEnd <= $FFA5) ? 1 : 0, 1
.assert "kernel-data.inc alias: taskFineD011 moved", taskFineD011, $0AA0
.assert "kernel-data.inc alias: taskFineD016 moved", taskFineD016, $0AB4
.assert "kernel-data.inc alias: taskHookLo moved", taskHookLo, $FFA5
.assert "kernel-data.inc alias: taskHookHi moved", taskHookHi, $FFB9
.assert "kernel-data.inc alias: splitLineLo moved", splitLineLo, $FFCF
.assert "kernel-data.inc alias: splitLineHi moved", splitLineHi, $FFD0
.assert "the fine-scroll tables end 8 bytes below osName ($0AD0)", frameFineEnd, $0AC8
.assert "frame-state.inc fits below kLibHold ($FFE6)", (frameStateEnd <= $FFE6) ? 1 : 0, 1


//  kLibHold is NOT a library entry -- it is library-system machinery -- and it
//  is pinned at $FFE6 (jumptable.inc names it and the assert below holds the
//  address). It therefore keeps its own `.pc` anchor: the entries above are
//  `$FF7E + 3n` by contract, the names sit right after them, and the gap between
//  the names and this entry is the pocket's free space.
//  copyParentCwd -- X = new child slot: give it the spawner's cwd snapshot.
//  Called from spawnCore for every child, so thread children (which bypass
//  dynload's own inherit) start in their parent's directory too.
.pc = $FFD6
copyParentCwd:
    ldy curTask
    lda taskCwdLo,y
    sta taskCwdLo,x
    lda taskCwdHi,y
    sta taskCwdHi,x
    rts
.label copyParentCwdEnd = *
.assert "copyParentCwd fits the $FFD6 pocket", (copyParentCwdEnd <= $FFE6) ? 1 : 0, 1

.pc = $FFE6
kLibHold:       jmp libHold

//  sprite.lib's four call entries are NOT here: they are the first four stubs in
//  src/kernel/sprite.inc's $CDDE block (see there for why). The run above stays
//  `$FF7E + 3n` for the lazy libraries only.

.label libEntryStubBlockEnd = *

.assert "lib entries + stubs fit the $FF7E pocket", (libEntryStubBlockEnd <= $FFF9) ? 1 : 0, 1


// ==========================================
//  Per-task cwd snapshot arrays (MAX_TASKS x 2 bytes)
// ==========================================
.pc = $176F
taskCwdHi:      .fill MAX_TASKS, 0
.label taskCwdHiEnd = *
.assert "kernel-data.inc alias: taskCwdHi moved", taskCwdHi, $176F
.assert "taskCwdHi fits the $176F pocket", (taskCwdHiEnd <= $1796) ? 1 : 0, 1

//  dir.lib's path-command entries (rows 69-72) -- the pocket after taskCwdHi,
//  below spawnCore's relocated front half ($1796).
.pc = $1783
kDirSplit:      jsr libLazy
kDirOpenPath:   jsr libLazy
kDirCreatePath: jsr libLazy
kDirRenamePath: jsr libLazy
.label dirPathStubEnd = *
.assert "kDirSplit pinned", kDirSplit, $1783
.assert "kDirOpenPath pinned", kDirOpenPath, $1786
.assert "kDirCreatePath pinned", kDirCreatePath, $1789
.assert "kDirRenamePath pinned", kDirRenamePath, $178C
.assert "dir.lib path stubs fit the $1783 pocket", (dirPathStubEnd <= $1796) ? 1 : 0, 1

.pc = $0F72
taskCwdLo:      .fill MAX_TASKS, 0
.label taskCwdLoEnd = *
.assert "kernel-data.inc alias: taskCwdLo moved", taskCwdLo, $0F72
.assert "taskCwdLo fits the $0F72 pocket", (taskCwdLoEnd <= $0F8A) ? 1 : 0, 1

