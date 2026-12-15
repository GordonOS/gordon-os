// ==========================================
//  prolog.asm -- the Prolog interpreter task (relocatable)
// ==========================================
//  S0, the skeleton: its own surface, the banner, the "?- " prompt, an echoed
//  line and a `halt.` that leaves. The interpreter is built up in the steps of
//  docs/plans/prolog.md.

.encoding "screencode_mixed"

// Instance-buffer layout. Declared here because the header needs the size
// before the body is imported; prolog.inc uses the same constants.
.const PL_LINE      = 0         // 1 byte:  the typed line's length (0..40)
.const PL_LINEBUF   = 1         // 40 bytes: the typed line, screen codes
.const PL_LINE_MAX  = 40
.const PL_DATA_SIZE = PL_LINEBUF + PL_LINE_MAX

// The zero-page window this task keeps across a switch: the interpreter's hot
// pointers (S2 on). $04-$23 leaves the low scratch, the library scratch and
// the kernel's IRQ bytes alone. prolog.inc declares what lives there.
.const PL_ZP_BASE   = $04
.const PL_ZP_LEN    = 32

prologBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE | KF_NOT_EVICTABLE
                                 // +2:  flags: a session owns a 16 KB heap, so it is pinned
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word prologEnd - prologMain // +5:  code size (the entry is the first label)
    .byte PL_DATA_SIZE, PL_ZP_BASE, PL_ZP_LEN
                                 // +7:  data size, zero page base and length
    .word 0                      // +10: libMask -- no libraries yet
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
