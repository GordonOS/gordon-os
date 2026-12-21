; ==========================================
;  atoi.s -- atoi / atol
; ==========================================
;  int atoi (const char *s)
;  long atol (const char *s)
;  Shared entry, like cc65's: skip spaces/tabs (and their high-bit table
;  forms), take one optional sign, then accumulate decimal digits in a
;  wrapping 32-bit value. atoi reads the low word A/X; atol also reads the
;  high word in sreg.

.importzp sreg, ptr1, ptr2, tmp1

.export _atoi, _atol

.segment "CODE"

_atoi:
_atol:
    sta ptr1
    stx ptr1+1
    lda #0
    sta tmp1
    sta ptr2
    sta ptr2+1
    sta sreg
    sta sreg+1
    ldy #0

; --- skip space and tab ------------------------------------------------------
atoiSkip:
    lda (ptr1),y
    cmp #' '
    beq atoiSkipNext
    cmp #$A0
    beq atoiSkipNext
    cmp #$09
    beq atoiSkipNext
    cmp #$89
    beq atoiSkipNext
    jmp atoiSign
atoiSkipNext:
    iny
    bne atoiSkip
    inc ptr1+1
    jmp atoiSkip

; --- optional sign -----------------------------------------------------------
atoiSign:
    cmp #'+'
    beq atoiSignNext
    cmp #'-'
    bne atoiDigits
    lda #$FF
    sta tmp1
atoiSignNext:
    iny
    bne atoiDigits
    inc ptr1+1

; --- decimal digits ----------------------------------------------------------
atoiDigits:
    lda (ptr1),y
    sec
    sbc #'0'
    bcc atoiDone
    cmp #10
    bcs atoiDone
    tax

    asl ptr2
    rol ptr2+1
    rol sreg
    rol sreg+1

    lda sreg+1
    pha
    lda sreg
    pha
    lda ptr2+1
    pha
    lda ptr2
    pha

    asl ptr2
    rol ptr2+1
    rol sreg
    rol sreg+1
    asl ptr2
    rol ptr2+1
    rol sreg
    rol sreg+1

    clc
    pla
    adc ptr2
    sta ptr2
    pla
    adc ptr2+1
    sta ptr2+1
    pla
    adc sreg
    sta sreg
    pla
    adc sreg+1
    sta sreg+1

    txa
    clc
    adc ptr2
    sta ptr2
    lda ptr2+1
    adc #0
    sta ptr2+1
    lda sreg
    adc #0
    sta sreg
    lda sreg+1
    adc #0
    sta sreg+1

    iny
    bne atoiDigits
    inc ptr1+1
    jmp atoiDigits

; --- return low word in A/X, high word in sreg; negate if needed ------------
atoiDone:
    lda ptr2
    ldx ptr2+1
    ldy tmp1
    beq atoiReturn
    clc
    eor #$FF
    adc #1
    pha
    txa
    eor #$FF
    adc #0
    tax
    lda sreg
    eor #$FF
    adc #0
    sta sreg
    lda sreg+1
    eor #$FF
    adc #0
    sta sreg+1
    pla
atoiReturn:
    rts
