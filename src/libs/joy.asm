// ==========================================
//  joy.asm -- dynamic library "joy.lib" (lib 10, 1 entry)
// ==========================================
//  The joystick in either control port, behind one dispatching call:
//
//      kJoyCall     A = opcode
//        JOY_READ     X = port (1 or 2) -> A = the JOY_* bits held now (joy.inc),
//                     ACTIVE HIGH, C=0. A = 0 when the calling task does not own the
//                     display (kbFocus), so a game in the background never reacts to
//                     the stick. C=1 (A = 0) for a port other than 1 or 2.
//                     Z/N follow A, so `beq` after the call means "nothing held".
//      Anything else in A: C=1, A = 0, nothing read.
//      X and Y are preserved.
//
//  WHY THE PORTS ARE READ THIS WAY. Both ports share CIA #1 with the keyboard, and
//  the kernel's keyboard scan WRITES $DC00 (port A) to drive the matrix columns:
//    - Port 2 is port A, PA0-PA4. A plain `lda $dc00` returns the column the scan
//      left driven, not the stick, so DDRA is set to 0 (all inputs) for the read
//      and put back.
//    - Port 1 is port B, PB0-PB4 -- the matrix rows. With a column driven low a
//      pressed key reads as a stick line, so $DC00 is set to $FF (no column driven)
//      for the read and put back.
//  Both run inside SEI: a keyboard scan in that window would drive nothing and see a
//  phantom "no keys". The lines are active low (the C64's pull-ups); the result is
//  inverted once here, so a consumer tests "bit set = held".
//
//  LAZY: the first JOY_READ loads the library (a game reads the stick every frame).
//  All labels prefixed joy* (one global KickAssembler namespace).

.encoding "screencode_mixed"

// (kernel aliases + joy.inc constants are imported globally by
//  tools/assemble-tasks.asm -- do not re-declare them here.)

joyBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE        // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word joyEnd - joyCode       // +5:  code size
    .byte 0, 0, 0                // +7:  data size, ZP base, ZP len (libs: none)
    .word 0                      // +10: reserved (libs consume no libMask)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte joyNameEnd - joyName   // +13: name len
joyName:
    .text "joy"
joyNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(joyBinStart)

joyCode:
    .word joyExec                // entry table -- 1 entry = kJoyCall

// ==========================================
//  joyExec -- kJoyCall: the library's one call entry
// ==========================================
joyExec:
    cmp #JOY_READ
    bne joyBad                   // the only opcode so far
    lda curTask
    cmp kbFocus
    bne joyNone                  // not the display owner: the stick is not ours
    cpx #2
    beq joyPort2
    cpx #1
    bne joyBad
// --- port 1: PB0-PB4, with no keyboard column driven ---
    php
    sei
    lda $dc00
    pha                          // the column a keyboard scan left selected
    lda #$ff
    sta $dc00                    // drive no column: only the stick pulls a row low
    lda $dc01
    lda $dc01                    // the second read, as the keyboard scan does (settle)
    eor #JOY_ALL
    and #JOY_ALL                 // active high, PB5-PB7 dropped
    sta joyTmp                   // (read back below while still SEI'd)
    pla
    sta $dc00                    // the scan's column back
    lda joyTmp
    plp
    and #JOY_ALL                 // Z/N from the result, not the caller's restored P
    clc
    rts
// --- port 2: PA0-PA4, with port A made an input ---
joyPort2:
    php
    sei
    lda $dc02
    pha                          // DDRA: the keyboard scan needs it as output
    lda #0
    sta $dc02
    lda $dc00                    // now this is the stick
    eor #JOY_ALL
    and #JOY_ALL                 // active high, PA5-PA7 dropped
    sta joyTmp
    pla
    sta $dc02                    // DDRA back before anything can scan again
    lda joyTmp
    plp
    and #JOY_ALL                 // Z/N from the result, not the caller's restored P
    clc
    rts
joyNone:
    lda #0
    clc
    rts
joyBad:
    lda #0
    sec
    rts

joyTmp:
    .byte 0                      // one byte, used only inside an SEI window

.label joyEnd = *
.assert "joy.lib fits 1 page", ((joyEnd - joyCode) <= 256) ? 1 : 0, 1
