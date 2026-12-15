// ==========================================
//  overlay.inc -- task overlays: the task side of overlay.lib
// ==========================================
//  A task keeps code it runs rarely in the REU, in overlay files beside its task file
//  (<stem>.ovl, then <stem>.ov1 .. <stem>.ov9 for <stem>.tsk or <stem>.com; up to 64 KB
//  each), and copies one overlay at a time into a window inside its code image. The
//  build (tools/gen-task-asm.ps1, tools/gen-fixups.asm) assembles each overlay at the
//  window, derives its fixups like a task body's, and writes the files: the directory
//  in the first, then every file's bodies and their fixup tables. The overlays are loaded by overlay.lib (lib 13, lazy,
//  src/libs/overlay.asm), one shared copy for every task that uses overlays.
//  How to use it, the rules and the costs: docs/writing-relocatable-tasks.md,
//  section 16 (Overlays).
//
//  This file holds the control block's layout (shared with the library) and two
//  macros, and is imported once, globally, by tools/assemble-tasks.asm. A task:
//    - has an "overlays" object in its tools/tasks.json entry (the window's size, the
//      label of its OvManager call, one source per overlay); the generator defines
//      <name>OvWinSize, <name>OvCount and <name>OvNames (the overlay files' FS names)
//      before the task's source;
//    - declares LIB_OVERLAY and is not KF_REENTRANT (its instances would share one
//      window);
//    - instantiates the manager once, in its resident code, with that label:
//          myOvm:  :OvManager(myOvWinSize, myOvCount, myOvNames, 0)
//      It assembles the task's glue (init, ensure, reset), its control block, the
//      overlay files' names and the window, as myOvm.win;
//    - calls myOvm.init once at startup (C=1: no overlays -- the overlay file is
//      missing, is another build's, or is not one) and enters overlays through stubs:
//          openPanel:  :OvEntry(myOvm.ensure, myOvm.depth, 1, panelMain, ovFailed)
//    - clears the depth on every path that resets its stack: jsr myOvm.reset.
//
//  Registers: <label>.ensure takes the overlay number in A and returns C=0 with the
//  overlay in the window, or C=1 with A = OV_ERR_*. The resident case is answered in
//  the task (one compare); a change calls overlay.lib, which clobbers A, X, Y and
//  kArg..kArg+7 and gives kPtr and srcPtr back as the caller had them. Interrupts are
//  off only while a transfer is set up and while a buffer of fixups is applied.

.const OV_ERR_NOFILE = 1        // init failed or was not run: an overlay file is missing or another build's
.const OV_ERR_BUSY   = 2        // an overlay is on the stack: replacing it is refused
.const OV_ERR_RANGE  = 3        // no such overlay
.const OV_ERR_READ   = 4        // the file ended early or the entry is bad; the window holds none

.const OV_DIR_HEAD   = 8        // the directory's head, in the first file: 'O','V', the stamp,
                                //   the overlay count, the window size (2), the file count
.const OV_FILE_HEAD  = 4        // every further file's head: 'O','V', the stamp
.const OV_ENTRY      = 9        // a directory entry: the file, body offset, body length,
                                //   fixup-table offset, fixup count
.const OV_MAX_FILES  = 10       // <stem>.ovl, then <stem>.ov1 .. <stem>.ov9
.const OV_ORIGIN_PAGE = $51     // the code's page in the base assembly ($5000 origin + 256)

// --- the control block: one per task, in its code image; overlay.lib reads and
//     writes it through the pointer each call passes in X/Y ---
.const OVB_RES     = 0          // the overlay in the window, $FF: none
.const OVB_DEPTH   = 1          // overlay entries on the stack
.const OVB_OK      = 2          // init found and checked every overlay file
.const OVB_DELTA   = 3          // the code's page now, less its assembled page
.const OVB_WANT    = 4          // the overlay a change is loading
.const OVB_WIN     = 5          // 2 B: the window's address
.const OVB_NAMES   = 7          // 2 B: the overlay files' FS names, NUL-terminated, in order
.const OVB_HEAD    = 9          // 8 B: the directory head this build expects
.const OVB_STAMP   = OVB_HEAD + 2   //   ... whose bytes 2-3 are the build stamp
.const OVB_COUNT   = OVB_HEAD + 4   //   ... byte 4 the overlay count,
.const OVB_WINSIZE = OVB_HEAD + 5   //   ... bytes 5-6 the window's size,
.const OVB_FILES   = OVB_HEAD + 7   //   ... and byte 7 the file count
.const OVB_FILE    = OVB_HEAD + OV_DIR_HEAD  // per file, 5 B: its REU address (3) and size (2)
.const OVB_FILE_SIZE = 5

// ------------------------------------------------------------------------------
//  OvManager -- a task's glue, control block and window
//    winSize  the window's size in bytes (the generator's <name>OvWinSize)
//    count    the number of overlays (the generator's <name>OvCount)
//    names    the overlay files' FS names, a List of strings (<name>OvNames)
//    hook     a routine called after every change, or 0 for none
//  The labels the build and the tests use: init, ensure, reset (glue), res, depth,
//  ok, delta, stamp (block fields), win and winEnd (the window).
// ------------------------------------------------------------------------------
.macro OvManager(winSize, count, names, hook) {
    .assert "OvManager: 1-31 overlays", count >= 1 && count <= 31, true
    .assert "OvManager: 1-10 overlay files", names.size() >= 1 && names.size() <= OV_MAX_FILES, true

// --- the glue ---
init:                           // C=1: no overlays
    ldx #<blk
    ldy #>blk
    jmp kOvInit
ensure:                         // A = the overlay; C=0 in the window, C=1 refused (A = OV_ERR_*)
    cmp res
    bne change
    clc
    rts
change:
    ldx #<blk
    ldy #>blk
    .if (hook != 0) {
        jsr kOvChange
        bcs done
        jsr hook
        clc
done:
        rts
    } else {
        jmp kOvChange
    }
reset:                          // every path that resets the task's stack calls it
    lda #0
    sta depth
    rts

// --- the control block (layout: the OVB_* constants above) ---
blk:
res:    .byte $FF
depth:  .byte 0
ok:     .byte 0
delta:  .byte 0
        .byte 0                 // OVB_WANT
        .word win               // OVB_WIN
        .word fileNames         // OVB_NAMES
        .byte $4F, $56          // OVB_HEAD: 'O','V',
stamp:  .word 0                 //   the build stamp (written by gen-fixups.asm),
        .byte count             //   the overlay count,
        .word winSize           //   the window's size
        .byte names.size()      //   and the file count
    .assert "OvManager: the block's layout", * - blk, OVB_FILE
        .fill OVB_FILE_SIZE * names.size(), 0   // OVB_FILE: each file's REU address and size
fileNames:
    .for (var i = 0; i < names.size(); i++) {
        .text names.get(i)
        .byte 0
    }

// --- the window ---
win:
    .fill winSize, 0
winEnd:
}

// ------------------------------------------------------------------------------
//  OvEntry -- a resident stub: make overlay `id` resident, then call `target` in it
//    ensure, depth  <manager>.ensure and <manager>.depth
//    fail           the task's routine for a refused entry, entered with A = OV_ERR_*
//  A and the flags reach `target` as the stub's caller had them; X and Y do not when
//  the overlay changes. `target`'s A and flags come back to the caller.
// ------------------------------------------------------------------------------
.macro OvEntry(ensure, depth, id, target, fail) {
    php
    pha
    lda #id
    jsr ensure
    bcc in
    tax                         // the error code
    pla
    pla
    txa
    jmp fail
in:
    pla
    plp
    inc depth
    jsr target
    php
    dec depth
    plp
    rts
}
