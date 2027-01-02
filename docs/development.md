# GordonOS — Development Environment

> How this tree becomes a bootable `.prg` and a REU image: the tools, the three build
> stages, the files that configure them, and the gates that fail the build.
>
> Writing the code itself: [writing-relocatable-tasks.md](writing-relocatable-tasks.md)
> for tasks and commands, [programmers-guide.md](programmers-guide.md) for the runtime
> model, [kernel.md](kernel.md) for the kernel API.

---

## 1. The toolchain

| Tool | Version | What it is for |
|---|---|---|
| VS Code + **VS64** (`rosc.vs64`) | latest | generates `build/build.ninja` from `project-config.json`, supplies the build tasks and the F5 launch flows, and holds the `vs64.*` tool paths |
| **KickAssembler** | v5.25 | the assembler — used for the kernel *and* for every assembly task and library |
| **GordonOS cc65 fork** | release `v2.19-gos12` (commit `98f549566`, binaries report `Git d8260a3a6`; cc65 V2.19 base) | the host C toolchain (`cl65`/`ca65`/`ld65`) with the `gos` target, used by `tools/cc-build.py` for the `lang: "c"` tasks (`CC65_DIR` or `vs64.cc65InstallDir`). Prebuilt Linux x64, Windows x64 and macOS x64 archives are published via [GordonOS/cc65GordonOS](https://github.com/GordonOS/cc65GordonOS) GitHub Releases (the macOS arm64 archive is built by the release workflow when available; otherwise fall back to `-FromSource`); `tools/bootstrap-toolchain.ps1` downloads the pinned archive for the current platform into `.tools/cc65` (no clone or host compiler needed; if no archive is published for the host, `-FromSource` builds the source archive instead). `cc-build.py` needs `lib/gos.lib` and `cfg/gos.cfg` at `<dir>/lib/` or `<dir>/../lib/`; the upstream cc65 V2.19 tag and Debian/Ubuntu `cc65` packages do not provide the `gos` target. See the [cc65 Users Guide](https://cc65.github.io/doc/cc65.html) |
| **Java JDK** | 8+ (tested with 26) | runs KickAssembler |
| **Ninja** | ships inside VS64 | runs the kernel build |
| **VICE** | 3.9+ (GTK3) | the emulator, `x64sc`, driven with the REU image, `-autostartprgmode 1` and `-speed 200` |
| **Python** | 3.12+ in `.venv` | the generator, gate, C-build and publish tools (CI builds and tests on 3.12, so a stdlib call newer than that fails the pull request); Debian/Ubuntu needs the `python3-venv` package for `python3 -m venv` |
| **PowerShell** | 5.1 | every script under `tools/` |

The pinned host versions are validated by `tools/check-toolchain.py`: ordinary local
builds warn on a mismatch, while CI passes `--strict` (the GordonOS cc65 fork release
`v2.19-gos12`, commit `98f549566`, whose binaries report `V2.19 - Git d8260a3a6`, and the
pinned KickAssembler
5.25 jar, sha256
`9592a39336e73a1db8b4a7749256d62d29b113b1c7f0f6c86ea43870ebd9ae1f`). Other cc65 builds
and distro packages are labelled non-canonical. To populate a fresh checkout's `.tools/`
from the same pinned downloads (verified by archive hash; when a prebuilt cc65 archive is
published for the host platform it is used instead of building cc65):

```powershell
pwsh -NoProfile -File tools/bootstrap-toolchain.ps1
```

Two facts shape everything else:

- **There are two build systems, and the kernel has two routes through one of them.**
  Inside VS Code the kernel goes through Ninja, from a `build/build.ninja` that VS64
  generates out of `project-config.json`. Where there is no VS Code (CI, a plain
  checkout) `tools/build-kernel.ps1` assembles `src/main.asm` itself, with the flags
  that generated rule uses, and writes the same `build/gordon-os.prg` and
  `build/main.sym`. The task and library binaries and the REU images are built by
  PowerShell scripts that invoke KickAssembler directly. Every route calls
  `tools/kick.ps1`, so a failed `.assert` fails the build whichever one ran.
- **Nothing is bundled.** Every tool location is read at build time from
  `.vscode/settings.json`, which is gitignored, or from the `KICKASS_JAR` /
  `JAVA_EXE` / `NINJA_EXE` / `VICE_EXE` / `VICE_ARGS` / `CC65_DIR` environment variables that stand in for it —
  which is how CI builds without a settings file.

```mermaid
flowchart LR
    SRC["src/**"] --> K["tools/build-kernel.ps1"]
    SRC --> T["tools/build-tasks.ps1"]
    T --> BIN["tasks-out/*.bin"]
    BIN --> R["tools/build-reu.ps1"]
    K --> PRG["build/gordon-os.prg"]
    R --> IMG["reu/REU.bin<br/>reu/REU-C64U.bin"]
    PRG --> V["VICE / C64 Ultimate"]
    IMG --> V
```

The build scripts run under **Windows PowerShell 5.1** on Windows and under
**PowerShell 7 (`pwsh`)** on Linux/macOS; they resolve the host's own interpreter,
Python and Ninja themselves (`tools/host.ps1`, `tools/toolpaths.ps1`). The VICE
driver (`tools/shots.py`) talks to the emulator's binary monitor over TCP, so it is
not tied to a window manager -- and it is the ONLY supported way to drive VICE: see
its header for why a keystroke sent to the window cannot reach GordonOS.

Per-OS install commands for every prerequisite — VS Code + VS64, Java,
KickAssembler, cc65, VICE, Python and PowerShell 7 — are in
[quick-start.md](quick-start.md) → *Option 2: Build from source* → *Prerequisites*.
VICE on Debian/Ubuntu has one extra trap (the distro package ships no C64 ROMs), and
cc65 has another (the fork's `gos.lib` and `cfg/gos.cfg` must be in the build tree; the
upstream tag and distro package lack the `gos` target); the same section covers both.

---

## 2. One-time setup

The steps below assume a fresh `git clone` of the repository, opened once in VS Code so
the VS64 extension has generated `build/build.ninja`.

### `.vscode/settings.json`

It is **gitignored** — it holds this machine's tool locations — so a fresh clone has
none, and the build scripts read the five `vs64.*` paths from it and nowhere else
(`vs64.cc65InstallDir` is the cc65 directory for the C tasks).
Create it from the bundled sample and edit the paths:

```bash
cp .vscode/settings.json.sample .vscode/settings.json           # Linux/macOS
```
```powershell
Copy-Item .vscode\settings.json.sample .vscode\settings.json    # Windows
```

| Setting | Points at |
|---|---|
| `vs64.kickInstallDir` | the KickAssembler **folder** (the one holding `KickAss.jar`) — not the jar |
| `vs64.javaExecutable` | the Java executable that runs it (`.../bin/java.exe`, or `/usr/bin/java`) |
| `vs64.ninjaExecutable` | leave blank to use the Ninja bundled in the VS64 extension; otherwise a `ninja`/`ninja.exe` path |
| `vs64.viceExecutable` | `x64sc.exe`/`x64sc` from a VICE 3.9+ GTK3 install |
| `vs64.cc65InstallDir` | the GordonOS cc65 fork folder holding `bin/cl65` (or `cl65`), with `gos.lib` at `lib/gos.lib` or `../lib/gos.lib` and `cfg/gos.cfg` — for the C tasks |
| `vs64.viceArgs` | optional extra VICE flags, e.g. `-directory` for the C64 ROMs |

`tools/toolpaths.ps1` is the one reader of that file; the VS64 extension reads the
same keys to assemble and launch. `VICE_EXE` / `VICE_ARGS` / `KICKASS_JAR` / `JAVA_EXE` /
`NINJA_EXE` / `CC65_DIR` environment variables override it for ad-hoc runs.

> **The trap:** a missing settings file makes every path come out **empty**, so the
> first build stops with `KickAss.jar not found at:` and no path after it. That message
> means the settings file is missing, not that KickAssembler is.

`build/build.ninja` is generated and gitignored like the rest of `build/`, so a
fresh clone does not have one either. VS64 writes it
when the folder is opened as a VS64 project; without it the kernel build stops with
`Missing build/build.ninja - run VS64 project generation once before building`.

### Python

The host tools (`gen-corpus.py`, `gen-mus.py`, `gen-sprites.py`, `img2bnr.py`,
`img2pic.py`, `gen-anim.py`, `check-task-headers.py`, `scan-history.py`,
`dis6502.py`, `dis6502-linear.py`, `scan-prg.py`, `publish.py`) run from a
virtualenv in the repo root:

```bash
python3 -m venv .venv     # Linux/macOS
```
```powershell
python -m venv .venv      # Windows
```

`.venv` is gitignored. Three things are needed beyond the standard library — **Pillow**
(`img2bnr.py`, `img2pic.py`, `gen-anim.py`), the **FFmpeg** that `gen-anim.py` extracts a
film's frames with, and **py65** for the py65 test suite (`tests/run_py65.py`), the cycle
measurements (`measure-cycles.py`) and `dis6502-linear.py` (the disassembler cross-check —
`dis6502.py` and `scan-prg.py` use the standard library only) — so install them into the
venv once:

```bash
python -m pip install Pillow imageio-ffmpeg py65
```

On Debian/Ubuntu the interpreter package ships no `pip` and no `ensurepip` (PEP 668 also
refuses system-wide installs): install `python3-venv` first, then create `.venv` as above
and use its `pip`/`python` — or call `.venv/bin/python` / `.venv/bin/pip` directly,
without activating.

`imageio-ffmpeg` is the recommended FFmpeg because it **vendors a static binary**: there
is no system package to install and nothing to add to `PATH`. A machine that already has
an `ffmpeg` works just as well.

**CI builds and tests on Python 3.12** (`.github/workflows/build.yml`), so a stdlib call
that only exists in a newer release fails there and not in a 3.13 `.venv` — that is how
`Path.read_text(newline=...)` (3.13+) was caught. Run the venv at the same minor as CI if
you would rather see those first locally.

### VS Code extensions

`.vscode/extensions.json` lists what VS Code offers under *Recommended* the first time
the folder is opened: VS64 (**required**), KickAssembler syntax highlighting, and
optionally the PowerShell extension for editing the build scripts.

---

## 3. What configures the build

| File | Role |
|---|---|
| `project-config.json` | the VS64 project: `toolkit: kick`, `build: debug`, and the `sources` array listing every file the kernel build pulls in |
| `build/build.ninja` | **generated** — VS64 writes it from `project-config.json`; its single build edge assembles `src/main.asm` |
| `.vscode/tasks.json` | the build tasks (Terminal → Run Task, and the F5 pre-launch tasks) |
| `.vscode/launch.json` | the F5 launch flows |
| `.vscode/settings.json` | the machine's tool paths — gitignored, created from `.vscode/settings.json.sample` |
| `.vscode/c_cpp_properties.json` | C/C++ IntelliSense include paths for the cc65 C sources: `src/clib/include` (`<gordonos.h>`, `<gos.h>`) and the fork headers (`<stdio.h>`, `<string.h>`, ...) from `vs64.cc65InstallDir/include` or `.tools/cc65/include` |
| `.vscode/extensions.json` | recommended extensions |
| `.vscode/mcp.json` | empty; the hook for workspace MCP servers |
| `tools/tasks.json` | the task/library manifest (section 5) |

**A new kernel-side `.inc` must be added to `project-config.json` → `sources`.** The
generated `build.ninja` names only `src/main.asm`, so the `.import source` chain behind
it is invisible to Ninja — that array is what VS64 watches to know the project has
changed.

---

## 4. The three build stages

### Stage 1 — the kernel

```bash
pwsh -NoProfile -File tools/build-kernel.ps1                                 # Linux/macOS
powershell -NoProfile -ExecutionPolicy Bypass -File tools/build-kernel.ps1   # Windows
```

What it does, in order:

1. **Seven tripwires**, each of which exits non-zero and stops the build:
   `check-fs-offsets.ps1`, `check-lib-ids.ps1`, `check-header-offsets.ps1`,
   `verify-jumptable-docs.ps1`, `verify-inventory-docs.ps1`,
   `check-version.py` and `gen-clib.py -Check` (section 6). The last three read the tree alone and take a
   second; they run here because the drift they catch — a stale address or call count
   in a document, a version string the docs do not quote — is produced by exactly the
   kind of change a kernel build is making, and catching it at the build beats
   catching it in CI after the push. The one exception is the **call-count numbers**:
   they are derived from `src/`, so any new call site makes them stale, and a build
   must never be blocked by a number it can recompute. When
   `verify-inventory-docs.ps1` reports them stale, the build runs
   `gen-call-inventory.ps1` (numbers only, never an address or a line of prose) and
   verifies again; CI's own `gates` step still fails a commit pushed without that run.
2. **Patches the generated `build.ninja`** so its `asm` rule runs
   `tools/kick.ps1` instead of `java -jar KickAss.jar` directly, which is what turns a
   failed `.assert` into a failed build. If the rule is neither the known direct form
   nor the wrapped one, the script throws rather than build something unchecked.
3. **`ninja -C build -t clean` then `ninja -C build`** — a full rebuild, there is no
   incremental kernel build. (The PRG is briefly absent while that runs.)

Without `build/build.ninja` — CI, or any checkout that was never opened in VS Code —
step 2 and 3 are replaced by a single KickAssembler invocation through
`tools/kick.ps1`, with the flags and `-libdir`s of the generated rule, after clearing
`build/`'s outputs. It writes the same `gordon-os.prg` and `main.sym`, and it fails the
build on a failed `.assert` exactly as the Ninja route does. Tool paths then come from
`KICKASS_JAR` / `JAVA_EXE` rather than from a settings file.

Output, all in `build/`:

| Artifact | What it is |
|---|---|
| `gordon-os.prg` | the kernel binary (build output, gitignored) |
| `gordon-os.dbg` | KickAssembler's debug dump: every address mapped to its source file (the input to [kernel-fragmentation.md](kernel-fragmentation.md)) |
| `gordon-os.info` | the assembler info file (its `[errors]` / `[files]` sections) |
| `main.sym` | the symbol map — `.label name=$addr` lines, the source of every kernel address the host tools use |

VS64's flags (`-debugdump -asminfo "files|errors" -debug`, with the repo root and
`build/` on the assembler's `-libdir`) come straight from the generated `build.ninja`.

Both routes end with `tools/gen-vice-labels.py`, which writes `main.sym`'s labels as
VICE monitor commands (`al C:0ae5 .switchTask`, then `x`) to
`build-labels/gordon-os.vs` -- outside `build/`, because VS64 cleans and rebuilds
`build/` with its own rules, which do not write it.

### Stage 2 — the task and library binaries

```bash
pwsh -NoProfile -File tools/build-tasks.ps1                                 # Linux/macOS
powershell -NoProfile -ExecutionPolicy Bypass -File tools/build-tasks.ps1   # Windows
```

1. The FS-offset, library-id and pool-budget tripwires.
2. **Clears the artifacts it is about to write** — `tasks-out/*.bin` and
   `tasks-out/temp/*.bin` — so a binary from an earlier run, or one whose manifest
   entry has been removed, cannot survive as a stale file.
3. **`gen-task-asm.ps1` regenerates two files from the manifest**:
   `tools/assemble-tasks.asm` and `tools/gen-fixups.asm`. They are deterministic, so an
   unchanged manifest rewrites nothing. **Never edit them by hand** — they are checked
   in so a manifest change shows up as a reviewable diff, and the next build reverts
   any manual edit.
4. **Three assemblies** of `assemble-tasks.asm` (`:shift=0/256/512`), writing
   `tasks-out/temp/<name>.{base,shift,check}.bin` per manifest entry.
5. **`gen-fixups.asm` diffs the three code bodies**, derives the high-byte fixup table,
   verifies each fixup satisfies `base + 2 == check` and that every non-fixup byte is
   identical, then writes `tasks-out/<name>.bin` — or the entry's own `out` name, which
   only `fplib` sets (it emits `fp.bin`). A task that is not genuinely
   position-independent fails the build here instead of misbehaving on the machine.
6. **`tools/cc-build.py` builds every `lang: "c"` manifest entry** with cc65: it
   compiles the `.c` source and the runtime in `src/clib/` with the shared `CC_OPT`
   flags (`-O -Oi -Os -Or --register-space 16`) plus the entry's `ccOpt` options
   from `tools/tasks.json` (currently `whole-program`, `gos-stack-opt`, `gos-peephole`), links with
   `ld65 -t gos` and
   `cfg/gos.cfg` so the GOS output format writes the header, body, high-byte fixup
   table and sentinel directly from the relocation expressions (refusing any byte
   that is not position-independent), derives the `libMask` from the link map's
   imports, and writes `tasks-out/<name>.bin` plus its `.lbl`. C overlays use the
   same GOS output writer through `cfg/gos-ovl.cfg`. The
   runtime and run steps are in [c.md](c.md); the `gen-clib.py -Check` binding gate
   runs just after it. Measured C-versus-assembly speed and size and the cc65
   optimisation guidance are in [c-vs-assembly.md](c-vs-assembly.md).
   **A new kernel jump-table entry or library call row is not complete without C
   support:** add its `gos.spec` binding (plus a `shims.s` wrapper if its arguments
   or result need one, or a `libc.spec` row when it is a C-ABI shared-library
   entry bound to a libc name), regenerate `gos.s`/`libc.s`/`gordonos.h`, document
   the prototype and behavior in [c-reference.md](c-reference.md), and keep
   `gen-clib.py -Check` green.
7. **`check-task-headers.py --quiet`** re-derives every header field of every binary
   just written and checks the ABI invariants, and **`check-mus-pitch.py`** runs the
   assembled `muPitchSplit` under py65 over all 224 note options against
   `mus-sim.py`'s model of the same rule — see the gates table in §6.
8. **Writes `tasks-out/build.stamp`** — a content hash of `tools/tasks.json` plus every
   `.asm`/`.inc`/`.s`/`.c`/`.h`/`.spec` under `src/`, which is the input set the assembly actually reads (a task
   pulls shared files in with `.import source`, so the manifest's `source` list is not the
   whole story). Stage 3 refuses to seed a set the sources have moved on from, and
   `check-reu-current.ps1` reports it — see `tools/tasks-stamp.ps1`.

The generator prints each task's version, code size and fixup count, and a
`relocation verification OK` line. `tasks-out/` sits outside `build/` so a VS64 clean
build cannot delete it. The manifest order is the FS order — the details are in
[writing-relocatable-tasks.md](writing-relocatable-tasks.md) §10.

### Stage 3 — the REU images

```bash
pwsh -NoProfile -File tools/build-reu.ps1                                 # Linux/macOS
powershell -NoProfile -ExecutionPolicy Bypass -File tools/build-reu.ps1   # Windows
```

It writes **both** shipped images in one pass: the image the parameters describe, and
beside it the same bytes declaring the real-time speed, so a build cannot leave one of
the pair stale.

| Parameter | Default | Meaning |
|---|---|---|
| `-ReuSizeKb` | `16384` | the image size; the FS capacity is derived from it |
| `-Speed` | `200` | the speed the first image declares — written into the `speed` line of `boot.bat` |
| `-Out` | `reu\REU.bin` | the first image to write |
| `-C64UOut` | `reu\REU-C64U.bin` | the second image, declaring `100`; empty writes only the `-Out` image |

Before it writes anything, `tools/build-assets.ps1` re-runs every generator whose
source is in the tree (section 8), so the image always comes from the art as it
stands — a changed BASIC token can never ship a stale `.bas`.

It formats a fresh image and seeds, in this order:

1. every manifest entry, under its `fsName`;
2. an `$assets` array hard-coded in the script — the four `.fnt` charsets (`gordon`, `prolog`, `c64uppr`, `c64low`), the
   shared sprite sheets (`ball.spr`, `boat.spr`, `gkball.spr`, `gkpad.spr`,
   `godzi.spr`), the pictures `hires.pic` / `mc.pic` / `alf.pic` / `alfgs.pic`, and
   `gpui.bin` / `gpuimc.bin`,
   grpaint's UI
   band (`tools/gen-ui.py`, the file [gordonpaint.md](gordonpaint.md) reads);
3. every `src/batch/*.bat`, every `src/banners/*.bnr`, every `src/corpus/*.bas`, every
   `music/*.mus` and `music/*.str`, each under its own filename (delete a file from those folders and it
   leaves the image; drop one in and it ships);
4. `fscross.bin`, the bank-crossing fixture for the `fstest` self-test, placed so its
   test window spans a `$10000` wrap;
5. `fonts.map` — `charsets/fonts.map`'s `<extension> <font>` lines, hidden and read-only:
   the font `edit` installs for a document with that extension
   ([edit.md](edit.md#fonts));
6. `buildid` — the build stamp: the date and time this image was written. Digits and
   punctuation only, because `type buildid` writes a file's bytes as they are. It changes
   on every build, so a rebuilt pair differs from the copies in the tree.

The FS layout it writes mirrors the kernel's: a 512 × 32-byte directory at REU bank 5
/ `$9000` (slot 0 is the FS header), file data from bank 5 / `$D000`, names
screen-code encoded and space-padded to 16 bytes, sizes and offsets 24-bit. `.fnt`
files are padded to a bank boundary so a glyph never straddles one. Two images ship and
they differ in one declaration — the `speed` line of `boot.bat` — so the second is written
as a substitution in the finished buffer rather than by seeding the whole image twice:

| Image | Declares | For |
|---|---|---|
| `reu/REU.bin` | `speed 200` | VICE at 200% of real time |
| `reu/REU-C64U.bin` | `speed 100` | a C64 Ultimate (or any real machine) |

> VICE is normally launched with `-reuimagerw`, so it maps the image, writes it back on
> exit and `REU.bin` accumulates live session state. **Close VICE before rebuilding it**:
> the script rewrites the whole 16 MB file, and a mapped file refuses the write. While a
> session holds it, `reu/REU.bin` *is* that session's copy — so the build replaces only
> `reu/REU-C64U.bin` (which no emulator opens), reports which file it could not write and
> exits non-zero; the F5 fresh-REU flow refuses to launch on that, rather than booting the
> old filesystem under a fresh label.

**Session leftovers stay in the file, so build the shipping pair from nothing.** The build
owns the filesystem region and rewrites it; the banks below are left exactly as it found them,
and a running system pokes there -- the per-task sprite blocks at `REU_SPR_BASE`, the `kArg`
shadows, the `kMalloc` shadows in banks 252-255. An image a session has opened therefore keeps
that session's runtime state, and it travels in a commit because the pair is tracked.
Delete `reu/REU.bin` and `reu/REU-C64U.bin` before a shipping build: a build from nothing leaves
banks 0-4 all zero, which is what a shipped image contains. `check-reu-current.ps1` cannot
catch this -- it compares the FS payloads against `tasks-out/`, and the leftovers are outside
them.

### What depends on what

| You changed | Rebuild |
|---|---|
| a kernel source (`src/main.asm`, `src/kernel/*.inc`, `src/tasks/boot.inc`, `src/tasks/kernel-data.inc`) | `VS64: Build` |
| a **new** `.inc` for the kernel | add it to `project-config.json` → `sources` first, then `VS64: Build` |
| a task or library source, or **`tools/tasks.json`** | `Build dynamic tasks` then `Build REU` (**`Build dynamic tasks + REU`**) — no kernel rebuild |
| a C source (`src/c/*.c`) or runtime/binding (`src/clib/*`, `gos.spec`, regenerate with `gen-clib.py`) | `python tools/cc-build.py` (or `Build dynamic tasks`), then `Build REU` — no kernel rebuild |
| an asset source (charsets, `assets/sprites/*.txt`, `music`, `src/corpus`, `src/banners`) | run its generator (section 8), then `Build REU` |

The kernel does not embed task binaries or a seed table — the boot task loads the shell
from the REU filesystem — so a task change never needs a kernel rebuild. The two
`Build & Launch` F5 flows run the right combination for you (section 7).

---

## 5. Single sources of truth

Each of these is the one place a fact is written down; everything else reads it.

| File | The single source for | Read by |
|---|---|---|
| `tools/tasks.json` | the task and library list: `name`, `source`, `origin`, `out`, `fsName`, `kind`, `note` (and `lang: "c"` for a C task) | `gen-task-asm.ps1` (both generated files), `cc-build.py` (C tasks) and `build-reu.ps1` (what to seed) |
| `src/clib/gos.spec` | the C binding table: one row per kernel entry and syscall with its shape and prototype | `tools/gen-clib.py` (emits `gos.s`, `libc.s` and `include/gordonos.h`) and the `-Check` gate |
| `src/clib/libc.spec` | the C-name binding table for shared runtime entries (`printf`, `puts`, `gos_to_screen`, `gos_to_ascii`, `gos_sys`, `_gos_scr_common`; `malloc`/`free` are task-local in `heap.s`) | `tools/gen-clib.py` (emits `src/clib/libc.s`) and `cc-build.py` (derives `LIB_STDIO` from the linked imports) |
| `project-config.json` | which files the kernel build is made of | VS64 → `build/build.ninja` |
| `src/kernel/pool.inc` | the pool geometry — `POOL_BASE`, `POOL_END`, `POOL_PAGE_SIZE` and everything derived from it, plus the `poolAsl`/`poolLsr` macros | the kernel build *and* the task build — both import it |
| `src/kernel/task-header.inc` | the task/library header ABI: magic, version, flags, `libMask` bits, the `HDR_*` offsets | the kernel, the task build, `check-task-headers.py` (it parses the constants), `check-header-offsets.ps1`, `check-lib-ids.ps1` |
| `src/kernel/jumptable.inc` | the `$E000` call ABI — every `kXxx` address — plus `syscalls.inc` (the `SYS_*` numbers) | the kernel (which pins the addresses with `.assert`s), the task build, both doc gates |
| `src/tasks/kernel-data.inc` | the kernel-data addresses a task may read (`taskState`, `dynTask*`, `frameCount`, …) | the kernel and the task build |
| `src/tasks/sprite-shadow.inc` | the sprite shadow ABI and its macros | the kernel and the task build |
| `src/kernel/fs-offset.inc` | the REU-FS 24-bit offset macros | the kernel (via `main.asm`) and the task build (via `kernel-data.inc`) |
| `src/libs/fp.inc` | the `fp.lib` opcode and scratch layout | `fp.lib` and its callers |
| `src/libs/mouse.inc` | the `mouse.lib` opcodes and the `kArg` result map | `mouse.lib` and its callers |
| `src/libs/joy.inc` | the `joy.lib` opcode and the `JOY_*` direction/fire bits | `joy.lib` and its callers |

**Generated — never hand-edited:** `tools/assemble-tasks.asm`, `tools/gen-fixups.asm`
(from `tasks.json`), the call counts in the two `*-call-inventory.md` documents
(from `tools/gen-call-inventory.ps1`), `build/build.ninja` (from `project-config.json`, and patched by
`build-kernel.ps1` on every kernel build), and everything under `tasks-out/`.

**Working plans are not kept in the repository once implemented.** Remaining roadmap
items and larger architectural ideas live in [future-improvements.md](future-improvements.md);
the shipped C toolchain is documented in [c.md](c.md) and [c-reference.md](c-reference.md).

**The two REU images are tracked on purpose, and both change on every build:**
`reu/REU.bin` / `reu/REU-C64U.bin` (the pre-seeded 16 MB REU images — the tasks,
commands, fonts, banners, sprite sheets and songs live inside them, and the
filesystem only survives if the image is on disk). A rebuild therefore produces a
large binary diff; that is not a mistake, but it does mean the history grows by
~32 MB per rebuild commit. If that becomes a problem the answer is Git LFS or a
release asset, not deleting the images — the no-toolchain quick start depends on
them. Nothing enforces that the committed pair matches the sources:
`check-reu-current.ps1` checks the image against `tasks-out/`, and only a rebuild
refreshes both. `build/gordon-os.prg` is a normal build output and is gitignored;
`tools/publish-binaries.ps1` copies the built PRG and images into the separate
binaries repository for releases.

### The version string, tags and the changelog

The version is one constant — `VERSION` in `src/kernel/kernel.inc` — emitted as the
screencode string `osVersion` at `$0AD9` and printed by the boot banner and by `ver`.
It is **exactly six characters**: `v<major>.<minor>` plus a two-letter stage, so
`v1.0pr` reads "1.0 preview", `v1.0rc` "release candidate" and `v1.0ga` the final
build. The width is not cosmetic: `osName`/`osVersion` are published
(`src/tasks/kernel-data.inc`, read by the shell at fixed addresses) and the band around
them is pinned, so a longer or shorter string moves every address after it — and the
two-letter stage is what lets the string change without changing its length. Two gates
make that structural rather than remembered: `.assert "VERSION is 6 characters
(osVersion ends at $0AE0)"` in `src/main.asm` pins the label `osVersionEnd`, and
[`tools/check-version.py`](../tools/check-version.py) checks the width, the shape, and
that the documents quoting the string quote *this* one.

**Cutting a release**, in this order:

1. Bump `VERSION` if the stage changed. A `pr` build and its successor tag share the
   string; a different *string* is a different stage.
2. Make `CHANGELOG.md`'s newest heading carry the string, with the delta under it.
3. Rebuild, then re-shoot the boot screenshot — the banner *is* the screenshot
   (`tools/shots.py boot`).
4. Tag it: `git tag -a v1.0-preview-2 -m …` for the next preview, then
   `git push --tags`.

A tag spells the stage out and counts the build — `v<major>.<minor>-<stage>-<n>`, so
`v1.0-preview-1` is the first build of the preview stage and `v1.0-preview-2` the next.
The machine string is the **six-character** form of that stage (`v1.0pr`), so one string
covers every tag of a stage and changes only when the stage does (`v1.0rc`, `v1.0ga`).
The betas were the other way round: nine tags, `v1.0-beta` to `v1.0-beta9`, all printing
`v1.0bt`. That is why `CHANGELOG.md` lists the tags *and* says what the machine printed.

A version change alone never needs a `TASK_ABI` bump: it moves no published address.
Widening the string would, which is exactly what the assert prevents.

---

## 6. The gates

The build fails loudly on purpose. A mistake these catch is one that would otherwise
show up on the machine as a wrong number, a stale binary or a garbled screen.

**Run by the builds:**

| Gate | Checks | Runs in |
|---|---|---|
| `tools/kick.ps1` | a failed `.assert` — KickAssembler prints `Made N asserts, M FAILED!` and still exits 0, so the wrapper turns that into a non-zero exit | every KickAssembler invocation, both builds |
| `check-fs-offsets.ps1` | 24-bit REU-FS offset arithmetic: a copy of `reuFsPtr` that drops the bank byte, a hard-coded bank byte, or a 24-bit add whose carry never reaches `+2`. A deliberate case is marked `fs-lint: allow` | kernel + task builds |
| `check-lib-ids.ps1` | the `LIB_*` ids in `task-header.inc` against the positional descriptor tables in `src/main.asm` — a reorder would load the **wrong library silently** | kernel + task builds |
| `check-zp-indirect.ps1` | an **indirect operand outside zero page**. `(label),y` addresses zero page only, and KickAssembler does not reject a label above it -- it truncates the operand to the label's LOW BYTE, so `lda (muWcPt),y` with `muWcPt` at `$893A` silently reads the pointer at `$3A`. It assembles, every `.assert` passes, and the fault shows up as a logic bug in the routine. Every name in an indirect operand must resolve below `$100` (a zero-page `.const` or `.label` in the sources, an assembled symbol, or a `.const` chain ending at one); a name that cannot be resolved is a failure, because a check that goes quiet on new code goes quiet exactly when it matters. It reads the sources alone, so a fresh clone has everything it needs -- the symbol files it also consults are build output | task build, and CI |
| `check-header-offsets.ps1` | a header field read as a bare `+N` on `scratchBuf`/`reuDirBuf` instead of an `HDR_*` constant. No `.assert` can see this (it is an index into a DMA'd page, not a label) | kernel build |
| `check-zp-map.py` | **two labels on one zero-page byte**. The assembler gives them the same address silently and the task's asserts pin only the top of the window (`MU_ZP_END`), so a duplicate is invisible until the two owners interleave — and then it reads as a logic bug in whichever one is overwritten. The span of each name comes from its `// N bytes` comment; the end marker (`*_END`) is not storage | task build, and CI |
| `check-pool-budget.ps1` | a task's **live footprint** — its code, the libraries it holds while alive (the eager ones its `libMask` names *and* the lazy ones its own code loads: a `$LiveLazy` table, since no header can state that) and the `kMalloc` blocks it holds (`$LiveMallocMusic`, recomputed from each tune file, and `$LiveMallocFixed`, in pages). The loader's pre-need sum counts the eager libraries only, so an over-budget task loads and then dies at the first lazy call | task build |
| `gen-clib.py -Check` | the C binding table covers all <!-- BEGIN GENERATED:gos.entries -->131<!-- END GENERATED:gos.entries --> kernel entries, the 12 syscalls and every library call row (<!-- BEGIN GENERATED:gos.alias -->25<!-- END GENERATED:gos.alias --> alias, <!-- BEGIN GENERATED:gos.shim -->98<!-- END GENERATED:gos.shim --> shim, <!-- BEGIN GENERATED:gos.unbound -->8<!-- END GENERATED:gos.unbound --> unbound), and the generated `src/clib/gos.s`, `src/clib/libc.s` and `include/gordonos.h` are what the specs produce | kernel + task builds, and CI |
| `cc-build.py --selftest` | GOS container parsing accepts a valid body/fixup table and refuses a truncated container; ZP/library gates hold | CI (`gates.yml`) |
| `check-task-headers.py` | every built binary's header, re-derived from its bytes: magic, size identity, trailer, fixup bounds and order, the `$FFFF` sentinel, zero padding, `TASK_ABI` in byte 255, page-aligned origin; and every overlay file set (`writing-relocatable-tasks.md` §16) well-formed — refused beside a library binary and beside a `KF_REENTRANT` task | end of the task build |
| `check-mus-pitch.py` | `muPitchSplit` **run under py65 on the assembled task** over all 224 note options, against `mus-sim.py`'s `pitch_name` — the semitone, the octave and the roll flag. The editor and the host model are two statements of the player's own rolling rule (a sharp on B is the next octave's C), and they were once wrong in the same way at the same time, so each is what checks the other | task build (it reads `tasks-out/musedit.bin`) |
| `check-mus-commands.py` | `musedit`'s command encoder tables against `gen-mus.py`'s decoder over every pair the format can hold — 30,695 of them, 49 mnemonics — so the editor and the tool that writes test tunes cannot disagree about which bits carry a value, or about the wide phrase encodings | task build, and CI |
| `check-mus-timing.py` | `musedit`'s duration, unit and bar model against `sidplay.inc`'s own duration routine: the tempo chart re-derived, the two tables compared byte for byte, an 8,192-case sweep of legal and refused lengths, and every one of the 256 tempos given a row unit | task build, and CI |
| `check-musedit-walk.py` | the host walk model (`mus-sim.py --walk`) against a screen captured from the running editor, line for line — two captures: `immig`'s opening, one command a line, and `katmand`'s, three on a line plus `FLG` and `TEM`. A capture is the grid's 19 rows from a freshly opened tune, so it starts at walk line 1 (the row column is bar-relative); the playhead, the scroll, the split and undo are behaviour, not grid text, and no capture can see them | task build, and CI |
| `check-musedit-index.py` | that every `(dataPtr),y` access in `musedit.inc` and its five overlay sources uses a Y set for it: a plain `ldy` within five statements, a computed index (`tay`/`iny`), or a caller-supplied Y in the three routines that take one. The instance buffer is addressed as `(dataPtr),y`, so Y is the index and setting it is half of the access — a half-converted field is a store into the wrong byte, which compiles, passes every other gate, and only shows as a broken screen | task build, and CI |
| `check-lib-call-args.py` | that every call site of an entry with a **`kArg`-block input writes all of it**. `kArg` is shared scratch that any call can clobber, and the assembler cannot see which bytes a routine reads, so a caller that sets only some inputs passes another task's bytes as the rest — a sixth `kSidPlay` input once arrived as garbage and every tune started part-way in |
| `check-lib-declares.py` | that every library **entry a task calls is declared in its `libMask`**. A library entry is only an address: it starts as `jmp libTrap`/`jsr libLazy` and is patched when the library loads, so nothing in the build ties a call site to the library. An undeclared call still works — `libLazy` loads the library — but with no owner, so `libFree` can never be asked for it and its pages are stranded for the session (`edit` called `kByteToHex` and declared only `filesys`). The entry→library map comes from `libJumpLo` + `libEntryCount` and the ids from `task-header.inc`, and the sources are each task's `.import source` closure. Unused declarations are not flagged (they cost nothing at run time). Libraries get a stricter rule: **a library may call no library entry at all**, because it has no `libMask` and the callee would load with no owner (`fswrite.lib`'s rename once called `kStrlen` and `time.lib` called `kByteToHex`); the libraries come from `tools/tasks.json` | task build, and CI |
| `check-smoke-golden.py` | the VICE smoke goldens' (`smoke.txt` and `smoke-quick.txt`) `dir` figures against the tracked REU image: every `dir <pattern>` step's `N file(s)` count is the number of visible entries the pattern matches (`*` any run, `?` any character, hidden left out as `dir` leaves it out), its `$xxxxxx free` is the image's own free space, and a footer the next step still shows is the one the `dir` printed. The sessions themselves need an emulator (quick on main/tags, full nightly), so a seeded or dropped file (a new tune, a new command) would otherwise move a golden line unnoticed until then | CI |
| `gen-musedit-glyphs.py -Check`, `gen-musedit-tables.py -Check`, `gen-musedit-msgs.py -Check`, `gen-shell-msgs.py -Check`, `gen-basic-msgs.py -Check` | the generated includes (`musedit-glyphs.inc`, `musedit-tables.inc`, `musedit-msgs.inc`, `shell-msgs.inc`, `basic-msgs.inc`), the REU files they describe (`assets/ui/musedit-msgs.bin` as `msgs`, `assets/ui/shell-msgs.bin` as `shell.msg`, `assets/ui/basic-msgs.bin` as `basic.msg`) — so a hand edit is a failure rather than a silent divergence | task build, and CI |
| `gen-prolog-prelude.py -Check` | that `prolog-prelude.inc` is the screen codes of `prolog-prelude.pl` -- the built-ins the interpreter writes in Prolog and asserts at start. A stale include would assert last build's built-ins | task build |

**Run by hand:**

| Gate | Checks |
|---|---|
| `verify-map.ps1` | the kernel `Memory Map` block against the free-run totals `memory-map.md` publishes (<!-- BEGIN GENERATED:kernel.free_summary -->83 bytes across 29 pockets<!-- END GENERATED:kernel.free_summary -->). It runs the kernel build itself; `-ExpectTotal`/`-ExpectPockets` override the figures for a change that is meant to move them — update the doc in the same commit |
| `verify-jumptable-docs.ps1` | two things: every address in `kernel.md`'s section headings against `jumptable.inc`, and that every entry is headable in **some** doc — `kernel.md`, its owning `lib-*.md`, or an inventory. An entry no document heads is a gap and fails the gate; an entry documented outside `kernel.md` is reported, not failed |
| `verify-inventory-docs.ps1` | every address quoted in `kernel-call-inventory.md` and `library-call-inventory.md` against `jumptable.inc`, and — through `gen-call-inventory.ps1 -Check` — every call count in them against the tree |
| `gen-call-inventory.ps1` | the **numbers** in those two documents: totals, per-file breakdowns and the summary figures. `-Check` reports drift and writes nothing; a rewrite touches no prose and no address, and refuses to write if the result is a different shape |
| `check-reu-fs.ps1` | the image is internally consistent — entries packed, data ending exactly at the allocator's `nextFreeOffset`, no overlap. `-Strict` also forbids gaps (`fscross.bin`'s placement is one). `-Extract <fsName> -Out <path>` writes one file's bytes out of the image, which is how a file a task *saved* is hashed against the source it came from (file offsets are stored relative to the image's data base, so the extract adds it). The name is the one the FS holds, extension included (`musedit.tsk`), `-Out` may be absolute or project-relative, and the extract runs on its own — one line of output, no layout report, so it also works on an image the gate would reject |
| `check-reu-current.ps1` | every `tasks-out/*.bin` is present and byte-identical **inside the image** — the answer to "why is my change not there?". It checks `reu/REU.bin`; pass `-Image reu\REU-C64U.bin` for the other image. It also fails when `tasks-out/` was built from sources that have since changed, which no image comparison can see |
| `reufs.py` | the REU filesystem from the **host**: `ls`, `get`, `put`, `rm`, `export`, `import` against any image, plus `selftest`. It mirrors what the OS does (`fsxSave`/`fsxDelete`), so a change leaves an image the machine would have produced: a name is 1-11 characters stored in screen codes, and an incoming host name is adapted rather than refused -- a character the C64 keyboard cannot type is dropped (`Axel_F.mus` -> `AxelF.mus`, since it has no glyph either) and the rest is cut to fit with its extension kept (`alongname.xxx` -> `alongna.xxx`) -- a live duplicate is refused, a zero-length file cannot exist, the first slot whose size is 0 is used and a TOMBSTONE is not reused, data is appended at `nextFreeOffset` which then advances, and writes are atomic (temp file + rename). It refuses to change an image while a VICE process runs -- Windows would refuse the write itself, but Linux and macOS would accept it and leave the emulator on the old copy |
| `reufs-gui.py` | the same library as a two-pane file manager: the host on the left, the image on the right, with folder navigation (double-click a folder, Up returns, the current path is shown), New folder, Put/Get/Delete, recursive Export all/Import all and a log. tkinter only, so it runs on Windows, Linux and macOS with no extra package; a VICE process is detected and the editing buttons are disabled, with a box to override when the emulator is only sitting at a prompt |
| `window-shot.py` | a documentation screenshot of a host window -- the window only. `GetWindowRect` would include Windows 11's invisible resize border (7-8 px of whatever is behind it, down each side), and a rounded corner shows the desktop, so it squares the corners, renders with `PrintWindow`, crops to `DwmGetWindowAttribute`'s extended frame bounds, and fills the black pixels that touch the image border (a black region enclosed by the window, such as the file manager's log, is left alone). Windows only; ctypes and zlib, no extra package |
| `scan-history.py` | history-flavoured comment content in code files: bug numbers, dates, phase markers, change narration (Rule 14 categories). It reports per category and skips `docs/`, `reference/`, the generated folders and the vendored ports (`ehbasic.asm`, `sidplay.inc`, `basicedit.inc`, `filesys.asm`), whose comments are their upstream author's. Its report files (`tools/hist_*.txt`) are gitignored |
| `check-ascii.py` | any non-ASCII byte in a code file (Rule 19 — the toolchain is CP1252-hostile, and a non-ASCII character inside a `.text` string emits a wrong screen code). Data files (`src/corpus/*.bas`, `charsets/*`, `src/banners/*`, `music/*`, `reference/**/*.md`) are exempt |
| `check-links.py` | that every relative link in the tracked Markdown resolves. Fenced and inline code are skipped, so a syntax example is not read as a link; the two binaries-repo templates are excluded and are checked by `publish-binaries.ps1` in their published layout |
| `check-version.py` | the version string: that `VERSION` is defined once, is exactly 6 characters, has the `v<major>.<minor><stage>` shape, and that `README.md`, `tools/README.binaries.md` and `CHANGELOG.md`'s newest release heading quote *that* string. `--list` prints the string and where it is quoted; the width rule and the release steps are in [§5](#the-version-string-tags-and-the-changelog) |

**Run by CI, on every push and pull request.** Two workflows, split by what they need.
`.github/workflows/gates.yml` is the source-only half — no assembler, no emulator:
`check-fs-offsets`, `check-lib-ids`, `check-zp-indirect`, `check-zp-map.py`,
`check-header-offsets`, `gen-task-asm -Check`, `verify-jumptable-docs`,
`verify-inventory-docs`, `check-ascii.py`, `check-links.py`, `check-mus-commands.py`,
`check-mus-timing.py`, `check-musedit-walk.py`, `check-musedit-index.py`,
`check-lib-declares.py`, `check-lib-call-args.py`, `gen-clib.py -Check`,
`cc-build.py --selftest`, the three `gen-musedit-* -Check` steps,
`gen-shell-msgs.py -Check`,
`check-version.py`, and `scan-history.py` as a read-out. A second `gates-windows` job runs the fast Python source gates and the PowerShell gates under Windows PowerShell 5.1, so the shared JSON facts view and Windows script paths stay covered. `.github/workflows/build.yml` assembles the tree,
then checks what came out: `verify-map.ps1` (which builds the kernel), `build-tasks.ps1`
(with every gate above that it runs), `build-reu.ps1` on the fresh binaries,
`check-reu-fs.ps1`, `measure-cycles.py --max tools/cycle-ceilings.json` and
`tests/run_py65.py`. That workflow runs as three parallel jobs, each running one share
of the py65 tests (`--shard I/3`), because the tests take far longer than the build. A gate that reads the tree only belongs in the workflow as well as
in the build: a change to `musedit`'s command tables, its duration model or one of its
generated includes has to fail a pull request, not wait for someone to run the task
build.

**Hardening and measurement tools** (run by `tools/verify-all.ps1` and the workflows):

| Tool | What it does |
|---|---|
| `tools/report-sizes.py` | deterministic kernel/library/C-task size, layout, ABI and toolchain report; writes `build/size-report.json` and compares a baseline |
| `tools/hardening-baseline.json` | reviewed size/layout ratchet baseline for `check-budgets.py` |
| `tools/check-budgets.py` | fails on kernel free-space, pool, library, C-task or ABI regression |
| `tools/gordon_facts.py` | shared parser for kernel headers, jump/library tables, specs and manifest; `--stdout-json` gives PowerShell gates the same facts |
| `tools/check-layout-consistency.py` | cross-checks task-facing constants, jump entries, C runtime addresses, generated header and libc exports against `build/main.sym` |
| `tools/gen-doc-facts.py` | fills generated documentation markers, library pool tables and free-run tables |
| `tools/gen-file-tree.py` | maintains README's generated folder table and directory tree from the tracked file list |
| `tools/check-toolchain.py` / `tools/bootstrap-toolchain.ps1` | validates or fetches the pinned KickAssembler and GordonOS cc65 fork toolchain; `cc65-binaries.json` pins the release assets for prebuilt Linux/Windows/macOS toolchains (macOS arm64 when published), and the manual `bootstrap-toolchain` CI job exercises a fresh download/build |
| `tools/fuzz_host.py` | fixed-seed host parser fuzzing |
| `tools/verify-all.ps1` | local verification wrapper for gates, builds, report, REU, tests, cycles and optional VICE quick smoke |
| `tests/test_project.py` | VS Code Testing-sidebar adapter for the same suites |

**Compiler/codegen measurement (Step 12):** `python tools/measure-codegen.py`
is the broad pre/post check for any cc65 codegen change. By default it
rebuilds every `lang: "c"` manifest entry with `cc-build.py`, measures all C
task and `stdio.lib` sizes (binary/code/fixup bytes, code pages, live pool
pages, totals) through `report-sizes.py --json`, and runs the cycle basket:
real C tasks that run under py65c's default traps plus the deterministic
`tests/bench/` compiler benchmarks (`bench_int`, `bench_long`, `bench_calls`,
`bench_ctrl`, `bench_mem`, `bench_text`). Tasks whose kernel traps are not implemented by
py65c are listed as skipped with a reason and remain covered by the all-task
size baseline. `tools/codegen-baseline.json` is the reviewed baseline:
`--sizes-only`, `--cycles-only --no-build`, `--baseline FILE` are the fast
modes for bisecting a change, and `--update-baseline` is only run deliberately
after behaviour is confirmed equal. New or removed C tasks, any per-task or
total size growth, and any cycle growth make a compare run fail. The fork's
two compiler modes are enabled per entry through `ccOpt` in `tools/tasks.json`
(all current C entries use `whole-program` and `gos-stack-opt`; CLI
`cc-build.py --whole-program`/`--gos-stack-opt` force-add an option for
experiments and `measure-codegen.py` accepts the same switches). `whole-program`
(`cc65 --whole-program`) removes unreferenced static data from a task
translation unit; `gos-stack-opt` (`cc65 --gos-stack-opt`) replaces redundant
fastcall-parameter stack reloads after `pusha`/`pushax` with `ora #$00`,
preserving A/X/Y and flags. Both are off unless selected in `ccOpt` or on the
command line; limitations are in the fork README. The validation ladder for a compiler change is: fork `make libtest` and regression
tests -> `cc-build.py --selftest` and all C builds -> focused C py65 tests ->
`verify-all.ps1 -SkipPy65 -SkipVice` (gates, budgets, REU, cycles) -> VICE
suites only with explicit approval. Update `hardening-baseline.json`,
`codegen-baseline.json`, generated docs, smoke goldens and REU images only
after the behaviour is confirmed equal.

**Run nightly, and on request.** `.github/workflows/vice.yml` is the end-to-end half:
it builds the tree, boots the fresh image in VICE under `xvfb-run` and compares the
screen after each step of `tests/vice/smoke.py` with
`tests/vice/golden/smoke.txt`, then runs the script's
`--selfcheck`. It is separate because it needs an emulator, its ROMs and a display,
and because a session takes minutes — but it is what makes a change to what the machine
*prints* fail somewhere other than a person's screen. The goldens are committed and
regenerated only by a deliberate `--update`. Ubuntu's `vice` package ships no C64 ROMs,
so the workflow takes them from the repository secret `C64_ROMS_B64` (base64 of a
gzip'd tar of the three ROM files, unpacked into `~/.local/share/vice/C64`) and fails
with that instruction when the secret is absent; [tests/README.md](../tests/README.md)
has the recipe.

Because that session only runs nightly, the half of it a source-only gate CAN see is
checked in `gates` instead: `tools/check-smoke-golden.py` reads the tracked REU image
and the golden and requires every `dir <pattern>` step's `N file(s)` count and its
`$xxxxxx free` figure to agree with the image. A change that seeds or drops a file (a
new tune, a new command) moves those figures, so it fails the pull request in seconds
rather than at 03:41 the next morning.

The cycle ceilings are what makes "faster" checkable in the other direction: a path
that got *slower* fails, and raising a number in
[cycle-ceilings.json](../tools/cycle-ceilings.json) is a deliberate commit with its
reason in the message. The figures are total cycles (CPU plus DMA stall) for one path,
entry to return, and they are deterministic — py65 executes the code, so a machine
cannot move them.

> **A check that cannot be shown to fail is not a check.** `tools/probes/` holds the
> negative fixtures: `check-header-offsets.ps1 -Path tools/probes` must exit 1 and name
> both probe lines. `check-task-headers.py --selftest` does the same for its two overlay
> refusals, on copies of the built binaries it makes and throws away.

---

## 7. Running, testing and debugging

### F5 launch flows

`.vscode/launch.json`, all launched with `-reuimagerw` so the session writes the image
back:

| Configuration | Builds first | Use when |
|---|---|---|
| **Build & Launch with REU** | the kernel only; **no image is rebuilt** | kernel work; the existing `reu/REU.bin` is current, or you want to keep what a session saved |
| **Build & Launch with fresh REU** | kernel → tasks (including the C tasks via `cc-build.py`) → REU (both images) | **you changed a task or a C source** — this is the one you want |
| **Build & Launch with REU (1351 mouse)** | the kernel only; **no image is rebuilt** | like *Build & Launch with REU*, for `grpaint`: adds `-controlport2device 1351 -mouse` |
| **Build & Launch with fresh REU (1351 mouse)** | kernel → tasks → REU (both images) | like *Build & Launch with fresh REU*, with the 1351 and the pointer grab |
| **Publish binaries** | the kernel only | publishing (section 9) |

**Only the "fresh REU" flows start a new filesystem.** They are the way to pick up
changed task binaries, and they are the only flows that discard what a session saved
onto the image — which is also why the plain flows leave both images alone: a saved
filesystem is the one thing no build step can reproduce. A plain flow whose
`reu/REU-C64U.bin` predates the last task build says so instead of rewriting it, because
a C64 Ultimate boots *that* image and its saves live there too.

`build-reu.ps1` itself always writes a fresh filesystem (a zeroed 16 MB buffer, formatted,
then seeded), so it is byte-identical between runs apart from the `buildid` stamp it
writes with the build time.

`launch.json` also carries VS64's built-in 6502 debugger configuration. The VICE flows
and `tools/launch-vice.ps1` all pass the same base command line — the two *(1351 mouse)*
flows add `-controlport2device 1351 -mouse`, and **Alt-M** toggles that grab while VICE
runs — and it is worth knowing by heart:

```bash
x64sc -autostartprgmode 1 -speed 200 -reu -reusize 16384 -reuimage <abs>/reu/REU.bin -reuimagerw build/gordon-os.prg
```

**Every one of those paths also passes `-sidextra 1 -sid2address 0xde00`**, so the
machine has two SID chips and the `sid.lib` pair modes can be tested (both options must
come *before* the PRG — VICE treats anything after the autostart image as a program
argument). They also pass **`-moncommands build-labels/gordon-os.vs`** (`tools/launch-vice.ps1`
only when the file exists), so VICE's monitor names kernel addresses in disassembly and
takes `break .switchTask`. Task code loads at a run-time address and is not named. The
file ends with `x` because VICE runs it inside the monitor and would otherwise stay there,
holding the machine stopped at start-up. `tools/launch-vice.ps1 -NoSecondSid` and `tools/vice-drive.py launch
--no-second-sid` build the one-chip machine instead, which is what the mono fallback is
verified on, and `tools/vice-drive.py` / `tools/shots.py` pin `-sounddev dx` because VICE
writes its settings back on exit — a run that used the `dump` device or a recorder would
otherwise leave the next launch with no sound card. The scripted VICE sessions
(`tests/vice/vicetest.py`) use the same base settings as the F5/`launch-vice.ps1` launch
(speed 200, 16 MB REU, two SIDs, monitor labels when present; no `-sounddev dx`, which
the launcher does not pass and Linux VICE 3.9 rejects) and add only a scratch config, image copy and binary
monitor for automation. `Session(second_sid=False)` is the one-chip case.

For the manual checks that cover real hardware and cannot be represented by a
golden file, see [hardware-smoke.md](hardware-smoke.md).

`-reuimage` needs an **absolute** path. `-speed 200` is the speed `REU.bin` declares,
and on a real C64 Ultimate neither the setting nor that image applies — use
`REU-C64U.bin`, which declares 100. See [quick-start.md](quick-start.md) → *speed*.

> **The trap:** *Build & Launch with REU* does **not** rebuild the task binaries. Use
> it after a task change and the previous binary boots — and because the session writes
> the image back, that stale copy persists.

### Tasks (Terminal → Run Task)

| Task | Runs |
|---|---|
| **VS64: Build** | `build-kernel.ps1` — the kernel, assert-safe |
| **Build dynamic tasks** | `build-tasks.ps1` — every task and library |
| **Build REU** | `build-reu.ps1` — reseed `reu/REU.bin` and `reu/REU-C64U.bin` from `tasks-out/` |
| **Build dynamic tasks + REU** | both, in order (the task step includes `cc-build.py`, so edited C tasks are compiled and seeded) |
| **Prepare fresh REU** | kernel → tasks → REU |
| **VICE with REU** / **VICE with fresh REU** | the launch flows without F5 (Ctrl+Shift+B runs the default, *VICE with REU*) |
| **Publish binaries** | `publish-binaries.ps1` — no build up front; a *missing* artifact is built |

[writing-relocatable-tasks.md](writing-relocatable-tasks.md) §11.1 has the same table
from the task-author's side, with the add-a-task walkthrough.

### What the binaries repo receives

`publish-binaries.ps1` refuses to publish from a clone whose `origin` is not a maintainer
repository (`besimatalay` or the `GordonOS` organisation). The binaries repo is public and
the script ships in every fork, so the check stops a publish before any artifact is built;
GitHub write access is the enforcement, and `-SkipPush` still allows a local commit for
testing.

`publish-binaries.ps1` copies the artifacts, the two text files that describe them, and the
twelve guides (the application guides, the C guides and the file-transfer reference).

| In the binaries repo | Copied from | Note |
|---|---|---|
| `gordon-os.prg` | `build/gordon-os.prg` | |
| `REU.bin` / `REU-C64U.bin` | `reu/` | |
| `README.md` | `tools/README.binaries.md` | renamed on the way |
| `quickstart.binaries.md` | `tools/quickstart.binaries.md` | at the root |
| `NOTICE` | `NOTICE` | |
| `LICENSE.md` | `docs/LICENSE.md` | moved to the root |
| `docs/*.md` | `docs/` | the application guides, and nothing else — see below |
| `docs/img/` | `docs/img/` | the screenshots — addressed as `docs/img/<name>` by the two root-level files and as `img/<name>` by a guide under `docs/` |
| `reufs.py` | `tools/reufs.py` | the host-side file transfer, at the root beside the images it edits |
| `reufs-gui.py` | `tools/reufs-gui.py` | its two-pane window; finds `reufs.py` and the image beside itself |

The two `reufs` programs ship because they belong to the **image**, not to the build: a file
a task saves lives inside `REU.bin`, and they are the only way to take one out or put one in
from a machine that does not run GordonOS. They are copied flat next to the images, and
`reufs.py`'s `default_image()` looks for `REU.bin` beside itself as well as in `../reu/`, so
the same pair works in either tree.

The screenshots go to `docs/img/` rather than the root because that is the one place where
**both** spellings resolve: the published `README.md` and `quickstart.binaries.md` sit at
the repo root, while a guide under `docs/` keeps the relative path its source already uses.
The folder is replaced on every publish, so an image deleted from the source does not linger
in the binaries repo.

**A two-column screenshot table divides its width by the longest caption line and the longest
single word in each column.** GitHub lays a table out at `width: max-content` capped at the
page width, so a column whose longest caption renders wider than the 640 px screenshot above
it, or whose longest word renders wider than the other column's, takes width from the other
column and the other column's pictures come out smaller. The screenshot table in `README.md`
and `README.binaries.md` therefore keeps both columns the same in both measures: the bchdemo
and dungeon captions are the same width, and the longest words (Contrapunctus, demonstrating)
match, so the pictures come out the same size in both columns at any window width.

The PRG and the two REU images are written with `Split-Path -Leaf`, so all three land at
the binaries repo's **root** — the `build/` and `reu/` directories exist only in the source
repo, and the published text names them without a directory for that reason.

**The shipped guides are listed; the rest of `docs/` stays private.** `$guides` names the twelve
(`edit`, `gordonpaint`, `gortris`, `grknoid`, `gordonbasic`, `prolog`, `dungeon`, `musedit`, `sidplay`, `reufs`, `c`, `c-reference`) — the
programs this image carries, the language guides, the Prolog adventure and the file manager's. The kernel reference, `memory-map.md`, `syscall.md`, the build
notes and the tutorial are developer material and do not travel. `docs/` is *replaced* on each
publish, never merged, for the same reason `docs/img/` is: a doc that leaves the set must not
linger.

The guides cross-reference those developer docs, so each copied guide is written with its
`*.md` links filtered: a link to a doc that does not ship becomes the bare name in code font
(`` `dynamic-libraries.md` ``), so the sentence still reads and no published page carries a
link it cannot resolve. Images and `../NOTICE` are kept — they ship. The publish then
resolves *every* link in the *whole* published tree (a `README.md`
or `quickstart.binaries.md` line pointing at a missing doc is the same defect) and stops with
the list before committing, so nothing dead reaches the binaries repo. The names it
neutralised are printed on the way past.

`gordonOS-demo.mp4` sits in the clone but is not in this list. Publishing commits whatever
the clone holds (`git add -A`), so a file placed there by hand survives a publish untouched.

⚠️ **A guide's link may only point at something that ships.** That set is the twelve guides,
`docs/img/`, `../NOTICE` and `LICENSE.md` at the root. A
link to any other `.md` is neutralised at publish time rather than broken, and every other
relative link is resolved — the publish exits with the list. So a guide that cites a developer
doc states the fact in its own words instead of linking it. Relative links are the second
trap: a root-level file and a guide under `docs/` address the same image differently, which is
why `docs/img/` is the shared spelling rather than the root.

### The test suites

[tests/README.md](../tests/README.md) covers both: **py65** tests of kernel routines and
library entries (`python tests/run_py65.py`, no emulator window; `--shard I/N` runs one
share of the suite, `--base DIR` also compares against an earlier build, which is how a
layout change is shown not to change behaviour) and scripted **VICE** sessions (`tests/vice/*.py`: the broad session,
`musedit` playback, `basic`, the shell's printed text with and without `shell.msg`,
`prolog-paths.py` for the Prolog interpreter, screenshots) that boot a copy of a scratch
REU image and write a log to diff between two builds.

**The Prolog interpreter's tests** run through the real task image under py65
(`tests/py65/prolog_*.py`), with the kernel API served by
[tools/py65prolog.py](../tools/py65prolog.py): the reader and writer, unification, the
console, the built-ins, arithmetic, the database and its REU file, the collector, the
limits, grammar rules and the keyboard. Two corpora run through the built task as
sessions: `tests/prolog/` (the answers a program must print, compared with `.expected`)
and `tests/prolog/bench/` (the same format, timed: `prolog_bench.py`). A task this size
is an overlay set, so those tests also cover `overlay.lib` and the window. In VICE the
interpreter has the tail of `tests/vice/smoke.py` (`run prolog`, one query, `halt.`)
and the session in `tests/vice/prolog-paths.py`.

**Testing in VS Code.** With the Python extension installed (recommended in
`.vscode/extensions.json`), the Testing sidebar (flask icon) discovers
[`tests/test_project.py`](../tests/test_project.py) through unittest settings in
`.vscode/settings.json`:

- **TestBuild** builds the kernel/tasks, writes the size report and runs the layout and
  budget gates;
- **TestSourceGates** exposes the fast source, documentation, host-fuzz and
  documentation-fact checks;
- **TestCPy65** and **TestPy65** expose every `tests/py65/*.py` script as a runnable
  test (build outputs are created on demand if missing; `diff_relocated.py` is shown as
  skipped because it needs `--base`);
- **TestViceSmoke** runs the quick VICE session when `x64sc` and a display (or
  `xvfb-run`) are available.

The same tests run headless with `python -m unittest discover -s tests -p "test_*.py"`
(or select one class/method with `tests.test_project.Test...`); the sharded
`tests/run_py65.py` runner remains available for CLI/CI use.

### Driving the emulator from a script

`tools/` carries four VICE automation helpers for checking behaviour without typing at
the window. Three drive the running `x64sc` through Win32 `P/Invoke`, so they are
Windows-only, and they press keys slowly and **hold** them: the OS's own keyboard scan
runs at ~60 Hz and misses an instant press.

| Helper | What it does |
|---|---|
| `shots.py` | drives VICE through its **binary monitor** and captures the README's screenshots |
| `vice-drive.py` | the **worked example** of driving VICE: `launch` (visible) / `type` / `key` / `fb` / `cmp`. Read its header before writing any VICE code -- it records the three dead ends (KERNAL keybuf, window keystrokes, modifiers) so they are not rediscovered |
| `shots.py` | the README's screenshots, on any host: drives VICE's **binary monitor** (`-binarymonitor`), which halts the machine for every command, so a poke into the kernel's key ring or its `keybHeld` level lands exactly as the keyboard IRQ would write it. `python3 tools/shots.py [name...]` re-takes them into `docs/img/`, `--list` names the shots |

⚠️ VICE's own `-keybuf`, and the monitor's `KEYBOARD FEED`, put text in the **KERNAL's**
keyboard buffer at `$0277`. GordonOS replaces the KERNAL and scans the matrix itself, so
both are silently ignored — a driver for this OS has to reach its own input state, which
is what `shots.py` does.

### Reverse-engineering a C64 binary

Three helpers answer "what does this program actually touch?" without typing at an
emulator window. They take a `.prg`, are independent of the build, and pair with each
other - `c1541 -attach <image.d64> -extract` (from the VICE in `.vscode/settings.json`)
gets the file out of a disk image first.

| Tool | What it does |
|---|---|
| `dis6502.py` | recursive 6502 disassembler (`--entry XXXX`): follows JSR/JMP/branches, harvests the handlers a program installs through the KERNAL/hardware vectors (a program that switches handler per mode keeps them there, and an IRQ entry is unreachable any other way), then reports the address ranges nothing reaches and every decoded instruction that touches VIC/CIA/SID/KERNAL. `--all` prints the listing; **`--asm`** writes the listing to keep - instructions where the walk reached them, `.byte` runs elsewhere - which is how `reference/sideditor64.asm` was produced |
| `dis6502-linear.py` | the same bytes through **py65**'s disassembler (`pip install py65`), walking linearly - full coverage, and the independent check on `dis6502.py`'s opcode table |
| `scan-prg.py` | byte-pattern scan: every occurrence of an interesting address pair with its surrounding bytes, plus the ASCII strings |

The recursive walk is the trustworthy one but partial: code entered through a
`JMP (indirect)` table is invisible to it, so a hit that only `scan-prg.py` sees is worth
checking by hand before believing it. The same applies to the `.byte` runs in an
`--asm` listing: they are the bytes the walk did not classify, which is not the
same as data - a routine entered only from a jump table appears there as bytes.

### Auditing the kernel's claims and the pool's state

These helpers check things the build cannot, all by reading the **built** kernel
(`build/gordon-os.prg` and `build/main.sym`) rather than the source alone — so build
first; the clobber auditor warns when a source file is newer than the PRG it is reading.
None is a build gate: the first two produce judgement calls a human confirms, and the
answer is usually a corrected comment rather than changed code; the third produces
numbers to compare before and after a change.

| Tool | What it does |
|---|---|
| `audit-clobbers.py` | checks the kernel's X, Y and A preservation claims against the emitted code, with a path-sensitive walk of the control-flow graph; `--all` lists the claims that hold, `--callers` flags a carried register read after a call, `--probe NAME` prints one routine's verdicts, `--selftest` re-checks the analysis itself |
| `vsf-pool-audit.py` | reads a VICE `.vsf`, prints the pool's owners and cross-checks them against the pool **bitmap**; `--diff A.vsf B.vsf` compares two snapshots, `--list` prints the module directory |
| `measure-cycles.py` | runs the built kernel under **py65** and counts the cycles of its hot paths: `switchTask` (a task switching to itself, two tasks, with and without a ZP window), the IRQ prologue, `kbPoll`, `findNextAlive`, `printChar`/`blitChar`/`fontGlyph`, the scrolling `printChar`, `reuWait`, `fsread.lib`'s `kReuDirEntry`, the NMI frame tick (idle, a colour change, eight sprites, a frame hook, late), the loader (`dlLoadCore` on two generated fixture files with its relocation checked byte for byte, a failing pool search, `dlEvict` with and without a program-RAM block) `printString`, and `overlay.lib` on `ovltest.com` (two overlay changes and a resident entry, through `tools/py65overlay.py`). An emulated REU really performs each transfer against a copy of `reu/REU.bin` and charges one stall cycle per byte; kernel state is set by hand per path, not booted. It also checks the text path: `blitChar` and `fontGlyph` are run for all 256 screen codes against the font bytes in the image, and a mismatch exits 1. `--only switch\|irq\|text\|scroll\|reu\|dir\|frame\|load\|string\|overlay` runs one group, and `--max <file>` checks every measured path against a ceiling — that is the CI form (`.github/workflows/build.yml`) and the file is [cycle-ceilings.json](../tools/cycle-ceilings.json): a path over its ceiling, or a ceiling that matches no row, exits 1, and raising a number is a deliberate commit. The emulated machine itself -- the PRG + REU + symbols loader, the REU/DMA model and the kernel-state helpers it and `tests/py65/*` both use -- lives in [py65kernel.py](../tools/py65kernel.py), so a cycle figure and a test always describe the same hardware. Run it with the `.venv` python |

**A clobber list is a contract, and the assembler cannot check one** — it sees no
registers. `audit-clobbers.py` extracts the claims from the headers in `src/kernel/` (X,
Y and A, in the phrasings the kernel uses: a `Clobbers:` list that omits the register,
"X and Y preserved", "Returns length in Y") and searches the graph from each claimed
routine: a register writer makes the path dirty (`tax`/`tsx`/`ldx`/`inx`/`dex` for X,
`tay`/`ldy`/`iny`/`dey` for Y, the accumulator reads for A); the save/restore idioms
clean it again per path (`stx addr` ... `ldx addr`, `sty`/`ldy`, `pha` ... `pla`, and the
`txa/pha` ... `pla/tax` pairs); a `jsr` to a routine that clobbers the register dirties
it, resolved recursively through `$E000` jump-table entries; and the claim is **SUSPECT**
when some exit (`rts`/`rti`/`brk`, or an indirect `jmp`) is reached dirty. A claim is only
attached to the label directly below it — nothing but comments and directives in between
— so a call-site note is never read as a later routine's header.

`--callers` asks the other half of the question. For every `jsr` to a routine that
clobbers X or Y it looks for a *read* of that register before any reload, which is the
shape of a caller keeping a live value where the callee does not preserve it. It scans
the addresses reachable from the symbol table, never the image linearly — a data block
desynchronises a linear decode into phantom calls — and annotates each hit with the
callee's own header line naming the register, because the common false positive is a
value the callee *returns* (`kGetCursor` gives row in Y, `kByteToDec` the length in Y,
`scanKeyboardHw` the key index in X). A is left out of that mode: nearly every
instruction reads A, so no window test can tell a carried value from a scratch one.

`--probe NAME` prints one routine's verdicts per register, and `--selftest` re-checks the
analysis against a table of routines settled by hand: the known clobberers must still
classify as clobbering and the known preservers as preserving, so a toolchain change
cannot quietly turn the screener into a rubber stamp. It judges claims, not code — a
routine that promises nothing is not audited, an unrecognised tail call is invisible, and
only the phrasings it knows are matched, so a SUSPECT is a reading list and never a
verdict. The kernel writes no A-preservation claim at all, so that pass reports zero.

**`pool` cannot see a placement fault: its rows come from the tables, and the bitmap is
the only witness.** `vsf-pool-audit.py` parses a save-state's module directory (which
starts at the `MAINCPU` name; each module is a 16-byte NUL-padded name, a 2-byte version
and a u32 LE size that includes the 22-byte header), locates C64 RAM inside the `C64MEM`
module by comparing the image at `$0801` against the built PRG, and prints the scalars,
the task slots and the owners — dynamic tasks with their code range and program RAM,
libraries, malloc blocks. It then cross-checks those owners against the bitmap:

- **STOLEN** — a live owner's page the bitmap calls free. The next allocation hands it
  out and writes over its owner's code.
- **STRANDED** — a used page no live owner claims: pool space lost until a reboot.

A task in `TA_SWAPPED`/`TA_DEAD` holds no pages, and a malloc block with `mallocSwapped`
set had its pages freed on swap-out, so both are excluded — otherwise every ordinary
swap-out would read as a fault. `--diff` is what makes a fault the tables hide visible:
it prints the RAM differences, the scalars that moved, the **owner-table rows** that
changed and the pool report for each snapshot, so an unchanged table beside a bitmap
that gained a used page is a leak, and an owner whose range the bitmap no longer marks is
a theft.

### In the running system

The shell is the first debugging tool: `ps` (ids, addresses, sizes, `shared`/`swp`),
`pool` (the pool map), `dir` / `type` (the REU filesystem), `view <id>` (switch the
display to a task's screen), `kill` / `pause` / `resume` / `prio`, and `speed`.

Three runtime self-tests ship in the image and are worth running after a change to the
subsystem they cover:

- `fstest` — the FS bank-boundary test, which exercises the chunked DMA paths and
  the 24-bit offset arithmetic against `fscross.bin`.
- `ipctest` — the `ipc.lib` channel test: two thread producers, both consumed
  interleaved, so backpressure and channel recovery after a sleep are exercised. The
  expected result is `ipc PASS`.
- `mtest` — the 1351 readout (`docs/lib-mouse.md`): the POT registers, the
  position's low six bits, the distance moved since the last sample and the button
  lines, refreshed while it runs. It talks to the hardware itself, so it is the check
  for the machine side of the mouse, which no amount of reading can settle.

For a fault the shell cannot reach (a hang before the prompt), `build/gordon-os.dbg`
maps every address to its source file and `build/main.sym` holds the symbols.

> A `$D020` write is repainted by the scheduler every tick, so it is not a usable
> breadcrumb from kernel code — use a freeze trace (`sei` / `jmp *`), guarded so it
> skips the first boot instance.

---

## 8. Assets and their generators

The data that ships in the image is generated from something readable, and every
generator lives in `tools/`:

| Asset | Source of truth | Generator | Seeded by |
|---|---|---|---|
| Charsets `charsets/*.fnt` | the C64 chargen ROMs (`chargen-901225-01.bin`, `pet80col-901640-01.bin`); `prolog.fnt` is `gordon.fnt` with `_` at `$60` and `\` at `$A0` drawn in by the script | `seed-font.ps1` | `$assets` in `build-reu.ps1` |
| Sprite sheets `assets/sprites/*.spr` | the ASCII art `assets/sprites/*.txt` | `gen-sprites.py` | `$assets` in `build-reu.ps1` |
| Music `music/*.mus` | the generator's own score format (`--build`), a MIDI file (`--from-midi`), or `--decode` to read one back | `gen-mus.py` | every `music/*.mus` |
| BASIC corpus `src/corpus/*.bas` | the plain-text BASIC program | `gen-corpus.py` | every `src/corpus/*.bas` |
| Banners `src/banners/*.bnr` | an image file | `img2bnr.py` (Pillow) | every `src/banners/*.bnr` |
| Pictures `assets/pics/*.pic` | the source image `assets/pics/*-src.png`, which names its own conversion: `-mc-` before `-src` (or a leading `mc-`) is multicolour, `-dither-` error-diffuses (optionally `-dither45-` for 45%) | `img2pic.py` (Pillow) | `$assets` in `build-reu.ps1` |
| UI band `assets/ui/gpui.bin`, `gpuimc.bin` | the ASCII art `assets/ui/gpui.txt`: one 16x16 picture a tool, the last two being the MODE tile's two faces | `gen-ui.py --mode std` / `--mode mc` | `$assets` in `build-reu.ps1` |
| musedit's text `assets/ui/musedit-msgs.bin` + `src/tasks/dynamic/musedit-msgs.inc` | `assets/ui/musedit-msgs.txt`: one quoted string a line, in slot order; and `assets/ui/musedit-mnems.txt`: one quoted mnemonic a line, in id order, whose line number is the id the grid prints it under | `gen-musedit-msgs.py` | `$assets` in `build-reu.ps1`, and `-Check` in `build-tasks.ps1` |
| the shell's text `assets/ui/shell-msgs.bin` + `src/tasks/dynamic/shell-msgs.inc` | `assets/ui/shell-msgs.txt`: one quoted string a line, in slot order — a message longer than a slot is split across consecutive entries that the shell prints one after the other | `gen-shell-msgs.py` | `$assets` in `build-reu.ps1` (as `shell.msg`), and `-Check` in `build-tasks.ps1` |
| BASIC's text `assets/ui/basic-msgs.bin` + `src/tasks/dynamic/basic-msgs.inc` | `assets/ui/basic-msgs.txt`: one quoted string a line, in slot order -- the nineteen error messages first, in EhBASIC's error-code order (code = 2 x index); `B_*` lines are ASCII with `\r`/`\n` escapes, `BS_*` lines screen codes | `gen-basic-msgs.py` | `$assets` in `build-reu.ps1` (as `basic.msg`), and `-Check` in `build-tasks.ps1` |
| `pan`'s test pattern `assets/gfx/pan.wid` | the generator itself: a 640 x 400 grid with diagonals and each 64 x 80 block labelled with its column and row digits, in the hires bitmap's cell order 80 cells wide | `gen-pan-pattern.py` (`-Check` says whether the file is current) | `$assets` in `build-reu.ps1` |
| musedit's piano `src/tasks/dynamic/musedit-glyphs.inc` | one geometry at the top of the generator: eight octaves over the 40-cell width, so a key is 5.7 px wide and every octave edge falls on a cell edge. The cell bytes and the two hit tables are derived from that one geometry, so a glyph and the key it answers cannot disagree | `gen-musedit-glyphs.py` | `-Check` in `build-tasks.ps1` (it is compiled into the task, so nothing is seeded) |
| musedit's tempo table `src/tasks/dynamic/musedit-tables.inc` | `src/libs/sidplay.inc` — the player's own `DataTempoTable`, **parsed and copied** rather than restated, so the editor's triplet base is the player's byte for byte | `gen-musedit-tables.py` | `-Check` in `build-tasks.ps1` (compiled into the task) |
| Animation `assets/anim/<film>/*.anm` + `<film>.inf` | a video that is **not** in the tree — see below | `gen-anim.py` (Pillow; the frames are extracted with an FFmpeg first), which is also where the colour / greyscale / tone-curve choice lives | every `assets/anim/*/` `*.anm` and `*.inf` |
| Batch scripts `src/batch/*.bat` | the script itself, one command per line | — | every `src/batch/*.bat` |

Four of those folders are swept by filename, so adding a file is enough. A charset or
a **shared** sprite sheet has to be added to the `$assets` array in `build-reu.ps1` as
well — that array is the only hard-coded asset list.

**`tools/build-assets.ps1` re-runs every generator whose source is in the tree, and
`build-reu.ps1` calls it before it seeds.** That is what makes F5's "fresh REU" flow
write an image from the art as it stands now — charsets, sprite sheets, the UI band,
the pictures and the BASIC corpus — instead of seeding whatever the committed binaries
happened to be. It draws the line between two failures: a generator that ran and FAILED
means the source is malformed and stops the build, while a missing interpreter (or
Pillow, which only `img2pic.py` and `img2bnr.py` want) only skips that step, so a clone
without Python still builds from the committed files.

Three artefacts are **not** regenerated, because the tree holds no source for them:
`music/*.mus` (written from a score or a MIDI that is not committed), `src/banners/*.bnr`
(written from an image that is not committed) and the animation chunks under
`assets/anim/` (converted from a video that is not committed). Their committed files are
what ships, and `build-assets.ps1` says so on every run rather than passing over it in
silence.

Regenerating a film is therefore a host-side job: extract the frames with an FFmpeg, then
run `tools/gen-anim.py` over them. The full recipe — including how to produce a film in
**colour**, in **greyscale** and at different **tone curves** — is in
**[pic-format.md](pic-format.md)** → *The `.anm` film container*.

---

## 9. Common jobs

**Add a task or a command** — `tools/new-task.ps1 -Name <name> -Kind tsk|com` writes a
wrapper `.asm` and a body `.inc` that build and run as they stand, appends the entry to
`tools/tasks.json` and regenerates the pipeline files; then `Build dynamic tasks + REU`.
By hand it is the same: the two files plus **one** manifest entry. Full walkthrough:
[writing-relocatable-tasks.md](writing-relocatable-tasks.md) §8 (a `.tsk`), §9 (a
`.com`), §10 (the manifest); a guided version of the same thing is
[tutorial.md](tutorial.md).

**Add a library** — the same manifest entry with `kind: "lib"`, plus an id in
`task-header.inc` and its row in the descriptor tables in `src/main.asm`;
`check-lib-ids.ps1` fails the build if the two disagree. See
[dynamic-libraries.md](dynamic-libraries.md).

**Add or change a kernel routine** — put it in the owning `.inc`, add the jump-table
entry in `src/kernel/jumptable.inc`, and pin its address with an `.assert` in
`src/main.asm`. Then update the heading in `kernel.md` and the row in
`kernel-call-inventory.md` — `verify-jumptable-docs.ps1` and
`verify-inventory-docs.ps1` are the gates. Watch where the bytes go:
[kernel-fragmentation.md](kernel-fragmentation.md) has the free runs, and
`verify-map.ps1` pins the totals.

**Change an `.inc` that the kernel imports** — add it to `project-config.json` →
`sources` if it is new, then `VS64: Build`.

**Check the image really holds your build** — `check-reu-current.ps1` (and
`check-reu-fs.ps1` for its internal consistency).

**Rebuild everything** — the **Prepare fresh REU** task, or F5 →
*Build & Launch with fresh REU*.

**Publish** — the **Publish binaries** task, or the F5 configuration, which snapshots
`build/gordon-os.prg`, `reu/REU.bin` and `reu/REU-C64U.bin` (so a kernel build running
beside it cannot half-remove one), copies them plus the published README/quick-start,
`NOTICE`, `LICENSE.md` and the guides in `$guides` into a local clone of the public binaries
repo, commits and pushes. `-SkipPush` commits without pushing.

---

## 10. Troubleshooting

| Symptom | Cause |
|---|---|
| `KickAss.jar not found at:` with an **empty** path | `.vscode/settings.json` is missing — copy the sample (section 2) |
| `cc-build: cc65 not found ...` | cc65 is not installed, or neither `CC65_DIR` nor `vs64.cc65InstallDir` points at it (the path may name the cc65 root or its `bin`, and must hold `cl65`) |
| `cc-build: gos.lib not found beside ...` | the cc65 folder has no `lib/gos.lib` and no `../lib/gos.lib` — the upstream cc65 tag and distro packages lack the `gos` target; run `tools/bootstrap-toolchain.ps1` (downloads the prebuilt release archive for the host OS, or builds it with `-FromSource`) or point `CC65_DIR` at an extracted release archive (quick-start.md → *cc65 on Linux/macOS/Windows*) |
| `python3: No module named pip`, or `No module named py65` | Debian/Ubuntu ships no `pip` outside a venv: install `python3-venv`, create `.venv` and install Pillow / imageio-ffmpeg / py65 into it (section 2) |
| `VICE not found at: ... (vs64.viceExecutable)` | the same file, with a path set but wrong |
| VICE starts and vanishes in a moment (F5 looks like it does nothing) | VICE cannot load its C64 ROMs — it exits with `Couldn't load kernal ROM`. Debian/Ubuntu's `vice` is `+dfsg` and ships none: install them where VICE looks (`~/.local/share/vice/C64/`) or pass `-directory` via `vs64.viceArgs` (quick-start.md → *Prerequisites*). VS Code running as a **snap** also hides `~/.local/share/vice` because its `XDG_DATA_HOME` is redirected, so the same failure is likely there |
| `Missing build/build.ninja` | the project has not been generated by VS64 yet (`build/` is gitignored) |
| `build/build.ninja asm rule is not recognized` | VS64 changed the rule it generates; update `tools/build-kernel.ps1` |
| A change has **no effect at all** | the REU image is stale — the launch flow you used does not rebuild tasks, and VICE wrote the old image back on exit. Use *fresh REU*, or `del <name>` and re-seed |
| `? no fs or not found`, or an old binary runs | the same cause; `check-reu-current.ps1` confirms it directly |
| an old binary still runs after you edited a task | `tasks-out/` was stale: `build-reu.ps1` refuses to seed it and `check-reu-current.ps1` prints `STALE` — run `build-tasks.ps1`, then `build-reu.ps1` |
| `? no space in pool` while `pool` shows free pages | a *placement* problem, not a space one — `pool`'s rows come from the tables, not the bitmap. See [programmers-guide.md](programmers-guide.md) § Pool fragmentation and [limitations.md](limitations.md) §3 |
| `needs a 16mb reu` on the top row at boot | no REU, or one smaller than 16 MB: VICE needs `-reu -reusize 16384` and the image attached, the Ultimate a 16 MB REU setting |
| Rewriting the image fails | VICE still has it open — close the emulator |
| The build stops at a lint | read the message: it names the line and, where there is one, the constant to use. `fs-lint: allow` marks a deliberate FS-offset case |
| `Made N asserts, M FAILED!` in the output but the exit code is 0 | you invoked KickAssembler directly — go through `build-kernel.ps1` / `build-tasks.ps1`, which route through `tools/kick.ps1` |

---

## 11. Source layout

Every folder of the tree and the files a contributor touches.
[architecture.md](architecture.md) describes the source files one by one.

```
gordon-os/
├── build/                 Build output (gordon-os.prg, .dbg, .info, main.sym, build.ninja)
├── charsets/              PET/C64 font sources (gordon.fnt, prolog.fnt, c64low.fnt,
│                          c64uppr.fnt, chargen ROMs) and fonts.map -- the extension-to-font
│                          pairs `edit` reads (seeded hidden and read-only)
├── assets/sprites/        Sprite sheet sources: *.txt (ASCII art, the source of
│                          truth) next to the *.spr the VIC reads; add a sheet to
│                          the $assets array in tools/build-reu.ps1 to ship it
├── assets/ui/             UI band sources: gpui.txt (ASCII-art tool pictures, the
│                          source of truth) next to the gpui.bin and gpuimc.bin
│                          that grpaint reads into its palette band (one file per
│                          mode); shipped by the same $assets array. musedit's text
│                          lives here too: musedit-msgs.txt (every string it prints)
│                          and musedit-mnems.txt (the 49 command mnemonics) generate
│                          musedit-msgs.bin, shipped as the REU file `msgs`.
│                          The shell's own text is shell-msgs.txt -> shell-msgs.bin
│                          (the REU file `shell.msg`) + shell-msgs.inc, and
│                          BASIC's basic-msgs.txt -> basic-msgs.bin (the REU
│                          file `basic.msg`) + basic-msgs.inc
├── assets/pics/           Picture samples: hires.pic, mc.pic, alf.pic and
│                          alfgs.pic (a photograph, colour and greyscale) -- the
│                          .pic format, docs/pic-format.md -- shipped by the same
│                          $assets array, next to the PNGs tools/img2pic.py writes
│                          them from (a source named *-mc-src.png is multicolour,
│                          *-dither45-src.png is error-diffused at 45%) and
│                          alfpic.png, the photograph the two ALF sources were cut
│                          from and graded
├── assets/anim/           Animation films: one folder per film, holding its chunks
│                          (*.anm, each a run of whole 10032-byte .pic records) and
│                          its manifest (*.inf) -- the .anm container is
│                          docs/pic-format.md, and the seeder globs *.anm/*.inf
│                          here. llama/ is the bundled 360-frame film:
│                          `run granim llama`
├── assets/gfx/            Picture sources too wide for a screen: pan.wid, the
│                          640×400 pattern `run pan` pans across (the seed
│                          globs it; tools/gen-pan-pattern.py writes it)
├── music/                 COMPUTE!'s Enhanced Sidplayer tunes (*.mus, seeded raw
│                          into the REU FS: commodo, fsonata, seffsng, tambrn, tetris and the
│                          archive's ringmod, syncmod, layla and daytrip, plus grknoid's
│                          katmand, immig and firstdt, and this repository's own two-chip
│                          pairs cpcts12 (Bach's Contrapunctus XII rectus) and cpcts04
│                          (Contrapunctus IV from The Art of Fugue))
├── docs/                  Design docs -- README.md's Documentation table indexes
│                          them: guides (quick-start.md, tutorial.md, games.md,
│                          architecture.md, development.md, programmers-guide.md,
│                          writing-relocatable-tasks.md, dynamic-libraries.md),
│                          C guides (c.md, c-reference.md),
│                          references (kernel.md, syscall.md, memory-map.md,
│                          kernel-fragmentation.md, kernel-to-lib-survey.md,
│                          pic-format.md, c64_1750_REU_programming_guide.md and the
│                          lib-*.md call references), the call inventories
│                          (kernel-call-inventory.md, library-call-inventory.md),
│                          application guides (gordonbasic.md, prolog.md,
│                          dungeon.md, gordonpaint.md, edit.md, gortris.md,
│                          grknoid.md, musedit.md, reufs.md), then
│                          bugs.md (open bugs), bugs-archive.md (fixed bugs:
│                          symptom, mechanism and fix), features.md,
│                          limitations.md, future-improvements.md and LICENSE.md,
│                          and img/ the screenshots every doc embeds
├── reference/             Third-party sources we ported from or measured against,
│                          kept verbatim: ehbasic-original.asm and
│                          ehbasic-editline.asm, filesys.asm, minimon.asm,
│                          sidobj64.asm, sideditor64.asm, tetris/ (with its
│                          UPSTREAM.md) and the two Sidplayer notes
├── removed/               Source kept for reference: kernel-indirectcall.asm,
│                          kernel-reu-swap-verify-retrigger.asm, sprdemo-modes.inc
├── reu/                   REU.bin (pre-seeded image for VICE at -speed 200) and
│                          REU-C64U.bin (the same image declaring speed 100, for a
│                          C64 Ultimate)
├── src/
│   ├── main.asm           Entry point, BASIC loader, import order, kernel data
│   ├── batch/             Batch scripts seeded into the REU FS (boot.bat + any *.bat you add)
│   ├── banners/           Custom-glyph banner sources (*.bnr, seeded into the REU FS)
│   ├── corpus/            Tokenized BASIC programs (*.bas, seeded — regenerate with tools/gen-corpus.py)
│   ├── c/                 C task sources (*.c, host-only: compiled by tools/cc-build.py, never seeded)
│   ├── clib/              The C runtime and bindings: crt0.s, zeropage.s, args.s,
│   │                      write.s, read.s, waitkey.s, fsres.s, charset.s, conv.s, conv_common.s, heap.s, heapvars.s, stdio_heap.s,
│   │                      file_*.c and gosfile.h (task-local REU-fs stdio hooks; include/gosstdio.h extensions),
│   │                      ipc_claim.c/ipc_release.c/ipc_owner.c (cooperative IPC C wrappers),
│   │                      fmtvars.s, printf.s, sprintf.s, puts.s, atoi.s, fp.s, fpstr.s,
│   │                      start.s, gosdata.s, gossys.s, errno.c,
│   │                      gos.spec and libc.spec (the binding tables), generated gos.s
│   │                      and libc.s, shims.s, include/gordonos.h (generated) and
│   │                      include/gordonos_extra.h
│   ├── libs/              Shared-library sources -- the assembly .lib binaries (the C-built stdio.lib is under clib/)
│   │   ├── time.asm         clock library
│   │   ├── fsread.asm       filesystem, read half (find/load/open/readAt/dirEntry)
│   │   ├── fswrite.asm      filesystem, write half (format/save/delete/rename/create/writeAt)
│   │   ├── gfx.asm          bitmap graphics library
│   │   ├── fp.asm           floating-point library
│   │   ├── fp.inc           fp.lib opcode + scratch definitions
│   │   ├── string.asm       string/hex library (strlen/strcpy/strcmp exact+wildcard/byteToHex...)
│   │   ├── sid.asm          Sidplayer library (kSidPlay/kSidHush; imports sidplay.inc)
│   │   ├── ipc.asm          IPC library (kIpcPost/kIpcPick: byte rings + REU block frames + cooperative ownership/mailbox)
│   │   ├── sprite.asm       sprite library -- sheet/frame/pos/reg/collide, per-task state
│   │   ├── sprmult.asm      sprite multiplexing -- sixteen virtual sprites on eight slots
│   │   ├── mouse.asm        mouse library (lib 8) -- the Commodore 1351
│   │   ├── mouse.inc        mouse.lib's protocol and scratch definitions
│   │   ├── joy.asm          joystick library (lib 10) -- either control port
│   │   ├── joy.inc          joy.lib's opcode and direction/fire bits
│   │   ├── screen.asm       screen library (lib 11) -- kShareScreen and the surface calls
│   │   ├── overlay.asm      overlay library (lib 13) -- kOvInit / kOvChange: a task's own
│   │   │                    code brought from the REU into a window in its image
│   │   └── sidplay.inc      .mus player body -- the Sidplayer itself
│   ├── kernel/
│   │   ├── kernel.asm     Kernel main file (jump table at $E000)
│   │   ├── kernel.inc     Constants, zero-page labels, TCB offsets
│   │   ├── kernel-shared.inc Kernel constants the TASK build shares (imported by both, defined once)
│   │   ├── kernel-vars.inc Cursor state, semaphores, blink tick
│   │   ├── jumptable.inc  Jump-table vector declarations
│   │   ├── syscalls.inc   SYS_* syscall numbers (imported by the kernel *and* the task build)
│   │   ├── init.inc       Boot sequence, REU detection, TCB init
│   │   ├── warm-boot-reset.inc Warm-reboot entry (reclaims libraries + all sprite state)
│   │   ├── scheduler.inc  Context switch, round-robin, ZP DMA
│   │   ├── irq.inc        IRQ handler, keyboard scan
│   │   ├── nmi.inc        NMI entry + frame service (timer A), the whole chain
│   │   ├── syscall.inc    Syscall dispatcher + all 14 implementations
│   │   ├── slot-shadow.inc Per-slot ZP shadow clearing at spawn
│   │   ├── frame-state.inc Per-task frame state: fine scroll, hook, split request
│   │   ├── frame-scroll.inc The displayed task's fine scroll + frame hook, splitGate
│   │   ├── frame-split.inc timerNmi, hookRun and splitArm -- line to timer-B count
│   │   ├── frame-timer.inc The frame timer: fire line, per-task on/off time
│   │   ├── screen-io.inc  Clear/print/cursor/scrolling + surfDisplayed
│   │   ├── keyboard.inc   Keyboard scan, ring buffer, F-keys
│   │   ├── screen-mgmt.inc Surface allocation/sharing/view switching
│   │   ├── screen-lock.inc lockScreen + unlockScreen
│   │   ├── scroll-region.inc Per-surface scroll region (kSetScrollRegion)
│   │   ├── scroll-slot.inc scrollScreenSlot — background-surface scroll
│   │   ├── char-shadow.inc Opt-in per-surface screen-code shadow
│   │   ├── semaphore.inc  semWait + semSignal
│   │   ├── task-util.inc  getTaskName
│   │   ├── reu.inc        REU DMA routines
│   │   ├── reu-fs.inc     REU filesystem (find, DMA range, load, 24-bit offset) + the spawn-time workspace clear
│   │   ├── fs-offset.inc  REU FS 24-bit offset macros (imported, emits no bytes)
│   │   ├── dynload.inc    Dynamic task loader (dynLoad, dynFree, pool eviction + restore)
│   │   ├── poolevict.inc  Pre-evict (code + RAM + eager libs) — ABI-frozen block
│   │   ├── pool.inc       Task-pool geometry (single source of truth)
│   │   ├── task-header.inc Dynamic task/library header ABI (magic, version, flags, libMask bits)
│   │   ├── abi-check.inc  The header's interface version -- refuse a task built for another
│   │   ├── pool-top.inc   Library pool placement + caller-eviction accounting
│   │   ├── malloc.inc     Page-granular heap (kMalloc/kFree)
│   │   ├── lib.inc        Dynamic library loader (libLoad/libFree)
│   │   ├── lib-hold.inc   kLibHold — keep one library, release the rest
│   │   ├── libstubs.inc   Lazy library stub vectors
│   │   ├── font-help.inc  REU-only font helpers (bootFontResolve/fontGlyph)
│   │   ├── font-glyph.inc The font's glyph DMA into its one-glyph window
│   │   ├── readstr-resume.inc readString's resume point (a blocking read is re-entered)
│   │   ├── reu-go.inc     REU transfer start/complete
│   │   ├── reu-run.inc    The REU transfer queue's run loop
│   │   ├── cursor-helpers.inc Load-cursor helpers (kernel.asm chain tail)
│   │   ├── cursor-find.inc Cursor slot lookup for the per-surface cursor state
│   │   ├── math.inc       16-bit mul/div
│   │   ├── gfx.inc        Bitmap plotting, surface alloc/free, mode switch
│   │   ├── sprite.inc     Sprite shadow, per-frame commit, per-task hand-over
│   │   ├── sprite-commit.inc The commit itself: shadow -> $D000-$D02E, once a frame
│   │   ├── spr-install.inc Hand a task's sprite state over with the display
│   │   └── text-blit.inc  Bitmap glyph blitter (blitChar)
│   └── tasks/
│       ├── tasks.inc      empty placeholder (taskLo/Hi live in kernel-vars.inc)
│       ├── kernel-data.inc Shared kernel-data aliases for task binaries
│       ├── sprite-shadow.inc Shared sprite shadow macros (sprOn/sprColour/...)
│       ├── boot.inc       Boot task (kDynLoad the shell from the REU FS)
│       ├── cmd/           Foreground .com commands (each .asm wraps an .inc)
│       │   ├── ps.asm       task listing
│       │   ├── dir.asm      REU FS directory listing
│       │   ├── time.asm     clock read/set
│       │   ├── kill.asm     terminate a task
│       │   ├── pause.asm    suspend a task
│       │   ├── resume.asm   resume a task
│       │   ├── prio.asm     set priority
│       │   ├── format.asm   format the FS
│       │   ├── type.asm     show file contents
│       │   ├── setfont.asm  load <name>.fnt into the font buffer
│       │   ├── rename.asm   rename a file
│       │   ├── copy.asm     copy a file to a new name
│       │   ├── del.asm      delete files (wildcard)
│       │   ├── attrib.asm   list and set the read-only (+r/-r) and hidden (+h/-h) bits
│       │   ├── compact.asm  pack the FS + reclaim tombstoned slots
│       │   ├── fstest.asm   bank-crossing FS self-test
│       │   ├── ipctest.asm  ipc.lib self-test (byte channels + REU block frames)
│       │   ├── ovltest.asm  overlay.lib self-test: three overlays in ovltest.ovl / ovltest.ov1
│       │   │                (the bodies are ovltest-ov0.inc .. ovltest-ov2.inc)
│       │   ├── ws.asm       per-slot REU workspace self-test (imports ws.inc)
│       │   ├── ws.inc       workspace test body: FRESH / BACK / END across runs
│       │   ├── blink.asm    cursor blink interval
│       │   ├── speed.asm    the machine's speed (scales blink/keyrpt)
│       │   ├── keyrpt.asm   keyboard repeat timing
│       │   ├── sidrst.asm   reset the SID
│       │   ├── mouse.asm    declare the pointer device (`mouse 1351` / `mouse off`)
│       │   ├── mousetest.asm the 1351 protocol readout (`mtest`)
│       │   └── banner.asm   draw a .bnr custom-glyph banner
│       └── dynamic/       Dynamic .tsk task wrappers + bodies
│           ├── shell.asm    shell task (imports shell.inc)
│           ├── shell.inc    Interactive shell body (REPL)
│           ├── shell-msgs.inc generated -- the shell's message strings, from
│           │                assets/ui/shell-msgs.txt (shipped as `shell.msg`)
│           ├── basic-msgs.inc generated -- BASIC's message strings, from
│           │                assets/ui/basic-msgs.txt (shipped as `basic.msg`)
│           ├── basic.asm    EhBASIC dynamic task → basic.tsk (imports ehbasic.asm + basicedit.inc)
│           ├── ehbasic.asm  EhBASIC v2.22p5 interpreter body
│           ├── basicedit.inc Basic bitmap line-editor body (C64 screen-editor nav)
│           ├── sidplay.asm   .mus machine-code music player — loads a tune, calls sid.lib
│           ├── maze.asm     maze demo (imports maze.inc)
│           ├── clock.asm    clock demo (imports clock.inc)
│           ├── edit.asm     editor task (imports edit.inc)
│           ├── edit.inc     full-screen 25×40 editor body: the screen, the keys, undo grouping
│           ├── edit-store.inc the document store: REU record files, the line index gap
│           │                buffer, the record cache, the clipboard, the undo stacks
│           ├── edit-store-defs.inc the store's constants and block layout
│           ├── gfxdemo.asm  spider-web line weave demo (imports gfxdemo.inc)
│           ├── fpdemo.asm   fp.lib showcase — sine+cosine wave demo (imports fpdemo.inc)
│           ├── sprdemo.asm  sprite demo — eight bouncing balls (imports sprdemo.inc)
│           ├── sprmult.asm  sprite multiplexing -- 16 virtual sprites on 8 slots
│           ├── sprmult.inc  multiplexer demo body: the balls, the sort, the schedule
│           ├── ticker.asm   smooth text scroll -- the fine scroll, left or up
│           ├── ticker.inc   its body: the message, the coarse step, the status band
│           ├── pan.asm      a picture wider than the screen, panned
│           ├── pan.inc      its body: the window on pan.wid, the camera, the bounce
│           ├── bars.asm     colour bars from raster splits
│           ├── bars.inc     its body: 17 splits a frame, the bounce
│           ├── sprdemo.inc  sprite demo body: fixed-point physics, ellipse hit
│           │                table, per-frame animation on the kernel's frameCount
│           ├── godzi.asm    ported walker/Godzilla demo (imports godzi.inc)
│           ├── godzi.inc    demo body: 9-bit x walk, two-slot pose animation
│           ├── hnydemo.asm  holiday-tree demo -- task wrapper (imports hnydemo.inc), single-instance
│           ├── hnydemo.inc  demo body: the tree, the lights, asterisk snow, the fugue pair
│           ├── bchdemo.asm  the published playhead drawn -- cpcts04's four voices as a five-bar roll
│           ├── gortris.asm  Tetris port — task wrapper (imports gortris.inc), pinned
│           ├── gortris.inc  game body: 10×20 board, five modes, hi scores, music thread
│           ├── grknoid.asm  Arkanoid-style game — task wrapper (imports grknoid.inc), pinned
│           ├── grknoid.inc  game body: wall + paddle + 8.8 ball, four attract screens,
│           │                hi scores, three-tune music thread
│           ├── grpaint.asm  the 1351 paint program — task wrapper (imports grpaint.inc)
│           ├── grpaint.inc  paint body: canvas, UI band, tools, undo ring, .pic save
│           ├── grview.asm   picture viewer — task wrapper (imports grview.inc)
│           ├── grview.inc   viewer body: the .pic header and its three regions
│           ├── granim.asm   animation player — task wrapper (imports granim.inc)
│           ├── granim.inc   player body: manifest, chunk seam, six paced reads a
│           │                frame, speed-shifted clock, pause if display is lost
│           ├── musedit.asm  the tune editor — task wrapper (imports musedit.inc and
│           │                its three generated includes), pinned
│           ├── musedit.inc  resident body: the entry, the walk and drawing, the key loop,
│           │                the undo stack and the image primitives, with the manager,
│           │                window and 20 OvEntry stubs for the five overlays
│           ├── musedit-ovnote.inc .. musedit-ovplay.inc the five overlay pieces (note, row,
│           │                cmd, file, play): note entry/fill/split/rest and insert, the
│           │                key/row deletes and armed duration, the command picker with
│           │                the bar prompt and link, startup and the tune file, playback
│           │                and the playing-note dots
│           ├── musedit-msgs.inc generated — one M_* id per string in the REU file
│           │                `msgs`, the mnemonic ids, and every message's length
│           ├── musedit-glyphs.inc generated — the piano's glyphs and hit tables,
│           │                from one geometry
│           ├── musedit-tables.inc generated — the editor's copy of the player's
│           │                tempo table, checked against sidplay.inc
│           ├── spirog.asm   spirograph demo — task wrapper (imports spirog.inc)
│           ├── spirog.inc   demo body: hypotrochoid from a sine table, presets
│           ├── prolog.asm   the Prolog interpreter — task wrapper (imports prolog.inc), pinned
│           ├── prolog.inc   the interpreter body: the console, the solver, the database
│           ├── prolog-data.inc the interpreter's memory map (cells, stacks, tables)
│           ├── prolog-db.inc   the clause database: prolog.db, its records and compaction
│           ├── prolog-read.inc the reader: screen codes to terms
│           ├── prolog-solve.inc resolution, backtracking, cut, the control constructs
│           ├── prolog-builtins.inc the built-ins that are not arithmetic
│           ├── prolog-arith.inc arithmetic: is/2, the comparisons, succ/2
│           ├── prolog-files.inc save/1, load/1, consult/1, listing/1
│           ├── prolog-ovb1.inc .. prolog-ovw.inc the ten overlay pieces (ovb1, ovb2, ovc,
│           │                ovd, ovf, ovg, ovp, ovr, ovs, ovw): standard order and the sorts,
│           │                term construction, the database's maintenance, the collector, files,
│           │                the reader, the writer, the prelude's text and the start
│           ├── prolog-prelude.pl the part of the prelude written in Prolog
│           └── prolog-prelude.inc generated — prolog-prelude.pl as screen codes
├── tasks-out/             Built task binaries (*.bin) + temp/ (assemble → shift → check scratch; gitignored)
├── tests/                 The two test suites (README.md: how to run them)
│   ├── run_py65.py        py65 unit tests -- the kernel's own logic, no emulator
│   ├── py65/              One file per behaviour: scheduler, DMA, pool, headers, the
│   │                      frame service, the sprite multiplexer, break request, and
│   │                      c_task_load.py / c_charset.py / c_libmask.py / c_fp.py /
│   │                      c_fsres.py / c_runtime.py (+ c_runtime_probe.c) for C tasks...
│   └── vice/              VICE integration tests over the binary monitor: vicetest.py
│   │                      is the harness (launch, type, framebuffer, compare) and each
│   │                      test is a scenario -- shell, basic, musedit, edit, the four
│   │                      demos, prolog-paths.py for the interpreter, the filesystem
├── tools/
│   ├── build-kernel.ps1   Kernel build via VS64/Ninja (asm rule routed through kick.ps1)
│   ├── build-tasks.ps1    Dynamic task build pipeline (assemble → shift → check; cc-build.py for C tasks)
│   ├── build-reu.ps1      REU filesystem image builder (seeds tasks, libs, batch, fonts, corpus)
│   ├── kick.ps1           KickAssembler wrapper — a failed .assert fails the build
│   ├── new-task.ps1       Scaffold a new task or command (-Name, -Kind tsk|com) from the templates
│   ├── tasks.json         Task/lib manifest — single source for the pipeline + seeder
│   ├── gen-task-asm.ps1   Generates assemble-tasks.asm + gen-fixups.asm from tasks.json
│   ├── cc-build.py        C task builder: cc65 compile, ld65 GOS output, derived libMask, header
│   ├── gen-clib.py        Generates src/clib/gos.s, libc.s + include/gordonos.h from the specs (-Check gate)
│   ├── assemble-tasks.asm 3-pass task binary assembler (generated)
│   ├── gen-fixups.asm     Fixup table generator (generated)
│   ├── check-fs-offsets.ps1 Lint — 24-bit REU FS offset arithmetic
│   ├── check-lib-ids.ps1  Lint — LIB_* ids vs the lib descriptor tables
│   ├── check-lib-declares.py Gate — a task declares the library whose calls it makes
│   ├── check-lib-call-args.py Gate — a library call's argument registers vs its doc
│   ├── check-zp-indirect.ps1 Lint — an indirect operand must be zero page
│   ├── check-zp-map.py    Gate — no two zero-page labels share a byte
│   ├── check-header-offsets.ps1 Lint — task/lib header fields read by bare offset
│   │                      instead of an HDR_* constant
│   ├── check-task-headers.py Gate — every built task/lib header vs task-header.inc
│   │                      (layout, trailer, fixup table, sentinel, page count)
│   ├── probes/            Test fixtures — header-offsets-probe.inc is the
│   │                      negative test for check-header-offsets.ps1
│   ├── check-reu-fs.ps1   Layout gate — decode the FS directory from reu/REU.bin;
│   │                      `-Extract` pulls one file out of the image
│   ├── check-reu-current.ps1 Currency check — tasks-out/*.bin vs reu/REU.bin
│   ├── reufs.py           The REU filesystem from the host — ls/get/put/rm/
│   │                      export/import on any image, and the library the GUI uses
│   ├── reufs-gui.py       Two-pane file manager over it: host left, image right,
│   │                      folder navigation, Put/Get/Delete — tkinter, so
│   │                      Windows, Linux and macOS
│   ├── window-shot.py     Documentation screenshots of a host window — the window
│   │                      only, cropped to its visible frame (Windows)
│   ├── check-pool-budget.ps1 Gate — a task's live pool footprint (its code + the
│   │                      libraries it holds) vs the 115-page pool
│   ├── check-links.py     Lint — relative links in the tracked Markdown resolve
│   ├── check-ascii.py     Lint — every code file is plain 7-bit ASCII (Rule 19)
│   ├── check-version.py   Gate — VERSION is 6 characters and every doc quotes it
│   ├── check-mus-commands.py Gate — musedit's encoder tables vs gen-mus.py's
│   │                      decoder, over every command the format can hold
│   ├── check-mus-pitch.py Gate — the editor's pitch split vs the host model
│   ├── check-mus-timing.py Gate — the duration arithmetic vs the player
│   ├── check-musedit-index.py Gate — every `(dataPtr),y` access sets its own Y
│   ├── check-musedit-walk.py Gate — the host walk model vs a captured screen
│   ├── fixtures/          The captured walks check-musedit-walk.py compares against
│   ├── tasks-stamp.ps1    The task build's input hash — proves tasks-out was
│   │                      built from the src/ on disk
│   ├── verify-map.ps1     Layout gate — the kernel build map vs the free-run totals docs/memory-map.md publishes
│   ├── verify-jumptable-docs.ps1 Gate — every branch address in docs/kernel.md vs jumptable.inc
│   ├── verify-inventory-docs.ps1 Gate — every address in the two call inventories vs jumptable.inc
│   ├── gen-corpus.py      Tokenize src/corpus/*.bas
│   ├── gen-call-inventory.ps1 Regenerate the call counts in the two call inventories
│   │                      (-Check reports drift; verify-inventory-docs.ps1 runs it)
│   ├── gen-mus.py         Write/read COMPUTE!'s Enhanced Sidplayer .mus tunes
│   │                      (--from-midi <file> --bars 16 writes the shipped tune;
│   │                       --build <file> = the hand-written score; --decode lists one)
│   ├── mus-sim.py         The Sidplayer's control flow, modelled on the host
│   │                      (--walk prints the editor's own line list)
│   ├── gen-musedit-msgs.py musedit-msgs.txt + -mnems.txt → `msgs` and its .inc
│   ├── gen-musedit-glyphs.py The piano's geometry → glyphs + hit tables (an .inc)
│   ├── gen-musedit-tables.py The player's tempo table → musedit-tables.inc
│   ├── gen-sprites.py     ASCII art → C64 sprite sheets (assets/sprites/*.txt → *.spr)
│   ├── gen-pan-pattern.py assets/gfx/pan.wid -- the 640×400 pattern `pan` pans
│   ├── gen-shell-msgs.py  assets/ui/shell-msgs.txt → shell-msgs.inc
│   ├── gen-basic-msgs.py  assets/ui/basic-msgs.txt → basic-msgs.inc (shipped as `basic.msg`)
│   ├── gen-prolog-prelude.py prolog-prelude.pl → prolog-prelude.inc, the prelude's screen codes
│   ├── gen-ui.py          ASCII art → grpaint's UI band (assets/ui/gpui.txt → *.bin)
│   ├── shots.py           Screenshots — drives VICE's binary monitor to type, push a stick
│   │                      and shoot the display (docs/img/)
│   ├── vice-drive.py      The VICE driver to copy: launch/type/key/fb/text, all
│   │                      through the binary monitor
│   ├── vsf-pool-audit.py  Read the pool's state out of a VICE save-state
│   ├── sid-trace.py     The SID register trace: the mono-regression oracle
│   ├── gen-vice-labels.py build/main.sym → build-labels/gordon-os.vs, the monitor's labels
│   ├── build-assets.ps1   Re-runs every asset generator whose source is in the tree,
│   │                      in front of the seeding: the fresh-REU flow calls it
│   ├── seed-font.ps1      PET/C64 chargen ROMs → charsets/*.fnt
│   ├── img2bnr.py         Image → .bnr banner converter
│   ├── img2pic.py         PNG → .pic picture file (the format in docs/pic-format.md)
│   ├── gen-anim.py        Frames → .anm chunks + the film manifest (pic-format.md
│   │                      has the recipe: colour, greyscale, and the tone curve)
│   ├── scan-history.py    Lint — history-flavoured content in code comments (Rule 14);
│   │                      hist_*.txt are the word lists it searches for
│   ├── measure-cycles.py  Cycle counts of a kernel routine, measured in VICE
│   ├── py65kernel.py      The kernel's memory layout for the py65 tests
│   ├── py65overlay.py     The py65 harness for overlays: a task and overlay.lib placed and
│   │                      relocated at pool pages
│   ├── py65prolog.py      The prolog task under py65: its code relocated, the kernel API in Python
│   ├── py65c.py           The C task under py65: relocated at a pool page, kernel API in Python
│   ├── prolog-oracle.py   Regenerate a corpus .expected file with a host Prolog
│   ├── cycle-ceilings.json The cycle budget each measured routine must stay inside
│   ├── audit-clobbers.py  Audit — the kernel's documented register contracts
│   ├── dis6502.py         Recursive 6502 disassembler + hardware-touch report (--entry XXXX)
│   ├── dis6502-linear.py  py65 linear sweep — the cross-check on dis6502.py's opcode table
│   ├── scan-prg.py        Byte-pattern scan of a C64 PRG: address usage + ASCII strings
│   ├── toolpaths.ps1      Tool paths, read from .vscode/settings.json
│   ├── host.ps1           Host facts, so one script set runs on Windows and Unix
│   ├── launch-vice.ps1    VICE launcher (existing or fresh REU)
│   ├── publish-binaries.ps1 Publish PRG + REU image to the binaries repo
│   ├── publish.py         F5 "Publish binaries" debug target (forwards to publish-binaries.ps1)
│   ├── README.binaries.md Published README for the binaries repo
│   └── quickstart.binaries.md Published quick-start for the binaries repo
├── CHANGELOG.md          Every release: the string the machine prints, and what changed
├── project-config.json    The VS64 project: the sources array that drives the kernel rebuild
├── NOTICE                 Third-Party Notices — every vendored source and its licence
├── LICENSE                GPL v2 (the full text)
├── CONTRIBUTING.md        How to contribute, and what a change has to pass
├── CODE_OF_CONDUCT.md     The community's expectations
├── SECURITY.md            How to report a vulnerability
├── .github/
│   ├── copilot-instructions.md The rules the code follows (ZP, clobbers, pool, ASCII)
│   ├── workflows/gates.yml CI — the source-only gates, on every push and PR
│   ├── workflows/build.yml CI — the build and the py65 tests, three parallel shares
│   ├── workflows/vice-quick.yml CI — the quick VICE smoke on main pushes, tags and dispatch
│   ├── workflows/vice.yml CI — the end-to-end VICE smoke session, nightly and on request
│   ├── ISSUE_TEMPLATE/    Bug and feature-request templates
│   ├── pull_request_template.md What a PR body has to say
│   └── dependabot.yml     Action and dependency updates
└── .vscode/
    ├── tasks.json        Build + VICE launch tasks
    ├── extensions.json   Recommended extensions (VS64, KickAss, PowerShell)
    ├── launch.json       F5 Run and Debug configurations
    ├── mcp.json          MCP servers for the workspace tooling
    ├── settings.json.sample  Template for the machine-specific tool paths
    └── settings.json     ← yours: copy the sample here and edit it (gitignored)
```

---

## Where to go next

| Topic | Document |
|---|---|
| What the OS offers | [features.md](features.md) |
| Running it, command by command | [quick-start.md](quick-start.md) |
| Learning to write a task, step by step | [tutorial.md](tutorial.md) |
| Writing a task or a command | [writing-relocatable-tasks.md](writing-relocatable-tasks.md) |
| The runtime model | [programmers-guide.md](programmers-guide.md) |
| The kernel API and its clobbers | [kernel.md](kernel.md) |
| How it is put together | [architecture.md](architecture.md), [memory-map.md](memory-map.md) |
| Where kernel code can live | [kernel-fragmentation.md](kernel-fragmentation.md) |
| Dynamic libraries | [dynamic-libraries.md](dynamic-libraries.md) |
| The `.pic` picture format | [pic-format.md](pic-format.md) |
| What could come next | [future-improvements.md](future-improvements.md) |
