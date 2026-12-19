// ==========================================
//  musedit-ovfile.inc -- overlay: startup, the tune file and the pair
// ==========================================
//  Assembled at the window. Its entries are reached through the resident stubs in
//  musedit.inc; it calls resident code only (the kernel calls, the window service,
//  the drawing). Nothing here is written to.

// --- muStartOv -- the startup sequence after the screen and the overlay files ---
//  Runs from this overlay: the names, the load, the pair and the view are in this
//  same piece, and everything else it calls is resident code. A refusal never
//  returns: muFatal and muPtrRefuse hold the screen and leave.
muStartOv:
    jsr muMsgOpen               // the printed text is the REU file `msgs`, not code
    bcc muSoMsgReady
    muSet(MU_STRLO, <muSFallback)
    muSet(MU_STRHI, >muSFallback)
    jmp muFatal                 // with no file there is nothing else to say
muSoMsgReady:
    jsr muWsInit                // the undo stack lives in this slot's REU workspace
    jsr muSidCheckOv            // C=1: another task is using sid.lib -- report it
    bcc muSoSidFree             //   on OUR screen, before any library is touched
    lda #M_NO_PLAYER
    jsr muMsgSet
    jmp muFatal
muSoSidFree:
    jsr muParseNameOv           // C=1: no name, too long, or a '.' in it
    bcc muSoNameOk
    jmp muBadName
muSoNameOk:
    jsr muNameSetupOv           // <base>.mus, in screen codes
    jsr muPairProbe             // a <base>.str beside the tune makes it a pair
    jsr muPtrInit               // the pointer, or a refusal when there is no mouse
    jsr muWinInit               // the three read windows, taken once for the session
    bcc muSoWinTaken
    lda #M_NO_WIN               // no pool room for them: without windows the grid
    jsr muMsgSet
    jmp muPtrRefuse             //   cannot read the image at all
muSoWinTaken:
    jsr muHeapPtrs              // the pointers into the instance buffer's arrays
    jsr muLoadOv                // the tune, or a refusal when it cannot be had
    bcc muSoMainGo
    jmp muPtrRefuse             // muLoadOv left the reason in MU_STR
muSoMainGo:
    jsr muPairNewOv             // `2` on the command line: the second half exists too
    php                         // its answer, across the rest of the setup
    jsr muPairBOv               // and a pair has BOTH working files before any play
    php                         // its answer too, above muPairNewOv's
    jsr muTuneViewOv            // the image's own windows, player and row unit
    jsr muMusicInitOv           // spawn the music child
    lda #$18                    // the armed length: a 16th until the bar says
    sta muDurArm                //   otherwise
    lda #4
    sta muKbdOct                // the note keys start at the middle octave
    jsr muDrawAll
    plp
    bcc muSoPairOk
    lda #M_NO_SCR               // half two's working copy could not be made, so the
    jsr muMsgSet                //   tune is the single-chip one it was
    jsr muStatus
muSoPairOk:
    plp
    bcc muSoKeyGo
    lda #M_NO_SCR               // that half's working copy could not be made: the tune
    jsr muMsgSet                //   starts as the single-chip one it was
    jsr muStatus
muSoKeyGo:
    rts

// --- muParseNameOv -- copy the base name out of the argument area ---
//  Out: C=1 when there is no name, it is 8+ characters, or it carries a '.'. The
//  name is a BASE name: muNameSetupOv appends .mus/.wrk/.tmp to it, so any extension on
//  the command line would become a second one (a save would create "x.mus.mus"). The
//  loader copied the command line into the instance buffer's first 64 bytes, so it
//  is read before any field is written. A `2` after the name asks for a two-chip
//  tune, which muPairNewOv builds when there is no <base>.str to be the pair already.
muParseNameOv:
    ldy #0
muPnScanOv:
    lda (dataPtr),y
    beq muPnEndOv                 // NUL terminator
    cmp #MU_SPACE
    beq muPnEndOv                 // first argument ends
    cmp #'.'
    beq muPnBadOv                 // any extension is refused: we add our own
    iny
    cpy #8
    bcc muPnScanOv
muPnEndOv:
    cpy #8
    bcs muPnBadOv
    cpy #0
    beq muPnBadOv
    sty muNameLen
    ldy #0
muPnCopyOv:
    cpy muNameLen
    beq muPnDoneOv
    lda (dataPtr),y
    sta muName,y
    iny
    jmp muPnCopyOv
muPnDoneOv:
    lda #0
    sta muName,y
    ldy muNameLen               // and whatever follows the name, for the pair request
muPpLpOv:
    lda (dataPtr),y
    beq muPnRtsOv
    cmp #'2'
    beq muPpYesOv
    iny
    cpy #24                     // the loader's argument area is 64 bytes long
    bcc muPpLpOv
muPnRtsOv:
    clc
    rts
muPpYesOv:
    inc muWant2                 // `run musedit <name> 2`: a two-chip tune
    clc
    rts
muPnBadOv:
    sec
    rts

// --- muNameSetupOv -- the FS names: the base name with .mus, .wrk, .tmp, .str and
//     .wrs on the end ---
//  FS names are SCREEN CODES, so the letters come from character literals under
//  the file's encoding, not from a PETSCII string. A 7-character base reaches
//  exactly the 11 the filesystem allows, so all five names fit; the byte after a
//  name is the NUL and is never written, because a shorter name never reaches it
//  and the buffers are zeroed image data.
//  The extensions are one string of three letters per name, in name order, so Y is
//  the LETTER position and muExtTab+0, +3, +6, +9 and +12 are the five rows -- one
//  Y addresses all five names and the three letters are one loop, not fifteen stores.
muNameSetupOv:
    ldx #0
muNsLpOv:
    cpx muNameLen
    beq muNsExtOv
    lda muName,x
    sta muFsName,x
    sta muSFName,x
    sta muTmpName,x
    sta muFsName2,x
    sta muSFName2,x
    inx
    bne muNsLpOv                  // a 7-character name ends the loop, never wraps
muNsExtOv:
    lda #'.'
    sta muFsName,x
    sta muSFName,x
    sta muTmpName,x
    sta muFsName2,x
    sta muSFName2,x
    inx
    ldy #0
muNsChOv:
    lda muExtTab,y              // '.mus': m, u, s by letter position
    sta muFsName,x
    lda muExtTab+3,y            // '.wrk'
    sta muSFName,x
    lda muExtTab+6,y            // '.tmp'
    sta muTmpName,x
    lda muExtTab+9,y            // '.str'
    sta muFsName2,x
    lda muExtTab+12,y           // '.wrs'
    sta muSFName2,x
    inx
    iny
    cpy #3
    bne muNsChOv
    rts

// --- muScrOpenOv -- kReuOpen <base>.wrk, creating it the first time; hidden ---
//  Out: C=0 muSFrec holds its record; C=1 it is not there and could not be made.
muScrOpenOv:
    jsr muSoOpenOv
    bcc muSoHidOv                 // it is there: reuse it, at whatever size it has
    jsr muSFArg
    lda #0
    sta kArg+2
    lda #MU_SCR_PAGES
    sta kArg+3                  // size = pages x 256
    jsr kReuCreate
    bcc muScrOpenOv               // kReuCreate hands back no record, so open it again
    rts                         // no room, or the FS refused it
muSoHidOv:
    jsr muSFArg                 // a work file: dir does not list it. Under SEI from the
    sei                         //   lookup on, the page kReuFindFile read is still in
    jsr kReuFindFile            //   reuDirBuf; A = the page, Y = the entry's offset
    pha
    lda reuDirBuf,y
    ora #REU_FS_F_HIDDEN
    sta reuDirBuf,y
    pla
    sec
    jsr kReuDirPageDma          // the page written back
    cli
    clc
    rts
muSoOpenOv:                       // kReuOpen the scratch file into muSFrec; C as it returns
    jsr muSFArg
    lda #<muSFrec
    sta kPtr
    lda #>muSFrec
    sta kPtr+1
    jmp kReuOpen
// --- muHalfSwapOv -- the two halves' names, records and lengths change places ---
//  The editor edits ONE half at a time, and every routine that opens, pages or saves
//  a tune reads block A -- so a half switch is one exchange and none of them needs to
//  know there are two. The length words go with it: MU_LEN is the image's own, kept
//  up to date by every edit, so a half that waits must be handed back its own. So
//  does the unsaved-changes flag: muDirty is the half on screen's and muDirtyB the
//  waiting one's, which is what lets a save write both and a quit warn about both.
//  The undo stack is emptied: a record patches the image the edit was made in, which
//  is the other half's now.
//  Clobbers A, X, Y.
muHalfSwapOv:
    ldx #0
mhsLpOv:
    lda muSsA,x
    pha
    lda muSsB,x
    sta muSsA,x
    pla
    sta muSsB,x
    inx
    cpx #(muSsB - muSsA)
    bne mhsLpOv
    ldx #0
    ldy #MU_LEN                 // MU_LEN, MU_LEN+1, MU_FLEN, MU_FLEN+1, in order
mhsLenOv:
    lda (dataPtr),y
    pha
    lda muLen2,x
    sta (dataPtr),y
    pla
    sta muLen2,x
    iny
    inx
    cpx #4
    bne mhsLenOv
    lda muDirty                 // the edits belong to the half that was made in it
    pha
    lda muDirtyB
    sta muDirty
    pla
    sta muDirtyB
    ldx #3
    lda #0
mhsClrOv:
    sta muUndoTop,x
    dex
    bpl mhsClrOv
    rts

// --- muWrsMakeOv -- the half on screen's working file, built from its own file ---
//  Called with the swap already done, so the name and record it uses belong to the
//  half on screen. A stale working file goes first: an earlier session's image is
//  not this half's music.
//  Out: C=0 the working file holds the image; C=1 MU_STR holds the reason.
muWrsMakeOv:
    jsr muSFArg
    jsr kReuDelete
    jsr muFsArg
    jsr muFrecPt
    jsr kReuOpen
    bcs mwmNoStrOv
    jsr muLdPullOv
    bcs mwmRtsOv
    jmp muLdCheckOv               // it has to be a tune before the walk reads it
mwmRtsOv:
    rts
mwmNoStrOv:
    lda #M_NOSTR
    jsr muMsgSet
    sec
    rts

// --- muHalfKeyOv -- V: the other half of a pair, on screen and under the keys ---
//  A pair is one tune in two files and the editor edits one at a time: the exchange
//  puts the other half's names, record and lengths in place, its working file is
//  built on the first visit and reused after it (so edits made before a switch are
//  still its own), and the view is re-derived and redrawn at the window row and offset
//  the other half was left at -- its own top only when it ends above that row.
//  A mono tune has no second half, and the music cannot be switched under the player.
muHalfKeyOv:
    lda muPair
    bne mhkGoOv
    lda #M_NOSTR
    jmp muMsgGo
mhkGoOv:
    jsr muPlaying               // the music is the half on screen's own, so a switch
    bcs mhkRtsOv                  //   under it would leave the other half silent: stop first
    lda muHalf
    eor #1
    sta muHalf
    jsr muHalfSwapOv
    lda muHalf
    beq mhkShowOv                 // the left half's working file has been there all along
    ldy #MU_LEN                 // and a length of 0 says this half was never built
    lda (dataPtr),y
    iny
    ora (dataPtr),y
    bne mhkShowOv
    jsr muWrsMakeOv
    bcc mhkShowOv
    jsr muHalfSwapOv              // no working file: back to the half that has one
    lda muHalf
    eor #1
    sta muHalf
    jsr muWinReset              // muWrsMakeOv filled a window from the OTHER half's file,
    jmp muStatus                //   and the page tag it left would serve those bytes to
                                //   this half: forget every window's contents
mhkShowOv:
    jsr muTuneViewOv
    jsr muRedrawAll             // the window keeps its row and its offset: a switch
    ldx #0                      //   shows the other half where the first one was,
    lda muLnTbHi,x              //   so pressing V twice comes back to the same place.
    cmp #$ff                    //   MU_LNTB is indexed by band line, 0 = the top one
    bne mhkDoneOv
    lda #0                      // the other half ends above that row, so its top is
    sta muTop                   //   all it has to show
    sta muTop+1
    sta muToff
    jmp muRedrawAll
mhkDoneOv:
    rts
mhkRtsOv:
    rts

// --- muPairBOv -- a pair's second half is opened at startup ---
//  SPACE plays both halves, so both working files have to exist before the first
//  play. Half two's is built here exactly as the V switch builds it, and the blocks
//  are exchanged back so the editor still edits half one. A half whose record is
//  already set has its working file -- `run musedit <name> 2` made it, or an earlier
//  session did -- so it is left alone.
//  Out: C=1 half two's working copy could not be made (the tune stays one half).
muPairBOv:
    lda muPair
    beq mpbOkOv                   // one half: nothing to open
    lda muHalf
    bne mpbOkOv                   // (the editor only ever starts on the left half)
    jsr muHalfSwapOv              // the names and records become half two's
    clc                         // C=0: a working file already there is no failure
    lda muSFrec+3               //   (muHalfSwapOv returns C=1). The working file's
    ora muSFrec+4               //   filesystem base: 0 means this half has never
    bne mpbBackOv                 //   had a working copy
    jsr muWrsMakeOv               // build it from <base>.str (C=1 when it cannot)
    bcc mpbBackOv
    lda #0                      // it could not be made: this is one half after all, so
    sta muPair                  //   V refuses and SPACE plays what there is. LDA/STA
mpbBackOv:                        //   leave the carry alone, so it still says "failed"
    php                         // its answer, across the exchange back
    jsr muHalfSwapOv
    plp
    rts
mpbOkOv:
    clc
    rts

// --- muPairNewOv -- `run musedit <name> 2`: make the second half exist ---
//  A pair is normally the two files being there, but a tune that does not exist yet
//  has neither, so the request is what creates them: half two's working copy is filled
//  with the same blank tune half one starts from, and the pair flag is what makes V
//  act. Saving half two is what writes its <base>.str.
//  Out: C=0 a pair (or one chip was asked for); C=1 half two's working copy could not
//  be made, and the tune starts as the single-chip one it was.
muPairNewOv:
    lda muWant2
    bne mpnGoOv
    clc
    rts
mpnGoOv:
    lda muPair
    bne mpnOkOv                   // <base>.str is there: the pair is real already
    jsr muHalfSwapOv              // the names block becomes half two's
    lda #1
    sta muHalf
    jsr muScrOpenOv
    bcs mpnBackOv
    jsr muLnGoOv                  // the blank tune, into half two's working copy
    bcs mpnBackOv
    clc
mpnBackOv:
    php                         // the answer, across the exchange back
    jsr muHalfSwapOv
    lda #0
    sta muHalf
    plp
    bcc mpnMadeOv
    rts
mpnMadeOv:
    inc muPair
mpnOkOv:
    clc
    rts

// --- muSidCheckOv -- C=1 when another task is using sid.lib ---
//  libStartPage is $FF until the library is actually LOADED, and only a load
//  puts pages there; musedit declares sid.lib but does not call it until it
//  plays, so a loaded sid.lib means some other task is playing. libRefCount
//  cannot answer this: the loader counts EVERY declared library, musedit's own
//  declaration included. The shell refuses `run` of a task that declares
//  sid.lib while it is loaded, so this covers the spawn paths that bypass the
//  shell -- another task's kDynLoad.
muSidCheckOv:
    lda libStartPage+LIB_SID
    cmp #$ff
    beq muScFreeOv
    sec
    rts
muScFreeOv:
    clc
    rts

// --- muLoadOv -- the tune the name stands for, or a new one ---
//  Out: C=0 the working file holds the image; C=1 MU_STR holds the reason.
muLoadOv:
    lda reuFsEnabled            // kReuOpen's code 6 means not found OR no FS, so
    cmp #REU_FS_SIGNATURE       // presence has to be its own test -- otherwise every
    beq muLdTryOv                 // new tune would be refused as a missing filesystem
    jmp muSvNoFs                // M_NO_FS, C=1
muLdTryOv:
    jsr muFsArg
    jsr muFrecPt
    jsr kReuOpen
    bcc muLdOpenOv
    jmp muLdNewOv                 // not there: a new tune
muLdOpenOv:
    jsr muLdPullOv                // the opened record's file becomes the working image
    bcs muLdBadOv
    jmp muLdCheckOv
muLdBadOv:
    sec
    rts

// --- muLdPullOv -- the opened record's file becomes the working image ---
//  In: the tune file's record is the instance buffer's (muFrecPt's), and nothing
//  depends on the working file's contents. Out: C=0 the working file holds the
//  image; C=1 MU_STR holds the reason.
//  The whole file is the image, so its record's size is both the length and what
//  is on disk; the copy fills the working file from it.
muLdPullOv:
    //  --- the file's size is the record's first two bytes ---
    jsr muFrecPt
    ldy #0
    lda (kPtr),y
    ldy #MU_FLEN
    sta (dataPtr),y
    ldy #1
    lda (kPtr),y
    ldy #MU_FLEN+1
    sta (dataPtr),y
    //  --- the image is the whole file ---
    ldy #MU_FLEN
    lda (dataPtr),y
    ldy #MU_LEN
    sta (dataPtr),y
    ldy #MU_FLEN+1
    lda (dataPtr),y
    ldy #MU_LEN+1
    sta (dataPtr),y
    jsr muScrOpenOv
    bcs muLdNoScrOv
    jsr muLdCopyOv                // the tune's pages -> the working file
    bcs muLdNoScrOv
    clc
    rts
muLdNoScrOv:
    lda #M_NO_SCR
    jsr muMsgSet
    sec
    rts

// --- muLdCopyOv -- the tune file's pages go into the working file ---
//  Window 0 is the bounce buffer: page p of <base>.mus is read into it and written
//  to page p of <base>.wrk. A short last page is zeroed behind the data, which is
//  what a save writes back, so an untouched file still round-trips byte for byte.
muLdCopyOv:
    jsr muLdPages               // A = the pages MU_LEN needs, C=1 too big
    bcs muLcBadOv
    sta muScrCnt
    lda #0
    sta muScrPg
muLcLpOv:
    jsr muRecArg
    lda muScrPg
    jsr muPgArg
    jsr muWin0Ptr
    jsr kReuReadAt
    bcs muLcBadOv
    lda kArg+7                  // a full page: nothing to zero
    bne muLcWroteOv
    ldy kArg+6                  // a short one: zero from the end of the data, and
    lda #0                      //   the wrap at 256 ends the loop
muLcZeroOv:
    sta (kPtr),y
    iny
    bne muLcZeroOv
muLcWroteOv:
    lda muScrPg
    sta muWinPg                 // window 0 now holds this page of the working file
    ldx #0
    jsr muWinFlush
    inc muScrPg
    dec muScrCnt
    bne muLcLpOv
    clc
    rts
muLcBadOv:
    sec
    rts


// --- muLdNewOv -- the blank tune a name with no file stands for ---
muLdNewOv:
    jsr muScrOpenOv
    bcs muLdNoScrOv
muLnGoOv:
    jsr muWin0Ptr
    ldy #0
muLdNewLpOv:
    lda muNewTune,y
    sta (kPtr),y
    iny
    cpy #(muNewTuneEnd - muNewTune)
    bne muLdNewLpOv
    lda #0                      // the page behind the header is zeroes
muLdNewZOv:
    sta (kPtr),y
    iny
    bne muLdNewZOv
    lda #0
    sta muWinPg                 // window 0 holds page 0 of the working file
    ldx #0
    jsr muWinFlush
    ldy #MU_LEN
    lda #<(muNewTuneEnd - muNewTune)
    sta (dataPtr),y
    lda #0
    ldy #MU_LEN+1
    sta (dataPtr),y
    ldy #MU_FLEN                // nothing on disk yet
    sta (dataPtr),y
    ldy #MU_FLEN+1
    sta (dataPtr),y

// --- muLdCheckOv -- the image has to be a tune before anything reads it ---
//  A voice is a stream of two byte commands ended by the pair 01 4F. A voice whose
//  last pair is something else has lost or gained a byte somewhere, so every pair
//  after that point is shifted and the walk draws commands the tune never wrote.
//  One test covers the whole family: a length that is not even has no last pair at
//  all, and a file too short to hold three terminated streams reads the zeroes the
//  copy left behind its data and fails the same way.
muLdCheckOv:
    jsr muLdVoEndsOv
    bcs muLdNotTuneOv
    clc
    rts
muLdNotTuneOv:
    lda #M_NO_TUNE
    jsr muMsgSet
    sec
    rts

// --- muLdVoEndsOv -- every voice ends on its HLT pair ---
//  In: the working file holds the image, window 0 free. Out: C=1 when a voice does
//  not end there. MU_SCANOFF is the running "voice start less two", so adding a
//  length lands on that voice's LAST PAIR and the sum is already the next voice's
//  "start less two" -- one add does both. Parity goes first because a stream of
//  pairs fills an even number of bytes, so an odd length has no last pair; testing
//  it first also keeps the offset that is read even, and so inside one window.
//  Clobbers A, X, Y, kPtr, MU_SCANOFF/V and the window state.
muLdVoEndsOv:
    lda #2
    sta muScanV                 // the size words sit at 2, 4 and 6: counted up
    lda #6
    sta muScanOff               // voice 1's start, 8, less two
    lda #0
    sta muScanOff+1
mveVoiceOv:
    jsr muImgSeat               // window 0 := page 0, where the size words live
    ldy muScanV
    lda (kPtr),y
    and #1                      // an odd length has no last pair: refused here
    bne mveBadOv
    lda muScanOff
    clc
    adc (kPtr),y
    sta muScanOff
    iny
    lda muScanOff+1
    adc (kPtr),y
    sta muScanOff+1
    jsr muScanSeatOv              // window 0 := the page that pair lives on
    ldy #1
    lda (kPtr),y
    cmp #$4f                    // HLT is the pair 01 4F
    bne mveBadOv
    dey
    lda (kPtr),y
    cmp #1
    bne mveBadOv
    inc muScanV
    inc muScanV
    lda muScanV
    cmp #8
    bcc mveVoiceOv
    clc
    rts
mveBadOv:
    sec
    rts


// --- muSaveTryOv -- SAVE, from the key or from the bar ---
//  A `jsr` entry: it ends in a tail jump into the status line, whose last routine
//  returns, so the frame it returns through has to be this one.
muSaveTryOv:
    jsr muPlaying               // a save sets kArg up around its own REU transfers, and
    bcs muSvRtsOv                 //   the player's window refill writes the same block from
    jsr muSaveNow               //   the other task: stop first (? stop first)
    bcc muSvThisDoneOv
    jmp muStatus                // MU_STR is the reason
muSvThisDoneOv:
    lda #0                      // a saved half is clean again
    sta muDirty
    sta muWarn
    lda muDirtyB                // the other half goes too when it has edits of its own:
    ora muWant2                 //   a pair asked for on the command line keeps BOTH its
    bne muSvOtherOv               //   files in existence, and a save that left it behind
    lda #M_SAVED                //   would be lost to a quit that had already been told
    jmp muMsgGo                 //   nothing was unsaved
muSvOtherOv:
    jsr muHalfSwapOv              // the other half becomes the one a save works on
    jsr muSaveNow
    php                         // muWinReset and muSidCfgOv take the flags
    lda #0
    sta muDirty
    jsr muHalfSwapOv
    jsr muWinReset              // window 0 holds the other half's page now
    jsr muSidCfgOv                // and the player's config names this half's file again
    plp
    bcc muSvBothOkOv
    jmp muStatus                // MU_STR says why, and that half stays dirty
muSvBothOkOv:
    lda #0
    sta muWarn
    lda #M_SAVED
    jmp muMsgGo
muSvRtsOv:
    rts


// --- muTrScanOv -- does any length in the streams carry bit 7? ---
//  A pair's FIRST byte is its length only when its low two bits are 00: the player
//  routes on them (01, 10 and 11 are commands), and a command byte can carry bit 7
//  as part of its own value, so bit 7 alone is not a length. With bit 7 set on a
//  length the note is a triplet (or, with bit 5, the second dot).
//  The three streams are contiguous: voice 1 starts at 8 and each length word adds
//  the size of the voice before the next, so the range is [8, 8 + the three words)
//  and every second byte in it, counting from 8, is a pair's first byte.
//  Out: C=1 a triplet or second dot was found. Clobbers A, X, Y, kPtr, srcPtr and
//  muWinOfs -- it is called before the first draw, when nothing holds either.
muTrScanOv:
    jsr muImgSeat               // kPtr = the image, for the three length words
    lda #8
    sta muTrCur
    sta muTrEnd
    lda #0
    sta muTrCur+1
    sta muTrEnd+1
    ldy #2
muTsSumOv:
    lda (kPtr),y
    clc
    adc muTrEnd
    sta muTrEnd
    iny
    lda (kPtr),y
    adc muTrEnd+1
    sta muTrEnd+1
    iny
    cpy #8
    bcc muTsSumOv
muTsPairOv:
    lda muTrCur
    cmp muTrEnd
    lda muTrCur+1
    sbc muTrEnd+1
    bcs muTsNoOv
    lda muTrCur
    sta muWinOfs
    lda muTrCur+1
    sta muWinOfs+1
    lda #0
    tax
    jsr muWinSeat               // any window holds any page: voice 0's is free here
    ldy #0
    lda (kPtr),y
    and #$83                    // bit 7 and the two that say "not a command"
    cmp #$80
    beq muTsYesOv
    lda muTrCur                 // the next PAIR is two bytes on
    clc
    adc #2
    sta muTrCur
    bcc muTsPairOv
    inc muTrCur+1
    jmp muTsPairOv
muTsYesOv:
    sec
    rts
muTsNoOv:
    clc
    rts

// --- muFindTempoOv -- the tempo in force when the first note plays ---
//  The player runs each voice's leading commands before any of them reaches a
//  note, so the tempo the first note hears is the LAST TEM of that leading run,
//  taken in voice order. A note (bits 0-1 clear) or a HLT ends a voice's run.
muFindTempoOv:
    lda #MU_INIT_TEM            // the player's own default, for a tune with no TEM
    sta muTempo
    sta muJifTem
    lda #0
    sta muScanV
    sta muScanOff+1
    lda #8
    sta muScanOff               // voice 1 starts right after the header
muFtVoiceOv:
    //  the voice's size word: image offset 2 + 2 * voice, always page 0
    jsr muImgSeat
    lda muScanV
    jsr muLenWordOfs
    sta muScanLen
    iny
    lda (kPtr),y
    sta muScanLen+1
    lda muScanLen
    sta muScanN
    lda muScanLen+1
    sta muScanN+1
muFtWalkOv:
    lda muScanN
    ora muScanN+1
    beq muFtVoiceDoneOv           // the stream ran out
    jsr muScanSeatOv              // kPtr = the 2-byte event about to be read
    ldy #0
    lda (kPtr),y
    and #$03
    beq muFtVoiceDoneOv           // a note: the leading run is over
    lda (kPtr),y
    cmp #$01
    beq muFtVoiceDoneOv           // HLT
    cmp #$06
    bne muFtSkipOv
    ldy #1
    lda (kPtr),y                // the TEM option
    sta muTempo
muFtSkipOv:
    lda muScanOff
    clc
    adc #2
    sta muScanOff
    bcc muFtNoHiOv
    inc muScanOff+1
muFtNoHiOv:
    lda muScanN
    sec
    sbc #2
    sta muScanN
    bcs muFtWalkOv
    dec muScanN+1
    dec muScanN                 // the low byte borrowed
    jmp muFtWalkOv
muFtVoiceDoneOv:
    //  the next voice starts right after this one
    lda muScanOff
    clc
    adc muScanLen
    sta muScanOff
    lda muScanOff+1
    adc muScanLen+1
    sta muScanOff+1
    inc muScanV
    lda muScanV
    cmp #3
    bcs muFtRtsOv                 // out of branch range: invert and jump
    jmp muFtVoiceOv
muFtRtsOv:
    rts

// --- muScanSeatOv -- kPtr = the image at MU_SCANOFF, in window 0 ---
//  muFindTempoOv's walk: every stream starts on an even offset and every event is
//  two bytes, so the pair it reads can never straddle a page.
muScanSeatOv:
    txa
    pha
    lda muScanOff
    sta muWinOfs
    lda muScanOff+1
    jsr muWinSeat0
    pla
    tax
    rts


// --- muSidCfgOv -- the child's kSidPlay config: mode 2's pair block ---
//  Twenty bytes: the LEFT half's stream (its working file's filesystem offset at
//  +0..2, then windows 3-5 at +3..8), the RIGHT half's (+9..11, and its OWN three
//  windows 6-8 at +12..17), then the second chip's base at +18/+19. The halves'
//  records are exchanged by muHalfSwapOv, so which block holds the left half depends on
//  the half on screen. Mode 1 reads the first nine bytes on their own, so a single-chip
//  tune plays the left stream out of this same block.
muSidCfgOv:
    lda muHalf
    beq muScLeftOv
    lda #(muSsB - muSsA)        // the right half is on screen, so block A holds the
    bne muScGoOv                  //   RIGHT stream and the left one waits in block B
muScLeftOv:
    lda #0
muScGoOv:
    sta muSrc                   // where the LEFT stream's record starts
    tax
    ldy #0
    lda #3
    sta muLim
    jsr muScOffOv                 // the left stream's offset -> +0, X advanced by three
    lda muSrc                   // A copy of the base, because muScOffOv advances X and
    eor #(muSsB - muSsA)        //   X is not the base any more: the other block is the
    tax                         //   same distance the other way (0 <-> 29)
    ldy #9
    lda #12
    sta muLim
    jsr muScOffOv                 // the right stream's offset -> +9
    ldx #0
muScWinLpOv:
    lda muWin+6,x               // the LEFT stream: windows 3-5
    sta muSidCfgB+3,x
    lda muWin+12,x              // the RIGHT stream: its own windows, 6-8
    sta muSidCfgB+12,x
    inx
    cpx #6
    bne muScWinLpOv
    lda #$00                    // the second chip: $DE00, the SID Symphony address by
    sta muSidCfgB+18            //   machine convention, page-aligned as mode 2 requires
    lda #$de
    sta muSidCfgB+19
    rts

// --- muScOffOv -- a record's three FS-offset bytes: muSFrec+2+X -> muSidCfgB+Y ---
//  In: X = the record's offset in the two half blocks, Y = the destination, muLim =
//  the destination to stop at. Clobbers A; X and Y come back advanced.
muScOffOv:
    lda muSFrec+2,x
    sta muSidCfgB,y
    inx
    iny
    cpy muLim
    bne muScOffOv
    rts

// --- muTuneViewOv -- point the editor at the image in the working file ---
//  Every path that changes WHICH image is under the keys comes through here: the
//  windows forget the previous image's pages, the player is pointed at the half's
//  own file, and the row unit is re-derived from the tempo the first note will hear.
//  Clobbers A, X, Y, kPtr and whatever the routines it calls do.
muTuneViewOv:
    jsr muWinReset              // the windows outlived the last image: forget it
    jsr muSidCfgOv                // the child's kSidPlay config: the file and its windows
    jsr muFindTempoOv             // the tempo the first note will hear
    jsr muUnitNow               // the row unit that tempo falls into
    jsr muTrScanOv                // a triplet or second dot anywhere means the rows
    bcc muTvRtsOv                 //   must be thirds, or the onsets fall between them
    lda #2
    sta muUnitRef
    jsr muUcValid
    bcs muTvRtsOv                 // this tempo's plain unit does not divide by three
    jmp muUnitApply
muTvRtsOv:
    rts

// --- muMusicInitOv -- spawn the child once, at startup ---
muMusicInitOv:
    lda #<muMusicThread
    sta spawnPtr
    lda #>muMusicThread
    sta spawnPtr+1
    lda #$02                    // the child's ZP window: sid.lib's scratch $02-$0a
    sta kArg+6
    lda #9
    sta kArg+7
    lda #SYS_THREADSPAWN
    jsr syscall
    bcs muMiNoneOv                // no free slot: run without music
    stx muPlaySlot
    rts
muMiNoneOv:
    lda #$ff
    sta muPlaySlot
    rts


