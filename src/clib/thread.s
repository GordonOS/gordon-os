; ==========================================
;  thread.s -- C thread children (SYS_THREADSPAWN)
; ==========================================
;  A thread child shares the parent's code pages but is a separate task with
;  its own hardware stack, ZP window and saved software stack.  The runtime
;  entry stubs give each of GOS_THREAD_MAX children its own C software stack
;  and call the C function pointer registered by gos_thread_spawn; the C
;  function may return normally and the stub finishes with SYS_EXIT.
;
;  The child registers the parent task's own ZP window (GOS_ZP_BASE/LEN,
;  passed by tools/cc-build.py), so the scheduler preserves its ZP copy.  The
;  thread shares all C globals with the parent -- there is no per-thread data
;  segment.  gos_thread_join waits for a child to finish, kills its slot and
;  frees the thread-table entry; gos_thread_kill stops a child early.
;
;  Two entry shapes exist:
;    gos_thread_spawn (void (*fn)(void))          -- no argument, void
;    gos_thread_spawn_arg (int (*fn)(void *), void *arg)
;       -- one pointer argument in A/X, 16-bit result returned by join
;  gos_thread_self reports the calling child's handle (0..3), or -1 in the
;  parent.  The child records its own task slot at entry so self is valid
;  even before gos_thread_spawn_arg returns in the parent.
;
;  C API (include/gos.h):
;      int  __fastcall__ gos_thread_spawn(void (*fn)(void));
;      int  __fastcall__ gos_thread_spawn_arg(int (*fn)(void *), void *arg);
;      int  __fastcall__ gos_thread_join(unsigned char handle);
;      void __fastcall__ gos_thread_kill(unsigned char handle);
;      int  __fastcall__ gos_thread_self(void);

.import _gos_kSyscall
.import popax
.importzp sp, tmp1, tmp2, tmp3, tmp4

.export _gos_thread_spawn
.export _gos_thread_spawn_arg
.export _gos_thread_join
.export _gos_thread_kill
.export _gos_thread_self

GOS_THREAD_MAX = 4
GOS_THREAD_STACK = 128

SYS_EXIT = 0
SYS_KILL = 2
SYS_YIELD = 3
SYS_GETTID = 7
SYS_THREADSPAWN = 12

spawnPtr = $F7
kArg = $4000

.segment "BSS"
thState:    .res GOS_THREAD_MAX
thSlot:     .res GOS_THREAD_MAX
thKind:     .res GOS_THREAD_MAX
thArgLo:    .res GOS_THREAD_MAX
thArgHi:    .res GOS_THREAD_MAX
thRetLo:    .res GOS_THREAD_MAX
thRetHi:    .res GOS_THREAD_MAX
thFnLo:     .res GOS_THREAD_MAX
thFnHi:     .res GOS_THREAD_MAX
thStack0:   .res GOS_THREAD_STACK
thStack1:   .res GOS_THREAD_STACK
thStack2:   .res GOS_THREAD_STACK
thStack3:   .res GOS_THREAD_STACK

.segment "CODE"

; ------------------------------------------------------------------------------
;  int __fastcall__ gos_thread_spawn(void (*fn)(void))
;  Entry: A/X = fn (low/high).  Returns 0-3 handle or -1.
; ------------------------------------------------------------------------------
.proc _gos_thread_spawn
    pha
    txa
    pha
    lda #0
    sta tmp1                    ; arg low = 0
    sta tmp2                    ; arg high = 0
    sta tmp3                    ; kind = 0 (void fn)
    pla
    tax
    pla
    jmp gosSpawnCommon

; ------------------------------------------------------------------------------
;  int __fastcall__ gos_thread_spawn_arg(int (*fn)(void *), void *arg)
;  Entry: A/X = arg, fn pointer on the C stack (first argument).
;  Returns 0-3 handle or -1.  The child receives arg in A/X and join returns
;  the child's 16-bit result (A/X).
; ------------------------------------------------------------------------------
.endproc

.proc _gos_thread_spawn_arg
    sta tmp1                    ; arg low
    stx tmp2                    ; arg high
    lda #1
    sta tmp3                    ; kind = 1 (arg + return)
    jsr popax                   ; fn low/high
    jmp gosSpawnCommon

.endproc

gosSpawnCommon:
    pha
    txa
    pha
    ldy #0
gtsFind:
    lda thState,y
    beq gtsFound
    iny
    cpy #GOS_THREAD_MAX
    bcc gtsFind
    pla
    pla
    lda #$FF
    ldx #$FF
    rts

gtsFound:
    lda #1
    sta thState,y
    pla
    sta thFnHi,y
    pla
    sta thFnLo,y
    lda tmp1
    sta thArgLo,y
    lda tmp2
    sta thArgHi,y
    lda tmp3
    sta thKind,y
    lda thEntryLo,y
    sta spawnPtr
    lda thEntryHi,y
    sta spawnPtr+1
    lda #GOS_ZP_BASE
    sta kArg+6
    lda #GOS_ZP_LEN
    sta kArg+7
    tya
    pha
    lda #SYS_THREADSPAWN
    jsr _gos_kSyscall
    bcs gtsFail
    pla
    tay
    txa
    sta thSlot,y
    tya
    ldx #0
    rts

gtsFail:
    pla
    tay
    lda #0
    sta thState,y
    lda #$FF
    ldx #$FF
    rts

; ------------------------------------------------------------------------------
;  int __fastcall__ gos_thread_join(unsigned char handle)
;  Waits for the child to finish, kills/reaps its slot and frees the entry.
;  Returns the child's 16-bit result for gos_thread_spawn_arg, or 0 for a
;  gos_thread_spawn child or an invalid/already-reaped handle.
; ------------------------------------------------------------------------------
.proc _gos_thread_join
    cmp #GOS_THREAD_MAX
    bcc gtjStart
    lda #0
    ldx #0
    rts
gtjStart:
    pha
gtjWait:
    pla
    tay
    lda thState,y
    cmp #2
    beq gtjReap
    cmp #1
    bne gtjGone
    tya
    pha
    lda #SYS_YIELD
    jsr _gos_kSyscall
    jmp gtjWait
gtjReap:
    tya
    pha
    ldx thSlot,y
    lda #SYS_KILL
    jsr _gos_kSyscall
    pla
    tay
    lda #0
    sta thState,y
    lda thKind,y
    beq gtjGone
    lda thRetLo,y
    ldx thRetHi,y
    rts
gtjGone:
    lda #0
    ldx #0
    rts

; ------------------------------------------------------------------------------
;  void __fastcall__ gos_thread_kill(unsigned char handle)
; ------------------------------------------------------------------------------
.endproc

.proc _gos_thread_kill
    cmp #GOS_THREAD_MAX
    bcc gtkStart
    rts
gtkStart:
    pha
    tay
    lda thState,y
    beq gtkDone
    ldx thSlot,y
    lda #SYS_KILL
    jsr _gos_kSyscall
    pla
    tay
    lda #0
    sta thState,y
    rts
gtkDone:
    pla
    rts

; ------------------------------------------------------------------------------
;  int __fastcall__ gos_thread_self(void)
;  Returns the calling child's handle (0..3), or -1 in the parent.
; ------------------------------------------------------------------------------
.endproc

.proc _gos_thread_self
    lda #SYS_GETTID
    jsr _gos_kSyscall
    sta tmp1                    ; current task slot
    ldy #0
gthsLoop:
    lda thState,y
    beq gthsNext
    lda thSlot,y
    cmp tmp1
    beq gthsFound
gthsNext:
    iny
    cpy #GOS_THREAD_MAX
    bcc gthsLoop
    lda #$FF
    ldx #$FF
    rts
gthsFound:
    tya
    ldx #0
    rts
.endproc

; ------------------------------------------------------------------------------
;  Child entry stubs: X = handle (preserved across SYS_GETTID), then shared
;  entry code sets the stack, pushes the shared finish routine and calls fn.
; ------------------------------------------------------------------------------
thread_entry0:
    ldx #0
    beq thread_enter
thread_entry1:
    ldx #1
    bne thread_enter
thread_entry2:
    ldx #2
    bne thread_enter
thread_entry3:
    ldx #3
    bne thread_enter

thread_enter:
    lda #SYS_GETTID
    jsr _gos_kSyscall          ; A = task slot, X = handle preserved
    sta thSlot,x
    txa
    tay
    lda thStackLo,y
    sta sp
    lda thStackHi,y
    sta sp+1
    lda thFinHi,y
    pha
    lda thFinLo,y
    pha
    lda thFnLo,y
    sta spawnPtr
    lda thFnHi,y
    sta spawnPtr+1
    lda thKind,y
    bne thread_enter_arg
    jmp (spawnPtr)
thread_enter_arg:
    lda thArgLo,y
    ldx thArgHi,y
    jmp (spawnPtr)

; ------------------------------------------------------------------------------
;  Child finish stubs: Y = handle (A low / X high is the C return value).
; ------------------------------------------------------------------------------
thread_finish0:
    ldy #0
    beq thread_finish
thread_finish1:
    ldy #1
    bne thread_finish
thread_finish2:
    ldy #2
    bne thread_finish
thread_finish3:
    ldy #3
    bne thread_finish

thread_finish:
    sta thRetLo,y
    stx tmp1
    lda tmp1
    sta thRetHi,y
    lda #2
    sta thState,y
    lda #SYS_EXIT
    jsr _gos_kSyscall
    jmp *-1

thEntryLo:
    .byte <thread_entry0, <thread_entry1, <thread_entry2, <thread_entry3
thEntryHi:
    .byte >thread_entry0, >thread_entry1, >thread_entry2, >thread_entry3
thFinLo:
    .byte <(thread_finish0 - 1), <(thread_finish1 - 1)
    .byte <(thread_finish2 - 1), <(thread_finish3 - 1)
thFinHi:
    .byte >(thread_finish0 - 1), >(thread_finish1 - 1)
    .byte >(thread_finish2 - 1), >(thread_finish3 - 1)
thStackLo:
    .byte <(thStack0 + GOS_THREAD_STACK), <(thStack1 + GOS_THREAD_STACK)
    .byte <(thStack2 + GOS_THREAD_STACK), <(thStack3 + GOS_THREAD_STACK)
thStackHi:
    .byte >(thStack0 + GOS_THREAD_STACK), >(thStack1 + GOS_THREAD_STACK)
    .byte >(thStack2 + GOS_THREAD_STACK), >(thStack3 + GOS_THREAD_STACK)
