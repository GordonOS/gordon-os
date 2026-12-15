// ==========================================
//  prolog-data.inc -- the interpreter's memory map
// ==========================================
//  All of the interpreter's memory is ONE kMalloc block of 64 pages (the per-slot
//  cap), divided into the regions below. Every size is a constant and the asserts at
//  the end are the guard: the regions must fill the block exactly, the heap's cell
//  count must match its bitmap's bits, and a cell index must fit a REF's 13 bits.
//
//  Region order (fixed from the first version):
//    atom offsets      256 atoms x 2 B: offset into the atom name pool
//    atom names        the name pool: NUL-terminated screen-code records
//    heap              the cells (2 B each), bump-allocated from the bottom
//    heap bitmap       1 bit per heap cell: 1 = in use (live, or allocated and not swept)
//    trail             512 entries x 2 B: the cell indices a bind wrote
//    environment       continuations
//    choice points     trail mark, heap mark, gcGen, clause cursor, environment
//    scratch           the scalars, the collector's mark stack, the parser, the line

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
.const PL_SCRATCH_OFF = PL_CHOICE_OFF + PL_CHOICE_SIZE
.const PL_SCRATCH_SIZE = 1472
.const PL_END_OFF     = PL_SCRATCH_OFF + PL_SCRATCH_SIZE

//  The block itself: kMalloc is page-granular and the block is the per-slot cap.
.const PL_BLOCK_PAGES = 64
.const PL_BLOCK_BYTES = PL_BLOCK_PAGES * 256

.assert "prolog: the block is the 64-page per-slot kMalloc cap", (PL_BLOCK_BYTES == 16384) ? 1 : 0, 1
.assert "prolog: the regions fill the block exactly", (PL_END_OFF == PL_BLOCK_BYTES) ? 1 : 0, 1
.assert "prolog: the heap bitmap holds one bit per cell", (PL_BITMAP_SIZE * 8 == PL_HEAP_CELLS) ? 1 : 0, 1
.assert "prolog: a cell index fits a REF's 13 bits", (PL_HEAP_CELLS <= 8192) ? 1 : 0, 1
.assert "prolog: an atom id fits the header word's 10 bits", (PL_MAX_ATOMS <= 1024) ? 1 : 0, 1
.assert "prolog: the heap base is page-aligned", ((PL_HEAP_OFF & $ff) == 0) ? 1 : 0, 1
.assert "prolog: the bitmap base is page-aligned", ((PL_BITMAP_OFF & $ff) == 0) ? 1 : 0, 1

// --- scratch scalars (the first bytes of the scratch region) ---------------
.const PL_S_ATOMCOUNT = PL_SCRATCH_OFF + 0      // 1: atoms interned so far
.const PL_S_NAMETOP   = PL_SCRATCH_OFF + 1      // 2: the atom-name pool bump pointer
.const PL_S_GCGEN     = PL_SCRATCH_OFF + 3      // 1: the collector's generation
.const PL_S_HOLES     = PL_SCRATCH_OFF + 4      // 1: holes the last GC left (0 = none)
.const PL_S_HEXBUF    = PL_SCRATCH_OFF + 5      // 3: two hex digits and a NUL
.const PL_S_UNIFYN    = PL_SCRATCH_OFF + 8      // 1: the unify work list's depth
.const PL_S_UMARK     = PL_SCRATCH_OFF + 9      // 2: the trail mark a unify started at
.const PL_S_UAIDX     = PL_SCRATCH_OFF + 11     // 2: a cell index held by the selftest
.const PL_S_UBIDX     = PL_SCRATCH_OFF + 13     // 2: unify's cursor over b's arguments
.const PL_S_UARITY    = PL_SCRATCH_OFF + 15     // 1: unify's argument count
.const PL_S_UNIFY     = PL_SCRATCH_OFF + 16     // 4 x 64 = 256 B: the pairs still to unify
.const PL_S_UNIFY_MAX = 64
.const PL_S_STW       = PL_SCRATCH_OFF + 272    // 2: the selftest's variable cell index
.const PL_S_STW2      = PL_SCRATCH_OFF + 274    // 2: a value the selftest keeps across a call
.const PL_S_FONTOUR   = PL_SCRATCH_OFF + 276    // 3: prolog.fnt's record, what we install
.const PL_S_FONTREST  = PL_SCRATCH_OFF + 279    // 3: the record put back at exit
.const PL_S_FONTON    = PL_SCRATCH_OFF + 282    // 1: 1 = prolog.fnt is installed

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
.const PL_ZP_END   = PL_ZP_BASE+30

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
