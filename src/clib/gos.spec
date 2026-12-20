# gos.spec -- the C task's kernel bindings: one row per kernel entry.
#
# Read by tools/gen-clib.py, which writes src/clib/gos.s (the aliases) and
# src/clib/include/gordonos.h (the prototypes). Every `k*` in
# src/kernel/jumptable.inc needs a row: an entry cannot be forgotten, only
# declined on the record.
#
#   <name>  <shape>  <lib>  <C declaration | reason>
#
# alias    the entry takes at most one 8-bit argument and reads it from A, so
#          cc65's __fastcall__ rule puts the C argument straight where the
#          kernel looks and the binding is one absolute symbol: no wrapper.
# shim     anything else (X/Y arguments, more than one argument, or a kPtr /
#          kArg block): the wrapper of that name is in src/clib/shims.s. A shim
#          that takes an argument off the stack is __fastcall__, because that is
#          the convention in which the CALLEE pops: cc65 emits no cleanup for a
#          fastcall call, and the shim's `jsr popa` is the pop.
# unbound  no C signature yet -- the reason follows.
#
# <lib> is `-` for a resident entry or the LIB_* name the entry belongs to;
# gen-clib.py checks it against libJumpLo in src/main.asm.

# --- screen I/O ---
kClearScreen        alias  -  void __fastcall__ kClearScreen(void);
kPrintChar          alias  -  void __fastcall__ kPrintChar(unsigned char c);
kPrintString        shim   -  void kPrintString(const char *s);
kSetCursor          shim   -  void __fastcall__ kSetCursor(unsigned char col, unsigned char row);
kGetCursor          shim   -  unsigned int kGetCursor(void);
kNewline            alias  -  void __fastcall__ kNewline(void);
kScrollScreen       alias  -  void __fastcall__ kScrollScreen(void);
kScrollRegionDown   alias  -  void __fastcall__ kScrollRegionDown(void);
kEnableCursor       alias  -  void __fastcall__ kEnableCursor(void);
kDisableCursor      alias  -  void __fastcall__ kDisableCursor(void);
kBlinkReset         alias  -  void __fastcall__ kBlinkReset(void);
kGetCursorOn        alias  -  unsigned char __fastcall__ kGetCursorOn(void);
kCursorAddr         shim   -  const void *kCursorAddr(void);
kCsrBoth            alias  -  void __fastcall__ kCsrBoth(unsigned char on);
kSetCharShadow      alias  -  void __fastcall__ kSetCharShadow(unsigned char on);
kSetTextColor       alias  -  void __fastcall__ kSetTextColor(unsigned char colour);
kSetCursorColor     alias  LIB_SCREEN  void __fastcall__ kSetCursorColor(unsigned char colour);
kCharAt             shim   -  unsigned char __fastcall__ kCharAt(unsigned char col, unsigned char row);
kReadRow            shim   -  void __fastcall__ kReadRow(void *dest, unsigned char row);
kPrintCharAt        shim   -  void __fastcall__ kPrintCharAt(unsigned char c, unsigned char col, unsigned char row);
kPrintGlyph         shim   -  void kPrintGlyph(const unsigned char *glyph);
kPrintGlyphAt       shim   -  void __fastcall__ kPrintGlyphAt(unsigned char col, unsigned char row, const unsigned char *glyph);
kBlitChar           shim   -  void __fastcall__ kBlitChar(unsigned char c, unsigned char col, unsigned char row);
kBlitCharRev        shim   -  void __fastcall__ kBlitCharRev(unsigned char c, unsigned char col, unsigned char row);

# --- keyboard ---
kScanKeyboard       alias  -  unsigned char __fastcall__ kScanKeyboard(void);
kReadKey            alias  -  unsigned char __fastcall__ kReadKey(void);
kWaitKey            alias  -  unsigned char __fastcall__ kWaitKey(void);
kReadString         unbound - the buffer is in kPtr and the length in X; the line editor's screen codes are not ASCII

# --- string utilities (string.lib is lazy: naming one sets its libMask bit) ---
kStrlen             shim   LIB_STRING  unsigned char kStrlen(const char *s);
kStrcpy             shim   -  void __fastcall__ kStrcpy(char *src, char *dst);
kStrcmp             shim   -  unsigned char __fastcall__ kStrcmp(unsigned char mode, const char *a, const char *b);
kSkipSpaces         unbound - advances kPtr
kByteToHex          shim   -  void __fastcall__ kByteToHex(unsigned char v, char *dest);
kByteToDec          shim   -  unsigned char __fastcall__ kByteToDec(unsigned char v, char *dest);
kHexDigit           alias  LIB_STRING  unsigned char __fastcall__ kHexDigit(unsigned char c);
kNibbleToHex        alias  LIB_STRING  unsigned char __fastcall__ kNibbleToHex(unsigned char n);

# --- memory ---
kMalloc             shim   -  void *kMalloc(unsigned char pages);
kFree               shim   -  void kFree(void *p);
# the bitmap vocabulary: both names are the surface calls, already bound above
kAllocBitmap        unbound - another name for kAllocScreen: call kAllocScreen
kFreeBitmap         unbound - another name for kFreeScreen: call kFreeScreen

# --- math and random ---
kMul16              shim   -  unsigned __fastcall__ kMul16(unsigned a, unsigned b);
kDiv16              shim   -  unsigned __fastcall__ kDiv16(unsigned dividend, unsigned divisor);
kRandom             alias  -  unsigned char __fastcall__ kRandom(void);

# --- time (time.lib) ---
kGetTime            shim   -  void __fastcall__ kGetTime(unsigned char *t);
kSetTime            shim   -  void __fastcall__ kSetTime(const unsigned char *t);
kPrintTime          shim   LIB_TIME  void __fastcall__ kPrintTime(unsigned char col, unsigned char row);

# --- screen locking and task info ---
kLockScreen         alias  -  void __fastcall__ kLockScreen(void);
kUnlockScreen       alias  -  void __fastcall__ kUnlockScreen(void);
kGetTaskName        shim   -  const char *kGetTaskName(unsigned char slot);

# --- screen management ---
kAllocScreen        shim   -  unsigned char __fastcall__ kAllocScreen(unsigned char mode, unsigned char border, unsigned char bg0, unsigned char bg1, unsigned char bg2);
kFreeScreen         alias  -  void __fastcall__ kFreeScreen(void);
kSetScrollRegion    shim   -  unsigned char __fastcall__ kSetScrollRegion(unsigned char top, unsigned char bottom);
kGetScrollRegion    alias  LIB_SCREEN  unsigned int __fastcall__ kGetScrollRegion(void);
kSwitchView         shim   -  void kSwitchView(unsigned char slot);
kViewScreen         shim   LIB_SCREEN  void kViewScreen(unsigned char slot);
kShareScreen        shim   LIB_SCREEN  unsigned char kShareScreen(unsigned char slot);
kTakeScreenOwnership unbound - takes the source slot in X and has no return
kSetGfxMode         unbound - no C signature yet
kFillColorRam       unbound - no C signature yet
kSurfDisplayed      unbound - the answer is the carry, not a register

# --- REU DMA ---
kReuToC64           unbound - the transfer block is kPtr + kArg..kArg+4
kReuFromC64         unbound - the transfer block is kPtr + kArg..kArg+4
kReuFillC64         unbound - destination in kPtr, length in kArg
kReuFillReu         unbound - the whole block is kArg..kArg+4

# --- the REU filesystem (the read half is fsread.lib, the write half fswrite.lib) ---
kReuFormat          alias  LIB_FSWRITE  void __fastcall__ kReuFormat(void);
kReuDirEntry        unbound - the name comes back in a kPtr buffer
kReuSave            unbound - the name and the block are in kArg
kReuLoad            unbound - the destination is in kPtr, the name in kArg
kReuDelete          unbound - the name pointer is in kArg
kReuRename          unbound - both name pointers are in kArg
kReuCreate          unbound - name and size are in kArg
kReuOpen            unbound - the record buffer is in kPtr
kReuReadAt          unbound - the record, position and length are in kArg
kReuWriteAt         unbound - the record, position and length are in kArg
kReuDirPageDma      unbound - moves a directory page into the kernel's own buffer
kReuCmpName         unbound - compares two names through kPtr
kReuFindFile        unbound - returns a 24-bit offset, not a register
kReuDmaRange        unbound - streams a range of the REU filesystem

# --- tasks and the loader ---
kDynLoad            unbound - the file name is in kPtr, the args follow it
kDynFree            alias  -  void __fastcall__ kDynFree(unsigned char id);
kSyscall            unbound - the bindings replace it (SYS_* and the shims)
kLibHold            unbound - takes a library mask in A; no C signature yet

# --- the graphics binding (gfx.lib, eager) ---
kPlot               unbound - A = the pixel op, X/Y = coordinates; no C signature yet
kLine               unbound - four X/Y arguments and a colour in kArg
kBox                unbound - no C signature yet
kFillBox            unbound - no C signature yet
kCircle             unbound - no C signature yet
kEllipse            unbound - no C signature yet
kFloodFill          unbound - no C signature yet
kGetPixel           unbound - no C signature yet
kClearBitmap        unbound - takes kArg; no C signature yet
kSetGfxColor        unbound - no C signature yet
kGfxChar            unbound - no C signature yet
kGfxString          unbound - no C signature yet
kFillMatrix         unbound - fills the whole matrix; no C signature yet

# --- sprites (sprite.lib, eager) ---
kSpriteSheet        unbound - the sheet name is in kPtr
kSpriteFrame        unbound - the frame is in X
kSpritePos          unbound - the x high bit is the carry
kSpriteCollide      unbound - two answers, one in A and one in X
kSpriteReg          unbound - a raw shadow offset

# --- the virtual-sprite multiplexer (sprmult.lib, eager) ---
kSpriteVPos         unbound - no C signature yet
kSpriteVLook        unbound - no C signature yet
kSpriteVHide        unbound - no C signature yet
kSpriteVUpdate      unbound - takes a task hook address
kSpriteVOff         unbound - no C signature yet

# --- mouse, joystick, sound, channels, overlays, float ---
kMouseCall          unbound - the opcode and its results are the kArg block
kJoyCall            unbound - the port is the opcode; no C signature yet
kSidPlay            unbound - mode in A, the block in kPtr and kArg
kSidHush            alias  LIB_SID  void __fastcall__ kSidHush(void);
kIpcPost            unbound - the channel is in X and the byte in A
kIpcPick            unbound - the channel is in X and the answer the carry
kOvInit             unbound - the control block is in X/Y
kOvChange           unbound - the control block is in X/Y
kFpCall            unbound - a five-byte float value; the fp.lib bindings come with float support
