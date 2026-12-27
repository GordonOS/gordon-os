// ==========================================
//  musedit.asm -- tracker-style editor for COMPUTE!'s Sidplayer (.mus) tunes
// ==========================================
//  Wraps musedit.inc -- the task body, its generated tables and the piano glyphs.
//  Nominal origin $5000 (page-aligned; delta_lo=0 for any pool page).

.encoding "screencode_mixed"

// (syscall alias + dataPtr/kPtr/kArg defined in tools/assemble-tasks.asm)

// The instance buffer's size. Declared here because the header needs it before
// the body is imported; musedit.inc's zero loop uses the same constant.
.const MU_DATA_SIZE = 255

// The zero page window this task keeps across a switch: $0b-$ea, leaving $02-$0a
// to sid.lib's scratch (the parent's hush uses it, and the music child declares it
// in its own SPAWN arguments) and $f0-$ff to the kernel's IRQ. musedit.inc declares
// the state that lives there.
.const MU_ZP_BASE   = $0b
.const MU_ZP_LEN    = 229

museditBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE | KF_TAKES_ARGS | KF_NOT_EVICTABLE
                                 // +2:  flags: it holds unsaved work, so it is pinned
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word museditEnd - museditMain // +5: code size (the entry is the first label)
    .byte MU_DATA_SIZE, MU_ZP_BASE, MU_ZP_LEN
                                 // +7:  data size, zero page base and length
    .word (1 << LIB_FSREAD) | (1 << LIB_FSWRITE) | (1 << LIB_SID) | (1 << LIB_SPRITE) | (1 << LIB_MOUSE) | (1 << LIB_OVERLAY)
                                 // +10: fswrite 1 + fsread 9 + sid 5 + overlay 13 lazy, sprite 7 + mouse 8 eager
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte museditNameEnd - museditName // +13: name length
museditName:
    .text "musedit"
museditNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(museditBinStart)

.import source "musedit-msgs.inc"
.import source "musedit.inc"
.import source "musedit-glyphs.inc"
.import source "musedit-tables.inc"
.label museditEnd = *
