// ==========================================
//  task-header.inc -- dynamic task / library header ABI
// ==========================================
//  SINGLE SOURCE OF TRUTH for the 256-byte paged header: the magic, the flag
//  bits at +2, the field offsets below and the library-id bits of the 16-bit
//  libMask at +10/+11. Imported once by BOTH builds:
//
//    kernel build : src/kernel/kernel.inc
//                     .import source "task-header.inc"
//    task build   : tools/gen-task-asm.ps1 (generates tools/assemble-tasks.asm)
//                     .import source "src/kernel/task-header.inc"
//
//  Change a value HERE and both builds follow -- there is no second copy.
//
//  Constants only: no .pc, no emitted bytes, no code, no imports.

// --- +0/+1: magic --------------------------------------------------------
//  The bytes are $47 'G' then $4F 'O', written as ONE little-endian word --
//  so the literal is $4F47, NOT $474F, which emits $4F $47 and is rejected
//  by dynParseHeader as a bad magic. Never spell the value out in a wrapper.
.const HDR_MAGIC = $4F47

// --- header field offsets (the 256-byte paged header) --------------------
//  Named for the READERS. The loader DMAs the header page into scratchBuf
//  and dynParseHeader walks it with `iny`, so these numbers otherwise
//  appear only as a bare `scratchBuf+7` in the middle of a load path.
//  The code body follows the page at file offset 256, and the fixup table
//  follows the code body -- see the trailer below.
.const HDR_FLAGS     = 2    // +2     flag bits (KF_*)
.const HDR_ORIGIN    = 3    // +3/+4  origin, little-endian
.const HDR_CODE_SIZE = 5    // +5/+6  code size, little-endian
.const HDR_DATA_SIZE = 7    // +7     per-instance data size
.const HDR_ZP_BASE   = 8    // +8     ZP save region base
.const HDR_ZP_LEN    = 9    // +9     ZP save region length
.const HDR_LIBMASK   = 10   // +10..+12 libMask (LIB_* bits), 24-bit little-endian
.const HDR_NAME_LEN  = 13   // +13    name length (the name follows at +14)
.const HDR_ABI       = 255  // +255   the interface version the binary was built for (TASK_ABI)

// --- the interface version ------------------------------------------------
//  TASK_ABI is the version of everything a binary is built against: the jump
//  table (jumptable.inc), the published kernel addresses (src/tasks/kernel-data.inc)
//  and the call contracts. Every task and library header ends with it (byte 255,
//  written by HeaderTail below), and dynParseHeader refuses a binary whose byte
//  255 differs -- load error 14, which the shell reports as "built for another
//  gordonOS". So a binary from another build is refused at load instead of
//  calling into whatever now lives at the addresses it was built against.
//  WARNING: BUMP IT whenever a published address or a call's contract changes --
//  a jumptable.inc or kernel-data.inc value, an entry's registers or flags -- and
//  rebuild every binary (the REU image does). Leave it alone for changes nothing
//  outside the kernel can see.
.const TASK_ABI = 10

// --- HeaderTail -- the end of every header page ----------------------------
//  Pads the header page to byte 254 with zeros and puts TASK_ABI in byte 255.
//  Every task and library wrapper ends its header with HeaderTail(<binStart>)
//  in place of a plain `.fill 256 - (* - <binStart>), 0`.
.macro HeaderTail(binStart) {
    .fill HDR_ABI - (* - binStart), 0
    .byte TASK_ABI
}

// --- the fixup trailer, immediately after the name -----------------------
//  +13+name_len  fixup count, 16-bit little-endian
//  +15+name_len  the fixup table's own file offset, 16-bit little-endian.
//                Always 256 + code_size; dynParseHeader asserts it, so a
//                file whose table is not where the header says is rejected.
//  The table itself is stored AFTER the code body, which is why the count is
//  not bounded by the header page: any number of fixups fits.
//  The wrapper writes these as two zero words -- the build fills them in.

// --- +3: flags -----------------------------------------------------------
//  Write flags as a named expression, never as a bare number:
//
//      .byte KF_RELOCATABLE | KF_TAKES_ARGS   // +3:  flags
//
//  and do NOT re-declare these names in a task, lib or .cmd wrapper:
//  KickAssembler symbols are global across the whole assembly, so a local
//  copy is a duplicate-symbol error.

.const KF_RELOCATABLE   = $01   // task has a fixup table and can be relocated (required)
.const KF_NEEDS_SCREEN  = $02   // task requires an allocated screen (defined, unused)
.const KF_REENTRANT     = $04   // name-keyed shared code; each instance gets its own data buffer
.const KF_TAKES_ARGS    = $08   // loader copies `run` args into the instance buffer at spawn
.const KF_MALLOC_RAM    = $10   // loader kMallocs a program-RAM block (kArg+2/+3 = pages)
.const KF_RE_RUNNABLE   = $20   // a second `run` loads a fresh pool copy (no sharing);
                                //   works with KF_RELOCATABLE, and is NOT reentrant
.const KF_NOT_EVICTABLE = $40   // pinned: dlEvict never swaps this task out. If every
                                //   resident task is pinned, a pool-full load fails with
                                //   error 4 ("? no space in pool")
.const DYN_FLAG_SWAPPED = $80   // dyn-table bit, NOT a header flag: code was evicted

// --- +10..+12: libMask bits ----------------------------------------------
//  One bit per library in a 24-bit mask, so a task declares its dependencies as
//
//      .word (1 << LIB_FSREAD) | (1 << LIB_STRING)   // +10: libMask low 16
//      .byte 0                                      // +12: libMask bits 16-23
//
//  Bits 0-15 are the little-endian word at +10/+11; bits 16-23 are the byte at
//  +12. Existing tasks leave the high byte 0; dedicated ids 16-23 use it.
//
//  A libMask is a LIFETIME declaration: what a task declares stays in the
//  pool until the task exits (or calls kLibHold) -- see
//  docs/dynamic-libraries.md.
//
//  WARNING: These ids ARE the index order of the library descriptor tables in
//  src/main.asm (libNameLo/Hi, libEntryCount, libEager, libStartPage,
//  libPages, libRefCount). Those tables are positional, so inserting a
//  library in the middle SHIFTS every id after it. tools/check-lib-ids.ps1
//  reads that order and fails the build when it disagrees with this list,
//  so the two cannot drift silently -- keep both in step.
.const LIB_TIME     = 0   // 3 entries
.const LIB_FSWRITE  = 1   // 6 entries -- the write half of the filesystem
.const LIB_GFX      = 2   // 13 entries, eager
.const LIB_FP       = 3   // 1 entry, eager
.const LIB_STRING   = 4   // 8 entries (the 7 string calls + the line editor)
.const LIB_SID      = 5   // 2 entries, lazy
.const LIB_IPC      = 6   // 2 entries, lazy
.const LIB_SPRITE   = 7   // 4 entries (sheet/frame/pos/reg), eager
.const LIB_MOUSE    = 8   // 1 entry, eager
.const LIB_FSREAD   = 9   // 3 entries -- the read half of the filesystem
.const LIB_JOY      = 10  // 1 entry (kJoyCall), lazy -- the joystick in either port
.const LIB_SCREEN   = 11  // 5 entries, lazy -- kShareScreen, kTakeScreenOwnership,
                          //   kViewScreen, kGetScrollRegion, kSetCursorColor
.const LIB_SPRMULT  = 12  // 5 entries, EAGER -- the virtual-sprite multiplexer
                          //   (kSpriteVPos/Look/Hide/Update/Off). Eager because its
                          //   frame hook is an absolute address the NMI jumps to:
                          //   a lazy library can be released and reloaded at a
                          //   different pool address, which would strand the hook
.const LIB_OVERLAY  = 13  // 2 entries, lazy -- kOvInit, kOvChange: a task's overlays
                          //   (src/tasks/overlay.inc is the task side)
.const LIB_STDIO    = 14  // 8 entries, lazy -- the shared C runtime: kCrtPrintf/kCrtPuts/kCrtMalloc/kCrtFree/kCrtToScreen/kCrtToAscii/kCrtSys/kCrtScrCommon
.const LIB_DIR      = 15  // 9 entries, lazy -- kDirResolve/kDirMkdir/kDirRmdir/kDirGetCwd/kDirSetCwd/kDirSplit/kDirOpenPath/kDirCreatePath/kDirRenamePath
//  ids 16-23 are reserved for ABI v10 (24 libraries); no .lib files or calls
//  exist yet. The descriptor tables carry zero entry counts and eager=0.
.const LIB_RESERVED16 = 16
.const LIB_RESERVED17 = 17
.const LIB_RESERVED18 = 18
.const LIB_RESERVED19 = 19
.const LIB_RESERVED20 = 20
.const LIB_RESERVED21 = 21
.const LIB_RESERVED22 = 22
.const LIB_RESERVED23 = 23
.const LIB_COUNT    = 24  // libraries the kernel descriptor tables define (16 defined + 8 reserved)
