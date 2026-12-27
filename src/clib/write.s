; ==========================================
;  write.s -- the stdio output hook
; ==========================================
;  int __fastcall__ write (int fd, const void *buf, unsigned count)
;  ASCII in, screen codes at this edge; '\n' through kNewline. Restores
;  sp across the four bytes of stacked arguments (buf, fd).

.import _gos_kPrintChar, _gos_kNewline, _gos_to_screen
.import popa
.import ldaxysp, incsp2
.importzp ptr1, tmp1, tmp2, tmp3, tmp4, c_sp
.import _gos_file_write_vec
.import ___directerrno

.export _write

.segment "CODE"

_write:
    pha                         ; preserve count lo while checking fd
    ldy #$02
    lda (c_sp),y                ; fd low byte
    cmp #$03
    bcs wrFileEntry
    iny
    lda (c_sp),y                ; fd high byte must be zero for console fds
    bne wrFileEntry
    pla
    sta tmp1                    ; count lo
    stx tmp2                    ; count hi
    sta tmp3                    ; keep the original count for the result
    stx tmp4
    ldy #$01
    jsr ldaxysp                 ; buf (the last stacked argument)
    sta ptr1
    stx ptr1+1
    jsr incsp2
    jsr incsp2                  ; fd
wLoop:
    lda tmp1
    ora tmp2
    beq wDone
    lda tmp1
    bne wDecLo
    dec tmp2
wDecLo:
    dec tmp1
    ldy #0
    lda (ptr1),y
    inc ptr1
    bne wIncOk
    inc ptr1+1
wIncOk:
    cmp #$0A
    bne wChar
    jsr _gos_kNewline
    jmp wLoop
wChar:
    jsr _gos_to_screen
    jsr _gos_kPrintChar
    jmp wLoop
wDone:
    lda tmp3
    ldx tmp4
    rts

wrFileEntry:
    pla                         ; restore count lo; X count hi is untouched
    pha                         ; keep count lo across the vector check
    lda _gos_file_write_vec
    ora _gos_file_write_vec+1
    beq wrBadEntry
    pla
    jmp (_gos_file_write_vec)
wrBadEntry:
    pla                         ; discard saved count lo
    jsr incsp2                  ; drop buf
    jsr incsp2                  ; drop fd
    lda #$10                    ; EBADF
    jmp ___directerrno
