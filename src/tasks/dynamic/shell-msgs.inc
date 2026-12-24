// ==========================================
//  shell-msgs.inc -- GENERATED, do not edit by hand.
//  Source: assets/ui/shell-msgs.txt (tools/gen-shell-msgs.py)
// ==========================================
//  One index per string the shell prints. The text is not here: the REU
//  image holds it as `shell.msg`, one S_MSG_SLOT-byte record per index, in
//  this order, each NUL terminated. shellMsg DMAs one record into its
//  buffer and prints that, so a message costs no code page at all.
.const S_MSG_COUNT = 39
.const S_MSG_SLOT = 32
.const S_HELP1          = 0
.const S_HELP2          = 1
.const S_HELP3          = 2
.const S_VIEWING        = 3
.const S_VIEW_BAD       = 4
.const S_VIEW_NO_SCR    = 5
.const S_CRASH_TASK     = 6
.const S_CRASH_AT       = 7
.const S_LIST_SEP       = 8
.const S_FS_ACTIVE      = 9
.const S_SIZE           = 10
.const S_DYN_FULL       = 11
.const S_DYN_HEAP       = 12
.const S_DYN_TASK_SLOTS = 13
.const S_DYN_ABI        = 14
.const S_DYN_BAD        = 15
.const S_DYN_NO_RELOC   = 16
.const S_DYN_OVERLAP    = 17
.const S_DYN_NO_SPACE   = 18
.const S_DYN_SID_BUSY   = 19
.const S_DYN_ALIGN      = 20
.const S_DYN_PAGES      = 21
.const S_DYN_RES_FULL   = 22
.const S_DYN_DUP        = 23
.const S_RUN_USE        = 24
.const S_DOT_C          = 25
.const S_RB_USE         = 26
.const S_RB_EXT         = 27
.const S_BAT_LONG       = 28
.const S_POOL_PAGES     = 29
.const S_POOL_USED      = 30
.const S_POOL_FREE      = 31
.const S_POOL_HDR2      = 32
.const S_POOL_TASK      = 33
.const S_POOL_MALLOC    = 34
.const S_POOL_LIB       = 35
.const S_PRESS_KEY      = 36
.const S_NO_SCREEN      = 37
.const S_NOT_FOUND      = 38

// The longest message, for the buffer beside it in shell.inc: a slot is
// read whole, so this only has to be checked against S_MSG_SLOT.
.const S_MSG_MAX_LEN = 30
