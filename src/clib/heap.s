; ==========================================
;  heap.s -- malloc/free over the kernel's page allocator
; ==========================================
;  kMalloc is this machine's allocator: whole pool pages, owned by the task,
;  freed on exit, shadowed for eviction. So malloc is a page rounding and free
;  is kFree -- nothing to track, because kFree takes the pointer and knows the
;  block's own page count. MAX_MALLOC_PAGES is 64; a bigger request is refused.
;  The exports are C-ABI entries: the library calls the resident kernel
;  entries directly through their absolute aliases.

.import _gos_kMalloc, _gos_kFree
.importzp tmp1

.export _malloc, _free

kPtr = $F5                        ; kernel's fixed pointer argument/result

.segment "CODE"

; void *malloc (size_t size) -- fastcall: A = low, X = high
_malloc:
    stx tmp1
    cmp #0
    beq hmLowZero
    inc tmp1
hmLowZero:
    lda tmp1
    beq hmFail
    cmp #65
    bcs hmFail
    jsr _gos_kMalloc
    bcs hmFail
    lda kPtr
    ldx kPtr+1
    rts
hmFail:
    lda #0
    tax
    rts

; void free (void *p) -- fastcall: A = low, X = high
_free:
    cpx #0
    bne hfGo
    cmp #0
    beq hfDone
hfGo:
    sta kPtr
    stx kPtr+1
    jmp _gos_kFree
hfDone:
    rts
