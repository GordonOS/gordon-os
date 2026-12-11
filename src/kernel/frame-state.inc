// ==========================================
//  frame-state.inc -- every task's frame state: fine scroll and frame hook
// ==========================================
//  Four published tables, one byte per slot (src/tasks/kernel-data.inc), which the
//  NMI frame service applies for the displayed task (frame-scroll.inc):
//      taskFineD011 $0AA0  bits 0-2 Y fine scroll, bit 3 25 rows (RSEL; 0 = 24 rows)
//      taskFineD016 $0AB8  bits 0-2 X fine scroll, bit 3 40 columns (CSEL; 0 = 38)
//      taskHookLo   $FFA5  the task's frame hook address,
//      taskHookHi   $FFBD  ...0 in taskHookHi = no hook
//  A task writes its own entries (index = its slot, SYS_GETTID). To set or change
//  its hook it writes taskHookHi = 0 first, then taskHookLo, then taskHookHi, so the
//  NMI never sees half an address. fineReset (slot-shadow.inc) puts a slot back to the
//  standard values and no hook when a task is spawned into it and when eviction swaps
//  or kills it (a restored task starts again elsewhere, so its hook address is stale).
//  Imported in main.asm's $FF7E block, after the library names: the first two tables
//  are pinned below osName ($0AD0), the rest continue the $FFxx band.
.pc = $0AD0 - 48 "frame state: the fine-scroll tables (published, pinned)"
taskFineD011: .fill MAX_TASKS, VIC_D011_BITMAP & $0F
taskFineD016: .fill MAX_TASKS, VIC_D016_HIRES & $0F
.label frameFineEnd = *

.pc = $FFA5 "frame state: the hook tables (published, pinned)"
taskHookLo:   .fill MAX_TASKS, 0
taskHookHi:   .fill MAX_TASKS, 0
fscVec:       .word 0           // hookRun's jump vector (written in the NMI only)
//  Raster splits (frame-split.inc). Published: a hook asks for its next split by
//  storing the line in splitLineLo and 0 in splitLineHi ($FF = none, set before
//  each hook call). The rest is the NMI's own.
splitLineLo:  .byte 0
splitLineHi:  .byte $ff
splitEvent:   .byte 0           // the event the hook was last called for (0 = the frame)
splitOwner:   .byte $ff         // the slot whose frame call armed this frame's splits
saP:          .word 0           // splitArm: L x cycles-per-line
saQ:          .byte 0           // splitArm: scratch
.label frameStateEnd = *
