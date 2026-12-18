// ==========================================
//  edit-store-defs.inc -- the document store's constants and block layout
// ==========================================
//  Imported ahead of edit.inc's code: KickAssembler resolves a .const only
//  after its definition. The store itself is edit-store.inc.

.const ED_ZB          = $02          // 2: the store block (page-aligned kMalloc)
.const ED_ZT          = $04          // 2: store scratch pointer

.const REC_PER_FILE   = 1024
.const REC_FILE_SIZE  = REC_SIZE * REC_PER_FILE      // 41,984
.const MAX_RFILES     = 4
.const IDX_FILE_SIZE  = MAX_LINES * 2                // 8,192
.const ST_SLOTS       = 32
.const ST_PAGES       = 9
.const FS_DATA_REU    = $05D000      // file offset 0 in the REU

// the block: page 0 holds the tags and the state, then the slots and two buffers
.const SB_TAGLO   = $00              // 32: record number lo per slot
.const SB_TAGHI   = $20              // 32: record number hi per slot ($FF = empty)
.const SB_DIRTY   = $40              // 32: 1 = the slot differs from the REU
.const SB_GAP     = $60              // 2: the index gap's start (a line number)
.const SB_HW      = $62              // 2: records ever allocated (high-water)
.const SB_FREE    = $64              // 2: free-list head ($FFFF = none)
.const SB_RFN     = $66              // 1: record files created
.const SB_ROTOR   = $67              // 1: eviction rotor
.const SB_RECENT  = $68              // 4: the slots returned last, newest first
.const SB_MLINE   = $6C              // 2: the line edRecAddr resolved last
.const SB_MSLOT   = $6E              // 1: its slot ($FF = none)
.const SB_IDXB    = $70              // 3: the index file's REU address
.const SB_RECB    = $73              // 12: 4 x 3, the record files' REU addresses
.const SB_CLPB    = $7F              // 3: the clipboard file's REU address
.const SB_CLPCAP  = $82              // 2: the clipboard file's size (0 = none yet)
.const SB_CLPLEN  = $84              // 2: bytes on the clipboard (0 = empty)
.const SB_KARG    = $86              // 8: the caller's kArg block
.const SB_FREC    = $8E              // 5: kReuOpen record scratch
.const SB_NAME    = $93              // 6: a working file's name
.const SB_REC     = $99              // 2: the record number in hand
.const SB_ENT     = $9B              // 2: an index entry
.const SB_L       = $9D              // 2: target line
.const SB_S       = $9F              // 2: index source position
.const SB_T       = $A1              // 2: index destination position
.const SB_U       = $A3              // 2: index walk position
.const SB_N       = $A5              // 1: entries in one index move (1..128)
.const SB_GS      = $A6              // 2: gap size = MAX_LINES - N
.const SB_RO      = $A8              // 1: 1 = the caller may write the record
.const SB_DIR     = $A9              // 1: transfer direction (0 to C64, 1 to REU)
.const SB_DT      = $AA              // 2: transfer: room left in the bank
.const SB_DS      = $AC              // 2: transfer: the part past the bank
.const SB_TAG     = $AE              // 1: a working file's tag
.const SB_SIZE    = $AF              // 2: a working file's size
.const SB_CLWP    = $B1              // 2: clipboard write position
.const SB_CLRP    = $B3              // 2: clipboard read position
.const SB_NOLOAD  = $B5              // 1: 1 = stClaim (the slot's old contents are not read)
.const SB_SLOTS   = $100             // 32 x 41 = 1,312 bytes of slots
.const SB_XFER    = $700             // 256: index moves
.const SB_CLBUF   = $800             // 256: the clipboard stream

.assert "edit-store: the slots end below the index buffer", (SB_SLOTS + ST_SLOTS * REC_SIZE <= SB_XFER) ? 1 : 0, 1
.assert "edit-store: the buffers fit the block", (SB_CLBUF + 256 <= ST_PAGES * 256) ? 1 : 0, 1
.assert "edit-store: four record files hold MAX_LINES records", (REC_PER_FILE * MAX_RFILES >= MAX_LINES) ? 1 : 0, 1
.assert "edit-store: a record file fits the filesystem's 16-bit size", (REC_FILE_SIZE <= $FFFF) ? 1 : 0, 1
