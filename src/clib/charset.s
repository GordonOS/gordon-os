; ==========================================
;  charset.s -- ASCII <-> screen code
; ==========================================
;  Internal texts are ASCII; the C64 screen and the kernel's filenames use
;  screen codes. The 96-byte table covers ASCII $20-$7F; the first table
;  entry that matches wins in the reverse direction (so the duplicate $3F
;  maps back to '?'). Both routines preserve Y and clobber A and X.
;
;  cc-build.py splits this file at every .export: the table and the two
;  converters are separate archive members, so a task that needs only one
;  direction does not carry the other converter.

.segment "RODATA"
.export _gos_charset_tab
_gos_charset_tab:
    .byte $20, $21, $22, $23, $24, $25, $26, $27   ;   ! " # $ % & '
    .byte $28, $29, $2A, $2B, $2C, $2D, $2E, $2F   ; ( ) * + , - . /
    .byte $30, $31, $32, $33, $34, $35, $36, $37   ; 0 1 2 3 4 5 6 7
    .byte $38, $39, $3A, $3B, $3C, $3D, $3E, $3F   ; 8 9 : ; < = > ?
    .byte $DE, $41, $42, $43, $44, $45, $46, $47   ; @ A B C D E F G
    .byte $48, $49, $4A, $4B, $4C, $4D, $4E, $4F   ; H I J K L M N O
    .byte $50, $51, $52, $53, $54, $55, $56, $57   ; P Q R S T U V W
    .byte $58, $59, $5A, $1B, $A0, $1D, $1E, $60   ; X Y Z [ \ ] ^ _
    .byte $3F, $01, $02, $03, $04, $05, $06, $07   ; ` a b c d e f g
    .byte $08, $09, $0A, $0B, $0C, $0D, $0E, $0F   ; h i j k l m n o
    .byte $10, $11, $12, $13, $14, $15, $16, $17   ; p q r s t u v w
    .byte $18, $19, $1A, $74, $5D, $6A, $3F, $3F   ; x y z { | } ~ DEL

; unsigned char __fastcall__ gos_to_screen (unsigned char c)
.export _gos_to_screen
.import _gos_charset_tab
.segment "CODE"
_gos_to_screen:
    cmp #$20
    bcc gtsBad
    cmp #$80
    bcs gtsBad
    sec
    sbc #$20
    tax
    lda _gos_charset_tab,x
    rts
gtsBad:
    lda #$3F
    rts

; unsigned char __fastcall__ gos_to_ascii (unsigned char sc)
.export _gos_to_ascii
.import _gos_charset_tab
.segment "CODE"
_gos_to_ascii:
    ldx #0
gtaLoop:
    cmp _gos_charset_tab,x
    beq gtaFound
    inx
    cpx #96
    bne gtaLoop
    lda #0
    rts
gtaFound:
    txa
    clc
    adc #$20
    rts
