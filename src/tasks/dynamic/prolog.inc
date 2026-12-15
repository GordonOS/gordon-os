// ==========================================
//  prolog.inc -- the Prolog interpreter task body
// ==========================================
//  S0, the skeleton: its own surface, the banner, the "?- " prompt, a line read
//  by the kernel's own line editor (kReadString, string.lib) and `halt.`
//  leaving through SYS_EXIT. The interpreter is built up in the steps of
//  docs/plans/prolog.md.

.encoding "screencode_mixed"

// --- zero page: the declared window (PL_ZP_BASE .. PL_ZP_BASE+PL_ZP_LEN-1) ---
.label plzSlot      = PL_ZP_BASE+0     // 1 byte:  our task slot (SYS_GETTID)
.const PL_ZP_END    = PL_ZP_BASE+1
.assert "the zero page window covers the last variable", (PL_ZP_END - PL_ZP_BASE) <= PL_ZP_LEN ? 1 : 0, 1
.assert "the zero page window stays below the kernel's IRQ bytes", (PL_ZP_BASE + PL_ZP_LEN) <= $f0 ? 1 : 0, 1

// --- screen colours: the shell's hires-text colours ---
.const PL_BORDER    = $0b
.const PL_BG0       = $00

// ==========================================
//  prologMain -- the entry; the first label in the body
// ==========================================
prologMain:
    jsr plScreen                // own surface, the display, a cleared screen
    bcs plExit                  // no surface: nothing to draw on, leave
    jsr plBanner
plLoop:
    jsr plPrompt
    jsr plReadLine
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
    bcs plScrFail               // C=1: no free surface slot (A is clobbered either way)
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
    jsr kEnableCursor           // the line editor blinks the same block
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
//  plReadLine -- one line, by the kernel's line editor
//  kReadString (string.lib): echo, cursor keys, DEL, the blinking cursor and
//  a NUL-terminated buffer; Y = length. Y = 0 means an empty line or that we
//  do not own the keyboard, and the shell's loop yields and re-reads either way.
// ==========================================
plReadLine:
    lda dataPtr                 // kPtr = the line buffer (PL_LINEBUF = 0)
    sta kPtr
    lda dataPtr+1
    sta kPtr+1
    ldx #PL_LINE_MAX            // no bit 7: the line-editor request keys are not used
    jsr kReadString             // Y = length
    cpy #0
    bne plRlDone
    lda #SYS_YIELD
    jsr syscall                 // empty line or not focused: leave the CPU and read again
    jmp plReadLine
plRlDone:
    rts

// ==========================================
//  plIsHalt -- C = 1 when the typed line is "halt."
// ==========================================
plIsHalt:
    lda dataPtr                 // kPtr = the line buffer
    sta kPtr
    lda dataPtr+1
    sta kPtr+1
    lda #<plHalt
    sta srcPtr
    lda #>plHalt
    sta srcPtr+1
    lda #0
    sta kArg                    // exact compare: kArg must be set on every call
    jsr kStrcmp                 // Z = 1 when equal
    beq plIhYes
    clc
    rts
plIhYes:
    sec
    rts

// ==========================================
//  Data
// ==========================================
plStrBanner:
    .text "GordonProlog"
    .byte 0
plStrPrompt:
    .text "?- "
    .byte 0
plHalt:
    .text "halt."
    .byte 0
