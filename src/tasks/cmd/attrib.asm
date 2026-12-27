// ==========================================
//  attrib.asm -- "attrib" command task (relocatable)
// ==========================================
//  Lists and sets the REU-FS read-only attribute: "attrib <pattern>" shows
//  it, "attrib +r <pattern>" sets it (the kernel then refuses to delete or
//  rename the file) and "attrib -r <pattern>" clears it.
//  Non-reentrant, single-shot command (shell Phase B).
//  Owner discovery: gettid -> taskParent[own] = shell slot -> kShareScreen.
//  Args come from cmdArgsBuf (shell's pcFgPs copies them).
//  Scratch: 32-byte instance buffer at (dataPtr) -- AT_MODE (1), AT_IDX +
//  AT_IDXHI (2), AT_RO (1), AT_CNT (1), AT_NAM (12), AT_PAT (12), AT_PAGE
//  (1), AT_EOFF (1), AT_PAD (1).

.encoding "screencode_mixed"

// (syscall alias + dataPtr/kPtr/kArg are defined in tools/assemble-tasks.asm)

attribBinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE        // +2:  flags
    .word $5000                  // +3:  origin (page-aligned, nominal)
    .word attribEnd - attrib     // +5:  code size
    .byte 67, 0, 0               // +7:  data size (67B scratch), ZP base, ZP len
    .word (1 << LIB_FSREAD) | (1 << LIB_STRING) | (1 << LIB_SCREEN) | (1 << LIB_DIR)  // +10: libMask
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte attribNameEnd - attribName // +13: name len
attribName:
    .text "attrib"
attribNameEnd:
    .word 0                      // fixup_count (16-bit -- written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(attribBinStart)

.import source "attrib.inc"
.label attribEnd = *
