# Writing C for GordonOS

A C task is an ordinary GordonOS task: the same 256-byte header, the same code body at file
offset 256, the same high-byte fixup table, the same loader, ABI and syscalls. What is new is
where the code is compiled: **cc65 on the PC** (`cl65`/`ca65`/`ld65`), exactly as KickAssembler
is a host tool. There is no compiler on the C64, and no `.c` file is seeded into the REU
filesystem — the compiled task is.

The toolchain lives in `tools/cc-build.py` and the runtime in `src/clib/`. A manifest entry
with `"lang": "c"` is built by that script (inside `tools/build-tasks.ps1`) instead of the
KickAssembler pipeline, and goes through the same header check, pool budget check and REU
seeding as every other task.

## Commands

```
$env:CC65_DIR='C:\tools\c64\cc65'
python tools\cc-build.py                 # every C task in tools/tasks.json
python tools\cc-build.py --only hello    # one task
python tools\cc-build.py --only hello --keep   # leave temp/cc/hello (link maps, objects)
python tools/cc-build.py --selftest      # the fixup-derivation gate
python tools/gen-clib.py                 # regenerate src/clib/gos.s + include/gordonos.h
python tools/gen-clib.py -Check          # the completeness gate
```

`tools/build-tasks.ps1` runs `tools/cc-build.py` for the C tasks; `tools/build-reu.ps1` then
seeds `tasks-out/*.bin` as it does for assembly tasks. cc65 V2.19 is resolved from `CC65_DIR`,
or `vs64.cc65InstallDir` in `.vscode/settings.json`; `build.yml` builds the pinned source
tarball into `.tools/cc65`.

Each build also writes `tasks-out/<name>.lbl` — the base link's label list, used by the py65
tests to call a runtime routine by name.

## From source to task binary

1. Read the `tools/tasks.json` entry: `name`, `source` (a `.c` file), `origin`, `fsName`,
   `kind` (`com` or `tsk`), `dataSize`, `zpBase`/`zpLen`, and optional `libraries`.
2. `cl65 -t none -c` each source (`.com` gets `-DGOS_COM=1`); assemble every runtime module
   and each shim as its own object.
3. Link with `ld65` three times using a generated config, at `origin + 256`, `+$100` and
   `+$200`, each producing the raw body. The config puts `ZEROPAGE/STARTUP/LOWCODE/ONCE/CODE/
   RODATA/DATA/BSS` in the order `none.cfg` uses, with `fill = yes`; the body is trimmed to the
   map's highest segment end.
4. Diff the base and shift images: every byte that moved by `+1` is a fixup. The check link
   must be `+2` at exactly those bytes and equal everywhere else — `derive_fixups` refuses
   anything else (`--selftest` exercises the refusals).
5. Derive the header's `libMask` from the map's *Imports list*: a binding the program
   references names its library through the spec, and the bits are ORed in. A manifest
   `libraries` list, where present, is checked against it.
6. Write `tasks-out/<name>.bin`: the 256-byte header (magic, flags, origin, code size = body
   length, data size, `zpBase`/`zpLen`, `libMask`, name, fixup count/offset, `TASK_ABI`), the
   body, the fixup table and the `$FFFF` sentinel.

The flags are `KF_RELOCATABLE`, plus `KF_TAKES_ARGS` for every non-`.com` C task (the loader
then copies the command line into the instance buffer).

### `.tsk` and `.com`

`kind` selects what `src/clib/start.c` does:

- a **`.com`** shares the shell's screen (`kShareScreen(taskParent[slot])`, then `kLockScreen`)
  and reads its arguments from the shell's `cmdArgsBuf`;
- a **`.tsk`** allocates its own surface (`kAllocScreen(0, $0B, 0, 0, 0)`) and switches the
  display to its own slot (`kSwitchView(slot)`), and its arguments arrive in the instance
  buffer.

`argv[0]` is always the task's own name (`kGetTaskName`, converted to ASCII); `argv[1..]` are
the space-split arguments. `gos_finish` unlocks a shared screen before the runtime exits
through `SYS_EXIT`.

## The runtime: `src/clib/`

| File | Holds | Size in `hello` |
|---|---|---|
| `crt0.s` | `STARTUP`: `c_sp = dataPtr + dataSize`, `jsr zerobss`, `jsr _gos_start`, `jsr callmain`, exit through `SYS_EXIT` | 33 B |
| `args.s` | `initmainargs` (a 1-byte `rts`), `gos_args` (the argv splitter), `argbuf` + `argvtab` BSS | 224 B code + 112 B BSS |
| `start.c` | `gos_data`, `gos_start` (the `.com`/`.tsk` split), `gos_finish` | 84 B code + 1 B BSS |
| `write.s` | `_write`: ASCII → screen code → `kPrintChar`, newline through `kNewline` | linked when stdio output is used |
| `read.s` | `_read`: keyboard → buffered line editor → ASCII for cc65's stdio input | 236 B code + 68 B BSS; linked on `fgets`/`getchar` |
| `charset.s` | `gos_to_screen` / `gos_to_ascii` and the 96-byte table | 39 B code + 96 B table |
| `conv.s` | `_gos_scr1`/`_gos_scr2` (fixed 16-byte screen-code name buffers), `_gos_asc_inplace`, `_gos_dynbuf`, `_gos_err` | linked by FS and loader shims |
| `heap.s` | `malloc`/`free` over `kMalloc`/`kFree` (page rounding, 64-page cap) | 35 B |
| `printf.s` | the hand-written 6502 `printf` | 1,255 B code + 33 B ZP |
| `fp.s`, `fp.c` | `gos_fp_*` over `kFpCall` (five-byte `gos_float`) | linked by `cfp` |
| `gos.s` | **generated** from `gos.spec`: the absolute aliases | 0 B for the aliases |
| `shims.s` | every shim (split into one object per row, so the archive pulls only what is called) | 7-46 B each |
| `gos.spec` | the binding table — one row per kernel entry | — |
| `include/gordonos.h` | **generated**: every binding's prototype, `SYS_*`, `LIB_*`, header flags | — |
| `include/gos.h` | hand-written runtime declarations: `gos_sys`, `gos_to_screen`/`gos_to_ascii`, `gos_data`, `gos_args` | - |
| `include/gordonos_extra.h` | hand-written structs, constants and prototypes the generated header needs | — |

cc65's `none.lib` is the libc: `string.h`, `ctype.h`, `stdlib.h` (`atoi`, `strtol`, `rand`,
`qsort`, ...), `sprintf`/`snprintf`, `puts`, `putchar`, `fgets`, `getchar` and the rest work
unchanged. The runtime replaces only what a task binary cannot inherit: the `_write`/`_read`
hooks, `malloc`/`free` (cc65's heap needs a linker `HEAP` area a task has no room for),
`initmainargs`, `crt0`, and `printf` (below). No runtime function shadows a cc65 one with a
smaller feature set.

The runtime modules are linked whole (not archived) because the runtime and `none.lib` import
from each other; the shims, whose only import from `none.lib` is `popa`, are an archive so a
program pays only for the bindings it calls.

## The two stacks

| Stack | Where | Size | Bound |
|---|---|---|---|
| hardware | page 1, one 256-byte REU image per task | **247 bytes** from SP = `$F7` | a `jsr` costs 2 bytes, and the kernel's IRQ/syscall frames share the page (~25-30 B) |
| software | the instance buffer (`dataSize`, max 255), growing down from `dataPtr + dataSize` | **128 bytes** with the manifest's `dataSize: 128` | locals, arguments and spills; `kMalloc` for anything larger |

All C tasks use `dataSize: 128`. The 704-byte instance heap is shared by the shell and
every spawned task's buffer, so a 255-byte buffer per C task exhausts it as soon as one C
task runs another (`cvol` spawning `ctime` failed with error 12, instance heap full). The
measured software-stack peaks under py65 are `hello` 27 B, `cstring` 78 B and `ctsk` 12 B,
so 128 bytes leaves a useful margin without costing the heap whole slots.

The hardware stack is the hard limit, so the language-subset rule is: **do not recurse
deeply**. The deepest a `printf` call reaches from the `$F7` task top was measured under py65
(`tests/py65/c_task_load.py`) at SP = `$E1`, 22 bytes down, including the `printf` frame and
its helper calls. A C call chain of ordinary depth is safe; a recursive descent over a big
tree is not. A bigger instance buffer means editing the manifest's `dataSize`, and a big
buffer belongs in `kMalloc` (which is page-granular and may evict another task when the pool
is full — state that in the task).

## The zero page window

cc65's `zeropage` segment lives in the task's own window (`zpBase`/`zpLen`, DMA'd per switch):
`$02/$40` (64 bytes) for every C task, which holds cc65's 26 bytes (`c_sp`, `sreg`,
`regsave`, `ptr1..4`, `tmp1..4`, `regbank`) plus `printf`'s 33 bytes of state. `cfp` declares
`$02/$C4` (196 bytes) because `fp.lib`'s five-byte values use the `$90-$C5` window. A switch
with a 64-byte window costs 1,403 cycles (vs 1,115 with none) and the 196-byte window 1,667;
both are pinned in `tools/cycle-ceilings.json`.

## Bindings: every kernel entry, every library

A C program can call everything an assembly task can: the `$E000` jump table, the pinned
stubs that are not table entries (`kSprite*`, `kSpriteV*`, `kOv*`, `kSid*`, `kIpc*`,
`kLibHold`, `kJoyCall`, `kMouseCall`), the 56 library call rows and the 12 syscalls.

**`src/clib/gos.spec` has a row for every one of the 114 kernel entries and 12 syscalls:
26 `alias`, 88 `shim`, 0 `unbound`.** An `alias` is an absolute symbol (`.export _kPrintChar :=
$E003`), so cc65 emits `jsr $E003` with no wrapper; it is used only when the kernel entry
reads its 8-bit argument from A (cc65's `__fastcall__` convention). Everything else is a shim
in `shims.s` that pops its arguments from the software stack and loads the registers the
kernel documents (X, Y, `kArg`, `kPtr`, `srcPtr`), then tail-jumps to the kernel entry. A shim
that takes stack arguments is declared `__fastcall__` (the callee pops); an 8-bit return
value is promoted with `ldx #0` so the high byte of the C `int` is defined.

Conventions at the boundary:

- **Pointers**: an output pointer rides in A/X (the last `__fastcall__` argument); a
  two-pointer call puts the second on the software stack and a shim reads it with
  `ldy #$01 / jsr ldaxysp / jsr incsp2`.
- **Strings**: inside the C program strings are ASCII. A kernel string argument is a
  screen-code buffer, so the shim converts with `gos_to_screen` and converts results back
  with `gos_to_ascii` (file names go through `conv.s`'s fixed 16-byte buffers).
- **`kArg` blocks**: for calls that take a block (`kReuToC64`, `kSetTime`, `kAllocScreen`, the
  `*Call` selectors), the generated prototype takes the C values and the shim lays them into
  `kArg` in the kernel's order. `gordonos_extra.h` declares the hand-written structs and
  `gos_file_info`, `gos_dir_entry`, `gos_mouse`, `gos_sid_play`, `gos_float`,
  `gos_fp_*`, the `JOY_*`/`MOUSE_*`/`OV_*`/`SPR_*`/`FP_*` constants, `gos_err` and the
  kernel data addresses (`GOS_REU_*`, `GOS_FRAME_COUNT`); `include/gos.h` declares the
  runtime's own `gos_sys`, `gos_to_screen`/`gos_to_ascii`, `gos_data` and `gos_args`.
- **Errors**: a kernel call that reports failure through the carry sets the runtime's
  `gos_err` byte (the FS calls return `0`/`1` as documented, and the shim stores the error
  code); a pointer-returning call returns `NULL`, a slot-returning one `-1`, etc. as its
  prototype says.
- **Syscalls**: `gos_sys (n)` (and the `kSyscall` binding) dispatch through the kernel;
  `SYS_*` constants come from the generated header. `gos_sys` returns the dispatcher's A in
  the low byte; `SYS_GETTID` gives the calling slot.
- **`*Call` selectors** (`kFpCall`, `kMouseCall`, `kJoyCall`): the shim takes the selector and
  the C argument/block, loads the documented registers, and returns the result or `-1`.

**`libMask` is derived from the link.** The ld65 map's *Imports list* names every binding the
program referenced; `cc-build.py` maps each to its library through the spec and ORs the bits
into the header, so a program that calls one library entry carries exactly that library's bit.
A lazy library loads on the first call to its entry (`libLazy`), and an eager one at spawn.
`tools/check-pool-budget.ps1` reads the mask from the header and adds the task's `$LiveLazy`
row, which is how a C task's lazy libraries are counted.

## `printf`

`src/clib/printf.s` is a hand-written 6502 formatter. It supports `%d %i %u %o %x %X %c %s %p
%%`, the flags `- + space 0 #`, width and precision (decimal digits or `*`, saturating at 255)
and the `l` modifier for 32-bit values. `\n` goes through `kNewline`; every other character
goes through `gos_to_screen` + `kPrintChar`. It returns the number of characters printed.

Why it is ours: cc65's `printf` chain (`_printf` + `vfprintf` + `ltoa` + `ctype` + `fwrite` +
`puts`) is about 1.7 KB, and a C version was larger still. The 6502 formatter is 1,255 B, and
`hello` with it is **2,807 B = 11 code pages** (12 pages with the lazy `screen.lib`), against
the plan's 12-page gate. `sprintf`, `snprintf` and `vsnprintf` remain cc65's own library
functions; `puts`/`putchar`/`fwrite` go through the runtime's `_write` hook. `%f` is not
implemented: cc65 has no `float` type. For an `fp.lib` value,
`gos_fp_to_str (buf, &value, prec)` in `fpstr.c` formats it as decimal with `prec`
fractional digits (truncated, not rounded); `cfp` uses it to print its results.

## The charset: ASCII inside, screen codes at the edge

Inside the program everything is ASCII — string literals, format strings, `strcmp`,
`toupper`. At the I/O edge the runtime converts through `charset.s`'s 96-byte table:

| Character | Code | Character | Code | Character | Code |
|---|---|---|---|---|---|
| `a`-`z` | `$01`-`$1A` | `A`-`Z` | `$41`-`$5A` | space - `?` | ASCII as-is (`$20`-`$3F`) |
| `_` | `$60` | `\` | `$A0` | `|` | `$5D` |
| `[` | `$1B` | `]` | `$1D` | `^` | `$1E` |
| `{` | `$74` | `}` | `$6A` | `@` | `$DE` |

This is the mapping the C64 keyboard produces (`keyTable`/`keyTableShift` in
`src/kernel/keyboard.inc`) and that `tools/build-reu.ps1` uses for `.pl` files and the seed
script for file names (including `[`, `]`, `^`).

**`~`, the backtick and DEL have no screen code.** They map to the substitute **`?`** (`$3F`),
as does any byte outside printable ASCII. In the reverse direction the first table match wins,
so `$3F` maps back to `?` and every supported character round-trips. C does not need `~`
(`!=`, `&&`, `||`, `!` are what ordinary code uses), and a backtick only ever appears in a
literal.

A `.c` source is not seeded into the REU filesystem and cannot be edited on the machine:
`gordon.fnt` has no glyph for several C punctuation characters and there is no C font. The
source of truth is `src/c/`.

## The C demos

Every library has a demo that visibly runs on the machine, plus the toolchain's own proofs
(`tools/tasks.json` entries with `"lang": "c"`):

| Task | Kind | Code pages | Libraries | What it proves |
|---|---|---|---|---|
| `hello` | `.com` | 11 | screen | the end-to-end proof: `printf`, `fib`, `argv`, `malloc`/`free` |
| `cgets` | `.com` | 12 | screen | cc65's stdio input (`fgets` → `_read`) and the line editor |
| `ctsk` | `.tsk` | 10 | none | the `.tsk` path: own surface, own view, loader argv |
| `cstring` | `.com` | 16 | screen, string | `string.lib` calls, `kReadString` ASCII conversion, `puts` → `_write`, and every `printf` format/flag/width/precision |
| `ctime` | `.com` | 10 | screen, time | `time.lib`: `kGetTime` printed as a clock |
| `cscreen` | `.com` | 10 | screen | `screen.lib` (`kViewScreen`, `kSetCursorColor`) and the scroll-region calls |
| `cfs` | `.com` | 23 | screen, fsread, fswrite | the REU filesystem: REU DMA, save/load/rename/create/open, read/write, dir page |
| `cvol` | `.com` | 11 | screen | `kDynLoad`, `kSyscall`, `kLibHold` |
| `cgfx` | `.tsk` | 9 | gfx | `gfx.lib`: plot/line/box/circle/fill/string on a bitmap surface |
| `cfp` | `.com` | 23 | screen, fp | `fp.lib` through `gos_fp_*` over the `$90-$C5` window, printed decimal via `gos_fp_to_str` |
| `csid` | `.com` | 13 | screen, sid | `sid.lib`: find and load a tune from the REU FS, then `kSidPlay` |
| `cipc` | `.com` | 12 | screen, ipc | `ipc.lib`: post/pick across a channel |
| `cmouse` | `.com` | 11 | screen, mouse | `mouse.lib` via `kMouseCall` |
| `cjoy` | `.com` | 10 | screen, joy | `joy.lib` via `kJoyCall` |
| `cspr` | `.tsk` | 15 | sprite | `sprite.lib`: sheet, frame, position, register and collision |
| `csprm` | `.tsk` | 17 | sprite, sprmult | `sprmult.lib`: virtual-sprite position, look, hide, update and off |
| `covl` | `.com` | 17 | screen, fswrite, overlay | `overlay.lib`: synthesises a two-overlay `.ovl`, switches between them and checks the range refusal |

Pool budget rows (with lazy libraries added) are all in `tools/check-pool-budget.ps1`; the
tightest C task is `cfs` at 34 of 115 pages.

## Tests and gates

| Gate | What it proves |
|---|---|
| `python tools/gen-clib.py -Check` (in `gates.yml` and `build-kernel.ps1`) | the binding table covers 114 kernel entries, 12 syscalls and every library row; the generated header and `gos.s` match the spec |
| `python tools/cc-build.py --selftest` (`gates.yml`) | the fixup derivation accepts a valid body and refuses a byte that is not position-independent |
| `tools/check-task-headers.py` (build) | the C-built header is well-formed (magic, size identity, trailer offsets, fixups in range and increasing, `$FFFF`, `TASK_ABI` at 255, origin aligned) |
| `tools/check-pool-budget.ps1` (build) | the mask from the header plus the task's live lazy libraries fits the pool |
| `tests/py65/c_task_load.py` | `hello` runs relocated at pages `$60` and `$70` with the same output, `argc`/`argv`, a 2-page `malloc`/`free`; `ctsk` runs the `.tsk` path; `cgets` drives `_read` with echo, DEL and an empty line; `cstring`'s `puts` reaches `_write`; the deepest `printf` SP is recorded |
| `tests/py65/c_charset.py` | the table matches the keyboard and the seed script, the substitute for `~`/backtick/DEL, round trips, and the keyboard tables |
| `tests/py65/c_libmask.py` | every C demo's derived `libMask` is its expected set, and every library has a demo |
| `tests/py65/c_fp.py` | `cfp` runs against the real `fp.lib` and prints the signed arithmetic and decimal values from `gos_fp_to_str` |
| `tests/py65/gfx_string.py` | `kGfxString` leaves `dataPtr` unchanged, so the task's instance-buffer record keeps its base |
| `tools/measure-cycles.py --max tools/cycle-ceilings.json` | the 64-byte and 196-byte zero-page window switch costs are within their ceilings |

`tools/py65c.py` is the harness the tests share: it loads a C task binary at a chosen pool
page, applies the fixup table, serves the kernel jump table from Python (screen, syscalls,
string calls, `kMalloc`, screen allocation), and reports the deepest SP reached.

## Limits and non-goals

- **No `float`/`double`.** cc65 has none. `fp.lib` is the system's float engine and is
  reachable from C as `gos_float` (a five-byte struct) through `gos_fp_from_int`, `gos_fp_add`,
  `gos_fp_sub`, `gos_fp_mul`, `gos_fp_div`, `gos_fp_cmp`, `gos_fp_to_int` and the rest of the
  `FP_*` wrappers; a task that uses them carries the `LIB_FP` bit (and the 8 eager pages).
  `gos_fp_to_int` returns a signed 16-bit `int` truncated toward zero (it takes `FP_ABS`
  first because `FP_F2FX` rounds negative values down); `gos_fp_int` is the library's
  `FP_INT`, which floors like BASIC `INT()`. `gos_fp_to_str` formats a `gos_float` into a
  decimal buffer with the requested number of fractional digits (truncated).
- **The hardware stack is 247 bytes** from SP = `$F7`; the kernel's IRQ and syscall frames share
  it. No deep recursion.
- **A C task is single-instance.** Its globals and statics live in the image, so pool eviction
  restores it cold (the documented eviction behaviour).
- **`printf` widths and precisions are 8-bit** and saturate at 255. `sprintf`/`vsnprintf` are
  cc65's own implementations.
- **A `.c` file stays on the host.** There is no C font and no source editing on the C64.
- **`kMalloc` may evict another task** when the pool is full; a C task inherits exactly that
  kernel behaviour.

The retired plan's reference figures live in `Documents/GordonOSPlans/c-compiler.md`.
