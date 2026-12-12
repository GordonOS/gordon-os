// ==========================================
//  TASK UTILITIES
// ==========================================

// --- getTaskName -- X = task index -> kPtr = name string pointer ---
//  For thread tasks (taskThreadNameReuHi != 0), DMAs name from
//  REU into nameBuf and returns pointer to nameBuf.
//  For normal tasks, returns pointer to known registry string.
getTaskName:
    lda taskThreadNameReuHi,x
    beq gtnDirect               // not a thread -> return direct pointer
    // Thread task: DMA REU -> nameBuf (kPtr set early; survives DMA+wait).
    // Hold SEI across setup + poll: the transfer is only 16 bytes, but an
    // IRQ's own REU traffic rewrites $DF02-$DF0A.
    php
    sei
    lda taskThreadNameReuLo,x; sta $df04
    lda taskThreadNameReuHi,x; sta $df05
    lda #<nameBuf; sta kPtr
    lda #>nameBuf; sta kPtr+1
    lda #0
    sta $df06                   // bank 0
    sta $df0a                   // increment mode
    jsr reuGo                   // the thread's name -> nameBuf, 16 bytes (X kept)
    .word nameBuf, 16
    .byte $91
    plp
    rts
gtnDirect:
    lda taskNameLo,x
    sta kPtr
    lda taskNameHi,x
    sta kPtr+1
    rts

