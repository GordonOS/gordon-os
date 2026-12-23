# check-lib-ids.ps1 - tripwire for the library-id / descriptor-table coupling.
#
# A library's ID *is* its index in the positional descriptor tables in
# src/main.asm (libNameLo/Hi, libEntryCount, libEager, libStartPage, libPages,
# libRefCount). The LIB_* constants in src/kernel/task-header.inc are what a
# task writes in its libMask, and libEntryCount is what `libLazy` walks to turn
# a call index into the id it passes to libLoad.
#
# If the two disagree the assembler is silent and the runtime is silent: a task
# whose libMask names bit 4 gets whatever occupies slot 4, and a stub that loads
# id 1 loads whatever is at index 1. Nothing fails; the wrong code runs.
#
# No single-file .assert can see both files, so this script compares them. It is
# called from tools/build-kernel.ps1 and tools/build-tasks.ps1.
#
# Run from anywhere; it locates the project root itself.

$ErrorActionPreference = "Stop"

Set-Location (Split-Path -Parent $PSScriptRoot)

$headerPath = "src/kernel/task-header.inc"
$mainPath   = "src/main.asm"

# The table/header facts come from the shared Python parser as a JSON view, so
# this PowerShell gate does not carry its own regexes.
. "$PSScriptRoot/host.ps1"
if ($PythonExe -eq '') { throw "check-lib-ids: no Python 3 interpreter found" }
$json = & $PythonExe "$PSScriptRoot/gordon_facts.py" --stdout-json
if ($LASTEXITCODE -ne 0) { exit 1 }
$facts = $json | ConvertFrom-Json

$ids = @{}
foreach ($prop in $facts.lib_ids.PSObject.Properties) {
    $ids[$prop.Name] = [int]$prop.Value
}
if ($ids.Count -eq 0) { throw "no LIB_* ids found in $headerPath" }
$declaredCount = [int]$facts.lib_count
$order = @($facts.lib_names)
$callsUsed = [int]$facts.main_consts.LIB_CALLS_USED
$countList = @($facts.entry_counts | ForEach-Object { [int]$_ })
$rows = @($facts.call_rows)

# --- compare ---------------------------------------------------------------
$problems = @()

if ($order.Count -ne $declaredCount) {
    $problems += "LIB_COUNT is $declaredCount but libNameLo lists $($order.Count) libraries"
}

for ($i = 0; $i -lt $order.Count; $i++) {
    $name = $order[$i]
    if (-not $ids.ContainsKey($name)) {
        $problems += "libNameLo[$i] is '$name' but $headerPath declares no such LIB_* id"
        continue
    }
    if ($ids[$name] -ne $i) {
        $problems += "'$name' is id $($ids[$name]) in $headerPath but sits at index $i in libNameLo"
    }
}

foreach ($name in $ids.Keys) {
    if ($order -notcontains $name) {
        $problems += "'$name' is declared in $headerPath but missing from libNameLo"
    }
}

# --- the call-index -> library-id walk -------------------------------------
# `libLazy` identifies a cold call by its entry address, turns that into a call
# index via libJumpLo/Hi, and then walks libEntryCount until the index falls
# inside a library -- that walk IS how the library id is derived, so the counts
# must cover exactly the listed call indices, in the library order. Add a call
# row without bumping its library's count and the walk lands on the NEXT
# library: the wrong code runs, silently.
if ($countList.Count -ne $declaredCount) {
    $problems += "libEntryCount lists $($countList.Count) counts but LIB_COUNT is $declaredCount"
}
$countSum = 0
foreach ($c in $countList) { $countSum += $c }
if ($countSum -ne $callsUsed) {
    $problems += "libEntryCount sums to $countSum but LIB_CALLS_USED is $callsUsed -- libLazy would derive the wrong library id"
}

if ($rows.Count -ne $callsUsed) {
    $problems += "libJumpLo lists $($rows.Count) call entries but LIB_CALLS_USED is $callsUsed"
}

# --- report ----------------------------------------------------------------
if ($problems.Count -gt 0) {
    Write-Host "lib id lint: FAILED" -ForegroundColor Red
    Write-Host "  A library's id is its index in src/main.asm's descriptor tables."
    Write-Host "  Reorder one without the other and tasks silently load the wrong"
    Write-Host "  library. Reconcile $headerPath with src/main.asm:"
    foreach ($p in $problems) { Write-Host "    - $p" -ForegroundColor Red }
    exit 1
}

Write-Host ("lib id lint: OK ({0} libraries: {1})" -f $order.Count, ($order -join ', '))
exit 0
