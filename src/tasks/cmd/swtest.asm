// ==========================================
//  switchtest.asm -- "switchtest" command task (relocatable)
// ==========================================
//  A bench for the display hand-over: asks for the next screen every 40 frames,
//  cycling through screens 0, 1, 2, and yields in between. It owns no surface and
//  declares no library, so all it exercises is the switch itself.
//
//  kbScreenReq is the byte the keyboard scan writes when an F-key asks for a
//  screen ($FF = nothing pending). Writing it from a task is the same request the
//  key makes: the scheduler's switch path sees it pending, takes its full path and
//  applies the switch through kbScreenGate -> kbApplyScreenReq -> kbSwitchToScreen.
//  A display change never suspends a task, so this one keeps running in the
//  background while another task's screen is shown -- which is what makes it a
//  usable driver. It writes again only after the tick has taken the request
//  (kbScreenReq back to $FF).

.encoding "screencode_mixed"

// (syscall alias + kernel-data aliases are defined in tools/assemble-tasks.asm)

.const SWT_SCREEN_REQ = $CDDD   // kbScreenReq: the pending screen, $FF = none
.const ST_PERIOD = 40            // displayed frames between requests
.const ST_SCREENS = 3            // screens asked for, in order: 0, 1, 2

switchtestBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE         // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word switchtestEnd - switchtest  // +5:  code size
    .byte 0, 0, 0                // +7:  data size, ZP base, ZP len
    .word 0                      // +10: libMask = 0 (no libraries)
    .byte switchtestNameEnd - switchtestName  // +12: name len
switchtestName:
    .text "swtest"
switchtestNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(switchtestBinStart)

switchtest:
swtLoop:
    lda frameCount
    cmp swtLast
    beq swtYield                  // same frame as last time
    sta swtLast
    lda #$ff
    cmp SWT_SCREEN_REQ
    bne swtYield                  // a request is still pending: let the tick take it
    inc swtTicks
    lda swtTicks
    cmp #ST_PERIOD
    bcc swtYield
    lda #0
    sta swtTicks
    inc swtScreen
    lda swtScreen
    cmp #ST_SCREENS
    bcc swtAsk
    lda #0
    sta swtScreen
swtAsk:
    sta SWT_SCREEN_REQ
swtYield:
    lda #SYS_YIELD
    jsr syscall                  // never starve the scheduler
    jmp swtLoop

swtLast:   .byte 0                // frameCount as of the last step
swtTicks:  .byte 0                // frames since the last request
swtScreen: .byte 0                // the next screen to ask for
.label switchtestEnd = *
