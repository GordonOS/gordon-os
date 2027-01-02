# Dynamic Kernel Libraries

> How GordonOS moves cold kernel code out of resident RAM and loads it on
> demand as shared, refcounted `.lib` binaries in the task pool.
> Dispatch is through self-patching jump entries: `libLoad` rewrites the entry in
> place, so a warm call is a 3-cycle `jmp` with no `libVec`/`libFlag` table in
> between.

---

## 1. What they are

A **dynamic kernel library** is a relocatable binary stored on the REU
filesystem (name `<name>.lib`), loaded into the task pool at runtime, and
**shared + reference-counted** across all the tasks that need it. It has no
scheduler slot and no screen — only a pool footprint and a set of public
entry points.

Libraries let the kernel keep only a small **resident core** (scheduler, IRQ,
text output, the loader itself) while cold subsystems move out to the pool:

| Lib | ID | Entries | Load policy | Holds | Consumers |
|---|---|---|---|---|---|
| `time.lib` | 0 | 3 | lazy | `kGetTime` / `kSetTime` / `kPrintTime` | `clock`, `time` |
| `fswrite.lib` | 1 | 6 | lazy | `kReuFormat` / `kReuSave` / `kReuDelete` / `kReuRename` / `kReuCreate` / `kReuWriteAt` | `basic`, `copy`, `del`, `edit`, `format`, `fstest`, `gortris`, `grknoid`, `grpaint`, `musedit`, `rename` |
| `fsread.lib` | 9 | 3 | lazy | `kReuOpen` / `kReuReadAt` / `kReuDirEntry` | shell, `basic`, `banner`, `copy`, `del`, `dir`, `edit`, `fstest`, `granim`, `grpaint`, `grview`, `musedit`, `pan`, `ticker`, `type` |
| `gfx.lib` | 2 | 13 | eager | `kPlot` / `kLine` / `kBox` / `kFillBox` / `kCircle` / `kEllipse` / `kFloodFill` / `kGetPixel` / `kClearBitmap` / `kSetGfxColor` / `kGfxChar` / `kGfxString` / `kFillMatrix` | `basic`, `fpdemo`, `gfxdemo`, `grpaint`, `hnydemo`, `bchdemo`, `spirog` |
| `fp.lib` | 3 | 1 | eager | `fpExec` (FADD / FSUB / FMUL / FDIV / FPOW / FNEG / FABS / FINT / FSGN / FSQR / FEXP / FLOG / FSIN / FCOS / FTAN / FATN / FRND / FCMP / F2FX / AYFC / FMUL10 / FDIV10 / FLOAD / FSTORE / FPI / BYTEF) | `basic`, `fpdemo` |
| `string.lib` | 4 | 8 | lazy | `kStrlen` / `kStrcpy` / `kStrcmp` / `kSkipSpaces` / `kByteToHex` / `kHexDigit` / `kNibbleToHex` / `kReadString` (the line editor) | shell, `dir`, `ps`, `del`, `edit`, `format`, `ws` |
| `sid.lib` | 5 | 2 | lazy | `kSidPlay` (play a tune, blocking — `A` = `0` from RAM, `1` paged from the REU filesystem, `2` a `.mus` + `.str` pair on two SID chips, `3` mirror: one tune written to both chips, `4` one tune on the second chip alone) / `kSidHush` (silence the chips, and stop a running player) | `sidplay.tsk`, plus `gortris`, `godzi`, `grknoid`, `hnydemo`, `bchdemo` and `musedit` — the *direct* callers, each from a thread child that declares ZP `$02-$0A` — and any task that declares that window and owns its own tune or windows |
| `ipc.lib` | 6 | 2 | lazy | `kIpcPost`/`kIpcPick` (byte channels, X = 0-3; block frames, X = $80-$83; cooperative ownership control, X = $E0-$F7) | any task pair that declares `libMask` bit 6 — no caller ZP, no filesys needed |
| `sprite.lib` | 7 | 4 | eager | `kSpriteSheet` (bind an FS file as a sprite's sheet) / `kSpriteFrame` (load one 64-byte frame) / `kSpritePos` (place it) / `kSpriteReg` (any shadow field) — plus the resident `kSpriteCollide` | `godzi`, `grknoid`, `grpaint`, `musedit`, `sprdemo` — the display owner's calls; the per-task state is handed over with the display, so two sprite tasks coexist |
| `mouse.lib` | 8 | 1 | eager | `kMouseCall` (`MOUSE_READ` / `MOUSE_ENABLE` / `MOUSE_DISABLE`) — the Commodore **1351** on control port 2, publishing signed deltas against the position it remembers | `grpaint` and `musedit` (their pointer) and `mtest` (the readout). Which pointer this machine has is the kernel's `mouseKind` byte, set by `mouse 1351` — and the library never consults it |
| `screen.lib` | 11 | 5 | lazy | `kShareScreen` / `kTakeScreenOwnership` / `kViewScreen` / `kGetScrollRegion` / `kSetCursorColor` -- surface sharing and the screen calls nothing resident needs | every command that shares the shell's screen (`dir`, `ps`, `copy`, `del`, `type`, `time`, ...), `clock`, `edit` |
| `joy.lib` | 10 | 1 | lazy | `kJoyCall` (`JOY_READ`, `X` = port 1 or 2) — the held directions and fire, active-high, and 0 for a task that does not own the display | `gortris`, `grknoid` (port 2) |
| `sprmult.lib` | 12 | 5 | eager | `kSpriteVPos` / `kSpriteVLook` / `kSpriteVHide` / `kSpriteVUpdate` / `kSpriteVOff` — more virtual sprites than the VIC's eight slots, drawn by moving the slots down the screen at raster splits | `sprmult` (the 16-ball demo). **Eager on purpose**: its own hook routine is an address the task registers, and a lazy library can be reloaded at a different address |
| `overlay.lib` | 13 | 2 | lazy | `kOvInit` / `kOvChange` — a task's overlays: code it keeps in its overlay files and brings into a window in its image ([lib-overlay.md](lib-overlay.md)) | `ovltest` (the self-test), `prolog` (ten pieces in `prolog.ovl`), `musedit` (five pieces in `musedit.ovl`). Shared and reentrant: what a change carries lives in the task |
| `dir.lib` | 15 | 9 | lazy | `kDirResolve` / `kDirMkdir` / `kDirRmdir` / `kDirGetCwd` / `kDirSetCwd` / `kDirSplit` / `kDirOpenPath` / `kDirCreatePath` / `kDirRenamePath` — directory/path helpers and the per-task cwd slot ([lib-dir.md](lib-dir.md)) | directory-aware commands |
| `stdio.lib` | <!-- BEGIN GENERATED:stdio.lib_id -->14<!-- END GENERATED:stdio.lib_id --> | <!-- BEGIN GENERATED:stdio.entries -->8<!-- END GENERATED:stdio.entries --> | lazy | `kCrtPrintf` / `kCrtPuts` / `kCrtMalloc` / `kCrtFree` / `kCrtToScreen` / `kCrtToAscii` / `kCrtSys` / `kCrtScrCommon` — the shared C runtime's output, legacy page-heap, charset and helper entries, over the resident kernel calls with the fixed `CRT_ZP` state ([lib-stdio.md](lib-stdio.md)) | C tasks using `printf`, `puts`, `gos_to_screen`, `gos_to_ascii`, `gos_sys` or the screen-name helpers; lazy, with the output state in each task's own `CRT_ZP` window. C `malloc`/`free` are task-local (`heap.s`), not stdio calls |

> **Ids 16-23 are reserved descriptor slots (ABI v10).** The library id space is
> 24 wide (`MAX_LIBS = 24`); the 16 shipped libraries occupy ids 0-15 and the
> remaining eight descriptors have zero entries, are lazy, and share the
> `"r.lib"` placeholder name. A future new library takes one of those ids; the
> call-index limit below is what constrains adding public calls.

> **`ipc.lib` is the first library that is mostly *state* rather than code.**
> Its four channel rings live in the library's own data, and a library's data is
> **one copy shared by every task that declares the lib** — the same property
> that makes `sidOwner` in `sid.lib` work — so the library is a mailbox between
> task pairs rather than a code-sharing device. It is also the clearest example
> of what that costs: **1,433 bytes of code and 58 fixups across 6 pool pages**,
> of which 512 are the byte rings and 16 the ownership tables. Full reference:
> [`lib-ipc.md`](lib-ipc.md).

### Giving a library back early — `kLibHold`

A `libMask` is a **lifetime** declaration: a library a task declares stays
resident until that task *exits*, even if the task stopped using it after the
first few instructions. `kLibHold` lets a task say "I am done with everything I
declared except these", so the pages go back at once instead of at exit:

```asm
    lda #(1 << 5)           ; keep sid.lib (id 5) -- (1<<5)|(1<<7) keeps two
    jsr kLibHold            ; and release everything else I declared
```

It **clears the kept bits in the task's stored 24-bit declaration mask**
(`dynTaskLibMaskLo/Hi/Top`), runs the loader's own release path (`dlLibRelease`) — which
walks the mask *stored in the dyn slot*, decrements each library's refcount and frees
the pool pages of any that reaches zero — and then stores the kept bit alone as the
mask ("I hold only these now"). The keep mask in A is still 8 bits: bit n keeps
library n for ids 0-7, and ids 8-23 are always released (their stored mask bytes are
cleared too). A library another task also declares is safe: the refcount simply does
not reach zero, so its code and pages stay. There is no failure return and no bad
value: A is a mask, so every 8-bit value names a set of libraries to keep -- bit n
is library n, and 0 hands back everything the task declared.

⚠️ **A released library stops serving the task.** Keep every library the task
still calls in the mask -- a task that drives sprites every frame has to keep the
sprite library, or its per-frame calls do nothing and the sprites freeze on the
last state that was published.

> ✅ **The order of those three steps is the whole routine.** Store the kept bit
> **after** the release walk, never before: `dlLibRelease` walks the mask stored in
> the dyn slot, so a mask already narrowed to "keep sid" makes it release **sid**
> and leave filesys held — and a library reloaded at refcount 0 can never be freed
> again.

> ⚠️ **One-way: do not use a library you have released.** The *code* still works
> — `libFree` puts the entry back to `jsr libLazy`, so the next call reloads the
> library — but refcounts are taken **once, at spawn, from the binary's
> `libMask`**, so a reload after a release leaves the library **owned by nobody**
> (`libRefCount == 0`). A refcount-0 library is *immortal*: the release path
> refuses to decrement below zero (the underflow guard), so nothing can ever
> free it again and its pages are stranded — until a reboot, and a **warm** one
> reclaims them: `warmBootReset` calls the loader's own `libFree` for every id
> before `jmp start` (`docs/kernel.md`). ≈ 10 pages for the two filesystem
> halves (`fsread.lib` 2 + `fswrite.lib` 8), 17 for `sid.lib` — which carries the
> Sidplayer body, the PAL/NTSC note tables and both streams' worth of player state).
>
> This is not new with `kLibHold` — it is what already happened if a task called
> a lazy library's entry **without declaring it**. The system's invariant is
> **"the declaration is the ownership"**. The upside of the same rule is that an
> ownerless library can never be freed *under* a task that is using it.

**The reference consumer is `sidplay.tsk`:** it declares only `sid.lib` — it finds
and pages its tune with the **kernel** entries (`kReuFindFile`, `kReuLoad`, both
resident), so it never held a filesystem page at all. **`gortris` and `grknoid`
are the other side of that trade**: both declare `fswrite.lib` and keep it, because
both have to *write* to the REU filesystem later in the session and `kLibHold` is
one-way (see the `HI SCORES` note in `src/tasks/dynamic/gortris.inc`) — `gortris`
writes `gortris.hi` at game over, and `grknoid` writes `grknoid.hi` while its music
child reads a tune file on every mode switch. On a loaded system those resident
pages are what the loader evicts and restores other tasks around: audible gaps in
the music.

See also: [`kLibHold` in `kernel-fragmentation.md`](kernel-fragmentation.md)
(where its 38 bytes live) and [`lib-sid.md`](lib-sid.md).

The gfx **LUTs**, `kAllocBitmap`/`kFreeBitmap`, and the text blitter stay
resident — they are shared by resident code or are syscall wrappers.

**Per-library call references** (inputs, outputs, clobbers, error codes —
for programmers writing tasks):

- [`lib-time.md`](lib-time.md) — `kGetTime` / `kSetTime` / `kPrintTime`
- [`lib-filesys.md`](lib-filesys.md) — `kReuFormat` / `kReuSave` /
  `kReuDelete` / `kReuRename` / `kReuDirEntry`
- [`lib-gfx.md`](lib-gfx.md) — `kPlot` / `kLine` / `kBox` / `kFillBox` /
  `kClearBitmap` + stubs
- [`lib-fp.md`](lib-fp.md) — `fpExec` and its 26 opcodes
- [`lib-string.md`](lib-string.md) — `kStrlen` / `kStrcpy` / `kStrcmp` /
  `kSkipSpaces` / `kByteToHex` / `kHexDigit` / `kNibbleToHex`
- [`lib-sid.md`](lib-sid.md) — `kSidPlay` / `kSidHush` (the COMPUTE!'s
  Enhanced Sidplayer; **the caller owns the tune buffer and must declare ZP
  `$02-$0A`**, because a library can declare neither ZP nor a filesys reference)
- [`lib-ipc.md`](lib-ipc.md) — `kIpcPost` / `kIpcPick` (byte channels and REU
  block frames plus cooperative ownership sub-ops; the rings and ownership tables
  live in the library's shared data, so the kernel needs no syscall, no buffer and
  no new resident code)
- [`lib-sprite.md`](lib-sprite.md) — `kSpriteSheet` / `kSpriteFrame` /
  `kSpritePos` / `kSpriteReg` (all eight VIC sprites, driven by whichever task
  owns the display; the kernel keeps one task's sprite state live and hands it
  over when the display changes hands, so two sprite tasks coexist)
- [`lib-mouse.md`](lib-mouse.md) — the Commodore **1351** (lib 8, call index 39
  `kMouseCall`): the device on control port 2 — the POT registers, the `$DC00`
  multiplexer select, the hold sequence — the `mtest` readout that settles it,
  and the `mouseKind` byte that says whether this machine has one
- [`lib-screen.md`](lib-screen.md) — `kShareScreen` and the other surface calls (lib 11,
  calls 44-48): what moved out of the kernel and what a command must declare
- [`lib-joy.md`](lib-joy.md) — the joystick in either control port (lib 10,
  call index 43 `kJoyCall`): why each port needs its own read around the
  keyboard scan, and the focus gate
- [`lib-sprmult.md`](lib-sprmult.md) — sprite multiplexing (lib 12, calls 49-53):
  the sort-and-publish schedule, the frame hook that serves it, the eager load
  requirement, and what the eight hardware slots can and cannot show

---

## 2. Task ABI is unchanged — self-patching jump entries

Tasks keep calling the **same fixed jump-table addresses** they always have.
A library call's jump-table entry is a 3-byte `jmp`/`jsr` that `libLoad` patches
**in place** to the lib routine's real address (and `libFree` restores):

- **Eager** (`jmp libTrap` → patched to `jmp gxPlot`) — patched at spawn;
  the initial `libTrap` (`sec; rts`) is a fail-safe if called unpatched.
- **Lazy** (`jsr libLazy` → patched to `jmp getTime`) — the first
  call cold-loads the lib, then re-enters through the now-patched entry.

```
; eager (gfx):                          ; lazy (time):
kPlot:  jmp libTrap                     kGetTime: jsr libLazy
```

Warm dispatch is **one direct 3-cycle `jmp`** for every lib call — no
`jmp (abs)` indirection, no `bit`/`bmi` flag test, no `jmp (abs)` NMOS
page-boundary constraint.

**ONE cold stub serves every lazy call** (`libLazy`, `src/kernel/libstubs.inc`).
It is entered by the entry's own `jsr`, so the call's entry address is on the
stack: it finds that address in `libJumpLo/Hi`, walks `libEntryCount` to turn
the call index into a **library id**, and calls `libLoad`. It saves `A/X/Y`,
`kArg[0..7]`, `kPtr`, `dataPtr` and `srcPtr` into `libSaveBuf` (via the shared
`libColdSave`/`libColdRestore` helpers), puts the caller's flags back exactly,
and returns to the entry — which `libLoad` has just made `jmp <routine>`.
A load that **fails** never returns into the command -- see *What happens when a
lazy load fails* in section 5.

`libLoad`/`libFree` locate each call's jump entry through the **read-only**
`libJumpLo/Hi` tables (immutable constants, like `libNameLo/Hi`) and write
the `jmp` opcode + target directly into the entry — no writable vector table.

---

## 3. Binary format

A `.lib` is the same paged binary as a `.tsk` — a 256-byte header then the
code. Field +10..+12 (`HDR_LIBMASK`) is a **24-bit little-endian `libMask`**
(bit N = library N — the `LIB_*` ids), and a library's own is structurally 0.

```
+0/+1   magic              .word HDR_MAGIC               (bytes $47 'G' $4F 'O')
+2      flags              .byte KF_RELOCATABLE          ($01)
+3/+4   origin lo/hi       .word $5000
+5/+6   code size          .word gfxEnd - gfxCode
+7      data size          .byte 0                       (libs use none)
+8      zp base            .byte 0
+9      zp len             .byte 0
+10..+12 libMask           .word 0, .byte 0              (libs declare none)
+13     name len           .byte <len>
+14..   name               .text "gfx"
        fixup count+offset .word 0, .word 0              (written by the build)
        pad + version      HeaderTail(<binStart>)        (zeroes, then TASK_ABI in byte 255)
```

The library body starts with an **entry table** — `.word` pointers to each
public routine in call-index order. `libLoad` turns those nominal addresses
into live addresses using the same `dlDelta` the fixup engine applies.

Libraries are built by the exact same three-pass assemble → shift → check →
fixup pipeline as tasks (`tools/assemble-tasks.asm`, `tools/gen-fixups.asm`)
and seeded into the REU FS by `tools/build-reu.ps1` (entries named `*.lib`).

---

## 4. Runtime state

Three families of arrays (all in `main.asm`, pinned by `.assert`s):

| Array | Size | Index | Meaning |
|---|---|---|---|
| `libNameLo/Hi` | 24 | lib id | pointer to the `"<name>.lib\0"` kernel string (shipped names; ids 16-23 share `libNameReserved`) |
| `libEntryCount` | 24 | lib id | number of exposed calls (call-index base) |
| `libEager` | 24 | lib id | non-zero → load at spawn; zero → lazy |
| `libStartPage` | 24 | lib id | `$FF` = not loaded, else first pool page |
| `libPages` | 24 | lib id | pool pages held |
| `libRefCount` | 24 | lib id | resident tasks depending on it |
| `libJumpLo/Hi` | `LIB_CALLS` = <!-- BEGIN GENERATED:lib.calls_capacity -->84<!-- END GENERATED:lib.calls_capacity --> (×2 arrays = 168 B) | call index | address of the call's jump entry (read-only) |
| `libColdOp/Lo/Hi` | 3 B | — | what `libFree` writes into a freed entry, chosen by `libPickCold`: `jsr libLazy` (lazy) or `jmp libTrap` (eager) |
| free call indices | <!-- BEGIN GENERATED:lib.calls_free -->11<!-- END GENERATED:lib.calls_free --> (<!-- BEGIN GENERATED:lib.calls_free_range -->73-83<!-- END GENERATED:lib.calls_free_range -->) | — | the `.fill` after each table: one index costs one byte in each table and moves nothing |

**Call-index rule:** a lib's calls start at `sum(libEntryCount[0..id-1])`.
`LIB_CALLS = <!-- BEGIN GENERATED:lib.calls_capacity -->84<!-- END GENERATED:lib.calls_capacity -->` (`main.asm`), with <!-- BEGIN GENERATED:lib.calls_used -->73<!-- END GENERATED:lib.calls_used --> in use, and the indices are allocated
`time`=0–2, `fswrite`=3–8, `gfx`=9–21, `fp`=22 (one entry, reached at the
fixed `kFpCall` jump entry `$E113`), `string`=23–30 (`kReadString` is 30), `sid`=31–32
(`kSidPlay`/`kSidHush`), `ipc`=33–34 (`kIpcPost`/`kIpcPick`),
`sprite`=35–38 (`kSpriteSheet`/`kSpriteFrame`/`kSpritePos`/`kSpriteReg`),
`mouse`=39 (`kMouseCall`), `fsread`=40–42 (`kReuOpen`/`kReuReadAt`/`kReuDirEntry`),
`joy`=43 (`kJoyCall`), `screen`=44–48 (`kShareScreen`/`kTakeScreenOwnership`/`kViewScreen`/`kGetScrollRegion`/`kSetCursorColor`),
`sprmult`=49–53, `overlay`=54–55 (`kOvInit`/`kOvChange`), `stdio`=56–63 (`kCrtPrintf`/`kCrtPuts`/`kCrtMalloc`/`kCrtFree`/`kCrtToScreen`/`kCrtToAscii`/`kCrtSys`/`kCrtScrCommon`) —
**indices <!-- BEGIN GENERATED:lib.calls_free_range -->73-83<!-- END GENERATED:lib.calls_free_range --> are free, and a further call costs one byte in each table and
nothing else** — `LIB_CALLS` = <!-- BEGIN GENERATED:lib.calls_capacity -->84<!-- END GENERATED:lib.calls_capacity --> is the width that keeps `gfxRowLutLo`
and every pinned address behind it from moving. `libJumpLo/Hi` hold the
jump-entry address for each call index, so the jump entries stay **scattered**
(`kStrcmp` at `$E107`, `kFillMatrix` at
`$E10A`, `kFpCall` at `$E113`) — and a new call's entry does not have to sit in
the `$E000` table at all: that table is full (its only free byte is `$E119`),
which is why the five `kSprite*` stubs live in the `$CDDE` pocket instead and
the `sid.lib` and `ipc.lib` entries went to the free block at `$FF7E`.

> ⚠️ **The call-index space is the ceiling here.** The two scan tables are
> `LIB_CALLS` wide and carry one index per library **call**, so the cap counts
> calls, not libraries. **The load policy is irrelevant to it:**
> `libEager` only decides whether a library loads at spawn or on its first call,
> while an index is consumed per **call**, so an eager and a lazy library need one
> just the same. The library **IDs** are *not* the constraint — `MAX_LIBS = 24`
> with ids 0-15 shipped leaves ids 16-23 reserved and free for new libraries, so
> a library can be declared long before its calls fit.
>
> #### A lazy call needs an entry and a table row, nothing else
>
> One cold stub serves them all, so a lazy library needs **no code** beyond its
> call entries: each entry is a 3-byte `jsr libLazy`, and `libLazy` derives the
> library id from the entry it was called through (its index in `libJumpLo/Hi`,
> walked against `libEntryCount`). A new lazy call is therefore one entry plus a
> byte in each table — and `tools/check-lib-ids.ps1` fails the build if the
> `libEntryCount` sum and `LIB_CALLS_USED` disagree, because that walk would then
> land on the wrong library.
>
> The entries live wherever there is room: the `$E000` table is full (its only
> free byte is `$E119`), which is why the five `kSprite*` entries sit in the
> `$CDDE` pocket and the four `sid.lib`/`ipc.lib` entries went to `$FF7E`. That
> block runs **`$FF7E-$FFA4` (39 B)**: four 3-byte entries and three name
> strings (`sid.lib`, `ipc.lib`, `fsread.lib`).
>
> ⚠️ That block sits at the very top of addressable RAM and is opened with
> `.pc = $FF7E`, so it **must stay the last thing assembled** — a `.pc` moves the
> location counter, and anything emitted after it silently walks off the end of
> memory (that is exactly how the first attempt broke six `gfx.asm` aliases).
>
> **Each index costs 2 bytes** (one in each table) and they come out of the
> **growth reservoir** — the `.fill` directly after the tables in `main.asm`,
> which holds <!-- BEGIN GENERATED:lib.calls_free -->11<!-- END GENERATED:lib.calls_free --> free indices. Growing `LIB_CALLS` past <!-- BEGIN GENERATED:lib.calls_capacity -->84<!-- END GENERATED:lib.calls_capacity --> shifts
> `gfxRowLut*` and the whole `FONT_*` block, whose addresses are hard-coded in
> `gfx.asm`, `kernel.inc` **and** `kernel-data.inc` (the task-facing copy is not
> covered by any assert — only the kernel build checks it), so a missed copy is
> silent.
> The alternative to spending reservoir bytes is **freeing** indices: collapse a
> multi-index library into a single dispatcher entry the way `fp.lib` does
> (opcode in `A` — which `gfx`/`string` need for their inputs, so a dispatcher
> cannot serve them, but viable for `filesys`'s in-place I/O group, which takes
> everything in `kArg`/`kPtr`).

The library table is **separate** from the dynamic task table and the
residency records. Pool eviction scans task slots only — it structurally
cannot evict a library. A library leaves the pool **only** when its refcount
reaches 0 — or when the OS warm-reboots: the "no alive tasks" path goes through
`warmBootReset`, which releases every library before re-running `start:`.
A warm reboot must not leave one behind: its patched call entries point into pool
pages the reboot's fresh bitmap calls free.

---

## 5. Load / free / refcount

### `libLoad(A = lib id)` — `src/kernel/lib.inc` (`$FE66`)

`php`/`sei` at entry, `plp` before **every** `rts` (preserves the caller's I
flag), and `cli` on all error paths:

1. `libStartPage[id] != $FF` → already loaded, return `C=0`.
2. Locate `"<name>.lib"` via `reuFindFile`.
3. DMA the 256-byte header into `scratchBuf` (`$C600`), parse with
   `dynParseHeader` (**`dataPtr` must point at a valid buffer — it writes the
   name**).
4. Relocate + copy the code into the pool with the **shared** `dlLoadCore`
   (records `dlStartPage`/`dlPages`).
5. For each exposed call: patch the jump entry at `libJumpLo/Hi[call]`
   to `jmp <entry>` (the entry addresses are already relocated by
   `dlLoadCore`'s fixup pass).

`libLoad` re-asserts `sei` after `reuFindFile`/`reuDmaRange` (both return
CLI'd) and must **never** use `kArg+8`+ (it aliases `savedSP`).

### `libFree(X = lib id)` — `src/kernel/lib.inc`

`freeFromPool` the pages, clear `libStartPage = $FF`/`libPages = 0`, restore
every jump entry to what `libPickCold` picks from `libEager` (`jsr libLazy`
for a lazy call, `jmp libTrap` for an eager one).

### What happens when a lazy load fails

`libLazy` reports it (`? could not load <name>.lib`) and then leaves through
`libFailExit` (`src/kernel/libstubs.inc`, at the end of the stub block),
because **C cannot carry the news**: a library call's C=1 is also an ordinary
library result (an empty
directory slot, a failed compare, `kReuFormat`'s failure), so a caller reads a
load failure as data and carries on with the library absent -- printing stale
buffer contents, or asking for the library again once per call.

`libFailExit` therefore **ends the calling task**. A command that cannot load its
library cannot do its job, so every caller refuses without testing anything --
rather than each command deciding whether C meant a failed load or data.

The **system shell** is the exception: it has to stay alive, but the *command* it
was running must not. It is **re-entered at its own entry with a fresh stack**
(`taskLo/Hi[curTask]`, SP reset to the cold-start value `$F7`), which is the path
a restored instance already takes -- the entry finds the surface it kept and
lands on the prompt -- so the command is abandoned, the message appears once, and
the prompt returns. Nothing in the shell has to test anything. Its `dataPtr` is
taken from the task's instance-buffer record first, because a failed library load
may have left the live value pointing at the loader's scratch.

The shell is identified by its **parent link** -- `dlRegister`
writes it once from `curTask`, `initTCB_ptr` does not touch it (so it survives
eviction and restore), and `findFreeSlot` starts at slot 1, which makes slot 0
boot-only: a task whose parent is 0 is the boot target, and nothing else can be.
No id is stored, so nothing can go stale.

⚠️ The window is real, and it is the shell's: a task's loaded libraries stay
refcount-pinned by its own `libMask` for as long as it stays resident, and
*eviction* is what releases them -- while the shell is the one long-lived
**evictable** task (`edit` ([edit.md](edit.md)), `godzi`, `gortris` and `grknoid` are pinned). `run basic` hands
the shell's library pages back, and the first `fsinfo`/`run
<name>.bat` after the swap-in reloads them: `libLoad` sets `dlNoSelfEvict`, so the
shell can never be its own victim, and 2 contiguous `fsread.lib` pages can still
fail on a fragmented or starved pool. `pool` is not exposed to this -- `pcPool`
uses no library at all (its columns are decimal, via resident `kByteToDec`).

### Refcount lifecycle

- **Spawn** — the task header's `libMask` (parsed into `dlLibMask`) is walked
  by `dlLibRefcount`: each declared lib's refcount is bumped; if it was 0 and
  the lib is **eager**, `dlLibEagerLoad` loads it now. A failure **unwinds**
  (`dlRegUnwind` frees the task's pages + already-loaded libs and kills the
  slot) — spawn is transactional, no half-loaded leaks.
- **First lazy call** — the stub cold-loads the lib (refcount already bumped
  at spawn).
- **Exit / kill** — `dlLibRelease` walks `dynTaskLibMask`, decrements each
  declared lib; at 0 the lib is freed. `kill` also *reads* that mask (bit 5 =
  `sid.lib`) before killing, to decide whether the victim's SID drone needs
  silencing — see [lib-sid.md](lib-sid.md) § *Cleaning up after a kill*.
- **Eviction** — decrements via `dlLibRelease`; the cold restore re-declares
  (refcount 0→1) and reloads if the lib is gone.

**No lib-to-lib calls.** A `.lib` has no scheduler slot and carries
`libMask = 0`, so it cannot declare a dependency. A call from one library into
another would load the callee through `libLazy` **with no owner** whenever no task
held it, and an ownerless library can never be freed. So no library calls a library
entry: `time.lib` formats its BCD digits itself (`timeLibBcd`) and `fswrite.lib`'s
rename measures names with its own `fsxStrlen`. `tools/check-lib-declares.py`
enforces it. `kByteToDec` stays resident (used by `syscall.inc` for `parent.N`
thread names).

**Sharing is per library.** A loaded library is shared by every task whose
`libMask` names it — `gfx.lib` routinely serves three or four tasks at once. A
library that streams a *device's* state instead is single-use: `sid.lib` holds
one player's working set and one task owns the SID at a time. Its pages are
`$FF` in `libStartPage` until the library is really loaded (a declared lazy lib
has a refcount but no pages), so the shell tests that byte against the target's
`libMask` before loading a task and refuses with `? sid.lib in use` — otherwise
the second player's first `kSidPlay` is refused after it has already taken the
screen.

---

## 6. How a task declares libraries

The header's +10..+12 is the task's **24-bit `libMask`** — bit N = library N.
The bits are named `LIB_*` in `src/kernel/task-header.inc`, and those ids are
the index order of the descriptor tables in `src/main.asm`, so
`tools/check-lib-ids.ps1` fails the build if the two ever disagree. `gfxdemo`
declares gfx:

```asm
.word (1 << LIB_GFX)     // +10: libMask
```

Declaring a `libMask` is a **lifetime** commitment — the library stays in the
pool until the task exits or calls `kLibHold`. Who declares what:

| Library | Bit | Declared by |
|---|---|---|
| `LIB_TIME` | 0 | `clock`, `time` |
| `LIB_FSWRITE` | 1 | `basic`, `copy`, `del`, `edit`, `format`, `fstest`, `gortris`, `grknoid`, `grpaint`, `musedit`, `rename` |
| `LIB_FSREAD` | 9 | the shell, `basic`, `banner`, `copy`, `del`, `dir`, `edit`, `fstest`, `granim`, `grpaint`, `grview`, `musedit`, `type` |
| `LIB_GFX` | 2 | `basic`, `fpdemo`, `gfxdemo`, `grpaint`, `spirog` — **eager**, loaded at spawn |
| `LIB_FP` | 3 | `basic`, `fpdemo` — **eager** |
| `LIB_STRING` | 4 | the shell, `del`, `dir`, `edit`, `format`, `ps` — lazy, loaded on first call |
| `LIB_SID` | 5 | `godzi`, `gortris`, `grknoid`, `sidplay` — lazy |
| `LIB_IPC` | 6 | `ipctest`, `cipc`, and any task pair built on `ipc.lib` — lazy |
| `LIB_SPRITE` | 7 | `godzi`, `grknoid`, `grpaint`, `sprdemo` — **eager** |
| `LIB_MOUSE` | 8 | `grpaint`, `mtest` — **eager** |
| `LIB_JOY` | 10 | `gortris`, `grknoid` — lazy |
| `LIB_SCREEN` | 11 | every command that shares the shell's screen, `clock`, `edit` — lazy |
| `LIB_SPRMULT` | 12 | `sprmult` — **eager**: its own hook routine is an address the task registers, so the library must never be reloaded somewhere else |
| `LIB_OVERLAY` | 13 | `ovltest`, `prolog`, `musedit`, and any task with overlays — lazy (its first `kOvInit` loads it) |
| `LIB_STDIO` | 14 | C tasks using `printf`, `puts`, `gos_to_screen`, `gos_to_ascii`, `gos_sys` or the screen-name helpers — lazy (its first call loads it); `malloc`/`free` are task-local suballocation and do not require `LIB_STDIO` |
| `LIB_DIR` | 15 | directory-aware commands using `kDirResolve`, `kDirMkdir`, `kDirRmdir`, `kDirGetCwd`, `kDirSetCwd`, `kDirSplit`, `kDirOpenPath`, `kDirCreatePath`, `kDirRenamePath` — lazy |

`fpdemo` additionally declares ZP `$02`–`$C5` — its per-task state plus the fp
window (`$90`–`$C5`) — so FP state survives preemption via the scheduler's ZP DMA.

### `fp.lib` API & error contract

`fpExec` (call index 25 → the fixed `kFpCall` jump entry, `$E113`) is a
single-entry dispatcher: `lda #opcode; jmp kFpCall` (still a `jmp`, so
`fpExec`'s tail-call discipline — handlers `rts` straight back to the
task's caller — is unchanged). All operands
live in the shared 40-bit floats `fac1`/`fac2` (EhBASIC addresses
`$AC-$B7`), result in `fac1`. Binary ops follow the EhBASIC evaluator
convention: **`fac2` = LEFT operand, `fac1` = RIGHT operand, result →
`fac1`** (`FSUB` = fac2−fac1, `FDIV` = fac2/fac1, **`FPOW` = fac2^fac1**,
`FCMP` → A=$01 fac1>fac2 / $FF fac1<fac2 / $00 equal). FLOAD reads a
5-byte float at `(kPtr)` into fac2; AYFC takes A=hi/Y=lo; BYTEF takes Y;
FSTORE packs fac1 to `(kPtr)`. Errors return **C=1 + A** = error code:

| A | Meaning | BASIC equivalent |
|---|---|---|
| 0 | divide by zero | `$14` division by zero |
| 1 | overflow | `$0A` overflow |
| 2 | illegal argument (log ≤ 0, sqrt < 0, tan blow-up) | `$08` function call |
| 3 | conversion range (≥ 2^24 for F2FX) | `$08` function call |
| 4 | unimplemented opcode | — |

Success returns C=0. The lib writes only ZP in the window `$90-$C5`
(fac1/fac2 stay at their EhBASIC addresses; scratch remapped into the
window pockets). A consumer must declare a ZP region covering the
window and must not keep its own persistent state inside `$90-$C5`.

---

## 7. Adding a new library

> ⚠️ **Start with §4.** This section is the mechanical recipe. A new library can
> take one of the reserved ids 16-23 (the descriptor slots already exist) and
> needs call rows in the 11 free indices (§4) — or indices freed by collapsing
> an existing library's calls into one dispatcher entry.

1. Create `src/libs/<name>.asm` — wrapper + entry table, `.label <name>End`.
   Prefer unique label prefixes (KickAssembler shares one global namespace
   across all imported task files).
2. Add its segment to `tools/assemble-tasks.asm` and `tools/gen-fixups.asm`,
   and a `@{ name = "<name>.lib"; file = "tasks-out/<name>lib.bin" }` entry
   to `tools/build-reu.ps1`.
3. In `main.asm`: extend `libNameLo/Hi`, `libEntryCount`, `libEager` (mind
   `MAX_LIBS`), and the name strings in `lib.inc`.
4. Turn the relevant `kernel.asm` jump entries into an eager `jmp libTrap`
   or a lazy `jsr libLazy`, and add their `libJumpLo/Hi` rows in `main.asm`
   (call index = `sum(entryCount[0..id-1]) + entry`) plus one to that
   library's `libEntryCount`.
5. Set the declaring tasks' `libMask` bit(s).
6. Rebuild tasks + REU, and update the `.assert` pins.

---

## 8. Related task flags

Libraries are orthogonal to the task-instance flags, but they interact with
the loader's single-instance logic:

| Flag | Value | Meaning |
|---|---|---|
| `KF_RELOCATABLE` | `$01` | code has a fixup table — loads at any free address |
| `KF_REENTRANT` | `$04` | **shared code** — first load copies code into the pool; later `run`s share it and get a fresh per-instance data buffer (`data_size > 0` required). `ps` shows `shared`. |
| `KF_RE_RUNNABLE` | `$20` | **fresh copy per `run`** — like plain relocatable, but a second `run` of the same name is allowed (no `? already running`). For stateless tasks that keep no per-instance data (`gfxdemo`, `maze`, `clock`). |
| `KF_NOT_EVICTABLE` | `$40` | **pinned** — `dlEvict` never swaps this task out. If every resident task is pinned, a pool-full load fails with error 4 (`? no space in pool`). Used by `edit` (unsaved document data), `gortris`, `grknoid` and `godzi` (a cold restart would lose the run). ⚠️ A task that has live **thread** children is in effect unswappable too, without the flag: `dlEvDo` finds a live thread child (a `kDynLoad` child does not count — it has its own pages) and **kills the task and its whole subtree** instead of swapping, because the children run the parent's code pages. See docs/programmers-guide.md → *Pool fragmentation / eviction*. Note: libraries themselves are never eviction victims — they are released by refcount. Their **pool placement** is from the **top** (`dlAllocHi`) while task code/RAM/`kMalloc` grow from the bottom, so a library can never sit between two task blocks and split the free space. |
| (neither `$04` nor `$20`) | — | **single instance** — a second `run` of the same name is refused with error 11 (`basic`, `gortris`, `grknoid`). |

The distinction:

- **Reentrant** = one shared code copy + N private data buffers (lowest RAM
  per extra instance; requires per-instance state).
- **Re-runnable** = N independent code copies, no private data (simplest;
  each instance is a plain relocatable load that happens to be repeatable).
- Both coexist with libraries: a re-runnable task that declares `libMask`
  still bumps the shared lib refcount on each `run`, so `gfx.lib` is loaded
  once and freed only when the last `gfxdemo`/`fpdemo`/`spirog` exits.

---

## 9. What stays resident (never a library)

scheduler / IRQ / syscall dispatcher · `kDynLoad` + `dlLoadCore` /
`allocFromPool` / `freeFromPool` / `dlRestore` · `reuFindFile` /
`reuDmaRange` / `reuCmpName` / `reuDirPageDma` · `kReuLoad` (boot loads the
font) · the whole text-blit path (`kPrintChar`…`kPrintGlyph`) · keyboard /
`kReadString` · `switchView` / `csrBoth` (IRQ F-key switch) · the REU DMA
API (`kReuToC64`/`kReuFromC64`/`kReuFillC64`/`kReuFillReu`) ·
`kAllocScreen`/`kFreeScreen`/`kGetTaskName` · `kMul16`/`kDiv16`/
`kByteToDec`/`reuCmpName` (kernel-internal callers) · the jump table itself.


