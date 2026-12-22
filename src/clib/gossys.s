; ==========================================
;  gossys.s -- the syscall dispatcher wrapper
; ==========================================
;  unsigned char __fastcall__ gos_sys (unsigned char n)
;  A = syscall number; returns the dispatcher's A with X cleared. Kept as a
;  shared stdio.lib entry so every C task reaches the syscall dispatcher
;  through the library.

.import _gos_kSyscall
.export _gos_sys

.segment "CODE"

_gos_sys:
    jsr _gos_kSyscall                ; the dispatcher: A = the number; X preserved
    ldx #0
    rts
