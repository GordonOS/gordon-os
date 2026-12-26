; ==========================================
;*  mathhelpers.s -- native float math wrappers over fp.lib (GordonOS)
;* ==========================================
;*  A C float is the 4-byte external EhBASIC format used by fp.lib:
;*  [exp, signed m1, m2, m3]. Values travel in the 6502 primary EAX
;*  like long: A=byte0, X=byte1, sreg=byte2, sreg+1=byte3.
;*  Single-argument C functions receive their argument in EAX and return
;*  the result in EAX. Binary functions take the left operand on the C
;*  stack and the right operand in EAX, and remove the stack operand.
;*  The imports of _gos_kFpCall make cc-build.py add LIB_FP to libMask.
.import _gos_kFpCall
.import incsp4
.import decsp4
.importzp sp, sreg, tmp1

FAC1    = $AC
FAC2    = $B3
FAC_SC  = $B8
FAC1_R  = $B9
FAC2_R  = $A3
KPTR    = $F5

FP_POW    = $04
FP_ABS    = $06
FP_INT    = $07
FP_SQR    = $09
FP_EXP    = $0A
FP_LOG    = $0B
FP_SIN    = $0C
FP_COS    = $0D
FP_TAN    = $0E
FP_ATN    = $0F
FP_FSTORE = $17

.segment "CODE"

; One chunk carries all math entry points: a program using any math
; function pays for the shared conversion helpers once.
.export _sqrt, _exp, _log, _sin, _cos, _tan, _atan, _fabs, _floor, _pow
; Each entry stub is its own .proc so the gos linker can drop uncalled math
; entry points; the shared mathun/mathpack core stays with the parent scope.
.proc _sqrt
        ldy #FP_SQR
        jmp mathun
.endproc
.proc _exp
        ldy #FP_EXP
        jmp mathun
.endproc
.proc _log
        ldy #FP_LOG
        jmp mathun
.endproc
.proc _sin
        ldy #FP_SIN
        jmp mathun
.endproc
.proc _cos
        ldy #FP_COS
        jmp mathun
.endproc
.proc _tan
        ldy #FP_TAN
        jmp mathun
.endproc
.proc _atan
        ldy #FP_ATN
        jmp mathun
.endproc
.proc _fabs
        ldy #FP_ABS
        jmp mathun
.endproc
.proc _floor
        ldy #FP_INT
        jmp mathun
.endproc

; Y = opcode; EAX float -> EAX float
mathun:
    sty     tmp1
    sta     FAC1
    txa
    and     #$80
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
    lda     tmp1
    jsr     _gos_kFpCall
    jmp     mathpack

; pack fac1 into EAX using fp.lib FSTORE through the C stack
mathpack:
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

; pow(x, y): left x on TOS, right y in EAX; FP_POW computes fac2^fac1.
.proc _pow
    ldy     #FP_POW
    sty     tmp1
    ; right -> FAC1
    sta     FAC1
    txa
    and     #$80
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
    ; left (TOS) -> FAC2
    ldy     #0
    lda     (sp),y
    sta     FAC2
    iny
    lda     (sp),y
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
    ; pack result to TOS buffer, load EAX, drop the stack argument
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
.endproc
