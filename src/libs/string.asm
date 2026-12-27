// ==========================================
//  string.asm -- dynamic library "string.lib" (lib 4, 8 entries)
// ==========================================
//  strlen / strcpy / strcmp / skipSpaces / byteToHex / hexDigit /
//  nibbleToHex -- string manipulation and byte formatting -- and readString, the
//  line editor behind kReadString. Entry-table order = call-index order:
//  strlen(23), strcpy(24), strcmp(25), skipSpaces(26), byteToHex(27),
//  hexDigit(28), nibbleToHex(29), readString(30) -- base 23 =
//  time(3)+fswrite(6)+gfx(13)+fp(1).
//  strcmp is dual-mode: kArg=0 exact compare, kArg=1 wildcard match
//  ('*' any run incl. empty, '?' any single char).
//  LAZY (lib id 4): loaded on the first call; the shell, which calls kReadString
//  at every prompt, holds it for its whole life.
//  byteToHex formats both digits through nibbleToHex, so the library carries no
//  hex table of its own.

.encoding "screencode_mixed"

stringLibBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE        // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word stringLibEnd - stringLibCode // +5: code size
    .byte 0, 0, 0                // +7:  data size, ZP base, ZP len
    .word 0                      // +10: reserved (libs consume no libMask)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte stringLibNameEnd - stringLibName  // +13: name len
stringLibName:
    .text "string"
stringLibNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(stringLibBinStart)

stringLibCode:
    .word stringLibStrlen, stringLibStrcpy, stringLibStrcmp
    .word stringLibSkipSpaces, stringLibByteToHex, stringLibHexDigit
    .word stringLibNibbleToHex
    .word stringLibReadString    // entry table (8 entries)

// --- strlen -- length of null-terminated string at (kPtr) -> A ---
stringLibStrlen:
    ldy #0
slibSlLoop:
    lda (kPtr),y
    beq slibSlDone
    iny
    bne slibSlLoop
slibSlDone:
    tya
    rts

// --- strcpy -- copy null-terminated string (kPtr) -> (srcPtr) ---
stringLibStrcpy:
    ldy #0
slibScLoop:
    lda (kPtr),y
    sta (srcPtr),y
    beq slibScDone
    iny
    bne slibScLoop
slibScDone:
    rts

// --- strcmp -- compare (kPtr) vs (srcPtr), or wildcard match ---
//  kArg = mode: 0 = exact, 1 = wildcard.
//  Exact:    Z=1 equal, Z=0 differ (both null-terminated).
//  Wildcard: kPtr = name, srcPtr = pattern. '*' = any run (incl. empty),
//            '?' = any single char. Z=1 match, Z=0 no match. Pointer-
//            advancement walk -- both strings read via (zp),y, so no
//            self-modifying code.
//  Clobbers: exact -- A, Y. wildcard -- A, Y, kPtr, srcPtr, kArg+2..kArg+7.
//  X preserved (both modes).
stringLibStrcmp:
    lda kArg
    beq slibSmExact
    jmp slibSmWild
slibSmExact:
    ldy #0
slibSmLoop:
    lda (kPtr),y
    beq slibSmEnd               // this string ends here: equal iff the other does
    cmp (srcPtr),y
    bne slibSmDone              // differ -> Z=0
    iny
    bne slibSmLoop
slibSmEnd:
    cmp (srcPtr),y              // A = 0, so Z=1 exactly when the other ends too
slibSmDone:
    rts

slibSmWild:
    lda #$ff
    sta kArg+4                  // hasStar = $ff (none)
    ldy #0
    lda (srcPtr),y
    cmp #'*'
    bne slibWmWalk              // no leading star: the walk handles it
    // --- a leading '*': if the rest of the pattern is literal, the name matches
    //     exactly when it ENDS with that suffix, which is what `dir *.com` and
    //     `del *.tsk` ask -- and that is a compare, not a backtracking walk ---
    iny
slibWmSufScan:
    lda (srcPtr),y
    beq slibWmSufMatch          // end of pattern: the suffix is literal
    cmp #'*'
    beq slibWmWalk
    cmp #'?'
    beq slibWmWalk
    iny
    bne slibWmSufScan
slibWmWalk:
    ldy #0                      // the walk advances the POINTERS, so Y stays 0
    jmp slibWmLoop

slibWmSufMatch:
    dey                         // the scan left Y past the leading '*'
    beq slibWmSufYes            // a bare '*' matches anything
    sty kArg+5                  // the suffix's length (>= 1)
    ldy #0                      // ...and now the name's
slibWmLenLoop:
    lda (kPtr),y
    beq slibWmLenDone
    iny
    bne slibWmLenLoop
slibWmLenDone:
    cpy kArg+5
    bcc slibWmSufNo             // a name shorter than the suffix cannot end with it
    tya
    sec
    sbc kArg+5                  // nameLen - suffixLen
    clc
    adc kPtr
    sta kPtr                    // kPtr = the name's last suffixLen chars
    bcc slibWmSufGo
    inc kPtr+1
slibWmSufGo:
    inc srcPtr                  // srcPtr = the suffix itself
    bne slibWmSufLp
    inc srcPtr+1
slibWmSufLp:
    ldy #0
slibWmSufCmp:
    lda (srcPtr),y
    cmp (kPtr),y
    bne slibWmSufNo
    iny
    dec kArg+5
    bne slibWmSufCmp
slibWmSufYes:
    lda #0                      // Z=1: the name ends with the suffix
    rts
slibWmSufNo:
    lda #1                      // Z=0
    rts

// --- the walker's step: a matched character moves both pointers ---
//  Inline rather than a jsr, and falling into the loop, because this is the
//  one step every matched character of every entry in a directory scan takes.
slibWmAdv:
    inc srcPtr
    bne slibWmAdvK
    inc srcPtr+1
slibWmAdvK:
    inc kPtr
    bne slibWmLoop
    inc kPtr+1

slibWmLoop:
    lda (srcPtr),y              // pattern char
    beq slibWmPatEnd
    cmp #'*'
    beq slibWmStar
    cmp #'?'
    beq slibWmQ
    cmp (kPtr),y                // literal vs name char
    beq slibWmAdv
slibWmBack:
    lda kArg+4
    bne slibWmFail              // no star -> fail
    lda kArg+2; sta kPtr        // kPtr = starName
    lda kArg+6; sta kPtr+1
    lda (kPtr),y                // name ended at starName -> can't extend
    beq slibWmFail
    inc kPtr                    // starName = starName + 1
    bne slibWmBackK
    inc kPtr+1
slibWmBackK:
    lda kPtr;   sta kArg+2      // starName = kPtr (extended)
    lda kPtr+1; sta kArg+6
    lda kArg+3; sta srcPtr      // srcPtr = starPat
    lda kArg+7; sta srcPtr+1
    jmp slibWmLoop
slibWmQ:
    lda (kPtr),y                // '?' must consume one name char
    beq slibWmBack
    bne slibWmAdv
slibWmStar:
    lda kPtr;   sta kArg+2      // starName = kPtr
    lda kPtr+1; sta kArg+6
    lda srcPtr
    clc
    adc #1
    sta srcPtr                  // pattern past the '*'
    sta kArg+3                  // starPat = srcPtr + 1
    lda srcPtr+1
    adc #0
    sta srcPtr+1
    sta kArg+7
    lda #0
    sta kArg+4                  // hasStar = 0 (yes)
    lda (srcPtr),y              // the pattern ends at this star, so it absorbs
    beq slibWmYes               //   whatever is left of the name
    jmp slibWmLoop
slibWmPatEnd:
    lda (kPtr),y                // name must end too
    beq slibWmYes
    bne slibWmBack              // always
slibWmFail:
    lda #1                      // Z=0
    rts
slibWmYes:
    lda #0                      // Z=1
    rts

// --- skipSpaces -- advance kPtr past space characters ($20) ---
//  Input:  kPtr = string pointer
//  Output: kPtr advanced past leading spaces; A = first non-space char
//          C=1 if at null terminator, C=0 if non-space found
//  Clobbers: A, Y. Preserves: X
stringLibSkipSpaces:
    ldy #0
slibSkLoop:
    lda (kPtr),y
    beq slibSkDone              // null -> kPtr to the terminator, C=1
    cmp #$20
    bne slibSkDone              // non-space -> kPtr to it, C=0
    iny
    bne slibSkLoop
slibSkDone:
    tya
    clc
    adc kPtr
    sta kPtr
    bcc slibSkReload
    inc kPtr+1
slibSkReload:
    ldy #0
    lda (kPtr),y                // the character kPtr now names
    beq slibSkNull
    clc                         // C=0: non-space found
    rts
slibSkNull:
    sec                         // C=1: hit null
    rts

// --- byteToHex -- A -> 2 hex chars at (kPtr) ---
//  Both digits go through nibbleToHex, so the library holds no hex table.
stringLibByteToHex:
    pha
    lsr; lsr; lsr; lsr          // high nibble
    jsr stringLibNibbleToHex
    ldy #0
    sta (kPtr),y
    pla
    jsr stringLibNibbleToHex    // ignores the upper nibble
    iny
    sta (kPtr),y
    rts

// --- hexDigit -- screen-code hex digit -> nibble ---
//  Input:  A = screen code ('0'-'9'=$30-$39, 'a'-'f'=$01-$06)
//  Output: C=0 success, A = nibble (0-15); C=1 failure, A = 0
//  Preserves: X, Y
stringLibHexDigit:
    cmp #$30
    bcc slibHdChkLet            // < $30 -> might be a-f
    cmp #$3a
    bcc slibHdDig               // $30-$39 -> 0-9
    jmp slibHdFail              // > $39 and not a letter
slibHdChkLet:
    cmp #$01
    bcc slibHdFail              // < $01
    cmp #$07
    bcs slibHdFail              // $07+
    clc; adc #9                 // $01-$06 -> 10-15
    clc                         // C=0
    rts
slibHdDig:
    sec; sbc #$30               // $30 -> 0, $39 -> 9
    clc
    rts
slibHdFail:
    lda #0
    sec
    rts

// --- nibbleToHex -- nibble (0-15) -> screen-code hex char ---
//  Input:  A = nibble (upper nibble ignored)
//  Output: A = screen code ('0'-'9'=$30-$39, 'a'-'f'=$01-$06)
//  Preserves: X, Y
stringLibNibbleToHex:
    and #$0f
    cmp #10
    bcc slibNtDigit
    sec; sbc #9                 // 10 -> 1 ('a'), 15 -> 6 ('f')
    rts
slibNtDigit:
    clc; adc #$30               // 0 -> '0', 9 -> '9'
    rts

// ==========================================
//  kReadString -- the line editor (call 30, string.lib's 8th entry)
// ==========================================
//  Input:  kPtr = the caller's buffer (maxLen + 1 bytes), X = maxLen, and
//          the cursor's column at entry is the line's start column (a prompt
//          prefix, if the caller printed one); bit 7 of X asks for the LINE-EDITOR KEYS: CRSR-up ($85, the caller's
//          older line), CRSR-down ($84, its newer line), the left-arrow key ($1F,
//          complete) and RUN/STOP ($83, break) leave the routine at once with C=1 and
//          A = 1, 2, 3 or 4 instead of editing, so the caller can walk its own
//          history, complete the line or drop it (clearing readStrLost starts the
//          next call afresh). The line is KEPT (see below), so
//          the caller redraws it and calls again with the same buffer.
//          NOTE: CTRL is not scanned (keyTable gives it $00), so CTRL+letter is
//          just the letter -- the left-arrow key is the only free one.
//  Output: Y = length, the buffer null-terminated, kPtr past the terminator.
//          C=1 with A = the request code = a line-editor key (the mode above).
//          A task that does not own the keyboard gets Y = 0 at once. A task that
//          loses it mid-line also gets Y = 0, and the line is KEPT: the next call
//          with the same buffer resumes it (length, position, start row), so a
//          caller that yields and retries -- the shell's prompt -- loses nothing.
//  The state is per task in the kernel's switch block ($4008-$400F, kernel-data.inc),
//  which the scheduler saves and restores; waiting for a key parks the task
//  (scanOrYield). The editor drives the kernel's own cursor, blink and char shadow
//  through the internals kernel-data.inc publishes for it.
.const SLR_COLS     = 40        // cells per row
.const SLR_LAST_COL = 39
.const SLR_ROWS     = 25

stringLibReadString:
    ldy curTask
    cpy kbFocus
    beq slrGo                    // we own the keyboard
    ldy #0; rts                 // not focused, return empty
slrGo:
    jsr slrEnter                // X -> readStrMax, or resume a line left unfinished
    lda kPtr; sta readStrBuf    // save buffer pointer (kPtr clobbered by other tasks)
    lda kPtr+1; sta readStrBuf+1
    lda #0; sta readStrLen      // length = 0
    sta readStrPos              // position = 0
    jsr kGetCursor              // X=col, Y=row
    sty readStrStartRow         // save start row for HOME
    txa
    and #$3f                    // start column: the prompt prefix ends here
    ora readStrMode             // keep bit 7 (the line-editor keys flag)
    sta readStrMode
slrLoop:
    ldy curTask
    cpy kbFocus
    beq slrFocused               // still have focus -> continue
    jmp slrLostKeep             // lost focus mid-line: mark it unfinished, return empty
slrFocused:
    jsr scanOrYield             // the next key, or $FF after yielding once
    cmp #$ff; beq slrLoop        // no key yet
    sta slrChar             // save key
    // Restore char AND original color under the cursor BEFORE dispatching.
    // Block the blink IRQ so it can't redraw the cursor mid-restore.
    // php/plp preserves the original I flag in case the caller already
    // had IRQs disabled (e.g., from another kernel path).
    php; sei
    ldx cursorOn
    txa
    pha                         // old cursorOn on stack
    lda #0; sta cursorOn
    // Redraw the char under the cursor via blitChar -- overwrites any XOR
    // cursor block and restores the clean glyph (or space if past end).
    lda readStrBuf; sta kPtr
    lda readStrBuf+1; sta kPtr+1
    ldy readStrPos; cpy readStrLen
    lda #$20                    // default: space (cursor at end)
    bcs slrEraseStore            // pos >= len -> use space
    lda (kPtr),y                // get actual char from buffer
slrEraseStore:
    pha                         // char on stack (above old cursorOn)
    lda cursorCol
    tax
    ldy cursorRow
    pla                         // char
    jsr blitChar                // X preserved (=col)
    // Restore the matrix nibble under the cursor: the blink left the fg
    // nibble at the cursor color, so re-apply the task's text color
    // (fg<<4) over the preserved bg nibble. (sei held -- blink can't race.)
    ldx curTask
    lda taskTextColor,x
    asl
    asl
    asl
    asl                         // text color << 4
    sta kArg+7
    ldy cursorRow
    lda gfxCellRowLutLo,y
    clc
    adc cursorCol
    sta kPtr
    lda gfxCellRowLutHi,y
    adc #>$0400
    sta kPtr+1
    ldy #0
    lda (kPtr),y
    and #$0f                    // preserve bg nibble
    ora kArg+7
    sta (kPtr),y                // matrix byte = (textColor<<4) | bg
    pla                         // old cursorOn
    sta cursorOn
    // Hide the cursor state so the blink redraws fresh at the (possibly
    // moved) position.
    lda #0; sta cursorVisible
    sta blinkTick
    plp                         // restore original interrupt state
    lda slrChar
    // cursor key dispatch (codes $82-$87)
    cmp #$82; bne slrNotHome; jmp slrHome   // HOME
slrNotHome:
    cmp #$84; bne slrNotDown
    ldx readStrMode
    bmi slrReqNewer             // CRSR-down in the mode: the caller's newer line
    jmp slrNoop                 // CRSR-down -- no-op
slrNotDown:
    cmp #$85; bne slrNotUp
    ldx readStrMode
    bmi slrReqOlder             // CRSR-up in the mode: the caller's older line
    jmp slrNoop                 // CRSR-up -- no-op
slrNotUp:
    cmp #$86; bne slrNotRight; jmp slrRight // ->
slrNotRight:
    cmp #$87; bne slrNotLeft; jmp slrLeft   // <-
slrNotLeft:
    cmp #$1f; bne slrNotComp    // <- (the left-arrow key): complete
    ldx readStrMode
    bmi slrReqComp
slrNotComp:
    cmp #$83; bne slrNotStop    // RUN/STOP: break
    ldx readStrMode
    bmi slrReqStop
slrNotStop:
    // existing dispatch
    cmp #$81; bne slrNotRet; jmp slrReturn  // RETURN
slrNotRet:
    cmp #$80; bne slrNotDel; jmp slrDel     // DEL
slrNotDel:
    cmp #$80                    // $80-$87 = the special keys (STOP, CRSR, ...): never echo
    bcc slrCharOk
    cmp #$88
    bcs slrCharOk               // $88 and up are characters (prolog.fnt adds one at $a0)
    jmp slrNoop
slrCharOk:
    // regular char -- write at readStrPos, overwrite if mid-line
    ldy readStrPos; cpy readStrMax; bcc slrRoom  // room available
    jmp slrNoop                                   // at max, no room
slrRoom:
    lda readStrBuf; sta kPtr    // restore kPtr (clobbered by cursorAddr)
    lda readStrBuf+1; sta kPtr+1
    lda slrChar
    sta (kPtr),y                // store at current position
    cpy readStrLen              // pos vs len
    bcc slrCharDone              // pos < len -> overwrite, don't inc len
    inc readStrLen              // pos == len -> append
slrCharDone:
    inc readStrPos
    lda slrChar
    jsr slrPutChar              // writes char, advances cursor
slrNoop:
    jsr slrBlinkReset
    jmp slrLoop

// --- slrReqOlder/Newer/Comp -- the mode's request keys ---
//  A = 1 (CRSR-up), 2 (CRSR-down), 3 (the left-arrow key) or 4 (RUN/STOP). The line stays as
//  it is -- readStrLen and readStrPos are kept and readStrLost marks it -- so the
//  caller redraws what it wants and calls again with the same buffer, which
//  resumes it.
slrReqOlder:
    lda #1
    bne slrRequest              // always
slrReqNewer:
    lda #2
    bne slrRequest              // always
slrReqComp:
    lda #3
    bne slrRequest              // always
slrReqStop:
    lda #4
slrRequest:
    sta slrChar                 // the code, held across the blink reset
    jsr slrBlinkReset
    jsr slrTerminate
    lda #1; sta readStrLost     // the next call with this buffer resumes the line
    lda slrChar
    sec                         // C=1 -> A is a request code, not a length
    rts

// --- slrHome -- move cursor to start of input ---
slrHome:
    lda #0; sta readStrPos
    lda readStrMode
    and #$3f
    tax
    ldy readStrStartRow
    jsr kSetCursor
    jmp slrNoop                 // blink reset, next key

// --- slrRight -- move cursor right within typed text ---
slrRight:
    lda readStrPos; cmp readStrLen; bcc slrRightGo  // not at end
    jmp slrNoop                                      // at end, no-op
slrRightGo:
    inc readStrPos
    inc cursorCol
    lda cursorCol; cmp #SLR_COLS; bcc slrRightDone  // no wrap needed
    lda #0; sta cursorCol
    inc cursorRow
slrRightDone:
    jmp slrNoop                 // blink reset, next key

// --- slrLeft -- move cursor left within typed text ---
slrLeft:
    lda readStrPos; bne slrLeftGo  // not at start
    jmp slrNoop                    // at start, no-op
slrLeftGo:
    dec readStrPos
    lda cursorCol; bne slrLeftDec
    // at column 0 -- reverse-wrap to previous line
    lda cursorRow; bne slrLeftWrap
    jmp slrNoop                   // at home, nowhere to go
slrLeftWrap:
    dec cursorRow
    lda #SLR_LAST_COL; sta cursorCol
    jmp slrNoop                 // blink reset, next key
slrLeftDec:
    dec cursorCol
    jmp slrNoop                 // blink reset, next key

// --- slrDel -- delete character before cursor ---
slrDel:
    lda readStrPos; bne slrDelOk  // something before cursor
    jmp slrNoop                   // nothing before cursor
slrDelOk:
    cmp readStrLen              // pos vs len
    bcc slrDelMid                // pos < len -> delete mid-line
    // pos == len -> delete last char. Cursor is PAST the last char
    // (at the next type position), so move back FIRST, then erase.
    dec readStrLen
    dec readStrPos
    lda cursorCol; bne slrDelGo
    lda cursorRow; bne slrDelWrap
    jmp slrNoop                   // at home (shouldn't happen: readStrPos > 0)
slrDelWrap:
    dec cursorRow; lda #SLR_LAST_COL; sta cursorCol
    bne slrDelErase
slrDelGo:
    dec cursorCol
slrDelErase:
    lda cursorOn
    pha                         // old cursorOn
    lda #0; jsr kCsrBoth         // disable cursor
    lda cursorCol
    tax
    ldy cursorRow
    lda #$20
    jsr blitChar                // erase (blit space glyph)
    sei                         // atomic: curTask + cursor globals + the
                                // REU DMA must not interleave with a switch
    ldx curTask
    lda taskShadowFlag,x
    beq slrDelNoShadow
    lda #$20
    sta kArg+6
    jsr pcShadowChar            // mirror the erase too (cursor = erased cell)
slrDelNoShadow:
    cli
    pla
    jsr kCsrBoth                 // restore cursorOn
    jmp slrNoop                 // blink reset, next key

// --- slrDelMid -- delete at mid-line, shift buffer left, redraw tail ---
//  The cursor sits one cell right of the deleted character (at the old position),
//  so it is put on the deleted cell first; the redraw then writes the shifted tail
//  over it and blanks the cell past the line's new end.
slrDelMid:
    dec readStrPos              // position of char to delete
    dec readStrLen
    // shift buffer left: buf[i] = buf[i+1] for i=pos..len-1
    lda readStrBuf; sta kPtr
    lda readStrBuf+1; sta kPtr+1
    ldy readStrPos
slrDelShiftLoop:
    cpy readStrLen; bcs slrDelRedraw
    iny                         // y = i+1
    lda (kPtr),y               // buf[i+1]
    dey                         // y = i
    sta (kPtr),y               // buf[i] = buf[i+1]
    iny                         // y = i+1 -> next i
    bne slrDelShiftLoop         // always (Y >= 1 here)
slrDelRedraw:
    lda cursorOn; pha           // save cursorOn (kPrintChar clobbers X)
    lda #0; jsr kCsrBoth         // disable + tail sync
    jsr slrCurToPos             // onto the deleted character's cell
    ldy readStrPos
slrDelRedrawLoop:
    cpy readStrLen; bcs slrDelClearTail
    lda readStrBuf; sta kPtr    // every pass: kPrintChar clobbers kPtr (the matrix
    lda readStrBuf+1; sta kPtr+1 //   address) as well as Y
    tya; pha                    // the index, saved BEFORE the character is loaded
    lda (kPtr),y                //   (A has to reach kPrintChar as the character)
    jsr slrPutChar              // writes char, advances cursor (wraps lines itself)
    pla; tay
    iny
    bne slrDelRedrawLoop        // always (Y >= 1 here)
slrDelClearTail:
    lda #$20; jsr slrPutChar    // blank the cell past the new end of the line
    jsr slrCurToPos             // back to readStrPos
    pla
    jsr kCsrBoth                 // restore + tail sync
    jmp slrNoop

// --- slrPutChar -- kPrintChar that keeps readStrStartRow on the line ---
//  A wrap off the scroll region's last row scrolls the region up one and leaves
//  the cursor on that row (wrapClamp), so the line's first row has moved up with
//  the screen: column 0 on the SAME row as before the print means exactly that.
//  In: A = the character. Clobbers A, X, Y (as kPrintChar does).
slrPutChar:
    tax                         // the character
    lda cursorRow
    pha                         // the row before the print
    txa
    jsr kPrintChar
    pla
    ldx cursorCol
    bne slrPcRts                // no wrap
    cmp cursorRow
    bne slrPcRts                // wrapped onto the next row: nothing scrolled
    dec readStrStartRow         // the region scrolled under the line
slrPcRts:
    rts

// --- slrCurToPos -- put the cursor on the cell of readStrPos ---
//  The line starts at the entry column (saved in readStrMode's low bits:
//  the shell's prompt prefix ends there; 0 for an unprefixed prompt).
//  Clobbers A, X, Y.
slrCurToPos:
    lda readStrMode
    and #$3f
    tax
    ldy readStrStartRow
    jsr kSetCursor              // cursor to start of input
    ldy readStrPos; beq slrCtpDone
slrCtpAdvance:
    inc cursorCol
    lda cursorCol; cmp #SLR_COLS; bcc slrCtpSkip
    lda #0; sta cursorCol
    inc cursorRow
    lda cursorRow; cmp #SLR_ROWS; bcc slrCtpSkip  // clamp to last row
    dec cursorRow
slrCtpSkip:
    dey; bne slrCtpAdvance
slrCtpDone:
    rts
slrReturn:
    jsr slrBlinkReset               // reset blink for clean restart
    jsr slrTerminate                // Y = readStrLen
    lda #0
    sta readStrLen              // clear global so stale state isn't saved by switchView
    clc
    rts

// --- slrTerminate -- null-terminate the line, kPtr past the terminator ---
//  Out: buffer[readStrLen] = 0, kPtr = that cell + 1, Y = readStrLen.
//  Clobbers A. X and Y: Y is the length.
slrTerminate:
    lda readStrBuf; sta kPtr
    lda readStrBuf+1; sta kPtr+1
    ldy readStrLen
    lda #0
    sta (kPtr),y
    tya; clc; adc kPtr; sta kPtr
    bcc slrTermDone
    inc kPtr+1
slrTermDone:
    rts

// --- slrEnter -- the line's start: a fresh line, or the one left unfinished ---
//  In:  X = maxLen (bit 7 = the line-editor keys are wanted), kPtr = the caller's
//       buffer (kReadString's contract)
//  Out: fresh line -> readStrMax = X without bit 7, readStrMode = bit 7
//       | start column (set by slrGo), readStrLost = 0, returns into slrGo
//       resumed    -> readStrLost = 0, continues at slrLoop with the line as it was
//       (the mode is the one the fresh call stored: same caller, same buffer)
//  Clobbers A
slrEnter:
    lda readStrLost
    beq slreFresh                // nothing left unfinished
    lda #0
    sta readStrLost             // consumed either way
    lda kPtr
    cmp readStrBuf
    bne slreFresh                // another buffer: a new line
    lda kPtr+1
    cmp readStrBuf+1
    bne slreFresh
    pla                         // resume: drop the return into slrGo, so slrLoop's
    pla                         //   eventual rts goes to kReadString's caller
    jmp slrLoop
slreFresh:
    lda #0
    sta readStrLost
    txa
    and #$80
    sta readStrMode             // the caller wants the line-editor keys
    txa
    and #$7f
    sta readStrMax              // ... and that is not part of the length
    rts

// --- slrLostKeep -- slrLoop's exit when the task loses focus mid-line ---
//  Marks the line unfinished, then returns empty (Y = 0): the
//  caller yields and retries, and the retry with the same buffer resumes.
slrLostKeep:
    lda #1
    sta readStrLost
    ldy #0
    rts

// --- slrBlinkReset -- the next blink tick redraws the cursor from scratch ---
//  The kernel's blinkReset (keyboard.inc), copied: two stores are cheaper than a
//  published entry. Clobbers A.
slrBlinkReset:
    lda #0; sta cursorVisible
    lda #1; sta blinkTick
    rts

slrChar:
    .byte 0                     // the key being handled (re-read after the cursor restore)
.label stringLibEnd = *
