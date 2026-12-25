; gosshim.s -- GordonChess local C-runtime helpers
;
; The generic C runtime reaches _gos_sys through the shared stdio.lib entry,
; and kSpriteSheet converts its filename through the shared charset helper in
; the same library.  GordonChess does not call printf/puts/malloc, so it
; carries these local wrappers instead and stays off stdio.lib (six pool
; pages).  kSyscall and the sprite entries are resident kernel call rows.

.import _gos_kSyscall
.import _gos_kSpriteSheet
.import _grSearchBody
.import _grAltStackTop
.import _grSavedStack
.importzp c_sp
.import popa
.export _gos_sys
.export _grSpriteSheet
.export _grRunSearchOnAltStack

kPtr = $F5

.segment "CODE"
_gos_sys:
    jsr _gos_kSyscall
    ldx #0
    rts

; unsigned char __fastcall__ grSpriteSheet(unsigned char sprite,
;                                           const unsigned char *screenName)
; Entry: A/X = screen-code filename, sprite on the stack.  Same contract as
; the generic shim, with no ASCII -> screen-code conversion.
_grSpriteSheet:
    sta kPtr
    stx kPtr+1
    jsr popa
    jsr _gos_kSpriteSheet
    lda #0
    rol a
    ldx #0
    rts

; Run grSearchBody on the alternate stack pointed to by grAltStackTop,
; restoring the caller's C stack pointer before returning.
_grRunSearchOnAltStack:
    lda c_sp
    sta _grSavedStack
    lda c_sp+1
    sta _grSavedStack+1
    lda _grAltStackTop
    sta c_sp
    lda _grAltStackTop+1
    sta c_sp+1
    jsr _grSearchBody
    lda _grSavedStack
    sta c_sp
    lda _grSavedStack+1
    sta c_sp+1
    rts
