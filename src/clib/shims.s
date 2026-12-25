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
.importzp ptr3, tmp1, tmp2, tmp3

.import _gos_kAllocScreen, _gos_kAllocBitmap, _gos_kBlitChar, _gos_kBlitCharRev, _gos_kByteToDec, _gos_kByteToHex, _gos_kCharAt, _gos_kCursorAddr, _gos_kDiv16
.import _gos_kFree, _gos_kGetCursor, _gos_kGetCursorOn, _gos_kGetTaskName, _gos_kGetTime, _gos_kHexDigit, _gos_kMalloc, _gos_kMul16
.import _gos_kNibbleToHex, _gos_kPrintCharAt, _gos_kPrintGlyph, _gos_kPrintGlyphAt, _gos_kPrintString, _gos_kPrintTime, _gos_kRandom
.import _gos_kReadKey, _gos_kReadRow, _gos_kReadString, _gos_kScanKeyboard, _gos_kSetCursor, _gos_kSetGfxMode, _gos_kSetScrollRegion
.import _gos_kSetTime, _gos_kShareScreen, _gos_kSkipSpaces, _gos_kStrcmp, _gos_kStrcpy, _gos_kStrlen, _gos_kSurfDisplayed
.import _gos_kSwitchView, _gos_kSyscall, _gos_kTakeScreenOwnership, _gos_kViewScreen, _gos_kWaitKey
.import _gos_kReuToC64, _gos_kReuFromC64, _gos_kReuFillC64, _gos_kReuFillReu
.import _gos_kReuDirEntry, _gos_kReuSave, _gos_kReuLoad, _gos_kReuDelete, _gos_kReuRename, _gos_kReuCreate
.import _gos_kReuOpen, _gos_kReuReadAt, _gos_kReuWriteAt, _gos_kReuDirPageDma, _gos_kReuCmpName, _gos_kReuFindFile, _gos_kReuDmaRange
.import _gos_kDynLoad, _gos_kFpCall
.import _gos_kDirOpenPath, _gos_kDirResolve
.import _gos_kDirMkdir, _gos_kDirRmdir, _gos_kDirGetCwd, _gos_kDirSetCwd
.import _gos_kDirSplit, _gos_kDirCreatePath, _gos_kDirRenamePath
.import _gos_kPlot, _gos_kLine, _gos_kBox, _gos_kFillBox, _gos_kCircle, _gos_kEllipse, _gos_kFloodFill, _gos_kGetPixel
.import _gos_kSetGfxColor, _gos_kGfxChar, _gos_kGfxString
.import _gos_kSpriteSheet, _gos_kSpriteFrame, _gos_kSpritePos, _gos_kSpriteCollide, _gos_kSpriteReg
.import _gos_kSpriteVPos, _gos_kSpriteVLook, _gos_kSpriteVHide, _gos_kSpriteVUpdate
.import _gos_kSidPlay, _gos_kIpcPost, _gos_kIpcPick, _gos_kMouseCall, _gos_kJoyCall, _gos_kOvInit, _gos_kOvChange


kPtr    = $F5
srcPtr  = $F9
kArg    = $4000
reuFsPtr    = $426A
reuFsRemain = $426D
reuFsName   = $4274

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
    jsr _gos_kStrlen
    ldx #0
    rts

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
    ldx #0
    rts

.export _kSyscall
_kSyscall:                          ; unsigned char kSyscall(unsigned char n)
    jsr _gos_kSyscall              ; the dispatcher returns A; X is preserved
    ldx #0                         ; promoted high byte of the unsigned char result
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
    ldx #0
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
    ldx #0
    rts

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
    ldx #0
    rts
kstrcmpYes:
    lda #1
    ldx #0
    rts

; --- a pointer in A/X and a byte on the stack --------------------------------
.export _kByteToHex
.import _gos_to_ascii
_kByteToHex:                        ; void __fastcall__ kByteToHex(unsigned char v, char *dest)
    sta kPtr
    stx kPtr+1
    jsr popa                        ; A = v
    jsr _gos_kByteToHex
    ldy #0
kbhConv:
    lda (kPtr),y                    ; screen-code digit -> ASCII
    jsr _gos_to_ascii
    sta (kPtr),y
    iny
    cpy #2
    bne kbhConv
    rts

.export _kByteToDec
.import _gos_to_ascii
_kByteToDec:                        ; unsigned char __fastcall__ kByteToDec(v, dest): Y -> A
    sta kPtr
    stx kPtr+1
    jsr popa                        ; A = v
    jsr _gos_kByteToDec             ; Y = digit count (not terminated)
    sty tmp1
    ldy #0
kbdConv:
    lda (kPtr),y
    jsr _gos_to_ascii
    sta (kPtr),y
    iny
    cpy tmp1
    bne kbdConv
    tya
    ldx #0
    rts

; --- three arguments: the pointer last (it rides in A/X), two bytes stacked ---
.export _kPrintGlyphAt
_kPrintGlyphAt:                     ; void __fastcall__ kPrintGlyphAt(col, row, glyph)
    sta srcPtr
    stx srcPtr+1
    jsr popa                        ; A = row (popa clobbers Y -- keep it on the stack)
    pha
    jsr popa                        ; A = col
    tax                             ; X = col
    pla
    tay                             ; Y = row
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

; --- unsigned char results: X is the promoted high byte, so zero it -----------
.export _kGetCursorOn
_kGetCursorOn:                      ; unsigned char __fastcall__ kGetCursorOn(void)
    jsr _gos_kGetCursorOn
    ldx #0
    rts

.export _kScanKeyboard
_kScanKeyboard:                     ; unsigned char __fastcall__ kScanKeyboard(void)
    jsr _gos_kScanKeyboard
    ldx #0
    rts

.export _kReadKey
_kReadKey:                          ; unsigned char __fastcall__ kReadKey(void)
    jsr _gos_kReadKey
    ldx #0
    rts

.export _kWaitKey
_kWaitKey:                          ; unsigned char __fastcall__ kWaitKey(void)
    jsr _gos_kWaitKey
    ldx #0
    rts

.export _kRandom
_kRandom:                           ; unsigned char __fastcall__ kRandom(void)
    jsr _gos_kRandom
    ldx #0
    rts

.export _kHexDigit
.import _gos_to_screen
_kHexDigit:                         ; unsigned char __fastcall__ kHexDigit(unsigned char c)
    jsr _gos_to_screen              ; ASCII -> screen code
    jsr _gos_kHexDigit
    ldx #0
    rts

.export _kNibbleToHex
.import _gos_to_ascii
_kNibbleToHex:                      ; unsigned char __fastcall__ kNibbleToHex(unsigned char n)
    jsr _gos_kNibbleToHex
    jsr _gos_to_ascii               ; screen code -> ASCII
    ldx #0
    rts

; ==========================================
;  Round 1 -- keyboard, screen, REU and the filesystem
; ==========================================

.export _kReadString
.import _gos_asc_inplace
_kReadString:                       ; int __fastcall__ kReadString(char *buf, unsigned char maxLen)
    sta tmp1                        ; maxLen (bit 7 selects the line-editor keys)
    ldy #$01
    jsr ldaxysp                     ; buf
    sta ptr3
    stx ptr3+1
    jsr incsp2
    lda ptr3
    sta kPtr
    lda ptr3+1
    sta kPtr+1
    lda tmp1
    tax
    jsr _gos_kReadString            ; Y = len, or C=1 with A = request code
    bcs krrReq
    tya
    pha                             ; park the length
    lda ptr3
    ldx ptr3+1
    jsr _gos_asc_inplace            ; screen codes -> ASCII
    pla
    ldx #0
    rts
krrReq:
    eor #$FF                        ; -(request code) - 1
    ldx #$FF
    rts

.export _kSkipSpaces
_kSkipSpaces:                       ; const char *kSkipSpaces(const char *s)
    sta kPtr
    stx kPtr+1
    jsr _gos_kSkipSpaces
    lda kPtr
    ldx kPtr+1
    rts

.export _kAllocBitmap
_kAllocBitmap:                      ; unsigned char __fastcall__ kAllocBitmap(mode, border, bg0, bg1, bg2)
    sta kArg+3                      ; bg2
    jsr popa
    sta kArg+2                      ; bg1
    jsr popa
    sta kArg+1                      ; bg0
    jsr popa
    sta kArg                        ; border
    jsr popa                        ; A = mode
    jsr _gos_kAllocBitmap
    lda #0
    rol a
    ldx #0
    rts

.export _kTakeScreenOwnership
_kTakeScreenOwnership:              ; unsigned char kTakeScreenOwnership(unsigned char slot)
    tax
    jsr _gos_kTakeScreenOwnership   ; C=1 no owned screen
    lda #0
    rol a
    ldx #0
    rts

.export _kSetGfxMode
_kSetGfxMode:                       ; unsigned char __fastcall__ kSetGfxMode(unsigned char mode)
    jsr _gos_kSetGfxMode            ; C=1 bad mode or no surface
    lda #0
    rol a
    ldx #0
    rts

.export _kSurfDisplayed
_kSurfDisplayed:                    ; unsigned char kSurfDisplayed(unsigned char slot)
    tax
    jsr _gos_kSurfDisplayed         ; C=1 displayed
    lda #0
    rol a
    ldx #0
    rts

; --- REU DMA ------------------------------------------------------------------
.export _kReuToC64
_kReuToC64:                         ; void __fastcall__ kReuToC64(dest, reuAddr, reuBank, len)
    sta kArg+3
    stx kArg+4                      ; length lo/hi
    jsr popa                        ; reuBank
    sta kArg+2
    ldy #$01
    jsr ldaxysp                     ; reuAddr
    sta kArg
    stx kArg+1
    jsr incsp2
    ldy #$01
    jsr ldaxysp                     ; dest
    sta kPtr
    stx kPtr+1
    jsr incsp2
    jmp _gos_kReuToC64

.export _kReuFromC64
_kReuFromC64:                       ; void __fastcall__ kReuFromC64(src, reuAddr, reuBank, len)
    sta kArg+3
    stx kArg+4
    jsr popa                        ; reuBank
    sta kArg+2
    ldy #$01
    jsr ldaxysp                     ; reuAddr
    sta kArg
    stx kArg+1
    jsr incsp2
    ldy #$01
    jsr ldaxysp                     ; src
    sta kPtr
    stx kPtr+1
    jsr incsp2
    jmp _gos_kReuFromC64

.export _kReuFillC64
_kReuFillC64:                       ; void __fastcall__ kReuFillC64(dest, value, len)
    sta kArg
    stx kArg+1                      ; length lo/hi
    jsr popa                        ; value
    pha
    ldy #$01
    jsr ldaxysp                     ; dest
    sta kPtr
    stx kPtr+1
    jsr incsp2
    pla
    jmp _gos_kReuFillC64

.export _kReuFillReu
_kReuFillReu:                       ; void __fastcall__ kReuFillReu(reuAddr, reuBank, value, len)
    sta kArg+3
    stx kArg+4                      ; length lo/hi
    jsr popa                        ; value
    pha
    jsr popa                        ; reuBank
    sta kArg+2
    ldy #$01
    jsr ldaxysp                     ; reuAddr
    sta kArg
    stx kArg+1
    jsr incsp2
    pla
    jmp _gos_kReuFillReu

; --- REU filesystem -----------------------------------------------------------
.export _kReuDirEntry
.import _gos_fs_ok
.import _gos_fs_fail
.import _gos_asc_inplace
_kReuDirEntry:                      ; unsigned char __fastcall__ kReuDirEntry(index, name, ent)
    sta ptr3
    stx ptr3+1                      ; gos_dir_entry *ent
    ldy #$01
    jsr ldaxysp                     ; name buffer
    sta kPtr
    stx kPtr+1
    jsr incsp2
    lda ptr3
    pha
    lda ptr3+1
    pha
    lda #$FF
    sta kArg+6
    ldy #$01
    jsr ldaxysp                     ; entry index (A=lo, X=hi)
    jsr incsp2
    jsr _gos_kReuDirEntry
    bcs krdeFail
    pla
    sta ptr3+1
    pla
    sta ptr3
    ldy #7
krdeCopy:
    lda kArg,y                      ; size, flags, 24-bit base, parent
    sta (ptr3),y
    dey
    bpl krdeCopy
    lda kPtr
    ldx kPtr+1
    jsr _gos_asc_inplace
    jmp _gos_fs_ok
krdeFail:
    pla
    pla
    jmp _gos_fs_fail

.export _kReuSave
.import _gos_fs_done
.import _gos_scr1
_kReuSave:                          ; unsigned char __fastcall__ kReuSave(name, start, end)
    sta kArg+2
    stx kArg+3                      ; end (exclusive)
    ldy #$01
    jsr ldaxysp                     ; start
    sta kPtr
    stx kPtr+1
    jsr incsp2
    ldy #$01
    jsr ldaxysp                     ; name
    jsr incsp2
    jsr _gos_scr1
    sta kArg
    stx kArg+1
    lda #$FF
    sta kArg+6
    jsr _gos_kReuSave
    jmp _gos_fs_done

.export _kReuLoad
.import _gos_scr1
.import _gos_err
_kReuLoad:                          ; unsigned char __fastcall__ kReuLoad(dest, name, size)
    pha
    txa
    pha                             ; park the size pointer
    ldy #$01
    jsr ldaxysp                     ; name
    jsr incsp2
    jsr _gos_scr1
    sta kArg
    stx kArg+1
    ldy #$01
    jsr ldaxysp                     ; dest
    sta kPtr
    stx kPtr+1
    jsr incsp2
    lda #$FF
    sta kArg+6
    jsr _gos_kReuLoad
    bcs krlFail
    pla
    sta ptr3+1
    pla
    sta ptr3
    ldy #0
    lda kArg+2
    sta (ptr3),y
    iny
    lda kArg+3
    sta (ptr3),y
    lda #0
    sta _gos_err
    ldx #0
    rts
krlFail:
    pla
    pla
    lda kArg+6
    sta _gos_err
    lda #1
    ldx #0
    rts

.export _kReuDelete
.import _gos_fs_done
.import _gos_scr1
_kReuDelete:                        ; unsigned char kReuDelete(const char *name)
    jsr _gos_scr1
    sta kArg
    stx kArg+1
    lda #$FF
    sta kArg+6
    jsr _gos_kReuDelete
    jmp _gos_fs_done

.export _kReuRename
.import _gos_fs_done
.import _gos_scr1
.import _gos_scr2
_kReuRename:                        ; unsigned char __fastcall__ kReuRename(oldName, newName)
    jsr _gos_scr2
    sta kArg+2
    stx kArg+3                      ; new name
    ldy #$01
    jsr ldaxysp                     ; old name
    jsr incsp2
    jsr _gos_scr1
    sta kArg
    stx kArg+1
    lda #$FF
    sta kArg+6
    jsr _gos_kReuRename
    jmp _gos_fs_done

.export _kReuCreate
.import _gos_fs_done
.import _gos_scr1
_kReuCreate:                        ; unsigned char __fastcall__ kReuCreate(name, size)
    sta kArg+2
    stx kArg+3                      ; size
    ldy #$01
    jsr ldaxysp                     ; name
    jsr incsp2
    jsr _gos_scr1
    sta kArg
    stx kArg+1
    lda #$FF
    sta kArg+6
    jsr _gos_kReuCreate
    jmp _gos_fs_done

.export _kReuOpen
.import _gos_fs_done
.import _gos_scr1
_kReuOpen:                          ; unsigned char __fastcall__ kReuOpen(name, rec)
    sta kPtr
    stx kPtr+1                      ; the 5-byte record buffer
    ldy #$01
    jsr ldaxysp                     ; name
    jsr incsp2
    jsr _gos_scr1
    sta kArg
    stx kArg+1
    lda #$FF
    sta kArg+6
    jsr _gos_kReuOpen
    jmp _gos_fs_done

.export _kDirOpenPath
.import _gos_fs_done
.import _gos_fs_fail
.import _gos_scrpath
_kDirOpenPath:                      ; unsigned char __fastcall__ kDirOpenPath(path, rec)
    sta kPtr
    stx kPtr+1                      ; the 5-byte record buffer
    ldy #$01
    jsr ldaxysp                     ; path
    jsr incsp2
    jsr _gos_scrpath
    bcs kdopBadPath
    sta kArg
    stx kArg+1
    lda #$FF
    sta kArg+6
    jsr _gos_kDirOpenPath
    jmp _gos_fs_done
kdopBadPath:
    lda #0
    sta kArg+6
    jmp _gos_fs_fail

.export _kDirResolve
.import _gos_fs_ok
.import _gos_fs_fail
.import _gos_scrpath
_kDirResolve:                       ; unsigned char __fastcall__ kDirResolve(path, slot*)
    sta ptr3
    stx ptr3+1                      ; unsigned *slot
    ldy #$01
    jsr ldaxysp                     ; path
    jsr incsp2
    jsr _gos_scrpath
    bcs kdrBadPath
    sta kArg
    stx kArg+1
    lda #$FF
    sta kArg+6
    jsr _gos_kDirResolve            ; C=0 ok, kArg+2/+3 slot
    bcs kdrFail
    ldy #0
    lda kArg+2
    sta (ptr3),y
    iny
    lda kArg+3
    sta (ptr3),y
    jmp _gos_fs_ok
kdrFail:
    jmp _gos_fs_fail
kdrBadPath:
    lda #0
    sta kArg+6
    jmp _gos_fs_fail

.export _kDirMkdir
.import _gos_fs_ok
.import _gos_fs_fail
.import _gos_scrpath
_kDirMkdir:                         ; unsigned char __fastcall__ kDirMkdir(path, slot*)
    sta ptr3
    stx ptr3+1
    ldy #$01
    jsr ldaxysp
    jsr incsp2
    jsr _gos_scrpath
    bcs kmkBadPath
    sta kArg
    stx kArg+1
    lda #$FF
    sta kArg+6
    jsr _gos_kDirMkdir
    bcs kmkFail
    ldy #0
    lda kArg+2
    sta (ptr3),y
    iny
    lda kArg+3
    sta (ptr3),y
    jmp _gos_fs_ok
kmkFail:
    jmp _gos_fs_fail
kmkBadPath:
    lda #0
    sta kArg+6
    jmp _gos_fs_fail

.export _kDirRmdir
.import _gos_fs_done
.import _gos_fs_fail
.import _gos_scrpath
_kDirRmdir:                         ; unsigned char __fastcall__ kDirRmdir(path)
    jsr _gos_scrpath
    bcs krbBadPath
    sta kArg
    stx kArg+1
    lda #$FF
    sta kArg+6
    jsr _gos_kDirRmdir
    jmp _gos_fs_done
krbBadPath:
    lda #0
    sta kArg+6
    jmp _gos_fs_fail

.export _kDirGetCwd
.import _gos_fs_ok
.import _gos_fs_fail
_kDirGetCwd:                        ; unsigned char __fastcall__ kDirGetCwd(slot*)
    sta ptr3
    stx ptr3+1
    lda #0
    sta kArg+6
    jsr _gos_kDirGetCwd
    bcs kgcFail
    ldy #0
    lda kArg+2
    sta (ptr3),y
    iny
    lda kArg+3
    sta (ptr3),y
    jmp _gos_fs_ok
kgcFail:
    jmp _gos_fs_fail

.export _kDirSetCwd
.import _gos_fs_done
.import _gos_fs_fail
.import _gos_scrpath
_kDirSetCwd:                        ; unsigned char __fastcall__ kDirSetCwd(path)
    jsr _gos_scrpath
    bcs kscBadPath
    sta kArg
    stx kArg+1
    lda #$FF
    sta kArg+6
    jsr _gos_kDirSetCwd
    jmp _gos_fs_done
kscBadPath:
    lda #0
    sta kArg+6
    jmp _gos_fs_fail

.export _kDirSplit
.import _gos_fs_ok
.import _gos_fs_fail
.import _gos_scrpath
.import _gos_asc_inplace
_kDirSplit:                         ; unsigned char __fastcall__ kDirSplit(path, parent*, leaf)
    sta ptr3
    stx ptr3+1                      ; leaf output buffer (>= 12 bytes)
    ldy #$01
    jsr ldaxysp                     ; parent* (second argument)
    sta tmp1
    stx tmp2
    jsr incsp2
    ldy #$01
    jsr ldaxysp                     ; path (first argument)
    jsr incsp2
    jsr _gos_scrpath
    bcs kdsBadPath
    sta kArg
    stx kArg+1
    lda #$FF
    sta kArg+6
    jsr _gos_kDirSplit
    bcs kdsFail
    ldy #0
    lda kArg+2
    sta (tmp1),y
    iny
    lda kArg+3
    sta (tmp1),y
    lda kArg+4
    ldx kArg+5
    jsr _gos_asc_inplace
    lda kArg+4
    sta srcPtr
    lda kArg+5
    sta srcPtr+1
    ldy #$00
kdsCopy:
    lda (srcPtr),y
    sta (ptr3),y
    beq kdsOk
    iny
    cpy #12
    bcc kdsCopy
kdsOk:
    jmp _gos_fs_ok
kdsFail:
    jmp _gos_fs_fail
kdsBadPath:
    lda #0
    sta kArg+6
    jmp _gos_fs_fail

.export _kDirCreatePath
.import _gos_fs_done
.import _gos_fs_fail
.import _gos_scrpath
_kDirCreatePath:                    ; unsigned char __fastcall__ kDirCreatePath(path, size, rec)
    sta kPtr
    stx kPtr+1                      ; record output buffer
    ldy #$01
    jsr ldaxysp                     ; size (second argument)
    sta kArg+2
    stx kArg+3
    jsr incsp2
    ldy #$01
    jsr ldaxysp                     ; path (first argument)
    jsr incsp2
    jsr _gos_scrpath
    bcs kcpBadPath
    sta kArg
    stx kArg+1
    lda #$FF
    sta kArg+6
    jsr _gos_kDirCreatePath
    jmp _gos_fs_done
kcpBadPath:
    lda #0
    sta kArg+6
    jmp _gos_fs_fail

.export _kDirRenamePath
.import _gos_fs_done
.import _gos_fs_fail
.import _gos_scrpath
.import _gos_scrpath2
_kDirRenamePath:                    ; unsigned char __fastcall__ kDirRenamePath(oldPath, newPath)
    jsr _gos_scrpath                ; newPath (last argument) -> buffer 1
    bcs krpBadPath
    sta kArg+2
    stx kArg+3
    ldy #$01
    jsr ldaxysp                     ; oldPath (first argument)
    jsr incsp2
    jsr _gos_scrpath2               ; oldPath -> buffer 2
    bcs krpBadPath
    sta kArg
    stx kArg+1
    lda #$FF
    sta kArg+6
    jsr _gos_kDirRenamePath
    jmp _gos_fs_done
krpBadPath:
    lda #0
    sta kArg+6
    jmp _gos_fs_fail

.export _kReuReadAt
.import _gos_fs_ok
.import _gos_fs_fail
_kReuReadAt:                        ; unsigned char __fastcall__ kReuReadAt(rec, pos, len, dest, actual)
    pha
    txa
    pha                             ; park the actual-bytes pointer
    ldy #$01
    jsr ldaxysp                     ; dest
    sta kPtr
    stx kPtr+1
    jsr incsp2
    ldy #$01
    jsr ldaxysp                     ; len
    sta kArg+6
    stx kArg+7
    jsr incsp2
    ldy #$01
    jsr ldaxysp                     ; pos
    sta kArg+2
    stx kArg+3
    jsr incsp2
    ldy #$01
    jsr ldaxysp                     ; rec
    sta kArg
    stx kArg+1
    jsr incsp2
    jsr _gos_kReuReadAt
    bcs krraFail
    pla
    sta ptr3+1
    pla
    sta ptr3
    ldy #0
    lda kArg+6
    sta (ptr3),y
    iny
    lda kArg+7
    sta (ptr3),y
    jmp _gos_fs_ok
krraFail:
    pla
    pla
    jmp _gos_fs_fail

.export _kReuWriteAt
.import _gos_fs_done
_kReuWriteAt:                       ; unsigned char __fastcall__ kReuWriteAt(rec, pos, len, src)
    sta kPtr
    stx kPtr+1                      ; src
    ldy #$01
    jsr ldaxysp                     ; len
    sta kArg+6
    stx kArg+7
    jsr incsp2
    ldy #$01
    jsr ldaxysp                     ; pos
    sta kArg+2
    stx kArg+3
    jsr incsp2
    ldy #$01
    jsr ldaxysp                     ; rec
    sta kArg
    stx kArg+1
    jsr incsp2
    jsr _gos_kReuWriteAt
    jmp _gos_fs_done

.export _kReuDirPageDma
_kReuDirPageDma:                    ; void __fastcall__ kReuDirPageDma(unsigned char page, unsigned char write)
    pha                             ; write direction
    jsr popa                        ; page
    tay
    pla
    lsr a                           ; C = write & 1
    tya                             ; A = page, C kept
    jmp _gos_kReuDirPageDma

.export _kReuCmpName
.import _gos_scr1
_kReuCmpName:                       ; unsigned char __fastcall__ kReuCmpName(offset, name)
    jsr _gos_scr1
    sta reuFsName
    stx reuFsName+1
    jsr popa                        ; entry offset in reuDirBuf
    tay
    jsr _gos_kReuCmpName            ; A = 0 match, 1 no match
    ldx #0
    rts

.export _kReuFindFile
.import _gos_scr1
.import _gos_err
_kReuFindFile:                      ; unsigned char __fastcall__ kReuFindFile(name, info)
    sta ptr3
    stx ptr3+1                      ; gos_file_info *info
    ldy #$01
    jsr ldaxysp                     ; name
    jsr incsp2
    jsr _gos_scr1
    sta kArg
    stx kArg+1
    jsr _gos_kReuFindFile           ; A=page, X=entry, Y=eoffset
    bcs kffFail
    sta tmp3
    stx tmp2
    sty tmp1
    ldy #0
    lda reuFsPtr
    sta (ptr3),y
    iny
    lda reuFsPtr+1
    sta (ptr3),y
    iny
    lda reuFsPtr+2
    sta (ptr3),y
    iny
    lda #0
    sta (ptr3),y
    iny
    lda reuFsRemain
    sta (ptr3),y
    iny
    lda reuFsRemain+1
    sta (ptr3),y
    iny
    lda tmp3
    sta (ptr3),y                    ; page
    iny
    lda tmp2
    sta (ptr3),y                    ; entry index
    iny
    lda tmp1
    sta (ptr3),y                    ; entry offset
    lda #0
    sta _gos_err
    ldx #0
    rts
kffFail:
    lda #$FF
    sta _gos_err
    lda #1
    ldx #0
    rts

.export _kReuDmaRange
_kReuDmaRange:                      ; void __fastcall__ kReuDmaRange(dest, unsigned long offset, len)
    sta kArg+6
    stx kArg+7                      ; length lo/hi
    php
    sei
    ldy #$01
    jsr ldaxysp                     ; low word of offset
    sta reuFsPtr
    stx reuFsPtr+1
    jsr incsp2
    ldy #$01
    jsr ldaxysp                     ; high word of offset
    sta reuFsPtr+2
    jsr incsp2
    ldy #$01
    jsr ldaxysp                     ; dest
    sta kPtr
    stx kPtr+1
    jsr incsp2
    jsr _gos_kReuDmaRange
    plp
    rts

.export _kDynLoad
.import _gos_dynbuf
_kDynLoad:                          ; int __fastcall__ kDynLoad(command, unsigned char ramPages)
    sta kArg+2                      ; dlRamPages
    ldy #$01
    jsr ldaxysp                     ; command
    jsr incsp2
    jsr _gos_dynbuf                  ; A/X = screen-coded "name\0args\0"
    sta kPtr
    stx kPtr+1
    jsr _gos_kDynLoad               ; C=0: X = child slot
    bcs kdlFail
    txa
    ldx #0
    rts
kdlFail:
    lda kArg
    eor #$FF                        ; -(error code) - 1
    ldx #$FF
    rts

.export _kFpCall
.import _gos_err
_kFpCall:                           ; unsigned __fastcall__ kFpCall(unsigned char opcode)
    jsr _gos_kFpCall                ; A = result/error code, C = status
    bcs kfpFail
    ldx #0
    pha
    lda #0
    sta _gos_err
    pla
    rts
kfpFail:
    ldx #1
    pha
    sta _gos_err
    pla
    rts

; ==========================================
;  Round 2 -- gfx, sprites, sprmult, sid, ipc,
;             overlay, mouse, joy
; ==========================================

; --- gfx ----------------------------------------------------------------------
.export _kPlot
_kPlot:                             ; void __fastcall__ kPlot(x, y, colour)
    sta tmp1                        ; colour
    jsr popa                        ; y
    sta tmp2
    ldy #$01
    jsr ldaxysp                     ; x
    sta ptr3
    stx ptr3+1
    jsr incsp2
    ldy tmp2                        ; Y = row
    ldx ptr3                        ; X = x lo
    lda ptr3+1
    lsr a                           ; C = x high bit
    lda tmp1                        ; A = colour (C kept)
    jmp _gos_kPlot

.export _kLine
_kLine:                             ; void __fastcall__ kLine(x1, y1, x2, y2, colour)
    sta tmp1
    php
    sei
    jsr popa                        ; y2
    sta kArg+6
    ldy #$01
    jsr ldaxysp                     ; x2
    sta kArg+4
    stx kArg+5
    jsr incsp2
    jsr popa                        ; y1
    sta kArg+2
    ldy #$01
    jsr ldaxysp                     ; x1
    sta kArg
    stx kArg+1
    jsr incsp2
    lda tmp1
    jsr _gos_kLine
    plp
    rts

.export _kBox
_kBox:                              ; void __fastcall__ kBox(x, y, width, height, colour)
    sta tmp1
    php
    sei
    jsr popa                        ; height
    sta kArg+6
    ldy #$01
    jsr ldaxysp                     ; width
    sta kArg+4
    stx kArg+5
    jsr incsp2
    jsr popa                        ; y
    sta kArg+2
    ldy #$01
    jsr ldaxysp                     ; x
    sta kArg
    stx kArg+1
    jsr incsp2
    lda tmp1
    jsr _gos_kBox
    plp
    rts

.export _kFillBox
_kFillBox:                          ; void __fastcall__ kFillBox(x, y, width, height, colour)
    sta tmp1
    php
    sei
    jsr popa                        ; height
    sta kArg+6
    ldy #$01
    jsr ldaxysp                     ; width
    sta kArg+4
    stx kArg+5
    jsr incsp2
    jsr popa                        ; y
    sta kArg+2
    ldy #$01
    jsr ldaxysp                     ; x
    sta kArg
    stx kArg+1
    jsr incsp2
    lda tmp1
    jsr _gos_kFillBox
    plp
    rts

.export _kCircle
_kCircle:                           ; void __fastcall__ kCircle(cx, cy, radius, colour)
    sta tmp1
    jsr popa                        ; radius
    sta kArg+3
    jsr popa                        ; cy
    sta kArg+2
    ldy #$01
    jsr ldaxysp                     ; cx
    sta kArg
    stx kArg+1
    jsr incsp2
    lda tmp1
    jmp _gos_kCircle

.export _kEllipse
_kEllipse:                          ; void __fastcall__ kEllipse(cx, cy, rx, ry, colour)
    sta tmp1
    php
    sei
    jsr popa                        ; ry
    sta kArg+4
    jsr popa                        ; rx
    sta kArg+3
    jsr popa                        ; cy
    sta kArg+2
    ldy #$01
    jsr ldaxysp                     ; cx
    sta kArg
    stx kArg+1
    jsr incsp2
    lda tmp1
    jsr _gos_kEllipse
    plp
    rts

.export _kFloodFill
_kFloodFill:                        ; void __fastcall__ kFloodFill(x, y, colour)
    sta tmp1
    jsr popa                        ; y
    sta kArg+2
    ldy #$01
    jsr ldaxysp                     ; x
    sta kArg
    stx kArg+1
    jsr incsp2
    lda tmp1
    jmp _gos_kFloodFill

.export _kGetPixel
_kGetPixel:                         ; int __fastcall__ kGetPixel(x, y)
    pha                             ; park y
    ldy #$01
    jsr ldaxysp                     ; x
    sta tmp2                        ; x lo
    stx tmp1                        ; x hi
    jsr incsp2
    pla
    tay                             ; Y = row
    ldx tmp2                        ; X = x lo
    lda tmp1
    lsr a                           ; C = x high bit
    jsr _gos_kGetPixel              ; C=1: no surface / off-screen
    bcs kgpBad
    ldx #0
    rts
kgpBad:
    lda #$FF
    ldx #$FF
    rts

.export _kSetGfxColor
_kSetGfxColor:                      ; void __fastcall__ kSetGfxColor(selector, value)
    pha                             ; value
    jsr popa                        ; selector
    tax
    pla
    jmp _gos_kSetGfxColor

.export _kGfxChar
.import _gos_to_screen
_kGfxChar:                          ; void __fastcall__ kGfxChar(x, y, ch, colour)
    sta tmp1                        ; colour
    jsr popa                        ; ch (ASCII)
    jsr _gos_to_screen
    sta tmp2                        ; screen code
    jsr popa                        ; y
    sta kArg+2
    ldy #$01
    jsr ldaxysp                     ; x
    sta kArg
    stx kArg+1
    jsr incsp2
    lda tmp1
    ldx tmp2
    jmp _gos_kGfxChar

.export _kGfxString
.import _gos_scr1
_kGfxString:                        ; void __fastcall__ kGfxString(x, y, s, colour)
    sta tmp1                        ; colour
    ldy #$01
    jsr ldaxysp                     ; string
    jsr incsp2
    jsr _gos_scr1
    sta kPtr
    stx kPtr+1
    jsr popa                        ; y
    sta kArg+2
    ldy #$01
    jsr ldaxysp                     ; x
    sta kArg
    stx kArg+1
    jsr incsp2
    lda tmp1
    jmp _gos_kGfxString

; --- sprites ------------------------------------------------------------------
.export _kSpriteSheet
.import _gos_scr1
_kSpriteSheet:                      ; unsigned char __fastcall__ kSpriteSheet(sprite, name)
    jsr _gos_scr1
    sta kPtr
    stx kPtr+1
    jsr popa                        ; sprite
    jsr _gos_kSpriteSheet
    lda #0
    rol a
    ldx #0
    rts

.export _kSpriteFrame
_kSpriteFrame:                      ; unsigned char __fastcall__ kSpriteFrame(sprite, frame)
    pha                             ; frame
    jsr popa                        ; sprite
    sta tmp2
    pla
    tax                             ; X = frame
    lda tmp2
    jsr _gos_kSpriteFrame
    lda #0
    rol a
    ldx #0
    rts

.export _kSpritePos
_kSpritePos:                        ; unsigned char __fastcall__ kSpritePos(sprite, x, y)
    pha                             ; y
    ldy #$01
    jsr ldaxysp                     ; x
    sta tmp2                        ; x lo
    stx tmp1                        ; x hi
    jsr incsp2
    jsr popa                        ; sprite
    tax                             ; X = sprite
    pla
    tay                             ; Y = y
    lda tmp1
    lsr a                           ; C = x high bit
    lda tmp2                        ; A = x lo
    jsr _gos_kSpritePos
    lda #0
    rol a
    ldx #0
    rts

.export _kSpriteCollide
_kSpriteCollide:                    ; unsigned char kSpriteCollide(unsigned int *masks)
    sta ptr3
    stx ptr3+1
    jsr _gos_kSpriteCollide         ; C=0: A=ss, X=bg
    bcs kscFail
    ldy #0
    sta (ptr3),y
    iny
    txa
    sta (ptr3),y
    lda #0
    ldx #0
    rts
kscFail:
    lda #1
    ldx #0
    rts

.export _kSpriteReg
_kSpriteReg:                        ; unsigned char __fastcall__ kSpriteReg(offset, value)
    pha                             ; value
    jsr popa                        ; offset
    tax
    pla
    jsr _gos_kSpriteReg
    lda #0
    rol a
    ldx #0
    rts

; --- sprmult ------------------------------------------------------------------
.export _kSpriteVPos
_kSpriteVPos:                       ; unsigned char __fastcall__ kSpriteVPos(vsprite, x, y)
    pha                             ; y
    ldy #$01
    jsr ldaxysp                     ; x
    sta tmp2
    stx tmp1
    jsr incsp2
    jsr popa                        ; vsprite
    tax                             ; X = vsprite
    pla
    tay                             ; Y = y
    lda tmp1
    lsr a                           ; C = x high bit
    lda tmp2                        ; A = x lo
    jsr _gos_kSpriteVPos
    lda #0
    rol a
    ldx #0
    rts

.export _kSpriteVLook
_kSpriteVLook:                      ; unsigned char __fastcall__ kSpriteVLook(vsprite, colour, image)
    pha                             ; image
    jsr popa                        ; colour
    tax                             ; X = colour
    jsr popa                        ; vsprite
    sta tmp1
    pla                             ; image
    tay                             ; Y = image
    lda tmp1                        ; A = vsprite
    jsr _gos_kSpriteVLook
    lda #0
    rol a
    ldx #0
    rts

.export _kSpriteVHide
_kSpriteVHide:                      ; unsigned char __fastcall__ kSpriteVHide(vsprite)
    jsr _gos_kSpriteVHide
    lda #0
    rol a
    ldx #0
    rts

.export _kSpriteVUpdate
_kSpriteVUpdate:                    ; unsigned char kSpriteVUpdate(void *hook)
    sta kPtr
    stx kPtr+1
    jsr _gos_kSpriteVUpdate
    lda #0
    rol a
    ldx #0
    rts

; --- sid ----------------------------------------------------------------------
.export _kSidPlay
_kSidPlay:                          ; unsigned char kSidPlay(const gos_sid_play *cfg)
    sta ptr3
    stx ptr3+1
    ldy #0
    lda (ptr3),y
    sta kPtr
    iny
    lda (ptr3),y
    sta kPtr+1
    ldy #2
kspCopy:
    lda (ptr3),y
    sta kArg-2,y
    iny
    cpy #10
    bne kspCopy
    ldy #10
    lda (ptr3),y                    ; mode
    jsr _gos_kSidPlay
    lda #0
    rol a
    ldx #0
    rts

; --- ipc ----------------------------------------------------------------------
.export _kIpcPost
_kIpcPost:                          ; unsigned char __fastcall__ kIpcPost(channel, value, src)
    sta kPtr
    stx kPtr+1
    jsr popa                        ; value / length
    pha
    jsr popa                        ; channel
    tax                             ; X = channel
    pla
    jsr _gos_kIpcPost
    lda #0
    rol a
    ldx #0
    rts

.export _kIpcPick
_kIpcPick:                          ; int __fastcall__ kIpcPick(channel, dest)
    sta kPtr
    stx kPtr+1
    jsr popa                        ; channel
    tax
    jsr _gos_kIpcPick               ; C=0: A=byte/length
    bcs kipEmpty
    ldx #0
    rts
kipEmpty:
    lda #$FF
    ldx #$FF
    rts

; --- overlay ------------------------------------------------------------------
.export _kOvInit
_kOvInit:                           ; unsigned char kOvInit(void *block)
    pha                             ; block low
    txa                             ; A = block high
    tay                             ; Y = block high
    pla                             ; A = block low
    tax                             ; X = block low
    jsr _gos_kOvInit
    lda #0
    rol a
    ldx #0
    rts

.export _kOvChange
.import _gos_err
_kOvChange:                         ; unsigned char __fastcall__ kOvChange(overlay, block)
    pha                             ; block low
    txa
    pha                             ; block high
    jsr popa                        ; overlay
    sta tmp1
    pla
    tay                             ; Y = block high
    pla
    tax                             ; X = block low
    lda tmp1                        ; A = overlay
    jsr _gos_kOvChange              ; C=1: A = error code
    bcs kocFail
    lda #0
    sta _gos_err
    ldx #0
    rts
kocFail:
    sta _gos_err
    lda #1
    ldx #0
    rts

; --- mouse --------------------------------------------------------------------
.export _kMouseCall
_kMouseCall:                        ; int __fastcall__ kMouseCall(opcode, gos_mouse *m)
    sta ptr3
    stx ptr3+1
    jsr popa                        ; opcode
    sta tmp1
    jsr _gos_kMouseCall             ; C=0: A=buttons, kArg+0..3 for READ
    bcs kmcFail
    sta tmp2                        ; buttons
    ldy tmp1
    bne kmcOk0
    ldy #0
kmcCopy:
    lda kArg,y
    sta (ptr3),y
    iny
    cpy #4
    bne kmcCopy
    lda tmp2
    ldx #0
    rts
kmcOk0:
    lda #0
    ldx #0
    rts
kmcFail:
    lda #$FF
    ldx #$FF
    rts

; --- joy ----------------------------------------------------------------------
.export _kJoyCall
_kJoyCall:                          ; int __fastcall__ kJoyCall(opcode, port)
    tax                             ; X = port
    jsr popa                        ; opcode
    jsr _gos_kJoyCall               ; A = bits, C = status
    bcs kjyFail
    ldx #0
    rts
kjyFail:
    lda #$FF
    ldx #$FF
    rts
