---
name: gordonos-6502-assembly
description: >
  Write, review, debug, and optimize 6502/6510 assembly for GordonOS: kernel code,
  dynamic tasks, libraries, overlays, boot code, interrupt handlers, zero-page layout,
  screen and sprite code, REU DMA, and the C/assembly boundary. Use whenever a task
  touches .asm or .inc files, discusses 6502 instructions, addressing modes, branches,
  register or kArg clobbers, ZP ownership, or needs to adapt generic 6502 advice to
  GordonOS. Triggers on MOS 6502, 6510, C64 assembly, KickAssembler, or ca65 in this
  repository.
---

# GordonOS 6502 Assembly

This is a GordonOS-specific skill. Generic NES/C64/65C02 references are not
authoritative here; the repository's own rules and source are.

## Read first

1. [`.github/copilot-instructions.md`](../../copilot-instructions.md) -- the complete
   GordonOS rules, including the ZP ownership table, the kernel call clobber table,
   the dynamic-task ABI, and the build gates. This skill is a working index, not a
   replacement for it.
2. The relevant document:
   - `docs/kernel.md` -- kernel calls, display, sprites, raster, cursor and ZP layout.
   - `docs/memory-map.md` -- address space, pool, REU layout and task headers.
   - `docs/writing-relocatable-tasks.md` -- task build, relocation, headers and modes.
   - `docs/c-vs-assembly.md` -- choosing C vs assembly, cc65 optimisation and the
     measured sprite-demo case study.
   - `docs/library-call-inventory.md` / `docs/lib-*.md` -- library contracts.
   - `docs/development.md` -- build scripts, verification gates, generated facts and
     VICE workflow; `docs/lib-overlay.md` for overlay contracts.
   - `tests/README.md` -- py65/VICE test layout and the VS Code Testing view.
3. If hardware or VICE behaviour matters, check the documentation or the relevant
   source/disassembly (Rule 9). Do not guess.

## Target and instruction limits

- Target is the **NMOS 6502/6510** in a PAL Commodore 64. Do not use 65C02 or
  undocumented opcodes (`bra`, `phy`, `ply`, `stz`, `trb`, `tsb`, etc.).
- Branches are relative **-128..+127 bytes**. If a target is out of range, invert
  the branch and use `jmp` (Rule 4). Do not rearrange logic blindly to shorten one.
- KickAssembler silently truncates an immediate wider than 8 bits (`lda #1016` becomes
  `lda #$F8`). Split values with `#<` / `#>` and named constants when they can exceed
  255. Remember `>` binds looser than `+` and `*`.
- There is **no `(zp),X` addressing mode**. KickAssembler accepts `sta (ptr),x` but
  emits plain `ptr,x`. Use `(zp,X)` only for indexed-indirect, `(zp),Y` for a base
  pointer with the same `Y` on source and destination, or fold `X` into the pointer.
- Use `.encoding "screencode_mixed"` for strings and character literals. `.text`
  literals and keyboard input are screen codes, not PETSCII (`A-Z` are `$01-$1A`
  unshifted). Reject `$00` and the control/function key range explicitly; "printable"
  is not `>= $20`.
- Keep comments pure 7-bit ASCII and describe the present rule, not its history
  (Rule 14). Bug numbers and "used to" belong in `docs/bugs.md` or
  `docs/bugs-archive.md`.

## Zero page and register safety

- **Never use ZP `$00-$01`** (6510 I/O port), `$F0` (kernel `blinkRate`), or the
  IRQ/scheduler-owned `$FB-$FF` (`tmpPtr`, `curTask`, `saveSP`, `kbTemp`).
- `$F1-$FA` are per-task saved/restored pointers; a routine must preserve what its
  caller expects through the documented contract, not assume a task/IRQ value.
- `$02-$EF` is the per-task window. A task declares `zp_base` / `zp_len` in its binary
  header; the scheduler DMAs that region to/from the task's REU shadow on every
  switch. Do not use undeclared ZP or another task's shadow.
- Kernel code that must survive a context switch uses the kernel's own state, not a
  task's ZP window. A task may only treat its declared window as its own scratch.
- Screen output routines clobber `A`, `X`, `Y`, `kPtr` and usually `kArg`. `X` is
  especially easy to lose: `kSetTextColor`, `kSetCursorColor`, `kEnableCursor`,
  `kDisableCursor`, and many kernel calls load `X`. Consult the full clobber table in
  `.github/copilot-instructions.md` before holding a value across a call.
- Capture `C` immediately after a call if it matters; `lda #imm` does not clear it but
  almost any `jsr` does. Never test a carry after another call.
- `kArg` is 8 bytes (`$4000-$4007`); `$4008` is `savedSP[0]` and is rewritten on every
  context switch. Never use `kArg+8` or higher. `kArg+4` is the DMA length high byte for
  REU helpers. Any kernel call may clobber `kArg`; treat it as call-local scratch.
- A blocking call's register inputs do not survive: `SYS_SLEEP` opens with
  `ldx curTask` and returns with `X = curTask`; `SYS_YIELD` returns `A = 0` and
  `Y = syscall#*2`. Park needed values on the task's own stack (the scheduler keeps
  each task's SP) and re-derive them after the wait.
- An entry point reached by `jmp` or a branch must not end in a tail `rts` unless its
  own entry was a `jsr`; the `rts` would return to the wrong frame. A helper returning
  an index must document which register holds it.

## Interrupts, scheduler and display

- IRQs fire asynchronously. Never touch IRQ-owned ZP or scheduler state at task level.
  Inside a `sei` window, do not call anything that can block or re-enable interrupts
  (for example a syscall dispatcher).
- `rasterCommit` has a hard deadline: its guard skips a late commit rather than
  publishing a split sprite. Do not remove the guard or move the commit later.
- `sprShXHi` is state, not a latch; the commit must read it, never `lsr`/RMW it.
- Animate on `frameCount` (`$CFFF`), not the scheduler tick: compare for change (it
  wraps at 8 bits), and still call `SYS_YIELD` so other tasks run.
- A task that takes the display with `kSwitchView` must un-draw the live blink block
  first, inside `php` / `sei` / `kBlinkReset` / `kSwitchView` / `plp`, with no syscall
  in the window. The kernel route `doGfxSwitch` erases the cursor for every switch.
- A surface's cursor position exists only in its video-matrix tail (`$07E8` col,
  `$07E9` row, `$07EA` on). A routine that moves the cursor must end via
  `curSyncTail` / `curSyncSet` (or the matching kernel call); do not move it without
  syncing.
- **Never write the last cell of the last row of a scroll region with a
  cursor-carrying writer.** `kPrintChar` / `kPrintGlyph` / `kNewline` wrap and scroll
  on that cell. Use fixed-cell writers (`kPrintCharAt`, `kPrintGlyphAt`) for frame
  edges and full-screen art. Save/restore `cursorOn` if writing screen memory
  directly, or call the kernel routines that already do so.
- A task that owns `kbFocus` must hand the display over before `kFreeScreen`.
- A task's `kMalloc` may evict another task or its thread children; there is no
  victim if the caller itself is the only candidate. Hold no kernel state across it.

## Strings, input and keyboard

- Compare a source string against a buffer by pre-computing a pointer in `srcPtr` and
  using the same `Y` for both loads (Rule 5). Do not track a running offset with
  push/pop/inc across iterations.
- `kReadKey` cannot distinguish an empty queue from a key-up (`$FF`) byte. A queue
  drain must perform the full 16 unconditional reads; never stop at the first 0.
- Shift state comes from the CIA matrix. In the VICE binary monitor a shifted screen
  code can be injected directly, but `keybShift` cannot be faked; check what the code
  actually tests before declaring a path untestable.

## Decimal mode and arithmetic

- Decimal mode is only defined for **valid BCD operands**. `adc` under `sed` adds 6
  once for any nibble sum over 9; invalid operands can leave `$A-$F` nibbles and print
  as `:` `;` `<` `=` `>` `?`.
- Keep every addend valid BCD: add 2 in a loop instead of doubling a binary count, and
  audit every caller when changing a BCD add. To print a binary value, use a
  repeated-subtraction routine (such as `kByteToDec`) rather than `sed`/`adc`.
- Prefer byte arithmetic and explicit carry flags over 16-bit expressions in hot
  loops; use `unsigned char`/table lookups where possible. In C, remember cc65 V2.19
  miscompiles `(unsigned char)~x` in a 16-bit expression; write `x ^ 0xFF`.
- `kRandom` is a Galois LFSR whose state is not task-visible. To vary a run, advance
  it with `kRandom` calls; do not try to write its seed.
- Use existing kernel routines (`kMul16`, `kDiv16`, `kString`/`string.lib`,
  `kPrintString`, etc.) before writing duplicate arithmetic or output code.

## Dynamic tasks, libraries and loader

- Task code body starts at file offset 256 and runs at `origin + 256`. The `.tsk`
  entry label must be the first label in the body. Write `.word HDR_MAGIC` (never a
  literal `$474F`) and use the `HDR_*` constants from `task-header.inc`.
- With `KF_TAKES_ARGS`, the loader copies command-line bytes into the instance
  buffer's first `min(64, dataSize-1)` bytes. Every header/instance field the startup
  path does not explicitly set is stale input; set every field on every path.
- The spawn syscall clobbers `kArg..kArg+3`; park origin/size on the stack around it.
  Register the returned slot directly; a name scan can match an earlier instance.
- `KF_RE_RUNNABLE` is a statement about pool capacity, not just a flag: a second copy
  needs room for its code and eager library pages. Flag a task re-runnable only when
  the pool can hold two copies.
- A thread child (`SYS_THREADSPAWN`) shares its parent's code pages and globals and
  must not outlive them. Kill cascades the thread subtree; eviction refuses to swap a
  task with live thread children; a child with `$FF`/`$FE` parent is held, not run.
  Reap children before exit.
- A state transition may only move a task between legal states for its current state;
  never overwrite `TA_SWAPPED` or `TA_DEAD` in another path. Guard `sysPause`-style
  writes as the kernel does.
- Library calls: a cold (lazy) call preserves caller state through `libLazy`; a warm
  call follows the library's own header. Library variables are shared by every caller:
  never keep caller-specific state in a library-private byte.
- A helper that uses `kArg` cannot be called while `kArg` is live state. `dlEvict`,
  `surfFreeSlot`, `dynFree` and other loader/kernel helpers clobber it.
- If a routine grows, take space from a free run, not a pinned band; do not place
  kernel code/data below `$0801` (VICE autostart PRG ordering). A change that shifts a
  pinned `$E000` label must pay the size back in place or update every assert and
  consumer in the same commit.

## Build and verification

- Build the kernel with `tools/build-kernel.ps1`, tasks with `tools/build-tasks.ps1`,
  and test with the relevant `tests/py65/*.py` or `tools/verify-map.ps1`. Use
  `tools/kick.ps1` so failed `.assert`s fail the build. `tools/verify-all.ps1` runs
  the local gate sequence; the VS Code Testing sidebar discovers
  `tests/test_project.py` (build, source gates, C/py65 tests and optional VICE quick
  smoke). Use `tools/report-sizes.py`/`check-budgets.py` for size/ABI changes and
  `gen-doc-facts.py -Check` after documentation changes.
- Do not pipe a build or gate through `Select-Object -First N`: it can kill the build
  half-way and hide the exit code. Run gates unpiped when checking status.
- Rebuild affected task binaries and REU images (`tools/build-reu.ps1`) after changes;
  a rebuilt identical file is not proof it ran -- run the task/test.
- Check `python tools/check-ascii.py`, `python tools/check-links.py` and
  `python tools/check-version.py` when documentation or code comments change.
- Do not launch VICE without asking first. When authorised, launch it visibly with
  `tools/vice-drive.py launch` and drive it only through the binary monitor; never
  use window keystrokes or KERNAL buffers. Verify liveness with `frameCount` and read
  the framebuffer before sending keys.

## Optimization checklist

1. Measure before changing: code bytes/pages, live pool pages, ZP window, cycles per
   frame with the py65 `CTask` harness or `tools/measure-cycles.py`.
2. Confirm the running context: kernel vs task vs library vs IRQ. A task cannot use
   kernel ZP or ignore the scheduler's save/restore.
3. Prefer structural wins: fewer kernel/library calls in loops, byte-sized arithmetic
   with a carry byte, compact loops, lookup tables, cached loads, no division in a
   frame loop. Unrolling costs pages; check the budget.
4. Keep hot frame work in one routine where practical; use the register/ZP space the
   context actually owns. For C, follow `docs/c-vs-assembly.md` and the shared
   `CC_OPT` flags in `tools/cc-build.py`.
5. Re-run the exact behaviour test after every optimization. A valid optimization does
   not change what the task draws, returns or prints.
