# bootstrap-toolchain.ps1 -- fetch the pinned host tools into .tools/.
#
# Fetches and verifies the same KickAssembler 5.25 archive and GordonOS cc65
# fork source archive that .github/workflows/build.yml uses. This script does not
# modify any kernel/task build logic or machine settings; it only populates a
# tools directory and prints the paths to select in .vscode/settings.json or
# export as KICKASS_JAR / CC65_DIR.
#
# Usage:
#   pwsh -NoProfile -File tools/bootstrap-toolchain.ps1
#   pwsh -NoProfile -File tools/bootstrap-toolchain.ps1 -CheckOnly
#   pwsh -NoProfile -File tools/bootstrap-toolchain.ps1 -Force

param(
    [string]$ToolsDir = "",
    [string]$Cc65Dir = "",
    [string]$KickDir = "",
    [switch]$CheckOnly,
    [switch]$Force
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
if ($ToolsDir -eq "") { $ToolsDir = Join-Path $root ".tools" }
if ($KickDir -eq "") { $KickDir = Join-Path $ToolsDir "KickAssembler" }
if ($Cc65Dir -eq "") { $Cc65Dir = Join-Path $ToolsDir "cc65" }

$KickUrl = "https://theweb.dk/KickAssembler/KickAssembler.zip"
$KickZipSha = "9ef752c12b25f64b55bafecfabf23dfc90a8216b1a293548b2147ed7c15f55a6"
$KickJarSha = "9592a39336e73a1db8b4a7749256d62d29b113b1c7f0f6c86ea43870ebd9ae1f"
$Cc65Url = "https://github.com/GordonOS/cc65GordonOS/archive/d8260a3a6d13fd72a3c197f302aca590ed52deba.tar.gz"
$Cc65TarSha = "d407ed8b8b98f63bf4858fc37518acef330aad2fa40280eac90fc17d1f40c139"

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

$cl65 = Join-Path $Cc65Dir "bin/cl65"
$cl65Exe = Join-Path $Cc65Dir "bin/cl65.exe"
$cc65Lib = Join-Path $Cc65Dir "lib/gos.lib"
if ($Force -and (Test-Path $Cc65Dir)) {
    Remove-Item -Recurse -Force $Cc65Dir
}
if (-not ((Test-Path $cl65) -or (Test-Path $cl65Exe)) -or -not (Test-Path $cc65Lib)) {
    if ($CheckOnly) { throw "GordonOS cc65 fork not found under $Cc65Dir (run without -CheckOnly)" }
    New-Item -ItemType Directory -Force -Path $Cc65Dir | Out-Null
    $tmpTar = Join-Path ([IO.Path]::GetTempPath()) "cc65GordonOS.tar.gz"
    Get-Verified $Cc65Url $Cc65TarSha $tmpTar
    & tar -xzf $tmpTar -C $Cc65Dir --strip-components=1
    if ($LASTEXITCODE -ne 0) { throw "tar failed extracting GordonOS cc65 fork" }
    Remove-Item -Force $tmpTar -ErrorAction SilentlyContinue
    if (-not (Get-Command make -ErrorAction SilentlyContinue)) {
        throw "GordonOS cc65 fork extracted to $Cc65Dir but 'make' is not on PATH; build bin and lib there, then re-run with -CheckOnly"
    }
    & make -C $Cc65Dir bin lib
    if ($LASTEXITCODE -ne 0) { throw "make -C $Cc65Dir bin lib failed" }
}
if (-not ((Test-Path $cl65) -or (Test-Path $cl65Exe)) -or -not (Test-Path $cc65Lib)) {
    throw "GordonOS cc65 fork install is incomplete under $Cc65Dir"
}

Write-Host "KickAssembler 5.25: $jar (sha256 $jarSha)"
Write-Host "GordonOS cc65 fork (d8260a3a6): $Cc65Dir (bin $(Join-Path $Cc65Dir 'bin'))"
Write-Host "Set vs64.kickInstallDir / vs64.cc65InstallDir in .vscode/settings.json,"
Write-Host "or export KICKASS_JAR=$jar and CC65_DIR=$(Join-Path $Cc65Dir 'bin')."
