// ==========================================
//  ovltest.asm -- "ovltest" command: the overlay facility's self-test (relocatable)
// ==========================================
//  Three overlays behind one window (ovltest-ov0/1/2.inc), loaded through
//  src/tasks/overlay.inc, with a fixed sequence of checks: every overlay loaded and
//  run, a reload, a nested entry refused, a non-returning exit followed by a reset,
//  an overlay number out of range, and the depth back at 0. Each check prints a line;
//  the last line says how many passed. Overlays: docs/writing-relocatable-tasks.md
//  section 16.

.encoding "screencode_mixed"

ovltestBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE         // +2:  flags (not KF_REENTRANT: overlays need their own window)
    .word $5000                  // +3:  origin (nominal -- matches tasks.json)
    .word ovltestEnd - ovltest   // +5:  code size = end - entry label
    .byte 0                      // +7:  data_size (0 = no instance buffer)
    .byte 0, 0                   // +8/+9: zp_base, zp_len (0 = no ZP save)
    .word (1 << LIB_SCREEN) | (1 << LIB_OVERLAY)  // +10: libMask -- kShareScreen; kOvInit/kOvChange
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte ovltestNameEnd - ovltestName  // +13: name length
ovltestName:
    .text "ovltest"
ovltestNameEnd:
    .word 0                      // fixup_count (written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(ovltestBinStart)

ovltestBodyStart:
.import source "ovltest.inc"
.label ovltestEnd = *

.assert "ovltest: the entry label must be the first body label", ovltest, ovltestBodyStart
