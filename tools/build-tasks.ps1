# build-tasks.ps1 - assemble dynamic task binaries and generate fixup tables.
#
# Runs the pipeline: gen-task-asm (regenerate the block tables) + 3x
# assemble-tasks + gen-fixups, producing tasks-out/*.bin for every entry in
# tools/tasks.json. See docs/writing-relocatable-tasks.md.
#
# Run from anywhere; it changes to the project root first.
#
# Every artifact it produces is rebuilt, so it clears tasks-out/*.bin first: a
# binary whose entry left the manifest, or one left by a failed run, would
# otherwise survive as a stale file nothing distinguishes from a fresh build. On
# success it records the inputs it consumed in tasks-out/build.stamp, which
# tools/build-reu.ps1 requires before seeding the image (tools/tasks-stamp.ps1).

$ErrorActionPreference = "Stop"

# Project root = one level up from this script's directory (tools/)
Set-Location (Split-Path -Parent $PSScriptRoot)

. "$PSScriptRoot/host.ps1"                        # $PowerShellExe, $PythonExe

if ($PythonExe -eq '') {
    Write-Error "no Python 3 interpreter found - install one (python3 on Linux/macOS, python on Windows) or create the repo .venv"
    exit 1
}

# Report the host toolchain; fail on a mismatch only under CI (strict), where
# the pinned KickAssembler 5.25 / GordonOS cc65 fork (v2.19-gos11) are installed by the workflow.
$tcArgs = @()
if ($env:CI) { $tcArgs += '--strict' }
& $PythonExe "$PSScriptRoot/check-toolchain.py" @tcArgs
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Tripwire for the 24-bit REU FS offset (reuFsPtr): a copy/stash that drops the
# bank byte cannot be caught by any .assert. See the script header.
& "$PSScriptRoot/check-fs-offsets.ps1"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Tripwire for the library-id / descriptor-table coupling: a task's libMask
# names library ids, so the LIB_* constants in task-header.inc must match the
# positional lib tables in src/main.asm.
& "$PSScriptRoot/check-lib-ids.ps1"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Tripwire for an indirect operand outside zero page: `(label),y` addresses zero
# page only, and KickAssembler truncates a label's address to its low byte rather
# than refusing it -- an assembles-and-passes build with a wrong read in it.
& "$PSScriptRoot/check-zp-indirect.ps1"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Two labels on one zero-page byte. The assembler gives them the same address
# without a word and the task's own asserts pin only the TOP of the window, so a
# duplicate is invisible until the day the two owners interleave -- then it reads
# as a logic bug in whichever one is overwritten. The span comes from each label's
# `// N bytes` comment.
& $PythonExe "$PSScriptRoot/check-zp-map.py"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# The command encoder tables against the format's own generator: musedit builds a
# pair from a mnemonic id and the operand, and gen-mus.py builds the same pair from
# the format's definition. Nothing kept the two in step, so a table row could drift
# and the only symptom would be a tune playing something the grid does not say.
& $PythonExe "$PSScriptRoot/check-mus-commands.py"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# The host walk model against what the editor actually drew. mus-sim.py's walk is
# what the tunes and the docs are reasoned about with, and it is compared by hand
# against a captured screen -- so a change to the walk, or to a tune, could drift
# with nothing to say so. tools/fixtures holds the editor's own grid lines.
& $PythonExe "$PSScriptRoot/check-musedit-walk.py"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Y is the index for every instance-buffer access, so setting it is half of the
# access. A field half-converted to zero page -- the read moved, the store left
# behind -- writes whatever Y happens to hold: the editor's text cursor stopped
# advancing and the cursor's row byte was overwritten, and every other gate passed.
& $PythonExe "$PSScriptRoot/check-musedit-index.py"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Every kArg-block argument of an entry, at every call site. The block is shared
# scratch and a caller that sets only some of an entry's inputs passes the last
# kernel call's bytes as the rest -- which is how kSidPlay's start-jiffy pair was
# left unset at four call sites and every tune began part-way in (bugs-archive.md #211).
# The assembler cannot see it: the inputs are prose in the entry's header.
& $PythonExe "$PSScriptRoot/check-lib-call-args.py"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Every library entry a task calls must be in that task's libMask. An undeclared
# call still works -- the entry's cold stub loads the library -- but with no owner,
# so those pages can never be freed: `edit` called kByteToHex and declared only
# filesys, and once the shell was evicted string.lib came back at refcount 0 and was
# stranded for the session. The entry is only an address, so nothing but a source
# scan can see the mismatch.
& $PythonExe "$PSScriptRoot/check-lib-declares.py"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# KickAssembler jar location - see tools/toolpaths.ps1
. "$PSScriptRoot/toolpaths.ps1"                   # machine paths: $KickAssJar
$kick = $KickAssJar
if (-not (Test-Path $kick)) {
    Write-Error "KickAss.jar not found at: $kick - edit .vscode/settings.json (vs64.kickInstallDir)"
    exit 1
}

# Regenerate tools/assemble-tasks.asm and tools/gen-fixups.asm from
# tools/tasks.json. Writing (not -Check) keeps them in sync automatically;
# the output is deterministic, so an unchanged manifest rewrites nothing.
# Adding a task is therefore a one-line manifest edit plus its source files.
& "$PSScriptRoot/gen-task-asm.ps1"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Clear the outputs this script owns (see the header comment): the assembles
# below write every one of them, so anything left behind is stale by definition.
Remove-Item 'tasks-out/*.bin' -Force -ErrorAction SilentlyContinue
Remove-Item 'tasks-out/*.ovl', 'tasks-out/*.ov?' -Force -ErrorAction SilentlyContinue   # overlay files
Remove-Item 'tasks-out/temp/*.bin' -Force -ErrorAction SilentlyContinue

# kick.ps1 wraps KickAssembler and fails the build on a failed .assert.
& "$PSScriptRoot/kick.ps1" -cp $kick kickass.KickAssembler -afo -libdir src tools/assemble-tasks.asm :shift=0
& "$PSScriptRoot/kick.ps1" -cp $kick kickass.KickAssembler -afo -libdir src tools/assemble-tasks.asm :shift=256
& "$PSScriptRoot/kick.ps1" -cp $kick kickass.KickAssembler -afo -libdir src tools/assemble-tasks.asm :shift=512

# gen-fixups diffs the three variants with O(n^2) relocation checks;
# pin an explicit heap, but keep it modest enough for machines with a small page file.
& "$PSScriptRoot/kick.ps1" -Xmx2g -cp $kick kickass.KickAssembler -afo tools/gen-fixups.asm
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# C tasks (lang = c in the manifest): tools/cc-build.py compiles them with cc65
# and links with ld65 -t gos, whose GOS output format writes the header, body
# and fixup table directly (C overlays use cfg/gos-ovl.cfg and the same writer).
# It is the one place the tree needs cc65; with no C task in the manifest it
# does nothing.
# The toolpaths file already resolved CC65_DIR or vs64.cc65InstallDir; pass it
# through so the F5 flow and a plain shell behave the same on every platform.
if ($CC65Dir -ne "") { $env:CC65_DIR = $CC65Dir }
& $PythonExe (Join-Path $PSScriptRoot 'cc-build.py')
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Generated-table gate: the C bindings. src/clib/gos.spec is the one table of what a C task
# can call, and gen-clib.py writes gos.s and include/gordonos.h from it. A spec row that
# names something the kernel does not have -- or an entry the spec does not name -- fails
# here, as does a stale generated pair.
& $PythonExe (Join-Path $PSScriptRoot 'gen-clib.py') -Check
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Generated-table gate: musedit's piano glyphs and the pixel->semitone hit tables
# are both derived from one geometry table, so a stale .inc would draw one
# keyboard and test another. `-Check` regenerates in memory and fails on a diff.
& $PythonExe (Join-Path $PSScriptRoot 'gen-musedit-glyphs.py') -Check
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# The tempo table is the player's own (src/libs/sidplay.inc), copied rather than
# restated: a stale copy would make musedit measure notes the player plays
# differently.
& $PythonExe (Join-Path $PSScriptRoot 'gen-musedit-tables.py') -Check
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# musedit's printed strings and mnemonics: the .inc holds the indices and the ids,
# the REU file `msgs` holds the text, both from assets/ui/musedit-msgs.txt and
# assets/ui/musedit-mnems.txt. A stale pair would print one message -- or one
# mnemonic -- where another was meant.
& $PythonExe (Join-Path $PSScriptRoot 'gen-musedit-msgs.py') -Check
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# The shell's printed strings: the .inc holds the indices, the REU file
# `shell.msg` holds the text, both from assets/ui/shell-msgs.txt. A stale pair
# would print the wrong message for an index -- or a message out of the wrong slot,
# which reads as text that is simply missing.
& $PythonExe (Join-Path $PSScriptRoot 'gen-shell-msgs.py') -Check
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# BASIC's printed strings: the .inc holds the indices, the REU file `basic.msg`
# holds the text, both from assets/ui/basic-msgs.txt. A stale pair would print one
# message where another was meant -- an error code reads its message by index.
& $PythonExe (Join-Path $PSScriptRoot 'gen-basic-msgs.py') -Check
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# The Prolog interpreter's prelude: prolog-prelude.inc is the screen codes of
# prolog-prelude.pl. A stale one would assert last build's built-ins in Prolog.
& $PythonExe (Join-Path $PSScriptRoot 'gen-prolog-prelude.py') -Check
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# The duration arithmetic: the tool re-implements the player's routine, checks it
# against the published tempo table and against the generated copy above, and
# sweeps all 8,192 tempo/class/state combinations.
& $PythonExe (Join-Path $PSScriptRoot 'check-mus-timing.py')
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Build-time header gate: re-derive every field of every binary just written and
# check the ABI invariants the loader would otherwise only discover at load time
# -- trailer position, size identity, fixup bounds and ordering, the sentinel,
# and zero padding. A header-layout change is a whole-tree event and fails
# silently, so it is caught here rather than on the C64. See the script header.
& $PythonExe (Join-Path $PSScriptRoot 'check-task-headers.py') --quiet
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# The pitch split: the editor turns an option byte into a semitone and an octave
# with muPitchSplit, and mus-sim.py models the same rule for the host. Both were
# wrong about a sharp on B at once, so this runs the ASSEMBLED routine over all 224
# note options and compares it with the model. Needs the binary above, hence here.
& $PythonExe (Join-Path $PSScriptRoot 'check-mus-pitch.py')
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Tripwire for the pool's LIVE footprint: a task's code, plus the eager libraries
# its libMask declares, plus any lazy library its own startup code touches, must
# fit POOL_PAGES. The loader counts only the eager ones, so a task over budget
# loads successfully and then dies when it reaches the lazy one -- `basic` is the
# tight case, because its footprint is the whole pool. See the script header.
& "$PSScriptRoot/check-pool-budget.ps1"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Record the input set this build consumed, so a seeder can refuse a stale
# tasks-out/ (see tools/tasks-stamp.ps1).
. "$PSScriptRoot/tasks-stamp.ps1"
Set-Content -Path 'tasks-out/build.stamp' -Value (Get-TaskInputHash) -Encoding ASCII
