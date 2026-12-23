# verify-all.ps1 -- run the local verification sequence in CI order.
#
# This is a convenience wrapper, not a replacement for the individual gates:
# every step still runs its own script and fails the wrapper on its exit code.
# It is intended for maintainers who want one command that covers the same
# source gates, kernel/task/REU builds, budget ratchet and tests as CI.
#
# Usage:
#   pwsh -NoProfile -File tools/verify-all.ps1
#   pwsh -NoProfile -File tools/verify-all.ps1 -Shard 1/3
#   pwsh -NoProfile -File tools/verify-all.ps1 -SkipPy65
#
# -Shard passes --shard to tests/run_py65.py; omit it to run the whole suite.
# -SkipPy65 skips the standalone C tests and the py65 suite.
# -SkipCycles skips the cycle-ceiling check.
# -SkipVice skips the quick VICE smoke if tests/vice/smoke-quick.py exists.

param(
    [string]$Shard = '',
    [switch]$SkipPy65,
    [switch]$SkipCycles,
    [switch]$SkipVice
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
. "$PSScriptRoot/host.ps1"

if ($PythonExe -eq '') {
    Write-Error 'verify-all: no Python 3 interpreter found (set up .venv or install python3)'
    exit 1
}

function Run-Ps {
    param([string]$Script, [string[]]$Extra = @())
    & $PowerShellExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot $Script) @Extra
}

function Run-Py {
    param([string]$Script, [string[]]$Extra = @())
    & $PythonExe (Join-Path $root $Script) @Extra
}

function Invoke-Step {
    param([string]$Label, [scriptblock]$Block)
    Write-Host ''
    Write-Host "=== $Label"
    $global:LASTEXITCODE = 0
    & $Block
    $rc = $LASTEXITCODE
    if ($rc -ne 0) {
        Write-Host "verify-all: FAILED: $Label (exit $rc)"
        exit $rc
    }
}

# --- source-only gates (same set as gates.yml) -----------------------------
Invoke-Step 'REU-FS variable / offset arithmetic' { Run-Ps 'check-fs-offsets.ps1' }
Invoke-Step 'Library ids vs descriptor tables' { Run-Ps 'check-lib-ids.ps1' }
Invoke-Step 'Indirect operands are zero page' { Run-Ps 'check-zp-indirect.ps1' }
Invoke-Step 'No two zero-page labels share a byte' { Run-Py 'tools/check-zp-map.py' }
Invoke-Step 'Header fields use HDR_* constants' { Run-Ps 'check-header-offsets.ps1' }
Invoke-Step 'Generated task assembly is current' { Run-Ps 'gen-task-asm.ps1' @('-Check') }
Invoke-Step 'Kernel docs agree with jumptable.inc' { Run-Ps 'verify-jumptable-docs.ps1' }
Invoke-Step 'Call inventories agree with the tree' { Run-Ps 'verify-inventory-docs.ps1' }
Invoke-Step 'No non-ASCII bytes in code files' { Run-Py 'tools/check-ascii.py' }
Invoke-Step 'Relative documentation links resolve' { Run-Py 'tools/check-links.py' }
Invoke-Step 'Version string and quoted documents agree' { Run-Py 'tools/check-version.py' }
Invoke-Step 'musedit command tables' { Run-Py 'tools/check-mus-commands.py' }
Invoke-Step 'musedit timing model' { Run-Py 'tools/check-mus-timing.py' }
Invoke-Step 'musedit host walk' { Run-Py 'tools/check-musedit-walk.py' }
Invoke-Step 'musedit instance accesses set Y' { Run-Py 'tools/check-musedit-index.py' }
Invoke-Step 'kArg-block call arguments complete' { Run-Py 'tools/check-lib-call-args.py' }
Invoke-Step 'Library declarations in libMask' { Run-Py 'tools/check-lib-declares.py' }
Invoke-Step 'C binding table is current' { Run-Py 'tools/gen-clib.py' @('-Check') }
Invoke-Step 'Shared kernel-facts parser tests' { Run-Py 'tools/test_gordon_facts.py' }
Invoke-Step 'Host parser fuzzing (fixed seed)' { Run-Py 'tools/fuzz_host.py' @('--quick') }
Invoke-Step 'C fixup selftest' { Run-Py 'tools/cc-build.py' @('--selftest') }
Invoke-Step 'musedit generated glyphs' { Run-Py 'tools/gen-musedit-glyphs.py' @('-Check') }
Invoke-Step 'musedit generated tables' { Run-Py 'tools/gen-musedit-tables.py' @('-Check') }
Invoke-Step 'musedit generated messages' { Run-Py 'tools/gen-musedit-msgs.py' @('-Check') }
Invoke-Step 'shell messages' { Run-Py 'tools/gen-shell-msgs.py' @('-Check') }
Invoke-Step 'History-flavoured comments advisory' { Run-Py 'tools/scan-history.py' }

# --- build and layout / budget gates ---------------------------------------
Invoke-Step 'Kernel build, assertions and memory map' {
    Run-Ps 'verify-map.ps1' @('-Json', 'build/layout-facts.json')
}
Invoke-Step 'Fixed-address layout consistency' {
    Run-Py 'tools/check-layout-consistency.py' @('--sym', 'build/main.sym')
}
Invoke-Step 'Tasks and libraries' { Run-Ps 'build-tasks.ps1' }
Invoke-Step 'Size report and budget ratchet' {
    Run-Py 'tools/report-sizes.py' @('--kernel-json', 'build/layout-facts.json',
                                     '--json', 'build/size-report.json')
    if ($LASTEXITCODE -eq 0) {
        Run-Py 'tools/check-budgets.py' @('--report', 'build/size-report.json')
    }
}
Invoke-Step 'README source layout and file tree are current' {
    Run-Py 'tools/gen-file-tree.py' @('-Check')
}
Invoke-Step 'Generated documentation facts' {
    Run-Py 'tools/gen-doc-facts.py' @('-Check', '--report', 'build/size-report.json')
}
Invoke-Step 'REU images' { Run-Ps 'build-reu.ps1' }
Invoke-Step 'REU filesystem layout' { Run-Ps 'check-reu-fs.ps1' }
Invoke-Step 'REU image matches built binaries' { Run-Ps 'check-reu-current.ps1' }
Invoke-Step 'Smoke golden dir figures' { Run-Py 'tools/check-smoke-golden.py' }

# --- tests -----------------------------------------------------------------
if (-not $SkipPy65) {
    Invoke-Step 'C py65 tests' {
        $failed = 0
        foreach ($test in (Get-ChildItem (Join-Path $root 'tests/py65/c_*.py') | Sort-Object Name)) {
            Write-Host "  $($test.Name)"
            & $PythonExe $test.FullName
            if ($LASTEXITCODE -ne 0) {
                $failed = $LASTEXITCODE
                break
            }
        }
        $global:LASTEXITCODE = $failed
    }
    Invoke-Step 'py65 suite' {
        $pyArgs = @((Join-Path $root 'tests/run_py65.py'))
        if ($Shard -ne '') { $pyArgs += @('--shard', $Shard) }
        & $PythonExe @pyArgs
    }
}

if (-not $SkipCycles) {
    Invoke-Step 'Cycle ceilings' {
        Run-Py 'tools/measure-cycles.py' @('--max', 'tools/cycle-ceilings.json')
    }
}

if (-not $SkipVice) {
    $viceQuick = Join-Path $root 'tests/vice/smoke-quick.py'
    if (Test-Path $viceQuick) {
        Invoke-Step 'VICE quick smoke' {
            & $PythonExe $viceQuick --image (Join-Path $root 'reu/REU.bin')
        }
    } else {
        Write-Host ''
        Write-Host '=== VICE quick smoke: tests/vice/smoke-quick.py not present yet -- skipped'
    }
}

Write-Host ''
Write-Host 'verify-all: all selected checks passed'
