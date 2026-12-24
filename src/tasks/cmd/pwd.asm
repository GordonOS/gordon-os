// pwd.asm -- "pwd" command task (relocatable)
.encoding "screencode_mixed"
pwdBinStart:
    .word HDR_MAGIC
    .byte KF_RELOCATABLE
    .word $5000
    .word pwdEnd - pwd
    .byte 246, 0, 0
    .word (1 << LIB_DIR) | (1 << LIB_FSREAD) | (1 << LIB_SCREEN)
    .byte pwdNameEnd - pwdName
pwdName:
    .text "pwd"
pwdNameEnd:
    .word 0
    .word 0
    HeaderTail(pwdBinStart)
.import source "pwd.inc"
.label pwdEnd = *
