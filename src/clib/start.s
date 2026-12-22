; ==========================================
;  start.s -- what a C task does before and after main
; ==========================================
;  A .com shares the shell's screen (the parent slot, as every command task
;  does) and locks it for the run; a .tsk allocates its own surface and
;  displays it. GOS_COM is the build's choice from the manifest's `kind`.
;
;  The runtime calls main itself. Without GOS_ARGS main is called as
;  main(void) and the argv splitter is not linked. With GOS_ARGS (the
;  manifest's "args": true) gos_args builds argv: argv[0] is the task's own
;  name, argv[1..] the space-split arguments.

.import _gos_sys, _main
.export _gos_start, _gos_finish
.importzp sp, tmp1

.ifdef GOS_COM
.import _kLockScreen, _kUnlockScreen, _kShareScreen
.segment "BSS"
_locked: .res 1
.else
.import _gos_kAllocScreen, _kDisableCursor, _gos_kSwitchView
.endif

.ifdef GOS_ARGS
.import _gos_args, _gos_argc, _gos_argv, decsp4
.endif

.segment "CODE"

_gos_start:
.ifdef GOS_COM
    lda #7                      ; SYS_GETTID
    jsr _gos_sys
    tax
    lda $4119,x                 ; taskParent[slot]
    jsr _kShareScreen           ; 0 = attached
    bne gsMain
    jsr _kLockScreen
    lda #1
    sta _locked
.else
    lda #7                      ; SYS_GETTID
    jsr _gos_sys
    sta tmp1
    lda #$0b                    ; border = dark grey
    sta $4000
    lda #0                      ; bg0/bg1/bg2 = black, mode = hires text
    sta $4001
    sta $4002
    sta $4003
    jsr _gos_kAllocScreen
    bcs gsMain
    jsr _kDisableCursor
    ldx tmp1
    jsr _gos_kSwitchView
.endif
gsMain:
.ifdef GOS_ARGS
    jsr _gos_args
    jsr decsp4
    lda _gos_argc
    ldy #2
    sta (sp),y
    iny
    lda _gos_argc+1
    sta (sp),y
    lda _gos_argv
    ldy #0
    sta (sp),y
    iny
    lda _gos_argv+1
    sta (sp),y
.endif
    jsr _main
    rts

.ifdef GOS_COM
_gos_finish:
    lda _locked
    beq gfDone
    jsr _kUnlockScreen
    lda #0
    sta _locked
gfDone:
    rts
.else
_gos_finish:
    rts
.endif
