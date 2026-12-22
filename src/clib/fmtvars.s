; ==========================================
;  fmtvars.s -- zero page shared by the formatters
; ==========================================
;  printf.s and sprintf.s each carry their own formatter loop; they share
;  this zero page state so a task linking both pays for one copy.  It is part
;  of the fixed CRT_ZP block, so a shared formatter library uses the same
;  addresses in every task.

.segment "CRT_ZP"

.exportzp pfY, pfCount, pfPadZ, pfWPad, pfSign, pfPfxLen, pfPfx
.exportzp pfVal, pfBuf, pfBase, pfRem, pfLower, pfIdx, pfLen2, pfTotal

pfY:        .res 1
pfCount:    .res 2
pfPadZ:     .res 1
pfWPad:     .res 1
pfSign:     .res 1
pfPfxLen:   .res 1
pfPfx:      .res 2
pfVal:      .res 4
pfBuf:      .res 12
pfBase:     .res 1
pfRem:      .res 1
pfLower:    .res 1
pfIdx:      .res 1
pfLen2:     .res 1
pfTotal:    .res 1
