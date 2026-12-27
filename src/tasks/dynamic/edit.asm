// ==========================================
//  edit.asm -- "edit" task (relocatable, .tsk)
// ==========================================
//  Wraps edit.inc -- zero source changes.
//  Nominal origin $5000 (page-aligned; delta_lo=0 for any pool).

.encoding "screencode_mixed"

// (syscall alias + dataPtr/kPtr/kArg defined in tools/assemble-tasks.asm)

editBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE | KF_TAKES_ARGS | KF_RE_RUNNABLE | KF_NOT_EVICTABLE
                                 // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word editEnd - edit         // +5:  code size
    .byte 208, $02, 4          // +7:  data size, ZP base, ZP len (ED_ZB/ED_ZT, edit-store.inc)
    .word (1 << LIB_FSREAD) | (1 << LIB_FSWRITE) | (1 << LIB_STRING) | (1 << LIB_SCREEN)  // +10: libMask -- string.lib is
                                 //   lazy, pulled in by the first kByteToHex, but
                                 //   it must be OWNED: an undeclared call loads it
                                 //   at refcount 0 and strands its pages
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte editNameEnd - editName // +13: name len
editName:
    .text "edit"
editNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(editBinStart)

.import source "edit.inc"
.label editEnd = *
