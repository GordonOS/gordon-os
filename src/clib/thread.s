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
;  C API (include/gos.h):
;      int  __fastcall__ gos_thread_spawn(void (*fn)(void));
;      void __fastcall__ gos_thread_join(unsigned char handle);
;      void __fastcall__ gos_thread_kill(unsigned char handle);

.import _gos_kSyscall
.importzp sp

.export _gos_thread_spawn
.export _gos_thread_join
.export _gos_thread_kill

GOS_THREAD_MAX = 4
GOS_THREAD_STACK = 128

SYS_EXIT = 0
SYS_KILL = 2
SYS_YIELD = 3
SYS_THREADSPAWN = 12

spawnPtr = $F7
kArg = $4000

.segment "BSS"
thState:    .res GOS_THREAD_MAX
thSlot:     .res GOS_THREAD_MAX
thFnLo:     .res GOS_THREAD_MAX
thFnHi:     .res GOS_THREAD_MAX
thJump:     .res GOS_THREAD_MAX * 2
thStack0:   .res GOS_THREAD_STACK
thStack1:   .res GOS_THREAD_STACK
thStack2:   .res GOS_THREAD_STACK
thStack3:   .res GOS_THREAD_STACK

.segment "CODE"

; ------------------------------------------------------------------------------
;  int __fastcall__ gos_thread_spawn(void (*fn)(void))
;  Entry: A/X = fn (low/high).  Returns 0-3 handle or -1.
; ------------------------------------------------------------------------------
_gos_thread_spawn:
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
    pla
    sta thFnHi,y
    pla
    sta thFnLo,y
    lda #1
    sta thState,y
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
;  void __fastcall__ gos_thread_join(unsigned char handle)
;  Waits for the child to finish, kills/reaps its slot and frees the entry.
; ------------------------------------------------------------------------------
_gos_thread_join:
    cmp #GOS_THREAD_MAX
    bcc gtjStart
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
    bne gtjDone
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
gtjDone:
    rts

; ------------------------------------------------------------------------------
;  void __fastcall__ gos_thread_kill(unsigned char handle)
; ------------------------------------------------------------------------------
_gos_thread_kill:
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
;  Child entry stubs (one per thread-table entry).
; ------------------------------------------------------------------------------
thread_entry0:
    lda #<(thStack0 + GOS_THREAD_STACK)
    sta sp
    lda #>(thStack0 + GOS_THREAD_STACK)
    sta sp+1
    lda #>(thread_finish0 - 1)
    pha
    lda #<(thread_finish0 - 1)
    pha
    lda thFnLo+0
    sta thJump+0
    lda thFnHi+0
    sta thJump+1
    jmp (thJump+0)
thread_finish0:
    lda #2
    sta thState+0
    lda #SYS_EXIT
    jsr _gos_kSyscall
    jmp *-1

thread_entry1:
    lda #<(thStack1 + GOS_THREAD_STACK)
    sta sp
    lda #>(thStack1 + GOS_THREAD_STACK)
    sta sp+1
    lda #>(thread_finish1 - 1)
    pha
    lda #<(thread_finish1 - 1)
    pha
    lda thFnLo+1
    sta thJump+2
    lda thFnHi+1
    sta thJump+3
    jmp (thJump+2)
thread_finish1:
    lda #2
    sta thState+1
    lda #SYS_EXIT
    jsr _gos_kSyscall
    jmp *-1

thread_entry2:
    lda #<(thStack2 + GOS_THREAD_STACK)
    sta sp
    lda #>(thStack2 + GOS_THREAD_STACK)
    sta sp+1
    lda #>(thread_finish2 - 1)
    pha
    lda #<(thread_finish2 - 1)
    pha
    lda thFnLo+2
    sta thJump+4
    lda thFnHi+2
    sta thJump+5
    jmp (thJump+4)
thread_finish2:
    lda #2
    sta thState+2
    lda #SYS_EXIT
    jsr _gos_kSyscall
    jmp *-1

thread_entry3:
    lda #<(thStack3 + GOS_THREAD_STACK)
    sta sp
    lda #>(thStack3 + GOS_THREAD_STACK)
    sta sp+1
    lda #>(thread_finish3 - 1)
    pha
    lda #<(thread_finish3 - 1)
    pha
    lda thFnLo+3
    sta thJump+6
    lda thFnHi+3
    sta thJump+7
    jmp (thJump+6)
thread_finish3:
    lda #2
    sta thState+3
    lda #SYS_EXIT
    jsr _gos_kSyscall
    jmp *-1

thEntryLo:
    .byte <thread_entry0, <thread_entry1, <thread_entry2, <thread_entry3
thEntryHi:
    .byte >thread_entry0, >thread_entry1, >thread_entry2, >thread_entry3
