// ==========================================
//  dir.asm -- dynamic library "dir.lib" (lib 15, 5 entries)
// ==========================================
//  Directory and path helpers: resolve an explicit/cwd-relative directory
//  path, create and remove empty directories, and read/write the global
//  current directory stored in header slot 0 bytes +24/+25.
//  The library reads/writes directory pages directly through the resident
//  kReuDirPageDma entry; it never calls another library.
//  Entry order = call-index order: resolve(0), mkdir(1), rmdir(2),
//  getCwd(3), setCwd(4).
//  Path inputs are screen-coded, '/' separated, NUL-terminated (screen-coded
//  like every filesystem name). Errors return C=1 with kArg+6:
//    0 bad path/name, 1 parent/entry not found, 2 already exists,
//    3 directory not empty, 4 directory in use (cwd), 5 directory full,
//    6 FS disabled.

.encoding "screencode_mixed"

dlibBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE        // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word dlibEnd - dirCode       // +5:  code size
    .byte 0, 0, 0                // +7:  data size, ZP base, ZP len
    .word 0                      // +10: reserved (libs consume no libMask)
    .byte dlibNameEnd - dlibName   // +12: name len
dlibName:
    .text "dir"
dlibNameEnd:
    .word 0                      // fixup_count (written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(dlibBinStart)

dirCode:
    .word dirResolveEntry, dirMkdirEntry, dirRmdirEntry
    .word dirGetCwdEntry, dirSetCwdEntry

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
    lda #0
    clc
    jsr kReuDirPageDma
    lda reuDirBuf+24
    sta kArg+2
    lda reuDirBuf+25
    sta kArg+3
    plp
    clc
    rts
dirSetCwdEntry:
    php
    sei
    jsr dirResolve
    bcs dirFailRestore
    lda #0
    clc
    jsr kReuDirPageDma
    lda kArg+2
    sta reuDirBuf+24
    lda kArg+3
    sta reuDirBuf+25
    lda #0
    sec
    jsr kReuDirPageDma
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
    lda #0
    clc
    jsr kReuDirPageDma
    lda reuDirBuf+24
    sta kArg+2
    lda reuDirBuf+25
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
    // reject "." and ".."
    ldy #0
    lda (srcPtr),y
    cmp #'.'
    bne drCallScan
    ldy #1
    lda (srcPtr),y
    beq drBad
    cmp #'/'
    beq drBad
    cmp #'.'
    bne drCallScan
    ldy #2
    lda (srcPtr),y
    beq drBad
    cmp #'/'
    beq drBad
drCallScan:
    jsr dirScanChild
    bcs drNotFound
    lda kArg+4
    sta kArg+2
    lda kArg+5
    sta kArg+3
    // advance srcPtr past this component and its separator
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
    lda #0
    clc
    jsr kReuDirPageDma
    lda reuDirBuf+24
    sta kArg+2
    lda reuDirBuf+25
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
    jmp dmkTraverse
dmkBadN:    jmp dmkBad
dmkDupN:    jmp dmkDup
dmkFullN:   jmp dmkFull
dmkLeaf:
    cpy #0
    beq dmkBadN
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
    cpy #0
    beq dmkBadT
    jsr dirScanChild
    bcs dmkNotFoundT
    lda kArg+4
    sta kArg+2
    lda kArg+5
    sta kArg+3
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
    // refuse the current directory
    lda #0
    clc
    jsr kReuDirPageDma
    lda reuDirBuf+24
    cmp kArg+2
    bne drmChkCwdHi
    lda reuDirBuf+25
    cmp kArg+3
    beq drmInUseN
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

.label dlibEnd = *

.assert "dir.lib fits 5 pages", (dlibEnd - dirCode) <= 1280 ? 1 : 0, 1
