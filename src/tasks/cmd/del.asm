// ==========================================
//  del.asm -- "del" command task (relocatable)
// ==========================================
//  Deletes every REU-FS entry matching a wildcard pattern on the
//  shell's shared screen, then exits. Non-reentrant, single-shot
//  command (shell Phase B).
//  Owner discovery: gettid -> taskParent[own] = shell slot -> kShareScreen.
//  Args come from cmdArgsBuf (shell's pcFgPs copies them).
//  Scratch: 28-byte instance buffer at (dataPtr).

.encoding "screencode_mixed"

// (syscall alias + dataPtr/kPtr/kArg are defined in tools/assemble-tasks.asm)

delBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE        // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word delEnd - del           // +5:  code size
    .byte 63, 0, 0               // +7:  data size (63B scratch), ZP base, ZP len
    .word (1 << LIB_FSREAD) | (1 << LIB_FSWRITE) | (1 << LIB_STRING) | (1 << LIB_SCREEN) | (1 << LIB_DIR)  // +10: libMask
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte delNameEnd - delName   // +13: name len
delName:
    .text "del"
delNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(delBinStart)

.import source "del.inc"
.label delEnd = *
