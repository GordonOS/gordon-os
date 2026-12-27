// rmdir.asm -- "rmdir <path>" command task (relocatable)
.encoding "screencode_mixed"
rmdirBinStart:
    .word HDR_MAGIC
    .byte KF_RELOCATABLE
    .word $5000
    .word rmdirEnd - rmdir
    .byte 1, 0, 0
    .word (1 << LIB_DIR) | (1 << LIB_SCREEN)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte rmdirNameEnd - rmdirName
rmdirName:
    .text "rmdir"
rmdirNameEnd:
    .word 0
    .word 0
    HeaderTail(rmdirBinStart)
.import source "rmdir.inc"
.label rmdirEnd = *
