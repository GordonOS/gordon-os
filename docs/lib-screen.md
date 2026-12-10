# `screen.lib` — surface sharing and the screen calls

Five screen calls that nothing resident needs, out of the kernel. It is lib id 11,
**lazy**, one pool page, calls 44-48.

| | |
|---|---|
| Library | `screen.lib` — lib id 11 (`LIB_SCREEN`), `libMask` bit 11 (`$0800`), lazy |
| Source | `src/libs/screen.asm` |
| Size | 247 bytes of code — 1 pool page |
| Entries | `kShareScreen` (44), `kTakeScreenOwnership` (45), `kViewScreen` (46), `kGetScrollRegion` (47), `kSetCursorColor` (48) |
| Consumers | every command that shares the shell's screen (`dir`, `ps`, `copy`, `del`, `type`, `time`, `kill`, ...), `clock`, `edit` |

The calls keep their jump-table addresses and their contracts — see
[kernel.md](kernel.md) for each: `kShareScreen` (`$E05A`), `kTakeScreenOwnership`
(`$E05D`), `kViewScreen` (`$E057`), `kGetScrollRegion` (`$E0EA`), `kSetCursorColor`
(`$E066`). The first call loads the library; later calls are a patched `jmp`.

## What a task must do

**Declare `LIB_SCREEN`** in `libMask` if it calls any of the five. Above all: a command's
usual prologue — `gettid` → `taskParent` → `kShareScreen` — is a `screen.lib` call, so
every command that prints on the shell's screen declares it:

```asm
    .word (1 << LIB_SCREEN)      // +10: libMask -- kShareScreen is a screen.lib call
```

A command loads the library when it starts and frees it when it exits (one page while it
runs, one REU load per run). `basic` and `musedit` call none of the five.

## Why these five

A survey of every resident jump-table call found that almost everything else is either
called by the kernel itself or by `basic`/`musedit`, whose pool budgets (1 and 6 spare
pages) cannot take a new library. These five are neither: `kShareScreen` is called only by
commands at start-up, and the other four by no task in the tree. Moving them returned
**342 B** of kernel space (net of the library's 11-byte name).

The routines work on the kernel's per-task surface tables (`screenAlloc`, `screenOwner`,
`taskGfx*`, `taskScroll*`, the colour tables) and call `surfFreeSlot` and `doGfxSwitch`;
`src/tasks/kernel-data.inc` publishes those addresses for the library and `main.asm`
asserts each one, so a kernel change that moves one fails the build.

## Testing

- **py65** (a harness over the built library, kernel tables in memory,
  `surfFreeSlot`/`doGfxSwitch` as recording stubs): share (fields copied, owner set,
  shadow cleared, cursor seeded only when the target is displayed, an owned surface freed
  first, no-surface refused), take (fields moved, source cleared, a live or sharing source
  refused), view (`doGfxSwitch` with the focus as the from-task), the scroll region and
  the cursor colour.
- **VICE:** `ver`, `ps`, `time`, `ws`, `speed`, `prio`, `type`, `dir` all run and print on
  the shell's screen; `screen.lib` is loaded (1 page, ref 1) while `clock` runs and freed
  after each command.

## Related

- [`dynamic-libraries.md`](dynamic-libraries.md) — how libraries are loaded and held
- [`kernel.md`](kernel.md) — the five calls' contracts
- [`tutorial.md`](tutorial.md) — the command prologue
