; ==========================================
;  waitkey.s -- wait for any key without requiring keyboard focus
; ==========================================
;  unsigned char __fastcall__ gos_wait_any_key (void)
;  Pops the IRQ keyboard ring directly under SEI (release events discarded),
;  yielding when it is empty. Command tasks read the ring this way because
;  kScanKeyboard returns $FF unless the caller owns kbFocus. Returns A =
;  screen code, X = 0.

.import _gos_kSyscall
.export _gos_wait_any_key
.export _gos_poll_break

KEYB_COUNT  = $E216
KEYB_HEAD   = $E217
KEYB_TAIL   = $E218
KEYB_BUFFER = $E219

.segment "CODE"

_gos_wait_any_key:
    sei
    lda KEYB_COUNT
    beq wkNone
    dec KEYB_COUNT
    ldy KEYB_TAIL
    lda KEYB_BUFFER,y
    iny
    cpy #16
    bcc wkWrap
    ldy #0
wkWrap:
    sty KEYB_TAIL
    cli
    cmp #$ff
    beq _gos_wait_any_key
    ldx #0
    rts
wkNone:
    cli
    lda #3                      ; SYS_YIELD
    jsr _gos_kSyscall
    jmp _gos_wait_any_key

; ==========================================
;  unsigned char __fastcall__ gos_poll_break (void)
;  Non-blocking RUN/STOP check: scans the ring without consuming other keys;
;  on a pending $83 it drains the ring and returns 1, else 0.
; ==========================================
_gos_poll_break:
    sei
    ldx KEYB_COUNT
    beq pbNo
    ldy KEYB_TAIL
pbLoop:
    lda KEYB_BUFFER,y
    cmp #$83
    beq pbYes
    iny
    cpy #16
    bcc pbNext
    ldy #0
pbNext:
    dex
    bne pbLoop
pbNo:
    cli
    lda #0
    ldx #0
    rts
pbYes:
    lda #0
    sta KEYB_COUNT
    lda KEYB_HEAD
    sta KEYB_TAIL
    cli
    lda #1
    ldx #0
    rts
