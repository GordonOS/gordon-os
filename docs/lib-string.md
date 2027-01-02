# `string.lib` — Library Reference

String manipulation, byte formatting and the line editor (lib id 4, **lazy**). Shared
and refcounted like the other `.lib` binaries; loaded on the first call through a lazy
jump-table entry.

| | |
|---|---|
| Lib id | 4 (`LIB_STRING`, `libMask` `$0010`) |
| Entries | 8 |
| Load policy | lazy |
| Size | 1,189 B of code — 5 pool pages, 55 fixups |
| Source | `src/libs/string.asm` |
| Kernel entry points | `kStrlen`, `kStrcpy`, `kStrcmp`, `kSkipSpaces`, `kByteToHex`, `kHexDigit`, `kNibbleToHex`, `kReadString` |

The eight jump-table entries are lazy entries: the first call loads `string.lib` and
later calls `jmp` straight to the routine. The signature is the kernel call's own, so a
caller is written the same way whether a routine is resident or in a library.
`kByteToDec` stays resident (`syscall.inc` uses it for `"parent.N"` thread names).

**Who holds it:** the shell, `dir`, `ps`, `del`, `edit`, `format` and `ws` declare lib id 4, so
`string.lib` is refcounted and freed when the last declaring task exits. The shell calls
`kReadString` at every prompt, so in practice it stays loaded for the shell's whole life.
A library cannot call another library's entry (`tools/check-lib-declares.py` enforces it).

---

## Entry points

Call indices (base 23 = `time` 3 + `fswrite` 6 + `gfx` 13 + `fp` 1):

| # | Entry | Signature |
|---|---|---|
| 23 | `strlen` | `(kPtr)` → A = length |
| 24 | `strcpy` | `(kPtr)` → `(srcPtr)`, null-terminated copy |
| 25 | `strcmp` | `(kPtr)` vs `(srcPtr)` → Z=1 equal/match; `kArg`=0 exact, `kArg`=1 wildcard (`*`/`?`) |
| 26 | `skipSpaces` | advance `kPtr` past `$20`; A = first non-space, C=1 at EOL |
| 27 | `byteToHex` | A → 2 hex chars at `(kPtr)` (both digits via `nibbleToHex`) |
| 28 | `hexDigit` | screen-code hex digit → nibble; C=1 on failure |
| 29 | `nibbleToHex` | nibble (0–15) → screen-code hex char |
| 30 | `readString` | `kReadString`, the line editor: `kPtr` = buffer, X = max length → Y = length |

### `kStrlen` — `$E021`

Length of the null-terminated string at `(kPtr)`.

| | |
|---|---|
| **Input** | `kPtr` = string pointer |
| **Output** | A = length (0–255) |
| **Clobbers** | A, Y |

### `kStrcpy` — `$E024`

Copy the null-terminated string at `(kPtr)` to `(srcPtr)` (terminator
included). Pointers are **not** advanced.

| | |
|---|---|
| **Input** | `kPtr` = source, `srcPtr` = destination |
| **Output** | — |
| **Clobbers** | A, Y |

### `kStrcmp` — `$E107`

Compare/match two null-terminated strings. `kArg` selects the mode:

- `kArg` = 0 (exact): compare `(kPtr)` vs `(srcPtr)`. Z=1 equal, Z=0
  differ; A = last character compared.
- `kArg` = 1 (wildcard): `kPtr` = name, `srcPtr` = pattern. `*` matches
  any run (including empty), `?` matches any single char; mismatches
  backtrack to the last `*`. Z=1 match, Z=0 no match. Pointer-advancement
  walk — both strings are read via `(zp),y`, so there is no self-modifying
  code.
  Two shapes are answered without the walk, because they are the ones a
  directory scan asks for: a pattern that ENDS at a `*` needs no compare at
  all, and a pattern whose only wildcard is a LEADING `*` (`*.tsk`, `*.com`)
  matches exactly when the name ends with the rest of it, which is a suffix
  compare. Everything else (`*.*`, `?`, a star in the middle) backtracks as
  above.

| | |
|---|---|
| **Input** | `kPtr`, `srcPtr` = strings; `kArg` = mode (0 exact, 1 wildcard) |
| **Output** | Z=1 equal/match; Z=0 differ/no-match |
| **Clobbers** | A, Y (exact); A, Y, `kPtr`, `srcPtr`, `kArg+2..kArg+7` (wildcard) |
| **Preserves** | X (both modes) |

`dir`'s `<pattern>` filter delegates here.

### `kSkipSpaces` — `$E075`

Advance `kPtr` past leading space characters (`$20`).

| | |
|---|---|
| **Input** | `kPtr` = string pointer |
| **Output** | `kPtr` advanced past spaces; A = first non-space char; C=1 if end-of-string |
| **Clobbers** | A, Y |
| **Modifies** | `kPtr` |

### `kByteToHex` — `$E027`

Convert a byte to two hex digit characters at `(kPtr)` (not advanced). Both
digits go through `nibbleToHex`, so the library holds no hex table.

| | |
|---|---|
| **Input** | A = byte, `kPtr` = 2-byte destination |
| **Output** | Y = 1 |
| **Clobbers** | A, Y |
| **Preserves** | X |

### `kHexDigit` — `$E078`

Convert a screen-code hex digit to a nibble. Recognises `'0'`–`'9'`
(`$30`–`$39`) and `'a'`–`'f'` (`$01`–`$06`).

| | |
|---|---|
| **Input** | A = screen code |
| **Output** | C=0 + A = nibble (0–15); C=1 + A = 0 on failure |
| **Clobbers** | A |
| **Preserves** | X, Y |

### `kNibbleToHex` — `$E07B`

Convert a nibble (0–15) to its screen-code hex character (upper nibble of A
ignored).

| | |
|---|---|
| **Input** | A = nibble |
| **Output** | A = screen code (`'0'`–`'9'` = `$30`–`$39`, `'a'`–`'f'` = `$01`–`$06`) |
| **Clobbers** | A |
| **Preserves** | X, Y |

---

## `kReadString` — the line editor

The full contract is in [kernel.md](kernel.md#kreadstring--e060); in short: `kPtr` =
buffer (`maxLen + 1` bytes), X = max length → Y = length, the buffer null-terminated and
`kPtr` past the terminator. Cursor keys, HOME, DEL (also mid-line), a blinking cursor.
A task without the keyboard gets Y = 0 at once; a task that loses it mid-line gets Y = 0
and the next call **with the same buffer** resumes the line.

With **bit 7 of X** set, CRSR-up (`$85`), CRSR-down (`$84`), the left-arrow key (`$1F`) and
RUN/STOP (`$83`) leave the routine at once with `C=1` and A = 1/2/3/4 — older line, newer
line, complete, break — and the line is kept (a caller that drops it clears `readStrLost`),
so the caller redraws the row and calls again to resume it. That is how the shell's history
and completion work. CTRL is not a candidate: the keyboard scan reports neither CTRL nor
C= (`keyTable` gives both `$00`), so CTRL+R arrives as the letter `r`.

As a library it costs the kernel nothing; resident, it would be 640 B (plus 46 B of resume
helpers). What the kernel keeps is what the scheduler and other paths need: the per-task state in the
switch block (`$4008-$400F`), `scanOrYield` (key waits park the task), and
`zeroSwitchShadow` (a new task's state starts clean). The editor drives the kernel's own
cursor, blink and char shadow, through internals `src/tasks/kernel-data.inc` publishes for
it (`blitChar`, `pcShadowChar`, `scanOrYield`, the cursor bytes, `taskTextColor`, the matrix
row LUT); `main.asm` asserts each address, so a kernel change that moves one fails the build.

The line starts at column 0 of the row the call began on: HOME and the mid-line delete's
redraw both assume it.

---

## Cold-path clobber note

On a **cold** call (the lib not yet loaded) the stub saves and restores
`A/X/Y`, `kArg[0..7]`, `kPtr`, `dataPtr`, and `srcPtr`, so `strcpy`/`strcmp`
inputs survive. `taskNamePtr`/`spawnPtr` are still clobbered on the cold
path (no lib routine uses them). Warm calls go straight through the
patched jump entry.
