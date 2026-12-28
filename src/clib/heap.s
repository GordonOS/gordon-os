; ==========================================
;  heap.s -- malloc/free with per-task page slabs
; ==========================================
;  Small requests (1..253 bytes) are carved from 256-byte pool pages obtained
;  from kMalloc one page at a time.  A slab page is only requested when the
;  request fits neither an existing free block nor a new request that can be
;  satisfied from an existing page: freed blocks return to the free list and
;  are reused before another kMalloc call.  Larger requests use kMalloc's
;  page allocator directly.
;
;  Layout of a slab page (page base P, 256-byte aligned):
;    P+0/P+1          next slab pointer (page base), 0 = end of list
;    P+2 .. P+255     one 254-byte block area, split into blocks
;  Block header (at B):
;    B+0              total block size (header + payload), 1..254
;    B+1 ..           payload; for a FREE block B+1/B+2 hold the next free
;                     block pointer (0 = end).  A free block is always >= 3.
;  User pointer returned by malloc is B+1.
;
;  Per-task state (heapvars.s, task BSS; pulled only with this member):
;    heapSlab  head of slab list
;    heapFree  head of free-block list
;
;  These are task-local C runtime exports: ld65 pulls rt_heap_malloc.o or
;  rt_heap_free.o from clib.lib only when the task calls malloc or free.  The
;  kernel entries _gos_kMalloc/_gos_kFree are used underneath.

.import _gos_kMalloc, _gos_kFree
.import heapSlab, heapFree
.importzp tmp1, tmp2, tmp3, ptr1, ptr2, ptr3, ptr4

.export _malloc, _free

kPtr = $F5                        ; kernel's fixed pointer argument/result

.segment "CODE"

; void *malloc (size_t size) -- fastcall: A = low, X = high
_malloc:
    cpx #0
    beq mlHighZero
    jmp mlLarge                   ; high byte != 0: definitely > 253
mlHighZero:
    cmp #0
    bne mlNonZero
    jmp mlFail                    ; malloc(0) -> NULL
mlNonZero:
    cmp #254
    bcc mlSmall
    jmp mlLarge                   ; 254..255 do not fit the 254-byte area
mlSmall:
    ; tmp1 = block need = max(3, size + 1).  A free block needs three
    ; bytes (size header + the 2-byte next pointer), so even malloc(1)
    ; reserves three.
    clc
    adc #1
    cmp #3
    bcs mlNeedOk
    lda #3
mlNeedOk:
    sta tmp1
mlScanStart:
    lda heapFree
    sta ptr1
    lda heapFree+1
    sta ptr1+1
    lda #0
    sta ptr2
    sta ptr2+1                    ; ptr2 = previous free block, 0 = head
mlScan:
    lda ptr1
    ora ptr1+1
    bne mlScanHave
    jmp mlNoFit                   ; end of free list: need a new slab
mlScanHave:
    ldy #0
    lda (ptr1),y                  ; block size
    cmp tmp1
    bcs mlScanFit
    jmp mlNext                    ; block too small: try next
mlScanFit:
    sec
    sbc tmp1                      ; remainder = block - need
    cmp #3
    bcs mlSplit
    jmp mlUseWhole                ; remainder < 3: take the entire block
mlSplit:
    ; Split: allocate the first 'need' bytes, return the remainder free.
    sta tmp3                      ; remainder size
    ldy #1
    lda (ptr1),y                  ; old next free block
    sta ptr3
    iny
    lda (ptr1),y
    sta ptr3+1
    ; ptr4 = ptr1 + need (remainder header)
    lda ptr1
    clc
    adc tmp1
    sta ptr4
    lda ptr1+1
    adc #0
    sta ptr4+1
    ; remainder header: size, next = old next
    ldy #0
    lda tmp3
    sta (ptr4),y
    iny
    lda ptr3
    sta (ptr4),y
    iny
    lda ptr3+1
    sta (ptr4),y
    ; allocated block header = need
    ldy #0
    lda tmp1
    sta (ptr1),y
    ; link remainder in place of ptr1 (prev->next or head)
    lda ptr2
    ora ptr2+1
    beq mlHeadRemainder
    ldy #1
    lda ptr4
    sta (ptr2),y
    iny
    lda ptr4+1
    sta (ptr2),y
    jmp mlReturn
mlHeadRemainder:
    lda ptr4
    sta heapFree
    lda ptr4+1
    sta heapFree+1
    jmp mlReturn
mlUseWhole:
    ; Remove ptr1 from the free list (keep its size header).
    ldy #1
    lda (ptr1),y
    sta ptr3
    iny
    lda (ptr1),y
    sta ptr3+1
    lda ptr2
    ora ptr2+1
    beq mlHeadWhole
    ldy #1
    lda ptr3
    sta (ptr2),y
    iny
    lda ptr3+1
    sta (ptr2),y
    jmp mlReturn
mlHeadWhole:
    lda ptr3
    sta heapFree
    lda ptr3+1
    sta heapFree+1
mlReturn:
    ; Return ptr1 + 1 in A/X (low/high).
    lda ptr1
    clc
    adc #1
    sta ptr3
    lda ptr1+1
    adc #0
    tax
    lda ptr3
    rts
mlNext:
    ; prev = ptr1; ptr1 = next
    lda ptr1
    sta ptr2
    lda ptr1+1
    sta ptr2+1
    ldy #1
    lda (ptr1),y
    pha
    iny
    lda (ptr1),y
    sta ptr1+1
    pla
    sta ptr1
    jmp mlScan
mlNoFit:
    ; No free block fits: ask the kernel for exactly one new 256-byte page.
    lda #1
    jsr _gos_kMalloc
    bcc mlGotSlab
    jmp mlFail                    ; kMalloc failed: NULL
mlGotSlab:
    ; Initialize slab page at kPtr: next slab = old head.
    ldy #0
    lda heapSlab
    sta (kPtr),y
    iny
    lda heapSlab+1
    sta (kPtr),y
    lda kPtr
    sta heapSlab
    lda kPtr+1
    sta heapSlab+1
    ; New free block starts at page+2, size 254, next = old heapFree.
    lda kPtr
    clc
    adc #2
    sta ptr1
    lda kPtr+1
    adc #0
    sta ptr1+1
    ldy #0
    lda #254
    sta (ptr1),y
    iny
    lda heapFree
    sta (ptr1),y
    iny
    lda heapFree+1
    sta (ptr1),y
    lda ptr1
    sta heapFree
    lda ptr1+1
    sta heapFree+1
    jmp mlScanStart               ; allocate from the fresh slab
mlLarge:
    ; Page-granular path for 254..65535 bytes (existing kMalloc wrapper).
    stx tmp1
    cmp #0
    beq mlLargeNoInc
    inc tmp1
mlLargeNoInc:
    lda tmp1
    beq mlFail
    cmp #65
    bcs mlFail
    jsr _gos_kMalloc
    bcs mlFail
    lda kPtr
    ldx kPtr+1
    rts
mlFail:
    lda #0
    tax
    rts

; void free (void *p) -- fastcall: A = low, X = high
_free:
    sta tmp1
    stx tmp2
    lda tmp1
    ora tmp2
    beq hfDone                    ; free(NULL) is a no-op
    ; Walk the slab list looking for a page with the pointer's high byte.
    lda heapSlab
    sta ptr1
    lda heapSlab+1
    sta ptr1+1
hfScan:
    lda ptr1
    ora ptr1+1
    beq hfLarge                   ; not in a slab: let kFree handle it
    lda ptr1+1
    cmp tmp2
    beq hfInSlab
    ldy #0
    lda (ptr1),y
    pha
    iny
    lda (ptr1),y
    sta ptr1+1
    pla
    sta ptr1
    jmp hfScan
hfInSlab:
    ; Block header = p - 1.  Push it onto the free list.
    lda tmp1
    sec
    sbc #1
    sta ptr1
    lda tmp2
    sbc #0
    sta ptr1+1
    ldy #1
    lda heapFree
    sta (ptr1),y
    iny
    lda heapFree+1
    sta (ptr1),y
    lda ptr1
    sta heapFree
    lda ptr1+1
    sta heapFree+1
hfDone:
    rts
hfLarge:
    lda tmp1
    sta kPtr
    lda tmp2
    sta kPtr+1
    jmp _gos_kFree
