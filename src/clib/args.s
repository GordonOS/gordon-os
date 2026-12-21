; ==========================================
;  args.s -- initmainargs and the argv splitter
; ==========================================
;  gos_args builds the ASCII command line in argbuf: the task's own name
;  (kGetTaskName, screen codes converted), a space, then the source text
;  (cmdArgsBuf for a .com, the instance buffer dataPtr for a .tsk). It then
;  splits it on spaces into argv_table and publishes __argc/__argv, which is
;  what none.lib's callmain pushes for main.

.import _gos_kSyscall, _gos_kGetTaskName, _gos_to_ascii
.importzp ptr1, tmp1, tmp2
.import __argc, __argv

kPtr = $F5

.export initmainargs
.export _gos_args

.segment "BSS"
argbuf:     .res 80
argvtab:    .res 32              ; 16 pointers

.segment "CODE"

initmainargs:
    rts

; void gos_args (void)
_gos_args:
    ; --- argv[0]: the task's own name, converted to ASCII -------------------
    lda #7                       ; SYS_GETTID
    jsr _gos_kSyscall
    tax
    jsr _gos_kGetTaskName        ; kPtr = screen-code name
    ldy #0
gsnLoop:
    cpy #12
    bcs gsnDone
    lda (kPtr),y
    beq gsnDone
    jsr _gos_to_ascii
    sta argbuf,y
    iny
    bne gsnLoop
gsnDone:
    tya
    sta tmp1                     ; n
    lda #$20
    ldx tmp1
    sta argbuf,x
    inc tmp1

    ; --- the command line ---------------------------------------------------
.ifdef GOS_COM
    lda #$76
    sta ptr1
    lda #$42                     ; cmdArgsBuf = $4276
    sta ptr1+1
.else
    lda $F1
    sta ptr1
    lda $F2                      ; dataPtr
    sta ptr1+1
.endif
    lda tmp1
    sta tmp2
gscLoop:
    ldy #0
    lda (ptr1),y
    beq gscDone
    inc ptr1
    bne gsc1
    inc ptr1+1
gsc1:
    cmp #$20
    beq gscStore
    jsr _gos_to_ascii
gscStore:
    ldx tmp2
    cpx #79
    bcs gscDone
    sta argbuf,x
    inc tmp2
    jmp gscLoop
gscDone:
    ldx tmp2
    lda #0
    sta argbuf,x

    ; --- split on spaces into argv_table ------------------------------------
    lda #0
    sta tmp1                     ; argc
    lda #<argbuf
    sta ptr1
    lda #>argbuf
    sta ptr1+1
    lda #15
    sta tmp2                     ; iterations left
gssNext:
    ldy #0
    lda (ptr1),y
    beq gssDone
gssSkip:
    ldy #0
    lda (ptr1),y
    cmp #$20
    bne gssSkipDone
    inc ptr1
    bne gssSkip
    inc ptr1+1
    jmp gssSkip
gssSkipDone:
    ldy #0
    lda (ptr1),y
    beq gssDone
    lda tmp1
    asl a
    tay
    lda ptr1
    sta argvtab,y
    iny
    lda ptr1+1
    sta argvtab,y
    inc tmp1
gssWord:
    ldy #0
    lda (ptr1),y
    beq gssDone
    cmp #$20
    beq gssNul
    inc ptr1
    bne gssWord
    inc ptr1+1
    jmp gssWord
gssNul:
    ldy #0
    lda #0
    sta (ptr1),y
    inc ptr1
    bne gssDec
    inc ptr1+1
gssDec:
    dec tmp2
    bne gssNext
gssDone:
    lda tmp1
    asl a
    tay
    lda #0
    sta argvtab,y
    iny
    sta argvtab,y
    lda tmp1
    sta __argc
    lda #0
    sta __argc+1
    lda #<argvtab
    sta __argv
    lda #>argvtab
    sta __argv+1
    rts
