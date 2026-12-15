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
//    heap bitmap       1 bit per heap cell: 1 = in use (live, or allocated and not swept)
//    trail             512 entries x 2 B: the cell indices a bind wrote
//    environment       continuations
//    choice points     trail mark, heap mark, gcGen, clause cursor, environment
//
//  The scratch, in the image: the scalars, the unify work list, the collector's mark
//  stack, the interpreter's font record, the reader's and the writer's state.

.const PL_ATOM_IDS    = 256                     // the offset table's entries
.const PL_MAX_ATOMS   = 255                     // the count is one byte: ids 0..254

.const PL_ATOM_OFF    = 0                       // 512 B: 256 offsets
.const PL_ATOM_SIZE   = PL_ATOM_IDS * 2
.const PL_ATOM_NAME   = PL_ATOM_OFF + PL_ATOM_SIZE
.const PL_ATOM_NAMESZ = 1536                    // the name pool
.const PL_HEAP_OFF    = PL_ATOM_NAME + PL_ATOM_NAMESZ
.const PL_HEAP_SIZE   = 9216                    // 4,608 cells
.const PL_HEAP_CELLS  = PL_HEAP_SIZE / 2
.const PL_BITMAP_OFF  = PL_HEAP_OFF + PL_HEAP_SIZE
.const PL_BITMAP_SIZE = PL_HEAP_CELLS / 8
.const PL_TRAIL_OFF   = PL_BITMAP_OFF + PL_BITMAP_SIZE
.const PL_TRAIL_SIZE  = 1024
.const PL_ENV_OFF     = PL_TRAIL_OFF + PL_TRAIL_SIZE
.const PL_ENV_SIZE    = 1024
.const PL_CHOICE_OFF  = PL_ENV_OFF + PL_ENV_SIZE
.const PL_CHOICE_SIZE = 1024
.const PL_END_OFF     = PL_CHOICE_OFF + PL_CHOICE_SIZE

//  The block itself: kMalloc is page-granular, so the block is the regions rounded up
//  to whole pages. The scratch is NOT here: it is a label in the task's image (below),
//  so an access to it is an ordinary absolute lda/sta the loader relocates.
.const PL_BLOCK_PAGES = (PL_END_OFF + 255) / 256
.const PL_BLOCK_BYTES = PL_BLOCK_PAGES * 256

.assert "prolog: the block holds every region", (PL_END_OFF <= PL_BLOCK_BYTES) ? 1 : 0, 1
.assert "prolog: the block fits the 64-page per-slot kMalloc cap", (PL_BLOCK_PAGES <= 64) ? 1 : 0, 1
.assert "prolog: the heap bitmap holds one bit per cell", (PL_BITMAP_SIZE * 8 == PL_HEAP_CELLS) ? 1 : 0, 1
.assert "prolog: a cell index fits a REF's 13 bits", (PL_HEAP_CELLS <= 8192) ? 1 : 0, 1
.assert "prolog: an atom id fits the header word's 10 bits", (PL_MAX_ATOMS <= 1024) ? 1 : 0, 1
.assert "prolog: the heap base is page-aligned", ((PL_HEAP_OFF & $ff) == 0) ? 1 : 0, 1
.assert "prolog: the bitmap base is page-aligned", ((PL_BITMAP_OFF & $ff) == 0) ? 1 : 0, 1

// --- the scratch: a static area in the task image ----------------------------
//  plScratch is a label (prolog.inc reserves the bytes), so every PL_S_ slot is an
//  absolute address the assembler resolves and the loader relocates.
.label PL_S_ATOMCOUNT = plScratch + 0 // 1: atoms interned so far
.label PL_S_NAMETOP = plScratch + 1 // 2: the atom-name pool bump pointer
.label PL_S_GCGEN = plScratch + 3 // 1: the collector's generation
.label PL_S_HOLES = plScratch + 4 // 1: holes the last GC left (0 = none)
.label PL_S_HEXBUF = plScratch + 5 // 3: two hex digits and a NUL
.label PL_S_UNIFYN = plScratch + 8 // 1: the unify work list's depth
.label PL_S_UMARK = plScratch + 9 // 2: the trail mark a unify started at
.label PL_S_UAIDX = plScratch + 11 // 2: a cell index held by the selftest
.label PL_S_UBIDX = plScratch + 13 // 2: unify's cursor over b's arguments
.label PL_S_UARITY = plScratch + 15 // 1: unify's argument count
.label PL_S_UNIFY = plScratch + 16 // 256: 64 pairs x 4 [plzV, plzW] still to unify
.const PL_S_UNIFY_MAX = 64
.label PL_S_STW = plScratch + 272 // 2: the selftest's variable cell index
.label PL_S_STW2 = plScratch + 274 // 2: a value the selftest keeps across a call
.label PL_S_FONTOUR = plScratch + 276 // 3: prolog.fnt's record, what we install
.label PL_S_FONTREST = plScratch + 279 // 3: the record put back at exit
.label PL_S_FONTON = plScratch + 282 // 1: 1 = prolog.fnt is installed

//  the reader's state
.label PL_S_TT = plScratch + 283 // 1: the current token's type
.label PL_S_TV = plScratch + 284 // 2: its value (atom id, var name ptr, n lo)
.label PL_S_TV2 = plScratch + 286 // 2: a number's high word
.label PL_S_TL = plScratch + 288 // 1: a variable name's length
.label PL_S_HAVETOK = plScratch + 289 // 1: 1 = the token is cached
.label PL_S_PMAX = plScratch + 290 // 1: the parser's max precedence (x10)
.label PL_S_SDEPTH = plScratch + 291 // 1: the parser's nesting depth
//  (the reader's input pointer is plzLP, zero page, so it can be read through (zp),y)
.label PL_S_PLINE = plScratch + 292 // 1: the line number, for an error
.label PL_S_VN = plScratch + 293 // 1: the variables seen in this term
.label PL_S_NAME = plScratch + 294 // 16: the atom or variable name read
.const PL_S_NAME_MAX = 15
//  the parser's frame stack: 48 frames of 4 bytes. A level costs a 2-byte jsr return
//  on the task stack, so the whole stack is 96 B of the 256; 48 is more nesting than a
//  127-character line can name, so the cap is a guard, not a limit a line reaches.
.label PL_S_SFRAME = plScratch + 310 // 192: 48 frames x 4 [pmax, op atom, lhs lo, lhs hi]
.const PL_S_SDMAX   = 48
.label PL_S_VAR = plScratch + 502 // 144: 8 entries x 18 [name 16, idx lo, idx hi]
.const PL_S_VARMAX  = 8

//  the writer's state
.label PL_S_WVAR = plScratch + 646 // 16: 8 x 2, the variable cells named so far
.label PL_S_WVN = plScratch + 662 // 1: how many
.label PL_S_WMAX = plScratch + 663 // 1: the context precedence (x10)
.const PL_S_WVARMAX = 8

//  the pre-interned atoms (ids filled at start)
.label PL_S_ATOM_DOT = plScratch + 664 // 1: '.', the list functor
.label PL_S_ATOM_NIL = plScratch + 665 // 1: []
.label PL_S_ATOM_NOT = plScratch + 666 // 1: \+
.label PL_S_ATOM_NOTA = plScratch + 667 // 1: not, the alias of \+
.label PL_S_ATOM_COMMA = plScratch + 668 // 1: ','
.label PL_S_PR1 = plScratch + 669 // 2: reader scratch (clobbered by any call)
.label PL_S_PR2 = plScratch + 671 // 2: ... and a second
.label PL_S_OPAT = plScratch + 673 // 1: the operator atom held over a parse
.label PL_S_VLOOP = plScratch + 674 // 1: the variable table scan index

//  the writer's work stack (PL_S_WSTK, 64 items of 4 bytes) and its locals
.label PL_S_WSTK = plScratch + 675 // 256: 64 items x 4 [kind, a, b, c]
.const PL_S_WSTKN    = 64
.label PL_S_WSP = plScratch + 931 // 2: the next free item
.label PL_S_WN = plScratch + 933 // 1: the items on the stack
.label PL_S_WIK = plScratch + 934 // 1: the popped item's kind
.label PL_S_WIA = plScratch + 935 // 1: ... its a byte
.label PL_S_WIB = plScratch + 936 // 1: ... its b byte
.label PL_S_WIC = plScratch + 937 // 1: ... its c byte
.label PL_S_WNUM = plScratch + 938 // 4: the 32-bit value being printed
.label PL_S_WQ = plScratch + 942 // 4: the digit subtraction's result
.label PL_S_WID = plScratch + 946 // 1: the atom id being written
.label PL_S_WAR = plScratch + 947 // 1: the arity
.label PL_S_WP = plScratch + 948 // 1: the operator precedence (x10)
.label PL_S_WT = plScratch + 949 // 1: the operator type
.label PL_S_WHDR = plScratch + 950 // 2: the compound's header cell index
.label PL_S_WCELL = plScratch + 952 // 2: a cell value held over calls
.label PL_S_WI = plScratch + 954 // 1: the argument index
.label PL_S_WCNT = plScratch + 955 // 1: the decimal digit counter
.label PL_S_WLEAD = plScratch + 956 // 1: 1 = a digit has been printed
.label PL_S_ROOT = plScratch + 957 // 2: the parsed term (a GC root)
.label PL_S_OPEXP = plScratch + 959 // 1: 1 = a term ended, so an operator comes next

//  the argument stack: a functor's argument values and a list's elements. A nested
//  term pushes on top of the outer one's and pops only its own, so the values share
//  one stack while the counts for each level live on the task stack.
.label PL_S_ARGSTK = plScratch + 960 // 64: 32 x 2, the argument values
.const PL_S_ARGMAX = 32
.label PL_S_ARGSP = plScratch + 1024 // 2: the next free argument
.label PL_S_ARGC = plScratch + 1026 // 1: the arity or the element count being built
.label PL_S_ARGID = plScratch + 1027 // 1: the compound's functor atom id
.label PL_S_ARGHDR = plScratch + 1028 // 2: a cell index held while the cells are built
//  the max precedence of each parse level, so a nested call leaves its caller's
.label PL_S_PMAXSTK = plScratch + 1030 // 48: one max precedence per level
.label PL_S_CLHSSTK = plScratch + 1078 // 96: 48 x 2, a ',' chain's left side per level
.const PL_SCRATCH_USED = 1174                   // the offsets the slots above take up
.label PL_S_USED  = plScratch + PL_SCRATCH_USED
.const PL_SCRATCH_SIZE = 1174                   // the bytes prolog.inc reserves at plScratch

.assert "prolog: the reserved scratch bytes cover every slot", (PL_SCRATCH_USED <= PL_SCRATCH_SIZE) ? 1 : 0, 1

// --- the zero page window: the hot pointers --------------------------------
.label plzBlock    = PL_ZP_BASE+0      // 2: the kMalloc block base (page-aligned)
.label plzHeapTop  = PL_ZP_BASE+2      // 2: the bump pointer, the next free cell
.label plzHeapBase = PL_ZP_BASE+4      // 2: the heap's first cell
.label plzHeapLim  = PL_ZP_BASE+6      // 2: one past the heap's last cell
.label plzBits     = PL_ZP_BASE+8      // 2: the live bitmap
.label plzV        = PL_ZP_BASE+10     // 2: a cell value (lo, hi)
.label plzW        = PL_ZP_BASE+12     // 2: a second cell value
.label plzIdx      = PL_ZP_BASE+14     // 2: a heap cell index
.const plzPtr      = PL_ZP_BASE+16     // 2: scratch pointer, the one read through (zp),y
.label plzPtr2     = PL_ZP_BASE+18     // 2: scratch pointer
.label plzTmpW     = PL_ZP_BASE+20     // 2: scratch word
.label plzId       = PL_ZP_BASE+22     // 1: an atom id
.label plzSlot     = PL_ZP_BASE+23     // 1: our task slot (SYS_GETTID)
.label plzTmp      = PL_ZP_BASE+24     // 1: scratch byte
.label plzTmp2     = PL_ZP_BASE+25     // 1: scratch byte
.const plzTrail    = PL_ZP_BASE+26     // 2: the trail's next free entry
.const plzTrailLim = PL_ZP_BASE+28     // 2: one past the trail's last byte
.const plzLP       = PL_ZP_BASE+30      // 2: the reader's input pointer (read through (zp),y)
.const PL_ZP_END   = PL_ZP_BASE+32

//  The trail's mark rule: an entry is one cell index (2 bytes) of a cell a bind
//  overwrote; undoing writes REF self back.
.const PL_TRAIL_ENTRY = 2

// --- the cell: a 3-bit tag and a 13-bit payload -----------------------------
.const TAG_MASK   = $e000
.const PAY_MASK   = $1fff
.const TAG_REF    = $0000
.const TAG_STR    = $2000
.const TAG_ATM    = $4000
.const TAG_INT    = $6000
.const TAG_LONG   = $8000
.const INT_MIN    = -4096
.const INT_MAX    = 4095

//  The header word of a compound: atom id in the low 10 bits, arity in the top 6.
.const HDR_ATM_MASK = $03ff
.const HDR_ARITY_SH = 10
