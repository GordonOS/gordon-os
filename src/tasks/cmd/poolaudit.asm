// ==========================================
//  poolaudit.asm -- "poolaudit" command task (relocatable)
// ==========================================
//  Recomputes the expected pool bitmap from the dynamic task, program-RAM,
//  malloc and library tables, compares it with poolBitmap, and reports page
//  mismatches plus free-run fragmentation. The normal pool listing remains
//  the `pool` command; this command is an invariant check.
//  Owner discovery: gettid -> taskParent[own] = shell slot -> kShareScreen.
//  Scratch: 32-byte instance buffer at (dataPtr).

.encoding "screencode_mixed"

poolauditBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE        // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word poolauditEnd - poolaudit // +5: code size
    .byte 32, 0, 0               // +7:  data size (32B scratch), ZP base, ZP len
    .word (1 << LIB_SCREEN)      // +10: libMask
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte paNameEnd - paName     // +13: name len
paName:
    .text "poolchk"
paNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(poolauditBinStart)

.import source "poolaudit.inc"
.label poolauditEnd = *
