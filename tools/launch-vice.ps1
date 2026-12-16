# launch-vice.ps1 - launch VICE with the GordonOS REU image.
#
# Driven by the F5 dropdown (tasks.json input "reuMode"):
#   "Use existing REU"      -> keep reu/REU.bin AND reu/REU-C64U.bin exactly as they
#                              are; nothing is rebuilt. Built fresh only if reu/REU.bin
#                              is missing. This is the only flow that preserves what a
#                              session saved, so it is the one to use for that.
#   "Scratch + rebuild REU" -> rebuild both images via tools/build-reu.ps1
#                              (fresh filesystem with all task binaries). The only
#                              flow allowed to discard a saved filesystem.
#                              Refuses to launch if the image could not be
#                              replaced -- a running VICE maps it.
#
# Run from anywhere; it changes to the project root first.
#
#  -Mouse1351 : launch with a Commodore 1351 in control port 2 AND mouse
#               emulation (pointer grab) on -- what the mouse needs to work at
#               all. VICE's control-port device alone is not enough: the `Mouse`
#               resource is what feeds the host pointer into the emulated
#               machine, so without it the POT bytes stay frozen and the buttons
#               read released (see docs/lib-mouse.md). Off by default, because
#               grabbing the pointer and taking port 2 away from the joystick is
#               not what every other task wants.
#
#  -NoSecondSid : launch with ONE SID chip (-sidextra 0) instead of two. The
#               default is a second chip at $DE00 (-sidextra 1 -sid2address
#               0xde00), which is what a .mus + .str pair needs; this switch is
#               the machine the mono fallback is tested on.
#
#  -DryRun    : print the command line and stop. It is the only way to check a
#               flag's position without starting the emulator, and it does not
#               touch the REU images even for "Scratch + rebuild REU".

param([string]$Mode = "Use existing REU", [switch]$Mouse1351, [switch]$NoSecondSid, [switch]$DryRun)

$ErrorActionPreference = "Stop"
Set-Location (Split-Path -Parent $PSScriptRoot)   # project root (tools/..)

. "$PSScriptRoot/toolpaths.ps1"                   # machine paths: $ViceExe
if (-not (Test-Path $ViceExe)) {
    Write-Error "VICE not found at: $ViceExe - edit .vscode/settings.json (vs64.viceExecutable)"
    exit 1
}

$vice = $ViceExe
$reuImage = Join-Path (Get-Location) "reu/REU.bin"

# Machine-specific VICE flags from .vscode/settings.json (vs64.viceArgs), e.g. a
# -directory search path when the C64 ROMs are not where VICE looks by default.
$viceArgList = @($ViceArgs -split '\s+' | Where-Object { $_ -ne '' })

#  A 1351 in control port 2 with mouse emulation on: "1351" is one of the names
#  VICE's own control-port option accepts, and -mouse is the `Mouse` resource
#  ("Enable mouse grab"). Mouse devices must also be attached before the machine
#  starts -- VICE's own note in src/joyport/mouse_1351.c is that attaching one
#  after it has started needs a reset.
$mouseArgs = @()
if ($Mouse1351) { $mouseArgs = @("-controlport2device", "1351", "-mouse") }

#  -speed 200 = run the emulator at 200% of real time. Keep this in step with the
#  two `args` lines in .vscode\launch.json (the F5 launch flows), and see
#  docs\quick-start.md: the kernel's cursor blink and keyboard repeat defaults are
#  tuned for THIS speed, so a different one needs `blink`/`keyrpt` adjusted to match.
$ViceSpeed = 200

#  A second SID chip at $DE00, the address the Stereo SID Player and the SID
#  Symphony cartridge use. -sidextra counts EXTRA chips (so 1 = two in total) and
#  -sid2address is the second chip's base. BOTH MUST PRECEDE THE PRG: VICE reads
#  anything after the autostart image as a program argument and aborts with
#  "Extra arguments on command-line". $DE00 is also where a pair's right channel
#  plays -- see docs/lib-sid.md.
$sidArgs = @("-sidextra", "1", "-sid2address", "0xde00")
if ($NoSecondSid) { $sidArgs = @("-sidextra", "0") }

#  The kernel's labels for the monitor (tools/gen-vice-labels.py, written by every
#  kernel build): with them the monitor shows names and takes `break .switchTask`.
#  Left out when the file is missing, so a launch never depends on it.
$monArgs = @()
if (Test-Path "build-labels/gordon-os.vs") { $monArgs = @("-moncommands", "build-labels/gordon-os.vs") }

#  One argv for both the dry run and the launch, so what -DryRun prints is exactly
#  what runs.
$argv = @($vice) + $viceArgList + $monArgs + @(
    "-autostartprgmode", "1", "-speed", "$ViceSpeed",
    #  Pinned: VICE writes its settings back on exit, so a session that used the
    #  `dump` or a recorder device would otherwise leave the next launch silent.
    "-sounddev", "dx",
    "-reu", "-reusize", "16384", "-reuimage", $reuImage, "-reuimagerw") +
    $sidArgs + $mouseArgs + @("build/gordon-os.prg")

if ($DryRun) {
    Write-Host ("dry run: " + ($argv -join " "))
    exit 0
}

if ($Mode -like "*Scratch*") {
    & "$PSScriptRoot/build-reu.ps1"
    if ($LASTEXITCODE -ne 0) {
        # A running VICE maps the image, so the fresh filesystem could not be
        # written. Launching anyway would boot the OLD one under a "fresh REU"
        # label -- a stale image that looks current is the one outcome worse
        # than not launching.
        Write-Error "the REU image was not rebuilt, so this launch would boot the old one. Close VICE and run this flow again."
        exit 1
    }
    Write-Host "Scratch: rebuilt a fresh filesystem."
} else {
    if (Test-Path $reuImage) {
        Write-Host "Using existing REU image (anything a session saved is still on it)."
        #  NOTHING is rebuilt here. A fresh filesystem is what "VICE with fresh REU"
        #  is for, and that flow is the only one allowed to discard what a session
        #  saved. The C64 Ultimate image is that flow's and "Build REU"'s business;
        #  say when it looks behind rather than replacing it behind the user's back,
        #  because a C64 Ultimate boots THAT image and its saves live there too.
        $c64uImage = Join-Path (Split-Path -Parent $PSScriptRoot) "reu/REU-C64U.bin"
        if ((Test-Path $c64uImage) -and (Test-Path "tasks-out/build.stamp") -and
            ((Get-Item $c64uImage).LastWriteTime -lt (Get-Item "tasks-out/build.stamp").LastWriteTime)) {
            Write-Warning "reu/REU-C64U.bin predates the last task build. Use 'VICE with fresh REU' or 'Build REU' to refresh it - both start a fresh filesystem."
        }
    } else {
        & "$PSScriptRoot/build-reu.ps1"
        Write-Host "No REU image found - built a fresh filesystem."
    }
}

#  -autostartprgmode 1 = inject the PRG straight into RAM. VICE's default
#  autostart loads it through the KERNAL, and that load cannot place the kernel's
#  data ($A000-$BFFF sits under BASIC ROM), anything in the I/O band ($D000-$DFFF
#  writes reach the VIC/SID/CIA) or its $E000 jump table (under the KERNAL ROM):
#  the machine stops on a black screen and the console shows "AUTOSTART: Entered
#  ROM at $e5d1". Never rely on AutostartPrgMode in vicerc -- a fresh install
#  has neither, which is exactly how a new user meets the black screen.
& $argv
