// ==========================================
//  ovltest.inc -- body of the "ovltest" command
// ==========================================
//  Shares the shell's screen, runs the checks below and exits. Every overlay routine
//  returns a signature in A that depends on its own tables (absolute, so fixups), its
//  own subroutine (a fixup) and a resident routine (a fixup); a wrong relocation gives
//  a wrong signature or a crash.

.const OVT_SIG0 = $4B           // ov0: 1+2+3+4 = $0A, eor #$40, +1
.const OVT_SIG1 = $66           // ov1: 10+20+30+40 = $64, eor #$01, +1
.const OVT_SIG2 = $9B           // ov2: 5+6+7+8 = $1A, eor #$80, +1, and 40 address words checked
.const OVT_BUF_SIZE = 32        // 16 fixups a read, so ov2's 40+ take several
.const OVT_CHECKS = 9           // the lines that print ok when everything works

ovltest:                         // ENTRY -- the first label in the body
    lda #SYS_GETTID
    jsr syscall
    tax
    lda taskParent,x
    tax
    jsr kShareScreen
    bcc ovtScreen
    jmp ovtExit
ovtScreen:
    lda #0
    sta ovtPassed

    // --- init: the task's own file, its directory and the stamp ---
    jsr ovtOvm.init
    bcc ovtInitOk
    lda #<ovtMsgNoOv
    ldy #>ovtMsgNoOv
    jsr ovtPrint
    jmp ovtExit
ovtInitOk:
    lda #<ovtMsgInit
    ldy #>ovtMsgInit
    jsr ovtPass

    // --- each overlay loaded and run, then overlay 0 again ---
    jsr ovtEnter0
    sta ovtGot
    ldx #OVT_SIG0
    lda #<ovtMsgOv0
    ldy #>ovtMsgOv0
    jsr ovtCheck
    jsr ovtEnter1
    sta ovtGot
    ldx #OVT_SIG1
    lda #<ovtMsgOv1
    ldy #>ovtMsgOv1
    jsr ovtCheck
    jsr ovtEnter2
    sta ovtGot
    ldx #OVT_SIG2
    lda #<ovtMsgOv2
    ldy #>ovtMsgOv2
    jsr ovtCheck
    jsr ovtEnter0
    sta ovtGot
    ldx #OVT_SIG0
    lda #<ovtMsgReload
    ldy #>ovtMsgReload
    jsr ovtCheck

    // --- a nested entry: overlay 1 tries to enter overlay 2, and must be refused ---
    lda #0
    sta ovtLastErr
    jsr ovtEnter1Nest           // A = the error its inner entry got
    sta ovtGot
    ldx #OV_ERR_BUSY
    lda #<ovtMsgNest
    ldy #>ovtMsgNest
    jsr ovtCheck

    // --- a non-returning exit from inside overlay 2, then the reset ---
    tsx
    stx ovtSavedSP
    jsr ovtEnter2Abort          // never returns: overlay 2 jumps to ovtAbort
ovtAfterAbort:
    lda #0
    sta ovtLastErr
    jsr ovtEnter1               // refused (A = OV_ERR_BUSY) if the depth were still set
    sta ovtGot
    ldx #OVT_SIG1
    lda #<ovtMsgAbort
    ldy #>ovtMsgAbort
    jsr ovtCheck

    // --- an overlay number out of range ---
    lda #ovltestOvCount
    jsr ovtOvm.ensure
    bcs ovtRangeRefused
    lda #0                      // accepted: not what the check wants
ovtRangeRefused:
    sta ovtGot
    ldx #OV_ERR_RANGE
    lda #<ovtMsgRange
    ldy #>ovtMsgRange
    jsr ovtCheck

    // --- the depth is back at 0 ---
    lda ovtOvm.depth
    sta ovtGot
    ldx #0
    lda #<ovtMsgDepth
    ldy #>ovtMsgDepth
    jsr ovtCheck

    // --- the summary ---
    lda #<ovtMsgDone
    ldy #>ovtMsgDone
    jsr ovtPrint
    lda ovtPassed
    jsr ovtPrintDec
    lda #<ovtMsgOf
    ldy #>ovtMsgOf
    jsr ovtPrint
    lda #OVT_CHECKS
    jsr ovtPrintDec
    jsr kNewline
ovtExit:
    lda #SYS_EXIT
    jsr syscall


// --- the stubs: resident entries into the overlays ---
ovtEnter0:      :OvEntry(ovtOvm.ensure, ovtOvm.depth, 0, ovt0Main, ovtFail)
ovtEnter1:      :OvEntry(ovtOvm.ensure, ovtOvm.depth, 1, ovt1Main, ovtFail)
ovtEnter1Nest:  :OvEntry(ovtOvm.ensure, ovtOvm.depth, 1, ovt1Nest, ovtFail)
ovtEnter2:      :OvEntry(ovtOvm.ensure, ovtOvm.depth, 2, ovt2Main, ovtFail)
ovtEnter2Abort: :OvEntry(ovtOvm.ensure, ovtOvm.depth, 2, ovt2Abort, ovtFail)

// a refused entry: record why and return to the stub's caller with C=1
ovtFail:
    sta ovtLastErr
    sec
    rts

// --- resident routines the overlays call (each call is a fixup in the overlay) ---
ovtResInc:                       // A = A + 1
    clc
    adc #1
    rts
ovtTryEnter2:                    // called from inside overlay 1: must be refused
    jsr ovtEnter2
    lda ovtLastErr
    rts
ovtAbort:                        // overlay 2 leaves through here, as an error handler would
    ldx ovtSavedSP
    txs
    jsr ovtOvm.reset
    jmp ovtAfterAbort

// --- checking and printing ---
ovtPass:                         // A/Y = message: print it with "ok" and count it
    jsr ovtPrint
    inc ovtPassed
    lda #<ovtMsgOk
    ldy #>ovtMsgOk
    jsr ovtPrint
    jmp kNewline

ovtCheck:                        // A/Y = message, X = the expected value, ovtGot = the value
    stx ovtExpect
    jsr ovtPrint
    lda ovtGot
    cmp ovtExpect
    bne ovtBad
    inc ovtPassed
    lda #<ovtMsgOk
    ldy #>ovtMsgOk
    jsr ovtPrint
    jmp kNewline
ovtBad:
    lda #<ovtMsgBad
    ldy #>ovtMsgBad
    jsr ovtPrint
    lda ovtGot
    jsr ovtPrintDec
    jmp kNewline

ovtPrint:                        // A/Y = a NUL-terminated string
    sta kPtr
    sty kPtr+1
    jmp kPrintString

ovtPrintDec:                     // A = 0-255, printed in decimal without leading zeros
    ldx #0
    stx ovtDigits
ovtHundreds:
    cmp #100
    bcc ovtTensStart
    sbc #100
    inx
    bne ovtHundreds
ovtTensStart:
    jsr ovtDigit
    ldx #0
ovtTens:
    cmp #10
    bcc ovtOnes
    sbc #10
    inx
    bne ovtTens
ovtOnes:
    jsr ovtDigit
    tax
    inc ovtDigits               // the last digit is always printed
ovtDigit:                        // X = a digit; prints it unless it is a leading zero
    pha
    txa
    ora ovtDigits
    beq ovtDigitSkip
    stx ovtDigits
    inc ovtDigits
    txa
    clc
    adc #$30
    jsr kPrintChar
ovtDigitSkip:
    pla
    rts

// --- the overlay manager and its window ---
ovtOvm:     :OvManager(ovtWin, ovltestOvWinSize, ovltestOvCount, ovtFsName, ovltestNameEnd - ovltestName, ovtBuf, OVT_BUF_SIZE, 0)
ovtWin:     :OvWindow(ovltestOvWinSize)

// --- data ---
ovtPassed:  .byte 0
ovtLastErr: .byte 0
ovtExpect:  .byte 0
ovtGot:     .byte 0
ovtSavedSP: .byte 0
ovtDigits:  .byte 0
ovtBuf:     .fill OVT_BUF_SIZE, 0
ovtFsName:  .text ovltestOvFsName
            .byte 0
ovtMsgNoOv:   .text "? ovltest: no overlays"
              .byte 0
ovtMsgInit:   .text "init "
              .byte 0
ovtMsgOv0:    .text "overlay 0 "
              .byte 0
ovtMsgOv1:    .text "overlay 1 "
              .byte 0
ovtMsgOv2:    .text "overlay 2 "
              .byte 0
ovtMsgReload: .text "reload 0 "
              .byte 0
ovtMsgNest:   .text "nested refused "
              .byte 0
ovtMsgAbort:  .text "reset after exit "
              .byte 0
ovtMsgRange:  .text "range refused "
              .byte 0
ovtMsgDepth:  .text "depth 0 "
              .byte 0
ovtMsgOk:     .text "ok"
              .byte 0
ovtMsgBad:    .text "bad "
              .byte 0
ovtMsgDone:   .text "ovltest: "
              .byte 0
ovtMsgOf:     .text " of "
              .byte 0
