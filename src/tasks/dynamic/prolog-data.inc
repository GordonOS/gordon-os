// ==========================================
//  prolog-data.inc -- the interpreter's memory map
// ==========================================
//  The interpreter's cells live in ONE kMalloc block, divided into the regions below;
//  its scratch is a static area at the end of the task's own image (PL_S_* below).
//  Every size is a constant and the asserts are the guard: the block must hold every
//  region and stay within the 64-page per-slot cap, the heap's cell count must match
//  its bitmap's bits, and a cell index must fit a REF's 13 bits.
//
//  Region order (fixed):
//    atom offsets      256 atoms x 2 B: offset into the atom name pool
//    atom names        the name pool: NUL-terminated screen-code records
//    heap              the cells (2 B each), bump-allocated from the bottom
//    heap bitmap       1 bit per heap cell: the collector's marks (overlay G)
//    trail             256 entries x 2 B: the cell indices a bind wrote
//    environment       continuations
//    choice points     trail mark, heap mark, gcGen, clause cursor, environment
//
//  The scratch, in the image: the reader's, the writer's and the engine's work lists,
//  which share one region, and the variable table.

.const PL_ATOM_IDS    = 256                     // the offset table's entries
.const PL_MAX_ATOMS   = 255                     // the count is one byte: ids 0..254

.const PL_ATOM_OFF    = 0                       // 512 B: 256 offsets
.const PL_ATOM_SIZE   = PL_ATOM_IDS * 2
.const PL_ATOM_NAME   = PL_ATOM_OFF + PL_ATOM_SIZE
.const PL_ATOM_NAMESZ = 1280                    // the name pool: the session's atoms (the built-in names stay in the image)
.const PL_HEAP_OFF    = PL_ATOM_NAME + PL_ATOM_NAMESZ
.const PL_HEAP_SIZE   = 6656                    // 3,328 cells: a query's (the clauses are in prolog.db)
.const PL_HEAP_CELLS  = PL_HEAP_SIZE / 2
.const PL_BITMAP_OFF  = PL_HEAP_OFF + PL_HEAP_SIZE
.const PL_BITMAP_SIZE = PL_HEAP_CELLS / 8
.const PL_TRAIL_OFF   = PL_BITMAP_OFF + PL_BITMAP_SIZE
.const PL_TRAIL_SIZE  = 512
.const PL_CHOICE_OFF  = PL_TRAIL_OFF + PL_TRAIL_SIZE
.const PL_CHOICE_SIZE = 512
//  the file streams (see/1, tell/1 and their kin, overlays C and F): in the room the
//  block has after its last page-aligned region, so the block stays the same size
.const PL_IO_OFF      = PL_CHOICE_OFF + PL_CHOICE_SIZE
.const PL_IO_IN       = 0                       // 14: the input file, as PL_S_FREC..FREST hold a file
                                                //   (exchanged with them while F reads it)
.const PL_IO_TMPREC   = 14                      // 5: told's new file
.const PL_IO_OUTNAME  = 19                      // 12: the output file's name
.const PL_IO_INNAME   = 31                      // 12: the input file's name
.const PL_IO_SIZE     = 43
.assert "prolog: PL_IO_IN holds PL_S_FREC..FREST", PL_IO_TMPREC - PL_IO_IN, PL_S_FREST - PL_S_FREC + 1

//  The environment stack is a kMalloc block of its own: the main block is capped by the
//  contiguous run the pool has for it (below), and a small block goes in the room the
//  shell's eviction frees.
.const PL_ENV_PAGES   = 4                       // 1 KB: 128 frames
.const PL_ENV_SIZE    = PL_ENV_PAGES * 256

//  The clause database is its own kMalloc block (the task heap holds up to 8 blocks,
//  MAX_MALLOC_PAGES pages in all): 32 bucket heads, then predicate records of 8 bytes.
//  A record's offset is from the block's base; $FFFF ends a bucket chain, and a record
//  whose key is $FF is free.
.const PL_DB_PAGES    = 4                       // the database block: 1 KB, 120 records
.const PL_DB_BYTES    = PL_DB_PAGES * 256
.const PL_DB_BUCKETS  = 32
.const PL_DB_BKT_SIZE = PL_DB_BUCKETS * 2
.const PL_DB_REC_SIZE = 8
.const PL_DB_RECS     = (PL_DB_BYTES - PL_DB_BKT_SIZE) / PL_DB_REC_SIZE
.const PL_DB_REC_OFF  = PL_DB_BKT_SIZE
.const PL_DB_FILL     = PL_DB_BYTES

//  a record
.const PL_DR_KEY      = 0                       // 1: the functor's atom id ($FF = free)
.const PL_DR_ARITY    = 1                       // 1: its arity; bit 7 = a library predicate (PL_DR_LIB)
.const PL_DR_LIB      = $80                     // ... the prelude's: the first user clause replaces its clauses
.const PL_DR_OLD      = $40                     // ... bit 6: a load has not reached it -- the file's first clause replaces its clauses
.const PL_DR_CLAUSES  = 2                       // 2: its first clause's offset in prolog.db (0 = none)
.const PL_DR_NEXT     = 4                       // 2: the next record's offset ($FFFF = end)
.const PL_DR_LAST     = 6                       // 2: its last clause's offset in prolog.db (0 = none)

//  The clauses live in prolog.db, a fixed-size REU file (prolog-ovd.inc): a clause is a
//  record -- this header, then its cells: cell 0 the clause term's value, then the
//  term's cells as the heap lays them out, every REF, STR and LONG payload an index
//  relative to cell 0 and every compound header marked as the collector marks it
//  ($C0 | arity) -- so a fetch is one DMA into the heap and one relocating pass.
.const PL_DBF_SIZE    = 65280                   // the file: 255 pages (a size is 16 bits)
.const PL_DBF_FIRST   = 16                      // the first record's offset (0 is no record)
.const PL_RH_NEXT     = 0                       // 2: the predicate's next clause (0 = none)
.const PL_RH_LEN      = 2                       // 2: the record's cells
.const PL_RH_KEY      = 4                       // 2: the head's first argument: a cell, or a header word
.const PL_RH_KTAG     = 6                       // 1: ... its tag (TAG_REF: any call fits)
.const PL_RH_MARK     = 7                       // 1: a compaction's mark (its generation when kept)
.const PL_RH_FWD      = 8                       // 2: a compaction's new offset for it
.const PL_RH_SIZE     = 10

//  The block itself: kMalloc is page-granular, so the block is the regions rounded up
//  to whole pages. The scratch is NOT here: it is a label in the task's image (below),
//  so an access to it is an ordinary absolute lda/sta the loader relocates.
.const PL_END_OFF     = PL_IO_OFF + PL_IO_SIZE

.const PL_BLOCK_PAGES = floor((PL_END_OFF + 255) / 256)   // KickAssembler divides in floating point
.const PL_BLOCK_BYTES = PL_BLOCK_PAGES * 256

.assert "prolog: the block holds every region", (PL_END_OFF <= PL_BLOCK_BYTES) ? 1 : 0, 1
.assert "prolog: the database block is whole pages", (PL_DB_FILL == PL_DB_BYTES) ? 1 : 0, 1
.assert "prolog: the three blocks fit the per-owner kMalloc cap",
        (PL_BLOCK_PAGES + PL_DB_PAGES + PL_ENV_PAGES <= 64) ? 1 : 0, 1
.assert "prolog: the block fits the 64-page per-slot kMalloc cap", (PL_BLOCK_PAGES <= 64) ? 1 : 0, 1
//  The main block must be one contiguous run of the pool, and a page count does not
//  say whether one is free. After a boot the shell (17 pages) is resident when prolog
//  loads, so its 47 code pages land above the shell and overlay.lib below the
//  libraries at the top: 39 contiguous pages are left between them, one fewer for every
//  page the code grows. The main block's kMalloc then evicts nothing; the database
//  block's finds no room and evicts the shell, whose 17 pages take the database block
//  (4), the environment stack's (4) and fswrite.lib (8).
.assert "prolog: the main block fits the 39 pages left between its code and overlay.lib",
        (PL_BLOCK_PAGES <= 39) ? 1 : 0, 1
.assert "prolog: the heap bitmap holds one bit per cell", (PL_BITMAP_SIZE * 8 == PL_HEAP_CELLS) ? 1 : 0, 1
.assert "prolog: a cell index fits a REF's 13 bits", (PL_HEAP_CELLS <= 8192) ? 1 : 0, 1
.assert "prolog: an atom id fits the header word's 10 bits", (PL_MAX_ATOMS <= 1024) ? 1 : 0, 1
.assert "prolog: tools/check-pool-budget.ps1 counts the two blocks' pages",
        PL_BLOCK_PAGES + PL_DB_PAGES + PL_ENV_PAGES, 47
.assert "prolog: the heap base is page-aligned", ((PL_HEAP_OFF & $ff) == 0) ? 1 : 0, 1
.assert "prolog: the bitmap base is page-aligned", ((PL_BITMAP_OFF & $ff) == 0) ? 1 : 0, 1

// --- the zero page window ----------------------------------------------------
//  PL_ZP_BASE..PL_ZP_END is the task's declared ZP window, DMA'd to and from this
//  slot's REU shadow on every context switch. The window is the hot state: the block
//  bases and the pointers read through (zp),y, then as many of the scratch slots as
//  the window holds -- a slot there is a byte shorter and a cycle faster per access
//  than the same slot in the image. A slot is listed in the order it is laid out.

//  the host pointers, at the head of the window
.label plzBlock    = PL_ZP_BASE+0      // 2: the kMalloc block base (page-aligned)
.label plzHeapTop  = PL_ZP_BASE+2      // 2: the bump pointer, the next free cell
.label plzHeapBase = PL_ZP_BASE+4      // 2: the heap's first cell
.label plzHeapLim  = PL_ZP_BASE+6      // 2: one past the heap's last cell
.label plzBits     = PL_ZP_BASE+8      // 2: the live bitmap
.label plzV        = PL_ZP_BASE+10     // 2: a cell value (lo, hi)
.label plzW        = PL_ZP_BASE+12     // 2: a second cell value
.label plzIdx      = PL_ZP_BASE+14     // 2: a heap cell index
.const plzPtr      = PL_ZP_BASE+16     // 2: scratch pointer, the one read through (zp),y
.const plzPtr2     = PL_ZP_BASE+18     // 2: scratch pointer, read through (zp),y too
.label plzTmpW     = PL_ZP_BASE+20     // 2: scratch word
.label plzId       = PL_ZP_BASE+22     // 1: an atom id
.label plzSlot     = PL_ZP_BASE+23     // 1: our task slot (SYS_GETTID)
.label plzTmp      = PL_ZP_BASE+24     // 1: scratch byte
.label plzTmp2     = PL_ZP_BASE+25     // 1: scratch byte
.const plzTrail    = PL_ZP_BASE+26     // 2: the trail's next free entry
.const plzTrailLim = PL_ZP_BASE+28     // 2: one past the trail's last byte
.const plzLP       = PL_ZP_BASE+30     // 2: the reader's input pointer (read through (zp),y)
.const plzDb       = PL_ZP_BASE+32     // 2: the database block's base (its own kMalloc block)

.label PL_S_PR1 = PL_ZP_BASE+34 // 2: reader scratch (clobbered by any call)
.label PL_S_TT = PL_ZP_BASE+36 // 1: the current token's type
.label PL_S_TV = PL_ZP_BASE+37 // 2: its value (atom id, var name ptr, n lo)
.label PL_S_TV2 = PL_ZP_BASE+39 // 2: a number's high word (PL_S_TV + 2: the reader's loops take the four bytes as one)
.label PL_S_WID = PL_ZP_BASE+41 // 1: the atom id being written
.label PL_S_CPYVAL = PL_ZP_BASE+42 // 2: a value held over a call
.label PL_S_DBCUR = PL_ZP_BASE+44 // 2: the clause list node being examined
.label PL_S_PMAX = PL_ZP_BASE+46 // 1: the parser's max precedence (x10)
.label PL_S_DBREC = PL_ZP_BASE+47 // 2: a record's address
.label PL_S_OPAT = PL_ZP_BASE+49 // 1: the operator atom held over a parse
.label PL_S_CPYDST = PL_ZP_BASE+50 // 2: the copy's header cell index
.label PL_S_PR2 = PL_ZP_BASE+52 // 2: reader scratch, a second word
.label PL_S_SDEPTH = PL_ZP_BASE+54 // 1: the parser's nesting depth
.label PL_S_WI = PL_ZP_BASE+55 // 1: the argument index
.label PL_S_WNUM = PL_ZP_BASE+56 // 4: the 32-bit value being printed
.label PL_S_WP = PL_ZP_BASE+60 // 1: the operator precedence (x10)
.label PL_S_ARGC = PL_ZP_BASE+61 // 1: the arity or the element count being built
.label PL_S_ATOMCOUNT = PL_ZP_BASE+62 // 1: atoms interned so far
.label PL_S_CPYSRC = PL_ZP_BASE+63 // 2: the source header's cell index
.label PL_S_CPYI = PL_ZP_BASE+65 // 1: the argument index
.label PL_S_DBATOM = PL_ZP_BASE+66 // 1: the atom id a lookup is for
.label PL_S_DBB2 = PL_ZP_BASE+67 // 2: the renamed clause's head, held over its unify
.label PL_S_OPEXP = PL_ZP_BASE+69 // 1: 1 = a term ended, so an operator comes next
.label PL_S_DBHEAD = PL_ZP_BASE+70 // 2: the head a database call names
.label PL_S_WCELL = PL_ZP_BASE+72 // 2: a cell value held over calls
.label PL_S_ARGSP = PL_ZP_BASE+74 // 1: the argument stack's next free entry (a byte index)
.label PL_S_IOF = PL_ZP_BASE+75 // 1: the streams: $E0 = output to a file (PL_S_OUTF's value then), bit 0 = input from one
.label PL_S_LCNT = PL_ZP_BASE+76 // 1: plListLen's count (a deref clobbers plzTmp2)
.label PL_S_DIRTY = PL_ZP_BASE+77 // 1: 1 = the database changed since a save or a load; $80 = halt has warned
.label PL_S_NAMETOP = PL_ZP_BASE+78 // 2: the atom-name pool bump pointer
.label PL_S_GOAL = PL_ZP_BASE+80 // 2: the solver's current goal
.label PL_S_CONT = PL_ZP_BASE+82 // 2: its continuation: an environment frame (0 = the query is done)
.label PL_S_CPYN = PL_ZP_BASE+84 // 1: the pairs on the copy work list
.label PL_S_DBARITY = PL_ZP_BASE+85 // 1: the arity a lookup is for
.label PL_S_DBISRULE = PL_ZP_BASE+86 // 1: 1 = the clause term was (Head :- Body)
.label PL_S_UNIFYN = PL_ZP_BASE+87 // 1: the unify work list's depth
.label PL_S_DBBODY2 = PL_ZP_BASE+88 // 2: clause/2's second argument
.label PL_S_DBPREV = PL_ZP_BASE+90 // 2: the previous node's tail cell (0 = the record's head)
.label PL_S_CPYVN = PL_ZP_BASE+92 // 1: the variables copied so far
.label PL_S_DBNODE = PL_ZP_BASE+93 // 2: a new clause list node's value
.label PL_S_VLOOP = PL_ZP_BASE+95 // 1: the variable table scan index
.label PL_S_WAR = PL_ZP_BASE+96 // 1: the arity
.label PL_S_WIA = PL_ZP_BASE+97 // 1: the popped item's a byte
.label PL_S_WN = PL_ZP_BASE+98 // 1: the items on the stack
.label PL_S_WT = PL_ZP_BASE+99 // 1: the operator type
.label PL_S_WVN = PL_ZP_BASE+100 // 1: the variables the writer has named
.label PL_S_ARGHDR = PL_ZP_BASE+101 // 2: a cell index held while the cells are built
.label PL_S_ARGID = PL_ZP_BASE+103 // 1: the compound's functor atom id
.label PL_S_DBATEND = PL_ZP_BASE+104 // 1: 1 = asserta, 0 = assertz
.label PL_S_LLEN = PL_ZP_BASE+105 // 1: the line buffer's length so far (a clause over lines)
.label PL_S_PREN = PL_ZP_BASE+106 // 1: the prelude clause being stored
.label PL_S_DBREST = PL_ZP_BASE+107 // 2: the rest of a clause list being linked
.label PL_S_HAVETOK = PL_ZP_BASE+109 // 1: 1 = the token is cached
.label PL_S_TL = PL_ZP_BASE+110 // 1: a variable name's length
.label PL_S_VN = PL_ZP_BASE+111 // 1: 3 x the named variables seen in this term
.label PL_S_WCNT = PL_ZP_BASE+112 // 1: the decimal digit counter
.label PL_S_WIB = PL_ZP_BASE+113 // 1: the popped item's b byte
.label PL_S_WIC = PL_ZP_BASE+114 // 1: the popped item's c byte
.label PL_S_WLEAD = PL_ZP_BASE+115 // 1: 1 = a digit has been printed
.label PL_S_WHDR = PL_ZP_BASE+116 // 2: the compound's header cell index
.label PL_S_SPARE3 = PL_ZP_BASE+118 // 3: free
.label PL_S_CPYOLD = PL_ZP_BASE+121 // 2: a variable's original cell index
.label PL_S_DBCOPY = PL_ZP_BASE+123 // 2: a renamed clause (a GC root)
.label PL_S_CMODE = PL_ZP_BASE+125 // 1: the clause walk's mode: PL_CPK_CALL, _CLAUSE2 or _RETRACT
.label PL_S_CALLT = PL_ZP_BASE+126 // 2: the term the walk matches heads with (the call, or clause/retract's head)
.label PL_S_WQUOTE = PL_ZP_BASE+128 // 1: 1 = writeq (quote where the reader needs it), 0 = write
.label PL_S_PLINE = PL_ZP_BASE+129 // 1: the line number, for an error (PL_S_PLINEH its high byte)
.label PL_S_UARITY = PL_ZP_BASE+130 // 1: unify's argument count
.label PL_S_UBIDX = PL_ZP_BASE+131 // 2: unify's cursor over b's arguments
.label PL_S_WIK = PL_ZP_BASE+133 // 1: the popped item's kind
.label PL_S_WMAX = PL_ZP_BASE+134 // 1: the context precedence (x10)
.label PL_S_WQ = PL_ZP_BASE+135 // 4: the digit subtraction's result
.label PL_S_CPYAR = PL_ZP_BASE+139 // 1: the arity of the pair being copied
.label PL_S_CPYTOP = PL_ZP_BASE+140 // 2: the top-level copy (a GC root)
.label PL_S_DBCL = PL_ZP_BASE+142 // 2: the clause term held over allocations (a GC root)
.label PL_S_ROOT = PL_ZP_BASE+144 // 2: the parsed term (a GC root)
.label PL_S_UMARK = PL_ZP_BASE+146 // 2: the trail mark a unify started at
.label PL_S_NAME = PL_ZP_BASE+148 // 16: the atom or variable name read
.label PL_S_GCGEN = PL_ZP_BASE+164 // 1: the collector's generation
.label PL_S_GCTRY = PL_ZP_BASE+165 // 1: 1 = a collection ran for the current unit: its next out-of-memory is final
.label PL_S_PMAXSTK = PL_ZP_BASE+166 // 32: one max precedence per parser level
.label PL_S_DBRAW = PL_ZP_BASE+198 // 1: 1 = assert links the term itself (the prelude's: it shares nothing)
.label PL_S_ERR = PL_ZP_BASE+199 // 1: why the last routine failed: 0 = a plain failure, else PL_E_*
.label PL_S_UAIDX = PL_ZP_BASE+200 // 2: unify's cursor over a's arguments
.label PL_S_VARTOP = PL_ZP_BASE+202 // 1: the reader's variable-name pool: its next free byte
.label PL_S_LINETOP = PL_ZP_BASE+203 // 2: the heap top a console line started at
.label PL_S_HEAPKEEP = PL_ZP_BASE+205 // 2: the heap top an assert left: a console line resets no lower
.label PL_S_CHAIN = PL_ZP_BASE+207 // 2: the ',' chain's hole: the cell the next element goes in
.label PL_S_WOVF = PL_ZP_BASE+209 // 1: non-zero: the writer's work stack overflowed
.label PL_S_CUTB = PL_ZP_BASE+210 // 2: the goal's cut barrier: the choice stack top '!' cuts back to
.label PL_S_ETOP = PL_ZP_BASE+212 // 2: the environment stack's next free byte
.label PL_S_BTOP = PL_ZP_BASE+214 // 2: the choice stack's next free byte
.label PL_S_HB = PL_ZP_BASE+216 // 2: the trail boundary: a cell index at or above it is not trailed
.label PL_S_EBASE = PL_ZP_BASE+218 // 2: the environment stack's first byte
.label PL_S_ELIM = PL_ZP_BASE+220 // 2: ... and one past its last
.label PL_S_BBASE = PL_ZP_BASE+222 // 2: the choice stack's first byte
.label PL_S_BLIM = PL_ZP_BASE+224 // 2: ... and one past its last
.label PL_S_NODE = PL_ZP_BASE+226 // 2: the clause node a call tries, then the renamed body
.label PL_S_FID = PL_ZP_BASE+228 // 1: the goal's functor: its atom id
.label PL_S_FAR = PL_ZP_BASE+229 // 1: ... and its arity
.label PL_S_CPEX = PL_ZP_BASE+230 // 1: 1 = the call being tried has its choice point already
.label PL_S_GARG1 = PL_ZP_BASE+231 // 2: the call's first argument, dereferenced (a REF: any clause fits)
.label PL_S_GKEY = PL_ZP_BASE+233 // 2: ... its header word when it is a compound, else the same cell
.label PL_S_OUTF = PL_ZP_BASE+235 // 1: the output plPutc sends to: 0 the screen, $80 a count, $C0 the save's buffer, $E0 the output file (each character at once)
.label PL_S_FLEN = PL_ZP_BASE+236 // 1: the bytes in the save's buffer (the line buffer)
.label PL_S_LASTC = PL_ZP_BASE+237 // 1: the last character plPutc took
.const PL_ZP_USED = 238

//  the collector's zero page (overlay G): slots of the writer and the copy, which are
//  free while it runs -- it runs between units of work, never inside either. They are
//  PL_S_WNUM, PL_S_WQ, PL_S_WHDR, PL_S_WCELL, plzPtr2, PL_S_CPYOLD and the writer's
//  one-byte slots, by offset (the zero-page lint reads an offset, not a name).
.label PL_G_T = PL_ZP_BASE+56     // 2: the heap top's cell index when it started
.label PL_G_LIVE = PL_ZP_BASE+58  // 2: the live cells
.label PL_G_I = PL_ZP_BASE+135    // 2: a pass's cell index
.label PL_G_DST = PL_ZP_BASE+137  // 2: the slide's next cell index
.const PL_G_BP = PL_ZP_BASE+116   // 2: a bitmap byte's address
.const PL_G_RP = PL_ZP_BASE+72    // 2: a root's address
.const PL_G_CP = PL_ZP_BASE+18    // 2: a choice point's or a record's address
.const PL_G_DP = PL_ZP_BASE+121   // 2: the slide's next cell address
.label PL_G_SP = PL_ZP_BASE+98    // 1: the mark stack's next free byte
.label PL_G_OVF = PL_ZP_BASE+133  // 1: 1 = the mark stack dropped a cell
.label PL_G_OP = PL_ZP_BASE+97    // 1: what the roots get: 0 marked from, 1 moved
.label PL_G_SITE = PL_ZP_BASE+113 // 1: which roots are live (PL_G_CONSOLE ..)
.label PL_G_N = PL_ZP_BASE+114    // 1: the arguments still to mark
.label PL_G_TAG = PL_ZP_BASE+99   // 1: a cell's tag
.label PL_G_KIND = PL_ZP_BASE+60  // 1: a choice point's kind
.label PL_G_PC = PL_ZP_BASE+112   // 1: a bit count
.label PL_G_K = PL_ZP_BASE+115    // 1: whole bitmap bytes before a cell's
.label PL_G_B = PL_ZP_BASE+96     // 1: a block's number
//  a grammar rule's translation (overlay S): the list's two ends a body is threaded
//  through -- the collector's slots, which no collection uses while S runs
.label PL_DG_IN = PL_ZP_BASE+56   // 2: the list a goal starts on
.label PL_DG_OUT = PL_ZP_BASE+58  // 2: ... and ends on
//  the sites a collection runs from: what is live there
.const PL_G_CONSOLE = 0                 // the console, between lines: the database
.const PL_G_SOLVER  = 1                 // a goal's start: the query's state as well
.const PL_G_RENAME  = 2                 // a clause's rename: the walk's term and node too                   // the bytes the slots above take from the window

//  the caps of the arrays and stacks
.const PL_S_UNIFY_MAX = 64                      // pairs on the unify work list
.const PL_S_NAME_MAX  = 15                      // the characters of one name
.const PL_S_SDMAX     = 32                      // parser levels (PL_S_PMAXSTK's bytes)
.const PL_S_VARMAX    = 24                      // named variables in one term
.const PL_S_VARPOOL   = 72                      // ... and the bytes their names share
.const PL_S_WVARMAX   = 26                      // the variables writeq names _A .. _Z
.const PL_S_WSTKN     = 64                      // the writer's work items
.const PL_S_ARGMAX    = 32                      // the argument stack's entries
.const PL_S_CPYVMAX   = 32                      // variables in one copied term
.const PL_S_CPYWMAX   = 32                      // compounds queued by one copy
//  the deepest the task's stack may be when the parser opens a level: below it the
//  term is "too deep". The kernel's calls, string.lib and an interrupt need the rest.
.const PL_STACK_FLOOR = $50

//  the error codes in PL_S_ERR, each with its message (prolog.inc, plErrTab)
.const PL_E_NONE   = 0                          // a plain failure (a syntax error, a no)
.const PL_E_MEM    = 1                          // the heap is full
.const PL_E_ATOMS  = 2                          // the atom table or its name pool is full
.const PL_E_TRAIL  = 3                          // the trail is full
.const PL_E_DEEP   = 4                          // a work list or the parser's stack is full
.const PL_E_VARS   = 5                          // too many variables in one term
.const PL_E_DB     = 6                          // the predicate table is full
.const PL_E_UNKNOWN = 7                         // a call to a predicate with no record
.const PL_E_CALL   = 8                          // a goal that is a variable or a number
.const PL_E_STACK  = 9                          // the environment or the choice stack is full
.const PL_E_ARG    = 10                         // a built-in's argument is unbound or of the wrong kind
.const PL_E_ZERO   = 11                         // a division by zero
.const PL_E_OVL    = 12                         // an overlay could not be loaded
.const PL_E_FSYN   = 13                         // a file's clause did not read (PL_S_PLINE: its line)
.const PL_E_NOFILE = 14                         // no such file
.const PL_E_RDONLY = 15                         // the file is read-only
.const PL_E_DISK   = 16                         // the filesystem has no room (space or directory)
.const PL_E_FNAME  = 17                         // the name is no file name (empty, or longer than 8)
.const PL_E_UNSAVED = 18                        // halt with the database changed since a save
.const PL_E_DBFULL = 19                         // prolog.db is full of live clauses
.const PL_E_OUTOPEN = 20                        // save, load or consult while an output file is open
.const PL_E_LAST   = 20                         // plErrTab (overlay F) has one message per code
.const PL_E_DCG    = 21                         // (internal) assert met a grammar rule: S translates it

//  overlay F's functions (prolog-ovf.inc)
.const PL_OF_MSG      = 0                   // the console's message for PL_S_ERR
.const PL_OF_SAVEOPEN = 1                   // save: the temporary file, PL_S_FCNT bytes
.const PL_OF_SAVEDONE = 2                   // save: it takes the program's name
.const PL_OF_LOADOPEN = 3                   // load: the program's file
.const PL_OF_LOADNEXT = 4                   // load: its next clause into the line buffer
.const PL_OF_LISTARG  = 5                   // listing: which predicates
.const PL_OF_ARGKEEP  = 6                   // start: the program `run` named, kept
.const PL_OF_ARGLINE  = 7                   // start: ... as the line consult(<name>).
.const PL_OF_HALT     = 8                   // halt: the unsaved database's warning
.const PL_OF_LOADEND  = 9                   // load: no predicate waits for the file
.const PL_OF_DBOPEN   = 10                  // start: prolog.db found or made, and empty
.const PL_OF_READ     = 11                  // read/1: the next line from the keyboard, or clause from the input file
.const PL_OF_LINE     = 12                  // the console's line (the font checked first)
//  overlay C's functions (plOvC, A)
.const PL_OC_COMPACT  = 0                   // prolog.db's compaction
.const PL_OC_SEE      = 1                   // see/1 .. append/1: the file streams, 1 .. 7
//  overlay D's functions (plOvD, A): 0 assertz, 1 asserta, then
.const PL_OD_ABOLISH  = 2                   // abolish/1
.const PL_OD_UNLINK   = 3                   // retract/1's unlink
//  overlay B2's character built-ins (plOvB2, A; 0 .. 5 are the term built-ins)
.const PL_OB2_GETCH   = 6                   // get_char/1
.const PL_OB2_PUTCH   = 7                   // put_char/1
.const PL_OB2_NL      = 8                   // nl/0 to the output file
.const PL_OB2_TAB     = 9                   // tab/1 to the output file
//  overlay S's functions (plOvS, A)
.const PL_OS_INIT       = 0                 // start: the blocks, the atoms, the banner
.const PL_OS_DCG        = 1                 // a grammar rule's translation
.const PL_OS_FONT       = 2                 // start: prolog.fnt installed
.const PL_OS_FONTREST   = 3                 // at exit: the font this session found

//  an environment frame: the continuation is a chain of these, newest first
.const PL_EF_GOAL  = 0                          // 2: the goal to run
.const PL_EF_NEXT  = 2                          // 2: the frame after it (0 = none)
.const PL_EF_CUTB  = 4                          // 2: the goal's cut barrier
.const PL_EF_ITEB  = 6                          // 2: if-then-else: cut back to here first (0 = none)
.const PL_EF_SIZE  = 8
//  a choice point
.const PL_CP_KIND  = 0                          // 1: PL_CPK_*
.const PL_CP_GEN   = 1                          // 1: PL_S_GCGEN when it was made
.const PL_CP_GOAL  = 2                          // 2: the call (a clause choice) or the alternative
.const PL_CP_NODE  = 4                          // 2: the next clause node to try
.const PL_CP_CONT  = 6                          // 2: the continuation
.const PL_CP_CUTB  = 8                          // 2: the alternative's cut barrier
.const PL_CP_TRAIL = 10                         // 2: the trail mark
.const PL_CP_HEAP  = 12                         // 2: the heap top
.const PL_CP_ETOP  = 14                         // 2: the environment stack's top
.const PL_CP_SIZE  = 16
.const PL_CPK_CLAUSE = 0                        // the next clause of a call
.const PL_CPK_ALT    = 1                        // the other branch of a ';'
.const PL_CPK_FINDALL = 2                       // a findall/3: GOAL its term, NODE the first solution, CUTB the last
.const PL_CPK_CLAUSE2 = 3                       // the next clause for clause/2
.const PL_CPK_RETRACT = 4                       // the next clause for retract/1

// --- the scratch: the arrays that stay in the task image ---------------------
//  plScratch is a label (prolog.inc reserves the bytes); these are the stacks and work
//  lists too big for the window. PL_S_U is shared: each of its users is done with it
//  before another starts. The reader's stacks live only inside plReadTerm, the writer's
//  only inside plWriteTerm, and the engine's work lists only inside one plUnify or one
//  plCopyValue; none of those routines calls another of them. The collector (overlay G)
//  runs between units of work, when none of them is running, and takes it for its mark
//  stack and then its block counts. The variable table outlives the read -- the answer
//  names the query's variables -- so it is not shared.
.label PL_S_U = plScratch + 0
//    the reader
.label PL_S_SFRAME = PL_S_U + 0 // 128: 32 frames x 4 [pmax, op atom, lhs lo, lhs hi]
.label PL_S_CLHSSTK = PL_S_U + 128 // 64: 32 x 2, a ',' chain's root per level
.label PL_S_ARGSTK = PL_S_U + 192 // 64: 32 x 2, the argument values
.const PL_S_U_READ = 256
//    the writer
.label PL_S_WSTK = PL_S_U + 0 // 256: 64 items x 4 [kind, a, b, c]
.label PL_S_WVAR = PL_S_U + 256 // 52: 26 x 2, the variable cells named so far
.const PL_S_U_WRITE = 256 + 2 * PL_S_WVARMAX
//    unify
.label PL_S_UNIFY = PL_S_U + 0 // 256: 64 pairs x 4 [plzV, plzW] still to unify
.const PL_S_U_UNIFY = 256
//    the copy
.label PL_S_CPYMAP = PL_S_U + 0 // 128: 32 x 4 the variable map [old lo, hi, new lo, hi]
.label PL_S_CPYW = PL_S_U + 128 // 128: 32 x 4 the work list [src lo, hi, dst lo, hi]
.label PL_S_CPYP = PL_S_U + 256 // 2: a compound copy's source header index
.label PL_S_CPYQ = PL_S_U + 258 // 2: ... and its copy's
.const PL_S_U_COPY = 260
//    term_variables: the terms still to walk, then the variables found
.const PL_S_TVMAX = 64
.label PL_S_TVSTK = PL_S_U + 0 // 128: 64 cells still to walk
.label PL_S_TVARR = PL_S_U + 128 // 128: 64 variables, in the order they were met
.const PL_S_U_TVARS = 256
//    arithmetic: the expressions still to do, then the values done
.const PL_S_AWMAX = 32
.label PL_S_AWSTK = PL_S_U + 0 // 128: 32 items [cell lo, cell hi, operation, -]
.label PL_S_AVSTK = PL_S_U + 128 // 128: 32 values of 4 bytes
.const PL_S_U_ARITH = 256
//    the collector: the mark stack, then the live cells below each 32-cell block
.const PL_G_STKN = 127
.label PL_G_STK = PL_S_U + 0 // 254: 127 cell values still to mark from
.const PL_G_BLOCKS = PL_HEAP_CELLS / 32
.label PL_G_CNTL = PL_S_U + 0 // 128: the counts' low bytes, one a block
.label PL_G_CNTH = PL_S_U + 128 // 128: ... and their high bytes
.const PL_S_U_GC = 256
.const PL_S_U_SIZE = PL_S_U_WRITE        // the writer's is the largest
//  the variable table: 24 entries [name offset, cell lo, cell hi], then the names
.label PL_S_VAR = plScratch + PL_S_U_SIZE // 72: the entries
.label PL_S_VARNAMES = PL_S_VAR + 3 * PL_S_VARMAX // 72: the names, NUL-terminated
//  the slots that are not hot enough for the zero page window
.label PL_S_FONTOUR = PL_S_VARNAMES + PL_S_VARPOOL // 3: prolog.fnt's record, what we install
.label PL_S_FONTREST = PL_S_FONTOUR + 3 // 3: the record put back at exit
.label PL_S_FONTON = PL_S_FONTREST + 3 // 1: 1 = prolog.fnt is installed
//    the sort (8-bit indices: a list of up to 255 elements)
.label PL_S_SN = PL_S_FONTON + 1 // 1: the element count
.label PL_S_SW = PL_S_SN + 1 // 1: the run width (0 once it has passed 128)
.label PL_S_SI = PL_S_SW + 1 // 1: the pair of runs being merged
.label PL_S_SL = PL_S_SI + 1 // 1: the left run's cursor
.label PL_S_SLE = PL_S_SL + 1 // 1: ... and its end
.label PL_S_SR = PL_S_SLE + 1 // 1: the right run's cursor
.label PL_S_SRE = PL_S_SR + 1 // 1: ... and its end
.label PL_S_SK = PL_S_SRE + 1 // 1: the output cursor
.label PL_S_SSRC = PL_S_SK + 1 // 2: the array merged from (a cell index)
.label PL_S_SDST = PL_S_SSRC + 2 // 2: ... and into
.label PL_S_SKIND = PL_S_SDST + 2 // 1: the sort's built-in atom (sort, msort, keysort)
//    '$groups' and the list builders
.label PL_S_GROOT = PL_S_SKIND + 1 // 2: the list being built
.label PL_S_GHOLE = PL_S_GROOT + 2 // 2: ... its open hole
.label PL_S_VROOT = PL_S_GHOLE + 2 // 2: a group's list of values
.label PL_S_VHOLE = PL_S_VROOT + 2 // 2: ... its open hole
.label PL_S_GKEYV = PL_S_VHOLE + 2 // 2: the group's key
.label PL_S_GREST = PL_S_GKEYV + 2 // 2: the pairs not yet grouped
//    arithmetic (prolog-arith.inc): the two operands, a remainder, a saved value
.label PL_S_AA = PL_S_GREST + 2 // 4: the left operand, and the result
.label PL_S_AB = PL_S_AA + 4 // 4: the right operand
.label PL_S_AR = PL_S_AB + 4 // 4: a division's remainder; a product's sum
.label PL_S_AC = PL_S_AR + 4 // 4: a comparison's left side
.label PL_S_ASGN = PL_S_AC + 4 // 1: the signs of a division's operands
//    the collector's counters (gc_stats/3)
.label PL_S_GCN = PL_S_ASGN + 1 // 2: the collections so far
.label PL_S_GCLIVE = PL_S_GCN + 2 // 2: the live cells the last one kept
.label PL_S_GCFREED = PL_S_GCLIVE + 2 // 2: ... and the cells it freed
//    files (save/1, load/1, listing/1, overlay F)
.label PL_S_FREC = PL_S_GCFREED + 2 // 5: the open file: its size (2), its FS offset (3)
.label PL_S_FPOS = PL_S_FREC + 5 // 2: the next byte read or written
.label PL_S_FCNT = PL_S_FPOS + 2 // 2: the bytes a save will write
.label PL_S_FLINE = PL_S_FCNT + 2 // 2: the file's line being read
.label PL_S_FLINE0 = PL_S_FLINE + 2 // 2: ... the line the clause in the buffer starts on
.label PL_S_FREST = PL_S_FLINE0 + 2 // 1: 1 = the buffer was read: what follows plzLP is the next clause's
.label PL_S_FATOM = PL_S_FREST + 1 // 1: listing's predicate ($FF = all)
.label PL_S_FARITY = PL_S_FATOM + 1 // 1: ... and its arity ($FF = any)
.label PL_S_LREC = PL_S_FARITY + 1 // 2: the listing's record (an offset in the database block)
//    prolog.db (prolog-db.inc, overlay D)
.label PL_S_DBF = PL_S_LREC + 2 // 5: the file: its size (2), its FS offset (3)
.label PL_S_DBFREE = PL_S_DBF + 5 // 2: where the next record goes
.label PL_S_DH = PL_S_DBFREE + 2 // 10: a record's header, read
.label PL_S_DHOFF = PL_S_DH + PL_RH_SIZE // 2: ... the record it is (0 = none held)
.label PL_S_NH = PL_S_DHOFF + 2 // 12: a new record's header and its cell 0
.label PL_S_DBGEN = PL_S_NH + PL_RH_SIZE + 2 // 1: the compactions' generation
.label PL_S_DBSTART = PL_S_DBGEN + 1 // 2: the heap top a clause's copy starts at
//    read/1
.label PL_S_VBASE = PL_S_DBSTART + 2 // 1: 3 x the first variable-table entry a read looks names up from
.label PL_S_RDVN = PL_S_VBASE + 1 // 1: the query's PL_S_VN, kept across a read
.label PL_S_RDVTOP = PL_S_RDVN + 1 // 1: ... and its PL_S_VARTOP
.label PL_S_RDKEEP = PL_S_RDVTOP + 1 // 1: 1 = the line in the buffer is read's, not yet parsed
.label PL_S_RDCH = PL_S_RDKEEP + 1 // 2: get_char's one-character name
.label PL_S_PLINEH = PL_S_RDCH + 2 // 1: the error's line number, its high byte
.label PL_S_BCO = PL_S_RDCH + 1 // 1 (shared): plLineEnds' "a block comment is open"; get_char and
                                //   tell use the byte only inside their own call
.const PL_SCRATCH_USED = PL_S_U_SIZE + 3 * PL_S_VARMAX + PL_S_VARPOOL + 7 + 12 + 12 + 17 + 6 + 19 + 34 + 7
.label PL_S_USED  = plScratch + PL_SCRATCH_USED
.const PL_SCRATCH_SIZE = PL_SCRATCH_USED        // the bytes prolog.inc reserves at plScratch

.assert "prolog: the shared scratch holds the reader's stacks", (PL_S_U_READ <= PL_S_U_SIZE) ? 1 : 0, 1
.assert "prolog: the shared scratch holds the writer's stack", (PL_S_U_WRITE <= PL_S_U_SIZE) ? 1 : 0, 1
.assert "prolog: the shared scratch holds the unify list", (PL_S_U_UNIFY <= PL_S_U_SIZE) ? 1 : 0, 1
.assert "prolog: the shared scratch holds the copy's lists", (PL_S_U_COPY <= PL_S_U_SIZE) ? 1 : 0, 1
.assert "prolog: the shared scratch holds term_variables' lists", (PL_S_U_TVARS <= PL_S_U_SIZE) ? 1 : 0, 1
.assert "prolog: the shared scratch holds the evaluator's stacks", (PL_S_U_ARITH <= PL_S_U_SIZE) ? 1 : 0, 1
.assert "prolog: the shared scratch holds the collector's stack and counts", (PL_S_U_GC <= PL_S_U_SIZE) ? 1 : 0, 1
.assert "prolog: the mark stack's byte index stays below 256", (PL_G_STKN * 2 < 256) ? 1 : 0, 1
.assert "prolog: the heap is whole 32-cell blocks, one count each", (PL_G_BLOCKS * 32 == PL_HEAP_CELLS && PL_G_BLOCKS <= 128) ? 1 : 0, 1
.assert "prolog: the reader's frames are one per level", (PL_S_SDMAX * 4 == 128) ? 1 : 0, 1
.assert "prolog: the unify list fills its region", (PL_S_UNIFY_MAX * 4 == PL_S_U_UNIFY) ? 1 : 0, 1
.assert "prolog: the copy's lists fill their regions", (PL_S_CPYVMAX * 4 == 128 && PL_S_CPYWMAX * 4 == 128) ? 1 : 0, 1
.assert "prolog: the declared zp window holds every slot laid out in it", (PL_ZP_USED <= PL_ZP_LEN) ? 1 : 0, 1
.assert "prolog: the zp window stays clear of the kernel's own bytes", (PL_ZP_BASE + PL_ZP_LEN <= $f0) ? 1 : 0, 1
//  The trail's mark rule: an entry is one cell index (2 bytes) of a cell a bind
//  overwrote; undoing writes REF self back.
.const PL_TRAIL_ENTRY = 2

// --- the atoms the interpreter knows by id ---------------------------------
//  plAtomsInit interns plAtomNames (prolog-read.inc) into the empty table at start, so
//  each name's id is its place in that list. The operators come first: an operator's
//  id is its row in the operator tables.
.const ATM_IF     = 0                  // :-
.const ATM_ARROW  = 3                  // ->
.const ATM_COMMA  = 4                  // ,
.const ATM_NOT    = 5                  // \+
.const ATM_EQ     = 6                  // =
.const ATM_LT     = 11                 // <
.const ATM_GT     = 12                 // >
.const ATM_MINUS  = 19                 // -
.const ATM_SLASH  = 21                 // /
.const ATM_CARET  = 24                 // ^
.const ATM_NOPS   = 25                 // the operators are 0 .. 24 and ATM_ATLT .. ATM_ATGE
.const PL_OP_ATROW = ATM_NOPS          // ... those four are the operator tables' rows 25 .. 28
.const ATM_DOT    = 25                 // '.', the list functor
.const ATM_NIL    = 26                 // []
.const ATM_NOTA   = 27                 // not, the alias of \+
.const ATM_TRUE   = 28                 // true, a fact's body
.const ATM_FAIL   = 29                 // fail
.const ATM_CUT    = 30                 // !
.const ATM_CALL   = 31                 // call
.const ATM_ASSERT = 32                 // assert
.const ATM_ASSERTA = 33                // asserta
.const ATM_ASSERTZ = 34                // assertz
.const ATM_RETRACT = 35                // retract
.const ATM_ONCE   = 36                 // once
.const ATM_VAR    = 37                 // var .. callable: the type tests, in plBiMask's order
.const ATM_ISLIST = 45                 // is_list
.const ATM_COMPARE = 46                // compare
.const ATM_SORT   = 52                 // sort
.const ATM_MSORT  = 53                 // msort
.const ATM_KEYSORT = 54                // keysort
.const ATM_WRITE  = 55                 // write
.const ATM_IS     = 10                 // is .. =\=: is/2 and the arithmetic comparisons, 10-16
.const ATM_PLUS   = 18                 // + .. mod: the binary operators is evaluates, 18-23
.const ATM_W      = 65                 // w, '$bag''s witness functor
.const ATM_SUCC   = 68                 // succ
.const ATM_ABS    = 69                 // abs
.const ATM_SIGN   = 70                 // sign
.const ATM_HALT   = 71                 // halt
.const ATM_GC     = 72                 // garbage_collect
.const ATM_GCSTATS = 73                // gc_stats
.const ATM_SAVE   = 74                 // save
.const ATM_LOAD   = 75                 // load
.const ATM_CONSULT = 76                // consult
.const ATM_LISTING = 77                // listing
.const ATM_ATLT   = 78                 // @<  xfx 700, the standard order's operators: 78 .. 81
.const ATM_ATGT   = 79                 // @>
.const ATM_ATLE   = 80                 // @=<
.const ATM_ATGE   = 81                 // @>=
.const ATM_READ   = 82                 // read
.const ATM_GETCH  = 83                 // get_char
.const ATM_PUTCH  = 84                 // put_char
.const ATM_SEE    = 85                 // see .. append: the file streams, 85 .. 91
.const ATM_APPEND = 91                 // append/1 (append/3 is the prelude's)
.const ATM_BIEND  = 92                 // the built-ins the solver knows are among 0 .. 91
.const ATM_CURLY  = 92                 // {}: { T } reads as '{}'(T)
.const ATM_PHRASE = 93                 // phrase: a grammar body's variable is phrase(V, S0, S)
.const ATM_EOF    = 94                 // end_of_file: read/1 and get_char/1 at a file's end or RUN/STOP
.const ATM_EOL    = 95                 // end_of_line: get_char/1 at RETURN or a line's end
.const ATM_DCG    = 1                  // -->
.const ATM_SEMI   = 2                  // ;

// --- the cell: a 3-bit tag and a 13-bit payload -----------------------------
.const TAG_MASK   = $e000
.const PAY_MASK   = $1fff
.const TAG_REF    = $0000
.const TAG_STR    = $2000
.const TAG_ATM    = $4000
.const TAG_INT    = $6000
.const TAG_LONG   = $8000
.const TAG_INTERNAL = $a000                     // a goal only the solver makes (prolog-builtins.inc)
.const PL_IN_COLLECT = 1                        // ... findall's collector
.const INT_MIN    = -4096
.const INT_MAX    = 4095

//  The header word of a compound: atom id in the low 10 bits, arity in the top 6.
.const HDR_ATM_MASK = $03ff
.const HDR_ARITY_SH = 10
