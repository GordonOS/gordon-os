; ==========================================
;  shims.s -- the C bindings that cannot be a bare address
; ==========================================
;  A kernel entry whose arguments do not fit cc65's fastcall rule gets a
;  wrapper here (a spec row of shape `shim` in src/clib/gos.spec). The rule,
;  measured from the code cc65 emits for a call:
;
;    last 8-bit argument      A
;    last 16-bit argument     A (low) / X (high)
;    every earlier argument   the software stack, 1 byte per char, 2 per
;                             word, the FIRST argument pushed first
;
;  So the first of several char arguments is the top of the stack, popped
;  with `jsr popa`, and the last is already in A. A shim that needs two
;  registers at once parks the popped value in `kArg` (free scratch before
;  the call) rather than in Y, which `popa` may clobber.
;
;  A tail `jmp` to the kernel entry is the whole wrapper when the arguments
;  already sit in the right registers: nothing is pushed, so the kernel's
;  RTS returns to the C caller.

.import popa
.import ldaxysp, incsp2

.import _gos_kAllocScreen, _gos_kBlitChar, _gos_kBlitCharRev, _gos_kByteToDec, _gos_kByteToHex, _gos_kCharAt, _gos_kCursorAddr, _gos_kDiv16
.import _gos_kFree, _gos_kGetCursor, _gos_kGetTaskName, _gos_kGetTime, _gos_kMalloc, _gos_kMul16, _gos_kPrintCharAt, _gos_kPrintGlyph
.import _gos_kPrintGlyphAt, _gos_kPrintString, _gos_kPrintTime, _gos_kReadRow, _gos_kSetCursor, _gos_kSetScrollRegion, _gos_kSetTime, _gos_kShareScreen
.import _gos_kStrcmp, _gos_kStrcpy, _gos_kStrlen, _gos_kSwitchView, _gos_kSyscall, _gos_kViewScreen


kPtr    = $F5
srcPtr  = $F9
kArg    = $4000

; --- one pointer argument: A/X -> kPtr ---------------------------------------
.export _kPrintString
_kPrintString:                      ; void kPrintString(const char *s)
    sta kPtr
    stx kPtr+1
    jmp _gos_kPrintString

.export _kPrintGlyph
_kPrintGlyph:                       ; void kPrintGlyph(const unsigned char *glyph)
    sta kPtr
    stx kPtr+1
    jmp _gos_kPrintGlyph

.export _kStrlen
_kStrlen:                           ; unsigned char kStrlen(const char *s)
    sta kPtr
    stx kPtr+1
    jmp _gos_kStrlen

.export _kFree
_kFree:                             ; void kFree(void *p)
    sta kPtr
    stx kPtr+1
    jmp _gos_kFree

; --- one char argument, kernel wants it in X --------------------------------
.export _kSwitchView
_kSwitchView:                       ; void kSwitchView(unsigned char slot)
    tax
    jmp _gos_kSwitchView

.export _kViewScreen
_kViewScreen:                       ; void kViewScreen(unsigned char slot)
    tax
    jmp _gos_kViewScreen

.export _kShareScreen
_kShareScreen:                      ; unsigned char kShareScreen(unsigned char slot)
    tax
    jsr _gos_kShareScreen          ; C=0 ok
    lda #0
    rol a                           ; carry -> bit 0
    rts

; --- one char argument, answer in a pointer or a pair ------------------------
.export _kMalloc
_kMalloc:                           ; void *kMalloc(unsigned char pages)
    jsr _gos_kMalloc                ; C=1: no space (a victim could not be found)
    bcs kmallocNo
    lda kPtr
    ldx kPtr+1
    rts
kmallocNo:
    lda #0
    tax
    rts

.export _kGetCursor
_kGetCursor:                        ; unsigned int kGetCursor(): col | row<<8
    jsr _gos_kGetCursor            ; X = col, Y = row
    txa
    pha
    tya
    tax
    pla
    rts

.export _kGetTaskName
_kGetTaskName:                      ; const char *kGetTaskName(unsigned char slot)
    tax                             ; the kernel takes the slot in X
    jsr _gos_kGetTaskName          ; kPtr = the name
    lda kPtr
    ldx kPtr+1
    rts

; --- two char arguments: X, Y ------------------------------------------------
.export _kSetCursor
_kSetCursor:                        ; void kSetCursor(unsigned char col, unsigned char row)
    pha                             ; row
    jsr popa                        ; A = col
    tax                             ; X = col
    pla
    tay                             ; Y = row
    jmp _gos_kSetCursor

.export _kPrintTime
_kPrintTime:                        ; void kPrintTime(unsigned char col, unsigned char row)
    pha
    jsr popa
    tax
    pla
    tay
    jmp _gos_kPrintTime

; --- two char arguments: A and X (and the carry as the answer) ---------------
.export _kSetScrollRegion
_kSetScrollRegion:                  ; unsigned char kSetScrollRegion(top, bottom)
    pha                             ; bottom
    jsr popa                        ; A = top
    tay                             ; Y = top
    pla                             ; A = bottom
    tax                             ; X = bottom
    tya                             ; A = top
    jsr _gos_kSetScrollRegion      ; C = 1 invalid
    lda #0
    rol a
    rts

; --- three char arguments: A, X, Y -------------------------------------------
.export _kCharAt
_kCharAt:                           ; unsigned char kCharAt(unsigned char col, unsigned char row)
    pha                             ; row
    jsr popa                        ; A = col
    tax                             ; X = col
    pla
    tay                             ; Y = row
    txa                             ; A = col
    jsr _gos_kCharAt
    ldx #0
    rts

.export _kPrintCharAt
_kPrintCharAt:                      ; void kPrintCharAt(c, col, row)
    sta kArg                        ; row
    jsr popa                        ; A = col
    sta kArg+1                      ; col
    jsr popa                        ; A = c
    ldy kArg                        ; Y = row
    ldx kArg+1                      ; X = col
    jmp _gos_kPrintCharAt

.export _kBlitChar
_kBlitChar:                         ; void kBlitChar(c, col, row)
    sta kArg
    jsr popa
    sta kArg+1
    jsr popa
    ldy kArg
    ldx kArg+1
    jmp _gos_kBlitChar

.export _kBlitCharRev
_kBlitCharRev:                      ; void kBlitCharRev(c, col, row)
    sta kArg
    jsr popa
    sta kArg+1
    jsr popa
    ldy kArg
    ldx kArg+1
    jmp _gos_kBlitCharRev

; --- five char arguments: mode in A, four colours in kArg --------------------
.export _kAllocScreen
_kAllocScreen:                      ; unsigned char kAllocScreen(mode, border, bg0, bg1, bg2)
    sta kArg+3                      ; bg2
    jsr popa
    sta kArg+2                      ; bg1
    jsr popa
    sta kArg+1                      ; bg0
    jsr popa
    sta kArg                        ; border
    jsr popa                        ; A = mode
    jsr _gos_kAllocScreen          ; C = 1 no free slot
    lda #0
    rol a
    rts

; --- the syscall dispatcher ---------------------------------------------------
.export _gos_sys
_gos_sys:                           ; unsigned __fastcall__ gos_sys(unsigned char n)
    jmp _gos_kSyscall                ; the dispatcher: A = the number; X preserved

; --- a result that comes back in kPtr ----------------------------------------
.export _kCursorAddr
_kCursorAddr:                       ; const void *kCursorAddr(void)
    jsr _gos_kCursorAddr            ; kPtr = the screen address at the cursor
    lda kPtr
    ldx kPtr+1
    rts

; --- one word on the stack, then a byte in A ----------------------------------
.export _kReadRow
_kReadRow:                          ; void __fastcall__ kReadRow(void *dest, unsigned char row)
    pha                             ; row
    ldy #$01
    jsr ldaxysp                     ; A/X = dest (the first argument)
    sta kPtr
    stx kPtr+1
    jsr incsp2                      ; the callee pops: fastcall has no caller cleanup
    pla                             ; A = row
    jmp _gos_kReadRow

.export _kStrcpy
_kStrcpy:                           ; void __fastcall__ kStrcpy(char *src, char *dst)
    sta srcPtr                      ; dst (the last argument)
    stx srcPtr+1
    ldy #$01
    jsr ldaxysp                     ; A/X = src
    sta kPtr
    stx kPtr+1
    jsr incsp2
    jmp _gos_kStrcpy

.export _kStrcmp
_kStrcmp:                           ; unsigned char __fastcall__ kStrcmp(mode, a, b)
    sta srcPtr                      ; b (the last argument)
    stx srcPtr+1
    ldy #$01
    jsr ldaxysp                     ; A/X = a
    sta kPtr
    stx kPtr+1
    jsr incsp2
    jsr popa                        ; A = mode (0 exact, 1 wildcard)
    sta kArg
    jsr _gos_kStrcmp                ; Z=1 equal or matched
    beq kstrcmpYes
    lda #0
    rts
kstrcmpYes:
    lda #1
    rts

; --- a pointer in A/X and a byte on the stack --------------------------------
.export _kByteToHex
_kByteToHex:                        ; void __fastcall__ kByteToHex(unsigned char v, char *dest)
    sta kPtr
    stx kPtr+1
    jsr popa                        ; A = v
    jmp _gos_kByteToHex

.export _kByteToDec
_kByteToDec:                        ; unsigned char __fastcall__ kByteToDec(v, dest): Y -> A
    sta kPtr
    stx kPtr+1
    jsr popa                        ; A = v
    jsr _gos_kByteToDec             ; Y = digit count (the digits are not terminated)
    tya
    rts

; --- three arguments: the pointer last (it rides in A/X), two bytes stacked ---
.export _kPrintGlyphAt
_kPrintGlyphAt:                     ; void __fastcall__ kPrintGlyphAt(col, row, glyph)
    sta srcPtr
    stx srcPtr+1
    jsr popa                        ; A = row
    tay                             ; Y = row
    jsr popa                        ; A = col
    tax                             ; X = col
    jmp _gos_kPrintGlyphAt

; --- the kArg block: a 16-bit argument pair -----------------------------------
.export _kMul16
_kMul16:                            ; unsigned __fastcall__ kMul16(unsigned a, unsigned b)
    sta kArg+2                      ; multiplier
    stx kArg+3
    ldy #$01
    jsr ldaxysp                     ; A/X = a
    sta kArg
    stx kArg+1
    jsr incsp2
    jsr _gos_kMul16                 ; kResult[0..3] = the 32-bit product
    lda kArg+4                      ; the low 16 bits
    ldx kArg+5
    rts

.export _kDiv16
_kDiv16:                            ; unsigned __fastcall__ kDiv16(unsigned dividend, unsigned divisor)
    sta kArg+2                      ; divisor
    stx kArg+3
    ldy #$01
    jsr ldaxysp                     ; A/X = dividend
    sta kArg
    stx kArg+1
    jsr incsp2
    jsr _gos_kDiv16                 ; kResult[0..1] = quotient, [2..3] = remainder
    lda kArg+4
    ldx kArg+5
    rts

.export _gos_div16_rem
_gos_div16_rem:                         ; unsigned kDiv16Rem(void): the remainder of the last divide
    lda kArg+6
    ldx kArg+7
    rts

; --- four bytes through kArg ---------------------------------------------------
.export _kGetTime
_kGetTime:                          ; void __fastcall__ kGetTime(unsigned char *t)
    pha
    txa
    pha                             ; park the pointer on the hardware stack
    jsr _gos_kGetTime
    pla
    tax                             ; X = dest high
    pla                             ; A = dest low
    sta kPtr
    stx kPtr+1
    ldy #3
kgtLoop:
    lda kArg,y
    sta (kPtr),y
    dey
    bpl kgtLoop
    rts

.export _kSetTime
_kSetTime:                          ; void __fastcall__ kSetTime(const unsigned char *t)
    sta kPtr
    stx kPtr+1
    ldy #3
kstLoop:
    lda (kPtr),y
    sta kArg,y
    dey
    bpl kstLoop
    jmp _gos_kSetTime
