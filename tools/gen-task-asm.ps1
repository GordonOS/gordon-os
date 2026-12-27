# gen-task-asm.ps1 - generate the task pipeline inputs from one manifest.
#
#   tools/tasks.json  ->  tools/assemble-tasks.asm   (stage 1: 3x assembly)
#                         tools/gen-fixups.asm       (stage 2: fixup tables)
#
# Why generated: KickAssembler needs a distinct `.segmentdef`/`outBin` per
# task, and a segment NAME must be a literal identifier at parse time - a
# computed name dies with "Not implemented", and a macro parameter as the
# name expands to "Invalid directive" (`.import source` also demands a
# string constant). So the per-task blocks cannot be produced by the
# assembler and have to be emitted text.
#
# Usage:
#   gen-task-asm.ps1           write the files if they are stale
#   gen-task-asm.ps1 -Check    write nothing; fail if the files are stale
#
# Keep this file pure ASCII: PowerShell 5.1 reads BOM-less .ps1 files as
# ANSI, so non-ASCII bytes corrupt string parsing.

param([switch]$Check)

$ErrorActionPreference = "Stop"

Set-Location (Split-Path -Parent $PSScriptRoot)   # project root (tools/..)

$manifestPath = "tools/tasks.json"
if (-not (Test-Path $manifestPath)) {
    throw "Missing $manifestPath - it is the source of truth for the task pipeline"
}

$manifest = (Get-Content -Raw $manifestPath) | ConvertFrom-Json
$tasks = @($manifest.tasks)
if ($tasks.Count -eq 0) { throw "$manifestPath lists no tasks" }

# A C task (lang = c) is built by tools/cc-build.py, not by KickAssembler: it has
# no .asm wrapper and no fixup derivation here, so it is skipped by both
# generated files. Everything else in the manifest is an assembly task.
$asmTasks = @($tasks | Where-Object { -not ($_.PSObject.Properties.Name -contains 'lang') -or $_.lang -ne 'c' })

# Normalise line endings so a CRLF/LF difference never counts as "stale".
function Get-Normalised([string]$text) { return ($text -replace "`r`n", "`n") }

# The generated files are stored with the repository's own ending (LF); the
# builders join with LF and the writer converts to whatever the destination
# file already uses, so a Windows checkout of the repo (CRLF) is not rewritten
# line-for-line on the next regeneration.
function Get-Eol([string]$text) { if ($text -match "`r`n") { return "`r`n" } else { return "`n" } }

# An entry's "overlays" object, validated, or $null.
#   { "size": <the window's bytes>,
#     "manager": <the label of the task's OvManager call, e.g. "xxOvm"; the manager
#                 reserves the window as <manager>.win .. <manager>.winEnd>,
#     "files": [ [ <one .inc per overlay> ], ... ]   -- one list per overlay file, or
#     "sources": [ <one .inc per overlay> ] }        -- the same as one file
# Overlays are numbered across the files in order, overlay 0 first. The files are
# <stem>.ovl (it holds the directory), then <stem>.ov1 .. <stem>.ov9, <stem> being the
# task's fsName before the dot; each is written to tasks-out/<name>.ovl / .ov1 ...
function Get-Overlays($t) {
    if (-not ($t.PSObject.Properties.Name -contains 'overlays') -or -not $t.overlays) { return $null }
    $ov = $t.overlays
    if ($t.kind -eq 'lib') { throw "$($t.name): a library cannot have overlays (it is shared by every task that loads it)" }
    foreach ($f in 'size', 'manager') {
        if (-not ($ov.PSObject.Properties.Name -contains $f)) { throw "$($t.name): overlays.$f is missing" }
    }
    $files = @()
    if ($ov.PSObject.Properties.Name -contains 'files') {
        foreach ($g in @($ov.files)) { $files += ,@($g) }
    } elseif ($ov.PSObject.Properties.Name -contains 'sources') {
        $files += ,@($ov.sources)
    } else { throw "$($t.name): overlays needs files (a list per overlay file) or sources" }
    if ($files.Count -lt 1 -or $files.Count -gt 10) { throw "$($t.name): 1-10 overlay files (got $($files.Count))" }
    $sources = @(); $fileOf = @()
    for ($f = 0; $f -lt $files.Count; $f++) {
        if (@($files[$f]).Count -lt 1) { throw "$($t.name): overlay file $f lists no overlay" }
        foreach ($s in @($files[$f])) { $sources += $s; $fileOf += $f }
    }
    if ($sources.Count -gt 31) { throw "$($t.name): 1-31 overlays (got $($sources.Count))" }
    if ([int]$ov.size -lt 1 -or [int]$ov.size -gt 4096) { throw "$($t.name): overlays.size must be 1-4096 bytes" }
    $stem = ($t.fsName -split '\.')[0]
    $names = @(); $outs = @()
    for ($f = 0; $f -lt $files.Count; $f++) {
        $ext = if ($f -eq 0) { 'ovl' } else { "ov$f" }
        $names += "$stem.$ext"; $outs += "$($t.name).$ext"
        if ("$stem.$ext".Length -gt 11) { throw "$($t.name): the overlay file name $stem.$ext is over 11 characters" }
    }
    return [pscustomobject]@{ window = "$($ov.manager).win"; size = [int]$ov.size; manager = $ov.manager;
                              sources = $sources; fileOf = $fileOf; names = $names; outs = $outs }
}

# ---------------------------------------------------------------- stage 1
function New-AssembleTasksText {
    $L = New-Object System.Collections.Generic.List[string]

    # --- fixed preamble ---
    $preamble = @(
        '// =========================================='
        '//  assemble-tasks.asm - stage 1 of fixup generation'
        '// =========================================='
        '//  GENERATED FILE - do not edit by hand.'
        '//  Source of truth: tools/tasks.json'
        '//  Regenerate:     tools/gen-task-asm.ps1'
        '//'
        '//  Assembles each task THREE times so tools/gen-fixups.asm can diff'
        '//  the code bodies:'
        '//'
        '//    java -cp KickAss.jar kickass.KickAssembler \'
        '//         -afo -libdir src tools/assemble-tasks.asm :shift=0'
        '//    java -cp KickAss.jar kickass.KickAssembler \'
        '//         -afo -libdir src tools/assemble-tasks.asm :shift=256'
        '//    java -cp KickAss.jar kickass.KickAssembler \'
        '//         -afo -libdir src tools/assemble-tasks.asm :shift=512'
        '//'
        '//  Run from the project root. :shift=0 -> *.base.bin,'
        '//  :shift=256 -> *.shift.bin (origin + $100),'
        '//  :shift=512 -> *.check.bin (origin + $200, relocation verification).'
        '//'
        '//  Each task source sets NO .pc - this script sets it.'
        '//  The header ORIGIN field inside each source is a hard-coded'
        '//  literal, so it stays identical in all three variants.'
        '//  Task sources zero-pad to 256 bytes, so the code body'
        '//  always starts at file offset 256 in every variant.'
        '// =========================================='
        ''
        '.var SHIFT = cmdLineVars.get("shift").asNumber()'
        '.var variant = (SHIFT == 0) ? "base" : (SHIFT == 256 ? "shift" : "check")'
        ''
        '// Shared kernel API constants (import once - task sources rely on these)'
        '.import source "kernel/jumptable.inc"'
        '.const syscall = kSyscall       // old task sources use the internal name'
        ''
        '// Shared task API aliases (kernel addresses - keep in sync with the'
        '// kernel build; src/main.asm .asserts the critical ones). Defined here'
        '// ONCE because KickAssembler symbols are global across all segments.'
        '.const dataPtr     = $F1'
        '.const taskNamePtr = $F3'
        '.const kPtr        = $F5'
        '.const spawnPtr    = $F7'
        '.const srcPtr      = $F9'
        '.const kArg        = $4000'
        '.const screenBase  = $E11C'
        ''
        '// Shared kernel-data addresses (taskState/totalTasks/taskParent/dynTask*...)'
        '// - defined once, imported globally so every task sees them without'
        '// re-defining (KickAssembler symbols are global across all segments).'
        '.import source "src/tasks/kernel-data.inc"'
        ''
        '// fp.lib shared constants (FP_ZP_*/FP_* opcodes/errors + assert macros)'
        '// - imported globally; lib and task sources must NOT import it again.'
        '.import source "src/libs/fp.inc"'
        ''
        '// mouse.lib shared constants (MOUSE_* opcodes + the kArg result map)'
        '// - imported globally; lib and task sources must NOT import it again.'
        '.import source "src/libs/mouse.inc"'
        ''
        '// joy.lib shared constants (JOY_* opcode + the direction/fire bits)'
        '// - imported globally; lib and task sources must NOT import it again.'
        '.import source "src/libs/joy.inc"'
        ''
        '// Pool geometry (single source of truth) - POOL_* + poolAsl/poolLsr.'
        '// The same file the kernel build imports (via kernel.inc), imported once here.'
        '.import source "src/kernel/pool.inc"'
        ''
        '// Task header ABI (magic, flags, libMask bits) - single source'
        '// of truth; the kernel build imports the same file via kernel.inc.'
        '.import source "src/kernel/task-header.inc"'
        ''
        '// Task overlays (OvManager/OvEntry macros) - defined once, used by any task'
        '// whose tools/tasks.json entry has "overlays" (writing-relocatable-tasks.md section 16).'
        '.import source "src/tasks/overlay.inc"'
        ''
        '// Sprite shadow ABI (SPR_SHD_* offsets, SPR_SLOT* addresses and the'
        '// sprOn/sprColour/sprMode/... macros). The offsets are what spriteCommit'
        '// publishes to $D000-$D02E once per frame; the kernel side of the'
        '// contract is src/kernel/sprite.inc and src/main.asm pins both sides.'
        '.import source "src/tasks/sprite-shadow.inc"'
        ''
    )
    foreach ($line in $preamble) { $L.Add($line) }

    $libsSeen = $false
    foreach ($t in $asmTasks) {
        if ($t.kind -eq 'lib' -and -not $libsSeen) {
            $L.Add('// --- dynamic libraries ---')
            $libsSeen = $true
        }
        $taskNote = ''
        if ($t.PSObject.Properties.Name -contains 'note' -and $t.note) { $taskNote = ' - ' + $t.note }
        $L.Add(('// --- {0}{1} ---' -f $t.name, $taskNote))
        $ov = Get-Overlays $t
        if ($ov) {
            $L.Add(('.const {0}OvWinSize = {1}' -f $t.name, $ov.size))
            $L.Add(('.const {0}OvCount = {1}' -f $t.name, $ov.sources.Count))
            $L.Add(('.var {0}OvNames = List().add({1})' -f $t.name, (($ov.names | ForEach-Object { '"' + $_ + '"' }) -join ', ')))
        }
        $L.Add(('.segmentdef {0}Out [outBin="../tasks-out/temp/{0}." + variant + ".bin"]' -f $t.name))
        $L.Add(('.segment {0}Out' -f $t.name))
        $L.Add(('.pc = {0} + SHIFT' -f $t.origin))
        $L.Add(('.import source "{0}"' -f $t.source))
        if ($ov) {
            # each overlay is assembled at the window, so it moves with the variant like the
            # code does and gen-fixups.asm derives its fixups the same way
            for ($k = 0; $k -lt $ov.sources.Count; $k++) {
                $L.Add(('.segmentdef {0}Ov{1} [outBin="../tasks-out/temp/{0}.ov{1}." + variant + ".bin"]' -f $t.name, $k))
                $L.Add(('.segment {0}Ov{1}' -f $t.name, $k))
                $L.Add('.pc = $1000')
                $L.Add(('.pseudopc {0} {{' -f $ov.window))
                $L.Add(('.import source "{0}"' -f $ov.sources[$k]))
                $L.Add(('.assert "{0}: overlay {1} fits the window", (* - {2}) <= {0}OvWinSize, true' -f $t.name, $k, $ov.window))
                $L.Add('}')
            }
            # where things are, as code offsets (the same in every variant): the window, the
            # stamp word and its size for gen-fixups.asm, then the manager's entry points and
            # state for tests and tools (a macro call's labels are not in the symbol file)
            $L.Add(('.segmentdef {0}OvMeta [outBin="../tasks-out/temp/{0}.ovmeta." + variant + ".bin"]' -f $t.name))
            $L.Add(('.segment {0}OvMeta' -f $t.name))
            $L.Add('.pc = $1000')
            $L.Add(('.word {0} - ({1} + SHIFT + 256)' -f $ov.window, $t.origin))
            $L.Add(('.word {0}.stamp - ({1} + SHIFT + 256)' -f $ov.manager, $t.origin))
            $L.Add(('.word {0}OvWinSize' -f $t.name))
            foreach ($m in 'init', 'ensure', 'reset', 'res', 'depth', 'ok', 'delta') {
                $L.Add(('.word {0}.{1} - ({2} + SHIFT + 256)' -f $ov.manager, $m, $t.origin))
            }
            # the window's end: gen-fixups.asm checks the reserved size against the manifest
            $L.Add(('.word {0}.winEnd - ({1} + SHIFT + 256)' -f $ov.manager, $t.origin))
        }
        $L.Add('')
    }
    return ($L -join "`n")
}

# Stage 2 for a task with overlays: read where the window and the stamp are, derive and
# verify each overlay's fixups exactly as a task body's are (base/shift diff, check
# assembly), refuse one longer than the window, and compute the build stamp.
function Add-OverlayDerivation($L, $n, $ov) {
    $count = $ov.sources.Count
    $L.Add('// --- overlays (writing-relocatable-tasks.md section 16) ---')
    $L.Add(('.var {0}Meta     = LoadBinary("../tasks-out/temp/{0}.ovmeta.base.bin")' -f $n))
    $L.Add(('.var {0}WinOff   = ({0}Meta.get(0) & $FF) | (({0}Meta.get(1) & $FF) << 8)' -f $n))
    $L.Add(('.var {0}StampOff = ({0}Meta.get(2) & $FF) | (({0}Meta.get(3) & $FF) << 8)' -f $n))
    $L.Add(('.var {0}WinSize  = ({0}Meta.get(4) & $FF) | (({0}Meta.get(5) & $FF) << 8)' -f $n))
    $L.Add(('.var {0}WinEnd   = ({0}Meta.get(20) & $FF) | (({0}Meta.get(21) & $FF) << 8)' -f $n))
    $L.Add(('.if ({0}WinEnd - {0}WinOff != {0}WinSize) {{ .error "{0}: the window reserves " + ({0}WinEnd - {0}WinOff) + " bytes, not the manifest''s " + {0}WinSize }}' -f $n))
    $L.Add(('.if ({0}WinOff + {0}WinSize > {0}CodeSize) {{ .error "{0}: the window runs past the code" }}' -f $n))
    $L.Add(('.if ({0}StampOff + 2 > {0}CodeSize) {{ .error "{0}: the stamp word is not in the code" }}' -f $n))
    $L.Add(('.if (({0}StampOff + 2 > {0}WinOff) && ({0}StampOff < {0}WinOff + {0}WinSize)) {{ .error "{0}: the stamp word is inside the window" }}' -f $n))
    $L.Add(('.var {0}OvBodies = List()' -f $n))
    $L.Add(('.var {0}OvFix    = List()' -f $n))
    for ($k = 0; $k -lt $count; $k++) {
        $v = '{0}Ov{1}' -f $n, $k
        $L.Add(('.var {0}Base  = LoadBinary("../tasks-out/temp/{1}.ov{2}.base.bin")' -f $v, $n, $k))
        $L.Add(('.var {0}Shift = LoadBinary("../tasks-out/temp/{1}.ov{2}.shift.bin")' -f $v, $n, $k))
        $L.Add(('.var {0}Check = LoadBinary("../tasks-out/temp/{1}.ov{2}.check.bin")' -f $v, $n, $k))
        $L.Add(('.var {0}Fix   = List()' -f $v))
        $L.Add(('.if ({0}Base.getSize() > {1}WinSize) {{ .error "{1}: overlay {2} is longer than the window" }}' -f $v, $n, $k))
        $L.Add(('.for (var i = 0; i < {0}Base.getSize(); i++) {{' -f $v))
        $L.Add(('    .if ((({0}Shift.get(i) & $FF) - ({0}Base.get(i) & $FF)) == 1) {{ .eval {0}Fix.add(i) }}' -f $v))
        $L.Add('}')
        $L.Add(('.var {0}Fi = 0' -f $v))
        $L.Add(('.for (var i = 0; i < {0}Base.getSize(); i++) {{' -f $v))
        $L.Add(('    .if (({0}Fi < {0}Fix.size()) && (i == {0}Fix.get({0}Fi))) {{' -f $v))
        $L.Add(('        .if (((({0}Base.get(i) & $FF) + 2) & $FF) != ({0}Check.get(i) & $FF)) {{ .error "{1}: overlay {2} fixup verify failed at offset " + i }}' -f $v, $n, $k))
        $L.Add(('        .eval {0}Fi++' -f $v))
        $L.Add('    } else {')
        $L.Add(('        .if (({0}Base.get(i) & $FF) != ({0}Check.get(i) & $FF)) {{ .error "{1}: overlay {2} non-fixup byte changed at offset " + i }}' -f $v, $n, $k))
        $L.Add('    }')
        $L.Add('}')
        $L.Add(('.eval {0}OvBodies.add({1}Base)' -f $n, $v))
        $L.Add(('.eval {0}OvFix.add({1}Fix)' -f $n, $v))
        $L.Add(('.print "{0}: overlay {1}: " + {2}Base.getSize() + " bytes, " + {2}Fix.size() + " fixups, relocation verification OK"' -f $n, $k, $v))
    }
    $L.Add('// the build stamp: a 16-bit rotate-and-add over the code (stamp word zero) and')
    $L.Add('// every overlay body; the task compares its copy with the directory''s')
    $L.Add(('.var {0}Stamp = 0' -f $n))
    $L.Add(('.for (var i = 0; i < {0}CodeSize; i++) {{ .eval {0}Stamp = ((({0}Stamp << 1) | ({0}Stamp >> 15)) + ({0}Base.get(256 + i) & $FF)) & $FFFF }}' -f $n))
    $L.Add(('.for (var k = 0; k < {0}OvBodies.size(); k++) {{' -f $n))
    $L.Add(('    .var b = {0}OvBodies.get(k)' -f $n))
    $L.Add(('    .for (var i = 0; i < b.getSize(); i++) {{ .eval {0}Stamp = ((({0}Stamp << 1) | ({0}Stamp >> 15)) + (b.get(i) & $FF)) & $FFFF }}' -f $n))
    $L.Add('}')
    $L.Add(('.if ({0}Stamp == 0) {{ .eval {0}Stamp = 1 }}' -f $n))
    $L.Add(('.print "{0}: {1} overlays, window " + {0}WinSize + " bytes at code offset " + {0}WinOff + ", stamp $" + toHexString({0}Stamp)' -f $n, $count))
    $L.Add('')
}

# Stage 2 output for a task with overlays: its overlay files. The first holds the
# directory -- 'O','V', the stamp, the overlay count, the window size, the file count,
# then per overlay its file, body offset, body length, fixup-table offset and fixup count
# (offsets within that file) -- and every further file starts 'O','V' + the stamp; each
# file then holds its overlays' bodies, each followed by its fixup table and $FFFF.
function Add-OverlayOutput($L, $n, $ov) {
    $nf = $ov.names.Count
    $L.Add('// --- the overlay files ---')
    $L.Add(('.var {0}OvFileOf = List().add({1})' -f $n, ($ov.fileOf -join ', ')))
    $L.Add(('.var {0}OvPos = List()' -f $n))
    $L.Add(('.var {0}FilePos = List().add(8 + 9 * {0}OvBodies.size(){1})' -f $n, (', 4' * ($nf - 1))))
    $L.Add(('.for (var k = 0; k < {0}OvBodies.size(); k++) {{' -f $n))
    $L.Add(('    .var f = {0}OvFileOf.get(k)' -f $n))
    $L.Add(('    .eval {0}OvPos.add({0}FilePos.get(f))' -f $n))
    $L.Add(('    .eval {0}FilePos.set(f, {0}FilePos.get(f) + {0}OvBodies.get(k).getSize() + 2 * {0}OvFix.get(k).size() + 2)' -f $n))
    $L.Add('}')
    $L.Add(('.for (var f = 0; f < {0}FilePos.size(); f++) {{' -f $n))
    $L.Add(('    .if ({0}FilePos.get(f) > $FFFF) {{ .error "{0}: overlay file " + f + " is over 64 KB (an REU FS file''s size is 16-bit)" }}' -f $n))
    $L.Add('}')
    for ($f = 0; $f -lt $nf; $f++) {
        $L.Add(('.segmentdef {0}Ovl{1} [outBin="../tasks-out/{2}"]' -f $n, $f, $ov.outs[$f]))
        $L.Add(('.segment {0}Ovl{1}' -f $n, $f))
        $L.Add('    .byte $4F, $56                                  // O, V')
        $L.Add(('    .word {0}Stamp' -f $n))
        if ($f -eq 0) {
            $L.Add(('    .byte {0}OvBodies.size()' -f $n))
            $L.Add(('    .word {0}WinSize' -f $n))
            $L.Add(('    .byte {0}' -f $nf))
            $L.Add(('    .for (var k = 0; k < {0}OvBodies.size(); k++) {{' -f $n))
            $L.Add(('        .var len = {0}OvBodies.get(k).getSize()' -f $n))
            $L.Add(('        .byte {0}OvFileOf.get(k)' -f $n))
            $L.Add(('        .word {0}OvPos.get(k), len, {0}OvPos.get(k) + len, {0}OvFix.get(k).size()' -f $n))
            $L.Add('    }')
        }
        $L.Add(('    .for (var k = 0; k < {0}OvBodies.size(); k++) {{' -f $n))
        $L.Add(('        .if ({0}OvFileOf.get(k) == {1}) {{' -f $n, $f))
        $L.Add(('            .var b = {0}OvBodies.get(k)' -f $n))
        $L.Add('            .fill b.getSize(), b.get(i)')
        $L.Add(('            .var fx = {0}OvFix.get(k)' -f $n))
        $L.Add('            .for (var x = 0; x < fx.size(); x++) { .word fx.get(x) }')
        $L.Add('            .word $FFFF')
        $L.Add('        }')
        $L.Add('    }')
    }
    $L.Add('')
}

# ---------------------------------------------------------------- stage 2
function New-GenFixupsText {
    $L = New-Object System.Collections.Generic.List[string]

    $preamble = @(
        '// =========================================='
        '//  gen-fixups.asm - stage 2 of fixup generation'
        '// =========================================='
        '//  GENERATED FILE - do not edit by hand.'
        '//  Source of truth: tools/tasks.json'
        '//  Regenerate:     tools/gen-task-asm.ps1'
        '//'
        '//  Reads the base/shift/check temp assemblies produced by'
        '//  assemble-tasks.asm and emits the final task binaries:'
        '//'
        '//    header + zero-pad to 256 + code body + fixup words + $FFFF'
        '//'
        '//  Fixup rule: every code byte where shift[i] == base[i] + 1 is an'
        '//  absolute high byte, i.e. a relocation site. Offsets are'
        '//  code-body-relative; the loader adds the page delta to each.'
        '//'
        '//    java -cp KickAss.jar kickass.KickAssembler -afo tools/gen-fixups.asm'
        '//'
        '//  Run from the project root, AFTER all three assemble-tasks runs.'
        '// =========================================='
        ''
    )
    foreach ($line in $preamble) { $L.Add($line) }

    foreach ($t in $asmTasks) {
        $n = $t.name
        $out = "$n.bin"
        if ($t.PSObject.Properties.Name -contains 'out' -and $t.out) { $out = $t.out }
        $taskNote = ''
        if ($t.PSObject.Properties.Name -contains 'note' -and $t.note) { $taskNote = ' - ' + $t.note }

        $L.Add(('// --- {0}{1} ---' -f $n, $taskNote))
        $L.Add(('.var {0}Base     = LoadBinary("../tasks-out/temp/{0}.base.bin")' -f $n))
        $L.Add(('.var {0}Shift    = LoadBinary("../tasks-out/temp/{0}.shift.bin")' -f $n))
        $L.Add(('.var {0}Check    = LoadBinary("../tasks-out/temp/{0}.check.bin")' -f $n))
        $L.Add(('.var {0}NameLen  = {0}Base.get(13)' -f $n))
        $L.Add(('.var {0}CodeSize = {0}Base.getSize() - 256' -f $n))
        $L.Add(('.var {0}Fixups   = List()' -f $n))
        $L.Add('')
        $L.Add('// scan: a code byte that advanced by exactly one page is a high byte.')
        $L.Add('// Mask both operands to 0..255 - LoadBinary returns signed bytes, and')
        $L.Add('// an unmasked difference is only correct while no byte crosses $80.')
        $L.Add('.for (var i = 256; i < {0}Base.getSize(); i++) {{' -f $n)
        $L.Add('    .if ((({0}Shift.get(i) & $FF) - ({0}Base.get(i) & $FF)) == 1) {{' -f $n)
        $L.Add('        .eval {0}Fixups.add(i - 256)' -f $n)
        $L.Add('    }')
        $L.Add('}')
        $L.Add(('.print "{0}: " + {0}CodeSize + " bytes of code, " + {0}Fixups.size() + " fixups"' -f $n))
        $L.Add('')
        $L.Add('// verify fixups: base + 2 pages must equal check.')
        $L.Add('.for (var f = 0; f < {0}Fixups.size(); f++) {{' -f $n)
        $L.Add('    .var idx = 256 + {0}Fixups.get(f)' -f $n)
        $L.Add('    .if (((({0}Base.get(idx) & $FF) + 2) & $FF) != ({0}Check.get(idx) & $FF)) {{' -f $n)
        $L.Add('        .error "{0}: fixup verify failed at code offset " + {0}Fixups.get(f)' -f $n)
        $L.Add('    }')
        $L.Add('}')
        $L.Add('')
        $L.Add('// verify position independence: every NON-fixup byte must be equal.')
        $L.Add('.var {0}Fi = 0' -f $n)
        $L.Add('.for (var i = 256; i < {0}Base.getSize(); i++) {{' -f $n)
        $L.Add('    .if (({0}Fi < {0}Fixups.size()) && (i - 256 == {0}Fixups.get({0}Fi))) {{' -f $n)
        $L.Add('        .eval {0}Fi++' -f $n)
        $L.Add('    } else {')
        $L.Add('        .if (({0}Base.get(i) & $FF) != ({0}Check.get(i) & $FF)) {{' -f $n)
        $L.Add('            .error "{0}: non-fixup byte changed at code offset " + (i - 256)' -f $n)
        $L.Add('        }')
        $L.Add('    }')
        $L.Add('}')
        $L.Add(('.print "{0}: relocation verification OK"' -f $n))
        $L.Add('')
        $ov = Get-Overlays $t
        if ($ov) { Add-OverlayDerivation $L $n $ov }
        $L.Add(('.segmentdef {0}Final [outBin="../tasks-out/{1}"]' -f $n, $out))
        $L.Add(('.segment {0}Final' -f $n))
        $L.Add('')
        $L.Add('// magic byte 1 (+0) is shared.')
        $L.Add('.fill 2, {0}Base.get(i)' -f $n)
        $L.Add('')
        $L.Add('// Header: flags..name, then the fixup trailer (16-bit count + the')
        $L.Add('// table offset), then zero padding up to byte 255, which carries the')
        $L.Add('// interface version (TASK_ABI) exactly as the source header wrote it.')
        $L.Add('    .fill 12 + {0}NameLen, {0}Base.get(2 + i)      // flags..libMask hi..name' -f $n)
        $L.Add('    .word {0}Fixups.size()                          // fixup count (16-bit)' -f $n)
        $L.Add('    .word 256 + {0}CodeSize                         // fixup_offset (file offset of the table)' -f $n)
        $L.Add('    .if (18 + {0}NameLen > 255) {{' -f $n)
        $L.Add('        .error "{0}: header overflow"' -f $n)
        $L.Add('    }')
        $L.Add('    .fill 255 - (18 + {0}NameLen), 0                // pad up to the version byte' -f $n)
        $L.Add('    .byte {0}Base.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)' -f $n)
        if ($ov) {
            $L.Add('    // code body, with the build stamp in the task''s stamp word')
            $L.Add('    .fill {0}CodeSize, (i == {0}StampOff) ? <{0}Stamp : ((i == {0}StampOff + 1) ? >{0}Stamp : {0}Base.get(256 + i))' -f $n)
        } else {
            $L.Add('    .fill {0}CodeSize, {0}Base.get(256 + i)         // code body' -f $n)
        }
        $L.Add('    .for (var f = 0; f < {0}Fixups.size(); f++) {{' -f $n)
        $L.Add('        .word {0}Fixups.get(f)' -f $n)
        $L.Add('    }')
        $L.Add('    .word $FFFF')
        $L.Add('')
        if ($ov) { Add-OverlayOutput $L $n $ov }
    }
    return ($L -join "`n")
}

# ------------------------------------------------------------------ main
$targets = @(
    @{ Path = "tools/assemble-tasks.asm"; Text = (New-AssembleTasksText) },
    @{ Path = "tools/gen-fixups.asm";     Text = (New-GenFixupsText) }
)

$stale = New-Object System.Collections.Generic.List[string]
foreach ($t in $targets) {
    $disk = $null
    if (Test-Path $t.Path) { $disk = [IO.File]::ReadAllText((Join-Path (Get-Location) $t.Path)) }
    if ($null -eq $disk -or (Get-Normalised $disk) -ne (Get-Normalised $t.Text)) { $stale.Add($t.Path) }
}

if ($Check) {
    if ($stale.Count -gt 0) {
        throw ("Generated task asm is stale: " + ($stale -join ", ") + " - run tools/gen-task-asm.ps1")
    }
    Write-Host "task pipeline asm is up to date ($($tasks.Count) tasks/libraries)"
    exit 0
}

if ($stale.Count -eq 0) {
    Write-Host "task pipeline asm is up to date ($($tasks.Count) tasks/libraries)"
    exit 0
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
foreach ($t in $targets) {
    $full = Join-Path (Get-Location) $t.Path
    $eol = "`n"
    if (Test-Path $full) { $eol = Get-Eol ([IO.File]::ReadAllText($full)) }
    $body = $t.Text
    if ($eol -ne "`n") { $body = $body -replace "`n", $eol }
    [IO.File]::WriteAllText($full, $body, $utf8NoBom)
    Write-Host "wrote $($t.Path)"
}
Write-Host "regenerated the task pipeline asm from tools/tasks.json ($($tasks.Count) entries)"
exit 0
