// pool.asm -- "pool" command task (relocatable)
.encoding "screencode_mixed"
poolBinStart:
    .word HDR_MAGIC
    .byte KF_RELOCATABLE
    .word $5000
    .word poolEnd - poolTaskStart
    .byte 13, 0, 0
    .word (1 << LIB_STRING) | (1 << LIB_SCREEN)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte poolNameEnd - poolName
poolName:
    .text "pool"
poolNameEnd:
    .word 0
    .word 0
    HeaderTail(poolBinStart)
.import source "pool.inc"
.label poolEnd = *
