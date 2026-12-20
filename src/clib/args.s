; ==========================================
;  args.s -- the one symbol cc65's `main` needs from the platform
; ==========================================
;  A `main` with parameters makes the compiler emit `.forceimport initmainargs`
;  (its c64 and other targets fill that in from the KERNAL's command line).
;  Here start.c has already split the command line into __argc/__argv, so the
;  symbol only has to exist -- and nothing calls it: `none.lib`'s own callmain
;  pushes __argc/__argv and `jmp`s to _main, and crt0's `jsr callmain` returns
;  through its RTS.

.export initmainargs

.segment "CODE"

initmainargs:
    rts
