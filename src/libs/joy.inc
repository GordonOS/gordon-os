// ==========================================
//  joy.inc -- joy.lib shared constants (lib + consumers)
// ==========================================
//  Imported by src/libs/joy.asm AND every task that declares LIB_JOY (globally, by
//  tools/assemble-tasks.asm). The single source of truth for the opcodes and the
//  result bits, so a consumer names JOY_READ and JOY_FIRE rather than numbers.

// --- opcodes (A on entry to kJoyCall) ---
.const JOY_READ     = $00     // X = port (1 or 2) -> A = the JOY_* bits held now
.const JOY_OPCOUNT  = 1       // opcodes 0..0; anything else C=1

// --- the bits JOY_READ returns in A: ACTIVE HIGH (1 = held) ---
//  The same order as the port lines (PA0-PA4 / PB0-PB4), inverted once by the
//  library so a consumer never sees the hardware's active-low form.
.const JOY_UP       = %00000001
.const JOY_DOWN     = %00000010
.const JOY_LEFT     = %00000100
.const JOY_RIGHT    = %00001000
.const JOY_FIRE     = %00010000
.const JOY_ALL      = %00011111
