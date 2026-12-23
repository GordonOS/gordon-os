// ==========================================
//  assemble-tasks.asm - stage 1 of fixup generation
// ==========================================
//  GENERATED FILE - do not edit by hand.
//  Source of truth: tools/tasks.json
//  Regenerate:     tools/gen-task-asm.ps1
//
//  Assembles each task THREE times so tools/gen-fixups.asm can diff
//  the code bodies:
//
//    java -cp KickAss.jar kickass.KickAssembler \
//         -afo -libdir src tools/assemble-tasks.asm :shift=0
//    java -cp KickAss.jar kickass.KickAssembler \
//         -afo -libdir src tools/assemble-tasks.asm :shift=256
//    java -cp KickAss.jar kickass.KickAssembler \
//         -afo -libdir src tools/assemble-tasks.asm :shift=512
//
//  Run from the project root. :shift=0 -> *.base.bin,
//  :shift=256 -> *.shift.bin (origin + $100),
//  :shift=512 -> *.check.bin (origin + $200, relocation verification).
//
//  Each task source sets NO .pc - this script sets it.
//  The header ORIGIN field inside each source is a hard-coded
//  literal, so it stays identical in all three variants.
//  Task sources zero-pad to 256 bytes, so the code body
//  always starts at file offset 256 in every variant.
// ==========================================

.var SHIFT = cmdLineVars.get("shift").asNumber()
.var variant = (SHIFT == 0) ? "base" : (SHIFT == 256 ? "shift" : "check")

// Shared kernel API constants (import once - task sources rely on these)
.import source "kernel/jumptable.inc"
.const syscall = kSyscall       // old task sources use the internal name

// Shared task API aliases (kernel addresses - keep in sync with the
// kernel build; src/main.asm .asserts the critical ones). Defined here
// ONCE because KickAssembler symbols are global across all segments.
.const dataPtr     = $F1
.const taskNamePtr = $F3
.const kPtr        = $F5
.const spawnPtr    = $F7
.const srcPtr      = $F9
.const kArg        = $4000
.const screenBase  = $E11C

// Shared kernel-data addresses (taskState/totalTasks/taskParent/dynTask*...)
// - defined once, imported globally so every task sees them without
// re-defining (KickAssembler symbols are global across all segments).
.import source "src/tasks/kernel-data.inc"

// fp.lib shared constants (FP_ZP_*/FP_* opcodes/errors + assert macros)
// - imported globally; lib and task sources must NOT import it again.
.import source "src/libs/fp.inc"

// mouse.lib shared constants (MOUSE_* opcodes + the kArg result map)
// - imported globally; lib and task sources must NOT import it again.
.import source "src/libs/mouse.inc"

// joy.lib shared constants (JOY_* opcode + the direction/fire bits)
// - imported globally; lib and task sources must NOT import it again.
.import source "src/libs/joy.inc"

// Pool geometry (single source of truth) - POOL_* + poolAsl/poolLsr.
// The same file the kernel build imports (via kernel.inc), imported once here.
.import source "src/kernel/pool.inc"

// Task header ABI (magic, flags, libMask bits) - single source
// of truth; the kernel build imports the same file via kernel.inc.
.import source "src/kernel/task-header.inc"

// Task overlays (OvManager/OvEntry macros) - defined once, used by any task
// whose tools/tasks.json entry has "overlays" (writing-relocatable-tasks.md section 16).
.import source "src/tasks/overlay.inc"

// Sprite shadow ABI (SPR_SHD_* offsets, SPR_SLOT* addresses and the
// sprOn/sprColour/sprMode/... macros). The offsets are what spriteCommit
// publishes to $D000-$D02E once per frame; the kernel side of the
// contract is src/kernel/sprite.inc and src/main.asm pins both sides.
.import source "src/tasks/sprite-shadow.inc"

// --- basic - program storage is the REU working file (no pool RAM block); footprint 105/115 -- code 62 + eager gfx/FP + startup-lazy filesys.lib, see tools/check-pool-budget.ps1 ---
.segmentdef basicOut [outBin="../tasks-out/temp/basic." + variant + ".bin"]
.segment basicOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/basic.asm"

// --- maze - re-runnable ---
.segmentdef mazeOut [outBin="../tasks-out/temp/maze." + variant + ".bin"]
.segment mazeOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/maze.asm"

// --- clock ---
.segmentdef clockOut [outBin="../tasks-out/temp/clock." + variant + ".bin"]
.segment clockOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/clock.asm"

// --- gfxdemo - declares gfx.lib ---
.segmentdef gfxdemoOut [outBin="../tasks-out/temp/gfxdemo." + variant + ".bin"]
.segment gfxdemoOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/gfxdemo.asm"

// --- hnydemo - multicolour holiday tree; declares gfx.lib ---
.segmentdef hnydemoOut [outBin="../tasks-out/temp/hnydemo." + variant + ".bin"]
.segment hnydemoOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/hnydemo.asm"

// --- bchdemo - the published playhead drawn: cpcts04's four voices as a 5-bar roll (one column an eighth from SID_POS_TICK) with the bar from sidMeasure; gfx.lib + sid.lib ---
.segmentdef bchdemoOut [outBin="../tasks-out/temp/bchdemo." + variant + ".bin"]
.segment bchdemoOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/bchdemo.asm"

// --- fpdemo - declares fp.lib ---
.segmentdef fpdemoOut [outBin="../tasks-out/temp/fpdemo." + variant + ".bin"]
.segment fpdemoOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/fpdemo.asm"

// --- spirog - integer spirograph; takes args R r d col ---
.segmentdef spirogOut [outBin="../tasks-out/temp/spirog." + variant + ".bin"]
.segment spirogOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/spirog.asm"

// --- ticker - B2 demo: a text ticker in the fine X scroll ---
.segmentdef tickerOut [outBin="../tasks-out/temp/ticker." + variant + ".bin"]
.segment tickerOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/ticker.asm"

// --- pan - B2 demo: pans the 640-wide pan.wid; declares filesys.lib ---
.segmentdef panOut [outBin="../tasks-out/temp/pan." + variant + ".bin"]
.segment panOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/pan.asm"

// --- bars - V2 demo: colour bars from raster splits ---
.segmentdef barsOut [outBin="../tasks-out/temp/bars." + variant + ".bin"]
.segment barsOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/bars.asm"

// --- shell - reentrant; boot loads this first ---
.segmentdef shellOut [outBin="../tasks-out/temp/shell." + variant + ".bin"]
.segment shellOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/shell.asm"

// --- ps - declares string.lib ---
.segmentdef psOut [outBin="../tasks-out/temp/ps." + variant + ".bin"]
.segment psOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/ps.asm"

// --- fsinfo - filesystem summary (moved out of the shell) ---
.segmentdef fsinfoOut [outBin="../tasks-out/temp/fsinfo." + variant + ".bin"]
.segment fsinfoOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/fsinfo.asm"

// --- pool - pool map listing (moved out of the shell) ---
.segmentdef poolOut [outBin="../tasks-out/temp/pool." + variant + ".bin"]
.segment poolOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/pool.asm"

// --- dir ---
.segmentdef dirOut [outBin="../tasks-out/temp/dir." + variant + ".bin"]
.segment dirOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/dir.asm"

// --- time ---
.segmentdef timeOut [outBin="../tasks-out/temp/time." + variant + ".bin"]
.segment timeOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/time.asm"

// --- kill ---
.segmentdef killOut [outBin="../tasks-out/temp/kill." + variant + ".bin"]
.segment killOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/kill.asm"

// --- pause ---
.segmentdef pauseOut [outBin="../tasks-out/temp/pause." + variant + ".bin"]
.segment pauseOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/pause.asm"

// --- resume ---
.segmentdef resumeOut [outBin="../tasks-out/temp/resume." + variant + ".bin"]
.segment resumeOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/resume.asm"

// --- prio ---
.segmentdef prioOut [outBin="../tasks-out/temp/prio." + variant + ".bin"]
.segment prioOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/prio.asm"

// --- format ---
.segmentdef formatOut [outBin="../tasks-out/temp/format." + variant + ".bin"]
.segment formatOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/format.asm"

// --- type ---
.segmentdef typeOut [outBin="../tasks-out/temp/type." + variant + ".bin"]
.segment typeOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/type.asm"

// --- setfont ---
.segmentdef setfontOut [outBin="../tasks-out/temp/setfont." + variant + ".bin"]
.segment setfontOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/setfont.asm"

// --- rename ---
.segmentdef renameOut [outBin="../tasks-out/temp/rename." + variant + ".bin"]
.segment renameOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/rename.asm"

// --- copy - runtime kMalloc buffer, freed on exit ---
.segmentdef copyOut [outBin="../tasks-out/temp/copy." + variant + ".bin"]
.segment copyOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/copy.asm"

// --- del ---
.segmentdef delOut [outBin="../tasks-out/temp/del." + variant + ".bin"]
.segment delOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/del.asm"

// --- compact ---
.segmentdef compactOut [outBin="../tasks-out/temp/compact." + variant + ".bin"]
.segment compactOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/compact.asm"

// --- attrib - lists and sets the FS read-only attribute: attrib +r|-r <pattern> ---
.segmentdef attribOut [outBin="../tasks-out/temp/attrib." + variant + ".bin"]
.segment attribOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/attrib.asm"

// --- ws - checks the per-task REU workspace (REU_WS_BASE): zeros at spawn, a write/read round trip, and the window's last byte ---
.segmentdef wsOut [outBin="../tasks-out/temp/ws." + variant + ".bin"]
.segment wsOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/ws.asm"

// --- poolchk - recomputes the pool bitmap from task/RAM/malloc/library tables and compares it with poolBitmap; reports mismatches and free-run fragmentation ---
.segmentdef poolchkOut [outBin="../tasks-out/temp/poolchk." + variant + ".bin"]
.segment poolchkOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/poolaudit.asm"

// --- crash - shows and clears the pending BRK crash record: slot, PC and task name ---
.segmentdef crashOut [outBin="../tasks-out/temp/crash." + variant + ".bin"]
.segment crashOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/crash.asm"

// --- banner - 2-page runtime kMalloc row buffer, freed on exit ---
.segmentdef bannerOut [outBin="../tasks-out/temp/banner." + variant + ".bin"]
.segment bannerOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/banner.asm"

// --- edit - KF_NOT_EVICTABLE + KF_RE_RUNNABLE + KF_TAKES_ARGS ($69); ZP $02-$05; the document, its line index, the clipboard and the undo history are hidden REU working files (edit-store.inc), cached through one 9-page kMalloc block ---
.segmentdef editOut [outBin="../tasks-out/temp/edit." + variant + ".bin"]
.segment editOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/edit.asm"

// --- sidplay - thin wrapper over sid.lib: finds/loads the .mus via filesys.lib + kMalloc, calls kSidPlay(kPtr=tune, kArg=delay, kArg+1=repeats), frees, exits; on failure reports on a temporary screen and waits for a key. libMask $0022 (filesys bit 1 + sid bit 5), ZP $02 len 9 ---
.segmentdef sidplayOut [outBin="../tasks-out/temp/sidplay." + variant + ".bin"]
.segment sidplayOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/sidplay.asm"

// --- sidrst - zero fixups ---
.segmentdef sidrstOut [outBin="../tasks-out/temp/sidrst." + variant + ".bin"]
.segment sidrstOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/sidrst.asm"

// --- blink ---
.segmentdef blinkOut [outBin="../tasks-out/temp/blink." + variant + ".bin"]
.segment blinkOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/blink.asm"

// --- keyrpt ---
.segmentdef keyrptOut [outBin="../tasks-out/temp/keyrpt." + variant + ".bin"]
.segment keyrptOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/keyrpt.asm"

// --- speed - declares the machine's speed; scales blink/keyrpt and feeds sysSpeedShift ---
.segmentdef speedOut [outBin="../tasks-out/temp/speed." + variant + ".bin"]
.segment speedOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/speed.asm"

// --- fstest - declares filesys.lib; runtime self-test for the FS bank boundary - type fstest ---
.segmentdef fstestOut [outBin="../tasks-out/temp/fstest." + variant + ".bin"]
.segment fstestOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/fstest.asm"

// --- ipctest - declares ipc.lib; the ipc.lib runtime self-test (keep - the counterpart of fstest) - byte half: spawns two thread producers (channels 1 and 3) and consumes both interleaved, so the backpressure wait and the channel recovery after SYS_SLEEP are both exercised; block half: refuses X = $84, then a third thread sends the whole 64-frame ring on block channel $82 (length 1+n on frame n, payload XORed with frameCount so a repeat run cannot pass on stale frames) while the parent drains and verifies it; expect `ipc PASS` ---
.segmentdef ipctestOut [outBin="../tasks-out/temp/ipctest." + variant + ".bin"]
.segment ipctestOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/ipctest.asm"

// --- sprdemo - no libs - eight bouncing balls: all 8 sprite slots, REU sheet art (ball.spr), wall + ball-ball collisions, one update per displayed frame ---
.segmentdef sprdemoOut [outBin="../tasks-out/temp/sprdemo." + variant + ".bin"]
.segment sprdemoOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/sprdemo.asm"

// --- sprmult - libMask $1080 (sprite.lib + sprmult.lib): 16 VIRTUAL sprites on the 8 hardware slots -- the multiplexer demo and bench. Deterministic lattice of 16 coloured balls (index-derived positions and velocities, not kRandom), fixed-point bounce in the display window, one kSpriteVUpdate per displayed frame with a chained task hook that steps the border per event. q exits. docs/lib-sprmult.md ---
.segmentdef sprmultOut [outBin="../tasks-out/temp/sprmult." + variant + ".bin"]
.segment sprmultOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/sprmult.asm"

// --- godzi - no libs, KF_TAKES_ARGS, single-instance (owns the SID, so a second run is refused) - port of reference/godzi.asm + reference/main.asm: boat walker crosses x=256 (two overlapping layers, black rigging over a light-blue hull), Godzilla flaps between two poses (four slots, REU art boat.spr/godzi.spr, one update per displayed frame); spawns + restarts sidplay for music (commodo 2 in mode 1, fsonata 2 in mode 2), and on q kills it + spawns sidrst (killing a SID player leaves the chip holding its note) ---
.segmentdef godziOut [outBin="../tasks-out/temp/godzi." + variant + ".bin"]
.segment godziOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/godzi.asm"

// --- gortris - KF_NOT_EVICTABLE ($41), libMask $0422 (filesys + sid + joy); port of wiebow/tetris.c64 (MIT) - a 10x20 board in the task image, the reference's own 4x4 piece frames and its Select/Animate/Block*/CheckLines/FlashLines/RemoveLines logic, rendered as 8-byte block glyphs; attract loop (4 screens on its 254-frame delay) -> level select (its 0-9 grid, flashing digit) -> play -> game over -> attract (the game over runs the reference's animation: the well fills with blocks a row a frame, is held full ~3 s, empties, and then the text is printed inside the well); hi scores = the reference's 3-entry table (7-char name + 3 BCD score bytes) kept in the REU FS as gortris.hi, shown on the select screen, checked at game over (a tie does not displace), with its own yielding name editor (kReadString spins) that types into the 7-cell field under the kernel's blinking block cursor (kEnableCursor/kBlinkReset; a key from kReadKey is a SCREEN CODE, so the letters are $01-$1A and a 'printable = >= $20' test discards all of them); this is why the task HOLDS filesys.lib for the session instead of handing it back like sidplay); level rule = its 10 lines/level, fall delay -4 per level floored at 4, line score x(level+1); music is sid.lib called DIRECTLY by a thread child it spawns (ZP $02-$0A declared by that child): the tune is kMalloc'd from the REU FS at startup (tetris.mus -- our own three-voice SID arrangement of the Tetris theme Korobeiniki: the melody and bass line were read from a MIDI made from a fan piano sheet (NinSheetMusic sheet 574, 'Tetris - A Theme (Korobeiniki)', piano arrangement by Olimar12345, credited there to Hirokazu Tanaka's game arrangement, Nintendo (C) 1989 -- see NOTICE), the chords fitted from the notes sounding, and the SID voicing, form and mix ours, by tools/gen-mus.py; because a `.sid` is a program, not a score, so no converter exists) -- that file plays ONCE (no HED/TAL loop in it) and the child passes kSidPlay repeats = 0 so the PLAYER repeats it, which is why `run sidplay tetris` stops after one pass; `m` toggles the music from any screen (the play panel shows 'music off', and the mute survives focus and mode changes because gtMusicStart refuses while gtMusOff is set), filesys.lib NOT handed back (kLibHold is one-way and the hi-score table has to be written), hushed on focus loss and the child reaped + buffer freed on exit; attract screens show for 1016 displayed frames (~20 s) each; owns the display + kbFocus; keys: , . move, a s turn, ENTER step down (1 a row), SPACE hard drop to the floor + settle (2 a row, this port's own move), p pause, q quit; also reads the reference's joystick (port 2 through joy.lib: UP rotate-CCW, DOWN soft drop, LEFT/RIGHT move, FIRE rotate-CW/start) and ports its INPUT repeat tuning -- INPUTDELAY 10 frames between repeats, halved for the drop keys, adjustable on the select screen with '-'/'+' ---
.segmentdef gortrisOut [outBin="../tasks-out/temp/gortris." + variant + ".bin"]
.segment gortrisOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/gortris.asm"

// --- grknoid - KF_NOT_EVICTABLE ($41), libMask $04A2 (sprite.lib + filesys.lib + sid.lib + joy.lib) - gorkanoid, an Arkanoid/Breakout game: a paddle sprite (gkpad.spr, x-expanded 24->48px) under a wall of glyph bricks on the task's own hires-text surface; the wall is a 48-entry byte array in the task image (0 = a gap, 1-3 = the hits to break the brick) and is the AUTHORITY -- the drawn cells are presentation and nothing reads the surface back; the paddle follows the HELD key (kernel data keybHeld, a LEVEL) one step per DISPLAYED frame, with the step ACCELERATING 1 -> 3 px while the same direction is held (16 displayed frames a gear, reset by a release or a reversal), with 'j' 'k' SPACE and the port-2 joystick (read through joy.lib, bits tested individually) feeding one input byte, and the buttons taken from its newly-down bits; the paddle's x is stored as an offset from its left stop so the whole run fits one byte and kSpritePos's ninth bit is the carry out of the same add; the ball is sprite 1 (gkball.spr, an 8x8 disc in the sheet's TOP-LEFT corner so the sprite position IS the box -- 8 because a 6px box can only be a rounded square) flown in 8.8 fixed point -- x three bytes because 24..344 does not fit one, y two, velocities signed with the sign carried above the fraction, integration an adc chain and a bounce a two's-complement negation; the paddle's angle comes from the hit offset scaled by 8, floored at $0060 so the ball can never climb straight up, plus THE ENGLISH: half the paddle's speed added when it is moving into the ball, using the direction it ACTUALLY travelled (a paddle held against a wall contributes nothing); the bricks are 8 to a row, 4 cells each, so a row is exactly 32px and a level table row is exactly FOUR nibble-packed bytes (two bricks a byte, the left one low -- $11 is two one-hit bricks, and the five levels are six source lines each that ARE the wall); a brick's colour carries BOTH its damage and its position -- the table is indexed by hit points*2 + the column parity, so each hit-point group owns a PAIR of alternating hues (red/orange 3 hits, light green/green 2, yellow/cyan 1); the ball's brick test takes the 2x2 cell block at the ball's own cell, first hit wins, and reverses vx when the hit cell's COLUMN differs from the ball's CENTRE cell and vy when its ROW does (a corner does both) -- the reference this is ported from reversed only vy and so could never break a brick with the ball's side; a hit pays 5 when it only cracks a brick and 10 x the level when it breaks one, kept in 16-bit BINARY and printed by repeated subtraction, never in decimal mode (the timer IRQ does arithmetic, and a keyboard scan landing inside a `sed` window computes a wrong key index -- one of the wrong keys is q, which quits); the frame wall and the HUD are drawn once and no rule ever writes the last row; the game is a MODE MACHINE (attract, play, over) and the attract loop is the only place the controls are shown -- four screens on a 1016-frame delay inside a closed box that covers the whole surface, any key starting a game (and the closed box's bottom edge has to go through kBlitChar, because a print into the last cell of the last row wraps and scrolls the whole surface); five lives, a drawn DEATH LINE across the field's floor (the last pixel line of the cell row GK_BALL_DEADY names, one pixel line per cell through gkGlyphDead), and a game over that is a SHELL screen -- the field cleared, the same box up -- which checks the run's score against gortris's own three-row BCD table (grknoid.hi in the REU FS, the name typed into the row under the kernel's block cursor, saved find-delete-save because the FS delete is a tombstone); the kernel's key queue is consumed only by a LATCH that waits for the keys to be released first (a per-frame idle test drains the very press it is waiting for), and the game-over screen drops back to the attract loop on its own after GK_RETURN_DELAY of an idle keyboard and a displayed surface, while the NAME ENTRY never times out at all (it is a data-entry step: RETURN is what commits the typed name, and the save runs only after it, so the screen waits for the player rather than storing something they never finished); the ball's colour PULSES through the palette's greys (white, light, medium, dark, and back) one shade every 8 displayed frames, stepped from the ball's own frame tail so it freezes with the game and costs one kSpriteReg per shade rather than per frame; the SERVE'S SPEED RAMPS WITH THE LEVEL -- gkLaunch takes vx from gkVxTab (level 1 is the GK_VXMIN floor, +$18 a level, so level 5 is exactly twice level 1) and DERIVES vy as -2 * vx, which holds the launch angle at 26.6 degrees from the vertical on every level, capped by GK_VYMAX ($0180 = 1.5 px/frame, the number gkBallPaddle's y-band proof already assumes) with four asserts pinning the shape so a steeper ramp fails the build instead of the play test, and the level is on the HUD as lv at column 34 with its digit at 37 because a ramped speed a player cannot see is indistinguishable from a bounce going well; and the music is THREE CGSC tunes (katmand/immig/firstdt -- the Compute's Gazette Sid Collection, the archive written for the Sidplayer sid.lib ports) played one per mode by a thread child the task spawns and reaps: katmand in the attract loop, immig in a game, and firstdt ONCE at game over, after which the child hands the attract tune back by itself; the task kMallocs ONE 18-page tune buffer at startup and keeps it for the whole session, sized for the largest tune (katmand); the child loads each mode's tune INTO that buffer, so nothing is allocated or freed on a mode change (a per-tune malloc/free cycle fragments the pool, and an 18-page request then cannot be satisfied), and filesys.lib stays held for the whole session because the score table is written and the child reads a tune file on every switch; a SID the child is REFUSED (another task owns the chip) is not a failure -- the tune is KEPT and the play is retried about once a second, so the music returns by itself, while a tune that will not LOAD -- missing, unreadable, or longer than the buffer -- falls back to the attract tune and then goes quiet WITHOUT a retry, because a kMalloc retry can evict another task; the game-over screen's tune is its CLOCK: it waits for the one-shot to finish (the child sets gkMusDone) and leaves then, or at once on a key, and GK_RETURN_DELAY is only the fallback for a screen with no tune to wait for; losing the display freezes the game (no mode step, keybHeld kept in step, q focused-only) but does NOT hush the music, deliberately unlike gortris ---
.segmentdef grknoidOut [outBin="../tasks-out/temp/grknoid." + variant + ".bin"]
.segment grknoidOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/grknoid.asm"

// --- grview - KF_TAKES_ARGS - the .pic viewer: `run grview hires` opens hires.pic (the suffix is appended, as sidplay appends .mus, so the base name is <= 7); 'm' reinterprets the same bytes in the other mode and any other key exits; a failure takes a screen of its own and waits for a key, sidplay-style; declares gfx.lib + filesys.lib ---
.segmentdef grviewOut [outBin="../tasks-out/temp/grview." + variant + ".bin"]
.segment grviewOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/grview.asm"

// --- grpaint - KF_TAKES_ARGS, SINGLE-INSTANCE (NOT KF_RE_RUNNABLE: its 69-page live footprint means two copies plus the shell are the whole pool, so a second run would evict the copy that is running) - the 1351 paint program. The mouseKind gate comes first (off -> a screen of its OWN with a dark grey border, '? mouse off - run mouse 1351', held until a key -- the sidplay pattern, never a shared-shell print), then kAllocScreen takes a bitmap canvas in the MODE AND PALETTE the run resolved (the colour arguments for a new picture, the file's own header for a load, both settled BEFORE the alloc so the surface is never re-coloured afterwards) and the alloc hands it back already cleared, kDisableCursor + the SEI-wrapped kBlinkReset/kSwitchView hand-over shows it without baking the shell's blink block. The pointer is TWO SPRITES stamping ONE shape: pointer.spr carries two hires frames of the classic arrow-pointer silhouette, frame 0 the interior taking the ink (and, while the palette is up, the colour of the swatch under the pointer) and frame 1 the ring taking a FIXED colour, each bound once via kSpriteSheet (a sheet record is per sprite, so the one file needs two calls); it is positioned once per DISPLAYED frame off frameCount at sprite (canvas x + 24, canvas y + 50) -- the window's left edge and its first raster line -- moved by mouse.lib's SIGNED deltas (MOUSE_READ -> kArg+MOUSE_DELTA_*, the y one negated because the 1351's y runs opposite to the screen's), clamped to 0..319 by 0..199. The per-frame reading is not trusted on its own: the pot noise makes a sample read one count high, so the frame is followed as offsets from its first sample and moved by the change in their MINIMUM, which is the reading with no noise on it. Painting: the left button (PA4 of $DC00, the fire line, ACTIVE LOW) draws the segment from where the previous frame's stroke ended to where this frame moved the pointer, one kPlot per pixel -- kPlot is the call that commits a cell's matrix high nibble, so in hires the stroke shows the ink. The walk is the task's own Bresenham with the error held below the major span, which draws a line steeper than 45 degrees as the run of pixels it is rather than a dotted diagonal; a press is an EVENT, so a click marks exactly one pixel, and a pointer moved with the button up writes nothing. Both endpoints are clamped, and the walk only steps towards the destination, so no clip is needed anywhere. 'q' ASKS BEFORE IT LOSES WORK: with the canvas as the file holds it, 'q' drains the key queue, clears the sprite enable and SYS_EXITs (no kFreeScreen) at once; with something drawn since the last save, the first 'q' only raises the band if it is down and starts the SAVE tile FLASHING (gpFlash: once a frame, phase from one bit of frameCount -- 32 frames each way, 0.8 Hz -- re-reading the band's matrix from its file and re-marking on a change), and it is the SAVE tile's own press -- which saves and stays, clearing both GP_WARN and the flash -- or 'q' again WHILE THE BAND IS UP (gpQuitAsk, GP_WARN: a dismissed band is a question nobody can see, so the next 'q' raises it again) that ends it. The palette (step 4.6) is the right button HELD: the canvas's BOTTOM TWO cell rows become a full-width UI band, with the sixteen 8x8-cell swatches filling its left 8 cells across BOTH rows -- colours 0-7 along the top, 8-15 along the bottom, in the order of the C64 palette (the swatch IS its colour). The band is two CELL rows -- a bitmap's cells are its memory, so a cell row of the screen is a contiguous 320-byte run and the band's two are one run of 640 -- and WHAT GOES IN IS A FILE: gpui.bin holds the band's own 640 pixel bytes then its 80 matrix bytes, built by tools/gen-ui.py from assets/ui/gpui.txt, so the task holds no picture and composes nothing. The right button keeps the band with two REU DMAs (gpDma: 640 pixel bytes at $3CC0 and 80 matrix bytes at $0798 into bank 0 $D000/$D280, free there so the filesystem loses no capacity), reads the file's two halves straight into those same addresses (kReuOpen at spawn for BOTH modes -- gpui.bin and gpuimc.bin, a record each, selected by GP_MODE through gpUiRecOfs, so no press ever scans the directory, because a scan inside a press is a frame the pointer is not sampled over and a click can vanish in it -- then kReuReadAt), and the release puts the saved two runs back. Nothing in the band is ever written while the pointer moves over it: a swatch's colour IS its cell's matrix nibble, so a highlight drawn there would draw over the colour it marks -- the feedback is the pointer's INTERIOR, which takes the colour of the swatch under it (and the current ink off the palette). The release takes that colour as the ink, colours the interior with it and puts the band back; released off the palette it takes nothing. A press ON THE BAND but not on anything DRAWN is a press off the UI and puts the band away: in HIRES the four slot-chip columns are empty band, so the hit test offers no entry there rather than an entry whose press takes nothing. The pointer's ring is a FIXED colour, so the pointer stays visible even at ink 0. The tool tiles sit at the palette's right, each a 2x2-cell square: the PENCIL first -- it is what a fresh canvas starts with, so the default is the leftmost tile -- then the line, the box and the filled box. A tile's entry number (16 and up, counted on from the swatches) minus 16 IS its tool number, which is what makes the picker's arithmetic a subtraction and the mark's the same addition back. Each tile's picture carries its own 1px border with the tool's shape inside it, clear of the border, and the tool in use is told apart by COLOUR -- its four cells go white where the image holds them grey. The shape tools work click to click: the first click anchors and marks its pixel, the second draws from it. What the drawing click leaves behind is the tool's own business -- the LINE keeps the end it drew to, so EVERY click after the first draws from where the last line ended and a run of lines is one click each, while the BOX and the FILLED BOX CONSUME their anchor, so a rectangle is two clicks, every time. The line is drawn with the SAME Bresenham the pencil uses (the anchor becomes GP_LAST and gpSeg commits it, so one walk serves both tools). The box and the filled box hand kBox/kFillBox the two corners sorted into kArg (X1, Y1, width, height; the x pair a signed 16-bit difference, the y pair an unsigned compare of the two rows), and then colour their cells themselves: kLine, kBox and kFillBox all go through gxPix, which writes the PIXEL only, so the matrix nibble that decides what colour the shape shows is written by a walk of the CELL grid, one kPlot per cell -- the outline's two edge columns and two edge rows, every row for the fill. The walk's state (GP_WK_*: the two edges, the two rows, the cell counts and the live counters) cannot live in kArg, because kPlot clobbers it between two cells. A held button cannot commit twice, which is why the LEFT button keeps a previous-frame byte (GP_PREV) while the right button deliberately does not need one. Only the display owner may open the palette (it reads the framebuffer directly), a stroke in progress blocks it for the PENCIL only (a shape tool draws nothing until its second click), and a left press closes the palette before it draws. The canvas's matrix is filled from the palette at alloc -- (ink << 4) | paper in hires, where a cell's colour IS its matrix nibbles. Every mark is then CLAIMED (gpClaim, step 4.15): in MC kPlot writes the pixel's 2-bit VALUE only and the colour it shows is the cell's own byte, so the mark gives the cell the pen's colour for that value (the high nibble for value 1, the low one for 2, the colour RAM for 3, nothing for 0 -- $D021 is one register) and keeps the cell's other colour, exactly as the hires mark keeps the paper. That is what makes a stroke come out in the pen's colour on a loaded picture, whose cells carry their own two colours; kPlot running first, the shape walks claiming through gpCellMark, and a whole-canvas fill (gpCells) writing the same byte are what keep the two in step. The flood fill claims no cell: kFloodFill reports no list of the cells it filled. The command line is 'run grpaint <base> [border paper ink | border bg c1 c2 c3]': the COUNT of the values is the mode (three hires, five MC, none for the black-and-white defaults, anything else refused), a picture that already exists is a load whose own mode and colours win and which therefore refuses a colour argument, and the base name is at most 7 characters with no dot. UNDO AND REDO (steps 4.9/4.10): a ring of six canvas states in the REU's top full bank, $FB0000-$FBFFFF (bank 251), which reuFsCapacity stops one bank short of the top to reserve, so the filesystem can never grow into it -- a machine with fewer than 252 banks has no such bank and gets no history at all (gpUndoCap refuses and nothing is written). A state is a .pic PAYLOAD (gpPicTab's three regions at a file's own offsets, so a snapshot is three DMAs of the canvas's addresses) plus the mode and the four palette colours; six states are five steps each way and the seventh push drops the oldest. The ring holds the states EITHER SIDE of the one on screen, which is what makes redo the same walk as undo. GP_U_HEAD is the state the canvas IS: every action that changes it ends in gpUndoPush (a stroke's release, the line's SECOND click, a shape's commit, the fill, a text entry put away with the caret off the canvas, and the CLEAR tile, an MC palette press and the MODE tile through gpUndoPushBand, which takes the band down for the snapshot because its own rows are the canvas's bottom two). The push stores the canvas after the state on screen, so a new action after an undo DISCARDS the redo tail, and a mark that is on the canvas but not in a state (the line's anchor click, a stroke still under the button) is taken off first by gpDropMark -- it is not a step, so it never enters the ring, and the press that took it off stops there (C=1), so a step never takes off the unfinished mark and the action before it together. A step restores the pixels, the cells, the mode and the palette, and sets GP_DIRTY -- and never the pen: the tool, the ink, the slot and the value are the user's, not the picture's. Every entry point is display-guarded, since a snapshot READS the framebuffer, the matrix and the colour RAM, which are the canvas only while it is the surface on screen. The gestures are u and r on the keyboard (the text pen has the keys while it is down) and the band's two arrows: undo across its TOP cell row and redo across the bottom one, in the last two columns -- 16x8 each and STACKED, because a full 16x16 icon would want four columns and only two are free after the tiles and the four slot chips, so the picker reads the band's ROW there rather than its column, and either arrow is MARKED WHITE while the ring has a step that way (HEAD against GP_U_OLD and GP_U_NEW, folded into gpMark so every path that re-reads the band's matrix marks them). A mark that no state holds -- the line's anchor click, a stroke still under the button -- is NOT a step: it colours no arrow, it never enters the ring, and it is taken off by gpDropMark, which shows HEAD again (HEAD does not contain it) with GP_DRAW cleared and C=1 so a step press stops there (one press one thing; the next press is the step). The band's own opening drops a LINE's waiting anchor before it reads the band, so the arrows always describe the ring, while the band comes back at the step's shared tail. Declares sprite.lib + mouse.lib + gfx.lib + filesys.lib ---
.segmentdef grpaintOut [outBin="../tasks-out/temp/grpaint." + variant + ".bin"]
.segment grpaintOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/grpaint.asm"

// --- granim - KF_TAKES_ARGS - the REU animation film player: `run granim llama` opens llama.inf (the suffix appended in place, like grview's, so the base name is <= 7) and plays the chunks it names. The manifest carries the rate, the palette, the frame count, the chunk shape and the first chunk's name, so the task knows no particular film; the chunk number is bumped IN PLACE in that name, so no number is ever formatted on the machine. A chunk is a run of whole .pic records and a frame goes straight to $0400/$D800/$2000 in six kReuReadAt calls of at most 2000 bytes, and THE ORDER IS MATRIX, COLOUR RAM, THEN PIXELS TOP ROW DOWN -- that order is what makes a whole-screen rewrite tear-free, because the beam reads a line's matrix and colour before that line's pixels, so every write lands ahead of the beam instead of behind it (the frame does not fit the border window and does not need to: 10,000 cycles of DMA against a 12,600-cycle visible period, the beam consuming 40 bytes a line where this writes 63). The clock is frameCount, the display's own 50.1 Hz, never the scheduler tick, with a fractional accumulator whose step is the film's own rate -- so 24 fps alternates two and three display frames a film frame instead of drifting into a stutter. Losing the display to an F-key switch PAUSES the film rather than writing a frame into another task's surface, and it resumes from the next frame because the one on show is the one that was saved. 'q' exits, SPACE holds it, '+'/'-' change speed (the accumulator's step is the rate shifted); a failure takes a screen of its own and waits for a key, sidplay-style; declares gfx.lib + filesys.lib ---
.segmentdef granimOut [outBin="../tasks-out/temp/granim." + variant + ".bin"]
.segment granimOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/granim.asm"

// --- musedit - KF_TAKES_ARGS + KF_NOT_EVICTABLE ($49) - the tracker-style .mus editor; declares ZP $0B-$EA (224 bytes: the state the walk, the draw and the key loop touch most, which is what keeps its code image inside the pool) and leaves $02-$0A to sid.lib's scratch; libMask $23A2 (filesys + sid + overlay lazy, sprite + mouse eager); the screen, the layout and the eight-octave piano are drawn with the routed fixed-cell writers; five overlays in one 2304-byte window (the note edits, the row deletes and armed duration, the command picker/bar prompt/link, startup and the tune file, playback and the dots) ---
.const museditOvWinSize = 2304
.const museditOvCount = 5
.var museditOvNames = List().add("musedit.ovl")
.segmentdef museditOut [outBin="../tasks-out/temp/musedit." + variant + ".bin"]
.segment museditOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/musedit.asm"
.segmentdef museditOv0 [outBin="../tasks-out/temp/musedit.ov0." + variant + ".bin"]
.segment museditOv0
.pc = $1000
.pseudopc muOvm.win {
.import source "src/tasks/dynamic/musedit-ovnote.inc"
.assert "musedit: overlay 0 fits the window", (* - muOvm.win) <= museditOvWinSize, true
}
.segmentdef museditOv1 [outBin="../tasks-out/temp/musedit.ov1." + variant + ".bin"]
.segment museditOv1
.pc = $1000
.pseudopc muOvm.win {
.import source "src/tasks/dynamic/musedit-ovrow.inc"
.assert "musedit: overlay 1 fits the window", (* - muOvm.win) <= museditOvWinSize, true
}
.segmentdef museditOv2 [outBin="../tasks-out/temp/musedit.ov2." + variant + ".bin"]
.segment museditOv2
.pc = $1000
.pseudopc muOvm.win {
.import source "src/tasks/dynamic/musedit-ovcmd.inc"
.assert "musedit: overlay 2 fits the window", (* - muOvm.win) <= museditOvWinSize, true
}
.segmentdef museditOv3 [outBin="../tasks-out/temp/musedit.ov3." + variant + ".bin"]
.segment museditOv3
.pc = $1000
.pseudopc muOvm.win {
.import source "src/tasks/dynamic/musedit-ovfile.inc"
.assert "musedit: overlay 3 fits the window", (* - muOvm.win) <= museditOvWinSize, true
}
.segmentdef museditOv4 [outBin="../tasks-out/temp/musedit.ov4." + variant + ".bin"]
.segment museditOv4
.pc = $1000
.pseudopc muOvm.win {
.import source "src/tasks/dynamic/musedit-ovplay.inc"
.assert "musedit: overlay 4 fits the window", (* - muOvm.win) <= museditOvWinSize, true
}
.segmentdef museditOvMeta [outBin="../tasks-out/temp/musedit.ovmeta." + variant + ".bin"]
.segment museditOvMeta
.pc = $1000
.word muOvm.win - ($5000 + SHIFT + 256)
.word muOvm.stamp - ($5000 + SHIFT + 256)
.word museditOvWinSize
.word muOvm.init - ($5000 + SHIFT + 256)
.word muOvm.ensure - ($5000 + SHIFT + 256)
.word muOvm.reset - ($5000 + SHIFT + 256)
.word muOvm.res - ($5000 + SHIFT + 256)
.word muOvm.depth - ($5000 + SHIFT + 256)
.word muOvm.ok - ($5000 + SHIFT + 256)
.word muOvm.delta - ($5000 + SHIFT + 256)
.word muOvm.winEnd - ($5000 + SHIFT + 256)

// --- dynamic libraries ---
// --- timelib - lib 0 (eager), relocatable ---
.segmentdef timelibOut [outBin="../tasks-out/temp/timelib." + variant + ".bin"]
.segment timelibOut
.pc = $5000 + SHIFT
.import source "src/libs/time.asm"

// --- fswritelib - lib 1 (lazy), relocatable; the WRITE half of the REU filesystem (format/save/delete/rename/create/writeAt) - split from fsread.lib so a read-only task does not hold write code ---
.segmentdef fswritelibOut [outBin="../tasks-out/temp/fswritelib." + variant + ".bin"]
.segment fswritelibOut
.pc = $5000 + SHIFT
.import source "src/libs/fswrite.asm"

// --- fsreadlib - lib 9 (lazy), relocatable; the READ half (open/readAt/dirEntry) - what the shell and the read-only commands hold ---
.segmentdef fsreadlibOut [outBin="../tasks-out/temp/fsreadlib." + variant + ".bin"]
.segment fsreadlibOut
.pc = $5000 + SHIFT
.import source "src/libs/fsread.asm"

// --- gfxlib - lib 2 (lazy), relocatable ---
.segmentdef gfxlibOut [outBin="../tasks-out/temp/gfxlib." + variant + ".bin"]
.segment gfxlibOut
.pc = $5000 + SHIFT
.import source "src/libs/gfx.asm"

// --- fplib - lib 3 (eager), relocatable; note the out name is fp.bin, not fplib.bin ---
.segmentdef fplibOut [outBin="../tasks-out/temp/fplib." + variant + ".bin"]
.segment fplibOut
.pc = $5000 + SHIFT
.import source "src/libs/fp.asm"

// --- stringlib - lib 4 (lazy), relocatable; strlen/strcpy/strcmp/skipSpaces/byteToHex/hexDigit/nibbleToHex and kReadString, the line editor (call 30) -- the per-task state stays in the kernel switch block (docs/lib-string.md) ---
.segmentdef stringlibOut [outBin="../tasks-out/temp/stringlib." + variant + ".bin"]
.segment stringlibOut
.pc = $5000 + SHIFT
.import source "src/libs/string.asm"

// --- sidlib - lib 5 (lazy), relocatable; the Sidplayer (sidplay.inc) behind kSidPlay/kSidHush; callers must declare ZP $02-$0A ---
.segmentdef sidlibOut [outBin="../tasks-out/temp/sidlib." + variant + ".bin"]
.segment sidlibOut
.pc = $5000 + SHIFT
.import source "src/libs/sid.asm"

// --- ipclib - lib 6 (lazy), relocatable; two halves behind the same two entries - byte channels (X = 0-3, a 128-byte ring in the library's own shared data, lock-free SPSC) and block channels (X = $80-83, whole 256-byte frames of REU bank 250, 64 frames per channel, length per frame in ipcBlkLen); no caller ZP, and no third call index because LIB_CALLS is at its ceiling ---
.segmentdef ipclibOut [outBin="../tasks-out/temp/ipclib." + variant + ".bin"]
.segment ipclibOut
.pc = $5000 + SHIFT
.import source "src/libs/ipc.asm"

// --- spritelib - lib 7 (eager), relocatable; the sprite API behind four call entries (sheet/frame/pos/reg) -- per-task sprite state, handed over with the display (docs/lib-sprite.md) ---
.segmentdef spritelibOut [outBin="../tasks-out/temp/spritelib." + variant + ".bin"]
.segment spritelibOut
.pc = $5000 + SHIFT
.import source "src/libs/sprite.asm"

// --- mouselib - lib 8 (eager), relocatable; the 1351 reader behind one dispatching entry (kMouseCall, call 39): MOUSE_READ publishes raw x/y and signed deltas in kArg+0..3 with the buttons in A, MOUSE_ENABLE primes, MOUSE_DISABLE refuses. Reads $D419/$D41A with the PRA $DC00 select and DDRA per bit under SEI, and never consults mouseKind (docs/lib-mouse.md) ---
.segmentdef mouselibOut [outBin="../tasks-out/temp/mouselib." + variant + ".bin"]
.segment mouselibOut
.pc = $5000 + SHIFT
.import source "src/libs/mouse.asm"

// --- joylib - lib 10 (lazy), relocatable; the joystick in either control port behind one dispatching entry (kJoyCall, call 43): JOY_READ with X = port returns the held directions and fire active-high in A (JOY_UP/DOWN/LEFT/RIGHT/FIRE), 0 when the caller does not hold the keyboard focus. Port 1 is read with the keyboard rows deselected, both under SEI with $DC00/$DC02 restored (docs/lib-joy.md) ---
.segmentdef joylibOut [outBin="../tasks-out/temp/joylib." + variant + ".bin"]
.segment joylibOut
.pc = $5000 + SHIFT
.import source "src/libs/joy.asm"

// --- screenlib - lib 11 (lazy), relocatable; kShareScreen (the call every command makes at start-up to attach to the shell's surface), kTakeScreenOwnership, kViewScreen, kGetScrollRegion, kSetCursorColor -- calls 44-48, moved out of the resident kernel (docs/dynamic-libraries.md) ---
.segmentdef screenlibOut [outBin="../tasks-out/temp/screenlib." + variant + ".bin"]
.segment screenlibOut
.pc = $5000 + SHIFT
.import source "src/libs/screen.asm"

// --- sprmultlib - lib 12 (EAGER), relocatable; the virtual-sprite multiplexer behind five call entries (pos/look/hide/update/off, calls 49-53) -- up to 16 virtual sprites on the eight hardware slots, scheduled once a frame and published by the task frame hook at raster splits. Eager because its hook is an absolute address: a lazy library can be reloaded at a different pool address. docs/lib-sprmult.md ---
.segmentdef sprmultlibOut [outBin="../tasks-out/temp/sprmultlib." + variant + ".bin"]
.segment sprmultlibOut
.pc = $5000 + SHIFT
.import source "src/libs/sprmult.asm"

// --- mousetest - declares LIB_MOUSE - the 1351 protocol readout (docs/lib-mouse.md): reads $D419/$D41A directly, with the PRA $DC00 multiplexer select and DDRA per bit under SEI, and prints the raw POT byte, the position mod 64, the delta since the last sample, the running total and PA5..PA0 of $DC00 on the shell's SHARED screen, refreshed once every 4 displayed frames. 'l' takes the same sample through mouse.lib instead, 'p' switches control port and 'h' cycles the hold; any other key exits. It takes the keyboard focus with kSwitchView (the format pattern) so the key read works, and does not consult mouseKind, so it diagnoses a machine the OS believes has no mouse. fsName is 9 chars: the REU FS caps a filename at 11, and the typed command is the FS name, not `name` ---
.segmentdef mousetestOut [outBin="../tasks-out/temp/mousetest." + variant + ".bin"]
.segment mousetestOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/mousetest.asm"

// --- mouse - declares the pointer device: 'mouse 1351' / 'mouse off' write the kernel's mouseKind byte ($E530, 0 = off, 1 = 1351), and bare 'mouse' prints the current setting ('? mouse 1351 off' for an unrecognised argument, with the byte untouched). Policy only -- no libraries, no hardware, silent on success; a machine that has a 1351 declares it with a line in boot.bat, which the shipped image carries (docs/lib-mouse.md) ---
.segmentdef mouseOut [outBin="../tasks-out/temp/mouse." + variant + ".bin"]
.segment mouseOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/mouse.asm"

// --- ovltest - the overlay facility's self-test (writing-relocatable-tasks.md section 16): three overlays in two overlay files (ovltest.ovl: 0 and 1, ovltest.ov1: 2) behind a 512-byte window, loaded by overlay.lib; prints one line per check and how many passed ---
.const ovltestOvWinSize = 512
.const ovltestOvCount = 3
.var ovltestOvNames = List().add("ovltest.ovl", "ovltest.ov1")
.segmentdef ovltestOut [outBin="../tasks-out/temp/ovltest." + variant + ".bin"]
.segment ovltestOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/ovltest.asm"
.segmentdef ovltestOv0 [outBin="../tasks-out/temp/ovltest.ov0." + variant + ".bin"]
.segment ovltestOv0
.pc = $1000
.pseudopc ovtOvm.win {
.import source "src/tasks/cmd/ovltest-ov0.inc"
.assert "ovltest: overlay 0 fits the window", (* - ovtOvm.win) <= ovltestOvWinSize, true
}
.segmentdef ovltestOv1 [outBin="../tasks-out/temp/ovltest.ov1." + variant + ".bin"]
.segment ovltestOv1
.pc = $1000
.pseudopc ovtOvm.win {
.import source "src/tasks/cmd/ovltest-ov1.inc"
.assert "ovltest: overlay 1 fits the window", (* - ovtOvm.win) <= ovltestOvWinSize, true
}
.segmentdef ovltestOv2 [outBin="../tasks-out/temp/ovltest.ov2." + variant + ".bin"]
.segment ovltestOv2
.pc = $1000
.pseudopc ovtOvm.win {
.import source "src/tasks/cmd/ovltest-ov2.inc"
.assert "ovltest: overlay 2 fits the window", (* - ovtOvm.win) <= ovltestOvWinSize, true
}
.segmentdef ovltestOvMeta [outBin="../tasks-out/temp/ovltest.ovmeta." + variant + ".bin"]
.segment ovltestOvMeta
.pc = $1000
.word ovtOvm.win - ($5000 + SHIFT + 256)
.word ovtOvm.stamp - ($5000 + SHIFT + 256)
.word ovltestOvWinSize
.word ovtOvm.init - ($5000 + SHIFT + 256)
.word ovtOvm.ensure - ($5000 + SHIFT + 256)
.word ovtOvm.reset - ($5000 + SHIFT + 256)
.word ovtOvm.res - ($5000 + SHIFT + 256)
.word ovtOvm.depth - ($5000 + SHIFT + 256)
.word ovtOvm.ok - ($5000 + SHIFT + 256)
.word ovtOvm.delta - ($5000 + SHIFT + 256)
.word ovtOvm.winEnd - ($5000 + SHIFT + 256)

// --- overlaylib - lib 13 (lazy), relocatable; a task's overlays behind two call entries (kOvInit/kOvChange, calls 54-55) -- finds the task's own file with the resident kReuFindFile and reads it with its own REU transfers (split at a bank's end), relocating each overlay by the task's page delta; reentrant: what a change carries lives in the task's control block, kArg and kPtr/srcPtr, and the library's buffer is used only with interrupts off (docs/lib-overlay.md) ---
.segmentdef overlaylibOut [outBin="../tasks-out/temp/overlaylib." + variant + ".bin"]
.segment overlaylibOut
.pc = $5000 + SHIFT
.import source "src/libs/overlay.asm"

// --- prolog - the Prolog interpreter (docs/prolog.md): own hires-text surface, banner, ?- prompt, prolog.fnt; a typed line is a query: the solver, the clause database and the built-ins, with a Prolog prelude ---
.const prologOvWinSize = 2048
.const prologOvCount = 10
.var prologOvNames = List().add("prolog.ovl")
.segmentdef prologOut [outBin="../tasks-out/temp/prolog." + variant + ".bin"]
.segment prologOut
.pc = $5000 + SHIFT
.import source "src/tasks/dynamic/prolog.asm"
.segmentdef prologOv0 [outBin="../tasks-out/temp/prolog.ov0." + variant + ".bin"]
.segment prologOv0
.pc = $1000
.pseudopc plOvm.win {
.import source "src/tasks/dynamic/prolog-ovr.inc"
.assert "prolog: overlay 0 fits the window", (* - plOvm.win) <= prologOvWinSize, true
}
.segmentdef prologOv1 [outBin="../tasks-out/temp/prolog.ov1." + variant + ".bin"]
.segment prologOv1
.pc = $1000
.pseudopc plOvm.win {
.import source "src/tasks/dynamic/prolog-ovw.inc"
.assert "prolog: overlay 1 fits the window", (* - plOvm.win) <= prologOvWinSize, true
}
.segmentdef prologOv2 [outBin="../tasks-out/temp/prolog.ov2." + variant + ".bin"]
.segment prologOv2
.pc = $1000
.pseudopc plOvm.win {
.import source "src/tasks/dynamic/prolog-ovd.inc"
.assert "prolog: overlay 2 fits the window", (* - plOvm.win) <= prologOvWinSize, true
}
.segmentdef prologOv3 [outBin="../tasks-out/temp/prolog.ov3." + variant + ".bin"]
.segment prologOv3
.pc = $1000
.pseudopc plOvm.win {
.import source "src/tasks/dynamic/prolog-ovb1.inc"
.assert "prolog: overlay 3 fits the window", (* - plOvm.win) <= prologOvWinSize, true
}
.segmentdef prologOv4 [outBin="../tasks-out/temp/prolog.ov4." + variant + ".bin"]
.segment prologOv4
.pc = $1000
.pseudopc plOvm.win {
.import source "src/tasks/dynamic/prolog-ovb2.inc"
.assert "prolog: overlay 4 fits the window", (* - plOvm.win) <= prologOvWinSize, true
}
.segmentdef prologOv5 [outBin="../tasks-out/temp/prolog.ov5." + variant + ".bin"]
.segment prologOv5
.pc = $1000
.pseudopc plOvm.win {
.import source "src/tasks/dynamic/prolog-ovp.inc"
.assert "prolog: overlay 5 fits the window", (* - plOvm.win) <= prologOvWinSize, true
}
.segmentdef prologOv6 [outBin="../tasks-out/temp/prolog.ov6." + variant + ".bin"]
.segment prologOv6
.pc = $1000
.pseudopc plOvm.win {
.import source "src/tasks/dynamic/prolog-ovg.inc"
.assert "prolog: overlay 6 fits the window", (* - plOvm.win) <= prologOvWinSize, true
}
.segmentdef prologOv7 [outBin="../tasks-out/temp/prolog.ov7." + variant + ".bin"]
.segment prologOv7
.pc = $1000
.pseudopc plOvm.win {
.import source "src/tasks/dynamic/prolog-ovf.inc"
.assert "prolog: overlay 7 fits the window", (* - plOvm.win) <= prologOvWinSize, true
}
.segmentdef prologOv8 [outBin="../tasks-out/temp/prolog.ov8." + variant + ".bin"]
.segment prologOv8
.pc = $1000
.pseudopc plOvm.win {
.import source "src/tasks/dynamic/prolog-ovc.inc"
.assert "prolog: overlay 8 fits the window", (* - plOvm.win) <= prologOvWinSize, true
}
.segmentdef prologOv9 [outBin="../tasks-out/temp/prolog.ov9." + variant + ".bin"]
.segment prologOv9
.pc = $1000
.pseudopc plOvm.win {
.import source "src/tasks/dynamic/prolog-ovs.inc"
.assert "prolog: overlay 9 fits the window", (* - plOvm.win) <= prologOvWinSize, true
}
.segmentdef prologOvMeta [outBin="../tasks-out/temp/prolog.ovmeta." + variant + ".bin"]
.segment prologOvMeta
.pc = $1000
.word plOvm.win - ($5000 + SHIFT + 256)
.word plOvm.stamp - ($5000 + SHIFT + 256)
.word prologOvWinSize
.word plOvm.init - ($5000 + SHIFT + 256)
.word plOvm.ensure - ($5000 + SHIFT + 256)
.word plOvm.reset - ($5000 + SHIFT + 256)
.word plOvm.res - ($5000 + SHIFT + 256)
.word plOvm.depth - ($5000 + SHIFT + 256)
.word plOvm.ok - ($5000 + SHIFT + 256)
.word plOvm.delta - ($5000 + SHIFT + 256)
.word plOvm.winEnd - ($5000 + SHIFT + 256)

// --- dirlib - lib 15 (lazy), relocatable; directory/path helpers behind nine entries (resolve/mkdir/rmdir/getCwd/setCwd/split/openPath/createPath/renamePath, calls 64-72); per-task cwd stored in taskCwdLo/Hi ---
.segmentdef dirlibOut [outBin="../tasks-out/temp/dirlib." + variant + ".bin"]
.segment dirlibOut
.pc = $5000 + SHIFT
.import source "src/libs/dir.asm"

// --- mkdir - create a directory path (dir.lib) ---
.segmentdef mkdirOut [outBin="../tasks-out/temp/mkdir." + variant + ".bin"]
.segment mkdirOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/mkdir.asm"

// --- rmdir - remove an empty directory path (dir.lib) ---
.segmentdef rmdirOut [outBin="../tasks-out/temp/rmdir." + variant + ".bin"]
.segment rmdirOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/rmdir.asm"

// --- cd - change current directory (dir.lib) ---
.segmentdef cdOut [outBin="../tasks-out/temp/cd." + variant + ".bin"]
.segment cdOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/cd.asm"

// --- pwd - print current directory path (dir.lib) ---
.segmentdef pwdOut [outBin="../tasks-out/temp/pwd." + variant + ".bin"]
.segment pwdOut
.pc = $5000 + SHIFT
.import source "src/tasks/cmd/pwd.asm"
