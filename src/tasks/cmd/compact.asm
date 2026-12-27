// ==========================================
//  compact.asm -- "compact" command task (relocatable)
// ==========================================
//  Reclaims REU-FS space: packs every live file down to the front of the
//  data region and releases the directory slots held by tombstones, then
//  sets nextFreeOffset so `dir`'s free figure reflects reality.
//
//  Non-reentrant, single-shot command (shell Phase B). One optional arg,
//  "check", makes it a read-only verify + measure that stops before Pass 2
//  (the arg comes from cmdArgsBuf, which the shell fills at spawn).
//  Owner discovery: gettid -> taskParent[own] = shell slot -> kShareScreen.
//
//  HARD CONSTRAINT: all logic lives in compact.inc. There is
//  no kernel space left -- filesys.lib must not grow (a resident task declares
//  it and then holds its pages for the session) -- so this adds no kernel call,
//  jump-table entry, kernel-data byte or lib entry. libMask = 0: no library is loaded.

.encoding "screencode_mixed"

// (syscall alias + dataPtr/kPtr/kArg + kernel-data aliases come from
//  tools/assemble-tasks.asm + src/tasks/kernel-data.inc)

// Instance buffer size -- single source of truth: compact.inc asserts that
// its whole layout (CMP_END) fits inside this value.
.const CMP_DATA_SIZE = 240

// MAX_TASKS, TA_DEAD, TA_SWAPPED: src/kernel/kernel-shared.inc (imported
// globally via src/tasks/kernel-data.inc).

compactBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE        // +2:  flags (no KF_TAKES_ARGS)
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word compactEnd - compact   // +5:  code size
    .byte CMP_DATA_SIZE          // +7:  instance buffer size
    .byte 0, 0                   // +8:  ZP base, ZP len
    .word (1 << LIB_SCREEN)      // +10: libMask -- screen.lib (kShareScreen)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte compactNameEnd - compactName  // +13: name len
compactName:
    .text "compact"
compactNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(compactBinStart)

.import source "compact.inc"
.label compactEnd = *
