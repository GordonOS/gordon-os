; ==========================================
;  sem.s -- C semaphore wrappers (syscalls 10/11)
; ==========================================
;  GordonOS has four counting semaphores: index 0 is the screen lock and
;  indices 1..3 are free for tasks.  semCount ($E120) is a published byte
;  per index, so a task initialises its own semaphore with a plain store.
;  Ranges are checked here so a bad index cannot touch the screen lock or
;  wrap around the published table.
;
;  C API (include/gos.h):
;      void __fastcall__ gos_sem_init(unsigned char index, unsigned char count);
;      void __fastcall__ gos_sem_wait(unsigned char index);
;      void __fastcall__ gos_sem_signal(unsigned char index);

.import _gos_kSyscall
.import popa
.importzp tmp1

.export _gos_sem_init
.export _gos_sem_wait
.export _gos_sem_signal

GOS_SEM_MAX = 4
SYS_SEMWAIT = 10
SYS_SEMSIGNAL = 11
semCount = $E120
semOwner = $E124

.segment "CODE"

; ------------------------------------------------------------------------------
;  void __fastcall__ gos_sem_init(unsigned char index, unsigned char count)
;  Last argument (count) is in A; the earlier index is on the C stack.
;  Only indices 1..3 are writable: 0 belongs to the kernel's screen lock.
; ------------------------------------------------------------------------------
_gos_sem_init:
    sta tmp1                    ; count
    jsr popa                    ; A = index
    cmp #1
    bcc gsiDone                 ; 0 is the screen lock
    cmp #GOS_SEM_MAX
    bcs gsiDone
    tax
    lda tmp1
    sta semCount,x
    lda #$FF
    sta semOwner,x              ; no owner until a 1->0 wait records one
gsiDone:
    rts

; ------------------------------------------------------------------------------
;  void __fastcall__ gos_sem_wait(unsigned char index)
;  Acquire one slot; yields inside the kernel until available.
; ------------------------------------------------------------------------------
_gos_sem_wait:
    cmp #1
    bcc gswDone
    cmp #GOS_SEM_MAX
    bcs gswDone
    tax
    lda #SYS_SEMWAIT
    jmp _gos_kSyscall
gswDone:
    rts

; ------------------------------------------------------------------------------
;  void __fastcall__ gos_sem_signal(unsigned char index)
;  Release one slot (count caps at 255 in the kernel).
; ------------------------------------------------------------------------------
_gos_sem_signal:
    cmp #1
    bcc gssDone
    cmp #GOS_SEM_MAX
    bcs gssDone
    tax
    lda #SYS_SEMSIGNAL
    jmp _gos_kSyscall
gssDone:
    rts
