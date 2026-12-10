# `joy.lib` — the joystick

A digital joystick in either control port, behind one dispatching call. It is
lib id 10, **lazy** (the first call loads it), one page of pool, and call
index 42. `gortris` and `grknoid` read their stick in port 2 through it.

| | |
|---|---|
| Library | `joy.lib` — lib id 10 (`LIB_JOY`), `libMask` bit 10 (`$0400`), lazy |
| Source | `src/libs/joy.asm`; constants in `src/libs/joy.inc` |
| Size | 99 bytes of code — 1 pool page |
| Entry | `kJoyCall` at `$1C63`, call index 42 |
| Consumers | `gortris`, `grknoid` |

## `kJoyCall` — `$1C63`

| In | Out |
|---|---|
| `A` = `JOY_READ` (0), `X` = port, 1 or 2 | `A` = the `JOY_*` bits held now, **1 = pressed**; `C` = 0; `Z`/`N` follow `A` |
| `A` = `JOY_READ`, `X` = anything else | `A` = 0, `C` = 1 |
| `A` = any other opcode | `A` = 0, `C` = 1, nothing read |

`X` and `Y` are preserved. The bits (`joy.inc`):

| Constant | Bit | Direction |
|---|---|---|
| `JOY_UP` | `%00000001` | up |
| `JOY_DOWN` | `%00000010` | down |
| `JOY_LEFT` | `%00000100` | left |
| `JOY_RIGHT` | `%00001000` | right |
| `JOY_FIRE` | `%00010000` | fire |
| `JOY_ALL` | `%00011111` | all five |

```asm
    lda #JOY_READ
    ldx #2
    jsr kJoyCall
    beq nothingHeld         ; no bit set
    and #JOY_FIRE
    bne fireHeld
```

**Only the task that owns the display gets the stick.** A caller that is not
`kbFocus` gets `A` = 0 (and `C` = 0, so it is not an error): the stick, like
the keyboard, belongs to the task on screen, and a game left running in the
background does not react to it.

Declare it in the header: `(1 << LIB_JOY)` in `libMask`.

## Why the ports are read this way

Both control ports share CIA #1 with the keyboard matrix, and the kernel's
keyboard scan uses that chip from the timer tick:

- **Port 2 is port A** (`$DC00`, PA0-PA4) — the matrix's **column driver**.
  The scan leaves a column driven, so a plain `lda $dc00` returns that latch,
  not the stick. The library sets DDRA (`$DC02`) to 0, so the port is an
  input, reads `$DC00`, and puts DDRA back.
- **Port 1 is port B** (`$DC01`, PB0-PB4) — the matrix's **rows**. With a
  column driven low, a pressed key pulls a row low and reads as a stick line.
  The library writes `$FF` to `$DC00` (no column driven), reads `$DC01`, and
  puts the column back. A key held at the same moment is therefore not seen as
  a direction. The reverse is not true: a stick held in port 1 shorts rows,
  so the keyboard scan sees phantom keys. That is the hardware, and why the
  games use port 2.

Both reads run inside `SEI`: a keyboard scan that ran inside the window would
find DDRA or the column wrong. The lines are active low (the C64's pull-ups
read a released line as 1); the library inverts them once, so a caller tests
"bit set = held".

## Testing

- **py65** (`joyExec` with a simulated CIA): both ports, a key held in column 0
  not read as a port-1 direction, `$DC00`/`$DC02` restored, `X`/`Y` kept, `Z`
  following the result rather than the caller's flags, the caller's `I` flag
  kept, the focus gate, and the bad port and bad opcode.
- **VICE**: `gortris` and `grknoid` load the library on their first frame
  (`kJoyCall` becomes `jmp`, ref 1), the focused read runs every frame and
  reads an idle port as 0, a game moved to the background stops reading, and
  quitting the game frees the library (ref 0, `kJoyCall` back to
  `jsr libLazy`). The keyboard still drives both games.
- **A held stick, by hand in VICE** (a keyset mapped to control port 2): in
  `grknoid`, RIGHT returns `$08` and the paddle runs across, LEFT returns `$04`
  and it runs back, and FIRE serves the ball.
- ⚠️ VICE 3.8's binary-monitor `JOYPORT SET` is accepted but does **not** reach
  the CIA, so a script cannot press the stick: `$DC00` read with DDRA = 0 stays
  `$FF` whatever value is set. Test the stick with a keyset or a real device.

## Related

- [`dynamic-libraries.md`](dynamic-libraries.md) — how libraries are loaded and held
- [`programmers-guide.md`](programmers-guide.md) — reading the joystick from a task
- [`gortris.md`](gortris.md), [`grknoid.md`](grknoid.md) — the two consumers
- [`lib-mouse.md`](lib-mouse.md) — the other control-port device
