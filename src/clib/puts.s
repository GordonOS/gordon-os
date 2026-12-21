; ==========================================
;  puts.s -- the stdio puts hook
; ==========================================
;  int __fastcall__ puts (const char *s)
;  ASCII in, screen codes at this edge; '\n' through kNewline, the same
;  path _write takes. Every character is printed with the kernel calls, so
;  there is no separate strlen pass.

.import _gos_kPrintChar, _gos_kNewline, _gos_to_screen
.importzp ptr1

.export _puts

.segment "CODE"

_puts:
    sta ptr1
    stx ptr1+1
putsLoop:
    ldy #0
    lda (ptr1),y
    beq putsNewline
    cmp #$0A
    beq putsNL
    jsr _gos_to_screen
    jsr _gos_kPrintChar
    jmp putsNext
putsNL:
    jsr _gos_kNewline
putsNext:
    inc ptr1
    bne putsLoop
    inc ptr1+1
    jmp putsLoop
putsNewline:
    jsr _gos_kNewline
    lda #0
    ldx #0
    rts
