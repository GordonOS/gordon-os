; ==========================================
;  conv_common.s -- screen-code name converter
; ==========================================
;  ptr1 = ASCII source, ptr2 = screen-code destination, Y = 0.
;  Shared by the task-local _gos_scr1/_gos_scr2 buffers through the stdio.lib
;  entry kCrtScrCommon. Both pointers and the conversion helper live in the
;  task's fixed CRT_ZP block, so the shared routine stays reentrant.

.import _gos_to_screen
.importzp ptr1, ptr2

.export _gos_scr_common

.segment "CODE"

_gos_scr_common:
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
