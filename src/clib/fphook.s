; ==========================================
;  fphook.s -- the floating-point wrappers' register hooks
; ==========================================
;  kFpCall takes A = opcode, and two opcodes need a register argument
;  (FP_AYFC: X = high, Y = low; FP_BYTEF: Y = byte). These two helpers put
;  the C argument there, call the library and return its carry as 0/1,
;  recording the error code in gos_err on failure.

.import _gos_kFpCall, _gos_err

.export _gos_fp_ayfc
.export _gos_fp_bytef

.segment "CODE"

; unsigned char gos_fp_ayfc (unsigned v)
_gos_fp_ayfc:
    tay                         ; Y = low byte, X already holds the high byte
    lda #$13                    ; FP_AYFC
    jsr _gos_kFpCall
    bcs gfaFail
    lda #0
    sta _gos_err
    lda #0
    rts
gfaFail:
    sta _gos_err
    lda #1
    rts

; unsigned char gos_fp_bytef (unsigned char v)
_gos_fp_bytef:
    tay                         ; Y = the byte
    lda #$19                    ; FP_BYTEF
    jsr _gos_kFpCall
    bcs gfbFail
    lda #0
    sta _gos_err
    lda #0
    rts
gfbFail:
    sta _gos_err
    lda #1
    rts
