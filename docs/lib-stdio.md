# `stdio.lib` — the shared C runtime

The C runtime's output and heap entries as a **lazy shared library**. It is lib id 14
(`LIB_STDIO`, `libMask` bit 14 `$4000`) with four C-ABI entries in the `$0A76-$0A81`
pocket, reached through `jsr libLazy` stubs in the free tail of `init`: `kCrtPrintf`
at `$0A76` (call index 56), `kCrtPuts` at `$0A79` (57), `kCrtMalloc` at `$0A7C` (58)
and `kCrtFree` at `$0A7F` (59). Their C names (`printf`, `puts`, `malloc`, `free`) bind
to these entries through the generated `libc.s` absolute aliases; the task's header
`libMask` takes `LIB_STDIO` from the linker map's imports.

| | |
|---|---|
| Library | `stdio.lib` — lib id 14 (`LIB_STDIO`), `libMask` bit 14 (`$4000`), lazy |
| Source | `src/clib/printf.s`, `src/clib/puts.s`, `src/clib/heap.s` and a private copy of `src/clib/charset.s` (the converters and table) |
| Size | 1,489 bytes of code — 6 pool pages, 113 fixups |
| Entries | `kCrtPrintf` `$0A76`, `kCrtPuts` `$0A79`, `kCrtMalloc` `$0A7C`, `kCrtFree` `$0A7F` |
| State | the fixed `CRT_ZP` block (`zeropage.s` and `fmtvars.s`), shared at fixed addresses with the calling task's own zero page |

`tools/cc-build.py` builds the library as `stdio.bin` (lib 14, `stdio.lib`) together
with the other binaries from the manifest's `kind: "lib"`, `lang: "c"` entry. Its code
makes no library-to-library calls: `printf` and `puts` call the resident `kPrintChar`
and `kNewline`; `malloc` and `free` call the resident `kMalloc` and `kFree`; and the
private charset converter is linked into the library itself.

## `kCrtPrintf` — `$0A76`

The C runtime's variadic formatter. A C task reaches it through its normal `printf`
symbol, which binds to `kCrtPrintf`. It uses the task's `CRT_ZP` formatter state: the
kernel saves and restores each task's declared zero-page window on a task switch, so
the library's formatter reads and writes the running task's private copy of that block
even though the library code itself is shared by every C task.

## `kCrtPuts` — `$0A79`

The `puts` entry: print a NUL-terminated ASCII string and a trailing newline through
`kPrintChar` and `kNewline`, converting each character with the library's private
`charset.s` copy. Returns the number of characters written.

## `kCrtMalloc` — `$0A7C`

The `malloc` entry: round the requested size up to whole pool pages, refuse zero or more
than 64 pages, allocate with the resident `kMalloc` and return the block or `NULL`.

## `kCrtFree` — `$0A7F`

The `free` entry: ignore `NULL`, otherwise release the pointer through the resident
`kFree`.

A C task using any of these entries declares `LIB_STDIO` through its header's `libMask`;
the first call loads the library lazily, and the shared copy stays resident for every
declaring task. The library has no writable data or BSS of its own, so it is reentrant
across tasks; a thread child shares its parent's zero-page window, the same as any other
C runtime state.

See [c.md](c.md) and [c-reference.md](c-reference.md) for the C `printf` format contract,
and [dynamic-libraries.md](dynamic-libraries.md) for the library loader.
