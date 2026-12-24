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
kGetCursorOn        shim   -  unsigned char __fastcall__ kGetCursorOn(void);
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
kScanKeyboard       shim   -  unsigned char __fastcall__ kScanKeyboard(void);
kReadKey            shim   -  unsigned char __fastcall__ kReadKey(void);
kWaitKey            shim   -  unsigned char __fastcall__ kWaitKey(void);
kReadString         shim   LIB_STRING int __fastcall__ kReadString(char *buf, unsigned char maxLen); /* 0..maxLen chars, or -(request code); buf is converted to ASCII */

# --- string utilities (string.lib is lazy: naming one sets its libMask bit) ---
kStrlen             shim   LIB_STRING  unsigned char kStrlen(const char *s);
kStrcpy             shim   -  void __fastcall__ kStrcpy(char *src, char *dst);
kStrcmp             shim   -  unsigned char __fastcall__ kStrcmp(unsigned char mode, const char *a, const char *b);
kSkipSpaces         shim   LIB_STRING const char *kSkipSpaces(const char *s);
kByteToHex          shim   -  void __fastcall__ kByteToHex(unsigned char v, char *dest);
kByteToDec          shim   -  unsigned char __fastcall__ kByteToDec(unsigned char v, char *dest);
kHexDigit           shim   LIB_STRING  unsigned char __fastcall__ kHexDigit(unsigned char c);
kNibbleToHex        shim   LIB_STRING  unsigned char __fastcall__ kNibbleToHex(unsigned char n);

# --- memory ---
kMalloc             shim   -  void *kMalloc(unsigned char pages);
kFree               shim   -  void kFree(void *p);
# the bitmap vocabulary: both names are the surface calls, already bound above
kAllocBitmap        shim   -  unsigned char __fastcall__ kAllocBitmap(unsigned char mode, unsigned char border, unsigned char bg0, unsigned char bg1, unsigned char bg2);
kFreeBitmap         alias  -  void __fastcall__ kFreeBitmap(void);

# --- math and random ---
kMul16              shim   -  unsigned __fastcall__ kMul16(unsigned a, unsigned b);
kDiv16              shim   -  unsigned __fastcall__ kDiv16(unsigned dividend, unsigned divisor);
kRandom             shim   -  unsigned char __fastcall__ kRandom(void);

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
kTakeScreenOwnership shim LIB_SCREEN unsigned char kTakeScreenOwnership(unsigned char slot); /* 0 ok, 1 no owned screen */
kSetGfxMode         shim   -  unsigned char __fastcall__ kSetGfxMode(unsigned char mode); /* 0 ok, 1 rejected */
kFillColorRam       alias  -  void __fastcall__ kFillColorRam(unsigned char colour);
kSurfDisplayed      shim   -  unsigned char kSurfDisplayed(unsigned char slot); /* 1 displayed, 0 background */

# --- REU DMA ---
kReuToC64           shim   -  void __fastcall__ kReuToC64(void *dest, unsigned reuAddr, unsigned char reuBank, unsigned len);
kReuFromC64         shim   -  void __fastcall__ kReuFromC64(const void *src, unsigned reuAddr, unsigned char reuBank, unsigned len);
kReuFillC64         shim   -  void __fastcall__ kReuFillC64(void *dest, unsigned char value, unsigned len);
kReuFillReu         shim   -  void __fastcall__ kReuFillReu(unsigned reuAddr, unsigned char reuBank, unsigned char value, unsigned len);

# --- the REU filesystem (the read half is fsread.lib, the write half fswrite.lib) ---
# A name argument is an ASCII C string; the shim converts it to the kernel's
# screen-code buffer and reports the kernel error code in gos_err on failure.
kReuFormat          alias  LIB_FSWRITE  void __fastcall__ kReuFormat(void);
kReuDirEntry        shim   LIB_FSREAD  unsigned char __fastcall__ kReuDirEntry(unsigned index, char *name, gos_dir_entry *ent); /* 0 ok; name is converted to ASCII */
kReuSave            shim   LIB_FSWRITE  unsigned char __fastcall__ kReuSave(const char *name, const void *start, const void *end);
kReuLoad            shim   -  unsigned char __fastcall__ kReuLoad(void *dest, const char *name, unsigned *size);
kReuDelete          shim   LIB_FSWRITE  unsigned char kReuDelete(const char *name);
kReuRename          shim   LIB_FSWRITE  unsigned char __fastcall__ kReuRename(const char *oldName, const char *newName);
kReuCreate          shim   LIB_FSWRITE  unsigned char __fastcall__ kReuCreate(const char *name, unsigned size);
kReuOpen            shim   LIB_FSREAD  unsigned char __fastcall__ kReuOpen(const char *name, gos_file_record *rec);
kReuReadAt          shim   LIB_FSREAD  unsigned char __fastcall__ kReuReadAt(const gos_file_record *rec, unsigned pos, unsigned len, void *dest, unsigned *actual);
kReuWriteAt         shim   LIB_FSWRITE  unsigned char __fastcall__ kReuWriteAt(const gos_file_record *rec, unsigned pos, unsigned len, const void *src);
kReuDirPageDma      shim   -  void __fastcall__ kReuDirPageDma(unsigned char page, unsigned char write);
kReuCmpName         shim   -  unsigned char __fastcall__ kReuCmpName(unsigned char offset, const char *name); /* 0 match; expects the page in GOS_REU_DIRBUF */
kReuFindFile        shim   -  unsigned char __fastcall__ kReuFindFile(const char *name, gos_file_info *info);
kReuDmaRange        shim   -  void __fastcall__ kReuDmaRange(void *dest, unsigned long offset, unsigned len);

# --- tasks and the loader ---
kDynLoad            shim   -  int __fastcall__ kDynLoad(const char *command, unsigned char ramPages); /* slot >= 0, or -(error code) - 1 */
kDynFree            alias  -  void __fastcall__ kDynFree(unsigned char id);
kSyscall            alias  -  unsigned char __fastcall__ kSyscall(unsigned char n);
kLibHold            alias  -  void __fastcall__ kLibHold(unsigned char keepMask);

# --- the graphics binding (gfx.lib, eager) ---
kPlot               shim   LIB_GFX  void __fastcall__ kPlot(unsigned x, unsigned char y, unsigned char colour);
kLine               shim   LIB_GFX  void __fastcall__ kLine(unsigned x1, unsigned char y1, unsigned x2, unsigned char y2, unsigned char colour);
kBox                shim   LIB_GFX  void __fastcall__ kBox(unsigned x, unsigned char y, unsigned width, unsigned char height, unsigned char colour);
kFillBox            shim   LIB_GFX  void __fastcall__ kFillBox(unsigned x, unsigned char y, unsigned width, unsigned char height, unsigned char colour);
kCircle             shim   LIB_GFX  void __fastcall__ kCircle(unsigned cx, unsigned char cy, unsigned char radius, unsigned char colour);
kEllipse            shim   LIB_GFX  void __fastcall__ kEllipse(unsigned cx, unsigned char cy, unsigned char rx, unsigned char ry, unsigned char colour);
kFloodFill          shim   LIB_GFX  void __fastcall__ kFloodFill(unsigned x, unsigned char y, unsigned char colour);
kGetPixel           shim   LIB_GFX  int __fastcall__ kGetPixel(unsigned x, unsigned char y); /* pixel value, or -1 off-screen / no surface */
kClearBitmap        alias  LIB_GFX  void __fastcall__ kClearBitmap(unsigned char fill);
kSetGfxColor        shim   LIB_GFX  void __fastcall__ kSetGfxColor(unsigned char selector, unsigned char value);
kGfxChar            shim   LIB_GFX  void __fastcall__ kGfxChar(unsigned x, unsigned char y, unsigned char ch, unsigned char colour); /* ch is ASCII */
kGfxString          shim   LIB_GFX  void __fastcall__ kGfxString(unsigned x, unsigned char y, const char *s, unsigned char colour);
kFillMatrix         alias  LIB_GFX  void __fastcall__ kFillMatrix(unsigned char value);

# --- sprites (sprite.lib, eager) ---
# A sheet name argument is an ASCII string; the shim converts it to screen codes.
kSpriteSheet        shim   LIB_SPRITE  unsigned char __fastcall__ kSpriteSheet(unsigned char sprite, const char *name);
kSpriteFrame        shim   LIB_SPRITE  unsigned char __fastcall__ kSpriteFrame(unsigned char sprite, unsigned char frame);
kSpritePos          shim   LIB_SPRITE  unsigned char __fastcall__ kSpritePos(unsigned char sprite, unsigned x, unsigned char y);
kSpriteCollide      shim   -  unsigned char kSpriteCollide(unsigned int *masks); /* 0 ok: *masks = bg << 8 | sprite-sprite */
kSpriteReg          shim   LIB_SPRITE  unsigned char __fastcall__ kSpriteReg(unsigned char offset, unsigned char value);

# --- the virtual-sprite multiplexer (sprmult.lib, eager) ---
kSpriteVPos         shim   LIB_SPRMULT  unsigned char __fastcall__ kSpriteVPos(unsigned char vsprite, unsigned x, unsigned char y);
kSpriteVLook        shim   LIB_SPRMULT  unsigned char __fastcall__ kSpriteVLook(unsigned char vsprite, unsigned char colour, unsigned char image);
kSpriteVHide        shim   LIB_SPRMULT  unsigned char __fastcall__ kSpriteVHide(unsigned char vsprite);
kSpriteVUpdate      shim   LIB_SPRMULT  unsigned char kSpriteVUpdate(void *hook);
kSpriteVOff         alias  LIB_SPRMULT  void __fastcall__ kSpriteVOff(void);

# --- mouse, joystick, sound, channels, overlays, float ---
kMouseCall          shim   LIB_MOUSE  int __fastcall__ kMouseCall(unsigned char opcode, gos_mouse *m); /* READ: >=0 buttons, fills *m; -1 refused */
kJoyCall            shim   LIB_JOY  int __fastcall__ kJoyCall(unsigned char opcode, unsigned char port); /* bits held, or -1 error */
kSidPlay            shim   LIB_SID  unsigned char kSidPlay(const gos_sid_play *cfg);
kSidHush            alias  LIB_SID  void __fastcall__ kSidHush(void);
kIpcPost            shim   LIB_IPC  unsigned char __fastcall__ kIpcPost(unsigned char channel, unsigned char value, const void *src);
kIpcPick            shim   LIB_IPC  int __fastcall__ kIpcPick(unsigned char channel, void *dest); /* byte/length, or -1 empty */
kOvInit             shim   LIB_OVERLAY  unsigned char kOvInit(void *block);
kOvChange           shim   LIB_OVERLAY  unsigned char __fastcall__ kOvChange(unsigned char overlay, void *block);
kFpCall             shim   LIB_FP  unsigned __fastcall__ kFpCall(unsigned char opcode); /* A = result/error, X = status (0 ok, 1 error) */

# --- stdio.lib (lib 14, lazy; shared C runtime C-ABI entries) ---
kCrtPrintf          unbound LIB_STDIO  C runtime C-ABI entry; bound to printf by src/clib/libc.spec
kCrtPuts            unbound LIB_STDIO  C runtime C-ABI entry; bound to puts by src/clib/libc.spec
kCrtMalloc          unbound LIB_STDIO  C runtime C-ABI entry; bound to malloc by src/clib/libc.spec
kCrtFree            unbound LIB_STDIO  C runtime C-ABI entry; bound to free by src/clib/libc.spec
kCrtToScreen        unbound LIB_STDIO  C runtime C-ABI entry; bound to gos_to_screen by src/clib/libc.spec
kCrtToAscii         unbound LIB_STDIO  C runtime C-ABI entry; bound to gos_to_ascii by src/clib/libc.spec
kCrtSys             unbound LIB_STDIO  C runtime C-ABI entry; bound to gos_sys by src/clib/libc.spec
kCrtScrCommon       unbound LIB_STDIO  C runtime C-ABI entry; bound to _gos_scr_common by src/clib/libc.spec

# --- dir.lib (lib 15, lazy; directory/path helpers) ---
kDirResolve         shim   LIB_DIR  unsigned char __fastcall__ kDirResolve(const char *path, unsigned *slot); /* 0 ok; slot = directory slot; path <= 31 chars */
kDirMkdir           shim   LIB_DIR  unsigned char __fastcall__ kDirMkdir(const char *path, unsigned *slot); /* 0 ok; slot = new directory slot */
kDirRmdir           shim   LIB_DIR  unsigned char __fastcall__ kDirRmdir(const char *path); /* 0 ok; empty, non-cwd directory removed */
kDirGetCwd          shim   LIB_DIR  unsigned char __fastcall__ kDirGetCwd(unsigned *slot); /* 0 ok; slot = current directory slot */
kDirSetCwd          shim   LIB_DIR  unsigned char __fastcall__ kDirSetCwd(const char *path); /* 0 ok; sets this task's cwd */
kDirSplit           shim   LIB_DIR  unsigned char __fastcall__ kDirSplit(const char *path, unsigned *parent, char *leaf); /* leaf buffer >= 12 bytes; ASCII leaf copied */
kDirOpenPath        shim   LIB_DIR  unsigned char __fastcall__ kDirOpenPath(const char *path, gos_file_record *rec); /* 0 ok; cwd/path.cfg/flat read lookup */
kDirCreatePath      shim   LIB_DIR  unsigned char __fastcall__ kDirCreatePath(const char *path, unsigned size, gos_file_record *rec); /* 0 ok; creates at path */
kDirRenamePath      shim   LIB_DIR  unsigned char __fastcall__ kDirRenamePath(const char *oldPath, const char *newPath); /* 0 ok; rename or move */
