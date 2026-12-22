# libc.spec -- C library names bound to shared runtime library entries.
#
# Each row maps a C library symbol to a kernel library call entry that is
# declared unbound in gos.spec. tools/gen-clib.py emits an absolute symbol in
# src/clib/libc.s, so a task calling the C name enters the kernel's library
# stub directly and its header libMask takes the entry's library bit.
#
# <C symbol>   <kernel entry>
_printf        kCrtPrintf
_puts          kCrtPuts
_malloc        kCrtMalloc
_free          kCrtFree
_gos_to_screen kCrtToScreen
_gos_to_ascii  kCrtToAscii
_gos_sys       kCrtSys
_gos_scr_common kCrtScrCommon
