// ==========================================
//  crash.asm -- "crash" command task (relocatable)
// ==========================================
//  Shows and clears the kernel's pending BRK crash record: the killed task
//  slot, the PC of the BRK and the task name when available. The shell's own
//  shCrashReport consumes the same record after each command; running `crash`
//  before that report shows the detailed view once and clears the record.
//  Owner discovery: gettid -> taskParent[own] = shell slot -> kShareScreen.
//  Scratch: 16-byte instance buffer at (dataPtr).

.encoding "screencode_mixed"

crashBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE        // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word crashEnd - crash       // +5:  code size
    .byte 16, 0, 0               // +7:  data size (16B scratch), ZP base, ZP len
    .word (1 << LIB_STRING) | (1 << LIB_SCREEN) // +10: libMask
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte crNameEnd - crName     // +13: name len
crName:
    .text "crash"
crNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(crashBinStart)

.import source "crash.inc"
.label crashEnd = *
