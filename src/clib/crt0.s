; ==========================================
;  crt0.s -- the C task's entry point
; ==========================================
;  The code body's first byte (origin + 256): the loader has already set
;  dataPtr to the instance buffer and given the task its ZP window.
;
;  The C software stack is the instance buffer, growing down from its top
;  (dataPtr + dataSize, the size the manifest declared). Anything the task
;  needs beyond it is malloc'd.
;
;  ca65 -D GOS_DATA_SIZE=<n> is the manifest's dataSize; the build passes it.
;
;  Order: stack, BSS, the C startup (display and arguments), main, exit.

.export __STARTUP__ : absolute = 1
.export _exit

.import callmain
.import _gos_start
.import _gos_finish
.import _gos_sys
.import zerobss
.importzp c_sp

dataPtr = $F1

.segment "STARTUP"

start:
    lda dataPtr                 ; c_sp = dataPtr + GOS_DATA_SIZE
    clc
    adc #GOS_DATA_SIZE
    sta c_sp
    lda dataPtr+1
    adc #0
    sta c_sp+1

    jsr zerobss                 ; cc65's: zero the BSS segment

    jsr _gos_start              ; the display, and the command line

    jsr callmain                ; main (argc, argv) -- args.s

_exit:                          ; also the entry of cc65's exit()
    jsr _gos_finish
    lda #0                      ; SYS_EXIT
    jsr _gos_sys
    jmp *-1                     ; the syscall never returns
