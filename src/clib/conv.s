; ==========================================
;  conv.s -- string and name helpers for the C shims
; ==========================================
;  A kernel filename is a null-terminated screen-code buffer (1-11 chars).
;  _gos_scr1 / _gos_scr2 convert an ASCII C string into one of two fixed
;  screen-code buffers and return its pointer in A/X. _gos_asc_inplace
;  converts a screen-code buffer to ASCII in place. _gos_dynbuf builds the
;  kDynLoad "name\0args\0" screen-code buffer from an ASCII command line.
;
;  cc-build.py splits this file at every .export into one archive member, so a
;  task pulls only the helper (and the buffers) it uses. _gos_err lives in its
;  own tiny member because many shims and fp.s touch that one byte.
;
;  _gos_to_screen / _gos_to_ascii preserve Y, so the loops use Y as index.

.import _gos_to_screen, _gos_to_ascii
.importzp ptr1, ptr2

; A/X = ASCII string -> A/X = screen-code buffer 1
.export _gos_scr1
.import _gos_scr_common
.segment "BSS"
_gos_name1:     .res 16
.segment "CODE"
_gos_scr1:
    sta ptr1
    stx ptr1+1
    lda #<_gos_name1
    sta ptr2
    lda #>_gos_name1
    sta ptr2+1
    jmp _gos_scr_common

; A/X = ASCII string -> A/X = screen-code buffer 2
.export _gos_scr2
.import _gos_scr_common
.segment "BSS"
_gos_name2:     .res 16
.segment "CODE"
_gos_scr2:
    sta ptr1
    stx ptr1+1
    lda #<_gos_name2
    sta ptr2
    lda #>_gos_name2
    sta ptr2+1
    jmp _gos_scr_common

; A/X = ASCII path (up to 31 chars) -> A/X = 32-byte screen-code buffer
.export _gos_scrpath
.segment "BSS"
_gos_pathbuf:   .res 32
.segment "CODE"
_gos_scrpath:
    sta ptr1
    stx ptr1+1
    lda #<_gos_pathbuf
    sta ptr2
    lda #>_gos_pathbuf
    sta ptr2+1
    ldy #0
gspLoop:
    lda (ptr1),y
    beq gspDone
    cpy #31
    bcs gspTooLong
    jsr _gos_to_screen
    sta (ptr2),y
    iny
    bne gspLoop
gspDone:
    lda #0
    sta (ptr2),y
    lda ptr2
    ldx ptr2+1
    clc
    rts
gspTooLong:
    lda #0
    sta (ptr2),y
    sec
    rts

; A/X = ASCII path (up to 31 chars) -> A/X = second 32-byte screen-code buffer
.export _gos_scrpath2
.segment "BSS"
_gos_pathbuf2:  .res 32
.segment "CODE"
_gos_scrpath2:
    sta ptr1
    stx ptr1+1
    lda #<_gos_pathbuf2
    sta ptr2
    lda #>_gos_pathbuf2
    sta ptr2+1
    ldy #0
gsp2Loop:
    lda (ptr1),y
    beq gsp2Done
    cpy #31
    bcs gsp2TooLong
    jsr _gos_to_screen
    sta (ptr2),y
    iny
    bne gsp2Loop
gsp2Done:
    lda #0
    sta (ptr2),y
    lda ptr2
    ldx ptr2+1
    clc
    rts
gsp2TooLong:
    lda #0
    sta (ptr2),y
    sec
    rts

; A/X = screen-code buffer -> ASCII, in place
.export _gos_asc_inplace
.segment "CODE"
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
.export _gos_dynbuf
.segment "BSS"
gosDynBuf:      .res 80
gosDynIdx:      .res 1
.segment "CODE"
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

; Detail code of the last failing filesystem / library call.
.export _gos_err
.segment "BSS"
_gos_err:       .res 1
