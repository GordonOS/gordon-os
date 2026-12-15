// ==========================================
//  prolog.inc -- the Prolog interpreter task body
// ==========================================
//  S0, the skeleton: its own surface, the banner, the "?- " prompt, an echoed
//  line, and `halt.` leaving through SYS_EXIT. The interpreter is built up in
//  the steps of docs/plans/prolog.md.

.encoding "screencode_mixed"

// --- zero page: the declared window (PL_ZP_BASE .. PL_ZP_BASE+PL_ZP_LEN-1) ---
.label plzKey       = PL_ZP_BASE+0     // 1 byte:  the key being handled
.label plzSlot      = PL_ZP_BASE+1     // 1 byte:  our task slot (SYS_GETTID)
.const PL_ZP_END    = PL_ZP_BASE+2
.assert "the zero page window covers the last variable", (PL_ZP_END - PL_ZP_BASE) <= PL_ZP_LEN ? 1 : 0, 1
.assert "the zero page window stays below the kernel's IRQ bytes", (PL_ZP_BASE + PL_ZP_LEN) <= $f0 ? 1 : 0, 1

// --- screen colours: the shell's hires-text colours ---
.const PL_BORDER    = $0b
.const PL_BG0       = $00

// --- keys (screen codes) ---
.const PL_K_RETURN  = $81
.const PL_K_DEL     = $80
.const PL_K_STOP    = $83

// ==========================================
//  prologMain -- the entry; the first label in the body
// ==========================================
prologMain:
    jsr plScreen                // own surface, the display, a cleared screen
    bcs plExit                  // no surface: nothing to draw on, leave
    jsr plBanner
plLoop:
    jsr plPrompt
    jsr plReadLine              // C = 1: STOP was pressed
    bcs plExit
    jsr plIsHalt                // C = 1: the line was "halt."
    bcs plExit
    jsr plNewline
    jmp plLoop

plExit:
    lda #SYS_EXIT
    jsr syscall                 // hands the display away and frees our surface
    jmp plExit                  // never reached

// ==========================================
//  plScreen -- an own hires-text surface, the display, a cleared screen
//  C = 1: no free surface slot
// ==========================================
plScreen:
    lda #PL_BORDER              // kArg = border, bg0, bg1, bg2; A = 0 -> hires text
    sta kArg
    lda #PL_BG0
    sta kArg+1
    lda #0
    sta kArg+2
    sta kArg+3
    jsr kAllocScreen
    bcs plScrFail               // A is still 0: the call searched the free slots
    lda #SYS_GETTID
    jsr syscall
    sta plzSlot
    php
    sei
    jsr kBlinkReset             // un-draw the live block before taking over
    ldx plzSlot
    jsr kSwitchView             // display + keyboard focus to us
    plp
    jsr kClearScreen
    jsr kEnableCursor           // the prompt has a blinking block
    clc
    rts
plScrFail:
    sec
    rts

// ==========================================
//  plBanner / plPrompt / plNewline -- the fixed text
// ==========================================
plBanner:
    lda #<plStrBanner
    sta kPtr
    lda #>plStrBanner
    sta kPtr+1
    jsr kPrintString
plNewline:
    jmp kNewline                // tail call

plPrompt:
    lda #<plStrPrompt
    sta kPtr
    lda #>plStrPrompt
    sta kPtr+1
    jmp kPrintString

// ==========================================
//  plReadLine -- read one line into PL_LINEBUF, echoed
//  Output: C = 1 when STOP was pressed (the line is abandoned), else C = 0
// ==========================================
plReadLine:
    ldy #PL_LINE
    lda #0
    sta (dataPtr),y             // length = 0
plRlKey:
    jsr kWaitKey                // parks the task until a key is pressed
    sta plzKey
    cmp #PL_K_RETURN
    beq plRlDone
    cmp #PL_K_STOP
    beq plRlStop
    cmp #PL_K_DEL
    beq plRlDel
    cmp #$20
    bcc plRlKey                 // control keys and the F-keys are ignored
    ldy #PL_LINE
    lda (dataPtr),y             // length (0..PL_LINE_MAX)
    cmp #PL_LINE_MAX
    bcs plRlKey                 // full: the key is dropped
    clc
    adc #PL_LINEBUF             // buffer index = length + PL_LINEBUF
    tay
    lda plzKey
    sta (dataPtr),y             // buffer[len] = the key
    ldy #PL_LINE
    lda (dataPtr),y
    clc
    adc #1
    sta (dataPtr),y             // length = len + 1
    lda plzKey
    jsr kPrintChar              // echo it
    jmp plRlKey

plRlDel:                        // erase the last character
    ldy #PL_LINE
    lda (dataPtr),y
    beq plRlKey                 // nothing to erase
    sec
    sbc #1
    sta (dataPtr),y             // length = len - 1
    lda #$20
    jsr kPrintChar              // blank the cell (the cursor advances)
    jsr kGetCursor              // X = col, Y = row
    cpx #0
    bne plRlDelBack
    cpy #0
    beq plRlKey                 // top-left: there is no cell to step back onto
    dey
    ldx #39
    jmp plRlDelSet
plRlDelBack:
    dex
plRlDelSet:
    jsr kSetCursor              // the cursor sits on the erased cell (X, Y kept)
    jmp plRlKey

plRlDone:
    clc
    rts
plRlStop:
    sec
    rts

// ==========================================
//  plIsHalt -- C = 1 when the typed line is "halt."
// ==========================================
plIsHalt:
    ldy #PL_LINE
    lda (dataPtr),y
    cmp #plHaltEnd - plHalt
    bne plIhNo
    lda dataPtr                 // kPtr = the line buffer (same Y on both sides)
    clc
    adc #PL_LINEBUF
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    ldy #0
plIhLoop:
    lda (kPtr),y
    cmp plHalt,y
    bne plIhNo
    iny
    cpy #plHaltEnd - plHalt
    bne plIhLoop
    sec
    rts
plIhNo:
    clc
    rts

// ==========================================
//  Data
// ==========================================
plStrBanner:
    .text "GordonOS Prolog"
    .byte 0
plStrPrompt:
    .text "?- "
    .byte 0
plHalt:
    .text "halt."
plHaltEnd:
