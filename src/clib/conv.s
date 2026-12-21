; ==========================================
;  conv.s -- string and name helpers for the C shims
; ==========================================
;  A kernel filename is a null-terminated screen-code buffer (1-11 chars).
;  _gos_scr1 / _gos_scr2 convert an ASCII C string into one of two fixed
;  screen-code buffers and return its pointer in A/X. _gos_asc_inplace
;  converts a screen-code buffer to ASCII in place. _gos_dynbuf builds the
;  kDynLoad "name\0args\0" screen-code buffer from an ASCII command line.
;
;  _gos_to_screen / _gos_to_ascii preserve Y, so the loops use Y as index.

.import _gos_to_screen, _gos_to_ascii
.importzp ptr1, ptr2

.export _gos_scr1, _gos_scr2, _gos_asc_inplace, _gos_dynbuf
.export _gos_err

.segment "BSS"
_gos_name1:     .res 16
_gos_name2:     .res 16
gosDynBuf:      .res 80
gosDynIdx:      .res 1
_gos_err:       .res 1

.segment "CODE"

; A/X = ASCII string -> A/X = screen-code buffer 1
_gos_scr1:
    sta ptr1
    stx ptr1+1
    lda #<_gos_name1
    sta ptr2
    lda #>_gos_name1
    sta ptr2+1
    jmp gsCommon

; A/X = ASCII string -> A/X = screen-code buffer 2
_gos_scr2:
    sta ptr1
    stx ptr1+1
    lda #<_gos_name2
    sta ptr2
    lda #>_gos_name2
    sta ptr2+1
gsCommon:
    ldy #0
gsLoop:
    lda (ptr1),y
    beq gsDone
    cpy #15
    bcs gsDone
    jsr _gos_to_screen
    sta (ptr2),y
    iny
    bne gsLoop
gsDone:
    lda #0
    sta (ptr2),y
    lda ptr2
    ldx ptr2+1
    rts

; A/X = screen-code buffer -> ASCII, in place
_gos_asc_inplace:
    sta ptr1
    stx ptr1+1
    ldy #0
gaLoop:
    lda (ptr1),y
    beq gaDone
    jsr _gos_to_ascii
    bne gaStore
    lda #$3F
gaStore:
    sta (ptr1),y
    iny
    bne gaLoop
gaDone:
    rts

; A/X = ASCII command line -> A/X = screen-coded "name\0args\0"
_gos_dynbuf:
    sta ptr1
    stx ptr1+1
    lda #0
    sta gosDynIdx
    ldy #0
gdName:
    lda (ptr1),y
    beq gdNameEnd
    cmp #$20
    beq gdNameEnd
    ldx gosDynIdx
    cpx #15
    bcs gdNameEnd
    jsr _gos_to_screen
    ldx gosDynIdx
    sta gosDynBuf,x
    inc gosDynIdx
    iny
    bne gdName
gdNameEnd:
    ldx gosDynIdx
    lda #0
    sta gosDynBuf,x
    inc gosDynIdx
gdSkip:
    lda (ptr1),y
    beq gdArgsEnd
    cmp #$20
    bne gdArgs
    iny
    bne gdSkip
gdArgs:
    lda gosDynIdx
    cmp #79
    bcs gdArgsEnd
    lda (ptr1),y
    beq gdArgsEnd
    jsr _gos_to_screen
    ldx gosDynIdx
    sta gosDynBuf,x
    inc gosDynIdx
    iny
    bne gdArgs
gdArgsEnd:
    ldx gosDynIdx
    lda #0
    sta gosDynBuf,x
    lda #<gosDynBuf
    ldx #>gosDynBuf
    rts

