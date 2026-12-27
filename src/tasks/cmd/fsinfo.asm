// fsinfo.asm -- "fsinfo" command task (relocatable)
.encoding "screencode_mixed"
fsinfoBinStart:
    .word HDR_MAGIC
    .byte KF_RELOCATABLE
    .word $5000
    .word fsinfoEnd - fsinfoTaskStart
    .byte 23, 0, 0
    .word (1 << LIB_FSREAD) | (1 << LIB_STRING) | (1 << LIB_SCREEN)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte fsinfoNameEnd - fsinfoName
fsinfoName:
    .text "fsinfo"
fsinfoNameEnd:
    .word 0
    .word 0
    HeaderTail(fsinfoBinStart)
.import source "fsinfo.inc"
.label fsinfoEnd = *
