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
;  Order: stack, the C startup (display, arguments and main), exit. The linker
;  writes the BSS zeros into the body and the loader DMAs the whole body, so
;  there is no zerobss pass.

.export __STARTUP__ : absolute = 1
.export _exit
.export initmainargs

.import _gos_start
.import _gos_finish
.import _gos_sys
;  sp is cc65 V2.19's C stack pointer; newer builds keep sp as the compatibility alias of c_sp.
.importzp sp

dataPtr = $F1

.segment "STARTUP"

start:
    lda dataPtr                 ; sp = dataPtr + GOS_DATA_SIZE
    clc
    adc #GOS_DATA_SIZE
    sta sp
    lda dataPtr+1
    adc #0
    sta sp+1

    jsr _gos_start              ; the display, the command line and main

_exit:                          ; also the entry of cc65's exit()
    jsr _gos_finish
    lda #0                      ; SYS_EXIT
    jsr _gos_sys
    jmp *-1                     ; the syscall never returns

initmainargs:                   ; cc65's .forceimport symbol; args are built by gos_args
    rts
