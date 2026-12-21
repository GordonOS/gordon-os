; zeropage.s -- the C runtime's fixed zero page layout.
;
; cc65's none.lib zeropage.o reserves only six bytes for regbank, while the
; build asks the compiler for a 16-byte register space.  This module supplies
; all runtime zero page symbols with regbank sized to match, so the linker
; accounts for the whole bank and places later ZEROPAGE data after it.  Both
; `sp` (cc65 V2.19) and `c_sp` (newer cc65) name the stack pointer.

        .exportzp       sp, c_sp, sreg, regsave
        .exportzp       ptr1, ptr2, ptr3, ptr4
        .exportzp       tmp1, tmp2, tmp3, tmp4
        .exportzp       regbank

        .segment        "ZEROPAGE"

sp:     .res    2
c_sp    =       sp
sreg:   .res    2
regsave: .res   4
ptr1:   .res    2
ptr2:   .res    2
ptr3:   .res    2
ptr4:   .res    2
tmp1:   .res    1
tmp2:   .res    1
tmp3:   .res    1
tmp4:   .res    1
regbank: .res   16
