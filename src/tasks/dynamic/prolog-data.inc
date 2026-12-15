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

//  The clause database is its own kMalloc block (the task heap holds up to 8 blocks,
//  MAX_MALLOC_PAGES pages in all): 32 bucket heads, then predicate records of 8 bytes.
//  A record's offset is from the block's base; $FFFF ends a bucket chain, and a record
//  whose key is $FF is free.
.const PL_DB_PAGES    = 3                       // the database block: 768 B
.const PL_DB_BYTES    = PL_DB_PAGES * 256
.const PL_DB_BUCKETS  = 32
.const PL_DB_BKT_SIZE = PL_DB_BUCKETS * 2
.const PL_DB_REC_SIZE = 8
.const PL_DB_RECS     = (PL_DB_BYTES - PL_DB_BKT_SIZE) / PL_DB_REC_SIZE
.const PL_DB_REC_OFF  = PL_DB_BKT_SIZE
.const PL_DB_FILL     = PL_DB_BYTES

//  a record
.const PL_DR_KEY      = 0                       // 1: the functor's atom id ($FF = free)
.const PL_DR_ARITY    = 1                       // 1: its arity
.const PL_DR_CLAUSES  = 2                       // 2: the clause list's cell value (0 = none)
.const PL_DR_NEXT     = 4                       // 2: the next record's offset ($FFFF = end)

//  The block itself: kMalloc is page-granular, so the block is the regions rounded up
//  to whole pages. The scratch is NOT here: it is a label in the task's image (below),
//  so an access to it is an ordinary absolute lda/sta the loader relocates.
.const PL_END_OFF     = PL_CHOICE_OFF + PL_CHOICE_SIZE

.const PL_BLOCK_PAGES = (PL_END_OFF + 255) / 256
.const PL_BLOCK_BYTES = PL_BLOCK_PAGES * 256

.assert "prolog: the block holds every region", (PL_END_OFF <= PL_BLOCK_BYTES) ? 1 : 0, 1
.assert "prolog: the database block is whole pages", (PL_DB_FILL == PL_DB_BYTES) ? 1 : 0, 1
.assert "prolog: the database block fits the per-owner kMalloc cap with the main one",
        (PL_BLOCK_PAGES + PL_DB_PAGES <= 64) ? 1 : 0, 1
.assert "prolog: the block fits the 64-page per-slot kMalloc cap", (PL_BLOCK_PAGES <= 64) ? 1 : 0, 1
.assert "prolog: the heap bitmap holds one bit per cell", (PL_BITMAP_SIZE * 8 == PL_HEAP_CELLS) ? 1 : 0, 1
.assert "prolog: a cell index fits a REF's 13 bits", (PL_HEAP_CELLS <= 8192) ? 1 : 0, 1
.assert "prolog: an atom id fits the header word's 10 bits", (PL_MAX_ATOMS <= 1024) ? 1 : 0, 1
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
.label plzPtr2     = PL_ZP_BASE+18     // 2: scratch pointer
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
.label PL_S_STW = PL_ZP_BASE+39 // 2: the selftest's variable cell index
.label PL_S_DBCUR = PL_ZP_BASE+41 // 2: the clause list node being examined
.label PL_S_WID = PL_ZP_BASE+43 // 1: the atom id being written
.label PL_S_CPYVAL = PL_ZP_BASE+44 // 2: a value held over a call
.label PL_S_TV2 = PL_ZP_BASE+46 // 2: a number's high word
.label PL_S_PMAX = PL_ZP_BASE+48 // 1: the parser's max precedence (x10)
.label PL_S_DBREC = PL_ZP_BASE+49 // 2: a record's address
.label PL_S_OPAT = PL_ZP_BASE+51 // 1: the operator atom held over a parse
.label PL_S_CPYDST = PL_ZP_BASE+52 // 2: the copy's header cell index
.label PL_S_PR2 = PL_ZP_BASE+54 // 2: ... and a second
.label PL_S_SDEPTH = PL_ZP_BASE+56 // 1: the parser's nesting depth
.label PL_S_WI = PL_ZP_BASE+57 // 1: the argument index
.label PL_S_WNUM = PL_ZP_BASE+58 // 4: the 32-bit value being printed
.label PL_S_WP = PL_ZP_BASE+62 // 1: the operator precedence (x10)
.label PL_S_ARGC = PL_ZP_BASE+63 // 1: the arity or the element count being built
.label PL_S_ATOMCOUNT = PL_ZP_BASE+64 // 1: atoms interned so far
.label PL_S_CPYSRC = PL_ZP_BASE+65 // 2: the source header's cell index
.label PL_S_CPYI = PL_ZP_BASE+67 // 1: the argument index
.label PL_S_DBATOM = PL_ZP_BASE+68 // 1: the atom id a lookup is for
.label PL_S_DBB2 = PL_ZP_BASE+69 // 2: ... and the head-only form's body target
.label PL_S_OPEXP = PL_ZP_BASE+71 // 1: 1 = a term ended, so an operator comes next
.label PL_S_DBHEAD = PL_ZP_BASE+72 // 2: its head
.label PL_S_WCELL = PL_ZP_BASE+74 // 2: a cell value held over calls
.label PL_S_ARGSP = PL_ZP_BASE+76 // 2: the next free argument
.label PL_S_ATOM_NIL = PL_ZP_BASE+78 // 1: []
.label PL_S_DBMARK = PL_ZP_BASE+79 // 2: the trail mark a candidate's unify started at
.label PL_S_NAMETOP = PL_ZP_BASE+81 // 2: the atom-name pool bump pointer
.label PL_S_DBLINK = PL_ZP_BASE+83 // 2: the cell index a node is linked into
.label PL_S_WSP = PL_ZP_BASE+85 // 2: the next free item
.label PL_S_ATOM_COMMA = PL_ZP_BASE+87 // 1: ','
.label PL_S_CPYN = PL_ZP_BASE+88 // 1: the pairs on the copy work list
.label PL_S_DBARITY = PL_ZP_BASE+89 // 1: ... and its arity
.label PL_S_DBISRULE = PL_ZP_BASE+90 // 1: 1 = the clause term was (Head :- Body)
.label PL_S_STW2 = PL_ZP_BASE+91 // 2: a value the selftest keeps across a call
.label PL_S_UNIFYN = PL_ZP_BASE+93 // 1: the unify work list's depth
.label PL_S_DBBODY2 = PL_ZP_BASE+94 // 2: clause/2's second argument
.label PL_S_DBPREV = PL_ZP_BASE+96 // 2: the previous node's tail cell ($FFFF = the head)
.label PL_S_ATOM_DOT = PL_ZP_BASE+98 // 1: '.', the list functor
.label PL_S_CPYVN = PL_ZP_BASE+99 // 1: the variables copied so far
.label PL_S_DBNODE = PL_ZP_BASE+100 // 2: a new clause list node's value
.label PL_S_VLOOP = PL_ZP_BASE+102 // 1: the variable table scan index
.label PL_S_WAR = PL_ZP_BASE+103 // 1: the arity
.label PL_S_WIA = PL_ZP_BASE+104 // 1: ... its a byte
.label PL_S_WN = PL_ZP_BASE+105 // 1: the items on the stack
.label PL_S_WT = PL_ZP_BASE+106 // 1: the operator type
.label PL_S_WVN = PL_ZP_BASE+107 // 1: how many
.label PL_S_ARGHDR = PL_ZP_BASE+108 // 2: a cell index held while the cells are built
.label PL_S_ARGID = PL_ZP_BASE+110 // 1: the compound's functor atom id
.label PL_S_DBATEND = PL_ZP_BASE+111 // 1: 1 = asserta, 0 = assertz
.label PL_S_DBN = PL_ZP_BASE+112 // 2: a clause count
.label PL_S_DBREST = PL_ZP_BASE+114 // 2: the rest of a clause list being linked
.label PL_S_HAVETOK = PL_ZP_BASE+116 // 1: 1 = the token is cached
.label PL_S_TL = PL_ZP_BASE+117 // 1: a variable name's length
.label PL_S_VN = PL_ZP_BASE+118 // 1: the variables seen in this term
.label PL_S_WCNT = PL_ZP_BASE+119 // 1: the decimal digit counter
.label PL_S_WIB = PL_ZP_BASE+120 // 1: ... its b byte
.label PL_S_WIC = PL_ZP_BASE+121 // 1: ... its c byte
.label PL_S_WLEAD = PL_ZP_BASE+122 // 1: 1 = a digit has been printed
.label PL_S_WHDR = PL_ZP_BASE+123 // 2: the compound's header cell index
.label PL_S_FONTOUR = PL_ZP_BASE+125 // 3: prolog.fnt's record, what we install
.label PL_S_CPYOLD = PL_ZP_BASE+128 // 2: a variable's original cell index
.label PL_S_DBCOPY = PL_ZP_BASE+130 // 2: a renamed clause (a GC root)
.label PL_S_FONTON = PL_ZP_BASE+132 // 1: 1 = prolog.fnt is installed
.label PL_S_FONTREST = PL_ZP_BASE+133 // 3: the record put back at exit
.label PL_S_PLINE = PL_ZP_BASE+136 // 1: the line number, for an error
.label PL_S_UAIDX = PL_ZP_BASE+137 // 2: a cell index held by the selftest
.label PL_S_UARITY = PL_ZP_BASE+139 // 1: unify's argument count
.label PL_S_UBIDX = PL_ZP_BASE+140 // 2: unify's cursor over b's arguments
.label PL_S_WIK = PL_ZP_BASE+142 // 1: the popped item's kind
.label PL_S_WMAX = PL_ZP_BASE+143 // 1: the context precedence (x10)
.label PL_S_WQ = PL_ZP_BASE+144 // 4: the digit subtraction's result
.label PL_S_CPYAR = PL_ZP_BASE+148 // 1: the arity of the pair being copied
.label PL_S_CPYTOP = PL_ZP_BASE+149 // 2: the top-level copy (a GC root)
.label PL_S_DBCL = PL_ZP_BASE+151 // 2: the clause term held over allocations (a GC root)
.label PL_S_ROOT = PL_ZP_BASE+153 // 2: the parsed term (a GC root)
.label PL_S_UMARK = PL_ZP_BASE+155 // 2: the trail mark a unify started at
.label PL_S_NAME = PL_ZP_BASE+157 // 16: the atom or variable name read
.label PL_S_ATOM_IF = PL_ZP_BASE+173 // 1: ':-', the clause functor
.label PL_S_ATOM_NOT = PL_ZP_BASE+174 // 1: \+
.label PL_S_ATOM_NOTA = PL_ZP_BASE+175 // 1: not, the alias of \+
.label PL_S_ATOM_TRUE = PL_ZP_BASE+176 // 1: true, a fact's body
.label PL_S_GCGEN = PL_ZP_BASE+177 // 1: the collector's generation
.label PL_S_HOLES = PL_ZP_BASE+178 // 1: holes the last GC left (0 = none)
.label PL_S_HEXBUF = PL_ZP_BASE+179 // 3: two hex digits and a NUL
.label PL_S_PMAXSTK = PL_ZP_BASE+182 // 48: one max precedence per level
.label PL_S_DBMODE = PL_ZP_BASE+230 // 1: 1 = the clause match must unify the body too
.const PL_ZP_USED = 231                   // the bytes the slots above take from the window

//  the caps of the arrays and stacks
.const PL_S_UNIFY_MAX = 64
.const PL_S_NAME_MAX  = 15
.const PL_S_SDMAX     = 48
.const PL_S_VARMAX    = 8
.const PL_S_WVARMAX   = 8
.const PL_S_WSTKN     = 64
.const PL_S_ARGMAX    = 32

// --- the scratch: the arrays that stay in the task image ---------------------
//  plScratch is a label (prolog.inc reserves the bytes); these are the stacks and
//  work lists, too big for the window.

.label PL_S_CPYMAP = plScratch + 0 // 64: 16 x 4 the variable map [old lo, hi, new lo, hi]
.label PL_S_CPYW = plScratch + 64 // 64: 16 x 4 the copy work list [src lo, hi, dst lo, hi]
.label PL_S_WVAR = plScratch + 128 // 16: 8 x 2, the variable cells named so far
.label PL_S_CLHSSTK = plScratch + 144 // 96: 48 x 2, a ',' chain's left side per level
.label PL_S_ARGSTK = plScratch + 240 // 64: 32 x 2, the argument values
.label PL_S_SFRAME = plScratch + 304 // 192: 48 frames x 4 [pmax, op atom, lhs lo, lhs hi]
.label PL_S_UNIFY = plScratch + 496 // 256: 64 pairs x 4 [plzV, plzW] still to unify
.label PL_S_VAR = plScratch + 752 // 144: 8 entries x 18 [name 16, idx lo, idx hi]
.label PL_S_WSTK = plScratch + 896 // 256: 64 items x 4 [kind, a, b, c]
.label PL_S_CPYP = plScratch + 1152 // 2: a compound copy's source header index
.label PL_S_CPYQ = plScratch + 1154 // 2: ... and its copy's
.const PL_SCRATCH_USED = 1156                   // the offsets the slots above take up
.label PL_S_USED  = plScratch + PL_SCRATCH_USED
.const PL_SCRATCH_SIZE = 1156                   // the bytes prolog.inc reserves at plScratch

.assert "prolog: the reserved scratch bytes cover every slot", (PL_SCRATCH_USED <= PL_SCRATCH_SIZE) ? 1 : 0, 1
.assert "prolog: the declared zp window holds every slot laid out in it", (PL_ZP_USED <= PL_ZP_LEN) ? 1 : 0, 1
.assert "prolog: the zp window stays clear of the kernel's own bytes", (PL_ZP_BASE + PL_ZP_LEN <= $f0) ? 1 : 0, 1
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
