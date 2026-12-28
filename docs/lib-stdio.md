# `stdio.lib` — the shared C runtime

The C runtime's output, charset and legacy page-heap entries as a **lazy shared library**. It is
lib id 14 (`LIB_STDIO`, `libMask` bit 14 `$4000`) with <!-- BEGIN GENERATED:stdio.entries_word -->eight<!-- END GENERATED:stdio.entries_word --> C-ABI entries, reached
through `jsr libLazy` stubs in the free tail of `init`: `kCrtPrintf` at `$0A76` (call
index 56), `kCrtPuts` at `$0A79` (57), `kCrtMalloc` at `$0A7C` (58), `kCrtFree` at
`$0A7F` (59), `kCrtToScreen` at `$0A8C` (60), `kCrtToAscii` at `$0A8F` (61), `kCrtSys`
at `$0A92` (62) and `kCrtScrCommon` at `$0A95` (63). Their C names (`printf`, `puts`,
`gos_to_screen`, `gos_to_ascii`, `gos_sys` and the internal `_gos_scr_common`) bind to
these entries through the generated `libc.s` absolute aliases; the task's header
`libMask` takes `LIB_STDIO` from the linker map's imports. `kCrtMalloc`/`kCrtFree` are
not C-bound: C `malloc`/`free` use the task-local slab suballocator in `src/clib/heap.s`.

| | |
|---|---|
| Library | `stdio.lib` — lib id 14 (`LIB_STDIO`), `libMask` bit 14 (`$4000`), lazy |
| Source | `src/clib/printf.s`, `src/clib/puts.s`, `src/clib/stdio_heap.s`, `src/clib/charset.s`, `src/clib/gossys.s` and `src/clib/conv_common.s` |
| Size | <!-- BEGIN GENERATED:stdio.size_line -->1,530 bytes of code — 6 pool pages, 118 fixups<!-- END GENERATED:stdio.size_line --> |
| Entries | `kCrtPrintf` `$0A76`, `kCrtPuts` `$0A79`, `kCrtMalloc` `$0A7C`, `kCrtFree` `$0A7F`, `kCrtToScreen` `$0A8C`, `kCrtToAscii` `$0A8F`, `kCrtSys` `$0A92`, `kCrtScrCommon` `$0A95` |
| State | the fixed `CRT_ZP` block (`zeropage.s` and `fmtvars.s`), shared at fixed addresses with the calling task's own zero page |

`tools/cc-build.py` builds the library as `stdio.bin` (lib 14, `stdio.lib`) together
with the other binaries from the manifest's `kind: "lib"`, `lang: "c"` entry. Its code
makes no library-to-library calls: `printf` and `puts` call the resident `kPrintChar`
and `kNewline`; `kCrtMalloc` and `kCrtFree` are page-granular wrappers over the resident
`kMalloc` and `kFree` (retained shared entries, not the C `malloc`/`free` binding); and
the charset converters are part of the library itself.

## `kCrtPrintf` — `$0A76`

The C runtime's variadic formatter. A C task reaches it through its normal `printf`
symbol, which binds to `kCrtPrintf`. It uses the task's `CRT_ZP` formatter state: the
kernel saves and restores each task's declared zero-page window on a task switch, so
the library's formatter reads and writes the running task's private copy of that block
even though the library code itself is shared by every C task.

## `kCrtPuts` — `$0A79`

The `puts` entry: print a NUL-terminated ASCII string and a trailing newline through
`kPrintChar` and `kNewline`, converting each character with the library's own
`charset.s` converter. Returns the number of characters written.

## `kCrtMalloc` — `$0A7C`

Legacy page-granular shared entry: round the requested size up to whole pool pages,
refuse zero or more than 64 pages, allocate with the resident `kMalloc` and return the
block or `NULL`. C tasks' `malloc` uses the task-local slab suballocator in `heap.s`
instead.

## `kCrtFree` — `$0A7F`

Legacy page-granular shared entry: ignore `NULL`, otherwise release the pointer through
the resident `kFree`. C tasks' `free` returns slab blocks to the task free list in
`heap.s` and calls `kFree` only for page-granular allocations.

## `kCrtToScreen` — `$0A8C`

The `gos_to_screen` entry: convert an ASCII byte in `A` to its C64 screen code and
return it in `A`, preserving `Y`. Characters outside printable ASCII map to `?` (`$3F`).
The task and shim code reach it through the generated `_gos_to_screen` alias.

## `kCrtToAscii` — `$0A8F`

The `gos_to_ascii` entry: convert a screen code in `A` to ASCII and return it in `A`
(`0` when the code has no ASCII equivalent), preserving `Y`. The task and shim code
reach it through the generated `_gos_to_ascii` alias.

## `kCrtSys` — `$0A92`

The `gos_sys` entry: call the resident kernel syscall dispatcher with the syscall number
in `A`, returning its result in `A` with `X` cleared. The C runtime and task code reach it
through the generated `_gos_sys` alias.

## `kCrtScrCommon` — `$0A95`

The shared screen-code name converter behind the task-local `_gos_scr1`/`_gos_scr2`
buffers: `ptr1` points at the ASCII string, `ptr2` at the 16-byte screen-code buffer, and
the routine returns the buffer in `A/X`. Both pointers and `gos_to_screen` live in the
task's fixed `CRT_ZP` block, so the shared code stays reentrant.

A C task using any of these entries declares `LIB_STDIO` through its header's `libMask`;
the first call loads the library lazily, and the shared copy stays resident for every
declaring task. The library has no writable data or BSS of its own, so it is reentrant
across tasks; a thread child shares its parent's zero-page window, the same as any other
C runtime state, and the converters use the same fixed `CRT_ZP` scratch as the task.

See [c.md](c.md) and [c-reference.md](c-reference.md) for the C `printf` format contract,
and [dynamic-libraries.md](dynamic-libraries.md) for the library loader.
