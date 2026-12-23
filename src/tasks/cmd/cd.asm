// cd.asm -- "cd <path>" command task (relocatable)
.encoding "screencode_mixed"
cdBinStart:
    .word HDR_MAGIC
    .byte KF_RELOCATABLE
    .word $5000
    .word cdTaskEnd - cd
    .byte 0, 0, 0
    .word (1 << LIB_DIR) | (1 << LIB_SCREEN)
    .byte cdNameEnd - cdName
cdName:
    .text "cd"
cdNameEnd:
    .word 0
    .word 0
    HeaderTail(cdBinStart)
.import source "cd.inc"
.label cdTaskEnd = *
