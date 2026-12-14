// ==========================================
//  basic-msgs.inc -- GENERATED, do not edit by hand.
//  Source: assets/ui/basic-msgs.txt (tools/gen-basic-msgs.py)
// ==========================================
//  One index per string BASIC prints. The text is not here: the REU image
//  holds it as `basic.msg`, one B_MSG_SLOT-byte record per index, in this
//  order, each NUL terminated. B_* records are ASCII (lab_18c3), BS_* screen
//  codes (kPrintString). Error code = 2 x the index of its B_ERR_* message.
.const B_MSG_COUNT = 34
.const B_MSG_SLOT = 32
.const B_ERR_NF         = 0
.const B_ERR_SN         = 1
.const B_ERR_RG         = 2
.const B_ERR_OD         = 3
.const B_ERR_FC         = 4
.const B_ERR_OV         = 5
.const B_ERR_OM         = 6
.const B_ERR_US         = 7
.const B_ERR_BS         = 8
.const B_ERR_DD         = 9
.const B_ERR_D0         = 10
.const B_ERR_ID         = 11
.const B_ERR_TM         = 12
.const B_ERR_LS         = 13
.const B_ERR_ST         = 14
.const B_ERR_CN         = 15
.const B_ERR_UF         = 16
.const B_ERR_LD         = 17
.const B_ERR_IQ         = 18
.const B_BREAK          = 19
.const B_ERROR          = 20
.const B_IN_LINE        = 21
.const B_READY          = 22
.const B_EXTRA          = 23
.const B_REDO           = 24
.const B_FREE           = 25
.const B_SIGNON         = 26
.const BS_BANNER        = 27
.const BS_SAVED         = 28
.const BS_EXISTS        = 29
.const BS_NO_SPACE      = 30
.const BS_DIR_FULL      = 31
.const BS_BAD_NAME      = 32
.const BS_NOT_FOUND     = 33
