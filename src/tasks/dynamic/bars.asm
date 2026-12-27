// ==========================================
//  bars.asm -- colour bars from raster splits
// ==========================================
//  Wraps bars.inc: V2's colour-bar demo (raster splits, src/kernel/frame-split.inc).
//  A multicolour screen with nothing drawn shows the background colour everywhere;
//  the frame hook changes it, and the border, every 8 lines in 17 splits a frame,
//  and the bars bounce up and down. Keys: q exits.
.encoding "screencode_mixed"

.const BR_ZP_BASE = $02
.const BR_ME      = BR_ZP_BASE + 0   // this task's slot
.const BR_ZP_LEN  = 1

barsBinStart:
    .word HDR_MAGIC              // +0:  magic
    .byte KF_RELOCATABLE         // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word barsEnd - bars         // +5:  code size
    .byte 0, BR_ZP_BASE, BR_ZP_LEN  // +7: data size, ZP base, ZP len
    .word 0                      // +10: libMask
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte barsNameEnd - barsName
barsName:
    .text "bars"
barsNameEnd:
    .word 0                      // fixup_count (written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(barsBinStart)

.import source "bars.inc"
.label barsEnd = *
