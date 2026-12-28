; ==========================================
;  heapvars.s -- task-local slab state for malloc/free
; ==========================================
;  BSS in the task image (zero-initialized), pulled only when heap.s is
;  linked, so tasks that never call malloc/free do not carry it.
;
;  heapSlab = head of the linked list of 256-byte pages obtained from kMalloc
;  heapFree = head of the linked list of free blocks inside those pages

.segment "BSS"

.export heapSlab, heapFree

heapSlab:   .res 2
heapFree:   .res 2
