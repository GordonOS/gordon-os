// ==========================================
//  time.asm -- dynamic library "time.lib" (lib 0, 3 entries)
// ==========================================
//  getTime/setTime/printTime -- CIA #1 Time-of-Day clock (12-hour AM/PM).
//  Entry-table order = call-index order: getTime(0), setTime(1),
//  printTime(2). printTime uses a LIB-LOCAL buffer (not the kernel
//  timeBuf) so it has no fixed-address dependency, and calls the resident
//  kBlitChar jump-table entry by its fixed address. The two digits of each
//  field come from the local timeLibBcd, not string.lib's kByteToHex: a library
//  cannot declare a library, so a call into string.lib would load it with no
//  owner whenever no task held it, and its pages could never be freed.
//  printTime blits "HH:MM:SS AM/PM" at (X=col, Y=row) with NO cursor
//  advance and NO char-shadow mirror -- fixed-position output.

.encoding "screencode_mixed"

timeLibBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE        // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word timeLibEnd - timeLibCode // +5: code size
    .byte 0, 0, 0                // +7:  data size, ZP base, ZP len
    .word 0                      // +10: reserved (libs consume no libMask)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte timeLibNameEnd - timeLibName  // +13: name len
timeLibName:
    .text "time"
timeLibNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(timeLibBinStart)

timeLibCode:
    .word timeLibGet, timeLibSet, timeLibPrint  // entry table (3 entries)

timeLibGet:
    lda $dc0b                   // hours -> latches all TOD registers
    sta kArg+3
    lda $dc0a
    sta kArg+2
    lda $dc09
    sta kArg+1
    lda $dc08
    sta kArg
    rts

timeLibSet:
    lda kArg+3                  // hours (bit 7 = PM)
    and #$7f
    cmp #$12
    beq tlsTwelve
    lda kArg+3
    sta $dc0b                   // hours: stops the clock
tlsRest:
    lda kArg+2
    sta $dc0a                   // minutes
    lda kArg+1
    sta $dc09                   // seconds
    lda kArg
    sta $dc08                   // 1/10 sec: starts the clock
    rts
//  12 o'clock. A written 12 does not keep its AM/PM flag (VICE stores 12 PM for both),
//  so the clock starts at 11:59:59.9 with the other flag and rolls over into the 12
//  asked for; minutes, seconds and tenths are written once it has. A clock that does
//  not tick ends the wait after about a second.
tlsTwelve:
    txa
    pha
    tya
    pha
    lda kArg+3
    eor #$83                    // $12 | flag -> $11 | the other flag
    sta $dc0b
    lda #$59
    sta $dc0a
    sta $dc09
    lda #$09
    sta $dc08                   // runs from 11:59:59.9
    ldx #0
    ldy #0
tlsWait:
    lda $dc0b                   // hours: latches the read registers
    bit $dc08                   // tenths: releases the latch
    cmp kArg+3
    beq tlsRolled
    dex
    bne tlsWait
    dey
    bne tlsWait
tlsRolled:
    pla
    tay
    pla
    tax
    jmp tlsRest

timeLibPrint:
    php; sei                    // atomic: prevent preemption during build
    stx timeLibCol              // blit column (input X)
    sty timeLibRow              // blit row (input Y)
    jsr timeLibGet              // lib-internal call (relocated via fixup)
    ldx #0
    lda kArg+3                  // hours (bit 7 = PM)
    and #$7f
    jsr timeLibBcd              // "12" -> timeLibBuf+0
    lda kArg+2
    jsr timeLibBcd              // "34" -> timeLibBuf+3
    lda kArg+1
    jsr timeLibBcd              // "56" -> timeLibBuf+6
    lda #'A'
    bit kArg+3
    bpl timeLibAm               // bit 7 set -> PM
    lda #'P'
timeLibAm:
    sta timeLibBuf+9
    // blit "HH:MM:SS AM/PM" at (col+i, row) -- kBlitChar has no cursor
    // advance and no char-shadow mirror, so the clock never moves the
    // shell's cursor nor pollutes its shadow.
    lda #0
    sta timeLibIdx
timeLibBlit:
    ldy timeLibIdx
    tya
    clc
    adc timeLibCol
    tax                         // X = col + i
    lda timeLibBuf,y            // char (screen code)
    ldy timeLibRow              // Y = row
    jsr kBlitChar               // blit at (X,Y); clobbers A, X, Y
    inc timeLibIdx
    lda timeLibIdx
    cmp #11
    bcc timeLibBlit
    plp                         // restore original interrupt state
    rts

// --- timeLibBcd -- the two decimal digits of BCD byte A, as screen codes, at
//     timeLibBuf+X and +X+1, then X += 3 (past the separator that follows). The
//     TOD registers are BCD, so each nibble is 0-9, and the screen codes for
//     '0'-'9' are $30-$39. Clobbers A.
timeLibBcd:
    pha
    lsr; lsr; lsr; lsr          // tens
    ora #$30
    sta timeLibBuf,x
    pla
    and #$0f                    // units
    ora #$30
    sta timeLibBuf+1,x
    inx
    inx
    inx
    rts

timeLibIdx:
    .byte 0
timeLibCol:
    .byte 0
timeLibRow:
    .byte 0
timeLibBuf:
    .text "00:00:00 AM"         // the separators, the space and the M stay put
.label timeLibEnd = *
