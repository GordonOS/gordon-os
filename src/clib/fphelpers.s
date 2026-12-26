; ==========================================
;  fphelpers.s -- native C float runtime helpers (GordonOS fork)
; ==========================================
;  A C float is the 4-byte external EhBASIC format used by fp.lib:
;  [exp, signed m1, m2, m3]. The compiler keeps a float value in the
;  6502 primary register EAX (A=byte0, X=byte1, sreg=byte2, sreg+1=byte3)
;  exactly like a long. Binary helpers take the left operand from the C
;  stack TOS (4 bytes) and the right operand in EAX, and return the result
;  in EAX after dropping TOS, mirroring the long helpers.
;
;  Helpers import _gos_kFpCall, so an fp_* archive member in the map causes
;  cc-build.py to add LIB_FP to the task's libMask.
; ==========================================

.export tosfadd, tosfsub, tosfmul, tosfdiv, tosfneg, tosfeq, tosfne, tosflt, tosfle, tosfgt, tosfge, gosf_u16, gosf_s16, gosf_to_s16, gosf_to_u16, tosf_u16_left, tosf_s16_left
.import _gos_kFpCall
.import incsp4
.import decsp2, decsp4
.importzp sp, sreg, tmp1, tmp2

FAC1    = $AC
FAC2    = $B3
FAC_SC  = $B8
FAC1_R  = $B9
FAC2_R  = $A3
KPTR    = $F5

FP_ADD    = $00
FP_SUB    = $01
FP_MUL    = $02
FP_DIV    = $03
FP_CMP    = $11
FP_F2FX   = $12
FP_AYFC   = $13
FP_FSTORE = $17

.segment "CODE"

; --- binary float arithmetic --------------------------------------------------
.proc tosfadd
    ldy #FP_ADD
         jmp tosfbin
.endproc
.proc tosfsub
    ldy #FP_SUB
         jmp tosfbin
.endproc
.proc tosfmul
    ldy #FP_MUL
         jmp tosfbin
.endproc
.proc tosfdiv
    ldy #FP_DIV
         jmp tosfbin
.endproc

; Y = opcode; right in EAX, left on (sp)
tosfbin:
    sty     tmp1
    sta     FAC1            ; right exponent
    txa
    and     #$80
    sta     FAC1+4          ; right sign byte (clean $00/$80)
    txa
    ora     #$80
    sta     FAC1+1          ; right mantissa1 with normal bit
    lda     sreg
    sta     FAC1+2
    lda     sreg+1
    sta     FAC1+3
    lda     #0
    sta     FAC1_R

    ldy     #0
    lda     (sp),y          ; left exponent
    sta     FAC2
    iny
    lda     (sp),y          ; left external m1 (sign in bit 7)
    tax
    and     #$80
    sta     FAC2+4
    txa
    ora     #$80
    sta     FAC2+1
    iny
    lda     (sp),y
    sta     FAC2+2
    iny
    lda     (sp),y
    sta     FAC2+3
    lda     #0
    sta     FAC2_R

    lda     FAC2+4
    eor     FAC1+4
    sta     FAC_SC

    lda     tmp1
    jsr     _gos_kFpCall

    ; Round and pack fac1 to the TOS buffer with FP_FSTORE, then load EAX
    lda     sp
    sta     KPTR
    lda     sp+1
    sta     KPTR+1
    lda     #FP_FSTORE
    jsr     _gos_kFpCall

    ldy     #3
    lda     (sp),y
    sta     sreg+1
    dey
    lda     (sp),y
    sta     sreg
    dey
    lda     (sp),y
    tax
    dey
    lda     (sp),y
    jmp     incsp4

; --- unary minus: toggle sign bit in byte 1 of a nonzero float -----------------
.proc tosfneg
    cmp     #$00            ; exponent zero means zero
    beq     @zero
    pha                     ; preserve the exponent in A
    txa
    eor     #$80
    tax
    pla
@zero:
    rts
.endproc

; --- comparisons: left on TOS, right in EAX; result A=0/1, X=0 ---------------
.proc tosfeq
    ldy #0
        jmp tosfcmp
.endproc
.proc tosfne
    ldy #1
        jmp tosfcmp
.endproc
.proc tosflt
    ldy #2
        jmp tosfcmp
.endproc
.proc tosfle
    ldy #3
        jmp tosfcmp
.endproc
.proc tosfgt
    ldy #4
        jmp tosfcmp
.endproc
.proc tosfge
    ldy #5
        jmp tosfcmp
.endproc

tosfcmp:
    sty     tmp1            ; comparison op id
    ; Load right (EAX) into FAC2 first, while A still holds its exponent.
    sta     FAC2
    txa
    and     #$80
    sta     FAC2+4
    txa
    ora     #$80
    sta     FAC2+1
    lda     sreg
    sta     FAC2+2
    lda     sreg+1
    sta     FAC2+3
    lda     #0
    sta     FAC2_R

    ; FAC1 = left (TOS)
    ldy     #0
    lda     (sp),y
    sta     FAC1
    iny
    lda     (sp),y
    tax
    and     #$80
    sta     FAC1+4
    txa
    ora     #$80
    sta     FAC1+1
    iny
    lda     (sp),y
    sta     FAC1+2
    iny
    lda     (sp),y
    sta     FAC1+3
    lda     #0
    sta     FAC1_R

    lda     FAC2+4
    eor     FAC1+4
    sta     FAC_SC

    lda     #FP_CMP
    jsr     _gos_kFpCall
    sta     tmp2            ; 00 equal, 01 fac1>fac2, FF fac1<fac2

    ldy     tmp1
    cpy     #0
    beq     @eq
    cpy     #1
    beq     @ne
    cpy     #2
    beq     @lt
    cpy     #3
    beq     @le
    cpy     #4
    beq     @gt
    ; ge: result != FF
    lda     tmp2
    cmp     #$FF
    bne     @true
    beq     @false

@eq:
    lda     tmp2
    cmp     #$00
    beq     @true
    bne     @false
@ne:
    lda     tmp2
    cmp     #$00
    bne     @true
    beq     @false
@lt:
    lda     tmp2
    cmp     #$FF
    beq     @true
    bne     @false
@le:
    lda     tmp2
    cmp     #$01
    bne     @true
    beq     @false
@gt:
    lda     tmp2
    cmp     #$01
    beq     @true
    bne     @false
@true:
    lda     #$01
    ldx     #$00
    jmp     incsp4
@false:
    lda     #$00
    ldx     #$00
    jmp     incsp4

; --- conversions --------------------------------------------------------------
; Pack fac1 into EAX (uses 4 bytes of C stack temporarily)
gosf_pack:
    jsr     decsp4
    lda     sp
    sta     KPTR
    lda     sp+1
    sta     KPTR+1
    lda     #FP_FSTORE
    jsr     _gos_kFpCall
    ldy     #3
    lda     (sp),y
    sta     sreg+1
    dey
    lda     (sp),y
    sta     sreg
    dey
    lda     (sp),y
    tax
    dey
    lda     (sp),y
    jmp     incsp4

; EAX int unsigned 16 -> EAX float
.proc gosf_u16
    tay                     ; Y = low byte
    lda     #FP_AYFC
    jsr     _gos_kFpCall
    jmp     gosf_pack
.endproc

; EAX int signed 16 -> EAX float
.proc gosf_s16
    sta     tmp2            ; save low byte
    lda     #0
    sta     tmp1
    txa
    bpl     gosf_s16_pos
    lda     #$80
    sta     tmp1
    ; negate AX magnitude
    lda     tmp2
    eor     #$FF
    clc
    adc     #1
    sta     tmp2
    txa
    eor     #$FF
    adc     #0
    tax
gosf_s16_pos:
    ldy     tmp2            ; Y = low byte
    lda     #FP_AYFC
    jsr     _gos_kFpCall
    jsr     gosf_pack
    ldy     tmp1
    beq     @done
    pha
    txa
    eor     #$80
    tax
    pla
@done:
    rts
.endproc

; EAX float -> AX signed int (truncate toward zero)
.proc gosf_to_s16
    sta     FAC1
    txa
    and     #$80
    sta     tmp1
    sta     FAC1+4
    txa
    ora     #$80
    sta     FAC1+1
    lda     sreg
    sta     FAC1+2
    lda     sreg+1
    sta     FAC1+3
    lda     #0
    sta     FAC1_R
    sta     FAC1+4
    lda     #FP_F2FX
    jsr     _gos_kFpCall
    sta     tmp2            ; high byte
    tya                     ; low byte
    ldx     tmp2            ; X = high
    ldy     tmp1
    beq     @done
    ; negate AX
    clc
    eor     #$FF
    adc     #1
    pha
    txa
    eor     #$FF
    adc     #0
    tax
    pla
@done:
    rts
.endproc

gosf_to_u16 = gosf_to_s16

; Convert TOS int (2 bytes) to TOS float (4 bytes), preserving EAX.
; Signed version; unsigned version aliases after loading same setup.
.proc tosf_u16_left
    pha
    txa
    pha
    lda     sreg
    pha
    lda     sreg+1
    pha
    ldy     #1
    lda     (sp),y
    tax                     ; X = high
    dey
    lda     (sp),y
    tay                     ; Y = low
    lda     #FP_AYFC
    jsr     _gos_kFpCall
    jmp     tosf_left_finish
.endproc

.proc tosf_s16_left
    pha
    txa
    pha
    lda     sreg
    pha
    lda     sreg+1
    pha
    lda     #0
    sta     tmp1
    ldy     #1
    lda     (sp),y
    bpl     @pos
    lda     #$80
    sta     tmp1
    ldy     #0
    lda     (sp),y
    eor     #$FF
    clc
    adc     #1
    sta     tmp2            ; magnitude low
    ldy     #1
    lda     (sp),y
    eor     #$FF
    adc     #0
    sta     tmp2+1          ; magnitude high
    ldx     tmp2+1
    ldy     tmp2
    lda     #FP_AYFC
    jsr     _gos_kFpCall
    jmp     tosf_left_finish
@pos:
    tax                     ; X = high
    dey
    lda     (sp),y
    tay                     ; Y = low
    lda     #FP_AYFC
    jsr     _gos_kFpCall
    jmp     tosf_left_finish
.endproc

tosf_left_finish:
    ; grow TOS from 2 bytes to 4 bytes: new sp = sp - 2
    jsr     decsp2
    lda     sp
    sta     KPTR
    lda     sp+1
    sta     KPTR+1
    lda     #FP_FSTORE
    jsr     _gos_kFpCall
    ; If signed and original negative, toggle sign bit in new byte1
    lda     tmp1
    beq     @no_sign
    ldy     #1
    lda     (sp),y
    eor     #$80
    sta     (sp),y
@no_sign:
    ; restore original EAX
    pla
    sta     sreg+1
    pla
    sta     sreg
    pla
    tax
    pla
    rts
