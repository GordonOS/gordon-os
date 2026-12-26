# build-kernel.ps1 - rebuild the kernel with assert-safe KickAssembler.
#
# Two routes, both ending in the same binary, and both through tools/kick.ps1 so a
# failed .assert becomes a non-zero build result:
#   * inside VS Code, through Ninja on VS64's generated build/build.ninja. The
#     generated asm rule calls Java directly, so it is patched to go through
#     kick.ps1 before Ninja runs.
#   * anywhere else (CI, a plain checkout), by invoking KickAssembler directly with
#     the flags that rule uses. See the fallback below build/build.ninja's test.

$ErrorActionPreference = "Stop"

Set-Location (Split-Path -Parent $PSScriptRoot)   # project root (tools/..)

. "$PSScriptRoot/host.ps1"                        # $PowerShellExe, $PythonExe, $PathSep
. "$PSScriptRoot/toolpaths.ps1"                   # machine paths: $NinjaExe

if ($PythonExe -eq "") {
    Write-Error "no Python 3 interpreter found - install one (python3 on Linux/macOS, python on Windows) or create the repo .venv"
    exit 1
}

# Report the host toolchain; fail on a mismatch only under CI (strict), where
# the pinned KickAssembler 5.25 / GordonOS cc65 fork (v2.19-gos10) are installed by the workflow.
$tcArgs = @()
if ($env:CI) { $tcArgs += '--strict' }
& $PythonExe "$PSScriptRoot/check-toolchain.py" @tcArgs
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Tripwire for the 24-bit REU FS offset (reuFsPtr): a copy/stash that drops the
# bank byte cannot be caught by any .assert. See the script header.
& "$PSScriptRoot/check-fs-offsets.ps1"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Tripwire for the library-id / descriptor-table coupling: the LIB_* ids in
# task-header.inc and the positional lib tables in src/main.asm must agree.
& "$PSScriptRoot/check-lib-ids.ps1"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Tripwire for header field offsets: a task/library header field read as a bare
# `+N` literal on scratchBuf/reuDirBuf cannot be caught by any .assert (it is a
# byte index into a DMA'd page, not a label), and it survives review because the
# edit that breaks it usually also rewrites the comment. See the script header.
& "$PSScriptRoot/check-header-offsets.ps1"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Tripwire for the two documents that count what the kernel and its libraries do.
# A kernel change that moves a call count (a printChar here, a newline there) leaves
# docs/*-call-inventory.md stale, and the only place that was caught was the CI gates
# -- after the push. Both read the tree alone and take a second, so they run here.
& "$PSScriptRoot/verify-jumptable-docs.ps1"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
# The call inventories derive their NUMBERS from src/, so any change that adds a call
# site (a task that starts using kGfxChar, say) leaves them stale and stops the build.
# That must never block F5: rewrite the numbers and verify again. The generator touches
# numbers only -- never an address, never prose -- and CI's own verify step still fails
# a commit that was pushed without running it.
& "$PSScriptRoot/verify-inventory-docs.ps1"
if ($LASTEXITCODE -ne 0) {
    Write-Host "call inventories are stale -- rewriting the numbers, then verifying again"
    & "$PSScriptRoot/gen-call-inventory.ps1"
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    & "$PSScriptRoot/verify-inventory-docs.ps1"
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
& $PythonExe "$PSScriptRoot/check-version.py"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
# The C bindings cover every kernel entry, library call row and syscall; a new
# jump-table entry without a binding (or a stale generated gos.s/gordonos.h) is a
# kernel-change mistake, so it fails here rather than at the task build or in CI.
& $PythonExe "$PSScriptRoot/gen-clib.py" -Check
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$ninjaFile = Join-Path (Get-Location) "build/build.ninja"
if (-not (Test-Path $ninjaFile)) {
    # No VS64 project generation on this host -- CI has no VS Code. Assemble it
    # with the same flags the generated asm rule uses, still through kick.ps1 so a
    # failed .assert fails the build, and clear build/ first for the reason the
    # Ninja path cleans: a leftover binary must never pass for this build's.
    # KickAssembler writes build/main.sym beside the output, which every later gate
    # (verify-map, measure-cycles, check-zp-indirect) reads.
    if ($KickAssJar -eq "" -or -not (Test-Path $KickAssJar)) {
        throw "Missing build/build.ninja, and KickAss.jar not found at: $KickAssJar - run VS64 project generation once, or set KICKASS_JAR"
    }
    $outDir = Join-Path (Get-Location) "build"
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null
    foreach ($stale in "gordon-os.prg", "gordon-os.dbg", "gordon-os.info", "main.sym") {
        Remove-Item (Join-Path $outDir $stale) -Force -ErrorAction SilentlyContinue
    }
    & "$PSScriptRoot/kick.ps1" -jar $KickAssJar -odir $outDir `
        -asminfofile (Join-Path $outDir "gordon-os.info") `
        -debugdump -asminfo "files|errors" -debug `
        -libdir (Get-Location).Path -libdir $outDir `
        -o (Join-Path $outDir "gordon-os.prg") (Join-Path (Get-Location) "src/main.asm")
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    if (-not (Test-Path (Join-Path $outDir "main.sym"))) {
        throw "KickAssembler wrote no build/main.sym - the flags in tools/build-kernel.ps1 no longer match the generated rule"
    }
    # The kernel's labels for the VICE monitor (build-labels/gordon-os.vs, -moncommands).
    & $PythonExe "$PSScriptRoot/gen-vice-labels.py"
    exit $LASTEXITCODE
}

if (-not (Get-Command $NinjaExe -ErrorAction SilentlyContinue) -and -not (Test-Path $NinjaExe)) {
    throw "Ninja not found ('$NinjaExe') - set vs64.ninjaExecutable in .vscode/settings.json, or put ninja on PATH"
}

# The generated asm rule calls Java directly; re-point it through kick.ps1 so a
# failed .assert becomes a non-zero build result. The command must name THIS
# host's PowerShell ("powershell.exe" on Windows, "pwsh" on Linux/macOS) and the
# path separator the running Ninja understands.
$directLine = '    command = $java_exe -jar $asm_exe -odir "$builddir" -asminfofile "$asminfo" $flags $includes -o $out $in'
$kickRel = '$basedir' + $PathSep + 'tools' + $PathSep + 'kick.ps1'
$wrappedLine = '    command = "' + $PowerShellExe + '" -NoProfile -ExecutionPolicy Bypass -File "' + $kickRel + '" -jar $asm_exe -odir "$builddir" -asminfofile "$asminfo" $flags $includes -o $out $in'

$text = [IO.File]::ReadAllText($ninjaFile)
if ($text.Contains($directLine)) {
    $text = $text.Replace($directLine, $wrappedLine)
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($ninjaFile, $text, $utf8NoBom)
} elseif (-not $text.Contains($wrappedLine)) {
    throw "build/build.ninja asm rule is not recognized; update tools/build-kernel.ps1"
}

& $NinjaExe -C build -t clean
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

& $NinjaExe -C build
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# The kernel's labels for the VICE monitor: build-labels/gordon-os.vs, which
# tools/launch-vice.ps1 and the launch configurations pass as -moncommands, so the
# monitor shows names and takes `break .switchTask`. Derived from build/main.sym,
# which both routes write, so neither the generated rule nor the flags change. Not
# in build/: VS64 cleans that folder when it rebuilds with its own rules.
& $PythonExe "$PSScriptRoot/gen-vice-labels.py"
exit $LASTEXITCODE