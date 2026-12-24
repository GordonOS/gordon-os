# bootstrap-toolchain.ps1 -- fetch the pinned host tools into .tools/.
#
# Populates a tools directory with KickAssembler 5.25 and the pinned GordonOS
# cc65 fork toolchain. It does not modify any kernel/task build logic or machine
# settings; it prints the paths to select in .vscode/settings.json or export as
# KICKASS_JAR / CC65_DIR.
#
# The cc65 toolchain is installed from the prebuilt release archive for the
# current platform (Linux x64, Windows x64, macOS x64/arm64) when the pinned
# release manifest has one; developers do not need to clone or build the fork.
# With -FromSource (or when no prebuilt archive is published for the host
# platform), it builds the pinned source archive with make instead.
#
# Usage:
#   pwsh -NoProfile -File tools/bootstrap-toolchain.ps1
#   pwsh -NoProfile -File tools/bootstrap-toolchain.ps1 -CheckOnly
#   pwsh -NoProfile -File tools/bootstrap-toolchain.ps1 -Force
#   pwsh -NoProfile -File tools/bootstrap-toolchain.ps1 -FromSource
#   pwsh -NoProfile -File tools/bootstrap-toolchain.ps1 -Cc65Archive <local archive>

param(
    [string]$ToolsDir = "",
    [string]$Cc65Dir = "",
    [string]$KickDir = "",
    [string]$Cc65Archive = "",
    [switch]$CheckOnly,
    [switch]$Force,
    [switch]$FromSource
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot/host.ps1"                        # $IsWin, $IsMac, $PathSep

$root = Split-Path -Parent $PSScriptRoot
if ($ToolsDir -eq "") { $ToolsDir = Join-Path $root ".tools" }
if ($KickDir -eq "") { $KickDir = Join-Path $ToolsDir "KickAssembler" }
if ($Cc65Dir -eq "") { $Cc65Dir = Join-Path $ToolsDir "cc65" }

$KickUrl = "https://theweb.dk/KickAssembler/KickAssembler.zip"
$KickZipSha = "9ef752c12b25f64b55bafecfabf23dfc90a8216b1a293548b2147ed7c15f55a6"
$KickJarSha = "9592a39336e73a1db8b4a7749256d62d29b113b1c7f0f6c86ea43870ebd9ae1f"

$manifestPath = Join-Path $PSScriptRoot "cc65-binaries.json"
$manifest = Get-Content -Raw -Path $manifestPath | ConvertFrom-Json
$Cc65Url = $manifest.source.url
$Cc65TarSha = $manifest.source.sha256

function Get-Sha256([string]$Path) {
    (Get-FileHash -Algorithm SHA256 -Path $Path).Hash.ToLowerInvariant()
}

function Get-Verified([string]$Url, [string]$Sha256, [string]$Out) {
    Write-Host "Downloading $Url ..."
    Invoke-WebRequest -Uri $Url -OutFile $Out -UseBasicParsing
    $got = Get-Sha256 $Out
    if ($got -ne $Sha256) {
        Remove-Item -Force $Out -ErrorAction SilentlyContinue
        throw "SHA-256 mismatch for ${Url}: got $got, expected $Sha256"
    }
}

function Get-Cc65Platform {
    $archRaw = ""
    try {
        $archRaw = [string][System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture
    } catch { }
    if ($archRaw -eq "") { $archRaw = "$env:PROCESSOR_ARCHITECTURE" }
    $arch = "x64"
    if ($archRaw -match 'Arm64|ARM64') { $arch = "arm64" }
    if ($IsWin) { return "windows-x64" }
    if ($IsMac) { return "macos-$arch" }
    return "linux-$arch"
}

function Expand-Cc65Archive([string]$Path, [string]$Dest) {
    if ($Path -match '\.zip$') {
        Expand-Archive -Path $Path -DestinationPath $Dest -Force
    } elseif ($Path -match '\.(tar\.gz|tgz)$') {
        & tar -xzf $Path -C $Dest
        if ($LASTEXITCODE -ne 0) { throw "tar failed extracting $Path" }
    } else {
        throw "Unsupported cc65 archive type: $Path (expected .tar.gz, .tgz or .zip)"
    }
}

function Test-Cc65Install {
    $cl65 = Join-Path $Cc65Dir "bin/cl65"
    $cl65Exe = Join-Path $Cc65Dir "bin/cl65.exe"
    $lib = Join-Path $Cc65Dir "lib/gos.lib"
    $cfg = Join-Path $Cc65Dir "cfg/gos.cfg"
    return (((Test-Path $cl65) -or (Test-Path $cl65Exe)) -and (Test-Path $lib) -and (Test-Path $cfg))
}

$jar = Join-Path $KickDir "KickAss.jar"
if ($Force -and (Test-Path $KickDir)) {
    Remove-Item -Recurse -Force $KickDir
}
if (-not (Test-Path $jar)) {
    if ($CheckOnly) { throw "KickAss.jar not found at $jar (run without -CheckOnly)" }
    New-Item -ItemType Directory -Force -Path $KickDir | Out-Null
    $tmpZip = Join-Path ([IO.Path]::GetTempPath()) "KickAssembler.zip"
    Get-Verified $KickUrl $KickZipSha $tmpZip
    Expand-Archive -Path $tmpZip -DestinationPath $KickDir -Force
    Remove-Item -Force $tmpZip -ErrorAction SilentlyContinue
}
$jarSha = Get-Sha256 $jar
if ($jarSha -ne $KickJarSha) {
    throw "KickAss.jar SHA-256 is $jarSha, expected $KickJarSha (pinned 5.25)"
}

if ($Force -and (Test-Path $Cc65Dir)) {
    Remove-Item -Recurse -Force $Cc65Dir
}
if (-not (Test-Cc65Install)) {
    if ($CheckOnly) {
        throw "GordonOS cc65 fork not found under $Cc65Dir (run without -CheckOnly)"
    }
    New-Item -ItemType Directory -Force -Path $Cc65Dir | Out-Null

    $installed = $false
    if ($Cc65Archive -ne "") {
        if (-not (Test-Path $Cc65Archive)) { throw "cc65 archive not found: $Cc65Archive" }
        Write-Host "Extracting local cc65 archive $Cc65Archive ..."
        Expand-Cc65Archive $Cc65Archive $Cc65Dir
        $installed = $true
    } elseif (-not $FromSource) {
        $platform = Get-Cc65Platform
        $asset = $manifest.assets.$platform
        if ($null -ne $asset -and $asset.sha256 -ne "") {
            $assetUrl = "https://github.com/$($manifest.repository)/releases/download/$($manifest.tag)/$($asset.file)"
            $tmp = Join-Path ([IO.Path]::GetTempPath()) $asset.file
            Get-Verified $assetUrl $asset.sha256 $tmp
            Expand-Cc65Archive $tmp $Cc65Dir
            Remove-Item -Force $tmp -ErrorAction SilentlyContinue
            $installed = $true
        } else {
            Write-Host "No prebuilt cc65 archive is published for platform '$platform'; falling back to the pinned source archive."
        }
    }

    if (-not $installed) {
        $tmpTar = Join-Path ([IO.Path]::GetTempPath()) "cc65GordonOS.tar.gz"
        Get-Verified $Cc65Url $Cc65TarSha $tmpTar
        & tar -xzf $tmpTar -C $Cc65Dir --strip-components=1
        if ($LASTEXITCODE -ne 0) { throw "tar failed extracting GordonOS cc65 fork" }
        Remove-Item -Force $tmpTar -ErrorAction SilentlyContinue
        if (-not (Get-Command make -ErrorAction SilentlyContinue)) {
            throw "No prebuilt cc65 archive was installed for $(Get-Cc65Platform), and 'make' is not on PATH to build the pinned source archive. Use a platform with a published release archive or install make/gcc (see docs/quick-start.md)."
        }
        $prevBuildId = $env:BUILD_ID
        try {
            $env:BUILD_ID = "Git $($manifest.short_commit)"
            & make -C $Cc65Dir bin lib
            if ($LASTEXITCODE -ne 0) { throw "make -C $Cc65Dir bin lib failed" }
        } finally {
            if ($null -eq $prevBuildId) { Remove-Item Env:BUILD_ID -ErrorAction SilentlyContinue }
            else { $env:BUILD_ID = $prevBuildId }
        }
    }
}
if (-not (Test-Cc65Install)) {
    throw "GordonOS cc65 fork install is incomplete under $Cc65Dir (need bin/cl65(.exe), lib/gos.lib and cfg/gos.cfg)"
}

$cl65Exe = Join-Path $Cc65Dir "bin/cl65.exe"
$cl65 = Join-Path $Cc65Dir "bin/cl65"
$cl65Path = if (Test-Path $cl65Exe) { $cl65Exe } else { $cl65 }
$ver = ""
try { $ver = (& $cl65Path --version 2>&1 | Select-Object -First 1) } catch { }
Write-Host "KickAssembler 5.25: $jar (sha256 $jarSha)"
Write-Host "GordonOS cc65 fork ($($manifest.tag)): $Cc65Dir (bin $(Join-Path $Cc65Dir 'bin'))"
if ($ver -ne "") { Write-Host "  $ver" }
Write-Host "Set vs64.kickInstallDir / vs64.cc65InstallDir in .vscode/settings.json,"
Write-Host "or export KICKASS_JAR=$jar and CC65_DIR=$(Join-Path $Cc65Dir 'bin')."
