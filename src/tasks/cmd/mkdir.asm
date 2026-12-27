// mkdir.asm -- "mkdir <path>" command task (relocatable)
.encoding "screencode_mixed"
mkdirBinStart:
    .word HDR_MAGIC
    .byte KF_RELOCATABLE
    .word $5000
    .word mkdirEnd - mkdir
    .byte 1, 0, 0
    .word (1 << LIB_DIR) | (1 << LIB_SCREEN)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte mkdirNameEnd - mkdirName
mkdirName:
    .text "mkdir"
mkdirNameEnd:
    .word 0
    .word 0
    HeaderTail(mkdirBinStart)
.import source "mkdir.inc"
.label mkdirEnd = *
