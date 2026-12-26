; ==========================================
;  sprintf.s -- the C runtime's buffer formatters
; ==========================================
;  Hand-written 6502 formatter for sprintf, snprintf, vsprintf and
;  vsnprintf. It uses the same parser as printf.s but writes bytes directly
;  to the destination buffer. The formatter state lives in fmtvars.s so a
;  task linking both objects pays for one copy.
;
;  Variadic cdecl: on entry Y is the bytes pushed for the call and sp (cc65's
;  C stack pointer) points at the lowest address (the last-pushed argument).
;  For sprintf the format word is at sp + Y - 4; for snprintf it is at
;  sp + Y - 6. For the v* entries the format is at sp, ap arrives in A/X and
;  the fixed stack arguments are cleaned by the callee.
;
;  Format: %d %i %u %o %x %X %c %s %p %n %%, flags - + space 0 #, width and
;  precision (digits or *), and the l modifier. Width and precision are 8-bit
;  (saturating at 255).

.import _gos_directerrno
.ifdef FLOAT_PRINTF
.import _gosf_ftoa
.endif
.importzp sp, ptr1, ptr2, ptr3, ptr4, tmp1, tmp2, tmp3, tmp4
.importzp pfY, pfCount, pfPadZ, pfWPad, pfSign, pfPfxLen, pfPfx
.importzp pfVal, pfBuf, pfBase, pfRem, pfLower, pfIdx, pfLen2, pfTotal

.export _sprintf, _snprintf, _vsprintf, _vsnprintf

; hot state in cc65's zero-page scratch
pfFl    = tmp1
pfW     = tmp2
pfP     = tmp3
pfLen   = tmp4
pfTmp   = ptr4
pfCh    = ptr4+1

F_LEFT  = $01
F_PLUS  = $02
F_SPACE = $04
F_ZERO  = $08
F_HASH  = $10
F_LONG  = $20

.segment "ZEROPAGE"
sfBuf:      .res 2
sfLeft:     .res 2
sfTerm:     .res 1

.segment "CODE"
.ifdef FLOAT_PRINTF
.segment "BSS"
sprintfSv: .res 12
.segment "CODE"
.endif

; --- A = byte: count it and write it while the buffer has room ----------------
pfPutA:
    inc pfCount
    bne pfPutNoCarry
    inc pfCount+1
pfPutNoCarry:
    ldy sfLeft
    bne pfPutRoom
    ldy sfLeft+1
    beq pfPutDone
pfPutRoom:
    ldy #0
    sta (sfBuf),y
    inc sfBuf
    bne pfPutIncDone
    inc sfBuf+1
pfPutIncDone:
    lda sfLeft
    bne pfPutDecLow
    dec sfLeft+1
pfPutDecLow:
    dec sfLeft
pfPutDone:
    rts

; --- advance the format cursor (A unchanged) ----------------------------------
pfAdv:
    inc ptr1
    bne pfAdvDone
    inc ptr1+1
pfAdvDone:
    rts

; --- pfCh = char repeated pfTmp times -----------------------------------------
pfRepeat:
    lda pfTmp
    beq pfRepDone
    dec pfTmp
    lda pfCh
    jsr pfPutA
    jmp pfRepeat
pfRepDone:
    rts

; --- A = count, X = char: repeat it -------------------------------------------
pfPad:
    stx pfCh
    sta pfTmp
    jmp pfRepeat

; --- fetch an argument: A = size; ptr3 = its address, ptr2 advanced -----------
pfGetArg:
    sta pfTmp
    lda ptr2
    sec
    sbc pfTmp
    sta ptr2
    sta ptr3
    bcs pfGaDone
    dec ptr2+1
    dec ptr3+1
pfGaDone:
    lda ptr2+1
    sta ptr3+1
    rts

; --- A = size: load that many bytes into pfVal (high bytes zero) --------------
pfLoadN:
    jsr pfGetArg
    lda #0
    sta pfVal
    sta pfVal+1
    sta pfVal+2
    sta pfVal+3
    ldy pfTmp
pfLnCopy:
    dey
    lda (ptr3),y
    sta a:pfVal,y
    tya
    bne pfLnCopy
    rts

pfLoad16:
    lda #2
    jmp pfLoadN

pfLoad32:
    lda #4
    jmp pfLoadN

pfLoadU:
    lda pfFl
    and #F_LONG
    beq pfLoad16
    jmp pfLoad32


pfNeg32:
    lda pfVal
    eor #$FF
    clc
    adc #1
    sta pfVal
    lda pfVal+1
    eor #$FF
    adc #0
    sta pfVal+1
    lda pfVal+2
    eor #$FF
    adc #0
    sta pfVal+2
    lda pfVal+3
    eor #$FF
    adc #0
    sta pfVal+3
    rts

; --- 32-bit pfVal / pfBase -> pfVal = quotient, pfRem = remainder -------------
pfDivBase:
    lda #0
    sta pfRem
    ldx #32
pfDbLoop:
    asl pfVal
    rol pfVal+1
    rol pfVal+2
    rol pfVal+3
    lda pfRem
    rol a
    sta pfRem
    cmp pfBase
    bcc pfDbNoSub
    sec
    sbc pfBase
    sta pfRem
    inc pfVal
pfDbNoSub:
    dex
    bne pfDbLoop
    rts

; --- A = base: convert pfVal to digits in pfBuf (least significant first) -----
pfConvNum:
    sta pfBase
    lda #0
    sta pfLen
pfCvLoop:
    lda pfVal
    ora pfVal+1
    ora pfVal+2
    ora pfVal+3
    beq pfCvDone
    jsr pfDivBase
    ldy pfLen
    lda pfRem
    cmp #10
    bcc pfCvDig
    clc
    adc #('A'-10)
    ldx pfLower
    beq pfCvStore
    ora #$20
    jmp pfCvStore
pfCvDig:
    ora #$30
pfCvStore:
    sta pfBuf,y
    inc pfLen
    jmp pfCvLoop
pfCvDone:
    rts

; --- print the converted number with sign, prefix, precision and width --------
pfNumTail:
    lda #0
    sta pfPadZ
    lda pfP
    cmp #$FF
    beq pfNtNoPrec
    sec
    sbc pfLen
    bcs pfNtHavePrec
    lda #0
pfNtHavePrec:
    sta pfPadZ
    jmp pfNtPrecDone
pfNtNoPrec:
    lda pfLen
    bne pfNtPrecDone
    lda #'0'
    sta pfBuf
    inc pfLen
pfNtPrecDone:
    lda pfBase
    cmp #8
    bne pfNtNotOct
    lda pfFl
    and #F_HASH
    beq pfNtNotOct
    lda pfLen
    bne pfNtOctLen
    lda #'0'
    sta pfBuf
    lda #1
    sta pfLen
    jmp pfNtNotOct
pfNtOctLen:
    ldy pfLen
    dey
    lda pfBuf,y
    cmp #'0'
    beq pfNtNotOct
    lda pfPadZ
    bne pfNtNotOct
    inc pfPadZ
pfNtNotOct:
    lda pfLen
    clc
    adc pfPadZ
    bcs pfNtTotMax
    ldx pfSign
    beq pfNtNoSgn
    clc
    adc #1
    bcs pfNtTotMax
pfNtNoSgn:
    clc
    adc pfPfxLen
    bcs pfNtTotMax
    jmp pfNtTotOk
pfNtTotMax:
    lda #255
pfNtTotOk:
    sta pfTotal
    lda pfW
    sec
    sbc pfTotal
    bcs pfNtWOk
    lda #0
pfNtWOk:
    sta pfWPad
    lda #0
    sta pfIdx
    lda pfFl
    and #(F_LEFT | F_ZERO)
    cmp #F_ZERO
    bne pfNtPadSp
    lda pfP
    cmp #$FF
    bne pfNtPadSp
    inc pfIdx
pfNtPadSp:
    lda pfFl
    and #F_LEFT
    bne pfNtNoLead
    lda pfIdx
    bne pfNtNoLead
    lda pfWPad
    ldx #' '
    jsr pfPad
pfNtNoLead:
    lda pfSign
    beq pfNtNoSign2
    jsr pfPutA
pfNtNoSign2:
    lda pfPfxLen
    beq pfNtNoPfx
    lda pfPfx
    jsr pfPutA
    lda pfPfxLen
    cmp #2
    bne pfNtNoPfx
    lda pfPfx+1
    jsr pfPutA
pfNtNoPfx:
    lda pfIdx
    beq pfNtNoZpad
    lda pfWPad
    ldx #'0'
    jsr pfPad
pfNtNoZpad:
    lda pfPadZ
    ldx #'0'
    jsr pfPad
    lda pfLen
    beq pfNtNoDigits
    sta pfIdx
pfNtDigLoop:
    dec pfIdx
    ldy pfIdx
    lda pfBuf,y
    jsr pfPutA
    lda pfIdx
    bne pfNtDigLoop
pfNtNoDigits:
    lda pfFl
    and #F_LEFT
    beq pfNtDone
    lda pfWPad
    ldx #' '
    jsr pfPad
pfNtDone:
    jmp pfLoop


; --- parse decimal digits at ptr1 -> A = value (saturating 255), ptr1 advanced ----
pfParseNum:
    lda #0
    sta pfTmp
pfPnLoop:
    ldy #0
    lda (ptr1),y
    cmp #'0'
    bcc pfPnDone
    cmp #':'
    bcs pfPnDone
    sec
    sbc #'0'
    sta pfIdx
    lda pfTmp
    cmp #26
    bcs pfPnSat
    asl a
    sta pfLen2
    asl a
    asl a
    clc
    adc pfLen2
    bcs pfPnSat
    clc
    adc pfIdx
    bcs pfPnSat
    sta pfTmp
    jmp pfPnNext
pfPnSat:
    lda #255
    sta pfTmp
pfPnNext:
    jsr pfAdv
    jmp pfPnLoop
pfPnDone:
    lda pfTmp
    rts

; ==========================================
;  Buffer formatter entries
; ==========================================
.proc _sprintf
    sty pfY
    lda sp
    clc
    adc pfY
    sta ptr2
    lda sp+1
    adc #0
    sta ptr2+1
    sec
    lda ptr2
    sbc #4
    sta ptr2
    bcs sfSpOk
    dec ptr2+1
sfSpOk:
    ldy #1
    lda (ptr2),y
    sta ptr1+1
    ldy #0
    lda (ptr2),y
    sta ptr1
    ldy #3
    lda (ptr2),y
    sta sfBuf+1
    ldy #2
    lda (ptr2),y
    sta sfBuf
    lda sfBuf
    ora sfBuf+1
    bne sfSpBufOk
    jmp sfErrInval
sfSpBufOk:
    lda #$FE
    sta sfLeft
    lda #$7F
    sta sfLeft+1
    lda #1
    sta sfTerm
    jmp sfGo

.endproc

.proc _snprintf
    sty pfY
    lda sp
    clc
    adc pfY
    sta ptr2
    lda sp+1
    adc #0
    sta ptr2+1
    sec
    lda ptr2
    sbc #6
    sta ptr2
    bcs sfSnOk
    dec ptr2+1
sfSnOk:
    ldy #2
    lda (ptr2),y
    sta sfLeft
    ldy #3
    lda (ptr2),y
    sta sfLeft+1
    bpl sfSnSizeOk
    jmp sfErrRange
sfSnSizeOk:
    lda sfLeft
    ora sfLeft+1
    beq sfSnZero
    ldy #4
    lda (ptr2),y
    sta sfBuf
    ldy #5
    lda (ptr2),y
    sta sfBuf+1
    lda sfBuf
    ora sfBuf+1
    bne sfSnBufOk
    jmp sfErrInval
sfSnBufOk:
    lda sfLeft
    bne sfSnRoomLow
    dec sfLeft+1
sfSnRoomLow:
    dec sfLeft
    lda #1
    sta sfTerm
    jmp sfSnFmt
sfSnZero:
    lda #0
    sta sfTerm
    sta sfBuf
    sta sfBuf+1
sfSnFmt:
    ldy #1
    lda (ptr2),y
    sta ptr1+1
    ldy #0
    lda (ptr2),y
    sta ptr1
    jmp sfGo

.endproc

.proc _vsprintf
    sta ptr2
    stx ptr2+1
    lda #4
    sta pfY
    ldy #1
    lda (sp),y
    sta ptr1+1
    ldy #0
    lda (sp),y
    sta ptr1
    ldy #3
    lda (sp),y
    sta sfBuf+1
    ldy #2
    lda (sp),y
    sta sfBuf
    lda sfBuf
    ora sfBuf+1
    bne sfVsOk
    jmp sfErrInval
sfVsOk:
    lda #$FE
    sta sfLeft
    lda #$7F
    sta sfLeft+1
    lda #1
    sta sfTerm
    jmp sfGo

.endproc

.proc _vsnprintf
    sta ptr2
    stx ptr2+1
    lda #6
    sta pfY
    ldy #3
    lda (sp),y
    sta sfLeft+1
    ldy #2
    lda (sp),y
    sta sfLeft
    lda sfLeft+1
    bpl sfVsnPos
    jmp sfErrRange
sfVsnPos:
    lda sfLeft
    ora sfLeft+1
    beq sfVsnZero
    ldy #4
    lda (sp),y
    sta sfBuf
    ldy #5
    lda (sp),y
    sta sfBuf+1
    lda sfBuf
    ora sfBuf+1
    bne sfVsnBufOk
    jmp sfErrInval
sfVsnBufOk:
    lda sfLeft
    bne sfVsnRoomLow
    dec sfLeft+1
sfVsnRoomLow:
    dec sfLeft
    lda #1
    sta sfTerm
    jmp sfVsnFmt
sfVsnZero:
    lda #0
    sta sfTerm
    sta sfBuf
    sta sfBuf+1
sfVsnFmt:
    ldy #1
    lda (sp),y
    sta ptr1+1
    ldy #0
    lda (sp),y
    sta ptr1
    jmp sfGo
.endproc

sfErrRange:
    lda #15
    bne sfErrGo
sfErrInval:
    lda #7
sfErrGo:
    sta tmp1
    jsr sfCleanup
    lda tmp1
    jmp _gos_directerrno

sfCleanup:
    lda sp
    clc
    adc pfY
    sta sp
    lda sp+1
    adc #0
    sta sp+1
    rts

sfGo:
    lda #0
    sta pfCount
    sta pfCount+1
pfLoop:
    ldy #0
    lda (ptr1),y
    bne pfLoopGo
    jmp pfEnd
pfLoopGo:
    jsr pfAdv
    cmp #'%'
    bne pfLoopOut
    jmp pfConv
pfLoopOut:
    jsr pfPutA
    jmp pfLoop
pfEnd:
    lda sfTerm
    beq pfEndNoTerm
    ldy #0
    lda #0
    sta (sfBuf),y
pfEndNoTerm:
    jsr sfCleanup
    lda pfCount
    ldx pfCount+1
    rts

pfConv:
    lda #0
    sta pfFl
    sta pfW
    sta pfSign
    sta pfPfxLen
    sta pfLower
    lda #$FF
    sta pfP
pfFlags:
    ldy #0
    lda (ptr1),y
    beq pfFlEndJ
    ldx #0
pfFlLoop:
    cmp pfFlagTbl,x
    beq pfFlagHit
    inx
    inx
    ldy pfFlagTbl,x
    bne pfFlLoop
    jmp pfWidth
pfFlagHit:
    lda pfFlagTbl+1,x
    ora pfFl
    sta pfFl
    jsr pfAdv
    jmp pfFlags
pfFlEndJ:
    jmp pfEnd


pfWidth:
    ldy #0
    lda (ptr1),y
    beq pfFlEndJ
    cmp #'*'
    bne pfW1
    jsr pfAdv
    jsr pfLoad16
    lda pfVal+1
    bpl pfWStarPos
    lda pfFl
    ora #F_LEFT
    sta pfFl
    lda #0
    sec
    sbc pfVal
    sta pfW
    jmp pfWidthDone
pfWStarPos:
    lda pfVal
    sta pfW
    jmp pfWidthDone
pfW1:
    cmp #'0'
    bcc pfWidthDone
    cmp #':'
    bcs pfWidthDone
    jsr pfParseNum
    sta pfW
pfWidthDone:
    ldy #0
    lda (ptr1),y
    cmp #'.'
    beq pfDotGo
    jmp pfLenMod
pfDotGo:
    jsr pfAdv
    lda #0
    sta pfP
    ldy #0
    lda (ptr1),y
    cmp #'*'
    bne pfP1
    jsr pfAdv
    jsr pfLoad16
    lda pfVal+1
    bpl pfPStarPos
    lda #$FF
    sta pfP
    jmp pfLenMod
pfPStarPos:
    lda pfVal
    sta pfP
    jmp pfLenMod
pfP1:
    cmp #'0'
    bcc pfLenMod
    cmp #':'
    bcs pfLenMod
    jsr pfParseNum
    sta pfP
pfLenMod:
    ldy #0
    lda (ptr1),y
    cmp #'l'
    bne pfSpec
    lda pfFl
    ora #F_LONG
    sta pfFl
    jsr pfAdv
pfSpec:
    ldy #0
    lda (ptr1),y
    bne pfSpecGo
    jmp pfEnd
pfSpecGo:
    jsr pfAdv
    ldx #0
pfSpLoop:
    cmp pfSpecTbl,x
    beq pfSpHit
    inx
    inx
    inx
    ldy pfSpecTbl,x
    bne pfSpLoop
    jsr pfPutA
    jmp pfLoop
pfSpHit:
    lda pfSpecTbl+1,x
    sta ptr3
    lda pfSpecTbl+2,x
    sta ptr3+1
    jmp (ptr3)


pfSpecPct:
    lda #'%'
    jsr pfPutA
    jmp pfLoop

pfSpecN:
    jsr pfLoad16
    ldy #0
    lda pfCount
    sta (pfVal),y
    iny
    lda pfCount+1
    sta (pfVal),y
    jmp pfLoop

pfSpecC:
    jsr pfLoad16
    lda pfFl
    and #F_LEFT
    bne pfCPrint
    lda pfW
    beq pfCPrint
    sec
    sbc #1
    ldx #' '
    jsr pfPad
pfCPrint:
    lda pfVal
    jsr pfPutA
    lda pfFl
    and #F_LEFT
    beq pfCDone
    lda pfW
    beq pfCDone
    sec
    sbc #1
    ldx #' '
    jsr pfPad
pfCDone:
    jmp pfLoop

pfSpecS:
    jsr pfLoad16
    ldy #0
pfSLoop:
    lda (pfVal),y
    beq pfSDone
    cpy pfP
    beq pfSDone
    iny
    bne pfSLoop
pfSDone:
    sty pfLen2
    lda pfFl
    and #F_LEFT
    bne pfSPrint
    lda pfW
    sec
    sbc pfLen2
    bcc pfSPrint
    beq pfSPrint
    ldx #' '
    jsr pfPad
pfSPrint:
    lda pfLen2
    sta pfIdx
    beq pfSAfter
pfSPrintLoop:
    ldy #0
    lda (pfVal),y
    jsr pfPutA
    inc pfVal
    bne pfSin1
    inc pfVal+1
pfSin1:
    dec pfIdx
    bne pfSPrintLoop
pfSAfter:
    lda pfFl
    and #F_LEFT
    beq pfSDone2
    lda pfW
    sec
    sbc pfLen2
    bcc pfSDone2
    beq pfSDone2
    ldx #' '
    jsr pfPad
pfSDone2:
    jmp pfLoop

; --- A = base: shared tail for every numeric conversion ------------------------
; The caller has set pfSign and pfLower; pfConvNum stores the base.
pfNumGo:
    jsr pfConvNum
    jmp pfNumTail

pfSpecD:
    jsr pfLoadU
    lda pfFl
    and #F_LONG
    bne pfDSigned
    lda pfVal+1
    bpl pfDSignFlags
    lda #$FF
    sta pfVal+2
    sta pfVal+3
    jmp pfDNeg
pfDSigned:
    lda pfVal+3
    bpl pfDSignFlags
pfDNeg:
    jsr pfNeg32
    lda #'-'
    sta pfSign
    jmp pfDConv
pfDSignFlags:
    lda pfFl
    and #F_PLUS
    beq pfDSpace
    lda #'+'
    sta pfSign
    jmp pfDConv
pfDSpace:
    lda pfFl
    and #F_SPACE
    beq pfDConv
    lda #' '
    sta pfSign
pfDConv:
    lda #0
    sta pfLower
    lda #10
    jmp pfNumGo

pfSpecU:
    jsr pfLoadU
    lda #0
    sta pfLower
    sta pfSign
    lda #10
    jmp pfNumGo

pfSpecO:
    jsr pfLoadU
    lda #0
    sta pfLower
    sta pfSign
    lda #8
    jmp pfNumGo

pfSpecX:
    jsr pfLoadU
    lda #0
    sta pfSign
    lda #1
    sta pfLower
    jmp pfHexGo

pfSpecXU:
    jsr pfLoadU
    lda #0
    sta pfLower
    sta pfSign
pfHexGo:
    lda pfFl
    and #F_HASH
    beq pfSHexNoPfx
    lda pfVal
    ora pfVal+1
    ora pfVal+2
    ora pfVal+3
    beq pfSHexNoPfx
    lda #'0'
    sta pfPfx
    lda pfLower
    beq pfSHexUpper
    lda #'x'
    jmp pfSHexSet
pfSHexUpper:
    lda #'X'
pfSHexSet:
    sta pfPfx+1
    lda #2
    sta pfPfxLen
pfSHexNoPfx:
    lda #16
    jmp pfNumGo

pfSpecP:
    jsr pfLoad16
    lda #0
    sta pfSign
    lda #1
    sta pfLower
    lda #'0'
    sta pfPfx
    lda #'x'
    sta pfPfx+1
    lda #2
    sta pfPfxLen
    lda pfP
    cmp #$FF
    bne pfPHavePrec
    lda #4
    sta pfP
pfPHavePrec:
    lda #16
    jmp pfNumGo

.ifdef FLOAT_PRINTF
; %f: native 4-byte float formatted by the task-local gosf_ftoa helper.
pfSpecF:
    jsr pfLoad32
    lda pfVal
    beq @pos
    lda pfVal+1
    bpl @pos
    lda #'-'
    sta pfSign
    lda pfVal+1
    and #$7F
    sta pfVal+1
    jmp @signDone
@pos:
    lda pfFl
    and #F_PLUS
    beq @space
    lda #'+'
    sta pfSign
    jmp @signDone
@space:
    lda pfFl
    and #F_SPACE
    beq @signDone
    lda #' '
    sta pfSign
@signDone:
    lda pfP
    cmp #$FF
    bne @prec
    lda #6
@prec:
    sta pfLower
    lda sp
    sec
    sbc #4
    sta sp
    bcs @pushDone
    dec sp+1
@pushDone:
    ldy #0
    lda pfVal
    sta (sp),y
    iny
    lda pfVal+1
    sta (sp),y
    iny
    lda pfVal+2
    sta (sp),y
    iny
    lda pfVal+3
    sta (sp),y
    lda ptr1
    sta sprintfSv+0
    lda ptr1+1
    sta sprintfSv+1
    lda ptr2
    sta sprintfSv+2
    lda ptr2+1
    sta sprintfSv+3
    lda ptr3
    sta sprintfSv+4
    lda ptr3+1
    sta sprintfSv+5
    lda ptr4
    sta sprintfSv+6
    lda ptr4+1
    sta sprintfSv+7
    lda tmp1
    sta sprintfSv+8
    lda tmp2
    sta sprintfSv+9
    lda tmp3
    sta sprintfSv+10
    lda tmp4
    sta sprintfSv+11
    lda pfLower
    jsr _gosf_ftoa
    sta pfVal
    stx pfVal+1
    lda sprintfSv+0
    sta ptr1
    lda sprintfSv+1
    sta ptr1+1
    lda sprintfSv+2
    sta ptr2
    lda sprintfSv+3
    sta ptr2+1
    lda sprintfSv+4
    sta ptr3
    lda sprintfSv+5
    sta ptr3+1
    lda sprintfSv+6
    sta ptr4
    lda sprintfSv+7
    sta ptr4+1
    lda sprintfSv+8
    sta tmp1
    lda sprintfSv+9
    sta tmp2
    lda sprintfSv+10
    sta tmp3
    lda sprintfSv+11
    sta tmp4
    lda pfVal
    ldx pfVal+1
    ldy #0
@lenLoop:
    lda (pfVal),y
    beq @lenDone
    iny
    bne @lenLoop
@lenDone:
    sty pfLen
    lda pfLen
    ldx pfSign
    beq @noSignCount
    clc
    adc #1
@noSignCount:
    sta pfTotal
    lda pfW
    sec
    sbc pfTotal
    bcs @padOk
    lda #0
@padOk:
    sta pfWPad
    lda pfFl
    and #F_LEFT
    bne @printSign
    lda pfFl
    and #F_ZERO
    beq @spaceLead
    lda pfSign
    beq @zeroPad
    jsr pfPutA
    lda #0
    sta pfSign
@zeroPad:
    lda pfWPad
    ldx #'0'
    jsr pfPad
    jmp @printDigits
@spaceLead:
    lda pfWPad
    ldx #' '
    jsr pfPad
@printSign:
    lda pfSign
    beq @printDigits
    jsr pfPutA
    lda #0
    sta pfSign
@printDigits:
    ldy #0
    lda (pfVal),y
    beq @afterDigits
    jsr pfPutA
    inc pfVal
    bne @pdNoCarry
    inc pfVal+1
@pdNoCarry:
    jmp @printDigits
@afterDigits:
    lda pfFl
    and #F_LEFT
    beq @fDone
    lda pfWPad
    ldx #' '
    jsr pfPad
@fDone:
    jmp pfLoop
.endif

pfFlagTbl:
    .byte '-', F_LEFT
    .byte '+', F_PLUS
    .byte ' ', F_SPACE
    .byte '0', F_ZERO
    .byte '#', F_HASH
    .byte 0

pfSpecTbl:
.ifdef FLOAT_PRINTF
    .byte 'f', <pfSpecF, >pfSpecF
.endif
    .byte 'c', <pfSpecC, >pfSpecC
    .byte 's', <pfSpecS, >pfSpecS
    .byte 'd', <pfSpecD, >pfSpecD
    .byte 'i', <pfSpecD, >pfSpecD
    .byte 'u', <pfSpecU, >pfSpecU
    .byte 'o', <pfSpecO, >pfSpecO
    .byte 'x', <pfSpecX, >pfSpecX
    .byte 'X', <pfSpecXU, >pfSpecXU
    .byte 'p', <pfSpecP, >pfSpecP
    .byte '%', <pfSpecPct, >pfSpecPct
    .byte 'n', <pfSpecN, >pfSpecN
    .byte 0
