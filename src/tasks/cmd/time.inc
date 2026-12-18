// ==========================================
//  time.inc -- clock show/set body
// ==========================================
//  "time" (no args) prints the current time; "time hhmmss [am|pm]" sets
//  it, 12-hour with the suffix and 24-hour without. Reads its args from
//  cmdArgsBuf.
//  taskParent/cmdArgsBuf come from src/tasks/kernel-data.inc (imported
//  globally by tools/assemble-tasks.asm). No dataPtr scratch needed.

time:
    // owner = taskParent[own slot] (the shell)
    lda #SYS_GETTID
    jsr syscall                 // gettid -> A
    tax
    lda taskParent,x            // shell slot
    tax
    jsr kShareScreen            // X = shell (preserved); C=0 ok
    bcc timeScr
    lda #SYS_EXIT
    jsr syscall                 // no screen -- exit
timeScr:
    jsr kLockScreen
    lda cmdArgsBuf              // any args?
    beq timeShow
    jmp timeSet
timeShow:
    jsr kGetCursor              // X=col, Y=row (shell's cursor)
    jsr kPrintTime              // blit time at (X,Y) -- kBlitChar erases the blink block itself
    jsr kNewline
    jsr kNewline
    jmp timeUnlock

timeSet:
    // parse "hhmmss" (6 digits) from cmdArgsBuf into kArg[0..5]
    ldy #0
    ldx #0
timeDig:
    cpx #6                      // already have 6 digits?
    beq timeDone
    lda cmdArgsBuf,y
    beq timeDone
    sec
    sbc #'0'
    bcs tmDig1
    jmp timeBad                 // < '0'
tmDig1:
    cmp #10
    bcc tmDig2
    jmp timeBad                 // > '9'
tmDig2:
    sta kArg,x
    inx
    iny
    bne timeDig
timeDone:
    cpx #6
    beq tmChkAmPm
    jmp timeBad                 // need exactly 6 digits

// --- optional am/pm suffix, after optional spaces ---
//  With a suffix the hours are 12-hour (01-12); without one they are 24-hour (00-23).
tmChkAmPm:
    lda #0
    sta tmPm                    // $80 = PM (the TOD's hours bit 7)
    sta tmTwelve                // 1 = am/pm given
tmSkipSp:
    lda cmdArgsBuf,y
    beq tmRange                 // end of line: 24-hour
    cmp #' '
    bne tmSuffix
    iny
    bne tmSkipSp
tmSuffix:
    inc tmTwelve
    cmp #'a'; beq tmAm
    cmp #'A'; beq tmAm
    cmp #'p'; beq tmSetPm
    cmp #'P'; bne tmBad
tmSetPm:
    lda #$80
    sta tmPm
tmAm:
    iny
    lda cmdArgsBuf,y
    cmp #'m'; beq tmEnd
    cmp #'M'; bne tmBad
tmEnd:
    iny
    lda cmdArgsBuf,y
    beq tmRange                 // only spaces may follow am/pm
    cmp #' '
    beq tmEnd
tmBad:
    jmp timeBad

// --- range checks, then the hours as 12-hour BCD with the PM flag ---
tmRange:
    lda kArg+2                  // minutes, tens digit
    cmp #6
    bcs tmBad
    lda kArg+4                  // seconds, tens digit
    cmp #6
    bcs tmBad
    lda kArg                    // hours = tens * 10 + units
    asl
    asl
    clc
    adc kArg
    asl
    clc
    adc kArg+1
    ldx tmTwelve
    bne tmHr12
    cmp #24                     // 24-hour: 00-23
    bcs tmBad
    cmp #12
    bcc tmHrAm
    ldx #$80                    // 12-23 are PM
    stx tmPm
    sbc #12                     // C=1 from the compare
tmHrAm:
    cmp #0
    bne tmHrBcd
    lda #12                     // 00 and 12 are 12 o'clock
    bne tmHrBcd
tmHr12:
    cmp #1                      // 12-hour: 01-12
    bcc tmBad
    cmp #13
    bcs tmBad
tmHrBcd:
    cmp #10                     // 1-12 to BCD: 10-12 gain 6
    bcc tmHrFlag
    adc #5                      // C=1: +6
tmHrFlag:
    ora tmPm
    sta tmHours

    // minutes and seconds to BCD
    lda kArg+2
    asl; asl; asl; asl
    ora kArg+3
    sta kArg+2                  // minutes BCD
    lda kArg+4
    asl; asl; asl; asl
    ora kArg+5
    sta kArg+1                  // seconds BCD
    lda tmHours
    sta kArg+3                  // hours BCD | PM
    lda #0
    sta kArg                    // 1/10 sec = 0
    jsr kSetTime
    lda #<timeOk
    sta kPtr
    lda #>timeOk
    sta kPtr+1
    jsr kPrintString
    jsr kNewline
    jsr kNewline
    jmp timeUnlock

timeBad:
    lda #<timeBadStr
    sta kPtr
    lda #>timeBadStr
    sta kPtr+1
    jsr kPrintString
    jsr kNewline
    jsr kNewline
timeUnlock:
    jsr kUnlockScreen
    lda #SYS_EXIT
    jsr syscall                 // exit -- never returns

.encoding "screencode_mixed"
timeOk:
    .text "time set"
    .byte 0
timeBadStr:
    .text "? time: use hhmmss [am/pm]"
    .byte 0
tmPm:       .byte 0
tmTwelve:   .byte 0
tmHours:    .byte 0
