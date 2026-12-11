// ==========================================
//  reu-dma8-split.inc -- r8Cross, the bank-crossing half of reuDma8
// ==========================================
//  Sits in the kernel data block's free run at $42B7, below the dynamic tables
//  ($4310), because reuDma8 itself is inside the kernel core and the core has
//  no room to grow: reuDma8 gives this half's bytes back as a NOP sled so every
//  address above it in the core stays where it is.
//
//  Entered by `jmp r8Cross` from reuDma8 only when the 8-byte source starts in
//  the last 8 bytes of a bank ($DF05 = $FF, $DF04 = $F9-$FF). `rts` returns to
//  reuDma8's caller, the way a routine entered by `jsr` would.
//
//  In:  $DF02/$DF03 = C64 destination, $DF04/$DF05 = the source's offset
//       within its bank, Y = the bank, kPtr = the destination cell; $DF08 is
//       0 (length hi)
//  Out: the 8 bytes written at the destination
//  Clobbers: A, X, Y, $DF01-$DF08
//
//  The bank arrives in Y, it is NOT read from $DF06: on a REU larger than
//  512 KB the bank latch's upper five bits cannot be read back, so $DF06 reads
//  as bank|$F8 -- $FF for bank 7, and `+1` would give 0, putting the second
//  transfer in bank 0. $DF06 is write-only as far as this routine is concerned.
//
//  Both transfers get their own complete address setup. The first one leaves
//  $DF02/$DF03 and $DF04-$DF06 holding the address the REC stopped at -- the
//  wrap lands on 0, not on the next bank's first byte -- so the second
//  transfer's destination and source are written here rather than inherited.
//  The destination is kPtr/kPtr+1, which fontDmaTo sets from the same cell it
//  puts in $DF02/$DF03 and promises to preserve, so the split does not depend
//  on the REC's register write-back at all.
//  No wait between the transfers: the REU holds the CPU off the bus until a
//  transfer has moved its bytes (the same guarantee reuRun relies on).
r8Cross:
    sec
    lda #0
    sbc $df04                   // len1 = $100 - lo: 1..7 bytes to the bank's end
    sta $df07
    tax                         // park len1
    lda #$91
    sta $df01                   // transfer 1: the tail of this bank
    txa
    clc
    adc kPtr                    // dest2 = dest + len1
    sta $df02
    lda kPtr+1
    adc #0
    sta $df03
    lda #0
    sta $df04
    sta $df05
    txa
    eor #$ff
    clc
    adc #9                      // len2 = 8 - len1
    sta $df07
    tya
    clc
    adc #1
    sta $df06                   // the next bank
    lda #$91
    sta $df01                   // transfer 2: the rest, at the next bank's $0000
    rts
.label r8CrossEnd = *
