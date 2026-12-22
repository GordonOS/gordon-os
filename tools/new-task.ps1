# new-task.ps1 - scaffold a new relocatable task or shell command.
#
#   tools/new-task.ps1 -Name hello -Kind tsk
#   tools/new-task.ps1 -Name hi -Kind com
#   tools/new-task.ps1 -Name tock -Kind tsk -Libs time,string -Note "prints the TOD"
#
# What it does:
#   1. writes a wrapper (<name>.asm: the task header) and a body (<name>.inc) that
#      builds and runs as it stands -- src/tasks/dynamic/ for a .tsk, src/tasks/cmd/
#      for a .com. A .tsk takes the display, prints a line and exits on 'q'; a .com
#      shares the shell's screen, prints a line and its arguments, and exits;
#   2. appends the entry to tools/tasks.json (at the end, so the REU image keeps
#      its layout) and regenerates the pipeline files (tools/gen-task-asm.ps1);
#   3. for a .com, adds its row to $LiveLazy in tools/check-pool-budget.ps1:
#      kShareScreen loads screen.lib the moment the command runs;
#   4. prints the steps that are left.
#
# Rules it enforces, so the build does not find them later:
#   - the name is the command word or `run` name and the FS name's stem: a-z and
#     0-9, a letter first, at most 7 characters (the REU FS caps a filename at 11,
#     extension included);
#   - nothing in the manifest has the name or the FS name already;
#   - none of the labels the template defines exists anywhere in src/: every task
#     is assembled in one KickAssembler run, in one global namespace.
#
# -Libs sets the header's libMask; the template itself calls none of them, so a
# lazy library the task's code goes on to call also needs a $LiveLazy row (the
# closing message says which). Library names are the file stems: time, fswrite,
# gfx, fp, string, sid, ipc, sprite, mouse, fsread, joy, screen, sprmult.
#
# Keep this file pure ASCII: PowerShell 5.1 reads BOM-less .ps1 files as ANSI.

param(
    [Parameter(Mandatory = $true)][string]$Name,
    [Parameter(Mandatory = $true)][ValidateSet('tsk', 'com')][string]$Kind,
    [string[]]$Libs = @(),
    [string]$Note = ''
)

$ErrorActionPreference = "Stop"
Set-Location (Split-Path -Parent $PSScriptRoot)   # project root (tools/..)

function Fail([string]$msg) {
    Write-Host "new-task: $msg" -ForegroundColor Red
    exit 1
}

# Files are written as the tree keeps them: ASCII, LF, no BOM.
function Write-Lf([string]$path, [string]$text) {
    $enc = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $path), ($text -replace "`r`n", "`n"), $enc)
}

# --- the name -------------------------------------------------------------
if ($Name -cnotmatch '^[a-z][a-z0-9]{0,6}$') {
    Fail "the name must be a-z/0-9, start with a letter and be at most 7 characters (got '$Name')"
}
$fsName = "$Name.$Kind"
$dir = if ($Kind -eq 'tsk') { 'src/tasks/dynamic' } else { 'src/tasks/cmd' }
$wrapper = "$dir/$Name.asm"
$body = "$dir/$Name.inc"
foreach ($f in @($wrapper, $body)) {
    if (Test-Path $f) { Fail "$f exists already" }
}

$manifestPath = 'tools/tasks.json'
$manifestText = Get-Content -Raw $manifestPath
$manifest = $manifestText | ConvertFrom-Json
foreach ($t in $manifest.tasks) {
    if ($t.name -eq $Name) { Fail "tasks.json already has a task named '$Name'" }
    if ($t.fsName -eq $fsName) { Fail "tasks.json already has a file '$fsName'" }
}

# --- the labels the template defines must be free -------------------------
$suffixes = if ($Kind -eq 'tsk') {
    @('', 'BinStart', 'Name', 'NameEnd', 'BodyStart', 'End', 'Wait', 'Exit', 'Msg')
} else {
    @('', 'BinStart', 'Name', 'NameEnd', 'BodyStart', 'End', 'Eol', 'Exit', 'Msg', 'ArgMsg')
}
$labels = $suffixes | ForEach-Object { "$Name$_" }
$alt = ($labels | ForEach-Object { [regex]::Escape($_) }) -join '|'
$defRe = "(?m)^\s*($alt)\s*:|\.(?:const|label|var)\s+($alt)\b"
$sources = @(Get-ChildItem -Path 'src' -Recurse -Include '*.asm', '*.inc' -File) + @(Get-Item 'tools/assemble-tasks.asm')
foreach ($src in $sources) {
    $m = [regex]::Match((Get-Content -Raw $src.FullName), $defRe)
    if ($m.Success) {
        $hit = if ($m.Groups[1].Success) { $m.Groups[1].Value } else { $m.Groups[2].Value }
        Fail "the label '$hit' is defined in $($src.FullName.Substring((Get-Location).Path.Length + 1)) -- pick another name"
    }
}

# --- libraries ------------------------------------------------------------
$libIds = [ordered]@{
    time = 'LIB_TIME'; fswrite = 'LIB_FSWRITE'; gfx = 'LIB_GFX'; fp = 'LIB_FP'
    string = 'LIB_STRING'; sid = 'LIB_SID'; ipc = 'LIB_IPC'; sprite = 'LIB_SPRITE'
    mouse = 'LIB_MOUSE'; fsread = 'LIB_FSREAD'; joy = 'LIB_JOY'; screen = 'LIB_SCREEN'
    sprmult = 'LIB_SPRMULT'; overlay = 'LIB_OVERLAY'; stdio = 'LIB_STDIO'
}
$eager = @('gfx', 'fp', 'sprite', 'mouse', 'sprmult')
$want = @()
foreach ($l in ($Libs | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ -ne '' })) {
    $l = $l -replace '\.lib$', ''
    if (-not $libIds.Contains($l)) { Fail "unknown library '$l' (one of: $($libIds.Keys -join ', '))" }
    if ($want -notcontains $l) { $want += $l }
}
if ($Kind -eq 'com' -and $want -notcontains 'screen') { $want += 'screen' }   # kShareScreen
$libMask = if ($want.Count -eq 0) { '0' } else { ($want | ForEach-Object { "(1 << $($libIds[$_]))" }) -join ' | ' }
$libComment = if ($want.Count -eq 0) { 'libMask = 0 (declare what you call; docs/writing-relocatable-tasks.md section 6)' }
              elseif ($Kind -eq 'com') { 'libMask -- kShareScreen is a screen.lib call' }
              else { 'libMask' }

# --- wrapper and body -----------------------------------------------------
$flags = if ($Kind -eq 'tsk') { 'KF_RELOCATABLE | KF_RE_RUNNABLE' } else { 'KF_RELOCATABLE' }
$what = if ($Kind -eq 'tsk') { "task" } else { "command" }
$headerDoc = if ($Note -ne '') { $Note } else { "(describe what $Name does)" }

$wrapperText = @"
// ==========================================
//  $Name.asm -- "$Name" $what (relocatable)
// ==========================================
//  $headerDoc
//  The header; the body is $Name.inc. The pipeline sets .pc from tools/tasks.json
//  and appends the fixup table (docs/writing-relocatable-tasks.md).

.encoding "screencode_mixed"

${Name}BinStart:
    .word HDR_MAGIC              // +0:  magic 'G','O' (LE)
    .byte $flags  // +2:  flags
    .word `$5000                  // +3:  origin (nominal -- matches tasks.json)
    .word ${Name}End - $Name       // +5:  code size = end - entry label
    .byte 0                      // +7:  data_size (0 = no instance buffer)
    .byte 0, 0                   // +8/+9: zp_base, zp_len (0 = no ZP save)
    .word $libMask  // +10: $libComment
    .byte ${Name}NameEnd - ${Name}Name  // +12: name length
${Name}Name:
    .text "$Name"
${Name}NameEnd:
    .word 0                      // fixup_count (written by the build)
    .word 0                      // fixup_offset (written by the build)
    HeaderTail(${Name}BinStart)

${Name}BodyStart:
.import source "$Name.inc"
.label ${Name}End = *

.assert "${Name}: the entry label must be the first body label", $Name, ${Name}BodyStart

"@

if ($Kind -eq 'tsk') {
    $bodyText = @"
// ==========================================
//  $Name.inc -- body of the "$Name" task
// ==========================================
//  Takes the display, prints a line, and exits on 'q' (the shell comes back).

${Name}:                         // ENTRY -- the first label in the body
    lda #`$0b; sta kArg           // border: dark grey
    lda #`$00; sta kArg+1         // bg0: black
    sta kArg+2                   // bg1
    sta kArg+3                   // bg2
    lda #0                       // 0 = hires-text surface
    jsr kAllocScreen             // C=1: no free surface slot
    bcs ${Name}Exit
    lda #SYS_GETTID
    jsr syscall                  // A = my slot
    tax
    jsr kSwitchView              // show my surface and take the keyboard

    lda #<${Name}Msg
    sta kPtr
    lda #>${Name}Msg
    sta kPtr+1
    jsr kPrintString             // clobbers kArg, kPtr, X, Y
    jsr kNewline

${Name}Wait:
    lda #10
    sta kArg+1                   // SYS_SLEEP takes its count in kArg+1
    lda #SYS_SLEEP
    jsr syscall                  // ~10 ticks
    jsr kScanKeyboard            // `$FF = no key (or not focused)
    cmp #'q'
    bne ${Name}Wait

${Name}Exit:
    lda #SYS_EXIT
    jsr syscall                  // never returns

.encoding "screencode_mixed"
${Name}Msg:
    .text "hello from $Name -- q quits"
    .byte 0

"@
} else {
    $bodyText = @"
// ==========================================
//  $Name.inc -- body of the "$Name" command
// ==========================================
//  Shares the shell's screen, prints a line and its arguments, exits.

${Name}:                         // ENTRY -- the first label in the body
    lda #SYS_GETTID
    jsr syscall                  // A = my slot
    tax
    lda taskParent,x             // the shell
    tax
    jsr kShareScreen             // C=1: it has no surface
    bcs ${Name}Exit

    lda #<${Name}Msg
    sta kPtr
    lda #>${Name}Msg
    sta kPtr+1
    jsr kPrintString             // clobbers kArg, kPtr, X, Y

    lda cmdArgsBuf               // the shell copies everything after the command word,
    beq ${Name}Eol               // NUL-terminated
    lda #<${Name}ArgMsg
    sta kPtr
    lda #>${Name}ArgMsg
    sta kPtr+1
    jsr kPrintString
    lda #<cmdArgsBuf             // a kernel address: no fixup
    sta kPtr
    lda #>cmdArgsBuf
    sta kPtr+1
    jsr kPrintString
${Name}Eol:
    jsr kNewline

${Name}Exit:
    lda #SYS_EXIT
    jsr syscall                  // every path exits: the shell is waiting

.encoding "screencode_mixed"
${Name}Msg:
    .text "hello from $Name"
    .byte 0
${Name}ArgMsg:
    .text " -- args: "
    .byte 0

"@
}

# --- tasks.json: one more line at the end of the list ---------------------
$entry = [ordered]@{ name = $Name; source = $wrapper; origin = '$5000'; fsName = $fsName; kind = $Kind }
if ($Note -ne '') { $entry.note = $Note }
$fields = foreach ($k in $entry.Keys) {
    $v = ($entry[$k] -replace '\\', '\\' -replace '"', '\"')
    "`"$k`": `"$v`""
}
$line = "    { " + ($fields -join ', ') + " }"
$norm = $manifestText -replace "`r`n", "`n"
$close = [regex]::Match($norm, '\}\s*\n\s*\]\s*\n?\s*\}\s*$')
if (-not $close.Success) { Fail "cannot find the end of the task list in $manifestPath" }
$newManifest = $norm.Substring(0, $close.Index + 1) + ",`n" + $line + $norm.Substring($close.Index + 1)
$null = $newManifest | ConvertFrom-Json   # still parses, or nothing is written

# --- check-pool-budget.ps1: a .com loads screen.lib as it starts ----------
$budgetPath = 'tools/check-pool-budget.ps1'
$budgetText = $null
if ($Kind -eq 'com') {
    $budgetText = (Get-Content -Raw $budgetPath) -replace "`r`n", "`n"
    $live = [regex]::Match($budgetText, '(?s)\$LiveLazy = @\{\n.*?\n\}\n')
    if (-not $live.Success) { Fail "cannot find `$LiveLazy in $budgetPath" }
    $row = ("    '$Name'").PadRight(14) + "= @('screen.lib')                      # kShareScreen at start-up`n"
    $at = $live.Index + $live.Length - 2   # the closing brace, at the start of its line
    $budgetText = $budgetText.Substring(0, $at) + $row + $budgetText.Substring($at)
}

# --- write everything, then regenerate the pipeline -----------------------
Write-Lf $wrapper $wrapperText
Write-Lf $body $bodyText
Write-Lf $manifestPath $newManifest
if ($budgetText) { Write-Lf $budgetPath $budgetText }
& "$PSScriptRoot/gen-task-asm.ps1"
if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { Fail "gen-task-asm.ps1 failed" }

Write-Host ""
Write-Host "new-task: created $Name ($fsName)" -ForegroundColor Green
Write-Host "  $wrapper   header"
Write-Host "  $body   body"
Write-Host "  $manifestPath   entry appended"
if ($budgetText) { Write-Host "  $budgetPath   `$LiveLazy row (screen.lib)" }
Write-Host ""
Write-Host "Next:"
Write-Host "  1. tools/build-tasks.ps1     assemble, fixups and the gates"
Write-Host "  2. tools/build-reu.ps1       seed the REU image"
Write-Host "     (or both: the VS Code task 'Build dynamic tasks + REU')"
if ($Kind -eq 'tsk') {
    Write-Host "  3. boot it and type:  run $Name"
} else {
    Write-Host "  3. boot it and type:  $Name some args"
}
$lazy = @($want | Where-Object { $eager -notcontains $_ -and -not ($Kind -eq 'com' -and $_ -eq 'screen') })
if ($lazy.Count -gt 0) {
    Write-Host ""
    $rowLibs = if ($Kind -eq 'com') { @('screen') + $lazy } else { $lazy }
    $how = if ($Kind -eq 'com') { "make its `$LiveLazy row in $budgetPath" } else { "add a `$LiveLazy row in $budgetPath" }
    Write-Host "When the code calls $(($lazy | ForEach-Object { "$_.lib" }) -join ', '), $($how):" -ForegroundColor Yellow
    Write-Host "  '$Name' = @($(($rowLibs | ForEach-Object { "'$_.lib'" }) -join ', '))"
}
