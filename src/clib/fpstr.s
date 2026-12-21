; ==========================================
;  fpstr.s -- decimal text for a gos_float
; ==========================================
;  gos_fp_to_str (buf, value, prec) writes the abs integer part, then a dot
;  and prec fractional digits (truncated, not rounded). The output pointer
;  is kept in zero page and the float temporaries in BSS so the wrapper calls
;  cannot clobber the formatter's state.

.import _gos_fp_abs, _gos_fp_to_int, _gos_fp_from_int, _gos_fp_sub, _gos_fp_mul10
.importzp sp, ptr1, tmp1, tmp2

.export _gos_fp_to_str

.segment "ZEROPAGE"
fsOut:      .res 2

.segment "RODATA"
fstPow:
    .word 10000, 1000, 100, 10

.segment "BSS"
fsF:        .res 5
fsFrac:     .res 5
fsAux:      .res 5
fsIv:       .res 2
fsIp:       .res 2
fsBuf:      .res 2
fsPrec:     .res 1
fsCnt:      .res 1
fsStarted:  .res 1

.segment "CODE"

; --- A/X -> push a word onto the C stack -------------------------------------
fpStrPushAX:
    sta tmp1
    stx tmp2
    lda sp
    sec
    sbc #2
    sta sp
    bcs fpStrPushOk
    dec sp+1
fpStrPushOk:
    ldy #0
    lda tmp1
    sta (sp),y
    iny
    lda tmp2
    sta (sp),y
    rts

; --- A = char: write it at fsOut and advance ---------------------------------
fpStrPutA:
    ldy #0
    sta (fsOut),y
    inc fsOut
    bne fpStrPutADone
    inc fsOut+1
fpStrPutADone:
    rts

; char *gos_fp_to_str (char *buf, const gos_float *a, unsigned char prec)
_gos_fp_to_str:
    sta fsPrec
    ldy #2
    lda (sp),y
    sta fsOut
    sta fsBuf
    ldy #3
    lda (sp),y
    sta fsOut+1
    sta fsBuf+1

    ldy #1
    lda (sp),y
    sta ptr1+1
    ldy #0
    lda (sp),y
    sta ptr1

    ldy #4
    lda (ptr1),y
    and #$80
    beq fsNoMinus
    ldy #0
    lda (ptr1),y
    beq fsNoMinus
    lda #'-'
    jsr fpStrPutA
fsNoMinus:

    lda #<fsF
    ldx #>fsF
    jsr fpStrPushAX
    lda ptr1
    ldx ptr1+1
    jsr _gos_fp_abs

    lda #<fsIv
    ldx #>fsIv
    jsr fpStrPushAX
    lda #<fsF
    ldx #>fsF
    jsr _gos_fp_to_int
    cmp #0
    beq fsIntOk
    lda #0
    sta fsIv
    sta fsIv+1
fsIntOk:

    lda fsIv
    sta fsIp
    lda fsIv+1
    sta fsIp+1
    lda fsIp
    ora fsIp+1
    bne fsIntNZ
    lda #'0'
    jsr fpStrPutA
    jmp fsIntDone
fsIntNZ:
    lda #0
    sta fsStarted
    ldx #0
fsPowLoop:
    lda #0
    sta fsCnt
fsSubLoop:
    lda fsIp
    sec
    sbc fstPow,x
    tay
    lda fsIp+1
    sbc fstPow+1,x
    bcc fsSubLess
    sta fsIp+1
    sty fsIp
    inc fsCnt
    jmp fsSubLoop
fsSubLess:
    lda fsCnt
    beq fsDigitZero
    lda #1
    sta fsStarted
    lda fsCnt
    ora #$30
    jsr fpStrPutA
    jmp fsNextPow
fsDigitZero:
    lda fsStarted
    beq fsNextPow
    lda #'0'
    jsr fpStrPutA
fsNextPow:
    inx
    inx
    cpx #8
    bcc fsPowLoop
    lda fsIp
    ora #$30
    jsr fpStrPutA
fsIntDone:

    lda fsPrec
    bne fsHasFrac
    jmp fsFinish
fsHasFrac:
    lda #'.'
    jsr fpStrPutA

    lda #<fsAux
    ldx #>fsAux
    jsr fpStrPushAX
    lda fsIv
    ldx fsIv+1
    jsr _gos_fp_from_int

    lda #<fsFrac
    ldx #>fsFrac
    jsr fpStrPushAX
    lda #<fsF
    ldx #>fsF
    jsr fpStrPushAX
    lda #<fsAux
    ldx #>fsAux
    jsr _gos_fp_sub

fsFracLoop:
    lda fsPrec
    bne fsFracMore
    jmp fsFinish
fsFracMore:
    dec fsPrec

    lda #<fsFrac
    ldx #>fsFrac
    jsr fpStrPushAX
    lda #<fsFrac
    ldx #>fsFrac
    jsr _gos_fp_mul10

    lda #<fsIv
    ldx #>fsIv
    jsr fpStrPushAX
    lda #<fsFrac
    ldx #>fsFrac
    jsr _gos_fp_to_int
    cmp #0
    beq fsFracIvOk
    lda #0
    sta fsIv
    sta fsIv+1
fsFracIvOk:
    lda fsIv
    clc
    adc #'0'
    jsr fpStrPutA

    lda #<fsAux
    ldx #>fsAux
    jsr fpStrPushAX
    ldx #0
    lda fsIv
    jsr _gos_fp_from_int

    lda #<fsFrac
    ldx #>fsFrac
    jsr fpStrPushAX
    lda #<fsFrac
    ldx #>fsFrac
    jsr fpStrPushAX
    lda #<fsAux
    ldx #>fsAux
    jsr _gos_fp_sub
    jmp fsFracLoop

fsFinish:
    lda #0
    jsr fpStrPutA
    lda sp
    clc
    adc #4
    sta sp
    bcc fsRetOk
    inc sp+1
fsRetOk:
    lda fsBuf
    ldx fsBuf+1
    rts
