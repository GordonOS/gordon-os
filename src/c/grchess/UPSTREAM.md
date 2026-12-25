# GordonChess upstream provenance

The portable engine files in this directory (board, cpu, engine, eval,
frontend, globals, human, main, search, types, undo, plat.h) and the C64 piece
glyph data (pieces.c, pieces.h, adapted from `src/c64/dataC64.c/.h`) come from
the public-domain `cc65-Chess` project:

  https://github.com/StewBC/cc65-Chess
  commit 6568d72f73cff8a3f30964bcf173f361705bfb73

Original program and 2014 C64 work by Stefan Wessels; 2026 engine rework and
documentation by the upstream project (see its README for the full credits).
The upstream project is released into the public domain under the Unlicense;
see LICENSE beside this file for the full terms. `platGordon.c` and the
GordonOS manifest/build wiring are GordonOS's own port layer.

Local changes to copied files are limited to the GordonOS platform seam: the
`PLAT_CURSOR_JUMP` define in types.h enables the mouse cursor jump hook, and
the platform includes are adapted for the flat `src/c/grchess/` layout.
