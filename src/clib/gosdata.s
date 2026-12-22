; ==========================================
;  gosdata.s -- the task's instance buffer pointer
; ==========================================
;  unsigned char *gos_data (void)
;  Returns the scheduler-managed dataPtr ($F1-$F2). Kept in its own archive
;  member so tasks that never call it do not carry the code.

.export _gos_data

.segment "CODE"

_gos_data:
    lda $F1
    ldx $F2
    rts
