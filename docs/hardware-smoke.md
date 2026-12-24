# GordonOS - Real-Hardware Smoke Checklist

> Manual checks for a C64 Ultimate (and, where useful, VICE with the same F5
> launch settings) that a golden-file test cannot cover: real REU timing, real
> SID chips, the 1351 controller, display/refresh behaviour and warm-boot
> persistence. Run the emulator smoke goldens in CI; use this list before
> publishing a release or after changing hardware-facing code.

Record the following for every run so a failure can be tied to a configuration:

| Field | Example / notes |
|---|---|
| Machine | C64 Ultimate, C64C + Ultimate cartridge, VICE 3.9 |
| Firmware/revision | Ultimate firmware menu version and build date |
| C64 model / video standard | PAL or NTSC, 8565/6569 revision if known |
| REU size | 16 MB required; note the Ultimate REU setting (enabled, size) |
| SID configuration | Ultimate SID sockets / stereo address `$DE00` if used |
| Mouse | Real 1351 in control port 2, or Ultimate USB mouse as 1351 |
| Image / build | `reu/REU-C64U.bin` for real hardware (100% speed declaration), `type buildid` output |
| Storage | image copied to the Ultimate storage medium; saves written back |

## Before starting

1. Build and seed a fresh image with the pinned tools:
   `tools/verify-map.ps1`, `tools/build-tasks.ps1`, `tools/build-reu.ps1`.
   On the C64 Ultimate use `reu/REU-C64U.bin`; it declares 100% speed. The VICE
   image `reu/REU.bin` declares 200% and is for the emulator F5 launch.
2. Mount/attach the image as a 16 MB REU (read/write) and boot the PRG.
3. Confirm the machine is not relying on VICE-only conveniences (`-VICIIborders`,
   monitor labels or the binary monitor).

## 1. Boot, version and shell

- [ ] Boot reaches the `gordonOS v1.2pr` banner and `shell ?1?` prompt.
- [ ] `ver`, `help`, `me`, `fsinfo`, `ps` and `pool` print their expected
      output; `ps` shows the shell as task 01 and no stale task rows.
- [ ] `dir` lists the root folders and `dir /gordonos *.com` lists the seeded commands and ends with
      `40 file(s) $b3efe6 free` (the VICE golden figures).
- [ ] Cursor blink and key repeat feel stable; `blink` / `keyrpt` still change
      them at runtime. (`speed` changes the kernel's timing derivation.)

## 2. Filesystem and persistence

- [ ] `dir`, `dir /music *.mus`, `attrib /gordonos/basic.msg`, `type buildid` work from the shell.
- [ ] Read-only protection holds: `del /gordonos/basic.msg` refuses with
      `? basic.msg is read-only`.
- [ ] Save/load round trip: create or edit a file (for example `run musedit`,
      or save a picture from `grpaint`), reboot/reset, and confirm the file is
      still present and loads correctly.
- [ ] `del`/`rename` on a writable file works and the change survives a warm
      reboot (C64 Ultimate reset or VICE reset).
- [ ] `compact` (and the volume test `fstest`) complete without corrupting the
      filesystem; `fsinfo` free space changes only as expected.
- [ ] The filesystem survives a cold power cycle with the image attached; no
      "not a filesystem" or mount error appears.

## 3. C `.com` and `.tsk` programs

- [ ] `hello a b` prints its full output, including `argc=3 [hello] [a] [b]`
      and `malloc'd 300 bytes`, and returns to the shell prompt.
- [ ] `cgets` reads typed input; DEL erases; RETURN ends the line.
- [ ] `run ctsk one two` starts on its own screen, shows `argv[0]=ctsk`,
      `argv[1]=one`, `argv[2]=two`, waits for a key and exits cleanly.
- [ ] `cfp` prints fp.lib arithmetic and `cfp: done`; `covl` prints its two
      overlays (`covl: overlay 0 = 42`, `covl: overlay 1 = 77`) and exits.
- [ ] On exit, `ps` no longer lists the finished command; the shell remains
      focused and responsive.

## 4. Overlays and libraries

- [ ] `ovltest` (assembly overlay self-test) and `covl` (C overlays) complete
      their error/range checks without leaving the overlay window corrupt.
- [ ] `run ovltest` then `run prolog` (ten overlay pieces) still run; a missing
      overlay file or a wrong stamp is refused cleanly.
- [ ] `run prolog`: prompt `?-`, query `X is 2 + 3 * 4.` answers `X = 14.`,
      `halt.` returns to the shell; a saved Prolog database persists in the REU.
- [ ] Library-backed commands (for example `cfp`, `cfs`, `cscreen`, `ctime`,
      `csid`) load lazily/eagerly as documented and leave `pool` consistent.

## 5. BASIC

- [ ] `run basic` shows the EhBASIC banner and `ready` prompt.
- [ ] `dir` from BASIC lists the filesystem; `print 1/0` reports
      `divide by zero error`; `10 print 1/0` then `run` reports
      `divide by zero error in line 10`.
- [ ] `exit` returns to the GordonOS shell and the shell screen is intact.

## 6. Graphics, sprites and display handover

- [ ] `run sprdemo` shows the sprite demo; the F-key returns to the shell;
      `view <id>` returns to the demo and `kill <id>` ends it.
- [ ] `run sprmult` shows the multiplexed balls without flicker or tearing;
      `q` exits.
- [ ] `run gfxdemo`, `run spirog`, `run grpaint` (with `mouse 1351`) and
      `run grview hires` draw and redraw correctly; the display owner can be
      switched while a task is running.
- [ ] `run granim llama` plays the bundled animation; `+`/`-`, SPACE and `q`
      respond, and the animation ends/returns to the shell.
- [ ] Verify border/background colours and sprite colours on the real machine
      match VICE (colour RAM/VIC banking, no raster split glitches).

## 7. SID and music

- [ ] `run sidplay commodo` plays a single-SID tune and stops after one pass.
- [ ] `run sidplay axelf` (a `.mus` + `.str` pair) plays on both SID chips at
      `$DE00`; `run sidplay axelf 4` and `... 6` play the left/right half alone.
      If the machine has only one SID, `sidplay` reports `? no sid2` and does
      not hang.
- [ ] `run gortris`, `run godzi` and `run grknoid` play music while running;
      `q`/`kill` silences the chip without leaving a drone.
- [ ] `run musedit` opens a tune, edits/plays it, and saves to the REU (with a
      1351 mouse for pointer input).

## 8. 1351 mouse and joystick

- [ ] Real 1351 in control port 2 (or Ultimate USB mouse configured as 1351):
      `mouse 1351`, then `run grpaint` responds to movement and both buttons;
      `run mtest` shows moving raw x/y values.
- [ ] `mouse off` / `mouse 1351` switch the published `mouseKind` byte;
      `run grpaint` refuses to start with `mouse off` and a clear message.
- [ ] Joystick control works in `run gortris` and `run grknoid` on port 2;
      unplugging/port-1-only behaviour matches `joy.lib` documentation.

## 9. REU-heavy and eviction behaviour

- [ ] `run prolog` (112 of 115 pool pages, overlays), `run musedit` and
      `run granim llama` load and run without `? no space in pool`.
- [ ] Start a large task, switch back with F-key, then run another task that
      forces eviction; both tasks restore with intact stacks, zero page,
      screen/display ownership and filesystem state.
- [ ] `pool` shows the expected task/library rows and free-page total; killing
      a task frees its pages and any held libraries/malloc blocks.
- [ ] Sprite/bitmap display ownership survives switching between tasks; no
      stale screen or sprite state appears in the returning task.

## 10. Warm boot and reset

- [ ] Reset/warm boot with tasks still running returns to a clean shell:
      no ghost tasks, focus on task 01, cursor and keyboard responsive.
- [ ] REU filesystem contents (including saved files and `prolog.db`) are
      intact after warm boot; `fsinfo` and `dir` agree.
- [ ] Warm boot after a killed/evicted task and after running a SID demo leaves
      the SID silent and the REU image consistent.

## Results record

Record one row per hardware run so a failure can be tied to its configuration:

| Date | Build id | Machine / firmware | Video | REU | SID | Mouse | Result | Notes |
|---|---|---|---|---|---|---|---|---|
|  |  |  |  |  |  |  |  |  |

## Known hardware-dependent caveats

- **Speed declaration:** real hardware uses `reu/REU-C64U.bin` (100% speed);
  VICE F5 flows use `reu/REU.bin` with `-speed 200`. A different setting shifts
  the kernel's frame/keyboard timing assumptions, so `blink`/`keyrpt` may need
  adjustment.
- **Video standard:** PAL/NTSC affects the frame counter/split line ranges and
  the exact rate of `frameCount`-driven animation; verify both if you have both
  machines.
- **REU:** a 16 MB REU is required; smaller or disabled REU stops at the boot
  `needs a 16mb reu` message. A missing/unmapped image on the Ultimate can look
  like a filesystem failure (`? no fs`).
- **Stereo SID:** a second SID at `$DE00` is required for `.mus` + `.str` pair
  playback and mirror modes; a single-SID machine must take the documented
  `? no sid2`/single-chip path.
- **1351 mouse:** needs a real 1351 or a controller that presents one on
  control port 2 (Ultimate USB mouse as 1351); a SID replacement without analog
  POT lines cannot serve one. The kernel default is `mouse off`.
- **C64 Ultimate firmware:** note the firmware version and any REU/SID/joystick
  menu settings; firmware updates can change Ultimate REU/cartridge timing and
  device emulation.
- **Emulator vs hardware:** VICE golden logs cover deterministic screen text;
  timing, real SID filters, REU transfer stalls and physical keyboard/mouse
  input are checked here. Record any difference with machine, firmware, image
  build id and the exact command that showed it.
