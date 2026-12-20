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

.import _gos_kAllocScreen, _gos_kBlitChar, _gos_kBlitCharRev, _gos_kCharAt, _gos_kFree, _gos_kGetCursor, _gos_kGetTaskName, _gos_kMalloc
.import _gos_kPrintCharAt, _gos_kPrintGlyph, _gos_kPrintString, _gos_kPrintTime, _gos_kSetCursor, _gos_kSetScrollRegion, _gos_kShareScreen, _gos_kStrlen, _gos_kSwitchView, _gos_kSyscall, _gos_kViewScreen


kPtr    = $F5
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
