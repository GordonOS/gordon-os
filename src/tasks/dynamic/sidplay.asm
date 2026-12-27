// ==========================================
//  sidplay.asm -- .MUS music player task (relocatable)
// ==========================================
//  Plays a COMPUTE!'s Enhanced Sidplayer .mus file from the REU FS.
//  Single-instance (NOT re-runnable): re-running gives ? already running.
//  No screen, no keyboard.
//
//  Usage: run sidplay <name> [delay] [repeats] [transpose] [mode]
//      <name>      base name of the .mus file, <= 7 chars (".mus" appended)
//      [delay]     scheduler ticks slept per jiffy AT 100% (default 1; 0 is
//                  forced to 1). sid.lib scales it by the machine's speed, so
//                  this is a slow-down relative to the file's own tempo and not
//                  a correction for the emulator: 2 plays any tune at half the
//                  tempo its file was written at, on any machine.
//      [repeats]   0 = repeat forever, 1 = play once (default), 2-255 = N plays
//      [transpose] semitones, signed, -12..+12 (default 0) -- ON TOP OF the
//                  machine's own compensation, which sid.lib applies from
//                  sysSpeedShift. Use it for the music's own reasons (a tune
//                  written for another register, a deliberate octave); the
//                  emulator's pitch shift is not the caller's to answer.
//      [mode]      0 = auto (default): a "<name>.str" beside the tune means a
//                  two-SID pair, else the size decides which mono path;
//                  1 = force streaming, 2 = force a RAM buffer,
//                  3 = a pair, and fail without a .str,
//                  4 = one tune even when a .str exists,
//                  5 = MIRROR: one tune, every register write going to BOTH chips,
//                  so the second chip cannot drift from the first at all,
//                  6 = one tune on the second chip alone: `<name>.mus` written to the
//                  second SID at $DE00 and nothing to $D400 (the right channel is a
//                  pair's alone -- only modes 0/3 ever read the .str).
//
//  This task is only a WRAPPER around sid.lib (lib 5): the player body lives
//  there, behind kSidPlay (call 33) and kSidHush (call 34). The wrapper does
//  what a library cannot -- it finds the tune in the REU FS (a library's libMask
//  is structurally 0, so a library that found a file would hold no filesys
//  reference), hands sid.lib the tune plus the delay and repeat count, then
//  frees it when the lib returns. The lib owns the SID while it plays, so a
//  second player is refused (C=1) instead of the two fighting over the chip.
//
//  TWO WAYS TO PLAY, and the size decides which. A tune of up to three pages is
//  kMalloc'd whole -- ceil(size/256) pages (min 1) -- and kReuLoad'ed, and the
//  player addresses it directly. A bigger one is STREAMED: the file stays in the
//  REU and sid.lib pages it in, so the RAM cost is three fixed 256-byte windows
//  and the tune's length stops being a pool question at all. The buffer or the
//  window block has one pointer, stashed in the instance data at offset 16/17,
//  because kReuFindFile/kReuLoad/kMalloc all clobber kPtr. The streamed config
//  block the player wants lives at offset 18..26 of the same data. The parse
//  scratch (spDelay/spRepeats/spMode/spTmp) lives in the code image instead: the
//  loader copies the code per instance, so those bytes are per-instance RAM.
//
//  A PAIR IS ALWAYS STREAMED. `run sidplay <name>` plays `<name>.mus` on $D400
//  and `<name>.str` on a second SID at $DE00, from six windows (three per
//  channel) and a 20-byte config at data+27. The five ways to play are the fifth
//  argument:
//      0  auto -- a .str beside the tune means a pair, else the size decides
//      1  one tune, streamed        2  one tune, in a RAM buffer
//      3  a pair, and fail without a .str      4  one tune, ignore a .str
//  The pair is refused (C=1) when there is no second chip; the auto path then
//  plays the left channel alone rather than playing nothing.
//
//  The typed base name is kept at data+47 (11 chars + NUL): the .str probe needs
//  it after the command line has been turned into "<name>.mus".
//
//  sid.lib drives the Sidplayer out of ZP $02-$0A, so this task declares the
//  ZP window SID_ZP_BASE/SID_ZP_LEN. libMask: sid (bit 5) only -- the find and the
//  load above are KERNEL entries (kReuFindFile/kReuLoad), and so is the streamed
//  player's page fetch (kReuDmaRange), so playing costs sid.lib's pages and no
//  filesystem page at all.

.encoding "screencode_mixed"

// (syscall + dataPtr/kPtr/kArg defined in tools/assemble-tasks.asm)

//  sid.lib drives the Sidplayer out of ZP $02-$0A, so the window is the
//  LIBRARY's requirement -- declared here because a library cannot declare ZP
//  for itself (the scheduler preserves ZP per task, from the task's header).
.const SID_ZP_BASE = $02
.const SID_ZP_LEN  = 9

sidplayBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE | KF_TAKES_ARGS  // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word sidplayEnd - sidplayMain  // +5: code size
    .byte 59, SID_ZP_BASE, SID_ZP_LEN  // +7: data size, ZP base, ZP len
    .word (1 << LIB_SID)  // +10: libMask
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte sidplayNameEnd - sidplayName  // +13: name len
sidplayName:
    .text "sidplay"
sidplayNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(sidplayBinStart)

// --- Task entry (first label in the code body = spawn address) ---
sidplayMain:
    // Parse "<name>[ <delay>[ <repeats>]]" -- base name is <= 7 chars.
    ldy #0
spScan:
    lda (dataPtr),y
    beq spNameEnd                // null terminator
    cmp #$20
    beq spNameEnd                // space -- name done
    iny
    cpy #7
    bcc spScan                   // cap base name at 7 chars
spNameEnd:
    tya
    tax                          // X = name length (0-7), kept across the parse

    jsr spNext                   // delay
    bcc spDelSet
    lda #1                       // absent -> 1 tick per jiffy
spDelSet:
    sta spDelay
    jsr spNext                   // repeats
    bcc spRepSet
    lda #1                       // absent -> play once
spRepSet:
    sta spRepeats
    jsr spNext                   // transpose, in semitones
    bcc spPitchSet
    lda #0                       // absent -> no transpose
spPitchSet:
    sta spPitch
    jsr spNext                   // how to play it
    bcc spModeSet
    lda #0                       // absent -> decide by size
spModeSet:
    sta spMode
    lda spPitch                  // the player's own wrap moves ONE octave per field,
    cmp #13
    bcc spPitchOk                //   so a value outside -12..+12 would land outside
    cmp #$f4                     //   the octave it is meant for ($f4 = -12)
    bcs spPitchOk
    lda #0                       // out of range: ignore it rather than shift the
    sta spPitch                  //   tune the wrong way
spPitchOk:

    //  Keep the typed base name at data+47 and probe for a ".str" beside the
    //  tune. THE PROBE RUNS FIRST because kReuFindFile's answer is the only one
    //  there is: the .mus find overwrites reuFsPtr/reuFsRemain, so the pair's
    //  right-hand offset has to be taken now and the .mus result has to be the
    //  live one -- every mono path reads it straight after.
    stx spNameLen
    lda dataPtr
    clc
    adc #47
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    lda #0
    sta spHasStr
    ldy #0
    cpx #0
    beq spNameNul
spNameCp:
    lda (dataPtr),y
    sta (kPtr),y
    iny
    dex
    bne spNameCp
spNameNul:
    lda #0
    sta (kPtr),y
    lda spMode                   // only the auto path and a forced pair want it
    beq spProbe
    cmp #3
    bne spNoProbe
spProbe:
    ldy spNameLen                // "<name>.str", built in the copy
    lda #$2e                     // '.'
    sta (kPtr),y
    iny
    lda #$13                     // 's'
    sta (kPtr),y
    iny
    lda #$14                     // 't'
    sta (kPtr),y
    iny
    lda #$12                     // 'r'
    sta (kPtr),y
    iny
    lda #0
    sta (kPtr),y
    lda kPtr
    sta kArg
    lda kPtr+1
    sta kArg+1
    jsr kReuFindFile
    bcs spNoProbe                // no right channel beside this tune
    ldy #36                      // the pair's right offset (config +9)
    lda reuFsPtr
    sta (dataPtr),y
    iny
    lda reuFsPtr+1
    sta (dataPtr),y
    iny
    lda reuFsPtr+2
    sta (dataPtr),y
    lda #1
    sta spHasStr
spNoProbe:
    ldx spNameLen                // the .mus append needs the length back

    // Append ".mus" + null to the name (X = name length).
    txa
    tay
    lda #$2e                     // '.'
    sta (dataPtr),y
    iny
    lda #$0d                     // 'm' (screen code)
    sta (dataPtr),y
    iny
    lda #$15                     // 'u'
    sta (dataPtr),y
    iny
    lda #$13                     // 's'
    sta (dataPtr),y
    iny
    lda #0
    sta (dataPtr),y              // null-terminate

    // Find the .mus file first to learn its size (no DMA yet).
    lda dataPtr
    sta kArg
    lda dataPtr+1
    sta kArg+1
    jsr kReuFindFile
    bcc spFound                  // (the failure report is out of branch range)
    jmp spFailTune               // not found -> say which file, then exit
spFound:

    //  Which way to play it. A ".str" beside the tune is what says "two SIDs"
    //  (mode 0), and mode 3 demands one. Modes 1 and 2 force the mono paths, and
    //  mode 4 forces mono even though a right channel exists. The pair's code is
    //  at the end of the body, so those two hops are absolute jumps.
    lda spMode
    cmp #1
    bne spNotStream
    jmp spStream                 // the streamed path is past the buffer path
spNotStream:
    cmp #2
    beq spRamPlay
    cmp #4
    beq spSizeChoice
    cmp #5
    beq spMirrorGo
    cmp #6
    bne spNotChip2
    lda #2                       // one stream, written to the second chip alone
    sta spMirror
    jmp spStream
spNotChip2:
    cmp #3
    bne spModeAuto
    lda spHasStr
    bne spDualGo
    jmp spFailStr                // mode 3 and no right channel
spMirrorGo:
    lda #1                       // one stream, written to both chips
    sta spMirror
    jmp spStream
spModeAuto:
    lda spHasStr
    beq spSizeChoice
spDualGo:
    jmp spDual
spSizeChoice:
    lda reuFsRemain+1            // size >= 4 pages -> stream it
    cmp #4
    bcs spStream
spRamPlay:

    // Allocate ceil(size/256) pages (min 1). reuFsRemain/reuFsRemain+1
    // hold the 16-bit file size (set by kReuFindFile); kMalloc fails
    // gracefully if the song is too big for the pool.
    lda reuFsRemain
    clc
    adc #$ff                     // carry = 1 if low byte != 0
    lda reuFsRemain+1
    adc #0                       // A = hi + carry = ceil(size/256)
    bcc spAlloc                  // no overflow (size < 65280)
    jmp spExit                   // absurd size -- give up
spAlloc:
    bne spDoMalloc
    lda #1                       // empty file -> 1 page minimum
spDoMalloc:
    jsr kMalloc
    bcc spMemOk
    jmp spFailMem                // no space -> say so, then exit (a long branch:
spMemOk:                         //   the setup below pushes the target out of range)
    ldy #16
    lda kPtr
    sta (dataPtr),y              // stash buffer lo
    iny
    lda kPtr+1
    sta (dataPtr),y              // stash buffer hi

    //  Load the .mus file. Both inputs are re-installed first: an earlier call
    //  can have clobbered them -- `kMalloc` clobbers kArg, and the tick's
    //  sprite install clobbers kPtr whenever the display owner changes. kPtr
    //  is the DMA DESTINATION, so a lost one still reports success while
    //  writing elsewhere, leaving the tune buffer unwritten for the player.
    jsr spLoadPtr
    lda dataPtr
    sta kArg
    lda dataPtr+1
    sta kArg+1
    jsr kReuLoad
    bcc spLoaded                 // (the failure report is out of branch range)
    jmp spFailLoad               // unreadable -> free, say so, exit
spLoaded:

    //  The tune is in RAM. This task declares sid.lib and nothing else, because
    //  kReuFindFile/kReuLoad are KERNEL entries: there is no library to hand back.

    // Hand the tune to sid.lib: kPtr = image, kArg = delay, kArg+1 = repeats.
    // kSidPlay blocks until the tune has played its repeats (0 = forever) and
    // hushes the SID before returning; C=1 means another task owns the chip.
    jsr spLoadPtr
    lda spDelay
    sta kArg
    lda spRepeats
    sta kArg+1
    lda spPitch                  // semitones: the player's own wrap turns a whole
    sta kArg+3                   //   +/-12 into the octave step for us
    lda #0                       // no octave term of our own, and no fast-forward:
    sta kArg+2                   //   kArg+4/+5 is how many jiffies kSidPlay plays
    sta kArg+4                   //   silently before the music is heard, so an unset
    sta kArg+5                   //   pair starts the tune part-way in
    lda #0                       // mode: the image is in RAM at kPtr
    jsr kSidPlay
    bcc spFreeExit               // played, and the SID is hushed
    jmp spFailPlayer             // C=1: refused, or sid.lib would not load

spFreeExit:
    jsr spFreeBuf
spExit:
    lda #SYS_EXIT
    jsr syscall                  // exit -- never returns

// ==========================================
//  spStream -- play the file where it lies, in 256-byte pages
// ==========================================
//  sid.lib keeps a page-aligned window per voice and DMA's the page a command
//  lands in, so the RAM cost is three pages however long the tune is. The file
//  itself stays in the REU: nothing is copied here, and the player reads it
//  through `kReuDmaRange`, a KERNEL entry -- which is why filesys.lib can be
//  dropped before the tune starts.
spStream:
    //  The config block, before anything can clobber the filesystem's answer:
    //  +0..+2 = the file's FS offset, straight from kReuFindFile.
    ldy #18
    lda reuFsPtr
    sta (dataPtr),y
    iny
    lda reuFsPtr+1
    sta (dataPtr),y
    iny
    lda reuFsPtr+2
    sta (dataPtr),y

    lda #3                       // three pages: one window per voice
    jsr kMalloc
    bcc spStrMemOk
    jmp spFailMem
spStrMemOk:
    ldy #16                      // the block, for kFree when the tune is over
    lda kPtr
    sta (dataPtr),y
    iny
    lda kPtr+1
    sta (dataPtr),y
    //  +3..+8 = the three window pointers, lo/hi interleaved. The block is
    //  page-aligned, so the windows are its first three pages and all three
    //  low bytes are the block's own.
    ldy #21
    lda kPtr
    sta (dataPtr),y
    iny
    lda kPtr+1
    sta (dataPtr),y              // window 0
    iny
    lda kPtr
    sta (dataPtr),y
    iny
    lda kPtr+1
    clc
    adc #1
    sta (dataPtr),y              // window 1
    iny
    lda kPtr
    sta (dataPtr),y
    iny
    lda kPtr+1
    clc
    adc #2
    sta (dataPtr),y              // window 2

    lda dataPtr                  // kPtr = the config block
    clc
    adc #18
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    lda #1                       // sid.lib mode: paged from the REU, one chip --
    ldy spMirror                 //   3 for mirror mode (every register to both chips),
    beq spCallPick               //   and 4 for the second chip alone
    lda #3
    cpy #2
    bne spCallPick
    lda #4
spCallPick:
    sta spCallMode
    lda spDelay
    sta kArg
    lda spRepeats
    sta kArg+1
    lda spPitch
    sta kArg+3
    lda #0                       // no octave term of our own, and no fast-forward:
    sta kArg+2                   //   kArg+4/+5 is how many jiffies kSidPlay plays
    sta kArg+4                   //   silently before the music is heard, so an unset
    sta kArg+5                   //   pair starts the tune part-way in
    sta kArg+6                   // mirror mode's second chip: $DE00, page-aligned
    lda #$de                     //   (sid.lib shares the register offset between the
    sta kArg+7                   //   two chips, so the low byte must be zero)
    lda spCallMode
    jsr kSidPlay
    bcs spStrFail
    jmp spFreeExit
spStrFail:
    jmp spFailPlayer


// ==========================================
//  spDual -- play "<name>.mus" and "<name>.str" on two chips
// ==========================================
//  Both files stay in the REU: six page-aligned windows, three per channel, and a
//  20-byte config at data+27. Each stream's nine bytes are CONTIGUOUS, because
//  sidInstallStream copies them straight into the player's stream block:
//      +0..8    the left stream: 3-byte FS offset, then three windows (lo, hi)
//      +9..17   the right stream, the same shape
//      +18/+19  the second chip's base
//  sid.lib owns both chips from the call until it returns. C=1 means no second
//  chip: mode 3 says so and exits, and the auto path drops to the left channel
//  rather than playing nothing.
spDual:
    ldy #27                      // the left offset, straight from the .mus find
    lda reuFsPtr
    sta (dataPtr),y
    iny
    lda reuFsPtr+1
    sta (dataPtr),y
    iny
    lda reuFsPtr+2
    sta (dataPtr),y
    ldy #45                      // the second chip: the SID Symphony address
    lda #0
    sta (dataPtr),y
    iny
    lda #$de
    sta (dataPtr),y
    lda #6                       // three windows per channel
    jsr kMalloc
    bcc spDualMem
    jmp spFailMem
spDualMem:
    ldy #16
    lda kPtr
    sta (dataPtr),y
    iny
    lda kPtr+1
    sta (dataPtr),y
    //  The block is contiguous and page-aligned, so the six windows are its six
    //  pages: the low byte is the block's own and the high byte walks up by one.
    //  The left three sit at data+30, the right three at data+39 (the right
    //  stream's offset is what separates them).
    ldy #30
    ldx #3
spDualWinL:
    lda kPtr
    sta (dataPtr),y
    iny
    lda kPtr+1
    sta (dataPtr),y
    iny
    inc kPtr+1
    dex
    bne spDualWinL
    ldy #39
    ldx #3
spDualWinR:
    lda kPtr
    sta (dataPtr),y
    iny
    lda kPtr+1
    sta (dataPtr),y
    iny
    inc kPtr+1
    dex
    bne spDualWinR

    lda dataPtr                  // kPtr = the config block
    clc
    adc #27
    sta kPtr
    lda dataPtr+1
    adc #0
    sta kPtr+1
    lda spDelay
    sta kArg
    lda spRepeats
    sta kArg+1
    lda spPitch
    sta kArg+3
    lda #0                       // no octave term, no fast-forward
    sta kArg+2
    sta kArg+4
    sta kArg+5
    lda #2                       // mode: a pair, both paged from the REU
    jsr kSidPlay
    bcs spDualRefused
    jmp spFreeExit
spDualRefused:
    lda spMode                   // refused: a forced pair says why, auto drops
    cmp #3                       //   to the left channel alone
    bne spDualFallback
    jmp spFailSid2
spDualFallback:
    jsr spFreeBuf
    jmp spSizeChoice

// --- spFreeBuf -- release the tune buffer (pointer stashed at data+16/+17) ---
spFreeBuf:
    jsr spLoadPtr
    jsr kFree                    // release the song buffer
    rts

// ==========================================
//  Failure reports
// ==========================================
//  A task with no screen can show nothing, and `libLoadFail`'s message lands
//  nowhere either, so a silent instant exit is the default -- the player returns
//  "normally" having played nothing, and the user sees no music and no message.
//  So a failure takes a screen, says what went wrong, waits for a key, and exits --
//  the exit hands the display over and frees the screen. The live blink block must
//  be un-drawn (SEI'd, no syscall in the window) before kSwitchView takes the
//  display.
spFailTune:                      // "? tune <name>"
    lda #<spMsgTune
    sta spMsgLo
    lda #>spMsgTune
    sta spMsgHi
    lda dataPtr                  // the name we built: "<name>.mus"
    sta spMsg2Lo
    lda dataPtr+1
    sta spMsg2Hi
    jmp spReport

spFailLoad:                      // "? load <name>"
    jsr spFreeBuf
    lda #<spMsgLoad
    sta spMsgLo
    lda #>spMsgLoad
    sta spMsgHi
    lda dataPtr
    sta spMsg2Lo
    lda dataPtr+1
    sta spMsg2Hi
    jmp spReport

spFailMem:                       // "? no memory"
    lda #<spMsgMem
    sta spMsgLo
    lda #>spMsgMem
    sta spMsgHi
    jmp spFailNo2

spFailPlayer:                    // "? no player" (busy, or sid.lib absent)
    lda #<spMsgPlayer
    sta spMsgLo
    lda #>spMsgPlayer
    sta spMsgHi
spFailNo2:
    lda #0
    sta spMsg2Lo
    sta spMsg2Hi
    jmp spReport

spFailStr:                       // "? no .str" (mode 3 asked for a pair)
    lda #<spMsgStr
    sta spMsgLo
    lda #>spMsgStr
    sta spMsgHi
    jmp spFailNo2

spFailSid2:                      // "? no sid2" (a pair was refused)
    jsr spFreeBuf                // the six windows are still ours
    lda #<spMsgSid2
    sta spMsgLo
    lda #>spMsgSid2
    sta spMsgHi
    jmp spFailNo2

//  spReport -- show spMsg (+ spMsg2 when non-zero) on a fresh screen, wait for a
//  key, then exit -- which hands the display back and frees the screen. Clobbers
//  everything.
spReport:
    lda #$0b                     // DEFAULT_BORDER_COLOR (dark grey)
    sta kArg
    lda #$00                     // DEFAULT_BG_COLOR (black)
    sta kArg+1
    sta kArg+2
    sta kArg+3
    lda #0                       // mode 0 = hires text
    jsr kAllocScreen
    bcc spSurfOk                 // (the exit is out of branch range here)
    jmp spExit                   // no free surface: nothing we can do
spSurfOk:
    ldx #0
    ldy #0
    jsr kSetCursor               // (0,0) -- the only X/Y-preserving routine
    //  Take the display. Un-draw the blink block first, SEI-wrapped,
    //  with no syscall inside the window (the dispatcher re-enables IRQs).
    lda #SYS_GETTID
    jsr syscall
    tax
    php
    sei
    txa
    pha
    jsr kBlinkReset              // clobbers A, X, Y, kPtr, kArg+7
    pla
    tax
    jsr kSwitchView              // display + keyboard focus move to us
    plp
    lda spMsgLo                  // kAllocScreen and kBlinkReset killed kPtr
    sta kPtr
    lda spMsgHi
    sta kPtr+1
    jsr kPrintString
    lda spMsg2Lo
    ora spMsg2Hi
    beq spReportWait
    lda spMsg2Lo
    sta kPtr
    lda spMsg2Hi
    sta kPtr+1
    jsr kPrintString             // the file name, when there is one
spReportWait:
    jsr kWaitKey                 // hold the message on screen until acknowledged
    jmp spExit                   // the exit hands the display over and frees the screen

// --- spLoadPtr -- kPtr = the stashed buffer (data+16/+17) ---
//  A kernel or library call between the kMalloc that returned the buffer and
//  its next use may have replaced kPtr: the tick's sprite install does so
//  whenever the display owner changes. Callers therefore re-install it rather
//  than assume it survived.
spLoadPtr:
    ldy #16
    lda (dataPtr),y
    sta kPtr
    iny
    lda (dataPtr),y
    sta kPtr+1
    rts

// ==========================================
//  spNext -- parse the optional decimal at (dataPtr),y
// ==========================================
//  Out: A = value, C = 0 if a number was present, C = 1 if not (A = 0).
//       Y left past any digits. A permissive 8-bit parse: digits wrap mod 256.
//  Clobbers A, Y, spTmp. X is preserved (it carries the name length).
spNext:
    lda (dataPtr),y
    cmp #$20
    bne spNextNum
    iny
    jmp spNext                   // skip spaces between fields
spNextNum:
    lda (dataPtr),y
    cmp #$2d                     // '-' -> a signed field
    bne spNextPos
    iny
    lda (dataPtr),y              // reload: `iny` moved past the '-' but A still holds it,
    jsr spNextPos                //   and the digit parse consumes A
    bcs spNextNone               // nothing after the '-': not a number
    eor #$ff
    clc
    adc #1                       // negate the magnitude
    clc                          // spNext reports "absent" with C = 1, so a parsed
    rts                          //   number must return C = 0 -- sec here meant the
                                 //   caller discarded the value and used 0
spNextPos:
    sec
    sbc #$30                     // '0'
    cmp #10
    bcs spNextNone               // not a digit (or the null terminator)
    // A digit is present: accumulate *10 + digit.
    lda #0
    sta spTmp
spNumLp:
    lda (dataPtr),y
    sec
    sbc #$30
    bcc spNumDone
    cmp #10
    bcs spNumDone
    pha                          // keep the digit
    lda spTmp
    asl
    sta spTmp
    asl
    asl
    clc
    adc spTmp                    // *8
    sta spTmp
    pla
    clc
    adc spTmp                    // *8 + *2 = *10, plus the digit
    sta spTmp
    iny
    jmp spNumLp
spNumDone:
    lda spTmp
    clc                          // C=0: a number was present
    rts
spNextNone:
    lda #0
    sec                          // C=1: absent -> the caller uses its default
    rts

spDelay:   .byte 1               // ticks slept per jiffy AT 100% (0 -> 1 in sid.lib)
spRepeats: .byte 1               // 0 = forever, else plays remaining
spPitch:   .byte 0               // transpose in semitones, -12..+12
spMode:    .byte 0               // 0 = auto, 1 = stream, 2 = RAM, 3 = pair, 4 = mono
spNameLen: .byte 0               // the typed base name's length
spHasStr:  .byte 0               // 1 = a ".str" was found beside this tune
spMirror:  .byte 0               // 0 = one chip, 1 = mode 5 (both chips), 2 = mode 6
                                 //   (the second chip alone)
spCallMode: .byte 1              // the sid.lib mode the streamed path passes
spTmp:     .byte 0               // decimal accumulator
spMsgLo:   .byte 0               // failure report: message pointer
spMsgHi:   .byte 0
spMsg2Lo:  .byte 0               // ...and an optional second string (the name)
spMsg2Hi:  .byte 0

spMsgTune:   .text "? tune ";     .byte 0
spMsgLoad:   .text "? load ";     .byte 0
spMsgMem:    .text "? no memory"; .byte 0
spMsgPlayer: .text "? no player"; .byte 0
spMsgStr:    .text "? no .str";   .byte 0
spMsgSid2:   .text "? no sid2";   .byte 0

.label sidplayEnd = *
