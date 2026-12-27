; ==========================================
;  read.s -- the stdio input hook
; ==========================================
;  int __fastcall__ read (int fd, void *buf, unsigned count)
;  count is in A/X; fd and buf are on the software stack (buf on top).
;  cc65's stdio asks for a byte at a time, so this gathers a line into a
;  buffer across calls, echoes it as it is typed, and handles DEL and RETURN.
;  The line comes back as ASCII; output is screen code.

.import _gos_kSyscall, _gos_kSwitchView, _gos_kEnableCursor
.import _gos_kWaitKey, _gos_kNewline, _gos_kGetCursor, _gos_kSetCursor
.import _gos_kPrintChar
.import _gos_to_ascii
.import ldaxysp, incsp2
.importzp tmp1, tmp2, tmp3, tmp4, ptr1, c_sp
.import _gos_file_read_vec
.import ___directerrno

.export _read

kLineMax = 64

.segment "BSS"
rdLine:       .res kLineMax
rdLineLen:    .res 1
rdLinePos:    .res 1
rdInputReady: .res 1
rdN:          .res 1

.segment "CODE"

; gather one line into rdLine, with echo; returns its length (with '\n')
rdReadLine:
    lda #0
    sta rdN
rdWait:
    jsr _gos_kWaitKey
    cmp #$81                    ; RETURN
    beq rdReturn
    cmp #$80                    ; DEL
    beq rdDel
    pha                         ; save the screen code for echo
    jsr _gos_to_ascii
    cmp #0
    beq rdDropKey
    pha                         ; save the ASCII byte
    ldx rdN
    cpx #kLineMax
    beq rdDropBoth
    pla                         ; A = ASCII
    ldx rdN
    sta rdLine,x
    inc rdN
    pla                         ; A = screen code
    jsr _gos_kPrintChar
    jmp rdWait
rdDropBoth:
    pla                         ; discard ASCII
rdDropKey:
    pla                         ; discard the screen code
    jmp rdWait

rdDel:
    lda rdN
    beq rdWait                  ; nothing to rub out
    dec rdN
    jsr _gos_kGetCursor         ; X = col, Y = row
    tya
    pha                         ; save row
    txa                         ; A = col
    beq rdDelNoScreen
    sec
    sbc #1                      ; A = col - 1
    pha                         ; save col - 1
    tax                         ; X = col - 1 (Y still row)
    jsr _gos_kSetCursor
    lda #$20
    jsr _gos_kPrintChar
    pla
    tax                         ; X = col - 1
    pla
    tay                         ; Y = row
    jsr _gos_kSetCursor
    jmp rdWait
rdDelNoScreen:
    pla                         ; discard row
    jmp rdWait

rdReturn:
    lda rdN
    cmp #kLineMax
    bcs rdReturnFull
    ldx rdN
    lda #$0A
    sta rdLine,x
    inc rdN
rdReturnFull:
    jsr _gos_kNewline
    lda rdN
    rts

; int __fastcall__ read (int fd, void *buf, unsigned count)
; fd >= 3 is a file fd: tail-jump to the handler vector _open installed.
_read:
    pha                         ; preserve count lo while checking fd
    ldy #$02
    lda (c_sp),y                ; fd low byte
    cmp #$03
    bcs rdFileEntry
    iny
    lda (c_sp),y                ; fd high byte must be zero for console fds
    bne rdFileEntry
    pla
    sta tmp1                    ; count lo
    stx tmp2                    ; count hi
    ldy #$01
    jsr ldaxysp                 ; buf
    sta ptr1
    stx ptr1+1
    jsr incsp2                  ; drop buf
    jsr incsp2                  ; drop fd
    lda #0
    sta tmp3                    ; n lo
    sta tmp4                    ; n hi
    lda rdInputReady
    bne rdReady
    lda #7                      ; SYS_GETTID
    jsr _gos_kSyscall
    tax
    jsr _gos_kSwitchView
    jsr _gos_kEnableCursor
    lda #1
    sta rdInputReady
rdReady:
rdLoop:
    lda tmp3                    ; n >= count?
    cmp tmp1
    lda tmp4
    sbc tmp2
    bcs rdDone
    lda rdLinePos               ; have a buffered byte?
    cmp rdLineLen
    bcc rdHaveByte
    jsr rdReadLine
    sta rdLineLen
    lda #0
    sta rdLinePos
    lda rdLineLen
    beq rdDone
rdHaveByte:
    ldx rdLinePos
    lda rdLine,x
    ldy #0
    sta (ptr1),y
    inc rdLinePos
    inc ptr1
    bne rdIncOk
    inc ptr1+1
rdIncOk:
    inc tmp3
    bne rdLoop
    inc tmp4
    jmp rdLoop
rdDone:
    lda tmp3
    ldx tmp4
    rts

rdFileEntry:
    pla                         ; restore count lo; X count hi is untouched
    pha                         ; keep count lo across the vector check
    lda _gos_file_read_vec
    ora _gos_file_read_vec+1
    beq rdBadEntry
    pla
    jmp (_gos_file_read_vec)
rdBadEntry:
    pla                         ; discard saved count lo
    jsr incsp2                  ; drop buf
    jsr incsp2                  ; drop fd
    lda #$10                    ; EBADF
    jmp ___directerrno
