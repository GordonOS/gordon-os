// --- dphAbiCheck -- the binary's interface version (dynParseHeader's first step) ---
//  In:  kPtr = the staged header page. Byte 255 is the TASK_ABI the binary was
//       built against (task-header.inc, HeaderTail).
//  Out: equal -> Y = 0, returns to dynParseHeader, which goes on parsing.
//       differs -> drops dynParseHeader's return address and returns to ITS caller
//       with C=1, kArg = 14 ("built for another gordonOS"), like any header error.
//  Out of line because the loader block ($4310-$529D) is full; it has no address
//  contract, so it sits in the run below doGfxSwitch (gfx.inc).
dphAbiCheck:
    ldy #HDR_ABI
    lda (kPtr),y
    cmp #TASK_ABI
    bne dacOther
    ldy #0
    rts
dacOther:
    pla                         // drop the return into dynParseHeader
    pla
    lda #14; sta kArg           // error 14: built for another interface version
    sec
    rts
