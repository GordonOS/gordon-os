// ==========================================
//  sprmult.asm -- 16 virtual sprites on 8 hardware slots (relocatable + re-runnable)
// ==========================================
//  Wraps sprmult.inc -- 16 coloured balls: twice the VIC's eight sprites, drawn
//  by moving the hardware slots down the screen behind the beam with the kernel's
//  raster splits. Nominal origin $5000 (page-aligned; delta_lo = 0 for any pool).
//
//  libMask = $1080 -- sprite.lib (bit 7, eager) for the sheet and the frames,
//  sprmult.lib (bit 12, EAGER) for the virtual sprites. Both are required: a
//  library may not call a library, so the task loads the art through one and
//  places it through the other.
//
//  RE-RUNNABLE, with nothing to guard: the multiplexer's schedule belongs to the
//  displayed task alone (it is stamped with the slot that built it, and the hook
//  is inert for any other), so any number of instances may run at once -- only
//  the displayed one shows, and each comes back to its own schedule. See
//  docs/lib-sprmult.md.
//
//  Keys: q exits. The shell can kill it like any task.
//
//  Kernel-symbol aliases below are RESOLVED addresses from the kernel build --
//  NOT stable jump-table entries. The shadow ABI and the slot addresses come
//  from src/tasks/sprite-shadow.inc (imported globally by assemble-tasks.asm),
//  and they are pinned by asserts in src/main.asm.

.encoding "screencode_mixed"

// (syscall alias defined globally in tools/assemble-tasks.asm)
// (sprShadow/kbFocus/frameCount live in src/tasks/kernel-data.inc -- global)
// (kSpriteVPos/kSpriteVLook/kSpriteVUpdate come from jumptable.inc -- global)

//  Per-task ZP state, preserved across context switches by the scheduler's ZP
//  DMA. Three bytes: the ball index for every loop (the sprite calls take their
//  arguments in A, X and Y, so no index can live in a register) and the last
//  frameCount we stepped on.
.const SPRM_ZP_BASE = $02
.const SPRM_BI      = SPRM_ZP_BASE + 0   // ball index / loop counter
.const SPRM_T0      = SPRM_ZP_BASE + 1   // scratch
.const SPRM_LAST    = SPRM_ZP_BASE + 2   // frameCount as of the last update
.const SPRM_ZP_LEN  = 3

sprmBinStart:
    .word HDR_MAGIC                         // +0:  magic 'G','O' (LE)
    .byte KF_RELOCATABLE | KF_RE_RUNNABLE   // +2:  flags -- any number of instances
    .word $5000                             // +3:  origin (page-aligned, nominal)
    .word sprmEnd - sprmult              // +5:  code size
    .byte 0, SPRM_ZP_BASE, SPRM_ZP_LEN      // +7:  data size (no args), ZP base, len
    .word (1 << LIB_SPRITE) | (1 << LIB_SPRMULT)  // +10: libMask
    .byte 0                      // +12: libMask high byte (ids 16-23 use this byte)
    .byte sprmNameEnd - sprmName      // +13: name len
sprmName:
    .text "sprmult"
sprmNameEnd:
    .word 0                                 // fixup_count (written by the build)
    .word 0                                 // fixup_offset (written by the build)
    HeaderTail(sprmBinStart)

.import source "sprmult.inc"
.label sprmEnd = *
