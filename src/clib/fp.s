; ==========================================
;  fp.s -- the C face of fp.lib
; ==========================================
;  gos_float wrappers around kFpCall. A gos_float is the five bytes of
;  fac1; the wrappers copy to/from the library's $90-$C5 window and return
;  0 on success or 1 on error (gos_err holds the library error code).
;  gos_fp_cmp returns a signed comparison result, or -2 on error.
;
;  Exported functions use cc65's near calling convention: the last argument
;  arrives in A/X, earlier arguments sit on the C stack, and the callee
;  removes them before returning.
;
;  cc-build.py splits this file at every .export: the shared helpers are one
;  archive member and each wrapper its own, so a program pulls only the
;  wrappers it calls.

.import _gos_kFpCall, _gos_err
.importzp sp, ptr1, ptr2, ptr3, tmp1, tmp2, tmp3

FAC1    = $AC
FAC2    = $B3
FAC_SC  = $B8
F2FX    = $90

.segment "CODE"

.export _gos_fp_load1, _gos_fp_load2, _gos_fp_save1, _gos_fp_bin, _gos_fp_un
; --- FAC1 <- *(ptr3), FAC2 <- *(ptr2), FAC1 -> *(ptr1) -----------------------
_gos_fp_load1:
    ldy #0
    lda (ptr3),y
    sta FAC1
    iny
    lda (ptr3),y
    sta FAC1+1
    iny
    lda (ptr3),y
    sta FAC1+2
    iny
    lda (ptr3),y
    sta FAC1+3
    iny
    lda (ptr3),y
    sta FAC1+4
    rts

_gos_fp_load2:
    ldy #0
    lda (ptr2),y
    sta FAC2
    iny
    lda (ptr2),y
    sta FAC2+1
    iny
    lda (ptr2),y
    sta FAC2+2
    iny
    lda (ptr2),y
    sta FAC2+3
    iny
    lda (ptr2),y
    sta FAC2+4
    rts

_gos_fp_save1:
    ldy #0
    lda FAC1
    sta (ptr1),y
    iny
    lda FAC1+1
    sta (ptr1),y
    iny
    lda FAC1+2
    sta (ptr1),y
    iny
    lda FAC1+3
    sta (ptr1),y
    iny
    lda FAC1+4
    sta (ptr1),y
    rts

; --- binary ops: A = opcode, ptr3 = b, stack: a then r ------------------------
_gos_fp_bin:
    pha
    ldy #3
    lda (sp),y
    sta ptr1+1
    ldy #2
    lda (sp),y
    sta ptr1
    ldy #1
    lda (sp),y
    sta ptr2+1
    ldy #0
    lda (sp),y
    sta ptr2
    jsr _gos_fp_load2
    jsr _gos_fp_load1
    lda FAC2+4
    eor FAC1+4
    sta FAC_SC
    pla
    jsr _gos_kFpCall
    bcs fpBinFail
    lda #0
    sta _gos_err
    jsr _gos_fp_save1
    lda sp
    clc
    adc #4
    sta sp
    bcc fpBinOk
    inc sp+1
fpBinOk:
    lda #0
    ldx #0
    rts
fpBinFail:
    sta _gos_err
    lda sp
    clc
    adc #4
    sta sp
    bcc fpBinFailDone
    inc sp+1
fpBinFailDone:
    lda #1
    ldx #0
    rts

; --- unary ops: A = opcode, ptr3 = a, stack: r -------------------------------
_gos_fp_un:
    pha
    ldy #1
    lda (sp),y
    sta ptr1+1
    ldy #0
    lda (sp),y
    sta ptr1
    jsr _gos_fp_load1
    pla
    jsr _gos_kFpCall
    bcs fpUnFail
    lda #0
    sta _gos_err
    jsr _gos_fp_save1
    lda sp
    clc
    adc #2
    sta sp
    bcc fpUnOk
    inc sp+1
fpUnOk:
    lda #0
    ldx #0
    rts
fpUnFail:
    sta _gos_err
    lda sp
    clc
    adc #2
    sta sp
    bcc fpUnFailDone
    inc sp+1
fpUnFailDone:
    lda #1
    ldx #0
    rts

; --- binary entry points ------------------------------------------------------

.export _gos_fp_add
.import _gos_fp_bin
_gos_fp_add:
    sta ptr3
    stx ptr3+1
    lda #$00
    jmp _gos_fp_bin

.export _gos_fp_sub
.import _gos_fp_bin
_gos_fp_sub:
    sta ptr3
    stx ptr3+1
    lda #$01
    jmp _gos_fp_bin

.export _gos_fp_mul
.import _gos_fp_bin
_gos_fp_mul:
    sta ptr3
    stx ptr3+1
    lda #$02
    jmp _gos_fp_bin

.export _gos_fp_div
.import _gos_fp_bin
_gos_fp_div:
    sta ptr3
    stx ptr3+1
    lda #$03
    jmp _gos_fp_bin

.export _gos_fp_pow
.import _gos_fp_bin
_gos_fp_pow:
    sta ptr3
    stx ptr3+1
    lda #$04
    jmp _gos_fp_bin

; --- unary entry points -------------------------------------------------------

.export _gos_fp_neg
.import _gos_fp_un
_gos_fp_neg:
    sta ptr3
    stx ptr3+1
    lda #$05
    jmp _gos_fp_un

.export _gos_fp_abs
.import _gos_fp_un
_gos_fp_abs:
    sta ptr3
    stx ptr3+1
    lda #$06
    jmp _gos_fp_un

.export _gos_fp_int
.import _gos_fp_un
_gos_fp_int:
    sta ptr3
    stx ptr3+1
    lda #$07
    jmp _gos_fp_un

.export _gos_fp_sgn
.import _gos_fp_un
_gos_fp_sgn:
    sta ptr3
    stx ptr3+1
    lda #$08
    jmp _gos_fp_un

.export _gos_fp_sqr
.import _gos_fp_un
_gos_fp_sqr:
    sta ptr3
    stx ptr3+1
    lda #$09
    jmp _gos_fp_un

.export _gos_fp_exp
.import _gos_fp_un
_gos_fp_exp:
    sta ptr3
    stx ptr3+1
    lda #$0A
    jmp _gos_fp_un

.export _gos_fp_log
.import _gos_fp_un
_gos_fp_log:
    sta ptr3
    stx ptr3+1
    lda #$0B
    jmp _gos_fp_un

.export _gos_fp_sin
.import _gos_fp_un
_gos_fp_sin:
    sta ptr3
    stx ptr3+1
    lda #$0C
    jmp _gos_fp_un

.export _gos_fp_cos
.import _gos_fp_un
_gos_fp_cos:
    sta ptr3
    stx ptr3+1
    lda #$0D
    jmp _gos_fp_un

.export _gos_fp_tan
.import _gos_fp_un
_gos_fp_tan:
    sta ptr3
    stx ptr3+1
    lda #$0E
    jmp _gos_fp_un

.export _gos_fp_atn
.import _gos_fp_un
_gos_fp_atn:
    sta ptr3
    stx ptr3+1
    lda #$0F
    jmp _gos_fp_un

.export _gos_fp_rnd
.import _gos_fp_un
_gos_fp_rnd:
    sta ptr3
    stx ptr3+1
    lda #$10
    jmp _gos_fp_un

.export _gos_fp_mul10
.import _gos_fp_un
_gos_fp_mul10:
    sta ptr3
    stx ptr3+1
    lda #$14
    jmp _gos_fp_un

.export _gos_fp_div10
.import _gos_fp_un
_gos_fp_div10:
    sta ptr3
    stx ptr3+1
    lda #$15
    jmp _gos_fp_un

; --- pi ----------------------------------------------------------------------

.export _gos_fp_pi
.import _gos_fp_save1
_gos_fp_pi:
    sta ptr1
    stx ptr1+1
    lda #$18
    jsr _gos_kFpCall
    bcs fpPiFail
    lda #0
    sta _gos_err
    jsr _gos_fp_save1
    lda #0
    ldx #0
    rts
fpPiFail:
    sta _gos_err
    lda #1
    ldx #0
    rts

; --- compare -----------------------------------------------------------------

.export _gos_fp_cmp
.import _gos_fp_load1
.import _gos_fp_load2
_gos_fp_cmp:
    sta ptr2
    stx ptr2+1
    ldy #1
    lda (sp),y
    sta ptr3+1
    ldy #0
    lda (sp),y
    sta ptr3
    jsr _gos_fp_load2
    jsr _gos_fp_load1
    lda #$11
    jsr _gos_kFpCall
    bcs fpCmpFail
    pha
    lda #0
    sta _gos_err
    pla
    cmp #$80
    bcc fpCmpPos
    ldx #$FF
    jmp fpCmpClean
fpCmpPos:
    ldx #0
fpCmpClean:
    pha
    lda sp
    clc
    adc #2
    sta sp
    bcc fpCmpDone
    inc sp+1
fpCmpDone:
    pla
    rts
fpCmpFail:
    sta _gos_err
    lda sp
    clc
    adc #2
    sta sp
    bcc fpCmpFailDone
    inc sp+1
fpCmpFailDone:
    lda #$FE
    ldx #$FF
    rts

; --- unsigned -> gos_float ---------------------------------------------------

.export _gos_fp_from_int
.import _gos_fp_save1
_gos_fp_from_int:
    sta tmp1
    stx tmp2
    ldy #1
    lda (sp),y
    sta ptr1+1
    ldy #0
    lda (sp),y
    sta ptr1
    lda #$13
    ldx tmp2
    ldy tmp1
    jsr _gos_kFpCall
    bcs fpFromIntFail
    lda #0
    sta _gos_err
    jsr _gos_fp_save1
    lda sp
    clc
    adc #2
    sta sp
    bcc fpFromIntOk
    inc sp+1
fpFromIntOk:
    lda #0
    ldx #0
    rts
fpFromIntFail:
    sta _gos_err
    lda sp
    clc
    adc #2
    sta sp
    bcc fpFromIntFailDone
    inc sp+1
fpFromIntFailDone:
    lda #1
    ldx #0
    rts

; --- byte -> gos_float -------------------------------------------------------

.export _gos_fp_from_byte
.import _gos_fp_save1
_gos_fp_from_byte:
    sta tmp1
    ldy #1
    lda (sp),y
    sta ptr1+1
    ldy #0
    lda (sp),y
    sta ptr1
    lda #$19
    ldx #0
    ldy tmp1
    jsr _gos_kFpCall
    bcs fpFromByteFail
    lda #0
    sta _gos_err
    jsr _gos_fp_save1
    lda sp
    clc
    adc #2
    sta sp
    bcc fpFromByteOk
    inc sp+1
fpFromByteOk:
    lda #0
    ldx #0
    rts
fpFromByteFail:
    sta _gos_err
    lda sp
    clc
    adc #2
    sta sp
    bcc fpFromByteFailDone
    inc sp+1
fpFromByteFailDone:
    lda #1
    ldx #0
    rts

; --- gos_float -> signed int (truncates toward zero) -------------------------

.export _gos_fp_to_int
.import _gos_fp_load1
_gos_fp_to_int:
    sta ptr3
    stx ptr3+1
    ldy #1
    lda (sp),y
    sta ptr1+1
    ldy #0
    lda (sp),y
    sta ptr1
    ldy #4
    lda (ptr3),y
    and #$80
    sta tmp1
    jsr _gos_fp_load1
    lda tmp1
    beq fpToFx
    lda #$06
    jsr _gos_kFpCall
    bcs fpToFail
    lda #0
    sta _gos_err
fpToFx:
    lda #$12
    jsr _gos_kFpCall
    bcs fpToFail
    lda #0
    sta _gos_err
    lda F2FX
    sta tmp2
    lda F2FX+1
    sta tmp3
    lda tmp1
    beq fpToStore
    lda tmp2
    eor #$FF
    clc
    adc #1
    sta tmp2
    lda tmp3
    eor #$FF
    adc #0
    sta tmp3
fpToStore:
    ldy #0
    lda tmp2
    sta (ptr1),y
    iny
    lda tmp3
    sta (ptr1),y
    lda sp
    clc
    adc #2
    sta sp
    bcc fpToOk
    inc sp+1
fpToOk:
    lda #0
    ldx #0
    rts
fpToFail:
    sta _gos_err
    lda sp
    clc
    adc #2
    sta sp
    bcc fpToFailDone
    inc sp+1
fpToFailDone:
    lda #1
    ldx #0
    rts
