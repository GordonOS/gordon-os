; ==========================================
;  fsres.s -- the shared result tail of the filesystem shims
; ==========================================
;  A filesystem shim returns 0 on success and 1 on failure, stores 0 or the
;  kernel's error code in gos_err and returns X = 0. _gos_fs_done reads the
;  kernel's carry; _gos_fs_ok and _gos_fs_fail are for shims that do work
;  between the kernel call and the return.

.import _gos_err

kArg = $4000

.export _gos_fs_done, _gos_fs_ok, _gos_fs_fail
.segment "CODE"
_gos_fs_done:
    bcs _gos_fs_fail
_gos_fs_ok:
    lda #0
    sta _gos_err
    ldx #0
    rts
_gos_fs_fail:
    lda kArg+6
    sta _gos_err
    lda #1
    ldx #0
    rts
