// ==========================================
//  dir.asm -- dynamic library "dir.lib" (lib 15, 9 entries)
// ==========================================
//  Directory and path helpers: resolve an explicit/cwd-relative directory
//  path, create and remove empty directories, split a file path into parent
//  slot + leaf, open/create/rename by path, and read/write the per-task
//  current directory in taskCwdLo/Hi.
//  The library reads/writes directory pages directly through the resident
//  kReuDirPageDma entry; it never calls another library.
//  Entry order = call-index order: resolve(0), mkdir(1), rmdir(2),
//  getCwd(3), setCwd(4), split(5), openPath(6), createPath(7), renamePath(8).
//  Path inputs are screen-coded, '/' separated, NUL-terminated (screen-coded
//  like every filesystem name). Errors return C=1 with kArg+6:
//    0 bad path/name, 1 parent/entry not found, 2 already exists,
//    3 directory not empty, 4 directory in use (cwd), 5 directory full,
//    6 FS disabled, 7 read-only, 8 is a directory (not a file),
//    9 no space, 10 move into itself/descendant.

.encoding "screencode_mixed"

dlibBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE        // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word dlibEnd - dirCode       // +5:  code size
    .byte 0, 0, 0                // +7:  data size, ZP base, ZP len
    .word 0                      // +10: reserved (libs consume no libMask)
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte dlibNameEnd - dlibName   // +13: name len
dlibName:
    .text "dir"
dlibNameEnd:
    .word 0                      // fixup_count (written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(dlibBinStart)

dirCode:
    .word dirResolveEntry, dirMkdirEntry, dirRmdirEntry
    .word dirGetCwdEntry, dirSetCwdEntry
    .word dirSplitEntry, dirOpenPathEntry, dirCreatePathEntry, dirRenamePathEntry

// ==========================================
//  Public entries (preserve the caller's I flag)
// ==========================================
dirResolveEntry:
    php
    sei
    jsr dirResolve
    bcs dirFailRestore
    plp
    clc
    rts
dirMkdirEntry:
    php
    sei
    jsr dirMkdirInt
    bcs dirFailRestore
    plp
    clc
    rts
dirRmdirEntry:
    php
    sei
    jsr dirRmdirInt
    bcs dirFailRestore
    plp
    clc
    rts
dirFailRestore:
    plp
    sec
    rts
dirGetCwdEntry:
    php
    sei
    ldx curTask
    lda taskCwdLo,x
    sta kArg+2
    lda taskCwdHi,x
    sta kArg+3
    plp
    clc
    rts
dirSetCwdEntry:
    php
    sei
    jsr dirResolve
    bcs dirFailRestore
    ldx curTask
    lda kArg+2
    sta taskCwdLo,x
    lda kArg+3
    sta taskCwdHi,x
    plp
    clc
    rts
dirSplitEntry:
    php
    sei
    jsr dirSplitInt
    bcs dirFailRestore
    plp
    clc
    rts
dirOpenPathEntry:
    php
    sei
    jsr dirOpenPathInt
    bcs dirFailRestore
    plp
    clc
    rts
dirCreatePathEntry:
    php
    sei
    jsr dirCreatePathInt
    bcs dirFailRestore
    plp
    clc
    rts
dirRenamePathEntry:
    php
    sei
    jsr dirRenamePathInt
    bcs dirFailRestore
    plp
    clc
    rts

// ==========================================
//  dirSlotPage -- A = page for slot in kArg+4/+5
//  Clobbers A, X. Preserves Y.
// ==========================================
dirSlotPage:
    lda kArg+4
    lsr
    lsr
    lsr
    ldx kArg+5
    beq dirSlotPageLo
    ora #32
dirSlotPageLo:
    rts

// ==========================================
//  dirSlotStore -- store slot from (page=reuFsFlags, entry=reuFsLen)
//  into kArg+4/+5. Clobbers A.
// ==========================================
dirSlotStore:
    lda reuFsFlags
    asl
    asl
    asl
    ora reuFsLen
    sta kArg+4
    lda reuFsFlags
    lsr
    lsr
    lsr
    lsr
    lsr
    sta kArg+5
    rts

// ==========================================
//  dirStepUp -- move kArg+2/+3 from a directory slot to its parent slot
//  Root (slot 0) stays root. Reads the entry's parent field (+22/+23) from
//  its directory page. Clobbers A, X, Y, kArg+4/+5, reuDirBuf/reuDirPage.
// ==========================================
dirStepUp:
    lda kArg+2
    ora kArg+3
    beq dsuRts                  // root: its parent is root
    lda kArg+2
    sta kArg+4
    lda kArg+3
    sta kArg+5
    jsr dirSlotPage             // A = page
    clc
    jsr kReuDirPageDma
    lda kArg+4
    asl; asl; asl; asl; asl
    tay
    lda reuDirBuf+22,y
    sta kArg+2
    lda reuDirBuf+23,y
    sta kArg+3
dsuRts:
    rts

// ==========================================
//  dirScanChild -- find live child directory under kArg+2/+3 whose name
//  matches the component at srcPtr (up to '/' or NUL, padded with spaces).
//  Returns C=0, slot in kArg+4/+5; C=1 not found.
//  Clobbers A, X, Y, reuFsFile, reuFsLen, reuFsFlags.
// ==========================================
dirScanChild:
    lda #0
    sta reuFsFlags
dscPage:
    lda reuFsFlags
    cmp #64
    bcs dscNotFound
    clc
    jsr kReuDirPageDma
    lda #0
    sta reuFsLen
dscEntry:
    lda reuFsLen
    cmp #8
    bcs dscPageNext
    lda reuFsFlags
    ora reuFsLen
    beq dscEntryNext
    lda reuFsLen
    asl
    asl
    asl
    asl
    asl
    tay
    lda reuDirBuf,y
    bmi dscEntryNext
    and #REU_FS_F_DIR
    beq dscEntryNext
    lda reuDirBuf+22,y
    cmp kArg+2
    bne dscEntryNext
    lda reuDirBuf+23,y
    cmp kArg+3
    bne dscEntryNext
    sty reuFsFile
    ldx reuFsFile
    ldy #0
dscCmp:
    lda (srcPtr),y
    beq dscPad
    cmp #'/'
    beq dscPad
    cpy #11
    bcs dscEntryNext
    cmp reuDirBuf+1,x
    bne dscEntryNext
    inx
    iny
    bne dscCmp
dscPad:
    cpy #11
    bcs dscFound
    lda reuDirBuf+1,x
    cmp #$20
    bne dscEntryNext
    inx
    iny
    jmp dscPad
dscFound:
    jsr dirSlotStore
    clc
    rts
dscEntryNext:
    inc reuFsLen
    jmp dscEntry
dscPageNext:
    inc reuFsFlags
    jmp dscPage
dscNotFound:
    sec
    rts

// ==========================================
//  dirResolve -- resolve the screen-coded path at kArg/kArg+1 to a directory
//  slot in kArg+2/+3. Relative paths start at the stored cwd; a leading '/'
//  starts at root. On error C=1 and kArg+6 holds the code.
//  Clobbers A, X, Y, srcPtr, reuFs*.
// ==========================================
dirResolve:
    lda kArg
    sta srcPtr
    lda kArg+1
    sta srcPtr+1
    ldx curTask
    lda taskCwdLo,x
    sta kArg+2
    lda taskCwdHi,x
    sta kArg+3
    ldy #0
    lda (srcPtr),y
    cmp #'/'
    bne drLoop
    lda #0
    sta kArg+2
    sta kArg+3
    inc srcPtr
    bne drAfterSlash
    inc srcPtr+1
drAfterSlash:
    ldy #0
    lda (srcPtr),y
    beq drDone
drLoop:
    ldy #0
drLen:
    lda (srcPtr),y
    beq drLenDone
    cmp #'/'
    beq drLenDone
    iny
    cpy #12
    bcc drLen
    jmp drBad
drLenDone:
    cpy #0
    beq drBad
    // "." stays in the current directory; ".." steps up to its parent
    ldy #0
    lda (srcPtr),y
    cmp #'.'
    bne drCallScan
    ldy #1
    lda (srcPtr),y
    beq drStay                  // "."
    cmp #'/'
    beq drStay                  // "./..."
    cmp #'.'
    bne drCallScan
    ldy #2
    lda (srcPtr),y
    beq drStepUp                // ".."
    cmp #'/'
    beq drStepUp                // "../..."
drCallScan:
    jsr dirScanChild
    bcs drNotFound
    lda kArg+4
    sta kArg+2
    lda kArg+5
    sta kArg+3
    jmp drAdvGo
drStay:
    jmp drAdvGo                 // "." leaves the slot unchanged
drStepUp:
    jsr dirStepUp
    // advance srcPtr past this component and its separator
drAdvGo:
    ldy #0
drAdv:
    lda (srcPtr),y
    beq drDone
    cmp #'/'
    beq drAdvSep
    iny
    bne drAdv
drAdvSep:
    tya
    clc
    adc srcPtr
    sta srcPtr
    bcc drAdvNext
    inc srcPtr+1
drAdvNext:
    inc srcPtr
    bne drAdvAfter
    inc srcPtr+1
drAdvAfter:
    ldy #0
    lda (srcPtr),y
    beq drBad
    jmp drLoop
drDone:
    clc
    rts
drBad:
    lda #0
    sta kArg+6
    sec
    rts
drNotFound:
    lda #1
    sta kArg+6
    sec
    rts

// ==========================================
//  dirCheckDupFree -- scan all live entries for a name matching the leaf at
//  srcPtr; also find the first free slot. C=1 duplicate; C=0 otherwise with
//  kArg+4/+5 = free slot (0 if none).
//  Clobbers A, X, Y, reuFsFile, reuFsLen, reuFsFlags.
// ==========================================
dirCheckDupFree:
    lda #0
    sta kArg+4
    sta kArg+5
    lda #0
    sta reuFsFlags
dcfPage:
    lda reuFsFlags
    cmp #64
    bcs dcfDone
    clc
    jsr kReuDirPageDma
    lda #0
    sta reuFsLen
dcfEntry:
    lda reuFsLen
    cmp #8
    bcs dcfPageNext
    lda reuFsFlags
    ora reuFsLen
    beq dcfEntryNext
    lda reuFsLen
    asl
    asl
    asl
    asl
    asl
    tay
    sty reuFsFile
    lda reuDirBuf,y
    ora reuDirBuf+20,y
    ora reuDirBuf+21,y
    bne dcfLive
    lda kArg+4
    ora kArg+5
    bne dcfEntryNext
    jsr dirSlotStore
    jmp dcfEntryNext
dcfLive:
    lda reuDirBuf,y
    bmi dcfEntryNext
    ldx reuFsFile
    ldy #0
dcfCmp:
    lda (srcPtr),y
    beq dcfPad
    cpy #11
    bcs dcfEntryNext
    cmp reuDirBuf+1,x
    bne dcfEntryNext
    inx
    iny
    bne dcfCmp
dcfPad:
    cpy #11
    bcs dcfDuplicate
    lda reuDirBuf+1,x
    cmp #$20
    bne dcfEntryNext
    inx
    iny
    jmp dcfPad
dcfDuplicate:
    sec
    rts
dcfEntryNext:
    inc reuFsLen
    jmp dcfEntry
dcfPageNext:
    inc reuFsFlags
    jmp dcfPage
dcfDone:
    clc
    rts

// ==========================================
//  dirMkdirInt -- create one directory at the path in kArg/kArg+1.
//  Returns C=0, new slot in kArg+2/+3.
// ==========================================
dirMkdirInt:
    lda kArg
    sta srcPtr
    lda kArg+1
    sta srcPtr+1
    ldx curTask
    lda taskCwdLo,x
    sta kArg+2
    lda taskCwdHi,x
    sta kArg+3
    ldy #0
    lda (srcPtr),y
    cmp #'/'
    bne dmkLoop
    lda #0
    sta kArg+2
    sta kArg+3
    inc srcPtr
    bne dmkAfterSlash
    inc srcPtr+1
dmkAfterSlash:
dmkLoop:
    ldy #0
    lda (srcPtr),y
    bne dmkNonEmpty
    jmp dmkBad
dmkNonEmpty:
    ldy #0
dmkLen:
    lda (srcPtr),y
    beq dmkLeaf
    cmp #'/'
    beq dmkLenSlash
dmkLenNext:
    iny
    cpy #12
    bcc dmkLen
    jmp dmkBad
dmkLenSlash:
    cpy #0
    beq dmkLenBad
    // "." stays at the current parent; ".." steps to its parent
    ldy #0
    lda (srcPtr),y
    cmp #'.'
    bne dmkTravJ
    ldy #1
    lda (srcPtr),y
    cmp #'/'
    beq dmkStay
    cmp #'.'
    bne dmkTravJ
    ldy #2
    lda (srcPtr),y
    cmp #'/'
    bne dmkTravJ
    jsr dirStepUp
    jmp dmkSkipGo
dmkTravJ:
    jmp dmkTraverse
dmkLenBad:
    jmp dmkBad
dmkStay:
    jmp dmkSkipGo
dmkBadN:    jmp dmkBad
dmkDupN:    jmp dmkDup
dmkFullN:   jmp dmkFull
dmkLeaf:
    cpy #0
    beq dmkBadN
    ldy #0
    lda (srcPtr),y
    cmp #'.'
    bne dmkLeafOk
    ldy #1
    lda (srcPtr),y
    beq dmkBadN                 // "."
    cmp #'.'
    bne dmkLeafOk
    ldy #2
    lda (srcPtr),y
    beq dmkBadN                 // ".."
dmkLeafOk:
    jsr dirCheckDupFree
    bcs dmkDupN
    lda kArg+4
    ora kArg+5
    beq dmkFullN
    jsr dirSlotPage
    clc
    jsr kReuDirPageDma
    lda kArg+4
    asl
    asl
    asl
    asl
    asl
    tax
    lda #REU_FS_F_DIR
    sta reuDirBuf,x
    inx
    ldy #0
dmkNameCopy:
    lda (srcPtr),y
    beq dmkPad
    cpy #11
    bcs dmkPad
    sta reuDirBuf,x
    inx
    iny
    bne dmkNameCopy
dmkPad:
    lda #$20
dmkPadLp:
    cpy #16
    bcs dmkFields
    sta reuDirBuf,x
    inx
    iny
    bne dmkPadLp
dmkFields:
    lda #0
    ldy #15
dmkZero:
    sta reuDirBuf,x
    inx
    dey
    bne dmkZero
    lda kArg+4
    asl
    asl
    asl
    asl
    asl
    tay
    lda kArg+2
    sta reuDirBuf+22,y
    lda kArg+3
    sta reuDirBuf+23,y
    jsr dirSlotPage
    sec
    jsr kReuDirPageDma
    lda kArg+4
    sta kArg+2
    lda kArg+5
    sta kArg+3
    clc
    rts
dmkBadT:    jmp dmkBad
dmkNotFoundT: jmp dmkNotFound
dmkTraverse:
    jsr dirScanChild
    bcs dmkNotFoundT
    lda kArg+4
    sta kArg+2
    lda kArg+5
    sta kArg+3
dmkSkipGo:
    ldy #0
dmkSkip:
    lda (srcPtr),y
    cmp #'/'
    beq dmkSkipSep
    iny
    bne dmkSkip
dmkSkipSep:
    tya
    clc
    adc srcPtr
    sta srcPtr
    bcc dmkSkipNext
    inc srcPtr+1
dmkSkipNext:
    inc srcPtr
    bne dmkSkipAfter
    inc srcPtr+1
dmkSkipAfter:
    ldy #0
    lda (srcPtr),y
    beq dmkBad
    jmp dmkLoop
dmkBad:
    lda #0
    sta kArg+6
    sec
    rts
dmkNotFound:
    lda #1
    sta kArg+6
    sec
    rts
dmkDup:
    lda #2
    sta kArg+6
    sec
    rts
dmkFull:
    lda #5
    sta kArg+6
    sec
    rts

// ==========================================
//  dirRmdirInt -- remove an empty directory named by the path.
// ==========================================
dirRmdirInt:
    jsr dirResolve
    bcc drmResOk
    rts
drmBadN:     jmp drmBad
drmInUseN:   jmp drmInUse
drmNotEmptyN: jmp drmNotEmpty
drmResOk:
    lda kArg+2
    ora kArg+3
    beq drmBadN
    // refuse a directory that is any task/shell's current directory
    ldy #0
drmCwdLoop:
    cpy #MAX_TASKS
    bcs drmChkCwdHi
    lda taskCwdLo,y
    cmp kArg+2
    bne drmCwdNext
    lda taskCwdHi,y
    cmp kArg+3
    beq drmInUseN
drmCwdNext:
    iny
    bne drmCwdLoop
drmChkCwdHi:
    // non-empty scan
    lda #0
    sta reuFsFlags
drmPage:
    lda reuFsFlags
    cmp #64
    bcs drmEmpty
    clc
    jsr kReuDirPageDma
    lda #0
    sta reuFsLen
drmEntry:
    lda reuFsLen
    cmp #8
    bcs drmPageNext
    lda reuFsFlags
    ora reuFsLen
    beq drmEntryNext
    lda reuFsLen
    asl
    asl
    asl
    asl
    asl
    tay
    lda reuDirBuf,y
    bmi drmEntryNext
    ora reuDirBuf+20,y
    ora reuDirBuf+21,y
    beq drmEntryNext
    lda reuDirBuf+22,y
    cmp kArg+2
    bne drmEntryNext
    lda reuDirBuf+23,y
    cmp kArg+3
    beq drmNotEmptyN
drmEntryNext:
    inc reuFsLen
    jmp drmEntry
drmPageNext:
    inc reuFsFlags
    jmp drmPage
drmEmpty:
    // read target page, tombstone it: set bit7, blank name
    lda kArg+2
    sta kArg+4
    lda kArg+3
    sta kArg+5
    jsr dirSlotPage
    clc
    jsr kReuDirPageDma
    lda kArg+4
    asl
    asl
    asl
    asl
    asl
    tax
    lda reuDirBuf,x
    ora #$80
    sta reuDirBuf,x
    inx
    ldy #16
    lda #$20
drmClr:
    sta reuDirBuf,x
    inx
    dey
    bne drmClr
    jsr dirSlotPage
    sec
    jsr kReuDirPageDma
    clc
    rts
drmBad:
    lda #0
    sta kArg+6
    sec
    rts
drmInUse:
    lda #4
    sta kArg+6
    sec
    rts
drmNotEmpty:
    lda #3
    sta kArg+6
    sec
    rts
drmRet:
    rts


// ==========================================
//  dirNoWild -- reject '*' and '?' in the name at srcPtr
//  Input: srcPtr = NUL-terminated name. Output C=1 if a wildcard is present.
//  Clobbers A, Y.
// ==========================================
dirNoWild:
    ldy #0
dnwLoop:
    lda (srcPtr),y
    beq dnwOk
    cmp #'*'
    beq dnwBad
    cmp #'?'
    beq dnwBad
    iny
    bne dnwLoop
dnwBad:
    sec
    rts
dnwOk:
    clc
    rts

// ==========================================
//  dirSplitInt -- split a file path into parent directory slot + leaf
//  Input:  kArg/kArg+1 = pointer to a writable, NUL-terminated screen-coded
//          path token (max 31 chars).
//  Output: C=0, kArg+2/+3 = parent directory slot (0 = root),
//          kArg+4/+5 = pointer to the leaf component (inside the token).
//          C=1, kArg+6 = error code (0 bad path/name, 1 parent not found).
//  Parent components must be live directories and cannot contain wildcards;
//  the leaf may contain '*'/'?' for commands that match patterns. Relative
//  paths start at the task's cwd; a leading '/' starts at root. The last '/'
//  is temporarily replaced by a NUL while dirResolve resolves the parent
//  prefix, then restored before returning.
// ==========================================
dirSplitInt:
    lda kArg
    sta srcPtr
    lda kArg+1
    sta srcPtr+1
    lda #$ff
    sta kArg+7                  // last slash index ($FF = none)
    ldx #0                      // X = previous char was '/'
    ldy #0
dsxScan:
    lda (srcPtr),y
    beq dsxScanEnd
    cmp #'/'
    bne dsxNotSlash
    cpx #0
    bne dsxBadA                 // "//" (empty component)
    ldx #1
    tya
    sta kArg+7
    jmp dsxNext
dsxNotSlash:
    ldx #0
dsxNext:
    iny
    cpy #32
    bcc dsxScan
    jmp dsxBad                  // over the 31-char limit
dsxScanEnd:
    cpy #0
    beq dsxBadA                 // empty path
    tya
    sta kArg+6                  // total length
    lda kArg+7
    cmp #$ff
    bne dsxHadSlash
    lda #0
    sta kArg+7                  // leaf offset = 0 (bare name)
    lda kArg+6
    jmp dsxLeafChk
dsxBadA:
    jmp dsxBad
dsxHadSlash:
    inc kArg+7                  // leaf offset = slash + 1
    lda kArg+6
    sec
    sbc kArg+7
dsxLeafChk:
    sta kArg+6                  // leaf length
    beq dsxBadA                 // trailing or leading empty leaf
    cmp #12
    bcs dsxBadA                 // leaf longer than 11
    // reject "." and ".." as the leaf
    ldy kArg+7
    lda (srcPtr),y
    cmp #'.'
    bne dsxParentChk
    lda kArg+6
    cmp #1
    beq dsxBadA
    cmp #2
    bne dsxParentChk
    iny
    lda (srcPtr),y
    cmp #'.'
    beq dsxBadA
dsxParentChk:
    // parent components may not contain wildcards
    lda kArg+7
    beq dsxParentOk             // bare name: no parent prefix
    ldx kArg+7
    dex                         // prefix length before the separator
    beq dsxParentOk             // leading '/' on a root child
    ldy #0
dsxParentScan:
    lda (srcPtr),y
    cmp #'*'
    beq dsxBadB
    cmp #'?'
    beq dsxBadB
    iny
    dex
    bne dsxParentScan
dsxParentOk:
    lda kArg+7
    beq dsxCwdParent
    cmp #1
    beq dsxRootParent
    // deeper prefix: resolve the text before the last '/' with dirResolve
    lda kArg+7
    sta kArg+6                  // save leaf offset across dirResolve
    dec kArg+7                  // slash index
    lda kArg                     // srcPtr = slash address
    clc
    adc kArg+7
    sta srcPtr
    lda kArg+1
    adc #0
    sta srcPtr+1
    ldy #0
    lda #0
    sta (srcPtr),y              // temporary NUL separator
    jsr dirResolve              // kArg/kArg+1 still the path start
    php                         // preserve dirResolve's carry
    lda kArg
    clc
    adc kArg+7
    sta srcPtr
    lda kArg+1
    adc #0
    sta srcPtr+1
    ldy #0
    lda #'/'
    sta (srcPtr),y              // restore the separator
    plp
    bcs dsxResolveErr
    jmp dsxLeafPtr
dsxBadB:
    jmp dsxBad
dsxRootParent:
    lda #0
    sta kArg+2
    sta kArg+3
    lda kArg+7
    sta kArg+6                  // leaf offset = 1
    jmp dsxLeafPtr
dsxCwdParent:
    ldx curTask
    lda taskCwdLo,x
    sta kArg+2
    lda taskCwdHi,x
    sta kArg+3
    lda #0
    sta kArg+6                  // leaf offset = 0
dsxLeafPtr:
    lda kArg
    clc
    adc kArg+6
    sta kArg+4
    lda kArg+1
    adc #0
    sta kArg+5
    clc
    rts
dsxBad:
    lda #0
    sta kArg+6
    sec
    rts
dsxResolveErr:
    sec
    rts

// ==========================================
//  dirFindChildAny -- find a live child entry under a parent directory
//  Input:  kArg+2/+3 = parent directory slot; srcPtr = exact leaf name
//          (NUL-terminated, no wildcards).
//  Output: C=0, kArg+4/+5 = entry slot, kArg+7 = flags,
//          reuFsRemain/+1 = size, reuFsPtr..+2 = data offset.
//          C=1 not found.
//  Clobbers A, X, Y, reuFsFile, reuFsLen, reuFsFlags.
// ==========================================
dirFindChildAny:
    lda #0
    sta reuFsFlags
dfxPage:
    lda reuFsFlags
    cmp #64
    bcc dfxDoPage
    jmp dfxNotFound
dfxDoPage:
    clc
    jsr kReuDirPageDma
    lda #0
    sta reuFsLen
dfxEntry:
    lda reuFsLen
    cmp #8
    bcc dfxEntryOk
    jmp dfxPageNext
dfxEntryOk:
    jmp dfxBody
dfxEntryNext:
    inc reuFsLen
    jmp dfxEntry
dfxBody:
    lda reuFsFlags
    ora reuFsLen
    beq dfxEntryNext            // slot 0 (header)
    lda reuFsLen

    asl; asl; asl; asl; asl
    tay
    sty reuFsFile
    lda reuDirBuf,y
    bmi dfxEntryNext            // deleted
    ora reuDirBuf+20,y
    ora reuDirBuf+21,y
    beq dfxEntryNext            // empty
    lda reuDirBuf+22,y
    cmp kArg+2
    bne dfxEntryNext
    lda reuDirBuf+23,y
    cmp kArg+3
    bne dfxEntryNext
    ldx reuFsFile
    ldy #0
dfxCmp:
    lda (srcPtr),y
    beq dfxPad
    cpy #11
    bcs dfxEntryNext
    cmp reuDirBuf+1,x
    bne dfxEntryNext
    inx
    iny
    bne dfxCmp
dfxPad:
    cpy #11
    bcs dfxFound
    lda reuDirBuf+1,x
    cmp #$20
    bne dfxEntryNext
    inx
    iny
    jmp dfxPad
dfxFound:
    lda reuFsLen

    asl; asl; asl; asl; asl
    tay
    lda reuDirBuf,y
    sta kArg+7
    lda reuDirBuf+20,y
    sta reuFsRemain
    lda reuDirBuf+21,y
    sta reuFsRemain+1
    lda reuDirBuf+17,y
    sta reuFsPtr
    lda reuDirBuf+18,y
    sta reuFsPtr+1
    lda reuDirBuf+19,y
    sta reuFsPtr+2
    jsr dirSlotStore
    clc
    rts
dfxPageNext:
    inc reuFsFlags
    jmp dfxPage
dfxNotFound:
    sec
    rts

// ==========================================
//  dirOpenPathInt -- resolve a read/source path to a 5-byte file record
//  Input:  kArg/kArg+1 = path pointer; kPtr/kPtr+1 = 5-byte record buffer.
//  Output: C=0 record [size lo,size hi,base lo,base mid,base hi].
//          C=1, kArg+6 = 0 bad path, 1 not found, 6 FS disabled,
//          8 is a directory.
//  An explicit path (contains '/') must name a live file under its resolved
//  parent. A bare name checks the cwd child first, then falls back to the
//  resident flat lookup (v1 globally unique basenames make that equivalent to
//  cwd-then-PATH ordering).
// ==========================================
dirOpenPathInt:
    lda reuFsEnabled
    cmp #REU_FS_SIGNATURE
    beq dopFsOk
    lda #6
    sta kArg+6
    sec
    rts
dopFsOk:
    jsr dirSplitInt
    bcs dopRetErr
    lda kArg+4
    sta srcPtr
    lda kArg+5
    sta srcPtr+1
    jsr dirNoWild
    bcc dopFind
    lda #0
    sta kArg+6
    sec
    rts
dopFind:
    jsr dirFindChildAny
    bcc dopFound
    // not found under the parent: only a bare name may search PATH/fallback
    lda kArg+4
    cmp kArg
    bne dopNotFound
    lda kArg+5
    cmp kArg+1
    bne dopNotFound
    lda kArg+4
    sta dirSaveLeaf
    lda kArg+5
    sta dirSaveLeaf+1
    lda kArg
    sta dirSavePath
    lda kArg+1
    sta dirSavePath+1
    jsr dirSearchPath
    bcc dopFill                 // found in a path.cfg directory
    lda dirSavePath
    sta kArg
    lda dirSavePath+1
    sta kArg+1
    jsr kReuFindFile            // v1 unique-basename fallback
    bcs dopNotFound
    jmp dopFill
dopNotFound:
    lda #1
    sta kArg+6
    sec
    rts
dopRetErr:
    sec
    rts
dopFound:
    lda kArg+7
    and #REU_FS_F_DIR
    beq dopFill
    lda #8
    sta kArg+6
    sec
    rts
dopFill:
    ldy #0
    lda reuFsRemain
    sta (kPtr),y
    iny
    lda reuFsRemain+1
    sta (kPtr),y
    iny
    lda reuFsPtr
    sta (kPtr),y
    iny
    lda reuFsPtr+1
    sta (kPtr),y
    iny
    lda reuFsPtr+2
    sta (kPtr),y
    clc
    rts

// ==========================================
//  dirSearchPath -- search the root path.cfg directories for a bare leaf
//  Input:  dirSaveLeaf = leaf name pointer; dirSavePath = original path ptr
//          (restored by the caller); FS enabled; SEI held by the public entry.
//  Output: C=0 found a file: reuFsRemain/+1 = size, reuFsPtr..+2 = offset;
//          C=1 not found, path.cfg absent/empty, or all lines invalid.
//  Reads path.cfg into the library's static buffer, then for each line:
//  blank/# lines are skipped, a leading '/' is added when absent, ASCII
//  lowercase letters become screen codes, and kDirResolve resolves the
//  directory from root; a malformed or missing directory is ignored. The
//  leaf is then searched as an exact child of that directory; directories
//  with the same name are ignored (OpenPath only returns files).
//  Clobbers A, X, Y, srcPtr, kArg, reuFs*, reuDirBuf/reuDirPage.
// ==========================================
dirSearchPath:
    lda #<dirPathName
    sta kArg
    lda #>dirPathName
    sta kArg+1
    jsr kReuFindFile
    bcs dspNotFound
    lda reuFsRemain+1
    beq dspSizeLo
    lda #128
    jmp dspSizeGot
dspSizeLo:
    lda reuFsRemain
    beq dspNotFound             // empty path.cfg: root/cwd only
    cmp #129
    bcc dspSizeGot
    lda #128
dspSizeGot:
    sta dirPathLen
    lda kPtr
    sta dirSaveKPtr
    lda kPtr+1
    sta dirSaveKPtr+1
    lda #<dirPathBuf
    sta kPtr
    lda #>dirPathBuf
    sta kPtr+1
    lda dirPathLen
    sta kArg+6
    lda #0
    sta kArg+7
    jsr kReuDmaRange
    lda dirSaveKPtr
    sta kPtr
    lda dirSaveKPtr+1
    sta kPtr+1
    lda #0
    sta dirLinePos
dspLoop:
    lda dirLinePos
    cmp dirPathLen
    bcs dspNotFound
    jsr dirSearchLine
    bcs dspFound
    jmp dspLoop
dspFound:
    clc
    rts
dspNotFound:
    sec
    rts

// --- dirSearchLine -- parse and search one path.cfg line ---
//  Output: C=1 found (reuFs* set), C=0 continue/end. Updates dirLinePos.
dirSearchLine:
    ldx dirLinePos
dslLead:
    cpx dirPathLen
    bcs dslEndNo
    lda dirPathBuf,x
    cmp #' '
    bne dslStart
    inx
    jmp dslLead
dslEndNo:
    stx dirLinePos
    clc
    rts
dslStart:
    cmp #$0A
    beq dslSkipLine
    cmp #$0D
    beq dslSkipLine
    cmp #'#'
    beq dslSkipLine
    ldy #0
    cmp #'/'
    beq dslCopy
    lda #'/'                    // relative entries are rooted
    sta dirLineBuf,y
    iny
dslCopy:
    cpx dirPathLen
    bcs dslCopyDone
    lda dirPathBuf,x
    beq dslCopyDone
    cmp #$0A
    beq dslCopyDone
    cmp #$0D
    beq dslCopyDone
    cmp #$61
    bcc dslConv
    cmp #$7B
    bcs dslConv
    sec
    sbc #$60                    // ASCII lower -> screen code
dslConv:
    cpy #31
    bcs dslTooLong
    sta dirLineBuf,y
    iny
    inx
    jmp dslCopy
dslTooLong:
    stx dirLinePos
    jmp dslAdvanceRest
dslCopyDone:
    cpy #1
    beq dslSkipLine             // just the slash: no component
    lda #0
    sta dirLineBuf,y
    stx dirLinePos
    lda #<dirLineBuf
    sta kArg
    lda #>dirLineBuf
    sta kArg+1
    jsr dirResolve
    bcs dslAdvanceRest
    lda dirSaveLeaf
    sta srcPtr
    lda dirSaveLeaf+1
    sta srcPtr+1
    jsr dirFindChildAny
    bcs dslAdvanceRest
    lda kArg+7
    and #REU_FS_F_DIR
    bne dslAdvanceRest          // a directory is not an openable file
    sec
    rts
dslSkipLine:
    stx dirLinePos
dslAdvanceRest:
    ldy dirLinePos
dslAdvLoop:
    cpy dirPathLen
    bcs dslAdvDone
    lda dirPathBuf,y
    iny
    cmp #$0A
    beq dslAdvDone
    cmp #$0D
    beq dslAdvDone
    jmp dslAdvLoop
dslAdvDone:
    sty dirLinePos
    clc
    rts

// ==========================================
//  dirCreatePathInt -- create a destination file entry under a path
//  Input:  kArg/kArg+1 = path pointer; kArg+2/+3 = size (16-bit);
//          kPtr/kPtr+1 = 5-byte record buffer.
//  Output: C=0 record [size lo,size hi,base lo,base mid,base hi];
//          C=1, kArg+6 = 0 bad path/name, 2 exists, 5 dir full,
//          6 FS disabled, 9 no space.
//  The parent must be an existing directory; the destination is cwd-relative
//  or rooted (never a PATH search). Duplicate basenames are refused globally
//  (v1 unique-basename rule). Space is reserved from nextFreeOffset and the
//  entry's parent/reserved fields are written explicitly; the data region is
//  left for the caller to fill.
// ==========================================
dirCreatePathInt:
    lda reuFsEnabled
    cmp #REU_FS_SIGNATURE
    beq dcrFsOk
    lda #6
    sta kArg+6
    sec
    rts
dcrFsOk:
    lda kArg+2
    ora kArg+3
    bne dcrSzOk
    lda #0
    sta kArg+6
    sec
    rts
dcrSzOk:
    lda kArg+2
    sta reuFsRemain
    lda kArg+3
    sta reuFsRemain+1
    jsr dirSplitInt
    bcc dcrSplitOk
    jmp dcrRetErr
dcrSplitOk:
    lda kArg+4
    sta reuFsName
    lda kArg+5
    sta reuFsName+1
    sta srcPtr+1
    lda kArg+4
    sta srcPtr
    jsr dirNoWild
    bcc dcrDup
    lda #0
    sta kArg+6
    sec
    rts
dcrDup:
    jsr dirCheckDupFree
    bcc dcrFreeOk
    lda #2
    sta kArg+6
    sec
    rts
dcrFreeOk:
    lda kArg+4
    ora kArg+5
    bne dcrSlotOk
    lda #5
    sta kArg+6
    sec
    rts
dcrSlotOk:
    // read slot 0's nextFreeOffset
    lda #0
    clc
    jsr kReuDirPageDma
    lda reuDirBuf+17
    sta reuFsPtr
    lda reuDirBuf+18
    sta reuFsPtr+1
    lda reuDirBuf+19
    sta reuFsPtr+2
    // end = nextFreeOffset + size
    clc
    lda reuFsPtr
    adc reuFsRemain
    sta reuFsFile
    lda reuFsPtr+1
    adc reuFsRemain+1
    sta reuFsFile+1
    lda reuFsPtr+2
    adc #0
    sta reuFsFlags
    // end <= capacity?
    lda reuFsFlags
    cmp reuFsCapacity2
    bcc dcrSpaceOk
    bne dcrNoSpace
    lda reuFsFile+1
    cmp reuFsCapacityHi
    bcc dcrSpaceOk
    bne dcrNoSpace
    lda reuFsFile
    cmp reuFsCapacityLo
    bcc dcrSpaceOk
    beq dcrSpaceOk
dcrNoSpace:
    lda #9
    sta kArg+6
    sec
    rts
dcrSpaceOk:
    lda reuFsFile
    sta reuDirBuf+17
    lda reuFsFile+1
    sta reuDirBuf+18
    lda reuFsFlags
    sta reuDirBuf+19
    lda #0
    sec
    jsr kReuDirPageDma          // write slot 0 back
    // write the entry in the free slot's page
    jsr dirSlotPage
    clc
    jsr kReuDirPageDma
    lda kArg+4

    asl; asl; asl; asl; asl
    tax
    lda #0
    sta reuDirBuf,x             // flags = 0
    inx
    lda reuFsName
    sta srcPtr
    lda reuFsName+1
    sta srcPtr+1
    ldy #0
dcrName:
    cpy #16
    bcs dcrNameDone
    lda (srcPtr),y
    beq dcrPad
    sta reuDirBuf,x
    inx
    iny
    bne dcrName
dcrPad:
    lda #$20
dcrPadLp:
    cpy #16
    bcs dcrNameDone
    sta reuDirBuf,x
    inx
    iny
    bne dcrPadLp
dcrNameDone:
    lda #0
    ldy #15
dcrZero:
    sta reuDirBuf,x
    inx
    dey
    bne dcrZero
    lda kArg+4

    asl; asl; asl; asl; asl
    tay
    lda reuFsPtr
    sta reuDirBuf+17,y
    lda reuFsPtr+1
    sta reuDirBuf+18,y
    lda reuFsPtr+2
    sta reuDirBuf+19,y
    lda reuFsRemain
    sta reuDirBuf+20,y
    lda reuFsRemain+1
    sta reuDirBuf+21,y
    lda kArg+2
    sta reuDirBuf+22,y
    lda kArg+3
    sta reuDirBuf+23,y
    jsr dirSlotPage
    sec
    jsr kReuDirPageDma          // write the entry page back
    ldy #0
    lda reuFsRemain
    sta (kPtr),y
    iny
    lda reuFsRemain+1
    sta (kPtr),y
    iny
    lda reuFsPtr
    sta (kPtr),y
    iny
    lda reuFsPtr+1
    sta (kPtr),y
    iny
    lda reuFsPtr+2
    sta (kPtr),y
    clc
    rts
dcrRetErr:
    sec
    rts

// ==========================================
//  dirDupExcl -- global duplicate-name scan excluding the entry slot in
//  reuFsPtr/+1. Input: srcPtr = leaf name (NUL-terminated). C=1 duplicate.
//  Clobbers A, X, Y, reuFsFile, reuFsLen, reuFsFlags.
// ==========================================
dirDupExcl:
    lda #0
    sta reuFsFlags
ddePage:
    lda reuFsFlags
    cmp #64
    bcc ddeDoPage
    jmp ddeNone
ddeDoPage:
    clc
    jsr kReuDirPageDma
    lda #0
    sta reuFsLen
ddeEntry:
    lda reuFsLen
    cmp #8
    bcc ddeEntryOk
    jmp ddePageNext
ddeEntryOk:
    lda reuFsFlags
    ora reuFsLen
    beq ddeNext
    lda reuFsLen

    asl; asl; asl; asl; asl
    tay
    sty reuFsFile
    lda reuDirBuf,y
    bmi ddeNext
    ora reuDirBuf+20,y
    ora reuDirBuf+21,y
    beq ddeNext
    jsr dirSlotStore
    lda kArg+4
    cmp reuFsPtr
    bne ddeChkName
    lda kArg+5
    cmp reuFsPtr+1
    beq ddeNext                 // the entry being renamed itself
ddeChkName:
    ldx reuFsFile
    ldy #0
ddeCmp:
    lda (srcPtr),y
    beq ddePad
    cpy #11
    bcs ddeNext
    cmp reuDirBuf+1,x
    bne ddeNext
    inx
    iny
    bne ddeCmp
ddePad:
    cpy #11
    bcs ddeDup
    lda reuDirBuf+1,x
    cmp #$20
    bne ddeNext
    inx
    iny
    jmp ddePad
ddeDup:
    sec
    rts
ddeNext:
    inc reuFsLen
    jmp ddeEntry
ddePageNext:
    inc reuFsFlags
    jmp ddePage
ddeNone:
    clc
    rts

// ==========================================
//  dirRenamePathInt -- rename or move an entry between directories
//  Input:  kArg/kArg+1 = old path; kArg+2/+3 = new path.
//  Output: C=0 renamed; C=1, kArg+6 = 0 bad path/name, 1 not found,
//          2 exists, 6 FS disabled, 7 read-only, 10 move into self/descendant.
//  Both paths are cwd-relative or rooted (no PATH search, no wildcards).
//  The basename is checked globally (except the moved entry itself), the old
//  entry's read-only flag refuses the move, and a directory cannot be moved
//  into itself or a descendant. The entry keeps its slot; its name and parent
//  bytes are rewritten.
// ==========================================
dirRenamePathInt:
    lda reuFsEnabled
    cmp #REU_FS_SIGNATURE
    beq drpFsOk
    lda #6
    sta kArg+6
    sec
    rts
drpFsOk:
    // save the new path pointer across the old-path split/lookup
    lda kArg+3
    pha
    lda kArg+2
    pha
    jsr dirSplitInt            // old path (kArg/kArg+1)
    bcc drpOldSplitOk
    jmp drpPopErr
drpOldSplitOk:
    lda kArg+4
    sta srcPtr
    lda kArg+5
    sta srcPtr+1
    jsr dirNoWild
    bcc drpFindOld
    lda #0
    sta kArg+6
    jmp drpPopErr
drpFindOld:
    jsr dirFindChildAny
    bcc drpHaveOld
    lda #1
    sta kArg+6
    jmp drpPopErr
drpHaveOld:
    lda kArg+4
    sta reuFsPtr
    lda kArg+5
    sta reuFsPtr+1
    lda kArg+7
    sta reuFsPtr+2             // old flags (RO / DIR)
    and #REU_FS_F_READONLY
    beq drpNotRo
    lda #7
    sta kArg+6
    jmp drpPopErr
drpNotRo:
    pla
    sta kArg
    pla
    sta kArg+1
    jsr dirSplitInt            // new path -> parent kArg+2/+3, leaf kArg+4/+5
    bcc drpNewSplitOk
    jmp drpRetErr
drpNewSplitOk:
    lda kArg+4
    sta srcPtr
    lda kArg+5
    sta srcPtr+1
    jsr dirNoWild
    bcc drpSaveNew
    lda #0
    sta kArg+6
    sec
    rts
drpSaveNew:
    lda kArg+2
    sta reuFsRemain
    lda kArg+3
    sta reuFsRemain+1
    lda kArg+4
    sta reuFsName
    lda kArg+5
    sta reuFsName+1
    jsr dirDupExcl
    bcc drpNoDup
    lda #2
    sta kArg+6
    sec
    rts
drpNoDup:
    lda reuFsPtr+2
    and #REU_FS_F_DIR
    beq drpUpdate
    // cycle check: walk from new parent up to root; old slot must not appear
    lda reuFsRemain
    sta kArg+4
    lda reuFsRemain+1
    sta kArg+5
    lda #0
    sta kArg+6                  // 16-bit guard counter
    sta kArg+7
drpCycleLoop:
    lda kArg+4
    ora kArg+5
    beq drpCycleOk
    lda kArg+4
    cmp reuFsPtr
    bne drpCycleNotSelf
    lda kArg+5
    cmp reuFsPtr+1
    beq drpCycleBad
drpCycleNotSelf:
    inc kArg+6
    bne drpCycleCntOk
    inc kArg+7
    lda kArg+7
    cmp #2
    bcs drpCycleBad
drpCycleCntOk:
    jsr dirSlotPage
    clc
    jsr kReuDirPageDma
    lda kArg+4

    asl; asl; asl; asl; asl
    tay
    lda reuDirBuf+22,y
    sta kArg+4
    lda reuDirBuf+23,y
    sta kArg+5
    jmp drpCycleLoop
drpCycleOk:
    jmp drpUpdate
drpCycleBad:
    lda #10
    sta kArg+6
    sec
    rts
drpUpdate:
    // reuFsPtr/+1 holds the old entry's directory slot here (the 3-byte
    // FS-offset scratch is reused as slot lo/hi/flags, not copied as an offset).
    lda reuFsPtr    // fs-lint: allow
    sta kArg+4
    lda reuFsPtr+1
    sta kArg+5
    jsr dirSlotPage
    clc
    jsr kReuDirPageDma          // read old entry's page
    lda reuFsPtr

    asl; asl; asl; asl; asl
    tax
    inx
    lda reuFsName
    sta srcPtr
    lda reuFsName+1
    sta srcPtr+1
    ldy #0
drpNameCopy:
    cpy #16
    bcs drpNameDone
    lda (srcPtr),y
    beq drpPad
    sta reuDirBuf,x
    inx
    iny
    bne drpNameCopy
drpPad:
    lda #$20
drpPadLp:
    cpy #16
    bcs drpNameDone
    sta reuDirBuf,x
    inx
    iny
    bne drpPadLp
drpNameDone:
    lda reuFsPtr

    asl; asl; asl; asl; asl
    tay
    lda reuFsRemain
    sta reuDirBuf+22,y
    lda reuFsRemain+1
    sta reuDirBuf+23,y
    jsr dirSlotPage
    sec
    jsr kReuDirPageDma          // write the updated page back
    clc
    rts
drpPopErr:
    pla
    pla
    sec
    rts
drpRetErr:
    sec
    rts

// --- path.cfg search scratch (shared; public entries hold SEI) ---
dirPathBuf:   .fill 129, 0      // path.cfg content read from the root file
dirPathLen:   .byte 0
dirLinePos:   .byte 0
dirLineBuf:   .fill 32, 0       // one screen-coded path line
dirSaveLeaf:  .word 0
dirSavePath:  .word 0
dirSaveKPtr:  .word 0
dirPathName:  .text "path.cfg"
              .byte 0

.label dlibEnd = *

.assert "dir.lib fits 13 pages", (dlibEnd - dirCode) <= 3328 ? 1 : 0, 1
