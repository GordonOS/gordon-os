// pool.asm -- "pool" command task (relocatable)
.encoding "screencode_mixed"
poolBinStart:
    .word HDR_MAGIC
    .byte KF_RELOCATABLE
    .word $5000
    .word poolEnd - poolTaskStart
    .byte 13, 0, 0
    .word (1 << LIB_STRING) | (1 << LIB_SCREEN)
    .byte poolNameEnd - poolName
poolName:
    .text "pool"
poolNameEnd:
    .word 0
    .word 0
    HeaderTail(poolBinStart)
.import source "pool.inc"
.label poolEnd = *
