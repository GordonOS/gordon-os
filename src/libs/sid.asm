// ==========================================
//  sid.asm -- dynamic library "sid.lib" (lib 5, 2 entries, lazy)
// ==========================================
//  The COMPUTE!'s Enhanced Sidplayer, packaged as a library so a task can play
//  a tune without carrying a copy of the player:
//
//      kSidPlay   call 31 -- play a tune, BLOCKING, at a given speed
//      kSidHush   call 32 -- silence the SID and stop a running player
//
//  `kSidPlay` has ONE entry and FIVE modes, because the call index space has no
//  room for another (its tables are flush against the gfx LUTs -- the same reason
//  fp.lib is a single dispatching entry): `A` selects where the tune comes from and
//  which chip it goes to. `sidPlay`'s header lists all five; `5` and up are refused.
//
//  WARNING: DO SET A ON EVERY CALL. An unknown mode is refused rather than guessed at,
//  but a caller that leaves whatever the last call left in A can still ask for a REAL
//  mode it did not mean -- the paged modes read nine bytes of whatever kPtr points at
//  as a config block and DMA 256 bytes from the "filesystem offset" it finds there into
//  the addresses the next six bytes name, so the wrong mode scatters writes across RAM
//  instead of merely playing nothing.
//
//  The player body itself is `sidplay.inc`, which
//  is why the entry points are thin: this file owns the *policy* -- who may play,
//  how many times, how to stop -- and the body owns the music.
//
//  WARNING: THE CALLER OWNS THE TUNE BUFFER, AND THIS LIBRARY NEVER ALLOCATES.
//  Mode 0 takes a pointer to a `.mus` image already in RAM (the task's
//  `kMalloc` block, or a tune linked into the task's own image). The library
//  cannot load it itself: a library's `libMask` is structurally 0, so if it
//  called `kReuFindFile`/`kReuLoad` those filesys references would be held by
//  nobody, and filesys.lib could be freed under a running player. Keeping the
//  load in the task keeps this library free of library dependencies.
//
//  WARNING: MODE 1 IS HOW A TUNE STOPS NEEDING A BUFFER AT ALL, and it
//  keeps the same rule. The CALLER still owns the file: it calls `kReuFindFile`
//  (filesys.lib) and passes the 24-bit offset that call returns, so this library
//  still references no filesystem entry. The image is then paged from the REU on
//  demand -- a page-aligned 256-byte window per voice, refilled when a voice
//  crosses into a new page -- so tune size is unbounded and the cost is three
//  pages of task RAM however long the file is. The page fetch goes through
//  `kReuDmaRange`, a KERNEL entry, not through filesys.lib. The config block the
//  caller builds at `kPtr` is 9 bytes:
//
//      +0 +1 +2   the file's FS offset (lo, mid, hi) -- from `kReuFindFile`
//      +3 +4      voice 1's window pointer (lo, hi)
//      +5 +6      voice 2's
//      +7 +8      voice 3's
//
//  Each window is 256 bytes and MUST be page-aligned (`lo` = 0): the player
//  addresses a command as `winHi:offsetLo`, so a window whose low byte is not 0
//  would need arithmetic on every command. The windows must not overlap and must
//  not move while the tune plays -- the player keeps no other record of them.
//
//  WARNING: THE CALLER MUST DECLARE ZP $02-$0A. The player's scratch is remapped into
//  that range by the port (see `sidplay.inc`), and a library cannot declare ZP --
//  only a task header has `zp_base`/`zp_len`. `$02`/len 9 is what makes the
//  player's state survive the yields in the play loop; with any other region the
//  scheduler swaps it out from under a running song.
//
//  WARNING: ONE PLAYER AT A TIME, AND A STALE OWNER HEALS. `sidOwner` holds the task
//  slot of the running player ($FF = free) and `sidStop` asks it to stop. The
//  claim is a check-and-set with interrupts off -- no syscall may run inside that
//  window, since the syscall dispatcher switches tasks with `I` set -- and a
//  recorded owner whose slot is not ALIVE is taken over, because a killed
//  player never runs its hush and a plain boolean flag would lock the SID for
//  the rest of the session.
//
//  WARNING: `FLG` IS SUPPORTED -- THE TUNE'S FLAG IS PUBLISHED TO TASKS. A tune's `FLG`
//  writes its operand to `sidFlag` ($CFA3), a fixed kernel-data byte named in
//  src/tasks/kernel-data.inc, so ANY task may read it rather than only the one holding
//  the library. That is the host-poll contract the original player offered: a program
//  running alongside the music watched the byte and moved the border, ran an animation
//  or printed a line of words. `sidPlay` zeroes it when it claims the SID, so a tune
//  always starts at 0, and it is a LEVEL -- a reader that polls sees only the newest
//  value, and two changes between polls collapse into one.
//
//  WARNING: THE REPEATS ARGUMENT. `0` = repeat forever (kSidPlay then returns only
//  when hush asks it to stop), `1` = play once (the default, and what the task
//  passes when the user gives no third argument), `2`-`255` = that many plays.
//  Hush stops the player in every case, whatever the repeat value.
//
//  WARNING: THE MACHINE'S SPEED IS COMPENSATED HERE, NOT BY THE CALLER. VICE's
//  `-speed` runs the whole machine -- the SID's clock included -- faster than
//  real time, so at 200% every pitch doubles and a jiffy is half as long. Both
//  follow from `sysSpeedShift` (which `speed.com` sets, one step per doubling):
//  the tune's pitch moves one octave per step and the ticks-per-jiffy delay is
//  shifted by the same exponent. So a caller states the tempo and the transpose
//  it wants ON A REAL MACHINE, and this library cancels whatever emulator it is
//  running on. On a 100% machine both are no-ops.
//
//  WARNING: SET BOTH TRANSPOSE BYTES, AND KNOW WHY YOU WANT ONE. kArg+2/kArg+3 are
//  read at the call and an unset byte is whatever the last task left in the kArg
//  block, so a caller that wants no transpose must pass 0 in both. They are added
//  AFTER the tune's own TPS and after the speed compensation, so a tune that
//  transposes keeps it and the caller's offset rides on top. The two bytes have
//  OPPOSITE sign conventions, because each is added where the player already had a
//  field: kArg+2 is added to the HALVING COUNT, so +1 is one octave DOWN and $FF is
//  one octave UP; kArg+3 is added to the note's half-step total, so -12 is an octave
//  down (the player's own wrap carries it). Use them for the MUSIC's own reasons --
//  a tune written for a different register, an octave to suit a game's arrangement --
//  never to answer the emulator, which is this library's job.
// ==========================================

.encoding "screencode_mixed"

// (taskState/curTask/kArg/kPtr/SYS_* come from kernel-data.inc + jumptable.inc,
//  imported globally by assemble-tasks.asm -- do not re-declare them here.)

sidBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE        // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word sidEnd - sidCode       // +5:  code size
    .byte 0, 0, 0                // +7:  data size, ZP base, ZP len (callers
                                 //      declare ZP $02-$0A -- see the header)
    .word 0                      // +10: reserved (libs consume no libMask)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte sidNameEnd - sidName   // +13: name len
sidName:
    .text "sid"
sidNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(sidBinStart)

sidCode:
    // Entry table, in call-index order: base 33, so index 33 = sidPlay and
    // 34 = sidHush. `libLoad` patches each of those jump entries to the
    // address in the matching slot here.
    .word sidPlay, sidHush

// ==========================================
//  sidPlay -- kSidPlay: play a tune, blocking
// ==========================================
//  Input:  A           = mode: 0 = the image is in RAM at kPtr
//                        1 = kPtr points at the 9-byte REU-file config block
//                        2 = a .mus + .str pair, both paged from the REU (see
//                            sidPlayDual for the 20-byte block)
//                        3 = MIRROR: one paged tune, every register write going
//                            to this stream's chip AND to the chip named in
//                            kArg+6/+7 (page-aligned; $DF00 is the REU)
//                        4 = one paged tune written to the chip named in
//                            kArg+6/+7 alone (page-aligned), so the right half of a
//                            pair can be heard on its own chip. 5 and up are refused.
//          kPtr/kPtr+1 = mode 0: the .mus image, INCLUDING its 2-byte load
//                        address (the song proper starts at +2)
//                        mode 1/3: the config block described in the header
//          kArg        = delay: scheduler ticks slept per jiffy AT 100% (0 -> 1)
//                        -- this library scales it by the machine's speed
//          kArg+1      = repeats: 0 = forever, 1 = once, 2-255 = that many
//          kArg+2      = transpose, octaves: signed, 0 = none, +1 = ONE OCTAVE DOWN
//                        ($FF = one octave up: added to the player's halving count)
//                        ON TOP OF the automatic speed compensation
//          kArg+3      = transpose, semitones: signed, 0 = none, -12 = one octave down
//          kArg+4      = start jiffy, low byte: the jiffies played SILENTLY before the
//          kArg+5      = start jiffy, high byte: music is heard (0 = the first row).
//                        The format has no seek, so the pass runs from the first row
//                        with the volume masked -- a caller that does not want that
//                        MUST write 0 to both. Unset, they hold whatever the last
//                        kernel call left in the block, and the tune starts part-way in
//          kArg+6      = mode 3: the mirrored chip's base, low byte (must be 0)
//          kArg+7      = mode 3: ... and its page ($DE for $DE00)
//  Output: C = 0 the tune was played and the SID hushed
//          C = 1 refused -- another task is already playing
//  Clobbers: A, X, Y, kArg+0/+1 (the loop sleeps through kArg+1)
//  Returns with the SID silent and `sidOwner` released. Claiming the SID also
//  zeroes the published tune flag (`sidFlag`), so a reader never sees the value a
//  previous tune left behind.
//  WARNING: NOTHING may touch the player's state until the SID is OURS. The mode byte and the
//  config copy below are library data that a RUNNING player dereferences on every command, so
//  a caller that is about to be refused must not have written them -- the owner test comes
//  first, and the mode rides on the stack across it. (The refusal path is ordinary: `gortris`,
//  `godzi` and `grknoid` all retry a busy SID, `grknoid` every ~1 s.)
sidPlay:
    pha                          // the mode, across the ownership test
    php
    sei
    lda sidOwner
    cmp #$FF
    beq sidClaim
    tax
    lda taskState,x              // the recorded owner: is it still ALIVE?
    beq sidClaim                 // no -- it died without husking: take over
    plp
    pla                          // refused: drop the parked mode and say so
    sec
    rts                          // C=1: somebody else owns the SID
sidClaim:
    lda curTask
    sta sidOwner
    lda #0
    sta sidStop                  // a fresh player has nothing to stop for
    sta sidFlag                  // ...and no tune has written its flag yet
    sta sidFlag2                 //   ...in either stream's byte
    ldx #3                      // ...and no measure has been declared yet, in either
sidNoMsr:                    //   stream: a reader must not see the last tune's
    sta sidMeasure,x            //   declaration
    dex
    bpl sidNoMsr
    sta sidResident              // ...and the play starts on the left stream, so a
                                 //   mono tune's FLG lands in sidFlag, not sidFlag2
    sta sidplay.SidChipLo        // A is 0: the base of chip 1 is $D400 ...
    sta sidChip2Lo               // ...and no second chip is published
    sta sidChip2Hi
    sta sidplay.SidMirrorHi      // ...and one chip is written until a mode says otherwise
    lda #1
    sta sidStreamCount           // until a dual call says otherwise
    lda #$d4                     // every register write goes through the base
    sta sidplay.SidChipHi
    plp
    pla                          // A = the mode, now that it may be acted on
    cmp #2
    beq sidPlayDual
    cmp #1
    bne spNotMono1
    jmp sidPlayStream            // past the mirror handler, out of branch range
spNotMono1:
    cmp #3
    bne spNotMirror
    jmp sidPlayMirror
spNotMirror:
    cmp #4
    beq sidPlayOneChip
    cmp #0
    bne sidPlayBad               // 5+ is a caller error: refuse, do not guess
    lda #0                       // mode 0: the image is in RAM at kPtr
    sta sidplay.StreamMode
    lda kPtr
    sta sidTuneLo
    sta sidplay.SidBaseLo
    lda kPtr+1
    sta sidTuneHi
    sta sidplay.SidBaseHi
    jmp sidPlayGo

//  A = 4: ONE paged tune, written to the chip the caller names in kArg+6/+7 -- the
//  mode that lets a task play the right half of a pair on its own chip. The base is
//  published like a dual play's, so a hush, `sidrst` or `kill` can still reach the
//  chip after the player is gone. Page-aligned only: the register offset is shared
//  between the base's page and the tune's windows. $DF00 is the REU.
sidPlayOneChip:
    lda kArg+6
    bne sidPlayBad               // page-aligned bases only
    lda kArg+7
    beq sidPlayBad               // no chip named
    cmp #$df
    beq sidPlayBad               // $DF00 belongs to the REU
    sta sidplay.SidChipHi
    sta sidChip2Hi               // published, so a hush can find it
    lda #0
    sta sidplay.SidChipLo        // the base's low byte is zero
    sta sidChip2Lo
    jmp sidPlayStream
sidPlayBad:
    lda #$FF                     // the claim must be given back, or the SID is
    sta sidOwner                 //   locked out for the rest of the session
    sec
    rts

//  A = 2: a .mus + .str pair, BOTH paged out of the REU -- a pair is never
//  buffered. The caller's 20-byte block is copied into the library first, so a
//  restart does not depend on kPtr and the hush can reach the second chip's base.
//  Layout: each stream is NINE CONTIGUOUS bytes (its 3-byte FS offset, then its
//  three windows as lo,hi), the left stream first, then the right, then the
//  second chip's base at +18/+19 -- sidInstallStream copies a stream in one go.
//  Refused (C=1) when a window is not page-aligned, or the base is not a legal
//  SID page: $DF belongs to the REU.
sidPlayDual:
    ldy #19
spdCopy:
    lda (kPtr),y
    sta sidCfg,y
    dey
    bpl spdCopy
    lda sidCfg+19
    beq sidPlayBad               // $00xx is zero page and the stack, not a chip
    cmp #$df
    beq sidPlayBad               // $DF00 belongs to the REU
    lda sidCfg+18
    and #$1f
    bne sidPlayBad
    ldx #0
spdWinL:
    lda sidCfg+3,x               // the left stream's three windows
    bne sidPlayBad
    inx
    inx
    cpx #6
    bne spdWinL
    ldx #0
spdWinR:
    lda sidCfg+12,x              // ... and the right stream's
    bne sidPlayBad
    inx
    inx
    cpx #6
    bne spdWinR
    lda sidCfg+18
    sta sidChip2Lo
    lda sidCfg+19
    sta sidChip2Hi
    lda #2
    sta sidStreamCount
    jmp sidPlayGo
//  A = 3: MIRROR -- ONE streamed tune written to BOTH chips. The stream's own chip
//  is $D400 as always and kArg+6/+7 name the second chip's base, which must be
//  page-aligned (sidOut reuses the register offset for both chips) and is refused
//  otherwise; $DF00 is the REU. The two chips are then written four instructions
//  apart, so unlike a pair they cannot differ in phase or pitch at all -- which is
//  what makes this the mode to prove a pair against. Everything else is the mode-1
//  path: a mirrored play is always paged, never buffered.
sidPlayMirror:
    lda kArg+6
    bne sidPlayBad               // page-aligned bases only
    lda kArg+7
    beq sidPlayBad               // no second chip named
    cmp #$df
    beq sidPlayBad               // $DF00 belongs to the REU
    sta sidplay.SidMirrorHi
    lda kArg+6
    sta sidChip2Lo
    lda kArg+7
    sta sidChip2Hi
    jmp sidPlayStream
sidPlayStream:
    lda #1                       // a paged image has no window filled yet (the page
    sta sidplay.StreamMode       //   tag alone cannot say that: every value 0-255 is a
    lda #0                       //   real page). SidBase needs no clearing -- it is
    sta sidplay.StreamValid      //   read only under StreamMode = 0.
    sta sidplay.StreamValid+1
    sta sidplay.StreamValid+2
    ldy #8
spsCopy:
    lda (kPtr),y                 // +0..+8: the file offset, then the three windows
    sta sidplay.StreamPtrLo,y
    dey
    bpl spsCopy
sidPlayGo:
    //  Latch the arguments into library data: kArg+1 is the sleep's own
    //  argument, so it cannot double as the repeat counter.
    lda kArg
    bne sidDelayOk
    lda #1                       // a delay of 0 ticks would be a tight loop
sidDelayOk:
    jsr sidScaleDelay            // ...and the machine's speed scales it
    sta sidDelay
    lda kArg+1
    sta sidRepeats
    lda kArg+2                   // transpose, in addition to the tune's own TPS
    clc
    adc sysSpeedShift            // ...and to the machine's own pitch shift,
    sta sidplay.DataPitchOct     //   whose +1 in this field is one octave down
    lda kArg+3
    sta sidplay.DataPitchSemi
    lda kArg+4                   // the jiffies to play silently before the music is
    sta sidFoldLo                //   heard: a caller's start row, in the tune's own
    lda kArg+5                   //   clock. Latched HERE, before any DMA can walk
    sta sidFoldHi                //   over the kArg block's tail
    lda #$ff
    sta sidplay.VolMask          // every play starts audible
    jsr sidplay.sidDetectVideo  // which video standard's clock this machine has -- the
                                //   archive's table is the NTSC one, so a PAL machine needs
                                //   the PAL copy (measured once, so this is free after it)
    jsr sidSongInitAll           // the first play needs INIT_SONG too -- see below
    //  WARNING: The song MUST be initialised BEFORE the first tick. The loop's
    //  `SID_STATUS & 7` test reads the voice state INIT_SONG sets up, so
    //  without this the very first jiffy looks like "all three voices halted"
    //  and a player called with repeats 1 stops immediately, silently. The
    //  restart path has its own INIT_SONG call, so this one is easy to lose when
    //  the body moves -- it must stay here, on the first-play path.
    //  --- fast-forward: play the pass silently up to the caller's start jiffy ---
    //  A caller that wants the music to begin at a row the tune reaches only after
    //  K jiffies has no seek available -- the format has none -- so the pass is
    //  played from the first row with the volume masked, one jiffy after another,
    //  as fast as the CPU allows. Every command takes effect, so the sound state at
    //  the end is the tune's own, and the published jiffy count is already K, which
    //  is what the caller's playhead reads. Only the SID's own envelope generators
    //  run at the compressed speed, so a note already sounding when the mask lifts
    //  is caught earlier in its envelope than a timed pass would leave it.
sidFold:
    lda sidFoldLo
    ora sidFoldHi
    beq sidLoop
    lda #$f0
    sta sidplay.VolMask
sidFoldJif:
    jsr sidplay.sidTickAll       // one jiffy, silently
    lda sidFoldLo
    bne sidFoldDec
    lda sidFoldHi
    beq sidFoldDone
    dec sidFoldHi
sidFoldDec:
    dec sidFoldLo
    jmp sidFoldJif
sidFoldDone:
    lda #$ff
    sta sidplay.VolMask
sidLoop:
    lda sidStop
    bne sidStopNow               // hush asked us to stop: do not touch the SID
    jsr sidplay.sidTickAll       // one jiffy of the song, every stream
    lda sidStop
    bne sidStopNow
    lda sidStill                 // set by sidTickAll while each stream is resident
    bne sidSing                  // voices still sounding
    //  The song has finished. One fewer repeat, or round again.
    lda sidRepeats
    beq sidRestart               // 0 = forever
    dec sidRepeats
    beq sidStopNow               // that was the last play
sidRestart:
    jsr sidSongInitAll
    jmp sidLoop
sidSing:
    lda sidDelay
    sta kArg+1                   // sysSleep's count (kArg+1)
    lda #SYS_SLEEP
    jsr syscall                  // never a tight loop -- this also makes the
    jmp sidLoop                  //   ZP contract above load-bearing
sidStopNow:
    jsr sidplay.sidHush          // silence every chip, whatever the repeat value was
    lda #0
    sta sidChip2Lo               // no dual play is running any more
    sta sidChip2Hi
    lda #$FF
    sta sidOwner                 // released only here, by the player itself
    clc
    rts

//  sidScaleDelay -- A = ticks slept per jiffy at 100% (never 0) -> A scaled
//  by the machine's speed, so the tune's tempo is the same in REAL time on
//  any machine. A faster machine's jiffies are shorter, so it must sleep MORE
//  ticks per jiffy: a positive sysSpeedShift is a left shift. The result
//  saturates at 255 and is floored at 1 -- a delay of 0 would be a tight loop,
//  which is the one thing this loop must never become.
sidScaleDelay:
    ldy sysSpeedShift
    beq sdsRet
    bmi sdsDown
sdsUp:
    asl
    bcs sdsMax
    dey
    bne sdsUp
    rts
sdsMax:
    lda #255
    rts
sdsDown:
    lsr
    iny
    bne sdsDown
    cmp #1
    bcs sdsRet
    lda #1
sdsRet:
    rts

//  Start (or restart) every configured stream. Mono is the old path unchanged:
//  the live stream block already holds the caller's config.
sidSongInitAll:
    lda sidStreamCount
    cmp #2
    beq siaDual
    jmp sidSongInit
siaDual:
    lda #0                       // the left stream, on $D400
    sta sidResident
    ldx #0
    jsr sidInstallStream
    jsr sidSongInit
    lda #0                       // ... saved into stream A's own shadow slot
    jsr sidplay.sidStateSave
    lda #1
    sta sidResident
    ldx #9                       // the right stream is sidCfg's second nine bytes
    jsr sidInstallStream
    jmp sidSongInit

//  sidInstallStream -- X = 0 for the left stream, 9 for the right: copy that
//  stream's nine bytes -- its FS offset and three windows -- out of sidCfg into
//  the live stream block and set the chip it writes. $08/$09 is free here
//  (sidInitSong fills it when it pages window 0).
sidInstallStream:
    txa
    clc
    adc #<sidCfg
    sta $08
    lda #>sidCfg
    adc #0
    sta $09
    ldy #8
sisCopy:
    lda ($08),y
    sta sidplay.StreamPtrLo,y
    dey
    bpl sisCopy
    lda #0                       // no window is loaded yet, so the first fetch
    sta sidplay.StreamValid      //   fills all three
    sta sidplay.StreamValid+1
    sta sidplay.StreamValid+2
    lda #1
    sta sidplay.StreamMode       // both streams are paged out of the REU
    cpx #0
    bne sisRight
    lda #0
    sta sidplay.SidChipLo
    lda #$d4
    sta sidplay.SidChipHi
    rts
sisRight:
    lda sidCfg+18
    sta sidplay.SidChipLo
    lda sidCfg+19
    sta sidplay.SidChipHi
    rts

//  Start (or restart) the song: X/Y = the song's first byte.
sidSongInit:
    lda sidplay.StreamMode
    beq ssiRam
    jsr sidplay.sidStreamBegin   // X/Y = the size words, at file offset 2
    jmp ssiGo
ssiRam:
    lda sidTuneLo
    clc
    adc #2
    tax
    lda sidTuneHi
    adc #0
    tay
ssiGo:
    jsr sidplay.sidInitSong      // X/Y = song start
    lda #$07
    sta sidplay.SID_STATUS       // enable all three voices
    rts

// ==========================================
//  sidHush -- kSidHush: silence the SID, and stop a running player
// ==========================================
//  Input: none.  Output: none.  Clobbers: A, X, Y (the body's hush writes the
//  SID registers and nothing else).
//
//  Safe to call with no tune loaded, from any task, at any time: with no player
//  running it is a plain silence, which is what `sidrst`-style cleanup and a
//  demo's exit path want. With a player running it also raises `sidStop`, and
//  the player hushes and releases the SID as it leaves the loop.
//
//  WARNING: The owner is NOT cleared here. Clearing it would let a third task claim
//  the player while the current one is still inside the loop -- the owner is
//  released by the player itself, or reclaimed by liveness in `sidPlay`.
sidHush:
    php
    sei
    lda sidOwner
    cmp #$FF
    beq sidHushIdle              // nobody playing: just silence the chip
    lda #1
    sta sidStop
sidHushIdle:
    plp
    jmp sidplay.sidHush          // tail call -- silences all three voices

// ==========================================
//  Library data (one copy, shared by every instance -- which is what makes the
//  exclusivity above possible, and why only one task may play at a time)
// ==========================================
sidOwner:    .byte $FF           // playing task's slot, $FF = the SID is free
sidStop:     .byte 0             // non-zero -> the player should stop and hush
sidTuneLo:   .byte 0             // the tune image (the caller's buffer)
sidTuneHi:   .byte 0
sidDelay:    .byte 1             // ticks slept per jiffy
sidRepeats:  .byte 1             // 0 = forever, else plays remaining
sidFoldLo:   .byte 0             // jiffies to play silently before the music starts
sidFoldHi:   .byte 0             //   (the caller's start row, in the tune's clock)
sidStreamCount: .byte 1          // 1 = one stream, 2 = a .mus + .str pair
sidResident: .byte 0             // which stream's state the library holds (0 = the left)
sidStill:    .byte 0             // non-zero -> a stream still has a voice on
sidXferDir:  .byte 0             // 0 = live state -> shadow, 1 = shadow -> live state
sidSlotIdx:  .byte 0             // sidSlot: the shadow slot being addressed (0 = left, 1 = right)
sidSlotLo:   .byte 0             // ... and its REU address
sidSlotHi:   .byte 0
sidHushRound: .byte 0            // sidHush: 0 = chip 1's pass, 1 = the second chip's
sidCfg:      .fill 20, 0         // a dual play's config, kept for restarts and the hush

// The player publishes each voice's next-command pointer here for a playhead:
// WorkNxtCmdLo[3] at SID_POS_BLOCK, WorkNxtCmdHi[3] at SID_POS_BLOCK+3. A reader
// (musedit) maps the pointer to the sounding event's row, and reads it only while
// its own child is inside kSidPlay. Fixed RAM, pinned by an assert in main.asm.
// WARNING: THE VALUE IS A FILE OFFSET, not a RAM address. The player addresses a
// command as base + offset (a RAM image) or as a window + the offset's low byte (a
// tune paged out of the REU), so only the offset means anything in both modes. A
// reader that walks the image itself holds addresses, and must subtract the image
// base before comparing -- see musedit's muHistAdd.
// SID_POS_BLOCK itself is in src/kernel/kernel-shared.inc (via kernel-data.inc).
// The block is CONTIGUOUS and belongs to the player alone: +0..+5 hold each
// voice's next-command offset (lo at +0, hi at +3) and +6..+7 hold the jiffies
// it has played in this pass. Address it by these offsets, never by arithmetic on the
// base -- the kernel's tickCount sits immediately after at +8, so a reader that
// counts one field too far reads a free-running counter and a row rate ten times out.
.const SID_POS_TICK = SID_POS_BLOCK + 6

// The flag byte a tune's FLG command writes. It is NOT here: it is kernel data at
// $CFA3, published to tasks as `sidFlag` in src/tasks/kernel-data.inc, so that any
// task can read it rather than only the one holding the library. This player is
// the only writer, `sidPlay` zeroes it when it claims the SID, and nothing in the
// kernel reads it.

.import source "sidplay.inc"

.label sidEnd = *
