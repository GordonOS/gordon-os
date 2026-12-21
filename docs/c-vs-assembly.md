# C versus assembly: the sprite-demo case study

This note compares hand-written 6502 assembly with cc65 C on GordonOS, using three
programs that do the same job: the assembly demo `sprdemo`, the straight C clone
`csprdm1` and the tuned C clone `csprdm2`. It explains how to measure them, what the
measurements show, how to optimise cc65 C for speed and space, and when assembly is
still the right tool. The guides are [c.md](c.md) and [c-reference.md](c-reference.md);
the compiler's own documentation is the [cc65 Users Guide](https://cc65.github.io/doc/cc65.html).

## Summary

All three programs draw eight fixed-point balls on the eight VIC-II sprite slots, bounce
them off the walls and each other with the same ellipse contact table, and update once per
displayed frame. `csprdm1` and `csprdm2` make exactly the same sprite calls as `sprdemo`
over 120 frames (checked by `tests/py65/c_sprdem.py`).

| Task | Source | Code bytes | Code pages | Live pool pages | Cycles / 120 frames | Cycles / frame | Relative to `sprdemo` |
|---|---|---|---|---|---|---|---|
| `sprdemo` | assembly (`sprdemo.inc`) | 985 | 4 | 5 (4 + `sprite.lib`) | 442,538 | 3,688 | 1.00x |
| `csprdm1` | C, straight layout (`csprdm1.c`) | 3,856 | 16 | 17 (16 + `sprite.lib`) | 4,155,316 | 34,628 | 9.39x |
| `csprdm2` | C, tuned (`csprdm2.c`) | 3,175 | 13 | 14 (13 + `sprite.lib`) | 814,747 | 6,790 | 1.84x |

On the PAL machine a displayed frame is 312 raster lines × 63 cycles = **19,656 cycles**.
That makes the speed result a frame-budget question, not just a ratio:

- `sprdemo` uses about **19%** of a frame in task-side cycles.
- `csprdm2` uses about **35%** of a frame and fits with room for the kernel's sprite
  writes and the scheduler.
- `csprdm1` uses about **176%** of a frame, so its update cannot finish inside one
  displayed frame and it advances on alternate frames — the "half speed" effect seen at
  the keyboard. Compiled with no optimiser at all, it is 69,320 cycles per update (3.5
  frames' worth).

`csprdm2` is **5.10x faster** than `csprdm1` and **681 B / 3 code pages smaller**, at
1.84x the assembly demo's cycle count and 3.2x its code size. The tuned C version is
large enough to see the assembly cost of the language, but small and fast enough to hit
the frame rate comfortably.

## The three programs

- [`sprdemo.inc`](../src/tasks/dynamic/sprdemo.inc) is the assembly reference: fixed-point
  x (`fraction`, low, high) and y (`fraction`, integer), signed two's-complement
  velocities, wall clamps, and the 24-entry ellipse `hitT` table. It is a `.tsk` with
  `dataSize = 0`, a 7-byte ZP window (`$02/$07`) and 985 bytes of code.
- [`csprdm1.c`](../src/c/csprdm1.c) is the straight C layout: ten parallel byte arrays,
  a separate `tick()` function called once per frame, no register variables and no
  hand-tuned arithmetic. It is the version kept for comparison.
- [`csprdm2.c`](../src/c/csprdm2.c) is the same physics rearranged for cc65: the per-frame
  update is in `main`, the hot locals are `register` variables, the fixed-point carries
  use byte arithmetic, and the collision prefilter stays a compact loop. It emits the
  same sprite calls as `sprdemo` frame by frame.

Both C tasks are relocatable `.tsk`s, re-runnable (`KF_RE_RUNNABLE`), use `LIB_SPRITE`
(one eager page) and declare the usual C window `$02/$50` (80 bytes). They have a
128-byte instance buffer for the C software stack and globals.

## Measurement method

The numbers come from the py65 harness in [`tools/py65c.py`](../tools/py65c.py), the same
harness that runs the C and kernel py65 suites:

- all three tasks start at the same pool page (`$60`) with the same kernel RNG seed, the
  same frame clock and the same scripted key list: 120 zero keys, then `q`;
- `kSpriteSheet`, `kSpriteFrame`, `kSpritePos`, `kSpriteReg`, `kRandom`, the cursor and
  the frame clock are traps in `py65c.py`, so the cycle count is the **task's own 6502
  code**; the kernel routine bodies are not charged (both versions pay those in the real
  machine, so the comparison is like-for-like);
- the trace test [`tests/py65/c_sprdem.py`](../tests/py65/c_sprdem.py) asserts that
  `csprdm1` and `csprdm2` make identical sprite calls to `sprdemo` over those 120 frames,
  including wall bounces and ball-ball contacts.

Code sizes are the `cc-build.py` code-body sizes (CODE/RODATA/DATA/BSS; the 256-byte
header and fixup table are not included); live pool pages are from
`tools/check-pool-budget.ps1`, which adds the eager `LIB_SPRITE` page.

## Size and memory comparison

| Measure | `sprdemo` (asm) | `csprdm1` (C straight) | `csprdm2` (C tuned) |
|---|---|---|---|
| Code body | 985 B | 3,856 B | 3,175 B |
| Code pages | 4 | 16 | 13 |
| Live pool footprint | 5 pages | 17 pages | 14 pages |
| Instance data (`dataSize`) | 0 B | 128 B | 128 B |
| ZP window | `$02/$07` | `$02/$50` | `$02/$50` |
| Cycles / frame | 3,688 | 34,628 | 6,790 |

The C runtime costs a fixed floor before any user code: the `zeropage.s` runtime layout
uses 36 bytes (including the 16-byte register bank), and the 128-byte instance buffer is
the C software stack. The code-size gap is mostly cc65's code generation — byte arrays
are indexed with `ldy index / lda array,y` reloads, 16-bit operations go through runtime
helpers, and every call has a software-stack frame. The tuned C source closes part of
that gap (681 B, 3 pages) without changing the algorithm.

## How the straight C version was optimised

### 1. Compiler flags

The single biggest easy win is to compile with the optimiser. `csprdm1` with the same
source, built with different flags:

| Flags | Cycles / 120 frames | Cycles / frame | Code bytes | Code pages |
|---|---|---|---|---|
| none | 8,318,441 | 69,320 | 5,637 | 23 |
| `-O` | 4,252,174 | 35,435 | 3,901 | 16 |
| `-O -Oi -Os` | 4,153,592 | 34,613 | 3,856 | 16 |
| `-O -Oi -Os -Or --register-space 16` | 4,153,592 | 34,613 | 3,856 | 16 |

- `-O` alone cuts cycles in half and shrinks the body by 1.7 KB.
- `-Oi` (same as `-O --codesize 200`) allows more inlining; `-Os` inlines some standard
  functions. Together they save a little more on this source.
- `-Or` has no effect on `csprdm1` because it declares no `register` variables; it is
  crucial for `csprdm2`, whose hot locals use the register bank.

These flags are not optional extras in the tree: `CC_OPT` in
[`tools/cc-build.py`](../tools/cc-build.py) is
`-O -Oi -Os -Or --register-space 16` and is applied to every C source — task sources,
the `src/clib/` runtime and C overlays — so the default build, `build-tasks.ps1` and
the F5 *Build & Launch with fresh REU* flow all use them.

`--register-space 16` needs matching zero-page storage. cc65's own `none.lib` reserves
only six bytes for `regbank`; [`src/clib/zeropage.s`](../src/clib/zeropage.s) replaces
that layout with a 16-byte `regbank`, and `cc-build.py` checks the full `ZEROPAGE`
footprint (register bank included) against the task's window. The usual C window is
therefore `$02/$50` (80 bytes: 36 runtime + 31 `printf` state + room for `sprintf.s`).
Do not raise `--register-space` without allocating the space and checking the window.

### 2. Source-level wins in `csprdm2`

Going from `csprdm1` to `csprdm2` at the same compiler flags saved **3.34 million cycles
(80% of the straight version's cycles)** and 3 pages:

- **Put the per-frame update in `main`.** cc65 saves and restores the register bank at
  the entry and exit of every function that uses register variables. In an earlier
  compact variant, moving the same update out of a called `tick()` and into `main`
  removed about 60,000 cycles over 120 frames (~500 cycles per frame) and 80 bytes.
  Keep the hot frame loop in one function.
- **Use `register` for the hot locals.** `csprdm2` puts the loop counters and the fixed-
  point scratch bytes in the register bank (11 variables fit in the 16-byte bank). The
  [cc65 Users Guide](https://cc65.github.io/doc/cc65.html) is explicit that register variables cost about 20 bytes of save/restore
  per variable per function, so use them for hot locals in a function that already owns
  the loop; declarations in interior blocks are silently treated as `auto`.
- **Use byte carries instead of 16-bit expressions.** The fixed-point add is a chain of
  8-bit `adc` operations with an explicit carry byte (`if (dx < t) carry = 1`), not a
  16-bit sum or a `bool` variable. cc65 turns 16-bit temporaries into `pushax`/`ptr1`
  sequences and turns `x = (a < b)` into calls to the `boolult` helper; both are larger
  and slower in a per-frame loop.
- **Keep the collision prefilter compact and un-unrolled.** The 28 pair tests per frame
  reject most pairs on the first `dx >= 24` test; keeping that as a normal `for` loop
  gives the best size/speed compromise. Tuning experiments with unrolled loops were
  rejected: unrolling the move loop reached about 0.80M cycles but grew a 13-page
  version to 21 pages, and unrolling the collision loop reached about 0.71M cycles but
  grew it to 58 pages.
- **Do not replace the parallel byte arrays with a struct pointer.** cc65 copies a
  pointer variable into its zero-page indirect pointer on every field access; an
  earlier struct-pointer rewrite of this benchmark measured about 1.6M cycles against
  0.88M for the compact array version, and was larger. Parallel `unsigned char` arrays
  indexed by a register counter are the better cc65 layout here.
- **Call the kernel once per ball, not once per field.** `csprdm2` calls `kSpritePos`
  once at the end of each ball's update with the new `x`/`y`; it does not position the
  ball before and after a bounce.

The `csprdm2` breakdown (one loop removed at a time, same build) shows where the
remaining cycles go:

| Configuration (one loop removed at a time) | Cycles / 120 frames | Cycles / frame |
|---|---|---|
| Full `csprdm2` | 812,952 | 6,775 |
| Frame update removed (main/seed/launch/yield only) | 50,597 | 422 |
| Collision loop removed (move pass + `kSpritePos`) | 504,849 | 4,207 |
| Move loop removed (collision pass only) | 327,219 | 2,727 |

Subtracting the 50.6k baseline, the move/position pass costs about 455k cycles (~56% of
the full run) and the collision pass about 277k (~34%); the remaining ~4% is the
interaction between the two passes and code layout. The collision-only figure uses the
launch positions for every frame, so it is an estimate. The useful result is that the
**move pass dominates**. The next speed work, if any, belongs there: fewer array
accesses per ball, or a hand-written 6502 inner loop.

### 3. What this says about C versus assembly

- Assembly wins on peak speed and size: `sprdemo` is 1.84x faster in task-side cycles
  than `csprdm2` and less than a third of its code size. It has no C runtime, a 7-byte
  ZP window and no instance data buffer.
- Optimised C is fast enough for ordinary full-screen tasks: `csprdm2` fits in well under
  half a PAL frame, so the displayed frame rate is the same as the assembly demo's.
- The crossing point is a **frame budget**, not an abstract ratio. Any version whose
  task-side work passes ~19,656 cycles per update will skip displayed frames; measure the
  per-frame count before assuming a C task is fast enough.
- Assembly remains the right choice for the kernel, interrupt handlers, raster hooks,
  tiny startup code, and inner loops that must fit a strict cycle/size budget. C is the
  right choice for ordinary tasks, commands and demos where the task can be written and
  maintained as C and still fits its frame and pool budget.

## Recommendations for C size and speed on GordonOS

1. **Build with the standard flags.** Do not override `CC_OPT` in `tools/cc-build.py`; a
   local `cl65` invocation that drops `-O` or the register bank gives away most of the
   win (see the flag table above).
2. **Measure with py65 before and after a change.** Use the `CTask` harness with a fixed
   frame count and key list, and compare the task's cycle count and code size. For a
   clone of an assembly task, also assert exact sprite/kernel call trace equality (as
   `tests/py65/c_sprdem.py` does).
3. **Keep the frame loop in one function.** Avoid calling a small `tick()` from `main`
   when the function uses register variables; either inline the update or keep it in
   `main`.
4. **Spend the register bank on the hottest locals.** At most 16 bytes are available in
   the task's window; use `register` for counters and the few scratch bytes in the
   innermost loop, and remember that a function which uses them pays a save/restore
   prologue and epilogue. Declare them at function top level, not in an inner block.
5. **Use 8-bit arithmetic wherever the algorithm allows.** Break 16-bit sums into a
   carry byte; avoid `unsigned int` lvalues and 16-bit arrays in loops; do not assign a
   comparison to a variable (`bool` results call helpers) — use an `if` and a byte.
6. **Prefer parallel arrays and a compact loop.** A struct pointer costs a pointer copy
   per field access; an unrolled loop trades a large size increase for a small cycle
   gain. Keep the prefilter early-exit form and accept a slight cycle cost for a large
   code-size saving.
7. **Watch the fixed costs.** A C task pays for the 36-byte runtime ZP layout, the
   80-byte ZP window, the 128-byte instance stack and the linked library pages. Count
   them in the pool budget (`tools/check-pool-budget.ps1`), not just the code pages.
8. **Move the inner loop to assembly if the numbers demand it.** The kernel boundary is
   already open: an assembly routine can be called from C through the binding table, and
   a C task can keep its screen and state while a hand-written routine handles the hot
   loop. The `printf` formatter and the runtime's assembly hooks are the existing
   examples of this split.

## Reproducing the measurements

Build the tree and the two C clones, then check the exact-trace test:

```sh
python tools/cc-build.py --only csprdm1
python tools/cc-build.py --only csprdm2
python tests/py65/c_sprdem.py
```

To time a task, run it through `tools/py65c.CTask` with `frame_clock=True` and 120 zero
keys followed by `to_screen ("q")[0]`, and subtract `mpu.processorCycles` before and
after. The same harness is used by the `tests/py65` suite; the cycle numbers above are
from that measurement, with the `csprdm2` breakdown taken by rebuilding one copy with
one loop removed at a time.

