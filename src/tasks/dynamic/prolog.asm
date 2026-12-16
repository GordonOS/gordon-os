// ==========================================
//  prolog.asm -- the Prolog interpreter task (relocatable)
// ==========================================
//  S0, the skeleton: its own surface, the banner, the "?- " prompt, an echoed
//  line and a `halt.` that leaves. The interpreter is built up in the steps of
//  docs/plans/prolog.md.

.encoding "screencode_mixed"

// Instance-buffer layout. Declared here because the header needs the size
// before the body is imported; prolog.inc uses the same constants.
.const PL_LINEBUF   = 0         // 128 bytes: the line buffer (127 chars + NUL)
.const PL_LINE_MAX  = 127
.const PL_DATA_SIZE = PL_LINEBUF + PL_LINE_MAX + 1

// The zero-page window this task keeps across a switch: the interpreter's block
// bases, its (zp),y pointers and every scratch slot that fits. The scheduler DMAs
// it to and from the slot's REU shadow on every switch, so it is per-task memory;
// $02-$EF leaves the kernel's own IRQ bytes ($F0-$FF) alone. prolog-data.inc lays
// the window out.
.const PL_ZP_BASE   = $02
.const PL_ZP_LEN    = 238

prologBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE | KF_NOT_EVICTABLE
                                 // +2:  flags: a session owns a 16 KB heap, so it is pinned
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word prologEnd - prologMain // +5:  code size (the entry is the first label)
    .byte PL_DATA_SIZE, PL_ZP_BASE, PL_ZP_LEN
                                 // +7:  data size, zero page base and length
    .word (1 << LIB_STRING) | (1 << LIB_OVERLAY)
                                 // +10: libMask -- string.lib (kReadString, kStrcmp) and
                                 //      overlay.lib (the reader, the writer, D, B1, B2), lazy
    .byte prologNameEnd - prologName // +12: name length
prologName:
    .text "prolog"
prologNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(prologBinStart)

prologBodyStart:
.import source "prolog.inc"
.label prologEnd = *

.assert "prolog: the entry label must be the first body label", prologMain, prologBodyStart
